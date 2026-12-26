--[[ Freecam mit Radius-, Wand- und Interior-Schutz, Fokus, Orbit, Dolly-Zoom, Handheld. ]]

local Cam = {}
PM.Cam = Cam

local C = Config.Camera
local handle
local pos, pitch, yaw, roll, fov
local homeInteriors = {} -- hier darf die Kamera sein: draußen und dort, wo der Spieler steht
local target          -- { entity } oder { point }
local dollyK          -- konstantes Produkt aus Abstand und Bildwinkel
local orbit           -- { angle, radius, height }
local smart           -- schnellstes Objekt beim Einfrieren
local lookX, lookY = 0.0, 0.0
local gameMouse = false -- das Spiel liefert Mausbewegungen, die der NUI werden dann nicht gebraucht
local clock = 0.0
local lastSent, lastKey = 0, ''
local eye = {}        -- zuletzt tatsächlich gesetzte Kamera (auch bei Burst und Kamerafahrt)

Cam.override = nil    -- fester Blickpunkt (Burst, Kamerafahrt)

---------------------------------------------------------------------------
-- Geometrie
---------------------------------------------------------------------------

local function direction(p, y)
    local rp, ry = math.rad(p), math.rad(y)
    local c = math.cos(rp)
    return vector3(-math.sin(ry) * c, math.cos(ry) * c, math.sin(rp))
end

local function lookAt(from, to)
    local d = to - from
    return math.deg(math.atan(d.z, math.sqrt(d.x * d.x + d.y * d.y))), math.deg(math.atan(-d.x, d.y))
end
Cam.lookAt = lookAt

local function probe(from, to, flags, ignore)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore or 0, 7)
    local _, hit, coords, normal, entity = GetShapeTestResult(ray)
    return PM.truthy(hit), coords, normal, entity
end
Cam.probe = probe

local function insideRadius(p)
    local d = p - PM.anchor()
    local len = #d
    if len <= C.Radius then return p end
    return PM.anchor() + d * (C.Radius / len)
end

local function foreignInterior(p)
    if not C.BlockInteriors then return false end
    return not homeInteriors[GetInteriorAtCoords(p.x, p.y, p.z)]
end

--- Bewegt die Kamera um delta, gleitet an Wänden entlang.
local function move(delta)
    for _ = 1, 2 do
        local len = #delta
        if len < 0.0001 then return end
        local dir = delta / len
        local hit, _, normal = probe(pos, pos + dir * (len + C.WallDistance), C.CollisionFlags, PlayerPedId())
        -- Ohne Richtung der Wand steckt die Kamera schon in etwas, dann darf sie heraus.
        if not hit or #normal < 0.1 then
            local nextPos = insideRadius(pos + delta)
            if not foreignInterior(nextPos) then pos = nextPos end
            return
        end
        -- Anteil in Richtung der Wand entfernen und erneut prüfen
        local into = delta.x * normal.x + delta.y * normal.y + delta.z * normal.z
        delta = delta - normal * into
    end
end

--- Kürzt eine freie Position so, dass sie vom Ausgangspunkt aus erreichbar ist.
local function reachable(origin, wanted)
    wanted = insideRadius(wanted)
    local hit, coords = probe(origin, wanted, C.CollisionFlags, target and target.entity or PlayerPedId())
    if hit then
        local d = coords - origin
        local len = #d
        wanted = len > C.WallDistance and origin + d * ((len - C.WallDistance) / len) or origin
    end
    if foreignInterior(wanted) then return pos end
    return wanted
end

function Cam.blocked(a, b)
    return (probe(a, b, C.CollisionFlags, PlayerPedId())) or foreignInterior(b)
end

---------------------------------------------------------------------------
-- Ziel und Fokus
---------------------------------------------------------------------------

function Cam.raycast(range)
    local to = pos + direction(pitch, yaw) * range
    local hit, coords, _, entity = probe(pos, to, 1 + 2 + 4 + 8 + 16, 0)
    if not hit then return nil end
    local kind = entity and entity ~= 0 and GetEntityType(entity) or 0
    if kind == 1 or kind == 2 then return { entity = entity } end
    return { point = coords }
end

