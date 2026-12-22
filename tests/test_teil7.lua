-- Tests Teil 7: reine Logik der Module rm_railroad, rm_postal_stagecoach, rm_steamboats, rm_convoys, rm_cartography,
-- Routensuche der Bridge (RM.Routes), Konfiguration (Items, Capabilities, Presets) und Sicherheitsmuster im Quelltext.
SetTestResource('rm_teil7')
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
local function missingItems(list)
    local miss = {}
    for _, it in ipairs(list) do if not hasItem(it) then miss[#miss + 1] = tostring(it) end end
    return miss
end
local now = 1700000000

---------------------------------------------------------------------------
-- Bridge: Routensuche (RM.Routes)
---------------------------------------------------------------------------
local RC, RL = load('rm_railroad', 'RailLogic')
local g = RL.BuildGraph(RC.Lines)
local r1 = RL.Route(g, 'rhodes', 'annesburg')
Check('Routen: kuerzester Weg ueber Umstieg (Rhodes -> Annesburg)', r1 ~= nil and table.concat(r1.stations, '>') == 'rhodes>saint_denis>emerald>annesburg'
    and r1.minutes == 27 and table.concat(r1.lines, ',') == 'heartlands,northern' and #r1.legs == 3)
local r2 = RL.Route(g, 'armadillo', 'saint_denis')
Check('Routen: lange Strecke ueber drei Linien', r2 ~= nil and r2.minutes == 69 and #r2.lines == 3)
Check('Routen: gleicher Halt / unbekannter Halt ergibt keine Route', RL.Route(g, 'rhodes', 'rhodes') == nil and RL.Route(g, 'rhodes', 'nirgendwo') == nil
    and RM.Routes.Find(nil, 'a', 'b') == nil)
local g2 = RM.Routes.Build({ { id = 'slow', stops = { 'a', 'b' }, minutes = { 10 } }, { id = 'fast', stops = { 'a', 'b' }, minutes = { 4 } },
    { id = 'bad', stops = { 'b', 'c' }, minutes = { 0 } } }, 'stops')
Check('Routen: schnellere Linie gewinnt, Strecken ohne Fahrzeit werden ignoriert', g2.a.b.minutes == 4 and g2.a.b.line == 'fast' and g2.c == nil)

---------------------------------------------------------------------------
-- rm_railroad
---------------------------------------------------------------------------
local second = RL.ClassOf(RC.Fares.Classes, 'second')
Check('Bahn: Fahrpreis nach Minuten und Klasse, Mindestpreis', RL.Fare(27, second.factor, RC.Fares) == 1512 and RL.Fare(1, 1.0, RC.Fares) == RC.Fares.Minimum
    and RL.ClassOf(RC.Fares.Classes, 'luxus') == nil)
Check('Bahn: Reisedauer begrenzt', RL.TravelSeconds(27, RC.Travel) == 68 and RL.TravelSeconds(0, RC.Travel) == RC.Travel.MinSeconds and RL.TravelSeconds(500, RC.Travel) == RC.Travel.MaxSeconds)
Check('Bahn: Frachtgebuehr je angefangenem kg, Express teurer', RL.FreightFee(12500, 27, true, RC.Freight) == 1469 and RL.FreightFee(1, 0, false, RC.Freight) == RC.Freight.BaseFee + RC.Freight.PerKg
    and RL.FreightFee(-50, 0, false, RC.Freight) == RC.Freight.BaseFee)
Check('Bahn: Linienzug braucht mindestens eine Minute', RL.NpcEta(now, 0, RC.Freight) == now + 60 and RL.NpcEta(now, 10, RC.Freight) == now + 900)
local c1, b1 = RL.Split(1000, RC.Revenue.CityShare)
local c2, b2 = RL.Split(-5, 2)
Check('Bahn: Einnahmen-Aufteilung ohne Rundungsverlust', c1 == 100 and b1 == 900 and c2 == 0 and b2 == 0)
Check('Bahn: Direktverbindung nur auf derselben Linie', RL.OnLine(RC.Lines[1], 'valentine', 'rhodes') and not RL.OnLine(RC.Lines[1], 'valentine', 'annesburg')
    and not RL.OnLine(RC.Lines[1], 'rhodes', 'rhodes'))
local closures = { northern = { ['until'] = now + 60 }, western = { ['until'] = now - 1 } }
Check('Bahn: Streckensperre greift nur bis Ablauf', RL.RouteClosed(r1, closures, now) == 'northern' and not RL.Closed(closures, 'western', now)
    and RL.RouteClosed({ lines = { 'western' } }, closures, now) == nil)
local steps = RC.Trains.SpeedSteps
Check('Bahn: Fahrstufen bleiben im Bereich', RL.StepSpeed(steps, steps[1], -1) == steps[1] and RL.StepSpeed(steps, steps[#steps], 1) == steps[#steps]
    and RL.StepSpeed(steps, steps[1], 1) == steps[2])
local stationIds = {}
for _, s in ipairs(RC.Stations) do stationIds[s.id] = true end
local lineMiss = {}
for _, ln in ipairs(RC.Lines) do
    if #ln.minutes ~= #ln.stations - 1 then lineMiss[#lineMiss + 1] = ln.id .. ':minutes' end
    for _, s in ipairs(ln.stations) do if not stationIds[s] then lineMiss[#lineMiss + 1] = ln.id .. ':' .. s end end
end
Check('Bahn: Linien nennen nur bekannte Bahnhoefe, Fahrzeit je Abschnitt', #lineMiss == 0, table.concat(lineMiss, ', '))
local railItems = { RC.Items.Ticket, RC.Items.Waybill }
for _, it in ipairs(RC.Items.RobTools) do railItems[#railItems + 1] = it end
Check('Bahn: Gegenstaende vorhanden', #missingItems(railItems) == 0, table.concat(missingItems(railItems), ', '))
local freightSrv = src('rm_railroad', 'server/freight.lua')
local trainSrv = src('rm_railroad', 'server/trains.lua')
Check('Bahn: Abholen atomar (bedingtes UPDATE) mit Ruckbuchung', has(freightSrv, "WHERE id = ? AND status = 'arrived' AND to_station = ?")
    and has(freightSrv, "WHERE id = ? AND status = 'collected'"))
Check('Bahn: Raub nur einmal je Sendung und Zug (bedingtes UPDATE)', has(freightSrv, "AND status = 'loaded' AND train_net = ?"))
Check('Bahn: Rivalitaetsquote mit Zahl der Beteiligten statt Tabelle', has(freightSrv, "CheckActivityRule', true, RB.Rule, math.max(1, crew)")
    and not freightSrv:find('CheckActivityRule[^\n]*{%s*src%s*}'))
Check('Bahn: Geschwindigkeit serverseitig ueber RM.EntitySpeed (kein GetEntitySpeed auf dem Server)', has(freightSrv, 'RM.EntitySpeed(')
    and not freightSrv:find('[^.]GetEntitySpeed%(') and not trainSrv:find('[^.]GetEntitySpeed%('))
Check('Bahn: Zuege nur mit Spawn-Token und Besitzerpruefung', has(trainSrv, 'RM.Crypto.Token()') and has(trainSrv, 'NetworkGetEntityOwner(ent) ~= src'))

---------------------------------------------------------------------------
-- rm_postal_stagecoach
---------------------------------------------------------------------------
local PC, PL = load('rm_postal_stagecoach', 'PostLogic')
Check('Post: Postfachnummer normalisiert', PL.ParseBox('val 104') == 'VAL-104' and PL.ParseBox(' std-1234 ') == 'STD-1234' and PL.ParseBox('VAL104') == 'VAL-104'
    and PL.ParseBox('VA-104') == nil and PL.ParseBox('VAL-10') == nil and PL.ParseBox(12) == nil and PL.BoxCode('RHO', 7) == 'RHO-007')
local dirty = 'Hallo\r\n<script>x</script>\n\n\n\nGruss\1'
Check('Post: Brieftext ohne Steuerzeichen und spitze Klammern, Leerzeilen begrenzt', PL.CleanText(dirty, 200) == 'Hallo\nscriptx/script\n\nGruss'
    and #PL.CleanText(('a'):rep(50), 10) == 10 and PL.CleanText(nil) == '')
Check('Post: Betreffzeile einzeilig', PL.CleanLine('  Gruss\naus <Rhodes>  ', 60) == 'Gruss aus Rhodes' and PL.CleanLine({}) == '')
Check('Post: Telegramm nach Woertern mit Mindestpreis', PL.Words('  drei  kurze Worte ') == 3 and PL.TelegramPrice('ein Wort', PC.Telegrams) == PC.Telegrams.Minimum
    and PL.TelegramPrice(('w '):rep(20), PC.Telegrams) == 20 * PC.Telegrams.PerWord)
Check('Post: Paketgebuehr je angefangenem kg', PL.ParcelFee(1500, 10, PC.Parcels) == PC.Parcels.BaseFee + 2 * PC.Parcels.PerKg + 10 * PC.Parcels.PerMinute)
Check('Post: Laufzeit - selbes Amt sofort, sonst mindestens eine Minute', PL.MailEta(now, 0, 1) == now and PL.MailEta(now, 0.2, 1) == now
    and PL.MailEta(now, 1, 0.1) == now + 60 and PL.MailEta(now, 10, 1) == now + 600)
local seq = 0
local key = PL.Key(function(a, b) seq = seq + 1 return ((seq * 7) % b) + a end)
Check('Post: Brief-Schluessel 10 Zeichen ohne Verwechsler', #key == 10 and not key:find('[^a-z2-9]') and not key:find('[lo01]'))
Check('Post: Kutschfahrt mit Mindestpreis', PL.Fare(2, PC.Fares) == PC.Fares.Minimum and PL.Fare(10, PC.Fares) == 10 * PC.Fares.PerMinute)
Check('Post: Boten-Praemien kleiner als das Porto (kein Geld aus dem Nichts)', PC.Postman.Bonus < PC.Letters.Postage and PC.Coach.Bonus < PC.Letters.Postage
    and PC.Telegrams.OperatorBonus < PC.Telegrams.Minimum)
local offIds, codes, dupCode = {}, {}, false
for _, o in ipairs(PC.Offices) do
    offIds[o.id] = true
    if codes[o.code] or not o.code:match('^[A-Z][A-Z][A-Z]$') then dupCode = true end
    codes[o.code] = true
end
local routeMiss = {}
for _, rt in ipairs(PC.Routes) do
    if #rt.minutes ~= #rt.offices - 1 then routeMiss[#routeMiss + 1] = rt.id .. ':minutes' end
    for _, o in ipairs(rt.offices) do if not offIds[o] then routeMiss[#routeMiss + 1] = rt.id .. ':' .. o end end
end
Check('Post: Aemter mit eindeutigem Kuerzel, Routen nur ueber bekannte Aemter', not dupCode and #routeMiss == 0, table.concat(routeMiss, ', '))
local pg = RM.Routes.Build(PC.Routes, 'offices')
local unreachable = {}
for i = 2, #PC.Offices do
    if not RM.Routes.Find(pg, PC.Offices[1].id, PC.Offices[i].id) then unreachable[#unreachable + 1] = PC.Offices[i].id end
end
Check('Post: alle Aemter ueber Kutschrouten erreichbar', #unreachable == 0, table.concat(unreachable, ', '))
local postItems = { PC.Items.Letter, PC.Items.Telegram, PC.Items.Ticket, PC.Items.Paper }
Check('Post: Gegenstaende vorhanden', #missingItems(postItems) == 0, table.concat(missingItems(postItems), ', '))
local postMain = src('rm_postal_stagecoach', 'server/main.lua')
local postDel = src('rm_postal_stagecoach', 'server/delivery.lua')
Check('Post: Uebergabe erst nach bedingtem Statuswechsel (Anti-Dupe), Ruckbuchung', has(postMain, 'WHERE id = ? AND status = ?') and has(postMain, 'function P.HandOver'))
Check('Post: Telegramm-Abfangen nur mit Gegenzeichnung (Handler per AddEventHandler)', has(postDel, "AddEventHandler(RES .. ':interceptSignoff'")
    and has(postDel, "why ~= 'signoff_required'") and has(postDel, "RequestSignoff'"))
Check('Post: Postbote nur fuer passenden Empfaenger', has(postDel, "WHERE id = ? AND status = 'ready'") and has(postDel, 'to_cid'))

---------------------------------------------------------------------------
-- rm_steamboats
---------------------------------------------------------------------------
local BC, BL = load('rm_steamboats', 'BoatLogic')
local cabin = BL.ClassOf(BC.Fares.Classes, 'cabin')
Check('Dampfer: Fahrpreis mit Klasse und Mindestpreis', BL.Fare(10, 1.0, BC.Fares) == 300 and BL.Fare(1, cabin.factor, BC.Fares) == math.floor(BC.Fares.Minimum * cabin.factor + 0.5))
Check('Dampfer: Zollsatz begrenzt', BL.DutyRate(99, BC.Harbor.Duty) == BC.Harbor.Duty.Max and BL.DutyRate(-3, BC.Harbor.Duty) == BC.Harbor.Duty.Min)
local base, duty, total = BL.ImportCost(900, 3, 8)
Check('Dampfer: Einfuhr = Ware + Zoll', base == 2700 and duty == 216 and total == 2916 and select(3, BL.ImportCost(900, -2, 8)) == 0)
local gross, levy, pay = BL.ExportPayout(140, 10, 8, 0.5)
Check('Dampfer: Ausfuhr = Erloes - Abgabe', gross == 1400 and levy == 56 and pay == 1344)
Check('Dampfer: Besuchspreis in der Spanne', BL.VisitPrice(1000, 0.15, 0) == 850 and BL.VisitPrice(1000, 0.15, 1) == 1150 and BL.VisitPrice(1000, 5, 1) == 1900
    and BL.VisitPrice(0, 0.1, 0.5) == 1)
Check('Dampfer: Menge durch Bestand, Charakter- und Tagesgrenze begrenzt', BL.AllowedQty(10, 4, 20, 100, nil) == 4 and BL.AllowedQty(10, 10, 3, 100, nil) == 3
    and BL.AllowedQty(10, 10, 10, 300, 1000) == 3 and BL.AllowedQty(-1, 10, 10, 1, nil) == 0)
Check('Dampfer: Schiffsfolge rundum', BL.NextIndex(1, 3) == 2 and BL.NextIndex(3, 3) == 1 and BL.NextIndex(0, 3) == 1 and BL.NextIndex(1, 0) == nil)
local sc, sk, sl = BL.Split3(1000, 0.1, 0.4)
local tc, tk, tl = BL.Split3(1000, 0.8, 0.8)
Check('Dampfer: Fahrgeld-Aufteilung Stadt/Kapitaen/Reederei ohne Ueberzahlung', sc == 100 and sk == 400 and sl == 500 and tc + tk + tl == 1000 and tl == 0)
local impMin, expMax, harborItems = {}, {}, {}
for _, ship in ipairs(BC.Harbor.Ships) do
    for _, i in ipairs(ship.imports) do
        harborItems[#harborItems + 1] = i.item
        impMin[i.item] = math.min(impMin[i.item] or math.huge, i.price)
    end
    for _, e in ipairs(ship.exports) do
        harborItems[#harborItems + 1] = e.item
        expMax[e.item] = math.max(expMax[e.item] or 0, e.price)
    end
end
local loop = {}
for it, p in pairs(impMin) do
    if expMax[it] and p * (1 - BC.Harbor.PriceSpread) <= expMax[it] * (1 + BC.Harbor.PriceSpread) then loop[#loop + 1] = it end
end
Check('Dampfer: keine Kauf-Verkauf-Schleife zwischen Schiffen', #loop == 0, table.concat(loop, ', '))
harborItems[#harborItems + 1] = BC.Items.Ticket
Check('Dampfer: Gegenstaende vorhanden', #missingItems(harborItems) == 0, table.concat(missingItems(harborItems), ', '))
local pierIds = {}
for _, p in ipairs(BC.Piers) do pierIds[p.id] = true end
local bl = {}
for _, ln in ipairs(BC.Lines) do for _, p in ipairs(ln.piers) do if not pierIds[p] then bl[#bl + 1] = ln.id .. ':' .. p end end end
Check('Dampfer: Linien nur ueber bekannte Anleger', #bl == 0, table.concat(bl, ', '))
local boatSrv = src('rm_steamboats', 'server/boats.lua')
local harborSrv = src('rm_steamboats', 'server/harbor.lua')
Check('Dampfer: Boote nur mit Spawn-Token, Fahrzeugtyp, Besitzer und Modell', has(boatSrv, 'RM.Crypto.Token()') and has(boatSrv, 'GetEntityType(ent) ~= 2')
    and has(boatSrv, 'NetworkGetEntityOwner(ent) ~= src') and has(boatSrv, 'GetEntityModel(ent)'))
Check('Dampfer: Hafenhandel unter Sperre, Zoll nur mit Hafenrecht', has(harborSrv, 'RM.WithLock(') and has(harborSrv, 'C.Caps.Port'))
Check('Dampfer: Fahrgeld beim Kapitaen nur mit Zustimmung', has(src('rm_steamboats', 'server/main.lua'), "RM.AskClient(") and has(boatSrv, 'B.Ask('))

---------------------------------------------------------------------------
-- rm_convoys
---------------------------------------------------------------------------
local CC, CL = load('rm_convoys', 'ConvoyLogic')
Check('Treck: Ladung je Wagenmodell, sonst Standard', CL.Capacity('wagon05x', CC.Capacity) == 8 and CL.Capacity('unbekannt', CC.Capacity) == CC.Capacity.Default
    and CL.Capacity(nil, nil) == 4)
local cen = CL.Centroid({ { x = 0, y = 0, z = 0 }, { x = 10, y = 20, z = 4 } })
Check('Treck: Mittelpunkt', cen.x == 5 and cen.y == 10 and cen.z == 2 and CL.Centroid({}) == nil)
local wps = { { x = 0, y = 0, z = 0 }, { x = 100, y = 0, z = 0 } }
Check('Treck: Wegpunkte nur im Radius weiterzaehlen', CL.Advance(1, wps, { x = 10, y = 0, z = 0 }, 60) == 2 and CL.Advance(2, wps, { x = 10, y = 0, z = 0 }, 60) == 2
    and CL.Advance(0, wps, { x = 0, y = 0, z = 0 }, 1) == 2 and CL.Advance(3, wps, { x = 0, y = 0, z = 0 }, 60) == 3)
local w = { axle = 3, storm = 2, ford = 2, ambush = 2, off = 0 }
Check('Treck: Ereigniswahl deterministisch nach Gewicht', CL.PickEvent(w, 0) == 'ambush' and CL.PickEvent(w, 0.99) == 'storm' and CL.PickEvent({ off = 0 }, 0.5) == nil)
local cfgPay = { RiderShare = 0.25, LeaderBonus = 500, LeaderPerWagon = 100, CompanyShare = 0.15, MinEscortRatio = 0.5 }
local pays, company, pool = CL.PayPlan({ wagons = { { cid = 'w1', crates = 6 }, { cid = 'w2', crates = 0 } }, riders = { { cid = 'r1', ticks = 9 }, { cid = 'r2', ticks = 3 } },
    totalTicks = 10, leaderCid = 'L', perCrate = 300 }, cfgPay)
local byKind = {}
for _, p in ipairs(pays) do byKind[p.kind .. ':' .. p.cid] = p.amount end
Check('Treck: Lohn je angekommener Kiste, Begleiter nur bei genug Anwesenheit', pool == 1800 and byKind['wagon:w1'] == 1800 and byKind['wagon:w2'] == nil
    and byKind['rider:r1'] == 450 and byKind['rider:r2'] == nil and byKind['leader:L'] == 600 and company == 270)
local pays2 = CL.PayPlan({ wagons = { { cid = 'w1', crates = 0 } }, riders = {}, totalTicks = 0, leaderCid = 'L', perCrate = 300 }, cfgPay)
local pays3 = CL.PayPlan({ wagons = { { cid = 'w1', crates = 2 } }, riders = {}, totalTicks = 5, leaderCid = 'L', leaderPresent = false, perCrate = 300 }, cfgPay)
Check('Treck: kein Fuehrerbonus ohne Ankunft oder ohne Anwesenheit', #pays2 == 0 and #pays3 == 1 and pays3[1].kind == 'wagon')
Check('Treck: Tagesgrenze', CL.CapAmount(5000, 48000, 50000) == 2000 and CL.CapAmount(5000, 60000, 50000) == 0 and CL.CapAmount(-1, 0, 100) == 0)
Check('Treck: Ereignisabstand in der Spanne', CL.NextEventIn(3, 6, 0) == 180 and CL.NextEventIn(3, 6, 1) == 360 and CL.NextEventIn(6, 3, 0.5) == 360)
local minCrate = math.huge
local convOffices = {}
for _, o in ipairs(CC.Offices) do convOffices[o.id] = true end
local routeBad = {}
for _, rt in ipairs(CC.Routes) do
    minCrate = math.min(minCrate, rt.perCrate)
    if not convOffices[rt.from] or not convOffices[rt.to] or rt.from == rt.to then routeBad[#routeBad + 1] = rt.id end
    if #rt.waypoints < 1 then routeBad[#routeBad + 1] = rt.id .. ':waypoints' end
end
Check('Treck: Routen zwischen bekannten Bueros mit Wegpunkten', #routeBad == 0, table.concat(routeBad, ', '))
Check('Treck: Hehlerpreis unter dem Kistenlohn (eigenen Treck ausrauben lohnt nicht)', CC.Fence.Price < minCrate)
Check('Treck: Gegenstaende vorhanden', #missingItems({ CC.Items.Cargo, CC.Items.Wheel }) == 0)
local convMain = src('rm_convoys', 'server/main.lua')
local convEv = src('rm_convoys', 'server/events.lua')
Check('Treck: nur eigener Wagen aus dem Stall auf dem Kutschbock', has(convMain, "GetWagonByNet") and has(convMain, 'not_own_wagon') and has(convMain, 'not_driver'))
Check('Treck: Ueberfall einmal je Wagen, nur bei Stillstand, Quote mit Zahl der Beteiligten', has(convEv, 'c.raided[netId]') and has(convEv, 'RM.EntitySpeed(ent) > RD.StopSpeed')
    and has(convEv, "CheckActivityRule', true, RD.Rule, math.max(1, crew)"))
Check('Treck: Beute gekennzeichnet, Hehler unter Sperre mit Tagesgrenze', has(convEv, 'stolen = true') and has(convEv, "RM.WithLock('convoy_fence:'") and has(convEv, 'daily_cap'))
Check('Treck: Lohn erst am Ziel (Finish nur aus dem Takt fuer fahrende Trecks)', has(convMain, "if c.status == 'moving' then") and has(convMain, 'function T.Finish(c)'))

---------------------------------------------------------------------------
-- rm_cartography
---------------------------------------------------------------------------
local KC, KL = load('rm_cartography', 'CartoLogic')
local G = KC.Grid
local cols, rows, total = KL.Dims(G)
Check('Karte: Rastergroesse', cols == 50 and rows == 35 and total == 1750)
Check('Karte: Zellindex mit Raendern', KL.CellIndex(G.MinX, G.MinY, G) == 0 and KL.CellIndex(G.MaxX - 0.1, G.MaxY - 0.1, G) == total - 1
    and KL.CellIndex(G.MaxX, 0, G) == nil and KL.CellIndex(0, G.MinY - 1, G) == nil and KL.CellIndex('x', 0, G) == nil)
local cx, cy = KL.CellCenter(0, G)
Check('Karte: Zellmitte', cx == G.MinX + G.Cell / 2 and cy == G.MinY + G.Cell / 2)
Check('Karte: Nachbarn am Rand', #KL.Neighbours(0, G) == 2 and #KL.Neighbours(cols + 1, G) == 4 and #KL.Neighbours(total - 1, G) == 2)
local bits = KL.NewBits(total)
local first = KL.Set(bits, 745)
local again = KL.Set(bits, 745)
KL.Set(bits, 0)
KL.Set(bits, total - 1)
Check('Karte: Bitfeld setzt jede Zelle nur einmal', first and not again and KL.Get(bits, 745) and not KL.Get(bits, 744) and KL.Count(bits) == 3
    and not KL.Set(bits, total + 100))
local hex = KL.Encode(bits)
local back = KL.Decode(hex, total)
Check('Karte: Hex-Kodierung verlustfrei', #hex == math.ceil(total / 8) * 2 and KL.Count(back) == 3 and KL.Get(back, total - 1))
Check('Karte: kaputte Daten ergeben ein leeres Feld', KL.Count(KL.Decode('zz', total)) == 0 and KL.Count(KL.Decode(hex .. '00', total)) == 0 and KL.Count(KL.Decode(nil, total)) == 0)
Check('Karte: Zaehlen ueber Zellliste', KL.Count(bits, { 0, 1, 745 }) == 2)
local bridgeEnv = setmetatable({}, { __index = _G })
assert(loadfile('resources/[rm]/rm_core_bridge/config.lua', 't', bridgeEnv))()
local regions = bridgeEnv.Config.Regions
local rc = KL.RegionCells(G, function(x, y) return RM.GetRegionAt({ x = x, y = y }, regions) end)
local covered = 0
for _, list in pairs(rc) do covered = covered + #list end
Check('Karte: jede Zelle genau einer Region (ohne Guarma)', covered == total and rc.guarma == nil and rc.new_austin and rc.lemoyne and rc.ambarino)
Check('Karte: Prozent und Meilensteine', KL.Percent(7, 30) == 23 and KL.Percent(1, 0) == 0
    and #KL.NewMilestones(26, KC.Rewards.Milestones, { [10] = true }) == 1 and #KL.NewMilestones(5, KC.Rewards.Milestones, nil) == 0)
local ids, idBad, seenId = {}, {}, {}
for _, lm in ipairs(KC.Landmarks) do
    ids[#ids + 1] = lm.id
    if seenId[lm.id] or #lm.id > 32 or not lm.id:match('^[%w_]+$') then idBad[#idBad + 1] = lm.id end
    if not KL.CellIndex(lm.coords.x, lm.coords.y, G) then idBad[#idBad + 1] = lm.id .. ':outside' end
    seenId[lm.id] = true
end
Check('Karte: Landmarken eindeutig, im Raster, Kennung passt in die Datenbank', #idBad == 0, table.concat(idBad, ', '))
local packed = KL.PackIds(ids, KC.Draw.MaxLandmarksOnMap)
Check('Karte: Landmarkenliste passt in ein Dokumentfeld', #packed <= 250 and #KL.UnpackIds(packed) <= KC.Draw.MaxLandmarksOnMap
    and KL.PackIds({ 'a', 'b c', 'd' }, 5) == 'a,d' and #KL.UnpackIds('a,,b,x y,') == 2)
local msOk = true
for i = 2, #KC.Rewards.Milestones do if KC.Rewards.Milestones[i].pct <= KC.Rewards.Milestones[i - 1].pct then msOk = false end end
Check('Karte: Meilensteine aufsteigend, Zeichnen setzt Abdeckung voraus', msOk and KC.Draw.MinCoverage > 0)
Check('Karte: Gegenstaende vorhanden', #missingItems({ KC.Items.Map, KC.Items.Paper, KC.Items.Ink, KC.Items.Quill, KC.Items.Compass }) == 0)
local cartoSrv = src('rm_cartography', 'server/main.lua')
local cartoCl = src('rm_cartography', 'client/main.lua')
Check('Karte: Server liest die Position selbst, Client meldet keine Koordinaten', has(cartoSrv, 'local pos = RM.GetCoords(src)') and not has(cartoSrv, 'RegisterNetEvent')
    and not has(cartoCl, 'TriggerServerEvent'))
Check('Karte: Reisen und Teleport zaehlen nicht', has(cartoSrv, 'RM.Travel.IsTraveling(src)') and has(cartoSrv, 'C.Scan.MaxJumpMeters'))
Check('Karte: Praemien einmalig (bedingtes UPDATE) und aus der Staatskasse', has(cartoSrv, 'AND rewarded = 0') and has(cartoSrv, "RemoveCityTreasury'")
    and has(cartoSrv, 'INSERT INTO rm_carto_first'))
Check('Karte: gefaelschte Karten lehren nichts', has(cartoSrv, "entry.status == 'forged'") and has(cartoSrv, "entry.status ~= 'valid'"))

---------------------------------------------------------------------------
-- Job-Creator: Capabilities, Presets, Regeln
---------------------------------------------------------------------------
Capabilities = nil
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local capMiss = {}
for _, cfg in ipairs({ RC.Caps, PC.Caps, BC.Caps, CC.Caps }) do
    for _, c in pairs(cfg) do if not Capabilities[c] then capMiss[#capMiss + 1] = c end end
end
Check('Capabilities aller Teil-7-Module bekannt', #capMiss == 0, table.concat(capMiss, ', '))
local late = {}
for _, k in ipairs(PresetLateSeed or {}) do late[k] = true end
local presetMiss = {}
for _, k in ipairs({ 'railroad', 'postal', 'steamboat_line', 'trail_company' }) do
    if not Presets[k] or not late[k] then presetMiss[#presetMiss + 1] = k end
end
Check('Presets Bahn, Post, Reederei, Treck-Gesellschaft bekannt und spaet nachgetragen', #presetMiss == 0, table.concat(presetMiss, ', '))
local presetCapMiss = {}
for _, k in ipairs({ 'railroad', 'postal', 'steamboat_line', 'trail_company' }) do
    for _, gr in ipairs(Presets[k] and Presets[k].grades or {}) do
        for c in pairs(gr.caps or {}) do if not Capabilities[c] then presetCapMiss[#presetCapMiss + 1] = k .. ':' .. c end end
    end
end
Check('Teil-7-Presets nutzen nur bekannte Capabilities', #presetCapMiss == 0, table.concat(presetCapMiss, ', '))
local interceptSign = false
for _, gr in ipairs(Presets.telegraph.grades) do
    local p = gr.caps['telegraph.intercept']
    if p and p.signoff and p.signoff_job == 'marshal' then interceptSign = true end
end
Check('Preset Telegraf: Abfangen nur mit Gegenzeichnung des Marshals', interceptSign)
local raid, lateRaid = nil, false
for _, r in ipairs(PresetActivityRules or {}) do if r.key == 'convoy_raid' then raid = r end end
for _, k in ipairs(PresetLateRules or {}) do if k == 'convoy_raid' then lateRaid = true end end
Check('Rivalitaetsquote Wagenzug-Ueberfall (Gesetz im Dienst), spaet nachgetragen', raid ~= nil and raid.requiredValue == 'law' and (raid.minOnDuty or 0) >= 1 and lateRaid
    and raid.key == CC.Raid.Rule)

---------------------------------------------------------------------------
-- Bridge 1.5 und Querschnitt
---------------------------------------------------------------------------
local libSrv = readAll('resources/[rm]/rm_core_bridge/lib/server.lua')
local bMaj, bMin = readAll('resources/[rm]/rm_core_bridge/fxmanifest.lua'):match("version '(%d+)%.(%d+)")
Check('Bridge ab 1.5: Fracht, Reisen, Geschwindigkeit', bMaj ~= nil and (tonumber(bMaj) > 1 or tonumber(bMin) >= 5) and has(libSrv, 'function RM.Cargo.Take(')
    and has(libSrv, 'function RM.Travel.Start(') and has(libSrv, 'function RM.EntitySpeed(ent)'))
Check('Bridge: Fracht nimmt kein Geld und keine Behaelter', has(libSrv, 'function RM.Cargo.Allowed('))
Check('Stall: Wagen ueber Netz-ID abfragbar', has(src('rm_stables', 'server/api.lua'), "exports('GetWagonByNet'"))
Check('Einbruch: Quote mit Zahl der Beteiligten', has(src('rm_housing', 'server/access.lua'), "'burglary', math.max(1, crew)"))

local mods = { 'rm_railroad', 'rm_postal_stagecoach', 'rm_steamboats', 'rm_convoys', 'rm_cartography' }
local manOk, sqlOk, headOk, asciiBad, speedBad = {}, {}, {}, {}, {}
for _, m in ipairs(mods) do
    local man = src(m, 'fxmanifest.lua')
    if not (has(man, "lua54 'yes'") and has(man, "game 'rdr3'") and has(man, "'@rm_core_bridge/lib/server.lua'") and has(man, "'@oxmysql/lib/MySQL.lua'")) then manOk[#manOk + 1] = m end
    for f in io.popen(('ls "resources/[rm]/%s/sql"'):format(m)):lines() do
        local s = src(m, 'sql/' .. f)
        local creates = select(2, s:gsub('CREATE TABLE ', ''))
        local safe = select(2, s:gsub('CREATE TABLE IF NOT EXISTS', ''))
        if creates ~= safe or s:find('DROP TABLE', 1, true) then sqlOk[#sqlOk + 1] = m .. '/' .. f end
    end
    if not has(src(m, 'shared/logic.lua'), 'tests/test_teil7.lua') then headOk[#headOk + 1] = m end
    for f in io.popen(('find "resources/[rm]/%s" -name "*.lua"'):format(m)):lines() do
        local t = readAll(f)
        if t:find('[\128-\255]') then asciiBad[#asciiBad + 1] = f:gsub('^resources/%[rm%]/', '') end
        if f:find('/server/') and t:find('[^.%w]GetEntitySpeed%(') then speedBad[#speedBad + 1] = f:gsub('^resources/%[rm%]/', '') end
    end
end
Check('Teil 7: Manifeste (RedM, Lua 5.4, Bridge, oxmysql)', #manOk == 0, table.concat(manOk, ', '))
Check('Teil 7: Migrationen nur CREATE TABLE IF NOT EXISTS, kein DROP', #sqlOk == 0, table.concat(sqlOk, ', '))
Check('Teil 7: Logik-Dateien verweisen auf die Tests', #headOk == 0, table.concat(headOk, ', '))
Check('Teil 7: Lua-Quelltext nur ASCII (Umlaute umschrieben)', #asciiBad == 0, table.concat(asciiBad, ', '))
Check('Teil 7: kein GetEntitySpeed im Servercode', #speedBad == 0, table.concat(speedBad, ', '))
Config = nil
