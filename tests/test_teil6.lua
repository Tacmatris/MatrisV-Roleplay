-- Tests Teil 6: reine Logik der Module rm_seasons, rm_housing, rm_blacksmith, rm_hunting_tanning, rm_immersion
-- sowie Konfiguration (Items, Capabilities, Presets) und Sicherheitsmuster im Quelltext (Exploit-Klassen aus dem Testplan).
SetTestResource('rm_teil6')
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
local now = 1700000000
local DAY = 86400

---------------------------------------------------------------------------
-- rm_seasons
---------------------------------------------------------------------------
local SC, SL = load('rm_seasons', 'SeasonLogic')
local order = SC.SeasonOrder
Check('Saison: Reihenfolge rundum', SL.Next(order, 'winter') == 'spring' and SL.Next(order, 'spring') == 'summer' and SL.Next(order, 'x') == 'spring')
Check('Saison: Jahreswechsel nur beim Uebergang Winter -> Fruehling', SL.YearAfter(order, 'winter', 'spring', 1889) == 1890
    and SL.YearAfter(order, 'summer', 'autumn', 1889) == 1889)
local d1 = SL.Date('winter', now, now + 1, 7 * DAY, 1889)
local d2 = SL.Date('winter', now, now + 6 * DAY, 7 * DAY, 1889)
Check('Saison: Kalender - Winter beginnt im Dezember, Januar zaehlt ins neue Jahr', d1.month == 12 and d1.year == 1889 and d2.year == 1890 and d2.month ~= 12)
Check('Saison: Kalender - Fortschritt und Tag der Saison', d2.seasonDay >= 6 and d2.seasonDays == 7 and d1.progress == 0)
Check('Saison: Wechsel erst nach voller Dauer (mind. 1 Stunde)', not SL.ShouldAdvance(now, now + 7 * DAY - 1, 7 * DAY) and SL.ShouldAdvance(now, now + 7 * DAY, 7 * DAY)
    and SL.ShouldAdvance(now, now + 3600, 10))
local idx = SL.BuildIndex(SC.Categories)
Check('Saison: Kategorie ueber Liste und laengstes Praefix', SL.CategoryOf('animal_hide_raw', SC.Categories, idx) == 'pelts'
    and SL.CategoryOf('pelt_deer_good', SC.Categories, idx) == 'pelts' and SL.CategoryOf('meat_pork_raw', SC.Categories, idx) == 'meat'
    and SL.CategoryOf('unbekannt', SC.Categories, idx) == nil)
local ev = { { price = { pelts = 2.0 }, region = 'ambarino' }, { price = { pelts = 2.0 } } }
Check('Saison: Faktor = Jahreszeit x passende Ereignisse, gedeckelt', SL.Factor({ price = { pelts = 1.2 } }, 'price', 'pelts', ev, 'ambarino', SC.FactorRange) == 3.0
    and SL.Factor({ price = { pelts = 1.2 } }, 'price', 'pelts', ev, 'lemoyne', SC.FactorRange) == 2.4)
