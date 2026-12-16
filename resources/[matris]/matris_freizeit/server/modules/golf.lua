if not Config.EnableGolf then return end
-- GOLF & MINIGOLF (Server): Runden, Zugreihenfolge, Schlag-Plausibilität, Scorekarte
local cfg = Config.Golf
local rounds, playerRound, nextId = {}, {}, 1

---------------------------------------------------------------------
-- Minigolf-Bahn als platzierbares Item
---------------------------------------------------------------------
Placeables.registerKind('minigolf', {
    item = Config.Items.minigolf,
    validate = function()
        local holes = {}
        local n = cfg.Minigolf.Lanes
        for i = 1, n do
            holes[i] = { angle = (i - (n + 1) / 2) * 28.0, length = cfg.Minigolf.Length[1] + math.random() * (cfg.Minigolf.Length[2] - cfg.Minigolf.Length[1]) }
        end
        return true, { holes = holes }
    end,
    canPickup = function(_, obj)
        for _, r in pairs(rounds) do
            if r.courseId == obj.id then return false, _L('round_active') end
        end
        return true
    end,
})

local function getHoles(r)
    if r.type == 'golf' then
        local list = {}
        for i, h in ipairs(cfg.Holes) do list[i] = { par = h.par, tee = h.tee, hole = h.hole } end
        return list
    end
    local obj = Placeables.get(r.courseId)
    if not obj then return nil end
    local list = {}
    for i, h in ipairs(obj.data.holes) do
        local hole = Shared.offset(obj.coords, obj.heading + h.angle, 0.0, h.length, 0.0)
        list[i] = { par = cfg.Minigolf.Par, tee = Shared.offset(obj.coords, obj.heading, 0.0, 0.6, 0.0), hole = hole }
    end
    return list
end

local function publicRound(r)
    local players = {}
    for i, p in ipairs(r.players) do
        players[i] = { src = p.src, name = p.name, scores = p.scores, strokes = p.strokes, done = p.done, ball = p.ball }
    end
    return { id = r.id, type = r.type, courseId = r.courseId, host = r.host, state = r.state, hole = r.hole, holes = r.holes, players = players, turn = r.turn }
end

local function broadcast(r)
    local st = publicRound(r)
    for _, p in ipairs(r.players) do FZ.emit(p.src, 'client:golfState', st) end
end

local function nextTurn(r)
    -- Spieler mit dem größten Abstand zum Loch ist dran (Golfregel)
    local holePos = r.holes[r.hole].hole
    local best, bestDist
    for i, p in ipairs(r.players) do
        if not p.done then
            local d = #(vector2(p.ball.x, p.ball.y) - vector2(holePos.x, holePos.y))
            if not bestDist or d > bestDist then best, bestDist = i, d end
        end
    end
    if best then r.turn = best return broadcast(r) end
    -- alle fertig -> nächstes Loch
    if r.hole >= #r.holes then
        r.state = 'finished'
        broadcast(r)
        for _, p in ipairs(r.players) do
            local total = 0
            for _, s in pairs(p.scores) do total = total + s end
            FZ.notify(p.src, _L('golf_finished', total), 'success')
            if r.type == 'golf' and #p.scores == #r.holes then FZ.Highscore.submit('golf', p.src, total, true) end
        end
        SetTimeout(15000, function()
            if rounds[r.id] ~= r then return end
            for _, p in ipairs(r.players) do playerRound[p.src] = nil FZ.clearBusy(p.src, 'golf') FZ.emit(p.src, 'client:golfState', false) end
            rounds[r.id] = nil
        end)
        return
    end
    r.hole = r.hole + 1
    for _, p in ipairs(r.players) do p.done, p.strokes, p.ball = false, 0, r.holes[r.hole].tee end
    r.turn = 1
    broadcast(r)
end

local function leave(src)
    local id = playerRound[src]
    local r = id and rounds[id]
    playerRound[src] = nil
    FZ.clearBusy(src, 'golf')
    if GetPlayerName(src) then FZ.emit(src, 'client:golfState', false) end
    if not r then return end
    for i, p in ipairs(r.players) do if p.src == src then table.remove(r.players, i) break end end
    if #r.players == 0 then rounds[id] = nil return end
    if r.host == src then r.host = r.players[1].src end
    if r.state == 'playing' then nextTurn(r) else broadcast(r) end
end

