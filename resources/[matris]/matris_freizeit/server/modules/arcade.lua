if not Config.EnableArcade then return end
-- ARCADE (Server): Münzeinwurf, Spiel-Token, Score-Plausibilität, Highscores pro Automat
local cfg = Config.Arcade
local sessions = {}

local function machineById(id)
    for _, m in ipairs(cfg.Machines) do if m.id == id then return m end end
end

FZ.callback('arcade:start', 2000, function(src, id)
    local m = type(id) == 'string' and machineById(id)
    if not m or not FZ.isNear(src, m.coords, 3.0) then return false end
    if sessions[src] then return false end
    if not FZ.setBusy(src, 'arcade') then return false, _L('busy') end
    if not FZ.pay(src, cfg.Price, 'cash', 'Arcade') then FZ.clearBusy(src, 'arcade') return false end
    local token = math.random(100000, 999999)
    sessions[src] = { id = id, game = m.game, token = token, start = GetGameTimer() }
    return true, token, FZ.Highscore.top('arcade:' .. id)
end)

FZ.callback('arcade:finish', 1000, function(src, token, score)
    local s = sessions[src]
    sessions[src] = nil
    FZ.clearBusy(src, 'arcade')
    if not s or s.token ~= FZ.int(token) then return false end
    score = FZ.int(score, 0, 10000000)
    if not score then return false end
    local seconds = (GetGameTimer() - s.start) / 1000.0
    local maxScore = math.ceil(seconds * (cfg.MaxScorePerSecond[s.game] or 50)) + 50
    if score > maxScore then
        FZ.flag(src, 'arcade', ('Score %d in %.0fs (max %d)'):format(score, seconds, maxScore))
        return false
    end
    if score > 0 then FZ.Highscore.submit('arcade:' .. s.id, src, score) end
    return true, FZ.Highscore.top('arcade:' .. s.id)
end)

FZ.onDrop(function(src) sessions[src] = nil end)
