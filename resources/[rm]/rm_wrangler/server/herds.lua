--[[
    rm_wrangler :: server/herds.lua
    Wildherden: Der Server entscheidet, wann, wo und welches Pferd erscheint, und beauftragt den naechsten Spieler
    (Host) mit dem Erzeugen. Der Host meldet die Netz-ID; der Server prueft Entitaet, Modell, Typ, Netz-Besitzer
    und Abstand zum vergebenen Punkt. Nur so registrierte Tiere ("rm_wild") lassen sich einfangen.
]]

local V, C, L = Wrangler, Config, WranglerLogic
local S = C.Spawn
local RES = GetCurrentResourceName()

local function herd(zoneId)
    local h = V.Herd[zoneId]
    if not h then h = { nextSpawn = 0, idleSince = nil } V.Herd[zoneId] = h end
    return h
end

local function zoneCount(zoneId)
    local n = 0
    for _, w in pairs(V.Wild) do if w.zone == zoneId then n = n + 1 end end
    for _, p in pairs(V.WildPending) do if p.zone == zoneId then n = n + 1 end end
    return n
end

--- Spieler in Reichweite der Herde: Liste { src, coords }
local function playersNear(z)
    local out = {}
    for _, sid in ipairs(RM.GetPlayersInRadius(z.center, z.radius + S.ActivateRange)) do
        if RM.IsPlayerLoaded(sid) and not RM.SafeExport('rm_core_bridge', 'IsDead', false, sid) then
            local c = RM.GetCoords(sid)
            if c then out[#out + 1] = { src = sid, coords = c } end
        end
    end
    return out
end

--- Tier aus dem Register nehmen (und optional loeschen)
function V.ForgetWild(netId, delete)
    local w = V.Wild[netId]
    if not w then return end
    V.Wild[netId] = nil
    local ent = V.Entity(netId)
    if ent then
        if delete then DeleteEntity(ent) else pcall(function() Entity(ent).state:set('rm_wild', nil, true) end) end
    end
    local h = herd(w.zone)
    h.nextSpawn = math.max(h.nextSpawn, os.time() + S.RespawnSeconds)
end

local function spawnOne(zoneId, z, near)
    local entry = L.PickWeighted(z.horses, math.random())
    if not entry or (entry.weight or 0) <= 0 then return false end
    local info = V.BreedInfo(entry.model)
    if not info then return false end
    local tier = C.Tiers[entry.tier] or C.Tiers.common
    -- Punkt: zufaellig im Gebiet, nicht direkt neben Spielern (bis zu 6 Versuche)
    local pts = {}
    for _, p in ipairs(near) do pts[#pts + 1] = { x = p.coords.x, y = p.coords.y } end
    local x, y
    for _ = 1, 6 do
        local px, py = L.PointInCircle(z.center.x, z.center.y, z.radius * 0.85, math.random(), math.random())
        if L.FarFromAll(px, py, pts, S.MinPlayerDistance) then x, y = px, py break end
    end
    if not x then return false end
    -- Host: der naechste Spieler zum Punkt
    local host, best
    for _, p in ipairs(near) do
        local dx, dy = p.coords.x - x, p.coords.y - y
        local d = dx * dx + dy * dy
        if not best or d < best then host, best = p.src, d end
    end
    if not host then return false end
    local token = RM.UUID()
    V.WildPending[token] = {
        zone = zoneId, model = entry.model, tier = entry.tier, gender = L.Gender(math.random()),
        stats = L.RollStats(info.stats, tier.stats, C.StatMaxAboveBase, math.random),
        src = host, x = x, y = y, z = z.center.z, expires = os.time() + S.TokenSeconds,
    }
    TriggerClientEvent(RES .. ':spawnWild', host, { token = token, model = entry.model, x = x, y = y, z = z.center.z,
        heading = math.random(0, 359) + 0.0, cx = z.center.x, cy = z.center.y, cz = z.center.z, radius = z.radius })
    return true
end

---------------------------------------------------------------------------
-- Rueckmeldung des Hosts
---------------------------------------------------------------------------
V.Callback('wildSpawned', function(src, token, netId)
    if type(token) ~= 'string' then return false, 'invalid_input' end
    local p = V.WildPending[token]
    if not p or p.src ~= src then return false, 'invalid_token' end
    V.WildPending[token] = nil
    if p.expires < os.time() then return false, 'expired' end
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    local ent = netId and V.Entity(netId)
    if not ent then
        herd(p.zone).nextSpawn = os.time() + S.SpawnGapSeconds
        return false, 'invalid_entity'
    end
    local c = GetEntityCoords(ent)
    local dx, dy = c.x - p.x, c.y - p.y
    local okModel = V.SameModel(ent, p.model)
    local okType = GetEntityType(ent) == 1
    local okPos = dx * dx + dy * dy <= S.MaxSpawnDistance * S.MaxSpawnDistance
    local okOwner = NetworkGetEntityOwner(ent) == src
    if not (okModel and okType and okPos and okOwner) or V.Wild[netId] or V.Leading[netId] then
        DeleteEntity(ent)
        V.Audit(src, 'wild_spawn_rejected', { zone = p.zone, model = okModel, type = okType, pos = okPos, owner = okOwner }, 2)
        return false, 'invalid_spawn'
    end
    V.Wild[netId] = { zone = p.zone, model = p.model, tier = p.tier, gender = p.gender, stats = p.stats, spawnedAt = os.time(), spookUntil = 0 }
    Entity(ent).state:set('rm_wild', p.zone, true)
    herd(p.zone).nextSpawn = os.time() + S.SpawnGapSeconds
    return true
end, { rate = 10, window = 10000 })

---------------------------------------------------------------------------
-- Takt: Register pflegen, Herden auffuellen oder abbauen
---------------------------------------------------------------------------
V.On('tick', function(now)
    for token, p in pairs(V.WildPending) do
        if p.expires < now then
            V.WildPending[token] = nil
            herd(p.zone).nextSpawn = now + S.SpawnGapSeconds
        end
    end
    for netId, w in pairs(V.Wild) do
        local ent = V.Entity(netId)
        if not ent then
            V.ForgetWild(netId, false)
        elseif GetEntityHealth(ent) <= 0 then
            V.ForgetWild(netId, false) -- Kadaver bleibt (Jagd), ist aber nicht mehr einfangbar
        else
            local z = C.Herds[w.zone]
            -- Weit aus dem Gebiet gelaufen (oder gestohlen/geritten): aus dem Register nehmen
            if z and #(GetEntityCoords(ent) - z.center) > z.radius + 400.0 and not w.claim then V.ForgetWild(netId, true) end
        end
    end
    for zoneId, z in pairs(C.Herds) do
        local h = herd(zoneId)
        local near = playersNear(z)
        if #near == 0 then
            h.idleSince = h.idleSince or now
            if now - h.idleSince >= S.IdleDespawnSeconds then
                for netId, w in pairs(V.Wild) do
                    if w.zone == zoneId and not w.claim then
                        V.Wild[netId] = nil
                        V.DeleteNet(netId)
                    end
                end
                h.nextSpawn = 0 -- beim naechsten Besuch sofort auffuellen
            end
        else
            h.idleSince = nil
            if now >= h.nextSpawn and zoneCount(zoneId) < (z.max or 3) then
                if not spawnOne(zoneId, z, near) then h.nextSpawn = now + S.SpawnGapSeconds end
            end
        end
    end
end)

V.On('dropped', function(src)
    for token, p in pairs(V.WildPending) do
        if p.src == src then V.WildPending[token] = nil end
    end
    for _, w in pairs(V.Wild) do
        if w.claim == src then w.claim = nil end
    end
end)
