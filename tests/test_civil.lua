-- Tests: rm_civil_licenses/shared/logic.lua (Scheine, Pruefungen, Verleih, Imkerei, Beete, Beute, Kappen, Sammler, Botengaenge)
-- und Konfiguration (Items, Pruefungsfragen, Verweise, Presets)
SetTestResource('rm_civil_licenses')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_civil_licenses/config.lua')
dofile('resources/[rm]/rm_civil_licenses/shared/logic.lua')
local CL = CivilLogic
local C = Config
local DAY, HOUR = 86400, 3600
local now = 1700000000

-- Deterministischer Zufall: rand(n) -> immer n (Shuffle = Identitaet bis auf Tausch mit sich selbst)
local function randMax(n) return n end
local function randOne() return 1 end

---------------------------------------------------------------------------
-- Scheine
---------------------------------------------------------------------------
Check('Schein: kein Eintrag', CL.LicenseState(nil, now) == 'none')
Check('Schein: gueltig', CL.LicenseState({ status = 'active', valid_until = now + 10 }, now) == 'valid')
Check('Schein: abgelaufen', CL.LicenseState({ status = 'active', valid_until = now }, now) == 'expired')
Check('Schein: ersetzt bleibt ersetzt', CL.LicenseState({ status = 'replaced', valid_until = now + DAY }, now) == 'replaced')
Check('Schein: widerrufen bleibt widerrufen', CL.LicenseState({ status = 'revoked', valid_until = now + DAY }, now) == 'revoked')
Check('Verlaengern: zu frueh', CL.CanRenew(now + 30 * DAY, now, 7) == false)
Check('Verlaengern: im Fenster', CL.CanRenew(now + 6 * DAY, now, 7) == true)
Check('Verlaengern: abgelaufen', CL.CanRenew(now - 1, now, 7) == true)
Check('Verlaengern: ab Ablauf, nicht ab heute', CL.RenewedUntil(now + 2 * DAY, now, 28) == now + 30 * DAY)
Check('Verlaengern: abgelaufen -> ab heute', CL.RenewedUntil(now - 5 * DAY, now, 28) == now + 28 * DAY)
Check('Gebuehr: halbe Gebuehr', CL.RenewFee(1500, 0.5) == 750)
Check('Gebuehr: nie negativ', CL.RenewFee(-100, 0.5) == 0)
local okR, miss = CL.RequirementsMet({ requires = { 'id' } }, function() return false end)
Check('Voraussetzung: fehlt', okR == false and miss == 'id')
Check('Voraussetzung: erfuellt', CL.RequirementsMet({ requires = { 'id' } }, function() return true end) == true)
Check('Voraussetzung: keine', CL.RequirementsMet({}, function() return false end) == true)

---------------------------------------------------------------------------
-- Pruefung: Server mischt, Client sieht keine Loesung, Bewertung nach Originalindex
---------------------------------------------------------------------------
local quiz = { count = 3, pass = 2, questions = {
    { q = 'A', a = { 'a1', 'a2', 'a3' }, c = 2 }, { q = 'B', a = { 'b1', 'b2' }, c = 1 },
    { q = 'C', a = { 'c1', 'c2', 'c3' }, c = 3 }, { q = 'D', a = { 'd1', 'd2' }, c = 2 } } }
