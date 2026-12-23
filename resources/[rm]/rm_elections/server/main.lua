--[[
    rm_elections :: server/main.lua
    Ablauf je Amt: Aufstellung (Kaution + Unterstuetzer) -> Wahlkampf (oeffentliche, gedeckelte Spenden, Plakate) -> Abstimmung im
    Wahllokal -> Auszaehlung (Wahlleiter mit Gegenzeichnung, sonst automatisch) -> Amtswechsel ueber rm_job_creator.

    Anti-Manipulation:
      - Eine Stimme je Charakter UND je Spieler-Lizenz (Zweitcharaktere) und Wahl; Waehlerverzeichnis und Stimmzettel getrennt,
        Stimmzettel mit Zufallsschluessel, ohne Waehlerbezug und ohne Uhrzeit. Beides in einer Transaktion.
      - Abstimmen nur im Wahllokal, in der Wahlzeit, wahlberechtigt (Spielzeit, nicht in Haft, Ausweis); optional nur unter Aufsicht.
      - Auszaehlen nur mit election.count + Gegenzeichnung (andere Person, im Dienst) oder automatisch nach Frist; das Ergebnis
        wird aus der Datenbank berechnet, nie vom Client uebernommen. Wahlausschuss darf nicht kandidieren.
      - Alle Statuswechsel sind bedingte UPDATEs; Folgeschritte (Kautionen, Restmittel, Amtswechsel, Stichwahl) sind einzeln
        wiederholbar und werden nach einem Absturz in der Wartung fortgesetzt.
]]

Election = { Ready = false, Signoffs = {} }
local E = Election
local C = Config
local L = ElectionLogic
local RES = GetCurrentResourceName()

local StationById, BoardById = {}, {}
for key, o in pairs(C.Offices) do
    o.key = key
    for _, s in ipairs(o.stations or {}) do StationById[s.id] = { office = o, s = s } end
    for _, b in ipairs(o.boards or {}) do BoardById[b.id] = { office = o, b = b } end
end

local ACTIVE = "('nomination','campaign','voting','counting')"

function E.Now() return os.time() end
function E.Cid(src) return src and RM.GetCid(src) or nil end
function E.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function E.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function E.Audit(src, action, data, sev) RM.Audit(src, 'elections', action, data, sev or 0) end
function E.Money(c) return RM.FormatMoney(c) end

function E.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not E.Ready then return false, 'not_ready' end
        if not E.Cid(src) then return false, 'not_loaded' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

--- Rechte (jobuebergreifend, mit Ort). Rueckgabe: ok, Grund
function E.Has(src, cap)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    local ok, why = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { coords = RM.GetCoords(src) })
    return ok == true, why
end
function E.Use(src, cap, extra)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    local ctx = { coords = RM.GetCoords(src) }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, ctx)
end
function E.IsBoard(src) return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'IsMember', false, src, C.Board.Job) == true end

local function treasury(city, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city or 'state', amount, reason)
end

local function payBack(cid, amount, funds, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if funds == 'bank' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    local ok = RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason)
    if not ok then RM.Log('ERROR', 'rm_elections: Rueckzahlung %s an %s fehlgeschlagen (%s)', E.Money(amount), tostring(cid), tostring(reason)) end
    return ok == true
end

local function gazette(city, title, body)
    if RM.IsStarted('rm_government') then RM.SafeExport('rm_government', 'PostGazette', false, city, 'election', title, body) end
end

local function archive(o, title, body, ref)
    if RM.IsStarted('rm_archives') then
        RM.SafeExport('rm_archives', 'AddRecord', false, { category = 'record', city = o.city, title = title, body = body, author = 'Wahlausschuss', ref = ref })
    end
end

---------------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------------
function E.Current(officeKey)
    return MySQL.single.await('SELECT * FROM rm_elections WHERE office = ? AND status IN ' .. ACTIVE .. ' ORDER BY id DESC LIMIT 1', { officeKey })
end
function E.Get(id) return MySQL.single.await('SELECT * FROM rm_elections WHERE id = ?', { id }) end
function E.LastFinished(officeKey)
    return MySQL.single.await("SELECT * FROM rm_elections WHERE office = ? AND status IN ('done','failed','cancelled') ORDER BY id DESC LIMIT 1", { officeKey })
end
function E.Candidates(eid) return MySQL.query.await('SELECT * FROM rm_election_candidates WHERE election_id = ? ORDER BY id ASC', { eid }) or {} end
function E.OfficeRow(key) return MySQL.single.await('SELECT * FROM rm_election_offices WHERE office = ?', { key }) end

local function eligibility(src, cid)
    local info = { playtime = L.Int(RM.SafeExport('rm_core_bridge', 'GetPlaytimeMinutes', 0, src)) }
    info.jailed = RM.IsStarted('rm_law') and RM.SafeExport('rm_law', 'IsJailed', false, cid) == true
    info.hasId = not RM.IsStarted('rm_civil_licenses') or RM.SafeExport('rm_civil_licenses', 'HasValidLicense', false, cid, 'id') == true
    return info
end

local function licenseHash(src)
    local lic = RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src)
    if type(lic) ~= 'string' or lic == '' then return nil end
    return RM.Crypto.Sha256('rm_elections:' .. lic)
end

local STATUS = { nomination = 'Aufstellung', campaign = 'Wahlkampf', voting = 'Abstimmung', counting = 'Auszaehlung', done = 'Abgeschlossen',
    failed = 'Gescheitert', cancelled = 'Abgesagt' }

