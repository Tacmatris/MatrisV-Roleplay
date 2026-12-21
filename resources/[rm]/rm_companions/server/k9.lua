--[[
    rm_companions :: server/k9.lua
    Spuerhund des Gesetzes. Ausgabe aus dem Job-Pool (rm_job_creator GetPool, Typ 'animal', Modell a_c_dog...)
    an einem Hundezwinger oder einer Sheriff-Station; nur im Dienst mit law.k9.

    Faehrte: Der Server sammelt alle SampleSeconds die Position jedes Spielers (KeepSeconds lang). Beim Aufnehmen
    sucht er am Standort des Hundes die juengste Spur eines anderen Spielers (aelter als MinAgeSeconds) und gibt nur
    deren Wegpunkte zurueck - keinen Namen, keine Live-Position. Jede Aufnahme zaehlt als law.k9-Nutzung (Audit).
]]

local V, C, L = Companions, Config, CompanionLogic
local K = C.K9
local RES = GetCurrentResourceName()

local function isDogModel(model) return type(model) == 'string' and model:lower():sub(1, #K.ModelPrefix) == K.ModelPrefix end

--- K9-Eintraege, die der Spieler gerade nutzen darf
local function k9Entries(src, coords)
    if not V.Has(src, K.Cap, { coords = coords }) then return {} end
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_job_creator', 'GetPool', {}, src, 'animal') or {}) do
        if isDogModel(e.model) then out[#out + 1] = e end
    end
    return out
end
local function k9OutCount(job, model)
    local n = 0
    for _, k in pairs(V.K9) do if k.job == job and k.model == model then n = n + 1 end end
    return n
end
local function myK9(src)
    for netId, k in pairs(V.K9) do if k.src == src then return netId, k end end
    return nil
end
local function stationAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    if V.KennelAt(src) then return true end
    for _, s in ipairs(K.Stations) do
        if #(pc - s.coords) <= K.StationRadius then return true end
    end
    return nil
end

local function removeK9(netId)
    local k = V.K9[netId]
    V.K9[netId] = nil
    V.DeleteNet(netId)
    if k and GetPlayerName(k.src) then TriggerClientEvent(RES .. ':k9Gone', k.src, netId) end
end

--- Uebersicht im Zwinger
V.OverviewParts.k9 = function(src)
    local list = k9Entries(src, RM.GetCoords(src))
    if #list == 0 then return nil end
    for _, e in ipairs(list) do e.out = k9OutCount(e.job, e.model) end
    local netId = myK9(src)
    return { entries = list, mine = netId }
end

V.Callback('k9Info', function(src)
    local list = k9Entries(src, RM.GetCoords(src))
    if #list == 0 then return false, 'no_capability' end
    for _, e in ipairs(list) do e.out = k9OutCount(e.job, e.model) end
    return true, { entries = list, mine = myK9(src), atStation = stationAt(src) == true }
end, { rate = 6, window = 10000 })

V.Callback('k9Out', function(src, job, model)
    job, model = RM.V.Key(job, 48), RM.V.Str(model, 64)
    if not job or not model then return false, 'invalid_input' end
    if not stationAt(src) then return false, 'not_at_station' end
    if not RM.Cooldown(src, 'cmp_k9', 5000) then return false, 'rate_limited' end
    return RM.WithLock('companions:k9:' .. job, function()
        local entry
        for _, e in ipairs(k9Entries(src, RM.GetCoords(src))) do
            if e.job == job and e.model == model then entry = e break end
        end
        if not entry then return false, 'no_capability' end
        if myK9(src) then return false, 'k9_already_out' end
        for _, p in pairs(V.Pending) do
            if p.src == src and p.kind == 'k9' then return false, 'spawn_pending' end
        end
        if k9OutCount(job, model) >= (entry.maxOut or 1) then return false, 'pool_exhausted' end
        local spot = V.BehindPlayer(src, 3.0)
        if not spot then return false, 'not_loaded' end
        V.RequestSpawn(src, { kind = 'k9', job = job, model = model, label = entry.label, name = entry.label, spawn = spot, ground = true,
            unlocked = L.Unlocked(C.Unlock, 100) })
        return true, { pending = true }
    end)
end, { rate = 4, window = 10000 })

V.Callback('k9Return', function(src)
    local netId = myK9(src)
    if not netId then return false, 'no_k9' end
    removeK9(netId)
    V.Audit(src, 'k9_return', {})
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Faehrte aufnehmen
---------------------------------------------------------------------------
V.Callback('trail', function(src)
    local netId, k = myK9(src)
    if not netId then return false, 'no_k9' end
    local ent = V.Entity(netId)
    local pc = RM.GetCoords(src)
    if not ent or not pc then return false, 'no_k9' end
    if #(GetEntityCoords(ent) - pc) > K.DogRadius then return false, 'k9_too_far' end
    if not RM.Cooldown(src, 'cmp_trail', K.CooldownSec * 1000) then return false, 'trail_cooldown' end
    local okCap, capWhy = V.Use(src, K.Cap, { job = k.job, coords = pc })
    if not okCap then return false, capWhy or 'no_capability' end
    local dc = GetEntityCoords(ent)
    local now = os.time()
    local trail = L.Trail(V.Crumbs, { x = dc.x, y = dc.y, z = dc.z }, now, K, src)
    V.Audit(src, 'k9_trail', { found = trail ~= nil, points = trail and #trail.points or 0, x = math.floor(dc.x), y = math.floor(dc.y) })
    if not trail or #trail.points == 0 then return false, 'no_trail' end
    return true, { points = trail.points, age = trail.age, seconds = K.ShowSeconds, netId = netId }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Takt: Spuren sammeln, Dienst pruefen
---------------------------------------------------------------------------
V.On('tick', function(now)
    if V.Due('crumbs', math.max(1, K.SampleSeconds - 1), now) then
        for _, id in ipairs(GetPlayers()) do
            local sid = tonumber(id)
            if sid and RM.IsPlayerLoaded(sid) then
                local c = RM.GetCoords(sid)
                if c then
                    V.Crumbs[sid] = L.PushCrumb(V.Crumbs[sid] or {}, { t = now, x = c.x, y = c.y, z = c.z }, now, K.KeepSeconds)
                end
            end
        end
    end
    if V.Due('k9_duty', 60, now) then
        for netId, k in pairs(V.K9) do
            if not V.Entity(netId) or not GetPlayerName(k.src) or not V.OnDuty(k.src, k.job) or not V.Has(k.src, K.Cap, {}) then
                removeK9(netId)
            end
        end
    end
end)

V.On('dropped', function(src)
    V.Crumbs[src] = nil
    for netId, k in pairs(V.K9) do
        if k.src == src then removeK9(netId) end
    end
end)
