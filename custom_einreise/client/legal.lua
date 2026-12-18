--[[
    custom_einreise – Pfad 1: Legale Einreise
    Taxi (Route, Zupfeifen, Einsteigen) → Cayo Perico Airfield → Luxor → Jet-MLO (4 Min.)
    → GTA-Online-Ankunftscutscene → Los Santos International Airport
]]

---------------------------------------------------------------------------
-- Taxi
---------------------------------------------------------------------------

local function taxiDrive(taxi, coords, speed)
    local cfg = Config.Legal.Taxi
    local style = cfg.DrivingStyle | (cfg.IgnoreRoads and 4194304 or 0)
    TaskVehicleDriveToCoord(taxi.driver, taxi.vehicle, coords.x, coords.y, coords.z, (speed or cfg.Speed) + 0.0, 0,
        GetEntityModel(taxi.vehicle), style, 3.0, true)
end

-- networked = false nur als Notfall-Fallback, falls ein Anticheat/Lockdown Netzwerk-Entities sofort löscht
local function spawnTaxi(networked)
    local cfg = Config.Legal.Taxi
    local spawn = cfg.Spawn
    RequestCollisionAtCoord(spawn.x, spawn.y, spawn.z)
    local vehicle = Utils.SpawnVehicle('legal_taxi', cfg.VehicleModel, spawn, {
        networked = networked, plate = cfg.Plate, invincible = true, locked = 2, onGround = true,
    })
    if not vehicle then return nil end
    SetEntityLoadCollisionFlag(vehicle, true, 1)
    local driver = Utils.SpawnPedInVehicle('legal_taxi', cfg.DriverModel, vehicle, -1, { networked = networked })
    if not driver then
        Utils.Release('legal_taxi', vehicle)
        return nil
    end
    SetDriverAbility(driver, 1.0)
    SetDriverAggressiveness(driver, 0.0)
    SetVehicleEngineOn(vehicle, true, true, false)
    SetTaxiLights(vehicle, true)
    local blip = Utils.AddBlip('legal_taxi', vehicle, cfg.Blip)
    return { vehicle = vehicle, driver = driver, blip = blip, spawnedAt = GetGameTimer() }
end

