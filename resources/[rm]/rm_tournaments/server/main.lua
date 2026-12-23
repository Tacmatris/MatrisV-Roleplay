--[[
    rm_tournaments :: server/main.lua
    Turnierverwaltung: anlegen (tournament.referee), Anmeldung am Brett (Startgeld in Treuhand rm_tourn_entries), Wetten auf den
    Sieger (RM.Wagers), Start durch den Kampfrichter (Sponsor aus der Verbandskasse), Abschluss mit Preisaufteilung,
    Wettabrechnung und Ranglisten (Elo je Disziplin). Laeufe: server/race.lua, server/shooting.lua.

    Anti-Exploit: Startgeld wird sofort abgebucht und liegt als Zeile in der DB; Abschluss und Absage sind bedingte UPDATEs
    (Turnier-Status, Zeile paid -> settled/refunded), sodass nichts doppelt ausgezahlt werden kann. Teilnehmer, Kampfrichter und
    Verbandsmitglieder wetten nicht; wer gewettet hat, tritt nicht an. Wettschluss mit dem Start.
]]

Tourn = { Ready = false, List = {}, Runs = {} }
local T = Tourn
local C = Config
local CT = Config.Tournament
local L = TournLogic
local RES = GetCurrentResourceName()

function T.Now() return os.time() end
function T.Audit(src, action, data, sev) RM.Audit(src, 'tournament', action, data, sev or 0) end
function T.Cid(src) return src and RM.GetCid(src) or nil end
function T.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function T.Money(c) return RM.FormatMoney(c) end

function T.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not T.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function T.SrcOf(cid)
    local p = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid)
    local s = tonumber(type(p) == 'table' and (p.source or p.src) or p)
    if s and GetPlayerName(s) then return s end
    return nil
end

T.RaceById, T.RangeById = {}, {}
for _, r in ipairs(C.Races) do T.RaceById[r.id] = r end
for _, r in ipairs(C.Ranges) do T.RangeById[r.id] = r end

function T.Course(t) return t.discipline == 'race' and T.RaceById[t.course] or T.RangeById[t.course] end
function T.CourseCity(t) local c = T.Course(t) return c and c.city or 'valentine' end

function T.BoardAt(src)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, b in ipairs(C.Boards) do if #(pos - b.coords) <= C.Radius + 1.5 then return b end end
    return nil
end

---------------------------------------------------------------------------
-- Job-Creator und Kasse
---------------------------------------------------------------------------
function T.HasJob() return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) ~= nil end
function T.Has(src, cap)
    if not T.HasJob() then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) }) == true
end
function T.Use(src, cap)
    if not T.HasJob() then return false, 'no_job' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) })
end
function T.IsMember(src) return T.HasJob() and RM.SafeExport('rm_job_creator', 'IsMember', false, src, C.Job) == true end
function T.Funds() return T.HasJob() and (tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, C.Job)) or 0) or 0 end
function T.Take(amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    return T.HasJob() and RM.Jobs.RemoveJobFunds(C.Job, amount, reason) == true
end
function T.Give(amount, reason, city)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if T.HasJob() and RM.Jobs.AddJobFunds(C.Job, amount, reason) then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city or 'valentine', amount, reason) == true
end
function T.Income(city, gross, reason)
    gross = L.Int(gross)
    if gross <= 0 then return 0 end
    local tax = 0
    if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, city, 'amusement', gross, reason)) end
    if tax < 0 or tax > gross then tax = 0 end
    T.Give(gross - tax, reason, city)
    return tax
