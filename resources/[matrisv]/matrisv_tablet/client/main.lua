-- Öffnen, Schließen, Walk-Mode, Tablet in der Hand
Tablet = { open = false, walking = false, serial = nil }
local prop

local DICT, ANIM = 'amb@code_human_in_bus_passenger_idles@female@tablet@base', 'base'

local function takeOut()
    CreateThread(function()
        local ped, model = PlayerPedId(), GetHashKey('prop_cs_tablet')
        RequestAnimDict(DICT) RequestModel(model)
        local till = GetGameTimer() + 3000
        while (not HasAnimDictLoaded(DICT) or not HasModelLoaded(model)) and GetGameTimer() < till do Wait(10) end
        if not Tablet.open or prop or not HasModelLoaded(model) then return end
        prop = CreateObject(model, GetEntityCoords(ped), true, true, false)
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, 60309), 0.03, 0.002, 0.0, 10.0, 160.0, 0.0, true, false, false, false, 2, true)
        SetModelAsNoLongerNeeded(model)
        -- Flag 49: Oberkörper, läuft in Schleife, Beine bleiben frei für den Walk-Mode
        TaskPlayAnim(ped, DICT, ANIM, 3.0, 3.0, -1, 49, 0.0, false, false, false)
        RemoveAnimDict(DICT)
    end)
end

local function putAway()
    StopAnimTask(PlayerPedId(), DICT, ANIM, 2.0)
    if prop then DeleteEntity(prop) prop = nil end
end

RegisterNetEvent('matrisv_tablet:open', function(p)
    if Tablet.open then return end
    Tablet.open, Tablet.serial = true, p.device.serial
    World.battery = p.device.battery + 0.0
    p.type = 'open'
    SendNUIMessage(p)
    World.sendBattery()
    SetNuiFocus(true, true)
    takeOut()
    World.start()
end)

function Tablet.request()
    if Tablet.open or not Config.CanOpen() then return end
    TriggerServerEvent('matrisv_tablet:requestOpen')
end

-- fromUi = die Oberfläche hat sich schon selbst geschlossen
function Tablet.close(fromUi)
    if not Tablet.open then return end
    Tablet.open, Tablet.walking = false, false
    SetNuiFocus(false, false)
    putAway()
    Cam.stop()
    Bridge.torch(false)
    World.saveBattery()
    TriggerServerEvent('matrisv_tablet:closed')
    if not fromUi then SendNUIMessage({ type = 'close' }) end
end

--[[ Walk-Mode: Die Oberfläche meldet das Drücken von Alt, ab dann hat das Spiel die Tastatur.
     hold   = bis Alt losgelassen wird
     toggle = bis Alt noch einmal gedrückt wird ]]
local ALT = 19
function Tablet.walk(mode)
    if not Tablet.open or Tablet.walking then return end
    Tablet.walking = true
    SetNuiFocus(false, false)
    CreateThread(function()
        local function held() return IsControlPressed(0, ALT) or IsDisabledControlPressed(0, ALT) end
        -- Nach dem Fokuswechsel sieht das Spiel die gehaltene Taste erst mit der nächsten Tastenwiederholung
        local till = GetGameTimer() + 700
        while Tablet.walking and not held() and GetGameTimer() < till do Wait(0) end
        while Tablet.walking and held() do Wait(0) end
        if mode == 'toggle' then while Tablet.walking and not held() do Wait(0) end end
        if not Tablet.open then return end
        Tablet.walking = false
        SetNuiFocus(true, true)
        SendNUIMessage({ type = 'walk', on = false })
    end)
end

RegisterCommand(Config.Command, function() if Tablet.open then Tablet.close() else Tablet.request() end end, false)
RegisterKeyMapping(Config.Command, 'Tablet öffnen', 'keyboard', Config.Key)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if Tablet.open then SetNuiFocus(false, false) end
    putAway()
end)
RegisterNetEvent('esx:onPlayerLogout', function() Tablet.close() Tablet.serial = nil end)
