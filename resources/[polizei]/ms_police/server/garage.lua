-- Dienstfahrzeuge, die gerade draußen sind: fleet[Kennzeichen] = { entity, plate, unit, owner, name, driver, ready, opened }
-- unit ist der Eintrag aus dem Fuhrpark (server/fleet.lua). ready = das gespeicherte Tuning ist am Fahrzeug, erst dann wird neues gespeichert.
local fleet = {}
local busy = {}
local reserved = {}   -- [Kennzeichen] = true, solange es gerade ausgeparkt wird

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

-- Alles für das Menü: Fahrzeuge des eigenen Jobs in dieser Garage, wer sie gerade fährt, und für Käufer die Kasse
lib.callback.register('ms_police:garage:open', function(source, garageId)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    if not xPlayer then return nil end

    local list = {}
    for i, unit in ipairs(Fleet.list(garage, xPlayer.job.name)) do
        local entry = fleet[unit.plate]
        if entry and not exists(entry) then
            fleet[unit.plate], entry = nil, nil
        end
        local c = entry and GetEntityCoords(entry.entity)
        list[i] = {
            id = unit.id, plate = unit.plate, label = unit.label, grade = unit.grade, model = unit.model, type = unit.type, category = unit.category,
            sell = Fleet.sellPrice(unit),
            out = entry and { name = entry.name, own = entry.owner == xPlayer.identifier, x = c.x, y = c.y } or nil,
        }
    end
    local buyer = Fleet.isBuyer(xPlayer)
    return { units = list, buyer = buyer, balance = buyer and Treasury.balance(xPlayer.job.name) or nil }
end)

-- Käufer an der Garage? Gibt Garage, xPlayer und bei einer id das Fahrzeug zurück, sonst nil und den Grund
local function buyerAt(source, garageId, id)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    if not xPlayer or not Fleet.isBuyer(xPlayer) then return nil, 'Dafür hast du keine Berechtigung.' end
    if not Police.near(source, garage.ped.coords, 8.0) then return nil, 'Du bist zu weit von der Garage weg.' end
    local unit = id and Fleet.unit(id)
    if id and (not unit or unit.job ~= xPlayer.job.name) then return nil, 'Dieses Fahrzeug gibt es nicht mehr.' end
    return garage, xPlayer, unit
end

lib.callback.register('ms_police:fleet:buy', function(source, garageId, index, model, price)
    local garage, xPlayer = buyerAt(source, garageId)
    if not garage then return false, xPlayer end
    if not Police.throttle(source, 'fleet', 1000) then return false, 'Einen Moment bitte.' end
    return Fleet.buy(source, xPlayer, garage, index, model, price)
end)

lib.callback.register('ms_police:fleet:sell', function(source, garageId, id)
    local garage, reason, unit = buyerAt(source, garageId, id or 0)
    if not garage then return false, reason end
    if reserved[unit.plate] or fleet[unit.plate] and exists(fleet[unit.plate]) then return false, 'Das Fahrzeug ist gerade unterwegs.' end
    fleet[unit.plate] = nil
    return Fleet.sell(source, unit)
end)

lib.callback.register('ms_police:fleet:edit', function(source, garageId, id, label, grade)
    local garage, reason, unit = buyerAt(source, garageId, id or 0)
    if not garage then return false, reason end
    return Fleet.edit(unit, label, grade)
end)

