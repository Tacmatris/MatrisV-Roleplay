-- Fahrzeughalle: Einsatzfahrzeuge aus- und einparken, kaufen und verkaufen. Den Fuhrpark selbst verwaltet server/fleet.lua.
Garage = {}
local cfg = Config.Garage
-- out[Kennzeichen] = { entity, plate, owner, name, unit, driver, ready }
-- ready = das gespeicherte Tuning ist am Fahrzeug, erst dann wird neues gespeichert
local out, busy, reserved = {}, {}, {}

local function exists(entry)
    return entry ~= nil and DoesEntityExist(entry.entity) and Entity(entry.entity).state.ms_firejob_plate == entry.plate
end

local function outside(plate)
    if exists(out[plate]) then return out[plate] end
    out[plate] = nil
end

-- Unterwegs oder gerade beim Ausparken
function Garage.outside(plate) return reserved[plate] or outside(plate) end

-- Nach einem Neustart des Scripts stehen Fahrzeuge noch draußen
CreateThread(function()
    Fleet.wait()
    for _, vehicle in ipairs(GetAllVehicles()) do
        local plate = Entity(vehicle).state.ms_firejob_plate
        if plate and not out[plate] then out[plate] = { entity = vehicle, plate = plate, name = 'unbekannt', unit = Fleet.byPlate(plate), ready = true } end
    end
end)

local function own(identifier)
    local n = 0
    for plate in pairs(out) do
        local entry = outside(plate)
        if entry and entry.owner == identifier then n = n + 1 end
    end
    return n
end

