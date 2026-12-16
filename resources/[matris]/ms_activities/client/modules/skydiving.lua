if not Config.EnableSkydiving then return end
-- BUNGEE & FALLSCHIRM (Client): Sprungflug, Fallschirm-Item, Seilphysik (Rope-Natives)
local cfg = Config.Skydiving
local busy = false

---------------------------------------------------------------------
-- Fallschirm
---------------------------------------------------------------------
local function equipParachute()
    GiveWeaponToPed(cache.ped, `GADGET_PARACHUTE`, 1, false, false)
    SetPedParachuteTintIndex(cache.ped, math.random(0, 7))
    Utils.notify(_L('sky_parachute_on'), 'success')
end
Utils.on('client:equipParachute', equipParachute)

local function flight(idx)
    local f = cfg.Flight
    local method = Utils.choosePayment(f.price)
    if not method then return end
    local ok, err = Utils.call('sky:flight', idx, method)
    if not ok then return err and Utils.notify(err, 'error') end
    busy = true
    equipParachute()
    local heliModel, pilotModel = Utils.loadModel(f.model), Utils.loadModel(f.pilot)
    local heli = CreateVehicle(heliModel, f.spawn.x, f.spawn.y, f.spawn.z, f.spawn.w, true, false)
    SetEntityAsMissionEntity(heli, true, true)
    SetVehicleEngineOn(heli, true, true, false)
    local pilot = CreatePedInsideVehicle(heli, 4, pilotModel, -1, true, false)
    SetBlockingOfNonTemporaryEvents(pilot, true)
    SetEntityInvincible(pilot, true)
    TaskWarpPedIntoVehicle(cache.ped, heli, 1)
    TaskHeliMission(pilot, heli, 0, 0, f.target.x, f.target.y, f.target.z, 4, 35.0, 20.0, -1.0, math.floor(f.altitude), math.floor(f.altitude - 50), -1.0, 0)
    Utils.notify(_L('sky_flight_started'), 'inform')
    local shown = false
    local timeout = GetGameTimer() + 240000
    while DoesEntityExist(heli) and GetGameTimer() < timeout do
        Wait(0)
        local hc = GetEntityCoords(heli)
        local ready = #(vector2(hc.x, hc.y) - vector2(f.target.x, f.target.y)) < 400.0 and hc.z > f.altitude - 150.0
        if ready and not shown then shown = true lib.showTextUI(_L('sky_jump_help'), { icon = 'parachute-box' }) end
        if not IsPedInVehicle(cache.ped, heli, false) then break end
        if ready and IsControlJustPressed(0, 23) then
            TaskLeaveVehicle(cache.ped, heli, 4160)
            break
        end
    end
    lib.hideTextUI()
    Utils.emit('sky:flightEnd')
    busy = false
    -- Pilot fliegt zurück, Heli wird danach entfernt
    TaskHeliMission(pilot, heli, 0, 0, f.spawn.x, f.spawn.y, f.spawn.z + 80.0, 4, 40.0, 20.0, -1.0, 150, 100, -1.0, 0)
    SetTimeout(60000, function() Utils.deleteEntity(pilot) Utils.deleteEntity(heli) end)
end

---------------------------------------------------------------------
-- Bungee: 2D-Physik (Schwerkraft + elastisches Seil + Luftwiderstand) entlang der Sprungrichtung.
-- Das Seil wird jedes Frame an Anker und Fußgelenken gepinnt und bleibt vom Anlegen
-- bis zum Lösen auf der Plattform dauerhaft an den Füßen.
---------------------------------------------------------------------
local FOOT_L, FOOT_R = 14201, 52301 -- SKEL_L_Foot / SKEL_R_Foot

local function feetPos(ped)
    local l = GetPedBoneCoords(ped, FOOT_L, 0.0, 0.0, 0.0)
    local r = GetPedBoneCoords(ped, FOOT_R, 0.0, 0.0, 0.0)
    return (l + r) * 0.5
end

--- Seil-Thread: Anfang am Anker, Ende an den Füßen (läuft solange rope.active)
local function ropeKeeper(r, ped)
    CreateThread(function()
        while r.active do
            local feet = feetPos(ped)
            local dist = #(feet - r.anchor)
            -- etwas Durchhang, solange das Seil nicht gespannt ist
            RopeForceLength(r.handle, math.max(1.0, math.max(dist, r.slackLength or dist) + 0.3))
            local n = GetRopeVertexCount(r.handle)
            if n > 1 then
                PinRopeVertex(r.handle, 0, r.anchor.x, r.anchor.y, r.anchor.z)
                PinRopeVertex(r.handle, n - 1, feet.x, feet.y, feet.z)
            end
            Wait(0)
        end
    end)
end

local function playLoop(ped, anim)
    if anim and Utils.loadAnim(anim.dict) then
        TaskPlayAnim(ped, anim.dict, anim.clip, 4.0, -4.0, -1, 1, 0.0, false, false, false)
    end
end

