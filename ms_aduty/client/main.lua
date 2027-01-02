local T = Config.Texts

local unlocked = {}        -- vom Server: unlocked[Nummer] = Outfit ist frei
local hasVehicle = false
local chosenPaint          -- Lackierung für das gerade angeforderte Fahrzeug

local function buildVehicles()
    local rows = {}
    for i, vehicle in ipairs(Config.Vehicles) do
        local options = {}
        for n, colors in ipairs(Vehicles.Paints(i)) do options[n] = colors.label end
        rows[#rows + 1] = {
            id = 'vehicle', index = i, label = vehicle.label, desc = vehicle.desc or T.vehicle_desc,
            options = options, default = vehicle.paint or 1,
        }
    end
    if hasVehicle then
        rows[#rows + 1] = { id = 'removeVehicle', label = T.vehicle_remove, desc = T.vehicle_remove_desc }
    end
    return rows
end

local function buildOutfits(worn)
    local rows = {}
    for i, outfit in ipairs(Config.Outfits) do
        local row = { id = 'outfit', index = i, label = outfit.label, desc = outfit.desc }
        if not unlocked[i] then
            row.locked, row.value, row.desc = true, T.outfit_locked, T.outfit_locked_desc
        elseif worn == i then
            row.on, row.value = true, T.outfit_worn
        end
        rows[#rows + 1] = row
    end
    if worn then
        rows[#rows + 1] = { id = 'ownClothes', label = T.outfit_own, desc = T.outfit_own_desc }
    end
    return rows
end

local function buildMenu()
    local worn = Outfits.Worn()

    local function toggle(id, state, title, desc)
        return { icon = id, id = id, title = title, desc = desc, on = state, info = state and T.on or T.off }
    end

    return {
        server = Config.ServerName,
        title = T.title,
        tiles = {
            {
                icon = 'vehicle', title = T.vehicles, desc = T.vehicles_desc,
                info = T.vehicles_info:format(#Config.Vehicles), rows = buildVehicles(),
            },
            {
                icon = 'outfit', title = T.outfits, desc = T.outfits_desc,
                info = worn and Config.Outfits[worn].label or T.outfits_info:format(#Config.Outfits), rows = buildOutfits(worn),
            },
            toggle('blips', Blips.on, T.blips, T.blips_desc),
            toggle('names', Names.on, T.names, T.names_desc),
        },
        footer = { id = 'endDuty', label = T.duty_end_button, desc = T.duty_end_desc },
    }
end

local actions = {
    vehicle = function(index, value)
        if not Vehicles.Exists(index) then
            return ESX.ShowNotification(T.vehicle_unknown:format(Config.Vehicles[index].model))
        end
        chosenPaint = value
        TriggerServerEvent('ms_aduty:vehicle', index)
    end,
    removeVehicle = function()
        hasVehicle = false
        TriggerServerEvent('ms_aduty:removeVehicle')
        ESX.ShowNotification(T.vehicle_removed)
    end,
    outfit = function(index)
        if unlocked[index] then TriggerServerEvent('ms_aduty:outfit', index) end
    end,
    ownClothes = Outfits.Restore,
    blips = function()
        Blips.Set(not Blips.on)
        TriggerServerEvent('ms_aduty:blips', Blips.on)
    end,
    names = function() Names.Set(not Names.on) end,
    endDuty = function()
        if not Duty.CanStop() then return ESX.ShowNotification(T.duty_end_moving) end
        TriggerServerEvent('ms_aduty:endDuty')
    end,
}

RegisterNetEvent('ms_aduty:open', function(outfits, vehicle)
    if UI.isOpen then return UI.Close() end
    if IsPedDeadOrDying(PlayerPedId(), true) then return ESX.ShowNotification(T.dead) end

    unlocked, hasVehicle = outfits, vehicle
    UI.Open(buildMenu(), function(id, index, value)
        if not actions[id] then return end
        actions[id](index, value)
        UI.Update(buildMenu())
    end)
end)

RegisterNetEvent('ms_aduty:wear', function(index)
    Outfits.Wear(index)
    UI.Update(buildMenu())
end)

RegisterNetEvent('ms_aduty:enter', function(netId, index, plate)
    hasVehicle = true
    UI.Close()

    local paints = Vehicles.Paints(index)
    if not Vehicles.Enter(netId, paints[chosenPaint] or paints[1], plate) then
        ESX.ShowNotification(T.vehicle_failed)
    end
end)

RegisterNetEvent('ms_aduty:copy', function()
    local text = Outfits.Export()
    if not text then return ESX.ShowNotification(T.copy_wrong_ped) end

    SendNUIMessage({ action = 'copy', text = text })
    print('\n' .. text)
    ESX.ShowNotification(T.copied)
end)

AddEventHandler('esx:onPlayerDeath', UI.Close)

-- Anderer Charakter: die gemerkte Kleidung gehört nicht mehr zu dieser Figur
RegisterNetEvent('esx:playerLoaded', Outfits.Forget)
RegisterNetEvent('esx:onPlayerLogout', function()
    UI.Close()
    Outfits.Forget()
    if Duty.active then TriggerServerEvent('ms_aduty:endDuty') end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    UI.Close()
    Duty.Stop()
end)
