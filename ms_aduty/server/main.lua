local T = Config.Texts

local vehicles = {}     -- [src] = Adminfahrzeug
local busy = {}         -- [src] = true, solange ein Fahrzeug erstellt wird
local blipViewers = {}  -- [src] = true, wenn der Admin die Blips an hat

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

local function isDead(src)
    return GetEntityHealth(GetPlayerPed(src)) <= 0 or Player(src).state.isDead == true
end

RegisterCommand(Config.Command, function(src, args)
    if src == 0 then return print('[ms_aduty] Der Befehl geht nur im Spiel') end
    if not Duty.IsAdmin(src) then return Notify(src, T.no_permission) end

    if args[1] == 'kopieren' then
        if not Duty.Has(src) then return Notify(src, T.duty_first:format(Config.Command)) end
        return TriggerClientEvent('ms_aduty:copy', src)
    end

    if not Duty.Has(src) then
        -- Sonst käme ein Admin außerhalb vom Dienst mit /aduty aus der Kontrolle heraus
        if Freeze.Has(src) or Pursuit.Has(src) then return Notify(src, T.duty_blocked) end
        if isDead(src) then return Notify(src, T.dead) end
        Duty.Start(src)
    end

    local access, unlocked = hasDiscordAccess(src), {}
    for i, outfit in ipairs(Config.Outfits) do
        unlocked[i] = not outfit.restricted or access
    end
    TriggerClientEvent('ms_aduty:open', src, unlocked, exists(vehicles[src]))
end, false)

RegisterNetEvent('ms_aduty:outfit', function(index)
    local src = source
    if not Duty.Allowed(src, 'outfit') then return end

    local outfit = Config.Outfits[index]
    if not outfit or outfit.restricted and not hasDiscordAccess(src) then return end
    TriggerClientEvent('ms_aduty:wear', src, index)
end)

RegisterNetEvent('ms_aduty:vehicle', function(index)
    local src = source
    if busy[src] or not Duty.Allowed(src, 'vehicle') then return end

    local entry = Config.Vehicles[index]
    local ped = GetPlayerPed(src)
    if not entry or ped == 0 then return end

    -- Aus dem alten Adminfahrzeug heraus darf direkt gewechselt werden
    local current = GetVehiclePedIsIn(ped, false)
    if current ~= 0 and current ~= vehicles[src] then return Notify(src, T.vehicle_leave) end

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

    if not exists(vehicle) then return Notify(src, T.vehicle_failed) end
    -- Dienst beendet oder Server verlassen, während das Fahrzeug entstand
    if not Duty.Has(src) then return DeleteEntity(vehicle) end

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

RegisterNetEvent('ms_aduty:blips', function(state)
    local src = source
    if Duty.Allowed(src, 'blips') then blipViewers[src] = state == true or nil end
end)

-- Ein Client kennt nur Spieler in seiner Nähe, deshalb kommen die Positionen für die Blips vom Server
CreateThread(function()
    while true do
        Wait(1000)
        if next(blipViewers) then
            local list = {}
            for _, id in ipairs(GetPlayers()) do
                local ped = GetPlayerPed(id)
                if ped and ped ~= 0 then
                    local coords = GetEntityCoords(ped)
                    list[#list + 1] = { tonumber(id), GetPlayerName(id) or '?', coords.x, coords.y, coords.z }
                end
            end
            for src in pairs(blipViewers) do TriggerClientEvent('ms_aduty:positions', src, list) end
        end
    end
end)

Duty.OnEnd(function(src)
    blipViewers[src] = nil
    busy[src] = nil
    removeVehicle(src)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(vehicles) do removeVehicle(src) end
end)