local seq = { 1, 2, 1, 1, 2, 1, 1, 1, 1, 1 }
local si = 0
local function randSeq(n) si = si + 1 return math.min(n, seq[(si - 1) % #seq + 1]) end
local session, public = CL.QuizBuild(quiz, randSeq)
Check('Quiz: Anzahl Fragen', #session.items == 3 and #public == 3)
local leak = false
for _, p in ipairs(public) do
    if p.c ~= nil or p.correct ~= nil then leak = true end
    for k in pairs(p) do if k ~= 'q' and k ~= 'a' then leak = true end end
end
Check('Quiz: keine Loesung im Client-Paket', not leak)
-- richtige Antworten aus der Sitzung ableiten (Position der Original-Loesung)
local right, wrong = {}, {}
for n, item in ipairs(session.items) do
    for pos, orig in ipairs(item.order) do
        if orig == quiz.questions[item.q].c then right[n] = pos else wrong[n] = wrong[n] or pos end
    end
    Check('Quiz: Antworttext passt zur Mischung ' .. n, public[n].a[1] == quiz.questions[item.q].a[item.order[1]])
end
Check('Quiz: alles richtig', CL.QuizGrade(quiz, session, right) == 3)
Check('Quiz: alles falsch', CL.QuizGrade(quiz, session, wrong) == 0)
Check('Quiz: Muell-Antworten', CL.QuizGrade(quiz, session, { 'x', 99, -1 }) == 0)
Check('Quiz: keine Tabelle', CL.QuizGrade(quiz, session, 'alles') == 0)
Check('Quiz: Bruchzahl zaehlt nicht', CL.QuizGrade(quiz, session, { right[1] + 0.5 }) == 0)
local s2 = CL.QuizBuild(quiz, randOne)
local dup = {}
local unique = true
for _, it in ipairs(s2.items) do if dup[it.q] then unique = false end dup[it.q] = true end
Check('Quiz: Fragen eindeutig', unique)

---------------------------------------------------------------------------
-- Verleih (Rental-Exploit)
---------------------------------------------------------------------------
local rod = C.Rentals.Items.rod
local rent, dep, total = CL.RentalCost(rod, 3)
Check('Miete: 3 Std.', rent == 300 and dep == rod.deposit and total == 300 + rod.deposit)
Check('Miete: 0 Std.', select(2, CL.RentalCost(rod, 0)) == 'invalid_hours')
Check('Miete: negativ', select(2, CL.RentalCost(rod, -2)) == 'invalid_hours')
Check('Miete: ueber Maximum', select(2, CL.RentalCost(rod, rod.maxHours + 1)) == 'invalid_hours')
Check('Miete: Bruchteil', select(2, CL.RentalCost(rod, 1.5)) == 'invalid_hours')
Check('Miete: Text', select(2, CL.RentalCost(rod, '2')) == 'invalid_hours')
Check('Verspaetung: puenktlich', CL.LateFee(rod, now, now, 10) == 0)
Check('Verspaetung: in Kulanz', CL.LateFee(rod, now, now + 9 * 60, 10) == 0)
local fee, hrs = CL.LateFee(rod, now, now + 10 * 60 + 1, 10)
Check('Verspaetung: angefangene Stunde', fee == rod.lateFee and hrs == 1)
Check('Verspaetung: 3 Std.', CL.LateFee(rod, now, now + 10 * 60 + 2 * HOUR + 5, 10) == 3 * rod.lateFee)
Check('Verspaetung: hoechstens Kaution', CL.LateFee(rod, now, now + 100 * HOUR, 10) == rod.deposit)
Check('Verfall: noch nicht', CL.RentalForfeited(now, now + 11 * HOUR, 12) == false)
Check('Verfall: nach 12 Std.', CL.RentalForfeited(now, now + 12 * HOUR, 12) == true)

---------------------------------------------------------------------------
-- Imkerei
---------------------------------------------------------------------------
local A = C.Apiary
Check('Imker: Frost = 0', CL.TempFactor(A, 0) == 0.0)
Check('Imker: mild', CL.TempFactor(A, 20) == 1.0)
Check('Imker: Hitze', CL.TempFactor(A, 35) == 0.6)
Check('Imker: Sommer/sonnig/gesund', math.abs(CL.HiveRate(A, 'summer', 20, 'SUNNY', 100) - A.BaseRatePerHour * 1.3) < 1e-9)
Check('Imker: Regen bremst', CL.HiveRate(A, 'summer', 20, 'RAIN', 100) < CL.HiveRate(A, 'summer', 20, 'SUNNY', 100))
Check('Imker: Winter fast nichts', CL.HiveRate(A, 'winter', 20, 'SUNNY', 100) <= A.BaseRatePerHour * 0.1 + 1e-9)
Check('Imker: krankes Volk = 0', CL.HiveRate(A, 'summer', 20, 'SUNNY', 0) == 0)
Check('Imker: Gesundheit > 100 gekappt', CL.HiveRate(A, 'summer', 20, 'SUNNY', 500) == CL.HiveRate(A, 'summer', 20, 'SUNNY', 100))
local st = CL.HiveAdvance(A, { stock = 0, health = 100, last = now }, now + 10 * HOUR, 0.5)
Check('Imker: 10 Std. Ertrag', math.abs(st.stock - 5) < 1e-9 and st.last == now + 10 * HOUR)
Check('Imker: Zustand sinkt', st.health < 100)
Check('Imker: Lager gedeckelt', CL.HiveAdvance(A, { stock = 0, health = 100, last = now }, now + 1000 * HOUR, 1).stock == A.MaxStock)
Check('Imker: Zeit rueckwaerts', CL.HiveAdvance(A, { stock = 3, health = 50, last = now }, now - HOUR, 1).stock == 3)
local honey, wax, rest = CL.HiveHarvest(A, 7.6)
Check('Imker: Ernte', honey == 7 and wax == 2 and math.abs(rest - 0.6) < 1e-9)
Check('Imker: Bruchteil bleibt', CL.HiveHarvest(A, 0.9) == 0)

---------------------------------------------------------------------------
-- Kraeuterbeet
---------------------------------------------------------------------------
local mint = C.HerbGarden.Plants.mint
Check('Beet: Sommer', CL.PlantReadyAt(mint, 'summer', now) == now + mint.growHours * HOUR)
Check('Beet: Herbst langsamer', CL.PlantReadyAt(mint, 'autumn', now) > now + mint.growHours * HOUR)
Check('Beet: Winter nicht', select(2, CL.PlantReadyAt(mint, 'winter', now)) == 'wrong_season')
Check('Beet: leer', CL.PlantState({ plant = '' }, now, 24) == 'empty')
Check('Beet: waechst', CL.PlantState({ plant = 'mint', ready_at = now + 1 }, now, 24) == 'growing')
Check('Beet: reif', CL.PlantState({ plant = 'mint', ready_at = now }, now, 24) == 'ready')
Check('Beet: verwelkt', CL.PlantState({ plant = 'mint', ready_at = now - 24 * HOUR }, now, 24) == 'withered')
Check('Beet: Giessen -25 %', CL.WaterReadyAt(now + 4 * HOUR, now, 0.25) == now + 3 * HOUR)
Check('Beet: Giessen nach Reife', CL.WaterReadyAt(now - 10, now, 0.25) == now)
Check('Beet: Ertrag Min', CL.YieldRoll({ 2, 4 }, randOne) == 2)
Check('Beet: Ertrag Max', CL.YieldRoll({ 2, 4 }, randMax) == 4)

---------------------------------------------------------------------------
-- Angeln, Beute, Nacht
---------------------------------------------------------------------------
local F = C.Fishing
local list = { { item = 'a', w = 1 }, { item = 'b', w = 3 } }
Check('Beute: unten', CL.WeightedPick(list, 0.0) == 'a')
Check('Beute: oben', CL.WeightedPick(list, 0.999) == 'b')
Check('Beute: leer', CL.WeightedPick({}, 0.5) == nil)
Check('Beute: Gewicht 0', CL.WeightedPick({ { item = 'x', w = 0 } }, 0.5) == nil)
Check('Fang: unbekannter Koeder', CL.FishChance(F, 'lake', 'bait_gold', 'summer', false) == 0)
local pDay = CL.FishChance(F, 'lake', 'bait_worm', 'summer', false)
Check('Fang: Grundchance', math.abs(pDay - (1 - F.MissChance)) < 1e-9)
Check('Fang: Winter schlechter', CL.FishChance(F, 'lake', 'bait_worm', 'winter', false) < pDay)
Check('Fang: hoechstens 95 %', CL.FishChance(F, 'lake', 'bait_lure_lake_special', 'summer', true) <= 0.95)
Check('Selten: Spezialkoeder hoeher', CL.RareChance(F, 'bait_lure_lake_special', nil) > CL.RareChance(F, 'bait_worm', nil))
Check('Selten: hoechstens 25 %', CL.RareChance({ Rare = { Chance = 1 }, Baits = { x = { rare = 9 } } }, 'x', { rareFactor = 9 }) == 0.25)
Check('Nacht: 23 Uhr', CL.IsNight(23, 21, 4) == true)
Check('Nacht: 2 Uhr', CL.IsNight(2, 21, 4) == true)
Check('Nacht: 12 Uhr', CL.IsNight(12, 21, 4) == false)
Check('Nacht: 4 Uhr vorbei', CL.IsNight(4, 21, 4) == false)

---------------------------------------------------------------------------
-- Verdienst-Kappen (Money-Spoofing / Farming)
---------------------------------------------------------------------------
local take, e = CL.CapTake(nil, now, HOUR, 1000, 600)
Check('Kappe: erster Betrag', take == 600 and e.sum == 600)
take, e = CL.CapTake(e, now + 10, HOUR, 1000, 600)
Check('Kappe: Rest', take == 400 and e.sum == 1000)
take, e = CL.CapTake(e, now + 20, HOUR, 1000, 600)
Check('Kappe: voll', take == 0 and e.sum == 1000)
take, e = CL.CapTake(e, now + HOUR, HOUR, 1000, 300)
Check('Kappe: neues Fenster', take == 300 and e.start == now + HOUR)
Check('Kappe: negativer Betrag', CL.CapTake(nil, now, HOUR, 1000, -50) == 0)
Check('Neuling: Bonus', CL.NewcomerFactor(30, C.Starter) == C.Starter.BonusFactor)
Check('Neuling: kein Bonus', CL.NewcomerFactor(C.Starter.BonusPlaytimeMinutes, C.Starter) == 1)

---------------------------------------------------------------------------
-- Sammler
---------------------------------------------------------------------------
local CO = C.Collectors
local counts = {}
for _, item in ipairs(CO.Sets.gold.items) do counts[item] = 1 end
local sets = CL.CompleteSets(CO.Sets, counts)
Check('Sammlung: Gold komplett', #sets == 1 and sets[1] == 'gold')
counts[CO.Sets.gold.items[1]] = 0
Check('Sammlung: unvollstaendig', #CL.CompleteSets(CO.Sets, counts) == 0)
Check('Sammlung: leeres Set nie komplett', #CL.CompleteSets({ x = { items = {} } }, {}) == 0)
local gv = CO.Sets.gold.bonus
for _, item in ipairs(CO.Sets.gold.items) do gv = gv + CO.Prices[item] end
Check('Sammlung: Wert', CL.SetValue(CO, 'gold') == gv)
Check('Sammlung: unbekannt', CL.SetValue(CO, 'nope') == 0)

---------------------------------------------------------------------------
-- Botengaenge, Sanitaet, Fuehrungen
---------------------------------------------------------------------------
local E = C.Errands
Check('Bote: zu nah', select(2, CL.ErrandTerms(E, E.MinDistance - 1)) == 'too_close')
local pay, limit = CL.ErrandTerms(E, 2000)
Check('Bote: Lohn', pay == math.min(E.MaxPay, E.Base + 2 * E.PerKm))
Check('Bote: Frist', limit == math.max(E.MinMinutes * 60, math.floor(2000 / E.SpeedMps * E.TimeFactor + 0.5)))
Check('Bote: Lohn gedeckelt', CL.ErrandTerms(E, 1e7) == E.MaxPay)
local spots = { { id = 'a', city = 'x' }, { id = 'b', city = 'x' }, { id = 'c', city = 'x' }, { id = 'd', city = 'y' } }
local picked = CL.PickLitter(spots, { a = true }, 'x', 2, randOne)
Check('Muell: bis Maximum', #picked == 1 and picked[1] ~= 'a')
Check('Muell: voll', #CL.PickLitter(spots, { a = true, b = true }, 'x', 2, randOne) == 0)
Check('Muell: andere Stadt unberuehrt', CL.CountActive(spots, { a = true, d = true }, 'x') == 1)
Check('Gruppe: Haelfte', CL.GroupPresent(2, 4, 0.5) == true)
Check('Gruppe: zu wenig', CL.GroupPresent(1, 4, 0.5) == false)
Check('Gruppe: mindestens 1', CL.GroupPresent(0, 1, 0.1) == false)
Check('Gruppe: keine Gaeste', CL.GroupPresent(0, 0, 0.5) == false)
Check('Trinkgeld: gueltig', CL.TipValid(500, 2000) == true)
Check('Trinkgeld: zu hoch', CL.TipValid(2001, 2000) == false)
Check('Trinkgeld: 0', CL.TipValid(0, 2000) == false)
Check('Trinkgeld: Bruchteil', CL.TipValid(10.5, 2000) == false)

---------------------------------------------------------------------------
-- Konfiguration
---------------------------------------------------------------------------
local function readAll(path)
    local f = io.open(path, 'r')
    local t = f and f:read('a') or ''
    if f then f:close() end
    return t
end
-- Items und Waffen (Angelrute, Kamera sind in ox_inventory Waffen)
local items = readAll('resources/[ox]/ox_inventory/data/items.lua') .. readAll('resources/[ox]/ox_inventory/data/weapons.lua')
local function hasItem(name)
    return items:find("%['" .. name .. "'%]") ~= nil or items:find("%['" .. name:lower() .. "'%]") ~= nil
        or items:find("%['" .. name:upper() .. "'%]") ~= nil
end
local missing = {}
local function need(name, where) if type(name) == 'string' and not hasItem(name) then missing[#missing + 1] = name .. ' (' .. where .. ')' end end

-- Scheine + Pruefungen
local itemUse, quizOk, orderOk = {}, true, {}
for key, l in pairs(C.Licenses) do
    need(l.item, 'Licenses.' .. key)
    if itemUse[l.item] then missing[#missing + 1] = 'doppeltes Schein-Item ' .. l.item end
    itemUse[l.item] = true
    if l.quiz and not C.Quizzes[l.quiz] then quizOk = false end
    for _, r in ipairs(l.requires or {}) do if not C.Licenses[r] or r == key then quizOk = false end end
    if not (l.fee > 0 and l.validDays > 0 and l.label and l.order) then quizOk = false end
    if orderOk[l.order] then quizOk = false end
    orderOk[l.order] = true
    if l.desk == false and not l.issuerCap then quizOk = false end
end
Check('Konfig: Scheine schluessig', quizOk)
local qOk = true
for key, q in pairs(C.Quizzes) do
    if not (q.count <= #q.questions and q.pass <= q.count and q.pass > q.count / 2) then qOk = false end
    for _, item in ipairs(q.questions) do
        if not (math.tointeger(item.c) and item.c >= 1 and item.c <= #item.a and #item.a >= 2) then qOk = false end
    end
    if key ~= key:lower() then qOk = false end
end
Check('Konfig: Pruefungen gueltig (Loesungsindex, Bestehensgrenze > 50 %)', qOk)

-- Verleih: Kaution deckt Verspaetung und Wert, Items existieren
local rOk = true
for key, r in pairs(C.Rentals.Items) do
    if r.item then need(r.item, 'Rentals.' .. key) end
    if not (r.item or r.vehicle) then rOk = false end
    if not (r.deposit >= r.lateFee and r.hourly > 0 and r.maxHours >= 1 and r.maxHours <= 24) then rOk = false end
end
Check('Konfig: Verleih schluessig', rOk and C.Rentals.MaxActive >= 1 and C.Rentals.ForfeitAfterHours * 60 > C.Rentals.GraceMinutes)

-- Imkerei/Beet/Handwerk
need(C.Apiary.HoneyItem, 'Apiary') need(C.Apiary.WaxItem, 'Apiary') need(C.HerbGarden.WaterItem, 'HerbGarden')
local plotIds, plotOk = {}, true
for _, hv in ipairs(C.Apiary.Hives) do if plotIds[hv.id] then plotOk = false end plotIds[hv.id] = true end
for _, b in ipairs(C.HerbGarden.Beds) do if plotIds[b.id] then plotOk = false end plotIds[b.id] = true end
for key, p in pairs(C.HerbGarden.Plants) do
    need(p.item, 'Plants.' .. key)
    if not (p.growHours > 0 and p.yield[1] >= 1 and p.yield[2] >= p.yield[1]) then plotOk = false end
end
for key, r in pairs(C.Crafting) do
    for item in pairs(r.inputs) do need(item, 'Crafting.' .. key) end
    need(r.output.item, 'Crafting.' .. key)
end
Check('Konfig: Pacht-Flaechen eindeutig, Pflanzen gueltig', plotOk)
for wt in pairs(C.Apiary.Weather) do if wt ~= wt:upper() then plotOk = false end end
Check('Konfig: Wetterschluessel wie rm_core_bridge (GROSS)', plotOk)

-- Sammler: jedes Set-Item hat Preis, jeder Fund ist verkaeuflich
local cOk = true
for key, s in pairs(C.Collectors.Sets) do
    for _, item in ipairs(s.items) do need(item, 'Sets.' .. key) if not C.Collectors.Prices[item] then cOk = false end end
end
for _, pool in ipairs({ C.Collectors.Drops.common, C.Collectors.Drops.rare }) do
    for _, d in ipairs(pool) do need(d.item, 'Drops') if not C.Collectors.Prices[d.item] then cOk = false end end
end
for item in pairs(C.Collectors.Prices) do need(item, 'Prices') end
Check('Konfig: Sammler-Items haben Preise', cOk)

-- Angeln / Sammeln / Sanitaet / Instrumente / Bote / Zeitung
for _, rodName in ipairs(C.Fishing.Rods) do need(rodName, 'Fishing.Rods') end
for bait in pairs(C.Fishing.Baits) do need(bait, 'Fishing.Baits') end
local fOk = true
for kind, pool in pairs(C.Fishing.Loot) do
    for _, d in ipairs(pool) do need(d.item, 'Fishing.Loot.' .. kind) end
    if not C.Fishing.Rare.Items[kind] then fOk = false end
end
for kind, pool in pairs(C.Fishing.Rare.Items) do for _, it in ipairs(pool) do need(it, 'Fishing.Rare.' .. kind) end end
for _, s in ipairs(C.Fishing.Spots) do if not C.Fishing.Loot[s.kind] then fOk = false end end
Check('Konfig: Angelplaetze haben Beute', fOk)
for _, n in ipairs(C.Gathering.Nodes) do for _, l in ipairs(n.loot) do need(l.item, 'Gathering.' .. n.id) end end
for item in pairs(C.Sanitation.Carcasses) do need(item, 'Sanitation.Carcasses') end
for _, inst in ipairs(C.Busking.Instruments) do need(inst, 'Busking') if not C.Busking.Scenarios[inst] then missing[#missing + 1] = 'Szenario ' .. inst end end
need(C.Errands.Item, 'Errands') need(C.Starter.Newspaper.Item, 'Newspaper')
Check('Konfig: alle Items existieren in ox_inventory', #missing == 0, table.concat(missing, ', '))

-- Verweise: Tagelohn -> Meldeamt, Szenarien, Staedte
local refOk = true
for key, t in pairs(C.DayLabor.Tasks) do
    if not C.Desks[t.desk] then refOk = false end
    for _, s in ipairs(t.steps) do if not C.Scenarios[s.anim] or s.seconds < 1 then refOk = false end end
    if t.pay > C.DayLabor.DailyCap then refOk = false end
end
Check('Konfig: Tagelohn-Auftraege verweisen auf Meldeaemter/Szenarien', refOk)
local tOk = true
for key, t in pairs(C.Guides.Tours) do
    if #t.checkpoints < 2 then tOk = false end
    for _, cp in ipairs(t.checkpoints) do if not (cp.title and cp.text and #cp.text > 20) then tOk = false end end
end
Check('Konfig: Touren haben Stationen mit Texten', tOk)
Check('Konfig: Trinkgeld/Bonus gedeckelt', C.Guides.TipMax > 0 and C.Guides.BonusDailyMax >= C.Guides.CityBonusPerTourist)
local sOk = true
for _, s in ipairs(C.Sanitation.Spots) do if not C.Sanitation.Seconds[s.kind] or not C.Sanitation.Pay[s.kind] then sOk = false end end
Check('Konfig: Sanitaet-Stellen gueltig', sOk)

-- Job-Creator: Capabilities existieren, Preset vorhanden
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local capOk = true
for _, cap in ipairs(C.InspectCaps) do if not Capabilities[cap] then capOk = false end end
for _, cap in ipairs({ 'civil.issue_id', 'civil.inspect_id', 'civil.sanitation', 'civil.guide' }) do if not Capabilities[cap] then capOk = false end end
for _, l in pairs(C.Licenses) do if l.issuerCap and not Capabilities[l.issuerCap] then capOk = false end end
Check('Konfig: Capabilities existieren', capOk)
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local ts = Presets and Presets.town_services
local inSeed, inLate = false, false
for _, k in ipairs(PresetSeedOrder or {}) do if k == 'town_services' then inSeed = true end end
for _, k in ipairs(PresetLateSeed or {}) do if k == 'town_services' then inLate = true end end
Check('Preset: Stadtdienste angelegt', ts ~= nil and inSeed and inLate)
local gOk = ts ~= nil
for _, g in ipairs(ts and ts.grades or {}) do
    for cap in pairs(g.caps or g.capabilities or {}) do if not Capabilities[cap] then gOk = false end end
end
Check('Preset: Stadtdienste nutzt nur bekannte Capabilities', gOk)

-- rm_law kennt die neuen Scheine (Kontrolle/Einziehen)
Config = nil
dofile('resources/[rm]/rm_law/config.lua')
local lawDocs = {}
for _, it in ipairs(Config.DocumentItems or {}) do lawDocs[it] = true end
local lOk = #Config.DocumentItems <= 32
for _, it in ipairs({ 'document_travel_pass', 'document_coach_license', 'document_mining_license', 'document_logging_license',
    'document_trade_license', 'document_guide_license', 'document_id_papers', 'document_weapon_license' }) do
    if not lawDocs[it] then lOk = false end
end
Check('rm_law: neue Scheine in DocumentItems (<= 32)', lOk)