Check('Saison: Nur-Ereignis-Faktor ignoriert die Jahreszeit (kein Doppelfaktor)', SL.Factor({ yield = { farming = 0.5 } }, 'yield', 'farming', {}, nil, SC.FactorRange, true) == 1.0)
Check('Saison: Ertrag 0 bleibt 0 (Winter-Ackerbau)', SL.Factor({ yield = { farming = 0.0 } }, 'yield', 'farming', {}, nil, SC.FactorRange) == 0)
local hc = SL.HourlyChance(0.5)
Check('Saison: Tageschance -> Stundenchance', math.abs(1 - (1 - hc) ^ 24 - 0.5) < 1e-9 and SL.HourlyChance(0) == 0 and SL.HourlyChance(2) == 1)
local cands = SL.EventCandidates({ a = { seasons = { 'winter' } }, b = { seasons = { 'winter', 'autumn' } }, c = { seasons = { 'summer' } } }, 'winter', { b = true })
Check('Saison: Ereigniskandidaten nach Jahreszeit, aktive ausgeschlossen', #cands == 1 and cands[1] == 'a')
Check('Saison: Dauer gewuerfelt innerhalb der Spanne', SL.RollHours({ 12, 36 }, 0) == 12 and SL.RollHours({ 12, 36 }, 0.99999) == 36 and SL.RollHours({ 36, 12 }, 0.5) >= 12)
Check('Saison: Nachfragepreis unterbietet den Haendler-Ankauf (keine Kauf-Liefer-Schleife)', SL.DemandUnit(500, 400) == 399 and SL.DemandUnit(500, 0) == 500
    and SL.DemandUnit(500, 900) == 500)
Check('Saison: Liefermenge durch Rest, Bestand, Tagesdeckel begrenzt', SL.DeliverCount(10, 4, 20, 10, 1000, 100) == 4 and SL.DeliverCount(10, 10, 20, 10, 350, 100) == 3
    and SL.DeliverCount(10, 10, 0, 10, 1000, 100) == 0)
Check('Saison: Tendenz', SL.Trend(1.2) == 'up' and SL.Trend(0.8) == 'down' and SL.Trend(1.0) == 'flat')
local seasonSrv = src('rm_seasons', 'server/main.lua')
Check('Saison: Lieferung atomar gegen Ueberbuchung (bedingtes UPDATE) mit Ruckbuchung', has(seasonSrv, 'WHERE id = ? AND delivered + ? <= qty') and has(seasonSrv, 'unbook()'))
Check('Saison: Admin-Befehle nur fuer Admins', has(seasonSrv, 'not RM.IsAdmin(src)'))
local catMiss = {}
for _, c in pairs(SC.Categories) do for _, it in ipairs(c.items or {}) do if not hasItem(it) then catMiss[#catMiss + 1] = it end end end
Check('Saison: Kategorie-Gegenstaende vorhanden', #catMiss == 0, table.concat(catMiss, ', '))

---------------------------------------------------------------------------
-- rm_housing
---------------------------------------------------------------------------
local HC, HL = load('rm_housing', 'HousingLogic')
Check('Haus: Lagerkennung je Generation', HL.StashId('val_hill_1', 3) == 'house_val_hill_1_3')
local paid = now - 2 * DAY   -- zwei Tage im Rueckstand
Check('Haus: Vorauszahlung schliesst den Rueckstand nicht aus (kein Gratis-Zeitraum)', HL.Prepay(paid, now, 1, 7, 4) == paid + 7 * DAY)
Check('Haus: Vorauszahlung begrenzt', HL.Prepay(now + 21 * DAY, now, 2, 7, 4) == nil and select(2, HL.Prepay(now + 21 * DAY, now, 2, 7, 4)) == 'prepay_limit'
    and HL.Prepay(0, now, 0, 7, 4) == nil)
Check('Haus: Freie Vorauszahlungs-Perioden', HL.PrepayRoom(now + 21 * DAY, now, 7, 4) == 1 and HL.PrepayRoom(0, now, 7, 4) == 4)
Check('Haus: Mietstatus bezahlt / Rueckstand / Raeumung', HL.RentState(now + 1, now, 3) == 'paid' and HL.RentState(now - DAY, now, 3) == 'arrears'
    and HL.RentState(now - 4 * DAY, now, 3) == 'evict')
Check('Haus: Schluessel nur mit aktueller Generation gueltig (Schlosstausch entwertet alte)', HL.KeyValid({ property = 'p', gen = 2 }, 'p', 2)
    and not HL.KeyValid({ property = 'p', gen = 1 }, 'p', 2) and not HL.KeyValid({ property = 'q', gen = 2 }, 'p', 2) and not HL.KeyValid({ property = 'p', gen = 0 }, 'p', 0))
local net, tax = HL.SaleSplit(1000000, 300)
Check('Haus: Verkauf - Grunderwerbsteuer in Basispunkten', net == 970000 and tax == 30000 and HL.Percent(1000, 150) == 1000 and HL.Bp(1000, -5) == 0)
local have = HL.UpgradeSet({ 'storage2', 7 })
local prop = HC.Properties.val_hill_1 or select(2, next(HC.Properties))
Check('Haus: Ausbau - Voraussetzung, doppelt, unbekannt', HL.CanUpgrade({ upgrades = { 'storage2', 'storage3' } }, {}, 'storage3', HC.Upgrades) == false
    and HL.CanUpgrade({ upgrades = { 'storage2', 'storage3' } }, have, 'storage3', HC.Upgrades) == true
    and select(2, HL.CanUpgrade({ upgrades = { 'storage2' } }, have, 'storage2', HC.Upgrades)) == 'already_built'
    and select(2, HL.CanUpgrade({ upgrades = {} }, {}, 'stove', HC.Upgrades)) == 'upgrade_not_possible_here')
local slots = HL.StorageSize({ tier = 1 }, have, HC.Tiers, HC.Upgrades)
Check('Haus: Lagergroesse aus Stufe und Ausbau', slots == HC.Upgrades.storage2.slots and HL.StorageSize({ tier = 3 }, {}, HC.Tiers, HC.Upgrades) == HC.Tiers[3].slots)
Check('Haus: Herd/Wanne nur mit Ausbau', HL.HasFeature({ stove = true }, HC.Upgrades, 'stove') and not HL.HasFeature(have, HC.Upgrades, 'tub'))
local row = { status = 'owned', owner_cid = 'A', tenant_cid = 'B' }
Check('Haus: Bewohner und Rollen (Untermieter vor Eigentuemer)', HL.Resident(row) == 'B' and HL.RoleOf(row, 'A') == 'landlord' and HL.RoleOf(row, 'B') == 'tenant'
    and HL.RoleOf({ status = 'leased', tenant_cid = 'C' }, 'C') == 'lessee' and HL.RoleOf(row, 'X') == nil and HL.Resident({ status = 'free' }) == nil)
local n, nextAt = HL.TaxPeriodsDue(now - 15 * DAY, now, 7, 4)
Check('Haus: Grundsteuer-Perioden faellig und fortgeschrieben', n == 3 and nextAt == now - 15 * DAY + 21 * DAY and HL.TaxPeriodsDue(now + 1, now, 7, 4) == 0
    and HL.TaxPeriodsDue(now - 100 * DAY, now, 7, 4) == 4)
Check('Haus: Preis nur ganzzahlig im Rahmen', HL.ValidPrice(5000, 100, 10000) == 5000 and HL.ValidPrice(50.5, 1, 100) == nil and HL.ValidPrice(0 / 0, 1, 100) == nil)
local hMain, hMarket, hAccess = src('rm_housing', 'server/main.lua'), src('rm_housing', 'server/market.lua'), src('rm_housing', 'server/access.lua')
Check('Haus: Kauf, Pacht, Verkauf unter Sperre je Immobilie', select(2, hMarket:gsub("RM.WithLock%('house:'", '')) >= 8)
Check('Haus: Raeumung/Zwangsversteigerung mit Gegenzeichnung (Signoff)', has(hMarket, "'rm_housing:signoff'") and has(hMarket, 'RM.Jobs.RequestSignoff'))
Check('Haus: Einbruch - Rivalitaetsquote, Alarm an das Gesetz', has(hAccess, "'CheckActivityRule', true, 'burglary'") and has(hAccess, "'NotifyLaw'"))
Check('Haus: Durchsuchung ohne Beschluss nur mit Gegenzeichnung', has(hAccess, 'C.Caps.LawWarrantless') and has(hAccess, 'RequestSignoff'))
Check('Haus: Bewohnerwechsel wechselt Schloss und Lager (alte Schluessel/Lager wertlos)', has(hMain, 'row.stash_gen = row.stash_gen + 1') and has(hMain, 'key_gen'))
Check('Haus: Raeumungsgut-Ansprueche nur einmal (bedingter Status)', has(hMarket, 'WHERE id = ? AND status = ?'))
local hItems = {}
for _, it in pairs(HC.Items) do if type(it) == 'string' and not hasItem(it) then hItems[#hItems + 1] = it end end
for _, u in pairs(HC.Upgrades) do for _, m in ipairs(u.materials or {}) do if not hasItem(m.item) then hItems[#hItems + 1] = m.item end end end
Check('Haus: Gegenstaende vorhanden (Schluessel, Urkunden, Material)', #hItems == 0, table.concat(hItems, ', '))

---------------------------------------------------------------------------
-- rm_blacksmith
---------------------------------------------------------------------------
local BC, BL = load('rm_blacksmith', 'SmithLogic')
Check('Schmied: Stufe aus Erfahrung', BL.Level(0, BC.Quality.Levels) == 1 and BL.Level(BC.Quality.Levels[3], BC.Quality.Levels) == 3)
local lowFail = BL.RollQuality(1, false, 0, BC.Quality)
local highPass = BL.RollQuality(5, true, 1, BC.Quality)
Check('Schmied: Qualitaet steigt mit Stufe, Geschick und Glueck', lowFail.key == 'poor' and highPass.key == 'master')
Check('Schmied: Esse - Hitze addiert, Obergrenze', BL.AddHeat(0, now, 20, 60) == now + 1200 and BL.AddHeat(now + 3000, now, 20, 60) == nil
    and BL.HeatLeft(now + 90, now) == 90 and BL.HeatLeft(now - 5, now) == 0)
Check('Schmied: Material fuer die ganze Charge', BL.HasInputs({ provision_iron_bar = 4 }, { provision_iron_bar = 2 }, 2) == true
    and BL.HasInputs({ provision_iron_bar = 3 }, { provision_iron_bar = 2 }, 2) == false)
Check('Schmied: Nur abgenutzte Werkzeuge/Klingen reparierbar', BL.Repairable('WEAPON_MELEE_KNIFE', { durability = 40 }, BC.Repair.Prefixes)
    and not BL.Repairable('WEAPON_MELEE_KNIFE', { durability = 100 }, BC.Repair.Prefixes) and not BL.Repairable('weapon_revolver_cattleman', { durability = 10 }, BC.Repair.Prefixes)
    and not BL.Repairable('kit_hammer', nil, BC.Repair.Prefixes))
Check('Schmied: Reparatur nur bis zur Qualitaetsgrenze', BL.MaxDurability({ quality = 'poor' }, BC.Quality.Tiers) == 70 and BL.MaxDurability({ max_durability = 85 }) == 85
    and BL.RepairMaterial(40, 100, 34) == 2 and BL.RepairMaterial(100, 100, 34) == 0)
Check('Schmied: Hufeisen nutzen sich ab', BL.ShoeWear(now, 10, now) == 100 and BL.ShoeWear(now - 5 * DAY, 10, now) == 50 and BL.ShoeWear(now - 20 * DAY, 10, now) == 0
    and BL.ShoeWear(0, 10, now) == 0)
Check('Schmied: Ankauf nach Qualitaet, Tagesdeckel', BL.BuyPrice(100, 'master', BC.Buyback.QualityFactor) > 100 and BL.CapCount(100, 10, 29500, 30000) == 5
    and BL.CapCount(100, 10, 30000, 30000) == 0)
local sMain, sSvc = src('rm_blacksmith', 'server/main.lua'), src('rm_blacksmith', 'server/services.lua')
Check('Schmied: Bestellung - Auslieferung/Abholung/Storno nur per bedingtem Statuswechsel', has(sSvc, "WHERE id = ? AND status = 'open'") and has(sSvc, "WHERE id = ? AND status = 'ready'")
    and has(sSvc, "SET status = 'refunded' WHERE id = ? AND status = 'open'"))
Check('Schmied: Hufbeschlag nur mit Zustimmung und Zahlung des Besitzers', has(sSvc, "S.Ask(ownerSrc, 'Hufbeschlag'") and has(sSvc, 'S.Pay(ownerSrc, price'))
Check('Schmied: Rechnung mit Zustimmung, Geld an die Job-Kasse', has(sSvc, "S.Ask(target, 'Rechnung'") and has(sSvc, 'RM.Jobs.AddJobFunds(job, amount'))
Check('Schmied: Ankauf mit Tagesdeckel je Charakter unter Sperre', has(sSvc, "RM.WithLock('smith_sell:'") and has(sSvc, 'rm_smith_daily'))
Check('Schmied: Schmieden prueft Recht, Hitze und Material, Rueckgabe bei Fehler', has(sMain, 'forge_cold') and has(sMain, 'S.Use(src, r.cap') and has(sMain, 'rollback'))
local bMiss = {}
for key, r in pairs(BC.Recipes) do
    if not hasItem(r.output) then bMiss[#bMiss + 1] = r.output end
    for it in pairs(r.inputs) do if not hasItem(it) then bMiss[#bMiss + 1] = key .. ':' .. it end end
end
for _, f in ipairs(BC.Forge.Fuel) do if not hasItem(f.item) then bMiss[#bMiss + 1] = f.item end end
Check('Schmied: Rezept-Gegenstaende vorhanden', #bMiss == 0, table.concat(bMiss, ', '))

---------------------------------------------------------------------------
-- rm_hunting_tanning
---------------------------------------------------------------------------
local TC, TL = load('rm_hunting_tanning', 'HuntLogic')
local sp, tr = TL.ParsePelt('pelt_bear_black_good')
local sl, tl = TL.ParsePelt('pelt_legendary_bear')
Check('Jagd: Fell-Namen zerlegen', sp == 'bear_black' and tr == 'good' and sl == 'legendary_bear' and tl == 'legendary' and TL.ParsePelt('meat_game_raw') == nil
    and TL.ParsePelt('pelt_deer_shiny') == nil)
Check('Jagd: Fellqualitaet - Anfaenger ohne Glueck mangelhaft, Meister mit gutem Messer perfekt', TL.TierOf(TL.QualityScore(1, 0, 0, TC.Quality), TC.Quality) == 'poor'
    and TL.TierOf(TL.QualityScore(5, 0.15, 0.9, TC.Quality), TC.Quality) == 'perfect' and TL.TierOf(TL.QualityScore(3, 0, 0.5, TC.Quality), TC.Quality) == 'good')
local legal, why = TL.Legality(TC.Animals.deer, { licensed = true, season = 'summer', taken = 0, quota = 4 })
Check('Jagd: Legal mit Schein, ausserhalb der Schonzeit, unter Quote', legal and #why == 0)
local il, iw = TL.Legality(TC.Animals.deer, { licensed = false, season = 'spring', taken = 4, quota = 4 })
Check('Jagd: Wilderei - alle Gruende werden genannt', not il and #iw == 3)
Check('Jagd: Geschuetzte Art ist immer Wilderei', not TL.Legality(TC.Animals.bison, { licensed = true, season = 'summer', taken = 0 }))
Check('Jagd: Ertragsfaktor auf Fleisch (0 = nichts, sonst mind. 1)', TL.Scaled(3, 0) == 0 and TL.Scaled(1, 0.2) == 1 and TL.Scaled(2, 1.5) == 3)
Check('Jagd: Marktsaettigung halbiert sich je Halbwertszeit', math.abs(TL.Decay(10, now - 12 * 3600, now, 12) - 5) < 1e-9 and TL.Decay(0, 0, now, 12) == 0)
Check('Jagd: Saettigungsfaktor mit Untergrenze', TL.SatFactor(5, TC.Trade.Saturation) == 0.8 and TL.SatFactor(1000, TC.Trade.Saturation) == TC.Trade.Saturation.MinFactor)
Check('Jagd: Stueckpreis abgerundet', TL.UnitPrice(240, 1.7, 1.1, 0.9, 1) == 403 and TL.UnitPrice(100, 1, 1, 1, TC.Fence.Factor) == 60)
Check('Jagd: Tagesdeckel', TL.CapCount(400, 10, 0, 1000) == 2 and TL.CapCount(400, 10, 900, 1000) == 0)
Check('Jagd: Falle - Koeder beschleunigt, Ertrag 0 = faengt nie', TL.TrapReadyAt(now, 2, 0.5, 1.0) == now + 3600 and TL.TrapReadyAt(now, 2, 1, 0) == nil
    and TL.TrapReadyAt(now, 2, 1, 2.0) == now + 3600)
Check('Jagd: Gewichtete Auswahl', TL.Pick({ { w = 1, k = 'a' }, { w = 3, k = 'b' } }, 0.1).k == 'a' and TL.Pick({ { w = 1, k = 'a' }, { w = 3, k = 'b' } }, 0.5).k == 'b'
    and TL.Pick({}, 0.5) == nil)
Check('Jagd: Leere Falle - Grundchance durch Ertrag, gedeckelt', TL.EmptyChance(0.25, 0.5) == 0.5 and TL.EmptyChance(0.25, 0) == 1.0 and TL.EmptyChance(0.9, 0.1) == 0.95)
local ly, lq = TL.TanYield('perfect', 4, TC.Tannery.Yield)
Check('Jagd: Gerben - Lederausbeute und Qualitaet', ly == 12 and lq == 'fine' and select(2, TL.TanYield('legendary', 1, TC.Tannery.Yield)) == 'master')
Check('Jagd: Ortschaften sind Sperrzone fuer Fallen', TL.InZone({ x = -297, y = 791 }, TC.Traps.Towns) and not TL.InZone({ x = 0, y = 0 }, TC.Traps.Towns))
Check('Jagd: Handelsware - Felle mit Art/Stufe, Legendaeres ueber Festpreis', select(1, TL.TradeKey('pelt_deer_good', TC.Trade)) == 'pelt'
    and select(1, TL.TradeKey('pelt_legendary_buck', TC.Trade)) == 'item' and TL.TradeKey('provision_coal', TC.Trade) == nil)
Check('Jagd: Modell-Hash vorzeichenlos', TL.U32(-1) == 0xFFFFFFFF and TL.U32(5) == 5)
local tMain, tTrade = src('rm_hunting_tanning', 'server/main.lua'), src('rm_hunting_tanning', 'server/trade.lua')
Check('Jagd: Haeuten prueft Entity serverseitig (Netz-ID, Ped, kein Spieler, tot, Modell, Abstand)', has(tMain, 'NetworkGetEntityFromNetworkId(netId)')
    and has(tMain, 'IsPedAPlayer(ent)') and has(tMain, 'GetEntityHealth(ent)') and has(tMain, 'H.Models[L.U32(GetEntityModel(ent))]') and has(tMain, 'C.SkinRadius + 1.0'))
Check('Jagd: Kein Doppel-Haeuten (Sperre je Entity, Liste, Kadaver geloescht)', has(tMain, "RM.WithLock('hunt_skin:'") and has(tMain, "if H.Skinned[ent] then return false, 'already_skinned' end")
    and has(tMain, 'pcall(DeleteEntity, ent)'))
Check('Jagd: Skript-Peds abgewiesen (Populationstyp 7)', has(tMain, 'GetEntityPopulationType') and TC.RejectScriptPeds == true)
Check('Jagd: Wilderei markiert die Ware (Metadaten poached)', has(tMain, '{ poached = true }'))
Check('Jagd: Ehrlicher Haendler nimmt nur Sauberes, Hehler nur Gewildertes', has(tTrade, 'stacksOf(src, item, fence)') and has(tTrade, "'fence_only_poached'"))
Check('Jagd: Gerbgrube - Abholung genau einmal', has(tTrade, "SET status = 'collected' WHERE id = ? AND status = 'curing'"))
Check('Jagd: Fallen privat (nur eigene) und Wildhut mit Recht', has(tMain, 'WHERE cid = ? ORDER BY id') and has(tTrade, 'H.Use(src, C.Caps.Warden'))
Check('Jagd: Einziehen nur gewilderter Ware, Vermerk im Strafregister', has(tTrade, "return false, 'not_poached'") and has(tTrade, "'AddRecord'"))
local tMiss = {}
for key, a in pairs(TC.Animals) do
    if a.pelt then for _, t in ipairs({ 'poor', 'good', 'perfect' }) do local n = ('pelt_%s_%s'):format(a.pelt, t) if not hasItem(n) then tMiss[#tMiss + 1] = n end end end
    for _, n in ipairs({ a.legendary, a.carcass, a.meat and a.meat.item }) do if n and not hasItem(n) then tMiss[#tMiss + 1] = key .. ':' .. n end end
    for _, e in ipairs(a.extras or {}) do if not hasItem(e.item) then tMiss[#tMiss + 1] = e.item end end
end
for k, out in pairs(TC.Butcher.Carcasses) do
    if not hasItem(k) then tMiss[#tMiss + 1] = k end
    for _, o in ipairs(out) do if not hasItem(o.item) then tMiss[#tMiss + 1] = o.item end end
end
for it in pairs(TC.Trade.Items) do if not hasItem(it) then tMiss[#tMiss + 1] = it end end
for _, k in ipairs(TC.Knives) do if not hasItem(k) then tMiss[#tMiss + 1] = k end end
for _, k in pairs(TC.Traps.Kinds) do
    if not hasItem(k.item) then tMiss[#tMiss + 1] = k.item end
    for _, c in ipairs(k.catches) do if not TC.Animals[c.animal] then tMiss[#tMiss + 1] = 'Tier ' .. c.animal end end
end
Check('Jagd: Gegenstaende und Fangtiere vorhanden', #tMiss == 0, table.concat(tMiss, ', '))

---------------------------------------------------------------------------
-- rm_immersion
---------------------------------------------------------------------------
local IC, IL = load('rm_immersion', 'ImmersionLogic')
Check('Immersion: UTF-8 sicher kuerzen', IL.Utf8Cut('Müller', 2) == 'M' and IL.Utf8Cut('Müller', 3) == 'Mü' and IL.Utf8Cut('abc', 10) == 'abc')
Check('Immersion: Freitext ohne Steuerzeichen und Tags', IL.CleanText('  <b>Hallo</b>\n  Welt ', 100) == 'b Hallo /b Welt' and IL.CleanText('   ', 10) == nil)
Check('Immersion: Rollenspiel-Namen (Umlaute ja, Ziffern/Zeichen nein)', IL.ValidName('Jörg Ölmüller', 40) == 'Jörg Ölmüller' and IL.ValidName("O'Neil-Smith Jr.", 40) ~= nil
    and IL.ValidName('Agent 007', 40) == nil and IL.ValidName('x', 40) == nil and IL.ValidName('@@@', 40) == nil)
local dn, ds = IL.ParseDice('2w6', 5, 100)
Check('Immersion: Wuerfelangaben', dn == 2 and ds == 6 and select(2, IL.ParseDice('W20', 5, 100)) == 20 and select(2, IL.ParseDice('20', 5, 100)) == 20
    and IL.ParseDice(false, 5, 100) == 1 and IL.ParseDice('9d6', 5, 100) == nil and IL.ParseDice('1d1', 5, 100) == nil and IL.ParseDice('abc', 5, 100) == nil)
local rolls, sum = IL.RollDice(3, 6, function(a, b) return b end)
Check('Immersion: Wuerfeln summiert', #rolls == 3 and sum == 18)
Check('Immersion: Hygiene-Stufen und Abnutzung', IL.HygieneLevel(80, IC.Hygiene.Levels).key == 'clean' and IL.HygieneLevel(10, IC.Hygiene.Levels).key == 'filthy'
    and math.abs(IL.Decay(50, 3600, 3) - 47) < 1e-9 and IL.Decay(1, 36000, 3) == 0)
local e1, ev1 = IL.ColdStep(9, -5, false, 1, IC.Cold)
local e2, ev2 = IL.ColdStep(29.5, -20, false, 1, IC.Cold)
local e3 = IL.ColdStep(20, -20, true, 1, IC.Cold)
Check('Immersion: Kaelte - Warnung, Erkaeltung mit Ruecksetzen, Waerme taut auf', ev1 == 'warn' and e1 == 10 and ev2 == 'sick' and e2 == IC.Cold.ResetTo and e3 == 17
    and select(2, IL.ColdStep(5, 20, false, 1, IC.Cold)) == nil)
local k1, o1 = IL.CookKind('meat_pork_raw', IC.Cooking.Meats)
local k2, o2 = IL.CookKind('meat_pork_cooked', IC.Cooking.Meats)
Check('Immersion: Kochen roh -> gegart -> gewuerzt', k1 == 'cook' and o1 == 'meat_pork_cooked' and k2 == 'season' and o2 == 'meat_pork_seasoned'
    and IL.CookKind('meat_pork_seasoned', IC.Cooking.Meats) == nil and IL.CookKind('meat_unicorn_raw', IC.Cooking.Meats) == nil)
local fires = { [1] = { x = 0, y = 0, z = 0, ['until'] = now + 60 }, [2] = { x = 1, y = 0, z = 0, ['until'] = now - 1 } }
Check('Immersion: Naechstes brennendes Feuer (abgelaufene zaehlen nicht)', IL.NearestFire(fires, { x = 1, y = 0, z = 0 }, 3, now) == 1 and IL.NearestFire(fires, { x = 50, y = 0, z = 0 }, 3, now) == nil)
Check('Immersion: Anzeigename - Maske schlaegt Bekanntschaft', IL.DisplayName(false, nil, true, 'Jakob', IC.Acquaintance) == IC.Acquaintance.MaskedLabel
    and IL.DisplayName(false, nil, false, nil, IC.Acquaintance) == IC.Acquaintance.UnknownLabel and IL.DisplayName(true, 'Ich', true, nil, IC.Acquaintance) == 'Ich')
local iMain, iWorld = src('rm_immersion', 'server/main.lua'), src('rm_immersion', 'server/world.lua')
Check('Immersion: Wuerfel und Muenze wuerfelt der Server', has(iMain, 'L.RollDice(n, sides, math.random)') and has(iMain, "math.random(1, 2) == 1 and 'Kopf'"))
Check('Immersion: Bekanntenliste ohne fremde Charakter-IDs', has(iMain, 'out[#out + 1] = { id = r.id, name = r.name, online')
    and not has(iMain, 'known_cid = r.known_cid'))
Check('Immersion: Mit Maske kein Vorstellen (keine Verknuepfung von Maske und Name)', has(iMain, "if I.Masked(src) then return false, 'masked' end"))
Check('Immersion: Paar-Emotes nur mit Zustimmung', has(iMain, "I.Ask(target, e.label"))
Check('Immersion: Badegebuehr an die Stadtkasse, erst nach dem Bad', (iWorld:find("I.Timed(src, C.BathSeconds", 1, true) or 1e9) < (iWorld:find('pay(src, b.fee', 1, true) or 0)
    and has(iWorld, "'AddCityTreasury'"))
Check('Immersion: Seife nur ueber ox-Hook (Abklingzeit vorab, Wirkung nach Benutzung)', has(iWorld, "registerHook('usingItem'") and has(iWorld, 'if not success'))
Check('Immersion: Lagerfeuer - Grenzen je Person, gesamt, Abstand, Sperrzonen', has(iWorld, "'fire_limit'") and has(iWorld, "'too_many_fires'")
    and has(iWorld, "'fire_too_close'") and has(iWorld, "'in_town'"))
local iMiss = {}
for _, m in ipairs(IC.Cooking.Meats) do for _, s in ipairs({ 'raw', 'cooked', 'seasoned' }) do local nm = ('meat_%s_%s'):format(m, s) if not hasItem(nm) then iMiss[#iMiss + 1] = nm end end end
for _, h in ipairs(IC.Cooking.Herbs) do if not hasItem(h) then iMiss[#iMiss + 1] = h end end
for _, nm in ipairs({ IC.Fire.Item, IC.Hygiene.Soap }) do if not hasItem(nm) then iMiss[#iMiss + 1] = nm end end
Check('Immersion: Gegenstaende vorhanden', #iMiss == 0, table.concat(iMiss, ', '))

---------------------------------------------------------------------------
-- Job-Creator: Capabilities, Presets, Regeln
---------------------------------------------------------------------------
Capabilities = nil
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local capMiss = {}
for _, cfg in ipairs({ HC.Caps, BC.Caps, TC.Caps }) do
    for _, c in pairs(cfg) do if not Capabilities[c] then capMiss[#capMiss + 1] = c end end
end
for _, r in pairs(BC.Recipes) do if not Capabilities[r.cap] then capMiss[#capMiss + 1] = r.cap end end
Check('Capabilities aller Teil-6-Module bekannt', #capMiss == 0, table.concat(capMiss, ', '))
local late = {}
for _, k in ipairs(PresetLateSeed or {}) do late[k] = true end
Check('Presets Grundbuchamt und Gerberei bekannt und spaet nachgetragen', Presets.land_office ~= nil and Presets.tannery ~= nil and late.land_office and late.tannery)
local evictSign, foreSign = false, false
for _, g in ipairs(Presets.land_office.grades) do
    for c, p in pairs(g.caps) do
        if not Capabilities[c] then evictSign = nil end
        if c == 'housing.evict' and p.signoff_min_grade then evictSign = evictSign ~= nil and true end
        if c == 'housing.foreclose' and p.signoff_job == 'mayor_office' then foreSign = true end
    end
end
Check('Preset Grundbuchamt: Raeumung mit Gegenzeichnung, Zwangsversteigerung nur mit Buergermeisteramt', evictSign == true and foreSign)
local sheriffWarden = false
for _, g in ipairs(Presets.sheriff.grades) do if g.caps['hunt.warden'] then sheriffWarden = true end end
Check('Preset Sheriff: Wildhut-Recht', sheriffWarden and Capabilities['hunt.warden'].category == 'law')
local rule
for _, r in ipairs(PresetActivityRules or {}) do if r.key == 'burglary' then rule = r end end
local lateRule = false
for _, k in ipairs(PresetLateRules or {}) do if k == 'burglary' then lateRule = true end end
Check('Rivalitaetsquote Einbruch (Gesetz im Dienst), spaet nachgetragen', rule ~= nil and rule.requiredValue == 'law' and (rule.minOnDuty or 0) >= 1 and lateRule)

---------------------------------------------------------------------------
-- Querschnitt: Manifeste, Migrationen, Logik-Header
---------------------------------------------------------------------------
local mods = { 'rm_seasons', 'rm_housing', 'rm_blacksmith', 'rm_hunting_tanning', 'rm_immersion' }
local manOk, sqlOk, headOk = {}, {}, {}
for _, m in ipairs(mods) do
    local man = src(m, 'fxmanifest.lua')
    if not (has(man, "lua54 'yes'") and has(man, "game 'rdr3'") and has(man, "'@rm_core_bridge/lib/server.lua'") and has(man, "'@oxmysql/lib/MySQL.lua'")) then manOk[#manOk + 1] = m end
    local sqlFiles = {}
    for f in io.popen(('ls "resources/[rm]/%s/sql"'):format(m)):lines() do sqlFiles[#sqlFiles + 1] = f end
    for _, f in ipairs(sqlFiles) do
        local s = src(m, 'sql/' .. f)
        local creates = select(2, s:gsub('CREATE TABLE ', ''))
        local safe = select(2, s:gsub('CREATE TABLE IF NOT EXISTS', ''))
        if creates ~= safe or s:find('DROP TABLE', 1, true) then sqlOk[#sqlOk + 1] = m .. '/' .. f end
    end
    if not has(src(m, 'shared/logic.lua'), 'tests/test_teil6.lua') then headOk[#headOk + 1] = m end
end
Check('Teil 6: Manifeste (RedM, Lua 5.4, Bridge, oxmysql)', #manOk == 0, table.concat(manOk, ', '))
Check('Teil 6: Migrationen nur CREATE TABLE IF NOT EXISTS, kein DROP', #sqlOk == 0, table.concat(sqlOk, ', '))
Check('Teil 6: Logik-Dateien verweisen auf die Tests', #headOk == 0, table.concat(headOk, ', '))
Config = nil
