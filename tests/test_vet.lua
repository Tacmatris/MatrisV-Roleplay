-- Tests: rm_vet_breeding/shared/logic.lua (Vererbung, Zucht-Voraussetzungen, Selbst-Beurkundung, Behandlungen)
-- und Konfiguration (Items, Praxen, Leiden aus rm_stables/rm_companions, Capabilities, Preset)
SetTestResource('rm_vet_breeding')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
Config = nil
dofile('resources/[rm]/rm_stables/config.lua')
local SC = Config
Config = nil
dofile('resources/[rm]/rm_companions/config.lua')
local CC = Config
Config = nil
dofile('resources/[rm]/rm_vet_breeding/config.lua')
dofile('resources/[rm]/rm_vet_breeding/shared/logic.lua')
local VL = VetLogic
local C = Config
local B = C.Breeding
local now = 1700000000

local function fixed(v) return function() return v end end

---------------------------------------------------------------------------
-- Vererbung
---------------------------------------------------------------------------
local base = { health = 50, stamina = 50, speed = 50, accel = 50 }
local s = { health = 60, stamina = 40, speed = 70, accel = 50 }
local d = { health = 40, stamina = 60, speed = 50, accel = 50 }
local f = VL.Inherit(s, d, base, fixed(0.5), 6, 20)
Check('Vererbung: Mittelwert ohne Mutation', f.health == 50 and f.stamina == 50 and f.speed == 60 and f.accel == 50)
local up = VL.Inherit(s, d, base, fixed(0.9999), 6, 20)
Check('Vererbung: Mutation nach oben begrenzt', up.speed == 66)
local down = VL.Inherit(s, d, base, fixed(0), 6, 20)
Check('Vererbung: Mutation nach unten', down.speed == 54)
Check('Vererbung: fehlende Werte = 50', VL.Inherit(nil, {}, base, fixed(0.5), 0, 20).health == 50)
local top = { health = 100, stamina = 100, speed = 100, accel = 100 }
local capped = VL.Inherit(top, top, base, fixed(0.9999), 6, 20)
Check('Vererbung: Deckel Grundwert + MaxAboveBase', capped.health == 70 and capped.speed == 70)
Check('Vererbung: nie ueber 100', VL.Inherit(top, top, { health = 95 }, fixed(0.9999), 50, 100).health == 100)
Check('Vererbung: nie unter 0', VL.Inherit({ health = 0 }, { health = 0 }, base, fixed(0), 50, 20).health == 0)

-- Zucht-Schleife: auch nach 50 Generationen mit Glueck bleibt jedes Fohlen unter dem Deckel
local line, okLine = { health = 50, stamina = 50, speed = 50, accel = 50 }, true
for _ = 1, 50 do
    line = VL.Inherit(line, line, base, fixed(0.9999), B.Mutation, B.MaxAboveBase)
    for _, k in ipairs(VL.STATS) do if line[k] > base[k] + B.MaxAboveBase then okLine = false end end
end
Check('Vererbung: Zuchtlinie kann Werte nicht hochzuechten', okLine and line.speed == 50 + B.MaxAboveBase)

