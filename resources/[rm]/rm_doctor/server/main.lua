--[[
    rm_doctor :: server/main.lua
    Kern: Zustand, Hilfen, Verletzungen, Sterbe-Register, Lebenszyklus, Exports.

    Grundsaetze:
      * Rechte NUR ueber Capabilities des Job-Creators (medical.*), nie ueber Job-Namen.
      * Verletzungen liegen in der Datenbank (kein "Ausloggen statt Arzt"); der Client meldet nur Hinweise,
        der Server begrenzt, prueft auf Plausibilitaet und entscheidet.
      * Behandlungen laufen serverseitig getaktet (Abstand wird waehrend der Behandlung laufend geprueft),
        Material wird erst am Ende verbraucht (mit Rueckbuchung bei Fehlern).
      * Todesursache ermittelt der Server (Natives der Todesursache), der Client-Hinweis ist nur Rueckfall.
]]

Doctor = {
    Ready = false,
    Injuries = {},       -- [cid] = { { id, kind, severity, bone, source, created } }
    Sessions = {},       -- [doctorCid] = { [patientCid] = expires }   (Zustimmung nach Untersuchung)
    Busy = {},           -- [src] = { cancelled = bool }               (laufende Behandlung)
    Quarantine = {},     -- [cid] = { src, clinic, remaining, reason, lastSave }
    Approvals = {},      -- [cid] = { [cap .. ':' .. targetCid] = { token, expires } }
    Signoffs = {},       -- [signoffId] = { kind, cap, requesterCid, data }
    SignoffHandlers = {},
    WeaponNames = {},    -- [hash] = 'WEAPON_*'
    Hooks = { loaded = {}, dropped = {}, ready = {}, tick = {} },
}
local D = Doctor
local C = Config

function D.On(event, fn) table.insert(D.Hooks[event], fn) end
local function runHooks(event, ...)
    for _, fn in ipairs(D.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_doctor Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Allgemeine Hilfen
---------------------------------------------------------------------------
function D.Audit(src, action, data, sev) RM.Audit(src, 'doctor', action, data, sev or 0) end
function D.Cid(src) return src and RM.GetCid(src) or nil end
function D.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function D.SrcOf(cid)
    if type(cid) ~= 'string' then return nil end
    return RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid)
end
function D.Money(c) return RM.FormatMoney(c) end
function D.IsDead(src) return RM.SafeExport('rm_core_bridge', 'IsDead', false, src) == true end
function D.HasItem(src, item, n) return RM.SafeExport('rm_core_bridge', 'HasItem', false, src, item, n or 1) == true end
function D.ItemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return type(d) == 'table' and d.label or item
end
function D.SetState(src, key, value) return RM.SafeExport('rm_core_bridge', 'SetPlayerState', false, src, key, value) end

--- Ziel pruefen: geladen, nicht man selbst, in Reichweite
function D.Target(src, target, maxDist)
    target = RM.V.ServerId(target)
    if not target then return nil, 'invalid_target' end
    if target == src then return nil, 'self' end
    if not RM.IsPlayerLoaded(target) then return nil, 'target_not_loaded' end
    if not RM.ArePlayersNear(src, target, maxDist or (C.ActionDistance + 0.5)) then return nil, 'too_far' end
    return target
end

function D.ValidCid(cid) return RM.V.Str(cid, 64, '^[%w_%-:%.]+$') end

--- Patientenakte
function D.AddRecord(cid, kind, summary, data, doctorSrc, job)
    if type(cid) ~= 'string' then return end
    MySQL.insert('INSERT INTO rm_doctor_records (cid, kind, summary, data, doctor_cid, doctor_name, job) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        cid, tostring(kind):sub(1, 24), RM.V.Text(summary, 255) or '', RM.JsonEncode(data or {}),
        doctorSrc and (D.Cid(doctorSrc) or '') or '', doctorSrc and D.Name(doctorSrc):sub(1, 64) or 'System', job or '',
    })
end

