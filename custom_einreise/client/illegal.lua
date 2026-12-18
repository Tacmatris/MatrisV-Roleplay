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

-- Asynchrone Shape-Tests (Kapseln) in einem Rutsch auswerten. Rückgabe: Liste true = frei
local function capsulesClear(segments, ignore)
    local handles = {}
    for i, seg in ipairs(segments) do
        handles[i] = StartShapeTestCapsule(seg[1].x, seg[1].y, seg[1].z, seg[2].x, seg[2].y, seg[2].z, seg[3], 1 | 2 | 4 | 16, ignore, 7)
    end
    local clear, pending = {}, #handles
    local deadline = GetGameTimer() + 1000
    while pending > 0 and GetGameTimer() < deadline do
        Wait(0)
        pending = 0
        for i, handle in ipairs(handles) do
            if clear[i] == nil then
                local result, hit = GetShapeTestResult(handle)
                if result == 2 then
                    clear[i] = not (hit == true or hit == 1)
                elseif result == 0 then
                    clear[i] = true
                else
                    pending = pending + 1
                end
            end
        end
    end
    for i = 1, #handles do
        if clear[i] == nil then clear[i] = false end
    end
    return clear
end

-- Bodenhöhe an einer Stelle (Referenzhöhe, falls nichts gefunden wird)
local function groundAt(x, y, refZ)
    local found, z = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, refZ + 4.0, false)
    if found and math.abs(z - refZ) < 4.0 then return z end
    return refZ
end

