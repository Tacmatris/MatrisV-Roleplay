--[[
    custom_einreise – Pfad 2: Illegale Einreise
    Entführung → Stuhl-Szene mit Trevor → Tug & Sturm → Strand (Drunk/Puke)
    → an den Wachen vorbeischleichen → José & Velum → Flug zum Absprungpunkt → Fallschirmsprung
]]

local PARACHUTE = `GADGET_PARACHUTE`

---------------------------------------------------------------------------
-- TextUI-Verwaltung (Eingabe-Hinweis hat Vorrang vor der Verdachtsanzeige)
---------------------------------------------------------------------------

local UI = { prompt = nil, meter = nil, shown = nil }

local function refreshUI()
    local entry = UI.prompt or UI.meter
    local text = entry and entry.text
    if text == UI.shown then return end
    UI.shown = text
    if entry then lib.showTextUI(entry.text, entry.options) else lib.hideTextUI() end
end

local function setPrompt(text, icon)
    UI.prompt = text and { text = text, options = { icon = icon or 'hand' } } or nil
    refreshUI()
end

local function setMeter(text, color)
    UI.meter = text and { text = text, options = { icon = 'eye', iconColor = color } } or nil
    refreshUI()
end

local function resetUI()
    UI.prompt, UI.meter, UI.shown = nil, nil, nil
    lib.hideTextUI()
end

---------------------------------------------------------------------------
-- Helfer
---------------------------------------------------------------------------

-- Ped-Koordinaten (Bodenhöhe + 1 m) für eine Position, deren Kollision evtl. noch nicht geladen ist
local function pedCoordsOnGround(pos, heading, fallbackZ)
    RequestCollisionAtCoord(pos.x, pos.y, fallbackZ)
    local z
    Utils.WaitFor(function()
        RequestCollisionAtCoord(pos.x, pos.y, fallbackZ)
        local found, groundZ = GetGroundZFor_3dCoord(pos.x, pos.y, fallbackZ + 5.0, false)
        if found then z = groundZ + 1.0 end
        return found
    end, 1500, 50)
    return vector4(pos.x, pos.y, z or (fallbackZ + 0.5), heading or 0.0)
end

local function giveParachute(ped)
    local cfg = Config.Illegal.Parachute
    if cfg.GiveGadget then
        GiveWeaponToPed(ped, PARACHUTE, 1, false, false)
        SetPedGadget(ped, PARACHUTE, true)
    end
    local playerId = PlayerId()
    SetPlayerParachuteTintIndex(playerId, cfg.Tint)
    SetPlayerReserveParachuteTintIndex(playerId, cfg.Tint)
    SetPlayerParachutePackTintIndex(playerId, cfg.PackTint)
end

---------------------------------------------------------------------------
-- Entführung (nach "Illegale Einreise" bei Angel)
---------------------------------------------------------------------------

local function playKidnap(token)
    local cfg = Config.Illegal.Kidnap
    local phase = 'illegal_kidnap'
    local ped = PlayerPedId()

    local function finish()
        Utils.FadeOut(1200)
        DetachEntity(ped, true, false)
        ClearPedTasksImmediately(ped)
        RenderScriptCams(false, false, 0, true, false)
        Utils.UnblockControls('kidnap')
        Utils.CleanupPhase(phase)
        Utils.CleanupPhase('angel')
        Einreise.angel = nil
        return Einreise.Wait(cfg.BlackscreenTime, token)
    end

    if not cfg.Enabled then return finish() end

    local van = Utils.SpawnVehicle(phase, cfg.VanModel, cfg.VanCoords, { onGround = true, invincible = true, locked = 2 })
    if not van then return finish() end
    SetVehicleDoorOpen(van, 2, false, false)
    SetVehicleDoorOpen(van, 3, false, false)

    local min = GetModelDimensions(GetEntityModel(van))
    local vanRear = GetOffsetFromEntityInWorldCoords(van, 0.0, min.y - 1.2, 0.0)
    local playerPos = GetEntityCoords(ped)
    local heading = Utils.HeadingTo(playerPos, vanRear)

    local spawnA = GetOffsetFromEntityInWorldCoords(van, -0.9, min.y - 0.6, 0.0)
    local spawnB = GetOffsetFromEntityInWorldCoords(van, 0.9, min.y - 0.6, 0.0)
    local models = cfg.KidnapperModels
    local opts = { weapon = cfg.Weapon, weaponInHand = true }
    local aimer = Utils.SpawnPed(phase, Utils.ResolveModel(models[1], models), vector4(spawnA.x, spawnA.y, playerPos.z, heading), opts)
    local grabber = Utils.SpawnPed(phase, Utils.ResolveModel(models[2] or models[1], models), vector4(spawnB.x, spawnB.y, playerPos.z, heading), opts)
    if not aimer or not grabber then return finish() end

    -- Kamera seitlich auf den Spieler
    pcall(Config.SetHudVisible, false)
    Utils.BlockControls('kidnap', Utils.ControlSets.movement)
    ClearPedTasks(ped)
    SetEntityHeading(ped, heading)
    local cam = Utils.CreateCam(phase, Utils.Offset(playerPos, heading, vector3(2.7, 2.6, 0.55)), 45.0)
    PointCamAtEntity(cam, ped, 0.0, 0.0, 0.15, true)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 800, true, true)

    -- Entführer rennen heran
    local aimPos = Utils.Offset(playerPos, heading, vector3(0.4, 2.3, 0.0))
    local grabPos = Utils.Offset(playerPos, heading, vector3(0.0, -1.0, 0.0))
    TaskGoStraightToCoord(aimer, aimPos.x, aimPos.y, aimPos.z, 2.0, 7000, Utils.HeadingTo(aimPos, playerPos), 0.3)
    TaskGoStraightToCoord(grabber, grabPos.x, grabPos.y, grabPos.z, 2.0, 7000, heading, 0.3)
    Utils.Subtitle(cfg.Lines[1], 4000)
    PlayPedAmbientSpeechNative(aimer, 'GENERIC_INSULT_HIGH', 'SPEECH_PARAMS_FORCE_SHOUTED')
    Utils.PlayAnim(ped, cfg.HandsUpAnim, 49, -1)

    Utils.WaitFor(function()
        return not Einreise.IsValid(token)
            or (Utils.Dist2D(GetEntityCoords(aimer), aimPos) < 1.2 and Utils.Dist2D(GetEntityCoords(grabber), grabPos) < 1.2)
    end, 7000, 100)
    if not Einreise.IsValid(token) then return false end

    -- Sicherheitsnetz, falls ein Entführer hängen bleibt
    if Utils.Dist2D(GetEntityCoords(grabber), grabPos) > 2.5 then
        SetEntityCoordsNoOffset(grabber, grabPos.x, grabPos.y, playerPos.z, false, false, false)
    end
    SetEntityHeading(grabber, heading)
    TaskAimGunAtEntity(aimer, ped, -1, false)
    if not Einreise.Wait(1500, token) then return false end

    -- Packen und zum Van zerren
    ClearPedTasks(ped)
    Utils.PlayAnim(grabber, cfg.GrabAnimAggressor, 49, -1)
    Utils.PlayAnim(ped, cfg.GrabAnimVictim, 49, -1)
    AttachEntityToEntity(ped, grabber, 0, -0.24, 0.11, 0.0, 0.5, -0.5, 0.0, false, false, false, false, 2, false)
    Utils.Subtitle(cfg.Lines[2], 4000)
    if not Einreise.Wait(1200, token) then return false end

    TaskGoStraightToCoord(grabber, vanRear.x, vanRear.y, vanRear.z, 1.0, 9000, Utils.HeadingTo(GetEntityCoords(grabber), vanRear), 0.5)
    TaskGoToEntity(aimer, grabber, -1, 2.5, 1.0, 1073741824, 0)
    local deadline = GetGameTimer() + math.max(4000, cfg.MaxDuration - 6000)
    Utils.WaitFor(function()
        return not Einreise.IsValid(token) or GetGameTimer() > deadline
            or Utils.Dist2D(GetEntityCoords(grabber), vanRear) < 1.5
    end, cfg.MaxDuration, 100)
    if not Einreise.IsValid(token) then return false end

    pcall(Config.SetHudVisible, true)
    return finish()
end

---------------------------------------------------------------------------
-- Stuhl-Szene mit Trevor
---------------------------------------------------------------------------

