-- =====================================================================
--  B) BEWEGUNG & GESCHWINDIGKEIT
-- =====================================================================

-- ---------------------------------------------------------------------
--  Super-Landung
-- ---------------------------------------------------------------------

local function superLanding(ground)
    local cfg = Config.Landing
    local ped = cache.ped
    local heading = GetFinalRenderedCamRot(2).z

    SetEntityVelocity(ped, 0.0, 0.0, 0.0)
    SetEntityCoordsNoOffset(ped, ground.x, ground.y, ground.z + 1.0, false, false, false)
    SetEntityRotation(ped, 0.0, 0.0, heading, 2, true)
    Fx.Cast('landing', ground)

    Impact.Push('landing', Impact.Find(ground, cfg.Radius), function(target)
        -- Je näher, desto höher fliegen die Autos
        local strength = 1.0 - target.distance / cfg.Radius * 0.5
        return {
            f = Impact.Away(ground, target.coords, cfg.Force * strength, cfg.Up * strength),
            r = target.isPed and cfg.Ragdoll or nil,
            d = target.isPed and cfg.DamagePed or cfg.DamageVehicle,
        }
    end)

    Util.PlayAnim(cfg.ImpactAnim)
    Wait(cfg.ImpactAnim.duration)
    Util.PlayAnim(cfg.KneelAnim)
    Wait(cfg.KneelAnim.duration)
    if not Core.flying then ClearPedTasks(cache.ped) end
end

-- ---------------------------------------------------------------------
--  Fliegen
-- ---------------------------------------------------------------------

local FLY_BLOCKED = {
    22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 36, 21, 44, 75,
    140, 141, 142, 143, 144, 145, 257, 263, 264,
}

local function pressed(control)
    return IsDisabledControlPressed(0, control)
end