---------------------------------------------------------------------------
-- Rechte
---------------------------------------------------------------------------
function D.Has(src, cap, ctx)
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
end

function D.HasAny(src, caps, ctx)
    for _, c in ipairs(caps) do
        if D.Has(src, c, ctx) then return true, c end
    end
    return false
end

function D.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

--- Job, fuer den der Arzt handelt (fuer Rechnungen/Akte): echter Job, nicht Tarnung
function D.JobOf(src, summary)
    if summary and summary.job then return summary.job end
    local j = RM.SafeExport('rm_job_creator', 'GetRealJob', nil, src)
    return type(j) == 'table' and j.name or ''
end

function D.IsMedic(src)
    return (D.HasAny(src, { 'medical.treat', 'medical.inspect', 'medical.autopsy' }))
end

---------------------------------------------------------------------------
-- Praxen
---------------------------------------------------------------------------
--- Am Schalter / Lager einer Praxis? kind: desk | storage. Rueckgabe: id, clinic
function D.ClinicPoint(src, kind, radius)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, cl in pairs(C.Clinics) do
        local p = cl[kind]
        if p and #(pc - p) <= (radius or C.DeskRadius) + 0.5 then return id, cl end
    end
    return nil
end

--- Irgendwo in einer Praxis (Schalter, Betten, Quarantaene) im Umkreis ClinicRadius
function D.InClinic(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, cl in pairs(C.Clinics) do
        if #(pc - cl.desk) <= C.ClinicRadius then return id, cl end
        for _, b in ipairs(cl.beds or {}) do
            if #(pc - b) <= C.ClinicRadius then return id, cl end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Zustimmung (Untersuchung) + Behandlungs-Sitzung
---------------------------------------------------------------------------
function D.AskConsent(target, doctorSrc, text)
    local answer = RM.AskClient(target, 'rm_doctor:ask', C.ConsentTimeoutMs, { doctor = D.Name(doctorSrc), text = text })
    return answer == true
end

function D.OpenSession(doctorCid, patientCid)
    D.Sessions[doctorCid] = D.Sessions[doctorCid] or {}
    D.Sessions[doctorCid][patientCid] = os.time() + C.SessionSeconds
end

--- Darf der Arzt diesen Patienten gerade behandeln? (Zustimmung erteilt, oder Patient bewusstlos)
function D.HasSession(src, target)
    if D.IsDead(target) then return true end
    local dc, pc = D.Cid(src), D.Cid(target)
    local s = dc and D.Sessions[dc]
    local exp = s and pc and s[pc]
    return exp ~= nil and exp > os.time()
end

---------------------------------------------------------------------------
-- Getaktete Handlung (Server zaehlt die Zeit; Abbruch bei Bewegung/Abstand/Abbruch-Taste)
---------------------------------------------------------------------------
function D.Timed(src, target, seconds, label, anim)
    if D.Busy[src] or (target and D.Busy[target]) then return false, 'busy' end
    local job = { cancelled = false }
    D.Busy[src] = job
    if target then D.Busy[target] = job end
    TriggerClientEvent('rm_doctor:progress', src, { seconds = seconds, label = label, anim = anim or 'treat' })
    if target then TriggerClientEvent('rm_doctor:progress', target, { seconds = seconds, label = label, patient = true }) end
    local origin = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) or (target and not GetPlayerName(target)) then ok, why = false, 'target_left' break end
        local pos = RM.GetCoords(src)
        if not pos or not origin or #(pos - origin) > C.TreatTolerance + 0.75 then ok, why = false, 'moved' break end
        if target and not RM.ArePlayersNear(src, target, C.ActionDistance + 1.0) then ok, why = false, 'too_far' break end
    end
    D.Busy[src] = nil
    if target then D.Busy[target] = nil end
    TriggerClientEvent('rm_doctor:progressEnd', src, ok)
    if target and GetPlayerName(target) then TriggerClientEvent('rm_doctor:progressEnd', target, ok) end
    return ok, why
