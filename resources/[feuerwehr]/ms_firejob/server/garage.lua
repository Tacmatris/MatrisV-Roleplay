-- Fahrzeughalle: Einsatzfahrzeuge aus- und einparken
local cfg = Config.Garage
local out, busy = {}, {}    -- out[Kennzeichen] = { entity, owner, label }

local function exists(entry)
    return DoesEntityExist(entry.entity) and Entity(entry.entity).state.ms_firejob_plate == entry.plate
end

local function own(source)
    local player, list = Bridge.player(source), {}
    for plate, entry in pairs(out) do
        if not exists(entry) then out[plate] = nil elseif player and entry.owner == player.identifier then list[#list + 1] = entry end
    end
    return list
end

local function freeSpawn(station)
    local vehicles = GetAllVehicles()
    for _, spawn in ipairs(station.spawnPoints) do
        local free = true
        for _, vehicle in ipairs(vehicles) do
            if #(GetEntityCoords(vehicle) - vec3(spawn.x, spawn.y, spawn.z)) < 4.0 then free = false break end
        end
        if free then return spawn end
    end
end

local function newPlate()
    for _ = 1, 50 do
        local digits = 8 - #cfg.platePrefix
        local plate = cfg.platePrefix .. ('%0' .. digits .. 'd'):format(math.random(0, math.floor(10 ^ digits) - 1))
        if not out[plate] then return plate end
    end
end

FW.on('garage', {
    spawn = function(source, stationId, index, choice)
        local entry = cfg.vehicles[tonumber(choice) or 0]
        if not entry or not FW.isFire(source) then return false, 'Dafür hast du keine Berechtigung.' end
        local station = Stations.at(source, stationId, 'garages', index, 6.0)
        if not station then return false, 'Du bist zu weit von der Garage weg.' end
        local player = Bridge.player(source)
        if player.job.grade < entry.grade then return false, 'Dein Rang reicht dafür nicht.' end
        if #own(source) >= cfg.maxPerPlayer then return false, 'Du hast schon ein Fahrzeug draußen. Park es erst ein.' end
        if busy[source] then return false end
        local spawn = freeSpawn(station)
        if not spawn then return false, #station.spawnPoints == 0 and 'Diese Wache hat noch keinen Ausparkpunkt.' or 'Alle Stellplätze sind belegt.' end

        busy[source] = true
        local entity = CreateVehicleServerSetter(joaat(entry.model), entry.type or 'automobile', spawn.x, spawn.y, spawn.z, spawn.h)
        local tries = 0
        while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 40 do Wait(50) tries = tries + 1 end
        busy[source] = nil
        if not entity or entity == 0 or not DoesEntityExist(entity) then return false, 'Das Fahrzeug konnte nicht bereitgestellt werden.' end

        local plate = newPlate()
        SetVehicleNumberPlateText(entity, plate)
        if SetEntityOrphanMode then SetEntityOrphanMode(entity, 2) end -- bleibt stehen, auch wenn niemand in der Nähe ist
        out[plate] = { entity = entity, plate = plate, owner = player.identifier }
        Entity(entity).state:set('ms_firejob_plate', plate, true)
        local ok, err = pcall(Config.GiveKeysServer, source, entity, plate, player.job.name)
        if not ok then print(('^3[ms_firejob] Config.GiveKeysServer: %s^0'):format(err)) end
        return true, ('%s steht bereit.'):format(entry.label), { netId = NetworkGetNetworkIdFromEntity(entity), plate = plate, livery = entry.livery, extras = entry.extras }
    end,

    store = function(source, stationId, index)
        if not FW.isFire(source) then return false end
        local _, garage = Stations.at(source, stationId, 'garages', index, 6.0)
        if not garage then return false, 'Du bist zu weit von der Garage weg.' end
        local best, gap
        for plate, entry in pairs(out) do
            if not exists(entry) then
                out[plate] = nil
            else
                local d = #(GetEntityCoords(entry.entity) - vec3(garage.x, garage.y, garage.z))
                if d <= cfg.storeRadius and (not gap or d < gap) then best, gap = entry, d end
            end
        end
        if not best then return false, ('Im Umkreis von %d m steht kein Einsatzfahrzeug.'):format(cfg.storeRadius) end
        for seat = -1, 6 do
            if GetPedInVehicleSeat(best.entity, seat) ~= 0 then return false, 'Es sitzt noch jemand im Fahrzeug.' end
        end
        out[best.plate] = nil
        DeleteEntity(best.entity)
        return true, 'Fahrzeug eingeparkt.'
    end,
})

AddEventHandler('playerDropped', function() busy[source] = nil end)
