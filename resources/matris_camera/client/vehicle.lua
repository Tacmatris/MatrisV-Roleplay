-- Verfolgerkamera: Abstand nach Fahrzeuggröße, folgt Drifts, Mausblick mit Rückkehr hinters Auto
local U = MCam.util
local Drive = {}
MCam.drive = Drive

local cfg = Config.Vehicle
local s

function Drive.reset()
    s = nil
    MCam.effects.reset()
end

local function headingOf(v) return math.deg(math.atan(-v.x, v.y)) end

function Drive.update(ctx, dt)
    local veh, settings = ctx.vehicle, MCam.settings.values
    local pos = GetEntityCoords(veh)
    local vel, fwd = GetEntityVelocity(veh), GetEntityForwardVector(veh)
    local speed, along = #vel, U.dot(vel, fwd)

    if not s or s.veh ~= veh or #(pos - s.pos) > 25.0 then
        local lo, hi = GetModelDimensions(GetEntityModel(veh))
        s = { veh = veh, lo = lo, hi = hi, yaw = headingOf(fwd), slope = 0.0, z = pos.z, look = 0.0, tilt = 0.0,
              idle = 99.0, along = along, accel = 0.0, gap = cfg.gaps[math.min(ctx.view, 3)], free = 1.0, fast = 0.0 }
        MCam.effects.reset()
    end
    s.pos = pos

    -- Blickrichtung: Fahrzeug, im Drift anteilig die Bewegungsrichtung
    local air = IsEntityInAir(veh)
    if math.abs(fwd.z) < 0.9 then
        local target = headingOf(fwd)
        local flat = math.sqrt(vel.x * vel.x + vel.y * vel.y)
        if air and flat > 5.0 then
            target = headingOf(vel)
        elseif along > 2.0 and flat > 3.0 then
            local slip = U.clamp(U.wrap(headingOf(vel) - target), -45.0, 45.0)
            target = target + slip * cfg.drift * U.clamp((flat - 3.0) / 7.0, 0.0, 1.0)
        end
        s.yaw = U.dampAngle(s.yaw, target, U.lerp(3.6, 7.0, U.clamp(speed / 35.0, 0.0, 1.0)), dt)
    end
    local slope = air and 0.0 or math.deg(math.asin(U.clamp(fwd.z, -1.0, 1.0))) * 0.65
    s.slope = U.damp(s.slope, slope, 3.0, dt)

    -- Umsehen
    local dx, dy = 0.0, 0.0
    if not ctx.busyInput then dx, dy = ctx.look(dt) end
    if math.abs(dx) + math.abs(dy) > 0.02 then
        s.idle = 0.0
        s.look = U.wrap(s.look + dx)
        s.tilt = U.clamp(s.tilt + dy, -50.0, 32.0)
    else
        s.idle = s.idle + dt
        if s.idle > cfg.recenter and speed > 4.0 then
            s.look, s.tilt = U.dampAngle(s.look, 0.0, 3.2, dt), U.damp(s.tilt, 0.0, 3.2, dt)
        end
    end

    -- Beschleunigung zieht die Kamera etwas nach hinten, Bremsen schiebt sie heran
    local accel = dt > 0.0 and U.clamp((along - s.along) / dt, -25.0, 25.0) or 0.0
    s.along = along
    s.accel = U.damp(s.accel, accel, 3.0, dt)
    s.fast = U.damp(s.fast, U.clamp(speed / cfg.topSpeed, 0.0, 1.0), 2.5, dt)

    local gap = cfg.gaps[math.min(ctx.view, 3)] * settings.distance
    local hasTrailer, trailer = GetVehicleTrailerVehicle(veh)
    if (hasTrailer == true or hasTrailer == 1) and trailer and trailer ~= 0 then
        local lo, hi = GetModelDimensions(GetEntityModel(trailer))
        gap = gap + (hi.y - lo.y) * 0.85
    end
    s.gap = U.damp(s.gap, gap, 4.0, dt)

    local level = Config.EffectLevels[settings.effects] or 0.0
    local fx = level > 0.0 and MCam.effects.update(ctx, dt, level, speed) or nil

    s.z = U.clamp(U.damp(s.z, pos.z, 13.0, dt), pos.z - 0.35, pos.z + 0.35)
    local height = s.hi.z - s.lo.z
    local focus = vector3(pos.x, pos.y, s.z + math.max(s.hi.z * 0.75, 0.5) + 0.12 + height * 0.12)
    local yaw = s.yaw + s.look + (ctx.lookBehind and 180.0 or 0.0)
    local pitch = U.clamp(cfg.pitch + s.slope + s.tilt, -65.0, 38.0)
    local dist = (s.hi.y - s.lo.y) * 0.5 + s.gap + U.clamp(s.accel * 0.045, -0.5, 0.6) + s.fast * 0.5 + (fx and fx.push or 0.0)

    local target = focus - U.forward(pitch, yaw) * dist
    local free = U.sweep(focus, target, 0.25, 1 | 16, veh, ctx.ped)
    s.free = free < s.free and free or U.damp(s.free, free, 3.5, dt)
    local cam = focus + (target - focus) * s.free

    local pose = { entity = veh, pos = cam, pitch = pitch, yaw = yaw, roll = 0.0, near = 0.15,
                   fov = cfg.fov + settings.fov + s.fast * s.fast * cfg.speedFov }
    if fx then
        pose.pitch, pose.yaw, pose.roll = pitch + fx.pitch, yaw + fx.yaw, fx.roll
        pose.pos = cam + vector3(0.0, 0.0, fx.lift * s.free)
    end
    return pose
end
