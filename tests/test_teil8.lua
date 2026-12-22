-- Tests Teil 8: reine Logik der Module rm_saloon, rm_theater_boxing, rm_fair_circus, rm_tournaments, rm_events_rush,
-- rm_photography, Wett-Aufteilung der Bridge (RM.Pari), Konfiguration (Items, Capabilities, Presets, Steuer) und
-- Sicherheitsmuster im Quelltext. Die Jahrmarkt-Spiele werden zusaetzlich gegen die JS-Fassung geprueft (node, falls vorhanden).
SetTestResource('rm_teil8')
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
local function seq(list) local i = 0 return function(n) i = i + 1 return ((list[i] or 1) - 1) % n + 1 end end
local now = 1700000000

---------------------------------------------------------------------------
-- Bridge: Totalisator-Aufteilung (RM.Pari)
---------------------------------------------------------------------------
local bets = { { id = 1, pick = 'a', amount = 1000 }, { id = 2, pick = 'b', amount = 3000 }, { id = 3, pick = 'a', amount = 2001 } }
local pr = RM.Pari.Payouts(bets, { a = true }, 1000)
Check('Pari: Gewinner teilen den Topf nach Einsatz, Summe exakt', pr.total == 6001 and pr.payouts[1] == 1799 and pr.payouts[3] == 3601 and pr.payouts[2] == nil
    and pr.payouts[1] + pr.payouts[3] + pr.cut == pr.total)
local pr2 = RM.Pari.Payouts(bets, { c = true }, 1000)
Check('Pari: ohne richtigen Tipp alles zurueck, kein Hausanteil', pr2.refund and pr2.cut == 0 and pr2.payouts[2] == 3000 and pr2.payouts[1] == 1000)
Check('Pari: Hausanteil gedeckelt, kaputte Einsaetze ignoriert', RM.Pari.Payouts({ { id = 1, pick = 'a', amount = 100 }, { id = 2, pick = 'a', amount = -5 } }, { a = true }, 99999).cut == 50
    and RM.Pari.Payouts({}, { a = true }, 1000).total == 0)

---------------------------------------------------------------------------
-- rm_saloon
---------------------------------------------------------------------------
local SC, SL = load('rm_saloon', 'SaloonLogic')
Check('Saloon: Preis im Rahmen, NPC-Aufschlag aufgerundet', SL.ClampPrice(100, 10, 60, 250) == 60 and SL.ClampPrice(100, 999, 60, 250) == 250 and SL.ClampPrice(100, 120, 60, 250) == 120
    and SL.NpcPrice(50, 125) == 63)
