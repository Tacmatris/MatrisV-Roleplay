--[[ Zeitstopp. 'full' hält die Spielzeit an, 'live' lässt sie laufen,
     'only'/'except' frieren gezielt einzelne Entities ein (nur Staff). ]]

local Freeze = { selection = {} }
PM.Freeze = Freeze

local held = {}        -- [entity] = { vel, rot, pos, turn, foreign, ped, networked }
local inputs = {}      -- [control] = Lenkung und Zielen beim Einfrieren
local pose             -- festgehaltene Haltung der eigenen Figur
local mode = 'live'
local nextScan = 0
local stepping = false

local function isFrozen(entity)
    local ok, frozen = pcall(IsEntityPositionFrozen, entity)
    return ok and PM.truthy(frozen)
end

--- Hält Emotes und andere abgespielte Animationen an, ohne ihren Namen zu kennen.
local function setAnimRate(ped, rate)
    for priority = 0, 2 do
        SetAnimRate(ped, rate, priority, false)
        SetAnimRate(ped, rate, priority, true)
    end
end

--- Punkt, auf den der Spieler gerade schaut.
local function aimPoint(ped)
    local from, rot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local p, y = math.rad(rot.x), math.rad(rot.z)
    local dir = vector3(-math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p))
    local start = from + dir * (#(GetEntityCoords(ped) - from) + 1.0) -- nichts zwischen Kamera und Figur treffen
    local far = start + dir * 100.0
    local hit, coords = PM.Cam.probe(start, far, 1 + 2 + 4 + 8 + 16, ped)
    if hit and #(coords - start) > 2.0 then return coords end
    return far
end

--- Hält den Kopf in seiner Blickrichtung, sonst folgt er der Kamera.
local function lookAhead(ped)
    local point = aimPoint(ped)
    TaskLookAtCoord(ped, point.x, point.y, point.z, -1, 2048, 3)
end

--- Hält die Haltung der eigenen Figur fest. Ohne das würde sie nach dem Sperren der Tasten
--- die Waffe senken oder stehen bleiben. Beim Zielen bekommt sie bewusst keine neue Aufgabe:
--- Schon der Wechsel wäre als langsame Bewegung sichtbar. Stattdessen bleibt die Zieltaste
--- aus Sicht des Spiels gedrückt, und die Fotokamera hat keinen Einfluss auf das Zielen
--- (SetCamAffectsAiming in cam.lua).
local function lockPose()
    local ped, player = PlayerPedId(), PlayerId()
    pose = {
        ped = ped, heading = GetEntityHeading(ped),
        camHeading = GetGameplayCamRelativeHeading() + 0.0, camPitch = GetGameplayCamRelativePitch() + 0.0,
        camRot = GetGameplayCamRot(2),
    }
    inputs = {}

    if PM.truthy(IsPedInAnyVehicle(ped, false)) then
        pose.vehicle = true
        for _, control in ipairs({ 59, 60 }) do -- Lenken, Neigen
            local value = GetControlNormal(0, control)
            if math.abs(value) > 0.05 then inputs[control] = value + 0.0 end
        end
        if PM.truthy(IsPedDoingDriveby(ped)) then
            inputs[68] = 1.0 -- Zielen im Fahrzeug
        else
            lookAhead(ped)
        end
        return
    end

    local armed = GetSelectedPedWeapon(ped) ~= GetHashKey('WEAPON_UNARMED')
    if armed and (PM.truthy(IsPlayerFreeAiming(player)) or PM.truthy(IsPedShooting(ped))) then
        inputs[25], pose.aiming = 1.0, true
        SetPlayerForcedAim(player, true)
        return
    end
    lookAhead(ped)

    -- In der Luft, im Wasser oder in Deckung würde eine neue Aufgabe die Haltung zerstören.
    for _, busy in ipairs({ IsPedRagdoll, IsPedJumping, IsPedFalling, IsPedClimbing, IsPedVaulting, IsPedSwimming }) do
        if PM.truthy(busy(ped)) then return end
    end
    if PM.truthy(IsPedInCover(ped, false)) then return end

    local speed = PM.truthy(IsPedSprinting(ped)) and 3.0 or PM.truthy(IsPedRunning(ped)) and 2.0
        or PM.truthy(IsPedWalking(ped)) and 1.0 or nil
    if speed then
        pose.task = true
        local h = math.rad(pose.heading)
        local to = GetEntityCoords(ped) + vector3(-math.sin(h), math.cos(h), 0.0) * 200.0
        TaskGoStraightToCoord(ped, to.x, to.y, to.z, speed, -1, pose.heading, 0.0)
    end
end

--- Läuft jeden Frame, nachdem alle Tasten gesperrt wurden.
function Freeze.holdPose()
    if not pose then return end
    for control, value in pairs(inputs) do
        EnableControlAction(0, control, true)
        SetControlNormal(0, control, value)
    end
    DisablePlayerFiring(PlayerId(), true)
    -- Auch die Spielkamera steht still, sonst dreht die Figur Kopf und Körper mit.
    -- Nur bei Abweichung eingreifen, damit das Zielen selbst ungestört bleibt.
    local now, was = GetGameplayCamRot(2), pose.camRot
    if math.abs(now.x - was.x) > 0.05 or math.abs((now.z - was.z + 180.0) % 360.0 - 180.0) > 0.05 then
        SetGameplayCamRelativeHeading(pose.camHeading)
        SetGameplayCamRelativePitch(pose.camPitch, 1.0)
    end
    if not pose.vehicle and DoesEntityExist(pose.ped) then
        local off = (GetEntityHeading(pose.ped) - pose.heading + 180.0) % 360.0 - 180.0
        if math.abs(off) > 0.05 then SetEntityHeading(pose.ped, pose.heading) end
    end
end

local function unlockPose()
    local old = pose
    pose, inputs = nil, {}
    if old and old.aiming then SetPlayerForcedAim(PlayerId(), false) end
    if not old or not DoesEntityExist(old.ped) then return end
    TaskClearLookAt(old.ped)
    if old.task then ClearPedTasks(old.ped) end
end

local function hold(entity)
    if held[entity] or not DoesEntityExist(entity) or PM.truthy(IsEntityAttached(entity)) then return end
    local isPed = PM.truthy(IsEntityAPed(entity))
    if isPed and PM.truthy(IsPedInAnyVehicle(entity, true)) then return end
    held[entity] = {
        vel = GetEntityVelocity(entity),
        rot = GetEntityRotationVelocity(entity),
        foreign = isFrozen(entity), -- war schon vorher eingefroren, darf so bleiben
        ped = isPed,
        pos = GetEntityCoords(entity),
        turn = GetEntityRotation(entity, 2),
        networked = PM.truthy(NetworkGetEntityIsNetworked(entity)),
    }
    if isPed then setAnimRate(entity, 0.0) end
    FreezeEntityPosition(entity, true)
end

--- Andere Spieler bewegen ihre Figuren und Fahrzeuge weiter, der Server schickt laufend neue
--- Positionen. Lokal werden sie deshalb an die Stelle beim Einfrieren zurückgesetzt.
local function pin(entity, data)
    if not data.networked or PM.truthy(NetworkHasControlOfEntity(entity)) then return end
    local p, r = data.pos, data.turn
    if #(GetEntityCoords(entity) - p) < 0.01 and #(GetEntityRotation(entity, 2) - r) < 0.2 then return end
    SetEntityCoordsNoOffset(entity, p.x, p.y, p.z, true, true, false)
    if data.ped then
        SetEntityHeading(entity, r.z)
    else
        SetEntityRotation(entity, r.x, r.y, r.z, 2, true)
    end
end

local function release(entity)
    local data = held[entity]
    held[entity] = nil
    if not data or not DoesEntityExist(entity) then return end
    if data.ped then
        setAnimRate(entity, 1.0)
        SetPedMoveRateOverride(entity, 1.0)
    end
    if data.foreign then return end
    FreezeEntityPosition(entity, false)
    if not NetworkGetEntityIsNetworked(entity) or NetworkHasControlOfEntity(entity) then
        SetEntityVelocity(entity, data.vel.x, data.vel.y, data.vel.z)
        SetEntityAngularVelocity(entity, data.rot.x, data.rot.y, data.rot.z)
    end
end

local function ownEntity()
    local ped = PlayerPedId()
    if PM.truthy(IsPedInAnyVehicle(ped, false)) then return GetVehiclePedIsIn(ped, false) end
    return ped
end

local function eachNearby(radius, fn)
    local origin = PM.anchor()
    for _, pool in ipairs({ 'CVehicle', 'CPed', 'CObject' }) do
        for _, entity in ipairs(GetGamePool(pool)) do
            if #(GetEntityCoords(entity) - origin) <= radius then fn(entity, pool) end
        end
    end
end

local function holdNearby(skipSelected)
    eachNearby(Config.Freeze.HoldRadius, function(entity, pool)
        if skipSelected and Freeze.selection[entity] then return end
        -- Objekte in Ruhe bewegen sich nicht. Sobald eines anfängt, hält es der nächste Durchlauf fest.
        if pool == 'CObject' and not held[entity] and GetEntitySpeed(entity) < 0.02
            and #GetEntityRotationVelocity(entity) < 0.02 then return end
        if held[entity] and held[entity].ped then setAnimRate(entity, 0.0) end -- inzwischen gestartete Emotes
        hold(entity)
    end)
end

--- Wind bewegt Bäume, Fahnen und Kleidung. -1 überlässt ihn wieder dem Wetter.
local function setStopped(on)
    SetTimeScale(on and Config.Freeze.TimeScale or 1.0)
    SetWind(on and 0.0 or -1.0)
end

function Freeze.resetTime() setStopped(false) end

function Freeze.releaseAll()
    unlockPose()
    for entity in pairs(held) do release(entity) end
    held = {}
    Freeze.selection = {}
    mode, stepping, nextScan = 'live', false, 0
end

local function releaseExceptOwn()
    local own = ownEntity()
    for entity in pairs(held) do
        if entity ~= own then release(entity) end
    end
end

function Freeze.apply(newMode)
    mode = newMode
    PM.s.freeze = newMode
    releaseExceptOwn()
    hold(ownEntity())

    if newMode == 'full' then
        if Config.Freeze.HoldEntities then holdNearby(false) end
        setStopped(true)
    else
        setStopped(false)
        if newMode == 'only' then
            for entity in pairs(Freeze.selection) do hold(entity) end
        elseif newMode == 'except' then
            holdNearby(true)
        end
    end
    PM.nui({ action = 'values', values = { freeze = newMode } })
end

function Freeze.isStopped() return mode == 'full' and not stepping end

--- Startet den Zeitstopp und liefert das schnellste Objekt für den Smart-Blur.
function Freeze.start()
    held, Freeze.selection = {}, {}
    lockPose()
    local fastest, topSpeed = nil, 0.0
    eachNearby(Config.SmartBlur.Radius, function(entity)
        local speed = GetEntitySpeed(entity) * 3.6
        if speed > topSpeed then fastest, topSpeed = entity, speed end
    end)
    local smart
    if fastest and topSpeed >= Config.SmartBlur.MinSpeed then
        local cfg = Config.SmartBlur
        smart = {
            entity = fastest, speed = topSpeed, velocity = GetEntityVelocity(fastest),
            amount = PM.clamp((topSpeed - cfg.MinSpeed) / (cfg.MaxSpeed - cfg.MinSpeed), 0.0, 1.0) * 0.6 + 0.15,
        }
    end
    Freeze.apply('full')
    return smart
end

function Freeze.update()
    -- Lauf- und Gehbewegung anhalten. Die Engine setzt den Wert jeden Frame zurück.
    for entity, data in pairs(held) do
        if not DoesEntityExist(entity) then
            held[entity] = nil
        else
            if data.ped then SetPedMoveRateOverride(entity, 0.0) end
            pin(entity, data)
        end
    end
    if stepping then return end
    if mode == 'full' then
        SetTimeScale(Config.Freeze.TimeScale) -- andere Scripts könnten den Wert überschreiben
    end
    -- Auch festhalten, was erst jetzt ins Bild kommt oder sich zu bewegen beginnt.
    if (mode == 'except' or mode == 'full' and Config.Freeze.HoldEntities) and PM.now() > nextScan then
        nextScan = PM.now() + 250
        holdNearby(mode == 'except')
    end

    if not PM.capturing and not PM.hidden then
        for entity in pairs(Freeze.selection) do
            if DoesEntityExist(entity) then
                local pos = GetEntityCoords(entity)
                local _, max = GetModelDimensions(GetEntityModel(entity))
                DrawMarker(0, pos.x, pos.y, pos.z + max.z + 0.35, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    0.2, 0.2, 0.2, 242, 184, 75, 200, false, true, 2, false, nil, nil, false)
            else
                Freeze.selection[entity] = nil
            end
        end
    end
end

--- Lässt die Welt für einen kurzen Moment weiterlaufen.
--- keepHeld: Positionen bleiben fest, nur Animationen und Effekte laufen weiter.
function Freeze.step(ms, keepHeld)
    if mode ~= 'full' or stepping then return end
    stepping = true
    CreateThread(function()
        if not keepHeld then releaseExceptOwn() end
        SetTimeScale(1.0)
        PM.sleep(ms or Config.Freeze.StepMs)
        stepping = false
        if PM.active and mode == 'full' then Freeze.apply('full') end
    end)
end

function Freeze.toggleSelection()
    if not PM.staff then return end
    local target = PM.Cam.raycast(Config.Camera.TargetRange)
    local entity = target and target.entity
    if not entity or entity == ownEntity() then return PM.notify(Config.Text.noTarget) end
    Freeze.selection[entity] = not Freeze.selection[entity] or nil

    if mode == 'only' or mode == 'except' then
        local shouldHold = (mode == 'only') == (Freeze.selection[entity] == true)
        if shouldHold then hold(entity) else release(entity) end
    end
    local count = 0
    for _ in pairs(Freeze.selection) do count = count + 1 end
    PM.nui({ action = 'selection', count = count })
end

PM.settings.freeze = function(value)
    if value == 'full' then return Freeze.apply('full') end
    if value == 'live' and PM.liveAllowed() then return Freeze.apply('live') end
    if (value == 'only' or value == 'except') and PM.staff then return Freeze.apply(value) end
    PM.notify(Config.Text.noPerm)
    PM.nui({ action = 'values', values = { freeze = mode } })
end

PM.actions.step = function() Freeze.step() end
PM.actions.clearSelection = function()
    Freeze.selection = {}
    if mode ~= 'full' then Freeze.apply(mode) end
    PM.nui({ action = 'selection', count = 0 })
end