-- 60000 → "1 Minute", 90000 → "1 Minute 30 Sekunden", 30000 → "30 Sekunden"
local function formatDuration(ms)
    local total = math.max(0, math.floor((ms or 0) / 1000 + 0.5))
    local minutes, seconds = total // 60, total % 60
    local parts = {}
    if minutes > 0 then parts[#parts + 1] = ('%d %s'):format(minutes, minutes == 1 and 'Minute' or 'Minuten') end
    if seconds > 0 or minutes == 0 then parts[#parts + 1] = ('%d %s'):format(seconds, seconds == 1 and 'Sekunde' or 'Sekunden') end
    return table.concat(parts, ' ')
end

local function despawnTaxi(taxi)
    if not taxi then return end
    if taxi.blip then Utils.Release('legal_taxi', taxi.blip) end
    Utils.Release('legal_taxi', taxi.driver)
    Utils.Release('legal_taxi', taxi.vehicle)
end

-- Taxi hängt fest: in Sichtweite kurz zurücksetzen und neu anfahren, außer Sicht zum Ziel-Wegpunkt versetzen.
-- (Ein Taxi wird nie unterwegs gelöscht, sondern ausschließlich am Despawn-Punkt.)
local function unstickTaxi(taxi, target, nextTarget, speed)
    local vehicle = taxi.vehicle
    local visible = IsEntityOnScreen(vehicle) and #(GetEntityCoords(vehicle) - GetEntityCoords(PlayerPedId())) < 150.0
    if visible then
        TaskVehicleTempAction(taxi.driver, vehicle, 3, 1500) -- bremsen + zurücksetzen
        Wait(1600)
        if DoesEntityExist(vehicle) then taxiDrive(taxi, target, speed) end
        return
    end
    local heading = nextTarget and Utils.HeadingTo(target, nextTarget) or GetEntityHeading(vehicle)
    SetEntityCoords(vehicle, target.x, target.y, target.z, false, false, false, false)
    SetEntityHeading(vehicle, heading)
    SetVehicleOnGroundProperly(vehicle)
    if nextTarget then taxiDrive(taxi, nextTarget, speed) end
end

-- Nach dem Absetzen: zurück zur Taxistrecke (Spawn → Route) und erst am Despawn-Punkt löschen
local function returnTaxiToDespawn(taxi)
    local cfg = Config.Legal.Taxi
    local path = { cfg.Spawn }
    for i = 1, #cfg.Route do path[#path + 1] = cfg.Route[i] end
    path[#path + 1] = cfg.Despawn

    CreateThread(function()
        local index = 1
        taxiDrive(taxi, path[index], cfg.ReturnSpeed)
        local lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
        while Einreise.active and Utils.IsTracked('legal_taxi', taxi.vehicle)
            and DoesEntityExist(taxi.vehicle) and DoesEntityExist(taxi.driver) do
            local pos = GetEntityCoords(taxi.vehicle)
            local now = GetGameTimer()
            if #(pos - Utils.ToVec3(path[index])) < cfg.WaypointRadius then
                if index >= #path then
                    despawnTaxi(taxi)
                    return
                end
                index = index + 1
                taxiDrive(taxi, path[index], cfg.ReturnSpeed)
            end
            if #(pos - lastPos) > 1.0 then
                lastPos, lastMove = pos, now
            elseif now - lastMove > cfg.StuckTimeout then
                unstickTaxi(taxi, path[index], path[index + 1], cfg.ReturnSpeed)
                lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
            end
            Wait(500)
        end
    end)
end

-- Haltepunkt auf der Fahrlinie des Taxis (Projektion der Spielerposition auf das aktuelle Teilstück)
local function stopPointFor(vehicleCoords, waypoint, playerCoords)
    local ax, ay = vehicleCoords.x, vehicleCoords.y
    local bx, by = waypoint.x - ax, waypoint.y - ay
    local lengthSq = bx * bx + by * by
    if lengthSq < 1.0 then return vehicleCoords end
    local t = ((playerCoords.x - ax) * bx + (playerCoords.y - ay) * by) / lengthSq
    t = math.max(0.0, math.min(1.0, t))
    return vector3(ax + bx * t, ay + by * t, vehicleCoords.z + (waypoint.z - vehicleCoords.z) * t)
end

local function closestRearSeat(ped, vehicle)
    local playerCoords = GetEntityCoords(ped)
    local bestSeat, bestDist = 2, math.huge
    for seat, bone in pairs({ [1] = 'door_dside_r', [2] = 'door_pside_r' }) do
        local index = GetEntityBoneIndexByName(vehicle, bone)
        if index ~= -1 and IsVehicleSeatFree(vehicle, seat) then
            local dist = #(playerCoords - GetWorldPositionOfEntityBone(vehicle, index))
            if dist < bestDist then bestSeat, bestDist = seat, dist end
        end
    end
    return bestSeat
end

local function boundaryReset(token)
    if Einreise.busy or not Einreise.IsValid(token) then return end
    Einreise.busy = true
    PlaySoundFrontend(-1, 'ERROR', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    Utils.Help(Config.Legal.Taxi.BoundaryMessage, 6000)
    Einreise.Wait(800, token)
    Utils.Teleport(Config.Start.DoorExitCoords, { fade = true })
    Einreise.busy = false
end

local function rideToAirfield(token, taxi)
    local cfg = Config.Legal.Taxi
    local ped = PlayerPedId()

    lib.hideTextUI()
    Utils.CleanupPhase('legal_taxi_wait')
    Utils.UnblockControls('taxi_enter')
    Utils.BlockControls('taxi_ride', Utils.ControlSets.exit)

    SetVehicleDoorsShut(taxi.vehicle, false)
    SetVehicleDoorsLocked(taxi.vehicle, 4)
    SetVehicleIndicatorLights(taxi.vehicle, 0, false)
    SetVehicleIndicatorLights(taxi.vehicle, 1, false)
    taxiDrive(taxi, cfg.Despawn, cfg.Speed * 1.4)

    -- Kurze Fahr-Cutscene
    pcall(Config.SetHudVisible, false)
    local offset = cfg.RideCamOffset
    local cam = Utils.CreateCam('legal_ride', GetOffsetFromEntityInWorldCoords(taxi.vehicle, offset.x, offset.y, offset.z), 50.0)
    AttachCamToEntity(cam, taxi.vehicle, offset.x, offset.y, offset.z, true)
    PointCamAtEntity(cam, taxi.vehicle, 0.0, 0.0, 0.5, true)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 1500, true, true)
    Utils.Subtitle(cfg.Subtitles.Ride, cfg.RideDuration)
    if not Einreise.Wait(cfg.RideDuration, token) then return end

    -- Blackscreen → Ankunft am Cayo Perico Airfield
    Utils.FadeOut(1500)
    Utils.Teleport(cfg.Arrival, { entity = taxi.vehicle, keepFrozen = true })
    SetVehicleOnGroundProperly(taxi.vehicle)
    RenderScriptCams(false, false, 0, true, false)
    Utils.CleanupPhase('legal_ride')
    Utils.CleanupPhase('angel')

    local ok = Einreise.Advance('legal_airfield')
    if not ok then return end
    local advancedToken = Einreise.token

    FreezeEntityPosition(taxi.vehicle, false)
    TaskVehicleTempAction(taxi.driver, taxi.vehicle, 27, 600000)
    pcall(Config.SetHudVisible, true)
    Utils.FadeIn(1500)

    -- Aussteigen
    Utils.UnblockControls('taxi_ride')
    SetVehicleDoorsLocked(taxi.vehicle, 1)
    Utils.Subtitle(cfg.Subtitles.Exit, 6000)
    lib.showTextUI('[F] Aus dem Taxi aussteigen', { icon = 'car-side' })
    local deadline = GetGameTimer() + cfg.AutoExitAfter
    local forced = false
    while IsPedInVehicle(ped, taxi.vehicle, false) and Einreise.active and Einreise.token == advancedToken do
        local now = GetGameTimer()
        if not forced and now > deadline then
            forced = true
            TaskLeaveVehicle(ped, taxi.vehicle, 0)
        elseif forced and now > deadline + 5000 then
            local exit = GetOffsetFromEntityInWorldCoords(taxi.vehicle, -2.5, 0.0, 0.0)
            ClearPedTasksImmediately(ped)
            SetEntityCoords(ped, exit.x, exit.y, exit.z, false, false, false, false)
        end
        Wait(200)
    end
    lib.hideTextUI()
    if not Einreise.active or Einreise.token ~= advancedToken then return end

    -- Taxi fährt zurück und verschwindet erst an seinem Despawn-Punkt
    SetVehicleDoorsShut(taxi.vehicle, false)
    SetVehicleDoorsLocked(taxi.vehicle, 2)
    if taxi.blip then
        Utils.Release('legal_taxi', taxi.blip)
        taxi.blip = nil
    end
    returnTaxiToDespawn(taxi)

    Einreise.RunCheckpoint('legal_airfield', Einreise.data, false)
end

local function runTaxiLoop(token)
    local cfg = Config.Legal.Taxi
    local route = {}
    for i = 1, #cfg.Route do route[i] = cfg.Route[i] end
    route[#route + 1] = cfg.Despawn

    local taxi, state, index = nil, 'spawn', 1
    local respawnAt, hailedAt, stoppedAt, boardingAt = 0, 0, 0, 0
    local countdown = false -- Countdown nur anzeigen, nachdem der Spieler das Taxi verpasst hat
    local networked, vanished = true, 0
    local lastPos, lastMove = nil, 0
    local stopPoint
    local shownText

    local function showText(text)
        if shownText == text then return end
        shownText = text
        if text then lib.showTextUI(text, { icon = 'taxi' }) else lib.hideTextUI() end
    end

    -- Taxi hält an und wartet auf den Spieler
    local function stopForBoarding()
        TaskVehicleTempAction(taxi.driver, taxi.vehicle, 27, 600000)
        SetVehicleIndicatorLights(taxi.vehicle, 0, true)
        SetVehicleIndicatorLights(taxi.vehicle, 1, true)
        SetVehicleDoorsLocked(taxi.vehicle, 1)
        PlayPedAmbientSpeechNative(taxi.driver, 'GENERIC_HI', 'SPEECH_PARAMS_FORCE')
        state = 'stopped'
        stoppedAt = GetGameTimer()
    end

    -- Neues Taxi nach "delay". Mit showCountdown (nur nach einem verpassten Taxi) läuft der Countdown sichtbar.
    local function resetTaxi(delay, showCountdown)
        despawnTaxi(taxi)
        taxi = nil
        state = 'waiting'
        countdown = showCountdown == true
        respawnAt = GetGameTimer() + delay
    end

    while Einreise.IsValid(token) do
        local ped = PlayerPedId()
        local playerCoords = GetEntityCoords(ped)
        local now = GetGameTimer()
        local sleep = 200

        if state == 'spawn' then
            taxi = spawnTaxi(networked)
            if taxi and DoesEntityExist(taxi.vehicle) and DoesEntityExist(taxi.driver) then
                -- startet am Spawn-Punkt und fährt die Route ab
                index = 1
                taxiDrive(taxi, route[index])
                state = 'driving'
                lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
            else
                Utils.Warn(('Taxi (%s) konnte nicht erstellt werden – neuer Versuch in 3 Sekunden.'):format(cfg.VehicleModel))
                resetTaxi(3000, false)
            end
        elseif state == 'waiting' then
            local left = respawnAt - now
            if left <= 0 then
                showText(nil)
                countdown = false
                state = 'spawn'
            else
                showText(countdown and cfg.CountdownText:format(Utils.FormatTime(left)) or nil)
                sleep = countdown and 500 or 200
            end
        elseif not taxi or not DoesEntityExist(taxi.vehicle) or not DoesEntityExist(taxi.driver) then
            -- Taxi wurde von außen gelöscht (nicht vom Script) → still ein neues schicken, ohne Countdown
            showText(nil)
            if taxi and now - (taxi.spawnedAt or 0) < 10000 then
                vanished = vanished + 1
                Utils.Warn(('Taxi wurde direkt nach dem Spawn von außen gelöscht (%dx). Ursache ist meist der '
                    .. 'Entity-Lockdown (Config.Buckets.LockdownMode muss \'inactive\' sein) oder ein Anticheat, '
                    .. 'das Netzwerk-Fahrzeuge löscht.'):format(vanished))
                if networked and vanished >= 2 then
                    networked = false
                    Utils.Warn('Taxi wird ab jetzt nur lokal erstellt (Fallback), damit die Einreise weiterläuft.')
                end
            end
            resetTaxi(2000, false)
        elseif state == 'driving' or state == 'hailed' then
            local vehicleCoords = GetEntityCoords(taxi.vehicle)
            if #(vehicleCoords - lastPos) > 1.0 then
                lastPos, lastMove = vehicleCoords, now
            elseif now - lastMove > cfg.StuckTimeout then
                lastPos, lastMove = vehicleCoords, now
                if state == 'hailed' then
                    -- steckt auf dem Weg zum Spieler fest → hier anhalten und warten
                    stopForBoarding()
                else
                    unstickTaxi(taxi, route[index], route[index + 1], cfg.Speed)
                    lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
                end
                goto continue
            end

            if state == 'driving' then
                local target = route[index]
                if #(vehicleCoords - Utils.ToVec3(target)) < cfg.WaypointRadius then
                    if index >= #route then
                        -- Despawn-Punkt erreicht = Spieler hat das Taxi verpasst → erst jetzt Countdown
                        showText(nil)
                        vanished = 0
                        resetTaxi(cfg.RespawnDelay, true)
                        Utils.Subtitle(cfg.MissedMessage:format(formatDuration(cfg.RespawnDelay)), 7000)
                        goto continue
                    end
                    index = index + 1
                    taxiDrive(taxi, route[index])
                end

                if #(playerCoords - vehicleCoords) < cfg.WhistleDistance and not IsPedInAnyVehicle(ped, false) then
                    showText(('[%s] Taxi heranpfeifen'):format(cfg.WhistleKeyLabel))
                    sleep = 0
                    if IsControlJustPressed(0, cfg.WhistleKey) or IsDisabledControlJustPressed(0, cfg.WhistleKey) then
                        showText(nil)
                        Utils.PlayAnim(ped, cfg.WhistleAnim, 48, 2600)
                        stopPoint = stopPointFor(vehicleCoords, route[index], playerCoords)
                        taxiDrive(taxi, stopPoint, cfg.Speed)
                        state = 'hailed'
                        hailedAt = now
                    end
                else
                    showText(nil)
                end
            else
                if #(vehicleCoords - stopPoint) < 4.0 or #(vehicleCoords - playerCoords) < 8.0 or now - hailedAt > cfg.HailTimeout then
                    stopForBoarding()
                end
            end
        elseif state == 'stopped' then
            sleep = 0
            if #(playerCoords - GetEntityCoords(taxi.vehicle)) < cfg.EnterDistance then
                showText(('[%s] Ins Taxi einsteigen'):format(cfg.EnterKeyLabel))
                if IsDisabledControlJustPressed(0, cfg.EnterKey) then
                    showText(nil)
                    local seat = closestRearSeat(ped, taxi.vehicle)
                    TaskEnterVehicle(ped, taxi.vehicle, 10000, seat, 1.0, 1, 0)
                    taxi.seat = seat
                    state = 'boarding'
                    boardingAt = now
                end
            else
                showText(nil)
                if now - stoppedAt > cfg.WaitTimeout then
                    SetVehicleIndicatorLights(taxi.vehicle, 0, false)
                    SetVehicleIndicatorLights(taxi.vehicle, 1, false)
                    SetVehicleDoorsLocked(taxi.vehicle, 2)
                    taxiDrive(taxi, route[index])
                    state = 'driving'
                    lastPos, lastMove = GetEntityCoords(taxi.vehicle), now
                end
            end
        elseif state == 'boarding' then
            if IsPedInVehicle(ped, taxi.vehicle, false) then
                state = 'riding'
                break
            elseif now - boardingAt > 9000 then
                TaskWarpPedIntoVehicle(ped, taxi.vehicle, taxi.seat or 2)
            end
        end

        ::continue::
        Wait(sleep)
    end

    showText(nil)
    if state == 'riding' and Einreise.IsValid(token) then
        rideToAirfield(token, taxi)
    end
end

Einreise.Handlers.legal_taxi = function(token, _, resumed)
    local cfg = Config.Legal.Taxi
    Einreise.EnsureAngel()

    if resumed then
        Utils.Teleport(Config.Start.DoorExitCoords)
        Utils.FadeIn(Config.Start.FadeTime)
    end

    Utils.Subtitle(cfg.Subtitles.Waiting, 7000)
    Utils.BlockControls('taxi_enter', Utils.ControlSets.enter)

    local zone = lib.zones.sphere({
        coords = cfg.Boundary.Center,
        radius = cfg.Boundary.Radius,
        debug = Config.Debug,
        onExit = function()
            if Einreise.checkpoint ~= 'legal_taxi' or IsPedInAnyVehicle(PlayerPedId(), false) then return end
            CreateThread(function() boundaryReset(token) end)
        end,
    })
    Utils.Track('legal_taxi_wait', 'zone', zone)

    runTaxiLoop(token)
end

---------------------------------------------------------------------------
-- Cayo Perico Airfield & Luxor
---------------------------------------------------------------------------

local function luxorDoorPosition(luxor, doorIndex)
    local bones = { [0] = 'door_dside_f', [1] = 'door_pside_f', [2] = 'door_dside_r', [3] = 'door_pside_r' }
    local bone = bones[doorIndex or 0]
    local index = bone and GetEntityBoneIndexByName(luxor, bone) or -1
    if index ~= -1 then
        local pos = GetWorldPositionOfEntityBone(luxor, index)
        return vector3(pos.x, pos.y, GetEntityCoords(PlayerPedId()).z)
    end
    return GetOffsetFromEntityInWorldCoords(luxor, -2.5, 4.0, 0.0)
end

Einreise.Handlers.legal_airfield = function(token, _, resumed)
    local cfg = Config.Legal.Airfield

    if resumed then
        Utils.Teleport(Config.Legal.Taxi.Arrival)
        Utils.FadeIn(Config.Start.FadeTime)
    end

    local luxor = Utils.SpawnVehicle('legal_airfield', cfg.Luxor.Model, cfg.Luxor.Coords, {
        frozen = true, invincible = true, locked = 2, onGround = true,
    })
    if not luxor then error('Luxor konnte nicht gespawnt werden') end
    if cfg.Luxor.OpenDoor then SetVehicleDoorOpen(luxor, cfg.Luxor.DoorIndex, false, true) end
    Utils.AddBlip('legal_airfield', luxor, cfg.Blip)
    Utils.Subtitle(cfg.Subtitle, 7000)
    Utils.BlockControls('airfield_enter', Utils.ControlSets.enter)

    local boarding = false
    Utils.AddTarget('legal_airfield', luxor, {
        {
            name = 'custom_einreise_luxor',
            label = cfg.TargetLabel,
            icon = 'fa-solid fa-plane-departure',
            distance = 10.0,
            onSelect = function() boarding = true end,
        },
    })

    local doorPos = luxorDoorPosition(luxor, cfg.Luxor.DoorIndex)
    local shown = false
    while Einreise.IsValid(token) and not boarding do
        local dist = #(GetEntityCoords(PlayerPedId()) - doorPos)
        if dist < cfg.EnterDistance then
            if not shown then
                lib.showTextUI(('[%s] In den Luxor einsteigen'):format(cfg.EnterKeyLabel), { icon = 'plane' })
                shown = true
            end
            if IsDisabledControlJustPressed(0, cfg.EnterKey) then boarding = true end
            Wait(0)
        else
            if shown then
                lib.hideTextUI()
                shown = false
            end
            Wait(250)
        end
    end
    if shown then lib.hideTextUI() end
    if not Einreise.IsValid(token) then return end

    local ped = PlayerPedId()
    TaskGoStraightToCoord(ped, doorPos.x, doorPos.y, doorPos.z, 1.0, 2500, GetEntityHeading(ped), 0.5)
    if not Einreise.Wait(cfg.EnterDelay, token) then return end

    Utils.FadeOut(800)
    local ok, response = Einreise.Advance('legal_jet')
    if not ok then return end
    ClearPedTasksImmediately(ped)
    Utils.UnblockControls('airfield_enter')
    Utils.CleanupPhase('legal_airfield')
    Einreise.RunCheckpoint('legal_jet', response, false)
end

---------------------------------------------------------------------------
-- Jet: Fiv3Devs MLO oder Fallback-Flug
---------------------------------------------------------------------------

local function enterJetInterior()
    local coords = Config.JetInteriorCoords
    local cfg = Config.Legal.Jet
    local ped = PlayerPedId()

    Utils.Teleport(coords, { keepFrozen = true, timeout = cfg.InteriorLoadTimeout })

    local interior = 0
    Utils.WaitFor(function()
        interior = GetInteriorAtCoords(coords.x, coords.y, coords.z)
        return interior ~= 0
    end, cfg.InteriorLoadTimeout, 100)

    if interior ~= 0 then
        PinInteriorInMemory(interior)
        Utils.WaitFor(function() return IsInteriorReady(interior) end, 5000, 50)
        Utils.Track('legal_jet', 'fn', function() UnpinInterior(interior) end)
    elseif not HasCollisionLoadedAroundEntity(ped) then
        Utils.Warn('Jet-MLO an Config.JetInteriorCoords nicht gefunden – nutze Fallback-Flug')
        return false
    end

    SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, false)
    SetEntityHeading(ped, coords.w)
    FreezeEntityPosition(ped, false)
    return true
end

local function flyPlaneTo(pilot, plane, target, speed)
    local heading = Utils.HeadingTo(GetEntityCoords(plane), target)
    TaskPlaneMission(pilot, plane, 0, 0, target.x + 0.0, target.y + 0.0, target.z + 0.0, 4, speed + 0.0, 0.0,
        heading, target.z + 250.0, target.z - 250.0, false)
end

local function startFallbackFlight()
    local cfg = Config.Legal.Jet.FallbackFlight
    local ped = PlayerPedId()
    local start = cfg.Start
    local heading = Utils.HeadingTo(start, cfg.Destination)
    local spawn = vector4(start.x, start.y, start.z, heading)

    FreezeEntityPosition(ped, true)
    SetEntityCoords(ped, start.x, start.y, start.z + 15.0, false, false, false, false)

    local plane = Utils.SpawnVehicle('legal_jet', cfg.Model, spawn, { networked = true, invincible = true, locked = 4, frozen = true })
    if not plane then return false end
    local pilot = Utils.SpawnPedInVehicle('legal_jet', cfg.PilotModel, plane, -1, { networked = true })
    if not pilot then return false end
    SetPedCanBeKnockedOffVehicle(pilot, 1)

    FreezeEntityPosition(ped, false)
    TaskWarpPedIntoVehicle(ped, plane, cfg.Seat)
    if not Utils.WaitFor(function() return IsPedInVehicle(ped, plane, false) end, 3000) then
        SetPedIntoVehicle(ped, plane, cfg.Seat)
    end

    FreezeEntityPosition(plane, false)
    SetVehicleEngineOn(plane, true, true, false)
    ControlLandingGear(plane, 3)
    SetVehicleForwardSpeed(plane, cfg.Speed + 0.0)
    flyPlaneTo(pilot, plane, cfg.Destination, cfg.Speed)
    Utils.BlockControls('jet_exit', Utils.ControlSets.exit)
    return true, { vehicle = plane, pilot = pilot, target = 'destination' }
end

local function containJet(mode, plane)
    local ped = PlayerPedId()
    if mode == 'mlo' then
        local cfg = Config.Legal.Jet
        local coords = Config.JetInteriorCoords
        local pos = GetEntityCoords(ped)
        if Utils.Dist2D(pos, coords) > cfg.MaxRadius or math.abs(pos.z - coords.z) > cfg.MaxHeightDiff or IsPedFalling(ped) then
            SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, false)
            SetEntityHeading(ped, coords.w)
            Utils.Help(cfg.LeaveMessage, 4000)
        end
    elseif plane and DoesEntityExist(plane.vehicle) then
        local cfg = Config.Legal.Jet.FallbackFlight
        local vehicle = plane.vehicle
        if not IsPedInVehicle(ped, vehicle, false) then
            TaskWarpPedIntoVehicle(ped, vehicle, cfg.Seat)
        end
        local pos = GetEntityCoords(vehicle)
        if GetEntityHeightAboveGround(vehicle) < cfg.MinHeightAboveGround then
            SetEntityCoords(vehicle, pos.x, pos.y, pos.z + 250.0, false, false, false, false)
            SetVehicleForwardSpeed(vehicle, cfg.Speed + 0.0)
        end
        -- Ziel erreicht → zwischen Ziel und Startpunkt pendeln, bis die Flugzeit abgelaufen ist
        local target = plane.target == 'destination' and cfg.Destination or Utils.ToVec3(cfg.Start)
        if Utils.Dist2D(pos, target) < 500.0 and DoesEntityExist(plane.pilot) then
            plane.target = plane.target == 'destination' and 'start' or 'destination'
            flyPlaneTo(plane.pilot, vehicle, plane.target == 'destination' and cfg.Destination or Utils.ToVec3(cfg.Start), cfg.Speed)
        end
    end
end

---------------------------------------------------------------------------
-- Ankunft: GTA-Online-Intro (MP_INTRO_CONCAT) oder Kamera-Rundflug
---------------------------------------------------------------------------

local function playIntroCutscene(token)
    local cfg = Config.Legal.Arrival
    local ped = PlayerPedId()
    local model = GetEntityModel(ped)
    local female = model == `mp_f_freemode_01` or (model ~= `mp_m_freemode_01` and not IsPedMale(ped))

    RequestCutsceneWithPlaybackList(cfg.Cutscene, female and cfg.PlaybackListFemale or cfg.PlaybackListMale, 8)
    if not Utils.WaitFor(HasCutsceneLoaded, cfg.LoadTimeout, 10) then
        Utils.Warn(('Cutscene "%s" konnte nicht geladen werden – nutze Kamera-Rundflug'):format(cfg.Cutscene))
        RemoveCutscene()
        return false
    end
    Einreise.cutscenePlaying = true

    local selfHandle = female and 'MP_Female_Character' or 'MP_Male_Character'
    local otherHandle = female and 'MP_Male_Character' or 'MP_Female_Character'
    RegisterEntityForCutscene(0, selfHandle, 3, model, 0)
    RegisterEntityForCutscene(ped, selfHandle, 0, 0, 0)
    SetCutsceneEntityStreamingFlags(selfHandle, 0, 1)
    RegisterEntityForCutscene(0, otherHandle, 3, 0, 64)
    if cfg.HideLamar then
        -- Lamar und sein Auto gar nicht erst erzeugen (3 = Entity in der Cutscene nicht anzeigen)
        RegisterEntityForCutscene(0, 'LAMAR', 3, 0, 64)
        RegisterEntityForCutscene(0, 'MP_Lamar_Car', 3, 0, 64)
    end

    local coords = GetEntityCoords(ped)
    for i = 1, 7 do
        local handle = ('MP_Plane_Passenger_%d'):format(i)
        local passenger
        if not cfg.HidePassengers and #cfg.PassengerModels > 0 then
            local passengerModel = cfg.PassengerModels[((i - 1) % #cfg.PassengerModels) + 1]
            passenger = Utils.SpawnPed('legal_cutscene', passengerModel, vector4(coords.x, coords.y, coords.z, 0.0), {})
        end
        if passenger then
            RegisterEntityForCutscene(passenger, handle, 0, 0, 64)
        else
            RegisterEntityForCutscene(0, handle, 3, 0, 64)
        end
    end

    pcall(Config.SetHudVisible, false)
    NewLoadSceneStartSphere(-1212.79, -1673.52, 7.0, 1000.0, 0)
    StartCutscene(4)
    Utils.WaitFor(IsCutscenePlaying, 5000)
    DoScreenFadeIn(1000)

    local deadline = GetGameTimer() + cfg.MaxDuration
    local lastSection = cfg.LastSection or 2
    local cutEarly = false
    while IsCutscenePlaying() and GetGameTimer() < deadline and Einreise.IsValid(token) do
        -- Ab Abschnitt 3 beginnt die Ankunft mit Lamar → vorher beenden
        if cfg.HideLamar and GetCutsceneConcatSectionPlaying() > lastSection then
            cutEarly = true
            DoScreenFadeOut(0)
            break
        end
        Wait(0)
    end
    Utils.Debug(('Intro-Cutscene beendet (Abschnitt %d, vorzeitig: %s)'):format(GetCutsceneConcatSectionPlaying(), tostring(cutEarly)))

    Utils.FadeOut(800)
    if IsCutsceneActive() then StopCutsceneImmediately() end
    RemoveCutscene()
    NewLoadSceneStop()
    Einreise.cutscenePlaying = false
    Utils.CleanupPhase('legal_cutscene')
    return true
end

local function playTour(token)
    local shots = Config.Legal.Arrival.Tour
    pcall(Config.SetHudVisible, false)
    SetEntityVisible(PlayerPedId(), false, false)

    for i, shot in ipairs(shots) do
        if not Einreise.IsValid(token) then break end
        SetFocusPosAndVel(shot.from.x, shot.from.y, shot.from.z, 0.0, 0.0, 0.0)
        local camA = Utils.CreateCam('legal_tour', shot.from, 50.0)
        local camB = Utils.CreateCam('legal_tour', shot.to, 50.0)
        PointCamAtCoord(camA, shot.lookAt.x, shot.lookAt.y, shot.lookAt.z)
        PointCamAtCoord(camB, shot.lookAt.x, shot.lookAt.y, shot.lookAt.z)
        SetCamActive(camA, true)
        RenderScriptCams(true, false, 0, true, true)
        Einreise.Wait(i == 1 and 1500 or 600, token)
        DoScreenFadeIn(700)
        SetCamActiveWithInterp(camB, camA, shot.duration, 1, 1)
        if shot.text then Utils.Subtitle(('~g~%s'):format(shot.text), shot.duration - 600) end
        Einreise.Wait(shot.duration, token)
        Utils.FadeOut(500)
        Utils.CleanupPhase('legal_tour')
    end

    RenderScriptCams(false, false, 0, true, false)
    Utils.CleanupPhase('legal_tour')
    ClearFocus()
    SetEntityVisible(PlayerPedId(), true, false)
    return true
end

local function playArrival(token)
    local cfg = Config.Legal.Arrival
    Utils.SetCayoLoaded(false)
    Utils.Teleport(cfg.SpawnCoords, { keepFrozen = true })

    local played = false
    if cfg.Mode == 'cutscene' then
        local ok, result = pcall(playIntroCutscene, token)
        played = ok and result
        if not ok then
            Utils.Warn(('Cutscene-Fehler: %s'):format(tostring(result)))
            Einreise.cutscenePlaying = false
            if IsCutsceneActive() then StopCutsceneImmediately() end
            RemoveCutscene()
        end
    end
    if not played and Einreise.IsValid(token) then playTour(token) end
    if not Einreise.IsValid(token) then return false end

    Utils.FadeOut(500)
    Utils.Teleport(cfg.SpawnCoords)
    pcall(Config.SetHudVisible, true)
    return true
end

Einreise.Handlers.legal_jet = function(token, data)
    local flightCfg = Config.Legal.Flight
    local remaining = data.flightRemaining or flightCfg.Duration
    Utils.FadeOut()

    local mode, plane = 'mlo', nil
    local hasMlo = not Utils.IsZeroVector(Config.JetInteriorCoords)
    local ready = hasMlo and enterJetInterior()
    if not ready then
        if hasMlo and not Config.Legal.Jet.FallbackToFlight then
            -- Fallback deaktiviert: trotzdem im MLO bleiben (Kollision lädt evtl. verzögert)
            local coords = Config.JetInteriorCoords
            SetEntityCoords(PlayerPedId(), coords.x, coords.y, coords.z, false, false, false, false)
            FreezeEntityPosition(PlayerPedId(), false)
            ready = true
        else
            mode = 'flight'
            ready, plane = startFallbackFlight()
        end
    end
    if not ready then error('Weder Jet-MLO noch Fallback-Flug konnten geladen werden') end
    if not Einreise.IsValid(token) then return end

    local shake = Config.Legal.Jet.CamShake
    if shake and shake.Name then ShakeGameplayCam(shake.Name, shake.Amplitude) end
    Utils.FadeIn(1500)
    Utils.Subtitle(flightCfg.Subtitle, 7000)

    local endTime = GetGameTimer() + remaining
    local lastSecond
    while Einreise.IsValid(token) and not Einreise.skipFlight and GetGameTimer() < endTime do
        containJet(mode, plane)
        if flightCfg.ShowTimer then
            local left = endTime - GetGameTimer()
            local second = math.ceil(left / 1000)
            if second ~= lastSecond then
                lastSecond = second
                lib.showTextUI(('Landung in %s'):format(Utils.FormatTime(left)), { icon = 'plane-arrival', position = 'top-center' })
            end
        end
        Wait(250)
    end

    lib.hideTextUI()
    StopGameplayCamShaking(true)
    if not Einreise.IsValid(token) then return end

    Utils.FadeOut(1500)
    Utils.UnblockControls('jet_exit')
    Utils.CleanupPhase('legal_jet')
    if not playArrival(token) then return end

    if Einreise.Finish() then
        local shard = Config.Legal.Arrival.Shard
        if shard.Enabled then Utils.ShowShard(shard.Title, shard.Subtitle, shard.Duration) end
        Utils.Subtitle('Willkommen in ~g~Los Santos~s~!', 6000)
    end
end
