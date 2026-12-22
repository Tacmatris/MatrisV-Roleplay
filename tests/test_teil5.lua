-- Tests Teil 5: reine Logik der Module rm_ballistics, rm_aliases, rm_justice_crime, rm_gangs_turf, rm_laundering, rm_smuggler_tunnels
-- sowie Konfiguration (Items, Capabilities, Presets) und Sicherheitsmuster im Quelltext (Exploit-Klassen aus dem Testplan).
SetTestResource('rm_teil5')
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
local items = readAll('resources/[ox]/ox_inventory/data/items.lua')
local function hasItem(name) return type(name) == 'string' and items:find("%['" .. name .. "'%]") ~= nil end
local now = 1700000000

---------------------------------------------------------------------------
-- rm_ballistics
---------------------------------------------------------------------------
local BC, BL = load('rm_ballistics', 'BallisticsLogic')
Check('Ballistik: Feuerwaffe nach Praefix', BL.IsFirearm('weapon_revolver_cattleman', BC.Firearms.Prefixes) and not BL.IsFirearm('WEAPON_MELEE_KNIFE', BC.Firearms.Prefixes))
Check('Ballistik: Seriennummer gueltig/entfernt', BL.ValidSerial('123456ABC654321') and not BL.ValidSerial(BC.File.RemovedSerial, BC.File.RemovedSerial)
    and not BL.ValidSerial('ab') and not BL.ValidSerial('x y z'))
local fp = BL.FormatFp('a1f03c9de77b0000')
Check('Ballistik: Riefenbild-Format', fp == 'A1F-03C-9DE-77B' and BL.ValidFp(fp) and not BL.ValidFp('A1F03C9DE77B') and BL.FormatFp('abc') == nil)
Check('Ballistik: Vergleich nur gueltiger Kennungen', BL.SameFp(fp, fp) and not BL.SameFp('x', 'x'))
local scenes = {
    [1] = { fp = fp, status = 'scene', x = 0, y = 0, z = 0, createdAt = now - 60, lastAt = now - 50 },
    [2] = { fp = fp, status = 'scene', x = 5, y = 0, z = 0, createdAt = now - 30, lastAt = now - 20 },
    [3] = { fp = 'BBB-BBB-BBB-BBB', status = 'scene', x = 1, y = 0, z = 0, createdAt = now - 10, lastAt = now - 10 },
    [4] = { fp = fp, status = 'collected', x = 1, y = 1, z = 0, createdAt = now - 5, lastAt = now - 5 },
}
Check('Ballistik: Zusammenfassen - juengste passende Szene', BL.FindMerge(scenes, fp, { x = 2, y = 0, z = 0 }, now, 15, 90) == 2)
Check('Ballistik: Zusammenfassen - zu alt/zu weit = neue Spur', BL.FindMerge(scenes, fp, { x = 2, y = 0, z = 0 }, now, 15, 10) == nil
    and BL.FindMerge(scenes, fp, { x = 100, y = 0, z = 0 }, now, 15, 90) == nil)
