--[[
    rm_doctor :: server/care.lua
    Untersuchung (Zustimmung), Behandlung/Operation, Wiederbelebung, NPC-Arzt, Selbstversorgung (ox usingItem).
    Ablauf jeder Behandlung:
      Abstand + Sitzung -> Plan (serverseitig) -> Material vorhanden? -> UseCapability (Quote, Skill-Check)
      -> getaktete Behandlung (Abbruch bei Bewegung) -> Lock je Patient -> Material verbrauchen (Rueckbuchung)
      -> Verletzung atomar heilen -> Lebenspunkte ueber die Bridge.
]]

local D = Doctor
local C = Config

local function itemLabels(list)
    local out = {}
    for _, i in ipairs(list) do out[#out + 1] = D.ItemLabel(i) end
    return out
end

--- Material verbrauchen; bei Fehler bereits Entnommenes zurueckbuchen. Rueckgabe: true, taken | false, item
local function consume(src, items, reason)
    local taken = {}
    for _, it in ipairs(items or {}) do
        local ok = RM.SafeExport('rm_core_bridge', 'RemoveItem', false, src, it[1], it[2], nil, nil, reason)
        if not ok then
            for _, t in ipairs(taken) do RM.SafeExport('rm_core_bridge', 'AddItem', false, src, t[1], t[2], nil, nil, reason .. '_refund') end
            return false, it[1]
        end
        taken[#taken + 1] = it
    end
    return true, taken
end

local function refund(src, taken, reason)
    for _, t in ipairs(taken or {}) do RM.SafeExport('rm_core_bridge', 'AddItem', false, src, t[1], t[2], nil, nil, reason) end
end

local function haveFn(src)
    return function(item, n) return D.HasItem(src, item, n) end
end

local function healthOf(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local ok, h = pcall(GetEntityHealth, ped)
    local okM, m = pcall(GetEntityMaxHealth, ped)
    return ok and h or nil, okM and m or nil
end

---------------------------------------------------------------------------
-- Untersuchung (Krankenblatt) - oeffnet die Behandlungs-Sitzung
---------------------------------------------------------------------------
local function planView(src, inj, inClinic)
    local plan, why = DoctorLogic.Plan(inj.kind, inj.severity, C.Treatments)
    local v = {
        id = inj.id, kind = inj.kind, severity = inj.severity, bone = inj.bone, created = inj.created,
        label = C.Injury.Labels[inj.kind] or inj.kind, sevLabel = C.Injury.SeverityLabels[inj.severity] or '',
    }
    if not plan then
        v.blocked = why
        return v
    end
    local items = {}
    for _, it in ipairs(plan.items or {}) do items[#items + 1] = ('%dx %s'):format(it[2], D.ItemLabel(it[1])) end
    v.surgery = plan.cap == 'medical.surgery'
    v.seconds = plan.seconds
    v.items = items
    v.tools = itemLabels(plan.tools or {})
    v.missing = itemLabels(DoctorLogic.Missing(plan, haveFn(src)))
    v.clinic = plan.clinic == true
    local ok, r = D.Has(src, plan.cap)
    if not ok then v.blocked = r or 'no_capability'
    elseif plan.clinic and not inClinic then v.blocked = 'clinic_required'
    elseif #v.missing > 0 then v.blocked = 'missing_items' end
    return v
end

local function capFlags(src)
    local function hasOrSignoff(cap)
        local ok, r = D.Has(src, cap)
        return ok == true or r == 'signoff_required'
    end
    return {
        revive = D.Has(src, 'medical.revive') == true,
        prescribe = D.Has(src, 'medical.prescribe') == true,
        certificate = D.Has(src, 'medical.inspect') == true,
        deathCertificate = D.Has(src, 'medical.death_certificate') == true,
        autopsy = D.Has(src, 'medical.autopsy') == true,
        quarantine = hasOrSignoff('medical.quarantine'),
        bill = D.Has(src, 'medical.treat') == true,
    }
end

--- Krankenblatt-Daten (nur mit Sitzung)
function D.ChartData(src, target)
    local tcid = D.Cid(target)
    local inClinic = D.InClinic(src) ~= nil
    local injuries = {}
    for _, inj in ipairs(D.GetInjuries(tcid)) do injuries[#injuries + 1] = planView(src, inj, inClinic) end
    local h, maxH = healthOf(target)
    local records = MySQL.query.await([[SELECT kind, summary, doctor_name, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_doctor_records WHERE cid = ? ORDER BY id DESC LIMIT 12]], { tcid }) or {}
    local rx = {}
    for _, d in ipairs(RM.SafeExport('rm_core_bridge', 'ListDocuments', {}, tcid, C.Prescription.Type, 8) or {}) do
        rx[#rx + 1] = { serial = d.serial, item = D.ItemLabel(d.data and d.data.item or '?'), qty = d.data and d.data.qty or 1,
            status = d.status, valid_until = tonumber(d.valid_until) or 0 }
    end
    local rxItems = {}
    for item, max in pairs(C.Prescription.Items) do rxItems[#rxItems + 1] = { value = item, label = D.ItemLabel(item), max = max } end
    table.sort(rxItems, function(a, b) return a.label < b.label end)
    local q = D.Quarantine[tcid]
    return {
        target = target, name = D.Name(target), dead = D.IsDead(target), inClinic = inClinic,
        health = h, maxHealth = maxH, injuries = injuries, records = records, prescriptions = rx, rxItems = rxItems,
        quarantine = q and { remaining = q.remaining, reason = q.reason } or nil,
        flags = capFlags(src), bills = { min = C.Bills.Min, max = C.Bills.Max },
        maxQuarantine = C.Quarantine.MaxMinutes,
    }
end

D.Callback('chart', function(src, targetArg)
    local target, why = D.Target(src, targetArg)
    if not target then return false, why end
    if not D.HasAny(src, { 'medical.treat', 'medical.inspect', 'medical.autopsy' }) then return false, 'no_capability' end
    local tcid = D.Cid(target)
    if not tcid then return false, 'target_not_loaded' end
    if not D.HasSession(src, target) then
        if not RM.Cooldown(target, 'doctor_consent', 8000) then return false, 'consent_pending' end
        RM.Notify(src, 'Du bittest um Erlaubnis zur Untersuchung ...', 'info', 4000)
        local yes = D.AskConsent(target, src, 'Untersuchung und Behandlung')
        if not RM.ArePlayersNear(src, target, C.ActionDistance + 1.0) then return false, 'too_far' end
        if not yes then return false, 'consent_denied' end
        D.OpenSession(D.Cid(src), tcid)
        D.Audit(src, 'examine', { target = target }, 0)
    end
    return true, D.ChartData(src, target)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Behandlung einer Verletzung
---------------------------------------------------------------------------
D.Callback('treat', function(src, targetArg, injuryArg)
    local target, why = D.Target(src, targetArg)
    if not target then return false, why end
    local tcid = D.Cid(target)
    local injuryId = RM.V.Int(injuryArg, 1)
    if not tcid or not injuryId then return false, 'invalid_args' end
    if not D.HasSession(src, target) then return false, 'consent_required' end
    local inj = D.FindInjury(tcid, injuryId)
    if not inj then return false, 'injury_not_found' end
    local plan, pWhy = DoctorLogic.Plan(inj.kind, inj.severity, C.Treatments)
    if not plan then return false, pWhy end
    if plan.clinic and not D.InClinic(src) then return false, 'clinic_required' end
    local okHas, hWhy = D.Has(src, plan.cap, { target = target })
    if not okHas then return false, hWhy end
    local missing = DoctorLogic.Missing(plan, haveFn(src))
    if #missing > 0 then return false, 'missing_items', itemLabels(missing) end
    if D.Busy[src] or D.Busy[target] then return false, 'busy' end

    -- Quote, Mentor, Skill-Check (Operation) - erst danach beginnt die Behandlung
    local okUse, uWhy, sum = D.Use(src, plan.cap, { target = target })
    if not okUse then return false, uWhy end

    local label = ('%s (%s) behandeln'):format(C.Injury.Labels[inj.kind] or inj.kind, C.Injury.SeverityLabels[inj.severity] or '')
    local okT, tWhy = D.Timed(src, target, plan.seconds, label, plan.cap == 'medical.surgery' and 'surgery' or 'treat')
    if not okT then return false, tWhy end

    return RM.WithLock('doctor:p:' .. tcid, function()
        if not D.FindInjury(tcid, injuryId) then return false, 'injury_not_found' end
        if #DoctorLogic.Missing(plan, haveFn(src)) > 0 then return false, 'missing_items' end
        local okC, taken = consume(src, plan.items, 'doctor_treat')
        if not okC then return false, 'missing_items', { D.ItemLabel(taken) } end
        if not D.HealInjury(tcid, injuryId, D.Cid(src)) then
            refund(src, taken, 'doctor_treat_refund')
            return false, 'injury_not_found'
        end
        if plan.heal and plan.heal > 0 and not D.IsDead(target) then
            RM.SafeExport('rm_core_bridge', 'Heal', false, target, plan.heal)
        end
        local job = D.JobOf(src, sum)
        D.AddRecord(tcid, plan.cap == 'medical.surgery' and 'surgery' or 'treatment',
            ('%s (%s) versorgt'):format(C.Injury.Labels[inj.kind] or inj.kind, C.Injury.SeverityLabels[inj.severity] or ''),
            { injury = injuryId, kind = inj.kind, severity = inj.severity }, src, job)
        D.Audit(src, 'treat', { target = target, injury = injuryId, kind = inj.kind, severity = inj.severity, cap = plan.cap }, 0)
        RM.Notify(target, ('%s hat deine %s versorgt.'):format(D.Name(src), C.Injury.Labels[inj.kind] or 'Verletzung'), 'success')
        return true, D.ChartData(src, target)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Wiederbelebung
---------------------------------------------------------------------------
D.Callback('revive', function(src, targetArg)
    local target, why = D.Target(src, targetArg)
    if not target then return false, why end
    if not D.IsDead(target) then return false, 'target_alive' end
    local tcid = D.Cid(target)
    local R = C.Revive
    local okHas, hWhy = D.Has(src, 'medical.revive', { target = target })
    if not okHas then return false, hWhy end
    local plan = { items = { { R.Item, 1 } }, tools = R.Tool and { R.Tool } or {} }
    local missing = DoctorLogic.Missing(plan, haveFn(src))
    if #missing > 0 then return false, 'missing_items', itemLabels(missing) end
    if D.Busy[src] or D.Busy[target] then return false, 'busy' end
    local okUse, uWhy, sum = D.Use(src, 'medical.revive', { target = target })
    if not okUse then return false, uWhy end
    local okT, tWhy = D.Timed(src, target, R.Seconds, 'Wiederbelebung', 'revive')
    if not okT then return false, tWhy end
    return RM.WithLock('doctor:p:' .. tcid, function()
        if not D.IsDead(target) then return false, 'target_alive' end
        local okC, taken = consume(src, plan.items, 'doctor_revive')
        if not okC then return false, 'missing_items', { D.ItemLabel(taken) } end
        local okR = RM.SafeExport('rm_core_bridge', 'Revive', false, target, { reason = 'doctor_revive' })
        if not okR then
            refund(src, taken, 'doctor_revive_refund')
            return false, 'revive_failed'
        end
        if (R.Heal or 0) > 0 then SetTimeout(1500, function() RM.SafeExport('rm_core_bridge', 'Heal', false, target, R.Heal) end) end
        D.AddRecord(tcid, 'revive', 'Wiederbelebt', {}, src, D.JobOf(src, sum))
        D.Audit(src, 'revive', { target = target }, 1)
        RM.Notify(target, ('%s hat dich wiederbelebt.'):format(D.Name(src)), 'success')
        return true
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- NPC-Arzt am Schalter (nur wenn kein Mediziner im Dienst ist; Gebuehr -> Stadtkasse)
---------------------------------------------------------------------------
local function npcCheck(src)
    local N = C.NpcDoctor
    if not N.Enabled then return nil, 'npc_disabled' end
    local id, cl = D.ClinicPoint(src, 'desk')
    if not id then return nil, 'not_at_desk' end
    if D.IsDead(src) then return nil, 'target_dead' end
    if N.OnlyIfNoneOnDuty then
        -- Nur Mediziner zaehlen, die tatsaechlich behandeln duerfen (Gerichtsmedizin/Inspektion nicht)
        for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, C.MedicalRecipients) or {}) do
            if p.source ~= src and D.Has(p.source, 'medical.treat') then return nil, 'doctors_available' end
        end
    end
    local cid = D.Cid(src)
    local list = D.GetInjuries(cid)
    local h, maxH = healthOf(src)
    if #list == 0 and (not h or not maxH or h >= maxH) then return nil, 'nothing_to_treat' end
    return { id = id, clinic = cl, cid = cid, fee = DoctorLogic.NpcFee(list, N), count = #list }
end

D.Callback('npcQuote', function(src)
    local q, why = npcCheck(src)
    if not q then return false, why end
    return true, { fee = q.fee, injuries = q.count, clinic = q.clinic.label }
end, { rate = 6, window = 10000 })

D.Callback('npcTreat', function(src, expectedFee)
    local q, why = npcCheck(src)
    if not q then return false, why end
    if RM.V.Int(expectedFee, 0) ~= q.fee then return false, 'price_changed', q.fee end
    local okCd = RM.Cooldown(src, 'doctor_npc', C.NpcDoctor.Cooldown)
    if not okCd then return false, 'cooldown' end
    local okT, tWhy = D.Timed(src, nil, C.NpcDoctor.Seconds, 'Der Arzt versorgt dich', 'patient')
    if not okT then
        RM.ResetCooldown(src, 'doctor_npc')
        return false, tWhy
    end
    return RM.WithLock('doctor:p:' .. q.cid, function()
        local okM, balOrWhy = RM.SafeExport('rm_core_bridge', 'RemoveMoney', false, src, q.fee, 'cash', 'doctor_npc')
        if not okM then
            RM.ResetCooldown(src, 'doctor_npc')
            return false, balOrWhy == 'insufficient_funds' and 'insufficient_funds' or 'payment_failed'
        end
        D.HealAll(q.cid, 'npc')
        RM.SafeExport('rm_core_bridge', 'Heal', false, src, nil)
        local okT2 = RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, q.clinic.city or 'state', q.fee, 'doctor_npc', src)
        if not okT2 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, 'state', q.fee, 'doctor_npc', src) end
        D.AddRecord(q.cid, 'npc_treatment', ('Behandlung am Schalter (%s)'):format(D.Money(q.fee)), { clinic = q.id }, nil, '')
        D.Audit(src, 'npc_treat', { clinic = q.id, fee = q.fee, injuries = q.count }, 0)
        return true, { fee = q.fee, balance = balOrWhy }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Selbstversorgung: ox_inventory "usingItem" (Post-Event nur bei tatsaechlich benutztem Item)
---------------------------------------------------------------------------
local selfCareHandlers = {}

local function registerSelfCare()
    if not RM.IsStarted('ox_inventory') then return end
    local filter = {}
    for item in pairs(C.SelfCare) do filter[item] = true end
    if next(filter) == nil then return end
    local ok, hookId = pcall(function()
        return exports.ox_inventory:registerHook('usingItem', function() end, { itemFilter = filter })
    end)
    if not ok or not hookId then
        RM.Log('WARN', 'rm_doctor: usingItem-Hook konnte nicht registriert werden.')
        return
    end
    -- ox vergibt nach einem Neustart dieselben IDs: Handler nur einmal anmelden (sonst doppelte Heilung)
    if selfCareHandlers[hookId] then return end
    selfCareHandlers[hookId] = true
    AddEventHandler(hookId, function(success, payload)
        if not success or type(payload) ~= 'table' then return end
        local src = tonumber(payload.source)
        local item = type(payload.item) == 'table' and payload.item.name or nil
        if not src or type(item) ~= 'string' or not C.SelfCare[item] then return end
        local cid = D.Cid(src)
        if not cid then return end
        RM.WithLock('doctor:p:' .. cid, function()
            local id = DoctorLogic.SelfCareTarget(item, D.GetInjuries(cid), C.SelfCare)
            if not id then return end
            local inj = D.FindInjury(cid, id)
            if inj and D.HealInjury(cid, id, 'self:' .. item) then
                RM.Notify(src, ('%s (%s) selbst versorgt.'):format(C.Injury.Labels[inj.kind] or inj.kind,
                    C.Injury.SeverityLabels[inj.severity] or ''), 'success')
                D.AddRecord(cid, 'self_care', ('Selbstversorgung mit %s'):format(D.ItemLabel(item)), { injury = id }, nil, '')
            end
        end)
    end)
end

D.On('ready', registerSelfCare)

AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and D.Ready then SetTimeout(1500, registerSelfCare) end
end)

---------------------------------------------------------------------------
-- Praxis-Lager (ox Stash, Zugriff: job.storage des Praxis-Jobs)
---------------------------------------------------------------------------
D.On('ready', function()
    for id, cl in pairs(C.Clinics) do
        if cl.storage then
            local ok, why = RM.SafeExport('rm_core_bridge', 'RegisterStash', false, 'doctor_storage_' .. id, {
                label = (cl.label .. ' - Lager'):sub(1, 48), slots = 60, maxWeight = 300000,
                coords = cl.storage, radius = 2.5, job = cl.job, cap = 'job.storage',
            })
            if not ok then RM.Log('WARN', 'rm_doctor: Lager %s nicht registriert (%s).', id, tostring(why)) end
        end
    end
end)
