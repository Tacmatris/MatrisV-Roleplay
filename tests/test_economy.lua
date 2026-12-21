-- Tests: rm_economy_jobs/shared/logic.lua (Boerse, Auftraege, Gewinnung, Felder, Verarbeitung, Kappen)
-- und Konfiguration (Items, Capabilities, Presets, Staedte, Scheine, Wertschoepfung)
SetTestResource('rm_economy_jobs')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
Config = nil
dofile('resources/[rm]/rm_economy_jobs/config.lua')
dofile('resources/[rm]/rm_economy_jobs/shared/logic.lua')
local EL = EcoLogic
local C = Config
local M = C.Market
local now = 1700000000

---------------------------------------------------------------------------
-- Eingaben
---------------------------------------------------------------------------
Check('Anzahl: gueltig', EL.Count(5, 1, 10) == 5)
Check('Anzahl: Text abgelehnt', EL.Count('5', 1, 10) == nil)
Check('Anzahl: Bruchzahl abgelehnt', EL.Count(2.5, 1, 10) == nil)
Check('Anzahl: zu klein', EL.Count(0, 1, 10) == nil)
Check('Anzahl: negativ', EL.Count(-3, 1, 10) == nil)
Check('Anzahl: zu gross', EL.Count(11, 1, 10) == nil)
Check('Anzahl: NaN', EL.Count(0 / 0, 1, 10) == nil)
Check('Anzahl: unendlich', EL.Count(math.huge, 1, 10) == nil)
Check('Anzahl: Tabelle', EL.Count({}, 1, 10) == nil)

---------------------------------------------------------------------------
-- Boerse: Preis folgt Lager, Spread verhindert Arbitrage
---------------------------------------------------------------------------
local log = M.Commodities.provision_wood_log
Check('Kurs: am Ziel = Basis', EL.UnitPrice(M, log, log.target) == log.base)
Check('Kurs: knapp = teurer', EL.UnitPrice(M, log, 0) > log.base)
Check('Kurs: Ueberangebot = billiger', EL.UnitPrice(M, log, log.target * 2) < log.base)
Check('Kurs: Obergrenze', EL.PriceFactor(M, log, -1e9) == M.MaxFactor)
Check('Kurs: Untergrenze', EL.PriceFactor(M, log, 1e9) == M.MinFactor)
Check('Kurs: nie unter 1 Cent', EL.UnitPrice(M, { base = 1, target = 10 }, 1e9) >= 1)
Check('Kurs: Lager kein Zahlwert', EL.PriceFactor(M, log, 'viel') == EL.PriceFactor(M, log, 0))

local s1 = EL.SellTotal(M, log, log.target, 1)
local s100 = EL.SellTotal(M, log, log.target, 100)
Check('Verkauf: 1 Stueck = Kurs', s1 == EL.UnitPrice(M, log, log.target))
Check('Verkauf: Kurs sinkt waehrend des Verkaufs', s100 < 100 * s1)
local split = EL.SellTotal(M, log, log.target, 50) + EL.SellTotal(M, log, log.target + 50, 50)
Check('Verkauf: Aufteilen bringt nichts', split == s100)

