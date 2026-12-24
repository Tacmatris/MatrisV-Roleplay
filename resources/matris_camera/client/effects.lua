-- Fahreffekte aus echten Fahrzeugdaten: Drehzahl, Gang, Federweg, Sprünge, Aufprall
local U = MCam.util
local Fx = {}
MCam.effects = Fx

local pitch = U.spring(190.0, 13.0, 5.0)
local roll  = U.spring(170.0, 12.0, 5.0)
local yaw   = U.spring(170.0, 14.0, 4.0)
local lift  = U.spring(210.0, 15.0, 0.35)
local push  = U.spring(140.0, 14.0, 0.6)
local s

function Fx.reset()
    s = nil
    pitch:reset() roll:reset() yaw:reset() lift:reset() push:reset()
end

function Fx.update(ctx, dt, level, speed)
    local veh = ctx.vehicle
    local feel = Config.ClassFeel[ctx.class] or Config.ClassFeel.default
    local vel = GetEntityVelocity(veh)
    if not s or s.veh ~= veh then
        Fx.reset()
        s = { veh = veh, vel = vel, gear = GetVehicleCurrentGear(veh), wheels = {}, rough = 0.0, air = 0.0, fall = 0.0, t = 0.0, kerbAt = 0 }
    end
    s.t = (s.t + dt) % 1000.0
    local body, now = level * feel.body, GetGameTimer()

    -- Aufprall: plötzlicher Geschwindigkeitsverlust, Stoß aus der passenden Richtung
    local dv = vel - s.vel
    local hit = #dv
    s.vel = vel
    if hit > 3.0 and hit < 80.0 then
        local fwd = GetEntityForwardVector(veh)
        local along = U.dot(dv, fwd)
        local across = dv.x * fwd.y - dv.y * fwd.x
        local power = math.min(hit, 22.0) / hit * body
        pitch:kick(along * power * 2.6)
        push:kick(-along * power * 0.35)
        roll:kick(across * power * 3.0)
        yaw:kick(-across * power * 1.8)
    end

    -- Motor und Schaltvorgänge
    local engine = 0.0
    if GetIsVehicleEngineRunning(veh) then
        engine = (0.25 + GetVehicleCurrentRpm(veh)) * feel.engine
        local gear = GetVehicleCurrentGear(veh)
        if gear ~= s.gear then
            if gear > s.gear and s.gear > 0 and speed > 4.0 then
                pitch:kick(5.0 * level * feel.engine)
                push:kick(-0.9 * level * feel.engine)
            end
            s.gear = gear
        end
    end

    -- Federweg: einzelne Schläge (Bordstein) und dauerhaft rauer Untergrund
    local peak, sum, side = 0.0, 0.0, 0.0
    local count = GetVehicleNumberOfWheels(veh)
    for i = 0, count - 1 do
        local c = GetVehicleWheelSuspensionCompression(veh, i)
        local rate = dt > 0.0 and ((c - (s.wheels[i] or c)) / dt) or 0.0
        s.wheels[i] = c
        sum = sum + math.abs(rate)
        if rate > peak then peak, side = rate, (i % 2 == 0) and -1.0 or 1.0 end
    end
    s.rough = U.damp(s.rough, count > 0 and U.clamp(sum / count / 1.2, 0.0, 1.0) or 0.0, 5.0, dt)
    if peak > 0.9 and speed > 3.0 and now - s.kerbAt > 90 then
        s.kerbAt = now
        local power = U.clamp(peak, 0.9, 4.0) * body
        lift:kick(power * 0.32)
        pitch:kick(power * 2.4)
        if count > 2 then roll:kick(side * power * 4.0) end
    end

    -- Sprung und Landung
    if IsEntityInAir(veh) then
        s.air = s.air + dt
        s.fall = math.max(s.fall, -vel.z)
    elseif s.air > 0.0 then
        if s.air > 0.3 then
            local power = U.clamp(s.fall, 1.5, 14.0) * body
            lift:kick(-power * 0.28)
            pitch:kick(-power * 2.6)
        end
        s.air, s.fall = 0.0, 0.0
    end

    local fast = U.smoothstep((speed / Config.Vehicle.topSpeed - 0.45) / 0.55)
    local shake = level * (engine * 0.035 + fast * 0.16) + body * s.rough * 0.45
    return {
        pitch = pitch:step(dt) + U.noise(s.t * 31.0, 1.0) * shake,
        roll  = roll:step(dt) + U.noise(s.t * 23.0, 4.0) * shake * 0.8,
        yaw   = yaw:step(dt) + U.noise(s.t * 27.0, 7.0) * shake * 0.6,
        lift  = lift:step(dt) + U.noise(s.t * 35.0, 9.0) * shake * 0.03,
        push  = push:step(dt),
    }
end
