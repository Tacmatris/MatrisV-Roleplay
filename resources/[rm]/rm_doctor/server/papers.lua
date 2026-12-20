--[[
    rm_doctor :: server/papers.lua
    Rezepte, Atteste, Totenschein, Obduktion, Arztrechnungen, Quarantaene (Gegenzeichnung), Notruf, Profil, Praxisbuch.
    Alle Papiere sind signierte Dokumente (HMAC-Siegel der Bridge) -> Faelschungen erkennt jeder Pruefer.
]]

local D = Doctor
local C = Config

local function issue(inv, item, doc, opts)
    return RM.SafeExport('rm_core_bridge', 'IssueDocument', false, inv, item, doc, opts)
end

local function sessionTarget(src, targetArg)
    local target, why = D.Target(src, targetArg)
    if not target then return nil, why end
    if not D.HasSession(src, target) then return nil, 'consent_required' end
    local tcid = D.Cid(target)
    if not tcid then return nil, 'target_not_loaded' end
    return target, tcid
end

local function fmtDate(t) return os.date('%d.%m.%Y %H:%M', t or os.time()) end

---------------------------------------------------------------------------
-- Rezepte (rm_shops verlangt Typ "prescription", holder_cid = Patient, data.item + data.qty)
---------------------------------------------------------------------------
local function openPrescriptions(cid)
    local now, n = os.time(), 0
    for _, d in ipairs(RM.SafeExport('rm_core_bridge', 'ListDocuments', {}, cid, C.Prescription.Type, 30) or {}) do
        local vu = tonumber(d.valid_until) or 0
        if d.status == 'valid' and (vu == 0 or vu > now) then n = n + 1 end
    end
    return n
end

