-- Spreizer, Rettungsschere, Stabilisatoren und Insassen an echten Fahrzeugen. Ohne das Item erscheint die Option nicht.
local items = Config.Items
local DOORS = { [0] = 'door_dside_f', [1] = 'door_pside_f', [2] = 'door_dside_r', [3] = 'door_pside_r', [4] = 'bonnet', [5] = 'boot' }
local NAMES = { [0] = 'Fahrertür', [1] = 'Beifahrertür', [2] = 'Tür hinten links', [3] = 'Tür hinten rechts', [4] = 'Motorhaube', [5] = 'Kofferraum' }

local function nearestDoor(vehicle)
    local me, best, door = GetEntityCoords(cache.ped), 2.2, nil
    for id, bone in pairs(DOORS) do
        local index = GetEntityBoneIndexByName(vehicle, bone)
        if index ~= -1 and not IsVehicleDoorDamaged(vehicle, id) then
            local d = #(GetWorldPositionOfEntityBone(vehicle, index) - me)
            if d < best then best, door = d, id end
        end
    end
    return door
end

-- Hat der Aufprall alle Türen abgerissen, geht es trotzdem weiter
local function doorFor(vehicle)
    return nearestDoor(vehicle) or Entity(vehicle).state.ms_firejob_trapped and 0 or nil
end

local function victimSeat(vehicle)
    for seat = -1, GetVehicleMaxNumberOfPassengers(vehicle) - 1 do
        if not IsVehicleSeatFree(vehicle, seat) then return seat end
    end
end

local function ready(entity)
    return Bridge.isFire() and not cache.vehicle and NetworkGetEntityIsNetworked(entity) and Water.held() == nil and not Entity(entity).state.ms_firejob_med
end

local function net(entity) return NetworkGetNetworkIdFromEntity(entity) end

exports.ox_target:addGlobalVehicle({
    {
        name = 'ms_firejob:spread', label = 'Tür aufspreizen', icon = 'fa-solid fa-door-open', distance = 2.5, items = items.spreader,
        canInteract = function(entity) return ready(entity) and doorFor(entity) ~= nil end,
        onSelect = function(data)
            local door = doorFor(data.entity)
            if not door then return end
            FW.notify('inform', NAMES[door])
            FW.request('tools', 'spread', net(data.entity), door)
        end,
    },
    {
        name = 'ms_firejob:cut', label = 'Karosserie aufschneiden', icon = 'fa-solid fa-scissors', distance = 2.5, items = items.cutter,
        canInteract = ready, onSelect = function(data) FW.request('tools', 'cut', net(data.entity)) end,
    },
    {
        name = 'ms_firejob:stabilise', label = 'Fahrzeug abstützen', icon = 'fa-solid fa-angle-up', distance = 2.5, items = items.stabilisers,
        canInteract = function(entity) return ready(entity) and not Entity(entity).state.ms_firejob_stable end,
        onSelect = function(data) FW.request('tools', 'stabilise', net(data.entity)) end,
    },
    {
        name = 'ms_firejob:unstabilise', label = 'Stützen entfernen', icon = 'fa-solid fa-angle-down', distance = 2.5,
        canInteract = function(entity) return ready(entity) and Entity(entity).state.ms_firejob_stable == true end,
        onSelect = function(data) FW.request('tools', 'stabilise', net(data.entity)) end,
    },
    {
        name = 'ms_firejob:pull', label = 'Person herausziehen', icon = 'fa-solid fa-person-falling', distance = 2.5,
        canInteract = function(entity) return ready(entity) and Entity(entity).state.ms_firejob_open == true and victimSeat(entity) ~= nil end,
        onSelect = function(data)
            local seat = victimSeat(data.entity)
            if seat then FW.request('tools', 'pull', net(data.entity), seat) end
        end,
    },
})

-- Der Client, dem das Fahrzeug gerade gehört, führt den Schaden aus. Alle anderen bekommen ihn über GTA.
RegisterNetEvent('ms_firejob:veh:door', function(netId, door)
    local vehicle = FW.netEntity(netId, 1000)
    if not vehicle or not FW.control(vehicle) then return end
    if not Entity(vehicle).state.ms_firejob_trapped then SetVehicleDoorsLocked(vehicle, 1) end
    SetVehicleDoorBroken(vehicle, door, false)
end)

RegisterNetEvent('ms_firejob:veh:cut', function(netId)
    local vehicle = FW.netEntity(netId, 1000)
    if not vehicle or not FW.control(vehicle) then return end
    if not Entity(vehicle).state.ms_firejob_trapped then SetVehicleDoorsLocked(vehicle, 1) end
    for door = 0, 3 do
        if GetEntityBoneIndexByName(vehicle, DOORS[door]) ~= -1 then SetVehicleDoorBroken(vehicle, door, false) end
    end
    for window = 0, 3 do SmashVehicleWindow(vehicle, window) end
    PopOutVehicleWindscreen(vehicle)
end)

RegisterNetEvent('ms_firejob:veh:pulled', function(netId)
    local ped = FW.netEntity(netId, 1000)
    local vehicle = ped and GetVehiclePedIsIn(ped, false) or 0
    if vehicle == 0 or not FW.control(ped) then return end
    local at = GetOffsetFromEntityInWorldCoords(vehicle, -2.0, 0.0, 0.0)
    ClearPedTasksImmediately(ped)
    SetEntityCoords(ped, at.x, at.y, at.z, false, false, false, false)
end)