-- Haltepunkt + Fahrtrichtung des Vans so wählen, dass der Spieler laut Animation genau dort steht, wo er gerade ist.
-- Probiert Fahrtrichtungen rund um die Wunschrichtung durch: Der Van muss Platz haben, und dahinter soll eine
-- möglichst lange freie Gerade liegen, auf der er heranfahren kann.
local function planVanStop(cfg, drag, playerPos, playerHeading, floorZ)
    local rel = GetAnimInitialOffsetPosition(drag.dict, drag.victim, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2)
    local relRot = GetAnimInitialOffsetRotation(drag.dict, drag.victim, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2)
    if Utils.IsZeroVector(rel) then return nil end
    local preferred = cfg.PreferredHeading or (playerHeading - relRot.z)
    local ped = PlayerPedId()
    local maxLen = cfg.ApproachDistance or 35.0
    local minLen = math.min(cfg.MinApproach or 12.0, maxLen)
    local step = 5.0
    local best

    for i = 0, 15 do
        local delta = (i % 2 == 0 and 1 or -1) * math.ceil(i / 2) * 22.5
        local heading = (preferred + delta) % 360.0
        local shift = Utils.Offset(vector3(0.0, 0.0, 0.0), heading, vector3(rel.x, rel.y, 0.0))
        local stop = vector3(playerPos.x - shift.x, playerPos.y - shift.y, floorZ)
        stop = vector3(stop.x, stop.y, groundAt(stop.x, stop.y, floorZ))

        -- Kapsel 1: Platz für den Van selbst | danach: Anlauf in 5-m-Stücken nach hinten
        local segments = {}
        local front = Utils.Offset(stop, heading, vector3(0.0, 2.4, 1.3))
        local rear = Utils.Offset(stop, heading, vector3(0.0, -2.4, 1.3))
        segments[1] = { front, rear, 1.0 }
        local prev = rear
        for d = step, maxLen, step do
            local p = Utils.Offset(stop, heading, vector3(0.0, -2.4 - d, 0.0))
            p = vector3(p.x, p.y, groundAt(p.x, p.y, prev.z - 1.3) + 1.3)
            segments[#segments + 1] = { prev, p, 1.1 }
            prev = p
        end
        local clear = capsulesClear(segments, ped)
        if clear[1] then
            local length = 0.0
            for s = 2, #segments do
                if not clear[s] then break end
                length = length + step
            end
            if not best or length > best.approach then
                best = { heading = heading, stop = stop, approach = length }
            end
            -- Die erste Richtung (nächste zur Wunschrichtung) mit genug Anlauf gewinnt
            if length >= minLen then break end
        end
    end

    if not best then
        -- Nirgends Platz: trotzdem in Wunschrichtung (besser als gar keine Entführung)
        local shift = Utils.Offset(vector3(0.0, 0.0, 0.0), preferred, vector3(rel.x, rel.y, 0.0))
        best = { heading = preferred % 360.0, stop = vector3(playerPos.x - shift.x, playerPos.y - shift.y, floorZ), approach = 0.0 }
        Utils.Debug('Entführung: kein freier Platz für den Van gefunden, nutze Wunschrichtung')
    end
    return best
end

-- Van auf den Haltepunkt gleiten lassen (letzte Zentimeter, kaum sichtbar)
local function settleVan(van, origin, heading, duration)
    local fromPos = GetEntityCoords(van)
    local fromHeading = GetEntityHeading(van)
    local diff = ((heading - fromHeading + 180.0) % 360.0) - 180.0
    local start = GetGameTimer()
    while true do
        local t = math.min(1.0, (GetGameTimer() - start) / duration)
        local e = t * t * (3.0 - 2.0 * t)
        SetEntityVelocity(van, 0.0, 0.0, 0.0)
        SetEntityCoordsNoOffset(van, fromPos.x + (origin.x - fromPos.x) * e, fromPos.y + (origin.y - fromPos.y) * e,
            fromPos.z + (origin.z - fromPos.z) * e, false, false, false)
        SetEntityHeading(van, fromHeading + diff * e)
        if t >= 1.0 then break end
        Wait(0)
    end
end

local function playKidnap(token)
    local cfg = Config.Illegal.Kidnap
    local drag = cfg.DragScene
    local phase = 'illegal_kidnap'
    local ped = PlayerPedId()

    local function finish()
        Utils.FadeOut(1200)
        ped = PlayerPedId()
        ClearPedTasksImmediately(ped)
        FreezeEntityPosition(ped, false)
        SetPedCanRagdoll(ped, true)
        Utils.UnblockControls('kidnap')
        Utils.CleanupPhase(phase)
        Utils.CleanupPhase('angel')
        Einreise.angel = nil
        pcall(Config.SetHudVisible, true)
        return Einreise.Wait(cfg.BlackscreenTime, token)
    end

    if not cfg.Enabled then return finish() end
    if not Utils.LoadAnimDict(drag.dict) then
        Utils.Warn(('Entführungs-Animation "%s" konnte nicht geladen werden'):format(drag.dict))
        return finish()
    end

    -- 1) Spieler bleibt genau da stehen, wo er ist: umsehen ja, bewegen nein
    Utils.BlockControls('kidnap', 'all')
    pcall(Config.SetHudVisible, false)
    if IsScreenFadedOut() or IsScreenFadingOut() then DoScreenFadeIn(500) end
    ClearPedTasks(ped)
    TaskStandStill(ped, -1)
    local playerPos = GetEntityCoords(ped)
    local playerHeading = GetEntityHeading(ped)
    local floorZ = Utils.GetFloorZ(playerPos)
    FreezeEntityPosition(ped, true)

    -- 2) Haltepunkt des Vans aus der Animation berechnen (Spieler steht danach exakt neben der Schiebetür)
    local plan = planVanStop(cfg, drag, playerPos, playerHeading, floorZ)
    if not plan then
        Utils.Warn(('Clip "%s" liefert keine Startposition – Entführung wird übersprungen'):format(drag.victim))
        return finish()
    end
    if not Einreise.IsValid(token) then return false end

    local approach = math.max(plan.approach - 2.4, 0.0) -- Heck des Vans bleibt im geprüften Bereich
    local startPos = Utils.Offset(plan.stop, plan.heading, vector3(0.0, -approach, 0.0))
    startPos = vector3(startPos.x, startPos.y, groundAt(startPos.x, startPos.y, plan.stop.z))
    RequestCollisionAtCoord(startPos.x, startPos.y, startPos.z)
    local van = Utils.SpawnVehicle(phase, cfg.VanModel, vector4(startPos.x, startPos.y, startPos.z + 1.0, plan.heading),
        { invincible = true, locked = 2 })
    if not van then return finish() end
    SetEntityAlpha(van, 0, false)
    SetVehicleOnGroundProperly(van)
    SetVehicleDoorsShut(van, true)
    SetEntityNoCollisionEntity(van, ped, false)
    local driver = Utils.SpawnPedInVehicle(phase, cfg.DriverModel, van, -1, {})
    if driver then SetEntityAlpha(driver, 0, false) end
    SetVehicleEngineOn(van, true, true, false)
    SetVehicleLights(van, 2)

    -- Van und Fahrer sanft einblenden (falls der Spieler gerade in die Richtung schaut)
    for alpha = 51, 255, 51 do
        SetEntityAlpha(van, alpha, false)
        if driver then SetEntityAlpha(driver, alpha, false) end
        Wait(60)
    end
    ResetEntityAlpha(van)
    if driver then ResetEntityAlpha(driver) end

    -- 3) Van fährt geradeaus heran und bremst punktgenau neben dem Spieler
    local target = plan.stop
    local maxSpeed = (cfg.VanSpeed or 11.0) + 0.0
    local deadline = GetGameTimer() + (cfg.ApproachTimeout or 12000)
    if approach >= 4.0 then
        local forward = Utils.Offset(vector3(0.0, 0.0, 0.0), plan.heading, vector3(0.0, 1.0, 0.0))
        while Einreise.IsValid(token) and DoesEntityExist(van) and GetGameTimer() < deadline do
            local pos = GetEntityCoords(van)
            local remaining = (target.x - pos.x) * forward.x + (target.y - pos.y) * forward.y
            if remaining <= 0.35 then break end
            local speed = math.min(maxSpeed, math.sqrt(2.0 * 6.5 * remaining)) -- weich abbremsen (6,5 m/s²)
            SetVehicleForwardSpeed(van, math.max(speed, 1.5))
            SetEntityNoCollisionEntity(van, PlayerPedId(), true)
            Wait(0)
        end
    end
    if not Einreise.IsValid(token) then return false end
    if not DoesEntityExist(van) then return finish() end
    SetVehicleForwardSpeed(van, 0.0)
    if driver then TaskVehicleTempAction(driver, van, 27, 8000) end
    Utils.Subtitle(cfg.Lines[1], 3500)

    -- Haltepunkt exakt treffen (Fahrzeug auf dem Boden ausrichten, Rest in 0,4 s hingleiten)
    local tmp = GetEntityCoords(van)
    SetEntityCoordsNoOffset(van, target.x, target.y, tmp.z, false, false, false)
    SetEntityHeading(van, plan.heading)
    SetVehicleOnGroundProperly(van)
    local origin = GetEntityCoords(van)
    local rot = GetEntityRotation(van, 2)
    SetEntityCoordsNoOffset(van, tmp.x, tmp.y, tmp.z, false, false, false)
    settleVan(van, origin, plan.heading, 400)
    SetEntityRotation(van, rot.x, rot.y, rot.z, 2, true)
    local stopHeading = rot.z
    if not Einreise.Wait(250, token) then return false end

    -- 4) Zwei Entführer springen hinten aus der Schiebetür und ziehen den Spieler in den Van
    local models = cfg.KidnapperModels
    local spawnAt = Utils.Offset(origin, stopHeading, vector3(1.0, -1.0, 0.0))
    local guys = {}
    for i = 1, 2 do
        local model = Utils.ResolveModel(models[i] or models[1], models)
        local guy = Utils.SpawnPed(phase, model, vector4(spawnAt.x, spawnAt.y, origin.z, stopHeading), { exactZ = true })
        if guy then
            SetEntityVisible(guy, false, false)
            SetEntityNoCollisionEntity(guy, van, false)
            SetPedCanRagdoll(guy, false)
            guys[i] = guy
        end
    end

    ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetPedCanRagdoll(ped, false)
    local scene = CreateSynchronizedScene(origin.x, origin.y, origin.z, rot.x, rot.y, rot.z, 2)
    SetSynchronizedSceneRate(scene, (drag.rate or 1.0) + 0.0)
    TaskSynchronizedScene(ped, scene, drag.dict, drag.victim, 4.0, -4.0, 5, 0, 1000.0, 0)
    if guys[1] then TaskSynchronizedScene(guys[1], scene, drag.dict, drag.guy1, 1000.0, -4.0, 5, 0, 1000.0, 0) end
    if guys[2] then TaskSynchronizedScene(guys[2], scene, drag.dict, drag.guy2, 1000.0, -4.0, 5, 0, 1000.0, 0) end
    PlaySynchronizedEntityAnim(van, scene, drag.van, drag.dict, 1000.0, -4.0, 1, 1000.0)
    Wait(0)
    Wait(0)
    for _, guy in pairs(guys) do SetEntityVisible(guy, true, false) end
    Utils.Subtitle(cfg.Lines[2], 4000)
    if guys[1] then PlayPedAmbientSpeechNative(guys[1], 'GENERIC_INSULT_HIGH', 'SPEECH_PARAMS_FORCE_SHOUTED') end

    local sceneStart = GetGameTimer()
    Utils.WaitFor(function()
        if not Einreise.IsValid(token) then return true end
        local running = IsSynchronizedSceneRunning(scene)
        if not running then return GetGameTimer() - sceneStart > 1500 end
        return GetSynchronizedScenePhase(scene) >= (drag.fadeAtPhase or 0.82)
    end, cfg.MaxDuration, 50)
    if not Einreise.IsValid(token) then return false end
    if not IsSynchronizedSceneRunning(scene) then
        Utils.Warn('Entführungs-Szene ist vorzeitig beendet worden – es wird direkt abgeblendet')
    end

    return finish()
