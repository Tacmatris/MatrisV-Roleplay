-- Trage, Rollstuhl und Krücken. Bedienen dürfen sie nur die Jobs aus Config.MedicalJobs (Feuerwehr und Rettungsdienst),
-- das prüft jede einzelne Aktion hier. Patienten dürfen nur aufstehen.
Medical = {}
local cfg, items = Config.Medical, Config.Items
local gear = {}        -- [netId] = { entity, kind = 'stretcher' | 'wheelchair', owner, item, pusher, patient, vehicle, used }
local crutches = {}    -- [source] = Ende (os.time)

local loadVehicles = {}
for model, data in pairs(cfg.stretcher.vehicles) do loadVehicles[joaat(model) & 0xFFFFFFFF] = data end

local function get(netId)
    local g = gear[math.tointeger(tonumber(netId) or 0)]
    if g and DoesEntityExist(g.entity) then return g end
end

local function allowed(source)
    if not FW.isMedic(source) then return false, 'Das dürfen nur Feuerwehr und Rettungsdienst.' end
    if FW.inVehicle(source) then return false, 'Steig erst aus.' end
    return true
end

-- Zustand für die Anzeige der Optionen bei allen Clients
local function publish(g)
    g.used = os.time()
    Entity(g.entity).state:set('ms_firejob_med', { kind = g.kind, pusher = g.pusher, patient = g.patient, loaded = g.vehicle ~= nil }, true)
end

local function reach(source, g) return FW.near(source, GetEntityCoords(g.entity), 4.5) end

function Medical.stretcherNear(coords, distance)
    for net, g in pairs(gear) do
        if g.kind == 'stretcher' and not g.patient and not g.vehicle and DoesEntityExist(g.entity) and #(GetEntityCoords(g.entity) - coords) <= distance then return net end
    end
end

function Medical.loaded(netId)
    local g = get(netId)
    return g ~= nil and g.vehicle ~= nil
end

-- Das Modell der Trage kommt aus einer eigenen Resource, sonst nehmen wir das Krankenbett
local function hasModel()
    for _, resource in ipairs(cfg.stretcher.resources) do
        if GetResourceState(resource) == 'started' then return true end
    end
    return false
end

local function spawn(source, kind, fromItem)
    local n = 0
    for _, g in pairs(gear) do if g.owner == source and DoesEntityExist(g.entity) then n = n + 1 end end
    if n >= cfg.maxPerPlayer then return nil, 'Du hast schon genug davon draußen.' end
    local coords, ped = FW.coords(source)
    local h = GetEntityHeading(ped)
    local at = coords + vec3(-math.sin(math.rad(h)) * 1.6, math.cos(math.rad(h)) * 1.6, 0.0)

    local entity
    if kind == 'stretcher' and hasModel() then
        entity = CreateVehicleServerSetter(joaat(cfg.stretcher.model), 'automobile', at.x, at.y, at.z, h)
    else
        entity = CreateObjectNoOffset(joaat(kind == 'stretcher' and cfg.stretcher.fallback or cfg.wheelchair.model), at.x, at.y, at.z - 0.5, true, true, false)
    end
    local tries = 0
    while entity ~= 0 and not DoesEntityExist(entity) and tries < 40 do Wait(50) tries = tries + 1 end
    if entity == 0 or not DoesEntityExist(entity) then return nil, 'Das Gerät konnte nicht bereitgestellt werden.' end
    SetEntityHeading(entity, h)
    SetEntityRoutingBucket(entity, GetPlayerRoutingBucket(source))
    if SetEntityOrphanMode then SetEntityOrphanMode(entity, 2) end
    local net = NetworkGetNetworkIdFromEntity(entity)
    gear[net] = { net = net, entity = entity, kind = kind, owner = source, item = fromItem }
    publish(gear[net])
    TriggerClientEvent('ms_firejob:med:ground', source, net, kind)
    return gear[net]
end

local function standUp(g)
    local patient = g.patient
    if not patient then return end
    g.patient = nil
    publish(g)
    TriggerClientEvent('ms_firejob:med:up', patient, g.net)
end

local function release(g)
    if not g.pusher then return end
    TriggerClientEvent('ms_firejob:med:release', g.pusher, g.net, g.kind)
    g.pusher = nil
    publish(g)
end