Check('Fohlen: Modell von Mutter oder Vater', VL.FoalModel('hengst', 'stute', fixed(0.1)) == 'stute' and VL.FoalModel('hengst', 'stute', fixed(0.9)) == 'hengst')
Check('Fohlen: Geschlecht', VL.FoalGender(fixed(0.1)) == 'mare' and VL.FoalGender(fixed(0.9)) == 'stallion')
Check('Fohlen: Generation', VL.Generation(2, 5) == 6 and VL.Generation(nil, 0) == 1 and VL.Generation(255, 1) == 255)
local fn = VL.FoalName('Wüstenwind von Saint Denis')
Check('Fohlen: Name hoechstens 24 Bytes', #fn <= 24)
Check('Fohlen: Name ohne zerschnittenes UTF-8', not fn:find('[\192-\255]$'))
Check('Fohlen: Name ohne Mutter', VL.FoalName(nil) == 'Fohlen von Unbekannt')

---------------------------------------------------------------------------
-- Zucht-Voraussetzungen
---------------------------------------------------------------------------
local function pub(id, gender, extra)
    local h = { id = id, gender = gender, stage = 'adult', ailments = {}, breed = 'kentucky' }
    for k, v in pairs(extra or {}) do h[k] = v end
    return h
end
local mare, stallion = pub(1, 'mare'), pub(2, 'stallion')
local function why(m, st, lf, lc, preg, cfg)
    local ok, r = VL.CanBreed(cfg or B, m, st, now, lf, lc, preg)
    return ok and 'ok' or r
end
Check('Zucht: gueltig', why(mare, stallion) == 'ok')
Check('Zucht: fehlendes Tier', why(nil, stallion) == 'invalid_input')
Check('Zucht: dasselbe Tier', why(mare, pub(1, 'stallion')) == 'invalid_input')
Check('Zucht: keine Stute', why(pub(1, 'stallion'), stallion) == 'not_a_mare')
Check('Zucht: Wallach deckt nicht', why(mare, pub(2, 'gelding')) == 'not_a_stallion')
Check('Zucht: zu jung', why(pub(1, 'mare', { stage = 'yearling' }), stallion) == 'too_young')
Check('Zucht: krank', why(mare, pub(2, 'stallion', { ailments = { 'worms' } })) == 'not_healthy')
Check('Zucht: bereits traechtig', why(mare, stallion, 0, 0, true) == 'already_pregnant')
Check('Zucht: Stute nach dem Abfohlen gesperrt', why(mare, stallion, now - 86400) == 'mare_cooldown')
Check('Zucht: Stute nach der Sperre frei', why(mare, stallion, now - B.MareCooldownDays * 86400) == 'ok')
Check('Zucht: Hengst gesperrt', why(mare, stallion, 0, now - 3600) == 'stallion_cooldown')
local same = setmetatable({ SameBreedOnly = true }, { __index = B })
Check('Zucht: gleiche Rasse (wenn verlangt)', why(mare, pub(2, 'stallion', { breed = 'arabian' }), 0, 0, false, same) == 'breed_mismatch')
Check('Zucht: Rassen gemischt (Standard)', why(mare, pub(2, 'stallion', { breed = 'arabian' })) == 'ok')

---------------------------------------------------------------------------
-- Kein Selbst-Beurkunden (Double-Signoff-Bypass)
---------------------------------------------------------------------------
Check('Beurkundung: eigene Stute', VL.SelfApproval('c1', 'L1', 'c1', 'c2', 'L1', 'L2') == true)
Check('Beurkundung: eigener Hengst', VL.SelfApproval('c1', 'L1', 'c3', 'c1', 'L3', 'L1') == true)
Check('Beurkundung: Zweitcharakter (gleiche Lizenz)', VL.SelfApproval('c9', 'L1', 'c2', 'c3', 'L1', 'L3') == true)
Check('Beurkundung: fremde Tiere', VL.SelfApproval('c9', 'L9', 'c2', 'c3', 'L2', 'L3') == false)
Check('Beurkundung: leere Lizenz zaehlt nicht', VL.SelfApproval('c9', '', 'c2', 'c3', '', '') == false)

---------------------------------------------------------------------------
-- Behandlungen und Gebuehren
---------------------------------------------------------------------------
Check('Behandlung: Pferd lahm', VL.Treatment(C.Treatments, 'horse', 'lame').item == 'vet_bandage')
Check('Behandlung: Hund krank', VL.Treatment(C.Treatments, 'dog', 'sick').item == 'tonic_dog_medicine')
Check('Behandlung: unbekannt', VL.Treatment(C.Treatments, 'dog', 'lame') == nil and VL.Treatment(C.Treatments, 'cat', 'sick') == nil)
Check('NPC-Tierarzt: Gebuehr je Leiden', VL.NpcFee(2500, { 'a', 'b' }) == 5000 and VL.NpcFee(2500, nil) == 0)

---------------------------------------------------------------------------
-- Konfiguration
---------------------------------------------------------------------------
local function readAll(path)
    local fh = io.open(path, 'r')
    local t = fh and fh:read('a') or ''
    if fh then fh:close() end
    return t
end
local items = readAll('resources/[ox]/ox_inventory/data/items.lua')
local missing = {}
local function need(name, where) if type(name) ~= 'string' or not items:find("%['" .. name .. "'%]") then missing[#missing + 1] = tostring(name) .. ' (' .. where .. ')' end end
for species, list in pairs(C.Treatments) do
    for ail, t in pairs(list) do
        need(t.item, species .. '.' .. ail)
        if not (t.seconds and t.seconds > 0 and t.label) then missing[#missing + 1] = species .. '.' .. ail .. ' (Dauer/Text)' end
    end
end
need(B.CertItem, 'Deckschein')
Check('Konfig: Items existieren', #missing == 0, table.concat(missing, ', '))

local cover, coverInfo = true, {}
for ail in pairs(SC.Ailments) do
    if not C.Treatments.horse[ail] then cover = false coverInfo[#coverInfo + 1] = 'Pferd ' .. ail end
    if not C.AilmentLabels[ail] then cover = false coverInfo[#coverInfo + 1] = 'Text ' .. ail end
end
for ail in pairs(CC.Ailments) do
    if not C.Treatments.dog[ail] then cover = false coverInfo[#coverInfo + 1] = 'Hund ' .. ail end
    if not C.AilmentLabels[ail] then cover = false coverInfo[#coverInfo + 1] = 'Text ' .. ail end
end
for ail in pairs(C.Treatments.horse) do if not SC.Ailments[ail] then cover = false coverInfo[#coverInfo + 1] = 'unbekannt Pferd ' .. ail end end
for ail in pairs(C.Treatments.dog) do if not CC.Ailments[ail] then cover = false coverInfo[#coverInfo + 1] = 'unbekannt Hund ' .. ail end end
Check('Konfig: jedes Leiden behandelbar (Pferd und Hund)', cover, table.concat(coverInfo, ', '))

local bridgeCfg = readAll('resources/[rm]/rm_core_bridge/config.lua')
local clinicOk, clinicInfo = true, {}
for key, cl in pairs(C.Clinics) do
    if not SC.Stables[cl.stable] then clinicOk = false clinicInfo[#clinicInfo + 1] = key .. ' (Stall)' end
    if not bridgeCfg:find('\n%s+' .. cl.city .. '%s*=') then clinicOk = false clinicInfo[#clinicInfo + 1] = key .. ' (Stadt)' end
end
Check('Konfig: Praxen mit Stall und Stadt', clinicOk, table.concat(clinicInfo, ', '))
Check('Konfig: Rechnungsgrenzen', C.Bills.Min > 0 and C.Bills.Max > C.Bills.Min and C.Bills.MaxOpenPerOwner > 0)
Check('Konfig: Deckel ueber Grundwert', B.MaxAboveBase > 0 and B.MaxAboveBase <= 30 and B.Mutation >= 0)

local savedConfig = Config
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Check('Konfig: Capabilities existieren', Capabilities['vet.treat'] ~= nil and Capabilities['vet.bill'] ~= nil and Capabilities['vet.breed_certify'] ~= nil)
Check('Capability: Rechnung hat max_amount', Capabilities['vet.bill'].params and Capabilities['vet.bill'].params.max_amount ~= nil)
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local p = Presets[C.Job]
local seeded = {}
for _, k in ipairs(PresetSeedOrder or {}) do seeded[k] = true end
local billOk, boss, certQuota = true, false, false
for _, g in ipairs(p and p.grades or {}) do
    for c, params in pairs(g.caps) do
        if c == 'vet.bill' and not ((params.max_amount or 0) > 0 and params.max_amount <= C.Bills.Max) then billOk = false end
        if c == 'vet.breed_certify' and params.max_uses then certQuota = true end
    end
    if g.boss then boss = true end
end
Check('Presets: Tierarzt angelegt mit Leitung', p ~= nil and seeded[C.Job] == true and boss)
Check('Presets: Rechnungen mit Obergrenze <= Konfig', billOk)
Check('Presets: Beurkundung mit Tagesquote', certQuota)
Check('Presets: Gehilfe beurkundet nicht', p and not p.grades[1].caps['vet.breed_certify'])
Config = savedConfig