-- Der nächste freie Ausparkpunkt zur Garage, an der man steht
local function freeSpawn(station, garage)
    local vehicles, spawns = GetAllVehicles(), {}
    for i, s in ipairs(station.spawnPoints) do spawns[i] = { s, #(vec3(s.x, s.y, s.z) - vec3(garage.x, garage.y, garage.z)) } end
    table.sort(spawns, function(a, b) return a[2] < b[2] end)
    for _, entry in ipairs(spawns) do
        local spawn = entry[1]
        local free = true
        for _, vehicle in ipairs(vehicles) do
            if #(GetEntityCoords(vehicle) - vec3(spawn.x, spawn.y, spawn.z)) < 4.0 then free = false break end
        end
        if free then return spawn end
    end
end

-- Steht die Person im Dienst an der Garage? leader = nur für die Leitung
local function at(source, stationId, index, leader)
    if not FW.isFire(source) then return nil, 'Dafür hast du keine Berechtigung.' end
    local station, point = Stations.at(source, stationId, 'garages', index, 6.0)
    if not station then return nil, 'Du bist zu weit von der Garage weg.' end
    local player = Bridge.player(source)
    if leader and not (Fleet.active() and Bridge.isBoss(source)) then return nil, 'Das darf nur die Leitung.' end
    return station, player, point
end

FW.on('garage', {
    -- Alles für das Menü
    open = function(source, stationId, index)
        local station, player = at(source, stationId, index)
        if not station then return false, player end
        local data = { label = station.label, units = {} }
        if Fleet.active() then
            for i, unit in ipairs(Fleet.list(player.job.name, station)) do
                local entry = outside(unit.plate)
                local c = entry and GetEntityCoords(entry.entity)
                data.units[i] = {
                    id = unit.id, plate = unit.plate, label = unit.label, grade = unit.grade, model = unit.model, type = unit.type, sell = Fleet.sellPrice(unit),
                    out = entry and { name = entry.name, own = entry.owner == player.identifier, x = c.x, y = c.y } or nil,
                }
            end
            data.fleet, data.buyer = true, Bridge.isBoss(source)
            data.balance = data.buyer and Treasury.balance(player.job.name) or nil
            data.offers = data.buyer and Stations.vehicles() or nil
        else
            for i, v in ipairs(Stations.vehicles()) do data.units[i] = { id = v.id, label = v.label, grade = v.grade, model = v.model, type = v.type } end
        end
        return true, data
    end,

    spawn = function(source, stationId, index, id)
        local station, player, garage = at(source, stationId, index)
        if not station then return false, player end
        local unit, entry
        if Fleet.active() then
            unit = Fleet.unit(id, player.job.name, station)
            entry = unit
        else
            entry = Stations.vehicle(id)
        end
        if not entry then return false, 'Dieses Fahrzeug gibt es nicht mehr.' end
        if player.job.grade < (entry.grade or 0) then return false, 'Dein Rang reicht dafür nicht.' end
        if own(player.identifier) >= cfg.maxPerPlayer then return false, 'Du hast schon ein Fahrzeug draußen. Park es erst ein.' end
        local plate = unit and unit.plate or Fleet.newPlate(out)
        if busy[source] or not plate then return false end
        if reserved[plate] or outside(plate) then return false, 'Das Fahrzeug ist schon unterwegs.' end
        local spawn = freeSpawn(station, garage)
        if not spawn then return false, #station.spawnPoints == 0 and 'Diese Wache hat noch keinen Ausparkpunkt.' or 'Alle Stellplätze sind belegt.' end

        busy[source], reserved[plate] = true, true
        local entity = CreateVehicleServerSetter(joaat(entry.model), entry.type or 'automobile', spawn.x, spawn.y, spawn.z, spawn.h)
        local tries = 0
        while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 40 do Wait(50) tries = tries + 1 end
        busy[source], reserved[plate] = nil, nil
        if not entity or entity == 0 or not DoesEntityExist(entity) then return false, 'Das Fahrzeug konnte nicht bereitgestellt werden.' end

        SetVehicleNumberPlateText(entity, plate)
        if SetEntityOrphanMode then SetEntityOrphanMode(entity, 2) end -- bleibt stehen, auch wenn niemand in der Nähe ist
        out[plate] = { entity = entity, plate = plate, owner = player.identifier, name = player.name, unit = unit, driver = source }
        Entity(entity).state:set('ms_firejob_plate', plate, true)
        local ok, err = pcall(Config.GiveKeysServer, source, entity, plate, player.job.name)
        if not ok then print(('^3[ms_firejob] Config.GiveKeysServer: %s^0'):format(err)) end
        return true, ('%s steht bereit.'):format(entry.label), {
            netId = NetworkGetNetworkIdFromEntity(entity), plate = plate, props = unit and unit.props, livery = not unit and entry.livery or nil, extras = not unit and entry.extras or nil,
        }
    end,

    store = function(source, stationId, index)
        local station, _, garage = at(source, stationId, index)
        if not station then return false, 'Du bist zu weit von der Garage weg.' end
        local best, gap
        for plate in pairs(out) do
            local entry = outside(plate)
            local d = entry and #(GetEntityCoords(entry.entity) - vec3(garage.x, garage.y, garage.z))
            if d and d <= cfg.storeRadius and (not gap or d < gap) then best, gap = entry, d end
        end
        if not best then return false, ('Im Umkreis von %d m steht kein Einsatzfahrzeug.'):format(cfg.storeRadius) end
        for seat = -1, 6 do
            if GetPedInVehicleSeat(best.entity, seat) ~= 0 then return false, 'Es sitzt noch jemand im Fahrzeug.' end
        end
        out[best.plate] = nil
        DeleteEntity(best.entity)
        if best.unit then Fleet.move(best.unit, station.id) end
        return true, 'Fahrzeug eingeparkt.'
    end,

    -- Verloren oder zerstört: zurück in die Garage
    recall = function(source, stationId, index, plate)
        local station, player = at(source, stationId, index)
        if not station then return false, player end
        local entry = out[plate] and outside(plate)
        if not entry then return true, 'Das Fahrzeug steht wieder hier.' end
        local mine = entry.owner == player.identifier
        if not mine and not (entry.unit and entry.unit.job == player.job.name and Bridge.isBoss(source)) then return false, 'Das ist nicht dein Fahrzeug.' end
        for seat = -1, 6 do
            if GetPedInVehicleSeat(entry.entity, seat) ~= 0 then return false, 'Es sitzt noch jemand im Fahrzeug.' end
        end
        out[plate] = nil
        DeleteEntity(entry.entity)
        return true, 'Das Fahrzeug steht wieder hier.'
    end,

    buy = function(source, stationId, index, choice, model, price)
        local station, player = at(source, stationId, index, true)
        if not station then return false, player end
        return Fleet.buy(source, player, station, choice, model, price)
    end,

    sell = function(source, stationId, index, id)
        local station, player = at(source, stationId, index, true)
        if not station then return false, player end
        local unit = Fleet.unit(id, player.job.name, station)
        if not unit then return false, 'Dieses Fahrzeug gibt es nicht mehr.' end
        if reserved[unit.plate] or outside(unit.plate) then return false, 'Das Fahrzeug ist gerade unterwegs.' end
        return Fleet.sell(source, unit)
    end,

    edit = function(source, stationId, index, id, label, grade)
        local station, player = at(source, stationId, index, true)
        if not station then return false, player end
        local unit = Fleet.unit(id, player.job.name, station)
        if not unit then return false, 'Dieses Fahrzeug gibt es nicht mehr.' end
        return Fleet.edit(unit, label, grade)
    end,
})

-- ---------------------------------------------------------------------------
-- Tuning: nur wer am Steuer sitzt oder zuletzt gefahren ist
-- ---------------------------------------------------------------------------
local function entryOf(netId)
    local entity = FW.vehicle(netId)
    local entry = entity and out[Entity(entity).state.ms_firejob_plate or '']
    if entry and entry.entity == entity and entry.unit then return entry end
end

FW.on('fleet', {
    enter = function(source, netId)
        local entry = entryOf(netId)
        if not entry or GetPedInVehicleSeat(entry.entity, -1) ~= GetPlayerPed(source) then return false end
        entry.driver = source
        return true, not entry.ready and entry.unit.props or nil
    end,

    ready = function(source, netId)
        local entry = entryOf(netId)
        if not entry or entry.driver ~= source then return false end
        entry.ready = true
        return true
    end,

    tuning = function(source, netId, props)
        local entry = entryOf(netId)
        if not entry or not entry.ready or entry.driver ~= source or not FW.near(source, GetEntityCoords(entry.entity), 30.0) then return false end
        Fleet.saveTuning(entry.unit, props)
        return true
    end,
})

AddEventHandler('playerDropped', function() busy[source] = nil end)