local near = BL.Nearby(scenes, { x = 0, y = 0, z = 0 }, 30, 2)
Check('Ballistik: Spuren in Reichweite, naechste zuerst, begrenzt, nur am Tatort', #near == 2 and near[1].id == 1 and near[2].id == 3)
local pr = BL.Prune({ a = { createdAt = now - 7300 }, b = { createdAt = now - 10 }, c = { createdAt = now - 20 }, d = { createdAt = now - 30 } }, now, 7200, 2)
Check('Ballistik: Abgelaufene und Ueberhang (aelteste) entfernen', #pr == 2 and pr[1] == 'a' and pr[2] == 'd')
local bl = BL.PushBullet({ { at = now - 100 }, { at = now - 99999 }, { at = now - 200 } }, { at = now }, now, 2700, 3)
Check('Ballistik: Projektile - neu vorne, abgelaufene raus, Deckel', #bl == 3 and bl[1].at == now and bl[3].at == now - 200)
Check('Ballistik: Altersangabe grob', BL.AgeLabel(10) == 'frisch' and BL.AgeLabel(7200) == 'mehrere Stunden')
Check('Ballistik: Gegenstaende vorhanden', hasItem(BC.Collect.Bag) and hasItem(BC.Collect.CasingItem) and hasItem(BC.Collect.BulletItem)
    and hasItem(BC.File.Item) and hasItem(BC.Registry.DocumentItem))
local balEv = readAll('resources/[rm]/rm_ballistics/server/evidence.lua')
local balMain = readAll('resources/[rm]/rm_ballistics/server/main.lua')
Check('Ballistik: Kennung nur serverseitig (HMAC mit Geheimnis, kein Client-Wert)', balMain:find('RM.Crypto.Hmac', 1, true) ~= nil
    and balMain:find('GetConvar(C.SecretConvar', 1, true) ~= nil and BC.SecretConvar == 'rm_ballistics_secret')
Check('Ballistik: Schuss nur mit Ratenbegrenzung', balEv:find('RM.RateLimit', 1, true) ~= nil)
Check('Ballistik: Beweisstueck traegt nur eine ID (kein Riefenbild im Item)', balEv:find('eid =', 1, true) ~= nil)

---------------------------------------------------------------------------
-- rm_aliases
---------------------------------------------------------------------------
local AC, AL = load('rm_aliases', 'AliasLogic')
local d1, k1 = AL.CleanAlias('  Der  Schwarze   Hut ', AC.Alias, AC.Alias.Reserved)
Check('Rufzeichen: Leerzeichen normalisiert, Schluessel ohne Trenner', d1 == 'Der Schwarze Hut' and k1 == 'derschwarzehut')
local d2, k2 = AL.CleanAlias('Jäger Möß', AC.Alias, AC.Alias.Reserved)
Check('Rufzeichen: Umlaute erlaubt, Schluessel umgeschrieben', d2 == 'Jäger Möß' and k2 == 'jaegermoess')
Check('Rufzeichen: zu kurz/ungueltig', AL.CleanAlias('ab', AC.Alias, {}) == nil and AL.CleanAlias('<b>Boss</b>', AC.Alias, {}) == nil)
local _, rsv = AL.CleanAlias('Der Sheriff', AC.Alias, AC.Alias.Reserved)
Check('Rufzeichen: reservierte Woerter abgelehnt', rsv == 'alias_reserved')
local _, inv = AL.CleanAlias('Joe123', AC.Alias, {})
Check('Rufzeichen: Ziffern nicht erlaubt', inv == 'invalid_alias')
Check('Ruchlosigkeit: Stufen', AL.Level(0, AC.Notoriety.Levels).label == 'Unbekannt' and AL.Level(160, AC.Notoriety.Levels).label == 'Gesetzloser')
local pts = AL.Points('bank_robbery', nil, AC.Notoriety.Kinds, AC.Notoriety.MaxPerEvent)
Check('Ruchlosigkeit: Standardpunkte je Tat, Deckel', pts == AC.Notoriety.Kinds.bank_robbery.points
    and AL.Points('x', 99999, AC.Notoriety.Kinds, AC.Notoriety.MaxPerEvent) == AC.Notoriety.MaxPerEvent)
Check('Ruchlosigkeit: Hoechstwert', AL.Add(990, 50, AC.Notoriety.Max) == AC.Notoriety.Max and AL.Add(10, -50, AC.Notoriety.Max) == 0)
Check('Ruchlosigkeit: Abbau erst nach Ruhephase', AL.Decay(100, 60, 3600, 12, 1800) == 100 and AL.Decay(100, 3600, 3600, 12, 1800) == 88)
local B = AC.Bounty
Check('Kopfgeld: erst ab Mindest-Ruchlosigkeit, gedeckelt', AL.BountyTarget(B.MinNotoriety - 1, B) == 0 and AL.BountyTarget(100000, B) == B.Max)
Check('Kopfgeld: kleine Schritte warten, Ziel 0 bucht alles zurueck', AL.BountyDelta(10000, 10000 + B.MinStep - 1, B.MinStep) == 0
    and AL.BountyDelta(10000, 0, B.MinStep) == -10000 and AL.BountyDelta(0, 50000, B.MinStep) == 50000)
Check('Kopfgeld: nach Auslieferung bleibt nur ein Teil', AL.AfterClaim(400, B.ClaimKeepPercent) == 100)
local regs = {}
for i = 1, 10 do AL.AddRegion(regs, 'r' .. i, i) end
Check('Regionen: hoechstens 8, schwaechste fallen heraus', RM.TableSize(regs) == 8 and regs.r1 == nil and regs.r10 == 10 and AL.TopRegion(regs) == 'r10')
Check('Fahndung: Stufe aus Punkten', AL.WantedLevel(10, 60, 5) == 1 and AL.WantedLevel(1000, 60, 5) == 5)
local alB = readAll('resources/[rm]/rm_aliases/server/bounty.lua')
Check('Kopfgeld: Treuhand nur per bedingtem UPDATE (keine Doppelauszahlung)', alB:find('WHERE cid = ? AND escrow = ?', 1, true) ~= nil)
Check('Kopfgeld: Selbst-Auslieferung (gleiche Lizenz) gesperrt', alB:find("'self_claim'", 1, true) ~= nil)
Check('Kopfgeld: Geld kommt aus der Staatskasse', alB:find('RemoveCityTreasury', 1, true) ~= nil)

---------------------------------------------------------------------------
-- rm_justice_crime
---------------------------------------------------------------------------
local JC, JL = load('rm_justice_crime', 'JusticeLogic')
local ch = JL.CleanCharges({ 'theft', 'theft', 'robbery' }, JC.Penal, JC.Case.MaxCharges)
Check('Anklage: Doppelte entfernt', ch and #ch == 2)
Check('Anklage: unbekannt/leer/zu viele abgelehnt', JL.CleanCharges({ 'murder_x' }, JC.Penal, 8) == nil and JL.CleanCharges({}, JC.Penal, 8) == nil
    and JL.CleanCharges({ 'theft', 'robbery', 'assault' }, JC.Penal, 2) == nil and JL.CleanCharges('theft', JC.Penal, 8) == nil)
local okV = JL.Verdict({ 'theft', 'robbery' }, { theft = { guilty = true, fine = 5000, jail = 5 }, robbery = { guilty = false } }, JC.Penal, 240)
Check('Urteil: Summen, Freispruch zaehlt nicht', okV and okV.fine == 5000 and okV.jail == 5 and okV.guilty == 1)
local _, w1 = JL.Verdict({ 'theft' }, { theft = { guilty = true, fine = 999999, jail = 0 } }, JC.Penal, 240)
local _, w2 = JL.Verdict({ 'theft' }, {}, JC.Penal, 240)
local _, w3 = JL.Verdict({ 'theft' }, { theft = { guilty = false }, homicide = { guilty = true, fine = 20000, jail = 60 } }, JC.Penal, 240)
local _, w4 = JL.Verdict({ 'homicide', 'bank_robbery' }, { homicide = { guilty = true, fine = 20000, jail = 240 }, bank_robbery = { guilty = true, fine = 25000, jail = 60 } }, JC.Penal, 240)
Check('Urteil: Strafrahmen, jeder Punkt entschieden, keine fremden Punkte, Gesamthaft', w1 == 'out_of_range' and w2 == 'invalid_verdict' and w3 == 'invalid_verdict' and w4 == 'jail_too_long')
Check('Termin: Zeitraum', JL.HearingOk(JC.Case.MinHearingMinutes, JC.Case) and not JL.HearingOk(1, JC.Case) and not JL.HearingOk(JC.Case.MaxHearingDays * 1440 + 1, JC.Case))
local okH1, abs1 = JL.CanHear(now, now + 60, true, JC.Case)
local okH2, why2 = JL.CanHear(now, now + 3600, true, JC.Case)
local okH3, why3 = JL.CanHear(now, now - 60, false, JC.Case)
local okH4, abs4 = JL.CanHear(now, now - JC.Case.AbsentiaGraceMinutes * 60, false, JC.Case)
Check('Verhandlung: anwesend kurz vor Termin; zu frueh; abwesend erst nach Wartefrist (in Abwesenheit)', okH1 and abs1 == false and not okH2 and why2 == 'too_early'
    and not okH3 and why3 == 'defendant_absent' and okH4 and abs4 == true)
local case = { defendant_cid = 'c1', defendant_license = 'lic1', prosecutor_cid = 'p1', defender_cid = 'd1', judge_cid = '' }
Check('Verfahren: niemand richtet in eigener Sache (cid oder Zweitcharakter)', JL.RoleConflict({ cid = 'c1' }, case, 'judge') == 'self_case'
    and JL.RoleConflict({ cid = 'x', license = 'lic1' }, case, 'judge') == 'self_case')
Check('Verfahren: Rollenkonflikte', JL.RoleConflict({ cid = 'p1' }, case, 'judge') == 'role_conflict' and JL.RoleConflict({ cid = 'd1' }, case, 'prosecutor') == 'role_conflict'
    and JL.RoleConflict({ cid = 'j9', license = 'lic9' }, case, 'judge') == nil)
Check('Aktenzeichen', JL.CaseRef(7, 1899) == 'AZ 1899/0007')
Check('Ladenbeute: Spanne und Tagesdeckel', JL.StoreLoot(0, { 60, 160 }, 1000, 1000) == 60 and JL.StoreLoot(1, { 60, 160 }, 1000, 1000) == 160
    and JL.StoreLoot(1, { 60, 160 }, 50, 1000) == 50 and JL.StoreLoot(1, { 60, 160 }, 1000, 0) == 0)
Check('Bankbeute: Prozent der Reserve, Deckel, ganze Dollar', JL.BankLoot(1000000, 4, 400000) == 40000 and JL.BankLoot(100000000, 4, 400000) == 400000
    and JL.BankLoot(12345, 4, 400000) == 400 and JL.BankLoot(0, 4, 400000) == 0)
local penalOk = true
for code, p in pairs(JC.Penal) do
    if not (p.fine[1] <= p.fine[2] and p.jail[1] <= p.jail[2] and p.jail[2] <= JC.Case.MaxJailTotal) then penalOk = false end
end
local orderOk = #JC.PenalOrder == RM.TableSize(JC.Penal)
for _, c in ipairs(JC.PenalOrder) do if not JC.Penal[c] then orderOk = false end end
Check('Strafkatalog: Spannen gueltig, Reihenfolge vollstaendig', penalOk and orderOk)
Check('Justiz: Gegenstaende vorhanden', hasItem(JC.Robbery.DirtyItem) and hasItem(JC.Case.SummonsItem) and hasItem(JC.Case.VerdictItem)
    and hasItem(JC.Bail.ReceiptItem) and hasItem(JC.Pardon.Item) and hasItem(JC.BankRobbery.Charge) and hasItem(JC.BankRobbery.Detonator)
    and hasItem(JC.StoreTools.Lockpick))
local jcCourt = readAll('resources/[rm]/rm_justice_crime/server/court.lua')
local jcRob = readAll('resources/[rm]/rm_justice_crime/server/robbery.lua')
Check('Justiz: Urteil nur einmal (bedingter Statuswechsel vor Vollzug)', jcCourt:find("WHERE id = ? AND status = 'scheduled'", 1, true) ~= nil)
Check('Justiz: Kaution genau einmal zurueck oder verfallen', jcCourt:find("bail_status = 'held'", 1, true) ~= nil)
Check('Justiz: Begnadigung mit Gegenzeichnung (Signoff)', jcCourt:find("RequestSignoff(src, 'justice.pardon'", 1, true) ~= nil)
Check('Ueberfall: Ziel atomar gesperrt, Rivalitaetsquote, Bankbeute aus der Reserve', jcRob:find('AND last_at <= ?', 1, true) ~= nil
    and jcRob:find("'store_robbery'", 1, true) ~= nil and jcRob:find("'bank_robbery'", 1, true) ~= nil and jcRob:find("'TakeReserve'", 1, true) ~= nil)

---------------------------------------------------------------------------
-- rm_gangs_turf
---------------------------------------------------------------------------
local TC, TLg = load('rm_gangs_turf', 'TurfLogic')
local I = TC.Influence
local inf, changed = TLg.Tick({ a = 100, b = 20 }, { a = 2 }, 0, nil, I)
Check('Einfluss: Praesenz steigert, Abwesenheit zerfaellt', changed and inf.a == 100 + 2 * I.PerMember and inf.b == 20 - I.Decay)
local inf2 = TLg.Tick({ a = 0 }, { a = 99 }, 0, nil, I)
Check('Einfluss: gezaehlte Mitglieder gedeckelt', inf2.a == I.MaxMembersCounted * I.PerMember)
local inf3 = TLg.Tick({ a = 60, b = 3 }, {}, 3, 'a', I)
Check('Einfluss: Gesetzesdruck, Halter faellt nicht unter den Boden, leere fallen heraus', inf3.a == I.OwnerFloor and inf3.b == nil)
local inf4 = TLg.Tick({ a = I.Max }, { a = 6 }, 0, nil, I)
Check('Einfluss: Hoechstwert', inf4.a == I.Max)
Check('Fuehrung: Gleichstand = niemand', TLg.Leader({ a = 5, b = 5 }) == nil and TLg.Leader({ a = 5, b = 6 }) == 'b')
Check('Beanspruchen: frei mit genug Einfluss und Fuehrung', TLg.CanClaim({ a = I.ClaimMin }, nil, 'a', I) == true)
local _, cw1 = TLg.CanClaim({ a = I.ClaimMin - 1 }, nil, 'a', I)
local _, cw2 = TLg.CanClaim({ a = 300, b = 300 }, nil, 'a', I)
local _, cw3 = TLg.CanClaim({ a = 400, b = 200 }, 'b', 'a', I)
Check('Beanspruchen: zu wenig, nicht fuehrend, starker Halter = Krieg', cw1 == 'not_enough_influence' and cw2 == 'not_leading' and cw3 == 'war_required')
Check('Beanspruchen: schwacher Halter darf abgeloest werden', TLg.CanClaim({ a = 400, b = I.AbandonBelow - 1 }, 'b', 'a', I) == true)
local sc = TLg.Score({}, 'attacker', 99, 8)
TLg.Score(sc, 'defender', 8, 8)
Check('Krieg: Wertung gedeckelt, Gleichstand haelt der Verteidiger', sc.attacker == 8 and TLg.Winner(sc, 'x', 'y') == 'y')
Check('Krieg: Angreifer gewinnt mit mehr Praesenz', TLg.Winner({ attacker = 9, defender = 8 }, 'x', 'y') == 'x')
local zid = TLg.ZoneAt({ x = TC.Zones.valentine_south.center.x + 10, y = TC.Zones.valentine_south.center.y, z = 0 }, TC.Zones)
Check('Zonen: Punkt in Zone', zid == 'valentine_south' and TLg.ZoneAt({ x = 99999, y = 99999, z = 0 }, TC.Zones) == nil)
Check('Schutzgeld: Perioden', TLg.DuePeriods(now - 6 * 86400, now, 7) == 0 and TLg.DuePeriods(now - 15 * 86400, now, 7) == 2)
Check('Erpressung: Spanne', TLg.Roll(0, { 40, 110 }) == 40 and TLg.Roll(1, { 40, 110 }) == 110)
Check('Reviere: Gegenstaende vorhanden', hasItem(TC.Extort.DirtyItem))
local tfW = readAll('resources/[rm]/rm_gangs_turf/server/war.lua')
local tfP = readAll('resources/[rm]/rm_gangs_turf/server/protection.lua')
Check('Krieg: Rivalitaetsquote turf_war und Ankuendigung an das Gesetz', tfW:find("'turf_war'", 1, true) ~= nil and tfW:find('NotifyLaw', 1, true) ~= nil)
Check('Schutzgeld: Kasse zu Kasse (kein neues Geld), Zustimmung der Geschaeftsleitung', tfP:find("'RemoveJobFunds'", 1, true) ~= nil and tfP:find('RM.AskClient', 1, true) ~= nil)
Check('Schutzgeld: Perioden atomar fortgeschrieben', tfP:find('AND period_start = ?', 1, true) ~= nil)

---------------------------------------------------------------------------
-- rm_laundering
---------------------------------------------------------------------------
local LC, LL = load('rm_laundering', 'LaunderLogic')
local n1, nk1 = LL.CleanName('  Müller & Söhne  Fuhrbetrieb ', LC.Company.NameMin, LC.Company.NameMax)
Check('Firma: Name normalisiert, Schluessel', n1 == 'Müller & Söhne Fuhrbetrieb' and nk1 == 'muellersoehnefuhrbetrieb')
Check('Firma: ungueltige Namen', LL.CleanName('<x>', 3, 40) == nil and LL.CleanName('12', 3, 40) == nil and LL.CleanName('1234', 3, 40) == nil)
local sp = LL.Split(1000, LC.Wash.FeePercent, 500)
Check('Waschen: Gebuehr und Steuer, Rest ausgezahlt', sp.gross == 100000 and sp.fee == 25000 and sp.tax == 3750 and sp.payout == 71250
    and sp.fee + sp.tax + sp.payout == sp.gross)
Check('Waschen: kein Gewinn moeglich (Auszahlung < Eingang)', LL.Split(1, 0, 0).payout <= 100 and LL.Split(777, LC.Wash.FeePercent, 0).payout < 77700)
Check('Waschen: Hoechstbetrag', LL.MaxDollars(50000, 100000, 100000, 9999) == 500 and LL.MaxDollars(500000, 30000, 100000, 9999) == 300
    and LL.MaxDollars(500000, 500000, 500000, 42) == 42)
Check('Verdacht: Zuwachs, Deckel, Zerfall', LL.AddHeat(0, 1000, LC.Wash.HeatPerDollar, LC.Wash.HeatMax) == 50 and LL.AddHeat(990, 1000, 0.05, 1000) == 1000
    and LL.Decay(100, 10, 4) == 60 and LL.Decay(10, 10, 4) == 0)
Check('Pruefung: Chance waechst mit Verdacht, gedeckelt', LL.AuditChance(0, LC.Audit) == LC.Audit.BaseChance and LL.AuditChance(100000, LC.Audit) == LC.Audit.MaxChance)
Check('Pruefung: Bussgeld gedeckelt', LL.Fine(100000, LC.Audit) == 50000 and LL.Fine(99999999, LC.Audit) == LC.Audit.FineMax)
Check('Verdacht: nur grobe Stufe sichtbar', LL.HeatLabel(0) == 'unauffaellig' and LL.HeatLabel(700) == 'hoch')
Check('Waschen: Gegenstaende vorhanden', hasItem(LC.Wash.Item) and hasItem(LC.Company.CharterItem))
local ldS = readAll('resources/[rm]/rm_laundering/server/main.lua')
Check('Waschen: Auszahlung genau einmal (pending -> paid bedingt)', ldS:find("SET status = 'paid' WHERE id = ? AND status = 'pending'", 1, true) ~= nil)
Check('Waschen: Schwarzgeld vor der Buchung entfernt', (ldS:find('RemoveItem(src, C.Wash.Item', 1, true) or 1e9) < (ldS:find('INSERT INTO rm_launder_batches', 1, true) or 0))
Check('Waschen: Tagesdeckel je Firma und Person', ldS:find("'company_daily_cap'", 1, true) ~= nil and ldS:find("'char_daily_cap'", 1, true) ~= nil)

---------------------------------------------------------------------------
-- rm_smuggler_tunnels
---------------------------------------------------------------------------
local XC, XL = load('rm_smuggler_tunnels', 'TunnelLogic')
dofile('resources/[rm]/rm_smuggler_tunnels/server_config.lua')
local T = ServerConfig.Tunnels.rhodes_cellar
local side, dest = XL.EntranceAt({ x = T.a.x + 1, y = T.a.y, z = T.a.z }, T, XC.EntranceRadius)
Check('Tunnel: Eingang erkannt, Ziel = Gegenseite', side == 'a' and dest == T.b and XL.EntranceAt({ x = 0, y = 0, z = 0 }, T, 3) == nil)
Check('Tunnel: nutzbar nur verborgen/entdeckt mit Zustand', XL.Usable({ status = 'hidden', condition = 5 }) and XL.Usable({ status = 'discovered', condition = 1 })
    and not XL.Usable({ status = 'sealed', condition = 100 }) and not XL.Usable({ status = 'hidden', condition = 0 }))
local c1, s1 = XL.Wear(1, 1, 'hidden')
Check('Tunnel: Verschleiss bis zum Einsturz', c1 == 0 and s1 == 'collapsed' and select(2, XL.Wear(50, 1, 'hidden')) == 'hidden')
local _, r1 = XL.CanRepair({ owner_job = 'gang_a', status = 'collapsed', condition = 0 }, 'gang_b', now, 24)
local _, r2 = XL.CanRepair({ owner_job = 'gang_a', status = 'sealed', sealed_at = now - 3600, condition = 100 }, 'gang_a', now, 24)
Check('Tunnel: fremde Tunnel und frische Siegel', r1 == 'not_your_tunnel' and r2 == 'sealed_recently'
    and XL.CanRepair({ owner_job = '', status = 'collapsed', condition = 0 }, 'gang_b', now, 24) == true)
local _, r3 = XL.CanRepair({ owner_job = 'gang_a', status = 'discovered', condition = 100 }, 'gang_a', now, 24)
local srvT = readAll('resources/[rm]/rm_smuggler_tunnels/server/main.lua')
Check('Tunnel: Entdeckten Tunnel nicht durch Abstuetzen wieder verbergen', r3 == 'nothing_to_repair' and srvT:find("if r.status ~= 'discovered' then", 1, true) ~= nil)
Check('Tunnel: Eingangskoordinaten im Tunnelbuch entfernt (nur Weltpunkte fuer Berechtigte)', srvT:find('v.a, v.b = nil, nil', 1, true) ~= nil)
Check('Tunnelsuche: ausserhalb 0, naeher und benutzter = wahrscheinlicher, gedeckelt', XL.SearchChance(50, 45, 0, XC.Search) == 0
    and XL.SearchChance(0, 45, 0, XC.Search) > XL.SearchChance(40, 45, 0, XC.Search) and XL.SearchChance(0, 45, 1000, XC.Search) == XC.Search.MaxChance)
Check('Schluessel: Generation muss passen (Versiegeln/Schlosstausch entwertet)', XL.KeyValid({ tunnel = 'x', gen = 2 }, 'x', { key_gen = 2 })
    and not XL.KeyValid({ tunnel = 'x', gen = 1 }, 'x', { key_gen = 2 }) and not XL.KeyValid({ tunnel = 'y', gen = 2 }, 'x', { key_gen = 2 })
    and not XL.KeyValid({ tunnel = 'x', gen = 0 }, 'x', { key_gen = 0 }))
local _, sx1 = XL.CanSell({ started_at = now - 60 }, now, 6, 120)
local _, sx2 = XL.CanSell({ started_at = now - 200 * 60 }, now, 6, 120)
Check('Schmuggel: Mindestdauer und Ablauf', sx1 == 'too_fast' and sx2 == 'run_expired' and XL.CanSell({ started_at = now - 600 }, now, 6, 120) == true
    and select(2, XL.CanSell(nil, now, 6, 120)) == 'no_run')
local margin = true
for _, s in pairs(XC.Smuggling.Suppliers) do for _, b in pairs(XC.Smuggling.Buyers) do if b.payoutDirty <= s.priceDirty then margin = false end end end
Check('Schmuggel: jeder Abnehmer zahlt mehr als der Haendler verlangt', margin)
Check('Tunnel: Gegenstaende vorhanden', hasItem(XC.Access.KeyItem) and hasItem(XC.Smuggling.CrateItem) and hasItem(XC.Smuggling.DirtyItem))
local matOk = true
for _, m in ipairs(XC.Build.Materials) do if not hasItem(m.item) then matOk = false end end
Check('Tunnel: Baumaterial existiert', matOk)
local shared = readAll('resources/[rm]/rm_smuggler_tunnels/config.lua')
local manifest = readAll('resources/[rm]/rm_smuggler_tunnels/fxmanifest.lua')
Check('Tunnel: Eingaenge nicht in der geteilten Config, server_config nur serverseitig', shared:find('vector3(1301', 1, true) == nil
    and manifest:find("server_scripts {\n    '@oxmysql/lib/MySQL.lua',\n    '@rm_core_bridge/lib/server.lua',\n    'server_config.lua'", 1, true) ~= nil)

---------------------------------------------------------------------------
-- Job-Creator: Capabilities, Presets, Konflikte
---------------------------------------------------------------------------
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local need = { 'justice.prosecute', 'justice.defend', 'justice.bail', 'justice.clerk', 'justice.judge', 'justice.pardon', 'gang.turf_war', 'gang.claim_turf',
    'gang.collect_protection', 'smuggle.tunnel_build', 'smuggle.tunnel_use', 'law.tunnel_seal', 'law.identify_alias', 'economy.audit_company',
    'launder.operate', 'crime.rob_store', 'crime.rob_bank', 'ballistics.register', 'ballistics.analyze' }
local missingCaps = {}
for _, c in ipairs(need) do if not Capabilities[c] then missingCaps[#missingCaps + 1] = c end end
Check('Capabilities Teil 5 vorhanden', #missingCaps == 0, table.concat(missingCaps, ', '))
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local court = Presets.court
local okCourt, judgeLimited, pardonSign = court ~= nil, true, false
local lateOk = false
for _, k in ipairs(PresetLateSeed or {}) do if k == 'court' then lateOk = true end end
for _, g in ipairs(court and court.grades or {}) do
    for c, p in pairs(g.caps) do
        if not Capabilities[c] then okCourt = false end
        if c == 'justice.judge' and not (p.max_minutes and p.max_amount) then judgeLimited = false end
        if c == 'justice.pardon' and p.signoff then pardonSign = true end
    end
end
Check('Preset Gericht: bekannt, spaet nachgetragen, Richter begrenzt, Begnadigung nur mit Gegenzeichnung', okCourt and lateOk and judgeLimited and pardonSign)
local gang = Presets.tpl_gang
local gOk = true
for _, g in ipairs(gang.grades) do
    for c, p in pairs(g.caps) do
        local meta = Capabilities[c]
        if meta and (meta.category == 'law' or meta.category == 'justice' or meta.category == 'government') then gOk = false end
        if (c == 'crime.rob_store' or c == 'crime.rob_bank' or c == 'gang.turf_war' or c == 'launder.operate') and not (p.max_uses and p.max_uses.count) then gOk = false end
        if (c == 'launder.operate' or c == 'gang.collect_protection') and not p.max_amount then gOk = false end
    end
end
Check('Preset Bande: keine Gesetzes-/Justiz-Rechte, Quoten und Betragsgrenzen fuer Taten', gOk)
local rules = {}
for _, r in ipairs(PresetActivityRules or {}) do rules[r.key] = true end
Check('Rivalitaetsquoten fuer Laden, Bank, Revierkrieg, Schmuggel', rules.store_robbery and rules.bank_robbery and rules.turf_war and rules.smuggling_run)
local aliasKinds = AC.Notoriety.Kinds
Check('Ruchlosigkeit: alle von Teil 5 gemeldeten Taten bekannt', aliasKinds.store_robbery and aliasKinds.bank_robbery and aliasKinds.protection
    and aliasKinds.laundering and aliasKinds.smuggling and true or false)
Config = nil
