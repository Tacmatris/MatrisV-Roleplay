-- Beim angehaltenen Spieler: Nachricht, Timer, Stilllegen

local ANIM_DICT, ANIM = 'missminuteman_1ig_2', 'handsup_base'
local EXIT_TASK = 2
-- Umsehen, Pausemenü, Chat und Sprechtaste bleiben frei
local ALLOWED_CONTROLS = { 1, 2, 199, 200, 245, 249 }

local T = Config.Texts
local frozen = false

-- Eigener Name pro Start, damit das Logo auch nach einem restart neu geladen wird
local txd = ('ms_aduty_%s'):format(GetGameTimer())
CreateRuntimeTextureFromImage(CreateRuntimeTxd(txd), 'hls', 'html/hls.png')

local function showMessage(text)
    AddTextEntry('ms_aduty_stop', text)
    BeginTextCommandThefeedPost('ms_aduty_stop')
    EndTextCommandThefeedPostMessagetext(txd, 'hls', true, 0, T.stop_sender, '')
    EndTextCommandThefeedPostTicker(false, true)
end

RegisterNetEvent('ms_aduty:stop', function(seconds)
    showMessage(T.stop_message:format(seconds))
    SendNUIMessage({ action = 'timer', seconds = seconds, text = T.stop_timer })
end)

RegisterNetEvent('ms_aduty:stopEnd', function(reason)
    SendNUIMessage({ action = 'timerEnd' })
    if reason == 'stopped' then ESX.ShowNotification(T.stop_done) end
    if reason == 'cancelled' then ESX.ShowNotification(T.stop_cancelled) end
end)

local function waitFor(ms, condition)
    local deadline = GetGameTimer() + ms
    while frozen and not condition() and GetGameTimer() < deadline do Wait(50) end
end

-- Auto sofort anhalten und aussteigen
local function leaveVehicle(ped, vehicle)
    local driver = GetPedInVehicleSeat(vehicle, -1) == ped
    if driver then
        SetVehicleForwardSpeed(vehicle, 0.0)
        SetEntityVelocity(vehicle, 0.0, 0.0, 0.0)
        FreezeEntityPosition(vehicle, true)
        SetVehicleEngineOn(vehicle, false, true, true)
    end
    FreezeEntityPosition(ped, false)

    local function isOut()
        return GetVehiclePedIsIn(ped, false) == 0 and not GetIsTaskActive(ped, EXIT_TASK)
    end
    TaskLeaveVehicle(ped, vehicle, 0)
    waitFor(5000, isOut)
    if frozen and not isOut() then
        TaskLeaveVehicle(ped, vehicle, 16) -- Tür blockiert: daneben stellen
        waitFor(1000, isOut)
    end
    if driver then FreezeEntityPosition(vehicle, false) end
end

local function holdStill()
    RequestAnimDict(ANIM_DICT)
    while frozen do
        local ped = PlayerPedId()
        if not IsPedDeadOrDying(ped, true) then
            local vehicle = GetVehiclePedIsIn(ped, false)
            if vehicle ~= 0 then
                leaveVehicle(ped, vehicle)
            else
                -- Im Sprung erst landen lassen
                if not IsEntityInAir(ped) then FreezeEntityPosition(ped, true) end
                if HasAnimDictLoaded(ANIM_DICT) and not IsEntityPlayingAnim(ped, ANIM_DICT, ANIM, 3) then
                    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
                    TaskPlayAnim(ped, ANIM_DICT, ANIM, 8.0, -8.0, -1, 1, 0.0, false, false, false)
                end
            end
        end
        Wait(100)
    end

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    StopAnimTask(ped, ANIM_DICT, ANIM, 3.0)
    RemoveAnimDict(ANIM_DICT)
end

RegisterNetEvent('ms_aduty:freeze', function()
    if frozen then return end
    frozen = true
    LocalPlayer.state:set('invBusy', true, false) -- ox_inventory: kein Inventar, solange die Hände oben sind
    ESX.ShowNotification(T.frozen)

    CreateThread(holdStill)
    CreateThread(function()
        while frozen do
            DisableAllControlActions(0)
            for i = 1, #ALLOWED_CONTROLS do EnableControlAction(0, ALLOWED_CONTROLS[i], true) end
            Wait(0)
        end
    end)
end)

local function release()
    if not frozen then return end
    frozen = false
    LocalPlayer.state:set('invBusy', false, false)
end

RegisterNetEvent('ms_aduty:unfreeze', function()
    release()
    ESX.ShowNotification(T.unfrozen)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() or not frozen then return end
    release()
    -- Die Schleife oben läuft nicht mehr zu Ende, wenn das Script stoppt
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    FreezeEntityPosition(ped, false)
    if vehicle ~= 0 then FreezeEntityPosition(vehicle, false) end
    ClearPedTasks(ped)
end)
