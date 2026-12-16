if not Config.EnablePaintball then return end
-- PAINTBALL / LASER-TAG (Server): Teams, Instanz (Routing-Bucket), Treffer ohne HP-/Item-Verlust
local cfg = Config.Paintball
local match = { state = 'lobby', players = {}, alive = {}, kills = {}, endsAt = 0, id = 0 }
-- players[src] = { team, prevBucket }

local function teamCount(team, onlyAlive)
    local n = 0
    for src, p in pairs(match.players) do
        if p.team == team and (not onlyAlive or match.alive[src]) then n = n + 1 end
    end
    return n
end

local function sync()
    local list = {}
    for src, p in pairs(match.players) do
        list[#list + 1] = { src = src, name = Bridge.getName(src), team = p.team, alive = match.alive[src] == true, kills = match.kills[src] or 0 }
    end
    for src in pairs(match.players) do FZ.emit(src, 'client:pbState', { state = match.state, players = list, remaining = match.state == 'running' and math.max(0, match.endsAt - os.time()) or nil }) end
end

local function release(src, p)
    if GetPlayerName(src) then
        SetPlayerRoutingBucket(src, p.prevBucket or 0)
        Bridge.removeTempWeapons(src)
        FZ.emit(src, 'client:pbEnd')
    end
    FZ.clearBusy(src, 'paintball')
end

local function endMatch(winner)
    if match.state ~= 'running' then return end
    match.state = 'ended'
    for src, p in pairs(match.players) do
        FZ.notify(src, winner and _L('pb_team_won', _L('pb_team_' .. winner)) or _L('pb_draw'), p.team == winner and 'success' or 'inform')
        release(src, p)
    end
    match = { state = 'lobby', players = {}, alive = {}, kills = {}, endsAt = 0, id = match.id }
end

local function checkWin()
    local red, blue = teamCount('red', true), teamCount('blue', true)
    if red == 0 and blue == 0 then return endMatch(nil) end
    if red == 0 then return endMatch('blue') end
    if blue == 0 then return endMatch('red') end
end

FZ.callback('pb:join', 2000, function(src, method)
    if not FZ.isNear(src, cfg.Lobby, 5.0) then return false end
    if match.state ~= 'lobby' then return false, _L('pb_running') end
    if match.players[src] then return false end
    if Shared.tableCount(match.players) >= cfg.MaxPlayers then return false, _L('lobby_full') end
    if not FZ.setBusy(src, 'paintball') then return false, _L('busy') end
    if not FZ.pay(src, cfg.EntryPrice, method, 'Paintball') then FZ.clearBusy(src, 'paintball') return false end
    local team = teamCount('red') <= teamCount('blue') and 'red' or 'blue'
    match.players[src] = { team = team }
    sync()
    return true, team
end)

FZ.on('pb:leave', 1000, function(src)
    local p = match.players[src]
    if not p then return end
    match.players[src], match.alive[src] = nil, nil
    release(src, p)
    if match.state == 'running' then checkWin() end
    sync()
end)

FZ.callback('pb:start', 3000, function(src)
    if not match.players[src] or match.state ~= 'lobby' then return false end
    if Shared.tableCount(match.players) < cfg.MinPlayers or teamCount('red') == 0 or teamCount('blue') == 0 then
        return false, _L('pb_need_players', cfg.MinPlayers)
    end
    match.state = 'running'
    match.id = match.id + 1
    match.endsAt = os.time() + cfg.RoundTime
    local bucket = cfg.BucketBase + match.id
    local idx = { red = 0, blue = 0 }
    for s, p in pairs(match.players) do
        match.alive[s] = true
        p.prevBucket = GetPlayerRoutingBucket(s)
        if cfg.UseBucket then SetPlayerRoutingBucket(s, bucket) end
        Bridge.giveTempWeapon(s, cfg.Weapon)
        idx[p.team] = idx[p.team] + 1
        local spawns = cfg.Spawns[p.team]
        FZ.emit(s, 'client:pbStart', p.team, spawns[(idx[p.team] - 1) % #spawns + 1])
    end
    if cfg.UseBucket then SetRoutingBucketPopulationEnabled(bucket, false) end
    sync()
    local id = match.id
    SetTimeout(cfg.RoundTime * 1000, function()
        if match.id ~= id or match.state ~= 'running' then return end
        local red, blue = teamCount('red', true), teamCount('blue', true)
        endMatch(red == blue and nil or (red > blue and 'red' or 'blue'))
    end)
    return true
end)

-- Opfer meldet Treffer selbst (niemand kann andere fälschlich eliminieren)
FZ.on('pb:hit', 500, function(src, attacker)
    attacker = FZ.int(attacker)
    local v, a = match.players[src], attacker and match.players[attacker]
    if match.state ~= 'running' or not v or not a or not match.alive[src] or not match.alive[attacker] then return end
    if v.team == a.team then return end
    if FZ.distance(src, attacker) > 150.0 then return end
    match.alive[src] = false
    match.kills[attacker] = (match.kills[attacker] or 0) + 1
    for s in pairs(match.players) do FZ.emit(s, 'client:pbHitFx', src, v.team) end
    FZ.notify(src, _L('pb_eliminated', Bridge.getName(attacker)), 'error')
    FZ.notify(attacker, _L('pb_hit', Bridge.getName(src)), 'success')
    FZ.emit(src, 'client:pbOut')
    sync()
    checkWin()
end)

FZ.onDrop(function(src)
    if match.players[src] then
        match.players[src], match.alive[src] = nil, nil
        FZ.clearBusy(src, 'paintball')
        if match.state == 'running' then checkWin() end
        sync()
    end
end)
