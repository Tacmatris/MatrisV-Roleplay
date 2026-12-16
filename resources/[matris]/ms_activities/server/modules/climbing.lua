if not Config.EnableClimbing then return end
-- KLETTERN & ZIPLINE (Server): Ausrüstungspflicht, Routen-Validierung, Bestzeiten
local cfg = Config.Climbing
local I = Config.Items
local climbs, zips = {}, {}

local function routeLength(route)
    local len = 0.0
    for i = 2, #route.points do len = len + #(route.points[i].pos - route.points[i - 1].pos) end
    return len
end

local function hasGear(src)
    return Bridge.hasItem(src, I.harness) and Bridge.hasItem(src, I.carabiner)
end

FZ.callback('climb:start', 2000, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.Routes)
    if not idx then return false end
    local route = cfg.Routes[idx]
    if not FZ.isNear(src, route.points[1].pos, 4.0) then return false end
    if not hasGear(src) then return false, _L('climb_need_gear') end
    if not FZ.setBusy(src, 'climb') then return false, _L('busy') end
    climbs[src] = { idx = idx, start = GetGameTimer() }
    return true
end)

FZ.callback('climb:top', 2000, function(src)
    local c = climbs[src]
    climbs[src] = nil
    FZ.clearBusy(src, 'climb')
    if not c then return false end
    local route = cfg.Routes[c.idx]
    if not FZ.isNear(src, route.points[#route.points].pos, 5.0) then return FZ.flag(src, 'climbing', 'Gipfel ohne Position') end
    local elapsed = GetGameTimer() - c.start
    if elapsed < routeLength(route) * cfg.MinSecondsPerMeter * 1000 then return FZ.flag(src, 'climbing', 'Route zu schnell') end
    FZ.Highscore.submit('climb:' .. route.id, src, elapsed, true)
    return true, elapsed
end)

FZ.on('climb:abort', 1000, function(src)
    if climbs[src] then climbs[src] = nil FZ.clearBusy(src, 'climb') end
end)

FZ.callback('zip:start', 2000, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.Routes)
    local z = idx and cfg.Routes[idx].zipline
    if not z or not FZ.isNear(src, z.from, 5.0) then return false end
    if not hasGear(src) then return false, _L('climb_need_gear') end
    if not FZ.setBusy(src, 'zip') then return false, _L('busy') end
    zips[src] = { idx = idx, start = GetGameTimer() }
    return true
end)

FZ.on('zip:end', 1000, function(src)
    if zips[src] then zips[src] = nil FZ.clearBusy(src, 'zip') end
end)

FZ.onDrop(function(src) climbs[src], zips[src] = nil, nil end)
