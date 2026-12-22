--[[
    rm_theater_boxing :: server/boxing.lua
    Boxkaempfe: Promoter (theater.manage) setzt an (beide Boxer stimmen zu, Boersen werden aus der Kasse reserviert),
    Wetten am Schalter (RM.Wagers, Totalisator mit Hausanteil), Ringrichter (boxing.referee) eroeffnet, wertet Runden
    (10-Punkte-System) und entscheidet K.o., technischer K.o., Disqualifikation oder "ohne Wertung".

    Server-Ueberwachung waehrend der Runde (1 s): Boxer nicht mehr da oder ausserhalb der Seile (> Gnadenfrist) = Disqualifikation,
    Waffe in der Hand (zwei Pruefungen in Folge) = Disqualifikation, Gesundheit unter Schwelle = K.o.
    Anti-Exploit: Boxer und Clubmitglieder duerfen nicht wetten; Wettschluss mit Kampfbeginn (Status open -> fighting bedingt);
    Abrechnung genau einmal (fighting -> done bedingt, Wett-Topf per Token). Neustart: laufende Kaempfe ohne Wertung, Wetten zurueck.
]]

Boxing = { Bouts = {}, Live = {} }
local B = Boxing
local S = Stage
local C = Config
local CB = Config.Boxing
local L = StageLogic

local UNARMED = GetHashKey(CB.Unarmed)
local function u32(h) return (tonumber(h) or 0) & 0xFFFFFFFF end

local function pool(id) return ('boxing:bout:%d'):format(id) end
local function other(side) return side == 'a' and 'b' or 'a' end

local function srcOf(cid)
    local p = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid)
    local s = tonumber(type(p) == 'table' and (p.source or p.src) or p)
    if s and GetPlayerName(s) then return s end
    return nil
end

---------------------------------------------------------------------------
-- Bilanz
---------------------------------------------------------------------------
function B.Record(cid)
    if type(cid) ~= 'string' then return nil end
    local r = MySQL.single.await('SELECT cid, name, wins, losses, draws, kos, rating FROM rm_boxing_records WHERE cid = ?', { cid })
    if not r then return { cid = cid, wins = 0, losses = 0, draws = 0, kos = 0, rating = CB.EloStart } end
    for _, k in ipairs({ 'wins', 'losses', 'draws', 'kos', 'rating' }) do r[k] = tonumber(r[k]) or 0 end
    return r
end

local function ladder()
    local out = {}
    for i, r in ipairs(MySQL.query.await('SELECT name, wins, losses, draws, kos, rating FROM rm_boxing_records ORDER BY rating DESC, wins DESC LIMIT ?', { CB.LadderSize }) or {}) do
        out[i] = { rank = i, name = r.name, wins = tonumber(r.wins), losses = tonumber(r.losses), draws = tonumber(r.draws), kos = tonumber(r.kos), rating = tonumber(r.rating) }
    end
    return out
end

