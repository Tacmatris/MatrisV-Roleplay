--[[
    rm_fair_circus :: server/games.lua
    Schiessbude und Hau den Lukas: der Server wuerfelt den Seed, die Oberflaeche zeigt dieselben Ziele bzw. dasselbe Pendel
    (html/fairlogic.js), der Spieler gibt Zeitstempel und Klickpunkte ab, der Server rechnet mit shared/logic.lua nach.
    Wahrsagerin (Gebuehr, Spruch), Punkte mit Tagesgrenze und Preisbude (Abzeichen ohne Haendlerwert).

    Anti-Exploit:
      - Eine Sitzung je Spieler, Seed nur vom Server, Sitzung wird bei der Abgabe zuerst geloescht (keine Doppelabgabe).
      - Abgaben: Anzahl, Abstand, Zeitbereich und Serverzeit (Abgabe nicht frueher als die Zeitstempel, nicht zu spaet).
      - Punkte: Tagesgrenze je Charakter (bedingt in der DB), Preise per "points >= cost" bedingt abgebucht.
      - Bekannte Grenze: Wer den Seed auswertet, kann perfekt schiessen. Die Tagesgrenze und Preise ohne Geldwert begrenzen den Nutzen.
]]

Games = { Sessions = {}, FortuneAt = {} }
local G = Games
local F = Fair
local C = Config
local CG = Config.Games
local L = FairLogic

local function nowMs() return GetGameTimer() end

---------------------------------------------------------------------------
-- Punkte
---------------------------------------------------------------------------
function G.PointsOf(cid)
    if not cid then return { points = 0, earnedToday = 0 } end
    local r = MySQL.single.await('SELECT points, day_key, earned_today, total FROM rm_fair_points WHERE cid = ?', { cid })
    if not r then return { points = 0, earnedToday = 0, total = 0 } end
    local today = r.day_key == L.DayKey() and tonumber(r.earned_today) or 0
    return { points = tonumber(r.points) or 0, earnedToday = today, total = tonumber(r.total) or 0 }
end