local function delete(g)
    standUp(g)
    release(g)
    gear[g.net] = nil
    if DoesEntityExist(g.entity) then DeleteEntity(g.entity) end
end

for kind, item in pairs({ stretcher = items.stretcher, wheelchair = items.wheelchair }) do
    FW.item(item, function(source)
        local ok, reason = allowed(source)
        if not ok then return FW.notify(source, 'error', reason) end
        FW.action(source, { label = kind == 'stretcher' and 'Trage aufbauen' or 'Rollstuhl aufklappen', time = 2500, anim = 'pickup', finish = function()
            if not Inv.remove(source, item, 1) then return false, 'Das hast du nicht mehr dabei.' end
            local g, why = spawn(source, kind, true)
            if not g then Inv.add(source, item, 1) return false, why end
            return true
        end })
    end)
end

FW.on('med', {
    push = function(source, netId)
        local ok, reason = allowed(source)
        local g = get(netId)
        if not ok then return false, reason end
        if not g or not reach(source, g) then return false, 'Du bist zu weit weg.' end
        if g.pusher or g.patient == source then return false, 'Das schiebt schon jemand.' end
        for _, other in pairs(gear) do if other.pusher == source then return false, 'Du schiebst schon etwas.' end end
        g.vehicle, g.pusher = nil, source
        publish(g)
        TriggerClientEvent('ms_firejob:med:push', source, g.net, g.kind)
        return true
    end,

    release = function(source)
        for _, g in pairs(gear) do
            if g.pusher == source then release(g) return true end
        end
        return false
    end,

    -- Trage in den Rettungswagen
    load = function(source, netId, vehicleNet)
        local ok, reason = allowed(source)
        local g, vehicle = get(netId), FW.vehicle(vehicleNet)
        if not ok then return false, reason end
        local place = vehicle and loadVehicles[GetEntityModel(vehicle) & 0xFFFFFFFF]
        if not g or g.kind ~= 'stretcher' or not place then return false, 'In dieses Fahrzeug passt keine Trage.' end
        if not reach(source, g) or not FW.near(source, GetEntityCoords(vehicle), 9.0) then return false, 'Du bist zu weit weg.' end
        for _, other in pairs(gear) do if other.vehicle == vehicleNet and DoesEntityExist(other.entity) then return false, 'Dort steht schon eine Trage.' end end
        g.pusher, g.vehicle = nil, vehicleNet
        publish(g)
        TriggerClientEvent('ms_firejob:med:load', source, g.net, vehicleNet, place.depth, place.height)
        return true, 'Trage verstaut.'
    end,

    -- Trage aus dem Rettungswagen: die verstaute, sonst eine neue aus der Beladung
    unload = function(source, vehicleNet)
        local ok, reason = allowed(source)
        local vehicle = FW.vehicle(vehicleNet)
        if not ok then return false, reason end
        if not vehicle or not loadVehicles[GetEntityModel(vehicle) & 0xFFFFFFFF] or not FW.near(source, GetEntityCoords(vehicle), 9.0) then return false, 'Du bist zu weit weg.' end
        for _, g in pairs(gear) do if g.pusher == source then return false, 'Du schiebst schon etwas.' end end
        local found
        for _, g in pairs(gear) do if g.vehicle == vehicleNet and DoesEntityExist(g.entity) then found = g break end end
        if not found then
            local why
            found, why = spawn(source, 'stretcher', false)
            if not found then return false, why end
        end
        found.vehicle, found.pusher = nil, source
        publish(found)
        TriggerClientEvent('ms_firejob:med:push', source, found.net, found.kind)
        return true
    end,

    -- Nächste Person auf die Trage oder in den Rollstuhl
    lay = function(source, netId, target, pose)
        local ok, reason = allowed(source)
        local g = get(netId)
        target = math.tointeger(tonumber(target) or 0)
        if not ok then return false, reason end
        if not g or not reach(source, g) then return false, 'Du bist zu weit weg.' end
        if g.patient then return false, 'Da liegt schon jemand.' end
        if not target or target == g.pusher or not GetPlayerName(target) or not FW.near(target, GetEntityCoords(g.entity), 5.0) or FW.inVehicle(target) then
            return false, 'Es ist niemand nah genug.'
        end
        for _, other in pairs(gear) do if other.patient == target then return false, 'Die Person liegt schon woanders.' end end
        pose = math.floor(Util.number(pose, 1, #cfg.stretcher.poses) or 1)
        g.patient = target
        publish(g)
        TriggerClientEvent('ms_firejob:med:lie', target, g.net, g.kind, pose)
        return true
    end,

    -- Aufstehen: Patient selbst oder ein Sanitäter
    up = function(source, netId)
        local g = get(netId)
        if not g or not g.patient then return false end
        if g.patient ~= source and (not FW.isMedic(source) or not reach(source, g)) then return false, 'Das dürfen nur Feuerwehr und Rettungsdienst.' end
        standUp(g)
        return true
    end,

    remove = function(source, netId)
        local ok, reason = allowed(source)
        local g = get(netId)
        if not ok then return false, reason end
        if not g or not reach(source, g) then return false, 'Du bist zu weit weg.' end
        if g.patient or g.pusher then return false, 'Das wird gerade benutzt.' end
        if g.item and not Inv.add(source, g.kind == 'stretcher' and items.stretcher or items.wheelchair, 1) then return false, 'Kein Platz im Inventar.' end
        delete(g)
        return true, 'Weggeräumt.'
    end,

    -- Krücken verordnen und abnehmen
    crutch = function(source, target, minutes)
        local ok, reason = allowed(source)
        target = math.tointeger(tonumber(target) or 0)
        if not ok then return false, reason end
        if not target or not GetPlayerName(target) or not FW.near(source, FW.coords(target), 4.0) then return false, 'Es ist niemand nah genug.' end
        if crutches[target] then
            Medical.dropCrutch(target)
            Inv.add(source, items.crutch, 1)
            return true, 'Krücken abgenommen.'
        end
        minutes = Util.number(minutes, cfg.crutch.minutes[1], cfg.crutch.minutes[2]) or cfg.crutch.default
        if not Inv.remove(source, items.crutch, 1) then return false, 'Du hast keine Krücken dabei.' end
        crutches[target] = os.time() + math.floor(minutes * 60)
        Attach.set(target, 'crutch', true)
        TriggerClientEvent('ms_firejob:med:crutch', target, true)
        FW.notify(target, 'inform', ('Du brauchst für %d Minuten Krücken.'):format(minutes))
        return true, 'Krücken angepasst.'
    end,
})

function Medical.dropCrutch(source)
    if not crutches[source] then return end
    crutches[source] = nil
    Attach.set(source, 'crutch', false)
    TriggerClientEvent('ms_firejob:med:crutch', source, false)
end

-- Sanitäter benutzt Krücken: nächste Person, wenn keine da ist er selbst
FW.item(items.crutch, function(source)
    local ok, reason = allowed(source)
    if not ok then return FW.notify(source, 'error', reason) end
    TriggerClientEvent('ms_firejob:med:prescribe', source)
end)

CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for source, ends in pairs(crutches) do
            if ends <= now then
                Medical.dropCrutch(source)
                FW.notify(source, 'success', 'Du kannst wieder ohne Krücken laufen.')
            end
        end
        for net, g in pairs(gear) do
            if not DoesEntityExist(g.entity) then
                if g.patient then TriggerClientEvent('ms_firejob:med:up', g.patient, net) end
                gear[net] = nil
            elseif not g.pusher and not g.patient and not g.vehicle and now - g.used > cfg.lifetime * 60 then
                delete(g)
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local source = source
    crutches[source] = nil
    for _, g in pairs(gear) do
        if g.pusher == source then g.pusher = nil publish(g) end
        if g.patient == source then g.patient = nil publish(g) end
    end
end)
AddEventHandler('ms_firejob:offDuty', function(source)
    for _, g in pairs(gear) do if g.pusher == source and not FW.isMedic(source) then release(g) end end
end)
AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for _, g in pairs(gear) do if DoesEntityExist(g.entity) then DeleteEntity(g.entity) end end
end)

-- Für Krankenhaus-Scripts: exports.ms_firejob:SetCrutch(source, 15) oder SetCrutch(source, false)
exports('SetCrutch', function(target, minutes)
    if not minutes then return Medical.dropCrutch(target) end
    crutches[target] = os.time() + math.floor(minutes * 60)
    Attach.set(target, 'crutch', true)
    TriggerClientEvent('ms_firejob:med:crutch', target, true)
end)