end

---------------------------------------------------------------------------
-- Stuhl-Szene mit Trevor
---------------------------------------------------------------------------

-- Gefesselt-Szene (neu) starten: Opfer-Animation an der festen Szenen-Position
local function startTiedScene(seat)
    local tied = seat.tied
    local origin = seat.origin
    local scene = CreateSynchronizedScene(origin.x, origin.y, origin.z, 0.0, 0.0, seat.heading, 2)
    SetSynchronizedSceneLooped(scene, true)
    TaskSynchronizedScene(seat.ped, scene, tied.dict, tied.victim, 1000.0, -1000.0, 4 | 1024, 0, 1000.0, 0)
    seat.scene = scene
end

-- Wie weit der Stuhl angehoben werden muss, damit seine Unterkante auf dem Fußboden steht (+ HeightOffset)
local function chairLift(cfg, chairZ, floor)
    local lift = cfg.HeightOffset or 0.0
    local hash = Utils.LoadModel(cfg.ChairProp)
    if hash then
        local minimum = GetModelDimensions(hash)
        if minimum then lift = lift + (floor - (chairZ + minimum.z)) end
    end
    if lift > 1.5 or lift < -1.0 then return cfg.HeightOffset or 0.0 end -- unplausibel → nur der manuelle Wert
    return lift