end
function T.PayCid(cid, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

local function pool(id) return ('tourn:%d'):format(id) end

---------------------------------------------------------------------------
-- Laden
---------------------------------------------------------------------------
local function loadEntries(t)
    t.entries = {}
    for _, e in ipairs(MySQL.query.await("SELECT id, cid, name, fee, status, rank_no, result, detail, payout FROM rm_tourn_entries WHERE tournament_id = ? AND status <> 'refunded' ORDER BY id", { t.id }) or {}) do
        t.entries[#t.entries + 1] = { id = tonumber(e.id), cid = e.cid, name = e.name, fee = tonumber(e.fee) or 0, status = e.status,
            rank = tonumber(e.rank_no) or 0, result = tonumber(e.result), detail = e.detail, payout = tonumber(e.payout) or 0 }
    end
end

local function fromRow(r)
    local t = { id = tonumber(r.id), title = r.title, discipline = r.discipline, course = r.course, fee = tonumber(r.fee), max_entrants = tonumber(r.max_entrants),
        min_entrants = tonumber(r.min_entrants), split = r.split, sponsor = tonumber(r.sponsor) or 0, sponsor_held = tonumber(r.sponsor_held) == 1,
        cut_bp = tonumber(r.cut_bp) or 0, starts_at = tonumber(r.starts_at), status = r.status, referee_cid = r.referee_cid, created_by = r.created_by,
        results = RM.JsonDecode(r.results, nil), created_at = tonumber(r.created_at), finished_at = tonumber(r.finished_at) or 0 }
    loadEntries(t)
    return t
end

function T.EntryById(t, id)
    for _, e in ipairs(t.entries) do if e.id == id then return e end end
    return nil
end

function T.EntryByCid(t, cid)
    for _, e in ipairs(t.entries) do if e.cid == cid then return e end end
    return nil
end

local function notifyEntrants(t, msg, ntype)
    for _, e in ipairs(t.entries) do
        local s = T.SrcOf(e.cid)
        if s then RM.Notify(s, msg, ntype or 'info', 8000) end
    end
end

---------------------------------------------------------------------------
-- Absage und Abschluss
---------------------------------------------------------------------------
function T.Cancel(t, from, reason, by)
    local n = MySQL.update.await("UPDATE rm_tournaments SET status = 'cancelled', finished_at = ? WHERE id = ? AND status = ?", { T.Now(), t.id, from })
    if (n or 0) ~= 1 then return false end
    t.status = 'cancelled'
    T.Runs[t.id] = nil
    local refunded = 0
    for _, e in ipairs(MySQL.query.await("SELECT id, cid, fee FROM rm_tourn_entries WHERE tournament_id = ? AND status = 'paid'", { t.id }) or {}) do
        local m = MySQL.update.await("UPDATE rm_tourn_entries SET status = 'refunded' WHERE id = ? AND status = 'paid'", { e.id })
        if (m or 0) == 1 and T.PayCid(e.cid, tonumber(e.fee) or 0, ('tourn_refund:%d'):format(t.id)) then refunded = refunded + (tonumber(e.fee) or 0) end
    end
    if t.sponsor_held then
        T.Give(t.sponsor, ('tourn_sponsor_return:%d'):format(t.id), T.CourseCity(t))
        MySQL.update.await('UPDATE rm_tournaments SET sponsor_held = 0 WHERE id = ?', { t.id })
        t.sponsor_held = false
    end
    local bets = RM.Wagers.Refund(pool(t.id), 'tourn_refund')
    notifyEntrants(t, ('Turnier "%s" abgesagt. Startgeld wird erstattet.'):format(t.title), 'info')
    T.Audit(by, 'cancel', { tournament = t.id, from = from, reason = reason, refunded = refunded, bets = bets }, 1)
    return true
end

local function updateRatings(t, order, last, byEntry)
    local ratings, cids = {}, {}
    for _, e in ipairs(t.entries) do
        local r = MySQL.single.await('SELECT rating, best FROM rm_tourn_ratings WHERE cid = ? AND discipline = ?', { e.cid, t.discipline })
        ratings[e.id] = r and tonumber(r.rating) or C.Rating.Start
        cids[e.id] = { cid = e.cid, name = e.name, best = r and tonumber(r.best) or nil }
    end
    local nr = L.EloMulti(ratings, order, last, C.Rating.K)
    for _, e in ipairs(t.entries) do
        local res = byEntry['e' .. e.id]
        local best = cids[e.id].best
        local value = res and not res.dq and not res.dnf and res.result or nil
        if value then
            if best == nil or (t.discipline == 'race' and value < best) or (t.discipline == 'shooting' and value > best) then best = value end
        end
        local win = order[1] == e.id and 1 or 0
        MySQL.insert.await([[INSERT INTO rm_tourn_ratings (cid, discipline, name, rating, events, wins, best, updated_at) VALUES (?, ?, ?, ?, 1, ?, ?, ?)
            ON DUPLICATE KEY UPDATE name = VALUES(name), rating = VALUES(rating), events = events + 1, wins = wins + VALUES(wins), best = VALUES(best), updated_at = VALUES(updated_at)]],
            { e.cid, t.discipline, e.name, nr[e.id] or ratings[e.id], win, best, T.Now() })
    end
end

--- results = { ['e' .. entryId] = { result, hits, dq, dnf, detail } } (Text-Schluessel, damit JSON sauber bleibt)
function T.Finalize(t, results, from, by)
    local n = MySQL.update.await("UPDATE rm_tournaments SET status = 'done', results = ?, finished_at = ? WHERE id = ? AND status = ?",
        { RM.JsonEncode(results), T.Now(), t.id, from })
    if (n or 0) ~= 1 then return false end
    t.status, t.results, t.finished_at = 'done', results, T.Now()
    T.Runs[t.id] = nil
    local list = {}
    for _, e in ipairs(t.entries) do
        local r = results['e' .. e.id] or { dnf = true }
        list[#list + 1] = { id = e.id, result = r.result, hits = r.hits, dq = r.dq, dnf = r.dnf }
    end
    local order, last = L.Rank(list, t.discipline)
    local pot = 0
    for _, e in ipairs(t.entries) do if e.status == 'paid' then pot = pot + e.fee end end
    if t.sponsor_held then pot = pot + t.sponsor end
    local split = CT.Splits[t.split] or CT.Splits.winner
    local pr = L.Prizes(pot, t.cut_bp, split.shares, #order)
    local city = T.CourseCity(t)
    local rankOf = {}
    for i, id in ipairs(order) do rankOf[id] = i end
    for _, e in ipairs(t.entries) do
        local rank = rankOf[e.id] or 0
        local payout = rank > 0 and (pr.prizes[rank] or 0) or 0
        local r = results['e' .. e.id] or {}
        local m = MySQL.update.await("UPDATE rm_tourn_entries SET status = 'settled', rank_no = ?, result = ?, detail = ?, payout = ? WHERE id = ? AND status = 'paid'",
            { rank, r.result, tostring(r.detail or ''):sub(1, 255), payout, e.id })
        if (m or 0) == 1 then
            e.status, e.rank, e.result, e.detail, e.payout = 'settled', rank, r.result, r.detail, payout
            if payout > 0 and not T.PayCid(e.cid, payout, ('tourn_prize:%d'):format(t.id)) then RM.Log('ERROR', 'Turnier %d: Preisgeld an %s fehlgeschlagen', t.id, e.cid) end
            local s = T.SrcOf(e.cid)
            if s then
                RM.Notify(s, rank > 0 and ('%s: Platz %d%s.'):format(t.title, rank, payout > 0 and (', Preisgeld ' .. T.Money(payout)) or '')
                    or ('%s: ohne Wertung.'):format(t.title), rank == 1 and 'success' or 'info', 10000)
            end
        end
    end
    -- Rundungsreste und Verbandsanteil
    local paidOut = 0
    for _, v in pairs(pr.prizes) do paidOut = paidOut + v end
    T.Income(city, pot - paidOut, ('tourn_cut:%d'):format(t.id))
    if order[1] then
        local res = RM.Wagers.Settle(pool(t.id), { ['e' .. order[1]] = true }, C.Bets.HouseCutBp, 'tourn_bets')
        if res.cut > 0 then T.Income(city, res.cut, ('tourn_bets:%d'):format(t.id)) end
    else
        RM.Wagers.Refund(pool(t.id), 'tourn_refund')
    end
    updateRatings(t, order, last, results)
    T.Audit(by, 'finalize', { tournament = t.id, pot = pot, winner = order[1], ranked = #order })
    return true
end

---------------------------------------------------------------------------
-- Zeitsteuerung
---------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(15000)
        if T.Ready then
            local now = T.Now()
            for id, t in pairs(T.List) do
                RM.WithLock('tourn:' .. id, function()
                    if t.status == 'open' and now > t.starts_at + CT.StartWindowMinutes * 60 then
                        T.Cancel(t, 'open', 'not_started', nil)
                    elseif t.status == 'review' and now > (t.review_at or now) + CT.ReviewMinutes * 60 then
                        T.Finalize(t, t.results or {}, 'review', nil)
                    end
                end)
                if (t.status == 'done' or t.status == 'cancelled') and now - (t.finished_at or now) > 3 * 86400 then T.List[id] = nil end
            end
        end
    end
end)

function T.Recover()
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_tournaments WHERE status IN ('open','running','review') OR finished_at > ?", { T.Now() - 3 * 86400 }) or {}) do
        local t = fromRow(r)
        T.List[t.id] = t
        if t.status == 'running' then T.Cancel(t, 'running', 'restart', nil)
        elseif t.status == 'review' then T.Finalize(t, t.results or {}, 'review', nil) end
    end
    for _, p in ipairs(MySQL.query.await("SELECT pool, SUM(status = 'settling') AS stuck FROM rm_wagers WHERE resource = ? AND status IN ('open','settling') GROUP BY pool", { RM.Resource }) or {}) do
        local id = tonumber(tostring(p.pool):match('^tourn:(%d+)$'))
        local t = id and T.List[id]
        if not t or t.status ~= 'open' or (tonumber(p.stuck) or 0) > 0 then
            MySQL.update.await("UPDATE rm_wagers SET status = 'open', token = '' WHERE pool = ? AND status = 'settling'", { p.pool })
            RM.Wagers.Refund(p.pool, 'tourn_restart')
        end
    end
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function ladder(discipline)
    local out = {}
    for i, r in ipairs(MySQL.query.await('SELECT name, rating, events, wins, best FROM rm_tourn_ratings WHERE discipline = ? ORDER BY rating DESC, wins DESC LIMIT 15', { discipline }) or {}) do
        out[i] = { rank = i, name = r.name, rating = tonumber(r.rating), events = tonumber(r.events), wins = tonumber(r.wins), best = tonumber(r.best) }
    end
    return out
end

function T.Public(t, cid, member)
    local c = T.Course(t)
    local split = CT.Splits[t.split] or CT.Splits.winner
    local pot = 0
    local entries = {}
    for _, e in ipairs(t.entries) do
        if e.status ~= 'refunded' then
            pot = pot + e.fee
            entries[#entries + 1] = { id = e.id, name = e.name, me = e.cid == cid, rank = e.rank, result = e.result, detail = e.detail, payout = e.payout }
        end
    end
    local out = { id = t.id, title = t.title, discipline = t.discipline, course = t.course, courseLabel = c and c.label or t.course, fee = t.fee,
        maxEntrants = t.max_entrants, minEntrants = t.min_entrants, split = t.split, splitLabel = split.label, sponsor = t.sponsor, cutBp = t.cut_bp,
        startsAt = t.starts_at, status = t.status, entries = entries, pot = pot + t.sponsor, isRef = t.referee_cid ~= '' and t.referee_cid == cid,
        mine = T.EntryByCid(t, cid) ~= nil }
    if t.status == 'open' then
        local tot = RM.Wagers.Totals(pool(t.id))
        out.bets = { total = tot.total, picks = {} }
        for k, v in pairs(tot.picks) do out.bets.picks[k] = v.amount end
        out.myBets = {}
        for _, w in ipairs(RM.Wagers.Mine(pool(t.id), cid)) do out.myBets[#out.myBets + 1] = { pick = w.pick, label = w.pick_label, amount = tonumber(w.amount) } end
        out.canBet = not out.mine and not member and t.created_by ~= cid
    end
    local run = T.Runs[t.id]
    if run and run.Summary then out.live = run.Summary(run) end
    return out
end

function T.View(src)
    local cid = T.Cid(src)
    local member = T.IsMember(src)
    local list = {}
    for _, t in pairs(T.List) do list[#list + 1] = T.Public(t, cid, member) end
    local order = { running = 0, review = 1, open = 2, done = 3, cancelled = 4 }
    table.sort(list, function(a, b)
        if order[a.status] ~= order[b.status] then return order[a.status] < order[b.status] end
        if a.status == 'open' then return a.startsAt < b.startsAt end
        return a.id > b.id
    end)
    local courses = { race = {}, shooting = {} }
    for _, r in ipairs(C.Races) do courses.race[#courses.race + 1] = { id = r.id, label = r.label, mounted = r.mounted, checkpoints = #r.checkpoints } end
    for _, r in ipairs(C.Ranges) do courses.shooting[#courses.shooting + 1] = { id = r.id, label = r.label, targets = r.targets } end
    local splits = {}
    for k, s in pairs(CT.Splits) do splits[#splits + 1] = { id = k, label = s.label } end
    table.sort(splits, function(a, b) return a.id < b.id end)
    local referee = T.Has(src, 'tournament.referee')
    return {
        tournaments = list, ladders = { race = ladder('race'), shooting = ladder('shooting') }, atBoard = T.BoardAt(src) ~= nil,
        isReferee = referee, isMember = member, courses = courses, splits = splits, funds = referee and T.Funds() or nil,
        limits = { minutesMin = CT.LeadMinutesMin, minutesMax = CT.LeadMinutesMax, feeMax = CT.FeeMax, entrantsMin = CT.EntrantsMin, entrantsMax = CT.EntrantsMax,
            sponsorMax = CT.SponsorMax, cutBp = CT.CutBp, betMin = C.Bets.Min, betMax = C.Bets.Max, betMaxPerCid = C.Bets.MaxPerCid, betCutBp = C.Bets.HouseCutBp },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash') or 0, now = T.Now(),
    }
end

local function ok(src, label) return true, { view = T.View(src), result = label and { label = label } or nil } end
T.Ok = ok

T.Callback('tView', function(src)
    if not T.BoardAt(src) then
        local near = false
        for _, run in pairs(T.Runs) do if run.Near and run.Near(run, src) then near = true end end
        if not near then return false, 'not_at_board' end
    end
    return true, T.View(src)
end)

local function get(id)
    local t = T.List[RM.V.Int(id, 1, 2 ^ 31) or -1]
    if not t then return nil, 'invalid_tournament' end
    return t
end

---------------------------------------------------------------------------
-- Anmeldung und Wetten
---------------------------------------------------------------------------
T.Callback('tJoin', function(src, id)
    if not T.BoardAt(src) then return false, 'not_at_board' end
    local t, err = get(id)
    if not t then return false, err end
    local cid = T.Cid(src)
    if not cid then return false, 'not_loaded' end
    if t.created_by == cid then return false, 'own_tournament' end
    if #RM.Wagers.Mine(pool(t.id), cid) > 0 then return false, 'has_bets' end
    return RM.WithLock('tourn:' .. t.id, function()
        if t.status ~= 'open' then return false, 'registration_closed' end
        if T.EntryByCid(t, cid) then return false, 'already_registered' end
        if #t.entries >= t.max_entrants then return false, 'tournament_full' end
        if t.fee > 0 and not RM.Bridge.RemoveMoney(src, t.fee, 'cash', 'tourn_fee') then return false, 'not_enough_money' end
        local okI, eid = pcall(MySQL.insert.await, 'INSERT INTO rm_tourn_entries (tournament_id, cid, name, fee, created_at) VALUES (?, ?, ?, ?, ?)',
            { t.id, cid, T.Name(src), t.fee, T.Now() })
        if not okI or not eid then
            if t.fee > 0 then RM.Bridge.AddMoney(src, t.fee, 'cash', 'tourn_fee_refund') end
            return false, 'already_registered'
        end
        t.entries[#t.entries + 1] = { id = eid, cid = cid, name = T.Name(src), fee = t.fee, status = 'paid', rank = 0, payout = 0 }
        T.Audit(src, 'join', { tournament = t.id, entry = eid, fee = t.fee })
        return ok(src, ('Angemeldet fuer "%s".'):format(t.title))
    end)
end)

T.Callback('tLeave', function(src, id)
    if not T.BoardAt(src) then return false, 'not_at_board' end
    local t, err = get(id)
    if not t then return false, err end
    local cid = T.Cid(src)
    return RM.WithLock('tourn:' .. t.id, function()
        if t.status ~= 'open' then return false, 'registration_closed' end
        local e = T.EntryByCid(t, cid)
        if not e then return false, 'not_registered' end
        local tot = RM.Wagers.Totals(pool(t.id))
        if tot.picks['e' .. e.id] then return false, 'has_bets_on_you' end
        local n = MySQL.update.await("UPDATE rm_tourn_entries SET status = 'refunded' WHERE id = ? AND status = 'paid'", { e.id })
        if (n or 0) ~= 1 then return false, 'not_registered' end
        if e.fee > 0 then RM.Bridge.AddMoney(src, e.fee, 'cash', 'tourn_fee_refund') end
        local keep = {}
        for _, x in ipairs(t.entries) do if x.id ~= e.id then keep[#keep + 1] = x end end
        t.entries = keep
        T.Audit(src, 'leave', { tournament = t.id, entry = e.id })
        return ok(src, 'Abgemeldet, Startgeld erstattet.')
    end)
end)

T.Callback('tBet', function(src, id, entryId, amount)
    if not T.BoardAt(src) then return false, 'not_at_board' end
    local t, err = get(id)
    if not t then return false, err end
    local cid = T.Cid(src)
    if T.EntryByCid(t, cid) then return false, 'entrant_cannot_bet' end
    if T.IsMember(src) or t.created_by == cid then return false, 'staff_cannot_bet' end
    local e = T.EntryById(t, RM.V.Int(entryId, 1, 2 ^ 31) or -1)
    if not e then return false, 'invalid_pick' end
    return RM.WithLock('tourn:' .. t.id, function()
        if t.status ~= 'open' then return false, 'bets_closed' end
        local wid, why = RM.Wagers.Place(src, pool(t.id), 'e' .. e.id, amount, { min = C.Bets.Min, max = C.Bets.Max, maxPerCid = C.Bets.MaxPerCid, label = e.name })
        if not wid then return false, why end
        T.Audit(src, 'bet', { tournament = t.id, entry = e.id, amount = amount })
        return ok(src, ('Wette auf %s angenommen.'):format(e.name))
    end)
end)

---------------------------------------------------------------------------
-- Kampfrichter (tournament.referee)
---------------------------------------------------------------------------
T.Callback('tCreate', function(src, input)
    if not T.Has(src, 'tournament.referee') then return false, 'no_capability' end
    if not T.BoardAt(src) then return false, 'not_at_board' end
    local courses = { race = T.RaceById, shooting = T.RangeById }
    local v, why = L.ValidTournament(input, CT, courses)
    if not v then return false, why end
    local open = 0
    for _, t in pairs(T.List) do if t.status == 'open' or t.status == 'running' or t.status == 'review' then open = open + 1 end end
    if open >= CT.MaxOpen then return false, 'too_many_tournaments' end
    if v.sponsor > 0 and T.Funds() < v.sponsor then return false, 'not_enough_funds' end
    local okU, whyU = T.Use(src, 'tournament.referee')
    if not okU then return false, whyU end
    local now = T.Now()
    local id = MySQL.insert.await([[INSERT INTO rm_tournaments (title, discipline, course, fee, max_entrants, min_entrants, split, sponsor, cut_bp, starts_at, created_by, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { v.title, v.discipline, v.course, v.fee, v.maxEntrants, v.minEntrants, v.split, v.sponsor, CT.CutBp, now + v.startIn, T.Cid(src), now })
    if not id then return false, 'db_error' end
    T.List[id] = fromRow({ id = id, title = v.title, discipline = v.discipline, course = v.course, fee = v.fee, max_entrants = v.maxEntrants, min_entrants = v.minEntrants,
        split = v.split, sponsor = v.sponsor, sponsor_held = 0, cut_bp = CT.CutBp, starts_at = now + v.startIn, status = 'open', referee_cid = '', created_by = T.Cid(src), created_at = now })
    T.Audit(src, 'create', { tournament = id, discipline = v.discipline, course = v.course, fee = v.fee, sponsor = v.sponsor })
    return ok(src, 'Turnier ausgeschrieben.')
end)

T.Callback('tCancel', function(src, id)
    if not T.Has(src, 'tournament.referee') then return false, 'no_capability' end
    local t, err = get(id)
    if not t then return false, err end
    local done = RM.WithLock('tourn:' .. t.id, function() return T.Cancel(t, 'open', 'referee', src) end)
    if not done then return false, 'not_open' end
    return ok(src, 'Turnier abgesagt, alles erstattet.')
end)

T.Callback('tStart', function(src, id)
    if not T.Has(src, 'tournament.referee') then return false, 'no_capability' end
    local t, err = get(id)
    if not t then return false, err end
    local c = T.Course(t)
    if not c then return false, 'invalid_course' end
    local spot = t.discipline == 'race' and c.start or c.stand
    if not RM.IsNear(src, spot, 25.0) then return false, 'not_at_course' end
    local now = T.Now()
    if now < t.starts_at - 300 then return false, 'too_early' end
    if T.EntryByCid(t, T.Cid(src)) then return false, 'own_tournament' end
    for _, run in pairs(T.Runs) do if run.course == c.id then return false, 'course_busy' end end
    if #t.entries < t.min_entrants then return false, 'too_few_entrants' end
    local okU, whyU = T.Use(src, 'tournament.referee')
    if not okU then return false, whyU end
    return RM.WithLock('tourn:' .. t.id, function()
        local n = MySQL.update.await("UPDATE rm_tournaments SET status = 'running', referee_cid = ? WHERE id = ? AND status = 'open'", { T.Cid(src), t.id })
        if (n or 0) ~= 1 then return false, 'not_open' end
        t.status, t.referee_cid = 'running', T.Cid(src)
        if t.sponsor > 0 then
            if T.Take(t.sponsor, ('tourn_sponsor:%d'):format(t.id)) then
                MySQL.update.await('UPDATE rm_tournaments SET sponsor_held = 1 WHERE id = ?', { t.id })
                t.sponsor_held = true
            else
                MySQL.update.await('UPDATE rm_tournaments SET sponsor = 0 WHERE id = ?', { t.id })
                t.sponsor = 0
                RM.Notify(src, 'Die Verbandskasse reicht nicht fuer den Sponsor - es geht ohne.', 'error')
            end
        end
        local started, why = (t.discipline == 'race' and Race or Shooting).Start(t, c, src)
        if not started then
            T.Cancel(t, 'running', why or 'start_failed', src)
            return false, why or 'start_failed'
        end
        T.Audit(src, 'start', { tournament = t.id, entrants = #t.entries })
        return ok(src, 'Turnier gestartet. Wettschluss.')
    end)
end)

--- Laeufe melden das Ende: Rennen direkt abschliessen, Schiessen zur Pruefung
function T.RunFinished(t, results)
    RM.WithLock('tourn:' .. t.id, function()
        if t.status ~= 'running' then return end
        if t.discipline == 'race' then
            T.Finalize(t, results, 'running', nil)
        else
            local n = MySQL.update.await("UPDATE rm_tournaments SET status = 'review', results = ? WHERE id = ? AND status = 'running'", { RM.JsonEncode(results), t.id })
            if (n or 0) == 1 then
                t.status, t.results, t.review_at = 'review', results, T.Now()
                T.Runs[t.id] = nil
                local ref = T.SrcOf(t.referee_cid)
                if ref then RM.Notify(ref, ('%s: Ergebnisse liegen zur Bestaetigung vor.'):format(t.title), 'info', 10000) end
            end
        end
    end)
end

T.Callback('tConfirm', function(src, id)
    if not T.Has(src, 'tournament.referee') then return false, 'no_capability' end
    local t, err = get(id)
    if not t then return false, err end
    if T.EntryByCid(t, T.Cid(src)) then return false, 'own_tournament' end
    local done = RM.WithLock('tourn:' .. t.id, function() return t.status == 'review' and T.Finalize(t, t.results or {}, 'review', src) end)
    if not done then return false, 'not_in_review' end
    return ok(src, 'Ergebnis bestaetigt, Preise ausgezahlt.')
end)

T.Callback('tDisqualify', function(src, id, entryId)
    if not T.Has(src, 'tournament.referee') then return false, 'no_capability' end
    local t, err = get(id)
    if not t then return false, err end
    if T.EntryByCid(t, T.Cid(src)) then return false, 'own_tournament' end
    local e = T.EntryById(t, RM.V.Int(entryId, 1, 2 ^ 31) or -1)
    if not e then return false, 'invalid_entry' end
    return RM.WithLock('tourn:' .. t.id, function()
        if t.status == 'review' then
            t.results = t.results or {}
            local r = t.results['e' .. e.id] or {}
            r.dq, r.detail = true, 'disqualifiziert (Kampfrichter)'
            t.results['e' .. e.id] = r
            MySQL.update.await('UPDATE rm_tournaments SET results = ? WHERE id = ?', { RM.JsonEncode(t.results), t.id })
        elseif t.status == 'running' and T.Runs[t.id] and T.Runs[t.id].Disqualify then
            T.Runs[t.id].Disqualify(T.Runs[t.id], e.id, 'Kampfrichter')
        else
            return false, 'not_running'
        end
        T.Audit(src, 'disqualify', { tournament = t.id, entry = e.id }, 1)
        return ok(src, ('%s disqualifiziert.'):format(e.name))
    end)
end)

---------------------------------------------------------------------------
-- Exporte und Start
---------------------------------------------------------------------------
exports('IsReady', function() return T.Ready end)
exports('GetTournament', function(id)
    local t = T.List[tonumber(id)]
    return t and T.Public(t, nil, false) or nil
end)
exports('GetRating', function(cid, discipline)
    local r = MySQL.single.await('SELECT rating, events, wins, best FROM rm_tourn_ratings WHERE cid = ? AND discipline = ?', { tostring(cid), tostring(discipline) })
    if not r then return { rating = C.Rating.Start, events = 0, wins = 0 } end
    return { rating = tonumber(r.rating), events = tonumber(r.events), wins = tonumber(r.wins), best = tonumber(r.best) }
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_tournaments.sql' }) then
        RM.Log('ERROR', 'rm_tournaments: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    T.Recover()
    T.Ready = true
    if not T.HasJob() then RM.Log('WARN', 'rm_tournaments: Job %s fehlt im Job-Creator - keine Kampfrichter, keine Turniere.', C.Job) end
end)