--- Kopf-Richtung -> Pitch (0 = aufrecht, -180 = kopfüber), stetig im Bereich [-200, 20]
local function pitchFor(head, f)
    local p = math.deg(math.atan(-(head.x * f.x + head.y * f.y), head.z))
    if p > 20.0 then p = p - 360.0 end
    return p
end

local function bungee(idx)
    if busy then return end
    local b, p = cfg.Bungee, cfg.Bungee.Platforms[idx]
    if not Utils.confirm(_L('bungee_title'), _L('bungee_confirm', p.label, math.floor(p.ropeLength), Shared.formatMoney(b.price))) then return end
    local method = Utils.choosePayment(b.price)
    if not method then return end
    local ok, err = Utils.call('bungee:start', idx, method)
    if not ok then return err and Utils.notify(err, 'error') end
    busy = true
    local ped = cache.ped
    local heading = p.coords.w
    local f = Shared.forward(heading)
    local platform = p.coords.xyz
    local edge = Shared.offset(platform, heading, 0.0, b.edgeDistance or 1.6, 0.0)
    local anchor = Shared.offset(platform, heading, 0.0, b.anchorOffset.y, b.anchorOffset.z)

    -- Sicherheitscheck: Fallraum unter der Kante (Boden/Wasser) und Seillänge so wählen, dass man nie aufschlägt
    local probeAt = edge + f * 2.0
    local _, gz = GetGroundZFor_3dCoord(probeAt.x, probeAt.y, probeAt.z - 2.0, false)
    local hasWater, wz = GetWaterHeight(probeAt.x, probeAt.y, probeAt.z)
    local floor = math.max(gz or -100.0, hasWater and wz or -100.0)
    local room = anchor.z - floor - (b.safetyMargin or 6.0)
    local k = b.stiffness
    local function lowest(L) return L + (9.81 + math.sqrt(9.81 ^ 2 + 2 * k * 9.81 * L)) / k end
    local L = p.ropeLength
    while L > 5.0 and lowest(L) > room do L = L - 0.5 end
    if L < 8.0 then
        Utils.emit('bungee:end')
        busy = false
        return Utils.notify(_L('bungee_unsafe'), 'error')
    end

    -- 1) Gurte an den Fußgelenken anlegen: ab hier hängt das Seil an den Füßen
    CBridge.disarm()
    SetEntityInvincible(ped, true)
    SetPedCanRagdoll(ped, false)
    RopeLoadTextures()
    while not RopeAreTexturesLoaded() do Wait(0) end
    local rope = { anchor = anchor, active = true }
    rope.handle = AddRope(anchor.x, anchor.y, anchor.z, 0.0, 0.0, 0.0, L + 25.0, b.ropeType or 4, #(feetPos(ped) - anchor) + 2.0, 1.0, 5.0, false, false, false, 1.0, false, 0)
    rope.slackLength = #(feetPos(ped) - anchor) + 2.0
    ropeKeeper(rope, ped)
    lib.progressBar({ duration = 3500, label = _L('bungee_harness'), canCancel = false,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'amb@medic@standing@kneel@base', clip = 'base' } })

    -- 2) Zur Kante gehen, kurz durchatmen, Countdown
    TaskGoStraightToCoord(ped, edge.x, edge.y, edge.z, 1.0, 4000, heading, 0.1)
    local walkEnd = GetGameTimer() + 4000
    while GetGameTimer() < walkEnd and #(GetEntityCoords(ped).xy - edge.xy) > 0.35 do Wait(50) end
    ClearPedTasks(ped)
    SetEntityHeading(ped, heading)
    for i = 3, 1, -1 do
        Utils.notify(tostring(i), 'inform')
        PlaySoundFrontend(-1, '3_2_1', 'HUD_MINI_GAME_SOUNDSET', true)
        Wait(900)
    end
    PlaySoundFrontend(-1, 'GO', 'HUD_MINI_GAME_SOUNDSET', true)
    Utils.notify(_L('bungee_go'), 'success')

    -- 3) Absprung (Schwalbensprung nach vorn) + Physik
    FreezeEntityPosition(ped, true)
    SetEntityCollision(ped, false, false)
    rope.slackLength = nil
    local start = GetEntityCoords(ped)
    -- Position relativ zum Anker: h = horizontal entlang der Sprungrichtung, z = vertikal
    local rel = start - anchor
    local h, z = rel.x * f.x + rel.y * f.y, rel.z
    local vh, vz = b.jumpSpeed or 3.0, 1.6
    local pitch, spin, t = 0.0, 0.0, 0.0
    local hanging, hangTime, winch = false, 0.0, false
    local pose = 'fall'
    playLoop(ped, b.fallAnim)

    while true do
        Wait(0)
        local dt = math.min(GetFrameTime(), 0.033)
        t = t + dt
        -- Kräfte
        local d = math.sqrt(h * h + z * z)
        local ah, az = 0.0, -9.81
        if d > L then
            local stretch = d - L
            local uh, uz = h / d, z / d
            local vr = vh * uh + vz * uz -- Geschwindigkeit in Seilrichtung
            local fspring = k * stretch + (b.ropeDamping or 0.9) * vr
            ah, az = ah - fspring * uh, az - fspring * uz
        end
        local drag = b.airDrag or 0.04
        ah, az = ah - drag * vh * math.abs(vh), az - drag * vz * math.abs(vz)
        vh, vz = vh + ah * dt, vz + az * dt
        h, z = h + vh * dt, z + vz * dt
        -- nie unter den Sicherheitsboden
        local minZ = floor + 2.5 - anchor.z
        if z < minZ then z, vz = minZ, math.max(0.0, vz) end

        local pos = anchor + f * h + vector3(0.0, 0.0, z)
        -- Körperausrichtung: im freien Fall kippt man kopfüber, am Seil zeigt der Kopf vom Anker weg
        local target
        if d > L * 0.85 then
            local head = (pos - anchor) / math.max(d, 0.01)
            target = pitchFor(head, f)
        else
            target = math.max(-180.0, -60.0 - t * 140.0) -- Schwalbensprung: nach vorn abkippen
        end
        pitch = pitch + (target - pitch) * math.min(1.0, dt * 3.5)
        spin = spin + math.sin(t * 0.7) * dt * 6.0 -- leichtes Drehen am Seil
        SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
        SetEntityRotation(ped, pitch, 0.0, heading + spin, 2, false)

        local speed = math.sqrt(vh * vh + vz * vz)
        if not hanging and t > 4.0 and speed < 2.0 and d > L * 0.9 then hanging = true end
        if hanging then
            hangTime = hangTime + dt
            if pose ~= 'hang' then pose = 'hang' playLoop(ped, b.hangAnim) end
            if hangTime > (b.hangTime or 3.0) then winch = true end
        end
        if winch then
            -- 4) Seilwinde zieht den Springer kopfüber nach oben
            -- (statische Dehnung g/k bleibt bestehen -> Ende, sobald das Seil eingeholt ist)
            L = math.max(1.5, L - (b.winchSpeed or 3.0) * dt)
            if L <= 2.0 or d < 3.0 then break end
        end
        if t > 180.0 then break end -- Notbremse
    end

    -- 5) Zurück auf die Plattform: Seil bleibt an den Füßen, bis es gelöst wird
    DoScreenFadeOut(500) Wait(500)
    ClearPedTasks(ped)
    SetEntityRotation(ped, 0.0, 0.0, heading, 2, false)
    local back = Shared.offset(platform, heading, 0.0, -0.4, 0.0)
    SetEntityCoords(ped, back.x, back.y, back.z - 0.95, false, false, false, false)
    SetEntityCollision(ped, true, true)
    FreezeEntityPosition(ped, false)
    rope.slackLength = #(feetPos(ped) - anchor) + 2.0
    DoScreenFadeIn(500)
    lib.progressBar({ duration = 3000, label = _L('bungee_unhook'), canCancel = false,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'amb@medic@standing@kneel@base', clip = 'base' } })
    rope.active = false
    Wait(0)
    DeleteRope(rope.handle)
    RopeUnloadTextures()
    SetPedCanRagdoll(ped, true)
    SetEntityInvincible(ped, false)
    Utils.emit('bungee:end')
    busy = false
    Utils.notify(_L('bungee_done'), 'success')
