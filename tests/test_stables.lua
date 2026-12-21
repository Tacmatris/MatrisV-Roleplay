-- Tests: rm_stables/shared/logic.lua (Katalog, Werte, Alter, Leiden, Pflege, Handel, Eingaben)
-- und Konfiguration (Items, Staedte, Capabilities, Presets, keine Ankauf-Arbitrage)
SetTestResource('rm_stables')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
Config = nil
dofile('resources/[rm]/rm_stables/config.lua')
dofile('resources/[rm]/rm_stables/shared/logic.lua')
local SL = StablesLogic
local C = Config
local DAY = 86400
local now = 1700000000

---------------------------------------------------------------------------
-- Katalog und Rassen
---------------------------------------------------------------------------
local e = SL.CatalogEntry(C, 'a_c_horse_kentuckysaddle_black')
Check('Katalog: Eintrag gefunden', e and e.breed == 'kentucky' and e.price == 5000)
Check('Katalog: Gross-/Kleinschreibung egal', SL.CatalogEntry(C, 'A_C_Horse_KentuckySaddle_Black') == e)
Check('Katalog: unbekanntes Modell', SL.CatalogEntry(C, 'a_c_horse_einhorn') == nil)
Check('Katalog: kein Text', SL.CatalogEntry(C, 42) == nil and SL.CatalogEntry(C, nil) == nil)
Check('Rasse: Katalogmodell', SL.ModelBreed(C, 'a_c_horse_arabian_white') == 'arabian')
Check('Rasse: Zusatzmodell (Wildfang)', SL.ModelBreed(C, 'a_c_horse_mustang_wildbay') == 'mustang')
Check('Rasse: unbekannt', SL.ModelBreed(C, 'a_c_dogcollie_01') == nil and SL.ModelBreed(C, {}) == nil)
Check('Rassenwert: guenstigster Katalogpreis', SL.BreedValue(C, 'kentucky') == 5000)
Check('Rassenwert: Ersatzwert ohne Katalog', SL.BreedValue(C, 'mustang') == 9000)
Check('Rassenwert: unbekannte Rasse', SL.BreedValue(C, 'pegasus') == 5000)

---------------------------------------------------------------------------
-- Werte
---------------------------------------------------------------------------
local ns = SL.NormStats({ health = 120, stamina = -5, speed = 49.6, accel = 0 / 0, extra = 99 })
Check('Werte: gedeckelt und gerundet', ns.health == 100 and ns.stamina == 0 and ns.speed == 50)
Check('Werte: NaN -> 50', ns.accel == 50)
Check('Werte: nur vier Schluessel', ns.extra == nil)
local nb = SL.NormStats(nil, { health = 70, stamina = 65, speed = 60, accel = 55 })
Check('Werte: fehlende aus Grundwerten', nb.health == 70 and nb.accel == 55)
Check('Werte: Text-Zahlen', SL.NormStats({ health = '80' }).health == 80)

local kb = C.Breeds.kentucky.stats
Check('Wertfaktor: Grundwerte = 1', SL.StatFactor(kb, kb) == 1.0)
Check('Wertfaktor: Obergrenze 1,6', SL.StatFactor({ health = 100, stamina = 100, speed = 100, accel = 100 }, { health = 10, stamina = 10, speed = 10, accel = 10 }) == 1.6)
Check('Wertfaktor: Untergrenze 0,6', SL.StatFactor({ health = 0, stamina = 0, speed = 0, accel = 0 }, kb) == 0.6)
Check('Wertfaktor: Grundwerte 0 -> 1', SL.StatFactor(kb, {}) == 1.0)
Check('Rang: 0..10', SL.Rank(0) == 0 and SL.Rank(55) == 6 and SL.Rank(100) == 10 and SL.Rank(500) == 10 and SL.Rank('x') == 0)

