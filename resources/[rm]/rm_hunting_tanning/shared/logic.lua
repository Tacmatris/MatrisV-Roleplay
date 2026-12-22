--[[
    rm_hunting_tanning :: shared/logic.lua
    Reine Logik ohne Natives (Unit-Tests: tests/test_teil6.lua).
]]
HuntLogic = {}
local L = HuntLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end

--- Stufe 1..n aus Erfahrung
function L.Level(xp, levels)
    xp = tonumber(xp) or 0
    local lv = 1
    for i, need in ipairs(levels) do if xp >= need then lv = i end end
    return lv
end

function L.NextLevel(xp, levels)
    local lv = L.Level(xp, levels)
    return levels[lv + 1]
end

--- Qualitaetswert 0..~1.2 -> 'poor' | 'good' | 'perfect'
function L.QualityScore(level, knifeBonus, rnd, cfg)
    return (math.max(1, level or 1) - 1) * cfg.LevelWeight + (rnd or 0) * cfg.Random + (knifeBonus or 0)
end

function L.TierOf(score, cfg)
    if score >= cfg.Perfect then return 'perfect' end
    if score >= cfg.Good then return 'good' end
    return 'poor'
end

function L.PeltItem(pelt, tier) return ('pelt_%s_%s'):format(pelt, tier) end

--- 'pelt_bear_black_good' -> 'bear_black', 'good' ; 'pelt_legendary_bear' -> 'legendary_bear', 'legendary'
function L.ParsePelt(name)
    if type(name) ~= 'string' or name:sub(1, 5) ~= 'pelt_' then return nil end
    local legend = name:match('^pelt_legendary_([a-z_]+)$')
    if legend then return 'legendary_' .. legend, 'legendary' end
    local species, tier = name:match('^pelt_([a-z_]+)_(poor)$')
    if not species then species, tier = name:match('^pelt_([a-z_]+)_(good)$') end
    if not species then species, tier = name:match('^pelt_([a-z_]+)_(perfect)$') end
    if not species then return nil end
    return species, tier
end

function L.Contains(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

--- Gesetzeslage beim Erlegen. ctx = { licensed, season, taken (heute schon), quota }
--- Rueckgabe: legal (bool), Gruende (Liste)
function L.Legality(animal, ctx)
    local why = {}
    if animal.protected then why[#why + 1] = 'protected' end
    if not ctx.licensed then why[#why + 1] = 'no_license' end
    if L.Contains(animal.closed, ctx.season) then why[#why + 1] = 'closed_season' end
    local quota = animal.quota or ctx.defaultQuota or 0
    if quota > 0 and (ctx.taken or 0) >= quota then why[#why + 1] = 'over_quota' end
    return #why == 0, why
end

--- Anzahl mit Ertragsfaktor (rm_seasons); bei Faktor > 0 mindestens 1
function L.Scaled(n, factor)
    factor = tonumber(factor) or 1.0
    if factor <= 0 then return 0 end
    return math.max(1, math.floor(n * factor + 0.5))
end

--- Marktsaettigung: Einheiten verfallen mit Halbwertszeit; Faktor = max(min, 1 - perUnit * Einheiten)
function L.Decay(units, lastAt, now, halfLifeHours)
    units = tonumber(units) or 0
    if units <= 0 then return 0 end
    local dt = math.max(0, (now or 0) - (lastAt or 0))
    return units * 0.5 ^ (dt / (math.max(0.1, halfLifeHours) * 3600))
end

function L.SatFactor(units, cfg)
    return math.max(cfg.MinFactor, 1 - (units or 0) * cfg.PerUnit)
end

--- Stueckpreis in Cent (abgerundet)
function L.UnitPrice(base, qualityFactor, seasonFactor, satFactor, extra)
    local p = (base or 0) * (qualityFactor or 1) * (seasonFactor or 1) * (satFactor or 1) * (extra or 1)
    return math.max(0, math.floor(p))
end

--- Wie viele Stuecke passen noch in den Tagesdeckel? (unit Preis, have vorhanden, total bisher, left Rest)
function L.CapCount(unit, have, total, left)
    have = L.Int(have)
    if unit <= 0 then return have end
    local room = left - total
    if room <= 0 then return 0 end
    return math.min(have, math.floor(room / unit))
end

--- Bereit-Zeitpunkt einer Falle. hours Grundzeit, bait Faktor (<1 schneller), yield Saison-Ertrag (0 = nie)
function L.TrapReadyAt(placedAt, hours, bait, yield)
    yield = tonumber(yield) or 1.0
    if yield <= 0 then return nil end
    local secs = hours * 3600 * (bait or 1.0) / yield
    return math.floor(placedAt + secs)
end

--- Gewichtete Auswahl; rnd in [0, 1)
function L.Pick(list, rnd)
    local sum = 0
    for _, e in ipairs(list) do sum = sum + (e.w or 0) end
    if sum <= 0 then return nil end
    local x = (rnd or 0) * sum
    for _, e in ipairs(list) do
        x = x - (e.w or 0)
        if x < 0 then return e end
    end
    return list[#list]
end

--- Leere Falle? Grundchance geteilt durch Ertrag, gedeckelt auf 0..0.95
function L.EmptyChance(base, yield)
    yield = tonumber(yield) or 1.0
    if yield <= 0 then return 1.0 end
    return math.max(0, math.min(0.95, base / yield))
end

--- Leder-Ausbeute und Leder-Qualitaet je Fell-Stufe
local LEATHER_Q = { poor = 'poor', good = 'good', perfect = 'fine', legendary = 'master', hide = 'good' }
function L.TanYield(tier, count, yields)
    return (yields[tier] or 1) * math.max(0, L.Int(count)), LEATHER_Q[tier] or 'good'
end

function L.InZone(p, zones)
    for _, z in ipairs(zones or {}) do
        local dx, dy = p.x - z.coords.x, p.y - z.coords.y
        if dx * dx + dy * dy <= z.radius * z.radius then return true end
    end
    return false
end

function L.Dist2(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return dx * dx + dy * dy + dz * dz
end

function L.DayKey(t) return os.date('!%Y%m%d', t or os.time()) end

--- Unsigned-Hash fuer Modellvergleiche (GetHashKey/GetEntityModel liefern signierte Werte)
function L.U32(h)
    h = math.tointeger(tonumber(h) or 0) or 0
    return h % 0x100000000
end

--- Zielgruppe einer Ware im Handel: 'pelt' (mit Art + Stufe) | 'item' | nil
function L.TradeKey(name, trade)
    local species, tier = L.ParsePelt(name)
    if species and tier ~= 'legendary' and trade.Pelts[species] then return 'pelt', species, tier end
    if trade.Items[name] then return 'item', name end
    return nil
end