local function fly()
    local cfg = Config.Fly
    -- Vorher laden, damit der Flug beim Wechsel der Haltung nicht stockt
    pcall(lib.requestAnimDict, cfg.HoverAnim.dict, 2000)
    pcall(lib.requestAnimDict, cfg.FlyAnim.dict, 2000)
    local velocity = GetEntityVelocity(cache.ped) + vector3(0.0, 0.0, cfg.TakeoffSpeed)
    local startTime = GetGameTimer()
    local hoverZ, pose, nextAnim, nextSound = nil, nil, 0, 0
    local pitch, roll = 0.0, 0.0
    local boosting, landAt = false, nil

    while Core.flying and Core.active.fly do
        local ped = cache.ped
        local dt, now = GetFrameTime(), GetGameTimer()
        if IsEntityDead(ped) or IsPedInAnyVehicle(ped, true) or (now - startTime > 1500 and IsEntityInWater(ped)) then break end

        for _, control in ipairs(FLY_BLOCKED) do DisableControlAction(0, control, true) end
        local camRot = GetFinalRenderedCamRot(2)
        local camDir = Util.RotToDir(camRot)
        local yaw = math.rad(camRot.z)
        local right = vector3(math.cos(yaw), math.sin(yaw), 0.0)

        -- Eingabe: WASD relativ zur Kamera, Leertaste/Strg für hoch/runter
        local forward = (pressed(32) and 1 or 0) - (pressed(33) and 1 or 0)
        local strafe = (pressed(35) and 1 or 0) - (pressed(34) and 1 or 0)
        local vertical = (pressed(Config.Controls.FlyUp) and 1 or 0) - (pressed(Config.Controls.FlyDown) and 1 or 0)
        local wish = Util.Normalize(camDir * (forward + 0.0) + right * (strafe + 0.0) + vector3(0.0, 0.0, vertical + 0.0))
        local moving = #wish > 0.1

        local wantsBoost = forward > 0 and pressed(Config.Controls.Boost)
        if wantsBoost and not boosting and Util.Ready('boostfx', 1500) then
            Fx.Cast('boost', GetEntityCoords(ped), camDir)
        end
        boosting = wantsBoost

        -- Weich auf die Zielgeschwindigkeit beschleunigen und abbremsen
        local targetSpeed = moving and (boosting and cfg.BoostSpeed or cfg.Speed) or 0.0
        velocity = Util.Lerp(velocity, wish * targetSpeed, 1.0 - math.exp(-cfg.Acceleration * dt))
        local pos = GetEntityCoords(ped)

        -- Im Schweben die Höhe halten
        local lift = 0.0
        if moving or #velocity > 1.5 then
            hoverZ = nil
        else
            hoverZ = hoverZ or pos.z
            lift = (hoverZ - pos.z) * 2.0
        end

        -- Ein Strahl pro Frame in Flugrichtung, damit man nie durch Wände fliegt
        local speed = #velocity
        if speed > 1.0 and now - startTime > 600 then
            local dir = velocity / speed
            local hit, coords, normal = Util.Raycast(pos, pos + dir * (1.3 + speed * math.max(dt, 0.02) * 2.0), Util.RAY_WORLD)
            if hit then
                if normal.z > 0.6 and velocity.z < -0.5 then
                    landAt = coords -- Boden oder Dach erreicht
                    break
                end
                -- Wand: an ihr entlanggleiten
                local into = velocity.x * normal.x + velocity.y * normal.y + velocity.z * normal.z
                if into < 0.0 then velocity = velocity - normal * into end
            end
        end

        SetEntityVelocity(ped, velocity.x, velocity.y, velocity.z + lift + 9.81 * dt)

        -- Körperhaltung: in Flugrichtung neigen, in Kurven leicht rollen
        local ease = math.min(1.0, dt * 6.0)
        pitch = Util.Lerp(pitch, forward > 0 and camRot.x or 0.0, ease)
        roll = Util.Lerp(roll, strafe * 22.0, ease)
        SetEntityRotation(ped, pitch, roll, camRot.z, 2, true)

        local wantedPose = forward > 0 and 'fly' or 'hover'
        if wantedPose ~= pose or now >= nextAnim then
            local anim = wantedPose == 'fly' and cfg.FlyAnim or cfg.HoverAnim
            if wantedPose ~= pose or not IsEntityPlayingAnim(ped, anim.dict, anim.name, 3) then Util.PlayAnim(anim) end
            pose, nextAnim = wantedPose, now + 400
        end

        -- Überschall: größeres Sichtfeld, Wackeln, Wind
        if boosting then
            Cam.Update('fly', cfg.BoostFov, 0.4, cfg.BoostShake)
        elseif Cam.IsActive('fly') then
            Cam.Update('fly', 0.0, 0.0, 0.0)
        end
        if now >= nextSound then
            nextSound = now + 200
            Sound.Loop('wind', boosting and 'windfast' or 'wind', pos)
        end
        Wait(0)
    end

    Core.flying = false
    Sound.Stop('wind')
    Cam.Clear('fly')

    local ped = cache.ped
    SetEntityRotation(ped, 0.0, 0.0, GetFinalRenderedCamRot(2).z, 2, true)
    if landAt and Core.active.landing and -velocity.z >= Config.Landing.MinDownSpeed then
        superLanding(landAt)
    else
        if landAt then SetEntityVelocity(ped, 0.0, 0.0, 0.0) end
        ClearPedTasks(ped)
    end
end

local function toggleFlight()
    if Core.flying then
        Core.flying = false -- die Flugschleife räumt selbst auf
    elseif Util.CanUse() then
        Core.flying = true
        CreateThread(fly)
    end
end

Abilities.fly = {
    disable = function() Core.flying = false end,
}
Abilities.landing = {} -- wird am Ende des Flugs geprüft

-- ---------------------------------------------------------------------
--  Super-Sprung
-- ---------------------------------------------------------------------

local function superJump()
    local ped = cache.ped
    if Core.flying or IsEntityInAir(ped) or not Util.CanUse() then return end
    if not (IsPedSprinting(ped) or IsPedRunning(ped)) then return end
    if not Util.Ready('superjump', Config.SuperJump.Cooldown) then return end

    CreateThread(function()
        -- Warten, bis GTA den Absprung begonnen hat, dann verstärken
        local finish = GetGameTimer() + 600
        while not (IsPedJumping(ped) and IsEntityInAir(ped)) do
            if GetGameTimer() > finish then return end
            Wait(0)
        end
        local cfg = Config.SuperJump
        local dir = GetEntityForwardVector(ped)
        local boostEnd = GetGameTimer() + 120
        while GetGameTimer() < boostEnd and not Core.flying do
            SetEntityVelocity(ped, dir.x * cfg.Forward, dir.y * cfg.Forward, cfg.Up)
            Wait(0)
        end
        Sound.Play('punch', GetEntityCoords(ped), 40.0)
    end)
end

Abilities.superjump = {}

