if not Config.EnableDarts then return end
-- DARTS (Client): Zielen mit Sway, Kraft-Anzeige, steckende Pfeile, Live-Scoreboard
local cfg = Config.Darts
local states, stuck = {}, {}
local throwing = false

--- Effektive Blickrichtung der Scheibe: Die Seite, auf der vor der Scheibe Platz ist, wird per Raycast ermittelt.
--- So steht der Werfer immer VOR der Scheibe – auch wenn das Heading in der Config um 180° verdreht ist.
local function probe(from, to)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1, cache.ped, 7)
    local status, hit, coords = GetShapeTestResult(ray)
    while status == 1 do Wait(0) status, hit, coords = GetShapeTestResult(ray) end
    return hit == 1 and #(coords - from) or math.huge
end

local function freeDistance(b, dir)
    local from = b.coords + dir * 0.15
    local to = b.coords + dir * (cfg.ThrowDistance + 0.4)
    -- auf Scheibenhöhe und auf Hüfthöhe (Theken) prüfen
    return math.min(probe(from, to), probe(from - vector3(0.0, 0.0, 0.8), to - vector3(0.0, 0.0, 0.8)))
end

local function hd(b)
    if b._h then return b._h end
    if #(GetEntityCoords(cache.ped) - b.coords) > 40.0 then return b.heading end -- Kollision noch nicht geladen
    local front = freeDistance(b, Shared.forward(b.heading))
    local back = freeDistance(b, Shared.forward(b.heading + 180.0))
    b._h = (back > front + 0.25) and (b.heading + 180.0) % 360.0 or b.heading
    if b._obj and DoesEntityExist(b._obj) then SetEntityHeading(b._obj, (b._h + (cfg.BoardModelOffset or 0.0)) % 360.0) end
    return b._h
end

local function boardWorld(b, x, y)
    -- x = rechts aus Sicht des Werfers (Werfer schaut entgegen dem Board-Heading)
    local f, r = Shared.forward(hd(b)), Shared.right(hd(b))
    return b.coords - r * x + vector3(0.0, 0.0, y) + f * 0.03
end

local function isMember(st)
    if not st then return false end
    for _, p in ipairs(st.players) do if p.src == cache.serverId then return true end end
    return false
end

local function myTurn(idx)
    local st = states[idx]
    return st and st.state == 'playing' and st.players[st.current] and st.players[st.current].src == cache.serverId and st.throwsLeft > 0
end

local function showBoard(st)
    if not isMember(st) then return Utils.boardHide() end
    local rows = {}
    for i, p in ipairs(st.players) do
        rows[i] = { p.name, p.score, table.concat(p.history or {}, ' ') }
    end
    Utils.board({
        title = _L('darts_board', st.mode, st.state == 'lobby' and _L('lobby') or (st.state == 'finished' and _L('finished') or _L('darts_throws_left', st.throwsLeft))),
        columns = { _L('player'), _L('points'), _L('darts_last') },
        rows = rows, highlight = st.state == 'playing' and st.current or nil,
    })
end

---------------------------------------------------------------------
-- Wurfmodus
---------------------------------------------------------------------
local function throwMode(idx)
    if throwing then return end
    throwing = true
    local b = cfg.Boards[idx]
    local f = Shared.forward(hd(b))
    local stand = b.coords + f * cfg.ThrowDistance
    local found, gz = GetGroundZFor_3dCoord(stand.x, stand.y, b.coords.z + 0.5, false)
    SetEntityCoords(cache.ped, stand.x, stand.y, found and gz or b.coords.z - 1.73, false, false, false, false)
    SetEntityHeading(cache.ped, (hd(b) + 180.0) % 360.0)
    FreezeEntityPosition(cache.ped, true)
    CBridge.disarm()

    local camPos = stand - f * 0.35 + vector3(0.0, 0.0, (b.coords.z - stand.z) + 0.15)
    local cam = Utils.createCam(camPos, b.coords, 32.0)
    local ax, ay, power, charging, chargeStart, waitServer = 0.0, 0.0, 0.0, false, 0, false
    local lastHud = 0
    lib.showTextUI(_L('darts_help'), { position = 'left-center' })
    Utils.loadAnim('mini@darts')

    while throwing and myTurn(idx) do
        Wait(0)
        DisableAllControlActions(0)
        EnableControlAction(0, 249, true) -- Push-to-Talk
        local t = GetGameTimer() / 1000.0
        ax = Shared.clamp(ax + GetDisabledControlNormal(0, 1) * 0.05, -0.25, 0.25)
        ay = Shared.clamp(ay - GetDisabledControlNormal(0, 2) * 0.05, -0.25, 0.25)
        local S = cfg.SwayAmount
        local px = ax + math.sin(t * 1.7) * S * 0.6 + math.sin(t * 3.9) * S * 0.4
        local py = ay + math.cos(t * 1.3) * S * 0.5 + math.sin(t * 4.7) * S * 0.3
        local w = boardWorld(b, px, py)
        DrawMarker(28, w.x, w.y, w.z, 0, 0, 0, 0, 0, 0, 0.012, 0.012, 0.012, 255, 40, 40, 220, false, false, 2, false, nil, nil, false)

        if not waitServer then
            if IsDisabledControlPressed(0, 24) then
                if not charging then charging, chargeStart = true, GetGameTimer() end
                power = (math.sin(((GetGameTimer() - chargeStart) / 1000.0) * cfg.PowerSpeed * math.pi - math.pi / 2) + 1.0) / 2.0
            elseif charging then
                charging = false
                -- Ideal-Kraft 75 %: Abweichung verschiebt den Pfeil vertikal
                local fy = py + (power - 0.75) * 0.22
                local fx = px + (math.random() - 0.5) * math.abs(power - 0.75) * 0.08
                TaskPlayAnim(cache.ped, 'mini@darts', 'throw_overlay', 8.0, -8.0, 900, 48, 0.0, false, false, false)
                waitServer = true
                local before = states[idx] and states[idx].throwsLeft
                Utils.emit('darts:throw', fx, fy)
                SetTimeout(1200, function() waitServer = false end)
                CreateThread(function()
                    local timeout = GetGameTimer() + 2000
                    while states[idx] and states[idx].throwsLeft == before and GetGameTimer() < timeout do Wait(50) end
                    waitServer = false
                end)
                power = 0.0
            end
            if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end
        end

        if GetGameTimer() - lastHud > 60 then
            lastHud = GetGameTimer()
            Utils.hud({ title = _L('darts_title'), bars = { { label = _L('power'), value = math.floor(power * 100), color = (power > 0.68 and power < 0.82) and '#22c55e' or '#f59e0b', marker = 75 } } })
        end
    end
    lib.hideTextUI()
    Utils.hudHide()
    Utils.destroyCam(cam)
    FreezeEntityPosition(cache.ped, false)
    throwing = false
