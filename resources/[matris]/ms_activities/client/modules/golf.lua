if not Config.EnableGolf then return end
-- GOLF & MINIGOLF (Client): Schlagkraft-Leiste, Flugbahn-Vorschau, Bälle, Scorekarte
local cfg = Config.Golf
local round, balls, flag = nil, {}, nil
local swinging = false
local GRAVITY = 9.81

local function groundZ(pos)
    local ok, z = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 3.0, false)
    return ok and z or pos.z
end

local function me()
    if not round then return end
    for i, p in ipairs(round.players) do if p.src == cache.serverId then return p, i end end
end

---------------------------------------------------------------------
-- Ballflug-Simulation (Vorschau & echter Schlag identisch)
---------------------------------------------------------------------
local function simulate(from, heading, club, power, holePos)
    local c = cfg.Clubs[club]
    local dist = c.maxDist * power
    local dir = Shared.forward(heading)
    local path = { from }
    local pos = from
    local holed = false

    if c.loft > 0.0 then
        local theta = math.rad(c.loft)
        local v = math.sqrt(math.max(dist, 0.1) * GRAVITY / math.sin(2.0 * theta))
        local vel = dir * (v * math.cos(theta)) + vector3(0.0, 0.0, v * math.sin(theta))
        local dt = 0.05
        for _ = 1, 400 do
            local nextPos = pos + vel * dt
            vel = vel - vector3(0.0, 0.0, GRAVITY * dt)
            local gz = groundZ(nextPos)
            if vel.z < 0 and nextPos.z <= gz + 0.02 then
                pos = vector3(nextPos.x, nextPos.y, gz + 0.02)
                path[#path + 1] = pos
                break
            end
            pos = nextPos
            path[#path + 1] = pos
        end
    end
    -- Rollen
    local roll = c.loft > 0.0 and dist * c.roll or dist
    local step = 0.25
    local n = math.floor(roll / step)
    for i = 1, n do
        local nextPos = pos + dir * step
        pos = vector3(nextPos.x, nextPos.y, groundZ(nextPos) + 0.02)
        if i % 2 == 0 or i == n then path[#path + 1] = pos end
        local remaining = (n - i) * step
        if holePos and #(vector2(pos.x, pos.y) - vector2(holePos.x, holePos.y)) <= cfg.HoleRadius and remaining < 4.0 then
            holed = true
            path[#path + 1] = vector3(holePos.x, holePos.y, groundZ(holePos) - 0.05)
            break
        end
    end
    return path, holed
end

---------------------------------------------------------------------
-- Darstellung
---------------------------------------------------------------------
local function clearBalls()
    for _, b in pairs(balls) do Utils.deleteEntity(b) end
    balls = {}
    if flag then Utils.deleteEntity(flag) flag = nil end
end

local function renderState()
    if not round then return clearBalls() end
    local h = round.holes[round.hole]
    if h then
        local hz = vector3(h.hole.x, h.hole.y, groundZ(h.hole))
        if not flag then flag = Utils.spawnObject(cfg.FlagModel, hz, 0.0) else SetEntityCoords(flag, hz.x, hz.y, hz.z) end
    end
    for _, p in ipairs(round.players) do
        if not balls[p.src] then balls[p.src] = Utils.spawnObject(cfg.BallModel, p.ball, 0.0, { noCollision = true }) end
        local z = groundZ(p.ball) + 0.02
        SetEntityCoords(balls[p.src], p.ball.x, p.ball.y, z, false, false, false, false)
        SetEntityVisible(balls[p.src], not p.done, false)
    end
    local cols = { _L('player') }
    for i = 1, #round.holes do cols[#cols + 1] = tostring(i) end
    cols[#cols + 1] = _L('total')
    local rows, par = {}, { 'Par' }
    local parTotal = 0
    for i, hh in ipairs(round.holes) do par[#par + 1] = hh.par parTotal = parTotal + hh.par end
    par[#par + 1] = parTotal
    rows[1] = par
    for _, p in ipairs(round.players) do
        local row, total = { p.name }, 0
        for i = 1, #round.holes do
            local s = p.scores[i]
            row[#row + 1] = s or (i == round.hole and p.strokes > 0 and ('(%d)'):format(p.strokes) or '-')
            total = total + (s or 0)
        end
        row[#row + 1] = total
        rows[#rows + 1] = row
    end
    Utils.board({ title = (round.type == 'golf' and _L('golf_title') or _L('minigolf_title')) .. ' – ' .. _L('golf_hole', round.hole, #round.holes),
        columns = cols, rows = rows, highlight = round.state == 'playing' and round.turn + 1 or nil, compact = #round.holes > 6 })
end

---------------------------------------------------------------------
-- Schlag
---------------------------------------------------------------------
local function chooseClub()
    if round.type == 'minigolf' then return 'putter' end
    local opts, chosen = {}, nil
    for key, c in pairs(cfg.Clubs) do
        opts[#opts + 1] = { value = key, label = ('%s (%dm)'):format(c.label, math.floor(c.maxDist)) }
    end
    local input = lib.inputDialog(_L('golf_club'), { { type = 'select', label = _L('golf_club'), options = opts, required = true, default = 'iron' } })
    chosen = input and input[1]
    return chosen
end

local function swing()
    local p, idx = me()
    if swinging or not p or round.state ~= 'playing' or round.turn ~= idx then return end
    local ballPos = vector3(p.ball.x, p.ball.y, groundZ(p.ball) + 0.02)
    if #(GetEntityCoords(cache.ped) - ballPos) > 2.5 then return Utils.notify(_L('golf_go_to_ball'), 'error') end
    local club = chooseClub()
    if not club then return end
    swinging = true
    local c = cfg.Clubs[club]
    local holePos = round.holes[round.hole].hole
    local heading = (math.deg(math.atan(-(holePos.x - ballPos.x), holePos.y - ballPos.y)) + 360.0) % 360.0
    CBridge.disarm()
    local clubProp = Utils.attachProp(cache.ped, c.prop, 28422, vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0))
    local stage, power, t0 = 'aim', 0.0, 0
    lib.showTextUI(_L('golf_help'), { position = 'left-center' })
    local lastHud, lastSim, path = 0, 0, nil

    while swinging do
        Wait(0)
        DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)
        DisableControlAction(0, 30, true) DisableControlAction(0, 31, true)
        DisableControlAction(0, 22, true)
        if IsDisabledControlPressed(0, 34) or IsControlPressed(0, 174) then heading = heading + 0.6 end
        if IsDisabledControlPressed(0, 35) or IsControlPressed(0, 175) then heading = heading - 0.6 end
        heading = heading % 360.0
        local stand = ballPos - Shared.right(heading) * 0.55 - vector3(0.0, 0.0, 0.02)
        SetEntityCoordsNoOffset(cache.ped, stand.x, stand.y, groundZ(stand), false, false, false)
        SetEntityHeading(cache.ped, (heading - 90.0) % 360.0)

        if stage == 'power' then
            power = (math.sin(((GetGameTimer() - t0) / 1000.0) * 1.4 * math.pi - math.pi / 2) + 1.0) / 2.0
        end
        local previewPower = stage == 'aim' and 0.75 or power
        if not path or GetGameTimer() - lastSim > 90 then
            lastSim = GetGameTimer()
            path = simulate(ballPos, heading, club, math.max(previewPower, 0.05), holePos)
        end
        for i = 2, #path do
            local a, b = path[i - 1], path[i]
            DrawLine(a.x, a.y, a.z + 0.05, b.x, b.y, b.z + 0.05, 255, 255, 255, 180)
        end
        local last = path[#path]
        DrawMarker(25, last.x, last.y, last.z + 0.03, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 1.0, 255, 220, 60, 160, false, false, 2, false, nil, nil, false)

        if IsDisabledControlJustPressed(0, 22) then
            if stage == 'aim' then stage, t0 = 'power', GetGameTimer()
            else
                -- Schlag ausführen
                lib.hideTextUI()
                Utils.loadAnim(cfg.AnimDict)
                TaskPlayAnim(cache.ped, cfg.AnimDict, c.anim, 8.0, -8.0, 1800, 0, 0.0, false, false, false)
                Wait(700)
                local finalPath, holed = simulate(ballPos, heading, club, math.max(power, 0.02), holePos)
                local ball = balls[cache.serverId]
                for i = 2, #finalPath do
                    local a, b = finalPath[i - 1], finalPath[i]
                    local steps = math.max(1, math.floor(#(b - a) / 0.8))
                    for s = 1, steps do
                        local pos = a + (b - a) * (s / steps)
                        if ball then SetEntityCoordsNoOffset(ball, pos.x, pos.y, pos.z, false, false, false) end
                        Wait(0)
                    end
                end
                local to = finalPath[#finalPath]
                Utils.emit('golf:shot', club, ballPos, vector3(to.x, to.y, to.z), holed)
                if holed then PlaySoundFrontend(-1, 'Hole_In_One', 'HUD_MINI_GAME_SOUNDSET', true) end
                break
            end
        end
        if IsControlJustPressed(0, 177) then break end
        if GetGameTimer() - lastHud > 50 then
            lastHud = GetGameTimer()
            local dist = #(vector2(holePos.x, holePos.y) - vector2(ballPos.x, ballPos.y))
            Utils.hud({ title = c.label, lines = { { label = _L('golf_distance'), value = ('%.1f m'):format(dist) } },
                bars = { { label = _L('power'), value = math.floor((stage == 'aim' and 0 or power) * 100), color = '#22c55e' } } })
        end
    end
    lib.hideTextUI()
    Utils.hudHide()
    Utils.deleteEntity(clubProp)
    ClearPedTasks(cache.ped)
    swinging = false
end

---------------------------------------------------------------------
-- Markierungen: Loch & Bälle als 3D-Marker und Blips auf der Minimap
-- (Schleife läuft nur während einer Runde)
---------------------------------------------------------------------
local blips, markerLoop = {}, false

local function setBlip(key, pos, sprite, color, scale, label)
    local b = blips[key]
    if not b or not DoesBlipExist(b) then
        b = AddBlipForCoord(pos.x, pos.y, pos.z)
        SetBlipSprite(b, sprite)
        SetBlipColour(b, color)
        SetBlipScale(b, scale)
        SetBlipAsShortRange(b, false)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(label)
        EndTextCommandSetBlipName(b)
        blips[key] = b
    else
        SetBlipCoords(b, pos.x, pos.y, pos.z)
    end
end

local function clearBlips()
    for k, b in pairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end blips[k] = nil end
end

local function updateBlips()
    if not round then return clearBlips() end
    local h = round.holes[round.hole]
    if h then setBlip('hole', h.hole, cfg.Markers.holeBlip, cfg.Markers.holeBlipColor, 0.9, _L('golf_blip_hole', round.hole)) end
    if h and h.tee then setBlip('tee', h.tee, cfg.Markers.teeBlip, cfg.Markers.teeBlipColor, 0.7, _L('golf_blip_tee', round.hole)) end
    local seen = {}
    for _, p in ipairs(round.players) do
        local key = 'ball' .. p.src
        seen[key] = true
        if p.done then
            if blips[key] then RemoveBlip(blips[key]) blips[key] = nil end
        else
            local mine = p.src == cache.serverId
            setBlip(key, p.ball, cfg.Markers.ballBlip, mine and cfg.Markers.ownBallColor or 0, mine and 0.75 or 0.55,
                mine and _L('golf_blip_ball') or _L('golf_blip_ball_of', p.name))
        end
    end
    for k, b in pairs(blips) do
        if k:sub(1, 4) == 'ball' and not seen[k] then RemoveBlip(b) blips[k] = nil end
    end
end

local function startMarkerLoop()
    if markerLoop then return end
    markerLoop = true
    CreateThread(function()
        local M = cfg.Markers
        while round do
            local h = round.holes[round.hole]
            local ped = GetEntityCoords(cache.ped)
            local sleep = 500
            if h then
                local hz = vector3(h.hole.x, h.hole.y, groundZ(h.hole))
                local d = #(ped - hz)
                if d < M.drawDistance then
                    sleep = 0
                    -- Ring um das Loch + Lichtsäule zur Orientierung aus der Ferne
                    DrawMarker(1, hz.x, hz.y, hz.z - 0.02, 0, 0, 0, 0, 0, 0, cfg.HoleRadius * 4, cfg.HoleRadius * 4, 0.05, 250, 220, 50, 170, false, false, 2, false, nil, nil, false)
                    DrawMarker(1, hz.x, hz.y, hz.z, 0, 0, 0, 0, 0, 0, 0.25, 0.25, d > 25.0 and 25.0 or 3.0, 250, 220, 50, d > 25.0 and 90 or 60, false, false, 2, false, nil, nil, false)
                end
                if h.tee and round.players[1] then
                    local tz = vector3(h.tee.x, h.tee.y, groundZ(h.tee))
                    if #(ped - tz) < 40.0 then
                        sleep = 0
                        DrawMarker(25, tz.x, tz.y, tz.z + 0.02, 0, 0, 0, 0, 0, 0, 1.6, 1.6, 1.0, 60, 160, 255, 120, false, false, 2, false, nil, nil, false)
                    end
                end
            end
            for _, p in ipairs(round.players) do
                if not p.done then
                    local bz = vector3(p.ball.x, p.ball.y, groundZ(p.ball))
                    if #(ped - bz) < M.drawDistance then
                        sleep = 0
                        local mine = p.src == cache.serverId
                        local r, g, b = 255, 255, 255
                        if mine then r, g, b = 60, 220, 90 end
                        -- Pfeil über dem Ball (hüpft leicht) + Ring am Boden
                        local bob = math.sin(GetGameTimer() / 300.0) * 0.08
                        DrawMarker(2, bz.x, bz.y, bz.z + 0.9 + bob, 0, 0, 0, 180.0, 0, 0, 0.3, 0.3, 0.3, r, g, b, 200, false, true, 2, false, nil, nil, false)
                        DrawMarker(25, bz.x, bz.y, bz.z + 0.02, 0, 0, 0, 0, 0, 0, 0.6, 0.6, 1.0, r, g, b, 140, false, false, 2, false, nil, nil, false)
                    end
                end
            end
            Wait(sleep)
        end
        markerLoop = false
    end)
end

---------------------------------------------------------------------
-- Rundensteuerung
---------------------------------------------------------------------
local turnPoint
Utils.on('client:golfState', function(st)
    if st == false then
        round = nil
        clearBalls()
        clearBlips()
        Utils.boardHide()
        if turnPoint then turnPoint:remove() turnPoint = nil end
        return
    end
    local prevHole = round and round.hole
    round = st
    if prevHole and prevHole ~= st.hole and flag then Utils.deleteEntity(flag) flag = nil end
    renderState()
    updateBlips()
    startMarkerLoop()
    local p, idx = me()
    if st.state == 'playing' and p and st.turn == idx then
        Utils.notify(_L('golf_your_turn'), 'inform')
        SetNewWaypoint(p.ball.x, p.ball.y)
        if turnPoint then turnPoint:remove() end
        turnPoint = lib.points.new({ coords = p.ball, distance = 2.5,
            onEnter = function() lib.showTextUI(_L('golf_address'), { icon = 'golf-ball-tee' }) end,
            onExit = function() lib.hideTextUI() end,
            nearby = function() if IsControlJustReleased(0, 38) and not swinging then lib.hideTextUI() CreateThread(swing) end end })
    elseif turnPoint then
        turnPoint:remove() turnPoint = nil
        lib.hideTextUI()
    end
end)

local function roundMenu(kind, courseId)
    local opts = {}
    if round then
        if round.host == cache.serverId and round.state == 'lobby' then
            opts[#opts + 1] = { title = _L('start_round'), icon = 'play', onSelect = function() Utils.call('golf:start') end }
        end
        opts[#opts + 1] = { title = _L('leave'), icon = 'right-from-bracket', onSelect = function() Utils.emit('golf:leave') end }
    else
        opts[#opts + 1] = { title = _L('golf_create'), description = kind == 'golf' and _L('golf_fee', Shared.formatMoney(cfg.GreenFee)) or nil, icon = 'plus', onSelect = function()
            local method = kind == 'golf' and Utils.choosePayment(cfg.GreenFee) or 'cash'
            if not method then return end
            local ok, err = Utils.call('golf:create', kind, courseId, method)
            if not ok and err then Utils.notify(err, 'error') end
        end }
        for _, l in ipairs(Utils.call('golf:lobbies', kind, courseId) or {}) do
            opts[#opts + 1] = { title = _L('golf_join', l.host), description = _L('players_count', l.count, cfg.MaxPlayers), icon = 'users', onSelect = function()
                local method = kind == 'golf' and Utils.choosePayment(cfg.GreenFee) or 'cash'
                if not method then return end
                local ok, err = Utils.call('golf:join', l.id, method)
                if not ok and err then Utils.notify(err, 'error') end
            end }
        end
        if kind == 'golf' then
            opts[#opts + 1] = { title = _L('highscores'), icon = 'trophy', onSelect = function() Utils.showHighscores('golf', _L('golf_title'), true, function(s) return _L('strokes', s) end) end }
        end
    end
    lib.registerContext({ id = 'fz_golf', title = kind == 'golf' and _L('golf_title') or _L('minigolf_title'), options = opts })
    lib.showContext('fz_golf')
end

Utils.pedPoint(cfg.StartPoint, `a_m_y_golfer_01`, {
    { name = 'fz_golf', label = _L('golf_title'), icon = 'golf-ball-tee', onSelect = function() roundMenu('golf') end },
}, 'WORLD_HUMAN_GOLF_PLAYER', { sprite = 109, color = 2, label = _L('golf_title') })

-- Minigolf-Bahn (platzierbar)
Placeables.registerKind('minigolf', {
    model = cfg.Minigolf.Model,
    label = _L('minigolf_title'),
    options = function(obj)
        return { { name = 'fz_minigolf', label = _L('minigolf_title'), icon = 'golf-ball-tee', onSelect = function() roundMenu('minigolf', obj.id) end } }
    end,
    onSpawn = function(obj)
        obj.flags = {}
        for i, h in ipairs(obj.data.holes or {}) do
            local pos = Shared.offset(obj.coords, obj.heading + h.angle, 0.0, h.length, 0.0)
            pos = vector3(pos.x, pos.y, groundZ(pos))
            obj.flags[i] = Utils.spawnObject(cfg.FlagModel, pos, 0.0)
        end
    end,
    onDespawn = function(obj)
        for _, f in ipairs(obj.flags or {}) do Utils.deleteEntity(f) end
        obj.flags = nil
    end,
})

AddEventHandler('onResourceStop', function(res) if res == RES then clearBalls() clearBlips() end end)
