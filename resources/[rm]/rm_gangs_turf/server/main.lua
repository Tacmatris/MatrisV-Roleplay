--[[
    rm_gangs_turf :: server/main.lua
    Kern: Zonenzustand, Einfluss-Tick (Praesenz im Dienst, Gesetzesdruck), Beanspruchen, Revierbuch, GlobalState-Sync, Lebenszyklus.

    Grundsaetze:
      * Banden sind Jobs der Fraktion 'criminal' im Job-Creator; Rechte (gang.claim_turf, gang.turf_war, gang.collect_protection)
        kommen ausschliesslich von dort.
      * Einfluss entsteht nur serverseitig aus Positionen von Spielern im Dienst (kein Client-Wert).
      * GlobalState 'rm_turf' wird nur bei Aenderung geschrieben.
]]

Turf = {
    Ready = false,
    Zones = {},       -- [id] = { owner, inf = { [job] = pts }, claimedAt, lastWarAt, dirty }
    Busy = {},
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local T = Turf
local C = Config
local TL = TurfLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

function T.On(event, fn) table.insert(T.Hooks[event], fn) end
function T.RunHooks(event, ...)
    for _, fn in ipairs(T.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_gangs_turf Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function T.Audit(src, action, data, sev) RM.Audit(src, 'turf', action, data, sev or 0) end
function T.Cid(src) return src and RM.GetCid(src) or nil end
function T.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function T.Money(c) return RM.FormatMoney(c) end
function T.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
--- Recht + der Job, aus dem es stammt (Rueckgabe: job | nil, grund)
function T.CapJob(src, cap, ctx)
    local ok, why, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    if not ok then return nil, why or 'no_capability' end
    local job = type(sum) == 'table' and sum.job or nil
    if not job or not T.IsGang(job) then return nil, 'no_capability' end
    return job
end

local jobCache, jobCacheAt = {}, 0
function T.JobDef(job)
    if now() - jobCacheAt > 60 then jobCache, jobCacheAt = {}, now() end
    if jobCache[job] == nil then jobCache[job] = RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, job) or false end
    return jobCache[job] or nil
end
function T.IsGang(job) local d = job and T.JobDef(job) return d ~= nil and d.faction == 'criminal' end
function T.JobLabel(job) local d = job and job ~= '' and T.JobDef(job) return d and d.label or (job ~= '' and job or 'niemand') end
--- Erste Bande eines Spielers (im Dienst bevorzugt)
function T.GangOf(src)
    local best
    for _, m in ipairs(RM.SafeExport('rm_job_creator', 'GetMemberships', {}, src) or {}) do
        if m.faction == 'criminal' then
            if m.onDuty then return m.name, m end
            best = best or m
        end
    end
    return best and best.name or nil, best
end
function T.IsLaw(src) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, 'law') == true end

function T.Log(zone, kind, job, detail)
    MySQL.insert('INSERT INTO rm_turf_log (zone, kind, job, detail, created_at) VALUES (?, ?, ?, ?, ?)',
        { zone, kind, job or '', tostring(detail or ''):sub(1, 255), now() })
end

--- Alle Mitglieder einer Bande benachrichtigen, die online sind (im Dienst oder nicht)
function T.NotifyGang(job, msg, kind)
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if RM.SafeExport('rm_job_creator', 'IsMember', false, p, job) then RM.Notify(p, msg, kind or 'info', 9000) end
    end
end
function T.NotifyLaw(title, msg, coords) RM.SafeExport('rm_law', 'NotifyLaw', false, title, msg, coords) end

---------------------------------------------------------------------------
-- Zonen: Laden, Speichern, Sync
---------------------------------------------------------------------------
function T.Save(id)
    local z = T.Zones[id]
    if not z then return end
    z.dirty = false
    MySQL.update('INSERT INTO rm_turf_zones (id, owner_job, influence, claimed_at, last_war_at) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE owner_job = VALUES(owner_job), influence = VALUES(influence), claimed_at = VALUES(claimed_at), last_war_at = VALUES(last_war_at)',
        { id, z.owner or '', RM.JsonEncode(z.inf), z.claimedAt, z.lastWarAt })