end

---------------------------------------------------------------------------
-- Verletzungen
---------------------------------------------------------------------------
local function loadInjuries(cid)
    local rows = MySQL.query.await([[SELECT id, kind, severity, bone, source, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_doctor_injuries WHERE cid = ? AND status = 'active' ORDER BY id]], { cid }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = math.tointeger(r.id) or r.id, kind = r.kind, severity = math.tointeger(r.severity) or 1,
            bone = r.bone, source = r.source, created = math.tointeger(r.created) or 0 }
    end
    D.Injuries[cid] = list
    return list
end

function D.GetInjuries(cid)
    if type(cid) ~= 'string' then return {} end
    return D.Injuries[cid] or loadInjuries(cid)
end

function D.FindInjury(cid, id)
    for i, inj in ipairs(D.GetInjuries(cid)) do
        if inj.id == id then return inj, i end
    end
    return nil
end

--- Sichtbare Zusammenfassung (State-Bag rm_injured = Summe der Schweregrade; fuer Zielmenue/Anzeige)
local function severitySum(list)
    local s = 0
    for _, i in ipairs(list) do s = s + i.severity end
    return s
end

--- Verletzungsliste an den Spieler senden (nur bei Aenderung)
function D.Push(cid)
    local src = D.SrcOf(cid)
    if not src then return end
    local list = D.GetInjuries(cid)
    local out = {}
    for _, i in ipairs(list) do
        out[#out + 1] = { id = i.id, kind = i.kind, severity = i.severity, bone = i.bone, created = i.created,
            label = C.Injury.Labels[i.kind] or i.kind, sevLabel = C.Injury.SeverityLabels[i.severity] or tostring(i.severity) }
    end
    TriggerClientEvent('rm_doctor:injuries', src, out)
    D.SetState(src, 'rm_injured', severitySum(list))
end

