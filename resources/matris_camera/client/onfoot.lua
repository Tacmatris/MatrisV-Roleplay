-- Schulterkamera: gezielt wird weiter mit der GTA-Kamera, unsere schaut auf deren Zielpunkt
local U = MCam.util
local Foot = {}
MCam.foot = Foot

local HEAD, PELVIS = 31086, 11816
local SOLID, NO_VEHICLES = 1 | 2 | 16, 1 | 16
local cfg = Config.OnFoot

local recoil = {}
for name, strength in pairs(Config.Recoil) do recoil[GetHashKey(name) & 0xFFFFFFFF] = strength end

local s
local kickBack = U.spring(260.0, 24.0, 0.25)
local kickRoll = U.spring(220.0, 16.0, 3.0)
local dip = U.spring(120.0, 15.0, 0.35)

function Foot.reset()
    s = nil
    kickBack:reset() kickRoll:reset() dip:reset()
end

local function drawReticle(blocked)
    HideHudComponentThisFrame(14)
    local aspect = GetAspectRatio(false)
    local h = 0.0042
    if blocked then
        DrawRect(0.5, 0.5, h * 3.0 / aspect, h * 0.7, 220, 60, 50, 230)
    else
        DrawRect(0.5, 0.5, h * 1.5 / aspect, h * 1.5, 0, 0, 0, 120)
        DrawRect(0.5, 0.5, h / aspect, h, 255, 255, 255, 230)
    end
end

function Foot.update(ctx, dt)
    local ped, settings = ctx.ped, MCam.settings
    local ragdoll = IsPedRagdoll(ped)
    local base = ragdoll and GetPedBoneCoords(ped, PELVIS, 0.0, 0.0, 0.0) or ctx.pos
    local rot = GetGameplayCamRot(2)
    local view = cfg.views[math.min(ctx.view, 3)]

    if not s or #(base - s.pivot) > 4.0 then
        s = { pivot = base, head = 0.6, aim = 0.0, back = view.back, side = view.side * settings.side,
              fov = cfg.fov, sideFree = 1.0, backFree = 1.0, hitDist = 10.0, air = 0.0, fall = 0.0 }
    end

    -- Drehpunkt mit leichtem Nachlauf
    local px, py = U.damp(s.pivot.x, base.x, cfg.follow, dt), U.damp(s.pivot.y, base.y, cfg.follow, dt)
    local pivot = vector3(px, py, U.damp(s.pivot.z, base.z, cfg.follow * 0.7, dt))
    local lag = pivot - base
    if #lag > cfg.maxLag then pivot = base + lag * (cfg.maxLag / #lag) end
    s.pivot = pivot

    -- Kopfhöhe, damit Ducken und Hinlegen passen
    local head = ragdoll and 0.35 or U.clamp(GetPedBoneCoords(ped, HEAD, 0.0, 0.0, 0.0).z - base.z, -0.6, 0.75)
    s.head = U.damp(s.head, head, 7.0, dt)

    -- Sprung und Landung
    if IsEntityInAir(ped) then
        s.air = s.air + dt
        s.fall = math.max(s.fall, -GetEntityVelocity(ped).z)
    elseif s.air > 0.0 then
        if s.air > 0.25 then dip:kick(-U.clamp(s.fall * 0.35, 0.4, 3.5)) end
        s.air, s.fall = 0.0, 0.0
    end

    s.aim = U.damp(s.aim, ctx.aiming and 1.0 or 0.0, 13.0, dt)

    if ctx.armed and IsPedShooting(ped) then
        local power = recoil[GetWeapontypeGroup(GetSelectedPedWeapon(ped)) & 0xFFFFFFFF]
        if power then
            kickBack:kick(power)
            kickRoll:kick((math.random() - 0.5) * power * 28.0)
        end
    end

    local scale = settings.values.distance * (ctx.interior and cfg.indoorFactor or 1.0)
    local back = U.lerp(view.back * scale, cfg.aim.back, s.aim)
    local side = U.lerp(view.side, cfg.aim.side, s.aim) * settings.side
    local fov = U.lerp(cfg.fov + settings.values.fov + (IsPedSprinting(ped) and cfg.sprintFov or 0.0), cfg.aim.fov, s.aim)
    s.back, s.side = U.damp(s.back, back, 9.0, dt), U.damp(s.side, side, 9.0, dt)
    s.fov = U.damp(s.fov, fov, 9.0, dt)

    -- Erst zur Schulter, dann nach hinten. Hinein sofort, hinaus langsam.
    local flags = ctx.entering and NO_VEHICLES or SOLID
    local top = pivot + vector3(0.0, 0.0, s.head * 0.92 + dip:step(dt))
    local shoulder = top + U.right(rot.z) * s.side
    local free = U.sweep(top, shoulder, 0.16, flags, ped, ped)
    s.sideFree = free < s.sideFree and free or U.damp(s.sideFree, free, 6.0, dt)
    shoulder = top + (shoulder - top) * s.sideFree

    local target = shoulder - U.forward(rot.x, rot.z) * (s.back + kickBack:step(dt))
    free = U.sweep(shoulder, target, 0.18, flags, ped, ped)
    s.backFree = free < s.backFree and free or U.damp(s.backFree, free, 5.0, dt)
    local pos = shoulder + (target - shoulder) * s.backFree

    local pitch, yaw = rot.x, rot.z
    if s.aim > 0.01 then
        -- Punkt, den die GTA-Kamera anvisiert. Der Strahl beginnt erst auf Höhe der Figur.
        local dir = U.forward(rot.x, rot.z)
        local origin = GetGameplayCamCoord()
        local start = math.max(0.0, U.dot(top - origin, dir))
        local from = origin + dir * start
        local hit = U.ray(from, from + dir * 250.0, 1 | 2 | 4 | 8 | 16, ped)
        local dist = hit and math.max(#(hit - from), 1.5) or 250.0
        -- Kehrwert glätten: Sprünge in der Ferne fallen kaum auf, nah wird schnell nachgeführt
        s.hitDist = 1.0 / U.damp(1.0 / s.hitDist, 1.0 / dist, 28.0, dt)
        local point = from + dir * s.hitDist
        local ap, ay = U.lookAt(pos, point)
        pitch = pitch + (ap - pitch) * s.aim
        yaw = yaw + U.wrap(ay - yaw) * s.aim

        if ctx.aiming and cfg.reticle and s.aim > 0.6 then
            local real = from + dir * dist
            local block = U.ray(top, real, 1 | 2 | 16, ped)
            drawReticle(block ~= nil and #(block - real) > 0.8)
        end
    end

    return { entity = ped, pos = pos, pitch = pitch, roll = kickRoll:step(dt), yaw = yaw, fov = s.fov }
end
