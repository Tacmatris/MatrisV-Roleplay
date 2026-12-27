-- https://dsc.gg/tiluja

local FLAME_ASSET  = 'core'
local FLAME_EFFECT = 'veh_backfire'   -- das Standard GTA Auspuff-Flammen Partikel
local MAX_EXHAUST_BONES = 32

-- Fahrzeug, das der Spieler gerade selbst faehrt
local current = { veh = 0, plate = nil, chip = nil, answered = false }

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------

local function notify(text)
    SetNotificationTextEntry('STRING')
    AddTextComponentString(text)
    DrawNotification(false, false)
end

local function drawHudText(text)
    SetTextFont(6)
    SetTextScale(0.7, 0.7)
    SetTextColour(0, 255, 85, 255)
    SetTextEntry('STRING')
    AddTextComponentString(text)
    DrawText(0.92, 0.88)
end

-- Fahrzeug, in dem der Spieler Fahrer ist, sonst 0
local function getDrivenVehicle()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then return veh end
    return 0
end

local function vehicleFromNetId(netId)
    if not netId or not NetworkDoesNetworkIdExist(netId) then return 0 end
    local veh = NetToVeh(netId)
    return DoesEntityExist(veh) and veh or 0
end

---------------------------------------------------------------------
-- Auspuff suchen
---------------------------------------------------------------------

