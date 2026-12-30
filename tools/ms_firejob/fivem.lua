-- Kleines FiveM zum Testen: ein Server und beliebig viele Clients in einem Lua-Prozess, mit simulierter Zeit.
-- Lädt das echte Script und verbindet beide Seiten über Events und Callbacks. Grafik und Physik gibt es nicht.
local M = { time = 0, errors = {}, printed = {}, peds = {} }

-- ---------------------------------------------------------------- Vektoren
local V = {}
local function vec(...)
    local a = { ... }
    if type(a[1]) == 'table' then return a[1] end
    return setmetatable({ x = a[1], y = a[2], z = a[3], w = a[4] }, V)
end
local AXES = { 'x', 'y', 'z', 'w' }
local function map(a, b, f)
    local r = setmetatable({}, V)
    for _, k in ipairs(AXES) do
        local p, q = type(a) == 'table' and a[k] or a, type(b) == 'table' and b[k] or b
        if type(a) == 'table' and a[k] == nil or type(b) == 'table' and b[k] == nil then break end
        r[k] = f(p, q)
    end
    return r
end
V.__add = function(a, b) return map(a, b, function(p, q) return p + q end) end
V.__sub = function(a, b) return map(a, b, function(p, q) return p - q end) end
V.__mul = function(a, b) return map(a, b, function(p, q) return p * q end) end
V.__div = function(a, b) return map(a, b, function(p, q) return p / q end) end
V.__unm = function(a) return a * -1 end
V.__len = function(a) local s = 0 for _, k in ipairs(AXES) do s = s + (a[k] or 0) ^ 2 end return math.sqrt(s) end
V.__index = function(t, k) if k == 'xy' then return vec(t.x, t.y) end return V[k] end
M.vec = vec

local function joaat(s)
    s = tostring(s):lower()
    local h = 0
    for i = 1, #s do
        h = (h + s:byte(i)) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h = h ~ (h >> 6)
    end
    h = (h + (h << 3)) & 0xFFFFFFFF
    h = h ~ (h >> 11)
    return (h + (h << 15)) & 0xFFFFFFFF
end
M.joaat = joaat
-- Fahrzeugmodelle, die es im Test gibt
M.cars = {}
for _, c in ipairs({ { name = 'firetruk', class = 18, label = 'Fire Truck' }, { name = 'ambulance', class = 18, label = 'Ambulance' }, { name = 'lguard', class = 18 }, { name = 'asea', label = 'Asea' },
    { name = 'polmav', class = 15, kind = 'heli', label = 'Police Maverick' }, { name = 'eigenes_hlf', class = 18 }, { name = 'freight', class = 21, label = 'Freight Train' } }) do M.cars[joaat(c.name)] = c end

-- ---------------------------------------------------------------- Welt
local entities, nextEntity = {}, 100
M.entities = entities
function M.entity(kind, model, x, y, z, h, networked)
    nextEntity = nextEntity + 1
    entities[nextEntity] = {
        id = nextEntity, type = kind, name = type(model) == 'string' and model or nil, model = type(model) == 'string' and joaat(model) or model, coords = vec(x, y, z), heading = h or 0.0, net = networked, bucket = 0,
        velocity = vec(0.0, 0.0, 0.0), seats = {}, doors = {}, extras = {}, state = {}, frozen = false,
    }
    return nextEntity
end

-- Lage im Raum, auch für angehängte Entities (ohne Neigung)
local function place(id)
    local e = entities[id]
    if not e then return vec(0.0, 0.0, 0.0), 0.0 end
    local host = e.attached and entities[e.attached.to]
    if host then
        local c, h = place(e.attached.to)
        local r, o = math.rad(h), e.attached.offset
        return vec(c.x + o.x * math.cos(r) - o.y * math.sin(r), c.y + o.x * math.sin(r) + o.y * math.cos(r), c.z + o.z), (h + e.attached.turn) % 360
    end
    if e.vehicle and entities[e.vehicle] then return place(e.vehicle) end
    return e.coords, e.heading
end
M.place = place

local function world(id, x, y, z)
    local c, h = place(id)
    local r = math.rad(h)
    return vec(c.x + x * math.cos(r) - y * math.sin(r), c.y + x * math.sin(r) + y * math.cos(r), c.z + z)
end
M.world = world

