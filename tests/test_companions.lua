-- Tests: rm_companions/shared/logic.lua (Pflege, Alter, Name, Leiden, Wert, Rueckkauf, Ausbildung, Faehrte)
-- und Konfiguration (Rassen, Items, Zwinger, Capabilities, Spuerhund im Dienst-Pool)
SetTestResource('rm_companions')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
Config = nil
dofile('resources/[rm]/rm_companions/config.lua')
dofile('resources/[rm]/rm_companions/shared/logic.lua')
local CL = CompanionLogic
local C = Config
local DAY, HOUR = 86400, 3600
local now = 1700000000

local function readAll(path)
    local f = io.open(path, 'r')
    local t = f and f:read('a') or ''
    if f then f:close() end
    return t
end

---------------------------------------------------------------------------
-- Pflege
---------------------------------------------------------------------------
Check('Pflege: Verbrauch je Stunde', CL.Decay(80, now - 2 * HOUR, now, 5) == 70)
Check('Pflege: nie unter 0', CL.Decay(10, now - 10 * HOUR, now, 5) == 0)
Check('Pflege: Zeitstempel in der Zukunft verbraucht nichts', CL.Decay(50, now + HOUR, now, 5) == 50)
Check('Pflege: nie ueber 100', CL.Decay(150, now, now, 5) == 100)
local dog = { hunger = 80, clean = 60, care_at = now - 4 * HOUR }
local hIn, cIn = CL.CareNow(C.Care, dog, now, false)
Check('Pflege: im Zwinger kein Verbrauch', hIn == 80 and cIn == 60)
local hOut, cOut = CL.CareNow(C.Care, dog, now, true)
Check('Pflege: draussen Verbrauch nach Config', hOut == 80 - 4 * C.Care.HungerPerHourOut and cOut == 60 - 4 * C.Care.CleanPerHourOut)
Check('Pflege: Zuschlag gedeckelt', CL.AddCapped(95, 40) == 100 and CL.AddCapped(98, 5, 99) == 99 and CL.AddCapped(5, -20) == 0)

---------------------------------------------------------------------------
-- Alter, Name, Geschlecht, Leiden
---------------------------------------------------------------------------
Check('Alter: Welpe', CL.AgeStage(C.Age, now - DAY, now) == 'puppy')
Check('Alter: erwachsen ab PuppyDays', CL.AgeStage(C.Age, now - C.Age.PuppyDays * DAY, now) == 'adult')
Check('Alter: Geburt in der Zukunft = 0 Tage', CL.AgeDays(now + DAY, now) == 0)

Check('Name: gueltig', CL.ValidName('Rex', 2, 20) == 'Rex')
Check('Name: Leerzeichen bereinigt', CL.ValidName('  Old   Blue  ', 2, 20) == 'Old Blue')
Check('Name: Umlaute erlaubt', CL.ValidName('Bärli', 2, 20) == 'Bärli')
Check('Name: Bindestrich, Punkt, Apostroph', CL.ValidName("O'Malley-Jr.", 2, 20) == "O'Malley-Jr.")
Check('Name: zu kurz/zu lang', CL.ValidName('A', 2, 20) == nil and CL.ValidName(string.rep('x', 21), 2, 20) == nil)
Check('Name: keine Markup-/Steuerzeichen', CL.ValidName('<b>Rex</b>', 2, 20) == nil and CL.ValidName('Rex\n', 2, 20) == 'Rex'
    and CL.ValidName('Re\0x', 2, 20) == nil)
Check('Name: kein Text', CL.ValidName(42, 2, 20) == nil and CL.ValidName(nil) == nil)
Check('Geschlecht', CL.ValidGender('male') == 'male' and CL.ValidGender('female') == 'female' and CL.ValidGender('gelding') == nil)