end

local lastSync = nil
function T.Sync()
    local out = {}
    for id, z in pairs(T.Zones) do
        out[id] = { owner = z.owner and T.JobLabel(z.owner) or false, war = T.WarIn and T.WarIn(id) and true or false }
    end
    local enc = RM.JsonEncode(out)
    if enc == lastSync then return end
    lastSync = enc
    GlobalState.rm_turf = out
end

local function load()
    local rows = MySQL.query.await('SELECT * FROM rm_turf_zones') or {}
    local byId = {}
    for _, r in ipairs(rows) do byId[r.id] = r end
    for id in pairs(C.Zones) do
        local r = byId[id]
        local inf = r and RM.JsonDecode(r.influence, {}) or {}
        if type(inf) ~= 'table' then inf = {} end
        local clean = {}
        for j, v in pairs(inf) do if type(j) == 'string' then clean[j] = TL.Int(v) end end
        T.Zones[id] = { owner = r and r.owner_job ~= '' and r.owner_job or nil, inf = clean,
            claimedAt = r and TL.Int(r.claimed_at) or 0, lastWarAt = r and TL.Int(r.last_war_at) or 0, dirty = r == nil }
        if not r then T.Save(id) end
    end
end

---------------------------------------------------------------------------
-- Einfluss-Tick
---------------------------------------------------------------------------
local lastInfluence = 0
local function influenceTick(t)
    if t - lastInfluence < C.Influence.TickSeconds then return end
    lastInfluence = t
    local present, law = {}, {}
    for id in pairs(C.Zones) do present[id], law[id] = {}, 0 end
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, 'criminal') or {}) do
        if not RM.SafeExport('rm_core_bridge', 'IsDead', false, p.source) then
            local zid = TL.ZoneAt(RM.GetCoords(p.source), C.Zones)
            if zid then present[zid][p.job] = (present[zid][p.job] or 0) + 1 end
        end
    end
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, 'law') or {}) do
        local zid = TL.ZoneAt(RM.GetCoords(p.source), C.Zones)
        if zid then law[zid] = law[zid] + 1 end
    end
    for id, z in pairs(T.Zones) do
        -- waehrend eines Krieges entscheidet nur der Krieg
        if not (T.WarIn and T.WarIn(id)) then
            local inf, changed = TL.Tick(z.inf, present[id], law[id], z.owner, C.Influence)
            if changed then
                z.inf = inf
                T.Save(id)
            end
        end
    end
    T.Sync()
end
T.On('tick', influenceTick)

