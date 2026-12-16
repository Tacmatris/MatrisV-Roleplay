if not Config.EnableShootingRange then return end
-- SCHIESSSTAND (Server): Zielplan, Trefferprüfung, Combo, Highscore
local cfg = Config.ShootingRange
local sessions, lanes = {}, {}

local function laneKey(r, l) return r .. ':' .. l end

local function finish(src, aborted)
    local s = sessions[src]
    if not s then return end
    sessions[src] = nil
    lanes[laneKey(s.range, s.lane)] = nil
    Bridge.removeTempWeapons(src)
    FZ.clearBusy(src, 'range')
    if GetPlayerName(src) then
        FZ.emit(src, 'client:rangeEnd', s.score, aborted)
        if not aborted and s.score > 0 then
            FZ.Highscore.submit('range:' .. cfg.Ranges[s.range].id, src, s.score)
        end
    end
end

FZ.callback('range:start', 2000, function(src, rangeIdx, laneIdx, weaponIdx, method)
    rangeIdx, laneIdx, weaponIdx = FZ.int(rangeIdx, 1, #cfg.Ranges), FZ.int(laneIdx, 1, 32), FZ.int(weaponIdx, 0, #cfg.Weapons)
    if not rangeIdx or not laneIdx or not weaponIdx then return false end
    local range = cfg.Ranges[rangeIdx]
    local lane = range.lanes[laneIdx]
    if not lane or not FZ.isNear(src, lane.coords, 3.0) then return false end
    if weaponIdx == 0 and not cfg.AllowOwnWeapon then return false end
    if lanes[laneKey(rangeIdx, laneIdx)] then return false, _L('range_lane_busy') end
    if not FZ.setBusy(src, 'range') then return false, _L('busy') end
    if not FZ.pay(src, cfg.Price, method, 'Schießstand') then FZ.clearBusy(src, 'range') return false end

    if weaponIdx > 0 and not Bridge.giveTempWeapon(src, cfg.Weapons[weaponIdx].name) then
        Bridge.addMoney(src, method, cfg.Price, 'Schießstand-Erstattung')
        FZ.clearBusy(src, 'range')
        return false, _L('cant_carry')
    end

    -- Zielplan erzeugen (Server ist maßgeblich)
    local schedule, t = {}, 3.0
    local lifeMin, lifeMax = cfg.TargetLifetime[1], cfg.TargetLifetime[2]
    while t < cfg.RoundTime - 1.0 and #schedule < cfg.MaxTargets do
        local life = lifeMin + math.random() * (lifeMax - lifeMin)
        schedule[#schedule + 1] = {
            t = t, life = life,
            dist = range.targetDistance[1] + math.random() * (range.targetDistance[2] - range.targetDistance[1]),
            x = (math.random() * 2.0 - 1.0) * range.targetSpread * 0.5,
            move = math.random() < 0.4 and (math.random() * 2.0 - 1.0) or 0.0,
        }
        t = t + life * (0.55 + math.random() * 0.5)
    end

    local s = { range = rangeIdx, lane = laneIdx, start = (GetGameTimer() / 1000.0), schedule = schedule, hits = {}, score = 0, combo = 1, lastHit = -100.0, own = weaponIdx == 0 }
    sessions[src] = s
    lanes[laneKey(rangeIdx, laneIdx)] = src
    SetTimeout(math.floor((cfg.RoundTime + 4) * 1000), function()
        if sessions[src] == s then finish(src, false) end
    end)
    return true, schedule, weaponIdx > 0 and cfg.Weapons[weaponIdx].name or nil
end)

FZ.on('range:hit', 80, function(src, targetIdx, zoneIdx)
    local s = sessions[src]
    if not s then return end
    targetIdx, zoneIdx = FZ.int(targetIdx, 1, #s.schedule), FZ.int(zoneIdx, 1, #cfg.Zones)
    if not targetIdx or not zoneIdx then return FZ.flag(src, 'range', 'ungültiger Treffer') end
    if s.hits[targetIdx] then return end
    local tgt = s.schedule[targetIdx]
    local elapsed = (GetGameTimer() / 1000.0) - s.start
    -- Ziel muss zu diesem Zeitpunkt sichtbar gewesen sein (+1.5 s Latenz-Toleranz)
    if elapsed < tgt.t - 0.5 or elapsed > tgt.t + tgt.life + 1.5 then return end
    if not FZ.isNear(src, cfg.Ranges[s.range].lanes[s.lane].coords, 4.0) then return end
    s.hits[targetIdx] = true
    s.combo = (elapsed - s.lastHit <= cfg.ComboWindow) and math.min(s.combo + 1, cfg.ComboMax) or 1
    s.lastHit = elapsed
    s.score = s.score + cfg.Zones[zoneIdx].points * s.combo
    FZ.emit(src, 'client:rangeScore', s.score, s.combo, cfg.Zones[zoneIdx].label)
end)

FZ.on('range:miss', 150, function(src)
    local s = sessions[src]
    if s and s.combo > 1 then
        s.combo = 1
        FZ.emit(src, 'client:rangeScore', s.score, s.combo)
    end
end)

FZ.on('range:stop', 1000, function(src) finish(src, true) end)
FZ.onDrop(function(src)
    local s = sessions[src]
    if s then sessions[src] = nil lanes[laneKey(s.range, s.lane)] = nil end
end)
