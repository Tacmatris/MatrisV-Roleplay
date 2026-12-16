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
-- Bungee (physikbasiert: Feder-Dämpfer + sichtbares Seil)
---------------------------------------------------------------------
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
    local platform = p.coords.xyz
    local edge = Shared.offset(platform, heading, 0.0, 2.2, 0.0)
    local anchorPos = Shared.offset(platform, heading, 0.0, 1.0, 1.5)

    -- maximale Fallhöhe (Boden/Wasser unter der Kante)
    local _, gz = GetGroundZFor_3dCoord(edge.x, edge.y, edge.z - 2.0, false)
    local hasWater, wz = GetWaterHeight(edge.x, edge.y, edge.z)
    local floor = math.max(gz or -100.0, hasWater and wz or -100.0)
    local maxDrop = edge.z - floor
    local L = math.min(p.ropeLength, maxDrop - 10.0)
    if L < 8.0 then
        Utils.emit('bungee:end')
        busy = false
        return Utils.notify(_L('bungee_unsafe'), 'error')
    end

    -- Seil
    local anchor = Utils.spawnObject(b.anchorModel, anchorPos, heading, { noCollision = true })
    SetEntityVisible(anchor, false, false)
    RopeLoadTextures()
    while not RopeAreTexturesLoaded() do Wait(0) end
    local rope = AddRope(anchorPos.x, anchorPos.y, anchorPos.z, 0.0, 0.0, 0.0, 2.0, 4, L + 20.0, 0.5, 0.5, false, false, false, 1.0, false, 0)

    CBridge.disarm()
    SetEntityInvincible(ped, true)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, false)
    SetEntityCollision(ped, false, false)
    SetEntityHeading(ped, heading)
    AttachEntitiesToRope(rope, anchor, ped, anchorPos.x, anchorPos.y, anchorPos.z, edge.x, edge.y, edge.z, L, false, false, nil, nil)
    Utils.loadAnim('skydive@base')

    -- Absprung-Bogen
    local t0 = GetGameTimer()
    while GetGameTimer() - t0 < 600 do
        Wait(0)
        local k = (GetGameTimer() - t0) / 600.0
        local pos = platform + (edge - platform) * k + vector3(0.0, 0.0, math.sin(k * math.pi) * 0.6)
        SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
    end
    TaskPlayAnim(ped, 'skydive@base', 'free_idle', 8.0, -8.0, -1, 1, 0.0, false, false, false)

    -- Feder-Dämpfer-Simulation (y = Tiefe unter der Kante)
    local y, v, bounces, lastV = 0.0, 0.0, 0, 0.0
    local g, k, c = 9.81, b.stiffness, (1.0 - b.damping) * 6.0
    while true do
        Wait(0)
        local dt = math.min(GetFrameTime(), 0.05)
        local a = g
        if y > L then a = g - k * (y - L) - c * v end
        v = v + a * dt
        y = y + v * dt
        if lastV > 0 and v <= 0 then bounces = bounces + 1 end
        lastV = v
        local pos = edge - vector3(0.0, 0.0, y)
        SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
        SetEntityRotation(ped, v > 0 and 180.0 or 160.0, 0.0, heading, 2, false)
        RopeForceLength(rope, math.max(1.0, y + 1.5))
        if bounces >= b.bounces and math.abs(v) < 1.5 and y > L then break end
    end

    -- Zurückziehen
    while y > 0.0 do
        Wait(0)
        y = y - b.winchSpeed * GetFrameTime()
        local pos = edge - vector3(0.0, 0.0, math.max(y, 0.0))
        SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
        SetEntityRotation(ped, 170.0, 0.0, heading, 2, false)
        RopeForceLength(rope, math.max(1.0, y + 1.5))
    end
    SetEntityRotation(ped, 0.0, 0.0, heading, 2, false)
    SetEntityCoords(ped, platform.x, platform.y, platform.z - 0.9, false, false, false, false)
    ClearPedTasks(ped)
    DeleteRope(rope)
    RopeUnloadTextures()
    Utils.deleteEntity(anchor)
    SetEntityCollision(ped, true, true)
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