local b100, why = EL.BuyTotal(M, log, 1000, 100)
Check('Einkauf: moeglich', b100 ~= nil and why == nil)
Check('Einkauf: zu wenig Lager', select(2, EL.BuyTotal(M, log, 5, 10)) == 'insufficient_stock')
Check('Einkauf: nur Verkaufsware', select(2, EL.BuyTotal(M, M.Commodities.provision_silver_ore, 1000, 1)) == 'not_buyable')
-- Kaufen und sofort zurueckverkaufen darf nie Gewinn bringen (fuer alle Waren und Lagerstaende)
local arbOk, arbInfo = true, nil
for item, c in pairs(M.Commodities) do
    if c.buy ~= false then
        for _, stock in ipairs({ 0, c.target // 4, c.target // 2, c.target, c.target * 2, c.target * 5 }) do
            for _, n in ipairs({ 1, 10, M.MaxPerTrade }) do
                if stock >= n then
                    local cost = EL.BuyTotal(M, c, stock, n)
                    local back = EL.SellTotal(M, c, stock - n, n)
                    if back >= cost then arbOk = false arbInfo = item .. ' @' .. stock .. ' x' .. n end
                end
            end
        end
    end
end
Check('Boerse: keine Kauf-/Verkauf-Arbitrage', arbOk, arbInfo)

Check('Drift: Richtung Ziel (Ueberangebot)', EL.Drift(1000, 600, M.DriftPerHour, 1) < 1000 and EL.Drift(1000, 600, M.DriftPerHour, 1) > 600)
Check('Drift: Richtung Ziel (knapp)', EL.Drift(100, 600, M.DriftPerHour, 5) > 100)
Check('Drift: keine Zeit', EL.Drift(123, 600, M.DriftPerHour, 0) == 123)
Check('Drift: lange Zeit = Ziel', math.abs(EL.Drift(5000, 600, M.DriftPerHour, 10000) - 600) < 1e-6)
Check('Drift: Rate gekappt', EL.Drift(1000, 600, 5, 1) == 600)

-- Tageskappe: FitCount haelt den Erloes unter room
local fit, total = EL.FitCount(M, log, log.target, 200, 1000)
Check('Kappe: Stueckzahl passt', fit > 0 and total <= 1000 and total + EL.UnitPrice(M, log, log.target + fit) > 1000)
Check('Kappe: kein Platz', EL.FitCount(M, log, log.target, 50, 0) == 0)
Check('Kappe: alles passt', EL.FitCount(M, log, log.target, 3, 1e9) == 3)
local e1
local t1
t1, e1 = EL.CapTake(nil, now, 86400, 1000, 600)
Check('Kappe: erster Erloes', t1 == 600 and e1.sum == 600)
local t2, e2 = EL.CapTake(e1, now + 60, 86400, 1000, 600)
Check('Kappe: Rest', t2 == 400 and e2.sum == 1000)
Check('Kappe: voll', EL.CapTake(e2, now + 120, 86400, 1000, 1) == 0)
Check('Kappe: neuer Tag', EL.CapTake(e2, now + 86400, 86400, 1000, 500) == 500)
Check('Kappe: negativer Betrag', EL.CapTake(nil, now, 86400, 1000, -50) == 0)

---------------------------------------------------------------------------
-- Auftraege: Preisband (Laundering-Schutz)
---------------------------------------------------------------------------
local O = C.Orders
local bar = M.Commodities.provision_iron_bar
local okP, _, lo, hi = EL.OrderPriceOk(O, bar, bar.base)
Check('Auftrag: Basispreis ok', okP == true and lo == math.floor(bar.base * O.MinFactor) and hi == math.floor(bar.base * O.MaxFactor + 0.5))
Check('Auftrag: untere Grenze ok', EL.OrderPriceOk(O, bar, lo) == true)
Check('Auftrag: obere Grenze ok', EL.OrderPriceOk(O, bar, hi) == true)
Check('Auftrag: ueber Band', select(2, EL.OrderPriceOk(O, bar, hi + 1)) == 'price_out_of_band')
Check('Auftrag: unter Band', select(2, EL.OrderPriceOk(O, bar, lo - 1)) == 'price_out_of_band')
Check('Auftrag: Fantasiepreis', select(2, EL.OrderPriceOk(O, bar, 10000000)) == 'price_out_of_band')
Check('Auftrag: Text', select(2, EL.OrderPriceOk(O, bar, '400')) == 'invalid_price')
Check('Auftrag: Bruchzahl', select(2, EL.OrderPriceOk(O, bar, 400.5)) == 'invalid_price')
Check('Auftrag: NaN', select(2, EL.OrderPriceOk(O, bar, 0 / 0)) == 'invalid_price')
Check('Auftrag: unbekannte Ware', select(2, EL.OrderPriceOk(O, nil, 100)) == 'not_tradeable')
Check('Auftrag: billige Ware hat Mindestpreis 1', select(3, EL.OrderPriceOk(O, { base = 1 }, 1)) >= 1)

---------------------------------------------------------------------------
-- Gewinnung
---------------------------------------------------------------------------
local r = EL.Regen({ charges = 2, last = now }, 10, 5, now + 5 * 60 * 3 + 30)
Check('Vorrat: 3 nachgewachsen', r.charges == 5 and r.last == now + 15 * 60)
Check('Vorrat: Rest-Zeit bleibt erhalten', EL.Regen(r, 10, 5, now + 20 * 60).charges == 6)
Check('Vorrat: gedeckelt', EL.Regen({ charges = 2, last = now }, 10, 5, now + 86400).charges == 10)
Check('Vorrat: voll setzt Zeit', EL.Regen({ charges = 10, last = now - 999 }, 10, 5, now).last == now)
Check('Vorrat: Zeit rueckwaerts', EL.Regen({ charges = 3, last = now }, 10, 5, now - 600).charges == 3)
Check('Vorrat: neu', EL.Regen({}, 8, 5, now).charges == 8)

local loot = { { item = 'a', min = 2, max = 4 }, { item = 'b', min = 1, max = 1, chance = 0.5 } }
local function randMin(a) return a end
local function randMax(_, b) return b end
local out = EL.RollLoot(loot, 1, randMax, function() return 0.9 end)
Check('Beute: Pflichtteil', #out == 1 and out[1].item == 'a' and out[1].count == 4)
out = EL.RollLoot(loot, 1, randMin, function() return 0.1 end)
Check('Beute: Zufallsteil', #out == 2 and out[2].item == 'b')
out = EL.RollLoot(loot, 0.6, randMax, function() return 0.9 end)
Check('Beute: freie Stelle weniger', out[1].count == 2)
out = EL.RollLoot({ { item = 'c', min = 1, max = 1 } }, 0.1, randMin, function() return 0 end)
Check('Beute: mindestens 1', out[1].count == 1)

---------------------------------------------------------------------------
-- Felder
---------------------------------------------------------------------------
local F = C.Farming
local wheat = F.Crops.wheat
Check('Feld: Fruehling', EL.CropReadyAt(wheat, 'spring', now) == now + wheat.growHours * 3600)
Check('Feld: Sommer schneller', EL.CropReadyAt(wheat, 'summer', now) < now + wheat.growHours * 3600)
Check('Feld: Winter nicht', select(2, EL.CropReadyAt(wheat, 'winter', now)) == 'wrong_season')
Check('Feld: unbekannte Jahreszeit', select(2, EL.CropReadyAt(wheat, 'monsun', now)) == 'wrong_season')
Check('Feld: Faktor 0', select(2, EL.CropReadyAt({ growHours = 1, seasons = { spring = 0 } }, 'spring', now)) == 'wrong_season')
Check('Feld: leer', EL.FieldState(nil, now, 24) == 'empty' and EL.FieldState({ crop = '' }, now, 24) == 'empty')
Check('Feld: waechst', EL.FieldState({ crop = 'wheat', ready_at = now + 1 }, now, 24) == 'growing')
Check('Feld: reif', EL.FieldState({ crop = 'wheat', ready_at = now }, now, 24) == 'ready')
Check('Feld: kurz vor Verderb', EL.FieldState({ crop = 'wheat', ready_at = now - 24 * 3600 + 1 }, now, 24) == 'ready')
Check('Feld: verdorben', EL.FieldState({ crop = 'wheat', ready_at = now - 24 * 3600 }, now, 24) == 'withered')

---------------------------------------------------------------------------
-- Verarbeitung
---------------------------------------------------------------------------
local P = C.Processing
local saw = P.Stations[1].recipes
local stock = { provision_wood_log = 7, provision_wood_plank = 9, provision_nails = 3 }
local function have(i) return stock[i] or 0 end
Check('Station: Zeitgrenze', EL.MaxBatches(saw.planks, have, 60) == 5)
Check('Station: Zutatengrenze', EL.MaxBatches(saw.crate, have, 60) == 1)
Check('Station: nichts da', EL.MaxBatches(saw.crate, function() return 0 end, 60) == 0)
Check('Station: mindestens 1 Durchgang Zeit', EL.MaxBatches({ seconds = 999, inputs = { x = 1 } }, function() return 5 end, 60) == 1)

---------------------------------------------------------------------------
-- Konfiguration
---------------------------------------------------------------------------
local function readAll(path)
    local f = io.open(path, 'r')
    local t = f and f:read('a') or ''
    if f then f:close() end
    return t
end
local items = readAll('resources/[ox]/ox_inventory/data/items.lua') .. readAll('resources/[ox]/ox_inventory/data/weapons.lua')
local function hasItem(name)
    return items:find("%['" .. name .. "'%]") ~= nil or items:find("%['" .. name:lower() .. "'%]") ~= nil
        or items:find("%['" .. name:upper() .. "'%]") ~= nil
end
local missing = {}
local function need(name, where) if type(name) ~= 'string' or not hasItem(name) then missing[#missing + 1] = tostring(name) .. ' (' .. where .. ')' end end

for item, c in pairs(M.Commodities) do
    need(item, 'Commodities')
    if not (math.tointeger(c.base) and c.base > 0 and c.target > 0) then missing[#missing + 1] = 'Preisangabe ' .. item end
end
for k, kind in pairs(C.Gather.Kinds) do need(kind.tool, 'Gather.Kinds.' .. k) end
for _, n in ipairs(C.Gather.Nodes) do for _, l in ipairs(n.loot) do need(l.item, 'Node ' .. n.id) end end
need(F.SowTool, 'Farming.SowTool')
need(F.HarvestTool, 'Farming.HarvestTool')
for k, crop in pairs(F.Crops) do need(crop.seed, 'Crop ' .. k) need(crop.output, 'Crop ' .. k) end
for _, st in ipairs(P.Stations) do
    for k, rc in pairs(st.recipes) do
        need(rc.output.item, 'Rezept ' .. k)
        for it in pairs(rc.inputs) do need(it, 'Rezept ' .. k) end
    end
end
Check('Konfig: alle Items in ox_inventory', #missing == 0, table.concat(missing, ', '))

-- Handelbar: alles, was entsteht, kann an der Boerse verkauft werden; Saatgut ist kaufbar
local tradeOk, tradeInfo = true, {}
for _, n in ipairs(C.Gather.Nodes) do for _, l in ipairs(n.loot) do
    if not M.Commodities[l.item] then tradeOk = false tradeInfo[#tradeInfo + 1] = l.item end
end end
for k, crop in pairs(F.Crops) do
    if not M.Commodities[crop.output] then tradeOk = false tradeInfo[#tradeInfo + 1] = crop.output end
    local seed = M.Commodities[crop.seed]
    if not seed or seed.buy == false then tradeOk = false tradeInfo[#tradeInfo + 1] = crop.seed end
end
for _, st in ipairs(P.Stations) do for _, rc in pairs(st.recipes) do
    if not M.Commodities[rc.output.item] then tradeOk = false tradeInfo[#tradeInfo + 1] = rc.output.item end
    for it in pairs(rc.inputs) do if not M.Commodities[it] then tradeOk = false tradeInfo[#tradeInfo + 1] = it end end
end end
Check('Konfig: Kreislauf vollstaendig handelbar', tradeOk, table.concat(tradeInfo, ', '))

-- Wertschoepfung: Verarbeitung muss sich zum Basispreis lohnen (sonst sinnloser Kreislauf)
local valueOk, valueInfo = true, {}
for _, st in ipairs(P.Stations) do for k, rc in pairs(st.recipes) do
    local inV = 0
    for it, n in pairs(rc.inputs) do inV = inV + M.Commodities[it].base * n end
    local outV = M.Commodities[rc.output.item].base * rc.output.count
    if outV <= inV then valueOk = false valueInfo[#valueInfo + 1] = k .. ' ' .. inV .. '->' .. outV end
    if rc.seconds > P.MaxSeconds or rc.seconds < 1 then valueOk = false valueInfo[#valueInfo + 1] = k .. ' Zeit' end
end end
Check('Konfig: Verarbeitung schafft Wert', valueOk, table.concat(valueInfo, ', '))

-- Grenzen plausibel
Check('Konfig: Boersen-Faktoren', M.MinFactor > 0 and M.MinFactor < 1 and M.MaxFactor > 1 and M.Spread > 0)
Check('Konfig: Auftragsband innerhalb Boersenband', O.MinFactor >= M.MinFactor and O.MaxFactor <= M.MaxFactor)
Check('Konfig: Kappen gesetzt', M.PersonalDailyCap > 0 and M.BusinessDailyCap >= M.PersonalDailyCap and M.MaxPerTrade > 0)
Check('Konfig: Auftragsgrenzen', O.MaxQuantity > 0 and O.MinDays >= 1 and O.MaxDays >= O.MinDays and O.DeliverMax > 0)

-- Eindeutige IDs
local function uniq(list)
    local seen = {}
    for _, e in ipairs(list) do if not e.id or seen[e.id] then return false end seen[e.id] = true end
    return true
end
Check('Konfig: Stellen-IDs eindeutig', uniq(C.Gather.Nodes))
Check('Konfig: Feld-IDs eindeutig', uniq(F.Fields))
Check('Konfig: Stations-IDs eindeutig', uniq(P.Stations))
Check('Konfig: Boersen-IDs eindeutig', uniq(M.Exchanges))
local idPattern = true
for _, list in ipairs({ C.Gather.Nodes, F.Fields, P.Stations, M.Exchanges }) do
    for _, e in ipairs(list) do if not tostring(e.id):match('^[%w_]+$') or #e.id > 32 then idPattern = false end end
end
Check('Konfig: IDs nur [A-Za-z0-9_] (Stash-/DB-tauglich)', idPattern)

-- Stellen: Art, Betrieb oder oeffentlich, Kappe
local nodeOk = true
for _, n in ipairs(C.Gather.Nodes) do
    if not C.Gather.Kinds[n.kind] or not C.Gather.HourlyCap[n.kind] then nodeOk = false end
    if n.public and n.job then nodeOk = false end
    if not n.public and not C.Businesses[n.job] then nodeOk = false end
    if not (n.charges > 0 and n.regenMinutes > 0 and #n.loot > 0) then nodeOk = false end
end
for _, st in ipairs(P.Stations) do if not C.Businesses[st.job] then nodeOk = false end end
if not C.Businesses[F.Job] then nodeOk = false end
Check('Konfig: Stellen/Stationen gehoeren zu Betrieben', nodeOk)

-- Jahreszeiten aus der Bridge
local seasonsOk = true
local validSeason = { spring = true, summer = true, autumn = true, winter = true }
for _, crop in pairs(F.Crops) do
    local any = false
    for s, f in pairs(crop.seasons) do if not validSeason[s] then seasonsOk = false end if f > 0 then any = true end end
    if not any or not (crop.seeds >= 1 and crop.yield[1] >= 1 and crop.yield[2] >= crop.yield[1]) then seasonsOk = false end
end
Check('Konfig: Feldfruechte (Jahreszeiten, Ertrag)', seasonsOk)

-- Staedte (Steuer/Kasse) existieren in der Bridge
local bridgeCfg = readAll('resources/[rm]/rm_core_bridge/config.lua')
local cityOk, cityInfo = true, {}
local function city(c) if not bridgeCfg:find('\n%s+' .. c .. '%s*=') then cityOk = false cityInfo[#cityInfo + 1] = c end end
for _, ex in ipairs(M.Exchanges) do city(ex.city) end
for _, b in pairs(C.Businesses) do city(b.city) end
Check('Konfig: Staedte bekannt', cityOk, table.concat(cityInfo, ', '))

-- Scheine fuer freie Stellen existieren in rm_civil_licenses
local civil = readAll('resources/[rm]/rm_civil_licenses/config.lua')
local licOk = true
for _, kind in pairs(C.Gather.Kinds) do
    if not civil:find('\n%s+' .. kind.license .. '%s*=%s*{') then licOk = false end
end
Check('Konfig: Scheine existieren', licOk)

-- Szenarien vorhanden
local scOk = true
for _, kind in pairs(C.Gather.Kinds) do if not C.Scenarios[kind.anim] then scOk = false end end
for _, st in ipairs(P.Stations) do if not C.Scenarios[st.anim] then scOk = false end end
if not (C.Scenarios.sow and C.Scenarios.harvest) then scOk = false end
Check('Konfig: Szenarien vorhanden', scOk)

-- Job-Creator: Capabilities und Presets
local savedConfig = Config
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local capOk, capInfo = true, {}
local function cap(c) if not Capabilities[c] then capOk = false capInfo[#capInfo + 1] = tostring(c) end end
for _, kind in pairs(C.Gather.Kinds) do cap(kind.cap) end
for _, st in ipairs(P.Stations) do cap(st.cap) end
cap(F.Cap)
for _, c in ipairs({ 'eco.wholesale', 'eco.post_order', 'job.storage' }) do cap(c) end
Check('Konfig: Capabilities existieren', capOk, table.concat(capInfo, ', '))
Check('Capability: Geld-Rechte haben max_amount', Capabilities['eco.wholesale'].params and Capabilities['eco.wholesale'].params.max_amount ~= nil
    and Capabilities['eco.post_order'].params and Capabilities['eco.post_order'].params.max_amount ~= nil)

Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local preOk, preInfo = true, {}
local seeded = {}
for _, k in ipairs(PresetSeedOrder or {}) do seeded[k] = true end
for key in pairs(C.Businesses) do
    local p = Presets[key]
    if not p or not seeded[key] then preOk = false preInfo[#preInfo + 1] = key
    else
        local hasBoss = false
        for _, g in ipairs(p.grades) do
            for c, params in pairs(g.caps or g.capabilities or {}) do
                if not Capabilities[c] then preOk = false preInfo[#preInfo + 1] = key .. ':' .. c end
                -- Geldrechte im Preset immer mit Obergrenze (Capability-Escalation)
                if (c == 'eco.wholesale' or c == 'eco.post_order') and not (type(params) == 'table' and (params.max_amount or 0) > 0) then
                    preOk = false preInfo[#preInfo + 1] = key .. ':' .. c .. ' ohne max_amount'
                end
            end
            if g.boss or g.isBoss then hasBoss = true end
        end
        if not hasBoss then preOk = false preInfo[#preInfo + 1] = key .. ' ohne Leitung' end
    end
end
Check('Presets: Betriebe angelegt und schluessig', preOk, table.concat(preInfo, ', '))
-- Einstiegsrang darf weder Geld bewegen noch verarbeiten
local entryOk = true
for key in pairs(C.Businesses) do
    local g0 = Presets[key] and Presets[key].grades[1]
    local caps = g0 and (g0.caps or g0.capabilities) or {}
    if caps['eco.wholesale'] or caps['eco.post_order'] then entryOk = false end
end
Check('Presets: Einstiegsrang ohne Geldrechte', entryOk)
Config = savedConfig
