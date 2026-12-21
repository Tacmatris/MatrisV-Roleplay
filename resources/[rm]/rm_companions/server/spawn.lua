--[[
    rm_companions :: server/spawn.lua
    Ausfuehren, Zurueckbringen, Heimschicken, Rufen, Bewusstlos & Wiederbeleben.

    Spawn-Schutz: Einmal-Token (60 s) mit Modell und Punkt; der Client meldet die Netz-ID; der Server prueft
    Entitaet, Modell, Typ (Ped), Netz-Besitzer und Abstand, setzt erst dann den Status per bedingtem UPDATE.
]]

local V, C, L = Companions, Config, CompanionLogic
local S, CARE = C.Spawn, C.Care
local RES = GetCurrentResourceName()

local function outCount(cid)
    local n = 0
    for _, o in pairs(V.Out) do if o.cid == cid then n = n + 1 end end
    return n
end
local function pendingFor(src, kinds)
    for _, p in pairs(V.Pending) do
        if p.src == src and kinds[p.kind] then return true end
    end
    return false
end
function V.MyOutDog(cid)
    for id, o in pairs(V.Out) do if o.cid == cid then return id, o end end
    return nil
end

--- Spawn-Auftrag an den Client
function V.RequestSpawn(src, p)
    local token = RM.UUID()
    p.src = src
    p.expires = os.time() + S.TokenSeconds
    V.Pending[token] = p
    TriggerClientEvent(RES .. ':spawn', src, {
        token = token, kind = p.kind, id = p.id, model = p.model, name = p.name, label = p.label,
        coords = { x = p.spawn.x, y = p.spawn.y, z = p.spawn.z, w = p.spawn.w or 0.0 }, ground = p.ground == true,
        unlocked = p.unlocked, k9 = p.kind == 'k9',
    })
    return token
end

--- Punkt einige Meter hinter einem Spieler (Server-Koordinaten und -Blickrichtung)
function V.BehindPlayer(src, meters)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    local h = math.rad(GetEntityHeading(ped))
    return vector4(c.x + math.sin(h) * meters, c.y - math.cos(h) * meters, c.z, GetEntityHeading(ped))
end