local deck = SL.NewDeck(6)
local uniq = {}
for _, c in ipairs(SL.NewDeck(1)) do uniq[c] = true end
local nUniq = 0
for _ in pairs(uniq) do nUniq = nUniq + 1 end
Check('Saloon: Schlitten mit 6 Decks, 52 verschiedene Karten je Deck', #deck == 312 and nUniq == 52)
local shuffled = SL.Shuffle(SL.NewDeck(1), seq({ 3, 1, 7, 2, 9 }))
Check('Saloon: Mischen behaelt alle Karten', #shuffled == 52 and SL.ValidCard(shuffled[1]) and not SL.ValidCard('1x') and not SL.ValidCard('Ahs'))
local v1, soft1 = SL.BJValue({ 'Ah', '9d' })
local v2 = SL.BJValue({ 'Ah', 'Ad', '9c' })
Check('Blackjack: Werte mit weichem Ass', v1 == 20 and soft1 == true and v2 == 21 and SL.BJValue({ 'Kh', 'Qd', '5c' }) == 25)
Check('Blackjack: Haus zieht bis 16, steht auf weicher 17 (konfigurierbar)', SL.DealerHits({ 'Th', '6d' }, false) and not SL.DealerHits({ 'Ah', '6d' }, false)
    and SL.DealerHits({ 'Ah', '6d' }, true) and not SL.DealerHits({ 'Th', '7d' }, true))
Check('Blackjack: Abrechnung (3:2, Push, Bust, Haus-Blackjack)', select(2, SL.BJSettle({ 'Ah', 'Kd' }, { 'Th', '9d' }, 100, SC.Blackjack.BlackjackPays)) == 250
    and select(2, SL.BJSettle({ 'Th', '9d' }, { 'Kh', '9c' }, 100)) == 100 and SL.BJSettle({ 'Th', '9d', '5c' }, { 'Kh', '9c' }, 100) == 'bust'
    and SL.BJSettle({ 'Th', '9d' }, { 'Ah', 'Kc' }, 100) == 'lose' and select(2, SL.BJSettle({ 'Th', '9d' }, { 'Kh', '6c', '8d' }, 100)) == 200)
local rf = SL.Evaluate({ 'Ts', 'Js', 'Qs', 'Ks', 'As' })
local wheel = SL.Evaluate({ 'Ah', '2d', '3c', '4s', '5h' })
local fh = SL.Evaluate({ 'Kh', 'Kd', 'Kc', '2s', '2h' })
local tp1 = SL.Evaluate({ 'Kh', 'Kd', '5c', '5s', '9h' })
local tp2 = SL.Evaluate({ 'Kc', 'Ks', '5d', '5h', 'Th' })
Check('Poker: Bewertungen (Royal Flush, Rad-Strasse, Full House)', rf.cat == 8 and wheel.cat == 4 and wheel.tb[1] == 5 and fh.cat == 6 and SL.HandLabel(fh) == 'Full House')
Check('Poker: Vergleich ueber Beikarte und ungueltige Haende', SL.Compare(tp2, tp1) == 1 and SL.Compare(tp1, tp1) == 0 and SL.Evaluate({ 'Ah', 'Kh' }) == nil
    and SL.Evaluate({ 'Ah', 'Kh', 'Qh', 'Jh', 'Xh' }) == nil)
local winners = SL.Winners({ [1] = { 'Kh', 'Kd', '5c', '5s', '9h' }, [2] = { 'Ah', 'Ad', '3c', '7s', '9d' }, [3] = { 'Ks', 'Kc', '5d', '5h', '9c' } })
Check('Poker: geteilter Topf bei Gleichstand, Rest an den ersten Gewinner', #winners == 2 and winners[1] == 1 and winners[2] == 3
    and select(1, SL.SplitPot(101, 2)) == 50 and select(2, SL.SplitPot(101, 2)) == 1)
Check('Poker: Rake nur ueber den Antes und gedeckelt', SL.Rake(300, 300, 500, 1000) == 0 and SL.Rake(2000, 300, 500, 1000) == 100 and SL.Rake(100000, 300, 500, 1000) == 1000)
Check('Poker: Mindest-Stack verhindert Nebentoepfe', SL.MinStack(10, 50, 100, SC.Poker.MaxRaises) == 610)
local a1 = SL.Actions(0, 0, 3)
local a2 = SL.Actions(50, 4, 3)
Check('Poker: erlaubte Aktionen (Check/Bet, Call ohne weiteres Raise)', a1.check and a1.bet and not a1.fold and a2.call and a2.fold and not a2.raise)
local discOk = SL.ValidDiscard({ 1, 3 }, SC.Poker.MaxDiscard)
Check('Poker: Abwerfen nur gueltige, verschiedene Positionen', discOk ~= nil and SL.ValidDiscard({ 1, 1 }, 3) == nil and SL.ValidDiscard({ 1, 2, 3, 4 }, 3) == nil
    and SL.ValidDiscard({ 6 }, 3) == nil)
local saloonMenu = {}
for _, m in ipairs(SC.Menu) do saloonMenu[#saloonMenu + 1] = m.item end
Check('Saloon: Getraenke und Speisen vorhanden', #missingItems(saloonMenu) == 0, table.concat(missingItems(saloonMenu), ', '))
local bjSrv, pkSrv, salSrv = src('rm_saloon', 'server/blackjack.lua'), src('rm_saloon', 'server/poker.lua'), src('rm_saloon', 'server/main.lua')
Check('Saloon: Runden und Lager nur per bedingtem UPDATE', has(bjSrv, "WHERE id = ? AND status = 'open'") and has(salSrv, 'AND qty >= ?'))
Check('Saloon: Pokerplatz verlassen nur mit passendem Stack (kein Doppel-Auszahlen)', has(pkSrv, 'DELETE FROM rm_saloon_seats WHERE table_id = ? AND cid = ? AND stack = ?'))

---------------------------------------------------------------------------
-- rm_theater_boxing
---------------------------------------------------------------------------
local TC, TL = load('rm_theater_boxing', 'StageLogic')
local sh = TL.ValidShow({ title = '  Der Goldene Hahn ', minutes = 30, duration = 60, price = 300, capacity = 40 }, TC.Shows, 80)
Check('Theater: Vorstellung pruefen (Titel, Zeit, Dauer, Preis, Plaetze)', sh ~= nil and sh.title == 'Der Goldene Hahn' and sh.startIn == 1800 and sh.duration == 3600 and sh.capacity == 40
    and TL.ValidShow({ title = 'X', minutes = 1, duration = 60, price = 300 }, TC.Shows, 80) == nil
    and select(2, TL.ValidShow({ title = 'X', minutes = 30, duration = 60, price = 300, capacity = 81 }, TC.Shows, 80)) == 'invalid_capacity')
local show = { status = 'planned', starts_at = now + 3600, duration = 3600 }
Check('Theater: Phasen nach Uhrzeit', TL.Phase(show, now, TC.Shows) == 'planned' and TL.Phase(show, now + 3600 - 60, TC.Shows) == 'doors'
    and TL.Phase(show, now + 7200 + TC.Shows.AutoEndGraceMinutes * 60, TC.Shows) == 'ended' and TL.Phase({ status = 'cancelled' }, now, TC.Shows) == 'cancelled')
Check('Theater: Platznummern fortlaufend', table.concat(TL.Seats(10, 3), ',') == '11,12,13')
Check('Boxen: Runden-Wertung im 10-Punkte-System', TL.ValidScore(10, 9) == 10 and TL.ValidScore(9, 9) == nil and TL.ValidScore(10, 6) == nil and TL.ValidScore('a', 10) == nil)
local dec, sa, sb = TL.Decision({ { 10, 9 }, { 9, 10 }, { 10, 8 } })
Check('Boxen: Punktentscheidung und Unentschieden', dec == 'a' and sa == 29 and sb == 27 and TL.Decision({ { 10, 9 }, { 9, 10 } }) == 'draw')
local ea, eb = TL.Elo(1000, 1000, 1, TC.Boxing.EloK)
Check('Boxen: Elo nullsummig', ea == 1016 and eb == 984 and select(1, TL.Elo(1400, 1000, 1, 32)) - 1400 < 16)
local thSrv, bxSrv = src('rm_theater_boxing', 'server/theater.lua'), src('rm_theater_boxing', 'server/boxing.lua')
Check('Theater: Kartenverkauf ohne Ueberbuchung, Gage genau einmal', has(thSrv, 'AND sold + ? <= capacity') and has(thSrv, 'AND gage_paid = 0'))
Check('Boxen: Wetten ueber die Treuhand, Absage erstattet', has(bxSrv, 'RM.Wagers.Settle(') and has(bxSrv, 'RM.Wagers.Refund(') and has(bxSrv, "('boxing:bout:%d')"))
Check('Theater: Eintrittskarte vorhanden', hasItem(TC.Items.Ticket))

---------------------------------------------------------------------------
-- rm_fair_circus
---------------------------------------------------------------------------
local FC, FL = load('rm_fair_circus', 'FairLogic')
local G = FC.Games.Gallery
local r1, r2 = FL.Rng(42), FL.Rng(42)
local same = true
for _ = 1, 20 do if r1() ~= r2() then same = false end end
Check('Jahrmarkt: Zufall reproduzierbar aus dem Seed', same and FL.Rng(0)() > 0 and FL.Wrap(-1, 10) == 9)
local tg = FL.GalleryTargets(12345, G)
local okTg = #tg == G.Targets
for _, t in ipairs(tg) do if t.appear > G.DurationMs or t.life < G.LifeMinMs or t.life > G.LifeMaxMs then okTg = false end end
Check('Schiessbude: Ziele im erlaubten Rahmen', okTg)
local shots = {}
for i, t in ipairs(tg) do
    local tt = t.appear + 100
    local x, y = FL.TargetPos(t, tt, G)
    if x and #shots < 3 and tt > ((shots[#shots] or { t = -1000 }).t + G.MinShotGapMs) then shots[#shots + 1] = { t = tt, x = x, y = y } end
end
table.sort(shots, function(a, b) return a.t < b.t end)
local sim = FL.GallerySimulate(12345, shots, G)
Check('Schiessbude: Server rechnet Treffer nach', #shots > 0 and sim.hits >= 1 and sim.points >= 1)
Check('Schiessbude: Abgaben pruefen (Anzahl, Zeit, Abstand)', FL.ValidShots({ { 100, 10, 10 }, { 120, 10, 10 } }, G) == nil
    and select(2, FL.ValidShots({ { G.DurationMs + 1, 10, 10 } }, G)) == 'shot_out_of_time' and FL.ValidShots({ { 100, 10, 10 }, { 400, 20, 20 } }, G) ~= nil
    and select(2, FL.ValidShots((function() local s = {} for i = 1, G.MaxShots + 1 do s[i] = { i * 200, 1, 1 } end return s end)(), G)) == 'too_many_shots')
local sp = FL.StrengthParams(7, FC.Games.Strength)
Check('Kraftprobe: Pendel 0..100, Baender', FL.StrengthValue(sp, 0) >= 0 and FL.StrengthValue(sp, 12345) <= 100
    and FL.StrengthBand(98, FC.Games.Strength.Bands).points == 30 and FL.StrengthBand(10, FC.Games.Strength.Bands).points == 0)
Check('Jahrmarkt: Zeit-Plausibilitaet (zu spaet, zu frueh)', FL.TimingOk(25000, 19000, 20000, FC.Games.Tolerance) and not FL.TimingOk(30000, 19000, 20000, FC.Games.Tolerance)
    and not FL.TimingOk(5000, 19000, 20000, FC.Games.Tolerance))
local got, total = FL.CapPoints(290, 30, 300)
Check('Jahrmarkt: Tagesgrenze der Punkte', got == 10 and total == 300 and select(1, FL.CapPoints(300, 5, 300)) == 0)
local px, py = FL.PointAt({ x = 10, y = 20, z = 1 }, 90, { x = 1, y = 0, z = 0 })
Check('Jahrmarkt: Buden um die Platz-Ausrichtung gedreht', math.abs(px - 10) < 1e-9 and math.abs(py - 21) < 1e-9)
Check('Jahrmarkt: Reiseroute zyklisch, Tombola-Aufteilung', FL.NextSite(FC.Sites, FC.Sites[#FC.Sites].id).id == FC.Sites[1].id and select(1, FL.TombolaSplit(10000, 2000)) == 8000
    and FL.Audience(6, { a = 3, b = 2, c = 6 }) == 2)
local fairJs = 'resources/[rm]/rm_fair_circus/html/fairlogic.js'
local nodeOk = io.popen('node --version 2>/dev/null'):read('a') ~= ''
if nodeOk then
    local lout = {}
    for _, seed in ipairs({ 1, 12345, 4294967295, 2654435769 }) do
        for _, t in ipairs(FL.GalleryTargets(seed, G)) do
            for _, ms in ipairs({ 0, 1500, 5000, 9999, 14000 }) do
                local x = FL.TargetPos(t, ms, G)
                lout[#lout + 1] = x and string.format('%.6f', x) or 'nil'
            end
        end
        local p = FL.StrengthParams(seed, FC.Games.Strength)
        for _, ms in ipairs({ 0, 333, 1777, 5021, 7999 }) do lout[#lout + 1] = tostring(FL.StrengthValue(p, ms)) end
    end
    local js = ([[const F=require(process.cwd()+'/%s');const g=%s;const st={PeriodMinMs:%d,PeriodMaxMs:%d};const o=[];
for(const s of [1,12345,4294967295,2654435769]){for(const t of F.galleryTargets(s,g))for(const ms of [0,1500,5000,9999,14000]){const p=F.targetPos(t,ms,g);o.push(p?p.x.toFixed(6):'nil');}
const p=F.strengthParams(s,st);for(const ms of [0,333,1777,5021,7999])o.push(String(F.strengthValue(p,ms)));}console.log(o.join(' '));]]):format(fairJs,
        ('{Width:%d,Height:%d,DurationMs:%d,Targets:%d,Lanes:[%s],LaneValues:[%s],Radius:%d,SpeedMin:%s,SpeedMax:%s,LifeMinMs:%d,LifeMaxMs:%d}'):format(G.Width, G.Height, G.DurationMs,
            G.Targets, table.concat(G.Lanes, ','), table.concat(G.LaneValues, ','), G.Radius, tostring(G.SpeedMin), tostring(G.SpeedMax), G.LifeMinMs, G.LifeMaxMs),
        FC.Games.Strength.PeriodMinMs, FC.Games.Strength.PeriodMaxMs)
    local tmp = os.tmpname()
    local f = io.open(tmp, 'w') f:write(js) f:close()
    local jout = io.popen(('node "%s" 2>&1'):format(tmp)):read('a'):gsub('%s+$', '')
    os.remove(tmp)
    Check('Jahrmarkt: Lua- und JS-Fassung rechnen identisch (Ziele, Kraftprobe)', jout == table.concat(lout, ' '), jout:sub(1, 120))
else
    Check('Jahrmarkt: JS-Fassung vorhanden (node fehlt, Abgleich uebersprungen)', has(readAll(fairJs), 'galleryTargets'))
end
local fairSrv, gamesSrv = src('rm_fair_circus', 'server/main.lua'), src('rm_fair_circus', 'server/games.lua')
Check('Jahrmarkt: Ziehung genau einmal, offene Ziehungen beim Start nachgeholt', has(fairSrv, 'WHERE id = ? AND drawn = 0') and has(fairSrv, 'WHERE ended = 1 AND drawn = 0'))
Check('Jahrmarkt: Server simuliert nach und prueft die Zeit', has(gamesSrv, 'L.GallerySimulate(ses.seed') and has(gamesSrv, 'L.TimingOk('))
local fairItems = { FC.Items.Lot }
for _, p in ipairs(FC.Prizes) do fairItems[#fairItems + 1] = p.item end
Check('Jahrmarkt: Lose und Preise vorhanden', #missingItems(fairItems) == 0, table.concat(missingItems(fairItems), ', '))

---------------------------------------------------------------------------
-- rm_tournaments
---------------------------------------------------------------------------
local NC, NL = load('rm_tournaments', 'TournLogic')
local CT = NC.Tournament
local courses = { race = { val_ride = true }, shooting = { val_range = true } }
local vt = NL.ValidTournament({ title = ' Grosses Rennen ', discipline = 'race', course = 'val_ride', minutes = 30, fee = 500, maxEntrants = 8, minEntrants = 2, split = 'podium', sponsor = 1000 }, CT, courses)
Check('Turnier: Ausschreibung pruefen', vt ~= nil and vt.title == 'Grosses Rennen' and vt.startIn == 1800 and vt.sponsor == 1000
    and select(2, NL.ValidTournament({ title = 'A', discipline = 'race', course = 'val_range', minutes = 30, fee = 0, maxEntrants = 4, split = 'winner' }, CT, courses)) == 'invalid_course'
    and select(2, NL.ValidTournament({ title = 'A', discipline = 'race', course = 'val_ride', minutes = 30, fee = 0, maxEntrants = 4, minEntrants = 5, split = 'winner' }, CT, courses)) == 'invalid_entrants'
    and select(2, NL.ValidTournament({ title = 'A', discipline = 'race', course = 'val_ride', minutes = 30, fee = 0, maxEntrants = 4, split = 'all' }, CT, courses)) == 'invalid_split')
local p1 = NL.Prizes(10007, 1000, CT.Splits.podium.shares, 5)
local p2 = NL.Prizes(10000, 1000, CT.Splits.podium.shares, 2)
local p3 = NL.Prizes(5000, 1000, CT.Splits.winner.shares, 0)
Check('Turnier: Preise ohne Rundungsverlust, fehlende Plaetze umverteilt', p1.cut + p1.prizes[1] + p1.prizes[2] + p1.prizes[3] == 10007 and p2.prizes[1] == 6000
    and p2.prizes[2] == 3000 and p2.prizes[3] == nil and p3.cut == 5000)
local order, last = NL.Rank({ { id = 1, result = 61000 }, { id = 2, result = 59000 }, { id = 3, dnf = true }, { id = 4, result = 59000 }, { id = 5, result = 1, dq = true } }, 'race')
Check('Turnier: Rennwertung (Zeit, Gleichstand nach Meldung, DNF/DQ hinten)', table.concat(order, ',') == '2,4,1' and table.concat(last, ',') == '3,5')
Check('Turnier: Schiesswertung (Punkte, dann Treffer)', table.concat(NL.Rank({ { id = 1, result = 40, hits = 5 }, { id = 2, result = 40, hits = 6 }, { id = 3, result = 55, hits = 6 } }, 'shooting'), ',') == '3,2,1')
local nr = NL.EloMulti({ [1] = 1000, [2] = 1000, [3] = 1000 }, { 2, 1 }, { 3 }, 24)
Check('Turnier: Mehrspieler-Elo nullsummig', nr[2] > nr[1] and nr[1] > nr[3] and nr[1] + nr[2] + nr[3] == 3000)
local cps = NC.Races[1].checkpoints
Check('Turnier: Kontrollpunkte nur in Reihenfolge', NL.CheckpointStep(cps[1].pos, cps, 1) == 2 and NL.CheckpointStep(cps[2].pos, cps, 1) == 1 and NL.CheckpointStep(cps[1].pos, cps, #cps + 1) == #cps + 1)
Check('Turnier: Teleport wird erkannt', NL.SpeedOk({ x = 0, y = 0 }, { x = 10, y = 0 }, 500, 11) and not NL.SpeedOk({ x = 0, y = 0 }, { x = 300, y = 0 }, 500, 30)
    and NL.SpeedOk(nil, { x = 1e6, y = 0 }, 500, 11))
Check('Turnier: Schusswertung nach Abstand', NL.ShotPoints(0, 0.55) == 10 and NL.ShotPoints(0.3, 0.55) == 5 and NL.ShotPoints(0.6, 0.55) == 0)
local rg = NC.Ranges[1]
local w1a, w1b = NL.TargetWindow(1, rg)
Check('Turnier: Zielplan (Fenster, Laenge, keine Wiederholung)', w1a == rg.readySeconds * 1000 and w1b - w1a == rg.targetSeconds * 1000 and NL.RunLength(rg) > w1b
    and table.concat(NL.PickSlots(seq({ 2, 2, 2 }), 8, 3), ',') == '2,3,2')
local hashes = { 0x12345678, -0x1 }
Check('Turnier: Waffenliste vergleicht vorzeichenlos', NL.WeaponAllowed(0x12345678, hashes) and NL.WeaponAllowed(0xFFFFFFFF, hashes) and not NL.WeaponAllowed(5, hashes))
local tnSrv, raceSrv, shootSrv, tnCl = src('rm_tournaments', 'server/main.lua'), src('rm_tournaments', 'server/race.lua'), src('rm_tournaments', 'server/shooting.lua'), src('rm_tournaments', 'client/main.lua')
Check('Turnier: Startgeld-Treuhand, Abmelden/Absage nur einmal erstattet', has(tnSrv, "SET status = 'refunded' WHERE id = ? AND status = 'paid'") and has(tnSrv, "SET status = 'settled'")
    and has(tnSrv, "WHERE id = ? AND status = 'paid'") and before(tnSrv, "RM.Bridge.RemoveMoney(src, t.fee", 'INSERT INTO rm_tourn_entries'))
Check('Turnier: Wetten getrennt von Teilnahme und Verband, Wettschluss mit dem Start', has(tnSrv, "'entrant_cannot_bet'") and has(tnSrv, "'staff_cannot_bet'") and has(tnSrv, "'has_bets'")
    and has(tnSrv, "if t.status ~= 'open' then return false, 'bets_closed' end"))
Check('Turnier: Start/Abschluss als bedingte Statuswechsel, Kampfrichter tritt nicht selbst an', has(tnSrv, "SET status = 'running', referee_cid = ? WHERE id = ? AND status = 'open'")
    and has(tnSrv, "WHERE id = ? AND status = ?") and has(tnSrv, "'own_tournament'"))
Check('Turnier: Rennen misst der Server (Fruehstart, Teleport, Zeitlimit)', has(raceSrv, "'Fruehstart'") and has(raceSrv, 'L.SpeedOk(') and has(raceSrv, "'Zeitlimit'")
    and not has(tnCl, 'TriggerServerEvent'))
Check('Turnier: Treffermeldung geprueft (Schuetze, Fenster, Stand, Waffe, Einschlag)', has(shootSrv, "'not_your_turn'") and has(shootSrv, "'target_gone'") and has(shootSrv, "'not_at_stand'")
    and has(shootSrv, "'weapon_not_allowed'") and has(shootSrv, "'already_hit'") and has(shootSrv, 'L.ShotPoints(dist, c.targetRadius)'))
Check('Turnier: Neustart bricht laufende Turniere ab und erstattet', has(tnSrv, "if t.status == 'running' then T.Cancel(t, 'running', 'restart', nil)"))

---------------------------------------------------------------------------
-- rm_events_rush
---------------------------------------------------------------------------
local RC, RL = load('rm_events_rush', 'RushLogic')
Check('Rausch: Vorrat in 10-%-Stufen', RL.Stage(1000, 1000) == 10 and RL.Stage(1, 1000) == 1 and RL.Stage(0, 1000) == 0 and RL.Stage(550, 1000) == 6)
local Y = { { item = 'a', weight = 70 }, { item = 'b', weight = 10 }, { weight = 20 } }
Check('Rausch: gewichteter Fund, Claim-Bonus macht Nieten seltener', RL.Roll(Y, 0).item == 'a' and RL.Roll(Y, 0.75).item == 'b' and RL.Roll(Y, 0.95).item == nil
    and RL.Roll(Y, 0.82, 2500).item == 'b' and RL.Roll(Y, 0.82).item == nil)
local claims = { { x = 10, y = 0, radius = 10 } }
Check('Rausch: Claims mit Abstand und im Gebiet', not RL.ClaimOk({ x = 0, y = 0 }, 100, claims, { x = 20, y = 0 }, 10, 24) and RL.ClaimOk({ x = 0, y = 0 }, 100, claims, { x = 50, y = 0 }, 10, 24)
    and select(2, RL.ClaimOk({ x = 0, y = 0 }, 100, {}, { x = 95, y = 0 }, 10, 24)) == 'outside_rush' and RL.ClaimAt(claims, { x = 15, y = 0 }, 10) == claims[1])
Check('Probieramt: Saettigung halbiert sich, Preis faellt bis zum Boden', math.abs(RL.Decay(100, 18 * 3600, 18) - 50) < 1e-9 and RL.UnitPrice(180, 400, 0, 2500) == 180
    and RL.UnitPrice(180, 400, 400, 2500) == 90 and RL.UnitPrice(180, 400, 1e6, 2500) == 45)
local st1, vol1 = RL.SaleTotal(900, 120, 0, 3, 2500)
Check('Probieramt: jedes Stueck erhoeht die Saettigung', st1 == 900 + 892 + 885 and vol1 == 3)
Check('Rausch: Adern laden nach, gedeckelt', select(1, RL.Recharge(0, 0, 1200, 12, 20)) == 1 and select(1, RL.Recharge(10, 0, 3600, 12, 20)) == 12 and select(1, RL.Recharge(12, 0, 5, 12, 20)) == 12)
Check('Rausch: Planer-Chance je Pruefung', math.abs(1 - (1 - RL.ChancePerCheck(0.18, 10)) ^ 6 - 0.18) < 1e-9 and RL.Remaining(130, 120) == 0)
local kindMiss = {}
local siteKinds = {}
for _, s in ipairs(RC.Sites) do
    for k in pairs(s.kinds) do if not RC.Kinds[k] then kindMiss[#kindMiss + 1] = s.id .. ':' .. k end siteKinds[k] = true end
    if #s.spots < 3 then kindMiss[#kindMiss + 1] = s.id .. ':spots' end
end
for k in pairs(RC.Kinds) do if not siteKinds[k] then kindMiss[#kindMiss + 1] = 'kein Ort fuer ' .. k end end
Check('Rausch: jede Art hat Orte, Orte nennen nur bekannte Arten', #kindMiss == 0, table.concat(kindMiss, ', '))
local rushItems = { RC.Claims.Item }
for _, k in pairs(RC.Kinds) do
    rushItems[#rushItems + 1] = k.tool
    for _, y in ipairs(k.yields) do if y.item then rushItems[#rushItems + 1] = y.item end end
end
for it in pairs(RC.Assay.Prices) do rushItems[#rushItems + 1] = it end
Check('Rausch: Werkzeuge, Funde und Ankaufswaren vorhanden', #missingItems(rushItems) == 0, table.concat(missingItems(rushItems), ', '))
local priceMiss = {}
for _, k in pairs(RC.Kinds) do for _, y in ipairs(k.yields) do if y.item and not RC.Assay.Prices[y.item] then priceMiss[#priceMiss + 1] = y.item end end end
Check('Probieramt kauft jeden Fund', #priceMiss == 0, table.concat(priceMiss, ', '))
local rushSrv, assaySrv = src('rm_events_rush', 'server/main.lua'), src('rm_events_rush', 'server/assay.lua')
Check('Rausch: Vorrat nur per bedingtem UPDATE, Ware erst danach', has(rushSrv, 'AND pool_left >= ?') and before(rushSrv, 'AND pool_left >= ?', "RM.Bridge.AddItem(src, y.item"))
Check('Rausch: fremder Claim sperrt, ein Claim je Charakter', has(rushSrv, "'foreign_claim'") and has(src('rm_events_rush', 'sql/001_rush.sql'), 'UNIQUE KEY `uq_event_cid`'))
Check('Rausch: Zeitaufwand, Abklingzeit, Tagesgrenze serverseitig', has(rushSrv, 'R.Timed(src, kind.seconds') and has(rushSrv, "'spot_cooldown'") and has(rushSrv, "'daily_limit'"))
Check('Probieramt: Ware vor dem Geld, Rueckgabe bei Fehler', before(assaySrv, "RM.Bridge.RemoveItem(src, item, count", "RM.Bridge.AddMoney(src, total - tax") and has(assaySrv, "'assay_refund'"))
Check('Rausch: Admin-Befehl nur mit Recht', has(rushSrv, 'if src > 0 and not RM.IsAdmin(src) then return end'))

---------------------------------------------------------------------------
-- rm_photography
---------------------------------------------------------------------------
local PC, PL = load('rm_photography', 'PhotoLogic')
Check('Foto: Blickkegel (RedM-Heading: 0 = Norden, 90 = Westen)', PL.InCone({ x = 0, y = 0, z = 0 }, 0, { x = 0, y = 10, z = 0 }, 30, 40) and not PL.InCone({ x = 0, y = 0, z = 0 }, 0, { x = 10, y = 0, z = 0 }, 30, 40)
    and PL.InCone({ x = 0, y = 0, z = 0 }, 90, { x = -10, y = 0, z = 0 }, 30, 40) and not PL.InCone({ x = 0, y = 0, z = 0 }, 0, { x = 0, y = 40, z = 0 }, 30, 40))
local subj = PL.Subjects({ x = 0, y = 0, z = 0 }, 0, { { id = 1, x = 0, y = 20, z = 0 }, { id = 2, x = 1, y = 5, z = 0 }, { id = 3, x = 0, y = -5, z = 0 } }, 30, 40, 1)
Check('Foto: Motive nach Entfernung, begrenzt', #subj == 1 and subj[1].id == 2)
Check('Foto: Text bereinigt (Steuerzeichen, UTF-8, Laenge)', PL.Clean('  Hallo\1 Welt  ', 80) == 'Hallo Welt' and PL.Clean("\u{C4}\u{D6}\u{DC}\u{E4}\u{F6}\u{FC}\u{DF}", 3) == "\u{C4}\u{D6}\u{DC}" and PL.Clean('\255\254', 10) == nil
    and PL.Clean('a\n\n\n\nb', 10, true) == 'a\n\nb' and PL.Clean(5, 10) == nil)
Check('Foto: Bildbeschreibung', PL.Describe({ 'A', 'B', 'C' }, 'Valentine', 'Regen', '01.05.1899') == 'A, B und C - Valentine, 01.05.1899, Regen'
    and PL.Describe({}, 'Rhodes', 'sonnig', 'x'):find('^Ohne Personen') ~= nil)
Check('Foto: Ort und Sperrbereich', PL.NearestPlace(PC.Places, { x = -290, y = 791, z = 118 }, 300).label == 'Valentine' and PL.NearestPlace(PC.Places, { x = 0, y = -9000, z = 0 }, 300) == nil
    and PL.Restricted(PC.Restricted, PC.Restricted[1].coords).id == PC.Restricted[1].id)
local ed = PL.ValidEdition({ headline = 'Grosser Brand', articles = { { title = 'Feuer', body = 'Ein langer Text mit mehr als zwanzig Zeichen.' } }, photos = { 'AB-12', 'AB-12' }, price = 25 }, PC.Paper)
Check('Zeitung: Ausgabe pruefen (doppelte Fotos zusammengefasst)', ed ~= nil and #ed.photos == 1 and ed.subline == ''
    and select(2, PL.ValidEdition({ headline = 'ab', articles = {}, price = 25 }, PC.Paper)) == 'invalid_headline'
    and select(2, PL.ValidEdition({ headline = 'Abcde', articles = { { title = 'T1', body = string.rep('x', 30) } }, photos = { 'a', 'b', 'c', 'd' }, price = 25 }, PC.Paper)) == 'too_many_photos'
    and select(2, PL.ValidEdition({ headline = 'Abcde', articles = { { title = 'T1', body = 'kurz' } }, price = 25 }, PC.Paper)) == 'invalid_article'
    and select(2, PL.ValidEdition({ headline = 'Abcde', articles = { { title = 'T1', body = string.rep('x', 30) } }, price = 1 }, PC.Paper)) == 'invalid_price')
local photoItems = {}
for _, it in pairs(PC.Items) do photoItems[#photoItems + 1] = it end
Check('Foto: Kamera, Platten, Chemikalien, Dokumente vorhanden', #missingItems(photoItems) == 0, table.concat(missingItems(photoItems), ', '))
local phSrv, paperSrv = src('rm_photography', 'server/main.lua'), src('rm_photography', 'server/paper.lua')
Check('Foto: Entwicklung genau einmal (bedingtes UPDATE)', has(phSrv, "WHERE id = ? AND status = 'exposed'") and has(phSrv, "'plate_spoiled'"))
Check('Foto: Motive und Ort vom Server, Sperrbereich mit Capability und Ausweis', has(phSrv, 'P.SubjectsFor(src, pos)') and has(phSrv, "P.Has(src, 'press.photograph_restricted')")
    and has(phSrv, "'no_press_pass'") and has(phSrv, 'd.doc.holder_cid == cid'))
Check('Foto: Portrait mit Zustimmung, Zahlung vorab, Rueckzahlung', has(phSrv, "RM.AskClient(target, RES .. ':ask'") and before(phSrv, "RM.Bridge.RemoveMoney(target, price", "P.Timed(src, C.Portrait.Seconds")
    and has(phSrv, "'photo_portrait_refund'"))
Check('Zeitung: nur gueltige eigene Fotos, Kauf erstattet bei Fehler, Lesen nur mit gueltiger Zeitung', has(paperSrv, "'photo_not_valid'") and has(paperSrv, "'newspaper_refund'")
    and has(paperSrv, "p.status == 'valid'") and has(paperSrv, "P.Use(src, 'press.publish')"))

---------------------------------------------------------------------------
-- Job-Creator, Steuer, Gegenstaende
---------------------------------------------------------------------------
Capabilities = nil
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local capMiss = {}
for _, m in ipairs({ 'rm_saloon', 'rm_theater_boxing', 'rm_fair_circus', 'rm_tournaments', 'rm_events_rush', 'rm_photography' }) do
    for f in io.popen(('find "resources/[rm]/%s/server" -name "*.lua"'):format(m)):lines() do
        for cap in readAll(f):gmatch("[HU][as][se]%(src, '([%w_]+%.[%w_]+)'") do
            if not Capabilities[cap] then capMiss[#capMiss + 1] = m .. ':' .. cap end
        end
    end
end
Check('Capabilities aller Teil-8-Module bekannt', #capMiss == 0, table.concat(capMiss, ', '))
local late, seedOrder = {}, {}
for _, k in ipairs(PresetLateSeed or {}) do late[k] = true end
for _, k in ipairs(PresetSeedOrder or {}) do seedOrder[k] = true end
local presetMiss = {}
for _, k in ipairs({ 'saloon_valentine', 'theater_saint_denis', 'boxing_club', 'traveling_fair', 'tournament_league', 'newspaper' }) do
    if not Presets[k] or not late[k] or not seedOrder[k] then presetMiss[#presetMiss + 1] = k end
end
Check('Presets Saloon, Theater, Boxclub, Jahrmarkt, Verband, Zeitung bekannt und spaet nachgetragen', #presetMiss == 0, table.concat(presetMiss, ', '))
local presetCapMiss = {}
for _, k in ipairs({ 'saloon_valentine', 'theater_saint_denis', 'boxing_club', 'traveling_fair', 'tournament_league', 'newspaper' }) do
    for _, gr in ipairs(Presets[k] and Presets[k].grades or {}) do
        for c in pairs(gr.caps or {}) do if not Capabilities[c] then presetCapMiss[#presetCapMiss + 1] = k .. ':' .. c end end
    end
end
Check('Teil-8-Presets nutzen nur bekannte Capabilities', #presetCapMiss == 0, table.concat(presetCapMiss, ', '))
local publishQuota = false
for _, gr in ipairs(Presets.newspaper.grades) do
    local p = gr.caps['press.publish']
    if p and p.max_uses and p.max_uses.count >= 1 then publishQuota = true end
end
Check('Preset Zeitung: Veroeffentlichen mit Tagesquote', publishQuota)
Config = nil
dofile('resources/[rm]/rm_government/config.lua')
Check('Regierung: Vergnuegungssteuer vorhanden (Eintritt, Spiel, Wetten)', Config.Taxes.amusement ~= nil and Config.Taxes.amusement.scope == 'city' and Config.Taxes.amusement.max <= 2000
    and Config.Taxes.trade ~= nil and Config.Taxes.sales ~= nil)

---------------------------------------------------------------------------
-- Bridge 1.6 und Querschnitt
---------------------------------------------------------------------------
local libSrv = readAll('resources/[rm]/rm_core_bridge/lib/server.lua')
local bMaj, bMin = readAll('resources/[rm]/rm_core_bridge/fxmanifest.lua'):match("version '(%d+)%.(%d+)")
Check('Bridge ab 1.6: Wett-Treuhand', bMaj ~= nil and (tonumber(bMaj) > 1 or tonumber(bMin) >= 6) and has(libSrv, 'function RM.Wagers.Place(')
    and has(libSrv, 'function RM.Wagers.Settle(') and has(libSrv, 'function RM.Wagers.Refund(') and has(readAll('resources/[rm]/rm_core_bridge/sql/003_wagers.sql'), 'CREATE TABLE IF NOT EXISTS rm_wagers'))

local mods = { 'rm_saloon', 'rm_theater_boxing', 'rm_fair_circus', 'rm_tournaments', 'rm_events_rush', 'rm_photography' }
local manOk, sqlOk, headOk, asciiBad, nuiBad, waitBad = {}, {}, {}, {}, {}, {}
for _, m in ipairs(mods) do
    local man = src(m, 'fxmanifest.lua')
    if not (has(man, "lua54 'yes'") and has(man, "game 'rdr3'") and has(man, "'@rm_core_bridge/lib/server.lua'") and has(man, "'@oxmysql/lib/MySQL.lua'")) then manOk[#manOk + 1] = m end
    for f in io.popen(('ls "resources/[rm]/%s/sql"'):format(m)):lines() do
        local s = src(m, 'sql/' .. f)
        local creates = select(2, s:gsub('CREATE TABLE ', ''))
        local safe = select(2, s:gsub('CREATE TABLE IF NOT EXISTS', ''))
        if creates ~= safe or s:find('DROP TABLE', 1, true) then sqlOk[#sqlOk + 1] = m .. '/' .. f end
    end
    if not has(src(m, 'shared/logic.lua'), 'tests/test_teil8.lua') then headOk[#headOk + 1] = m end
    for f in io.popen(('find "resources/[rm]/%s" -name "*.lua"'):format(m)):lines() do
        local t = readAll(f)
        if t:find('[\128-\255]') then asciiBad[#asciiBad + 1] = f:gsub('^resources/%[rm%]/', '') end
        for line in t:gmatch('[^\n]+') do
            if line:find('Wait%(0%)') and not line:find('%-%-') then waitBad[#waitBad + 1] = f:gsub('^resources/%[rm%]/', '') end
        end
    end
    local html, js = src(m, 'html/index.html'), src(m, 'html/app.js')
    if not (has(html, 'rm_theme.css') and has(html, 'rm_ui.js') and has(js, 'U.installKeys(') and has(js, 'textContent')) or has(js, 'innerHTML') then nuiBad[#nuiBad + 1] = m end
end
Check('Teil 8: Manifeste (RedM, Lua 5.4, Bridge, oxmysql)', #manOk == 0, table.concat(manOk, ', '))
Check('Teil 8: Migrationen nur CREATE TABLE IF NOT EXISTS, kein DROP', #sqlOk == 0, table.concat(sqlOk, ', '))
Check('Teil 8: Logik-Dateien verweisen auf die Tests', #headOk == 0, table.concat(headOk, ', '))
Check('Teil 8: Lua-Quelltext nur ASCII (Umlaute umschrieben)', #asciiBad == 0, table.concat(asciiBad, ', '))
Check('Teil 8: jedes Wait(0) ist begruendet (Kommentar in derselben Zeile)', #waitBad == 0, table.concat(waitBad, ', '))
Check('Teil 8: NUI mit Western-Thema, Tastatur-Schliessen, ohne innerHTML', #nuiBad == 0, table.concat(nuiBad, ', '))
Config = nil
