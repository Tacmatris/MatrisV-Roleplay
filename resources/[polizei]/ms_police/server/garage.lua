-- Dienstfahrzeuge: fleet[Kennzeichen] = { entity, owner, garage, label, opened }
local fleet = {}
local busy = {}

local function findGarage(id)
    for _, garage in ipairs(Config.Garages) do
        if garage.id == id then return garage end
    end
end

local function exists(entry)
    -- Der Statebag statt des Kennzeichens: das setzt FiveM verzögert, und Entity-Nummern werden wiederverwendet
    return DoesEntityExist(entry.entity) and Entity(entry.entity).state.ms_police_plate == entry.plate
end

local function ownVehicles(identifier)
    local list = {}
    for plate, entry in pairs(fleet) do
        if not exists(entry) then
            fleet[plate] = nil
        elseif entry.owner == identifier then
            list[#list + 1] = entry
        end
    end
    return list
end

local function newPlate()
    local prefix = Config.Garage.platePrefix:sub(1, 5):upper()
    local digits = 8 - #prefix
    local plate
    repeat
        plate = prefix
        for _ = 1, digits do plate = plate .. math.random(0, 9) end
    until not fleet[plate]
    return plate
end

local function freeSpawn(garage)
    local vehicles = GetAllVehicles()
    for _, spawn in ipairs(garage.spawns) do
        local free = true
        for _, vehicle in ipairs(vehicles) do
            if #(GetEntityCoords(vehicle) - vec3(spawn.x, spawn.y, spawn.z)) < 2.8 then
                free = false
                break
            end
        end
        if free then return spawn end
    end
end

lib.callback.register('ms_police:garage:out', function(source, garageId)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    if not xPlayer then return {} end

    local list = {}
    for _, entry in ipairs(ownVehicles(xPlayer.identifier)) do
        local c = GetEntityCoords(entry.entity)
        list[#list + 1] = { plate = entry.plate, label = entry.label, x = c.x, y = c.y }
    end
    return list
end)

lib.callback.register('ms_police:garage:spawn', function(source, garageId, index, model)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    local vehicle = garage and garage.vehicles and garage.vehicles[index]
    if not xPlayer or not vehicle then return nil, 'Dafür hast du keine Berechtigung.' end
    if model and model ~= vehicle.model then return nil, 'Die Garage wurde gerade geändert, öffne sie noch einmal.' end
    if xPlayer.job.grade < (vehicle.grade or 0) then return nil, 'Dein Rang reicht dafür nicht.' end
    if not Police.near(source, garage.ped.coords, 8.0) then return nil, 'Du bist zu weit von der Garage weg.' end
    if busy[source] then return nil, 'Einen Moment bitte.' end
    if #ownVehicles(xPlayer.identifier) >= Config.Garage.maxPerOfficer then
        return nil, 'Du hast schon ein Dienstfahrzeug draußen.'
    end

    local spawn = freeSpawn(garage)
    if not spawn then return nil, 'Alle Stellplätze sind belegt.' end

    busy[source] = true
    local entity = CreateVehicleServerSetter(joaat(vehicle.model), vehicle.type or 'automobile', spawn.x, spawn.y, spawn.z, spawn.w)
    local tries = 0
    while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 40 do
        Wait(50)
        tries = tries + 1
    end
    busy[source] = nil

    if not entity or entity == 0 or not DoesEntityExist(entity) then
        return nil, 'Das Fahrzeug konnte nicht bereitgestellt werden.'
    end

    local plate = newPlate()
    SetVehicleNumberPlateText(entity, plate)
    if SetEntityOrphanMode then SetEntityOrphanMode(entity, 2) end -- bleibt stehen, auch wenn niemand in der Nähe ist

    fleet[plate] = { entity = entity, plate = plate, owner = xPlayer.identifier, garage = garage.id, label = vehicle.label }
    Entity(entity).state:set('ms_police_plate', plate, true)

    local ok, err = pcall(Config.GiveKeysServer, source, entity, plate)
    if not ok then print(('[ms_police] Config.GiveKeysServer: %s'):format(err)) end

    return { netId = NetworkGetNetworkIdFromEntity(entity), plate = plate }
end)

-- Hat jemand Kofferraum oder Handschuhfach geöffnet, vor dem Einparken nachsehen, ob etwas drinliegt
function Police.inventoryOpened(plate)
    local entry = fleet[plate]
    if entry then entry.opened = true end
end

local function hasItems(entry)
    if not entry.opened then return false end
    for _, kind in ipairs({ 'trunk', 'glove' }) do
        local ok, items = pcall(function() return exports.ox_inventory:GetInventoryItems(kind .. entry.plate) end)
        if ok and type(items) == 'table' and next(items) then return true end
    end
    return false
end

lib.callback.register('ms_police:garage:store', function(source, garageId, force)
    local garage = findGarage(garageId)
    if not garage or not Police.officer(source, garage.jobs) then return false, 'Dafür hast du keine Berechtigung.' end

    local coords, ped = Police.coords(source)
    local entity = ped and GetVehiclePedIsIn(ped, false) or 0
    if entity == 0 or GetPedInVehicleSeat(entity, -1) ~= ped then return false, 'Du musst am Steuer sitzen.' end

    local near = false
    for _, point in ipairs(garage.returns) do
        if #(coords - point) <= Config.Garage.returnRadius + 4.0 then near = true end
    end
    if not near then return false, 'Du bist zu weit von der Garage weg.' end

    local entry = fleet[Entity(entity).state.ms_police_plate or '']
    if not entry or entry.entity ~= entity then return false, 'Das ist kein Dienstfahrzeug.' end
    if not force and hasItems(entry) then return false, 'items' end

    fleet[entry.plate] = nil
    DeleteEntity(entity)
    return true
end)

-- Verlorenes oder zerstörtes Fahrzeug abmelden
lib.callback.register('ms_police:garage:lost', function(source, garageId, plate)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    local entry = fleet[plate]
    if not xPlayer or not entry or entry.owner ~= xPlayer.identifier then return false, 'Das Fahrzeug ist nicht auf dich gemeldet.' end

    if exists(entry) then
        for seat = -1, 6 do
            if GetPedInVehicleSeat(entry.entity, seat) ~= 0 then return false, 'In dem Fahrzeug sitzt noch jemand.' end
        end
        DeleteEntity(entry.entity)
    end
    fleet[plate] = nil
    return true
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, entry in pairs(fleet) do
        if exists(entry) then DeleteEntity(entry.entity) end
    end
end)