D.Callback('prescribe', function(src, targetArg, itemArg, qtyArg, noteArg)
    local target, tcid = sessionTarget(src, targetArg)
    if not target then return false, tcid end
    local qty, why = DoctorLogic.PrescriptionQty(itemArg, qtyArg, C.Prescription.Items)
    if not qty then return false, why end
    local okHas, hWhy = D.Has(src, 'medical.prescribe', { target = target })
    if not okHas then return false, hWhy end
    return RM.WithLock('doctor:rx:' .. tcid, function()
        if openPrescriptions(tcid) >= C.Prescription.MaxOpenPerPatient then return false, 'too_many_prescriptions' end
        local okUse, uWhy, sum = D.Use(src, 'medical.prescribe', { target = target })
        if not okUse then return false, uWhy end
        local label = D.ItemLabel(itemArg)
        local note = RM.V.Text(noteArg, 120) or ''
        local ok, serial = issue(target, C.Prescription.Item, {
            type = C.Prescription.Type, holder_cid = tcid, holder = D.Name(target),
            issuer_cid = D.Cid(src), issuer = D.Name(src), issuer_job = D.JobOf(src, sum), valid_days = C.Prescription.ValidDays,
            data = { item = itemArg, qty = qty, note = note },
        }, { label = ('Rezept: %s'):format(label), description = ('%dx %s fuer %s. %s'):format(qty, label, D.Name(target), note) })
        if not ok then return false, serial == 'cannot_carry' and 'target_cannot_carry' or 'document_failed' end
        D.AddRecord(tcid, 'prescription', ('Rezept: %dx %s'):format(qty, label), { serial = serial, item = itemArg, qty = qty }, src, D.JobOf(src, sum))
        D.Audit(src, 'prescribe', { target = target, item = itemArg, qty = qty, serial = serial }, 1)
        RM.Notify(target, ('Du hast ein Rezept erhalten: %dx %s.'):format(qty, label), 'success')
        return true, D.ChartData(src, target)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Gesundheitsattest (z.B. fuer Arbeitsplaetze, Turniere, Reisen)
---------------------------------------------------------------------------
D.Callback('certificate', function(src, targetArg, resultArg, noteArg)
    local target, tcid = sessionTarget(src, targetArg)
    if not target then return false, tcid end
    local result = RM.V.Enum(resultArg, { 'fit', 'unfit' })
    if not result then return false, 'invalid_args' end
    local okUse, uWhy, sum = D.Use(src, 'medical.inspect', { target = target })
    if not okUse then return false, uWhy end
    local note = RM.V.Text(noteArg, 120) or ''
    local resLabel = result == 'fit' and 'gesund und tauglich' or 'nicht tauglich'
    local ok, serial = issue(target, C.Certificate.Item, {
        type = C.Certificate.Type, holder_cid = tcid, holder = D.Name(target), issuer_cid = D.Cid(src), issuer = D.Name(src),
        issuer_job = D.JobOf(src, sum), valid_days = C.Certificate.ValidDays, data = { result = result, note = note },
    }, { label = 'Gesundheitsattest', description = ('%s ist %s. %s'):format(D.Name(target), resLabel, note) })
    if not ok then return false, serial == 'cannot_carry' and 'target_cannot_carry' or 'document_failed' end
    D.AddRecord(tcid, 'certificate', ('Attest: %s'):format(resLabel), { serial = serial }, src, D.JobOf(src, sum))
    D.Audit(src, 'certificate', { target = target, result = result, serial = serial }, 0)
    return true, D.ChartData(src, target)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Totenschein: genau einer je Todesfall (atomar reserviert), nicht fuer Wiederbelebte
---------------------------------------------------------------------------
local function deathById(id)
    return MySQL.single.await([[SELECT id, cid, name, cause, weapon, killer_kind, resolved, autopsy_by, certificate,
        UNIX_TIMESTAMP(created_at) AS created FROM rm_doctor_deaths WHERE id = ?
        AND created_at >= (NOW() - INTERVAL ? MINUTE)]], { id, C.DeathCertificate.WindowMinutes })
end

D.Callback('deathCertificate', function(src, targetArg, deathArg)
    local death
    if targetArg then
        local target, why = D.Target(src, targetArg)
        if not target then return false, why end
        death = D.LastDeath(D.Cid(target), C.DeathCertificate.WindowMinutes)
    else
        if not D.ClinicPoint(src, 'desk', 3.0) then return false, 'not_at_desk' end
        local id = RM.V.Int(deathArg, 1)
        if not id then return false, 'invalid_args' end
        death = deathById(id)
    end
    if not death then return false, 'no_death' end
    if (tonumber(death.resolved) or 0) == 1 then return false, 'was_revived' end
    if death.certificate ~= '' then return false, 'already_certified' end
    local okHas, hWhy = D.Has(src, 'medical.death_certificate')
    if not okHas then return false, hWhy end
    -- Reservieren (zwei Aerzte gleichzeitig -> nur einer gewinnt)
    local n = MySQL.update.await("UPDATE rm_doctor_deaths SET certificate = 'PENDING' WHERE id = ? AND certificate = '' AND resolved <> 1", { death.id })
    if (n or 0) < 1 then return false, 'already_certified' end
    local okUse, uWhy, sum = D.Use(src, 'medical.death_certificate', {})
    if not okUse then
        MySQL.update.await("UPDATE rm_doctor_deaths SET certificate = '' WHERE id = ? AND certificate = 'PENDING'", { death.id })
        return false, uWhy
    end
    local causeLabel = C.CauseLabels[death.cause] or death.cause
    local ok, serial = issue(src, C.DeathCertificate.Item, {
        type = C.DeathCertificate.Type, holder_cid = death.cid, holder = death.name, issuer_cid = D.Cid(src), issuer = D.Name(src),
        issuer_job = D.JobOf(src, sum), data = { death_id = death.id, cause = causeLabel, died_at = tonumber(death.created) or 0 },
    }, { label = 'Totenschein', description = ('%s, verstorben am %s. Ursache: %s.'):format(death.name, fmtDate(tonumber(death.created)), causeLabel) })
    if not ok then
        MySQL.update.await("UPDATE rm_doctor_deaths SET certificate = '' WHERE id = ? AND certificate = 'PENDING'", { death.id })
        return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
    end
    MySQL.update.await("UPDATE rm_doctor_deaths SET certificate = ? WHERE id = ?", { serial, death.id })
    D.AddRecord(death.cid, 'death_certificate', ('Totenschein ausgestellt (%s)'):format(causeLabel), { serial = serial, death = death.id }, src, D.JobOf(src, sum))
    D.Audit(src, 'death_certificate', { death = death.id, serial = serial }, 1)
    return true, { serial = serial }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Obduktion (Gerichtsmedizin): nur am Leichnam, einmal je Todesfall
---------------------------------------------------------------------------
D.Callback('autopsy', function(src, targetArg)
    local target, why = D.Target(src, targetArg)
    if not target then return false, why end
    if not D.IsDead(target) then return false, 'target_alive' end
    local tcid = D.Cid(target)
    local death = D.LastDeath(tcid, C.Autopsy.WindowMinutes)
    if not death or (tonumber(death.resolved) or 0) ~= 0 then return false, 'no_death' end
    if death.autopsy_by ~= '' then return false, 'already_examined' end
    local okHas, hWhy = D.Has(src, 'medical.autopsy', { target = target })
    if not okHas then return false, hWhy end
    if D.Busy[src] or D.Busy[target] then return false, 'busy' end
    local okUse, uWhy, sum = D.Use(src, 'medical.autopsy', { target = target })
    if not okUse then return false, uWhy end
    local okT, tWhy = D.Timed(src, target, 12, 'Leichenschau', 'autopsy')
    if not okT then return false, tWhy end
    local n = MySQL.update.await("UPDATE rm_doctor_deaths SET autopsy_by = ? WHERE id = ? AND autopsy_by = ''", { D.Cid(src), death.id })
    if (n or 0) < 1 then return false, 'already_examined' end
    local causeLabel = C.CauseLabels[death.cause] or death.cause
    local weaponLabel = death.weapon ~= '' and D.ItemLabel(death.weapon) or 'nicht feststellbar'
    if weaponLabel == death.weapon then weaponLabel = death.weapon:gsub('^WEAPON_', ''):gsub('_', ' '):lower() end
    local killerLabel = C.KillerLabels[death.killer_kind] or C.KillerLabels.unknown
    local report = {
        name = death.name, died = fmtDate(tonumber(death.created)), cause = causeLabel, weapon = weaponLabel, killer = killerLabel,
    }
    local ok, serial = issue(src, C.Autopsy.Item, {
        type = C.Autopsy.Type, holder_cid = tcid, holder = death.name, issuer_cid = D.Cid(src), issuer = D.Name(src),
        issuer_job = D.JobOf(src, sum),
        data = { death_id = death.id, cause = causeLabel, weapon = weaponLabel, killer = killerLabel, died_at = tonumber(death.created) or 0 },
    }, { label = 'Obduktionsbericht', description = ('%s: %s (%s), %s.'):format(death.name, causeLabel, weaponLabel, killerLabel) })
    if not ok then
        MySQL.update.await("UPDATE rm_doctor_deaths SET autopsy_by = '' WHERE id = ?", { death.id })
        return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
    end
    D.AddRecord(tcid, 'autopsy', ('Obduktion: %s'):format(causeLabel), { serial = serial, death = death.id }, src, D.JobOf(src, sum))
    D.Audit(src, 'autopsy', { death = death.id, serial = serial }, 1)
    TriggerEvent('rm_doctor:autopsy', src, tcid, { id = death.id, cause = death.cause, weapon = death.weapon, killer_kind = death.killer_kind })
    return true, report
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Arztrechnungen (Geld -> Kasse des Praxis-Jobs)
---------------------------------------------------------------------------
local function payBill(src, id)
    local cid = D.Cid(src)
    return RM.WithLock('doctor:bill:' .. id, function()
        local b = MySQL.single.await("SELECT id, cid, amount, reason, job, doctor_cid FROM rm_doctor_bills WHERE id = ? AND cid = ? AND status = 'open'", { id, cid })
        if not b then return false, 'bill_not_found' end
        local amount = math.tointeger(b.amount) or 0
        local okM, balOrWhy = RM.SafeExport('rm_core_bridge', 'RemoveMoney', false, src, amount, 'cash', 'doctor_bill:' .. id)
        if not okM then return false, balOrWhy == 'insufficient_funds' and 'insufficient_funds' or 'payment_failed' end
        local n = MySQL.update.await("UPDATE rm_doctor_bills SET status = 'paid', paid_at = ? WHERE id = ? AND status = 'open'", { os.time(), id })
        if (n or 0) < 1 then
            RM.SafeExport('rm_core_bridge', 'AddMoney', false, src, amount, 'cash', 'doctor_bill_refund:' .. id)
            return false, 'bill_not_found'
        end
        local okJ = b.job ~= '' and RM.SafeExport('rm_job_creator', 'AddJobFunds', false, b.job, amount, 'doctor_bill:' .. id)
        if not okJ then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, 'state', amount, 'doctor_bill:' .. id, src) end
        if C.Bills.ReceiptItem then
            issue(src, C.Bills.ReceiptItem, {
                type = 'medical_receipt', holder_cid = cid, holder = D.Name(src), issuer = 'Arztpraxis', issuer_job = b.job,
                data = { bill_id = id, amount = amount, reason = tostring(b.reason):sub(1, 120) },
            }, { label = 'Quittung Arztrechnung', description = ('Rechnung #%d ueber %s bezahlt.'):format(id, D.Money(amount)) })
        end
        local doc = D.SrcOf(b.doctor_cid)
        if doc then RM.Notify(doc, ('%s hat die Rechnung #%d (%s) bezahlt.'):format(D.Name(src), id, D.Money(amount)), 'success') end
        D.AddRecord(cid, 'bill_paid', ('Rechnung #%d bezahlt (%s)'):format(id, D.Money(amount)), { id = id }, nil, b.job)
        D.Audit(src, 'bill_paid', { id = id, amount = amount, job = b.job }, 0)
        return true, { balance = balOrWhy }
    end)
end

D.Callback('billIssue', function(src, targetArg, amountArg, reasonArg)
    local target, tcid = sessionTarget(src, targetArg)
    if not target then return false, tcid end
    local amount = RM.V.Int(amountArg, C.Bills.Min, C.Bills.Max)
    if not amount then return false, 'invalid_amount' end
    local reason = RM.V.Text(reasonArg, 160) or 'Aerztliche Behandlung'
    local okHas, hWhy, sum = D.Has(src, 'medical.treat', { target = target, amount = amount })
    if not okHas then return false, hWhy end
    local job = D.JobOf(src, sum)
    if job == '' then return false, 'no_job' end
    local open = MySQL.scalar.await("SELECT COUNT(*) FROM rm_doctor_bills WHERE cid = ? AND status = 'open'", { tcid }) or 0
    if open >= C.Bills.MaxOpenPerPatient then return false, 'too_many_open_bills' end
    local id = MySQL.insert.await('INSERT INTO rm_doctor_bills (cid, name, amount, reason, job, doctor_cid, doctor_name) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        tcid, D.Name(target):sub(1, 64), amount, reason, job, D.Cid(src), D.Name(src):sub(1, 64),
    })
    if not id then return false, 'db_error' end
    D.AddRecord(tcid, 'bill', ('Rechnung #%d: %s'):format(id, D.Money(amount)), { id = id, reason = reason }, src, job)
    D.Audit(src, 'bill_issue', { target = target, id = id, amount = amount }, 0)
    -- Patient sofort fragen (sonst bleibt die Rechnung offen und ist am Schalter zahlbar)
    local yes = RM.AskClient(target, 'rm_doctor:bill', C.ConsentTimeoutMs, { id = id, amount = amount, reason = reason, doctor = D.Name(src) }) == true
    if yes then
        local okP, pWhy = payBill(target, id)
        if okP then return true, { id = id, paid = true } end
        RM.Notify(target, 'Bezahlung fehlgeschlagen - die Rechnung bleibt offen (Schalter einer Praxis).', 'warning')
        return true, { id = id, paid = false, why = pWhy }
    end
    RM.Notify(target, ('Offene Arztrechnung #%d ueber %s - zahlbar am Schalter einer Praxis.'):format(id, D.Money(amount)), 'info', 8000)
    return true, { id = id, paid = false }
end, { rate = 4, window = 10000 })

D.Callback('billPay', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    if not D.ClinicPoint(src, 'desk', 3.0) then return false, 'not_at_desk' end
    return payBill(src, id)
end, { rate = 4, window = 10000 })

D.Callback('billCancel', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    return RM.WithLock('doctor:bill:' .. id, function()
        local b = MySQL.single.await("SELECT id, cid, job FROM rm_doctor_bills WHERE id = ? AND status = 'open'", { id })
        if not b then return false, 'bill_not_found' end
        if not RM.SafeExport('rm_job_creator', 'IsMember', false, src, b.job) then return false, 'wrong_job' end
        local okHas, hWhy = D.Has(src, 'medical.treat')
        if not okHas then return false, hWhy end
        MySQL.update.await("UPDATE rm_doctor_bills SET status = 'cancelled' WHERE id = ? AND status = 'open'", { id })
        D.AddRecord(b.cid, 'bill_cancelled', ('Rechnung #%d storniert'):format(id), { id = id }, src, b.job)
        D.Audit(src, 'bill_cancel', { id = id }, 0)
        return true
    end)
end, { rate = 4, window = 10000 })

D.Callback('myBills', function(src)
    local rows = MySQL.query.await([[SELECT id, amount, reason, doctor_name, job, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_doctor_bills WHERE cid = ? AND status = 'open' ORDER BY id DESC LIMIT 25]], { D.Cid(src) }) or {}
    return true, { bills = rows, atDesk = D.ClinicPoint(src, 'desk', 3.0) ~= nil }
end, { rate = 4, window = 5000 })

---------------------------------------------------------------------------
-- Quarantaene (medical.quarantine: Gegenzeichnung durch Chirurg laut Preset)
---------------------------------------------------------------------------
local lastQCheck = 0

local function saveQ(cid, q)
    q.lastSave = os.time()
    MySQL.update('UPDATE rm_doctor_quarantine SET remaining_sec = ? WHERE cid = ?', { math.max(0, q.remaining), cid })
end

local function placeInQuarantine(src, q)
    local cl = C.Clinics[q.clinic]
    if not cl or not GetPlayerName(src) then return end
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then SetEntityCoords(ped, cl.quarantine.x, cl.quarantine.y, cl.quarantine.z, false, false, false, false) end
    D.SetState(src, 'rm_quarantine', true)
    TriggerClientEvent('rm_doctor:quarantine', src, { seconds = q.remaining, reason = q.reason, clinic = cl.label })
end

function D.ReleaseQuarantine(cid, bySrc, why)
    local q = D.Quarantine[cid]
    D.Quarantine[cid] = nil
    MySQL.update.await('DELETE FROM rm_doctor_quarantine WHERE cid = ?', { cid })
    local src = (q and q.src) or D.SrcOf(cid)
    if src and GetPlayerName(src) then
        D.SetState(src, 'rm_quarantine', false)
        local cl = q and C.Clinics[q.clinic]
        if cl and cl.release then
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then SetEntityCoords(ped, cl.release.x, cl.release.y, cl.release.z, false, false, false, false) end
        end
        TriggerClientEvent('rm_doctor:quarantineEnd', src)
        RM.Notify(src, 'Deine Quarantaene ist beendet.', 'success')
    end
    D.AddRecord(cid, 'quarantine_end', why == 'served' and 'Quarantaene beendet (Zeit abgelaufen)' or 'Quarantaene aufgehoben', {}, bySrc, '')
    return true
end

D.Callback('quarantine', function(src, targetArg, minutesArg, reasonArg)
    local target, why = D.Target(src, targetArg)
    if not target then return false, why end
    local tcid = D.Cid(target)
    local minutes = RM.V.Int(minutesArg, 1, C.Quarantine.MaxMinutes)
    if not tcid or not minutes then return false, 'invalid_args' end
    if D.Quarantine[tcid] then return false, 'already_quarantined' end
    local clinicId = D.InClinic(src)
    if not clinicId then return false, 'clinic_required' end
    local reason = RM.V.Text(reasonArg, 160) or 'Seuchenschutz'
    local srcCid = D.Cid(src)
    local token = D.TakeApproval(srcCid, 'medical.quarantine:' .. tcid)
    local ctx = { target = target, minutes = minutes, signoffToken = token }
    local okHas, hWhy = D.Has(src, 'medical.quarantine', ctx)
    if not okHas then
        if hWhy == 'signoff_required' then
            local okR, rWhy = D.RequestSignoff(src, 'medical.quarantine', 'quarantine', { targetCid = tcid },
                ('Quarantaene fuer %s (%d Min.): %s'):format(D.Name(target), minutes, reason), { target = target })
            if not okR then return false, rWhy end
            return false, 'signoff_requested'
        end
        return false, hWhy
    end
    return RM.WithLock('doctor:q:' .. tcid, function()
        if D.Quarantine[tcid] then return false, 'already_quarantined' end
        local okUse, uWhy = D.Use(src, 'medical.quarantine', ctx)
        if not okUse then return false, uWhy end
        local q = { src = target, clinic = clinicId, remaining = minutes * 60, reason = reason, lastTick = os.time(), lastSave = os.time() }
        MySQL.insert.await([[INSERT INTO rm_doctor_quarantine (cid, name, clinic, remaining_sec, reason, by_cid) VALUES (?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE clinic = VALUES(clinic), remaining_sec = VALUES(remaining_sec), reason = VALUES(reason), by_cid = VALUES(by_cid)]],
            { tcid, D.Name(target):sub(1, 64), clinicId, q.remaining, reason, srcCid })
        D.Quarantine[tcid] = q
        placeInQuarantine(target, q)
        D.AddRecord(tcid, 'quarantine', ('Quarantaene %d Min.: %s'):format(minutes, reason), { minutes = minutes, clinic = clinicId }, src, '')
        D.Audit(src, 'quarantine', { target = target, minutes = minutes }, 2)
        return true, { minutes = minutes }
    end)
end, { rate = 3, window = 10000 })

D.Callback('quarantineRelease', function(src, cidArg)
    local cid = D.ValidCid(cidArg)
    if not cid then return false, 'invalid_args' end
    local okQ, rQ = D.Has(src, 'medical.quarantine')
    local allowed = okQ or rQ == 'signoff_required' or D.Has(src, 'medical.surgery')
    if not allowed then return false, 'no_capability' end
    if not D.InClinic(src) and not D.ClinicPoint(src, 'desk', 3.0) then return false, 'clinic_required' end
    return RM.WithLock('doctor:q:' .. cid, function()
        local exists = D.Quarantine[cid] or MySQL.scalar.await('SELECT 1 FROM rm_doctor_quarantine WHERE cid = ?', { cid })
        if not exists then return false, 'not_quarantined' end
        D.ReleaseQuarantine(cid, src, 'released')
        D.Audit(src, 'quarantine_release', { cid = cid }, 1)
        return true
    end)
end, { rate = 4, window = 10000 })

D.On('tick', function(t)
    if next(D.Quarantine) == nil then return end
    local ms = GetGameTimer()
    if ms - lastQCheck < C.Quarantine.CheckIntervalMs then return end
    lastQCheck = ms
    for cid, q in pairs(D.Quarantine) do
        if q.src and GetPlayerName(q.src) then
            q.remaining = DoctorLogic.Remaining(q.remaining, t - q.lastTick)
            q.lastTick = t
            if q.remaining <= 0 then
                RM.WithLock('doctor:q:' .. cid, D.ReleaseQuarantine, cid, nil, 'served')
            else
                local cl, pc = C.Clinics[q.clinic], RM.GetCoords(q.src)
                if cl and pc and #(pc - cl.quarantine) > C.Quarantine.EscapeRadius then
                    q.escapes = (q.escapes or 0) + 1
                    placeInQuarantine(q.src, q)
                    if q.escapes % 5 == 1 then D.Audit(q.src, 'quarantine_escape_attempt', { count = q.escapes }, 1) end
                end
                if t - q.lastSave >= 60 then saveQ(cid, q) end
            end
        end
    end
end)

D.On('loaded', function(src, cid)
    if not cid then return end
    local row = MySQL.single.await('SELECT clinic, remaining_sec, reason FROM rm_doctor_quarantine WHERE cid = ?', { cid })
    if not row then return end
    if not C.Clinics[row.clinic] or (tonumber(row.remaining_sec) or 0) <= 0 then
        MySQL.update.await('DELETE FROM rm_doctor_quarantine WHERE cid = ?', { cid })
        return
    end
    local q = { src = src, clinic = row.clinic, remaining = tonumber(row.remaining_sec), reason = row.reason, lastTick = os.time(), lastSave = os.time() }
    D.Quarantine[cid] = q
    SetTimeout(6000, function()
        if GetPlayerName(src) and D.Quarantine[cid] == q then
            q.lastTick = os.time()
            placeInQuarantine(src, q)
        end
    end)
end)

D.On('dropped', function(src, cid)
    local q = cid and D.Quarantine[cid]
    if q then
        saveQ(cid, q)
        D.Quarantine[cid] = nil
    end
end)

---------------------------------------------------------------------------
-- Praxisbuch am Schalter (Aerzte): offene Todesfaelle, Quarantaene, offene Rechnungen des Jobs
---------------------------------------------------------------------------
D.Callback('desk', function(src)
    if not D.IsMedic(src) then return false, 'no_capability' end
    local job = D.JobOf(src)
    local deaths = MySQL.query.await([[SELECT id, name, cause, resolved, certificate, autopsy_by, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_doctor_deaths WHERE created_at >= (NOW() - INTERVAL ? MINUTE) AND resolved <> 1 ORDER BY id DESC LIMIT 40]],
        { C.DeathCertificate.WindowMinutes }) or {}
    for _, d in ipairs(deaths) do
        d.causeLabel = C.CauseLabels[d.cause] or d.cause
        d.certified = d.certificate ~= '' and d.certificate ~= 'PENDING'
        d.examined = d.autopsy_by ~= ''
        d.certificate, d.autopsy_by, d.cause = nil, nil, nil
    end
    local quarantine = MySQL.query.await('SELECT cid, name, clinic, remaining_sec, reason FROM rm_doctor_quarantine ORDER BY created_at DESC') or {}
    for _, r in ipairs(quarantine) do
        local live = D.Quarantine[r.cid]
        if live then r.remaining_sec = live.remaining end
        r.online = live ~= nil
        r.clinicLabel = (C.Clinics[r.clinic] or {}).label or r.clinic
    end
    local bills = job ~= '' and MySQL.query.await([[SELECT id, name, amount, reason, doctor_name, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_doctor_bills WHERE job = ? AND status = 'open' ORDER BY id DESC LIMIT 50]], { job }) or {}
    local okQ, rQ = D.Has(src, 'medical.quarantine')
    return true, {
        deaths = deaths, quarantine = quarantine, bills = bills, job = job,
        flags = {
            deathCertificate = D.Has(src, 'medical.death_certificate') == true,
            release = okQ == true or rQ == 'signoff_required' or D.Has(src, 'medical.surgery') == true,
            bill = D.Has(src, 'medical.treat') == true,
        },
    }
end, { rate = 4, window = 5000 })

---------------------------------------------------------------------------
-- Profil (welche Optionen der Client anzeigt; Rechte prueft trotzdem jede Handlung)
---------------------------------------------------------------------------
D.Callback('profile', function(src)
    local okQ, rQ = D.Has(src, 'medical.quarantine')
    return true, {
        medic = D.IsMedic(src) == true,
        treat = D.Has(src, 'medical.treat') == true,
        revive = D.Has(src, 'medical.revive') == true,
        autopsy = D.Has(src, 'medical.autopsy') == true,
        deathCertificate = D.Has(src, 'medical.death_certificate') == true,
        quarantine = okQ == true or rQ == 'signoff_required',
        storage = D.Has(src, 'job.storage') == true,
    }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Notruf an Mediziner im Dienst
---------------------------------------------------------------------------
RegisterCommand(C.Call.Command, function(src, args)
    if src == 0 or not D.Ready or not RM.IsPlayerLoaded(src) then return end
    if not RM.RateLimit(src, 'doctor_call', 1, 2000) then return end
    local okCd, rest = RM.Cooldown(src, 'doctor_call', C.Call.Cooldown)
    if not okCd then
        RM.Notify(src, ('Bitte warte noch %d Sekunden.'):format(math.ceil((rest or 0) / 1000)), 'error')
        return
    end
    local text = RM.V.Text(table.concat(args or {}, ' '), 160) or 'Medizinische Hilfe benoetigt'
    local coords = RM.GetCoords(src)
    local n = RM.SafeExport('rm_core_bridge', 'Dispatch', 0, { C.MedicalRecipients }, {
        title = 'Notruf an den Arzt', message = ('%s: %s'):format(D.Name(src), text),
        coords = coords and { x = coords.x, y = coords.y, z = coords.z } or nil, sprite = C.Call.Sprite,
    }) or 0
    if n > 0 then
        RM.Notify(src, 'Dein Notruf wurde an die Aerzte uebermittelt.', 'success')
    else
        RM.ResetCooldown(src, 'doctor_call')
        RM.Notify(src, 'Derzeit ist kein Arzt im Dienst - der Arzt am Schalter einer Praxis hilft gegen Gebuehr.', 'warning', 8000)
    end
    D.Audit(src, 'citizen_call', { text = text, recipients = n }, 0)
end, false)