end

-- Spieler gefesselt auf den Folterstuhl setzen. Wie in der Folter-Mission von GTA V läuft das als synchronisierte
-- Szene; der Stuhl steht eingefroren genau an der Stelle, an die ihn die Szene setzen würde.
local function sitOnChair(ped, coords, cfg, phase)
    local tied = cfg.TiedScene
    local floor = Utils.GetFloorZ(coords)
    local origin = vector3(coords.x, coords.y, floor)
    local seat = { ped = ped, origin = origin, coords = coords }

    if tied and Utils.LoadAnimDict(tied.dict) then
        -- Szene so drehen, dass der Spieler in Blickrichtung coords.w sitzt
        local rel = GetAnimInitialOffsetRotation(tied.dict, tied.victim, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2)
        local heading = (coords.w - rel.z) % 360.0
        seat.tied, seat.heading = tied, heading

        if cfg.SpawnChairProp then
            local chairPos = GetAnimInitialOffsetPosition(tied.dict, tied.chair, origin.x, origin.y, origin.z, 0.0, 0.0, heading, 0.0, 2)
            local chairRot = GetAnimInitialOffsetRotation(tied.dict, tied.chair, origin.x, origin.y, origin.z, 0.0, 0.0, heading, 0.0, 2)
            if Utils.IsZeroVector(chairPos) then
                chairPos, chairRot = origin, vector3(0.0, 0.0, heading + 180.0)
            end
            -- Stuhl mit der Unterkante genau auf den Fußboden stellen (sonst steckt er im Boden). Die ganze Szene
            -- wird mit angehoben, damit der Spieler weiterhin exakt auf dem Stuhl sitzt.
            local lift = chairLift(cfg, chairPos.z, floor)
            if lift ~= 0.0 then
                origin = vector3(origin.x, origin.y, origin.z + lift)
                seat.origin = origin
                chairPos = vector3(chairPos.x, chairPos.y, chairPos.z + lift)
            end
            seat.chair = Utils.SpawnObject(phase, cfg.ChairProp, chairPos, chairRot.z, { frozen = true })
            if seat.chair then
                SetEntityCoordsNoOffset(seat.chair, chairPos.x, chairPos.y, chairPos.z, false, false, false)
                SetEntityRotation(seat.chair, chairRot.x, chairRot.y, chairRot.z, 2, true)
                SetEntityNoCollisionEntity(ped, seat.chair, false)
            end
        end

        FreezeEntityPosition(ped, false)
        SetPedCanRagdoll(ped, false)
        startTiedScene(seat)
        if Utils.WaitFor(function() return IsEntityPlayingAnim(ped, tied.dict, tied.victim, 3) end, 2500, 50) then
            return seat
        end
        Utils.Warn(('Folterstuhl-Szene (%s/%s) startet nicht – nutze einfache Sitz-Animation'):format(tied.dict, tied.victim))
        ClearPedTasksImmediately(ped)
        seat.tied, seat.scene = nil, nil
        if seat.chair then
            Utils.Release(phase, seat.chair)
            seat.chair = nil
        end
    end

    -- Fallback: Stuhl-Prop + Sitz-Animation
    if cfg.SpawnChairProp then
        local pos = Utils.Offset(coords, coords.w, cfg.ChairOffset)
        local z = floor + chairLift(cfg, floor, floor)
        seat.chair = Utils.SpawnObject(phase, cfg.ChairProp, vector3(pos.x, pos.y, z), coords.w + cfg.ChairHeadingOffset)
        if seat.chair then
            SetEntityCoordsNoOffset(seat.chair, pos.x, pos.y, z, false, false, false)
            SetEntityNoCollisionEntity(ped, seat.chair, false)
        end
    end
    SetEntityCoords(ped, coords.x, coords.y, floor + 1.0, false, false, false, false)
    SetEntityHeading(ped, coords.w)
    FreezeEntityPosition(ped, true)
    Utils.PlayAnim(ped, cfg.SitAnim, 1, -1, 1000.0, -8.0)
    seat.sitAnim = cfg.SitAnim
    return seat
