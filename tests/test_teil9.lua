-- Tests Teil 9: reine Logik der Module rm_auctions, rm_player_markets, rm_elections, rm_church_legacy, rm_archives,
-- Konfiguration (Items, Capabilities, Presets, Steuern) und Sicherheitsmuster im Quelltext (Anti-Dupe, geheime Wahl,
-- Gegenzeichnung, Sperrzonen, Blip-Spam, Erbfolge).
SetTestResource('rm_teil9')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')

local function readAll(path)
    local f = io.open(path, 'r')
    local t = f and f:read('a') or ''
    if f then f:close() end
    return t
end
local function load(mod, globalName)
    Config = nil
    dofile(('resources/[rm]/%s/config.lua'):format(mod))
    dofile(('resources/[rm]/%s/shared/logic.lua'):format(mod))
    return Config, _G[globalName]
end
local items = readAll('resources/[ox]/ox_inventory/data/items.lua') .. readAll('resources/[ox]/ox_inventory/data/weapons.lua')
local function hasItem(name) return type(name) == 'string' and items:find("%['" .. name .. "'%]") ~= nil end
local function src(mod, file) return readAll(('resources/[rm]/%s/%s'):format(mod, file)) end
local function srvAll(mod)
    local t = {}
    for f in io.popen(('find "resources/[rm]/%s/server" -name "*.lua" | sort'):format(mod)):lines() do t[#t + 1] = readAll(f) end
    return table.concat(t, '\n')
end
local function has(text, needle) return text:find(needle, 1, true) ~= nil end
local function before(text, a, b)
    local i, j = text:find(a, 1, true), text:find(b, 1, true)
    return i ~= nil and j ~= nil and i < j
end
local function missingItems(list)
    local miss = {}
    for _, it in ipairs(list) do if not hasItem(it) then miss[#miss + 1] = tostring(it) end end
    return miss
end
local now = 1700000000

---------------------------------------------------------------------------
-- rm_auctions
---------------------------------------------------------------------------
local AC, AL = load('rm_auctions', 'AuctionLogic')
local cons = AL.ValidConsign({ kind = 'timed', start = 1000, reserve = 5000, hours = 24 }, AC.Consign, true)
Check('Auktion: Einlieferung geprueft (Preis, Mindestpreis, Dauer, Saal)', cons and cons.start == 1000 and cons.hours == 24
    and select(2, AL.ValidConsign({ kind = 'timed', start = 1000, reserve = 500, hours = 24 }, AC.Consign, true)) == 'reserve_below_start'
    and select(2, AL.ValidConsign({ kind = 'timed', start = 1000, hours = 5 }, AC.Consign, true)) == 'invalid_duration'
    and select(2, AL.ValidConsign({ kind = 'timed', start = 1, hours = 24 }, AC.Consign, true)) == 'invalid_price'
    and select(2, AL.ValidConsign({ kind = 'live', start = 1000, hours = 24 }, AC.Consign, false)) == 'live_disabled')
Check('Auktion: Gebuehr mit Unter- und Obergrenze', AL.Fee(100, AC.Consign) == AC.Consign.FeeMin and AL.Fee(100000000, AC.Consign) == AC.Consign.FeeMax
    and AL.Fee(100000, AC.Consign) == 2000)
Check('Auktion: Mindestgebot (Startpreis, dann +5 %, mindestens 1 $)', AL.MinNext(0, 1500, AC.Bid) == 1500 and AL.MinNext(1000, 500, AC.Bid) == 1100
    and AL.MinNext(100000, 500, AC.Bid) == 105000)
local e1, x1 = AL.Extend(now + 60, now, 0, AC.Bid)
local e2, x2 = AL.Extend(now + 3600, now, 0, AC.Bid)
local e3, x3 = AL.Extend(now + 60, now, AC.Bid.MaxExtensions, AC.Bid)
Check('Auktion: Sniping-Schutz verlaengert kurz vor Schluss, begrenzt', e1 == now + AC.Bid.SnipeExtend and x1 == 1 and e2 == now + 3600 and x2 == 0
    and e3 == now + 60 and x3 == AC.Bid.MaxExtensions)
Check('Auktion: Zuschlag nur mit Gebot ueber Mindestpreis, Provision und Netto', AL.Outcome(5000, 5000) == 'sold' and AL.Outcome(4999, 5000) == 'unsold'
    and AL.Outcome(0, 0) == 'unsold' and AL.Commission(10000, AC.Fees.CommissionBp) == 1000 and AL.Net(10000, 1000, 500) == 8500 and AL.Net(100, 1000, 0) == 0)
local live = { calls = 0, lastAt = now - 10, bids = 2 }
Check('Saal: Aufrufe erst nach Ruhe, Zuschlag erst nach zweitem Aufruf', AL.CanCall(live, now, AC.Live) and not AL.CanCall({ calls = 0, lastAt = now - 1, bids = 2 }, now, AC.Live)
    and select(2, AL.CanCall({ calls = 2, lastAt = now - 10, bids = 2 }, now, AC.Live)) == 'already_called'
    and select(2, AL.CanHammer(live, now, AC.Live)) == 'not_called' and AL.CanHammer({ calls = 2, lastAt = now - 10, bids = 2 }, now, AC.Live)
    and AL.CanHammer({ calls = 0, lastAt = now, bids = 0 }, now, AC.Live))
Check('Auktion: Geld, Waffen und Dokumente gesperrt, Buecher/Karten erlaubt', not AL.ItemAllowed('money', AC.Consign) and not AL.ItemAllowed('weapon_revolver_cattleman', AC.Consign)
    and not AL.ItemAllowed('document_id_card', AC.Consign) and AL.ItemAllowed('document_map', AC.Consign) and AL.ItemAllowed('provision_apple', AC.Consign))
local kd = AC.Merchants[1]
local stay, nextAt = AL.StayIndex(now, AC.MerchantEpoch, kd.stayHours)
local s1, s2 = AL.Stock(kd, stay), AL.Stock(kd, stay)
local sameStock = #s1 == #s2 and #s1 > 0
for i = 1, #s1 do if s1[i].item ~= s2[i].item or s1[i].qty ~= s2[i].qty then sameStock = false end end
local dupes, seenI = false, {}
for _, e in ipairs(s1) do if seenI[e.item] then dupes = true end seenI[e.item] = true end
Check('Haendler: Reiseplan und Angebot deterministisch (Neustart-fest), ohne Doppelte', sameStock and not dupes and nextAt > now and AL.SiteOf(kd, stay) ~= nil
    and AL.SiteOf(kd, stay + #kd.route) == AL.SiteOf(kd, stay))
local stockMiss = {}
for _, m in ipairs(AC.Merchants) do
    for _, e in ipairs(m.pool or {}) do if not hasItem(e.item) then stockMiss[#stockMiss + 1] = m.id .. ':' .. e.item end end
    for _, e in ipairs(m.rare or {}) do if not hasItem(e.item) then stockMiss[#stockMiss + 1] = m.id .. ':' .. e.item end end
end
Check('Haendler: alle Waren existieren in ox_inventory', #stockMiss == 0, table.concat(stockMiss, ', '))
Check('Auktion: Freitext saeubern (Steuerzeichen, Klammern, UTF-8)', AL.Clean('  Alte <b>Uhr</b>\n ', 40) == 'Alte b Uhr /b' and AL.Clean('\u{00C4}rger \u{00FC}ber', 5) == '\u{00C4}rger')

local auSrv = srvAll('rm_auctions')
Check('Auktion: Gebot bedingt auf altes Hoechstgebot (kein Doppel-Zuschlag), Treuhand mit Rueckgabe', has(auSrv, 'high_bid_id')
    and has(auSrv, 'RefundAllHeld') and has(auSrv, "status = 'held'"))
local auMer = src('rm_auctions', 'server/merchants.lua')
Check('Auktion: Haendler-Kauf reserviert Menge bedingt vor Ausgabe, Tages- und Aufenthaltsgrenze', before(auMer, 'sold + ? <= ', 'RM.Bridge.AddItem(src') and has(auMer, "'d:'")
    and has(auMer, "'s:'"))
Check('Auktion: Raritaet einmal je Aufenthalt (INSERT IGNORE source_ref)', has(auMer, 'INSERT IGNORE INTO rm_auction_lots') and has(auMer, "('npc:%s:%d')"))

---------------------------------------------------------------------------
-- rm_player_markets
---------------------------------------------------------------------------
local MC, ML = load('rm_player_markets', 'MarketLogic')
local bankV = MC.Forbidden.points[1].coords
Check('Markt: Sperrzonen (Bankeingang, Gefaengnis, Gleise)', ML.Forbidden(bankV, MC.Forbidden) == MC.Forbidden.points[1].label
    and ML.Forbidden(vector3(3330.0, -500.0, 45.0), MC.Forbidden) == 'Gefaengnis Sisika'
    and ML.Forbidden(vector3(-175.0, 627.0, 113.0), MC.Forbidden) ~= nil
    and ML.Forbidden(MC.Zones[1].coords, MC.Forbidden) == nil)
local zoneBad = {}
for _, z in ipairs(MC.Zones) do if ML.Forbidden(z.coords, MC.Forbidden) then zoneBad[#zoneBad + 1] = z.id .. ':' .. ML.Forbidden(z.coords, MC.Forbidden) end end
for _, o in ipairs(MC.Offices) do if ML.Forbidden(o.coords, MC.Forbidden) then zoneBad[#zoneBad + 1] = 'office ' .. o.id end end
Check('Markt: Marktplatz-Mittelpunkte und Marktmeister liegen ausserhalb der Sperrzonen', #zoneBad == 0, table.concat(zoneBad, ', '))
Check('Markt: Abstand zur Strecke (Mitte, Ende, Seite)', math.abs(ML.DistToSegment({ x = 5, y = 3, z = 0 }, { x = 0, y = 0, z = 0 }, { x = 10, y = 0, z = 0 }) - 3) < 1e-6
    and math.abs(ML.DistToSegment({ x = 13, y = 4, z = 0 }, { x = 0, y = 0, z = 0 }, { x = 10, y = 0, z = 0 }) - 5) < 1e-6)
Check('Markt: Marktplatz und Stadt erkannt', ML.ZoneAt(MC.Zones[2].coords, MC.Zones).id == MC.Zones[2].id and ML.ZoneAt(vector3(0, 0, 0), MC.Zones) == nil
    and ML.CityAt(vector3(0, 0, 0), MC.Cities) == 'state')
Check('Markt: Abstand zu anderen Staenden (Blip-Spam)', not ML.SpacingOk({ x = 0, y = 0, z = 0 }, { { id = 1, x = 3, y = 0, z = 0 } }, MC.Stall.MinSpacing)
    and ML.SpacingOk({ x = 0, y = 0, z = 0 }, { { id = 1, x = 3, y = 0, z = 0 } }, MC.Stall.MinSpacing, 1)
    and ML.SpacingOk({ x = 0, y = 0, z = 0 }, { { id = 1, x = 30, y = 0, z = 0 } }, MC.Stall.MinSpacing))
local setup = ML.ValidSetup({ name = '  Honig & Wachs ', hours = 8, mode = 'self' }, MC.Stall, MC.Modes)
Check('Markt: Aufbau-Eingaben (Name, Dauer, Betriebsart)', setup and setup.name == 'Honig & Wachs' and setup.hours == 8
    and select(2, ML.ValidSetup({ name = 'ab', hours = 8, mode = 'self' }, MC.Stall, MC.Modes)) == 'invalid_name'
    and select(2, ML.ValidSetup({ name = 'Honig', hours = 7, mode = 'self' }, MC.Stall, MC.Modes)) == 'invalid_duration'
    and select(2, ML.ValidSetup({ name = 'Honig', hours = 8, mode = 'robot' }, MC.Stall, MC.Modes)) == 'invalid_mode')
local tot, rent, wage = ML.Cost(4, MC.Zones[1], 'npc', MC)
Check('Markt: Kosten (Standgeld je Platz, Pacht draussen, NPC-Lohn)', tot == rent + wage and rent == MC.Zones[1].rentPerHour * 4 and wage == MC.Npc.wagePerHour * 4
    and select(2, ML.Cost(4, nil, 'self', MC)) == MC.Outside.RentPerHour * 4)
Check('Markt: Hoechstdauer bei Verlaengerung', ML.CanExtend(now, now + 8 * 3600, 24, MC.Stall.MaxTotalHours) and not ML.CanExtend(now, now + 60 * 3600, 24, MC.Stall.MaxTotalHours)
    and not ML.CanExtend(now, now, 0, MC.Stall.MaxTotalHours))
Check('Markt: Preise und Waren', ML.ValidPrice(0, MC.Stock) == nil and ML.ValidPrice(500, MC.Stock) == 500 and not ML.ItemAllowed('market_stall_kit', MC.Stock)
    and not ML.ItemAllowed('weapon_bow', MC.Stock) and ML.ItemAllowed('document_memoir', MC.Stock) and not ML.ItemAllowed('document_trade_license', MC.Stock))
Check('Markt: Abbau durch Obrigkeit nur bei Sperrzone, Ablauf oder fehlendem Schein', ML.RemovalAllowed(false, false, 'Bank', false) and select(2, ML.RemovalAllowed(true, false, nil, false)) == 'no_license'
    and not ML.RemovalAllowed(true, true, nil, false) and not ML.RemovalAllowed(false, false, nil, false) and select(2, ML.RemovalAllowed(false, true, nil, true)) == 'expired')
Check('Markt: Kasse, Steuer, Warenboerse', ML.TillRoom(400000, 100000, MC.Till.Max) and not ML.TillRoom(400001, 100000, MC.Till.Max) and ML.ClampTax(-5, 100) == 0
    and ML.ClampTax(200, 100) == 0 and ML.ClampTax(10, 100) == 10 and ML.EconomyDelta(3, 0.5) == 2)

local pmSrv = srvAll('rm_player_markets')
Check('Markt: Aufbau unter globaler Sperre mit Zonen-, Schein-, Anzahl- und Abstandspruefung', has(pmSrv, "'market:place'") and has(pmSrv, 'L.Forbidden(') and has(pmSrv, 'MaxTotal')
    and has(pmSrv, 'L.SpacingOk(') and has(pmSrv, 'PlaceCooldownMin'))
Check('Markt: Kauf bedingt auf Menge UND Preis (Preis-Tausch-Schutz)', has(pmSrv, 'AND price = ?') and has(pmSrv, 'count >= ?'))
Check('Markt: Abbau schliesst bedingt, Ware per Transaktion als Abholschein', has(pmSrv, 'MySQL.transaction.await') and has(pmSrv, 'rm_market_claims')
    and has(readAll('resources/[rm]/rm_player_markets/sql/001_markets.sql'), 'UNIQUE KEY'))
Check('Markt: Raeumen nur mit Kontroll- oder Raeumrecht (Sheriff, Buergermeister)', has(pmSrv, 'function M.IsLaw(src)') and has(pmSrv, 'C.Law.RemoveCap')
    and has(pmSrv, 'L.RemovalAllowed('))

---------------------------------------------------------------------------
-- rm_elections
---------------------------------------------------------------------------
local EC, EL = load('rm_elections', 'ElectionLogic')
local n, c, v = EL.Schedule(now, EC.Schedule, false)
local rn, rc, rv = EL.Schedule(now, EC.Schedule, true)
Check('Wahl: Fristen (Aufstellung, Wahlkampf, Abstimmung, Stichwahl sofort)', n == now + 48 * 3600 and c == n + 48 * 3600 and v == c + 24 * 3600 and rn == now and rc == now
    and rv == now + EC.Schedule.RunoffHours * 3600)
local ev = { nomination_ends = n, campaign_ends = c, voting_ends = v }
Check('Wahl: Phase nach Zeit', EL.PhaseAt(ev, now) == 'nomination' and EL.PhaseAt(ev, n) == 'campaign' and EL.PhaseAt(ev, c + 1) == 'voting' and EL.PhaseAt(ev, v) == 'counting')
Check('Wahl: Wahlberechtigung (Haft, Spielzeit, Ausweis, schon gewaehlt)', EL.VoterEligible({ playtime = 500, hasId = true }, EC.Voter)
    and select(2, EL.VoterEligible({ playtime = 500, hasId = true, jailed = true }, EC.Voter)) == 'jailed'
    and select(2, EL.VoterEligible({ playtime = 5, hasId = true }, EC.Voter)) == 'too_new'
    and select(2, EL.VoterEligible({ playtime = 500, hasId = false }, EC.Voter)) == 'no_id'
    and select(2, EL.VoterEligible({ playtime = 500, hasId = true, voted = true }, EC.Voter)) == 'already_voted')
Check('Wahl: Kandidatur (Ausschuss ausgeschlossen, Liste begrenzt)', EL.CandidateEligible({ playtime = 1000, hasId = true, count = 0 }, EC.Candidate)
    and select(2, EL.CandidateEligible({ playtime = 1000, hasId = true, board = true }, EC.Candidate)) == 'board_member'
    and select(2, EL.CandidateEligible({ playtime = 1000, hasId = true, count = EC.Candidate.MaxCandidates }, EC.Candidate)) == 'too_many_candidates'
    and select(2, EL.CandidateEligible({ playtime = 1000, hasId = true, already = true }, EC.Candidate)) == 'already_candidate')
Check('Wahl: Spendengrenzen je Spender und Kasse', EL.DonationOk(1000, 0, 0, EC.Campaign) and select(2, EL.DonationOk(50, 0, 0, EC.Campaign)) == 'donation_too_small'
    and select(2, EL.DonationOk(1000, EC.Campaign.MaxDonationPerDonor, 0, EC.Campaign)) == 'donor_cap'
    and select(2, EL.DonationOk(1000, 0, EC.Campaign.MaxFund, EC.Campaign)) == 'fund_cap')
local cands = { { id = 1, name = 'A' }, { id = 2, name = 'B' }, { id = 3, name = 'C' } }
local tally, total = EL.Tally({ { candidate_id = 2, votes = 5 }, { candidate_id = 1, votes = 3 }, { candidate_id = 9, votes = 99 } }, cands)
Check('Wahl: Auszaehlung nur zugelassener Kandidaten, sortiert', total == 8 and tally[1].id == 2 and tally[3].votes == 0)
local tieT = EL.Tally({ { candidate_id = 1, votes = 4 }, { candidate_id = 2, votes = 4 } }, cands)
local o1 = EL.Outcome(tally, total, EC.Count, false, 's')
local o2 = EL.Outcome(tieT, 8, EC.Count, false, 's')
local o3 = EL.Outcome(tieT, 8, EC.Count, true, 's')
Check('Wahl: Ergebnis (Sieger, Gleichstand -> Stichwahl, Stichwahl-Gleichstand -> Los, Quorum)', o1.kind == 'winner' and o1.id == 2 and o2.kind == 'tie' and #o2.ids == 2
    and o3.kind == 'winner' and o3.byLot and (o3.id == 1 or o3.id == 2) and EL.Outcome(tally, 2, EC.Count, false, 's').kind == 'no_quorum' and EL.Outcome({}, 0, EC.Count).kind == 'none')
Check('Wahl: Los reproduzierbar und unabhaengig von der Reihenfolge', EL.Lot({ 1, 2, 3 }, 'x9') == EL.Lot({ 3, 1, 2 }, 'x9'))
Check('Wahl: Kaution ab Schwelle zurueck', EL.DepositRefund(1, 10, EC.Candidate.RefundBp) and not EL.DepositRefund(0, 10, EC.Candidate.RefundBp) and EL.DepositRefund(0, 0, EC.Candidate.RefundBp))
Check('Wahl: automatische Ausschreibung vor Ende der Amtszeit', EL.ShouldSchedule(nil, false, now, EC.Schedule) and not EL.ShouldSchedule(nil, true, now, EC.Schedule)
    and not EL.ShouldSchedule({ term_ends = now + 30 * 86400 }, false, now, EC.Schedule) and EL.ShouldSchedule({ term_ends = now + 3 * 86400 }, false, now, EC.Schedule)
    and not EL.ShouldSchedule({ term_ends = 0, retry_after = now + 60 }, false, now, EC.Schedule))
Check('Wahl: Texte saeubern (mehrzeilig, ohne Steuerzeichen)', EL.CleanText('Ehrlich\0 &\n\n\n\nfleissig<>', 100) == 'Ehrlich  &\n\nfleissig')

local elSql = readAll('resources/[rm]/rm_elections/sql/001_elections.sql')
local ballots = elSql:match('CREATE TABLE IF NOT EXISTS rm_election_ballots%s*%((.-)%) ENGINE') or ''
Check('Wahl: Stimmzettel ohne Waehlerbezug und ohne Zeitstempel (geheime Wahl)', ballots ~= '' and not ballots:find('cid') and not ballots:find('_at')
    and not ballots:find('TIMESTAMP') and ballots:find('token') ~= nil)
Check('Wahl: Waehlerverzeichnis je Charakter und je Spielerkennung eindeutig', elSql:find('PRIMARY KEY %(election_id, cid%)') ~= nil and has(elSql, 'license_hash'))
local elSrv = srvAll('rm_elections')
Check('Wahl: Stimmabgabe als Transaktion (Verzeichnis + Zettel), Spielerkennung nur gehasht', has(elSrv, 'MySQL.transaction.await') and has(elSrv, 'INSERT INTO rm_election_ballots')
    and has(elSrv, 'RM.Crypto.Sha256('))
Check('Wahl: Auszaehlung mit Gegenzeichnung, Amtswechsel ueber den Job-Creator', has(elSrv, 'RM.Jobs.RequestSignoff(') and has(elSrv, "'AdminSetJob'") and has(elSrv, "'RemoveMember'")
    and has(elSrv, 'signoffToken = token'))
Check('Wahl: Stichwahl genau einmal (eindeutige Herkunft)', has(elSql, 'UNIQUE KEY') and elSql:find('parent_id') ~= nil and has(elSrv, 'INSERT IGNORE INTO rm_elections'))

---------------------------------------------------------------------------
-- rm_church_legacy
---------------------------------------------------------------------------
local GC, GL = load('rm_church_legacy', 'LegacyLogic')
local heirs = GL.ValidHeirs({ { cid = 'b', name = 'Bea', share = 60 }, { cid = 'c', name = 'Cal', share = 40 } }, 'a', GC.Testament.MaxHeirs)
Check('Testament: Erben mit Anteilen (100 %, keine Doppelten, nicht man selbst)', heirs and #heirs == 2
    and select(2, GL.ValidHeirs({ { cid = 'b', share = 60 } }, 'a', 6)) == 'shares_not_100'
    and select(2, GL.ValidHeirs({ { cid = 'a', share = 100 } }, 'a', 6)) == 'self_heir'
    and select(2, GL.ValidHeirs({ { cid = 'b', share = 50 }, { cid = 'b', share = 50 } }, 'a', 6)) == 'duplicate_heir'
    and select(2, GL.ValidHeirs({ { cid = 'b', share = 0 }, { cid = 'c', share = 100 } }, 'a', 6)) == 'invalid_share'
    and select(2, GL.ValidHeirs({}, 'a', 6)) == 'no_heirs')
local parts = GL.Split(10001, heirs)
local parts3 = GL.Split(100, { { share = 33 }, { share = 33 }, { share = 34 } })
local partsLost = GL.Split(1000, { { share = 30 }, { share = 20 } })
Check('Nachlass: Aufteilung exakt (Rundungsrest an den groessten Anteil, weggefallene Erben)', parts[1] + parts[2] == 10001 and parts[1] == 6001 and parts[2] == 4000
    and parts3[1] + parts3[2] + parts3[3] == 100 and partsLost[1] == 600 and partsLost[2] == 400)
Check('Testament: Zeugen (zwei, einer Geistlicher, keine Erben, nicht doppelt)', GL.WitnessesOk('a', heirs, { { cid = 'w1', clergy = true }, { cid = 'w2' } }, 2)
    and select(2, GL.WitnessesOk('a', heirs, { { cid = 'w1' }, { cid = 'w2' } }, 2)) == 'need_clergy'
    and select(2, GL.WitnessesOk('a', heirs, { { cid = 'b', clergy = true }, { cid = 'w2' } }, 2)) == 'heir_as_witness'
    and select(2, GL.WitnessesOk('a', heirs, { { cid = 'w1', clergy = true }, { cid = 'w1' } }, 2)) == 'duplicate_witness'
    and select(2, GL.WitnessesOk('a', heirs, { { cid = 'a', clergy = true }, { cid = 'w2' } }, 2)) == 'self_witness'
    and select(2, GL.WitnessesOk('a', heirs, { { cid = 'w1', clergy = true } }, 2)) == 'need_witnesses')
local t1 = GL.EstateTimes(now, true, GC.Estate)
local t2 = GL.EstateTimes(now, false, GC.Estate)
Check('Nachlass: Fristen (Notar ab Wartezeit, automatisch spaeter, erblos nach Tagen)', t1.manualAt == now + GC.Estate.WaitHours * 3600 and t1.autoAt > t1.manualAt
    and not t1.intestate and t2.intestate and t2.manualAt == now + GC.Estate.IntestateDays * 86400)
local dead = { d = true }
local isDead = function(cid) return dead[cid] == true end
local ben = GL.Beneficiaries({ heirs = { { cid = 'b', name = 'Bea', share = 60 }, { cid = 'd', name = 'Dan', share = 40 } }, box_heir = 'd', house_heir = 'd' }, nil, isDead)
local benSpouse = GL.Beneficiaries(nil, { cid = 's', name = 'Sue' }, isDead)
local benNone = GL.Beneficiaries(nil, { cid = 'd', name = 'Dan' }, isDead)
Check('Nachlass: Beguenstigte (verstorbene Erben fallen weg, Ehepartner ohne Testament, sonst erblos)', #ben.heirs == 1 and ben.heirs[1].cid == 'b' and ben.box == 'b'
    and ben.houses[1] == 'b' and benSpouse.heirs[1].cid == 's' and benSpouse.heirs[1].share == 100 and benNone.intestate)
local benOrder = GL.Beneficiaries({ heirs = { { cid = 'x', share = 20 }, { cid = 'y', share = 50 }, { cid = 'z', share = 30 } }, house_heir = 'x' }, nil, isDead)
Check('Nachlass: Haus-Erbe zuerst, dann nach Anteil (bei voller Hausgrenze)', benOrder.houses[1] == 'x' and benOrder.houses[2] == 'y' and benOrder.houses[3] == 'z' and benOrder.box == 'y')
Check('Ehe: Bedingungen (zwei Personen, nicht derselbe Spieler, ledig, lebend)', GL.CanMarry({ cid = 'a', license = 'l1' }, { cid = 'b', license = 'l2' })
    and select(2, GL.CanMarry({ cid = 'a', license = 'l1' }, { cid = 'b', license = 'l1' })) == 'same_player'
    and select(2, GL.CanMarry({ cid = 'a' }, { cid = 'a' })) == 'same_person'
    and select(2, GL.CanMarry({ cid = 'a', married = true }, { cid = 'b' })) == 'already_married'
    and select(2, GL.CanMarry({ cid = 'a' }, { cid = 'b', deceased = true })) == 'deceased')
Check('Ehe: einseitige Scheidung doppelt, Blumen mit Abklingzeit', GL.DivorceFee(true, GC.Marriage) == GC.Marriage.DivorceFee * 2 and GL.DivorceFee(false, GC.Marriage) == GC.Marriage.DivorceFee
    and GL.FlowerOk(0, now, 12) and not GL.FlowerOk(now - 3600, now, 12) and GL.FlowerOk(now - 13 * 3600, now, 12))

local clSrv = srvAll('rm_church_legacy')
Check('Kirche: Todeserklaerung nur mit Recht, erfasstem Todesfall und Zustimmung', has(clSrv, 'G.Has(src, C.Death.Cap)') and has(clSrv, "'GetLastDeath'")
    and before(clSrv, "'no_recorded_death'", 'G.Use(src, C.Death.Cap)') and has(clSrv, 'RequireOwnerConsent'))
Check('Kirche: Sperren bei Tod (Konto eingefroren, Depot gesperrt, Aemter beendet)', has(clSrv, "'FreezeAccount'") and has(clSrv, 'SET locked = 1') and has(clSrv, "'RemoveMember'"))
Check('Kirche: Nachlass mit Fortschritt je Schritt und bedingten Statuswechseln (kein Doppel-Erbe)', has(clSrv, "status = 'executing'") and has(clSrv, 'saveProgress(')
    and has(clSrv, 'p.bank.paid[h.cid]') and has(clSrv, "'TransferOwner'") and has(clSrv, "'TransferDeposits'"))
Check('Kirche: Depot mit Versionszaehler, Erbstuecke eindeutig je Nachlass und Erbe', has(clSrv, 'version = version + 1 WHERE cid = ? AND version = ?')
    and has(readAll('resources/[rm]/rm_church_legacy/sql/001_legacy.sql'), 'UNIQUE KEY uq_estate (source_cid, cid)'))
Check('Kirche: je Charakter ein Grab, Sarg vor dem Eintrag verbraucht (mit Rueckgabe)', has(readAll('resources/[rm]/rm_church_legacy/sql/001_legacy.sql'), 'UNIQUE KEY uq_cid (cid)')
    and before(clSrv, 'RM.Bridge.RemoveItem(src, C.Funeral.CoffinItem', 'INSERT IGNORE INTO rm_legacy_graves') and has(clSrv, "'funeral_rollback'"))
Check('Kirche: Trauung/Testament mit Zustimmung aller Beteiligten', has(clSrv, "G.Ask(aSrc, 'Trauung'") and has(clSrv, "G.Ask(bSrc, 'Trauung'") and has(clSrv, "G.Ask(nSrc, 'Testament beglaubigen'"))

---------------------------------------------------------------------------
-- rm_archives
---------------------------------------------------------------------------
local RC, RL = load('rm_archives', 'ArchiveLogic')
Check('Archiv: Seiten nur der Reihe nach, versiegelt gesperrt', RL.PageOk(1, 0, 40, false) and select(2, RL.PageOk(3, 1, 40, false)) == 'skip_page'
    and select(2, RL.PageOk(41, 40, 40, false)) == 'invalid_page' and select(2, RL.PageOk(1, 0, 40, true)) == 'journal_sealed' and select(2, RL.PageOk(2, 5, 40, false)) == 2)
Check('Archiv: Suchmuster entschaerft (%, _, Backslash), zu kurze Suche ignoriert', RL.LikePattern('50%_a') == '%50\\%\\_a%' and RL.LikePattern('a') == nil and RL.LikePattern(nil) == nil)
Check('Archiv: Druckkosten und Auflage begrenzt', RL.PrintCost(3, RC.Memoir) == 3 * RC.Memoir.PricePerCopy and RL.PrintCost(0, RC.Memoir) == nil
    and RL.PrintCost(RC.Memoir.MaxCopies + 1, RC.Memoir) == nil)
Check('Archiv: nur gesiegelte Dokumente, Tagebuecher und Buecher hinterlegbar', RL.Depositable('document_journal', {}, RC.Deposit.ExtraItems)
    and RL.Depositable('document_deed', { rm_doc = {}, rm_seal = 'x' }, RC.Deposit.ExtraItems) and not RL.Depositable('document_deed', { rm_doc = {} }, RC.Deposit.ExtraItems)
    and not RL.Depositable('gold_bar', {}, RC.Deposit.ExtraItems))
Check('Archiv: Kategorien inkl. versiegelt, Seitenversatz', RL.Category('sealed', RC.Records.Categories).sealed and RL.Category('x', RC.Records.Categories) == nil
    and RL.Offset(3, 25) == 50 and RL.Offset(-1, 25) == 0)
Check('Archiv: Text saeubern', RL.CleanText('Liebes Tagebuch,\r\n\0heute <b>', 100) == 'Liebes Tagebuch,\n heute  b' and RL.Clean('  ', 10) == nil)

local arSrv = srvAll('rm_archives')
Check('Archiv: AddRecord mit ref gegen Doppel-Eintraege (Wahlen, Kirchenbuch)', has(arSrv, "exports('AddRecord'") and has(readAll('resources/[rm]/rm_archives/sql/001_archives.sql'), 'UNIQUE KEY uq_ref (ref)')
    and has(arSrv, 'INSERT IGNORE INTO rm_archive_records'))
Check('Archiv: versiegelte Akten nur mit Gegenzeichnung (zeitlich begrenzt)', has(arSrv, 'RM.Jobs.RequestSignoff(src, C.Records.SealedCap') and has(arSrv, 'signoffToken = token')
    and has(arSrv, 'GrantMinutes'))
Check('Archiv: Hinterlegung entnimmt zuerst, Abholung wechselt Status bedingt vor Ausgabe', before(arSrv, "RM.Bridge.RemoveItem(src, it.name, 1", 'INSERT INTO rm_archive_deposits')
    and before(arSrv, "SET status = 'returned'", "RM.Bridge.AddItem(src, r.item, 1, meta"))
Check('Archiv: Abschrift nur von gueltigen Dokumenten, Echtheitspruefung meldet Faelschungen', has(arSrv, "'document_not_valid'") and has(arSrv, "'VerifyDocument'")
    and has(arSrv, "'forgery_presented'"))
Check('Archiv: Tagebuch schreiben nur der Verfasser', has(arSrv, "'not_author'") and has(arSrv, 'j.owner_cid ~= A.Cid(src)'))
Check('Archiv: SQL-Parameter ohne nil-Loecher (dynamische Filter)', has(arSrv, 'local function whereOf(') and not arSrv:find('? IS NULL', 1, true))
Check('Archiv: Item-Exporte fuer ox_inventory', has(src('rm_archives', 'client/main.lua'), "exports('useJournal'") and has(src('rm_archives', 'client/main.lua'), "exports('useBook'")
    and items:find("export = 'rm_archives.useJournal'", 1, true) ~= nil and items:find("export = 'rm_archives.useBook'", 1, true) ~= nil)

---------------------------------------------------------------------------
-- Job-Creator, Steuer, Gegenstaende
---------------------------------------------------------------------------
Capabilities = nil
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local mods = { 'rm_auctions', 'rm_player_markets', 'rm_elections', 'rm_church_legacy', 'rm_archives' }
local capMiss = {}
for _, m in ipairs(mods) do
    local t = srvAll(m) .. readAll(('resources/[rm]/%s/config.lua'):format(m))
    for cap in t:gmatch("'([a-z_]+%.[a-z_]+)'") do
        local ns = cap:match('^([a-z_]+)%.')
        if ({ auction = 1, market = 1, election = 1, church = 1, archive = 1, justice = 1, medical = 1, gov = 1, law = 1, job = 1 })[ns] and not Capabilities[cap] then
            capMiss[#capMiss + 1] = m .. ':' .. cap
        end
    end
end
Check('Capabilities aller Teil-9-Module bekannt', #capMiss == 0, table.concat(capMiss, ', '))
local late, seedOrder = {}, {}
for _, k in ipairs(PresetLateSeed or {}) do late[k] = true end
for _, k in ipairs(PresetSeedOrder or {}) do seedOrder[k] = true end
local presetMiss = {}
for _, k in ipairs({ 'parish', 'election_board', 'state_archive' }) do
    if not Presets[k] or not late[k] or not seedOrder[k] then presetMiss[#presetMiss + 1] = k end
end
Check('Presets Gemeinde, Wahlausschuss, Staatsarchiv bekannt und spaet nachgetragen', #presetMiss == 0, table.concat(presetMiss, ', '))
local presetCapMiss = {}
for _, k in ipairs({ 'parish', 'election_board', 'state_archive', 'mayor_office', 'sheriff' }) do
    for _, gr in ipairs(Presets[k] and Presets[k].grades or {}) do
        for cap in pairs(gr.caps or {}) do if not Capabilities[cap] then presetCapMiss[#presetCapMiss + 1] = k .. ':' .. cap end end
    end
end
Check('Teil-9-Presets nutzen nur bekannte Capabilities', #presetCapMiss == 0, table.concat(presetCapMiss, ', '))
local function gradeCap(job, grade, cap)
    for _, gr in ipairs(Presets[job] and Presets[job].grades or {}) do if gr.grade == grade and gr.caps[cap] then return gr.caps[cap] end end
    return nil
end
local countCap = gradeCap('election_board', 1, 'election.count')
Check('Wahlausschuss: Auszaehlen nur mit Gegenzeichnung, Helfer beaufsichtigen', countCap and countCap.signoff == true and gradeCap('election_board', 0, 'election.supervise') ~= nil)
local denyBoardMayor = false
for _, row in ipairs(PresetMatrix or {}) do
    if (row[1] == 'election_board' and row[2] == 'mayor_office' or row[1] == 'mayor_office' and row[2] == 'election_board') and row[3] == 'deny' then denyBoardMayor = true end
end
Check('Gewaltenteilung: Wahlausschuss und Buergermeisteramt schliessen sich aus', denyBoardMayor)
Check('Buergermeister darf Staende raeumen, Sheriff kontrollieren', gradeCap('mayor_office', 1, 'market.remove_stall') ~= nil and gradeCap('sheriff', 0, 'market.inspect') ~= nil)
local sealedCap = gradeCap('state_archive', 2, 'archive.read_sealed')
local certCap = gradeCap('state_archive', 1, 'archive.certify')
Check('Staatsarchiv: versiegelte Akten mit Gegenzeichnung, Abschriften mit Tagesquote', sealedCap and sealedCap.signoff == true and certCap and certCap.max_uses and certCap.max_uses.count >= 1)
local witnessCap = gradeCap('parish', 1, 'church.testament_witness')
Check('Gemeinde: Pfarrer traut, beerdigt, bezeugt (mit Quote)', gradeCap('parish', 1, 'church.marry') ~= nil and gradeCap('parish', 1, 'church.funeral') ~= nil
    and witnessCap and witnessCap.max_uses ~= nil)
Config = nil
dofile('resources/[rm]/rm_government/config.lua')
Check('Regierung: Markt- und Auktionsabgabe vorhanden', Config.Taxes.market ~= nil and Config.Taxes.auction ~= nil)
local itemMiss = missingItems({ 'market_stall_kit', 'document_testament', 'document_death_certificate', 'document_certified_copy', 'document_office_certificate',
    'document_memoir', 'document_journal', 'document_marriage_certificate', 'provision_coffin', 'provision_flower_bouquet', 'document_trade_license' })
Check('Teil-9-Gegenstaende existieren', #itemMiss == 0, table.concat(itemMiss, ', '))
Check('Marktstand-Kit mit Item-Export', items:find("export = 'rm_player_markets.useStallKit'", 1, true) ~= nil)
local bankSrv = readAll('resources/[rm]/rm_banking/server/main.lua')
local houseSrv = readAll('resources/[rm]/rm_housing/server/access.lua')
Check('Bank und Haeuser: Kontoinhaber aufloesen, Eigentum vererben (mit Schluesselwechsel)', has(bankSrv, "exports('GetPersonalOwner'") and has(houseSrv, "exports('TransferOwner'")
    and has(houseSrv, 'row.key_gen = row.key_gen + 1') and has(houseSrv, "'owned_limit'"))

---------------------------------------------------------------------------
-- Querschnitt
---------------------------------------------------------------------------
local manOk, sqlOk, headOk, asciiBad, nuiBad, waitBad, nilHole = {}, {}, {}, {}, {}, {}, {}
for _, m in ipairs(mods) do
    local man = src(m, 'fxmanifest.lua')
    if not (has(man, "lua54 'yes'") and has(man, "game 'rdr3'") and has(man, "'@rm_core_bridge/lib/server.lua'") and has(man, "'@oxmysql/lib/MySQL.lua'")
        and has(man, "'rm_job_creator'")) then manOk[#manOk + 1] = m end
    for f in io.popen(('ls "resources/[rm]/%s/sql"'):format(m)):lines() do
        local s = src(m, 'sql/' .. f)
        local creates = select(2, s:gsub('CREATE TABLE ', ''))
        local safe = select(2, s:gsub('CREATE TABLE IF NOT EXISTS', ''))
        if creates ~= safe or s:find('DROP TABLE', 1, true) then sqlOk[#sqlOk + 1] = m .. '/' .. f end
    end
    if not has(src(m, 'shared/logic.lua'), 'tests/test_teil9.lua') then headOk[#headOk + 1] = m end
    for f in io.popen(('find "resources/[rm]/%s" -name "*.lua"'):format(m)):lines() do
        local t = readAll(f)
        if t:find('[\128-\255]') then asciiBad[#asciiBad + 1] = f:gsub('^resources/%[rm%]/', '') end
        for line in t:gmatch('[^\n]+') do
            if line:find('Wait%(0%)') and not line:find('%-%-') then waitBad[#waitBad + 1] = f:gsub('^resources/%[rm%]/', '') end
            if line:find('await') and line:find(' or nil[,%s]') then nilHole[#nilHole + 1] = f:gsub('^resources/%[rm%]/', '') end
        end
    end
    local html, js = src(m, 'html/index.html'), src(m, 'html/app.js')
    if not (has(html, 'rm_theme.css') and has(html, 'rm_ui.js') and has(js, 'U.installKeys(') and has(js, 'textContent')) or has(js, 'innerHTML') then nuiBad[#nuiBad + 1] = m end
end
Check('Teil 9: Manifeste (RedM, Lua 5.4, Bridge, oxmysql, Job-Creator)', #manOk == 0, table.concat(manOk, ', '))
Check('Teil 9: Migrationen nur CREATE TABLE IF NOT EXISTS, kein DROP', #sqlOk == 0, table.concat(sqlOk, ', '))
Check('Teil 9: Logik-Dateien verweisen auf die Tests', #headOk == 0, table.concat(headOk, ', '))
Check('Teil 9: Lua-Quelltext nur ASCII (Umlaute umschrieben)', #asciiBad == 0, table.concat(asciiBad, ', '))
Check('Teil 9: jedes Wait(0) ist begruendet (Kommentar in derselben Zeile)', #waitBad == 0, table.concat(waitBad, ', '))
Check('Teil 9: keine nil-Werte direkt in SQL-Parameterlisten', #nilHole == 0, table.concat(nilHole, ', '))
Check('Teil 9: NUI mit Western-Thema, Tastatur-Schliessen, ohne innerHTML', #nuiBad == 0, table.concat(nuiBad, ', '))
Config = nil