-- Spieler gefesselt auf den Folterstuhl setzen. Wie in der Folter-Mission von GTA V läuft das als synchronisierte
-- Szene: Stuhl-Prop und Opfer-Animation gehören zusammen, dadurch sitzt der Charakter exakt auf dem Stuhl.
local function sitOnChair(ped, coords, cfg, phase)
    local tied = cfg.TiedScene
    local groundZ = Utils.GetGroundZ(coords.x, coords.y, coords.z)
    local seat = { ped = ped }

    if tied and Utils.LoadAnimDict(tied.dict) then
        -- Szene so drehen, dass der Spieler in Blickrichtung coords.w sitzt
        local rel = GetAnimInitialOffsetRotation(tied.dict, tied.victim, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2)
        local heading = (coords.w - rel.z) % 360.0
        if cfg.SpawnChairProp then
            seat.chair = Utils.SpawnObject(phase, cfg.ChairProp, vector3(coords.x, coords.y, groundZ), heading, { frozen = false })
        end
        FreezeEntityPosition(ped, false)
        SetPedCanRagdoll(ped, false)
        local scene = CreateSynchronizedScene(coords.x, coords.y, groundZ, 0.0, 0.0, heading, 2)
        SetSynchronizedSceneLooped(scene, true)
        TaskSynchronizedScene(ped, scene, tied.dict, tied.victim, 1000.0, -1000.0, 4 | 1024, 0, 1000.0, 0)
        if seat.chair then
            SetEntityNoCollisionEntity(ped, seat.chair, false)
            PlaySynchronizedEntityAnim(seat.chair, scene, tied.chair, tied.dict, 1000.0, -1000.0, 0, 1000.0)
        end
        if Utils.WaitFor(function() return IsEntityPlayingAnim(ped, tied.dict, tied.victim, 3) end, 2500, 50) then
            seat.scene = scene
            return seat
        end
        Utils.Warn(('Folterstuhl-Szene (%s/%s) startet nicht – nutze einfache Sitz-Animation'):format(tied.dict, tied.victim))
        ClearPedTasksImmediately(ped)
        if seat.chair then
            Utils.Release(phase, seat.chair)
            seat.chair = nil
        end
    end

    -- Fallback: Stuhl-Prop + Sitz-Animation
    if cfg.SpawnChairProp then
        local pos = Utils.Offset(coords, coords.w, cfg.ChairOffset)
        seat.chair = Utils.SpawnObject(phase, cfg.ChairProp, vector3(pos.x, pos.y, groundZ), coords.w + cfg.ChairHeadingOffset)
        if seat.chair then SetEntityNoCollisionEntity(ped, seat.chair, false) end
    end
    SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, false)
    SetEntityHeading(ped, coords.w)
    FreezeEntityPosition(ped, true)
    Utils.PlayAnim(ped, cfg.SitAnim, 1, -1, 1000.0, -8.0)
    return seat
end

-- Vom Stuhl aufstehen (kurz abgeblendet, damit es keinen sichtbaren Ruck gibt)
local function standUpFromChair(seat, coords, token)
    local ped = seat.ped
    Utils.FadeOut(350)
    local chair = seat.chair
    if seat.scene and chair and DoesEntityExist(chair) then
        local pos, rot = GetEntityCoords(chair), GetEntityRotation(chair, 2)
        StopSynchronizedEntityAnim(chair, -1000.0, false)
        SetEntityCoordsNoOffset(chair, pos.x, pos.y, pos.z, false, false, false)
        SetEntityRotation(chair, rot.x, rot.y, rot.z, 2, true)
        FreezeEntityPosition(chair, true)
    end
    ClearPedTasksImmediately(ped)
    SetPedCanRagdoll(ped, true)
    FreezeEntityPosition(ped, false)
    local stand = Utils.Offset(coords, coords.w, vector3(0.0, 0.9, 0.0))
    SetEntityCoords(ped, stand.x, stand.y, coords.z, false, false, false, false)
    SetEntityHeading(ped, coords.w)
    Einreise.Wait(150, token)
    DoScreenFadeIn(600)
end