-- ---------------------------------------------------------------- Zeitplaner
local threads = {}
local function spawn(env, f, ...)
    threads[#threads + 1] = { co = coroutine.create(f), wake = M.time, env = env, args = { ... } }
end
local function resume(t)
    local ok, wait = coroutine.resume(t.co, table.unpack(t.args or {}))
    t.args = nil
    if not ok then
        M.errors[#M.errors + 1] = ('%s: %s'):format(t.env.__name, debug.traceback(t.co, tostring(wait)))
        return false
    end
    t.wake = M.time + math.max(wait or 0, 1)
    return coroutine.status(t.co) ~= 'dead'
end

local onFrame = {}
function M.step(ms)
    M.time = M.time + ms
    local list = threads
    threads = {}
    for _, t in ipairs(list) do
        if t.env.__dead then -- Client weg
        elseif t.wake > M.time then threads[#threads + 1] = t
        elseif resume(t) then threads[#threads + 1] = t end
    end
    for _, f in pairs(onFrame) do f() end
end
-- Leerlauf überspringen: Ist gerade nichts zu tun, springt die Zeit zum nächsten Thread
function M.run(ms, frame)
    local stop = M.time + ms
    while M.time < stop do
        local wake = stop
        for _, t in ipairs(threads) do if t.wake < wake and not t.env.__dead then wake = t.wake end end
        M.step(math.min(stop - M.time, math.max(frame or 100, wake - M.time)))
    end
end
-- Funktion in einem Thread ausführen und auf das Ergebnis warten
function M.await(env, f, ...)
    local result
    spawn(env, function(...) result = table.pack(f(...)) end, ...)
    local stop = M.time + 60000
    while not result and M.time < stop do M.step(50) end
    if not result then return nil, 'Zeit abgelaufen' end
    return table.unpack(result, 1, result.n)
end

-- ---------------------------------------------------------------- Kopie wie über das Netz (msgpack)
local function wire(v, seen)
    if type(v) == 'function' then error('Funktion über das Netz') end
    if type(v) ~= 'table' then return v end
    seen = seen or {}
    if seen[v] then error('Schleife in Netzwerkdaten') end
    seen[v] = true
    local r = getmetatable(v) == V and setmetatable({}, V) or {}
    for k, x in pairs(v) do r[k] = wire(x, seen) end
    seen[v] = nil
    return r
end
local function wireAll(...)
    local a = table.pack(...)
    for i = 1, a.n do a[i] = wire(a[i]) end
    return a
end

-- ---------------------------------------------------------------- gemeinsame Umgebung
M.players = {}      -- [source] = { env, ped, job, items, notes, ... }
M.resources = {}
local bags = {}     -- State Bags: bags[Schlüssel]

local function bag(key)
    bags[key] = bags[key] or {}
    return { state = setmetatable({}, {
        __index = function(_, k)
            if k == 'set' then return function(_, name, value) bags[key][name] = wire(value) end end
            return bags[key][k]
        end,
        __newindex = function(_, k, v) bags[key][k] = wire(v) end,
    }) }
end

local function dir() return M.path end

local function base(name)
    local env = { __name = name }
    env._G = env
    for k, v in pairs(_G) do if k ~= '_G' then env[k] = v end end
    env.vec2, env.vec3, env.vec4, env.vector3, env.vector4, env.joaat = vec, vec, vec, vec, vec, joaat
    env.GetHashKey = joaat
    env.os = { date = os.date, time = function() return 1767000000 + M.time // 1000 end }
    env.print = function(...)
        local text = table.concat({ ... }, ' ')
        M.printed[#M.printed + 1] = text
        if text:find('^^1') then M.errors[#M.errors + 1] = name .. ': ' .. text end
    end
    env.Wait = function(ms) coroutine.yield(ms or 0) end
    env.CreateThread = function(f) spawn(env, f) end
    env.SetTimeout = function(ms, f) spawn(env, function() coroutine.yield(ms) f() end) end
    env.GetGameTimer = function() return M.time end
    env.GetCurrentResourceName = function() return 'ms_firejob' end
    env.GetResourceState = function(r) return M.resources[r] and 'started' or 'missing' end
    env.Entity = function(id) return bag('entity:' .. id) end
    env.Player = function(id) return bag('player:' .. id) end
    env.json = M.json
    env.handlers, env.exported = {}, {}
    env.AddEventHandler = function(event, f)
        env.handlers[event] = env.handlers[event] or {}
        table.insert(env.handlers[event], f)
    end
    env.RegisterNetEvent = function(event, f) env.handlers[event] = env.handlers[event] or {} if f then env.AddEventHandler(event, f) end end
    -- wie in FiveM: Ein Handler läuft sofort bis zu seinem ersten Wait
    env.fire = function(source, event, ...)
        for _, f in ipairs(env.handlers[event] or {}) do
            local old = env.source
            env.source = source
            local t = { co = coroutine.create(f), env = env, args = { ... } }
            if resume(t) then threads[#threads + 1] = t end
            env.source = old
        end
    end
    env.TriggerEvent = function(event, ...) env.fire(env.source, event, ...) end
    env.lib = {}
    return env
end

local function loadFiles(env, files)
    for _, file in ipairs(files) do
        local chunk, err = loadfile(dir() .. '/' .. file, 't', env)
        assert(chunk, err)
        chunk()
    end
end

-- Dateien so laden, wie sie im Manifest stehen
local function manifest(key)
    local list, text = {}, assert(io.open(dir() .. '/fxmanifest.lua')):read('a')
    for file in text:match(key .. '%s*(%b{})'):gmatch("'([^']+)'") do
        if file:sub(1, 1) ~= '@' then list[#list + 1] = file end
    end
    return list
end

local function hasList(v) return type(v) == 'table' and v or { v } end

-- ---------------------------------------------------------------- Server
function M.server(options)
    local env = base('server')
    M.sv = env
    env.IsDuplicityVersion = function() return true end
    env.files = options.files or {}
    env.kvp = {}
    env.LoadResourceFile = function(_, f) return env.files[f] end
    env.SaveResourceFile = function(_, f, text) env.files[f] = text return true end
    env.GetResourceKvpString = function(k) return env.kvp[k] end
    env.SetResourceKvp = function(k, v) env.kvp[k] = v end
    env.WasEventCanceled = function() return false end
    env.promise = { new = function() return { resolve = function(p, v) if not p.done then p.done, p.value = true, v end end } end }
    env.Citizen = { Await = function(p) while not p.done do coroutine.yield(0) end return p.value end }

    env.GetPlayerName = function(s) return M.players[tonumber(s)] and M.players[tonumber(s)].name end
    env.GetPlayers = function() local l = {} for s in pairs(M.players) do l[#l + 1] = tostring(s) end return l end
    env.GetPlayerPed = function(s) return M.players[tonumber(s)] and M.players[tonumber(s)].ped or 0 end
    env.GetPlayerIdentifierByType = function(s) return 'license:' .. s end
    env.IsPlayerAceAllowed = function(s, ace) return M.aces and M.aces[s] == ace or M.players[s] ~= nil and M.players[s].admin == true and not ace:find('^ms_firejob%.') end
    env.GetPlayerRoutingBucket = function(s) return M.players[s] and entities[M.players[s].ped].bucket or 0 end

    env.DoesEntityExist = function(e) return entities[e] ~= nil end
    env.GetEntityCoords = function(e) return (place(e)) end
    env.GetEntityHeading = function(e) return select(2, place(e)) end
    env.GetEntityModel = function(e) return entities[e] and entities[e].model or 0 end
    env.GetEntityType = function(e) return entities[e] and entities[e].type or 0 end
    env.GetEntityHealth = function(e) return entities[e] and entities[e].health or 200 end
    env.GetEntityVelocity = function(e) return entities[e].velocity end
    env.GetEntityRoutingBucket = function(e) return entities[e] and entities[e].bucket or 0 end
    env.SetEntityRoutingBucket = function(e, b) if entities[e] then entities[e].bucket = b end end
    env.SetEntityHeading = function(e, h) entities[e].heading = h end
    env.FreezeEntityPosition = function(e, on) if entities[e] then entities[e].frozen = on end end
    env.SetVehicleDoorsLocked = function(e, l) entities[e].lock = l end
    env.SetVehicleNumberPlateText = function(e, p) entities[e].plate = p end
    env.SetEntityOrphanMode = function() end
    env.DeleteEntity = function(e) entities[e] = nil bags['entity:' .. e] = nil end
    env.NetworkGetNetworkIdFromEntity = function(e) return e end
    env.NetworkGetEntityFromNetworkId = function(e) return entities[e] and entities[e].net and e or 0 end
    env.NetworkGetEntityOwner = function() return next(M.players) or 0 end
    env.GetVehicleType = function(e) return entities[e].kind or 'automobile' end
    env.GetAllVehicles = function() local l = {} for id, e in pairs(entities) do if e.type == 2 and e.net then l[#l + 1] = id end end return l end
    env.GetVehiclePedIsIn = function(p) return entities[p] and entities[p].vehicle or 0 end
    env.GetPedInVehicleSeat = function(v, seat) return entities[v] and entities[v].seats[seat] or 0 end
    env.CreateObjectNoOffset = function(m, x, y, z) return M.entity(3, m, x, y, z, 0.0, true) end
    env.CreateVehicleServerSetter = function(m, _, x, y, z, h) return M.entity(2, m, x, y, z, h, true) end

    -- ox_lib
    env.callbacks, env.commands = {}, {}
    env.lib.callback = { register = function(name, f) env.callbacks[name] = f end }
    env.lib.addCommand = function(name, o, f) env.commands[name] = { options = o, run = f } end

    env.TriggerClientEvent = function(event, target, ...)
        local args = wireAll(...)
        local list = {}
        if target == -1 then for s in pairs(M.players) do list[#list + 1] = s end elseif M.players[target] then list[1] = target end
        for _, s in ipairs(list) do
            local p = M.players[s]
            if event == 'ox_lib:notify' then p.notes[#p.notes + 1] = args[1].description
            elseif p.env then p.env.fire('', event, table.unpack(args, 1, args.n)) end
        end
    end

    -- Framework und Inventar
    env.exports = setmetatable({}, {
        __index = function(_, resource) return options.exports[resource] or error('Kein Export: ' .. tostring(resource)) end,
        __call = function(_, name, f) env.exported[name] = f end,
    })
    loadFiles(env, manifest('shared_scripts'))
    if options.config then options.config(env.Config) end
    loadFiles(env, manifest('server_scripts'))
    return env
end

-- ---------------------------------------------------------------- Client
-- Alles, was hier nicht steht, gibt es als Native ohne Wirkung. Unbekannte Namen sind ein Fehler (options.natives).
local function client(source, natives)
    local p = M.players[source]
    local env = base('client ' .. source)
    p.env = env
    p.answers = { skill = true, progress = true }
    p.targets, p.models, p.zones, p.globals, p.players, p.binds, p.keys, p.nui, p.menus, p.disabled = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
    local called = {}
    env.called = called
    env.IsDuplicityVersion = function() return false end
    env.cache = setmetatable({}, { __index = function(_, k)
        if k == 'ped' then return p.ped
        elseif k == 'serverId' then return source
        elseif k == 'vehicle' then return entities[p.ped].vehicle or false
        elseif k == 'seat' then return entities[p.ped].seat or false
        elseif k == 'weapon' then return p.weapon and joaat(p.weapon) or false end
    end })
    env.LocalPlayer = bag('player:' .. source)
    env.TriggerServerEvent = function(event, ...)
        local a = wireAll(...)
        M.sv.fire(source, event, table.unpack(a, 1, a.n))
    end
    env.SendNUIMessage = function(m) p.nui[#p.nui + 1] = wire(m) end
    p.callbacks = {}
    env.RegisterNUICallback = function(name, f) p.callbacks[name] = f end
    env.SetNuiFocus = function(on) p.focus = on end
    env.RegisterCommand = function(name, f) p.commands = p.commands or {} p.commands[name] = f end

    local def = {
        PlayerId = function() return source end, PlayerPedId = function() return p.ped end, NetworkIsPlayerActive = function() return true end,
        GetPlayerServerId = function(id) return id end, GetPlayerFromServerId = function(id) return M.players[id] and id or -1 end,
        GetPlayerPed = function(id) return M.players[id] and M.players[id].ped or 0 end,
        GetActivePlayers = function() local l = {} for s in pairs(M.players) do l[#l + 1] = s end return l end,
        DoesEntityExist = function(e) return entities[e] ~= nil end, GetEntityModel = function(e) return entities[e] and entities[e].model or 0 end,
        GetEntityCoords = function(e) return (place(e)) end, GetEntityHeading = function(e) return select(2, place(e)) end,
        IsEntityDead = function(e) return entities[e] ~= nil and entities[e].dead == true end, GetEntityHealth = function(e) return entities[e].health or 200 end,
        GetEntitySpeed = function(e) return entities[e].speed or 0.0 end, GetVehicleBodyHealth = function(e) return entities[e].body or 1000.0 end, GetEntityType = function(e) return entities[e] and entities[e].type or 0 end, GetEntityArchetypeName = function(e) return entities[e].name or '' end,
        IsPedAPlayer = function(e) for _, o in pairs(M.players) do if o.ped == e then return true end end return false end, IsPedHuman = function() return true end, IsEntityVisible = function() return true end, DoesEntityHavePhysics = function(e) return entities[e] ~= nil and entities[e].model ~= joaat('prop_ohne_kollision') end,
        IsModelAPed = function(h) return M.peds[h] == true end, IsModelAVehicle = function(h) return M.cars[h] ~= nil end, GetAllVehicleModels = function() local l = {} for _, c in pairs(M.cars) do l[#l + 1] = c.name end return l end,
        GetVehicleClassFromName = function(h) return M.cars[h].class or 1 end, GetDisplayNameFromVehicleModel = function(h) return M.cars[h].name end, GetLabelText = function(name) return M.cars[joaat(name)].label or 'NULL' end,
        IsThisModelACar = function(h) return M.cars[h].kind == nil end, IsThisModelAHeli = function(h) return M.cars[h].kind == 'heli' end, IsThisModelABike = function(h) return M.cars[h].kind == 'bike' end,
        GetPedDrawableVariation = function(e, c) return entities[e].wear and entities[e].wear[c] or 0 end, GetPedTextureVariation = function() return 0 end, SetPedComponentVariation = function(e, c, d) entities[e].wear = entities[e].wear or {} entities[e].wear[c] = d end, TaskStartScenarioInPlace = function(e, s) entities[e].scenario = s end,
        SetEntityDrawOutline = function(e, on) entities[e].outline = on end, GetVehicleClass = function(e) return entities[e].class or 1 end,
        GetVehicleEngineHealth = function(e) return entities[e].engine or 1000.0 end, SetVehicleEngineHealth = function(e, h) entities[e].engine = h end, GetVehiclePetrolTankHealth = function(e) return entities[e].tank or 1000.0 end,
        SetVehiclePetrolTankHealth = function(e, h) entities[e].tank = h end, SetVehicleEngineOn = function(e, on) entities[e].running = on end, HasEntityCollidedWithAnything = function(e) return entities[e].hit == true end,
        IsEntityOnFire = function(e) return entities[e].burning == true end, GetEntitySubmergedLevel = function(e) return entities[e].wet or 0.0 end, DisableControlAction = function(_, c) p.disabled[c] = M.time end,
        SetVehicleDoorsLocked = function(e, l) entities[e].lock = l end, GetVehicleLivery = function(e) return entities[e].props and entities[e].props.livery or 0 end, GetVehicleMod = function(e, i) return i == 11 and entities[e].props and entities[e].props.modEngine or -1 end,
        GetGamePool = function(pool) local l = {} for id, e in pairs(entities) do if pool == 'CObject' and e.type == 3 or pool == 'CPed' and e.type == 1 then l[#l + 1] = id end end return l end, RemoveBlip = function(b) p.gone = (p.gone or 0) + 1 end,
        SetNewWaypoint = function(x, y) p.waypoint = { x, y } end,
        ApplyDamageToPed = function(e, n) entities[e].health = math.max(0, (entities[e].health or 200) - n) end,
        NetworkGetPlayerIndexFromPed = function(e) for id, o in pairs(M.players) do if o.ped == e then return id end end return -1 end,
        GetInteriorFromEntity = function() return 0 end, IsEntityAVehicle = function(e) return entities[e] ~= nil and entities[e].type == 2 end,
        NetworkDoesNetworkIdExist = function(n) return entities[n] ~= nil and entities[n].net == true end, NetworkGetEntityFromNetworkId = function(n) return n end,
        NetworkGetNetworkIdFromEntity = function(e) assert(entities[e] and entities[e].net, 'keine Netzwerk-Entity') return e end,
        NetworkGetEntityIsNetworked = function(e) return entities[e] ~= nil and entities[e].net == true end,
        NetworkHasControlOfEntity = function() return true end, NetworkRequestControlOfEntity = function() return true end,
        IsModelInCdimage = function(h) return h ~= joaat('gibtsnicht') end, DoesAnimDictExist = function() return true end, DoesExtraExist = function() return true end,
        GetModelDimensions = function() return vec(-0.5, -0.5, -0.5), vec(0.5, 0.5, 0.5) end,
        SetEntityCoords = function(e, x, y, z) if entities[e] then entities[e].coords = vec(x, y, z + (entities[e].type == 1 and 1.0 or 0.0)) end end,
        SetEntityCoordsNoOffset = function(e, x, y, z) entities[e].coords = vec(x, y, z) end, SetEntityHeading = function(e, h) entities[e].heading = h % 360 end,
        FreezeEntityPosition = function(e, on) if entities[e] then entities[e].frozen = on end end,
        DeleteEntity = function(e) assert(e == nil or not entities[e] or not entities[e].net or true) entities[e] = nil end,
        AttachEntityToEntity = function(e, to, _, x, y, z, _, _, turn, _, _, _, _, order) assert(entities[e] and entities[to], 'Anhängen ohne Entity') entities[e].attached = { to = to, offset = vec(x, y, z), turn = turn, order = order } end,
        DetachEntity = function(e) if entities[e] and entities[e].attached then entities[e].coords, entities[e].heading = place(e) entities[e].attached = nil end end,
        IsEntityAttached = function(e) return entities[e] ~= nil and entities[e].attached ~= nil end, IsEntityAttachedToEntity = function(e, to) return entities[e].attached ~= nil and entities[e].attached.to == to end,
        GetEntityAttachedTo = function(e) return entities[e].attached and entities[e].attached.to or 0 end,
        GetOffsetFromEntityInWorldCoords = world,
        GetOffsetFromEntityGivenWorldCoords = function(e, x, y, z)
            local c, h = place(e)
            local r, dx, dy = math.rad(h), x - c.x, y - c.y
            return vec(dx * math.cos(r) + dy * math.sin(r), -dx * math.sin(r) + dy * math.cos(r), z - c.z)
        end,
        CreateObjectNoOffset = function(m, x, y, z, net) local e = M.entity(3, m, x, y, z, 0.0, net) entities[e].owner = source return e end,
        CreateVehicle = function(m, x, y, z, h, net) local e = M.entity(2, m, x, y, z, h, net) entities[e].owner = source return e end,
        CreatePed = function(_, m, x, y, z, h, net) local e = M.entity(1, m, x, y, z + 1.0, h, net) entities[e].owner = source return e end,
        SetPedIntoVehicle = function(ped, v, seat) entities[ped].vehicle, entities[ped].seat = v, seat entities[v].seats[seat] = ped end,
        TaskWarpPedIntoVehicle = function(ped, v, seat) entities[ped].vehicle, entities[ped].seat = v, seat entities[v].seats[seat] = ped end,
        ClearPedTasksImmediately = function(ped)
            local e = entities[ped]
            if e.vehicle and entities[e.vehicle] then e.coords = place(ped) entities[e.vehicle].seats[e.seat] = nil end
            e.vehicle, e.seat = nil, nil
        end,
        GetVehiclePedIsIn = function(ped) return entities[ped].vehicle or 0 end, IsPedInAnyVehicle = function(ped) return entities[ped] ~= nil and entities[ped].vehicle ~= nil end,
        GetVehicleMaxNumberOfPassengers = function() return 3 end, IsVehicleSeatFree = function(v, s) return entities[v].seats[s] == nil end,
        IsVehicleDoorDamaged = function(v, d) return entities[v].doors[d] == true end, SetVehicleDoorBroken = function(v, d) entities[v].doors[d] = true end,
        SetVehicleExtra = function(v, x, off) entities[v].extras[x] = not off end, IsVehicleExtraTurnedOn = function(v, x) return entities[v].extras[x] == true end,
        GetEntityBoneIndexByName = function() return 1 end, GetWorldPositionOfEntityBone = function(e) return (place(e)) end, GetPedBoneIndex = function() return 1 end,
        GetGameplayCamRot = function() return p.cam or vec(0.0, 0.0, 0.0) end, GetGameplayCamCoord = function() return place(p.ped) + vec(0.0, 0.0, 0.6) end, GetFrameTime = function() return M.frame or 0.05 end,
        StartExpensiveSynchronousShapeTestLosProbe = function(x, y, z, x2, y2, z2) env.__probe = { vec(x, y, z), vec(x2, y2, z2) } return 1 end,
        -- die Welt ist eine Ebene in Höhe M.ground
        GetShapeTestResult = function()
            if p.aim then return 2, true, p.aim.at, p.aim.normal or vec(0, 0, 1), p.aim.entity or 0 end      -- vom Test vorgegebenes Ziel
            local a, b = env.__probe[1], env.__probe[2]
            if a.z > M.ground and b.z <= M.ground then return 2, true, a + (b - a) * ((a.z - M.ground) / (a.z - b.z)), vec(0, 0, 1), 0 end
            return 2, false, b, vec(0, 0, 0), 0
        end,
        GetGroundZFor_3dCoord = function(_, _, z) return z >= M.ground, M.ground end, GetClosestVehicleNodeWithHeading = function(x, y) return true, vec(x + 3.0, y, M.ground), 90.0 end,
        TestVerticalProbeAgainstAllWater = function(x) return M.water ~= nil and x > M.water, M.ground - 1.0 end, GetWaterHeight = function() return false, 0.0 end,
        IsDisabledControlPressed = function(_, c) if type(p.keys[c]) == 'number' then p.keys[c] = p.keys[c] > 1 and p.keys[c] - 1 or nil return true end return p.keys[c] == true end, IsControlPressed = function(_, c) return p.keys[c] == true end,
        IsDisabledControlJustPressed = function(_, c) if p.keys[c] == 'once' then p.keys[c] = nil return true end return false end,
        GetStreetNameAtCoord = function() return 1, 0 end, GetStreetNameFromHashKey = function() return 'Teststraße' end,
        AddBlipForCoord = function() p.blips = (p.blips or 0) + 1 return p.blips end, AddBlipForRadius = function() p.blips = (p.blips or 0) + 1 return p.blips end,
        StartParticleFxLoopedAtCoord = function() p.fx = (p.fx or 0) + 1 return p.fx end, StartParticleFxLoopedOnEntity = function() p.fx = (p.fx or 0) + 1 p.jets = (p.jets or 0) + 1 return p.fx end,
        DoesParticleFxLoopedExist = function() return true end, StopParticleFxLooped = function() p.fxStopped = (p.fxStopped or 0) + 1 end,
        AddRope = function() p.ropes = (p.ropes or 0) + 1 return p.ropes end, DeleteRope = function() p.ropesGone = (p.ropesGone or 0) + 1 end, RopeAreTexturesLoaded = function() return true end,
        IsEntityPlayingAnim = function() return true end, IsWaypointActive = function() return false end, GetPedMovementClipset = function() return 0 end,
    }
    for name, f in pairs(def) do env[name] = f end
    setmetatable(env, { __index = function(_, name)
        if natives[name] then return function(...) called[name] = (called[name] or 0) + 1 return nil end end
    end })

    -- ox_lib
    local lib = env.lib
    lib.notify = function(d) p.notes[#p.notes + 1] = d.description or d.title end
    lib.showTextUI = function(t) p.textui = t end
    lib.hideTextUI = function() p.textui = nil end
    lib.requestModel, lib.requestAnimDict, lib.requestAnimSet, lib.requestNamedPtfxAsset = function(x) return x end, function(x) return x end, function(x) return x end, function(x) return x end
    lib.progressActive = function() return p.busy == true end
    lib.progressCircle = function(o) p.busy = true coroutine.yield(o.duration) p.busy = false return p.answers.progress end
    lib.skillCheck = function() coroutine.yield(300) if type(p.answers.skill) == 'table' then return table.remove(p.answers.skill, 1) == true end return p.answers.skill end
    lib.alertDialog = function(d) p.notes[#p.notes + 1] = d.header .. ': ' .. d.content return p.answers.dialog or 'confirm' end
    lib.getVehicleProperties = function(e) return wire(entities[e].props or { modEngine = -1 }) end
    lib.setVehicleProperties = function(e, props) entities[e].props = entities[e].props or { modEngine = -1 } for k, v in pairs(props) do entities[e].props[k] = v end return true end
    lib.inputDialog = function(title) p.dialogs = p.dialogs or {} p.dialogs[#p.dialogs + 1] = title return p.answers.input end
    lib.registerContext = function(c) p.menus[c.id] = c end
    lib.showContext = function(id) assert(p.menus[id], 'Menü fehlt: ' .. tostring(id)) p.menu = p.menus[id] end
    lib.registerMenu = function(m) p.menus[m.id] = m end
    lib.showMenu = function(id) p.openMenu = id end
    lib.hideMenu = function() p.openMenu = nil end
    lib.getOpenMenu = function() return p.openMenu end
    lib.onCache = function() end
    lib.addKeybind = function(k) p.binds[k.name] = k k.getCurrentKey = function() return k.defaultKey end return k end
    lib.getClosestPlayer = function(coords, distance)
        local best, gap
        for s, o in pairs(M.players) do
            local d = #(place(o.ped) - coords)
            if s ~= source and d <= distance and (not gap or d < gap) then best, gap = s, d end
        end
        return best
    end
    lib.getNearbyVehicles = function(coords, distance)
        local l = {}
        for id, e in pairs(entities) do if e.type == 2 and #(place(id) - coords) <= distance then l[#l + 1] = { vehicle = id } end end
        return l
    end
    lib.callback = { await = function(name, _, ...)
        local f = assert(M.sv.callbacks[name], 'Callback fehlt: ' .. name)
        local args, result = wireAll(...), nil
        spawn(M.sv, function() result = wireAll(f(source, table.unpack(args, 1, args.n))) end)
        while not result do coroutine.yield(0) end
        return table.unpack(result, 1, result.n)
    end }

    local target = {
        addModel = function(_, models, options) for _, m in ipairs(hasList(models)) do p.models[joaat(m)] = p.models[joaat(m)] or {} for _, o in ipairs(options) do table.insert(p.models[joaat(m)], o) end end end,
        addLocalEntity = function(_, e, options) p.targets[e] = options end, removeLocalEntity = function(_, e) p.targets[e] = nil end,
        addSphereZone = function(_, z) p.zoneId = (p.zoneId or 0) + 1 p.zones[p.zoneId] = z return p.zoneId end, removeZone = function(_, id) assert(p.zones[id], 'Zone fehlt') p.zones[id] = nil end,
        addGlobalPlayer = function(_, options) for _, o in ipairs(options) do p.players[#p.players + 1] = o end end,
        addGlobalVehicle = function(_, options) for _, o in ipairs(options) do p.globals[#p.globals + 1] = o end end,
    }
    local inventory = {
        Search = function(_, _, item) return M.inventory.count(source, item) end, closeInventory = function() end, Items = function() return nil end,
    }
    env.exports = setmetatable({}, {
        __index = function(_, r) return r == 'ox_target' and target or r == 'ox_inventory' and inventory or error('Kein Export: ' .. tostring(r)) end,
        __call = function(_, name, f) env.exported[name] = f end,
    })
    loadFiles(env, manifest('shared_scripts'))
    loadFiles(env, manifest('client_scripts'))
    return env
end

function M.join(source, options, natives)
    local c = options.coords or vec(0.0, 0.0, M.ground + 1.0)
    M.players[source] = {
        source = source, name = 'Spieler ' .. source, ped = M.entity(1, 'mp_m_freemode_01', c.x, c.y, c.z, 0.0, true), job = options.job or { name = 'unemployed', grade = 0 }, admin = options.admin,
        items = {}, notes = {}, money = 0,
    }
    client(source, natives)
    return M.players[source]
end

function M.leave(source)
    local p = M.players[source]
    p.env.__dead = true
    M.sv.fire(source, 'playerDropped', 'Test')
    entities[p.ped] = nil
    M.players[source] = nil
    bags['player:' .. source] = nil
end

-- Alle Optionen, die ein Spieler an einem Ding gerade sieht: nach Beschriftung
function M.options(p, entity)
    local out = {}
    local function add(list, e)
        for _, o in ipairs(list or {}) do
            if (not o.items or M.inventory.count(p.source, o.items) > 0) and (not o.canInteract or o.canInteract(e, 1.0, place(e), o.name)) then out[o.label] = { option = o, entity = e } end
        end
    end
    if type(entity) == 'table' then add(entity.options, p.ped) return out end
    add(p.targets[entity], entity)
    add(p.models[entities[entity].model], entity)
    if entities[entity].type == 2 then add(p.globals, entity) end
    for _, o in pairs(M.players) do if o.ped == entity then add(p.players, entity) end end
    return out
end

function M.choose(p, entity, label)
    local found = M.options(p, entity)[label]
    if not found then
        local names = {}
        for name in pairs(M.options(p, entity)) do names[#names + 1] = name end
        error(('Option "%s" fehlt, da sind: %s'):format(label, table.concat(names, ', ')), 2)
    end
    return M.await(p.env, found.option.onSelect, { entity = found.entity })
end

return M
