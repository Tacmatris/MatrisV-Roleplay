-- Egoperspektive mit sichtbarem Körper. Beim Zielen übernimmt die GTA-Egokamera (Visier, Fadenkreuz).
local U = MCam.util
local Eyes = { freelook = false, leanLeft = false, leanRight = false }
MCam.eyes = Eyes

local HEAD = 31086
local cfg = Config.FirstPerson
local s

function Eyes.reset() s = nil end

-- Darf das Skript die Figur drehen, ohne Emotes oder andere Skripte zu stören?
local function canTurn(ped)
    return IsPedStill(ped) and not IsEntityAttached(ped) and not IsEntityPositionFrozen(ped)
        and not IsPedRagdoll(ped) and not IsPedUsingAnyScenario(ped) and not IsPedCuffed(ped)
        and GetScriptTaskStatus(ped, `SCRIPT_TASK_PLAY_ANIM`) ~= 1
end

local function turnBody(ped, yaw, dt)
    local heading = GetEntityHeading(ped)
    local diff = U.wrap(yaw - heading)
    if math.abs(diff) > cfg.bodyTurn then s.turning = true elseif math.abs(diff) < 6.0 then s.turning = false end
    if s.turning then
        SetEntityHeading(ped, (heading + diff * (1.0 - math.exp(-7.0 * dt))) % 360.0)
    end
end

function Eyes.update(ctx, dt)
    local ped, settings = ctx.ped, MCam.settings.values
    local rot = GetGameplayCamRot(2)
    local rel = GetPedBoneCoords(ped, HEAD, 0.0, 0.0, 0.0) - ctx.pos

    if not s then
        s = { rel = rel, yaw = rot.z, pitch = rot.x, roll = 0.0, lean = 0.0, freeYaw = 0.0, freePitch = 0.0 }
    end

    -- Kopfbewegung der Animation je nach Einstellung glätten
    local rate = U.lerp(7.0, 45.0, settings.headBob)
    s.rel = vector3(U.damp(s.rel.x, rel.x, rate, dt), U.damp(s.rel.y, rel.y, rate, dt), U.damp(s.rel.z, rel.z, rate, dt))

    -- Freies Umsehen: Laufrichtung bleibt, nur der Kopf dreht sich
    if Eyes.freelook and not ctx.busyInput then
        DisableControlAction(0, 1, true)
        DisableControlAction(0, 2, true)
        local dx, dy = ctx.look(dt)
        s.freeYaw = U.clamp(s.freeYaw + dx, -100.0, 100.0)
        s.freePitch = U.clamp(s.freePitch + dy, -60.0, 60.0)
    else
        s.freeYaw, s.freePitch = U.damp(s.freeYaw, 0.0, 9.0, dt), U.damp(s.freePitch, 0.0, 9.0, dt)
    end

    local turnable = canTurn(ped)
    if turnable and not Eyes.freelook then turnBody(ped, rot.z, dt) else s.turning = false end

    -- Gewicht beim Drehen
    local before = s.yaw
    s.yaw = U.dampAngle(s.yaw, rot.z, cfg.turnLag, dt)
    s.pitch = U.damp(s.pitch, rot.x, cfg.turnLag * 1.3, dt)
    local turnSpeed = dt > 0.0 and U.wrap(s.yaw - before) / dt or 0.0
    s.roll = U.damp(s.roll, U.clamp(-turnSpeed * 0.008, -cfg.turnRoll, cfg.turnRoll), 8.0, dt)

    local yaw = s.yaw + s.freeYaw
    -- Steht der Körper fest (Emote, gefesselt), nicht in den eigenen Rücken schauen
    if not turnable and IsPedStill(ped) then
        local heading = GetEntityHeading(ped)
        yaw = heading + U.clamp(U.wrap(yaw - heading), -100.0, 100.0)
    end

    local want = (Eyes.leanRight and 1.0 or 0.0) - (Eyes.leanLeft and 1.0 or 0.0)
    if not IsPedStill(ped) and not IsPedWalking(ped) then want = 0.0 end
    s.lean = U.damp(s.lean, want, 9.0, dt)

    local flat = U.forward(0.0, yaw)
    local neck = ctx.pos + s.rel + vector3(0.0, 0.0, cfg.up)
    local eye = neck + flat * cfg.forward + U.right(yaw) * (s.lean * cfg.leanSide)
    eye = neck + (eye - neck) * U.sweep(neck, eye, 0.10, 1 | 2 | 16, ped, ped)

    return {
        entity = ped, pos = eye, near = cfg.nearClip,
        pitch = U.clamp(s.pitch + s.freePitch, -78.0, 72.0), yaw = yaw,
        roll = s.roll + s.lean * cfg.leanRoll, fov = cfg.fov + settings.fov,
    }
end