local function candView(c, e, showVotes)
    local donations = {}
    for _, d in ipairs(MySQL.query.await('SELECT name, amount, created_at FROM rm_election_donations WHERE candidate_id = ? ORDER BY amount DESC, id ASC LIMIT 10', { c.id }) or {}) do
        donations[#donations + 1] = { name = d.name, amount = L.Int(d.amount), at = L.Int(d.created_at) }
    end
    return { id = L.Int(c.id), name = c.name, slogan = c.slogan ~= '' and c.slogan or nil, platform = c.platform, status = c.status,
        supporters = L.Int(c.supporters), fund = L.Int(c.fund), fundSpent = L.Int(c.fund_spent), donations = donations,
        posters = L.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_election_posters WHERE election_id = ? AND candidate_id = ?', { e.id, c.id })),
        votes = showVotes and L.Int(c.votes) or nil }
end

local function electionView(e, cid)
    if not e then return nil end
    local ended = e.status == 'done' or e.status == 'failed' or e.status == 'cancelled'
    local list = {}
    for _, c in ipairs(E.Candidates(e.id)) do list[#list + 1] = candView(c, e, ended) end
    local v = { id = L.Int(e.id), kind = e.kind, status = e.status, statusLabel = STATUS[e.status] or e.status, nominationEnds = L.Int(e.nomination_ends),
        campaignEnds = L.Int(e.campaign_ends), votingEnds = L.Int(e.voting_ends), candidates = list, outcome = e.outcome ~= '' and e.outcome or nil,
        total = L.Int(e.total_votes), countedAt = L.Int(e.counted_at), note = e.note ~= '' and e.note or nil }
    if e.winner_id then
        for _, c in ipairs(list) do if c.id == L.Int(e.winner_id) then v.winner = c.name end end
    end
    if cid then
        v.voted = MySQL.scalar.await('SELECT 1 FROM rm_election_voters WHERE election_id = ? AND cid = ?', { e.id, cid }) ~= nil
        v.supported = L.Int(MySQL.scalar.await('SELECT candidate_id FROM rm_election_supporters WHERE election_id = ? AND cid = ?', { e.id, cid }))
        v.donated = L.Int(MySQL.scalar.await('SELECT COALESCE(SUM(amount), 0) FROM rm_election_donations WHERE election_id = ? AND cid = ?', { e.id, cid }))
        local mine = MySQL.single.await('SELECT id, status FROM rm_election_candidates WHERE election_id = ? AND cid = ?', { e.id, cid })
        if mine then v.myCandidacy = { id = L.Int(mine.id), status = mine.status } end
    end
    return v
end

function E.StationView(src, st)
    local o = st.office
    local cid = E.Cid(src)
    local e = E.Current(o.key)
    local last = E.LastFinished(o.key)
    local row = E.OfficeRow(o.key) or {}
    local info = eligibility(src, cid)
    local vOk, vWhy = L.VoterEligible(info, C.Voter)
    info.board = E.IsBoard(src)
    info.hasRunCap = E.Has(src, C.Board.RunCap)
    local cOk, cWhy = L.CandidateEligible(info, C.Candidate)
    local cert = MySQL.single.await([[SELECT e.id FROM rm_elections e JOIN rm_election_candidates c ON c.id = e.winner_id
        WHERE e.office = ? AND e.certificate = 'pending' AND c.cid = ? ORDER BY e.id DESC LIMIT 1]], { o.key, cid })
    local hasSup = E.Has(src, C.Board.SuperviseCap)
    local hasCount, countWhy = E.Has(src, C.Board.CountCap)
    return {
        station = st.s.id, stationLabel = st.s.label, office = o.key, title = o.title, label = o.label, city = o.city, now = E.Now(),
        holder = row.holder_cid and row.holder_cid ~= '' and { name = row.holder_name, termEnds = L.Int(row.term_ends), since = L.Int(row.term_start) } or nil,
        election = electionView(e, cid), last = last and electionView(last, nil) or nil,
        me = { canVote = vOk, voteWhy = vWhy, canRun = cOk, runWhy = cWhy, cash = L.Int(RM.Bridge.GetMoney(src, 'cash')), certificate = cert and L.Int(cert.id) or nil },
        can = { supervise = hasSup, count = hasCount or countWhy == 'signoff_required', board = info.board,
            appointRetry = last and L.Int(last.appointed) == 2 and (hasCount or countWhy == 'signoff_required') or false },
        limits = { deposit = C.Candidate.Deposit, supporters = C.Candidate.Supporters, sloganMax = C.Candidate.SloganMax, platformMax = C.Candidate.PlatformMax,
            minDonation = C.Campaign.MinDonation, maxDonation = C.Campaign.MaxDonationPerDonor, maxFund = C.Campaign.MaxFund, posterCost = C.Campaign.PosterCost,
            refundPct = C.Candidate.RefundBp / 100 },
    }
end

local function atStation(src, id)
    local st = StationById[RM.V.Key(id, 48) or '']
    if not st then return nil, 'invalid_station' end
    if not RM.IsNear(src, st.s.coords, C.Radius + 2.0) then return nil, 'not_at_station' end
    return st
end

local function okView(src, st, label) return true, { view = E.StationView(src, st), result = label and { label = label } or nil } end

E.Callback('eView', function(src, id)
    local st, err = atStation(src, id)
    if not st then return false, err end
    return true, E.StationView(src, st)
end)

E.Callback('eOverview', function(src)
    local out = {}
    for key, o in pairs(C.Offices) do
        local row = E.OfficeRow(key) or {}
        local e = E.Current(key)
        local last = E.LastFinished(key)
        out[#out + 1] = { office = key, title = o.title, label = o.label, city = o.city,
            holder = row.holder_cid and row.holder_cid ~= '' and { name = row.holder_name, termEnds = L.Int(row.term_ends) } or nil,
            election = electionView(e, nil), last = last and electionView(last, nil) or nil,
            stations = (function() local t = {} for _, s in ipairs(o.stations) do t[#t + 1] = s.label end return t end)() }
    end
    table.sort(out, function(a, b) return a.title < b.title end)
    return true, { offices = out, now = E.Now() }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ansetzen, Absagen
---------------------------------------------------------------------------
--- Neue Wahl. Stichwahl: candidates = Liste der Kandidaten-IDs der Vorwahl
function E.Create(officeKey, kind, parentId, by, candidateIds)
    local o = C.Offices[officeKey]
    if not o then return nil end
    local now = E.Now()
    local n, c, v = L.Schedule(now, C.Schedule, kind == 'runoff')
    local id
    if kind == 'runoff' then
        local ok = MySQL.update.await([[INSERT IGNORE INTO rm_elections (office, city, kind, parent_id, status, created_at, created_by, nomination_ends, campaign_ends, voting_ends)
            VALUES (?, ?, 'runoff', ?, 'voting', ?, ?, ?, ?, ?)]], { officeKey, o.city, parentId, now, tostring(by or 'system'), n, c, v })
        if (ok or 0) ~= 1 then return nil end
        id = L.Int(MySQL.scalar.await('SELECT id FROM rm_elections WHERE parent_id = ?', { parentId }))
        for _, cidId in ipairs(candidateIds or {}) do
            MySQL.insert.await([[INSERT INTO rm_election_candidates (election_id, cid, name, slogan, platform, status, deposit_status, created_at)
                SELECT ?, cid, name, slogan, platform, 'qualified', 'none', ? FROM rm_election_candidates WHERE id = ?]], { id, now, cidId })
        end
        gazette(o.city, ('Stichwahl: %s'):format(o.title), ('Gleichstand - die Stichwahl laeuft bis %s.'):format(os.date('%d.%m. %H:%M', v)))
    else
        id = MySQL.insert.await([[INSERT INTO rm_elections (office, city, kind, status, created_at, created_by, nomination_ends, campaign_ends, voting_ends)
            VALUES (?, ?, 'regular', 'nomination', ?, ?, ?, ?, ?)]], { officeKey, o.city, now, tostring(by or 'system'), n, c, v })
        if not id then return nil end
        gazette(o.city, ('Wahlausschreibung: %s'):format(o.title), ('Kandidaturen bis %s im Wahllokal (Kaution %s, %d Unterstuetzer). Abstimmung bis %s.'):format(
            os.date('%d.%m. %H:%M', n), E.Money(C.Candidate.Deposit), C.Candidate.Supporters, os.date('%d.%m. %H:%M', v)))
    end
    E.Audit(nil, 'create', { election = id, office = officeKey, kind = kind, by = by })
    return id
end

E.Callback('eAnnounce', function(src, id)
    local st, err = atStation(src, id)
    if not st then return false, err end
    if not E.Has(src, C.Board.SuperviseCap) then return false, 'no_capability' end
    return RM.WithLock('election:office:' .. st.office.key, function()
        if E.Current(st.office.key) then return false, 'election_running' end
        local eid = E.Create(st.office.key, 'regular', nil, E.Cid(src))
        if not eid then return false, 'db_error' end
        E.Audit(src, 'announce', { election = eid, office = st.office.key }, 1)
        return okView(src, st, 'Die Wahl ist ausgeschrieben.')
    end)
end)

E.Callback('eCancel', function(src, id, reason)
    local st, err = atStation(src, id)
    if not st then return false, err end
    reason = L.Clean(reason, 120)
    if not reason then return false, 'invalid_input' end
    local ok, why = E.Has(src, C.Board.CountCap)
    if not ok and why ~= 'signoff_required' then return false, 'no_capability' end
    local e = E.Current(st.office.key)
    if not e or e.status ~= 'nomination' then return false, 'cannot_cancel' end
    local n = MySQL.update.await("UPDATE rm_elections SET status = 'cancelled', outcome = 'cancelled', note = ? WHERE id = ? AND status = 'nomination'",
        { ('Abgesagt: ' .. reason):sub(1, 160), e.id })
    if (n or 0) ~= 1 then return false, 'cannot_cancel' end
    E.Audit(src, 'cancel', { election = e.id, reason = reason }, 2)
    E.Settle(L.Int(e.id))
    return okView(src, st, 'Die Wahl wurde abgesagt; Kautionen werden erstattet.')
end)

---------------------------------------------------------------------------
-- Kandidatur, Unterstuetzung, Rueckzug
---------------------------------------------------------------------------
E.Callback('eNominate', function(src, id, input)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local cid = E.Cid(src)
    local e = E.Current(st.office.key)
    if not e or e.status ~= 'nomination' or E.Now() >= L.Int(e.nomination_ends) then return false, 'not_nomination' end
    local slogan = type(input) == 'table' and L.Clean(input.slogan, C.Candidate.SloganMax) or nil
    local platform = type(input) == 'table' and L.CleanText(input.platform, C.Candidate.PlatformMax) or nil
    if not platform then return false, 'platform_required' end
    return RM.WithLock('election:' .. e.id .. ':nominate', function()
        local info = eligibility(src, cid)
        info.board = E.IsBoard(src)
        info.hasRunCap = E.Has(src, C.Board.RunCap)
        info.already = MySQL.scalar.await('SELECT 1 FROM rm_election_candidates WHERE election_id = ? AND cid = ?', { e.id, cid }) ~= nil
        info.count = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_election_candidates WHERE election_id = ? AND status IN ('nominated','qualified')", { e.id }))
        local ok, why = L.CandidateEligible(info, C.Candidate)
        if not ok then return false, why end
        local funds = 'cash'
        if C.Candidate.Deposit > 0 then
            if RM.IsStarted('rm_banking') then
                local okC, via = RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, C.Candidate.Deposit, 'election_deposit')
                if not okC then return false, 'not_enough_money' end
                funds = via == 'bank' and 'bank' or 'cash'
            elseif not RM.Bridge.RemoveMoney(src, C.Candidate.Deposit, 'cash', 'election_deposit') then
                return false, 'not_enough_money'
            end
        end
        local cand = MySQL.insert.await([[INSERT INTO rm_election_candidates (election_id, cid, name, slogan, platform, status, deposit, deposit_funds, deposit_status, created_at)
            VALUES (?, ?, ?, ?, ?, 'nominated', ?, ?, ?, ?)]], { e.id, cid, E.Name(src):sub(1, 64), slogan or '', platform, C.Candidate.Deposit, funds,
            C.Candidate.Deposit > 0 and 'held' or 'none', E.Now() })
        if not cand then
            payBack(cid, C.Candidate.Deposit, funds, 'election_deposit_refund')
            return false, 'db_error'
        end
        E.Audit(src, 'nominate', { election = e.id, candidate = cand, deposit = C.Candidate.Deposit })
        return okView(src, st, ('Kandidatur eingereicht. Ihr braucht %d Unterstuetzer bis zum Ende der Aufstellung.'):format(C.Candidate.Supporters))
    end)
end, { rate = 3, window = 15000 })

E.Callback('eSupport', function(src, id, candId)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local cid = E.Cid(src)
    candId = RM.V.Int(candId, 1)
    if not candId then return false, 'invalid_input' end
    local e = E.Current(st.office.key)
    if not e or e.status ~= 'nomination' or E.Now() >= L.Int(e.nomination_ends) then return false, 'not_nomination' end
    local info = eligibility(src, cid)
    local ok, why = L.VoterEligible(info, C.Voter)
    if not ok then return false, why end
    local c = MySQL.single.await("SELECT * FROM rm_election_candidates WHERE id = ? AND election_id = ? AND status = 'nominated'", { candId, e.id })
    if not c then return false, 'invalid_candidate' end
    if c.cid == cid then return false, 'self_support' end
    local n = MySQL.update.await('INSERT IGNORE INTO rm_election_supporters (election_id, cid, candidate_id, created_at) VALUES (?, ?, ?, ?)', { e.id, cid, candId, E.Now() })
    if (n or 0) ~= 1 then return false, 'already_supported' end
    MySQL.update.await('UPDATE rm_election_candidates SET supporters = supporters + 1 WHERE id = ?', { candId })
    E.Audit(src, 'support', { election = e.id, candidate = candId })
    return okView(src, st, ('Ihr unterstuetzt die Kandidatur von %s.'):format(c.name))
end)

function E.RefundDeposit(c, why)
    local n = MySQL.update.await("UPDATE rm_election_candidates SET deposit_status = 'refunded' WHERE id = ? AND deposit_status = 'held'", { c.id })
    if (n or 0) == 1 then
        payBack(c.cid, c.deposit, c.deposit_funds, 'election_deposit_refund')
        local s = E.SrcOf(c.cid)
        if s then RM.Notify(s, ('Kaution %s zurueck (%s).'):format(E.Money(c.deposit), why or 'Wahl'), 'info', 7000) end
    end
end

function E.ForfeitDeposit(c, city)
    local n = MySQL.update.await("UPDATE rm_election_candidates SET deposit_status = 'forfeit' WHERE id = ? AND deposit_status = 'held'", { c.id })
    if (n or 0) == 1 then treasury(city, c.deposit, 'election_deposit_forfeit') end
end

function E.ReleaseFund(c, city)
    local spent, fund = L.Int(c.fund_spent), L.Int(c.fund)
    if fund <= spent then return end
    local n = MySQL.update.await('UPDATE rm_election_candidates SET fund_spent = fund WHERE id = ? AND fund_spent = ? AND fund = ?', { c.id, spent, fund })
    if (n or 0) == 1 then treasury(city, fund - spent, 'election_fund_leftover') end
end

E.Callback('eWithdraw', function(src, id)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local cid = E.Cid(src)
    local e = E.Current(st.office.key)
    if not e or (e.status ~= 'nomination' and e.status ~= 'campaign') then return false, 'cannot_withdraw' end
    local c = MySQL.single.await("SELECT * FROM rm_election_candidates WHERE election_id = ? AND cid = ? AND status IN ('nominated','qualified')", { e.id, cid })
    if not c then return false, 'not_candidate' end
    local n = MySQL.update.await("UPDATE rm_election_candidates SET status = 'withdrawn', withdrawn_phase = ? WHERE id = ? AND status IN ('nominated','qualified')",
        { e.status, c.id })
    if (n or 0) ~= 1 then return false, 'not_candidate' end
    if e.status == 'nomination' then
        E.RefundDeposit(c, 'Rueckzug')
        MySQL.query.await('DELETE FROM rm_election_supporters WHERE election_id = ? AND candidate_id = ?', { e.id, c.id })
    else
        E.ForfeitDeposit(c, e.city)
        E.ReleaseFund(c, e.city)
    end
    E.Audit(src, 'withdraw', { election = e.id, candidate = c.id, phase = e.status })
    return okView(src, st, e.status == 'nomination' and 'Kandidatur zurueckgezogen, Kaution erstattet.' or 'Kandidatur zurueckgezogen. Kaution und Wahlkampfkasse verfallen an die Stadt.')
end)

---------------------------------------------------------------------------
-- Wahlkampf: Spenden, Plakate
---------------------------------------------------------------------------
E.Callback('eDonate', function(src, id, candId, amount)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local cid = E.Cid(src)
    candId, amount = RM.V.Int(candId, 1), RM.V.Int(amount, 1, C.Campaign.MaxFund)
    if not candId or not amount then return false, 'invalid_input' end
    local e = E.Current(st.office.key)
    if not e or e.status ~= 'campaign' then return false, 'not_campaign' end
    if RM.IsStarted('rm_law') and RM.SafeExport('rm_law', 'IsJailed', false, cid) then return false, 'jailed' end
    return RM.WithLock('election:donor:' .. cid, function()
        local c = MySQL.single.await("SELECT * FROM rm_election_candidates WHERE id = ? AND election_id = ? AND status = 'qualified'", { candId, e.id })
        if not c then return false, 'invalid_candidate' end
        local donorTotal = L.Int(MySQL.scalar.await('SELECT COALESCE(SUM(amount), 0) FROM rm_election_donations WHERE election_id = ? AND cid = ?', { e.id, cid }))
        local ok, why = L.DonationOk(amount, donorTotal, c.fund, C.Campaign)
        if not ok then return false, why end
        if not RM.Bridge.RemoveMoney(src, amount, 'cash', 'election_donation') then return false, 'not_enough_money' end
        local n = MySQL.update.await("UPDATE rm_election_candidates SET fund = fund + ? WHERE id = ? AND status = 'qualified' AND fund + ? <= ?",
            { amount, candId, amount, C.Campaign.MaxFund })
        if (n or 0) ~= 1 then
            RM.Bridge.AddMoney(src, amount, 'cash', 'election_donation_refund')
            return false, 'fund_cap'
        end
        MySQL.insert.await('INSERT INTO rm_election_donations (election_id, candidate_id, cid, name, amount, created_at) VALUES (?, ?, ?, ?, ?, ?)',
            { e.id, candId, cid, E.Name(src):sub(1, 64), amount, E.Now() })
        E.Audit(src, 'donate', { election = e.id, candidate = candId, amount = amount })
        return okView(src, st, ('Spende ueber %s an %s eingezahlt (oeffentlich einsehbar).'):format(E.Money(amount), c.name))
    end)
end, { rate = 4, window = 10000 })

local function atBoard(src, id)
    local bd = BoardById[RM.V.Key(id, 48) or '']
    if not bd then return nil, 'invalid_board' end
    if not RM.IsNear(src, bd.b.coords, C.Radius + 2.0) then return nil, 'not_at_board' end
    return bd
end

function E.BoardView(src, bd)
    local cid = E.Cid(src)
    local e = E.Current(bd.office.key)
    local v = { board = bd.b.id, label = bd.b.label, title = bd.office.title, now = E.Now(), posters = {}, posterCost = C.Campaign.PosterCost }
    if e then
        v.status, v.statusLabel, v.votingEnds = e.status, STATUS[e.status], L.Int(e.voting_ends)
        for _, r in ipairs(MySQL.query.await([[SELECT c.id, c.name, c.slogan, c.platform, c.status FROM rm_election_posters p JOIN rm_election_candidates c ON c.id = p.candidate_id
            WHERE p.election_id = ? AND p.board = ? ORDER BY p.placed_at ASC]], { e.id, bd.b.id }) or {}) do
            v.posters[#v.posters + 1] = { id = L.Int(r.id), name = r.name, slogan = r.slogan ~= '' and r.slogan or nil, platform = r.platform, withdrawn = r.status == 'withdrawn' }
        end
        local mine = MySQL.single.await("SELECT * FROM rm_election_candidates WHERE election_id = ? AND cid = ? AND status = 'qualified'", { e.id, cid })
        if mine then
            v.mine = { id = L.Int(mine.id), available = L.Int(mine.fund) - L.Int(mine.fund_spent),
                placed = MySQL.scalar.await('SELECT 1 FROM rm_election_posters WHERE election_id = ? AND board = ? AND candidate_id = ?', { e.id, bd.b.id, mine.id }) ~= nil,
                canPlace = e.status == 'campaign' or e.status == 'voting' }
        end
    end
    return v
end

E.Callback('eBoard', function(src, id)
    local bd, err = atBoard(src, id)
    if not bd then return false, err end
    return true, E.BoardView(src, bd)
end)

E.Callback('ePoster', function(src, id)
    local bd, err = atBoard(src, id)
    if not bd then return false, err end
    local cid = E.Cid(src)
    local e = E.Current(bd.office.key)
    if not e or (e.status ~= 'campaign' and e.status ~= 'voting') then return false, 'not_campaign' end
    local c = MySQL.single.await("SELECT * FROM rm_election_candidates WHERE election_id = ? AND cid = ? AND status = 'qualified'", { e.id, cid })
    if not c then return false, 'not_candidate' end
    return RM.WithLock('election:poster:' .. c.id, function()
        local n = MySQL.update.await('UPDATE rm_election_candidates SET fund_spent = fund_spent + ? WHERE id = ? AND fund - fund_spent >= ?',
            { C.Campaign.PosterCost, c.id, C.Campaign.PosterCost })
        if (n or 0) ~= 1 then return false, 'fund_empty' end
        local ins = MySQL.update.await('INSERT IGNORE INTO rm_election_posters (election_id, board, candidate_id, placed_at) VALUES (?, ?, ?, ?)', { e.id, bd.b.id, c.id, E.Now() })
        if (ins or 0) ~= 1 then
            MySQL.update.await('UPDATE rm_election_candidates SET fund_spent = fund_spent - ? WHERE id = ? AND fund_spent >= ?', { C.Campaign.PosterCost, c.id, C.Campaign.PosterCost })
            return false, 'already_posted'
        end
        E.Audit(src, 'poster', { election = e.id, candidate = c.id, board = bd.b.id })
        return true, { view = E.BoardView(src, bd), result = { label = 'Plakat angeschlagen.' } }
    end)
end)

---------------------------------------------------------------------------
-- Abstimmung
---------------------------------------------------------------------------
local function supervised(st)
    if not C.Voter.RequireSupervisor then return true end
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, C.Board.Job) or {}) do
        if p.source and RM.IsNear(p.source, st.s.coords, C.Voter.SupervisorRadius) then return true end
    end
    return false
end

E.Callback('eVote', function(src, id, candId)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local cid = E.Cid(src)
    candId = RM.V.Int(candId, 1)
    if not candId then return false, 'invalid_input' end
    local e = E.Current(st.office.key)
    if not e or e.status ~= 'voting' or E.Now() >= L.Int(e.voting_ends) then return false, 'not_voting' end
    if not supervised(st) then return false, 'no_supervisor' end
    local lh = licenseHash(src)
    if not lh then return false, 'no_license' end
    if not RM.Cooldown(src, 'election_vote', 3000) then return false, 'rate_limited' end
    return RM.WithLock('election:' .. e.id .. ':vote:' .. lh, function()
        local info = eligibility(src, cid)
        info.voted = MySQL.scalar.await('SELECT 1 FROM rm_election_voters WHERE election_id = ? AND (cid = ? OR license_hash = ?)', { e.id, cid, lh }) ~= nil
        local ok, why = L.VoterEligible(info, C.Voter)
        if not ok then return false, why end
        local c = MySQL.single.await("SELECT id FROM rm_election_candidates WHERE id = ? AND election_id = ? AND status = 'qualified'", { candId, e.id })
        if not c then return false, 'invalid_candidate' end
        local okT = MySQL.transaction.await({
            { query = 'INSERT INTO rm_election_voters (election_id, cid, license_hash) VALUES (?, ?, ?)', values = { e.id, cid, lh } },
            { query = 'INSERT INTO rm_election_ballots (token, election_id, candidate_id) VALUES (?, ?, ?)', values = { RM.Crypto.Token(), e.id, candId } },
        })
        if not okT then return false, 'already_voted' end
        E.Audit(src, 'vote', { election = e.id })     -- ohne Kandidat (Wahlgeheimnis)
        return okView(src, st, 'Eure Stimme wurde in die Urne gelegt.')
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Phasen, Auszaehlung, Abschluss
---------------------------------------------------------------------------
local function qualifiedOf(eid)
    return MySQL.query.await("SELECT * FROM rm_election_candidates WHERE election_id = ? AND status = 'qualified' ORDER BY id ASC", { eid }) or {}
end

--- Nur noch ein oder kein Kandidat: entscheiden ohne Abstimmung. Rueckgabe: true, wenn entschieden
local function decideEarly(e, from)
    local q = qualifiedOf(e.id)
    if #q == 0 then
        local n = MySQL.update.await("UPDATE rm_elections SET status = 'failed', outcome = 'no_candidates', counted_at = ? WHERE id = ? AND status = ?", { E.Now(), e.id, from })
        if (n or 0) == 1 then E.Settle(L.Int(e.id)) end
        return true
    end
    if #q == 1 and C.Count.Uncontested == 'appoint' then
        local res = RM.JsonEncode({ { id = L.Int(q[1].id), name = q[1].name, votes = 0 } })
        local n = MySQL.update.await("UPDATE rm_elections SET status = 'done', outcome = 'uncontested', winner_id = ?, result = ?, counted_at = ?, counted_by = 'system' WHERE id = ? AND status = ?",
            { q[1].id, res, E.Now(), e.id, from })
        if (n or 0) == 1 then E.Settle(L.Int(e.id)) end
        return true
    end
    return false
end

function E.CloseNomination(e)
    return RM.WithLock('election:' .. e.id, function()
        local n = MySQL.update.await("UPDATE rm_elections SET status = 'campaign' WHERE id = ? AND status = 'nomination'", { e.id })
        if (n or 0) ~= 1 then return end
        MySQL.update.await("UPDATE rm_election_candidates SET status = 'qualified' WHERE election_id = ? AND status = 'nominated' AND supporters >= ?", { e.id, C.Candidate.Supporters })
        for _, c in ipairs(MySQL.query.await("SELECT * FROM rm_election_candidates WHERE election_id = ? AND status = 'nominated'", { e.id }) or {}) do
            MySQL.update.await("UPDATE rm_election_candidates SET status = 'disqualified' WHERE id = ? AND status = 'nominated'", { c.id })
            E.RefundDeposit(c, 'zu wenige Unterstuetzer')
            local s = E.SrcOf(c.cid)
            if s then RM.Notify(s, 'Eure Kandidatur hat nicht genug Unterstuetzer gesammelt.', 'error', 8000) end
        end
        if not decideEarly(e, 'campaign') then
            local names = {}
            for _, c in ipairs(qualifiedOf(e.id)) do names[#names + 1] = c.name end
            gazette(e.city, ('Kandidaten: %s'):format(C.Offices[e.office] and C.Offices[e.office].title or e.office),
                ('Zur Wahl stehen: %s. Abstimmung bis %s.'):format(table.concat(names, ', '), os.date('%d.%m. %H:%M', L.Int(e.voting_ends))))
        end
    end)
end

function E.StartVoting(e)
    return RM.WithLock('election:' .. e.id, function()
        if decideEarly(e, 'campaign') then return end
        MySQL.update.await("UPDATE rm_elections SET status = 'voting' WHERE id = ? AND status = 'campaign'", { e.id })
    end)
end

--- Auszaehlung aus der Datenbank. by = cid oder 'auto'. Rueckgabe: true | false, Grund
function E.Count(id, by)
    return RM.WithLock('election:' .. id, function()
        local e = E.Get(id)
        if not e or e.status ~= 'counting' then return false, 'not_counting' end
        local q = qualifiedOf(id)
        local rows = MySQL.query.await('SELECT candidate_id, COUNT(*) AS votes FROM rm_election_ballots WHERE election_id = ? GROUP BY candidate_id', { id }) or {}
        local tally, total = L.Tally(rows, q)
        local out = L.Outcome(tally, total, C.Count, e.kind == 'runoff', RM.Crypto.Token())
        for _, t in ipairs(tally) do MySQL.update.await('UPDATE rm_election_candidates SET votes = ? WHERE id = ?', { t.votes, t.id }) end
        local status = (out.kind == 'winner' or out.kind == 'tie') and 'done' or 'failed'
        local outcome = out.kind == 'winner' and (out.byLot and 'lot' or 'winner') or out.kind
        local result = { tally = tally, total = total, tie = out.ids }
        local n = MySQL.update.await([[UPDATE rm_elections SET status = ?, outcome = ?, winner_id = NULLIF(?, 0), total_votes = ?, result = ?, counted_at = ?, counted_by = ?
            WHERE id = ? AND status = 'counting']], { status, outcome, out.id or 0, total, RM.JsonEncode(result), E.Now(), tostring(by or 'auto'):sub(1, 64), id })
        if (n or 0) ~= 1 then return false, 'not_counting' end
        E.Audit(nil, 'count', { election = id, by = by, total = total, outcome = outcome }, 1)
        E.Settle(id)
        return true, outcome
    end)
end

local function issueCertificate(src, e, winner, o, termEnds)
    local ok = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Certificate.Item, {
        type = 'office_certificate', holder_cid = winner.cid, holder = winner.name, issuer = 'Wahlausschuss', issuer_job = C.Board.Job, valid_until = termEnds,
        data = { office = o.key, title = o.title, election = L.Int(e.id), votes = L.Int(winner.votes), total = L.Int(e.total_votes) },
    }, {
        label = ('Ernennungsurkunde: %s'):format(o.title),
        description = ('%s ist gewaehlt zum Amt "%s" bis %s (Wahl Nr. %d).'):format(winner.name, o.title, os.date('%d.%m.%Y', termEnds), L.Int(e.id)),
    })
    if ok then MySQL.update.await("UPDATE rm_elections SET certificate = 'issued' WHERE id = ?", { e.id }) end
    return ok
end

--- Amtswechsel (einmal je Wahl, bei Fehler erneut ausloesbar)
function E.Appoint(e)
    local o = C.Offices[e.office]
    if not o or not e.winner_id then return end
    local n = MySQL.update.await('UPDATE rm_elections SET appointed = 1 WHERE id = ? AND appointed = 0', { e.id })
    if (n or 0) ~= 1 then return end
    local w = MySQL.single.await('SELECT * FROM rm_election_candidates WHERE id = ?', { e.winner_id })
    if not w then return end
    local ok, why = RM.SafeExport('rm_job_creator', 'AdminSetJob', false, w.cid, o.job, o.grade, 'rm_elections')
    if not ok then
        MySQL.update.await("UPDATE rm_elections SET appointed = 2, note = ? WHERE id = ?", { ('Amtsantritt fehlgeschlagen: ' .. tostring(why)):sub(1, 160), e.id })
        MySQL.update.await('INSERT INTO rm_election_offices (office, retry_after) VALUES (?, ?) ON DUPLICATE KEY UPDATE retry_after = VALUES(retry_after)',
            { o.key, E.Now() + C.Schedule.RetryHours * 3600 })
        RM.Log('WARN', 'rm_elections: Amtsantritt %s fuer %s fehlgeschlagen (%s)', o.key, w.cid, tostring(why))
        E.Audit(nil, 'appoint_failed', { election = e.id, cid = w.cid, why = why }, 2)
        return
    end
    for _, r in ipairs(MySQL.query.await('SELECT cid FROM rm_job_members WHERE job_key = ? AND grade >= ? AND cid <> ?', { o.job, o.grade, w.cid }) or {}) do
        RM.SafeExport('rm_job_creator', 'RemoveMember', false, r.cid, o.job, 'election:' .. tostring(e.id))
    end
    local now = E.Now()
    local termEnds = now + o.termDays * 86400
    MySQL.update.await([[INSERT INTO rm_election_offices (office, holder_cid, holder_name, term_start, term_ends, last_election, retry_after) VALUES (?, ?, ?, ?, ?, ?, 0)
        ON DUPLICATE KEY UPDATE holder_cid = VALUES(holder_cid), holder_name = VALUES(holder_name), term_start = VALUES(term_start), term_ends = VALUES(term_ends),
        last_election = VALUES(last_election), retry_after = 0]], { o.key, w.cid, w.name, now, termEnds, e.id })
    MySQL.update.await("UPDATE rm_elections SET certificate = 'pending' WHERE id = ? AND certificate = 'none'", { e.id })
    local s = E.SrcOf(w.cid)
    if s then
        issueCertificate(s, e, w, o, termEnds)
        RM.Notify(s, ('Ihr seid gewaehlt: %s. Glueckwunsch!'):format(o.title), 'success', 10000)
    end
    E.Audit(nil, 'appoint', { election = e.id, office = o.key, cid = w.cid }, 1)
end

--- Folgeschritte einer beendeten Wahl (wiederholbar)
function E.Settle(id)
    return RM.WithLock('election:settle:' .. id, function()
        local e = E.Get(id)
        if not e or L.Int(e.settled) == 1 or not (e.status == 'done' or e.status == 'failed' or e.status == 'cancelled') then return end
        local o = C.Offices[e.office]
        local total = L.Int(e.total_votes)
        for _, c in ipairs(E.Candidates(id)) do
            if c.deposit_status == 'held' then
                local refund = e.status ~= 'done' or e.outcome == 'uncontested' or c.status == 'disqualified'
                    or (c.status == 'qualified' and L.DepositRefund(c.votes, total, C.Candidate.RefundBp))
                if c.status == 'withdrawn' and c.withdrawn_phase ~= 'nomination' then refund = false end
                if refund then E.RefundDeposit(c, 'Wahlergebnis') else E.ForfeitDeposit(c, e.city) end
            end
            E.ReleaseFund(c, e.city)
        end
        if e.status == 'done' and (e.outcome == 'winner' or e.outcome == 'lot' or e.outcome == 'uncontested') and L.Int(e.appointed) == 0 then E.Appoint(e) end
        if e.status == 'done' and e.outcome == 'tie' then
            local res = RM.JsonDecode(e.result, {}) or {}
            E.Create(e.office, 'runoff', L.Int(e.id), 'system', type(res.tie) == 'table' and res.tie or {})
        end
        if e.status ~= 'done' then
            MySQL.update.await('INSERT INTO rm_election_offices (office, retry_after, last_election) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE retry_after = VALUES(retry_after), last_election = VALUES(last_election)',
                { e.office, E.Now() + C.Schedule.RetryHours * 3600, e.id })
        end
        local n = MySQL.update.await('UPDATE rm_elections SET settled = 1 WHERE id = ? AND settled = 0', { id })
        if (n or 0) ~= 1 or not o then return end
        -- Bekanntmachung (genau einmal)
        local res = RM.JsonDecode(e.result, {}) or {}
        local lines = {}
        for _, t in ipairs(type(res.tally) == 'table' and res.tally or (type(res[1]) == 'table' and res or {})) do lines[#lines + 1] = ('%s: %d'):format(tostring(t.name), L.Int(t.votes)) end
        local winner
        if e.winner_id then winner = MySQL.scalar.await('SELECT name FROM rm_election_candidates WHERE id = ?', { e.winner_id }) end
        local TEXT = {
            winner = ('Gewaehlt ist %s. Stimmen: %s (gesamt %d).'):format(tostring(winner), table.concat(lines, ', '), total),
            lot = ('Gleichstand auch in der Stichwahl - das Los entschied fuer %s. Stimmen: %s.'):format(tostring(winner), table.concat(lines, ', ')),
            uncontested = ('Ohne Gegenkandidat gewaehlt: %s.'):format(tostring(winner)),
            tie = ('Gleichstand (%s) - es folgt eine Stichwahl.'):format(table.concat(lines, ', ')),
            no_quorum = ('Die Wahl ist ungueltig: nur %d Stimmen (mindestens %d noetig). Sie wird wiederholt.'):format(total, C.Count.MinVotes),
            no_candidates = 'Es hat sich kein zugelassener Kandidat gefunden. Die Wahl wird wiederholt.',
            none = 'Kein Ergebnis.',
            cancelled = ('Die Wahl wurde abgesagt. %s'):format(e.note or ''),
        }
        local body = TEXT[e.outcome] or ('Ergebnis: ' .. tostring(e.outcome))
        gazette(e.city, ('Wahlergebnis: %s'):format(o.title), body)
        archive(o, ('Wahl Nr. %d: %s'):format(L.Int(e.id), o.title), body, 'election:' .. tostring(e.id))
    end)
end

---------------------------------------------------------------------------
-- Auszaehlen durch den Wahlleiter (mit Gegenzeichnung)
---------------------------------------------------------------------------
E.Callback('eCount', function(src, id)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local e = E.Current(st.office.key)
    if not e or e.status ~= 'counting' then return false, 'not_counting' end
    local ok, why = E.Has(src, C.Board.CountCap)
    if not ok and why ~= 'signoff_required' then return false, why or 'no_capability' end
    if why == 'signoff_required' then
        local okS, sid = RM.Jobs.RequestSignoff(src, C.Board.CountCap, { summary = ('Auszaehlung Wahl Nr. %d (%s)'):format(L.Int(e.id), st.office.title), election = L.Int(e.id) },
            RES .. ':signoff', { coords = RM.GetCoords(src) })
        if not okS then return false, sid end
        E.Signoffs[sid] = { election = L.Int(e.id), cid = E.Cid(src), station = st.s.id }
        E.Audit(src, 'count_requested', { election = e.id, signoff = sid })
        return false, 'signoff_requested'
    end
    local okU, whyU = E.Use(src, C.Board.CountCap)
    if not okU then return false, whyU or 'no_capability' end
    local okC, res = E.Count(L.Int(e.id), E.Cid(src))
    if not okC then return false, res end
    return okView(src, st, 'Ausgezaehlt. Das Ergebnis ist bekanntgemacht.')
end)

-- Nur serverseitig (AddEventHandler, nicht vom Client ausloesbar)
AddEventHandler(RES .. ':signoff', function(id, rsrc, _, token, status)
    local s = E.Signoffs[id]
    if not s then return end
    E.Signoffs[id] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung zur Auszaehlung wurde abgelehnt.', 'warning') end
        return
    end
    if not rsrc or E.Cid(rsrc) ~= s.cid then return end
    CreateThread(function()
        local okU, whyU = E.Use(rsrc, C.Board.CountCap, { signoffToken = token })
        if not okU then return RM.Notify(rsrc, ('Auszaehlung nicht moeglich (%s).'):format(tostring(whyU)), 'error') end
        local okC, res = E.Count(s.election, s.cid)
        RM.Notify(rsrc, okC and 'Ausgezaehlt. Das Ergebnis ist bekanntgemacht.' or ('Auszaehlung fehlgeschlagen (%s).'):format(tostring(res)), okC and 'success' or 'error', 8000)
    end)
end)

E.Callback('eAppoint', function(src, id)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local ok, why = E.Has(src, C.Board.CountCap)
    if not ok and why ~= 'signoff_required' then return false, 'no_capability' end
    local last = E.LastFinished(st.office.key)
    if not last or L.Int(last.appointed) ~= 2 then return false, 'nothing_to_appoint' end
    local n = MySQL.update.await('UPDATE rm_elections SET appointed = 0 WHERE id = ? AND appointed = 2', { last.id })
    if (n or 0) ~= 1 then return false, 'nothing_to_appoint' end
    E.Audit(src, 'appoint_retry', { election = last.id }, 1)
    E.Appoint(E.Get(last.id))
    local again = E.Get(last.id)
    if L.Int(again.appointed) ~= 1 then return false, 'appoint_failed' end
    return okView(src, st, 'Amtsantritt vollzogen.')
end)

E.Callback('eCertificate', function(src, id)
    local st, err = atStation(src, id)
    if not st then return false, err end
    local cid = E.Cid(src)
    return RM.WithLock('election:cert:' .. cid, function()
        local e = MySQL.single.await([[SELECT e.* FROM rm_elections e JOIN rm_election_candidates c ON c.id = e.winner_id
            WHERE e.office = ? AND e.certificate = 'pending' AND c.cid = ? ORDER BY e.id DESC LIMIT 1]], { st.office.key, cid })
        if not e then return false, 'nothing_to_collect' end
        local w = MySQL.single.await('SELECT * FROM rm_election_candidates WHERE id = ?', { e.winner_id })
        local row = E.OfficeRow(st.office.key) or {}
        if not issueCertificate(src, e, w, st.office, L.Int(row.term_ends)) then return false, 'inventory_full' end
        return okView(src, st, 'Ernennungsurkunde ausgehaendigt.')
    end)
end)

---------------------------------------------------------------------------
-- Wartung, Exports, Start
---------------------------------------------------------------------------
function E.Maintain()
    local now = E.Now()
    for _, e in ipairs(MySQL.query.await('SELECT * FROM rm_elections WHERE status IN ' .. ACTIVE) or {}) do
        if e.status == 'nomination' and now >= L.Int(e.nomination_ends) then E.CloseNomination(e)
        elseif e.status == 'campaign' and now >= L.Int(e.campaign_ends) then E.StartVoting(e)
        elseif e.status == 'voting' and now >= L.Int(e.voting_ends) then
            MySQL.update.await("UPDATE rm_elections SET status = 'counting' WHERE id = ? AND status = 'voting'", { e.id })
            gazette(e.city, 'Wahllokale geschlossen', 'Die Abstimmung ist beendet. Der Wahlausschuss zaehlt aus.')
        elseif e.status == 'counting' and now >= L.Int(e.voting_ends) + C.Schedule.AutoCountHours * 3600 then
            E.Count(L.Int(e.id), 'auto')
        end
    end
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_elections WHERE status IN ('done','failed','cancelled') AND settled = 0 LIMIT 10") or {}) do
        E.Settle(L.Int(r.id))
    end
    if C.Schedule.AutoSchedule then
        for key in pairs(C.Offices) do
            RM.WithLock('election:office:' .. key, function()
                if L.ShouldSchedule(E.OfficeRow(key), E.Current(key) ~= nil, now, C.Schedule) then E.Create(key, 'regular', nil, 'system') end
            end)
        end
    end
end

exports('IsReady', function() return E.Ready end)

--- Amtsinhaber eines Amtes (fuer andere Module)
exports('GetOfficeHolder', function(officeKey)
    local r = E.Ready and E.OfficeRow(officeKey)
    if not r or r.holder_cid == '' then return nil end
    return { cid = r.holder_cid, name = r.holder_name, termEnds = L.Int(r.term_ends) }
end)

exports('GetElection', function(officeKey)
    if not E.Ready then return nil end
    return electionView(E.Current(officeKey), nil)
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_elections.sql' }) then
        RM.Log('ERROR', 'rm_elections: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    E.Ready = true
    if RM.IsStarted('rm_job_creator') and not RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Board.Job) then
        RM.Log('WARN', 'rm_elections: Job %s fehlt - Auszaehlung erfolgt nur automatisch.', C.Board.Job)
    end
    while true do
        local ok, err = pcall(E.Maintain)
        if not ok then RM.Log('ERROR', 'rm_elections: Wartung fehlgeschlagen: %s', tostring(err)) end
        Wait(30000)
    end
end)
