--[[
    rm_law :: server/justice.lua
    Bussgelder, Fahndungen, Haftbefehle (signiertes Dokument, ggf. Gegenzeichnung), Kopfgelder (Treuhand).

    Geldfluss Bussgeld:  Buerger --RemoveMoney--> [Split.Treasury % -> Stadtkasse] + [Split.Job % -> Kasse des Jobs]
    Geldfluss Kopfgeld:  Job-Kasse --RemoveJobFunds--> Treuhand (Tabelle) --> Jaeger (AddMoney) | Rueckbuchung bei Storno
    Doppelte Auszahlung/Zahlung verhindert ein atomares UPDATE ... WHERE status = 'open' (affectedRows == 1).
]]

local L = Law
local C = Config

L.WantedCache = {}    -- [cid] = hoechste aktive Stufe
L.WarrantCache = {}   -- [cid] = { [id] = { wtype, expires } }

local function now() return os.time() end
local function reasonText(v) local t = RM.V.Text(v, 200) return (t and #t >= 3) and t or nil end
local function autoWantedReason(fineId) return ('Unbezahltes Bussgeld #%d'):format(fineId) end

function L.NotifyLaw(title, message, coords)
    RM.SafeExport('rm_core_bridge', 'Dispatch', 0, { C.Call.Recipients }, {
        title = title, message = message, sprite = C.Call.Sprite,
        coords = coords and { x = coords.x, y = coords.y, z = coords.z } or nil, duration = 60000,
    })
end

---------------------------------------------------------------------------
-- Fahndung
---------------------------------------------------------------------------
function L.RefreshWanted(cid)
    local lvl = MySQL.scalar.await("SELECT MAX(level) FROM rm_law_wanted WHERE cid = ? AND status = 'active'", { cid })
    L.WantedCache[cid] = math.tointeger(tonumber(lvl)) or nil
    return L.WantedCache[cid]
end

function L.AddWanted(cid, name, level, reason, job, byCid)
    level = math.max(1, math.min(level, C.Wanted.MaxLevel))
    local id = MySQL.insert.await('INSERT INTO rm_law_wanted (cid, name, reason, level, job, created_by) VALUES (?, ?, ?, ?, ?, ?)',
        { cid, (name or ''):sub(1, 64), reason, level, job or '', byCid or 'system' })
    L.RefreshWanted(cid)
    return id
end

function L.ClearWanted(cid, byCid, onlyReason)
    if onlyReason then
        MySQL.update.await("UPDATE rm_law_wanted SET status = 'cleared', cleared_by = ?, cleared_at = ? WHERE cid = ? AND status = 'active' AND reason = ?",
            { byCid or 'system', now(), cid, onlyReason })
    else
        MySQL.update.await("UPDATE rm_law_wanted SET status = 'cleared', cleared_by = ?, cleared_at = ? WHERE cid = ? AND status = 'active'",
            { byCid or 'system', now(), cid })
    end
    L.RefreshWanted(cid)
end

L.Callback('wantedSet', function(src, args)
    args = type(args) == 'table' and args or {}
    local cid = L.ValidCid(args.cid)
    local level = RM.V.Int(args.level, 1, C.Wanted.MaxLevel)
    local reason = reasonText(args.reason)
    if not cid or not level or not reason then return false, 'invalid_args' end
    if cid == L.Cid(src) then return false, 'self' end
    local name = L.PersonName(cid)
    if not name then return false, 'unknown_person' end
    local ok, r, sum = L.Use(src, 'law.wanted_set', {})
    if not ok then return false, r end
    local id = L.AddWanted(cid, name, level, reason, sum and sum.job, L.Cid(src))
    L.AddRecord(cid, 'wanted', ('Fahndung Stufe %d: %s'):format(level, reason), { id = id, level = level }, src, sum and sum.job)
    L.NotifyLaw('Fahndung', ('%s (Stufe %d): %s'):format(name, level, reason))
    L.Audit(src, 'wanted_set', { cid = cid, level = level, id = id }, 1)
    return true, { id = id }
end, { rate = 4, window = 10000 })

L.Callback('wantedClear', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    local row = MySQL.single.await("SELECT cid, name FROM rm_law_wanted WHERE id = ? AND status = 'active'", { id })
    if not row then return false, 'not_found' end
    local ok, r, sum = L.Use(src, 'law.wanted_set', {})
    if not ok then return false, r end
    local aff = MySQL.update.await("UPDATE rm_law_wanted SET status = 'cleared', cleared_by = ?, cleared_at = ? WHERE id = ? AND status = 'active'",
        { L.Cid(src), now(), id })
    if (aff or 0) ~= 1 then return false, 'not_found' end
    L.RefreshWanted(row.cid)
    L.AddRecord(row.cid, 'wanted_cleared', ('Fahndung #%d aufgehoben'):format(id), { id = id }, src, sum and sum.job)
    return true
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Bussgelder
---------------------------------------------------------------------------
L.Callback('fineIssue', function(src, args)
    args = type(args) == 'table' and args or {}
    local target, why = L.Target(src, args.target, C.ActionDistance + 2.0)
    if not target then return false, why end
    local amount = RM.V.Int(args.amount, 100, 10000000)
    local reason = reasonText(args.reason)
    if not amount or not reason then return false, 'invalid_args' end
    local tcid = L.Cid(target)
    return RM.WithLock('law:fines:' .. tcid, function()
        local open = MySQL.scalar.await("SELECT COUNT(*) FROM rm_law_fines WHERE cid = ? AND status IN ('open','overdue')", { tcid }) or 0
        if tonumber(open) >= C.Fines.MaxOpenPerPerson then return false, 'too_many_open_fines' end
        local ok, r, sum = L.Use(src, 'law.fine', { target = target, amount = amount })
        if not ok then return false, r end
        local name = L.Name(target)
        local id = MySQL.insert.await([[INSERT INTO rm_law_fines (cid, name, amount, reason, city, job, officer_cid, officer_name, due_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
            tcid, name:sub(1, 64), amount, reason, L.CityOf(src), sum and sum.job or '', L.Cid(src), L.Name(src):sub(1, 64),
            now() + C.Fines.DueDays * 86400,
        })
        if not id then return false, 'db_error' end
        L.AddRecord(tcid, 'fine', ('Bussgeld %s: %s'):format(L.Money(amount), reason), { id = id, amount = amount }, src, sum and sum.job)
        RM.Notify(target, ('Bussgeld ueber %s: %s. Zahlbar binnen %d Tagen im Sheriff-Buero (/%s).')
            :format(L.Money(amount), reason, C.Fines.DueDays, C.Commands.MyFines), 'warning', 10000)
        L.Audit(src, 'fine_issue', { target = target, amount = amount, id = id }, 1)
        return true, { id = id }
    end)
end, { rate = 4, window = 10000 })

L.Callback('finePay', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    if not L.StationNear(src, 'desk', 1.5) then return false, 'not_at_desk' end
    local cid = L.Cid(src)
    return RM.WithLock('law:fine:' .. id, function()
        local f = MySQL.single.await('SELECT id, amount, status, city, job, reason FROM rm_law_fines WHERE id = ? AND cid = ?', { id, cid })
        if not f then return false, 'not_found' end
        if f.status ~= 'open' and f.status ~= 'overdue' then return false, 'fine_closed' end
        local amount = math.tointeger(tonumber(f.amount))
        local okM, bal = RM.Bridge.RemoveMoney(src, amount, 'cash', 'law_fine:' .. id)
        if not okM then return false, bal or 'not_enough_money' end
        local aff = MySQL.update.await("UPDATE rm_law_fines SET status = 'paid', paid_at = ? WHERE id = ? AND status IN ('open','overdue')", { now(), id })
        if (aff or 0) ~= 1 then
            RM.Bridge.AddMoney(src, amount, 'cash', 'law_fine_refund:' .. id)
            return false, 'fine_closed'
        end
        local toTreasury, toJob = LawLogic.SplitFine(amount, C.Fines.Split)
        if toJob > 0 then
            local okJ = f.job ~= '' and RM.SafeExport('rm_job_creator', 'AddJobFunds', false, f.job, toJob, 'law_fine:' .. id)
            if not okJ then toTreasury = toTreasury + toJob end
        end
        if toTreasury > 0 then
            local okT = RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, f.city, toTreasury, 'law_fine', src)
            if not okT then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, 'state', toTreasury, 'law_fine', src) end
        end
        if f.status == 'overdue' then L.ClearWanted(cid, 'system', autoWantedReason(id)) end
        if C.Fines.ReceiptItem then
            RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Fines.ReceiptItem, {
                type = 'fine_receipt', holder_cid = cid, holder = L.Name(src), issuer = 'Sheriff-Buero', issuer_job = f.job,
                data = { fine_id = id, amount = amount, reason = tostring(f.reason):sub(1, 120) },
            }, { label = 'Quittung Bussgeld', description = ('Bussgeld #%d ueber %s bezahlt.'):format(id, L.Money(amount)) })
        end
        L.AddRecord(cid, 'fine_paid', ('Bussgeld #%d bezahlt (%s)'):format(id, L.Money(amount)), { id = id }, nil, f.job)
        L.Audit(src, 'fine_paid', { id = id, amount = amount }, 0)
        return true, { balance = bal }
    end)
end, { rate = 4, window = 10000 })

L.Callback('fineCancel', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    return RM.WithLock('law:fine:' .. id, function()
        local f = MySQL.single.await('SELECT id, cid, amount, status, job FROM rm_law_fines WHERE id = ?', { id })
        if not f then return false, 'not_found' end
        if f.status ~= 'open' and f.status ~= 'overdue' then return false, 'fine_closed' end
        if f.cid == L.Cid(src) then return false, 'self' end
        if f.job ~= '' and not RM.SafeExport('rm_job_creator', 'IsMember', false, src, f.job) then return false, 'wrong_job' end
        -- Wer nur bis X verhaengen darf, darf auch nur bis X erlassen
        local ok, r, sum = L.Use(src, 'law.fine', { amount = math.tointeger(tonumber(f.amount)) })
        if not ok then return false, r end
        local aff = MySQL.update.await("UPDATE rm_law_fines SET status = 'cancelled' WHERE id = ? AND status IN ('open','overdue')", { id })
        if (aff or 0) ~= 1 then return false, 'fine_closed' end
        if f.status == 'overdue' then L.ClearWanted(f.cid, L.Cid(src), autoWantedReason(id)) end
        L.AddRecord(f.cid, 'fine_cancelled', ('Bussgeld #%d erlassen'):format(id), { id = id }, src, sum and sum.job)
        L.Audit(src, 'fine_cancel', { id = id, amount = f.amount }, 1)
        return true
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Haftbefehle
---------------------------------------------------------------------------
function L.HasWarrant(cid, wtype)
    local list = cid and L.WarrantCache[cid]
    if not list then return false end
    local t = now()
    for _, w in pairs(list) do
        if w.expires > t and (not wtype or w.wtype == wtype) then return true end
    end
    return false
end

local function cacheWarrant(cid, id, wtype, expires)
    L.WarrantCache[cid] = L.WarrantCache[cid] or {}
    L.WarrantCache[cid][id] = { wtype = wtype, expires = expires }
end

local function uncacheWarrant(cid, id)
    if L.WarrantCache[cid] then
        L.WarrantCache[cid][id] = nil
        if next(L.WarrantCache[cid]) == nil then L.WarrantCache[cid] = nil end
    end
end

local function issueWarrant(src, d, sum)
    local job = sum and sum.job or ''
    local expires = now() + C.Warrants.ValidDays * 86400
    local id = MySQL.insert.await('INSERT INTO rm_law_warrants (cid, name, wtype, reason, job, issued_by, expires_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { d.cid, d.name:sub(1, 64), d.wtype, d.reason, job, L.Cid(src), expires })
    if not id then return false, 'db_error' end
    local okDoc, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Warrants.Item, {
        type = 'warrant', holder_cid = d.cid, holder = d.name, issuer_cid = L.Cid(src), issuer = L.Name(src), issuer_job = job,
        valid_until = expires, data = { warrant_id = id, wtype = d.wtype, reason = d.reason:sub(1, 120) },
    }, {
        label = d.wtype == 'arrest' and 'Haftbefehl' or 'Durchsuchungsbeschluss',
        description = ('%s gegen %s: %s'):format(d.wtype == 'arrest' and 'Haftbefehl' or 'Durchsuchungsbeschluss', d.name, d.reason),
    })
    if okDoc then MySQL.update.await('UPDATE rm_law_warrants SET serial = ? WHERE id = ?', { serial, id }) end
    cacheWarrant(d.cid, id, d.wtype, expires)
    L.AddRecord(d.cid, 'warrant', ('%s: %s'):format(d.wtype == 'arrest' and 'Haftbefehl' or 'Durchsuchungsbeschluss', d.reason),
        { id = id, wtype = d.wtype, serial = okDoc and serial or nil }, src, job)
    L.NotifyLaw(d.wtype == 'arrest' and 'Haftbefehl' or 'Durchsuchungsbeschluss', ('%s: %s'):format(d.name, d.reason))
    L.Audit(src, 'warrant_issue', { id = id, cid = d.cid, wtype = d.wtype }, 2)
    if not okDoc then RM.Notify(src, 'Haftbefehl eingetragen - Dokument konnte nicht ausgehaendigt werden (Inventar voll?).', 'warning') end
    return true, { id = id }
end

L.SignoffHandlers.warrant = function(s, rsrc, token)
    if not rsrc then
        L.Audit(nil, 'warrant_signoff_lapsed', { cid = s.data.cid }, 1)
        return
    end
    local ok, r, sum = L.Use(rsrc, 'law.warrant_issue', { signoffToken = token })
    if not ok then
        RM.Notify(rsrc, 'Haftbefehl konnte nicht ausgestellt werden: ' .. tostring(r), 'error')
        return
    end
    issueWarrant(rsrc, s.data, sum)
    RM.Notify(rsrc, ('Haftbefehl gegen %s ausgestellt.'):format(s.data.name), 'success', 8000)
end

L.Callback('warrantRequest', function(src, args)
    args = type(args) == 'table' and args or {}
    local cid = L.ValidCid(args.cid)
    local wtype = RM.V.Enum(args.wtype, { 'arrest', 'search' })
    local reason = reasonText(args.reason)
    if not cid or not wtype or not reason then return false, 'invalid_args' end
    if cid == L.Cid(src) then return false, 'self' end
    local name = L.PersonName(cid)
    if not name then return false, 'unknown_person' end
    local d = { cid = cid, name = name, wtype = wtype, reason = reason }
    local ok, r, sum = L.Use(src, 'law.warrant_issue', {})
    if ok then return issueWarrant(src, d, sum) end
    if r ~= 'signoff_required' then return false, r end
    local okR, idOr = L.RequestSignoff(src, 'law.warrant_issue', 'warrant', d,
        ('%s gegen %s: %s'):format(wtype == 'arrest' and 'Haftbefehl' or 'Durchsuchungsbeschluss', name, reason:sub(1, 80)), {})
    if not okR then return false, idOr end
    return false, 'signoff_requested'
end, { rate = 3, window = 15000 })

L.Callback('warrantRevoke', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    local w = MySQL.single.await("SELECT id, cid, serial, job FROM rm_law_warrants WHERE id = ? AND status = 'active'", { id })
    if not w then return false, 'not_found' end
    -- Recht zum Ausstellen genuegt (eine erneute Gegenzeichnung ist fuer die Aufhebung nicht noetig)
    local okHas, r = L.Has(src, 'law.warrant_issue')
    if not okHas and r ~= 'signoff_required' then return false, r or 'no_capability' end
    local aff = MySQL.update.await("UPDATE rm_law_warrants SET status = 'revoked' WHERE id = ? AND status = 'active'", { id })
    if (aff or 0) ~= 1 then return false, 'not_found' end
    uncacheWarrant(w.cid, id)
    if w.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, w.serial, 'Haftbefehl aufgehoben', src) end
    L.AddRecord(w.cid, 'warrant_revoked', ('Haftbefehl #%d aufgehoben'):format(id), { id = id }, src, w.job)
    L.Audit(src, 'warrant_revoke', { id = id }, 1)
    return true
end, { rate = 4, window = 10000 })

--- Bei Festnahme: offene Haftbefehle gelten als vollstreckt
function L.ExecuteWarrants(cid, bySrc)
    local rows = MySQL.query.await("SELECT id, serial FROM rm_law_warrants WHERE cid = ? AND status = 'active' AND wtype = 'arrest'", { cid }) or {}
    for _, w in ipairs(rows) do
        MySQL.update.await("UPDATE rm_law_warrants SET status = 'executed' WHERE id = ? AND status = 'active'", { w.id })
        uncacheWarrant(cid, w.id)
        if w.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, w.serial, 'vollstreckt', bySrc) end
    end
    return #rows
end

---------------------------------------------------------------------------
-- Kopfgelder
---------------------------------------------------------------------------
L.Callback('bountyPost', function(src, args)
    args = type(args) == 'table' and args or {}
    local cid = L.ValidCid(args.cid)
    local amount = RM.V.Int(args.amount, C.Bounty.MinAmount, 100000000)
    local reason = reasonText(args.reason)
    if not cid or not amount or not reason then return false, 'invalid_args' end
    if cid == L.Cid(src) then return false, 'self' end
    local name = L.PersonName(cid)
    if not name then return false, 'unknown_person' end
    local ok, r, sum = L.Use(src, 'law.bounty_post', { amount = amount })
    if not ok then return false, r end
    local job = sum and sum.job
    if not job then return false, 'no_job' end
    local okF, fWhy = RM.Jobs.RemoveJobFunds(job, amount, 'bounty_escrow')
    if not okF then return false, fWhy or 'insufficient_job_funds' end
    local id = MySQL.insert.await('INSERT INTO rm_law_bounties (cid, name, amount, reason, job, posted_by) VALUES (?, ?, ?, ?, ?, ?)',
        { cid, name:sub(1, 64), amount, reason, job, L.Cid(src) })
    if not id then
        RM.Jobs.AddJobFunds(job, amount, 'bounty_escrow_rollback')
        return false, 'db_error'
    end
    RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Bounty.PosterItem, {
        type = 'wanted_poster', holder_cid = cid, holder = name, issuer_cid = L.Cid(src), issuer = L.Name(src), issuer_job = job,
        data = { bounty_id = id, amount = amount, reason = reason:sub(1, 120) },
    }, { label = 'Steckbrief: ' .. name, description = ('Gesucht: %s - Belohnung %s. %s'):format(name, L.Money(amount), reason) })
    L.AddRecord(cid, 'bounty', ('Kopfgeld %s: %s'):format(L.Money(amount), reason), { id = id, amount = amount }, src, job)
    L.NotifyLaw('Kopfgeld ausgesetzt', ('%s - %s'):format(name, L.Money(amount)))
    L.Audit(src, 'bounty_post', { id = id, cid = cid, amount = amount, job = job }, 2)
    return true, { id = id }
end, { rate = 3, window = 15000 })

