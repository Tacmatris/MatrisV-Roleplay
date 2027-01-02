local ESX = exports['es_extended']:getSharedObject()

local vehicles = {} -- [src] = Adminfahrzeug
local busy = {}     -- [src] = true, solange ein Fahrzeug erstellt wird

local function notify(src, text)
    TriggerClientEvent('esx:showNotification', src, text)
end

local function isAdmin(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    return xPlayer ~= nil and ServerConfig.Groups[xPlayer.getGroup()] == true
end

local function hasDiscordAccess(src)
    local id = GetPlayerIdentifierByType(src, 'discord')
    return id ~= nil and ServerConfig.OutfitDiscordIds[(id:gsub('^discord:', ''))] == true
end

local function exists(vehicle)
    return vehicle ~= nil and vehicle ~= 0 and DoesEntityExist(vehicle)
end

local function removeVehicle(src)
    if exists(vehicles[src]) then DeleteEntity(vehicles[src]) end
    vehicles[src] = nil
end

-- Jeder Client kann jedes Event mit beliebigen Werten auslösen, deshalb wird hier alles noch einmal geprüft
local function allowed(src, event)
    if isAdmin(src) then return true end
    print(('[ms_aduty] Abgelehnt: %s (ID %s) hat "%s" ohne Berechtigung ausgelöst'):format(GetPlayerName(src) or '?', src, event))
    return false
end

RegisterCommand(Config.Command, function(src, args)
    if src == 0 then return print('[ms_aduty] Der Befehl geht nur im Spiel') end
    if not isAdmin(src) then return notify(src, Config.Texts.no_permission) end
    if args[1] == 'kopieren' then return TriggerClientEvent('ms_aduty:copy', src) end

    local access, unlocked = hasDiscordAccess(src), {}
    for i, outfit in ipairs(Config.Outfits) do
        unlocked[i] = not outfit.restricted or access
    end
    TriggerClientEvent('ms_aduty:open', src, unlocked, exists(vehicles[src]))
end, false)

RegisterNetEvent('ms_aduty:outfit', function(index)
    local src = source
    if not allowed(src, 'outfit') then return end

    local outfit = Config.Outfits[index]
    if not outfit or outfit.restricted and not hasDiscordAccess(src) then return end
    TriggerClientEvent('ms_aduty:wear', src, index)
end)

RegisterNetEvent('ms_aduty:vehicle', function(index)
    local src = source
    if busy[src] or not allowed(src, 'vehicle') then return end

    local entry = Config.Vehicles[index]
    local ped = GetPlayerPed(src)
    if not entry or ped == 0 then return end

    -- Aus dem alten Adminfahrzeug heraus darf direkt gewechselt werden
    local current = GetVehiclePedIsIn(ped, false)
    if current ~= 0 and current ~= vehicles[src] then return notify(src, Config.Texts.vehicle_leave) end

    busy[src] = true
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(current ~= 0 and current or ped)
    removeVehicle(src)

    local vehicle = CreateVehicleServerSetter(joaat(entry.model), entry.type or 'automobile', coords.x, coords.y, coords.z, heading)
    local tries = 0
    while vehicle and vehicle ~= 0 and not DoesEntityExist(vehicle) and tries < 40 do
        Wait(50)
        tries = tries + 1
    end
    busy[src] = nil

    if not exists(vehicle) then return notify(src, Config.Texts.vehicle_failed) end
    -- Spieler hat den Server verlassen, während das Fahrzeug entstand
    if not GetPlayerName(src) then return DeleteEntity(vehicle) end

    vehicles[src] = vehicle
    local plate = (Config.Plate .. src):sub(1, 8)
    SetVehicleNumberPlateText(vehicle, plate)

    local ok, err = pcall(ServerConfig.GiveKeys, src, vehicle, plate)
    if not ok then print(('[ms_aduty] ServerConfig.GiveKeys: %s'):format(err)) end

    TriggerClientEvent('ms_aduty:enter', src, NetworkGetNetworkIdFromEntity(vehicle), index, plate)
end)

RegisterNetEvent('ms_aduty:removeVehicle', function()
    removeVehicle(source)
end)

AddEventHandler('playerDropped', function()
    removeVehicle(source)
    busy[source] = nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(vehicles) do removeVehicle(src) end
end)