end

-- Sitzen kann nicht abgebrochen werden, bis Trevor den Spieler losbindet: komplette Steuerung gesperrt
-- (außer Umsehen, Chat, Funk, Pause) und jede Unterbrechung (Emote-Menü, /e c …) setzt ihn sofort zurück.
local function lockSeat(seat, token)
    seat.locked = true
    Utils.BlockControls('chair_seat', 'all')
    CreateThread(function()
        while seat.locked and Einreise.IsValid(token) do
            local ped = PlayerPedId()
            if seat.tied then
                if ped ~= seat.ped or not IsEntityPlayingAnim(ped, seat.tied.dict, seat.tied.victim, 3) then
                    seat.ped = ped
                    ClearPedTasksImmediately(ped)
                    FreezeEntityPosition(ped, false)
                    SetPedCanRagdoll(ped, false)
                    startTiedScene(seat)
                end
            elseif seat.sitAnim and not IsEntityPlayingAnim(ped, seat.sitAnim.dict, seat.sitAnim.clip, 3) then
                seat.ped = ped
                local c = seat.coords
                SetEntityCoords(ped, c.x, c.y, seat.origin.z + 1.0, false, false, false, false)
                SetEntityHeading(ped, c.w)
                FreezeEntityPosition(ped, true)
                Utils.PlayAnim(ped, seat.sitAnim, 1, -1, 1000.0, -8.0)
            end
            Wait(150)
        end
        Utils.UnblockControls('chair_seat')
    end)
end

-- Vom Stuhl aufstehen (kurz abgeblendet, damit es keinen sichtbaren Ruck gibt)
local function standUpFromChair(seat, coords, token)
    seat.locked = false
    Utils.UnblockControls('chair_seat')
    local ped = PlayerPedId()
    Utils.FadeOut(350)
    ClearPedTasksImmediately(ped)
    SetPedCanRagdoll(ped, true)
    FreezeEntityPosition(ped, false)
    local stand = Utils.Offset(coords, coords.w, vector3(0.0, 0.9, 0.0))
    SetEntityCoords(ped, stand.x, stand.y, seat.origin.z + 1.0, false, false, false, false)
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

    -- Aufwachen: verschwommen, langsames Einblenden (Sitzen ist bis zum Losbinden gesperrt)
    pcall(Config.SetHudVisible, false)
    lockSeat(seat, token)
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

    -- Trevor geht seitlich um den Stuhl herum, stellt sich direkt dahinter und bindet den Spieler los
    if trevor then
        local seatPos = GetEntityCoords(PlayerPedId())
        local behind = Utils.Offset(seatPos, coords.w, vector3(0.0, -(cfg.TrevorBehindDistance or 0.8), 0.0))
        local sideOffset = cfg.TrevorSideOffset or 1.1
        local trevorPos = GetEntityCoords(trevor)
        local sideRight = Utils.Offset(seatPos, coords.w, vector3(sideOffset, -0.2, 0.0))
        local sideLeft = Utils.Offset(seatPos, coords.w, vector3(-sideOffset, -0.2, 0.0))
        local side = #(trevorPos - sideLeft) < #(trevorPos - sideRight) and sideLeft or sideRight

        ClearPedTasks(trevor)
        local sequence = OpenSequenceTask()
        TaskGoStraightToCoord(0, side.x, side.y, side.z, 1.0, 5000, Utils.HeadingTo(side, behind), 0.25)
        TaskGoStraightToCoord(0, behind.x, behind.y, behind.z, 1.0, 4000, coords.w, 0.1)
        TaskAchieveHeading(0, coords.w, 1500)
        CloseSequenceTask(sequence)
        TaskPerformSequence(trevor, sequence)
        ClearSequenceTask(sequence)

        local camUntie = Utils.CreateCam(camPhase, Utils.Offset(coords, coords.w, vector3(-1.9, 1.6, 0.8)), 48.0)
        local focus = Utils.Offset(coords, coords.w, vector3(0.0, -0.4, 0.15))
        PointCamAtCoord(camUntie, focus.x, focus.y, focus.z)
        SetCamActiveWithInterp(camUntie, camWide, 2000, 1, 1)
        Utils.WaitFor(function()
            if not Einreise.IsValid(token) then return true end
            return Utils.Dist2D(GetEntityCoords(trevor), behind) < 0.3 and GetScriptTaskStatus(trevor, `SCRIPT_TASK_PERFORM_SEQUENCE`) == 7
        end, 10000, 100)
        if not Einreise.IsValid(token) then return false end

        -- Sicherheitsnetz: hängt er fest, wird er direkt hinter den Stuhl gesetzt
        local current = GetEntityCoords(trevor)
        if Utils.Dist2D(current, behind) > 0.5 then
            SetEntityCoords(trevor, behind.x, behind.y, current.z, false, false, false, false)
        end
        ClearPedTasks(trevor)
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
    if Einreise.IsValid(token) and cfg.LoadingScreen and cfg.LoadingScreen.Enabled then
        -- 10 Sekunden Ladebildschirm; der Strand wird währenddessen schon geladen (illegal_beach wartet darauf)
        Utils.Loading.Show(cfg.LoadingScreen)
    end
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
    pcall(Config.GiveVehicleKeys, boat, cfg.Boat.Plate, 'tug')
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
    local inBoat, last = 0, GetGameTimer()
    while Einreise.IsValid(token) do
        local now = GetGameTimer()
        local boat, respawned = ensureTug(tug, cfg)
        if not boat then error('Tug konnte nicht gespawnt werden') end
        if respawned then releaseTugToPlayer(tug, cfg) end
        if IsPedInVehicle(PlayerPedId(), boat, false) then
            inBoat = inBoat + (now - last)
            if inBoat >= (stormCfg.TriggerAfter or 10000) then break end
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