local function playChairScene(token)
    local cfg = Config.Illegal.Chair
    local coords = cfg.Coords
    local phase = 'illegal_chair'
    local camPhase = 'illegal_chair_cam'
    local ped = PlayerPedId()

    Utils.FadeOut()
    Utils.Teleport(coords, { keepFrozen = true, loadRadius = 50.0 })
    ClearPedTasksImmediately(ped)
    SetEntityHeading(ped, coords.w)
    local seat = sitOnChair(ped, coords, cfg, phase)

    -- Kartell
    local cartel = {}
    for i, entry in ipairs(cfg.Cartel) do
        local model = Utils.ResolveModel(cfg.CartelModels[((i - 1) % #cfg.CartelModels) + 1], cfg.CartelModels)
        local pos = Utils.Offset(coords, coords.w, entry.offset)
        local guard = Utils.SpawnPed(phase, model, vector4(pos.x, pos.y, coords.z, Utils.HeadingTo(pos, coords)), {
            weapon = cfg.CartelWeapon, weaponInHand = entry.aim == true, scenario = entry.scenario,
        })
        if guard then
            if entry.aim then TaskAimGunAtEntity(guard, ped, -1, false) end
            cartel[#cartel + 1] = guard
        end
    end

    -- Trevor
    local trevorPos = Utils.Offset(coords, coords.w, cfg.TrevorStartOffset)
    local trevor = Utils.SpawnPed(phase, cfg.TrevorModel, vector4(trevorPos.x, trevorPos.y, coords.z, Utils.HeadingTo(trevorPos, coords)), {
        defaultComponents = true,
    })

    -- Aufwachen: verschwommen, langsames Einblenden
    pcall(Config.SetHudVisible, false)
    Utils.BlockControls('chair', Utils.ControlSets.movement)
    local camFace = Utils.CreateCam(camPhase, Utils.Offset(coords, coords.w, vector3(0.45, 1.3, 0.55)), 45.0)
    PointCamAtPedBone(camFace, ped, 31086, 0.0, 0.0, 0.0, true)
    ShakeCam(camFace, 'HAND_SHAKE', 0.6)
    SetCamActive(camFace, true)
    RenderScriptCams(true, false, 0, true, true)
    SetTimecycleModifier(cfg.WakeUpBlur)
    SetTimecycleModifierStrength(1.0)
    DoScreenFadeIn(cfg.WakeUpFadeTime)
    if not Einreise.Wait(cfg.WakeUpFadeTime, token) then return false end
    for i = 10, 0, -1 do
        SetTimecycleModifierStrength(i / 10)
        if not Einreise.Wait(120, token) then return false end
    end
    ClearTimecycleModifier()

    -- Trevor kommt näher, Dialog
    local camWide = Utils.CreateCam(camPhase, Utils.Offset(coords, coords.w, vector3(2.8, 3.2, 1.1)), 50.0)
    local mid = Utils.Offset(coords, coords.w, vector3(0.0, 1.4, 0.2))
    PointCamAtCoord(camWide, mid.x, mid.y, mid.z)
    SetCamActiveWithInterp(camWide, camFace, 1500, 1, 1)
    if trevor then
        local talkPos = Utils.Offset(coords, coords.w, vector3(0.0, 1.5, 0.0))
        TaskGoStraightToCoord(trevor, talkPos.x, talkPos.y, talkPos.z, 1.0, 6000, Utils.HeadingTo(talkPos, coords), 0.2)
    end
    for _, line in ipairs(cfg.Dialog) do
        Utils.Subtitle(line.text, line.duration)
        if not Einreise.Wait(line.duration, token) then return false end
    end

    -- Trevor geht hinter den Stuhl und bindet den Spieler los
    if trevor then
        local behind = Utils.Offset(coords, coords.w, vector3(0.0, -0.85, 0.0))
        TaskGoStraightToCoord(trevor, behind.x, behind.y, behind.z, 1.0, 5000, coords.w, 0.1)
        local camUntie = Utils.CreateCam(camPhase, Utils.Offset(coords, coords.w, vector3(-1.9, 1.6, 0.8)), 48.0)
        local focus = Utils.Offset(coords, coords.w, vector3(0.0, -0.4, 0.15))
        PointCamAtCoord(camUntie, focus.x, focus.y, focus.z)
        SetCamActiveWithInterp(camUntie, camWide, 2000, 1, 1)
        Utils.WaitFor(function()
            return not Einreise.IsValid(token) or Utils.Dist2D(GetEntityCoords(trevor), behind) < 0.6
        end, 5000, 100)
        if not Einreise.IsValid(token) then return false end
        SetEntityHeading(trevor, coords.w)
        local played, length = Utils.PlayAnim(trevor, cfg.UntieAnim, 0, -1)
        if not Einreise.Wait(played and math.min(length, 6000) or 3000, token) then return false end
    end

    -- Aufstehen, Kartell senkt die Waffen
    standUpFromChair(seat, coords, token)
    if not Einreise.IsValid(token) then return false end
    for _, guard in ipairs(cartel) do
        if DoesEntityExist(guard) then
            ClearPedTasks(guard)
            TaskStartScenarioInPlace(guard, 'WORLD_HUMAN_GUARD_STAND', 0, true)
        end
    end
    if trevor then TaskTurnPedToFaceEntity(trevor, ped, 2000) end

    RenderScriptCams(false, true, 1200, true, false)
    Einreise.Wait(1200)
    Utils.CleanupPhase(camPhase)
    Utils.UnblockControls('chair')
    pcall(Config.SetHudVisible, true)
    Utils.Subtitle(cfg.AfterUntie.text, cfg.AfterUntie.duration)
    return Einreise.IsValid(token), trevor
end

Einreise.Handlers.illegal_chair = function(token, _, resumed)
    if resumed then
        Utils.FadeOut()
    elseif not playKidnap(token) then
        return
    end

    local ok, trevor = playChairScene(token)
    if not ok then return end

    local advanced, response = Einreise.Advance('illegal_boat')
    if not advanced then return end

    if trevor and DoesEntityExist(trevor) then
        Einreise.trevor = Utils.Transfer('illegal_chair', 'illegal_boat', trevor)
    end

    if Config.Illegal.Chair.TeleportToDock then
        local dock = Config.Illegal.Dock.TrevorCoords
        local chair = Config.Illegal.Chair.Coords
        local stand = Utils.ToVec3(dock) + (Utils.ToVec3(chair) - Utils.ToVec3(dock)) / #(Utils.ToVec3(chair) - Utils.ToVec3(dock)) * 3.0
        Utils.Teleport(vector4(stand.x, stand.y, dock.z, Utils.HeadingTo(stand, dock)), { fade = true })
        if Einreise.trevor then
            SetEntityCoords(Einreise.trevor, dock.x, dock.y, dock.z, false, false, false, false)
            SetEntityHeading(Einreise.trevor, dock.w)
        end
    end

    Einreise.RunCheckpoint('illegal_boat', response, false)
end

---------------------------------------------------------------------------
-- Bootssteg, Schlüsselübergabe, Tug & Sturm
---------------------------------------------------------------------------

local function walkTrevorToDock(token, trevor, state)
    local dock = Config.Illegal.Dock.TrevorCoords
    CreateThread(function()
        ClearPedTasks(trevor)
        TaskFollowNavMeshToCoord(trevor, dock.x, dock.y, dock.z, 1.4, -1, 0.5, false, dock.w)
        local lastPos, lastMove, issued = GetEntityCoords(trevor), GetGameTimer(), GetGameTimer()
        while Einreise.IsValid(token) and DoesEntityExist(trevor) do
            local pos = GetEntityCoords(trevor)
            if Utils.Dist2D(pos, dock) < 1.5 then break end
            local now = GetGameTimer()
            if #(pos - lastPos) > 0.5 then lastPos, lastMove = pos, now end
            local stuckFor = now - lastMove
            if stuckFor > 8000 and (not IsEntityOnScreen(trevor) or stuckFor > 25000) then
                SetEntityCoords(trevor, dock.x, dock.y, dock.z, false, false, false, false)
                break
            elseif stuckFor > 8000 and now - issued > 8000 then
                issued = now
                TaskFollowNavMeshToCoord(trevor, dock.x, dock.y, dock.z, 1.4, -1, 0.5, false, dock.w)
            end
            Wait(500)
        end
        if not Einreise.IsValid(token) or not DoesEntityExist(trevor) then return end
        ClearPedTasks(trevor)
        SetEntityHeading(trevor, dock.w)
        TaskStartScenarioInPlace(trevor, Config.Illegal.Dock.TrevorScenario, 0, true)
        state.trevorAtDock = true
    end)
end

local function handoverKeys(token, trevor)
    local cfg = Config.Illegal.Dock
    local ped = PlayerPedId()
    Utils.BlockControls('handover', Utils.ControlSets.movement)
    ClearPedTasks(trevor)
    TaskTurnPedToFaceEntity(trevor, ped, 1500)
    TaskTurnPedToFaceEntity(ped, trevor, 1500)
    Einreise.Wait(1300, token)
    Utils.Subtitle(cfg.Subtitles.Handover, 6000)

    local key = Utils.SpawnObject('illegal_boat', cfg.KeyProp, GetEntityCoords(trevor), 0.0, { frozen = false, noCollision = true })
    local hand = 57005 -- SKEL_R_Hand
    if key then
        AttachEntityToEntity(key, trevor, GetPedBoneIndex(trevor, hand), 0.12, 0.03, -0.02, 90.0, 0.0, 0.0, true, true, false, true, 1, true)
    end
    Utils.PlayAnim(trevor, cfg.GiveAnimGiver, 0, -1)
    local played, length = Utils.PlayAnim(ped, cfg.GiveAnimReceiver, 0, -1)
    length = played and length or 2000
    Einreise.Wait(math.floor(length * 0.45), token)
    if key and DoesEntityExist(key) then
        DetachEntity(key, true, false)
        AttachEntityToEntity(key, ped, GetPedBoneIndex(ped, hand), 0.12, 0.03, -0.02, 90.0, 0.0, 0.0, true, true, false, true, 1, true)
    end
    Einreise.Wait(math.floor(length * 0.55), token)
    if key then Utils.Release('illegal_boat', key) end
    Utils.UnblockControls('handover')
    if DoesEntityExist(trevor) then TaskStartScenarioInPlace(trevor, cfg.TrevorScenario, 0, true) end
end

local function runStorm(token, boat)
    local cfg = Config.Illegal.Storm
    Utils.Weather.Set(cfg.Weather, cfg.Transition, { rain = cfg.RainLevel, windSpeed = cfg.WindSpeed, waves = cfg.WaveIntensity })
    Utils.Subtitle(cfg.Subtitle, 6000)
    Utils.BlockControls('boat_exit', Utils.ControlSets.exit)
    ShakeGameplayCam('ROAD_VIBRATION_SHAKE', 0.35)

    local stormEnd = GetGameTimer() + cfg.Duration
    local nextFlash = GetGameTimer() + 2500
    while Einreise.IsValid(token) and GetGameTimer() < stormEnd do
        local ped = PlayerPedId()
        if cfg.Lightning and GetGameTimer() >= nextFlash then
            ForceLightningFlash()
            nextFlash = GetGameTimer() + math.random(2000, 4500)
        end
        if not IsPedInVehicle(ped, boat, false) then TaskWarpPedIntoVehicle(ped, boat, -1) end
        Wait(100)
    end
    if not Einreise.IsValid(token) then return false end

    -- Explosion, Motor aus, Feuer
    local exp = cfg.Explosion
    local pos = GetOffsetFromEntityInWorldCoords(boat, exp.Offset.x, exp.Offset.y, exp.Offset.z)
    AddExplosion(pos.x, pos.y, pos.z, exp.Type, 0.0, true, false, 1.0)
    StopGameplayCamShaking(true)
    ShakeGameplayCam(exp.Shake, exp.ShakeAmplitude)
    if cfg.Lightning then ForceLightningFlash() end
    SetVehicleEngineOn(boat, false, true, true)
    SetVehicleUndriveable(boat, true)

    local fire = cfg.Fire
    if fire and Utils.LoadPtfx(fire.asset) then
        UseParticleFxAsset(fire.asset)
        local handle = StartParticleFxLoopedOnEntity(fire.name, boat, fire.offset.x, fire.offset.y, fire.offset.z, 0.0, 0.0, 0.0, fire.scale + 0.0, false, false, false)
        Utils.Track('illegal_boat', 'ptfx', handle)
    end
    Utils.Subtitle(cfg.SinkSubtitle, 5000)
    if not Einreise.Wait(900, token) then return false end

    -- Tug sinkt (animiert)
    local sink = cfg.Sink
    FreezeEntityPosition(boat, true)
    local startPos = GetEntityCoords(boat)
    local startRot = GetEntityRotation(boat, 2)
    local start = GetGameTimer()
    local faded = false
    while Einreise.IsValid(token) do
        local elapsed = GetGameTimer() - start
        local t = math.min(1.0, elapsed / sink.Duration)
        local ease = t * t * (3.0 - 2.0 * t)
        SetEntityCoordsNoOffset(boat, startPos.x, startPos.y, startPos.z - sink.Depth * ease, false, false, false)
        SetEntityRotation(boat, startRot.x + sink.Pitch * ease, startRot.y + sink.Roll * ease, startRot.z, 2, true)
        if not faded and elapsed >= sink.FadeOutAfter then
            faded = true
            DoScreenFadeOut(2000)
        end
        if t >= 1.0 then break end
        Wait(0)
    end
    Utils.WaitFor(IsScreenFadedOut, 3000)
    return Einreise.IsValid(token)
end

-- Tug am Steg erzeugen. networked = false nur als Notfall-Fallback (Anticheat/Lockdown löscht Netzwerk-Fahrzeuge).
local function spawnTug(cfg, networked)
    local c = cfg.Boat.Coords
    RequestCollisionAtCoord(c.x, c.y, c.z)
    local boat = Utils.SpawnVehicle('illegal_boat', cfg.Boat.Model, c, {
        networked = networked, plate = cfg.Boat.Plate, invincible = true, locked = 2, frozen = true,
    })
    if boat then SetEntityLoadCollisionFlag(boat, true, 1) end
    return boat
end

-- Hält den Tug am Leben: verschwindet er (von außen gelöscht), wird sofort ein neuer erzeugt
local function ensureTug(tug, cfg)
    if tug.vehicle and DoesEntityExist(tug.vehicle) then return tug.vehicle, false end
    if tug.vehicle then
        tug.vanished = tug.vanished + 1
        Utils.Warn(('Tug wurde von außen gelöscht (%dx). Ursache ist meist der Entity-Lockdown '
            .. '(Config.Buckets.LockdownMode muss \'inactive\' sein) oder ein Anticheat.'):format(tug.vanished))
        if tug.blip then Utils.Release('illegal_boat', tug.blip) tug.blip = nil end
        Utils.Release('illegal_boat', tug.vehicle)
        tug.vehicle = nil
        if tug.networked and tug.vanished >= 2 then
            tug.networked = false
            Utils.Warn('Tug wird ab jetzt nur lokal erstellt (Fallback), damit die Einreise weiterläuft.')
        end
    end
    for attempt = 1, 3 do
        tug.vehicle = spawnTug(cfg, tug.networked)
        if tug.vehicle and DoesEntityExist(tug.vehicle) then return tug.vehicle, true end
        Utils.Warn(('Tug (%s) konnte nicht erstellt werden (Versuch %d/3)'):format(cfg.Boat.Model, attempt))
        Wait(1000)
    end
    return nil, false
end

-- Tug für den Spieler freigeben: entsperren, Schlüssel, Blip
local function releaseTugToPlayer(tug, cfg)
    local boat = tug.vehicle
    SetVehicleDoorsLocked(boat, 1)
    FreezeEntityPosition(boat, false)
    SetVehicleEngineOn(boat, false, true, false)
    pcall(Config.GiveVehicleKeys, boat, cfg.Boat.Plate)
    if NetworkGetEntityIsNetworked(boat) then
        TriggerServerEvent('custom_einreise:server:vehicleKeys', NetworkGetNetworkIdFromEntity(boat))
    end
    if tug.blip then Utils.Release('illegal_boat', tug.blip) end
    tug.blip = Utils.AddBlip('illegal_boat', boat, cfg.BoatBlip)
end

Einreise.Handlers.illegal_boat = function(token, _, resumed)
    local cfg = Config.Illegal.Dock
    local dock = cfg.TrevorCoords
    local chairCoords = Utils.ToVec3(Config.Illegal.Chair.Coords)

    if resumed then
        Utils.Teleport(Config.Illegal.Chair.Coords)
        Utils.FadeIn(Config.Start.FadeTime)
    end

    -- Stuhl-Szene aufräumen, sobald der Spieler weg ist
    CreateThread(function()
        while Einreise.IsValid(token) and #(GetEntityCoords(PlayerPedId()) - chairCoords) < 45.0 do Wait(1000) end
        Utils.CleanupPhase('illegal_chair')
    end)

    local tug = { networked = true, vanished = 0 }
    if not ensureTug(tug, cfg) then error('Tug konnte nicht gespawnt werden') end

    local state = { trevorAtDock = true, handover = false }
    local trevor = Einreise.trevor
    if trevor and DoesEntityExist(trevor) and not resumed then
        state.trevorAtDock = false
        walkTrevorToDock(token, trevor, state)
    else
        trevor = Utils.SpawnPed('illegal_boat', Config.Illegal.Chair.TrevorModel, dock, { defaultComponents = true, scenario = cfg.TrevorScenario })
        if not trevor then error('Trevor konnte nicht gespawnt werden') end
        Einreise.trevor = trevor
    end

    local trevorBlip = Utils.AddBlip('illegal_boat', trevor, cfg.Blip)
    local dockBlip = Utils.AddBlip('illegal_boat', Utils.ToVec3(dock), cfg.DockBlip)
    Utils.AddTarget('illegal_boat', trevor, {
        {
            name = 'custom_einreise_keys',
            label = cfg.TargetLabel,
            icon = 'fa-solid fa-key',
            distance = 2.5,
            canInteract = function() return state.trevorAtDock and not state.handover end,
            onSelect = function() state.handover = true end,
        },
    })
    Utils.Subtitle(cfg.Subtitles.GoToDock, 7000)

    local nextCheck = 0
    while Einreise.IsValid(token) and not state.handover do
        if GetGameTimer() >= nextCheck then
            nextCheck = GetGameTimer() + 1000
            if not ensureTug(tug, cfg) then error('Tug konnte nicht gespawnt werden') end
        end
        Wait(200)
    end
    if not Einreise.IsValid(token) then return end

    if dockBlip then Utils.Release('illegal_boat', dockBlip) end
    handoverKeys(token, trevor)
    if not Einreise.IsValid(token) then return end

    -- Tug freigeben + Schlüssel (ms_carkeys & Co.)
    if not ensureTug(tug, cfg) then error('Tug konnte nicht gespawnt werden') end
    releaseTugToPlayer(tug, cfg)
    if trevorBlip then Utils.Release('illegal_boat', trevorBlip) end
    Utils.Subtitle(cfg.Subtitles.Drive, 7000)

    -- Sturm: nach Storm.TriggerAfter ms im Tug (Zeit wird nur gezählt, solange der Spieler im Tug sitzt)
    local stormCfg = Config.Illegal.Storm
    local start = Utils.ToVec3(cfg.Boat.Coords)
    local inBoat, last = 0, GetGameTimer()
    while Einreise.IsValid(token) do
        local now = GetGameTimer()
        local boat, respawned = ensureTug(tug, cfg)
        if not boat then error('Tug konnte nicht gespawnt werden') end
        if respawned then releaseTugToPlayer(tug, cfg) end
        if IsPedInVehicle(PlayerPedId(), boat, false) then
            inBoat = inBoat + (now - last)
            if inBoat >= (stormCfg.TriggerAfter or 120000) then break end
            local distance = stormCfg.TriggerDistance or 0.0
            if distance > 0.0 and Utils.Dist2D(GetEntityCoords(boat), start) >= distance then break end
        end
        last = now
        Wait(250)
    end
    if not Einreise.IsValid(token) then return end
    Utils.Debug(('Sturm startet nach %d s im Tug'):format(math.floor(inBoat / 1000)))

    if not runStorm(token, tug.vehicle) then return end

    local ok, response = Einreise.Advance('illegal_beach')
    if not ok then return end
    StopGameplayCamShaking(true)
    Utils.UnblockControls('boat_exit')
    Utils.CleanupPhase('illegal_boat')
    Utils.CleanupPhase('illegal_chair')
    Einreise.trevor = nil
    Einreise.RunCheckpoint('illegal_beach', response, false)
end

---------------------------------------------------------------------------
-- Strand: Aufwachen, Drunk-Effekt, Kotzen
---------------------------------------------------------------------------

local function spawnPukeFx(ped, fx)
    if not Utils.LoadPtfx(fx.asset) then return end
    local bone = GetPedBoneIndex(ped, fx.bone)
    UseParticleFxAsset(fx.asset)
    local handle = StartParticleFxLoopedOnPedBone(fx.name, ped, fx.offset.x, fx.offset.y, fx.offset.z, fx.rot.x, fx.rot.y, fx.rot.z, bone, fx.scale + 0.0, false, false, false)
    if handle and handle ~= 0 then
        Utils.Track('illegal_wake', 'ptfx', handle)
        SetTimeout(fx.duration, function() Utils.Release('illegal_wake', handle) end)
    else
        UseParticleFxAsset(fx.asset)
        StartParticleFxNonLoopedOnPedBone(fx.name, ped, fx.offset.x, fx.offset.y, fx.offset.z, fx.rot.x, fx.rot.y, fx.rot.z, bone, fx.scale + 0.0, false, false, false)
    end
end

local function puke(token, cfg)
    local ped = PlayerPedId()
    Utils.BlockControls('beach_puke', Utils.ControlSets.movement)
    local played, length = Utils.PlayAnim(ped, cfg.PukeAnim, 0, -1, 4.0, -4.0)
    if cfg.PukePtfx then
        SetTimeout(cfg.PukePtfx.delay, function()
            if Einreise.IsValid(token) then spawnPukeFx(PlayerPedId(), cfg.PukePtfx) end
        end)
    end
    Einreise.Wait(played and math.min(length, 7000) or 3500, token)
    Utils.UnblockControls('beach_puke')
end

local function runDrunk(token)
    local cfg = Config.Illegal.Beach.Drunk
    local ped = PlayerPedId()
    SetTimecycleModifier(cfg.Timecycle)
    SetTimecycleModifierStrength(cfg.TimecycleStrength)
    StopGameplayCamShaking(true)
    ShakeGameplayCam(cfg.Shake, cfg.ShakeAmplitude)
    if Utils.LoadAnimSet(cfg.Clipset) then SetPedMovementClipset(ped, cfg.Clipset, 1.0) end
    SetPedIsDrunk(ped, true)
    SetPedConfigFlag(ped, 100, true)
    Utils.BlockControls('beach_drunk', { 21, 22 }) -- kein Sprinten/Springen

    local pukes = {}
    for i, time in ipairs(cfg.PukeTimes) do pukes[i] = time end
    table.sort(pukes)

    local start = GetGameTimer()
    local nextPuke = 1
    while Einreise.IsValid(token) do
        local elapsed = GetGameTimer() - start
        if elapsed >= cfg.Duration then break end
        if pukes[nextPuke] and elapsed >= pukes[nextPuke] then
            nextPuke = nextPuke + 1
            puke(token, cfg)
        else
            Wait(100)
        end
    end

    -- Effekt langsam abklingen lassen
    for i = 10, 0, -1 do
        SetTimecycleModifierStrength(cfg.TimecycleStrength * i / 10)
        SetGameplayCamShakeAmplitude(cfg.ShakeAmplitude * i / 10)
        if not Einreise.Wait(200, token) then return end
    end
    ClearTimecycleModifier()
    StopGameplayCamShaking(true)
    ResetPedMovementClipset(ped, 1.0)
    RemoveAnimSet(cfg.Clipset)
    SetPedIsDrunk(ped, false)
    SetPedConfigFlag(ped, 100, false)
    Utils.UnblockControls('beach_drunk')
end

local function playWakeUp(token)
    local cfg = Config.Illegal.Beach
    local ped = PlayerPedId()

    Einreise.SetForceFirstPerson(true)
    Utils.BlockControls('beach_wake', Utils.ControlSets.movement)
    Utils.PlayAnim(ped, cfg.SitAnim, 1, -1, 8.0, -8.0)
    SetTimecycleModifier(cfg.Drunk.Timecycle)
    SetTimecycleModifierStrength(cfg.Drunk.TimecycleStrength)
    ShakeGameplayCam(cfg.Drunk.Shake, cfg.Drunk.ShakeAmplitude * 0.5)
    DoScreenFadeIn(cfg.FadeInTime)
    if not Einreise.Wait(math.max(cfg.SitDuration, cfg.FadeInTime), token) then return end

    -- Aufstehen wie beim Trevor-Charakterwechsel
    FreezeEntityPosition(ped, false)
    local stood = false
    for _, anim in ipairs(cfg.GetUpAnims) do
        local played, length = Utils.PlayAnim(ped, anim, 0, -1, 2.0, -2.0)
        if played then
            stood = true
            if not Einreise.Wait(math.min(length, 9000), token) then return end
            break
        end
    end
    if not stood then
        ClearPedTasks(ped)
        SetPedToRagdoll(ped, 1200, 1200, 0, false, false, false)
        if not Einreise.Wait(2600, token) then return end
    end
    ClearPedTasks(ped)
    Utils.UnblockControls('beach_wake')

    runDrunk(token)
    if not Einreise.IsValid(token) then return end
    Einreise.SetForceFirstPerson(false)
end

---------------------------------------------------------------------------
-- Stealth: Wachen mit Sichtkegel, Gehör und Verdachtsanzeige
---------------------------------------------------------------------------

local function guardModels()
    local cfg = Config.Illegal.Stealth
    local list = {}
    for _, model in ipairs(cfg.Models) do
        if Utils.IsModelAvailable(model) then list[#list + 1] = model end
    end
    if #list == 0 then
        for _, model in ipairs(cfg.FallbackModels) do
            if Utils.IsModelAvailable(model) then list[#list + 1] = model end
        end
    end
    if #list == 0 then list[1] = 'g_m_y_mexgoon_01' end
    return list
end

local function sniperHold(entry)
    local post = entry.post
    SetEntityHeading(entry.ped, post.w)
    local aim = Utils.Offset(post, post.w, vector3(0.0, 40.0, -12.0))
    TaskAimGunAtCoord(entry.ped, aim.x, aim.y, aim.z, -1, false, false)
end

local function resetGuard(entry)
    local ped, post = entry.ped, entry.post
    entry.suspicion = 0.0
    entry.turned = false
    if not DoesEntityExist(ped) then return end
    ClearPedTasksImmediately(ped)
    SetEntityCoords(ped, post.x, post.y, post.z, false, false, false, false)
    SetEntityHeading(ped, post.w)
    if entry.sniper then
        sniperHold(entry)
    elseif entry.scenario then
        TaskStartScenarioInPlace(ped, entry.scenario, 0, true)
    end
end

local function spawnGuards(world)
    local cfg = Config.Illegal.Stealth
    world.guards = {}
    if not cfg.Enabled then return end
    local models = guardModels()
    for i, guardCfg in ipairs(cfg.Guards) do
        local ped = Utils.SpawnPed('illegal_beach', models[((i - 1) % #models) + 1], guardCfg.coords, {
            weapon = cfg.Weapon, scenario = guardCfg.scenario,
        })
        if ped then
            SetEntityLoadCollisionFlag(ped, true, 1)
            world.guards[#world.guards + 1] = {
                ped = ped, post = guardCfg.coords, scenario = guardCfg.scenario, suspicion = 0.0,
                distance = cfg.Vision.Distance, fov = cfg.Vision.Fov,
            }
        end
    end
    if cfg.Sniper.Enabled then
        local ped = Utils.SpawnPed('illegal_beach', models[1], cfg.Sniper.From, { weapon = cfg.Sniper.Weapon, weaponInHand = true })
        if ped then
            SetEntityLoadCollisionFlag(ped, true, 1)
            local entry = {
                ped = ped, post = cfg.Sniper.From, sniper = true, suspicion = 0.0,
                distance = cfg.Sniper.ViewDistance, fov = cfg.Sniper.Fov,
            }
            world.guards[#world.guards + 1] = entry
            world.sniper = entry
            sniperHold(entry)
        end
    end
end

local function noiseRadius(ped, hearing)
    if IsPedShooting(ped) then return hearing.Shooting end
    if GetPedStealthMovement(ped) then return hearing.Stealth end
    if IsPedSprinting(ped) then return hearing.Sprint end
    if IsPedRunning(ped) then return hearing.Run end
    if IsPedWalking(ped) then return hearing.Walk end
    return 0.0
end

local function canSee(entry, ped, playerPos, crouched, vision)
    local guardPos = GetEntityCoords(entry.ped)
    local dist = #(playerPos - guardPos)
    local range = entry.distance * (crouched and vision.CrouchMultiplier or 1.0)
    if dist > range then return false, dist, range end
    local forward = GetEntityForwardVector(entry.ped)
    local dx, dy = playerPos.x - guardPos.x, playerPos.y - guardPos.y
    local len = math.sqrt(dx * dx + dy * dy)
    local flen = math.sqrt(forward.x * forward.x + forward.y * forward.y)
    if len > 0.5 and flen > 0.01 then
        local dot = (forward.x * dx + forward.y * dy) / (len * flen)
        if dot < math.cos(math.rad(entry.fov / 2)) then return false, dist, range end
    end
    return HasEntityClearLosToEntity(entry.ped, ped, 17), dist, range
end

local function updateMeter(value)
    if not Config.Illegal.Stealth.ShowMeter or not value or value < 0.02 then
        setMeter(nil)
        return
    end
    local filled = math.floor(math.min(1.0, value) * 10 + 0.5)
    local color = value > 0.66 and '#e74c3c' or value > 0.33 and '#f39c12' or '#f1c40f'
    setMeter(('Verdacht  %s%s'):format(('■'):rep(filled), ('□'):rep(10 - filled)), color)
end

local function stealthReset(token, world)
    if not Einreise.IsValid(token) then return end
    local cfg = Config.Illegal.Stealth
    Einreise.busy = true
    Utils.FadeOut(800)
    for _, entry in ipairs(world.guards) do resetGuard(entry) end
    Utils.Teleport(cfg.ResetCoords)
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    world.alerted = false
    Einreise.allowDamage = false
    Einreise.deathHandler = nil
    updateMeter(nil)
    Utils.UnblockControls('stealth_caught')
    Utils.FadeIn(1000)
    Utils.Help(cfg.Messages.Reset, 7000)
    Einreise.busy = false
end

local function onDetected(token, world)
    local cfg = Config.Illegal.Stealth
    local ped = PlayerPedId()
    world.alerted = cfg.OnDetect == 'combat' and 'combat' or 'reset'
    updateMeter(nil)
    PlaySoundFrontend(-1, 'CHECKPOINT_MISSED', 'HUD_MINI_GAME_SOUNDSET', true)
    Utils.Subtitle(cfg.Messages.Detected, 4000)

    if world.alerted == 'reset' then
        for _, entry in ipairs(world.guards) do
            if DoesEntityExist(entry.ped) then
                ClearPedTasks(entry.ped)
                SetCurrentPedWeapon(entry.ped, GetHashKey(entry.sniper and cfg.Sniper.Weapon or cfg.Weapon), true)
                TaskAimGunAtEntity(entry.ped, ped, -1, false)
            end
        end
        Utils.BlockControls('stealth_caught', Utils.ControlSets.movement)
        CreateThread(function()
            if Einreise.Wait(cfg.ResetDelay, token) then stealthReset(token, world) end
        end)
        return
    end

    -- 'combat': Wachen greifen an, Spieler ist verwundbar. Tod → Revive + Reset am Strand.
    Einreise.allowDamage = true
    Einreise.deathHandler = function() stealthReset(token, world) end
    Utils.Help(cfg.Messages.Combat, 6000)
    for _, entry in ipairs(world.guards) do
        if DoesEntityExist(entry.ped) then
            ClearPedTasks(entry.ped)
            SetCurrentPedWeapon(entry.ped, GetHashKey(entry.sniper and cfg.Sniper.Weapon or cfg.Weapon), true)
            SetPedCombatAttributes(entry.ped, 46, true)
            SetPedCombatAbility(entry.ped, 2)
            SetPedAccuracy(entry.ped, 20)
            TaskCombatPed(entry.ped, ped, 0, 16)
        end
    end
end

local function runStealth(token, world)
    local cfg = Config.Illegal.Stealth
    if not cfg.Enabled or #world.guards == 0 then return end

    -- Scharfschütze wechselt regelmäßig die Position
    if world.sniper then
        CreateThread(function()
            local entry = world.sniper
            local atFrom = true
            while Einreise.IsValid(token) and not world.done and DoesEntityExist(entry.ped) do
                if not Einreise.Wait(cfg.Sniper.Interval, token) or world.done then return end
                if not world.alerted then
                    local target = atFrom and cfg.Sniper.To or cfg.Sniper.From
                    atFrom = not atFrom
                    ClearPedTasks(entry.ped)
                    TaskGoStraightToCoord(entry.ped, target.x, target.y, target.z, 1.0, 20000, target.w, 0.3)
                    Utils.WaitFor(function()
                        return not Einreise.IsValid(token) or Utils.Dist2D(GetEntityCoords(entry.ped), target) < 0.8
                    end, 20000, 250)
                    entry.post = target
                    if not world.alerted and Einreise.IsValid(token) then sniperHold(entry) end
                end
            end
        end)
    end

    -- Marker über misstrauischen Wachen
    if cfg.ShowMeter then
        CreateThread(function()
            while Einreise.IsValid(token) and not world.done do
                local drew = false
                if world.active and not world.alerted then
                    for _, entry in ipairs(world.guards) do
                        if entry.suspicion > 0.02 and DoesEntityExist(entry.ped) then
                            drew = true
                            local pos = GetEntityCoords(entry.ped)
                            local s = math.min(1.0, entry.suspicion)
                            DrawMarker(0, pos.x, pos.y, pos.z + 1.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25, 0.25, 0.25,
                                255, math.floor(220 * (1.0 - s)), 0, 210, true, true, 2, false, nil, nil, false)
                        end
                    end
                end
                Wait(drew and 0 or 250)
            end
        end)
    end

    -- Erkennung
    CreateThread(function()
        local last = GetGameTimer()
        local escapedSince
        while Einreise.IsValid(token) and not world.done do
            local now = GetGameTimer()
            local dt = (now - last) / 1000
            last = now
            local ped = PlayerPedId()
            local playerPos = GetEntityCoords(ped)

            if world.active and not world.alerted and not Einreise.busy then
                local crouched = GetPedStealthMovement(ped)
                local noise = noiseRadius(ped, cfg.Hearing)
                local highest = 0.0
                for _, entry in ipairs(world.guards) do
                    if DoesEntityExist(entry.ped) then
                        local seen, dist, range = canSee(entry, ped, playerPos, crouched, cfg.Vision)
                        local gain = 0.0
                        if seen then
                            gain = (1.0 + (1.0 - dist / range)) / cfg.Vision.DetectTime
                        elseif noise > 0.0 and dist <= noise then
                            gain = 0.6 / cfg.Vision.DetectTime
                        end
                        if gain > 0.0 then
                            entry.suspicion = math.min(1.0, entry.suspicion + gain * dt)
                            if entry.suspicion > 0.45 and not entry.sniper and not entry.turned then
                                entry.turned = true
                                ClearPedTasks(entry.ped)
                                TaskTurnPedToFaceEntity(entry.ped, ped, -1)
                            end
                        else
                            entry.suspicion = math.max(0.0, entry.suspicion - cfg.Vision.DecayRate * dt)
                            if entry.turned and entry.suspicion <= 0.0 then
                                entry.turned = false
                                ClearPedTasks(entry.ped)
                                SetEntityHeading(entry.ped, entry.post.w)
                                if entry.scenario then TaskStartScenarioInPlace(entry.ped, entry.scenario, 0, true) end
                            end
                        end
                        if entry.suspicion > highest then highest = entry.suspicion end
                    end
                end
                updateMeter(highest)
                if highest >= 1.0 then onDetected(token, world) end
            elseif world.alerted == 'combat' and not Einreise.busy then
                local nearest = math.huge
                for _, entry in ipairs(world.guards) do
                    if DoesEntityExist(entry.ped) then
                        nearest = math.min(nearest, #(GetEntityCoords(entry.ped) - playerPos))
                    end
                end
                if nearest > cfg.EscapeDistance then
                    escapedSince = escapedSince or now
                    if now - escapedSince >= cfg.EscapeTime then
                        escapedSince = nil
                        for _, entry in ipairs(world.guards) do resetGuard(entry) end
                        world.alerted = false
                        Einreise.allowDamage = false
                        Einreise.deathHandler = nil
                        Utils.Help(cfg.Messages.Escaped, 5000)
                    end
                else
                    escapedSince = nil
                end
            end
            Wait(100)
        end
        updateMeter(nil)
    end)
end

---------------------------------------------------------------------------
-- José & Velum
---------------------------------------------------------------------------

local function setupJose(world)
    local cfgJ, cfgP = Config.Illegal.Jose, Config.Illegal.Plane
    local plane = Utils.SpawnVehicle('illegal_beach', cfgP.Model, cfgP.Coords, { invincible = true, locked = 2, frozen = true })
    if not plane then error('Velum konnte nicht gespawnt werden') end

    local josePos = Utils.Offset(cfgP.Coords, cfgP.Coords.w, cfgJ.Offset)
    local coords = pedCoordsOnGround(josePos, Utils.HeadingTo(josePos, Config.Illegal.Beach.Coords), cfgP.Coords.z)
    local jose = Utils.SpawnPed('illegal_beach', cfgJ.Model, coords, { scenario = cfgJ.Scenario })
    if not jose then error('José konnte nicht gespawnt werden') end
    SetEntityLoadCollisionFlag(jose, true, 1)

    world.plane, world.jose = plane, jose
    Utils.AddBlip('illegal_beach', jose, cfgJ.Blip)
    Utils.AddTarget('illegal_beach', jose, {
        {
            name = 'custom_einreise_jose',
            label = cfgJ.TargetLabel,
            icon = 'fa-solid fa-plane',
            distance = 2.5,
            canInteract = function() return world.active and not world.alerted and not world.talking end,
            onSelect = function() world.talking = true end,
        },
    })
end

local function doorPosition(vehicle, bone)
    local index = GetEntityBoneIndexByName(vehicle, bone)
    if index ~= -1 then return GetWorldPositionOfEntityBone(vehicle, index) end
    return GetEntityCoords(vehicle)
end

-- Velum rollt am Airfield los (kurze Kamerafahrt), danach Blackscreen → Punkt in der Luft
local function playTakeoff(token, plane, pilot)
    local cfg = Config.Illegal.Plane.Takeoff
    if not cfg or not cfg.Enabled then return true end

    local start = GetEntityCoords(plane)
    local heading = GetEntityHeading(plane)
    Utils.BlockControls('takeoff', Utils.ControlSets.exit)
    FreezeEntityPosition(plane, false)
    SetVehicleOnGroundProperly(plane)
    SetVehicleEngineOn(plane, true, true, false)

    -- José startet: Ziel geradeaus auf der Piste und dann in die Luft
    local target = cfg.Target or Utils.Offset(start, heading, vector3(0.0, cfg.Distance, cfg.Climb))
    TaskPlaneMission(pilot, plane, 0, 0, target.x + 0.0, target.y + 0.0, target.z + 0.0, 4, cfg.Speed + 0.0, 0.0,
        heading, target.z + 150.0, start.z, false)
    SetPedKeepTask(pilot, true)

    local camCfg = cfg.Camera
    if camCfg and camCfg.Enabled ~= false then
        local camPos = Utils.Offset(start, heading, camCfg.Offset)
        local cam = Utils.CreateCam('illegal_takeoff', camPos, camCfg.Fov or 45.0)
        PointCamAtEntity(cam, plane, 0.0, 0.0, 0.0, true)
        SetCamActive(cam, true)
        RenderScriptCams(true, true, 800, true, true)
        pcall(Config.SetHudVisible, false)
    end
    if cfg.Subtitle then Utils.Subtitle(cfg.Subtitle, cfg.Duration) end
    return Einreise.Wait(cfg.Duration, token)
end

local function boardVelum(token, world)
    local cfgJ = Config.Illegal.Jose
    local plane, jose = world.plane, world.jose
    local ped = PlayerPedId()

    -- Gespräch
    world.active = false
    updateMeter(nil)
    ClearPedTasks(jose)
    TaskTurnPedToFaceEntity(jose, ped, 2000)
    TaskTurnPedToFaceEntity(ped, jose, 1500)
    for _, line in ipairs(cfgJ.Dialog) do
        Utils.Subtitle(line.text, line.duration)
        if not Einreise.Wait(line.duration, token) then return false end
    end

    -- José steigt ein, Velum wird entsperrt
    SetVehicleOnGroundProperly(plane)
    SetVehicleDoorsLocked(plane, 1)
    TaskEnterVehicle(jose, plane, 10000, -1, 1.0, 1, 0)
    Utils.Subtitle(cfgJ.BoardSubtitle, 7000)

    local seat = cfgJ.PlayerSeat
    local door = doorPosition(plane, seat == 0 and 'door_pside_f' or 'door_dside_f')
    local entering, enterAt = false, 0
    local joseDeadline = GetGameTimer() + 12000
    while Einreise.IsValid(token) do
        ped = PlayerPedId()
        local now = GetGameTimer()
        if not IsPedInVehicle(jose, plane, false) and now > joseDeadline then
            SetPedIntoVehicle(jose, plane, -1)
        end
        if IsPedInVehicle(ped, plane, false) then
            if IsPedInVehicle(jose, plane, false) then break end
        elseif entering then
            if now - enterAt > 7000 then SetPedIntoVehicle(ped, plane, seat) end
        elseif #(GetEntityCoords(ped) - door) < cfgJ.EnterDistance or #(GetEntityCoords(ped) - GetEntityCoords(plane)) < cfgJ.EnterDistance then
            setPrompt(('[%s] In die Velum einsteigen'):format(cfgJ.EnterKeyLabel), 'plane')
            if IsDisabledControlJustPressed(0, cfgJ.EnterKey) then
                setPrompt(nil)
                entering, enterAt = true, now
                TaskEnterVehicle(ped, plane, 8000, seat, 1.0, 1, 0)
            end
            Wait(0)
            goto continue
        else
            setPrompt(nil)
        end
        Wait(100)
        ::continue::
    end
    setPrompt(nil)
    if not Einreise.IsValid(token) then return false end

    SetVehicleDoorsShut(plane, false)
    SetVehicleDoorsLocked(plane, 4)
    SetVehicleEngineOn(plane, true, true, false)
    if not Einreise.Wait(Config.Illegal.Plane.EngineWarmup, token) then return false end
    return playTakeoff(token, plane, jose)
end

Einreise.Handlers.illegal_beach = function(token, _, resumed)
    local cfg = Config.Illegal.Beach
    resetUI()
    Utils.FadeOut()
    Utils.Teleport(cfg.Coords, { keepFrozen = true, timeout = 12000, loadRadius = 120.0 })
    Utils.Weather.Set(cfg.Weather, 0, { rain = -1.0, windSpeed = 2.0, waves = 1.0 })
    Utils.BlockControls('beach_enter', Utils.ControlSets.enter)

    local world = { guards = {}, active = false, alerted = false, talking = false, done = false }
    setupJose(world)
    spawnGuards(world)
    if not Einreise.IsValid(token) then return end

    if resumed then
        FreezeEntityPosition(PlayerPedId(), false)
        Utils.FadeIn(1500)
    else
        playWakeUp(token)
    end
    if not Einreise.IsValid(token) then return end

    Utils.Subtitle(cfg.Subtitle, 9000)
    world.active = true
    runStealth(token, world)

    while Einreise.IsValid(token) and not world.talking do Wait(250) end
    if not Einreise.IsValid(token) then return end
    if not boardVelum(token, world) then return end

    Utils.FadeOut(1500)
    RenderScriptCams(false, false, 0, true, false)
    Utils.CleanupPhase('illegal_takeoff')
    Utils.UnblockControls('takeoff')
    pcall(Config.SetHudVisible, true)
    local ok, response = Einreise.Advance('illegal_plane')
    if not ok then return end
    world.done = true
    resetUI()
    Utils.UnblockControls('beach_enter')
    Einreise.RunCheckpoint('illegal_plane', response, false)
end

---------------------------------------------------------------------------
-- Velum-Flug & Fallschirmsprung
---------------------------------------------------------------------------

local function flyTo(pilot, plane, target, speed, targetHeading)
    local heading = targetHeading or Utils.HeadingTo(GetEntityCoords(plane), target)
    TaskPlaneMission(pilot, plane, 0, 0, target.x + 0.0, target.y + 0.0, target.z + 0.0, 4, speed + 0.0, 0.0,
        heading + 0.0, target.z + 200.0, target.z - 300.0, false)
end

-- Spieler springt gerade ab bzw. hat das Flugzeug verlassen (CTaskExitVehicle = 2)
local function isJumping(ped, plane)
    return not IsPedInVehicle(ped, plane, false) or GetIsTaskActive(ped, 2)
end

-- Über dem Festland (innerhalb der Kartengrenzen und kein Wasser unter dem Flugzeug)?
local function isOverLand(pos)
    if pos.x < -3800.0 or pos.x > 4500.0 or pos.y < -4100.0 or pos.y > 8200.0 then return false end
    local hasWater = GetWaterHeightNoWaves(pos.x, pos.y, pos.z)
    return not hasWater
end

Einreise.Handlers.illegal_plane = function(token)
    local cfg = Config.Illegal.Plane
    local seat = Config.Illegal.Jose.PlayerSeat
    local ped = PlayerPedId()

    resetUI()
    Utils.FadeOut()
    Utils.CleanupPhase('illegal_beach')
    Utils.CleanupPhase('illegal_wake')
    Einreise.SetForceFirstPerson(false)

    -- Velum in der Luft mit José als Pilot
    local air = cfg.AirCoords
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, true)
    SetEntityCoords(ped, air.x, air.y, air.z + 15.0, false, false, false, false)

    local plane = Utils.SpawnVehicle('illegal_plane', cfg.Model, air, { networked = true, invincible = true, frozen = true })
    if not plane then error('Velum (Flug) konnte nicht gespawnt werden') end
    local pilot = Utils.SpawnPedInVehicle('illegal_plane', Config.Illegal.Jose.Model, plane, -1, { networked = true })
    if not pilot then error('Pilot konnte nicht gespawnt werden') end
    SetPedCanBeKnockedOffVehicle(pilot, 1)

    FreezeEntityPosition(ped, false)
    SetPedIntoVehicle(ped, plane, seat)
    if not Utils.WaitFor(function() return IsPedInVehicle(ped, plane, false) end, 2000) then
        TaskWarpPedIntoVehicle(ped, plane, seat)
        Utils.WaitFor(function() return IsPedInVehicle(ped, plane, false) end, 2000)
    end
    giveParachute(ped)

    FreezeEntityPosition(plane, false)
    SetVehicleEngineOn(plane, true, true, false)
    ControlLandingGear(plane, 3)
    SetVehicleForwardSpeed(plane, cfg.Speed + 0.0)

    -- Flug vom Punkt in der Luft direkt zum Absprungpunkt
    local dest = cfg.Destination
    local destPos = Utils.ToVec3(dest)
    flyTo(pilot, plane, destPos, cfg.Speed, dest.w)
    local dropBlip = Utils.AddBlip('illegal_plane', destPos, cfg.DestinationBlip)

    Utils.FadeIn(1500)
    Utils.Subtitle(cfg.Subtitle, 8000)

    -- Flug: Absprung frei über Land, nahe am Ziel oder nach JumpAllowedAfter;
    -- spätestens am Absprungpunkt (oder nach ForceJumpAfter als Sicherheitsnetz) wird der Spieler rausgeworfen
    local music = Config.Illegal.Music
    local musicStarted = false
    local function startMusic()
        if musicStarted or not music.Enabled then return end
        musicStarted = true
        Utils.Audio.Play(music)
    end

    local start = GetGameTimer()
    local startPos = GetEntityCoords(plane)
    local dirX, dirY = destPos.x - startPos.x, destPos.y - startPos.y
    local allowed = not cfg.OnlyJumpOverLand
    if not allowed then Utils.BlockControls('plane_exit', Utils.ControlSets.exit) end
    local forcedAt, lastCheck = nil, 0
    local function forceJump()
        forcedAt = GetGameTimer()
        setPrompt(nil)
        Utils.UnblockControls('plane_exit')
        Utils.Subtitle(cfg.ForceJumpLine, 4000)
        startMusic()
        TaskLeaveVehicle(ped, plane, 4160)
    end

    while Einreise.IsValid(token) do
        ped = PlayerPedId()
        if isJumping(ped, plane) then
            startMusic() -- Song startet genau beim Absprung
            if not IsPedInVehicle(ped, plane, false) then break end
        end
        local now = GetGameTimer()

        if now - lastCheck >= 250 then
            lastCheck = now
            local pos = GetEntityCoords(plane)
            local toDest = Utils.Dist2D(pos, destPos)
            local passed = (destPos.x - pos.x) * dirX + (destPos.y - pos.y) * dirY < 0.0
            if GetEntityHeightAboveGround(plane) < 350.0 then
                SetEntityCoords(plane, pos.x, pos.y, pos.z + 300.0, false, false, false, false)
                SetVehicleForwardSpeed(plane, cfg.Speed + 0.0)
            end
            if not forcedAt and (toDest <= cfg.DestinationRadius or passed or now - start >= cfg.ForceJumpAfter) then
                forceJump()
            end
            if not allowed and (isOverLand(pos) or toDest <= cfg.JumpAllowedDistance or now - start >= cfg.JumpAllowedAfter) then
                allowed = true
                Utils.UnblockControls('plane_exit')
                PlaySoundFrontend(-1, 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
                Utils.Subtitle(cfg.JumpAllowedLine, 6000)
            end
            if forcedAt then
                setPrompt(nil)
            elseif allowed then
                setPrompt(('[%s] Abspringen · Absprungpunkt in %d m'):format(cfg.JumpKeyLabel, math.floor(toDest)), 'parachute-box')
            else
                setPrompt(('Warte auf Josés Zeichen · Absprungpunkt in %d m'):format(math.floor(toDest)), 'plane')
            end
        end

        if forcedAt and now - forcedAt > 2500 and IsPedInVehicle(ped, plane, false) then
            ClearPedTasksImmediately(ped)
            local out = GetOffsetFromEntityInWorldCoords(plane, 4.0, -3.0, -4.0)
            SetEntityCoords(ped, out.x, out.y, out.z, false, false, false, false)
        end
        Wait(0)
    end
    if not Einreise.IsValid(token) then return end

    -- Abgesprungen: Flugzeug fliegt weiter und wird später gelöscht
    setPrompt(nil)
    Utils.UnblockControls('plane_exit')
    if dropBlip then Utils.Release('illegal_plane', dropBlip) end
    startMusic()
    Utils.Help('Drücke ~INPUT_PARACHUTE_DEPLOY~, um den Fallschirm zu öffnen', 8000)
    SetTimeout(cfg.DeleteAfterJump, function()
        if Einreise.token ~= token then return end
        Utils.Release('illegal_plane', pilot)
        Utils.Release('illegal_plane', plane)
    end)

    -- Landung erkennen
    local para = Config.Illegal.Parachute
    local landing = Config.Illegal.Landing
    local jumpAt = GetGameTimer()
    local groundSince
    while Einreise.IsValid(token) do
        ped = PlayerPedId()
        local state = GetPedParachuteState(ped)
        local height = GetEntityHeightAboveGround(ped)
        local freefall = IsPedInParachuteFreeFall(ped)
        if para.AutoDeployHeight > 0 and freefall and height < para.AutoDeployHeight then
            ForcePedToOpenParachute(ped)
        end

        local grounded = not freefall and state ~= 1 and state ~= 2 and not IsPedFalling(ped)
            and (IsEntityInWater(ped) or (IsPedOnFoot(ped) and height < 3.0))
        if grounded then
            groundSince = groundSince or GetGameTimer()
            if GetGameTimer() - groundSince >= landing.GroundTime then break end
        else
            groundSince = nil
        end

        -- Notfall (z. B. im Baum hängen geblieben)
        if GetGameTimer() - jumpAt > 300000 then
            local pos = GetEntityCoords(ped)
            ClearPedTasksImmediately(ped)
            SetEntityCoords(ped, pos.x, pos.y, Utils.GetGroundZ(pos.x, pos.y, pos.z) + 1.0, false, false, false, false)
            break
        end
        Wait(100)
    end
    if not Einreise.IsValid(token) then return end

    if music.Enabled then Utils.Audio.FadeOut(music.FadeOut) end
    if Einreise.Finish() then
        local shard = landing.Shard
        if shard.Enabled then Utils.ShowShard(shard.Title, shard.Subtitle, shard.Duration) end
    end
end

---------------------------------------------------------------------------
-- ox_inventory: Item "Fallschirmrot" (client.export = 'custom_einreise.useParachute')
---------------------------------------------------------------------------

exports('useParachute', function(data)
    local ped = PlayerPedId()
    local state = GetPedParachuteState(ped)
    if IsPedInParachuteFreeFall(ped) or state == 1 or state == 2 then
        Utils.Notify('Du benutzt gerade einen Fallschirm.', 'error')
        return
    end
    if HasPedGotWeapon(ped, PARACHUTE, false) then
        Utils.Notify('Du trägst bereits einen Fallschirm.', 'error')
        return
    end
    exports.ox_inventory:useItem(data, function(result)
        if not result then return end
        local cfg = Config.Illegal.Parachute
        local playerPed = PlayerPedId()
        GiveWeaponToPed(playerPed, PARACHUTE, 1, false, false)
        SetPedGadget(playerPed, PARACHUTE, true)
        SetPlayerParachuteTintIndex(PlayerId(), cfg.Tint)
        SetPlayerReserveParachuteTintIndex(PlayerId(), cfg.Tint)
        SetPlayerParachutePackTintIndex(PlayerId(), cfg.PackTint)
        Utils.Notify('Roter Fallschirm angelegt.', 'success')
    end)
end)