local na = CL.NormAilments({ 'worms', 'sick', 'worms', 'plague', 42 }, C.Ailments)
Check('Leiden: nur bekannte, ohne Doppelte, sortiert', #na == 2 and na[1] == 'sick' and na[2] == 'worms')
Check('Leiden: kein Table', #CL.NormAilments('sick', C.Ailments) == 0)
Check('Leiden: vorhanden', CL.HasAilment(na, 'sick') and not CL.HasAilment(na, 'infection') and not CL.HasAilment(nil, 'sick'))

---------------------------------------------------------------------------
-- Wert und Rueckkauf
---------------------------------------------------------------------------
local adult = now - 30 * DAY
local street = C.Breeds.street.price
Check('Wert: erwachsen, ungeschult = Rassenpreis', CL.Value(C, { breed = 'street', birth_at = adult, obedience = 0 }, now) == street)
Check('Wert: voll ausgebildet = 1,5x', CL.Value(C, { breed = 'street', birth_at = adult, obedience = 100 }, now) == math.floor(street * 1.5))
Check('Wert: Gehorsam ueber 100 zaehlt nicht mehr', CL.Value(C, { breed = 'street', birth_at = adult, obedience = 500 }, now) == math.floor(street * 1.5))
Check('Wert: Welpe 0,6x', CL.Value(C, { breed = 'street', birth_at = now, obedience = 0 }, now) == math.floor(street * 0.6))
Check('Wert: Leiden mindern', CL.Value(C, { breed = 'street', birth_at = adult, obedience = 0, ailments = { 'sick', 'worms' } }, now) == math.floor(street * 0.8))
Check('Wert: hoechstens halbiert durch Leiden', CL.Value(C, { breed = 'street', birth_at = adult, obedience = 0,
    ailments = { 'a', 'b', 'c', 'd', 'e', 'f', 'g' } }, now) == math.floor(street * 0.5))
Check('Wert: unbekannte Rasse', CL.Value(C, { breed = 'wolf', birth_at = adult, obedience = 0 }, now) == 1000)
Check('Wert: mindestens 100', CL.Value({ Breeds = { tiny = { price = 10 } }, Age = C.Age }, { breed = 'tiny', birth_at = adult }, now) == 100)
Check('Rueckkauf: Faktor', CL.Buyback(C, 1000) == math.floor(1000 * C.Trade.BuybackFactor) and CL.Buyback(C, -5) == 0)

-- Kaufen, voll ausbilden, zurueckverkaufen: nie ein Gewinn; ein Rueckkauf passt immer in die Tageskappe
local arbOk, capOk, info = true, true, {}
for key, b in pairs(C.Breeds) do
    local best = CL.Buyback(C, CL.Value(C, { breed = key, birth_at = adult, obedience = 100 }, now))
    if best >= b.price then arbOk = false info[#info + 1] = key end
    if best > C.Trade.BuybackDailyCap then capOk = false info[#info + 1] = key .. ' (Kappe)' end
end
Check('Arbitrage: Rueckkauf bleibt unter dem Kaufpreis, auch voll ausgebildet', arbOk, table.concat(info, ', '))
Check('Rueckkauf: jeder Hund passt in die Tageskappe', capOk, table.concat(info, ', '))

---------------------------------------------------------------------------
-- Ausbildung
---------------------------------------------------------------------------
local o1, g1 = CL.TrainStep(10, 0, 1.0, 6)
Check('Ausbildung: Zuwachs = Wurf * Lerntempo', o1 == 16 and g1 == 6)
local o2, g2 = CL.TrainStep(10, 50, 1.0, 6)
Check('Ausbildung: +1 ab Bindung 50', o2 == 17 and g2 == 7)
local _, g3 = CL.TrainStep(10, 0, 1.2, 5)
Check('Ausbildung: Lerntempo gerundet', g3 == 6)
local _, g4 = CL.TrainStep(10, 0, 0.1, 1)
Check('Ausbildung: mindestens 1', g4 == 1)
Check('Ausbildung: hoechstens 100', CL.TrainStep(97, 80, 1.2, 9) == 100)
Check('Ausbildung: ungueltiger Gehorsam begrenzt', CL.TrainStep(-40, 0, 1, 4) == 4 and CL.TrainStep(400, 0, 1, 4) == 100)
local okT, leftT = CL.TrainReady(now - 120, now, 10)
Check('Ausbildung: Pause laeuft', okT == false and leftT == 480)
Check('Ausbildung: Pause vorbei', CL.TrainReady(now - 600, now, 10) == true)

local u = CL.Unlocked(C.Unlock, 25)
Check('Befehle: freigeschaltet bis Gehorsam 25', u.follow and u.sit and u.stay and not u.guard)
local u0 = CL.Unlocked(C.Unlock, 0)
Check('Befehle: Folgen immer, sonst nichts', u0.follow and not u0.sit and not u0.stay and not u0.guard)
Check('Befehle: alles bei 100', CL.Unlocked(C.Unlock, 100).guard == true)

-- Zuwachs je Einheit liegt fuer jede Rasse in einem vernuenftigen Rahmen
local gainOk = true
for _, b in pairs(C.Breeds) do
    local _, gLo = CL.TrainStep(0, 0, b.learn, C.Training.Gain[1])
    local _, gHi = CL.TrainStep(0, 100, b.learn, C.Training.Gain[2])
    if gLo < 1 or gHi > 15 then gainOk = false end
end
Check('Ausbildung: Zuwachs je Einheit 1..15 fuer alle Rassen', gainOk)

---------------------------------------------------------------------------
-- Faehrte (K9)
---------------------------------------------------------------------------
local keep = 600
local crumbs = {}
for i = 1, 5 do CL.PushCrumb(crumbs, { t = now - 1000 + i * 10, x = i, y = 0, z = 0 }, now, 2000) end
Check('Spur: Punkte werden angehaengt', #crumbs == 5 and crumbs[5].x == 5)
CL.PushCrumb(crumbs, { t = now, x = 6, y = 0, z = 0 }, now, keep)
Check('Spur: alte Punkte vorne entfernt', #crumbs == 1 and crumbs[1].x == 6 and crumbs[2] == nil)
local mixed = { { t = now - 700, x = 1 }, { t = now - 500, x = 2 }, { t = now - 650, x = 3 } }
CL.PushCrumb(mixed, { t = now, x = 4 }, now, keep)
Check('Spur: nur zusammenhaengende alte Punkte am Anfang', #mixed == 3 and mixed[1].x == 2 and mixed[3].x == 4)

local K = C.K9
local function walk(key, startT, x0, step, n)
    local l = {}
    for i = 0, n - 1 do l[#l + 1] = { t = startT + i * K.SampleSeconds, x = x0 + i * step, y = 0, z = 0 } end
    return l
end
local here = { x = 0, y = 0, z = 0 }
-- Schrittweite 15 > PickRadius: nur der erste Punkt liegt am Hund
local trail = CL.Trail({ fluechtig = walk('f', now - 300, 0, 15, 30) }, here, now, K, nil)
Check('Faehrte: Spur gefunden', trail ~= nil and #trail.points > 0)
Check('Faehrte: juengste Punkte fehlen (MinAge)', trail and #trail.points == 28 and trail.points[#trail.points].x == 27 * 15)
Check('Faehrte: Alter der Spur', trail and trail.age == 300)
-- Schrittweite 5: drei Punkte am Hund (x = 0, 5, 10); die Spur beginnt am juengsten davon
local near = CL.Trail({ fluechtig = walk('f', now - 300, 0, 5, 30) }, here, now, K, nil)
Check('Faehrte: beginnt am zuletzt passierten Punkt in der Naehe', near and near.points[1].x == 10 and near.age == 280 and #near.points == 26)
Check('Faehrte: keine eigene Spur', CL.Trail({ ich = walk('i', now - 300, 0, 5, 30) }, here, now, K, 'ich') == nil)
Check('Faehrte: zu weit weg', CL.Trail({ a = walk('a', now - 300, 100, 5, 30) }, here, now, K, nil) == nil)
Check('Faehrte: zu frisch (keine Live-Ortung)', CL.Trail({ a = { { t = now - 5, x = 0, y = 0, z = 0 } } }, here, now, K, nil) == nil)
Check('Faehrte: zu alt', CL.Trail({ a = { { t = now - K.KeepSeconds - 1, x = 0, y = 0, z = 0 } } }, here, now, K, nil) == nil)
local long = CL.Trail({ a = walk('a', now - 590, 0, 1, 59) }, here, now, K, nil)
Check('Faehrte: hoechstens MaxPoints', long and #long.points == K.MaxPoints)
-- zwei Spuren am selben Ort: die juengere zaehlt
local two = CL.Trail({ alt = walk('alt', now - 500, 0, 5, 5), neu = walk('neu', now - 200, 0, -15, 10) }, here, now, K, nil)
Check('Faehrte: juengste passende Spur gewinnt', two and two.age == 200 and two.points[2].x == -15)
Check('Faehrte: z zaehlt beim Abstand', CL.Trail({ a = { { t = now - 100, x = 0, y = 0, z = 50 } } }, here, now, K, nil) == nil)

---------------------------------------------------------------------------
-- Konfiguration
---------------------------------------------------------------------------
local breedOk, breedInfo, inOrder = true, {}, {}
for _, k in ipairs(C.BreedOrder) do
    if inOrder[k] or not C.Breeds[k] then breedOk = false breedInfo[#breedInfo + 1] = k .. ' (Reihenfolge)' end
    inOrder[k] = true
end
for k, b in pairs(C.Breeds) do
    if not inOrder[k] then breedOk = false breedInfo[#breedInfo + 1] = k .. ' (fehlt in BreedOrder)' end
    if b.model ~= b.model:lower() or b.model:sub(1, #K.ModelPrefix) ~= K.ModelPrefix then breedOk = false breedInfo[#breedInfo + 1] = k .. ' (Modell)' end
    if not (math.tointeger(b.price) and b.price > 0) or not (b.learn and b.learn > 0) then breedOk = false breedInfo[#breedInfo + 1] = k .. ' (Preis/Lerntempo)' end
end
Check('Konfig: Rassen schluessig', breedOk, table.concat(breedInfo, ', '))
Check('Konfig: Folgen ist ab Gehorsam 0 frei', C.Unlock.follow == 0)
Check('Konfig: Grenzen', C.Limits.MaxOut <= C.Limits.MaxDogs and C.Limits.NameMin >= 2 and C.Limits.NameMax <= 24)
Check('Konfig: Rueckkauf erst nach Mindestbesitz', C.Trade.BuybackMinOwnedHours > 0 and C.Trade.BuybackFactor < 1)
Check('Konfig: Spur - Mindestalter < Aufbewahrung, Abstand plausibel', K.MinAgeSeconds < K.KeepSeconds and K.SampleSeconds > 0
    and K.MaxPoints * K.SampleSeconds <= K.KeepSeconds and K.PickRadius > 0)

local items = readAll('resources/[ox]/ox_inventory/data/items.lua')
local function hasItem(name) return type(name) == 'string' and items:find("%['" .. name .. "'%]") ~= nil end
local missing = {}
local function need(name, where) if not hasItem(name) then missing[#missing + 1] = tostring(name) .. ' (' .. where .. ')' end end
for item in pairs(C.Care.Food) do need(item, 'Futter') end
need(C.Care.Brush.item, 'Buerste')
need(C.Downed.Reviver, 'Aufpaeppeln')
need(C.Training.Treat, 'Leckerli')
need(C.Papers.Item, 'Papiere')
Check('Konfig: Items existieren', #missing == 0, table.concat(missing, ', '))
Check('Konfig: Leckerli ist auch Futter', C.Care.Food[C.Training.Treat] ~= nil)

local bridgeCfg = readAll('resources/[rm]/rm_core_bridge/config.lua')
local cityOk, cityInfo = true, {}
for key, k in pairs(C.Kennels) do
    if not bridgeCfg:find('\n%s+' .. k.city .. '%s*=') then cityOk = false cityInfo[#cityInfo + 1] = key end
end
Check('Konfig: Zwinger-Staedte bekannt', cityOk, table.concat(cityInfo, ', '))

local savedConfig = Config
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Check('Capabilities: Ausbildung und Spuerhund existieren', Capabilities[C.Training.Cap] ~= nil and Capabilities[K.Cap] ~= nil)
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
-- Jeder Beruf mit law.k9 hat einen Spuerhund im Dienst-Pool, den der niedrigste Rang mit dem Recht auch holen darf
local k9Ok, k9Info, k9Jobs = true, {}, 0
for key, p in pairs(Presets) do
    local first
    for _, g in ipairs(p.grades or {}) do
        if g.caps and g.caps[K.Cap] and (not first or g.grade < first) then first = g.grade end
    end
    if first then
        k9Jobs = k9Jobs + 1
        local dogOk = false
        for _, pool in ipairs(p.pools or {}) do
            if pool.type == 'animal' and type(pool.model) == 'string' and pool.model:lower():sub(1, #K.ModelPrefix) == K.ModelPrefix
                and (pool.minGrade or 0) <= first then dogOk = true end
        end
        if not dogOk then k9Ok = false k9Info[#k9Info + 1] = key end
    end
end
Check('Preset: Spuerhund-Recht nur mit Hund im Dienst-Pool', k9Ok and k9Jobs > 0, table.concat(k9Info, ', '))
Check('Preset: Sheriff-Probezeit (Rang 0) ohne Spuerhund', Presets.sheriff and Presets.sheriff.grades[1].caps[K.Cap] == nil)
local trainers = 0
for _, p in pairs(Presets) do
    for _, g in ipairs(p.grades or {}) do if g.caps and g.caps[C.Training.Cap] then trainers = trainers + 1 break end end
end
Check('Preset: mindestens ein Beruf bildet fremde Hunde aus', trainers > 0)
Config = savedConfig