---------------------------------------------------------------------------
-- Revierbuch
---------------------------------------------------------------------------
function T.OpenData(src)
    local job = T.GangOf(src)
    local isLaw = T.IsLaw(src)
    local here = TL.ZoneAt(RM.GetCoords(src), C.Zones)
    local zones = {}
    local keys = {}
    for id in pairs(C.Zones) do keys[#keys + 1] = id end
    table.sort(keys)
    for _, id in ipairs(keys) do
        local cfg, z = C.Zones[id], T.Zones[id]
        local list = {}
        if job then
            for j, v in pairs(z.inf) do list[#list + 1] = { job = j, label = T.JobLabel(j), points = v, mine = j == job, owner = j == z.owner } end
            table.sort(list, function(a, b) return a.points > b.points end)
        end
        local w = T.WarIn and T.WarIn(id) or nil
        zones[#zones + 1] = {
            id = id, label = cfg.label, city = cfg.city, owner = z.owner and T.JobLabel(z.owner) or nil, mine = job ~= nil and z.owner == job,
            influence = list, myInfluence = job and TL.Int(z.inf[job]) or 0, here = here == id,
            war = w and { attacker = T.JobLabel(w.attacker), defender = T.JobLabel(w.defender), status = w.status, startsAt = w.starts_at, endsAt = w.ends_at,
                score = w.score, side = job == w.attacker and 'attacker' or (job == w.defender and 'defender' or nil) } or nil,
            cooldownUntil = z.lastWarAt > 0 and (z.lastWarAt + C.War.ZoneCooldownHours * 3600) or 0,
            stores = #(cfg.stores or {}),
        }
    end
    local data = {
        zones = zones, gang = job and { key = job, label = T.JobLabel(job) } or nil, isLaw = isLaw, now = now(),
        can = job and {
            claim = T.CapJob(src, 'gang.claim_turf') == job, war = T.CapJob(src, 'gang.turf_war') == job,
            protect = T.CapJob(src, 'gang.collect_protection') == job,
        } or {},
        cfg = { claimMin = C.Influence.ClaimMin, warMin = C.War.MinInfluence, max = C.Influence.Max, prep = C.War.PrepMinutes, duration = C.War.DurationMinutes,
            minWeekly = C.Protection.MinWeekly, maxWeekly = C.Protection.MaxWeekly },
    }
    if T.ProtectionData then data.protection = T.ProtectionData(src, job) end
    return data
end

function T.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not T.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

T.Callback('open', function(src)
    local job = T.GangOf(src)
    if not job and not T.IsLaw(src) then return false, 'no_capability' end
    return true, T.OpenData(src)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Beanspruchen (in der Zone stehen)
---------------------------------------------------------------------------
T.Callback('claim', function(src, zoneArg)
    local id = RM.V.Key(zoneArg, 48)
    local cfg = id and C.Zones[id]
    if not cfg then return false, 'invalid_zone' end
    if not TL.InZone(RM.GetCoords(src), cfg) then return false, 'not_in_zone' end
    local job, why = T.CapJob(src, 'gang.claim_turf')
    if not job then return false, why end
    return RM.WithLock('turf:' .. id, function()
        local z = T.Zones[id]
        if T.WarIn(id) then return false, 'war_running' end
        local ok, whyC = TL.CanClaim(z.inf, z.owner, job, C.Influence)
        if not ok then return false, whyC end
        local okU, whyU = T.Use(src, 'gang.claim_turf', {})
        if not okU then return false, whyU end
        local prev = z.owner
        z.owner, z.claimedAt = job, now()
        T.Save(id)
        T.Sync()
        T.Log(id, 'claim', job, prev and ('von ' .. prev) or 'frei')
        T.NotifyGang(job, ('Euer Revier: %s.'):format(cfg.label), 'success')
        if prev then T.NotifyGang(prev, ('%s hat euch %s abgenommen.'):format(T.JobLabel(job), cfg.label), 'error') end
        T.Audit(src, 'claim', { zone = id, job = job, prev = prev }, 1)
        return true, T.OpenData(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
exports('GetZoneAt', function(coords)
    local v = RM.V.Vec3(coords)
    local id = v and TL.ZoneAt(v, C.Zones)
    if not id then return nil end
    return { id = id, label = C.Zones[id].label, owner = T.Zones[id] and T.Zones[id].owner or nil }
end)
exports('GetOwner', function(zoneId) return T.Zones[zoneId] and T.Zones[zoneId].owner or nil end)
exports('AddInfluence', function(zoneId, job, points)
    local z = T.Zones[zoneId]
    points = RM.V.Int(points, -200, 200)
    if not z or not points or not T.IsGang(job) then return false end
    z.inf[job] = math.max(0, math.min(C.Influence.Max, TL.Int(z.inf[job]) + points))
    T.Save(zoneId)
    return true
end)

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    local job = T.Busy[src]
    if job then job.cancelled = true end
    T.RunHooks('dropped', src)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_gangs_turf startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_gangs_turf startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_turf.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    load()
    T.RunHooks('ready')
    T.Ready = true
    T.Sync()
    RM.Log('INFO', 'rm_gangs_turf bereit (%d Reviere).', RM.TableSize(C.Zones))
    while true do
        Wait(5000)
        T.RunHooks('tick', now())
    end
end)