end

---------------------------------------------------------------------
-- Events
---------------------------------------------------------------------
Utils.on('client:dartsState', function(st)
    if st == false then
        Utils.boardHide()
        throwing = false
        return
    end
    states[st.idx] = st
    showBoard(st)
    if myTurn(st.idx) and not throwing then CreateThread(function() throwMode(st.idx) end) end
end)

Utils.on('client:dartsHit', function(idx, x, y, label, pts, bust)
    local b = cfg.Boards[idx]
    local pos = boardWorld(b, x, y)
    local dart = Utils.spawnObject(cfg.DartModel, pos, (hd(b) + 180.0) % 360.0, { freeze = true, noCollision = true })
    stuck[idx] = stuck[idx] or {}
    stuck[idx][#stuck[idx] + 1] = dart
    if #(GetEntityCoords(cache.ped) - b.coords) < 6.0 then
        lib.notify({ title = label, description = bust and _L('darts_bust') or _L('darts_points', pts), type = bust and 'error' or 'inform', duration = 1500 })
    end
end)

Utils.on('client:dartsClear', function(idx)
    for _, obj in ipairs(stuck[idx] or {}) do Utils.deleteEntity(obj) end
    stuck[idx] = {}
end)

---------------------------------------------------------------------
-- Menü & Props
---------------------------------------------------------------------
local function openMenu(idx)
    local st = states[idx]
    local member = isMember(st)
    local opts = {}
    if not member then
        opts[#opts + 1] = { title = _L('darts_join'), icon = 'right-to-bracket', disabled = st and st.state ~= 'lobby', onSelect = function()
            local ok, err = Utils.call('darts:join', idx)
            if not ok and err then Utils.notify(err, 'error') end
        end }
    else
        if st.host == cache.serverId and st.state == 'lobby' then
            for _, m in ipairs(cfg.Modes) do
                opts[#opts + 1] = { title = _L('darts_start', m), icon = 'play', onSelect = function() Utils.call('darts:start', m) end }
            end
        end
        if myTurn(idx) and not throwing then
            opts[#opts + 1] = { title = _L('darts_throw'), icon = 'bullseye', onSelect = function() CreateThread(function() throwMode(idx) end) end }
        end
        opts[#opts + 1] = { title = _L('leave'), icon = 'right-from-bracket', onSelect = function() Utils.emit('darts:leave') end }
    end
    lib.registerContext({ id = 'fz_darts', title = ('%s – %s'):format(_L('darts_title'), cfg.Boards[idx].label), options = opts })
    lib.showContext('fz_darts')
end

for idx, b in ipairs(cfg.Boards) do
    local options = { { name = 'fz_darts', label = _L('darts_title'), icon = 'bullseye', distance = 3.5, onSelect = function() openMenu(idx) end } }
    if cfg.SpawnBoard then
        Utils.propPoint(cfg.BoardModel, b.coords, b.heading, options, 40.0, function(obj)
            b._obj = obj
            SetEntityHeading(obj, (hd(b) + (cfg.BoardModelOffset or 0.0)) % 360.0)
        end, function()
            for _, obj in ipairs(stuck[idx] or {}) do Utils.deleteEntity(obj) end
            stuck[idx] = {}
        end)
    else
        Target.addSphere(b.coords, 0.6, options)
    end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, list in pairs(stuck) do for _, o in ipairs(list) do Utils.deleteEntity(o) end end
end)