-- Liefert alle Auspuffrohre des Fahrzeugs als Liste:
--   { bone = index, x, y, z }  -> echter Auspuff-Bone
--   { x, y, z }                -> Ersatzposition am Heck, falls das Modell keinen Auspuff-Bone hat
local function findExhausts(veh)
    local found = {}

    for i = 1, MAX_EXHAUST_BONES do
        local bone = GetEntityBoneIndexByName(veh, i == 1 and 'exhaust' or ('exhaust_%d'):format(i))

        if bone ~= -1 then
            local world = GetWorldPositionOfEntityBone(veh, bone)
            local pos = GetOffsetFromEntityGivenWorldCoords(veh, world.x, world.y, world.z)

            -- Manche Addon-Autos haben unbenutzte Bones im Fahrzeugmittelpunkt oder doppelt an derselben Stelle
            local usable = math.abs(pos.x) + math.abs(pos.y) > 0.1
            for _, other in ipairs(found) do
                if math.abs(other.x - pos.x) + math.abs(other.y - pos.y) + math.abs(other.z - pos.z) < 0.03 then
                    usable = false
                    break
                end
            end

            if usable then
                found[#found + 1] = { bone = bone, x = pos.x, y = pos.y, z = pos.z }
            end
        end
    end

    if #found == 0 then
        local min, max = GetModelDimensions(GetEntityModel(veh))
        local class = GetVehicleClass(veh)
        local y = min.y + 0.05
        local z = min.z + (max.z - min.z) * 0.25

        if class == 8 then -- Motorrad: ein Rohr in der Mitte
            found[1] = { x = 0.0, y = y, z = z }
        else
            found[1] = { x = min.x * 0.55, y = y, z = z }
            found[2] = { x = max.x * 0.55, y = y, z = z }
        end
    end

    return found
end

---------------------------------------------------------------------
-- Flammen
---------------------------------------------------------------------

local function spawnFlame(veh, exhaust, scale, farClip)
    UseParticleFxAssetNextCall(FLAME_ASSET)

    local fx
    if exhaust.bone then
        fx = StartParticleFxLoopedOnEntityBone(FLAME_EFFECT, veh, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            exhaust.bone, scale, false, false, false)
    else
        fx = StartParticleFxLoopedOnEntity(FLAME_EFFECT, veh, exhaust.x, exhaust.y, exhaust.z, 0.0, 0.0, 0.0,
            scale, false, false, false)
    end

    SetParticleFxLoopedFarClipDist(fx, farClip)
    StopParticleFxLooped(fx, true) -- beendet nur den Emitter, der Flammenstoss brennt sichtbar aus
end

local function drawFlameLight(veh, exhausts)
    local light = Config.BigFlame.light
    if not light.enabled then return end

    local x, y, z = 0.0, 0.0, 0.0
    for _, e in ipairs(exhausts) do
        x, y, z = x + e.x, y + e.y, z + e.z
    end

    local n = #exhausts
    local pos = GetOffsetFromEntityInWorldCoords(veh, x / n, y / n - 0.3, z / n)
    DrawLightWithRange(pos.x, pos.y, pos.z, light.r, light.g, light.b, light.range, light.intensity)
end

local burningUntil = {} -- [veh] = Zeitpunkt, bis zu dem die grosse Flamme brennt

-- Lange Flamme: viele Flammenstoesse hintereinander. Laeuft schon eine, wird sie nur verlaengert.
local function startBigFlame(veh, duration)
    local untilTime = GetGameTimer() + duration
    if burningUntil[veh] then
        burningUntil[veh] = math.max(burningUntil[veh], untilTime)
        return
    end
    burningUntil[veh] = untilTime

    CreateThread(function()
        local cfg = Config.BigFlame
        local exhausts = findExhausts(veh)
        local nextPulse = 0

        while DoesEntityExist(veh) and GetGameTimer() < burningUntil[veh] do
            local now = GetGameTimer()
            if now >= nextPulse then
                nextPulse = now + cfg.interval
                for _, exhaust in ipairs(exhausts) do
                    spawnFlame(veh, exhaust, cfg.scale * (0.85 + math.random() * 0.3), cfg.farClip)
                end
            end
            drawFlameLight(veh, exhausts)
            Wait(0)
        end

        burningUntil[veh] = nil
    end)
end

---------------------------------------------------------------------
-- Sound
---------------------------------------------------------------------

CreateThread(function()
    RequestNamedPtfxAsset(FLAME_ASSET)

    -- Begrenzt versuchen, damit der Thread nicht endlos haengt, falls eine Bank nicht existiert
    for _, bank in ipairs({ 'DLC_HEISTS_BIOLAB_FINALE_SOUNDS', 'DLC_AW_F1_TURBO_SOUNDS' }) do
        local tries = 0
        while not RequestScriptAudioBank(bank, false) and tries < 50 do
            tries = tries + 1
            Wait(100)
        end
    end
end)

local function playBackfireSound(veh)
    CreateThread(function()
        for _ = 1, math.random(Config.SoundBursts.min, Config.SoundBursts.max) do
            if not DoesEntityExist(veh) then return end
            PlaySoundFromEntity(-1, 'BACKFIRE', veh, 'DLC_HEISTS_BIOLAB_FINALE_SOUNDS', false, 0)
            if math.random() < 0.5 then
                PlaySoundFromEntity(-1, 'ENGINE_REV', veh, 'DLC_AW_F1_TURBO_SOUNDS', false, 0)
            end
            Wait(math.random(25, 70))
        end
    end)
end

---------------------------------------------------------------------
-- Effekt abspielen (eigenes Auto und Autos anderer Spieler)
---------------------------------------------------------------------

-- kind: 'antilag' = Knall mit Flamme, 'flames' = nur lange Flamme
local function playEffect(veh, kind, big)
    if kind == 'flames' then
        startBigFlame(veh, Config.BigFlame.duration)
        return
    end

    if big then
        startBigFlame(veh, Config.BigFlame.popDuration)
    else
        for _, exhaust in ipairs(findExhausts(veh)) do
            spawnFlame(veh, exhaust, Config.PopFlame.scale, Config.PopFlame.farClip)
        end
    end

    playBackfireSound(veh)
end

RegisterNetEvent('antilag:effect', function(netId, kind, big)
    local veh = vehicleFromNetId(netId)
    if veh ~= 0 then playEffect(veh, kind, big) end
end)

-- Vom Fahrer ausgeloest: lokal sofort abspielen, der Server verteilt es an Spieler in der Naehe
local function fire(veh, kind, big)
    playEffect(veh, kind, big)

    if kind == 'antilag' and Config.ExplosionSound then
        -- Die Explosion synchronisiert GTA selbst, deshalb darf sie nur der Fahrer ausloesen
        local exhaust = findExhausts(veh)[1]
        local pos = GetOffsetFromEntityInWorldCoords(veh, exhaust.x, exhaust.y, exhaust.z)
        AddExplosion(pos.x, pos.y, pos.z, Config.ExplosionType, 0.0, true, true, 0.0, true)
    end

    TriggerServerEvent('antilag:fire', kind, big)
end

---------------------------------------------------------------------
-- Chip-Status des eigenen Fahrzeugs
---------------------------------------------------------------------

RegisterNetEvent('antilag:state', function(netId, chip)
    if current.veh == 0 or vehicleFromNetId(netId) ~= current.veh then return end
    current.chip = chip or nil
    current.answered = true
end)

RegisterNetEvent('antilag:notify', notify)

CreateThread(function()
    while true do
        local veh = getDrivenVehicle()
        local plate = veh ~= 0 and GetVehicleNumberPlateText(veh) or nil

        if veh ~= current.veh or plate ~= current.plate then
            current = { veh = veh, plate = plate, chip = nil, answered = false }
        end

        -- Wird wiederholt, bis der Server antwortet (frisch gespawnte Autos kennt er oft erst etwas spaeter)
        if veh ~= 0 and not current.answered then
            TriggerServerEvent('antilag:requestState')
        end

        Wait(500)
    end
end)

---------------------------------------------------------------------
-- Ausloesung
---------------------------------------------------------------------

CreateThread(function()
    local nextPop, nextFlame, hudUntil = 0, 0, 0
    local lastVeh, lastGas, lastGear, lastRpm = 0, false, 0, 0

    while true do
        local chip, veh = current.chip, current.veh
        local sleep = 250

        if chip and (chip.antilag or chip.flames) and getDrivenVehicle() == veh and GetIsVehicleEngineRunning(veh) then
            sleep = 0

            local now  = GetGameTimer()
            local rpm  = GetVehicleCurrentRpm(veh) * Config.MaxRpm
            local gear = GetVehicleCurrentGear(veh)
            local gas  = IsControlPressed(0, 71)
            local back = IsControlPressed(0, 72)

            if veh ~= lastVeh then
                lastVeh, lastGas, lastGear, lastRpm = veh, gas, gear, rpm
            end

            -- Lange Flamme beim Gaswegnehmen und beim Hochschalten, wie die normalen GTA Auspuff-Flammen
            if chip.flames and now >= nextFlame then
                local lifted  = lastGas and not gas
                local shifted = lastGear > 0 and gear > lastGear
                if (lifted or shifted) and math.max(rpm, lastRpm) >= chip.flamesRpm then
                    nextFlame = now + Config.BigFlame.cooldown
                    fire(veh, 'flames', true)
                end
            end

            -- Antilag knallt, solange man vom Gas ist und die Drehzahl hoch genug ist
            if chip.antilag and not gas and not back and rpm >= chip.antilagRpm then
                hudUntil = now + 100
                if now >= nextPop then
                    nextPop = now + math.random(Config.PopInterval.min, Config.PopInterval.max)
                    fire(veh, 'antilag', chip.flames and rpm >= chip.flamesRpm)
                end
            end

            if Config.ShowHud and now < hudUntil then drawHudText('Anti-Lag') end

            lastGas, lastGear, lastRpm = gas, gear, rpm
        else
            lastVeh = 0
        end

        Wait(sleep)
    end
end)

---------------------------------------------------------------------
-- Items (ox_inventory ruft diese Exports auf)
---------------------------------------------------------------------

local function requireDriver()
    if getDrivenVehicle() ~= 0 then return true end
    notify('~r~Du musst als Fahrer im Fahrzeug sitzen!')
    return false
end

exports('installanti', function()
    if requireDriver() then TriggerServerEvent('antilag:install') end
end)

exports('remanti', function()
    if requireDriver() then TriggerServerEvent('antilag:remove') end
end)

---------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------

RegisterCommand('antilag', function()
    if requireDriver() then TriggerServerEvent('antilag:toggle', 'antilag') end
end, false)

RegisterCommand('flames', function()
    if requireDriver() then TriggerServerEvent('antilag:toggle', 'flames') end
end, false)

RegisterCommand('antilagconfig', function()
    if not requireDriver() then return end

    local chip = current.chip
    if not chip then return notify('~r~In diesem Fahrzeug ist kein Anti-Lag Chip verbaut!') end

    local netId = NetworkGetNetworkIdFromEntity(current.veh)
    local range = Config.Rpm

    local result = lib.inputDialog('Anti-Lag Chip', {
        { type = 'slider', label = 'Anti-Lag ab Drehzahl (U/min)', default = chip.antilagRpm, min = range.min, max = range.max, step = range.step },
        { type = 'slider', label = 'Flames ab Drehzahl (U/min)', default = chip.flamesRpm, min = range.min, max = range.max, step = range.step },
        { type = 'checkbox', label = 'Anti-Lag aktiv', checked = chip.antilag },
        { type = 'checkbox', label = 'Flames aktiv', checked = chip.flames }
    })
    if not result then return end

    TriggerServerEvent('antilag:configure', netId, {
        antilagRpm = result[1],
        flamesRpm  = result[2],
        antilag    = result[3] == true,
        flames     = result[4] == true
    })
end, false)

TriggerEvent('chat:addSuggestion', '/antilag', 'Anti-Lag ein- oder ausschalten (Chip benoetigt)')
TriggerEvent('chat:addSuggestion', '/flames', 'Lange Auspuff-Flammen ein- oder ausschalten (Chip benoetigt)')
TriggerEvent('chat:addSuggestion', '/antilagconfig', 'Drehzahl fuer Anti-Lag und Flames einstellen (Chip benoetigt)')

-- https://dsc.gg/tiluja
