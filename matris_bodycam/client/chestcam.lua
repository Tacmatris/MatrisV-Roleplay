-- Kamera auf Brusthoehe, solange die Bodycam laeuft.
--
-- FiveM kann nur aufnehmen, was der Spieler selbst sieht. Deshalb sitzt die Sicht des
-- Traegers waehrend der Aufnahme an der Brust und schaut dorthin, wohin er schaut.

local CHEST_BONE = 24818 -- SKEL_Spine3
local FIRST_PERSON = 4
local GROUP_SNIPER = -1212426201

local settings = Config.ChestCamera or { enabled = true, forward = 0.22, up = 0.0, fov = 75.0, inVehicle = false }
local running = false
local cam, camPed, oldViewMode

local function release()
    if not cam then return end
    -- zeigt gerade ein anderes Script seine Kamera, bleibt die unberuehrt
    local rendering = GetRenderingCam()
    if rendering == cam or rendering == -1 then RenderScriptCams(false, false, 0, true, true) end
    DestroyCam(cam, false)
    cam, camPed = nil, nil
    SetFollowPedCamViewMode(oldViewMode)
end

local function attach(ped)
    oldViewMode = GetFollowPedCamViewMode()
    cam, camPed = CreateCam('DEFAULT_SCRIPTED_CAMERA', true), ped
    AttachCamToPedBone(cam, ped, CHEST_BONE, 0.0, settings.forward, settings.up, true)
    SetCamFov(cam, settings.fov)
    SetCamNearClip(cam, 0.05)
    SetCamAffectsAiming(cam, true)
    SetCamControlsMiniMapHeading(cam, true)
end

local function allowed(ped)
    if IsEntityDead(ped) then return false end
    if not settings.inVehicle and IsPedInAnyVehicle(ped, true) then return false end
    -- das Zielfernrohr braucht die normale Kamera
    if IsPlayerFreeAiming(PlayerId()) and GetWeapontypeGroup(GetSelectedPedWeapon(ped)) == GROUP_SNIPER then return false end
    local rendering = GetRenderingCam()
    return rendering == -1 or rendering == cam
end

function StartChestCam()
    if running or not settings.enabled then return end
    running = true
    CreateThread(function()
        while running do
            local ped = PlayerPedId()
            if cam and ped ~= camPed then release() end

            if allowed(ped) then
                if not cam then attach(ped) end
                if GetRenderingCam() ~= cam then RenderScriptCams(true, false, 0, true, true) end
                -- in der Ego-Ansicht dreht sich der Koerper mit der Maus mit
                if GetFollowPedCamViewMode() ~= FIRST_PERSON then SetFollowPedCamViewMode(FIRST_PERSON) end
                local rotation = GetGameplayCamRot(2)
                SetCamRot(cam, rotation.x, rotation.y, rotation.z, 2)
                Wait(0)
            else
                release()
                Wait(100)
            end
        end
        release()
    end)
end

function StopChestCam()
    running = false
end

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then release() end
end)
