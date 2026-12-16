if not Config.EnableClimbing then return end
-- KLETTERN & ZIPLINE (Client): Ausdauer-Leiste, Griff-Skillchecks, Sicherung, Seilbahn-Abfahrt
local cfg = Config.Climbing
local busy = false

local function pathPos(points, s)
    local acc = 0.0
    for i = 2, #points do
        local a, b = points[i - 1].pos, points[i].pos
        local seg = #(b - a)
        if s <= acc + seg then return a + (b - a) * ((s - acc) / seg), i - 1 end
        acc = acc + seg
    end
    return points[#points].pos, #points - 1
end

local function totalLength(points)
    local len = 0.0
    for i = 2, #points do len = len + #(points[i].pos - points[i - 1].pos) end
    return len
end

local function pointDistance(points, idx)
    local acc = 0.0
    for i = 2, idx do acc = acc + #(points[i].pos - points[i - 1].pos) end
    return acc
end

local function climb(idx)
    if busy then return end
    local ok, err = Utils.call('climb:start', idx)
    if not ok then return err and Utils.notify(err, 'error') end
    busy = true
    local route = cfg.Routes[idx]
    local pts = route.points
    local length = totalLength(pts)
    local s, stamina = 0.0, cfg.MaxStamina
    local lastSafe = 0.0 -- letzte Sicherung (Rastpunkt)
    local passed = { [1] = true }
    CBridge.disarm()
    FreezeEntityPosition(cache.ped, true)
    SetEntityHeading(cache.ped, route.heading)
    Utils.playAnim(cache.ped, cfg.ClimbAnim.dict, cfg.ClimbAnim.clip, 1)
    lib.showTextUI(_L('climb_help'), { position = 'left-center' })
    local lastHud, completed = 0, false

    while busy do
        Wait(0)
        DisableControlAction(0, 32, true) DisableControlAction(0, 33, true)
        DisableControlAction(0, 30, true) DisableControlAction(0, 31, true)
        local dt = GetFrameTime()
        local moving = 0
        if IsDisabledControlPressed(0, 32) then moving = 1 elseif IsDisabledControlPressed(0, 33) then moving = -1 end
        local pos, seg = pathPos(pts, s)
        local atRest = false
        for i, p in ipairs(pts) do
            if p.rest and math.abs(pointDistance(pts, i) - s) < 0.6 then atRest = true lastSafe = pointDistance(pts, i) end
        end
        if moving ~= 0 and stamina > 0 then
            local ds = moving * cfg.ClimbSpeed * dt
            s = Shared.clamp(s + ds, 0.0, length)
            stamina = math.max(0.0, stamina - math.abs(ds) * cfg.StaminaDrain)
        else
            stamina = math.min(cfg.MaxStamina, stamina + cfg.StaminaRegen * dt * (atRest and 1.0 or 0.25))
        end
        -- Griff-Skillcheck an jedem neuen Haltepunkt
        local reached = seg + 1
        if not passed[reached] and s >= pointDistance(pts, reached) - 0.05 then
            passed[reached] = true
            if not pts[reached].rest and reached < #pts then
                if not lib.skillCheck({ route.difficulty == 'hard' and 'hard' or 'medium' }, { 'w', 'a', 's', 'd' }) then
                    stamina = math.max(0.0, stamina - 25.0)
                    s = math.max(0.0, s - 1.0)
                    passed[reached] = nil
                    Utils.notify(_L('climb_slip'), 'error')
                end
            end
        end
        pos = pathPos(pts, s)
        SetEntityCoordsNoOffset(cache.ped, pos.x, pos.y, pos.z, false, false, false)
        -- Erschöpft: Sicherung fängt den Sturz bis zum letzten Rastpunkt ab
        if stamina <= 0.0 and not atRest then
            Utils.notify(_L('climb_fall'), 'error')
            local from = s
            local t0 = GetGameTimer()
            while GetGameTimer() - t0 < 700 do
                Wait(0)
                local k = (GetGameTimer() - t0) / 700
                local p = pathPos(pts, from + (lastSafe - from) * k)
                SetEntityCoordsNoOffset(cache.ped, p.x, p.y, p.z, false, false, false)
            end
            s, stamina = lastSafe, cfg.MaxStamina * 0.4
            for i = 1, #pts do if pointDistance(pts, i) > s then passed[i] = nil end end
        end
        if s >= length - 0.05 then completed = true break end
        if IsControlJustPressed(0, 177) then break end
        if GetGameTimer() - lastHud > 100 then
            lastHud = GetGameTimer()
            Utils.hud({ title = route.label, lines = { { label = _L('climb_height'), value = ('%.1f / %.1f m'):format(s, length) } },
                bars = { { label = _L('stamina'), value = math.floor(stamina / cfg.MaxStamina * 100), color = stamina < 25 and '#ef4444' or '#22c55e' } } })
        end
    end
    lib.hideTextUI()
    Utils.hudHide()
    ClearPedTasks(cache.ped)
    FreezeEntityPosition(cache.ped, false)
    if completed then
        local top = pts[#pts].pos + Shared.forward(route.heading) * 0.8
        SetEntityCoords(cache.ped, top.x, top.y, top.z, false, false, false, false)
        local ok2, ms = Utils.call('climb:top')
        if ok2 then Utils.notify(_L('climb_top', Shared.formatTime(ms)), 'success') end
    else
        Utils.emit('climb:abort')
        local b = pts[1].pos
        SetEntityCoords(cache.ped, b.x, b.y, b.z - 0.5, false, false, false, false)
    end
    busy = false
end

local function zipline(idx)
    if busy then return end
    local z = cfg.Routes[idx].zipline
    local ok, err = Utils.call('zip:start', idx)
    if not ok then return err and Utils.notify(err, 'error') end
    busy = true
    local dist = #(z.to - z.from)
    local sag = dist * 0.04
    local a = Utils.spawnObject(`prop_flagpole_1a`, z.from, 0.0, { noCollision = true })
    local b = Utils.spawnObject(`prop_flagpole_1a`, z.to, 0.0, { noCollision = true })
    SetEntityVisible(a, false, false) SetEntityVisible(b, false, false)
    RopeLoadTextures()
    while not RopeAreTexturesLoaded() do Wait(0) end
    local rope = AddRope(z.from.x, z.from.y, z.from.z, 0.0, 0.0, 0.0, dist, 4, dist, dist, 0.5, false, false, true, 1.0, false, 0)
    AttachEntitiesToRope(rope, a, b, z.from.x, z.from.y, z.from.z, z.to.x, z.to.y, z.to.z, dist, false, false, nil, nil)
    CBridge.disarm()
    SetEntityInvincible(cache.ped, true)
    FreezeEntityPosition(cache.ped, true)
    local dir = z.to - z.from
    SetEntityHeading(cache.ped, math.deg(math.atan(-dir.x, dir.y)))
    Utils.playAnim(cache.ped, cfg.ZipAnim.dict, cfg.ZipAnim.clip, 1)
    local t, speed = 0.0, 0.0
    while t < 1.0 do
        Wait(0)
        speed = math.min(cfg.ZipSpeed, speed + 4.0 * GetFrameTime())
        if t > 0.9 then speed = math.max(3.0, speed - 12.0 * GetFrameTime()) end
        t = math.min(1.0, t + speed * GetFrameTime() / dist)
        local p = z.from + dir * t - vector3(0.0, 0.0, 4.0 * t * (1.0 - t) * sag + 1.9)
        SetEntityCoordsNoOffset(cache.ped, p.x, p.y, p.z, false, false, false)
    end
    FreezeEntityPosition(cache.ped, false)
    ClearPedTasks(cache.ped)
    local _, gz = GetGroundZFor_3dCoord(z.to.x, z.to.y, z.to.z, false)
    SetEntityCoords(cache.ped, z.to.x, z.to.y, (gz or z.to.z - 2.0), false, false, false, false)
    SetEntityInvincible(cache.ped, false)
    DeleteRope(rope)
    RopeUnloadTextures()
    Utils.deleteEntity(a) Utils.deleteEntity(b)
    Utils.emit('zip:end')
    busy = false
end

for idx, route in ipairs(cfg.Routes) do
    Utils.blip(route.points[1].pos, 494, 25, _L('climb_title') .. ' – ' .. route.label)
    Target.addSphere(route.points[1].pos, 1.2, {
        { name = 'fz_climb', label = _L('climb_start', route.label), icon = 'mountain', onSelect = function() CreateThread(function() climb(idx) end) end, canInteract = function() return not busy end },
        { name = 'fz_climb_hs', label = _L('highscores'), icon = 'trophy', onSelect = function() Utils.showHighscores('climb:' .. route.id, route.label, true, Shared.formatTime) end },
    })
    if route.zipline then
        Target.addSphere(route.zipline.from, 1.5, {
            { name = 'fz_zip', label = _L('zip_start'), icon = 'person-arrow-down-to-line', onSelect = function() CreateThread(function() zipline(idx) end) end, canInteract = function() return not busy end },
        })
    end
end