lib.callback.register('ms_police:garage:spawn', function(source, garageId, id)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    local unit = xPlayer and Fleet.unit(id)
    if not unit or unit.job ~= xPlayer.job.name or not Fleet.isIn(unit, garage) then return nil, 'Dafür hast du keine Berechtigung.' end
    if xPlayer.job.grade < unit.grade then return nil, 'Dein Rang reicht dafür nicht.' end
    if not Police.near(source, garage.ped.coords, 8.0) then return nil, 'Du bist zu weit von der Garage weg.' end
    if busy[source] then return nil, 'Einen Moment bitte.' end
    if #ownVehicles(xPlayer.identifier) >= Config.Garage.maxPerOfficer then
        return nil, 'Du hast schon ein Dienstfahrzeug draußen.'
    end

    if reserved[unit.plate] or fleet[unit.plate] and exists(fleet[unit.plate]) then return nil, 'Das Fahrzeug ist schon unterwegs.' end

    local spawn = freeSpawn(garage)
    if not spawn then return nil, 'Alle Stellplätze sind belegt.' end

    busy[source] = true
    fleet[unit.plate] = nil
    local plate = unit.plate
    local entry = { plate = plate, unit = unit, owner = xPlayer.identifier, name = xPlayer.getName(), driver = source, ready = false }
    reserved[plate] = true
    local entity = CreateVehicleServerSetter(joaat(unit.model), unit.type, spawn.x, spawn.y, spawn.z, spawn.w)
    local tries = 0
    while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 40 do
        Wait(50)
        tries = tries + 1
    end
    busy[source], reserved[plate] = nil, nil

    if not entity or entity == 0 or not DoesEntityExist(entity) then
        return nil, 'Das Fahrzeug konnte nicht bereitgestellt werden.'
    end

    SetVehicleNumberPlateText(entity, plate)
    if SetEntityOrphanMode then SetEntityOrphanMode(entity, 2) end -- bleibt stehen, auch wenn niemand in der Nähe ist

    entry.entity = entity
    fleet[plate] = entry
    Entity(entity).state:set('ms_police_plate', plate, true)

    local ok, err = pcall(Config.GiveKeysServer, source, entity, plate, unit.job)
    if not ok then print(('[ms_police] Config.GiveKeysServer: %s'):format(err)) end

    return { netId = NetworkGetNetworkIdFromEntity(entity), plate = plate, label = unit.label, props = unit.props }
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
    if not garage.jobs[entry.unit.job] then return false, 'Dieses Fahrzeug gehört nicht in diese Garage.' end
    if not force and hasItems(entry) then return false, 'items' end

    fleet[entry.plate] = nil
    DeleteEntity(entity)
    Fleet.move(entry.unit, garage.id)
    return true
end)

-- Verlorenes oder zerstörtes Fahrzeug: steht danach wieder in der Garage, mit dem zuletzt gespeicherten Tuning
lib.callback.register('ms_police:garage:lost', function(source, garageId, plate)
    local garage = findGarage(garageId)
    local xPlayer = garage and Police.officer(source, garage.jobs)
    local entry = fleet[plate]
    local allowed = xPlayer and entry and entry.unit.job == xPlayer.job.name and (entry.owner == xPlayer.identifier or Fleet.isBuyer(xPlayer))
    if not allowed then return false, 'Das Fahrzeug ist nicht auf dich gemeldet.' end

    if exists(entry) then
        for seat = -1, 6 do
            if GetPedInVehicleSeat(entry.entity, seat) ~= 0 then return false, 'In dem Fahrzeug sitzt noch jemand.' end
        end
        DeleteEntity(entry.entity)
    end
    fleet[plate] = nil
    return true
end)

-- ---------------------------------------------------------------------------
-- Tuning vom Fahrer
-- ---------------------------------------------------------------------------
local function entryOf(netId)
    netId = math.tointeger(tonumber(netId))
    local entity = netId and NetworkGetEntityFromNetworkId(netId) or 0
    if entity == 0 or not DoesEntityExist(entity) then return nil end
    local entry = fleet[Entity(entity).state.ms_police_plate or '']
    return entry and entry.entity == entity and entry or nil
end

-- Neuer Fahrer. Gibt true und, falls das Tuning noch nicht am Fahrzeug ist, das Tuning zurück.
lib.callback.register('ms_police:fleet:enter', function(source, netId)
    local entry = entryOf(netId)
    if not entry or GetPedInVehicleSeat(entry.entity, -1) ~= GetPlayerPed(source) then return false end
    entry.driver = source
    return true, not entry.ready and entry.unit.props or nil
end)

lib.callback.register('ms_police:fleet:ready', function(source, netId)
    local entry = entryOf(netId)
    if not entry or entry.driver ~= source then return false end
    entry.ready = true
    return true
end)

lib.callback.register('ms_police:fleet:tuning', function(source, netId, props)
    local entry = entryOf(netId)
    if not entry or not entry.ready or entry.driver ~= source or not Police.near(source, GetEntityCoords(entry.entity), 30.0) then return false end
    Fleet.saveTuning(entry.unit, props)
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