end

---------------------------------------------------------------------
-- NPCs / Plattformen
---------------------------------------------------------------------
for idx, shop in ipairs(cfg.Shops) do
    local opts = {
        { name = 'fz_sky_buy', label = _L('sky_buy', Shared.formatMoney(cfg.ParachutePrice)), icon = 'parachute-box', onSelect = function()
            local method = Utils.choosePayment(cfg.ParachutePrice)
            if not method then return end
            local ok, err = Utils.call('sky:buy', idx, method)
            if ok then Utils.notify(_L('bought'), 'success') elseif err then Utils.notify(err, 'error') end
        end },
    }
    if cfg.Flight.enabled and not shop.jumpPoint then
        opts[#opts + 1] = { name = 'fz_sky_flight', label = _L('sky_flight', Shared.formatMoney(cfg.Flight.price)), icon = 'helicopter', onSelect = function()
            CreateThread(function() flight(idx) end)
        end, canInteract = function() return not busy end }
    end
    Utils.pedPoint(shop.ped, cfg.PedModel, opts, 'WORLD_HUMAN_AA_COFFEE', { sprite = 94, color = 47, label = shop.label })
    if shop.jumpPoint then
        lib.points.new({ coords = shop.jumpPoint, distance = 8.0,
            onEnter = function() lib.showTextUI(_L('sky_jumppoint'), { icon = 'parachute-box' }) end,
            onExit = function() lib.hideTextUI() end })
    end
end

for idx, p in ipairs(cfg.Bungee.Platforms) do
    Utils.blip(p.coords, 94, 1, _L('bungee_title') .. ' – ' .. p.label)
    Target.addSphere(p.coords.xyz, 1.2, {
        { name = 'fz_bungee', label = _L('bungee_jump', Shared.formatMoney(cfg.Bungee.price)), icon = 'person-falling',
          onSelect = function() CreateThread(function() bungee(idx) end) end, canInteract = function() return not busy end },
    })
end