-- Erste Kotz-Animation, die der Gamebuild kennt
local function pukeAnim(cfg)
    for _, anim in ipairs(cfg.PukeAnims or {}) do
        if DoesAnimDictExist(anim.dict) and Utils.LoadAnimDict(anim.dict) and GetAnimDuration(anim.dict, anim.clip) > 0 then
            return anim
        end
    end
end

local function puke(token, cfg)
    local ped = PlayerPedId()
    -- Erst wenn der Spieler wirklich auf dem Boden steht (nicht mitten im Stolpern oder Fallen)
    local deadline = GetGameTimer() + 3000
    while (IsPedFalling(ped) or IsPedRagdoll(ped) or IsEntityInAir(ped)) and GetGameTimer() < deadline do
        if not Einreise.Wait(100, token) then return end
    end
    if IsPedInAnyVehicle(ped, false) or IsEntityInWater(ped) then return end

    Utils.BlockControls('beach_puke', Utils.ControlSets.movement)
    local thirdPerson = cfg.PukeThirdPerson and Einreise.forceFirstPerson
    if thirdPerson then
        Einreise.SetForceFirstPerson(false)
        SetFollowPedCamViewMode(1)
    end

    local duration = cfg.PukeDuration or 6000
    local anim = pukeAnim(cfg)
    if anim then
        -- Ganzkörper-Animation: der Spieler kniet auf allen Vieren am Boden
        TaskPlayAnim(ped, anim.dict, anim.clip, 2.0, -2.0, duration, anim.flag or 1, 0.0, false, false, false)
    end
    if cfg.PukePtfx then
        SetTimeout(cfg.PukePtfx.delay, function()
            if Einreise.IsValid(token) then spawnPukeFx(PlayerPedId(), cfg.PukePtfx) end
        end)
    end

    local finished = Einreise.Wait(duration, token)
    if anim then
        if IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then StopAnimTask(ped, anim.dict, anim.clip, 2.0) end
        RemoveAnimDict(anim.dict)
    end
    if finished then Einreise.Wait(800, token) end -- Zeit zum Aufrichten
    if thirdPerson and Einreise.IsValid(token) then Einreise.SetForceFirstPerson(true) end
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

    -- Ladebildschirm nach dem Untergang: bleibt mindestens seine volle Dauer stehen
    local loaded = Utils.Loading.WaitUntilDone(token)
    Utils.Loading.Hide()
    if not loaded or not Einreise.IsValid(token) then return end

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
    -- Pablo schon jetzt auf der Karte, damit man in seine Richtung gleiten kann
    local pabloCfg = Config.Illegal.Pablo
    Utils.AddBlip('illegal_plane', Utils.ToVec3(pabloCfg.Coords), pabloCfg.Blip)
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
    -- Gelandet → weiter zu Pablo (Einreise endet erst beim Einsteigen in sein Auto)
    local ok, response = Einreise.Advance('illegal_pablo')
    if not ok then return end
    Einreise.RunCheckpoint('illegal_pablo', response, false)
