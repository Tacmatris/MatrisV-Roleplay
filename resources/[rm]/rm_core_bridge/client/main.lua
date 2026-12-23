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
-- Selbsttest-Ausgabe fuer Admins (/rmcheck) in der F8-Konsole
---------------------------------------------------------------------------
RegisterNetEvent('rm_core_bridge:selfcheck', function(data)
    if type(data) ~= 'table' or type(data.lines) ~= 'table' then return end
    for i, line in ipairs(data.lines) do
        if i > 600 then break end
        print(tostring(line):sub(1, 400))
    end
end)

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


---------------------------------------------------------------------------
-- Leben & Tod: Bridge-Fallback (nur wenn kein Framework-Event konfiguriert ist)
-- Hinweis: Wer wiederbelebt/geheilt wird, entscheidet ausschliesslich der Server.
---------------------------------------------------------------------------
local function setHealthCore(ped, value)
    -- _SET_ATTRIBUTE_CORE_VALUE(ped, coreIndex 0 = Gesundheit, value 0..100)
    Citizen.InvokeNative(0xC6258F41D86676E0, ped, 0, value)
end

RegisterNetEvent('rm_core_bridge:revive', function(data)
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    NetworkResurrectLocalPlayer(c.x, c.y, c.z, GetEntityHeading(ped), true, false)
    Wait(250)
    ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    local hp = math.min(tonumber(type(data) == 'table' and data.health) or 150, GetEntityMaxHealth(ped))
    SetEntityHealth(ped, hp, 0)
    setHealthCore(ped, 50)
    AnimpostfxStopAll()
end)

RegisterNetEvent('rm_core_bridge:heal', function(data)
    local ped = PlayerPedId()
    if IsEntityDead(ped) then return end
    local maxH = GetEntityMaxHealth(ped)
    local amount = type(data) == 'table' and tonumber(data.amount) or nil
    SetEntityHealth(ped, amount and math.min(maxH, GetEntityHealth(ped) + amount) or maxH, 0)
    if not amount or (type(data) == 'table' and data.core) then setHealthCore(ped, 100) end
end)

---------------------------------------------------------------------------
-- Einsatzmeldungen (Dispatch): Toast + temporaerer Blip, keine Dauerschleife
---------------------------------------------------------------------------
local dispatchBlips = {}

RegisterNetEvent('rm_core_bridge:dispatch', function(a)
    if type(a) ~= 'table' then return end
    RM.Notify(('%s: %s'):format(tostring(a.title or 'Meldung'), tostring(a.message or '')), 'info', 9000)
    local c = type(a.coords) == 'table' and a.coords
    if not c or not tonumber(c.x) then return end
    -- BLIP_ADD_FOR_COORDS(blipHash, x, y, z)
    local blip = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, c.x + 0.0, c.y + 0.0, c.z + 0.0)
    SetBlipSprite(blip, GetHashKey(tostring(a.sprite or 'blip_ambient_sheriff')), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, blip, tostring(a.title or 'Meldung')) -- _SET_BLIP_NAME
    dispatchBlips[blip] = true
    SetTimeout(math.min(tonumber(a.duration) or 90000, 600000), function()
        if dispatchBlips[blip] then
            dispatchBlips[blip] = nil
            if DoesBlipExist(blip) then RemoveBlip(blip) end
        end
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for blip in pairs(dispatchBlips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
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
