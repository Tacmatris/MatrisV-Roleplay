-- Tests: rm_wrangler/shared/logic.lua (Herden-Auswahl, Werte, Spawnpunkte, Preise, Zureiten, Status)
-- und Konfiguration (Modelle in rm_stables bekannt, Preise ohne Arbitrage, Items, Koppeln, Capabilities, Preset)
SetTestResource('rm_wrangler')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
Config = nil
dofile('resources/[rm]/rm_stables/config.lua')
dofile('resources/[rm]/rm_stables/shared/logic.lua')
local SC, SL = Config, StablesLogic
Config = nil
dofile('resources/[rm]/rm_wrangler/config.lua')
dofile('resources/[rm]/rm_wrangler/shared/logic.lua')
local WL = WranglerLogic
local C = Config
local now = 1700000000

local function readAll(path)
    local f = io.open(path, 'r')
    local t = f and f:read('a') or ''
    if f then f:close() end
    return t
end

---------------------------------------------------------------------------
-- Gewichtete Auswahl
---------------------------------------------------------------------------
local list = { { id = 'a', weight = 70 }, { id = 'b', weight = 20 }, { id = 'c', weight = 10 } }
Check('Auswahl: unteres Ende', WL.PickWeighted(list, 0).id == 'a')
Check('Auswahl: Grenze a/b', WL.PickWeighted(list, 0.6999).id == 'a' and WL.PickWeighted(list, 0.7).id == 'b')
Check('Auswahl: Grenze b/c', WL.PickWeighted(list, 0.8999).id == 'b' and WL.PickWeighted(list, 0.9).id == 'c')
Check('Auswahl: oberes Ende', WL.PickWeighted(list, 0.99999).id == 'c')
Check('Auswahl: leere/ungueltige Liste', WL.PickWeighted({}, 0.5) == nil and WL.PickWeighted(nil, 0.5) == nil)
Check('Auswahl: nur Gewicht 0', WL.PickWeighted({ { id = 'x', weight = 0 } }, 0.5) == nil)
Check('Auswahl: negatives Gewicht zaehlt nicht', WL.PickWeighted({ { id = 'x', weight = -50 }, { id = 'y', weight = 10 } }, 0).id == 'y')

-- Verteilung ueber viele gleichmaessige Wuerfe
local hits = { a = 0, b = 0, c = 0 }
for i = 0, 9999 do hits[WL.PickWeighted(list, i / 10000).id] = hits[WL.PickWeighted(list, i / 10000).id] + 1 end
Check('Auswahl: Verteilung entspricht den Gewichten', hits.a == 7000 and hits.b == 2000 and hits.c == 1000)