--- Hund zurueck in einen Zwinger. injured = bewusstlos eingeliefert.
function V.StableDog(id, kennelId, reason, injured)
    local o = V.Out[id]
    if o then
        V.DeleteNet(o.netId)
        if GetPlayerName(o.src) then TriggerClientEvent(RES .. ':gone', o.src, 'dog', id) end
    end
    V.Out[id] = nil
    local d = V.GetDog(id)
    if not d or d.status ~= 'out' then return false end
    local now = os.time()
    local hunger, clean = L.CareNow(CARE, d, now, true)
    if injured then
        local list = d.ailments
        if not L.HasAilment(list, 'knocked_out') then list[#list + 1] = 'knocked_out' end
        MySQL.update.await([[UPDATE rm_companions SET status = 'injured', kennel = ?, hunger = ?, clean = ?, care_at = ?, injured_at = ?, ailments = ?
            WHERE id = ? AND status = 'out']], { kennelId or d.kennel, hunger, clean, now, now, json.encode(L.NormAilments(list, C.Ailments)), id })
    else
        MySQL.update.await("UPDATE rm_companions SET status = 'kennel', kennel = ?, hunger = ?, clean = ?, care_at = ? WHERE id = ? AND status = 'out'",
            { kennelId or d.kennel, hunger, clean, now, id })
    end
    V.Audit(nil, 'dog_stabled', { dog = id, kennel = kennelId, reason = reason, injured = injured == true })
    return true
end

---------------------------------------------------------------------------
-- Ausfuehren
---------------------------------------------------------------------------
V.Callback('retrieve', function(src, id)
    local kennelId, kennel = V.KennelAt(src)
    if not kennelId then return false, 'not_at_kennel' end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'cmp_spawn', 3000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('companions:owner:' .. cid, function()
        local d = V.GetDog(id)
        if not d or d.owner_cid ~= cid then return false, 'not_owner' end
        if d.status ~= 'kennel' or V.Out[id] then return false, d.status == 'injured' and 'dog_injured' or 'not_in_kennel' end
        if d.kennel ~= kennelId then return false, 'wrong_kennel' end
        if L.HasAilment(d.ailments, 'knocked_out') then return false, 'dog_injured' end
        if outCount(cid) >= C.Limits.MaxOut then return false, 'dog_out' end
        if pendingFor(src, { dog = true, dog_call = true }) then return false, 'spawn_pending' end
        V.RequestSpawn(src, { kind = 'dog', id = id, cid = cid, model = d.model, name = d.name, spawn = kennel.spawn, kennel = kennelId,
            unlocked = L.Unlocked(C.Unlock, d.obedience) })
        return true, { pending = true }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Rueckmeldung des Clients
---------------------------------------------------------------------------
local finishers = {}

finishers.dog = function(p, src, ent, netId)
    local now = os.time()
    local n = MySQL.update.await("UPDATE rm_companions SET status = 'out', care_at = ? WHERE id = ? AND owner_cid = ? AND status = 'kennel'", { now, p.id, p.cid })
    if (n or 0) ~= 1 then DeleteEntity(ent) return false, 'dog_changed' end
    V.Out[p.id] = { src = src, cid = p.cid, netId = netId, kennel = p.kennel }
    Entity(ent).state:set('rm_dog', p.id, true)
    V.Audit(src, 'dog_out', { dog = p.id, kennel = p.kennel })
    return true
end

finishers.dog_call = function(p, src, ent, netId)
    local o = V.Out[p.id]
    if not o or o.src ~= src then DeleteEntity(ent) return false, 'not_out' end
    if o.netId ~= netId then V.DeleteNet(o.netId) end
    o.netId = netId
    o.lastCall = os.time()
    Entity(ent).state:set('rm_dog', p.id, true)
    return true
end

finishers.k9 = function(p, src, ent, netId)
    if not V.OnDuty(src, p.job) then DeleteEntity(ent) return false, 'not_on_duty' end
    V.K9[netId] = { src = src, job = p.job, model = p.model, label = p.label }
    Entity(ent).state:set('rm_k9', p.job, true)
    Entity(ent).state:set('rm_pool', p.job, true)
    V.Audit(src, 'k9_out', { job = p.job, model = p.model })
    return true
end

V.Callback('spawned', function(src, token, netId)
    local p = type(token) == 'string' and V.Pending[token] or nil
    if not p or p.src ~= src then return false, 'invalid_token' end
    V.Pending[token] = nil
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    local ent = netId and V.Entity(netId)
    if not ent then return false, 'invalid_entity' end
    if os.time() > p.expires then
        if NetworkGetEntityOwner(ent) == src and V.SameModel(ent, p.model) then DeleteEntity(ent) end
        return false, 'timeout'
    end
    local okModel = V.SameModel(ent, p.model)
    local okType = GetEntityType(ent) == 1
    local okPos = #(GetEntityCoords(ent) - vector3(p.spawn.x, p.spawn.y, p.spawn.z)) <= S.MaxSpawnDistance
    local okOwner = NetworkGetEntityOwner(ent) == src
    if not (okModel and okType and okPos and okOwner) then
        DeleteEntity(ent)
        V.Audit(src, 'spawn_rejected', { kind = p.kind, id = p.id, model = okModel, type = okType, pos = okPos, owner = okOwner }, 2)
        return false, 'invalid_spawn'
    end
    local fin = finishers[p.kind]
    if not fin then DeleteEntity(ent) return false, 'invalid_token' end
    return fin(p, src, ent, netId)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Zurueckbringen (am Zwinger) und Heimschicken (von ueberall)
---------------------------------------------------------------------------
V.Callback('store', function(src)
    local kennelId, kennel = V.KennelAt(src)
    if not kennelId then return false, 'not_at_kennel' end
    local id, o = V.MyOutDog(V.Cid(src))
    if not id then return false, 'not_out' end
    if o.downed then return false, 'dog_downed' end
    local ent = V.Entity(o.netId)
    if ent and #(GetEntityCoords(ent) - kennel.coords) > S.StoreRadius then return false, 'dog_too_far' end
    V.StableDog(id, kennelId, 'store')
    return true, V.Overview(src, kennelId)
end, { rate = 4, window = 10000 })

V.Callback('dismiss', function(src)
    local id, o = V.MyOutDog(V.Cid(src))
    if not id then return false, 'not_out' end
    if o.downed then return false, 'dog_downed' end
    V.StableDog(id, o.kennel, 'dismiss')
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Rufen: in Reichweite kommt der Hund (Client-Task), sonst neu hinter dem Spieler (mit Abklingzeit)
---------------------------------------------------------------------------
V.Callback('call', function(src)
    local cid = V.Cid(src)
    local id, o = V.MyOutDog(cid)
    if not id then return false, 'not_out' end
    if o.downed then return false, 'dog_downed' end
    local ent = V.Entity(o.netId)
    local pc = RM.GetCoords(src)
    if not pc then return false, 'not_loaded' end
    if ent and #(GetEntityCoords(ent) - pc) <= S.CallRange then return true, { mode = 'call', netId = o.netId } end
    local now = os.time()
    if o.lastCall and now - o.lastCall < S.CallRespawnCooldown then return false, 'call_cooldown' end
    if pendingFor(src, { dog_call = true }) then return false, 'spawn_pending' end
    local spot = V.BehindPlayer(src, 5.0)
    if not spot then return false, 'not_loaded' end
    local d = V.GetDog(id)
    if not d then return false, 'not_out' end
    o.lastCall = now
    V.RequestSpawn(src, { kind = 'dog_call', id = id, cid = cid, model = d.model, name = d.name, spawn = spot, ground = true,
        unlocked = L.Unlocked(C.Unlock, d.obedience) })
    return true, { mode = 'respawn' }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Bewusstlos (Server prueft die Gesundheit selbst) und Wiederbeleben
---------------------------------------------------------------------------
V.Callback('dogDown', function(src, id)
    id = RM.V.Int(id, 1)
    local o = id and V.Out[id]
    if not o or o.src ~= src or o.downed then return false, 'not_out' end
    local ent = V.Entity(o.netId)
    if not ent or GetEntityHealth(ent) > 0 then return false, 'not_downed' end
    V.MarkDowned(id)
    return true
end, { rate = 3, window = 10000 })

function V.MarkDowned(id)
    local o = V.Out[id]
    if not o or o.downed then return end
    o.downed = os.time()
    V.AddAilment(id, 'knocked_out')
    RM.Notify(o.src, ('Dein Hund ist bewusstlos. Mit %s kannst du ihn wieder aufpaeppeln - sonst bringt man ihn in %d Minuten zum Zwinger.'):format(
        V.ItemLabel(C.Downed.Reviver), math.floor(C.Downed.Seconds / 60)), 'warning', 10000)
end

function V.ReviveDog(id, bySrc, how)
    local o = V.Out[id]
    if not o or not o.downed then return false, 'not_downed' end
    o.downed = nil
    local d = V.GetDog(id)
    if d then
        local rest = {}
        for _, a in ipairs(d.ailments) do if a ~= 'knocked_out' then rest[#rest + 1] = a end end
        V.SetAilments(id, rest)
    end
    local ent = V.Entity(o.netId)
    if ent then
        local owner = NetworkGetEntityOwner(ent)
        if owner and owner > 0 then TriggerClientEvent(RES .. ':revive', owner, o.netId) end
        if owner ~= o.src and GetPlayerName(o.src) then TriggerClientEvent(RES .. ':revive', o.src, o.netId) end
    end
    V.Audit(bySrc, 'dog_revive', { dog = id, how = how })
    return true
end

---------------------------------------------------------------------------
-- Takt
---------------------------------------------------------------------------
V.On('tick', function(now)
    for token, p in pairs(V.Pending) do
        if p.expires < now then V.Pending[token] = nil end
    end
    for id, o in pairs(V.Out) do
        local ent = V.Entity(o.netId)
        if o.downed then
            if now - o.downed >= C.Downed.Seconds then
                V.StableDog(id, o.kennel, 'downed_timeout', true)
                RM.Notify(o.src, 'Dein Hund wurde in seinen Zwinger gebracht. Er braucht Erholung oder einen Tierarzt.', 'info', 8000)
            end
        elseif not ent then
            -- Entitaet verschwunden (Streaming/Absturz): zurueck nach Hause, nicht verletzt
            if not pendingFor(o.src, { dog_call = true }) then V.StableDog(id, o.kennel, 'entity_lost') end
        elseif GetEntityHealth(ent) <= 0 then
            V.MarkDowned(id)
        end
    end
end)

V.On('dropped', function(src)
    for id, o in pairs(V.Out) do
        if o.src == src then V.StableDog(id, o.kennel, 'dropped', o.downed ~= nil) end
    end
    for token, p in pairs(V.Pending) do
        if p.src == src then V.Pending[token] = nil end
    end
end)

V.On('ready', function()
    -- Nach einem Neustart ist kein Hund mehr draussen
    MySQL.update.await("UPDATE rm_companions SET status = 'kennel' WHERE status = 'out'", {})
end)