L.Callback('bountyCancel', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    return RM.WithLock('law:bounty:' .. id, function()
        local b = MySQL.single.await("SELECT id, cid, amount, job FROM rm_law_bounties WHERE id = ? AND status = 'open'", { id })
        if not b then return false, 'not_found' end
        if not RM.SafeExport('rm_job_creator', 'IsMember', false, src, b.job) then return false, 'wrong_job' end
        local amount = math.tointeger(tonumber(b.amount))
        local ok, r = L.Use(src, 'law.bounty_post', { amount = amount })
        if not ok then return false, r end
        local aff = MySQL.update.await("UPDATE rm_law_bounties SET status = 'cancelled', closed_at = ? WHERE id = ? AND status = 'open'", { now(), id })
        if (aff or 0) ~= 1 then return false, 'not_found' end
        RM.Jobs.AddJobFunds(b.job, amount, 'bounty_refund:' .. id)
        L.AddRecord(b.cid, 'bounty_cancelled', ('Kopfgeld #%d zurueckgezogen'):format(id), { id = id }, src, b.job)
        L.Audit(src, 'bounty_cancel', { id = id, amount = amount }, 1)
        return true
    end)
end, { rate = 4, window = 10000 })

--- Ablieferung an der Dienststelle: Jaeger bringt das gefesselte (oder - falls erlaubt - tote) Ziel.
L.Callback('bountyHandover', function(src, targetArg)
    local stationId, st = L.StationNear(src, 'handover', 2.0)
    if not stationId then return false, 'not_at_handover' end
    local target, why = L.Target(src, targetArg, C.ActionDistance + 1.5)
    if not target then return false, why end
    local hunterCid, tcid = L.Cid(src), L.Cid(target)
    local lic = RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src)
    if lic and lic == RM.SafeExport('rm_core_bridge', 'GetLicense', nil, target) then
        L.Audit(src, 'bounty_self_handover', { target = target }, 3)
        return false, 'same_account'
    end
    local capUsed
    for _, cap in ipairs(C.Bounty.HunterCaps) do
        if L.Has(src, cap, { target = target }) then capUsed = cap break end
    end
    if not capUsed then return false, 'no_capability' end
    local alive = not (RM.SafeExport('rm_core_bridge', 'IsDead', false, target) == true)
    if alive and not L.IsCuffed(target) then return false, 'target_not_restrained' end
    if not alive and not C.Bounty.AllowDead then return false, 'alive_required' end
    return RM.WithLock('law:bounty_target:' .. tcid, function()
        local rows = MySQL.query.await("SELECT id, amount, job, posted_by FROM rm_law_bounties WHERE cid = ? AND status = 'open'", { tcid }) or {}
        local claimable = {}
        for _, b in ipairs(rows) do
            if b.posted_by ~= hunterCid then claimable[#claimable + 1] = b end
        end
        if #claimable == 0 then return false, 'no_bounty' end
        local ok, r = L.Use(src, capUsed, { target = target })
        if not ok then return false, r end
        -- Bezahlt werden nur lizenzierte Jaeger (PaidCaps) und nie Mitglieder des ausschreibenden Jobs:
        -- sonst koennte Job-Geld ueber "Kopfgelder" an Kollegen ausgezahlt werden.
        local paidHunter = false
        for _, cap in ipairs(C.Bounty.PaidCaps) do
            if cap == capUsed or L.Has(src, cap, { target = target }) then paidHunter = true break end
        end
        local payout, claimed, refunded, refunds = 0, {}, 0, {}
        for _, b in ipairs(claimable) do
            local aff = MySQL.update.await("UPDATE rm_law_bounties SET status = 'claimed', claimed_by = ?, closed_at = ? WHERE id = ? AND status = 'open'",
                { hunterCid, now(), b.id })
            if (aff or 0) == 1 then
                local amount = math.tointeger(tonumber(b.amount))
                local pay = 0
                if paidHunter and not RM.SafeExport('rm_job_creator', 'IsMember', false, src, b.job) then
                    pay = LawLogic.BountyPayout(amount, alive, C.Bounty) or 0
                end
                if pay < amount then
                    RM.Jobs.AddJobFunds(b.job, amount - pay, 'bounty_remainder:' .. b.id)
                    refunded = refunded + (amount - pay)
                    refunds[#refunds + 1] = { job = b.job, amount = amount - pay, id = b.id }
                end
                payout = payout + pay
                claimed[#claimed + 1] = b.id
            end
        end
        if #claimed == 0 then return false, 'no_bounty' end
        local okM = payout == 0 or RM.Bridge.AddMoney(src, payout, 'cash', 'bounty_claim')
        if not okM then
            -- Gutschrift fehlgeschlagen -> Kopfgelder wieder oeffnen (nichts geht verloren)
            for _, bid in ipairs(claimed) do
                MySQL.update.await("UPDATE rm_law_bounties SET status = 'open', claimed_by = '', closed_at = 0 WHERE id = ? AND status = 'claimed'", { bid })
            end
            -- Bereits zurueckgebuchte Restbetraege wieder in die Treuhand nehmen
            for _, rf in ipairs(refunds) do
                RM.Jobs.RemoveJobFunds(rf.job, rf.amount, 'bounty_remainder_rollback:' .. rf.id)
            end
            return false, 'payout_failed'
        end
        L.AddRecord(tcid, 'bounty_claimed', ('Von Kopfgeldjaeger %s abgeliefert (%s)'):format(L.Name(src), alive and 'lebend' or 'tot'),
            { bounties = claimed, payout = payout }, src, nil)
        L.NotifyLaw('Gefangener abgeliefert', ('%s wurde in %s abgeliefert.'):format(L.Name(target), st.label), st.handover)
        L.Audit(src, 'bounty_claim', { target = target, bounties = claimed, payout = payout, alive = alive }, 2)
        return true, { payout = payout, count = #claimed, refunded = refunded }
    end)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Wartung: ueberfaellige Bussgelder, abgelaufene Haftbefehle
---------------------------------------------------------------------------
local function maintenance()
    local t = now()
    local overdue = MySQL.query.await("SELECT id, cid, name, job FROM rm_law_fines WHERE status = 'open' AND due_at < ? LIMIT 200", { t }) or {}
    for _, f in ipairs(overdue) do
        local aff = MySQL.update.await("UPDATE rm_law_fines SET status = 'overdue' WHERE id = ? AND status = 'open'", { f.id })
        if (aff or 0) == 1 then
            L.AddRecord(f.cid, 'fine_overdue', ('Bussgeld #%d ueberfaellig'):format(f.id), { id = f.id }, nil, f.job)
            if C.Fines.OverdueWanted then L.AddWanted(f.cid, f.name, 1, autoWantedReason(f.id), f.job, 'system') end
            local s = L.SrcOf(f.cid)
            if s then RM.Notify(s, ('Dein Bussgeld #%d ist ueberfaellig - du wirst gesucht.'):format(f.id), 'error', 10000) end
        end
    end
    local expired = MySQL.query.await("SELECT id, cid, serial FROM rm_law_warrants WHERE status = 'active' AND expires_at < ? LIMIT 200", { t }) or {}
    for _, w in ipairs(expired) do
        MySQL.update.await("UPDATE rm_law_warrants SET status = 'expired' WHERE id = ? AND status = 'active'", { w.id })
        uncacheWarrant(w.cid, w.id)
    end
end

L.On('ready', function()
    for _, w in ipairs(MySQL.query.await("SELECT id, cid, wtype, expires_at FROM rm_law_warrants WHERE status = 'active'") or {}) do
        cacheWarrant(w.cid, w.id, w.wtype, tonumber(w.expires_at))
    end
    for _, r in ipairs(MySQL.query.await("SELECT cid, MAX(level) AS lvl FROM rm_law_wanted WHERE status = 'active' GROUP BY cid") or {}) do
        L.WantedCache[r.cid] = math.tointeger(tonumber(r.lvl))
    end
    CreateThread(function()
        while true do
            local ok, err = pcall(maintenance)
            if not ok then RM.Log('ERROR', 'rm_law Wartung: %s', tostring(err)) end
            Wait(5 * 60000)
        end
    end)
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
exports('GetWantedLevel', function(cid) return L.WantedCache[tostring(cid)] or 0 end)
exports('HasActiveWarrant', function(cid, wtype) return L.HasWarrant(tostring(cid), wtype) end)
exports('GetOpenFinesTotal', function(cid)
    return math.tointeger(tonumber(MySQL.scalar.await("SELECT COALESCE(SUM(amount),0) FROM rm_law_fines WHERE cid = ? AND status IN ('open','overdue')", { tostring(cid) }))) or 0
end)

---------------------------------------------------------------------------
-- Exports fuer Teil 5 (rm_justice_crime, rm_aliases, rm_laundering, rm_ballistics, rm_smuggler_tunnels)
-- Nur serverseitig aufrufbar; Pruefung von Rechten und Grenzen liegt beim aufrufenden Modul.
---------------------------------------------------------------------------
local function invoker() return GetInvokingResource() or 'rm_law' end

--- Bussgeld ohne anwesenden Beamten (Urteil, Betriebspruefung). Gleiche Zahlungswege wie /bussgeld.
exports('IssueFine', function(cid, amount, reason, job, city)
    cid = L.ValidCid(cid)
    amount = RM.V.Int(amount, 100, 10000000)
    reason = reasonText(reason)
    if not cid or not amount or not reason then return false, 'invalid_args' end
    job = RM.V.Key(job, 64) or ''
    city = RM.V.Key(city, 32) or 'state'
    return RM.WithLock('law:fines:' .. cid, function()
        local open = MySQL.scalar.await("SELECT COUNT(*) FROM rm_law_fines WHERE cid = ? AND status IN ('open','overdue')", { cid }) or 0
        if tonumber(open) >= C.Fines.MaxOpenPerPerson then return false, 'too_many_open_fines' end
        local name = L.PersonName(cid) or ''
        local id = MySQL.insert.await([[INSERT INTO rm_law_fines (cid, name, amount, reason, city, job, officer_cid, officer_name, due_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], { cid, tostring(name):sub(1, 64), amount, reason, city, job, invoker(), 'Gericht', now() + C.Fines.DueDays * 86400 })
        if not id then return false, 'db_error' end
        L.AddRecord(cid, 'fine', ('Bussgeld %s: %s'):format(L.Money(amount), reason), { id = id, amount = amount, by = invoker() }, nil, job)
        local src = L.SrcOf(cid)
        if src then
            RM.Notify(src, ('Bussgeld ueber %s: %s. Zahlbar binnen %d Tagen im Sheriff-Buero (/%s).')
                :format(L.Money(amount), reason, C.Fines.DueDays, C.Commands.MyFines), 'warning', 10000)
        end
        L.Audit(src, 'fine_issue_ext', { cid = cid, amount = amount, id = id, by = invoker() }, 1)
        return true, id
    end)
end)

exports('Imprison', function(cid, minutes, reason, station)
    cid = L.ValidCid(cid)
    if not cid then return false, 'invalid_args' end
    return RM.WithLock('law:jail:' .. cid, L.Imprison, cid, minutes, reason, invoker(), station)
end)
exports('IsJailed', function(cid)
    cid = L.ValidCid(cid)
    return cid ~= nil and L.IsJailed(cid)
end)
exports('ReleaseFromJail', function(cid, why)
    cid = L.ValidCid(cid)
    if not cid then return false, 'invalid_args' end
    if not L.IsJailed(cid) then return false, 'not_jailed' end
    return RM.WithLock('law:jail:' .. cid, L.Release, cid, nil, RM.V.Key(why, 24) or 'early')
end)
exports('AddWanted', function(cid, level, reason, job)
    cid = L.ValidCid(cid)
    level = RM.V.Int(level, 1, C.Wanted.MaxLevel)
    reason = reasonText(reason)
    if not cid or not level or not reason then return false, 'invalid_args' end
    local id = L.AddWanted(cid, L.PersonName(cid) or '', level, reason, RM.V.Key(job, 64) or '', invoker())
    return id ~= nil, id
end)
exports('ClearWanted', function(cid, reason)
    cid = L.ValidCid(cid)
    if not cid then return false end
    L.ClearWanted(cid, invoker(), reasonText(reason))
    return true
end)
--- Steht src in einer Dienststelle? Rueckgabe: Schluessel der Dienststelle oder nil
exports('InStation', function(src, radius)
    src = tonumber(src)
    if not src or not GetPlayerName(src) then return nil end
    return L.InStation(src, math.max(2.0, math.min(40.0, tonumber(radius) or 12.0)))
end)
exports('NotifyLaw', function(title, message, coords)
    L.NotifyLaw(RM.V.Text(title, 64) or 'Meldung', RM.V.Text(message, 240) or '', coords and RM.V.Vec3(coords) or nil)
    return true
end)