local function addPlayer(r, src)
    r.players[#r.players + 1] = { src = src, name = Bridge.getName(src), scores = {}, strokes = 0, done = false, ball = r.holes[1].tee }
    playerRound[src] = r.id
end

FZ.callback('golf:create', 2000, function(src, kind, courseId, method)
    if playerRound[src] then return false end
    local r = { id = nextId, type = kind == 'minigolf' and 'minigolf' or 'golf', host = src, players = {}, hole = 1, state = 'lobby', turn = 1 }
    if r.type == 'golf' then
        if not FZ.isNear(src, cfg.StartPoint, 5.0) then return false end
    else
        courseId = FZ.int(courseId)
        local obj = courseId and Placeables.get(courseId)
        if not obj or obj.kind ~= 'minigolf' or not FZ.isNear(src, obj.coords, 6.0) then return false end
        for _, other in pairs(rounds) do if other.courseId == courseId then return false, _L('round_active') end end
        r.courseId = courseId
    end
    r.holes = getHoles(r)
    if not r.holes then return false end
    if not FZ.setBusy(src, 'golf') then return false, _L('busy') end
    if r.type == 'golf' and not FZ.pay(src, cfg.GreenFee, method, 'Greenfee') then FZ.clearBusy(src, 'golf') return false end
    nextId = nextId + 1
    rounds[r.id] = r
    addPlayer(r, src)
    broadcast(r)
    return true
end)

FZ.callback('golf:lobbies', 1000, function(src, kind, courseId)
    local list = {}
    for _, r in pairs(rounds) do
        if r.state == 'lobby' and r.type == kind and (kind == 'golf' or r.courseId == FZ.int(courseId)) and #r.players < cfg.MaxPlayers then
            list[#list + 1] = { id = r.id, host = r.players[1] and r.players[1].name or '?', count = #r.players }
        end
    end
    return list
end)

FZ.callback('golf:join', 2000, function(src, id, method)
    id = FZ.int(id)
    local r = id and rounds[id]
    if not r or r.state ~= 'lobby' or playerRound[src] or #r.players >= cfg.MaxPlayers then return false end
    local anchor = r.type == 'golf' and cfg.StartPoint or Placeables.get(r.courseId).coords
    if not FZ.isNear(src, anchor, 8.0) then return false end
    if not FZ.setBusy(src, 'golf') then return false, _L('busy') end
    if r.type == 'golf' and not FZ.pay(src, cfg.GreenFee, method, 'Greenfee') then FZ.clearBusy(src, 'golf') return false end
    addPlayer(r, src)
    broadcast(r)
    return true
end)

FZ.callback('golf:start', 2000, function(src)
    local r = rounds[playerRound[src] or -1]
    if not r or r.host ~= src or r.state ~= 'lobby' then return false end
    r.state = 'playing'
    nextTurn(r)
    return true
end)

FZ.on('golf:leave', 1000, leave)

FZ.on('golf:shot', 1500, function(src, club, from, to, holed)
    local r = rounds[playerRound[src] or -1]
    if not r or r.state ~= 'playing' then return end
    local p = r.players[r.turn]
    if not p or p.src ~= src then return end
    local c = cfg.Clubs[club]
    if not c or (r.type == 'minigolf' and club ~= 'putter') then return end
    if not Bridge.hasItem(src, Config.Items[c.item]) then return FZ.notify(src, _L('golf_no_club', c.label), 'error') end
    if type(from) ~= 'vector3' or type(to) ~= 'vector3' then return end
    -- Plausibilität: Spieler steht am Ball, Ball lag dort, Reichweite des Schlägers
    if #(vector2(from.x, from.y) - vector2(p.ball.x, p.ball.y)) > 3.0 or not FZ.isNear(src, from, 4.0) then
        return FZ.flag(src, 'golf', 'Schlag nicht vom Ball')
    end
    if #(to - from) > c.maxDist * 1.25 + 2.0 then return FZ.flag(src, 'golf', 'Schlagweite unplausibel') end
    local holePos = r.holes[r.hole].hole
    if holed and #(vector2(to.x, to.y) - vector2(holePos.x, holePos.y)) > cfg.HoleRadius * 2.5 then
        holed = false
    end
    p.strokes = p.strokes + 1
    p.ball = to
    if holed == true then
        p.done = true
        p.scores[r.hole] = p.strokes
        for _, pl in ipairs(r.players) do FZ.notify(pl.src, _L('golf_holed', p.name, p.strokes), 'success') end
    elseif p.strokes >= cfg.MaxStrokes then
        p.done = true
        p.scores[r.hole] = p.strokes + 2
        FZ.notify(src, _L('golf_max_strokes'), 'error')
    end
    nextTurn(r)
end)

FZ.onDrop(leave)