--- Verletzung hinzufuegen oder bestehende verschlimmern. Rueckgabe: true, action | false, Grund
function D.AddInjury(cid, kind, severity, bone, source)
    if not C.Injury.Labels[kind] then return false, 'unknown_injury' end
    severity = RM.V.Int(severity, 1, C.Injury.MaxSeverity)
    if not severity then return false, 'invalid_severity' end
    bone = C.Injury.Bones[bone] and bone or 'body'
    local list = D.GetInjuries(cid)
    local m = DoctorLogic.MergeInjury(list, { kind = kind, bone = bone, severity = severity }, C.Injury.MaxActive, C.Injury.MaxSeverity)
    if m.action == 'skip' then return true, 'skip' end
    if m.action == 'merge' then
        local inj = D.FindInjury(cid, m.id)
        MySQL.update.await("UPDATE rm_doctor_injuries SET severity = ? WHERE id = ? AND status = 'active'", { m.severity, m.id })
        if inj then inj.severity = m.severity end
    else
        local id = MySQL.insert.await('INSERT INTO rm_doctor_injuries (cid, kind, severity, bone, source) VALUES (?, ?, ?, ?, ?)',
            { cid, kind, m.severity, bone, tostring(source or 'system'):sub(1, 32) })
        if not id then return false, 'db_error' end
        list[#list + 1] = { id = id, kind = kind, severity = m.severity, bone = bone, source = source, created = os.time() }
    end
    D.Push(cid)
    return true, m.action
end

--- Verletzung als geheilt markieren (atomar). Rueckgabe: true | false
function D.HealInjury(cid, id, by)
    local n = MySQL.update.await([[UPDATE rm_doctor_injuries SET status = 'healed', healed_by = ?, healed_at = ?
        WHERE id = ? AND cid = ? AND status = 'active']], { tostring(by or ''):sub(1, 64), os.time(), id, cid })
    if (n or 0) < 1 then
        loadInjuries(cid)   -- Cache war veraltet
        return false
    end
    local _, idx = D.FindInjury(cid, id)
    if idx then table.remove(D.Injuries[cid], idx) end
    D.Push(cid)
    return true
end

function D.HealAll(cid, by)
    MySQL.update.await([[UPDATE rm_doctor_injuries SET status = 'healed', healed_by = ?, healed_at = ?
        WHERE cid = ? AND status = 'active']], { tostring(by or ''):sub(1, 64), os.time(), cid })
    D.Injuries[cid] = {}
    D.Push(cid)
end

-- Schadens-Hinweis des Clients (niedriges Vertrauen: begrenzt, Rate-Limit, Plausibilitaet ueber Server-Lebenspunkte)

local function serverHealth(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local ok, h = pcall(GetEntityHealth, ped)
    local okM, m = pcall(GetEntityMaxHealth, ped)
    if not ok or type(h) ~= 'number' then return nil end
    return h, (okM and type(m) == 'number' and m > 0) and m or nil
end

RM.RegisterCallback('rm_doctor:reportDamage', function(src, hint, delta, bone)
    if not D.Ready then return false, 'not_ready' end
    local cid = D.Cid(src)
    if not cid then return false, 'not_loaded' end
    hint = RM.V.Enum(hint, { 'gun', 'melee', 'fall', 'fire', 'animal', 'other' }) or 'other'
    delta = RM.V.Int(delta, 1, 400)
    if not delta then return false, 'invalid_args' end
    local h, maxH = serverHealth(src)
    if h and maxH and h >= maxH then
        -- Kein Schaden aus Sicht des Servers -> Hinweis verwerfen (bei Todes-Hinweisen gilt die Todesmeldung)
        D.Audit(src, 'damage_implausible', { hint = hint, delta = delta, health = h }, 1)
        return false, 'implausible'
    end
    local added = 0
    for _, inj in ipairs(DoctorLogic.InjuriesFromHint(hint, delta, C.Injury)) do
        local ok, action = D.AddInjury(cid, inj.kind, inj.severity, bone, 'damage:' .. hint)
        if ok and action ~= 'skip' then added = added + 1 end
    end
    return true, { added = added }
end, { rate = C.Injury.ReportRate.Limit, window = C.Injury.ReportRate.WindowMs })

---------------------------------------------------------------------------
-- Sterbe-Register
---------------------------------------------------------------------------
local function norm(h)
    h = math.tointeger(tonumber(h))
    if not h then return nil end
    return h % 4294967296
end

local function buildWeaponNames()
    local names = {}
    for _, n in ipairs(C.ExtraCauseNames) do names[#names + 1] = n end
    local ok, items = pcall(function() return exports.ox_inventory:Items() end)
    if ok and type(items) == 'table' then
        for name in pairs(items) do
            if type(name) == 'string' and name:upper():sub(1, 7) == 'WEAPON_' then names[#names + 1] = name:upper() end
        end
    end
    D.WeaponNames = {}
    for _, n in ipairs(names) do
        local h = norm(GetHashKey(n))
        if h then D.WeaponNames[h] = n end
    end
end

--- Waffe/Ursache + Verursacher serverseitig bestimmen
local function examineDeath(src, clientHash)
    local ped = GetPlayerPed(src)
    local weapon, trusted = nil, false
    local okC, causeHash = pcall(GetPedCauseOfDeath, ped)
    if okC and causeHash and causeHash ~= 0 then
        weapon = D.WeaponNames[norm(causeHash)]
        trusted = true
    end
    if not weapon and clientHash then weapon = D.WeaponNames[norm(clientHash)] end
    local cause = DoctorLogic.ClassifyCause(weapon, C.CauseRules)

    local kind, killerCid = 'unknown', ''
    local okS, killer = pcall(GetPedSourceOfDeath, ped)
    if okS and killer and killer ~= 0 and DoesEntityExist(killer) then
        if killer == ped then
            kind = 'self'
        elseif GetEntityType(killer) == 1 then
            local okP, isPlayer = pcall(IsPedAPlayer, killer)
            if okP and isPlayer then
                local owner = NetworkGetEntityOwner(killer)
                if owner == src then kind = 'self' else
                    kind = 'player'
                    killerCid = D.Cid(owner) or ''
                end
            else
                kind = cause == 'animal' and 'animal' or 'npc'
            end
        else
            kind = 'npc'
        end
    end
    if kind == 'unknown' and (cause == 'fall' or cause == 'drowning') then kind = 'self' end
    if kind == 'unknown' and cause == 'animal' then kind = 'animal' end
    return { cause = cause, weapon = weapon or '', killer_kind = kind, killer_cid = killerCid, trusted = trusted }
end

--- Letzter Todesfall einer Person (optional nur offene / innerhalb von Minuten)
function D.LastDeath(cid, withinMinutes)
    return MySQL.single.await([[SELECT id, cid, name, cause, weapon, killer_kind, killer_cid, x, y, z, resolved, autopsy_by, certificate,
        UNIX_TIMESTAMP(created_at) AS created FROM rm_doctor_deaths
        WHERE cid = ? AND created_at >= (NOW() - INTERVAL ? MINUTE) ORDER BY id DESC LIMIT 1]], { cid, withinMinutes or 60 })
end

RM.RegisterCallback('rm_doctor:died', function(src, clientHash)
    if not D.Ready then return false, 'not_ready' end
    local cid = D.Cid(src)
    if not cid then return false, 'not_loaded' end
    if not D.IsDead(src) then
        D.Audit(src, 'death_report_alive', {}, 1)
        return false, 'implausible'
    end
    return RM.WithLock('doctor:death:' .. cid, function()
        local last = D.LastDeath(cid, 2)
        if last and (tonumber(last.resolved) or 0) == 0 then return true, { id = last.id, duplicate = true } end
        local info = examineDeath(src, RM.V.Int(clientHash))
        local pc = RM.GetCoords(src) or vector3(0, 0, 0)
        local id = MySQL.insert.await([[INSERT INTO rm_doctor_deaths (cid, name, cause, weapon, killer_kind, killer_cid, x, y, z)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], { cid, D.Name(src):sub(1, 64), info.cause, info.weapon:sub(1, 64),
            info.killer_kind, info.killer_cid, pc.x, pc.y, pc.z })
        D.Audit(src, 'death', { id = id, cause = info.cause, weapon = info.weapon, killer = info.killer_kind, trusted = info.trusted }, 0)
        D.AddRecord(cid, 'death', ('Todesfall: %s'):format(C.CauseLabels[info.cause] or info.cause), { id = id }, nil, '')
        -- Fuer andere Module (rm_justice_crime, rm_ballistics ...): nur serverseitig
        TriggerEvent('rm_doctor:playerDied', src, cid, { id = id, cause = info.cause, weapon = info.weapon,
            killer_kind = info.killer_kind, killer_cid = info.killer_cid, coords = pc })
        return true, { id = id }
    end)
end, { rate = 3, window = 30000 })

--- Wieder lebendig (Framework-Respawn, Admin-Revive ...). Verletzungen heilen nur bei echtem Respawn:
--- offener Todesfall + der Server sieht den Spieler weit weg vom Sterbeort (Respawn im Krankenhaus).
RM.RegisterCallback('rm_doctor:alive', function(src)
    if not D.Ready then return false, 'not_ready' end
    local cid = D.Cid(src)
    if not cid or D.IsDead(src) then return false, 'implausible' end
    local last = D.LastDeath(cid, 240)
    if not last or (tonumber(last.resolved) or 0) ~= 0 then return true, { cleared = false } end
    local n = MySQL.update.await('UPDATE rm_doctor_deaths SET resolved = 2 WHERE id = ? AND resolved = 0', { last.id })
    if (n or 0) < 1 then return true, { cleared = false } end
    local pc = RM.GetCoords(src)
    local deathAt = vector3(tonumber(last.x) or 0.0, tonumber(last.y) or 0.0, tonumber(last.z) or 0.0)
    if pc and #(pc - deathAt) >= C.RespawnDistance then
        D.HealAll(cid, 'respawn')
        D.Audit(src, 'respawn_cleared', { death = last.id }, 0)
        return true, { cleared = true }
    end
    return true, { cleared = false }
end, { rate = 3, window = 30000 })

-- Wiederbelebung ueber die Bridge (egal welches Modul) -> Todesfall als "wiederbelebt" markieren
AddEventHandler('rm:playerRevived', function(src)
    local cid = D.Cid(src)
    if not cid or not D.Ready then return end
    MySQL.update('UPDATE rm_doctor_deaths SET resolved = 1 WHERE cid = ? AND resolved = 0 AND created_at >= (NOW() - INTERVAL 240 MINUTE)', { cid })
end)

---------------------------------------------------------------------------
-- Gegenzeichnung (Double-Signoff) ueber den Job-Creator
---------------------------------------------------------------------------
function D.StoreApproval(cid, key, token)
    D.Approvals[cid] = D.Approvals[cid] or {}
    D.Approvals[cid][key] = { token = token, expires = os.time() + 85 }
end

function D.TakeApproval(cid, key)
    local bucket = cid and D.Approvals[cid]
    local a = bucket and bucket[key]
    if not a then return nil end
    bucket[key] = nil
    if a.expires < os.time() then return nil end
    return a.token
end

function D.RequestSignoff(src, cap, kind, data, summary, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    local ok, idOrReason = RM.Jobs.RequestSignoff(src, cap, { summary = summary, kind = kind }, 'rm_doctor:signoff', ctx or {})
    if not ok then return false, idOrReason end
    D.Signoffs[idOrReason] = { kind = kind, cap = cap, requesterCid = D.Cid(src), data = data or {}, created = os.time() }
    D.Audit(src, 'signoff_requested', { kind = kind, cap = cap, id = idOrReason }, 1)
    return true, idOrReason
end

-- Nur serverseitig (AddEventHandler) -> nicht vom Client ausloesbar
AddEventHandler('rm_doctor:signoff', function(id, rsrc, _, token, status)
    local s = D.Signoffs[id]
    if not s then return end
    D.Signoffs[id] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung wurde abgelehnt.', 'warning') end
        return
    end
    local handler = D.SignoffHandlers[s.kind]
    if handler then
        local ok, err = pcall(handler, s, rsrc, token)
        if not ok then RM.Log('ERROR', 'rm_doctor Freigabe %s: %s', s.kind, tostring(err)) end
        return
    end
    D.StoreApproval(s.requesterCid, s.cap .. ':' .. tostring(s.data.targetCid or ''), token)
    if rsrc then RM.Notify(rsrc, 'Freigabe erteilt - Handlung innerhalb von 85 Sekunden erneut ausfuehren.', 'success', 8000) end
end)

---------------------------------------------------------------------------
-- Callback-Wrapper
---------------------------------------------------------------------------
function D.Callback(name, handler, opts)
    RM.RegisterCallback('rm_doctor:' .. name, function(src, ...)
        if not D.Ready then return false, 'not_ready' end
        return handler(src, ...)
    end, opts)
end

-- Laufende Behandlung abbrechen (Arzt oder Patient)
D.Callback('cancel', function(src)
    local job = D.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 5, window = 5000 })

-- Eigene Verletzungen (Anzeige /verletzungen)
D.Callback('self', function(src)
    local cid = D.Cid(src)
    D.Push(cid)
    local out = {}
    for _, i in ipairs(D.GetInjuries(cid)) do
        out[#out + 1] = { id = i.id, kind = i.kind, severity = i.severity, bone = i.bone, created = i.created,
            label = C.Injury.Labels[i.kind] or i.kind, sevLabel = C.Injury.SeverityLabels[i.severity] or '' }
    end
    return true, { injuries = out }
end, { rate = 4, window = 5000 })

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('rm:playerLoaded', function(src)
    if not D.Ready then return end
    local cid = D.Cid(src)
    if not cid then return end
    loadInjuries(cid)
    SetTimeout(2000, function() if GetPlayerName(src) then D.Push(cid) end end)
    runHooks('loaded', src, cid)
end)

local function dropped(src, cid)
    local job = D.Busy[src]
    if job then job.cancelled = true end
    D.Busy[src] = nil
    runHooks('dropped', src, cid)
    if cid then
        D.Injuries[cid] = nil
        D.Sessions[cid] = nil
        D.Approvals[cid] = nil
    end
end

AddEventHandler('rm:playerUnloaded', function(src, cid) dropped(src, cid) end)
AddEventHandler('playerDropped', function()
    local src = source
    dropped(src, D.Cid(src))
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_doctor startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_doctor startet nicht (Rechte kommen nur von dort).')
        return
    end
    if not RM.WaitForResource('ox_inventory', 60000) then
        RM.Log('WARN', 'ox_inventory laeuft nicht - Material/Rezepte nicht verfuegbar.')
    end
    if not RM.RunMigrations({ 'sql/001_doctor.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    buildWeaponNames()
    D.Ready = true
    runHooks('ready')
    for _, p in ipairs(RM.SafeExport('rm_core_bridge', 'GetLoadedPlayers', {}) or {}) do
        if p.cid then
            loadInjuries(p.cid)
            D.Push(p.cid)
            runHooks('loaded', p.source, p.cid)
        end
    end
    RM.Log('INFO', 'rm_doctor bereit (%d Praxen, %d Waffen-Ursachen).', RM.TableSize(C.Clinics), RM.TableSize(D.WeaponNames))
end)

AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and D.Ready then SetTimeout(1500, buildWeaponNames) end
end)

-- Sekundentakt (nur Arbeit, wenn es etwas zu tun gibt)
CreateThread(function()
    while true do
        Wait(1000)
        if D.Ready then runHooks('tick', os.time()) end
    end
end)

-- Abgelaufene Sitzungen/Freigaben aufraeumen
CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for dc, list in pairs(D.Sessions) do
            for pc, exp in pairs(list) do if exp <= now then list[pc] = nil end end
            if next(list) == nil then D.Sessions[dc] = nil end
        end
        for cid, list in pairs(D.Approvals) do
            for k, a in pairs(list) do if a.expires <= now then list[k] = nil end end
            if next(list) == nil then D.Approvals[cid] = nil end
        end
    end
end)

---------------------------------------------------------------------------
-- Exports (fuer rm_seasons, rm_saloon, rm_hunting_tanning, rm_justice_crime ...)
---------------------------------------------------------------------------
exports('AddInjury', function(src, kind, severity, bone)
    local cid = D.Cid(tonumber(src))
    if not cid or not D.Ready then return false, 'not_loaded' end
    return D.AddInjury(cid, kind, severity, bone, 'res:' .. (GetInvokingResource() or '?'))
end)

exports('GetInjuries', function(src)
    local cid = D.Cid(tonumber(src))
    if not cid then return {} end
    return RM.DeepCopy(D.GetInjuries(cid))
end)

exports('HealInjuries', function(src, kind)
    local cid = D.Cid(tonumber(src))
    if not cid then return 0 end
    local n = 0
    for _, inj in ipairs(RM.DeepCopy(D.GetInjuries(cid))) do
        if not kind or inj.kind == kind then
            if D.HealInjury(cid, inj.id, 'res:' .. (GetInvokingResource() or '?')) then n = n + 1 end
        end
    end
    return n
end)

exports('IsInQuarantine', function(src)
    local cid = D.Cid(tonumber(src))
    return cid ~= nil and D.Quarantine[cid] ~= nil
end)

exports('GetLastDeath', function(cid, minutes)
    if not D.ValidCid(cid) then return nil end
    return D.LastDeath(cid, RM.V.Int(minutes, 1, 10080) or 60)
end)
