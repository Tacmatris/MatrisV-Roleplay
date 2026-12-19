--[[
    rm_core_bridge :: client/main.lua
    Notify-Toasts (Western-NUI, ohne Fokus), Ready-Signal, optionale Wetter-/Zeit-Anwendung.
]]

local PlayerData = nil

---------------------------------------------------------------------------
-- Notify (NUI ohne Fokus)
---------------------------------------------------------------------------
AddEventHandler('rm_core_bridge:notify', function(data)
    if type(data) ~= 'table' then return end
    SendNUIMessage({
        action = 'notify',
        msg = tostring(data.msg or ''):sub(1, 300),
        type = data.type or 'info',
        duration = math.min(tonumber(data.duration) or Config.Notify.DefaultDuration, 20000),
    })
end)
RegisterNetEvent('rm_core_bridge:notify')

---------------------------------------------------------------------------
-- Ready + Spawn (standalone)
---------------------------------------------------------------------------
CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(500) end
    while not GlobalState.rm_bridge_ready do Wait(500) end
    Wait(1500)
    if GlobalState.rm_framework == 'standalone' then
        TriggerServerEvent('rm_core_bridge:clientReady')
    end
end)

RegisterNetEvent('rm:playerLoaded', function(data)
    PlayerData = data
    if GlobalState.rm_framework == 'standalone' then
        CreateThread(function()
            local ok, pos = RM.TriggerCallback('rm_core_bridge:getSpawn')
            if ok and pos then
                local ped = PlayerPedId()
                RequestCollisionAtCoord(pos.x, pos.y, pos.z)
                SetEntityCoords(ped, pos.x, pos.y, pos.z, false, false, false, false)
                SetEntityHeading(ped, pos.h or 0.0)
            end
        end)
    end
end)

RegisterNetEvent('rm:moneyChanged', function(currency, balance)
    if PlayerData then PlayerData[currency] = balance end
end)

exports('GetPlayerData', function() return PlayerData end)
exports('Notify', function(msg, ntype, duration) RM.Notify(msg, ntype, duration) end)

---------------------------------------------------------------------------
-- Optional: Wetter clientseitig anwenden (nur bei Aenderung)
---------------------------------------------------------------------------
if Config.Weather.ApplyToClients then
    local currentType
    local function apply()
        local weather = GlobalState.rm_weather
        if type(weather) ~= 'table' then return end
        local region = RM.GetRegionAt(GetEntityCoords(PlayerPedId()), Config.Regions)
        local w = weather[region]
        if w and w.type ~= currentType then
            currentType = w.type
            -- SET_WEATHER_TYPE(hash, p1, p2, overrideNetwork, transitionTime, p5)
            Citizen.InvokeNative(0x59174F1AFE095B5A, GetHashKey(w.type), true, false, true, 15.0, false)
        end
    end
    AddStateBagChangeHandler('rm_weather', 'global', function() SetTimeout(0, apply) end)
    CreateThread(function()
        while true do
            apply()
            Wait(30000) -- Regionswechsel erkennen
        end
    end)
end

---------------------------------------------------------------------------
-- Optional: Zeit-Sync (nur wenn kein anderes Zeit-Script laeuft)
---------------------------------------------------------------------------
if Config.Time.SyncClients then
    CreateThread(function()
        while true do
            local secsPerDay = Config.Time.MinutesPerGameDay * 60
            local cloud = GetCloudTimeAsInt()
            local frac = (cloud % secsPerDay) / secsPerDay
            local total = math.floor(frac * 1440)
            -- NETWORK_CLOCK_TIME_OVERRIDE(hour, minute, second, transitionTime, freeze)
            Citizen.InvokeNative(0x669E223E64B1903C, total // 60, total % 60, 0, 0, false)
            Wait(30000)
        end
    end)
end