---------------------------------------------------------------------------
-- Alter
---------------------------------------------------------------------------
Check('Alter: Fohlen', SL.AgeStage(C.Age, now - 1 * DAY, now) == 'foal')
Check('Alter: Jaehrling', SL.AgeStage(C.Age, now - C.Age.FoalDays * DAY, now) == 'yearling')
Check('Alter: ausgewachsen', SL.AgeStage(C.Age, now - C.Age.YearlingDays * DAY, now) == 'adult')
Check('Alter: Zukunft = Fohlen (kein negatives Alter)', SL.AgeDays(now + DAY, now) == 0)
Check('Reiten: nur ausgewachsen', SL.CanRide(C.Age, now - 30 * DAY, now) and not SL.CanRide(C.Age, now - 4 * DAY, now))

---------------------------------------------------------------------------
-- Leiden
---------------------------------------------------------------------------
local known = C.Ailments
local na = SL.NormAilments({ 'lame', 'colic', 'lame', 'vampir', 7 }, known)
Check('Leiden: ohne Doppelte/Unbekannte, sortiert', #na == 2 and na[1] == 'colic' and na[2] == 'lame')
Check('Leiden: keine Tabelle', #SL.NormAilments('lame', known) == 0)
Check('Leiden: HasAilment', SL.HasAilment(na, 'lame') and not SL.HasAilment(na, 'worms') and not SL.HasAilment(nil, 'lame'))
local eff = SL.EffectiveStats({ health = 50, stamina = 50, speed = 50, accel = 50 }, { 'lame' })
Check('Leiden: Lahmheit senkt Tempo', eff.speed == 30 and eff.accel == 35 and eff.health == 50)
local eff2 = SL.EffectiveStats({ health = 50, stamina = 50, speed = 50, accel = 50 }, {})
Check('Leiden: gesund unveraendert', eff2.speed == 50)

---------------------------------------------------------------------------
-- Wert und Handel
---------------------------------------------------------------------------
local adult = now - 30 * DAY
local function horse(model, stats, birth, ailments)
    return { breed = SL.ModelBreed(C, model), model = model, stats = stats, birth_at = birth or adult, ailments = ailments or {} }
end
local base = SL.HorseValue(C, horse('a_c_horse_kentuckysaddle_black', kb), now)
Check('Wert: Grundwerte, ausgewachsen = Rassenwert', base == 5000)
Check('Wert: Fohlen guenstiger', SL.HorseValue(C, horse('a_c_horse_kentuckysaddle_black', kb, now), now) == math.floor(5000 * C.Age.ValueFactor.foal))
Check('Wert: Leiden senken den Wert', SL.HorseValue(C, horse('a_c_horse_kentuckysaddle_black', kb, adult, { 'lame' }), now) < base)
Check('Wert: viele Leiden hoechstens halbiert', SL.HorseValue(C, horse('a_c_horse_kentuckysaddle_black', kb, adult, { 'a', 'b', 'c', 'd', 'e', 'f', 'g' }), now) == 2500)
Check('Wert: mindestens 1 Dollar', SL.HorseValue(C, { breed = 'x', stats = {}, birth_at = now, ailments = { 'a', 'b', 'c', 'd', 'e', 'f' } }, now) >= 100)

-- Keine Ankauf-Arbitrage: selbst ein Tier mit Hoechstwerten bringt beim NPC weniger, als ein Katalogtier der Rasse kostet
local max = { health = 100, stamina = 100, speed = 100, accel = 100 }
local arbOk, arbInfo = true, {}
for _, entry in ipairs(C.Catalog) do
    local v = SL.HorseValue(C, horse(entry.model, max), now)
    if SL.Buyback(C, v, 'catalog') >= entry.price or SL.Buyback(C, v, 'bred') >= entry.price then
        arbOk = false arbInfo[#arbInfo + 1] = entry.model
    end
    -- Stall-Bestand: NPC-Ankauf unter dem niedrigsten Verkaufspreis
    local lo, hi = SL.StockBand(C, v)
    if SL.Buyback(C, v) >= lo or lo > hi then arbOk = false arbInfo[#arbInfo + 1] = entry.model .. ' (Band)' end
    if SL.JobBuyMax(C, v) >= v then arbOk = false arbInfo[#arbInfo + 1] = entry.model .. ' (Job-Ankauf)' end
end
Check('Handel: NPC-Ankauf < Katalogpreis (auch Hoechstwerte, Zucht)', arbOk, table.concat(arbInfo, ', '))
Check('Handel: Zucht-Ankauf niedriger', SL.Buyback(C, 10000, 'bred') < SL.Buyback(C, 10000, 'catalog'))
Check('Handel: Ankauf negativ/Text = 0', SL.Buyback(C, -500) == 0 and SL.Buyback(C, 'viel') == 0)
Check('Handel: Faktoren unter 1', C.Trade.BuybackFactor < 1 and C.Trade.BuybackFactorBred < C.Trade.BuybackFactor and C.Trade.JobBuyMaxFactor < 1)
Check('Handel: Katalogpreis = Eintrag', SL.CatalogPrice(C, e) == 5000)

---------------------------------------------------------------------------
-- Pflege
---------------------------------------------------------------------------
local care = C.Care
local h = { hunger = 80, clean = 90, care_at = now - 2 * 3600 }
local hu, cl = SL.CareNow(care, h, now, false)
Check('Pflege: im Stall kein Verbrauch', hu == 80 and cl == 90)
hu, cl = SL.CareNow(care, h, now, true)
Check('Pflege: draussen Verbrauch je Stunde', hu == 80 - 2 * care.HungerPerHourOut and cl == 90 - 2 * care.CleanPerHourOut)
Check('Pflege: nie unter 0', SL.Decay(5, now - 100 * 3600, now, 6) == 0)
Check('Pflege: Zeitstempel in der Zukunft', SL.Decay(50, now + 3600, now, 6) == 50)
Check('Pflege: AddCapped', SL.AddCapped(95, 20) == 100 and SL.AddCapped(5, -20) == 0 and SL.AddCapped(10, 5, 12) == 12)

---------------------------------------------------------------------------
-- Umstellen, Eingaben, Wagen, Pool
---------------------------------------------------------------------------
local T = C.Transfer
Check('Umstellen: Grundgebuehr', SL.TransferFee(T, 0) == T.Fee)
Check('Umstellen: je km', SL.TransferFee(T, 10000) == T.Fee + 10 * T.PerKm)
Check('Umstellen: Hoechstgebuehr', SL.TransferFee(T, 1e9) == T.MaxFee)
Check('Umstellen: negativer Weg', SL.TransferFee(T, -5000) == T.Fee)

Check('Name: getrimmt', SL.ValidName('  Black   Bess ') == 'Black Bess')
Check('Name: Umlaute', SL.ValidName('Böser Wind') == 'Böser Wind')
Check('Name: zu kurz/lang', SL.ValidName('A') == nil and SL.ValidName(string.rep('a', 25)) == nil)
Check('Name: Sonderzeichen', SL.ValidName('<b>Bess</b>') == nil and SL.ValidName('Bess;DROP') == nil)
Check('Name: nur Ziffern', SL.ValidName('12345') == nil)
Check('Name: kein Text', SL.ValidName(12) == nil)
Check('Geschlecht: Stute/Hengst', SL.ValidGender('mare') == 'mare' and SL.ValidGender('stallion') == 'stallion')
Check('Geschlecht: Wallach nur wenn erlaubt', SL.ValidGender('gelding') == nil and SL.ValidGender('gelding', true) == 'gelding')
Check('Geschlecht: unbekannt', SL.ValidGender('unicorn', true) == nil)
Check('Wagen: Eintrag', SL.WagonEntry(C, 'cart01') ~= nil and SL.WagonEntry(C, 'panzer') == nil and SL.WagonEntry(C, nil) == nil)
Check('Pool: Pferd erkannt', SL.IsHorseModel(C.Pool.HorsePrefix, 'A_C_Horse_Morgan_Bay'))
Check('Pool: Hund ist kein Pferd', not SL.IsHorseModel(C.Pool.HorsePrefix, 'A_C_DogBluetickCoonhound_01'))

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
local function hasItem(name) return items:find("%['" .. name .. "'%]") ~= nil end
local missing = {}
local function need(name, where) if type(name) ~= 'string' or not hasItem(name) then missing[#missing + 1] = tostring(name) .. ' (' .. where .. ')' end end
for item in pairs(C.Care.Feed) do need(item, 'Futter') end
need(C.Care.Brush.item, 'Buerste')
need(C.Care.Reviver, 'Wiederbeleben')
need(C.HorsePapers, 'Pferdepapiere')
need(C.WagonPapers, 'Wagenpapiere')
Check('Konfig: Items existieren', #missing == 0, table.concat(missing, ', '))

local catOk, catInfo = true, {}
for _, entry in ipairs(C.Catalog) do
    if entry.model ~= entry.model:lower() then catOk = false catInfo[#catInfo + 1] = entry.model .. ' (klein schreiben)' end
    if not C.Breeds[entry.breed] then catOk = false catInfo[#catInfo + 1] = entry.model .. ' (Rasse)' end
    if not (math.tointeger(entry.price) and entry.price > 0) then catOk = false catInfo[#catInfo + 1] = entry.model .. ' (Preis)' end
    local sold = false
    for _, st in pairs(C.Stables) do if st.tiers[entry.tier] then sold = true end end
    if not sold then catOk = false catInfo[#catInfo + 1] = entry.model .. ' (in keinem Stall)' end
end
for model, breed in pairs(C.ExtraModels) do
    if not C.Breeds[breed] or model ~= model:lower() then catOk = false catInfo[#catInfo + 1] = model end
end
Check('Konfig: Katalog schluessig', catOk, table.concat(catInfo, ', '))

local bridgeCfg = readAll('resources/[rm]/rm_core_bridge/config.lua')
local cityOk, cityInfo = true, {}
for key, st in pairs(C.Stables) do
    if not bridgeCfg:find('\n%s+' .. st.city .. '%s*=') then cityOk = false cityInfo[#cityInfo + 1] = key end
end
Check('Konfig: Staedte bekannt', cityOk, table.concat(cityInfo, ', '))

local savedConfig = Config
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local capOk = Capabilities['stable.care'] and Capabilities['stable.trade'] and Capabilities['stable.manage']
    and Capabilities[C.Law.InspectCap] and Capabilities[C.Law.SearchCap]
Check('Konfig: Capabilities existieren', capOk ~= nil and capOk ~= false)
Check('Capability: Pferdehandel hat max_amount', Capabilities['stable.trade'].params and Capabilities['stable.trade'].params.max_amount ~= nil)
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local seeded = {}
for _, k in ipairs(PresetSeedOrder or {}) do seeded[k] = true end
local p = Presets[C.Job]
local preOk = p ~= nil and seeded[C.Job] == true
local tradeOk, boss = true, false
for _, g in ipairs(p and p.grades or {}) do
    for c, params in pairs(g.caps) do
        if not Capabilities[c] then preOk = false end
        if c == 'stable.trade' and not ((params.max_amount or 0) > 0) then tradeOk = false end
    end
    if g.boss then boss = true end
end
Check('Presets: Stall angelegt, Capabilities bekannt, Leitung', preOk and boss)
Check('Presets: Pferdehandel nur mit Obergrenze', tradeOk)
Check('Presets: Stallbursche ohne Handel/Kasse', p and not p.grades[1].caps['stable.trade'] and not p.grades[1].caps['job.funds_withdraw'])
Config = savedConfig