---------------------------------------------------------------------------
-- Werte eines Wildpferds
---------------------------------------------------------------------------
local base = { health = 60, stamina = 55, speed = 50, accel = 95 }
local lo = WL.RollStats(base, { -12, 6 }, 10, function(a, b) return a end)
local hi = WL.RollStats(base, { -12, 6 }, 10, function(a, b) return b end)
Check('Werte: unteres Ende = Grundwert + lo', lo.health == 48 and lo.speed == 38)
Check('Werte: oberes Ende = Grundwert + hi', hi.health == 66 and hi.speed == 56)
local big = WL.RollStats(base, { 0, 40 }, 10, function(a, b) return b end)
Check('Werte: Deckel Grundwert + StatMaxAboveBase', big.health == 70 and big.stamina == 65)
Check('Werte: Deckel nie ueber 100', big.accel == 100)
local low = WL.RollStats({ health = 3 }, { -40, -20 }, 10, function(a, b) return a end)
Check('Werte: mindestens 1', low.health == 1)
Check('Werte: fehlende Grundwerte = 50', low.speed == 10)
local swapped = WL.RollStats(base, { 6, -12 }, 10, function(a, b) return a end)
Check('Werte: vertauschte Spanne wird sortiert', swapped.health == 48)
Check('Werte: negatives maxAbove = 0', WL.RollStats(base, { 5, 5 }, -3, function() return 5 end).health == 60)
local seen = {}
for _, k in ipairs(WL.STATS) do seen[k] = true end
Check('Werte: genau vier Schluessel', seen.health and seen.stamina and seen.speed and seen.accel and #WL.STATS == 4)

-- Alle Herden mit allen Stufen: nie ueber dem Deckel
local capOk, capInfo = true, {}
for hk, herd in pairs(C.Herds) do
    for _, e in ipairs(herd.horses) do
        local breed = SL.ModelBreed(SC, e.model)
        local b = breed and SC.Breeds[breed]
        local tier = C.Tiers[e.tier]
        if b and tier then
            local top = WL.RollStats(b.stats, tier.stats, C.StatMaxAboveBase, function(_, z) return z end)
            for _, k in ipairs(WL.STATS) do
                if top[k] > math.min(100, b.stats[k] + C.StatMaxAboveBase) then capOk = false capInfo[#capInfo + 1] = hk .. ':' .. e.model end
            end
        end
    end
end
Check('Werte: Wildfaenge bleiben unter Rassen-Grundwert + Deckel', capOk, table.concat(capInfo, ', '))

Check('Geschlecht', WL.Gender(0.1) == 'stallion' and WL.Gender(0.5) == 'mare' and WL.Gender(nil) == 'stallion')
Check('Name: Auswahl', WL.PickName({ 'A', 'B', 'C' }, 0) == 'A' and WL.PickName({ 'A', 'B', 'C' }, 0.99) == 'C')
Check('Name: r = 1 bleibt in der Liste', WL.PickName({ 'A', 'B' }, 1) == 'B')
Check('Name: leere Liste', WL.PickName({}, 0.5) == 'Wildfang' and WL.PickName(nil, 0.5) == 'Wildfang')

---------------------------------------------------------------------------
-- Spawnpunkte
---------------------------------------------------------------------------
local inside = true
for i = 0, 20 do
    for j = 0, 20 do
        local x, y = WL.PointInCircle(100, -50, 30, i / 20 * 0.9999, j / 20)
        if (x - 100) ^ 2 + (y + 50) ^ 2 > 30 * 30 + 1e-6 then inside = false end
    end
end
Check('Spawn: Punkt liegt im Kreis', inside)
local cx, cy = WL.PointInCircle(10, 20, 50, 0, 0.3)
Check('Spawn: r1 = 0 ist der Mittelpunkt', cx == 10 and cy == 20)
local ex, ey = WL.PointInCircle(0, 0, 40, 0.25, 0)
Check('Spawn: gleichverteilt (sqrt): r1 = 0,25 -> halber Radius', math.abs(ex - 20) < 1e-9 and math.abs(ey) < 1e-9)
local players = { { x = 0, y = 0 }, { x = 200, y = 0 } }
Check('Spawn: weit genug von allen Spielern', WL.FarFromAll(100, 0, players, 60) == true)
Check('Spawn: zu nah an einem Spieler', WL.FarFromAll(150, 0, players, 60) == false)
Check('Spawn: genau auf dem Mindestabstand erlaubt', WL.FarFromAll(60, 0, { { x = 0, y = 0 } }, 60) == true)
Check('Spawn: ohne Spieler', WL.FarFromAll(0, 0, nil, 60) == true)

---------------------------------------------------------------------------
-- Preise, Zureiten, Ruhezeit, Status
---------------------------------------------------------------------------
local pr = WL.Prices(10000, C.Sale)
Check('Preise: aus dem Wert', pr.npc == 4000 and pr.stables == 6000 and pr.keep == 7000)
Check('Preise: Reihenfolge Haendler < Stall < Uebernahme', pr.npc < pr.stables and pr.stables < pr.keep)
local neg = WL.Prices(-500, C.Sale)
Check('Preise: negativer Wert = 0', neg.npc == 0 and neg.stables == 0 and neg.keep == 0)
Check('Preise: abgerundet (ganze Cent)', WL.Prices(9999, C.Sale).npc == 3999 and math.type(WL.Prices(9999, C.Sale).keep) == 'integer')

local p1, done1 = WL.BreakStep(36, true, 24, 4)
Check('Zureiten: Erfolg', p1 == 60 and done1 == false)
local p2 = WL.BreakStep(36, false, 24, 4)
Check('Zureiten: Fehlschlag gibt wenig', p2 == 40)
local p3, done3 = WL.BreakStep(90, true, 30, 4)
Check('Zureiten: fertig bei 100, nicht darueber', p3 == 100 and done3 == true)
Check('Zureiten: negativer Zuwachs = 0', WL.BreakStep(50, true, -20, 4) == 50)
Check('Zureiten: Fortschritt ausserhalb 0..100 wird begrenzt', WL.BreakStep(250, false, 0, 0) == 100 and WL.BreakStep(-30, false, 0, 0) == 0)
local okR, leftR = WL.SessionReady(now - 100, now, 300)
Check('Ruhezeit: laeuft noch', okR == false and leftR == 200)
Check('Ruhezeit: vorbei', WL.SessionReady(now - 300, now, 300) == true)
Check('Ruhezeit: noch nie zugeritten', WL.SessionReady(0, now, 300) == true)

Check('Status: Zureiten nur wild auf der Koppel', WL.Allowed('breakIn', 'corral') and not WL.Allowed('breakIn', 'broken'))
Check('Status: Verkauf/Uebernahme nur zugeritten', WL.Allowed('sellNpc', 'broken') and WL.Allowed('sellStables', 'broken') and WL.Allowed('keep', 'broken')
    and not WL.Allowed('sellNpc', 'corral') and not WL.Allowed('keep', 'corral'))
Check('Status: verkauft/uebernommen ist endgueltig', not WL.Allowed('sellNpc', 'sold') and not WL.Allowed('keep', 'kept') and not WL.Allowed('release', 'sold'))
Check('Status: Freilassen wild oder zugeritten', WL.Allowed('release', 'corral') and WL.Allowed('release', 'broken'))
Check('Status: unbekannte Aktion', WL.Allowed('dupe', 'broken') == false)
Check('Kappe: Rest', WL.CapLeft(25000, 30000) == 5000 and WL.CapLeft(40000, 30000) == 0)

---------------------------------------------------------------------------
-- Konfiguration
---------------------------------------------------------------------------
local modelOk, modelInfo = true, {}
for hk, herd in pairs(C.Herds) do
    local wsum = 0
    for _, e in ipairs(herd.horses) do
        wsum = wsum + (e.weight or 0)
        if e.model ~= e.model:lower() then modelOk = false modelInfo[#modelInfo + 1] = e.model .. ' (klein schreiben)' end
        if not SL.ModelBreed(SC, e.model) then modelOk = false modelInfo[#modelInfo + 1] = e.model .. ' (in rm_stables unbekannt)' end
        if not C.Tiers[e.tier] then modelOk = false modelInfo[#modelInfo + 1] = e.model .. ' (Stufe)' end
    end
    if wsum <= 0 or not (herd.max and herd.max > 0) or not (herd.radius and herd.radius > 0) then modelOk = false modelInfo[#modelInfo + 1] = hk end
end
Check('Konfig: Herden-Modelle in rm_stables bekannt', modelOk, table.concat(modelInfo, ', '))

local tierOk = true
for _, t in pairs(C.Tiers) do
    if not (t.stats and t.stats[1] <= t.stats[2]) then tierOk = false end
end
Check('Konfig: Stufen schluessig', tierOk)

-- Preise gegen rm_stables: kein Gewinn durch Uebernehmen und Weiterverkaufen an den Stall-Haendler
local S = C.Sale
Check('Arbitrage: Uebernahme ueber dem NPC-Ankauf des Stalls', S.KeepFactor > SC.Trade.BuybackFactor)
Check('Arbitrage: Stall-Ankauf im Rahmen des Stall-Betriebs', S.StablesFactor <= SC.Trade.JobBuyMaxFactor)
Check('Arbitrage: Haendler zahlt am wenigsten', S.NpcFactor < S.StablesFactor and S.StablesFactor < S.KeepFactor)
Check('Arbitrage: Uebernahme unter dem vollen Wert', S.KeepFactor < 1)
Check('Konfig: Tageskappen ganzzahlig und positiv', math.tointeger(S.NpcDailyCapJob) and math.tointeger(S.NpcDailyCapChar)
    and S.NpcDailyCapJob > 0 and S.NpcDailyCapChar > 0 and S.NpcDailyCapChar <= S.NpcDailyCapJob)

-- Welche Wildpferde kann der Haendler ueberhaupt kaufen? (bestes Tier je Modell, wie die Server-Pruefung 'too_valuable')
local function wildValue(model, tierKey, pick)
    local breed = SL.ModelBreed(SC, model)
    local b = SC.Breeds[breed]
    local st = WL.RollStats(b.stats, C.Tiers[tierKey].stats, C.StatMaxAboveBase, pick)
    return SL.HorseValue(SC, { breed = breed, model = model, stats = st, birth_at = now - 30 * 86400, ailments = {} }, now)
end
local npcMax = math.min(S.NpcDailyCapJob, S.NpcDailyCapChar)
local fitOk, fitInfo, rareTooValuable = true, {}, 0
for _, herd in pairs(C.Herds) do
    for _, e in ipairs(herd.horses) do
        if SL.ModelBreed(SC, e.model) then
            local best = WL.Prices(wildValue(e.model, e.tier, function(_, z) return z end), S).npc
            if best > npcMax then
                if e.tier == 'rare' then rareTooValuable = rareTooValuable + 1
                else fitOk = false fitInfo[#fitInfo + 1] = e.model end
            end
        end
    end
end
Check('Haendler: alle gewoehnlichen und seltenen Wildpferde verkaeuflich', fitOk, table.concat(fitInfo, ', '))
local corralSrc = readAll('resources/[rm]/rm_wrangler/server/corral.lua')
local appSrc = readAll('resources/[rm]/rm_wrangler/html/app.js')
Check('Haendler: zu wertvolle sehr seltene Tiere bekommen eine eigene Absage (kein irrefuehrendes Tageslimit)',
    rareTooValuable == 0 or (corralSrc:find("'too_valuable'", 1, true) ~= nil and appSrc:find('too_valuable:', 1, true) ~= nil
        and corralSrc:find('npcMax', 1, true) ~= nil), ('%d sehr seltene Modelle ueber %d Cent'):format(rareTooValuable, npcMax))
Check('Stall: Wert eines Wildpferds positiv', wildValue('a_c_horse_mustang_wildbay', 'common', function(a) return a end) >= 100)

local items = readAll('resources/[ox]/ox_inventory/data/items.lua') .. readAll('resources/[ox]/ox_inventory/data/weapons.lua')
local function hasItem(name) return type(name) == 'string' and items:find("%['" .. name .. "'%]") ~= nil end
local missing = {}
if not hasItem(C.Capture.Halter) then missing[#missing + 1] = tostring(C.Capture.Halter) end
for _, l in ipairs(C.Capture.Lassos) do if not hasItem(l) then missing[#missing + 1] = l end end
Check('Konfig: Halfter und Lassos existieren', #missing == 0, table.concat(missing, ', '))

local bridgeCfg = readAll('resources/[rm]/rm_core_bridge/config.lua')
local corralOk, corralInfo = true, {}
for key, c in pairs(C.Corrals) do
    if not SC.Stables[c.stable] then corralOk = false corralInfo[#corralInfo + 1] = key .. ' (Stall ' .. tostring(c.stable) .. ')' end
    if not bridgeCfg:find('\n%s+' .. c.city .. '%s*=') then corralOk = false corralInfo[#corralInfo + 1] = key .. ' (Stadt ' .. tostring(c.city) .. ')' end
    if not (c.radius and c.radius >= C.Lead.DeliverRadius) then corralOk = false corralInfo[#corralInfo + 1] = key .. ' (Radius)' end
end
Check('Konfig: Koppeln mit bekanntem Stall und Stadt', corralOk, table.concat(corralInfo, ', '))
Check('Konfig: Zureiten - Ruhezeit laenger als eine Einheit', C.Break.CooldownSec > C.Break.Seconds and C.Break.Gain[1] <= C.Break.Gain[2]
    and C.Break.FailGain < C.Break.Gain[1])
Check('Konfig: Fang-Ruhe nach Fehlversuch', C.Capture.SpookSeconds >= C.Capture.FailCooldownSec)
Check('Konfig: Spawn-Abstaende', C.Spawn.MinPlayerDistance > C.Spawn.MaxSpawnDistance and C.Spawn.RespawnSeconds > C.Spawn.SpawnGapSeconds)

local savedConfig = Config
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
Check('Capabilities: Fangen und Zureiten existieren', Capabilities[C.Capture.Cap] ~= nil and Capabilities[C.Break.Cap] ~= nil)
Presets = nil
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local seeded = {}
for _, k in ipairs(PresetSeedOrder or {}) do seeded[k] = true end
local p = Presets[C.Job]
local preOk, boss, quota = p ~= nil and seeded[C.Job] == true, false, true
for _, g in ipairs(p and p.grades or {}) do
    for c, params in pairs(g.caps) do
        if not Capabilities[c] then preOk = false end
        if c == C.Capture.Cap and not (params.max_uses and (params.max_uses.count or 0) > 0) then quota = false end
    end
    if g.boss then boss = true end
end
Check('Preset: Wildpferde-Faenger angelegt, Capabilities bekannt, Leitung', preOk and boss)
Check('Preset: Fangen immer mit Tagesquote', quota)
Check('Preset: Faenger (Rang 0) darf nicht zureiten/verkaufen', p and p.grades[1].caps[C.Capture.Cap] ~= nil and p.grades[1].caps[C.Break.Cap] == nil)
Check('Preset: Stall-Betrieb fuer den Ankauf vorhanden', Presets[S.StablesJob] ~= nil and S.StablesOwner == 'job:' .. S.StablesJob)
Config = savedConfig
