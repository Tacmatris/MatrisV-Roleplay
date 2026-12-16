if not Config.EnableDarts then return end
-- DARTS (Server): Lobby, Zugreihenfolge, Punkteberechnung (501/301, Double-Out)
local cfg = Config.Darts
local games, playerBoard = {}, {}

local function newGame(idx)
    games[idx] = { idx = idx, state = 'lobby', host = nil, mode = cfg.Modes[1], players = {}, current = 1, throwsLeft = 3, lastAction = os.time() }
    return games[idx]
end

local function members(g)
    local list = {}
    for _, p in ipairs(g.players) do list[#list + 1] = p.src end
    return list
end

local function spectators(g)
    return FZ.nearPlayers(cfg.Boards[g.idx].coords, 25.0)
end

local function publicState(g)
    local players = {}
    for i, p in ipairs(g.players) do
        players[i] = { src = p.src, name = p.name, score = p.score, history = p.history }
    end
    return { idx = g.idx, state = g.state, host = g.host, mode = g.mode, players = players, current = g.current, throwsLeft = g.throwsLeft }
end

local function broadcast(g)
    local state, sent = publicState(g), {}
    for _, src in ipairs(spectators(g)) do sent[src] = true end
    for _, src in ipairs(members(g)) do sent[src] = true end
    for src in pairs(sent) do FZ.emit(src, 'client:dartsState', state) end
end

local function removePlayer(src)
    local idx = playerBoard[src]
    if not idx then return end
    local g = games[idx]
    playerBoard[src] = nil
    FZ.clearBusy(src, 'darts')
    FZ.emit(src, 'client:dartsState', false)
    if not g then return end
    for i, p in ipairs(g.players) do
        if p.src == src then
            table.remove(g.players, i)
            if g.current > i then g.current = g.current - 1 end
            break
        end
    end
    if #g.players == 0 then games[idx] = nil return FZ.emitMany(spectators(g), 'client:dartsClear', idx) end
    if g.host == src then g.host = g.players[1].src end
    if g.current > #g.players then g.current = 1 end
    if g.state == 'playing' and #g.players < 1 then g.state = 'lobby' end
    broadcast(g)
end

local function nextTurn(g)
    g.current = g.current % #g.players + 1
    g.throwsLeft = 3
    g.lastAction = os.time()
    local p = g.players[g.current]
    p.turnStart = p.score
    FZ.emitMany(spectators(g), 'client:dartsClear', g.idx)
    broadcast(g)
end

FZ.callback('darts:join', 1000, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.Boards)
    if not idx then return false end
    if not FZ.isNear(src, cfg.Boards[idx].coords, 6.0) then return false end
    if playerBoard[src] then return false, _L('darts_already') end
    if cfg.RequireItem and not Bridge.hasItem(src, Config.Items.darts) then return false, _L('missing_item') end
    local g = games[idx] or newGame(idx)
    if g.state ~= 'lobby' then return false, _L('darts_running') end
    if #g.players >= cfg.MaxPlayers then return false, _L('lobby_full') end
    if not FZ.setBusy(src, 'darts') then return false, _L('busy') end
    g.players[#g.players + 1] = { src = src, name = Bridge.getName(src), score = g.mode, history = {} }
    g.host = g.host or src
    playerBoard[src] = idx
    broadcast(g)
    return true
end)

FZ.on('darts:leave', 500, function(src) removePlayer(src) end)

FZ.callback('darts:start', 1000, function(src, mode)
    local idx = playerBoard[src]
    local g = idx and games[idx]
    if not g or g.host ~= src or g.state ~= 'lobby' then return false end
    mode = FZ.int(mode)
    local valid = false
    for _, m in ipairs(cfg.Modes) do if m == mode then valid = true end end
    if not valid then return false end
    g.mode, g.state, g.current, g.throwsLeft = mode, 'playing', 1, 3
    for _, p in ipairs(g.players) do p.score, p.turnStart, p.history = mode, mode, {} end
    g.lastAction = os.time()
    broadcast(g)
    return true
end)

FZ.on('darts:throw', 400, function(src, x, y)
    local idx = playerBoard[src]
    local g = idx and games[idx]
    if not g or g.state ~= 'playing' then return end
    local p = g.players[g.current]
    if not p or p.src ~= src or g.throwsLeft <= 0 then return end
    x, y = FZ.num(x, -0.6, 0.6), FZ.num(y, -0.6, 0.6)
    if not x or not y then return FZ.flag(src, 'darts', 'ungültige Wurfkoordinaten') end
    local board = cfg.Boards[idx]
    if not FZ.isNear(src, board.coords, cfg.ThrowDistance + 2.0) then return end

    -- Serverseitige Streuung (verhindert "perfekte" manipulierte Würfe)
    local a, r = math.random() * math.pi * 2, math.random() * cfg.ServerScatter
    x, y = x + math.cos(a) * r, y + math.sin(a) * r
    local pts, mult, label = Scoring.dart(x, y)

    g.lastAction = os.time()
    g.throwsLeft = g.throwsLeft - 1
    local newScore = p.score - pts
    local bust = newScore < 0 or (cfg.DoubleOut and newScore == 1) or (newScore == 0 and cfg.DoubleOut and mult ~= 2)
    p.history[#p.history + 1] = label
    if #p.history > 9 then table.remove(p.history, 1) end
    FZ.emitMany(spectators(g), 'client:dartsHit', idx, x, y, label, pts, bust)

    if bust then
        p.score = p.turnStart or p.score
        FZ.notify(src, _L('darts_bust'), 'error')
        return SetTimeout(1200, function() if games[idx] == g then nextTurn(g) end end)
    end
    p.score = newScore
    if newScore == 0 then
        g.state = 'finished'
        for _, s in ipairs(members(g)) do FZ.notify(s, _L('darts_winner', p.name), 'success') end
        broadcast(g)
        SetTimeout(5000, function()
            if games[idx] ~= g then return end
            g.state = 'lobby'
            for _, pl in ipairs(g.players) do pl.score, pl.history = g.mode, {} end
            FZ.emitMany(spectators(g), 'client:dartsClear', idx)
            broadcast(g)
        end)
        return
    end
    if g.throwsLeft <= 0 then
        SetTimeout(1500, function() if games[idx] == g then nextTurn(g) end end)
    end
    broadcast(g)
end)

-- Zug-Timeout
CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for _, g in pairs(games) do
            if g.state == 'playing' and now - g.lastAction > cfg.TurnTimeout then
                local p = g.players[g.current]
                if p then FZ.notify(p.src, _L('darts_timeout'), 'error') end
                nextTurn(g)
            end
        end
    end
end)

FZ.onDrop(removePlayer)
