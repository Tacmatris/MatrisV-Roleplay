-- =====================================================================
--  A) KAMPF & ANGRIFF
-- =====================================================================

-- Gemeinsame Schleife für Kräfte, bei denen die Taste gehalten wird.
-- frame(sync, now) läuft jeden Frame, sync ist nur alle tickMs true (Anti-Lag).
local function holdLoop(powerId, tickMs, frame, finish)
    local ability = Abilities[powerId]
    if ability.held then return end
    ability.held = true
    CreateThread(function()
        local nextTick = 0
        while ability.held and Core.active[powerId] and Util.CanUse() do
            local now = GetGameTimer()
            local sync = now >= nextTick
            if sync then nextTick = now + math.max(100, tickMs) end
            frame(sync, now)
            Wait(0)
        end
        ability.held = false
        finish()
    end)
end

local function release(powerId)
    return function() Abilities[powerId].held = false end
end

-- ---------------------------------------------------------------------
--  Laser-Augen
-- ---------------------------------------------------------------------

local fires = {}

-- Bodenfeuer mit Obergrenze und fester Lebensdauer
local function lightFire(pos)
    local cfg = Config.Laser
    if #fires >= cfg.MaxFires then return end
    local fire = StartScriptFire(pos.x, pos.y, pos.z, 1, false)
    fires[#fires + 1] = fire
    SetTimeout(cfg.FireLifetime, function()
        RemoveScriptFire(fire)
        for i, other in ipairs(fires) do
            if other == fire then
                table.remove(fires, i)
                break
            end
        end
    end)
end

Abilities.laser = {
    release = release('laser'),
    press = function()
        local cfg = Config.Laser
        local started = GetGameTimer()
        local nextFire, nextExplosion = started + 300, started + cfg.ExplosionEveryMs

        holdLoop('laser', cfg.TickMs, function(sync, now)
            -- Jeden Frame: nur Zielpunkt und Strahl, damit es flüssig aussieht
            local hit, pos, _, entity = Util.Aim(cfg.Range)
            Fx.Beam('laser', pos, sync, hit)
            if not sync then return end

            -- Ab hier nur alle TickMs: Schaden, Feuer, Explosionen
            if not Core.flying then SetEntityHeading(cache.ped, GetFinalRenderedCamRot(2).z) end
            if not hit then return end

            if entity then
                Impact.Push('laser', { { entity = entity, isPed = IsEntityAPed(entity) } }, function(target)
                    return { d = target.isPed and cfg.DamagePed or cfg.DamageVehicle }
                end)
            end
            if cfg.Fire and now >= nextFire and not (entity and IsEntityAPed(entity)) then
                nextFire = now + cfg.FireEveryMs
                lightFire(pos)
            end
            if cfg.Explosions and now >= nextExplosion then
                nextExplosion = now + cfg.ExplosionEveryMs
                AddExplosion(pos.x, pos.y, pos.z, cfg.ExplosionType, cfg.ExplosionDamage, true, false, 0.3)
            end
        end, function() Fx.StopBeam('laser') end)
    end,
}

-- ---------------------------------------------------------------------
--  Feuerball
-- ---------------------------------------------------------------------

Abilities.fireball = {
    press = function()
        local cfg = Config.Fireball
        if not Util.Ready('fireball', cfg.Cooldown) then return end
        CreateThread(function()
            Util.CastAnim(cfg.Anim)
            Wait(cfg.ThrowDelay)
            local hand = GetPedBoneCoords(cache.ped, Fx.BONE_HAND_R, 0.0, 0.0, 0.0)
            local _, target = Util.Aim(cfg.Range)
            local dir = Util.Normalize(target - hand)
            -- AddExplosion wird von GTA selbst an alle synchronisiert und darf
            -- deshalb nur beim Werfer laufen, sonst explodiert es mehrfach.
            Fx.Cast('fireball', hand + dir * 0.4, dir, function(pos)
                AddExplosion(pos.x, pos.y, pos.z, cfg.ExplosionType, cfg.ExplosionDamage, true, false, 0.6)
                if cfg.FireExplosion then
                    AddExplosion(pos.x, pos.y, pos.z, 3, cfg.ExplosionDamage, true, false, 0.0)
                end
            end)
        end)
    end,
}

-- ---------------------------------------------------------------------
--  Puls-Schlag und Puls-Tritt
-- ---------------------------------------------------------------------

local function meleePulse(powerId, cfg)
    if Core.gripping or not Util.CanUse() or not Util.Ready(powerId, cfg.Cooldown) then return end
    if GetSelectedPedWeapon(cache.ped) ~= GetHashKey('WEAPON_UNARMED') then return end

    CreateThread(function()
        Wait(50)
        -- Schlägt GTA schon selbst zu, reicht dessen Animation
        if not IsPedPerformingMeleeAction(cache.ped) then Util.CastAnim(cfg.Anim) end
        Wait(cfg.HitDelay)
        -- Im Flug zählt die echte Blickrichtung, am Boden die waagerechte
        local dir = Core.flying and Util.CamDir() or Util.FlatDir()
        local origin = GetEntityCoords(cache.ped)
        Fx.Cast(powerId, origin + dir * 1.0, dir)

        local targets = Impact.Find(origin, cfg.Range, Impact.Cone(origin, dir, cfg.ConeDot))
        Impact.Push(powerId, targets, function(target)
            local push = dir * cfg.Force
            return {
                f = vector3(push.x, push.y, push.z + cfg.Up),
                r = target.isPed and cfg.Ragdoll or nil,
                d = target.isPed and cfg.DamagePed or cfg.DamageVehicle,
            }
        end)
    end)
end

-- Beide hören auf eigene Tasten statt auf die Hotbar (siehe main.lua)
Abilities.punch = { press = function() meleePulse('punch', Config.Punch) end }
Abilities.kick = { press = function() meleePulse('kick', Config.Kick) end }

-- ---------------------------------------------------------------------
--  Telekinese
-- ---------------------------------------------------------------------

-- Kontrolle über ein Entity anfordern, damit wir es bewegen dürfen
local function takeControl(entity, timeout)
    local finish = GetGameTimer() + timeout
    while not NetworkHasControlOfEntity(entity) do
        if GetGameTimer() > finish or not DoesEntityExist(entity) then return false end
        NetworkRequestControlOfEntity(entity)
        Wait(0)
    end
    return true
end

local function throwTarget(entity, isPed)
    local cfg = Config.Telekinesis
    local dir = Util.CamDir()
    local force = dir * cfg.ThrowForce + vector3(0.0, 0.0, cfg.ThrowUp)
    SetEntityVelocity(entity, 0.0, 0.0, 0.0)
    if isPed then
        SetPedToRagdoll(entity, 6000, 6000, 0, false, false, false)
        SetEntityVelocity(entity, force.x, force.y, force.z)
    else
        ApplyForceToEntity(entity, 1, force.x, force.y, force.z, 0.0, 0.0, 0.2, 0, false, true, true, true, false)
    end
    local pos = GetEntityCoords(entity)
    Fx.Cast('grip', pos)
end

Abilities.telekinesis = {
    release = release('telekinesis'),
    press = function()
        if Core.gripping then return end
        local cfg = Config.Telekinesis
        local hit, point, _, entity = Util.Aim(cfg.Range)
        if not entity and hit and cfg.Props then entity = Props.Near(point) end
        local isPed = entity and IsEntityAPed(entity)
        local isProp = entity and Props.CanGrab(entity)

        if not entity or not (isPed or isProp or IsEntityAVehicle(entity)) or (isPed and IsPedAPlayer(entity)) then
            lib.notify({ title = 'Telekinese', description = 'Kein Fahrzeug, NPC oder bewegliches Prop im Visier.', type = 'error' })
            return
        end

        Core.gripping, Core.gripEntity = true, entity
        Abilities.telekinesis.held = true
        CreateThread(function()
            if isProp then
                entity = Props.Take(entity) -- Map-Props werden durch ein synchronisiertes Ebenbild ersetzt
                Core.gripEntity = entity
            end
            if entity and (not NetworkGetEntityIsNetworked(entity) or takeControl(entity, 1000)) then
                if isProp then Props.Wake(entity) end
                local distance = cfg.HoldDistance
                local startPos, startTime, fixed = GetEntityCoords(entity), GetGameTimer(), false
                local nextTick, drop, lastControl = 0, false, GetGameTimer()
                Core.gripDistance = function(delta)
                    distance = math.max(cfg.MinDistance, math.min(cfg.MaxDistance, distance + delta))
                end
                Util.CastAnim(cfg.Anim)
                Fx.Cast('grip', GetEntityCoords(entity))
                Core.RefreshHud()

                while Abilities.telekinesis.held and Core.active.telekinesis and Util.CanUse() and DoesEntityExist(entity) do
                    DisableControlAction(0, Config.Controls.GripThrow, true)
                    DisableControlAction(0, Config.Controls.GripDrop, true)
                    DisableControlAction(0, 140, true) -- Nahkampf
                    DisableControlAction(0, 141, true)
                    DisableControlAction(0, 142, true)
                    if IsDisabledControlJustPressed(0, Config.Controls.GripThrow) then break end
                    if IsDisabledControlJustPressed(0, Config.Controls.GripDrop) then
                        drop = true
                        break
                    end

                    local now = GetGameTimer()
                    if not NetworkGetEntityIsNetworked(entity) or NetworkHasControlOfEntity(entity) then
                        lastControl = now
                    elseif now - lastControl > 1500 then
                        drop = true -- ein anderer Client hat das Ziel dauerhaft übernommen
                        break
                    end

                    -- Ziel weich vor den Spieler ziehen
                    local head = GetEntityCoords(cache.ped) + vector3(0.0, 0.0, 0.6)
                    local goal = head + Util.CamDir() * distance + vector3(0.0, 0.0, cfg.HoldHeight)
                    local pos = GetEntityCoords(entity)
                    if isProp and startTime and now - startTime > 700 then
                        startTime = nil
                        if #(pos - startPos) < 0.2 and #(goal - pos) > 1.0 then
                            fixed, drop = true, true -- hat keine Physik, GTA kann es nicht bewegen
                            break
                        end
                    end
                    local pull = (goal - pos) * cfg.Pull
                    if #pull > cfg.MaxPullSpeed then pull = Util.Normalize(pull) * cfg.MaxPullSpeed end
                    SetEntityVelocity(entity, pull.x, pull.y, pull.z + 9.81 * GetFrameTime())

                    local sync = now >= nextTick
                    if sync then
                        nextTick = now + math.max(100, cfg.TickMs)
                        if NetworkGetEntityIsNetworked(entity) then NetworkRequestControlOfEntity(entity) end
                        if isPed then SetPedToRagdoll(entity, 2000, 2000, 0, false, false, false) end
                        if not Core.flying then SetEntityHeading(cache.ped, GetFinalRenderedCamRot(2).z) end
                    end
                    Fx.Beam('telekinesis', pos, sync)
                    Wait(0)
                end

                Fx.StopBeam('telekinesis')
                if not Core.flying then ClearPedTasks(cache.ped) end
                if DoesEntityExist(entity) then
                    if drop or not Core.active.telekinesis or IsEntityDead(cache.ped) then
                        SetEntityVelocity(entity, 0.0, 0.0, 0.0)
                    else
                        throwTarget(entity, isPed)
                    end
                    if isProp then Props.Release(entity, fixed) end
                end
                if fixed then
                    lib.notify({ title = 'Telekinese', description = 'Dieses Prop ist fest verbaut.', type = 'error' })
                end
            else
                if entity and isProp then Props.Release(entity) end
                lib.notify({ title = 'Telekinese', description = 'Das Ziel lässt sich nicht greifen.', type = 'error' })
            end

            Abilities.telekinesis.held = false
            Core.gripDistance, Core.gripEntity = nil, nil
            Wait(150) -- der Linksklick zum Schleudern soll keinen Faustschlag auslösen
            Core.gripping = false
            Core.RefreshHud()
        end)
    end,
}

-- ---------------------------------------------------------------------
--  Blitzschlag
-- ---------------------------------------------------------------------

Abilities.lightning = {
    press = function()
        local cfg = Config.Lightning
        if not Util.Ready('lightning', cfg.Cooldown) then return end
        CreateThread(function()
            local hit, target, _, entity = Util.Aim(cfg.Range)
            if not hit then
                target = Util.GroundAt(target, 50.0, 250.0) -- in den Himmel gezielt: Boden darunter
            end
            Util.CastAnim(cfg.Anim)
            Wait(cfg.Delay)
            if entity and DoesEntityExist(entity) then target = GetEntityCoords(entity) end

            Fx.Cast('lightning', target)
            AddExplosion(target.x, target.y, target.z, cfg.ExplosionType, cfg.ExplosionDamage, true, false, 0.8)
            Impact.Push('lightning', Impact.Find(target, cfg.Radius), function(victim)
                return {
                    f = Impact.Away(target, victim.coords, cfg.Force, cfg.Up),
                    r = victim.isPed and cfg.Ragdoll or nil,
                    d = victim.isPed and cfg.DamagePed or cfg.DamageVehicle,
                }
            end)
        end)
    end,
}

-- ---------------------------------------------------------------------
--  Eis-Atem
-- ---------------------------------------------------------------------

Abilities.freeze = {
    release = release('freeze'),
    press = function()
        local cfg = Config.Freeze
        local iced = {} -- Ziel -> wann zuletzt mit Eis-Partikeln belegt

        holdLoop('freeze', cfg.TickMs, function(sync, now)
            -- Nur Wände halten den Atem auf, er geht durch Personen und Autos hindurch
            local _, pos, _, _, dir = Util.Aim(cfg.Range, Util.RAY_WORLD)
            Fx.Beam('freeze', pos, sync)
            if not sync then return end
            if not Core.flying then SetEntityHeading(cache.ped, GetFinalRenderedCamRot(2).z) end

            -- Alles einfrieren, was nah genug an der Strahlachse ist
            local origin = GetEntityCoords(cache.ped) + vector3(0.0, 0.0, 0.6)
            local length = #(pos - origin) + 1.5
            local targets = Impact.Find(origin, cfg.Range, function(coords, entity)
                local to = coords - origin
                local along = to.x * dir.x + to.y * dir.y + to.z * dir.z
                if along < 0.0 or along > length + 2.0 then return false end
                local reach = cfg.Width + (IsEntityAVehicle(entity) and 1.5 or 0.0)
                return #(coords - (origin + dir * along)) <= reach
            end)

            local netIds = {}
            for _, target in ipairs(targets) do
                if NetworkGetEntityIsNetworked(target.entity) then
                    netIds[#netIds + 1] = NetworkGetNetworkIdFromEntity(target.entity)
                end
                if not iced[target.entity] or now - iced[target.entity] > 1500 then
                    iced[target.entity] = now
                    Fx.Burst('IceHit', target.coords)
                end
            end
            -- Der Server führt die Freeze-Dauer und taut auch wieder auf
            if #netIds > 0 then TriggerServerEvent(EVENT .. 'server:freeze', netIds) end
        end, function() Fx.StopBeam('freeze') end)
    end,
}

-- ---------------------------------------------------------------------
--  Boden-Riss
-- ---------------------------------------------------------------------

Abilities.slam = {
    press = function()
        local cfg = Config.Slam
        if Core.flying or not Util.Ready('slam', cfg.Cooldown) then return end
        CreateThread(function()
            if IsEntityInAir(cache.ped) then
                -- Aus dem Sprung: erst bei der Landung auslösen
                local finish = GetGameTimer() + 4000
                while IsEntityInAir(cache.ped) do
                    if GetGameTimer() > finish then return end
                    Wait(0)
                end
                Util.CastAnim(cfg.Anim)
            else
                Util.CastAnim(cfg.Anim)
                Wait(cfg.HitDelay)
            end

            local dir = Util.FlatDir()
            local origin = Util.GroundAt(GetEntityCoords(cache.ped), 0.5, 3.0)
            Fx.Cast('slam', origin, dir)

            local alreadyHit = {} -- jedes Ziel fliegt nur einmal
            Fx.EachSlamStep(origin, dir, function(pos)
                local targets = Impact.Find(pos, cfg.StepRadius, function(_, entity) return not alreadyHit[entity] end)
                for _, target in ipairs(targets) do alreadyHit[target.entity] = true end
                Impact.Push('slam', targets, function(target)
                    return {
                        f = vector3(dir.x * cfg.Forward, dir.y * cfg.Forward, cfg.Up),
                        r = target.isPed and cfg.Ragdoll or nil,
                        d = target.isPed and cfg.DamagePed or cfg.DamageVehicle,
                    }
                end)
            end)
        end)
    end,
}

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, fire in ipairs(fires) do RemoveScriptFire(fire) end
end)