-- Leertaste: einmal beim Sprinten = Super-Sprung, zweimal = Fliegen an/aus
local lastJump = 0
function Abilities.OnJumpKey()
    local now = GetGameTimer()
    if Core.active.fly and now - lastJump <= Config.DoubleTapMs then
        lastJump = 0
        toggleFlight()
        return
    end
    lastJump = now
    if Core.active.superjump then superJump() end
end

-- ---------------------------------------------------------------------
--  Super-Speed
-- ---------------------------------------------------------------------

local speedThread = false

Abilities.speed = {
    enable = function()
        if speedThread then return end
        speedThread = true
        CreateThread(function()
            local cfg = Config.Speed
            local speed, nextCheck = 0.0, 0

            while Core.active.speed do
                local ped = cache.ped
                local running = not Core.flying
                    and IsControlPressed(0, Config.Controls.Boost)
                    and IsPedOnFoot(ped)
                    and (IsPedSprinting(ped) or IsPedRunning(ped))
                    and not IsPedSwimming(ped)
                    and Util.CanUse()

                if running then
                    local dt, now = GetFrameTime(), GetGameTimer()
                    local pos, dir = GetEntityCoords(ped), GetEntityForwardVector(ped)
                    speed = Util.Lerp(math.max(speed, 7.0), cfg.Speed, 1.0 - math.exp(-cfg.Acceleration * dt))

                    -- Vor Wänden abbremsen statt hindurchzulaufen
                    local ahead = pos + dir * (1.0 + speed * math.max(dt, 0.02) * 2.0)
                    local blocked, _, normal = Util.Raycast(pos, ahead, Util.RAY_WORLD)
                    if blocked and normal.z < 0.5 then speed = 7.0 end

                    SetPedMoveRateOverride(ped, cfg.LegRate)
                    RestorePlayerStamina(PlayerId(), 1.0)
                    if not IsEntityInAir(ped) and not IsPedJumping(ped) then
                        local z = GetEntityVelocity(ped).z
                        SetEntityVelocity(ped, dir.x * speed, dir.y * speed, math.min(z, 3.0))
                    end
                    Cam.Update('speed', cfg.Fov, cfg.MotionBlur, 0.15)

                    -- Gestreifte Autos prallen ab, nur alle TickMs geprüft
                    if now >= nextCheck then
                        nextCheck = now + cfg.TickMs
                        local targets = Impact.Find(pos + dir * 1.5, cfg.HitRadius)
                        Impact.Push('speed', targets, function(target)
                            if not Util.Ready('speedhit' .. target.entity, 700) then return nil end
                            return {
                                f = Impact.Away(pos, target.coords, cfg.HitForce, cfg.HitUp),
                                r = target.isPed and 2500 or nil,
                            }
                        end)
                    end
                    Wait(0)
                elseif Cam.IsActive('speed') then
                    speed = 0.0
                    Cam.Update('speed', 0.0, 0.0, 0.0)
                    Wait(0)
                else
                    speed = 0.0
                    Wait(100) -- steht oder geht: so gut wie keine Last
                end
            end
            Cam.Clear('speed')
            speedThread = false
        end)
    end,
}

-- ---------------------------------------------------------------------
--  Blitz-Teleport
-- ---------------------------------------------------------------------

Abilities.blink = {
    press = function()
        local cfg = Config.Blink
        if not Util.Ready('blink', cfg.Cooldown) then return end
        CreateThread(function()
            local ped = cache.ped
            local from = GetEntityCoords(ped)
            local hit, pos, normal = Util.Aim(cfg.Range)

            local goal = pos
            if hit then
                if normal.z > 0.5 then
                    goal = pos + vector3(0.0, 0.0, 1.0)    -- Boden oder Dach: daraufstellen
                else
                    goal = pos + normal * 0.8              -- Wand oder Auto: knapp davor
                end
            end
            -- Nicht im Boden landen, wenn der Punkt dicht darüber liegt
            local ground, found = Util.GroundAt(goal, 0.5, 1.0)
            if found and goal.z < ground.z + 1.0 then goal = vector3(goal.x, goal.y, ground.z + 1.0) end

            Fx.Cast('blink', from, goal)
            RequestCollisionAtCoord(goal.x, goal.y, goal.z)
            SetEntityCoordsNoOffset(ped, goal.x, goal.y, goal.z, false, false, false)
            SetEntityHeading(ped, GetFinalRenderedCamRot(2).z)
            if not Core.flying then SetEntityVelocity(ped, 0.0, 0.0, 0.0) end
        end)
    end,
}
