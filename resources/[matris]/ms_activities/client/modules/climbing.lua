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

--- Wand vor dem Kletterer suchen: liefert Position mit Abstand zur Wand und Blickrichtung zur Wand
local function wallFit(pos, heading)
    local f = Shared.forward(heading)
    local from, to = pos - f * 1.5, pos + f * 2.5
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1, cache.ped, 7)
    local status, hit, coords, normal = GetShapeTestResult(ray)
    while status == 1 do Wait(0) status, hit, coords, normal = GetShapeTestResult(ray) end
    if hit ~= 1 or not normal or math.abs(normal.z) > 0.85 then return pos, heading end
    local n2 = vector3(normal.x, normal.y, 0.0)
    if #n2 < 0.05 then return pos, heading end
    n2 = n2 / #n2
    local wallHeading = math.deg(math.atan(n2.x, -n2.y)) -- Blick in die Wand (entgegen der Normalen)
    return vector3(coords.x, coords.y, pos.z) + n2 * cfg.WallDistance, wallHeading
end

local function lerpAngle(a, b, k)
    local d = ((b - a + 540.0) % 360.0) - 180.0
    return a + d * k
end

local PELVIS = 11816

local function climb(idx)
    if busy then return end
    local ok, err = Utils.call('climb:start', idx)
    if not ok then return err and Utils.notify(err, 'error') end
    busy = true
    local route = cfg.Routes[idx]
    local pts = route.points
    local length = totalLength(pts)
    local s, stamina = 0.0, cfg.MaxStamina
    local lastSafe = 0.0 -- letzter Rastpunkt (Sicherung)
    local passed = { [1] = true }
    local ped = cache.ped
    local A = cfg.ClimbAnim
    local useLadder = Utils.loadAnim(A.dict)
    if not useLadder then Utils.loadAnim(A.fallbackDict) end
    CBridge.disarm()
    FreezeEntityPosition(ped, true)
    SetEntityCollision(ped, false, false)

    -- Sicherungsseil (Top-Rope): Anker über dem Ausstieg -> Klettergurt
    local top = pts[#pts].pos + vector3(0.0, 0.0, 1.5)
    RopeLoadTextures()
    while not RopeAreTexturesLoaded() do Wait(0) end
    local rope = AddRope(top.x, top.y, top.z, 0.0, 0.0, 0.0, length + 10.0, 4, length + 2.0, 0.5, 5.0, false, false, false, 1.0, false, 0)
    local ropeOn = true
    CreateThread(function()
        while ropeOn do
            local harness = GetPedBoneCoords(ped, PELVIS, 0.0, 0.0, 0.0)
            local n = GetRopeVertexCount(rope)
            RopeForceLength(rope, #(top - harness) + 0.2)
            if n > 1 then
                PinRopeVertex(rope, 0, top.x, top.y, top.z)
                PinRopeVertex(rope, n - 1, harness.x, harness.y, harness.z)
            end
            Wait(0)
        end
    end)

    local heading = route.heading
    local function place(at, smooth)
        local p, h = wallFit(at, heading)
        heading = smooth and lerpAngle(heading, h, 0.2) or h
        SetEntityCoordsNoOffset(ped, p.x, p.y, p.z, false, false, false)
        SetEntityHeading(ped, heading)
    end
    local function anim(clip, loop)
        if useLadder then
            TaskPlayAnim(ped, A.dict, clip, 4.0, -4.0, loop and -1 or A.moveTime, loop and 1 or 2, 0.0, false, false, false)
        else
            TaskPlayAnim(ped, A.fallbackDict, A.fallbackClip, 4.0, -4.0, -1, 1, 0.0, false, false, false)
        end
    end
    place(pathPos(pts, 0.0), false)
    anim(A.idle, true)
    lib.showTextUI(_L('climb_help'), { position = 'left-center' })
    local lastHud, completed, hand = 0, false, 0
    local move -- { from, to, t0, dur }

    while busy do
        Wait(0)
        DisableControlAction(0, 32, true) DisableControlAction(0, 33, true)
        DisableControlAction(0, 30, true) DisableControlAction(0, 31, true)
        DisableControlAction(0, 22, true) DisableControlAction(0, 21, true)
        local dt = GetFrameTime()
        local atRest = false
        for i, p in ipairs(pts) do
            if p.rest and math.abs(pointDistance(pts, i) - s) < 0.6 then atRest = true lastSafe = pointDistance(pts, i) end
        end

        if move then
            -- laufender Kletterzug: Körper folgt der Hand nach oben/unten
            local k = math.min(1.0, (GetGameTimer() - move.t0) / move.dur)
            local e = k < 0.5 and 2 * k * k or 1 - ((-2 * k + 2) ^ 2) / 2
            s = move.from + (move.to - move.from) * e
            place(pathPos(pts, s), true)
            if k >= 1.0 then move = nil anim(A.idle, true) end
        else
            local dir = IsDisabledControlPressed(0, 32) and 1 or (IsDisabledControlPressed(0, 33) and -1 or 0)
            local cost = cfg.StepHeight * cfg.StaminaDrain
            if dir ~= 0 and (dir < 0 or stamina >= cost) then
                local to = Shared.clamp(s + dir * cfg.StepHeight, 0.0, length)
                if to ~= s then
                    hand = 1 - hand
                    move = { from = s, to = to, t0 = GetGameTimer(), dur = A.moveTime }
                    anim(hand == 0 and A.left or A.right, false)
                    if dir > 0 then stamina = stamina - cost end
                end
            else
                -- festhalten: langsame Erholung, an Rastpunkten schneller
                stamina = math.min(cfg.MaxStamina, stamina + cfg.StaminaRegen * dt * (atRest and 1.0 or 0.2))
                if not atRest then stamina = math.max(0.0, stamina - cfg.HoldDrain * dt) end
            end
        end

        -- Griff-Skillcheck an jedem neuen Haltepunkt
        local _, seg = pathPos(pts, s)
        local reached = seg + 1
        if not move and not passed[reached] and s >= pointDistance(pts, reached) - 0.05 then
            passed[reached] = true
            if not pts[reached].rest and reached < #pts then
                if not lib.skillCheck({ route.difficulty == 'hard' and 'hard' or 'medium' }, { 'w', 'a', 's', 'd' }) then
                    stamina = math.max(0.0, stamina - 25.0)
                    passed[reached] = nil
                    Utils.notify(_L('climb_slip'), 'error')
                    move = { from = s, to = math.max(0.0, s - 1.0), t0 = GetGameTimer(), dur = 350 }
                end
            end
        end

        -- Erschöpft: Sturz ins Seil bis unter den letzten Rastpunkt, kurzes Auspendeln
        if stamina <= 0.0 and not atRest and not move then
            Utils.notify(_L('climb_fall'), 'error')
            ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.25)
            if useLadder then TaskPlayAnim(ped, A.fallDict, A.fallClip, 8.0, -4.0, -1, 1, 0.0, false, false, false) end
            local from, target = s, math.max(0.0, lastSafe - 0.8)
            local t0 = GetGameTimer()
            while GetGameTimer() - t0 < 900 do
                Wait(0)
                local k = (GetGameTimer() - t0) / 900
                local fall = from + (target - from) * (k * k)               -- beschleunigter Fall
                local swing = math.sin(k * math.pi * 3.0) * (1.0 - k) * 0.35 -- Pendeln im Seil
                local p = wallFit(pathPos(pts, fall), heading) - Shared.forward(heading) * math.abs(swing)
                SetEntityCoordsNoOffset(ped, p.x, p.y, p.z, false, false, false)
            end
            s, stamina = target, cfg.MaxStamina * 0.4
            for i = 1, #pts do if pointDistance(pts, i) > s then passed[i] = nil end end
            place(pathPos(pts, s), false)
            anim(A.idle, true)
        end
        if s >= length - 0.05 and not move then completed = true break end
        if IsControlJustPressed(0, 177) then break end
        if GetGameTimer() - lastHud > 100 then
            lastHud = GetGameTimer()
            Utils.hud({ title = route.label, lines = { { label = _L('climb_height'), value = ('%.1f / %.1f m'):format(s, length) } },
                bars = { { label = _L('stamina'), value = math.floor(stamina / cfg.MaxStamina * 100), color = stamina < 25 and '#ef4444' or '#22c55e' } } })
        end
    end
    lib.hideTextUI()
    Utils.hudHide()
    if completed then
        -- Ausstieg: über die Kante ziehen
        if useLadder and A.topClip then TaskPlayAnim(ped, A.dict, A.topClip, 4.0, -4.0, 1500, 2, 0.0, false, false, false) Wait(1200) end
        DoScreenFadeOut(300) Wait(300)
    end
    ropeOn = false
    Wait(0)
    DeleteRope(rope)
    RopeUnloadTextures()
    ClearPedTasks(ped)
    SetEntityCollision(ped, true, true)
    FreezeEntityPosition(ped, false)
    if completed then
        local topPos = pts[#pts].pos + Shared.forward(heading) * 0.8
        SetEntityCoords(ped, topPos.x, topPos.y, topPos.z, false, false, false, false)
        DoScreenFadeIn(400)
        local ok2, ms = Utils.call('climb:top')
        if ok2 then Utils.notify(_L('climb_top', Shared.formatTime(ms)), 'success') end
    else
        Utils.emit('climb:abort')
        local b = pts[1].pos - Shared.forward(heading) * 0.6
        SetEntityCoords(ped, b.x, b.y, b.z - 0.5, false, false, false, false)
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
