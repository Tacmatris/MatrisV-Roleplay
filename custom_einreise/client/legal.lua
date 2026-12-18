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

-- Komplette Taxistrecke: Spawn → Route → Despawn
local function taxiPath()
    local cfg = Config.Legal.Taxi
    local path = { Utils.ToVec3(cfg.Spawn) }
    for i = 1, #cfg.Route do path[#path + 1] = Utils.ToVec3(cfg.Route[i]) end
    path[#path + 1] = Utils.ToVec3(cfg.Despawn)
    return path
end

local function autopilotEnabled()
    local ap = Config.Legal.Taxi.Autopilot
    return ap ~= nil and ap ~= false and ap.Enabled ~= false
end

---------------------------------------------------------------------------
-- Autopilot: Das Taxi fährt die Wegpunkte als EINE durchgehende Linie mit gleichmäßigem Tempo ab.
-- Die GTA-KI bremst vor jedem Ziel ab – deshalb lenkt und beschleunigt hier das Script. Die KI bekommt nur ein
-- Ziel weit voraus (für Lenkrad- und Gas-Optik) und kommt ihm nie nahe genug, um zu bremsen.
---------------------------------------------------------------------------

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- Fortschritt (0–1) einer Position auf dem Teilstück a → b und dessen Länge
local function segmentProgress(a, b, pos)
    local abx, aby = b.x - a.x, b.y - a.y
    local lengthSq = abx * abx + aby * aby
    if lengthSq < 0.01 then return 1.0, 0.0 end
    return ((pos.x - a.x) * abx + (pos.y - a.y) * aby) / lengthSq, math.sqrt(lengthSq)
end

-- Punkt "distance" Meter weiter auf der Linie (ab der Projektion von pos auf Teilstück seg) und Reststrecke bis
-- zum Ende. Über das Ende hinaus wird die letzte Richtung verlängert.
local function alongPath(points, seg, pos, distance)
    local a, b = points[seg], points[seg + 1]
    local t = clamp((segmentProgress(a, b, pos)), 0.0, 1.0)
    local x, y, z = a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t
    local left, point, remaining = distance, nil, 0.0
    for i = seg, #points - 1 do
        local n = points[i + 1]
        local d = math.sqrt((n.x - x) ^ 2 + (n.y - y) ^ 2)
        remaining = remaining + d
        if not point then
            if d >= left and d > 0.01 then
                local f = left / d
                point = vector3(x + (n.x - x) * f, y + (n.y - y) * f, z + (n.z - z) * f)
            else
                left = left - d
            end
        end
        x, y, z = n.x, n.y, n.z
    end
    if not point then
        local last, prev = points[#points], points[#points - 1]
        local dx, dy = last.x - prev.x, last.y - prev.y
        local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
        point = vector3(last.x + dx / len * left, last.y + dy / len * left, last.z)
    end
    return point, remaining
end

-- Steht der Spieler vor dem Taxi auf der Fahrspur? → anhalten statt überfahren
local function playerInPath(vehicle, pos, heading, range)
    local ped = PlayerPedId()
    if IsPedInVehicle(ped, vehicle, false) then return false end
    local p = GetEntityCoords(ped)
    if math.abs(p.z - pos.z) > 4.0 then return false end
    local rad = math.rad(heading)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local dx, dy = p.x - pos.x, p.y - pos.y
    local ahead = dx * fx + dy * fy
    return ahead > 0.0 and ahead < range and math.abs(dx * fy - dy * fx) < 2.6
end

local function stopAutopilot(taxi)
    if taxi and taxi.autopilot then
        taxi.autopilot.active = false
        taxi.autopilot = nil
    end
end

-- points = Strecke (vector3-Liste), seg = Teilstück, auf dem das Taxi gerade fährt, speed in m/s
local function startAutopilot(taxi, points, seg, speed)
    local cfg = Config.Legal.Taxi
    local apCfg = type(cfg.Autopilot) == 'table' and cfg.Autopilot or {}
    stopAutopilot(taxi)
    local ap = { active = true, finished = false, blocked = false, points = points, pausedUntil = 0 }
    ap.seg = clamp(seg or 1, 1, math.max(1, #points - 1))
    taxi.autopilot = ap
    if #points < 2 then
        ap.active, ap.finished = false, true
        return ap
    end

    local vehicle, driver = taxi.vehicle, taxi.driver
    speed = (speed or cfg.Speed) + 0.0
    local finishRadius = cfg.WaypointRadius or 7.0
    local turnRate = apCfg.TurnRate or 45.0
    local accel, braking = apCfg.Acceleration or 2.5, apCfg.Braking or 7.0
    local brakeDistance = apCfg.BrakeDistance or 12.0
    local lookAhead = apCfg.LookAhead or 9.0

    CreateThread(function()
        local current = GetEntitySpeed(vehicle)
        local aiTarget
        local last = GetGameTimer()
        while ap.active and DoesEntityExist(vehicle) and DoesEntityExist(driver) do
            local now = GetGameTimer()
            local dt = math.min(0.1, (now - last) / 1000.0)
            last = now
            if now < ap.pausedUntil then
                aiTarget = nil
                current = GetEntitySpeed(vehicle)
                goto continue
            end
            do
                local pos = GetEntityCoords(vehicle)
                local fall = GetEntityVelocity(vehicle).z -- vor dem Lenken lesen (SetEntityRotation setzt sie zurück)

                -- Teilstück weiterschalten, sobald es durchfahren ist – am Wegpunkt selbst wird nicht gebremst
                while ap.seg < #points - 1 do
                    local t = segmentProgress(points[ap.seg], points[ap.seg + 1], pos)
                    if t >= 1.0 or Utils.Dist2D(pos, points[ap.seg + 1]) < 3.0 then ap.seg = ap.seg + 1 else break end
                end

                local target, remaining = alongPath(points, ap.seg, pos, math.max(lookAhead, current))
                if remaining <= finishRadius then
                    ap.finished = true
                    break
                end

                -- Lenken: Fahrtrichtung mit begrenzter Drehgeschwindigkeit zum Punkt kurz voraus
                local rot = GetEntityRotation(vehicle, 2)
                local desired = Utils.HeadingTo(pos, target)
                local headingError = ((desired - rot.z + 540.0) % 360.0) - 180.0
                local delta = clamp(headingError, -turnRate * dt, turnRate * dt)
                local heading = rot.z + delta
                if math.abs(delta) > 0.001 then SetEntityRotation(vehicle, rot.x, rot.y, heading, 2, true) end

                -- Spieler steht vor dem Taxi auf der Fahrbahn → Fahrer bremst (kein Durchdrehen der Räder)
                local blocked = playerInPath(vehicle, pos, heading, brakeDistance)
                if blocked ~= ap.blocked then
                    ap.blocked = blocked
                    if blocked then TaskVehicleTempAction(driver, vehicle, 27, 600000) else aiTarget = nil end
                end

                -- KI-Ziel weit voraus (nur Optik), wird erneuert, lange bevor die KI abbremsen würde
                if not blocked and (not aiTarget or Utils.Dist2D(pos, aiTarget) < 30.0) then
                    local nextTarget = alongPath(points, ap.seg, pos, 60.0)
                    if not aiTarget or Utils.Dist2D(nextTarget, aiTarget) > 5.0 then
                        aiTarget = nextTarget
                        taxiDrive(taxi, aiTarget, speed)
                    end
                end

                -- Tempo: gleichmäßig; angehalten wird nur für den Spieler auf der Fahrbahn, in engen Kurven langsamer
                local wanted = blocked and 0.0 or speed
                if math.abs(headingError) > 35.0 then wanted = math.min(wanted, speed * 0.6) end
                local rate = wanted > current and accel or braking
                current = current + clamp(wanted - current, -rate * dt, rate * dt)
                Utils.DriveForward(vehicle, current, fall) -- bleibt auf der Straße, schwebt nicht
            end
            ::continue::
            Wait(0)
        end
        ap.active = false
    end)
    return ap
end

-- Autopilot hängt fest: in Sichtweite kurz zurücksetzen, außer Sicht zum nächsten Wegpunkt versetzen
local function unstickAutopilot(taxi)
    local ap = taxi.autopilot
    if not ap then return end
    local vehicle = taxi.vehicle
    local visible = IsEntityOnScreen(vehicle) and #(GetEntityCoords(vehicle) - GetEntityCoords(PlayerPedId())) < 150.0
    if visible then
        ap.pausedUntil = GetGameTimer() + 1500
        TaskVehicleTempAction(taxi.driver, vehicle, 3, 1500) -- bremsen + zurücksetzen
        return
    end
    local points = ap.points
    local nextIndex = math.min(ap.seg + 1, #points)
    local target = points[nextIndex]
    local after = points[nextIndex + 1]
    local heading = after and Utils.HeadingTo(target, after) or Utils.HeadingTo(points[nextIndex - 1], target)
    SetEntityCoords(vehicle, target.x, target.y, target.z, false, false, false, false)
    SetEntityHeading(vehicle, heading)
    SetVehicleOnGroundProperly(vehicle)
    ap.seg = math.min(nextIndex, #points - 1)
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
    Utils.PlaceOnGround(vehicle, 3000) -- erst wenn die Straße darunter geladen ist, sonst schwebt/fällt es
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
    stopAutopilot(taxi)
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

-- Wegpunkt erreicht? Zwischenpunkte gelten schon im Vorausradius (oder wenn sie bereits passiert wurden) als
-- erreicht, damit das Taxi durchfährt statt vor jedem Punkt abzubremsen. Nur der letzte Punkt wird angefahren.
local function waypointReached(pos, path, index, previous)
    local cfg = Config.Legal.Taxi
    local target = Utils.ToVec3(path[index])
    local distance = #(pos - target)
    if index >= #path then return distance < cfg.WaypointRadius end
    local radius = math.max(cfg.WaypointRadius, cfg.PassRadius or 22.0)
    if distance < radius then return true end
    if not previous or distance > radius * 3.0 then return false end
    -- schon vorbeigefahren: Position liegt hinter dem Wegpunkt (in Fahrtrichtung vom vorherigen Punkt aus)
    local dx, dy = target.x - previous.x, target.y - previous.y
    return (pos.x - target.x) * dx + (pos.y - target.y) * dy > 0.0
end

-- Nach dem Absetzen: zurück zur Taxistrecke (KI bis zum Spawn-Punkt, dann Autopilot über die Route) und erst am
-- Despawn-Punkt löschen
local function returnTaxiToDespawn(taxi)
    local cfg = Config.Legal.Taxi
    local path = taxiPath()

    CreateThread(function()
        local index = 1
        local previous = GetEntityCoords(taxi.vehicle)
        stopAutopilot(taxi)
        taxiDrive(taxi, path[index], cfg.ReturnSpeed)
        local lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
        while Einreise.active and Utils.IsTracked('legal_taxi', taxi.vehicle)
            and DoesEntityExist(taxi.vehicle) and DoesEntityExist(taxi.driver) do
            local pos = GetEntityCoords(taxi.vehicle)
            local now = GetGameTimer()
            local ap = taxi.autopilot
            if ap then
                if ap.finished then
                    despawnTaxi(taxi)
                    return
                end
                index = ap.seg + 1
            elseif waypointReached(pos, path, index, previous) then
                if index >= #path then
                    despawnTaxi(taxi)
                    return
                end
                previous = path[index]
                index = index + 1
                if autopilotEnabled() then
                    startAutopilot(taxi, path, index - 1, cfg.ReturnSpeed)
                else
                    taxiDrive(taxi, path[index], cfg.ReturnSpeed)
                end
            end
            if #(pos - lastPos) > 1.0 or (ap and ap.blocked) then
                lastPos, lastMove = pos, now
            elseif now - lastMove > cfg.StuckTimeout then
                if ap then
                    unstickAutopilot(taxi)
                else
                    unstickTaxi(taxi, path[index], path[index + 1], cfg.ReturnSpeed)
                end
                lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
            end
            Wait(150)
        end
        stopAutopilot(taxi)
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

-- Am Airfield: Taxi fährt an und ist delay ms nach dem Aussteigen verschwunden (blendet zum Schluss aus)
local function despawnTaxiAfterExit(taxi, delay)
    CreateThread(function()
        local vehicle, driver = taxi.vehicle, taxi.driver
        local fade = math.min(1000, delay // 2)
        local start = GetGameTimer()
        -- kurz warten, damit der Spieler von der Tür weg ist, dann losfahren
        Wait(math.min(800, delay - fade))
        if DoesEntityExist(vehicle) and DoesEntityExist(driver) then
            SetVehicleDoorsShut(vehicle, false)
            TaskVehicleDriveWander(driver, vehicle, 12.0, Config.Legal.Taxi.DrivingStyle or 786603)
        end
        local fadeAt = start + delay - fade
        while GetGameTimer() < fadeAt and DoesEntityExist(vehicle) do Wait(50) end
        while DoesEntityExist(vehicle) do
            local t = (GetGameTimer() - fadeAt) / math.max(fade, 1)
            if t >= 1.0 then break end
            local alpha = math.floor(255 * (1.0 - t))
            SetEntityAlpha(vehicle, alpha, false)
            if DoesEntityExist(driver) then SetEntityAlpha(driver, alpha, false) end
            Wait(0)
        end
        despawnTaxi(taxi)
    end)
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
    if autopilotEnabled() and taxi.path then
        startAutopilot(taxi, taxi.path, math.max(1, (taxi.index or 2) - 1), cfg.Speed * 1.4)
    else
        taxiDrive(taxi, cfg.Despawn, cfg.Speed * 1.4)
    end

    -- Kurze Fahr-Cutscene
    Einreise.SetHud(false)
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
    stopAutopilot(taxi)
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
    Einreise.SetHud(true)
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

    -- Taxi fährt los und ist DespawnAfterExit ms nach dem Aussteigen weg (0 = zurück zum Despawn-Punkt)
    SetVehicleDoorsShut(taxi.vehicle, false)
    SetVehicleDoorsLocked(taxi.vehicle, 2)
    if taxi.blip then
        Utils.Release('legal_taxi', taxi.blip)
        taxi.blip = nil
    end
    local despawnAfter = cfg.DespawnAfterExit or 4000
    if despawnAfter > 0 then
        despawnTaxiAfterExit(taxi, despawnAfter)
    else
        returnTaxiToDespawn(taxi)
    end

    Einreise.RunCheckpoint('legal_airfield', Einreise.data, false)
end

local function runTaxiLoop(token)
    local cfg = Config.Legal.Taxi
    local path = taxiPath() -- Spawn → Route → Despawn
    local useAutopilot = autopilotEnabled()

    local taxi, state, index = nil, 'spawn', 2 -- index = nächster Wegpunkt in path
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
        stopAutopilot(taxi)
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

    -- Losfahren bzw. nach dem Warten weiterfahren (Autopilot ab dem aktuellen Teilstück)
    local function drive()
        if useAutopilot then
            startAutopilot(taxi, path, math.max(1, index - 1), cfg.Speed)
        else
            taxiDrive(taxi, path[index])
        end
    end

    while Einreise.IsValid(token) do
        local ped = PlayerPedId()
        local playerCoords = GetEntityCoords(ped)
        local now = GetGameTimer()
        local sleep = 200

        if state == 'spawn' then
            taxi = spawnTaxi(networked)
            if taxi and DoesEntityExist(taxi.vehicle) and DoesEntityExist(taxi.driver) then
                -- startet am Spawn-Punkt und fährt die Route ohne Halt bis zum Despawn-Punkt ab
                taxi.path = path
                index = 2
                drive()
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
            local ap = state == 'driving' and taxi.autopilot or nil
            if #(vehicleCoords - lastPos) > 1.0 or (ap and ap.blocked) then
                lastPos, lastMove = vehicleCoords, now
            elseif now - lastMove > cfg.StuckTimeout then
                lastPos, lastMove = vehicleCoords, now
                if state == 'hailed' then
                    -- steckt auf dem Weg zum Spieler fest → hier anhalten und warten
                    stopForBoarding()
                elseif ap then
                    unstickAutopilot(taxi)
                else
                    unstickTaxi(taxi, path[index], path[index + 1], cfg.Speed)
                    lastPos, lastMove = GetEntityCoords(taxi.vehicle), GetGameTimer()
                end
                goto continue
            end

            if state == 'driving' then
                sleep = math.min(sleep, 100)
                local missed = false
                if useAutopilot then
                    if ap and ap.finished then
                        missed = true
                    elseif not ap or not ap.active then
                        drive() -- Autopilot neu starten (z. B. nach dem Warten am Straßenrand)
                    elseif ap then
                        index = ap.seg + 1
                    end
                elseif waypointReached(vehicleCoords, path, index, path[index - 1]) then
                    if index >= #path then
                        missed = true
                    else
                        index = index + 1
                        taxiDrive(taxi, path[index])
                    end
                end
                taxi.index = index
                if missed then
                    -- Despawn-Punkt erreicht = Spieler hat das Taxi verpasst → erst jetzt Countdown
                    showText(nil)
                    vanished = 0
                    resetTaxi(cfg.RespawnDelay, true)
                    Utils.Subtitle(cfg.MissedMessage:format(formatDuration(cfg.RespawnDelay)), 7000)
                    goto continue
                end

                if #(playerCoords - vehicleCoords) < cfg.WhistleDistance and not IsPedInAnyVehicle(ped, false) then
                    showText(('[%s] Taxi heranpfeifen'):format(cfg.WhistleKeyLabel))
                    sleep = 0
                    if IsControlJustPressed(0, cfg.WhistleKey) or IsDisabledControlJustPressed(0, cfg.WhistleKey) then
                        showText(nil)
                        Utils.PlayAnim(ped, cfg.WhistleAnim, 48, 2600)
                        stopPoint = stopPointFor(vehicleCoords, path[index], playerCoords)
                        stopAutopilot(taxi)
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
                    drive()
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

    Utils.Teleport(coords, { keepFrozen = true, timeout = cfg.InteriorLoadTimeout, interior = true })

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
    Utils.GuardFall(coords) -- MLO liegt unter der Map: nicht durch einen noch nicht fertigen Boden fallen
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

    -- Das Flugzeug stellt (wie im Original-Script fm_intro) das Script: ohne "MP_Plane" fehlt der Jet beim
    -- Überflug der Tennis-Szene und bei der Landung. Dazu die Triebwerks-Abgase und der Reifenqualm beim Aufsetzen.
    local plane, fxAsset = nil, cfg.PlanePtfxAsset or 'scr_mp_creator'
    local hasFx = false
    if cfg.PlaneModel then
        local hash = Utils.LoadModel(cfg.PlaneModel)
        if hash then
            plane = CreateObject(hash, -1200.0, -1490.0, 142.385, false, false, false)
            SetModelAsNoLongerNeeded(hash)
        end
        if plane and plane ~= 0 then
            Utils.Track('legal_cutscene', 'entity', plane)
            SetEntityLodDist(plane, 3000)
            Citizen.InvokeNative(0x3910051CCECDB00C, plane, false) -- SET_ENTITY_SHOULD_FREEZE_WAITING_ON_COLLISION
            hasFx = Utils.LoadPtfx(fxAsset)
            if hasFx then
                for _, x in ipairs({ -5.403, 6.629 }) do
                    UseParticleFxAsset(fxAsset)
                    local fx = StartParticleFxLoopedOnEntity('scr_mp_intro_plane_exhaust', plane, x, -8.0, -2.2, 0.0, 0.0, 0.0, 1.0, false, false, false)
                    Utils.Track('legal_cutscene', 'ptfx', fx)
                end
            end
            SetEntityVisible(plane, true, false)
            RegisterEntityForCutscene(plane, 'MP_Plane', 0, 0, 0)
        else
            plane = nil
            Utils.Warn(('Cutscene-Flugzeug "%s" konnte nicht erzeugt werden'):format(cfg.PlaneModel))
        end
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

    Einreise.SetHud(false)
    LoadCloudHat('CONTRAILS', 0.0)
    Citizen.InvokeNative(0xBEB2D9A1D9A8F55A, 9, 9, 9, 9) -- SET_SRL_READAHEAD_TIMES (in FiveM ohne Namen)
    StartCutscene(4)
    Utils.WaitFor(IsCutscenePlaying, 10000)
    DoScreenFadeIn(300) -- schnell einblenden, damit die Tennis-Szene von Anfang an zu sehen ist

    -- Die Cutscene läuft vollständig durch (Abspielliste enthält nur Tennis, Flug und Landung)
    local deadline = GetGameTimer() + cfg.MaxDuration
    local cutAfter = cfg.CutAfterSection
    local section, cutEarly, touchdown = -1, false, false
    while IsCutscenePlaying() and GetGameTimer() < deadline and Einreise.IsValid(token) do
        -- GET_CUTSCENE_CONCAT_SECTION_PLAYING (in FiveM ohne Namen)
        local current = Citizen.InvokeNative(0x583DF8E3D4AFBD98, Citizen.ResultAsInteger())
        if current ~= section then
            section = current
            Utils.Debug(('Intro-Cutscene: Abschnitt %d (%d ms)'):format(section, GetCutsceneTime()))
        end
        -- Aufsetzen auf der Landebahn (Zeitpunkt aus dem Original-Script)
        if plane and hasFx and not touchdown and section == 2 and GetCutsceneTime() > 23146 and DoesEntityExist(plane) then
            touchdown = true
            for _, x in ipairs({ -2.508, 3.508 }) do
                UseParticleFxAsset(fxAsset)
                StartParticleFxNonLoopedOnEntity('scr_mp_plane_landing_tyre_smoke', plane, x, -3.666, -3.584, 0.0, 0.0, -90.0, 1.0, false, false, false)
            end
        end
        if cutAfter and section > cutAfter then
            cutEarly = true
            DoScreenFadeOut(0)
            break
        end
        Wait(0)
    end
    Utils.Debug(('Intro-Cutscene beendet (Abschnitt %d, vorzeitig: %s)'):format(section, tostring(cutEarly)))

    Utils.FadeOut(800)
    if IsCutsceneActive() then StopCutsceneImmediately() end
    RemoveCutscene()
    UnloadCloudHat('CONTRAILS', 0.0)
    Einreise.cutscenePlaying = false
    Utils.CleanupPhase('legal_cutscene')
    return true
end

---------------------------------------------------------------------------
-- Rundtour (nach der Cutscene)
---------------------------------------------------------------------------

local TOUR_PHASE = 'legal_tour'
local TOUR_FADE = 600

-- Umgebung an der Kameraposition laden, solange das Bild schwarz ist
local function preloadAt(pos, token)
    SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)
    Utils.WaitForWorld(pos, {
        radius = 200.0, interior = false, timeout = (Config.MapLoad or {}).ShotTimeout or 6000, streamWait = 2500,
        valid = function() return Einreise.IsValid(token) end,
    })
    Einreise.Wait(250, token)
end

-- kürzester Weg zwischen zwei Blickrichtungen (z. B. 28° → 358° = -30°)
local function lerpHeading(from, to, t)
    local delta = ((to - from + 540.0) % 360.0) - 180.0
    return from + delta * t
end

local function smooth(t)
    return t * t * (3.0 - 2.0 * t)
end

-- Stadtteil des gezeigten Ortes (z. B. "Pillbox Hill") für die Zeile unter dem Namen
local function shotZone(shot)
    local p = shot.lookAt or shot.coords
    if not p and shot.from and shot.to then
        p = vector3((shot.from.x + shot.to.x) / 2.0, (shot.from.y + shot.to.y) / 2.0, (shot.from.z + shot.to.z) / 2.0)
    end
    if not p then return nil end
    local zone = GetNameOfZone(p.x + 0.0, p.y + 0.0, p.z + 0.0)
    if not zone or zone == '' then return nil end
    local label = GetLabelText(zone)
    if not label or label == '' or label == 'NULL' then return nil end
    return label
end

-- Einblenden, Text, update(t) jeden Frame, kurz vor Ende ausblenden
local function runShot(shot, token, update)
    local duration = shot.duration or 7000
    local start = GetGameTimer()
    local fading, captioned = false, false
    local captionMode = Config.Legal.Arrival.Captions or 'nui'
    DoScreenFadeIn(700)
    if shot.text and captionMode == 'subtitle' then Utils.Subtitle(('~g~%s'):format(shot.text), duration - TOUR_FADE) end
    if shot.help then Utils.Help(shot.help, shot.helpDuration or duration) end
    while Einreise.IsValid(token) do
        local elapsed = GetGameTimer() - start
        local t = math.min(1.0, elapsed / duration)
        if update then update(t) end
        -- Name unter dem Gebäude: kurz nach dem Einblenden rein, vor dem Ausblenden wieder raus
        if shot.text and captionMode == 'nui' and not captioned and elapsed >= 500 then
            captioned = true
            local sub = shot.sub
            if sub == nil and Config.Legal.Arrival.CaptionZone then sub = shotZone(shot) end
            Utils.Caption.Show(shot.text, sub or nil)
        end
        if not fading and elapsed >= duration - TOUR_FADE then
            fading = true
            Utils.Caption.Hide()
            DoScreenFadeOut(TOUR_FADE)
        end
        if t >= 1.0 then break end
        Wait(0)
    end
    Utils.Caption.Hide()
    Utils.WaitFor(IsScreenFadedOut, 1500)
    return Einreise.IsValid(token)
end

---------------------------------------------------------------------------
-- Tuning-Konvoi (Vorbeifahrt einer Tuning-Gruppe)
---------------------------------------------------------------------------

-- Tuning-Teile nach Namen (Werte wie in den ESX/QB-Fahrzeugdaten, z. B. modSpoilers = 4)
local MOD_TYPES = {
    spoiler = 0, frontBumper = 1, rearBumper = 2, sideSkirt = 3, exhaust = 4, frame = 5, grille = 6,
    hood = 7, fender = 8, rightFender = 9, roof = 10, engine = 11, brakes = 12, transmission = 13,
    horns = 14, suspension = 15, armor = 16, frontWheels = 23, backWheels = 24, livery = 48,
}

-- Festes Tuning eines Konvoi-Autos aus der Config (Lack, Perllack, Teile, Unterbodenbeleuchtung)
local function applyTuning(vehicle, car, model)
    SetVehicleModKit(vehicle, 0)
    local paint = car.paint or {}
    if paint.primary or paint.secondary then
        local primary, secondary = GetVehicleColours(vehicle)
        ClearVehicleCustomPrimaryColour(vehicle)
        ClearVehicleCustomSecondaryColour(vehicle)
        SetVehicleColours(vehicle, paint.primary or primary, paint.secondary or paint.primary or secondary)
    end
    if paint.pearl or paint.wheels then
        local pearl, wheel = GetVehicleExtraColours(vehicle)
        SetVehicleExtraColours(vehicle, paint.pearl or pearl, paint.wheels or wheel)
    end
    for name, index in pairs(car.mods or {}) do
        local modType = type(name) == 'number' and name or MOD_TYPES[name]
        if not modType then
            Utils.Warn(('Tuning-Konvoi: unbekanntes Tuning-Teil "%s" bei %s'):format(tostring(name), model))
        else
            local count = GetNumVehicleMods(vehicle, modType)
            if not count or count <= 0 then
                Utils.Warn(('Tuning-Konvoi: %s hat keine Teile für "%s"'):format(model, tostring(name)))
            else
                local value = math.floor(index)
                if value >= count then
                    Utils.Warn(('Tuning-Konvoi: %s "%s" %d gibt es nicht (0–%d), nehme %d'):format(model, tostring(name), value, count - 1, count - 1))
                    value = count - 1
                end
                SetVehicleMod(vehicle, modType, value, false)
            end
        end
    end
    if car.livery then SetVehicleLivery(vehicle, car.livery) end
    if car.windowTint then SetVehicleWindowTint(vehicle, car.windowTint) end
    if car.xenon then
        ToggleVehicleMod(vehicle, 22, true)
        SetVehicleXenonLightsColor(vehicle, car.xenon)
    end
    if car.neon then
        for side = 0, 3 do SetVehicleNeonLightEnabled(vehicle, side, true) end
        SetVehicleNeonLightsColour(vehicle, car.neon[1], car.neon[2], car.neon[3])
    end
    SetVehicleDirtLevel(vehicle, 0.0)
end

-- Modellname eines Konvoi-Autos: model, sonst die erste verfügbare Schreibweise aus alternatives
local function convoyCandidates(car)
    local list = { car.model }
    for _, alt in ipairs(car.alternatives or {}) do list[#list + 1] = alt end
    return list
end

local function groundBelow(pos)
    local found, z = GetGroundZFor_3dCoord(pos.x + 0.0, pos.y + 0.0, pos.z + 3.0, false)
    if found and math.abs(z - pos.z) < 6.0 then return z end
    return pos.z - 1.0
end

-- Alle Modelle der Tuning-Gruppe (Autos, Ersatzautos, Fahrer) einer Liste von Tour-Einträgen
local function convoyModels(shots)
    local list = {}
    for _, shot in ipairs(shots or {}) do
        local cfg = shot.convoy
        if cfg then
            for _, car in ipairs(cfg.cars or {}) do
                for _, model in ipairs(convoyCandidates(car)) do list[#list + 1] = model end
            end
            for _, model in ipairs(cfg.drivers or {}) do list[#list + 1] = model end
        end
    end
    return list
end

-- Schon zu Beginn der Ankunft anfordern: Addon-Autos brauchen beim ersten Laden oft mehrere Sekunden.
-- So sind sie fertig, wenn die Vorbeifahrt kommt (die Cutscene davor dauert über eine Minute).
local function prefetchConvoyModels()
    for _, model in ipairs(convoyModels(Config.Legal.Arrival.Tour)) do
        if Utils.IsModelAvailable(model) then RequestModel(GetHashKey(model)) end
    end
end

local function releaseConvoyModels(shot)
    for _, model in ipairs(convoyModels({ shot })) do
        if Utils.IsModelAvailable(model) then SetModelAsNoLongerNeeded(GetHashKey(model)) end
    end
end

-- Konvoi neben der Kamerafahrt erzeugen. Rückgabe: Steuerung, die jeden Frame aufgerufen wird.
-- Die Autos stehen eingefroren bereit, bis die Kollision geladen ist, und fahren erst mit der Kamera los.
local function spawnConvoy(shot, token)
    local cfg = shot.convoy
    local from, to = shot.from, shot.to
    local dx, dy = to.x - from.x, to.y - from.y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1.0 then return nil end
    local travelHeading = Utils.HeadingTo(from, to)
    local camSpeed = length / ((shot.duration or 8000) / 1000.0)
    local oncoming = cfg.mode == 'oncoming'
    local carHeading = oncoming and (travelHeading + 180.0) % 360.0 or travelHeading
    local speed = oncoming and (cfg.speed or 16.0) or (camSpeed + (cfg.extraSpeed or 9.0))
    local base = vector3(from.x, from.y, from.z)
    local lane = cfg.lane or -3.6

    local cars, names = {}, {}

    -- Startpunkte berechnen und Kollision dort anfordern
    local slots = {}
    for i, entry in ipairs(cfg.cars or {}) do
        local along
        if oncoming then
            along = (cfg.ahead or 120.0) + (i - 1) * (cfg.gap or 14.0)
        else
            along = -((cfg.behind or 16.0) + (i - 1) * (cfg.gap or 14.0))
        end
        local p = Utils.Offset(base, travelHeading, vector3(lane, along, 0.0))
        RequestCollisionAtCoord(p.x, p.y, p.z)
        slots[i] = { entry = entry, pos = p }
    end
    local deadline = GetGameTimer() + 2500
    for _, slot in ipairs(slots) do
        local p = slot.pos
        local ground
        repeat
            RequestCollisionAtCoord(p.x, p.y, p.z)
            local found, z = GetGroundZFor_3dCoord(p.x + 0.0, p.y + 0.0, p.z + 3.0, false)
            if found and math.abs(z - p.z) < 8.0 then ground = z else Wait(50) end
        until ground or GetGameTimer() > deadline or not Einreise.IsValid(token)
        slot.ground = ground or (p.z - 1.0)
    end

    ClearAreaOfVehicles(from.x, from.y, from.z, length + 80.0, false, false, false, false, false, false, 0)
    for i, slot in ipairs(slots) do
        local p = slot.pos
        local entry = slot.entry
        local plate = entry.plate or ('TUNER %02d'):format(i)
        local vehicle, model
        -- Nur genau dieses Auto (bzw. eine seiner Schreibweisen aus alternatives), keine Ersatzautos
        for _, candidate in ipairs(convoyCandidates(entry)) do
            if Utils.IsModelAvailable(candidate) then
                vehicle = Utils.SpawnVehicle(TOUR_PHASE, candidate, vector4(p.x, p.y, slot.ground + 0.6, carHeading), {
                    plate = plate, frozen = true, invincible = true,
                })
                if vehicle then
                    model = candidate
                    break
                end
            end
        end
        if not vehicle then
            Utils.Warn(('Tuning-Konvoi: "%s" ist auf dem Server nicht verfügbar (Spawnname prüfen) – das Auto fehlt in der Szene'):format(table.concat(convoyCandidates(entry), '" / "')))
        else
            SetEntityLoadCollisionFlag(vehicle, true, 1)
            SetEntityLodDist(vehicle, 600)
            SetEntityVisible(vehicle, true, false)
            applyTuning(vehicle, entry, model)
            SetVehicleEngineOn(vehicle, true, true, false)
            SetVehicleLights(vehicle, 2)
            SetVehicleRadioEnabled(vehicle, false)
            -- Fahrer abwechselnd aus der Liste
            local drivers = cfg.drivers or { 'a_m_y_carclub_01' }
            local driverModel = drivers[((i - 1) % math.max(#drivers, 1)) + 1]
            if not driverModel or not Utils.IsModelAvailable(driverModel) then
                driverModel = Utils.ResolveModel(drivers, { 'a_m_y_stbla_02', 'a_m_y_hipster_01' })
            end
            local driver = driverModel and Utils.SpawnPedInVehicle(TOUR_PHASE, driverModel, vehicle, -1, {})
            cars[#cars + 1] = { vehicle = vehicle, driver = driver, lane = lane, ground = slot.ground }
            names[#names + 1] = model
        end
    end
    releaseConvoyModels(shot)
    if #cars == 0 then return nil end

    -- Kollision rund um die Autos abwarten, dann sauber auf die Straße stellen (sonst fallen sie durch die Map)
    deadline = GetGameTimer() + 3000
    for _, car in ipairs(cars) do
        Utils.PlaceOnGround(car.vehicle, math.max(0, deadline - GetGameTimer()))
    end
    Utils.Debug(('Tuning-Konvoi: %d Fahrzeuge (%s)'):format(#cars, table.concat(names, ', ')))

    -- Fahrlinie halten: Tempo jeden Frame setzen, seitliche Abweichung sanft über die Fahrtrichtung korrigieren
    local right = Utils.Offset(vector3(0.0, 0.0, 0.0), travelHeading, vector3(1.0, 0.0, 0.0))
    local forward = Utils.Offset(vector3(0.0, 0.0, 0.0), travelHeading, vector3(0.0, 1.0, 0.0))
    local released = false
    return function()
        SetVehicleDensityMultiplierThisFrame(0.0)
        SetRandomVehicleDensityMultiplierThisFrame(0.0)
        for _, car in ipairs(cars) do
            local vehicle = car.vehicle
            if DoesEntityExist(vehicle) then
                if not released then
                    FreezeEntityPosition(vehicle, false)
                    -- Fahrer gibt Gas (ein Fahrer ohne Aufgabe hält sonst die Bremse, die Reifen würden quietschen)
                    if car.driver and DoesEntityExist(car.driver) then TaskVehicleTempAction(car.driver, vehicle, 9, 60000) end
                end
                local pos = GetEntityCoords(vehicle)
                local fall = GetEntityVelocity(vehicle).z -- vor dem Lenken lesen
                local offset = (pos.x - base.x) * right.x + (pos.y - base.y) * right.y
                local err = offset - car.lane
                if oncoming then err = -err end
                -- durch die Map gefallen? → zurück auf die Fahrspur
                local along = (pos.x - base.x) * forward.x + (pos.y - base.y) * forward.y
                local expected = car.ground + (to.z - from.z) * math.max(0.0, math.min(1.0, along / length))
                if pos.z < expected - 4.0 then
                    local fix = Utils.Offset(base, travelHeading, vector3(car.lane, along, 0.0))
                    SetEntityCoordsNoOffset(vehicle, fix.x, fix.y, expected + 0.6, false, false, false)
                    SetEntityHeading(vehicle, carHeading)
                    fall = 0.0 -- nicht mit der alten Fallgeschwindigkeit gleich wieder durchrauschen
                elseif math.abs(err) > 0.15 then
                    local rot = GetEntityRotation(vehicle, 2)
                    SetEntityRotation(vehicle, rot.x, rot.y, carHeading + math.max(-4.0, math.min(4.0, err * 2.0)), 2, true)
                end
                Utils.DriveForward(vehicle, speed, fall) -- fährt auf der Straße, schwebt nicht
            end
        end
        released = true
    end
end

local TourShots = {}

-- Kameraflug von from nach to, Blick auf lookAt
function TourShots.flight(shot, token)
    preloadAt(shot.from, token)
    local camA = Utils.CreateCam(TOUR_PHASE, shot.from, shot.fov or 50.0)
    local camB = Utils.CreateCam(TOUR_PHASE, shot.to, shot.fov or 50.0)
    PointCamAtCoord(camA, shot.lookAt.x, shot.lookAt.y, shot.lookAt.z)
    PointCamAtCoord(camB, shot.lookAt.x, shot.lookAt.y, shot.lookAt.z)
    SetCamActive(camA, true)
    RenderScriptCams(true, false, 0, true, true)
    SetCamActiveWithInterp(camB, camA, shot.duration or 7000, 1, 1)
    return runShot(shot, token, function(t)
        local x = shot.from.x + (shot.to.x - shot.from.x) * t
        local y = shot.from.y + (shot.to.y - shot.from.y) * t
        local z = shot.from.z + (shot.to.z - shot.from.z) * t
        SetFocusPosAndVel(x, y, z, 0.0, 0.0, 0.0)
    end)
end

-- Vorbeifahrt: gleichmäßige Fahrt mit leichtem Straßenwackeln, Blickrichtung dreht mit
function TourShots.drive(shot, token)
    local from, to = shot.from, shot.to
    local height = shot.height or 0.5
    local pitch = (shot.pitch or 0.0) + 0.0
    local startPos = vector3(from.x, from.y, from.z + height)
    preloadAt(startPos, token)
    local convoy = shot.convoy and spawnConvoy(shot, token)
    if shot.convoy and not convoy then Utils.Warn('Tuning-Konvoi konnte nicht erzeugt werden (keine Fahrzeuge verfügbar)') end
    local cam = Utils.CreateCam(TOUR_PHASE, startPos, shot.fov or 55.0)
    SetCamRot(cam, pitch, 0.0, from.w + 0.0, 2)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    if shot.shake and shot.shake > 0 then ShakeCam(cam, 'ROAD_VIBRATION_SHAKE', shot.shake + 0.0) end
    local duration = (shot.duration or 8000) / 1000.0
    local vx, vy, vz = (to.x - from.x) / duration, (to.y - from.y) / duration, (to.z - from.z) / duration
    return runShot(shot, token, function(t)
        local x = from.x + (to.x - from.x) * t
        local y = from.y + (to.y - from.y) * t
        local z = from.z + (to.z - from.z) * t + height
        SetCamCoord(cam, x, y, z)
        SetCamRot(cam, pitch, 0.0, lerpHeading(from.w, to.w, t), 2)
        SetFocusPosAndVel(x, y, z, vx, vy, vz)
        if convoy then convoy() end
    end)
end

-- Feste Kamera (Position + Blickrichtung) mit leichtem Schwenk und langsamer Zufahrt
function TourShots.static(shot, token)
    local c = shot.coords
    local pitch = (shot.pitch or -12.0) + 0.0
    local pan, push = shot.pan or 0.0, shot.push or 0.0
    preloadAt(c, token)
    local cam = Utils.CreateCam(TOUR_PHASE, vector3(c.x, c.y, c.z), shot.fov or 50.0)
    SetCamRot(cam, pitch, 0.0, c.w - pan / 2.0, 2)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    return runShot(shot, token, function(t)
        local e = smooth(t)
        local pos = Utils.Offset(c, c.w, vector3(0.0, push * e, 0.0))
        SetCamCoord(cam, pos.x, pos.y, pos.z)
        SetCamRot(cam, pitch, 0.0, c.w - pan / 2.0 + pan * e, 2)
        SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)
    end)
end

-- Kamera auf eine Person (Schlüsseldienst): NPC wird nur für die Aufnahme erzeugt
function TourShots.ped(shot, token)
    local c = shot.coords
    local distance, side, height = shot.distance or 4.5, shot.side or 1.2, shot.height or 0.5
    local camStart = Utils.Offset(c, c.w, vector3(side, distance, height))
    local camEnd = Utils.Offset(c, c.w, vector3(side * 0.7, math.max(1.8, distance - 1.4), height - 0.1))
    preloadAt(camStart, token)
    if shot.model then
        RequestCollisionAtCoord(c.x, c.y, c.z)
        Utils.SpawnPed(TOUR_PHASE, shot.model, c, { frozen = true, scenario = shot.scenario })
    end
    local target = vector3(c.x, c.y, c.z + 0.3)
    local cam = Utils.CreateCam(TOUR_PHASE, camStart, shot.fov or 45.0)
    PointCamAtCoord(cam, target.x, target.y, target.z)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    return runShot(shot, token, function(t)
        local e = smooth(t)
        SetCamCoord(cam, camStart.x + (camEnd.x - camStart.x) * e, camStart.y + (camEnd.y - camStart.y) * e,
            camStart.z + (camEnd.z - camStart.z) * e)
        PointCamAtCoord(cam, target.x, target.y, target.z)
    end)
end

-- Bezugspunkt einer Einstellung am Boden (Mitte der Fahrt, Blickziel bzw. Kameraposition)
local function shotAnchor(shot)
    if shot.type == 'drive' and shot.from and shot.to then
        return vector3((shot.from.x + shot.to.x) / 2.0, (shot.from.y + shot.to.y) / 2.0, (shot.from.z + shot.to.z) / 2.0)
    end
    if shot.lookAt then return Utils.ToVec3(shot.lookAt) end
    if shot.coords then return Utils.ToVec3(shot.coords) end
    if shot.from then return Utils.ToVec3(shot.from) end
    return nil
end

-- Den unsichtbaren Ped (ohne Kollision, eingefroren) unter die Kamera stellen. GTA lädt Kollision und Fahrzeug-
-- Physik – und in Dimension 0 die echten Spieler – rund um den Spieler-Ped, nicht rund um die Kamera.
-- Unter dem Boden kann ihn niemand sehen, anfahren oder hören.
local function hidePlayerUnder(pos, token)
    local ped = PlayerPedId()
    SetEntityVisible(ped, false, false)
    SetEntityCollision(ped, false, false)
    FreezeEntityPosition(ped, true)
    if not pos then return end
    local depth = Config.Legal.Arrival.HiddenDepth or 15.0
    SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z - depth, false, false, false)
    local deadline = GetGameTimer() + 2500
    local ground
    repeat
        RequestCollisionAtCoord(pos.x, pos.y, pos.z)
        local found, z = GetGroundZFor_3dCoord(pos.x + 0.0, pos.y + 0.0, pos.z + 50.0, false)
        if found then ground = z else Wait(50) end
    until ground or GetGameTimer() > deadline or not Einreise.IsValid(token)
    if ground then SetEntityCoordsNoOffset(ped, pos.x, pos.y, ground - depth, false, false, false) end
end

-- true = für diese Einstellung in Dimension 0 (echte Welt, andere Spieler sichtbar), false = zurück
local function setPublicDimension(enable)
    local ok, result = pcall(lib.callback.await, 'custom_einreise:server:publicDimension', false, enable)
    if ok and result then return true end
    if enable then
        Utils.Warn('Rundtour: Dimension 0 wurde nicht freigegeben – die Einstellung läuft in der eigenen Dimension')
    end
    return false
end

local function playTour(token)
    local cfg = Config.Legal.Arrival
    local shots = cfg.Tour
    if type(shots) ~= 'table' or #shots == 0 then return true end
    Einreise.SetHud(false)
    local ped = PlayerPedId()
    SetEntityVisible(ped, false, false)
    FreezeEntityPosition(ped, true)
    Utils.FadeOut(500)
    local home = GetEntityCoords(ped)

    -- Musik während der Rundtour (Config.Legal.Arrival.Music)
    local music = cfg.Music
    local musicOn = type(music) == 'table' and music.Enabled ~= false and type(music.File) == 'string' and music.File ~= ''
    if musicOn then Utils.Audio.Play(music) end

    for i, shot in ipairs(shots) do
        if not Einreise.IsValid(token) then break end
        -- Konvoi- und Dimension-0-Einstellungen: Ped unter die Kamera (Physik, Kollision, echte Spieler laden)
        local anchored = shot.convoy ~= nil or shot.publicDimension == true or shot.anchorPlayer == true
        if anchored then hidePlayerUnder(shotAnchor(shot), token) end
        local public = shot.publicDimension == true and setPublicDimension(true)
        if public then Einreise.Wait(cfg.PublicDimensionDelay or 1500, token) end -- Spieler/Fahrzeuge streamen

        local runner = TourShots[shot.type or 'flight'] or TourShots.flight
        local ok, err = pcall(runner, shot, token)
        if not ok then Utils.Warn(('Rundtour-Einstellung %d (%s): %s'):format(i, tostring(shot.text), tostring(err))) end
        Utils.FadeOut(300)
        Utils.CleanupPhase(TOUR_PHASE)

        if public then setPublicDimension(false) end
        if anchored then
            SetEntityCoordsNoOffset(PlayerPedId(), home.x, home.y, home.z, false, false, false)
        end
    end

    if musicOn then Utils.Audio.FadeOut(music.FadeOut or 3000) end
    RenderScriptCams(false, false, 0, true, false)
    Utils.CleanupPhase(TOUR_PHASE)
    ClearFocus()
    ped = PlayerPedId()
    SetEntityCollision(ped, true, true)
    SetEntityVisible(ped, true, false)
    return true
end

-- Uhrzeit/Wetter der Ankunft (nur für diesen Spieler), danach wieder die echte Zeit
local function arrivalEnvironment(cfg)
    local env = cfg.Environment
    if type(env) ~= 'table' or env.Enabled == false then return false end
    Utils.Clock.Override(env.Hour or 20, env.Minute or 0, env.Weather or 'EXTRASUNNY')
    return true
end

local function playArrival(token)
    local cfg = Config.Legal.Arrival
    Utils.SetCayoLoaded(false)
    prefetchConvoyModels()
    local useCutscene = cfg.Mode == 'cutscene' or cfg.Mode == 'both'
    local env = cfg.Environment
    if not useCutscene or (type(env) == 'table' and env.DuringCutscene ~= false) then arrivalEnvironment(cfg) end

    -- Wie im Original-Script (fm_intro) steht der Spieler während der Cutscene am Vespucci Beach bei den
    -- Tennisplätzen. Nur dann lädt GTA die Umgebung dort – sonst fehlt der Tennis-Abschnitt am Anfang.
    if useCutscene and cfg.CutsceneStartCoords then
        Utils.Teleport(cfg.CutsceneStartCoords, { keepFrozen = true, loadRadius = cfg.CutsceneLoadRadius or 150.0, timeout = 10000 })
    else
        Utils.Teleport(cfg.SpawnCoords, { keepFrozen = true })
    end

    local played = false
    if useCutscene then
        local ok, result = pcall(playIntroCutscene, token)
        played = ok and result
        if not ok then
            Utils.Warn(('Cutscene-Fehler: %s'):format(tostring(result)))
            Einreise.cutscenePlaying = false
            if IsCutsceneActive() then StopCutsceneImmediately() end
            RemoveCutscene()
        end
    end
    if Einreise.IsValid(token) and (cfg.Mode == 'both' or cfg.Mode == 'tour' or not played) then
        arrivalEnvironment(cfg)
        playTour(token)
    end
    if not Einreise.IsValid(token) then
        Utils.Clock.Restore()
        return false
    end

    Utils.FadeOut(500)
    -- Noch im Schwarzbild: zurück zur echten, für alle Spieler gleichen Uhrzeit (cd_easytime …) und zum echten Wetter.
    -- Das Zeit-Script braucht einen Moment (Server-Antwort), deshalb vor dem Teleport und danach kurz warten.
    local restoredAt = GetGameTimer()
    local synced = Utils.Clock.Restore()
    -- letzter Spawnpunkt (im Flugzeug am Flughafen): erst wenn Map und Interior geladen sind, mit Durchfallschutz
    Utils.Teleport(cfg.SpawnCoords, { guardFall = true })
    if synced then
        local env = type(cfg.Environment) == 'table' and cfg.Environment or {}
        local left = (env.SyncDelay or 1500) - (GetGameTimer() - restoredAt)
        if left > 0 and not Einreise.Wait(left, token) then return false end
    end
    Einreise.SetHud(true)
    return true
end

-- Nach der Ankunft: GPS-Wegpunkt zum Ziel der Tour mit waypoint = true (Schlüsseldienst)
local function setArrivalWaypoint()
    local cfg = Config.Legal.Arrival
    for _, shot in ipairs(cfg.Tour or {}) do
        if shot.waypoint and shot.coords then
            SetNewWaypoint(shot.coords.x, shot.coords.y)
            if shot.help and (cfg.HelpAfterSpawn or 0) > 0 then Utils.Help(shot.help, cfg.HelpAfterSpawn) end
            Utils.Notify(('Wegpunkt gesetzt: %s'):format(shot.text or 'Ziel'), 'inform', 8000)
            return
        end
    end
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
        setArrivalWaypoint()
    end
end
