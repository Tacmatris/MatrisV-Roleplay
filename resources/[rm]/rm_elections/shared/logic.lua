--[[
    rm_elections :: shared/logic.lua
    Reine Wahl-Logik (ohne Natives/Datenbank): Fristen, Wahlberechtigung, Kandidatur, Spenden, Auszaehlung, Kaution.
    Getestet in tests/test_teil9.lua.
]]

ElectionLogic = {}
local L = ElectionLogic

function L.Int(v)
    local n = math.tointeger(tonumber(v) or 0)
    if not n then n = math.floor(tonumber(v) or 0) end
    return n
end

function L.Clean(v, max)
    if type(v) ~= 'string' then return nil end
    if not utf8.len(v) then return nil end
    local s = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

--- Mehrzeiliger Text (Wahlprogramm): Zeilenumbrueche bleiben, sonst wie Clean
function L.CleanText(v, max)
    if type(v) ~= 'string' or not utf8.len(v) then return nil end
    local s = v:gsub('\r', ''):gsub('[\0-\9\11-\31<>]', ' '):gsub('\n\n\n+', '\n\n'):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

--- Fristen einer neuen Wahl. Stichwahl: sofort Abstimmung.
function L.Schedule(now, cfg, runoff)
    if runoff then return now, now, now + cfg.RunoffHours * 3600 end
    local n = now + cfg.NominationHours * 3600
    local c = n + cfg.CampaignHours * 3600
    return n, c, c + cfg.VotingHours * 3600
end

--- Phase nach Zeit (fuer Anzeige und Wartung)
function L.PhaseAt(e, now)
    if now < L.Int(e.nomination_ends) then return 'nomination' end
    if now < L.Int(e.campaign_ends) then return 'campaign' end
    if now < L.Int(e.voting_ends) then return 'voting' end
    return 'counting'
end

--- info = { playtime, jailed, hasId, voted }. Rueckgabe: true | false, Grund
function L.VoterEligible(info, cfg)
    if info.jailed then return false, 'jailed' end
    if L.Int(info.playtime) < cfg.MinPlaytime then return false, 'too_new' end
    if cfg.RequireId and not info.hasId then return false, 'no_id' end
    if info.voted then return false, 'already_voted' end
    return true
end

--- info = { playtime, jailed, hasId, board, hasRunCap, already, count }. Rueckgabe: true | false, Grund
function L.CandidateEligible(info, cfg)
    if info.jailed then return false, 'jailed' end
    if info.board then return false, 'board_member' end
    if L.Int(info.playtime) < cfg.MinPlaytime then return false, 'too_new' end
    if cfg.RequireId and not info.hasId then return false, 'no_id' end
    if cfg.RequireRunCap and not info.hasRunCap then return false, 'no_capability' end
    if info.already then return false, 'already_candidate' end
    if L.Int(info.count) >= cfg.MaxCandidates then return false, 'too_many_candidates' end
    return true
end

--- Spende pruefen. donorTotal = bisherige Spenden dieses Spenders an diese Wahl. Rueckgabe: true | false, Grund
function L.DonationOk(amount, donorTotal, fund, cfg)
    amount = math.tointeger(tonumber(amount))
    if not amount or amount < cfg.MinDonation then return false, 'donation_too_small' end
    if L.Int(donorTotal) + amount > cfg.MaxDonationPerDonor then return false, 'donor_cap' end
    if L.Int(fund) + amount > cfg.MaxFund then return false, 'fund_cap' end
    return true
end

--- rows = { { candidate_id, votes } }, candidates = { { id, name, ... } } (nur zugelassene)
--- Rueckgabe: sortierte Liste { id, name, votes }, Gesamtstimmen
function L.Tally(rows, candidates)
    local byId = {}
    for _, r in ipairs(rows or {}) do byId[L.Int(r.candidate_id)] = (byId[L.Int(r.candidate_id)] or 0) + L.Int(r.votes) end
    local out, total = {}, 0
    for _, c in ipairs(candidates or {}) do
        local v = byId[L.Int(c.id)] or 0
        total = total + v
        out[#out + 1] = { id = L.Int(c.id), name = c.name, votes = v }
    end
    table.sort(out, function(a, b) if a.votes ~= b.votes then return a.votes > b.votes end return a.id < b.id end)
    return out, total
end

--- Ergebnis. Rueckgabe: { kind = 'winner', id } | { kind = 'tie', ids } | { kind = 'no_quorum' } | { kind = 'none' }
function L.Outcome(tally, total, cfg, isRunoff, seed)
    if #tally == 0 then return { kind = 'none' } end
    if L.Int(total) < cfg.MinVotes then return { kind = 'no_quorum' } end
    local top = tally[1].votes
    local ids = {}
    for _, t in ipairs(tally) do if t.votes == top then ids[#ids + 1] = t.id end end
    if #ids == 1 then return { kind = 'winner', id = ids[1] } end
    if cfg.TieRunoff and not isRunoff then return { kind = 'tie', ids = ids } end
    return { kind = 'winner', id = L.Lot(ids, seed), byLot = true }
end

--- Losentscheid: reproduzierbar aus dem Startwert (z. B. Wahl-Nummer + Server-Geheimnis)
function L.Lot(ids, seed)
    local s = tostring(seed or '')
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    local sorted = {}
    for _, v in ipairs(ids) do sorted[#sorted + 1] = v end
    table.sort(sorted)
    return sorted[(h % #sorted) + 1]
end

--- Kaution zurueck? (ohne Stimmen, z. B. ohne Gegenkandidat: ja)
function L.DepositRefund(votes, total, bp)
    if L.Int(total) <= 0 then return true end
    return L.Int(votes) * 10000 >= L.Int(total) * bp
end

--- Soll eine neue Wahl angesetzt werden?
--- office = { term_ends, retry_after }, active = laufende Wahl vorhanden
function L.ShouldSchedule(office, active, now, cfg)
    if active then return false end
    if office and L.Int(office.retry_after) > now then return false end
    local lead = (cfg.NominationHours + cfg.CampaignHours + cfg.VotingHours) * 3600
    if not office or L.Int(office.term_ends) == 0 then return true end
    return L.Int(office.term_ends) - lead <= now
end
