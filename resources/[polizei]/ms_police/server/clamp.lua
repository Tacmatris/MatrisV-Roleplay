-- Parkkralle und Abschleppen. Der Zustand hängt am Fahrzeug und übersteht deshalb auch einen Neustart des Scripts.
local cfg = Config.Clamp
local TYPES = { automobile = true, bike = true, trailer = true }

local function clamped(vehicle)
    return Entity(vehicle).state.ms_police_clamp == true
end

local function plateOf(vehicle)
    return Util.trim(GetVehicleNumberPlateText(vehicle))
end

local function occupied(vehicle)
    for seat = -1, 6 do
        if GetPedInVehicleSeat(vehicle, seat) ~= 0 then return true end
    end
    return false
end

local function nearestVehicle(source)
    local coords, bucket = Police.coords(source), GetPlayerRoutingBucket(source)
    local best, distance = nil, cfg.distance
    for _, vehicle in ipairs(coords and GetAllVehicles() or {}) do
        local gap = GetEntityRoutingBucket(vehicle) == bucket and #(GetEntityCoords(vehicle) - coords)
        if gap and gap <= distance then best, distance = vehicle, gap end
    end
    return best
end

-- Grund, warum hier keine Kralle dran kann, sonst nil
local function refuses(vehicle)
    if not TYPES[GetVehicleType(vehicle)] then return 'An diesem Fahrzeug hält keine Parkkralle.' end
    if clamped(vehicle) then return 'Hier hängt schon eine Parkkralle.' end
    if GetEntitySpeed(vehicle) > 1.0 then return 'Das Fahrzeug bewegt sich.' end
end

ESX.RegisterUsableItem(cfg.item, function(source)
    local _, ped = Police.coords(source)
    if not ped or not Police.officer(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    if GetVehiclePedIsIn(ped, false) ~= 0 then return Police.notify(source, 'error', 'Steig dafür aus.') end
    local vehicle = nearestVehicle(source)
    if not vehicle then return Police.notify(source, 'error', 'Hier steht kein Fahrzeug.') end
    local reason = refuses(vehicle)
    if reason then return Police.notify(source, 'error', reason) end

    local plate = plateOf(vehicle)
    Police.action(source, { label = 'Parkkralle anlegen', time = cfg.placeTime, anim = 'kneel', finish = function()
        if not Police.officer(source) or not DoesEntityExist(vehicle) or plateOf(vehicle) ~= plate
            or not Police.near(source, GetEntityCoords(vehicle), cfg.distance + 1.5) then
            return false, 'Das Fahrzeug ist nicht mehr da.'
        end
        local now = refuses(vehicle)
        if now then return false, now end
        if not exports.ox_inventory:RemoveItem(source, cfg.item, 1) then return false, 'Du hast keine Parkkralle mehr dabei.' end
        Entity(vehicle).state:set('ms_police_clamp', true, true)
        return true, ('%s hat jetzt eine Parkkralle.'):format(plate)
    end })
end)

-- Fahrzeug mit Kralle, das der Beamte gerade anvisiert
local function target(source, net)
    local vehicle = math.type(net) == 'integer' and Police.officer(source) and NetworkGetEntityFromNetworkId(net) or 0
    if vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityType(vehicle) ~= 2 or not clamped(vehicle) then return nil end
    return Police.near(source, GetEntityCoords(vehicle), 10.0) and vehicle or nil
end

local function giveBack(source)
    if exports.ox_inventory:CanCarryItem(source, cfg.item, 1) then exports.ox_inventory:AddItem(source, cfg.item, 1) end
end

RegisterNetEvent('ms_police:clamp:remove', function(net)
    local source = source
    if not target(source, net) then return end
    Police.action(source, { label = 'Parkkralle lösen', time = cfg.removeTime, anim = 'kneel', finish = function()
        local vehicle = target(source, net)
        if not vehicle then return false, 'Hier hängt keine Parkkralle mehr.' end
        Entity(vehicle).state:set('ms_police_clamp', false, true)
        giveBack(source)
        return true, 'Die Parkkralle ist ab.'
    end })
end)

RegisterNetEvent('ms_police:clamp:tow', function(net)
    local source = source
    local vehicle = target(source, net)
    if not vehicle then return end
    if occupied(vehicle) then return Police.notify(source, 'error', 'Es sitzt noch jemand im Fahrzeug.') end
    Police.action(source, { label = 'Abschleppdienst rufen', time = Config.Tow.time, anim = 'call', prop = 'phone', finish = function()
        vehicle = target(source, net)
        if not vehicle then return false, 'Das Fahrzeug ist nicht mehr da.' end
        if occupied(vehicle) then return false, 'Es sitzt noch jemand im Fahrzeug.' end

        local plate = plateOf(vehicle)
        local ok, err = pcall(Config.Tow.impound, source, plate)
        if not ok then
            print(('[ms_police] Config.Tow.impound: %s'):format(err))
            return false, 'Der Abschleppdienst kommt gerade nicht.'
        end
        -- Während der Datenbank antwortet, kann das Fahrzeug verschwunden sein
        if DoesEntityExist(vehicle) and plateOf(vehicle) == plate then DeleteEntity(vehicle) end
        giveBack(source)
        TriggerEvent('ms_police:vehicleTowed', source, plate)
        return true, ('%s wurde abgeschleppt.'):format(plate)
    end })
end)