local function targetPos(t)
    t = t or target
    if not t then return nil end
    if t.entity then
        if not DoesEntityExist(t.entity) then return nil end
        if IsEntityAPed(t.entity) then return GetPedBoneCoords(t.entity, 31086, 0.0, 0.0, 0.0) end
        return GetEntityCoords(t.entity)
    end
    return t.point
end
Cam.targetPos = targetPos

local function describeTarget()
    if not target then return nil end
    if not target.entity then return 'Punkt' end
    if target.entity == PlayerPedId() then return 'Eigene Figur' end
    if IsEntityAVehicle(target.entity) then
        local label = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(target.entity)))
        return label ~= 'NULL' and label or 'Fahrzeug'
    end
    return IsPedAPlayer(target.entity) and 'Spieler' or 'Passant'
end

local function resetDerived()
    dollyK, orbit = nil, nil
    local t = targetPos()
    if t and PM.s.dolly then dollyK = math.max(#(pos - t), 0.3) * math.tan(math.rad(fov) / 2) end
end

function Cam.pickTarget(announce)
    local found = Cam.raycast(C.TargetRange)
    if not found then
        if announce then PM.notify(Config.Text.noTarget) end
        return
    end
    target = found
    PM.s.focusLock = true
    PM.s.dofDist = #(targetPos() - pos)
    resetDerived()
    PM.nui({ action = 'target', label = describeTarget() })
    PM.nui({ action = 'values', values = { focusLock = true, dofDist = PM.s.dofDist } })
end

local function ensureTarget()
    if not targetPos() then
        local ped = PlayerPedId()
        target = { entity = PM.truthy(IsPedInAnyVehicle(ped, false)) and GetVehiclePedIsIn(ped, false) or ped }
        PM.nui({ action = 'target', label = describeTarget() })
    end
    return targetPos()
end
Cam.ensureTarget = ensureTarget

---------------------------------------------------------------------------
-- Zoom und Dolly-Zoom
---------------------------------------------------------------------------

function Cam.setFov(value)
    value = PM.clamp(value, C.MinFov, C.MaxFov)
    if PM.s.dolly then
        local t = ensureTarget()
        if not dollyK then resetDerived() end
        local dist = dollyK / math.tan(math.rad(value) / 2)
        local dir = pos - t
        local wanted = t + dir / math.max(#dir, 0.01) * dist
        local got = reachable(t, wanted)
        if #(got - wanted) > 0.05 then return end -- Wand oder Radius: Zoom hier anhalten
        pos = got
    end
    fov = value
end

--- Automatischer Vertigo-Effekt.
function Cam.dollyMove(toFov, seconds)
    if not PM.s.dolly then PM.settings.dolly(true) end
    local id, from, t0 = {}, fov, PM.now()
    Cam.dollyRun = id
    CreateThread(function()
        while PM.active and Cam.dollyRun == id do
            local u = PM.clamp((PM.now() - t0) / (seconds * 1000), 0.0, 1.0)
            Cam.setFov(PM.lerp(from, toFov, u * u * (3 - 2 * u)))
            if u >= 1.0 then break end
            Wait(0)
        end
        if Cam.dollyRun == id then Cam.dollyRun = nil end
    end)
end

---------------------------------------------------------------------------
-- Bildbereiche für die NUI (Belichtungsmessung, Kennzeichen, Bewegungsrichtung)
---------------------------------------------------------------------------

local function project(p)
    local on, x, y = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
    if PM.truthy(on) then return x, y end
end

function Cam.regions()
    local from, scale = eye.pos, math.tan(math.rad(eye.fov) / 2)
    local out = { plates = PM.World.plates(from, project) }
    local t = targetPos()
    if t and PM.s.aeLock then
        local x, y = project(t)
        if x then
            local size = target.entity and IsEntityAVehicle(target.entity) and 1.6 or 0.45
            out.meter = { x = x, y = y, r = PM.clamp(size / (#(t - from) * scale) / 2, 0.02, 0.4) }
        end
    end
    if smart and DoesEntityExist(smart.entity) then
        local p0 = GetEntityCoords(smart.entity)
        local x0, y0 = project(p0)
        local x1, y1 = project(p0 + smart.velocity * 0.02)
        if x0 and x1 then
            local model = GetEntityModel(smart.entity)
            local min, max = GetModelDimensions(model)
            local r = #(max - min) / 2 / (#(p0 - from) * scale) / 2
            out.motion = { x = x0, y = y0, dx = x1 - x0, dy = y1 - y0, r = PM.clamp(r, 0.03, 1.0) }
        end
    end
    return out
end

local function telemetry()
    local t = PM.now()
    if t - lastSent < 50 then return end
    local key = ('%.2f %.2f %.2f %.1f %.1f %.1f %.1f %.1f'):format(
        eye.pos.x, eye.pos.y, eye.pos.z, eye.pitch, eye.yaw, eye.roll, eye.fov, eye.focus)
    -- Steht die Kamera, genügt ein seltener Abgleich.
    if key == lastKey and t - lastSent < 500 then return end
    lastSent, lastKey = t, key
    PM.nui({
        action = 'cam', fov = eye.fov, roll = roll, dofDist = eye.focus,
        range = #(eye.pos - PM.anchor()) / C.Radius, regions = Cam.regions(),
    })
end

---------------------------------------------------------------------------
-- Ausgabe
---------------------------------------------------------------------------

local function apply(p, rx, ry, rz, f, focus)
    eye.pos, eye.pitch, eye.yaw, eye.roll, eye.fov, eye.focus = p, rx, rz, ry, f, focus
    SetCamCoord(handle, p.x, p.y, p.z)
    SetCamRot(handle, rx, ry, rz, 2)
    SetCamFov(handle, f)

    if PM.s.dof then
        -- Je stärker der Effekt, desto schmaler der scharfe Bereich.
        local band = 0.12 + focus * 0.45 * (1.0 - PM.s.dofStrength)
        SetCamUseShallowDofMode(handle, true)
        SetCamNearDof(handle, math.max(0.05, focus - band))
        SetCamFarDof(handle, focus + band)
        SetCamDofStrength(handle, 0.35 + PM.s.dofStrength * 0.65)
        SetUseHiDof()
    else
        SetCamUseShallowDofMode(handle, false)
        SetCamDofStrength(handle, 0.0)
    end
end

--- Handheld: überlagerte Sinuswellen statt ShakeCam, das bei angehaltener Zeit stillsteht.
local function handheld()
    if not PM.s.shake then return 0.0, 0.0, 0.0 end
    local a, t = PM.s.shakeAmt * PM.clamp(fov / 50, 0.25, 1.2), clock
    return a * (0.55 * math.sin(t * 1.5) + 0.25 * math.sin(t * 3.7 + 1.3) + 0.10 * math.sin(t * 8.1)),
           a * (0.30 * math.sin(t * 0.9 + 0.6)),
           a * (0.45 * math.sin(t * 1.1 + 2.1) + 0.25 * math.sin(t * 2.9) + 0.10 * math.sin(t * 7.3 + 0.4))
end

function Cam.view() return { pos = pos, pitch = pitch, yaw = yaw, roll = roll, fov = fov, focus = PM.s.dofDist } end

function Cam.eyePos() return eye.pos or pos end

function Cam.setView(v) pos, pitch, yaw, roll, fov = v.pos, v.pitch, v.yaw, v.roll, v.fov end

local function updateOrbit(dt)
    local t = ensureTarget()
    if not orbit then
        local d = pos - t
        orbit = { angle = math.atan(d.y, d.x), radius = math.max(math.sqrt(d.x * d.x + d.y * d.y), 0.8), height = d.z }
    end
    local side = (PM.down('right') and 1 or 0) - (PM.down('left') and 1 or 0)
    local speed = side ~= 0 and side * 45.0 or PM.s.orbitSpeed
    orbit.angle = orbit.angle + math.rad(speed) * dt
    orbit.radius = PM.clamp(orbit.radius + ((PM.down('back') and 1 or 0) - (PM.down('forward') and 1 or 0)) * 2.0 * dt, 0.8, C.Radius)
    orbit.height = PM.clamp(orbit.height + ((PM.down('up') and 1 or 0) - ((PM.down('down') or PM.down('downAlt')) and 1 or 0)) * 1.5 * dt, -2.0, C.Radius * 0.7)
    pos = reachable(t, t + vector3(math.cos(orbit.angle) * orbit.radius, math.sin(orbit.angle) * orbit.radius, orbit.height))
    pitch, yaw = lookAt(pos, t)
end

local function updateFree(dt)
    local mx, my = lookX, lookY
    lookX, lookY = 0.0, 0.0
    if not PM.cursor then
        local gx, gy = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)
        if (gx ~= 0.0 or gy ~= 0.0) and PM.truthy(IsUsingKeyboard(0)) then gameMouse = true end
        if gameMouse then mx, my = gx * C.MouseSpeed, gy * C.MouseSpeed end
    end
    local zoomFactor = PM.clamp(fov / 50, 0.15, 1.3)
    yaw = (yaw - mx * zoomFactor) % 360.0
    pitch = PM.clamp(pitch - my * zoomFactor, -89.0, 89.0)

    local fwd, ry = direction(pitch, yaw), math.rad(yaw)
    local right = vector3(math.cos(ry), math.sin(ry), 0.0)
    local delta = vector3(0.0, 0.0, 0.0)
    if PM.down('forward') then delta = delta + fwd end
    if PM.down('back') then delta = delta - fwd end
    if PM.down('right') then delta = delta + right end
    if PM.down('left') then delta = delta - right end
    if PM.down('up') or (Config.SpaceAction == 'up' and PM.down('space')) then delta = delta + vector3(0.0, 0.0, 1.0) end
    if PM.down('down') or PM.down('downAlt') then delta = delta - vector3(0.0, 0.0, 1.0) end

    local len = #delta
    if len > 0.001 then
        local speed = C.Speed * PM.s.camSpeed * (PM.down('fast') and C.FastFactor or 1.0)
        move(delta / len * speed * dt)
        if PM.s.dolly then dollyK = nil end
    end
end

function Cam.update(dt)
    if not handle then return end
    clock = clock + dt

    local o = Cam.override
    if o then
        local sx, sy, sz = 0.0, 0.0, 0.0
        if o.moving then sx, sy, sz = handheld() end
        local t = o.moving and PM.s.focusLock and targetPos()
        apply(o.pos, o.pitch + sx, o.roll + sy, o.yaw + sz, o.fov, t and #(t - o.pos) or o.focus)
        telemetry()
        return
    end

    if not PM.capturing then
        if PM.s.orbit then updateOrbit(dt) else updateFree(dt) end

        local r = (PM.down('rollR') and 1 or 0) - (PM.down('rollL') and 1 or 0)
        if r ~= 0 then roll = PM.clamp(roll + r * 25.0 * dt, -180.0, 180.0) end
    end

    if PM.s.focusLock then
        local t = targetPos()
        if t then
            PM.s.dofDist = #(t - pos)
        else
            target, PM.s.focusLock = nil, false
            PM.nui({ action = 'target', label = nil })
            PM.nui({ action = 'values', values = { focusLock = false } })
        end
    end

    local sx, sy, sz = handheld()
    apply(pos, pitch + sx, roll + sy, yaw + sz, fov, PM.s.dofDist)
    telemetry()
end

---------------------------------------------------------------------------
-- Burst: Weitwinkel, Detail, Seitansicht
---------------------------------------------------------------------------

function Cam.burstViews()
    local hit = not targetPos() and Cam.raycast(12.0) or nil
    local center = targetPos() or (hit and targetPos(hit)) or (pos + direction(pitch, yaw) * 4.0)
    local function view(p, f, r)
        local x, z = lookAt(p, center)
        return { pos = p, pitch = x, yaw = z, roll = r or 0.0, fov = PM.clamp(f, C.MinFov, C.MaxFov), focus = #(center - p) }
    end

    local back = pos - center
    local flat = math.rad(50)
    local side = vector3(back.x * math.cos(flat) - back.y * math.sin(flat), back.x * math.sin(flat) + back.y * math.cos(flat), back.z)
    return {
        view(reachable(center, center + back * 1.35), math.max(fov * 1.4, 60.0), roll),
        view(reachable(center, center + back * 0.65), fov * 0.55, roll),
        view(reachable(center, center + side), fov),
    }
end

---------------------------------------------------------------------------
-- Start und Ende
---------------------------------------------------------------------------

function Cam.start(smartInfo)
    local ped = PlayerPedId()
    local rot = GetGameplayCamRot(2)
    target, dollyK, orbit, Cam.override, Cam.dollyRun = nil, nil, nil, nil, nil
    smart, clock, lastKey, lastSent = smartInfo, 0.0, '', 0

    pos = insideRadius(GetGameplayCamCoord())
    -- Der Bereich eines MLO reicht oft über seine Wände hinaus. Dann gilt der Spieler als draußen,
    -- seine Position aber als drinnen. Beides zählt, sonst ließe sich die Kamera nicht bewegen.
    local a = PM.anchor()
    homeInteriors = {
        [0] = true, [GetInteriorFromEntity(ped)] = true,
        [GetInteriorAtCoords(a.x, a.y, a.z)] = true, [GetInteriorAtCoords(pos.x, pos.y, pos.z)] = true,
    }
    pitch, yaw, roll = rot.x, rot.z, 0.0
    fov = PM.clamp(GetGameplayCamFov(), C.MinFov, C.MaxFov)
    PM.s.fov, PM.s.roll = fov, roll
    PM.s.dofDist = #(PM.anchor() - pos)

    handle = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, pitch, roll, yaw, fov, true, 2)
    SetCamMotionBlurStrength(handle, 0.0) -- kein Motion-Blur der Engine
    SetCamAffectsAiming(handle, false)     -- sonst zielt die eigene Figur dorthin, wo die Fotokamera hinschaut
    SetCamActive(handle, true)
    RenderScriptCams(true, false, 0, true, false)
end

function Cam.reset()
    Cam.override, Cam.dollyRun = nil, nil
    if not handle then return end
    RenderScriptCams(false, false, 0, true, false)
    SetCamActive(handle, false)
    DestroyCam(handle, false)
    handle, target, orbit, dollyK, smart = nil, nil, nil, nil, nil
end

---------------------------------------------------------------------------
-- Einstellungen
---------------------------------------------------------------------------

PM.settings.fov = function(v) Cam.setFov(v + 0.0) end
PM.settings.roll = function(v) roll = PM.clamp(v + 0.0, -180.0, 180.0) end

PM.settings.focusLock = function(on)
    PM.s.focusLock = on
    if on then
        ensureTarget()
    end
end

PM.settings.aeLock = function(on)
    PM.s.aeLock = on
    if on then ensureTarget() end
    lastKey = ''
end

PM.settings.dofDist = function(v)
    PM.s.dofDist, PM.s.focusLock = v + 0.0, false
    PM.nui({ action = 'values', values = { focusLock = false } })
end

PM.settings.dolly = function(on)
    PM.s.dolly = on
    if on then
        ensureTarget()
        PM.s.orbit = false
        pitch, yaw = lookAt(pos, targetPos())
        PM.nui({ action = 'values', values = { orbit = false, dolly = true } })
    end
    resetDerived()
end

PM.settings.orbit = function(on)
    PM.s.orbit, orbit = on, nil
    if on then
        PM.s.dolly = false
        ensureTarget()
        PM.nui({ action = 'values', values = { dolly = false } })
    end
end

PM.actions.look = function(a)
    if a.free and (gameMouse or PM.cursor) then return end
    lookX = lookX + PM.clamp(tonumber(a.dx) or 0.0, -200.0, 200.0) * 0.12
    lookY = lookY + PM.clamp(tonumber(a.dy) or 0.0, -200.0, 200.0) * 0.12
end
PM.actions.zoom = function(a)
    if PM.capturing or PM.Keys.busy then return end
    Cam.setFov(fov + (a.dir > 0 and 1 or -1) * math.max(fov * 0.06, 0.5))
end
PM.actions.pickTarget = function() Cam.pickTarget(true) end
PM.actions.targetSelf = function()
    target = nil
    ensureTarget()
    PM.s.focusLock = true
    resetDerived()
    PM.nui({ action = 'values', values = { focusLock = true } })
end
PM.actions.clearTarget = function()
    target, PM.s.focusLock = nil, false
    resetDerived()
    PM.nui({ action = 'target', label = nil })
    PM.nui({ action = 'values', values = { focusLock = false } })
end
PM.actions.level = function() roll = 0.0 end
PM.actions.vertigo = function(a)
    Cam.dollyMove(PM.clamp(tonumber(a.fov) or 70.0, C.MinFov, C.MaxFov), PM.clamp(tonumber(a.seconds) or 4.0, 1.0, 20.0))
end
