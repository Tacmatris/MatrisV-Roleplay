local F = Config.Flight
local HOVER = { 'move_m@generic', 'idle' }
local BOOST = { 'skydive@freefall', 'free_forward' }
local vel, lastJump, sink = vector3(0.0, 0.0, 0.0), 0, 0.0

local function slam(ped)
    local p = GetEntityCoords(ped)
    fx('slam', p, p)
    ShakeGameplayCam('GRENADE_EXPLOSION_SHAKE', 0.25)
end

function startFlight(ped)
    Suit.fly = 1
    vel = GetEntityVelocity(ped) + vector3(0.0, 0.0, 9.0)
    SetEntityHasGravity(ped, false)
    ui('loop', { name = 'thrust', on = true })
end

function stopFlight(ped)
    if Suit.fly == 0 then return end
    Suit.fly = 0
    SetEntityHasGravity(ped, true)
    SetEntityRotation(ped, 0.0, 0.0, GetEntityHeading(ped), 2, true)
    ClearPedTasks(ped)
    ui('loop', { name = 'thrust', on = false })
end

local function pose(ped, anim)
    RequestAnimDict(anim[1])
    if HasAnimDictLoaded(anim[1]) and not IsEntityPlayingAnim(ped, anim[1], anim[2], 3) then
        TaskPlayAnim(ped, anim[1], anim[2], 4.0, -4.0, -1, 1, 0.0, false, false, false)
    end
end

local function fly(ped, dt)
    DisableControlAction(0, 22, true)
    DisableControlAction(0, 36, true)
    local dir, right, rot = camDir()
    local boost = held(21) and held(32) and Suit.energy > 1.0
    local want = vector3(0.0, 0.0, 0.0)
    if boost then
        want = dir * F.Boost
        Suit.energy = math.max(0.0, Suit.energy - (Config.EnergyBoost + Config.EnergyRegen) * dt)
    else
        if held(32) then want = want + dir end
        if held(33) then want = want - dir end
        if held(35) then want = want + right end
        if held(34) then want = want - right end
        if #want > 0.01 then want = unit(want) * F.Cruise end
    end
    if held(22) then want = want + vector3(0.0, 0.0, F.Vertical) end
    if held(36) then want = want - vector3(0.0, 0.0, F.Vertical * (held(21) and 2.5 or 1.0)) end

    -- an Hindernissen mit der echten Geschwindigkeit weiterrechnen
    if HasEntityCollidedWithAnything(ped) then vel = GetEntityVelocity(ped) end
    local before = vel
    vel = vel + (want - vel) * math.min(1.0, dt * F.Accel)

    Suit.fly = boost and 2 or 1
    pose(ped, boost and BOOST or HOVER)
    local speed = #vel
    local climb = speed > 1.0 and math.deg(math.asin(math.max(-1.0, math.min(1.0, vel.z / speed)))) or 0.0
    local forward = vel.x * -math.sin(math.rad(rot.z)) + vel.y * math.cos(math.rad(rot.z))
    local pitch = boost and climb * 0.8 or -math.max(-20.0, math.min(35.0, forward * 1.2))
    local side = vel.x * right.x + vel.y * right.y
    SetEntityRotation(ped, pitch, math.max(-35.0, math.min(35.0, side * 0.9)), rot.z, 2, true)
    SetEntityVelocity(ped, vel.x, vel.y, vel.z)

    if want.z < 0.0 and GetEntityHeightAboveGround(ped) < 1.5 then
        stopFlight(ped)
        if before.z < -F.SlamSpeed then slam(ped) end
    end
end

function flightTick(ped, dt)
    if Suit.fly > 0 then return fly(ped, dt) end

    if Config.SuperJump then SetSuperJumpThisFrame(PlayerId()) end
    if pressed(22) then
        local now = GetGameTimer()
        if now - lastJump < 400 then
            lastJump = 0
            return startFlight(ped)
        end
        lastJump = now
    end

    -- freier Fall ohne Triebwerk endet im Einschlag statt im Tod
    local vz = GetEntityVelocity(ped).z
    if IsEntityInAir(ped) then
        sink = math.min(sink, vz)
    else
        if sink < -F.SlamSpeed and not IsEntityInWater(ped) then slam(ped) end
        sink = 0.0
    end
end