--- Punkte gutschreiben (Tagesgrenze). Rueckgabe: gutgeschrieben
local function credit(cid, add)
    if add <= 0 then return 0 end
    return RM.WithLock('fair_points:' .. cid, function()
        local cur = G.PointsOf(cid)
        local got, newToday = L.CapPoints(cur.earnedToday, add, CG.MaxPointsPerDay)
        if got <= 0 then return 0 end
        MySQL.insert.await([[INSERT INTO rm_fair_points (cid, points, total, day_key, earned_today) VALUES (?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE points = points + VALUES(points), total = total + VALUES(total), day_key = VALUES(day_key), earned_today = VALUES(earned_today)]],
            { cid, got, got, L.DayKey(), newToday })
        return got
    end)
end

local function log(cid, game, seed, score, points, detail)
    MySQL.insert('INSERT INTO rm_fair_games (stay_id, cid, game, seed, score, points, detail, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { F.Stay.id, cid, game, seed, score, points, tostring(detail or ''):sub(1, 255), F.Now() })
end

---------------------------------------------------------------------------
-- Gemeinsame Pruefung
---------------------------------------------------------------------------
local BOOTH = { gallery = 'gallery', strength = 'strength' }

local function gate(src, booth)
    if not F.At(src, booth) then return nil, 'not_at_booth' end
    if not F.HasPass(src) then return nil, 'no_pass' end
    local cid = F.Cid(src)
    if not cid then return nil, 'not_loaded' end
    return cid
end

local function fee(src, amount, reason)
    if amount <= 0 then return true end
    if not RM.Bridge.RemoveMoney(src, amount, 'cash', reason) then return false end
    F.Income(amount, reason)
    return true
end

---------------------------------------------------------------------------
-- Spiel beginnen / abgeben
---------------------------------------------------------------------------
F.Callback('fGameStart', function(src, game)
    local booth = BOOTH[game]
    if not booth then return false, 'invalid_game' end
    local cid, err = gate(src, booth)
    if not cid then return false, err end
    local cur = G.Sessions[src]
    if cur and nowMs() - cur.t0 < (cur.game == 'gallery' and CG.Gallery.DurationMs or CG.Strength.WindowMs) + CG.Tolerance.LateMs then return false, 'game_running' end
    local cfg = game == 'gallery' and CG.Gallery or CG.Strength
    if not fee(src, cfg.Fee, 'fair_' .. game) then return false, 'not_enough_money' end
    local seed = math.random(1, 0xFFFFFFFE)
    G.Sessions[src] = { game = game, seed = seed, t0 = nowMs(), stay = F.Stay.id, cid = cid }
    local params
    if game == 'gallery' then
        local g = CG.Gallery
        params = { Width = g.Width, Height = g.Height, DurationMs = g.DurationMs, Targets = g.Targets, Lanes = g.Lanes, LaneValues = g.LaneValues,
            Radius = g.Radius, SpeedMin = g.SpeedMin, SpeedMax = g.SpeedMax, LifeMinMs = g.LifeMinMs, LifeMaxMs = g.LifeMaxMs, MaxShots = g.MaxShots, MinShotGapMs = g.MinShotGapMs }
    else
        local s = CG.Strength
        params = { WindowMs = s.WindowMs, PeriodMinMs = s.PeriodMinMs, PeriodMaxMs = s.PeriodMaxMs }
    end
    return true, { game = game, seed = seed, params = params }
end, { rate = 6, window = 10000 })

F.Callback('fGameEnd', function(src, game, payload)
    local ses = G.Sessions[src]
    if not ses or ses.game ~= game then return false, 'no_game' end
    G.Sessions[src] = nil -- zuerst loeschen: jede Sitzung zaehlt genau einmal
    if ses.stay ~= F.Stay.id then return false, 'already_moved' end
    if not F.At(src, BOOTH[game], C.Radius + 3.0) then return false, 'not_at_booth' end
    local elapsed = nowMs() - ses.t0
    local result
    if game == 'gallery' then
        local g = CG.Gallery
        local shots, why = L.ValidShots(payload, g)
        if not shots then
            F.Audit(src, 'gallery_rejected', { why = why, seed = ses.seed }, 2)
            return false, why
        end
        local lastT = #shots > 0 and shots[#shots].t or 0
        local okT, whyT = L.TimingOk(elapsed, lastT, g.DurationMs, CG.Tolerance)
        if not okT then
            F.Audit(src, 'gallery_timing', { why = whyT, elapsed = elapsed, last = lastT }, 2)
            return false, whyT
        end
        local sim = L.GallerySimulate(ses.seed, shots, g)
        local got = credit(ses.cid, sim.points)
        log(ses.cid, 'gallery', ses.seed, sim.hits, got, ('%d Schuss, %d Treffer, %d Punkte'):format(#shots, sim.hits, sim.points))
        result = { game = 'gallery', hits = sim.hits, shots = #shots, points = sim.points, credited = got, capped = got < sim.points,
            label = ('%d Treffer mit %d Schuss: %d Punkte.'):format(sim.hits, #shots, sim.points) }
    else
        local s = CG.Strength
        local t = math.tointeger(tonumber(payload))
        if not t or t < 0 or t > s.WindowMs then return false, 'invalid_input' end
        local okT, whyT = L.TimingOk(elapsed, t, s.WindowMs, CG.Tolerance)
        if not okT then
            F.Audit(src, 'strength_timing', { why = whyT, elapsed = elapsed, t = t }, 2)
            return false, whyT
        end
        local value = L.StrengthValue(L.StrengthParams(ses.seed, s), t)
        local band = L.StrengthBand(value, s.Bands)
        local got = credit(ses.cid, band.points)
        log(ses.cid, 'strength', ses.seed, value, got, band.label)
        result = { game = 'strength', value = value, points = band.points, credited = got, capped = got < band.points, label = ('%d - %s'):format(value, band.label) }
    end
    return true, { view = F.View(src), result = result }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Wahrsagerin
---------------------------------------------------------------------------
F.Callback('fFortune', function(src)
    local cid, err = gate(src, 'fortune')
    if not cid then return false, err end
    local t = nowMs()
    if G.FortuneAt[src] and t - G.FortuneAt[src] < 60000 then return false, 'cooldown' end
    if not fee(src, CG.Fortune.Fee, 'fair_fortune') then return false, 'not_enough_money' end
    G.FortuneAt[src] = t
    local list = CG.Fortune.Sayings
    local saying = list[math.random(1, #list)]
    return true, { view = F.View(src), result = { label = 'Die Wahrsagerin blickt in die Kugel ...', fortune = saying } }
end)

---------------------------------------------------------------------------
-- Preisbude
---------------------------------------------------------------------------
G.Labels = {}
function G.PrizeList()
    local out = {}
    for _, p in ipairs(C.Prizes) do
        if not G.Labels[p.item] then
            local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, p.item)
            G.Labels[p.item] = type(d) == 'table' and d.label or p.item
        end
        out[#out + 1] = { item = p.item, label = G.Labels[p.item], cost = p.cost }
    end
    return out
end

F.Callback('fPrize', function(src, item)
    if not F.At(src, 'prizes') then return false, 'not_at_booth' end
    local cid = F.Cid(src)
    if not cid then return false, 'not_loaded' end
    local prize
    for _, p in ipairs(C.Prizes) do if p.item == item then prize = p break end end
    if not prize then return false, 'invalid_item' end
    if not RM.Bridge.CanCarryItem(src, prize.item, 1) then return false, 'cannot_carry' end
    return RM.WithLock('fair_points:' .. cid, function()
        local n = MySQL.update.await('UPDATE rm_fair_points SET points = points - ? WHERE cid = ? AND points >= ?', { prize.cost, cid, prize.cost })
        if (n or 0) ~= 1 then return false, 'not_enough_points' end
        if not RM.Bridge.AddItem(src, prize.item, 1, { fair = F.Site.label }, nil, 'fair_prize') then
            MySQL.update.await('UPDATE rm_fair_points SET points = points + ? WHERE cid = ?', { prize.cost, cid })
            return false, 'cannot_carry'
        end
        F.Audit(src, 'prize', { item = prize.item, cost = prize.cost })
        return true, { view = F.View(src), result = { label = ('Gewonnen: %s!'):format(G.Labels[prize.item] or prize.item) } }
    end)
end)

AddEventHandler('playerDropped', function()
    G.Sessions[source] = nil
    G.FortuneAt[source] = nil
end)