local function updateRecords(bt, winner, method)
    local ra, rb = B.Record(bt.a.cid), B.Record(bt.b.cid)
    local scoreA = winner == 'a' and 1 or (winner == 'b' and 0 or 0.5)
    local na, nb = L.Elo(ra.rating, rb.rating, scoreA, CB.EloK)
    local ko = (method == 'ko' or method == 'tko') and 1 or 0
    local function upsert(side, rating)
        local p = bt[side]
        local w = winner == side and 1 or 0
        local l = (winner ~= 'draw' and winner ~= side) and 1 or 0
        local d = winner == 'draw' and 1 or 0
        MySQL.insert.await([[INSERT INTO rm_boxing_records (cid, name, wins, losses, draws, kos, rating, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE name = VALUES(name), wins = wins + VALUES(wins), losses = losses + VALUES(losses), draws = draws + VALUES(draws),
            kos = kos + VALUES(kos), rating = VALUES(rating), updated_at = VALUES(updated_at)]],
            { p.cid, p.name, w, l, d, w * ko, rating, S.Now() })
    end
    upsert('a', na)
    upsert('b', nb)
    return { a = { from = ra.rating, to = na }, b = { from = rb.rating, to = nb } }
end

---------------------------------------------------------------------------
-- Zustand
---------------------------------------------------------------------------
local function publicBout(bt)
    local scores = {}
    for r = 1, bt.rounds do if bt.scores[r] then scores[#scores + 1] = { round = r, a = bt.scores[r][1], b = bt.scores[r][2] } end end
    return { id = bt.id, a = bt.a.name, b = bt.b.name, rounds = bt.rounds, status = bt.status, round = bt.round, phase = bt.phase,
        endsAt = bt.endsAt, scores = scores, winner = bt.winner, method = bt.method, methodLabel = bt.method ~= '' and L.MethodLabel(bt.method) or nil,
        purseWin = bt.purse_win, purseLose = bt.purse_lose, referee = bt.refereeName }
end

local function sync(v)
    local id = B.Live[v.id]
    local bt = id and B.Bouts[id]
    if bt then
        S.SetState(v.id, { bout = bt.id, a = bt.a.name, b = bt.b.name, round = bt.round, rounds = bt.rounds, phase = bt.phase, endsAt = bt.endsAt })
    else
        S.SetState(v.id, nil)
    end
end

local function push(v, bt, note)
    sync(v)
    S.Push(v, 'bout', { bout = publicBout(bt), note = note })
end

function B.Current(venueId)
    local id = B.Live[venueId]
    return id and B.Bouts[id] and publicBout(B.Bouts[id]) or nil
end

local function load(r)
    local bt = {
        id = tonumber(r.id), venue = r.venue, rounds = tonumber(r.rounds), purse_win = tonumber(r.purse_win) or 0, purse_lose = tonumber(r.purse_lose) or 0,
        status = r.status, winner = r.winner or '', method = r.method or '', created_at = tonumber(r.created_at) or 0, promoter = r.promoter,
        a = { cid = r.a_cid, name = r.a_name }, b = { cid = r.b_cid, name = r.b_name },
        round = 0, phase = 'open', endsAt = 0, scores = {}, outside = { a = 0, b = 0 }, weapon = { a = 0, b = 0 }, health = {},
    }
    for i, pair in ipairs(RM.JsonDecode(r.scores, {}) or {}) do if type(pair) == 'table' then bt.scores[i] = pair end end
    return bt
end

---------------------------------------------------------------------------
-- Abschluss
---------------------------------------------------------------------------
local function scoresJson(bt)
    local out = {}
    for r = 1, bt.rounds do out[r] = bt.scores[r] or false end
    return RM.JsonEncode(out)
end

--- Kampf beenden: winner 'a' | 'b' | 'draw', method ko|tko|points|dq|draw
function B.Finish(bt, winner, method, by)
    local v = S.Venue(bt.venue)
    local n = MySQL.update.await("UPDATE rm_boxing_bouts SET status = 'done', winner = ?, method = ?, scores = ?, finished_at = ? WHERE id = ? AND status = 'fighting'",
        { winner, method, scoresJson(bt), S.Now(), bt.id })
    if (n or 0) ~= 1 then return false end
    bt.status, bt.winner, bt.method, bt.phase, bt.finished_at = 'done', winner, method, 'done', S.Now()
    B.Live[bt.venue] = nil

    local winners = winner == 'draw' and { draw = true } or { [winner] = true }
    local res = RM.Wagers.Settle(pool(bt.id), winners, CB.HouseCutBp, 'boxing')
    if res.cut > 0 then S.Income(v, res.cut, ('boxing_bets:%d'):format(bt.id)) end

    local reason = ('boxing_purse:%d'):format(bt.id)
    if winner == 'draw' then
        local each = (bt.purse_win + bt.purse_lose) // 2
        S.PayCid(bt.a.cid, each, reason)
        S.PayCid(bt.b.cid, each, reason)
        S.Give(v, bt.purse_win + bt.purse_lose - 2 * each, reason)
    else
        S.PayCid(bt[winner].cid, bt.purse_win, reason)
        S.PayCid(bt[other(winner)].cid, bt.purse_lose, reason)
    end
    local elo = updateRecords(bt, winner, method)
    local text = winner == 'draw' and ('%s gegen %s: Unentschieden.'):format(bt.a.name, bt.b.name)
        or ('%s besiegt %s (%s).'):format(bt[winner].name, bt[other(winner)].name, L.MethodLabel(method))
    S.Audit(by, 'bout_finish', { bout = bt.id, winner = winner, method = method, pot = res.total, cut = res.cut, elo = elo })
    for _, side in ipairs({ 'a', 'b' }) do
        local s = srcOf(bt[side].cid)
        if s then RM.Notify(s, text, winner == side and 'success' or 'info', 8000) end
    end
    push(v, bt, text)
    return true
end

--- Ansetzung zuruecknehmen oder Kampf ohne Wertung: Wetten zurueck, Boersen in die Kasse
function B.Cancel(bt, from, reason, by)
    local v = S.Venue(bt.venue)
    local n = MySQL.update.await("UPDATE rm_boxing_bouts SET status = 'cancelled', method = ?, scores = ?, finished_at = ? WHERE id = ? AND status = ?",
        { from == 'fighting' and 'nc' or '', scoresJson(bt), S.Now(), bt.id, from })
    if (n or 0) ~= 1 then return false end
    bt.status, bt.phase, bt.finished_at = 'cancelled', 'done', S.Now()
    bt.method = from == 'fighting' and 'nc' or ''
    if B.Live[bt.venue] == bt.id then B.Live[bt.venue] = nil end
    local refunded = RM.Wagers.Refund(pool(bt.id), 'boxing_refund')
    if v then S.Give(v, bt.purse_win + bt.purse_lose, ('boxing_purse_return:%d'):format(bt.id)) end
    S.Audit(by, 'bout_cancel', { bout = bt.id, from = from, reason = reason, refunded = refunded }, 1)
    if v then push(v, bt, ('Kampf %s gegen %s: %s. Wetten werden erstattet.'):format(bt.a.name, bt.b.name, from == 'fighting' and 'ohne Wertung' or 'abgesagt')) end
    return true
end

---------------------------------------------------------------------------
-- Rundenablauf und Ueberwachung
---------------------------------------------------------------------------
local function startRound(bt, r)
    bt.round, bt.phase, bt.endsAt = r, 'round', S.Now() + CB.RoundSeconds
    bt.outside, bt.weapon = { a = 0, b = 0 }, { a = 0, b = 0 }
end

local function checkBoxer(bt, v, side)
    local s = srcOf(bt[side].cid)
    if not s then return 'dq', 'nicht mehr da' end
    local ped = GetPlayerPed(s)
    if not ped or ped == 0 then return 'dq', 'nicht mehr da' end
    local okH, hp = pcall(GetEntityHealth, ped)
    if okH and hp then
        if hp <= 0 then return 'ko' end
        local start = bt.health[side]
        if start and start > 0 and hp <= start * CB.KOHealthFraction then return 'ko' end
    end
    local pos = GetEntityCoords(ped)
    if #(pos - v.ring.center) > v.ring.radius + 1.0 then
        bt.outside[side] = bt.outside[side] + 1
        if bt.outside[side] > CB.RingGraceSeconds then return 'dq', 'Ring verlassen' end
    else
        bt.outside[side] = 0
    end
    local okW, w = pcall(GetSelectedPedWeapon, ped)
    if okW and w and w ~= 0 and u32(w) ~= u32(UNARMED) then
        bt.weapon[side] = bt.weapon[side] + 1
        if bt.weapon[side] >= 2 then return 'dq', 'Waffe gezogen' end
    else
        bt.weapon[side] = 0
    end
    return nil
end

local function tick(bt)
    local v = S.Venue(bt.venue)
    local t = S.Now()
    if bt.phase == 'round' then
        for _, side in ipairs({ 'a', 'b' }) do
            local verdict, why = checkBoxer(bt, v, side)
            if verdict == 'ko' then return B.Finish(bt, other(side), 'ko', nil) end
            if verdict == 'dq' then
                S.Audit(nil, 'bout_auto_dq', { bout = bt.id, side = side, why = why }, 1)
                return B.Finish(bt, other(side), 'dq', nil)
            end
        end
        if t >= bt.endsAt then
            bt.phase, bt.endsAt = 'break', t + CB.BreakSeconds
            push(v, bt, ('Ende der Runde %d.'):format(bt.round))
        end
    elseif bt.phase == 'break' and t >= bt.endsAt then
        if not bt.scores[bt.round] then bt.scores[bt.round] = { 10, 10 } end
        if bt.round >= bt.rounds then
            local w = L.Decision(bt.scores)
            return B.Finish(bt, w, w == 'draw' and 'draw' or 'points', nil)
        end
        startRound(bt, bt.round + 1)
        push(v, bt, ('Runde %d!'):format(bt.round))
    end
end

CreateThread(function()
    local sweep = 0
    while true do
        local any = next(B.Live) ~= nil
        Wait(any and 1000 or 5000)
        if S.Ready then
            for venue, id in pairs(B.Live) do
                local bt = B.Bouts[id]
                if bt and bt.status == 'fighting' then
                    RM.WithLock('bout:' .. id, function() if bt.status == 'fighting' then tick(bt) end end)
                else
                    B.Live[venue] = nil
                end
            end
            sweep = sweep + 1
            if sweep >= 12 then
                sweep = 0
                local t = S.Now()
                for _, bt in pairs(B.Bouts) do
                    if bt.status == 'open' and t - bt.created_at > 86400 then
                        RM.WithLock('bout:' .. bt.id, function() B.Cancel(bt, 'open', 'expired', nil) end)
                    elseif (bt.status == 'done' or bt.status == 'cancelled') and t - (bt.finished_at or t) > 3600 then
                        B.Bouts[bt.id] = nil
                    end
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Neustart
---------------------------------------------------------------------------
function B.Recover()
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_boxing_bouts WHERE status IN ('open','fighting')") or {}) do
        local bt = load(r)
        if S.Venue(bt.venue) then
            B.Bouts[bt.id] = bt
            if bt.status == 'fighting' then B.Cancel(bt, 'fighting', 'restart', nil) end
        end
    end
    -- haengende oder verwaiste Wetttoepfe: alles, was nicht zu einer offenen Ansetzung gehoert, wird erstattet
    for _, p in ipairs(MySQL.query.await("SELECT pool, SUM(status = 'settling') AS stuck FROM rm_wagers WHERE resource = ? AND status IN ('open','settling') GROUP BY pool", { RM.Resource }) or {}) do
        local id = tonumber(tostring(p.pool):match('^boxing:bout:(%d+)$'))
        local bt = id and B.Bouts[id]
        if not bt or bt.status ~= 'open' or (tonumber(p.stuck) or 0) > 0 then
            MySQL.update.await("UPDATE rm_wagers SET status = 'open', token = '' WHERE pool = ? AND status = 'settling'", { p.pool })
            RM.Wagers.Refund(p.pool, 'boxing_restart')
        end
    end
    for _, v in ipairs(C.Venues) do if v.kind == 'boxing' then sync(v) end end
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function boxingOf(src, venueId)
    local v = S.Venue(venueId)
    if not v or v.kind ~= 'boxing' then return nil, 'invalid_venue' end
    if not S.AtVenue(src, v, true) then return nil, 'too_far' end
    return v
end

function B.View(src, v)
    local cid = S.Cid(src)
    local promoter = S.Has(src, 'theater.manage', v)
    local referee = S.Has(src, 'boxing.referee', v)
    local member = S.IsMember(src, v)
    local bouts = {}
    for _, bt in pairs(B.Bouts) do
        if bt.venue == v.id then
            local e = publicBout(bt)
            e.mine = bt.a.cid == cid and 'a' or (bt.b.cid == cid and 'b' or nil)
            if bt.status == 'open' then
                local tot = RM.Wagers.Totals(pool(bt.id))
                e.pot = { total = tot.total, a = tot.picks.a and tot.picks.a.amount or 0, b = tot.picks.b and tot.picks.b.amount or 0, draw = tot.picks.draw and tot.picks.draw.amount or 0 }
                e.myBets = {}
                for _, w in ipairs(RM.Wagers.Mine(pool(bt.id), cid)) do e.myBets[#e.myBets + 1] = { pick = w.pick, amount = tonumber(w.amount) } end
                e.canBet = not member and e.mine == nil
            end
            e.isRef = bt.refereeCid ~= nil and bt.refereeCid == cid
            bouts[#bouts + 1] = e
        end
    end
    table.sort(bouts, function(a, b)
        local order = { fighting = 0, open = 1, done = 2, cancelled = 3 }
        if order[a.status] ~= order[b.status] then return order[a.status] < order[b.status] end
        return a.id > b.id
    end)
    return {
        kind = 'boxing', venue = { id = v.id, label = v.label, hasJob = S.HasJob(v) },
        at = { office = S.Near(src, v.office), bets = S.Near(src, v.bets), ring = S.Near(src, v.ring.center, v.ring.radius + 3.0) },
        bouts = bouts, ladder = ladder(), me = B.Record(cid), isPromoter = promoter, isReferee = referee, isMember = member,
        nearby = promoter and S.PlayersNear(v.office, 8.0, src) or nil, funds = promoter and S.Funds(v) or nil,
        limits = { roundsMin = CB.RoundsMin, roundsMax = CB.RoundsMax, purseMax = CB.PurseMax, betMin = CB.BetMin, betMax = CB.BetMax, betMaxPerCid = CB.BetMaxPerCid,
            cutBp = CB.HouseCutBp, roundSeconds = CB.RoundSeconds, breakSeconds = CB.BreakSeconds },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash') or 0, now = S.Now(),
    }
end

local function ok(src, v, label)
    return true, { view = B.View(src, v), result = label and { label = label } or nil }
end

S.Callback('bxView', function(src, venueId)
    local v, err = boxingOf(src, venueId)
    if not v then return false, err end
    return true, B.View(src, v)
end)

local function bout(v, id)
    local bt = B.Bouts[RM.V.Int(id, 1, 2 ^ 31) or -1]
    if not bt or bt.venue ~= v.id then return nil, 'invalid_bout' end
    return bt
end

local function busyCid(cid)
    for _, bt in pairs(B.Bouts) do
        if (bt.status == 'open' or bt.status == 'fighting') and (bt.a.cid == cid or bt.b.cid == cid) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Promoter
---------------------------------------------------------------------------
S.Callback('bxCreate', function(src, venueId, aId, bId, rounds, purseWin, purseLose)
    local v, err = boxingOf(src, venueId)
    if not v then return false, err end
    if not S.HasJob(v) then return false, 'no_job' end
    if not S.Has(src, 'theater.manage', v) then return false, 'no_capability' end
    if not S.Near(src, v.office) then return false, 'not_at_office' end
    local a, ea = S.Target(src, aId, 8.0)
    if not a then return false, ea end
    local b, eb = S.Target(src, bId, 8.0)
    if not b then return false, eb end
    if a == b then return false, 'same_boxer' end
    rounds = RM.V.Int(rounds, CB.RoundsMin, CB.RoundsMax)
    purseWin = RM.V.Int(purseWin, 0, CB.PurseMax)
    purseLose = RM.V.Int(purseLose, 0, CB.PurseMax)
    if not rounds or not purseWin or not purseLose or purseLose > purseWin then return false, 'invalid_input' end
    local open = 0
    for _, bt in pairs(B.Bouts) do if bt.venue == v.id and (bt.status == 'open' or bt.status == 'fighting') then open = open + 1 end end
    if open >= CB.MaxOpenBouts then return false, 'too_many_bouts' end
    local ca, cb = S.Cid(a), S.Cid(b)
    if not ca or not cb then return false, 'not_loaded' end
    if busyCid(ca) or busyCid(cb) then return false, 'boxer_busy' end
    if S.Funds(v) < purseWin + purseLose then return false, 'not_enough_funds' end
    local na, nb = S.Name(a), S.Name(b)
    local text = ('%s gegen %s, %d Runden. Boerse: Sieger %s, Verlierer %s.'):format(na, nb, rounds, S.Money(purseWin), S.Money(purseLose))
    if not S.Ask(a, 'Boxkampf', text, 'Antreten', 'Ablehnen') then return false, 'declined' end
    if not S.Ask(b, 'Boxkampf', text, 'Antreten', 'Ablehnen') then return false, 'declined' end
    return RM.WithLock('boxing_create:' .. v.id, function()
        if busyCid(ca) or busyCid(cb) then return false, 'boxer_busy' end
        local okU, whyU = S.Use(src, 'theater.manage', v)
        if not okU then return false, whyU end
        if not S.Take(v, purseWin + purseLose, 'boxing_purse_reserve') then return false, 'not_enough_funds' end
        local t = S.Now()
        local id = MySQL.insert.await('INSERT INTO rm_boxing_bouts (venue, a_cid, a_name, b_cid, b_name, rounds, purse_win, purse_lose, promoter, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { v.id, ca, na, cb, nb, rounds, purseWin, purseLose, S.Cid(src) or '', t })
        if not id then
            S.Give(v, purseWin + purseLose, 'boxing_purse_return')
            return false, 'db_error'
        end
        B.Bouts[id] = load({ id = id, venue = v.id, a_cid = ca, a_name = na, b_cid = cb, b_name = nb, rounds = rounds, purse_win = purseWin,
            purse_lose = purseLose, status = 'open', created_at = t, promoter = S.Cid(src) })
        S.Audit(src, 'bout_create', { bout = id, a = ca, b = cb, rounds = rounds, purse = purseWin + purseLose })
        S.Push(v, 'bout', { bout = publicBout(B.Bouts[id]), note = ('Neu angesetzt: %s gegen %s.'):format(na, nb) })
        return ok(src, v, 'Kampf angesetzt. Wetten sind eroeffnet.')
    end)
end)

S.Callback('bxCancel', function(src, venueId, id)
    local v, err = boxingOf(src, venueId)
    if not v then return false, err end
    if not S.Has(src, 'theater.manage', v) then return false, 'no_capability' end
    local bt, e2 = bout(v, id)
    if not bt then return false, e2 end
    local done = RM.WithLock('bout:' .. bt.id, function() return B.Cancel(bt, 'open', 'promoter', src) end)
    if not done then return false, 'not_open' end
    return ok(src, v, 'Ansetzung zurueckgenommen, Wetten erstattet.')
end)

---------------------------------------------------------------------------
-- Wetten
---------------------------------------------------------------------------
S.Callback('bxBet', function(src, venueId, id, pick, amount)
    local v, err = boxingOf(src, venueId)
    if not v then return false, err end
    if not S.Near(src, v.bets) then return false, 'not_at_counter' end
    local bt, e2 = bout(v, id)
    if not bt then return false, e2 end
    if bt.status ~= 'open' then return false, 'bets_closed' end
    if pick ~= 'a' and pick ~= 'b' and pick ~= 'draw' then return false, 'invalid_pick' end
    local cid = S.Cid(src)
    if cid == bt.a.cid or cid == bt.b.cid then return false, 'boxer_cannot_bet' end
    if S.IsMember(src, v) then return false, 'staff_cannot_bet' end
    local label = pick == 'draw' and 'Unentschieden' or bt[pick].name
    return RM.WithLock('bout:' .. bt.id, function()
        if bt.status ~= 'open' then return false, 'bets_closed' end
        local wid, why = RM.Wagers.Place(src, pool(bt.id), pick, amount, { min = CB.BetMin, max = CB.BetMax, maxPerCid = CB.BetMaxPerCid, label = label })
        if not wid then return false, why end
        S.Audit(src, 'bet', { bout = bt.id, pick = pick, amount = amount, wager = wid })
        return ok(src, v, ('Wette angenommen: %s auf %s.'):format(S.Money(amount), label))
    end)
end)

---------------------------------------------------------------------------
-- Ringrichter
---------------------------------------------------------------------------
local function refereeOf(src, venueId, id)
    local v, err = boxingOf(src, venueId)
    if not v then return nil, nil, err end
    if not S.Has(src, 'boxing.referee', v) then return nil, nil, 'no_capability' end
    if not S.Near(src, v.ring.center, v.ring.radius + 3.0) then return nil, nil, 'not_at_ring' end
    local bt, e2 = bout(v, id)
    if not bt then return nil, nil, e2 end
    local cid = S.Cid(src)
    if cid == bt.a.cid or cid == bt.b.cid then return nil, nil, 'own_fight' end
    return v, bt
end

S.Callback('bxStart', function(src, venueId, id)
    local v, bt, err = refereeOf(src, venueId, id)
    if not v then return false, err end
    if B.Live[v.id] then return false, 'ring_busy' end
    local sa, sb = srcOf(bt.a.cid), srcOf(bt.b.cid)
    if not sa or not sb then return false, 'boxer_missing' end
    if not RM.IsNear(sa, v.ring.center, v.ring.radius) or not RM.IsNear(sb, v.ring.center, v.ring.radius) then return false, 'boxers_not_in_ring' end
    local okU, whyU = S.Use(src, 'boxing.referee', v)
    if not okU then return false, whyU end
    return RM.WithLock('bout:' .. bt.id, function()
        if B.Live[v.id] then return false, 'ring_busy' end
        local n = MySQL.update.await("UPDATE rm_boxing_bouts SET status = 'fighting', referee_cid = ? WHERE id = ? AND status = 'open'", { S.Cid(src), bt.id })
        if (n or 0) ~= 1 then return false, 'not_open' end
        bt.status, bt.refereeCid, bt.refereeName = 'fighting', S.Cid(src), S.Name(src)
        for side, s in pairs({ a = sa, b = sb }) do
            local okH, hp = pcall(GetEntityHealth, GetPlayerPed(s))
            bt.health[side] = okH and tonumber(hp) or nil
            RM.Notify(s, 'Ring frei! Nur Faeuste, bleibt in den Seilen.', 'info', 6000)
        end
        B.Live[v.id] = bt.id
        startRound(bt, 1)
        S.Audit(src, 'bout_start', { bout = bt.id })
        push(v, bt, ('Ring frei: %s gegen %s, Runde 1!'):format(bt.a.name, bt.b.name))
        return ok(src, v, 'Kampf eroeffnet. Wetten geschlossen.')
    end)
end)

S.Callback('bxScore', function(src, venueId, id, round, a, b)
    local v, bt, err = refereeOf(src, venueId, id)
    if not v then return false, err end
    if bt.status ~= 'fighting' then return false, 'not_fighting' end
    if bt.refereeCid ~= S.Cid(src) then return false, 'not_your_fight' end
    round = RM.V.Int(round, 1, bt.rounds)
    if not round then return false, 'invalid_round' end
    if round > bt.round or (round == bt.round and bt.phase == 'round') then return false, 'round_running' end
    local sa, sb = L.ValidScore(a, b)
    if not sa then return false, 'invalid_score' end
    return RM.WithLock('bout:' .. bt.id, function()
        if bt.status ~= 'fighting' then return false, 'not_fighting' end
        if bt.scores[round] then return false, 'already_scored' end
        bt.scores[round] = { sa, sb }
        MySQL.update.await('UPDATE rm_boxing_bouts SET scores = ? WHERE id = ?', { scoresJson(bt), bt.id })
        S.Audit(src, 'bout_score', { bout = bt.id, round = round, a = sa, b = sb })
        if round == bt.rounds and bt.phase == 'break' then
            local w = L.Decision(bt.scores)
            B.Finish(bt, w, w == 'draw' and 'draw' or 'points', src)
            return ok(src, v, 'Wertung abgegeben, Kampf entschieden.')
        end
        push(v, bt, ('Runde %d gewertet: %d-%d.'):format(round, sa, sb))
        return ok(src, v, 'Runde gewertet.')
    end)
end)

S.Callback('bxCall', function(src, venueId, id, method, winner)
    local v, bt, err = refereeOf(src, venueId, id)
    if not v then return false, err end
    if bt.status ~= 'fighting' then return false, 'not_fighting' end
    if bt.refereeCid ~= S.Cid(src) then return false, 'not_your_fight' end
    if method ~= 'ko' and method ~= 'tko' and method ~= 'dq' and method ~= 'nc' then return false, 'invalid_method' end
    if method ~= 'nc' and winner ~= 'a' and winner ~= 'b' then return false, 'invalid_winner' end
    local done = RM.WithLock('bout:' .. bt.id, function()
        if bt.status ~= 'fighting' then return false end
        if method == 'nc' then return B.Cancel(bt, 'fighting', 'referee', src) end
        return B.Finish(bt, winner, method, src)
    end)
    if not done then return false, 'not_fighting' end
    return ok(src, v, method == 'nc' and 'Kampf ohne Wertung beendet.' or 'Entscheidung verkuendet.')
end)