end

---------------------------------------------------------------------------
-- Pablo: Startausrüstung, Autoschlüssel, Einsteigen = Einreise abgeschlossen
---------------------------------------------------------------------------

local function pabloPlate(prefix)
    prefix = tostring(prefix or 'PABLO'):upper():sub(1, 7)
    local digits = 8 - #prefix
    local number = digits > 0 and tostring(math.random(0, math.floor(10 ^ digits) - 1)) or ''
    return prefix .. string.rep('0', digits - #number) .. number
end

local function spawnPabloCar(cfg, phase)
    local vcfg = cfg.Vehicle
    local modelName = Utils.ResolveModel(vcfg.Model, vcfg.FallbackModel)
    if not modelName then return nil end
    if modelName ~= vcfg.Model then
        Utils.Warn(('Fahrzeug "%s" ist nicht verfügbar – Pablo stellt stattdessen "%s" bereit'):format(vcfg.Model, modelName))
    end
    local c = vcfg.Coords
    RequestCollisionAtCoord(c.x, c.y, c.z)
    -- eingefroren, bis die Kollision geladen ist (sonst fällt das Auto aus der Ferne durch die Map)
    local car = Utils.SpawnVehicle(phase, modelName, c, {
        networked = true, plate = pabloPlate(vcfg.PlatePrefix), invincible = true, locked = 2, frozen = true,
    })
    if not car then return nil end
    SetEntityLoadCollisionFlag(car, true, 1)
    return { vehicle = car, model = modelName, grounded = false, blip = Utils.AddBlip(phase, car, vcfg.Blip) }
end

Einreise.Handlers.illegal_pablo = function(token, data, resumed)
    local cfg = Config.Illegal.Pablo
    local phase = 'illegal_pablo'
    local ped = PlayerPedId()
    resetUI()
    setPrompt(nil)
    Utils.CleanupPhase('illegal_plane')

    if resumed then
        Utils.FadeOut()
        local spot = Utils.Offset(cfg.Coords, cfg.Coords.w, vector3(0.0, 3.0, 0.0))
        RequestCollisionAtCoord(spot.x, spot.y, spot.z)
        Utils.Teleport(pedCoordsOnGround(spot, (cfg.Coords.w + 180.0) % 360.0, cfg.Coords.z), { loadRadius = 80.0 })
        Utils.FadeIn(Config.Start.FadeTime)
    end

    local pablo = Utils.SpawnPed(phase, cfg.Model, cfg.Coords, { frozen = true, scenario = cfg.Scenario })
    if not pablo then error('Pablo konnte nicht gespawnt werden') end
    Utils.AddBlip(phase, pablo, cfg.Blip)

    local car = spawnPabloCar(cfg, phase)
    if not car then Utils.Warn('Pablos Auto konnte nicht gespawnt werden – die Einreise endet nach der Startausrüstung') end

    local state = { items = data.pabloItems == true, key = data.pabloKey == true, busy = false }
    if state.key and car then
        SetVehicleDoorsLocked(car.vehicle, 1)
        pcall(Config.GiveVehicleKeys, car.vehicle, GetVehicleNumberPlateText(car.vehicle), 'pablo')
    end

    local function handover(line)
        local playerPed = PlayerPedId()
        TaskTurnPedToFaceEntity(playerPed, pablo, 800)
        ClearPedTasks(pablo)
        Einreise.Wait(800, token)
        Utils.PlayAnim(pablo, cfg.GiveAnim, 0, -1)
        Utils.PlayAnim(playerPed, cfg.ReceiveAnim, 48, -1)
        if line then Utils.Subtitle(line, 6000) end
        Einreise.Wait(1600, token)
        if DoesEntityExist(pablo) then TaskStartScenarioInPlace(pablo, cfg.Scenario, 0, true) end
    end

    local function collectItems()
        state.busy = true
        PlayPedAmbientSpeechNative(pablo, 'GENERIC_HI', 'SPEECH_PARAMS_FORCE')
        local response = lib.callback.await('custom_einreise:server:pabloItems', false)
        if response and response.ok then
            state.items = true
            handover(cfg.Lines.Greeting)
            if response.test then Utils.Notify('Testlauf: Es wurden keine Items vergeben.', 'inform') end
            if car then
                Einreise.Wait(2500, token)
                Utils.Subtitle(cfg.Lines.AfterItems, 6000)
            end
        elseif response and response.reason == 'already' then
            state.items = true
        elseif response and response.reason == 'full' then
            Utils.Notify('Dein Inventar ist zu voll für Pablos Startausrüstung.', 'error')
        else
            Utils.Notify('Pablo kann dir gerade nichts geben. Versuch es gleich nochmal.', 'error')
        end
        state.busy = false
    end

    local function requestKey()
        if not car or not DoesEntityExist(car.vehicle) then return end
        state.busy = true
        local response = lib.callback.await('custom_einreise:server:pabloKey', false, NetworkGetNetworkIdFromEntity(car.vehicle))
        if response and response.ok then
            state.key = true
            handover(cfg.Lines.Key)
            if DoesEntityExist(car.vehicle) then
                SetVehicleDoorsLocked(car.vehicle, 1)
                pcall(Config.GiveVehicleKeys, car.vehicle, GetVehicleNumberPlateText(car.vehicle), 'pablo')
            end
            Utils.Subtitle(cfg.Lines.Drive, 8000)
        else
            Utils.Notify('Pablo findet den Schlüssel gerade nicht. Versuch es gleich nochmal.', 'error')
        end
        state.busy = false
    end

    Utils.AddTarget(phase, pablo, {
        {
            name = 'custom_einreise_pablo_items',
            label = cfg.Target.ItemsLabel,
            icon = cfg.Target.ItemsIcon,
            distance = cfg.Target.Distance,
            canInteract = function() return not state.items and not state.busy end,
            onSelect = function() CreateThread(collectItems) end,
        },
        {
            name = 'custom_einreise_pablo_key',
            label = cfg.Target.KeyLabel,
            icon = cfg.Target.KeyIcon,
            distance = cfg.Target.Distance,
            canInteract = function() return state.items and not state.key and not state.busy and car ~= nil end,
            onSelect = function() CreateThread(requestKey) end,
        },
    })

    if not resumed then Utils.Subtitle(cfg.Lines.Arrive, 9000) end

    -- Warten, bis der Spieler mit Schlüssel einsteigt (ohne Auto: bis die Startausrüstung abgeholt ist)
    local vanished = 0
    while Einreise.IsValid(token) do
        ped = PlayerPedId()
        if car then
            local vehicle = car.vehicle
            if not DoesEntityExist(vehicle) then
                vanished = vanished + 1
                Utils.Release(phase, vehicle)
                if car.blip then Utils.Release(phase, car.blip) end
                car = vanished <= 3 and spawnPabloCar(cfg, phase) or nil
                if car and state.key then SetVehicleDoorsLocked(car.vehicle, 1) end
            else
                if not car.grounded and #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) < 150.0
                    and HasCollisionLoadedAroundEntity(vehicle) then
                    car.grounded = true
                    FreezeEntityPosition(vehicle, false)
                    SetVehicleOnGroundProperly(vehicle)
                end
                if state.key and IsPedInVehicle(ped, vehicle, false) then break end
            end
        elseif state.items and not state.busy then
            break
        end
        Wait(250)
    end
    if not Einreise.IsValid(token) then return end

    -- Einsteigen = Einreise abgeschlossen. Pablo und das Auto bleiben stehen (Auto darf der Spieler behalten).
    local extra
    if car and DoesEntityExist(car.vehicle) then
        local vehicle = car.vehicle
        Utils.Forget(phase, vehicle)
        SetEntityInvincible(vehicle, false)
        SetVehicleCanBeVisiblyDamaged(vehicle, true)
        SetVehicleEngineCanDegrade(vehicle, true)
        extra = { vehicle = NetworkGetNetworkIdFromEntity(vehicle) }
    end
    Utils.Forget(phase, pablo)

    local finished, response = Einreise.Finish(extra)
    if not finished then
        Utils.DeleteEntity(pablo)
        if extra and car then Utils.DeleteEntity(car.vehicle) end
        return
    end

    local shard = Config.Illegal.Landing.Shard
    if shard.Enabled then Utils.ShowShard(shard.Title, shard.Subtitle, shard.Duration) end
    if response and response.vehicle and EasterEgg then EasterEgg.Start(response.vehicle) end

    -- Pablo verschwindet erst, wenn der Spieler weit genug weg ist
    CreateThread(function()
        local pabloPos = Utils.ToVec3(cfg.Coords)
        local deadline = GetGameTimer() + 600000
        while DoesEntityExist(pablo) and GetGameTimer() < deadline
            and #(GetEntityCoords(PlayerPedId()) - pabloPos) < 150.0 do
            Wait(2000)
        end
        Utils.DeleteEntity(pablo)
    end)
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
