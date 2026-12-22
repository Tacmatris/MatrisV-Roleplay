--[[
    rm_blacksmith :: shared/logic.lua
    Reine Hilfsfunktionen (ohne Natives/DB) - unit-getestet in tests/test_teil6.lua.
]]
SmithLogic = {}
local L = SmithLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

--- Stufe (1..n) aus Erfahrung
function L.Level(xp, levels)
    xp = L.Int(xp)
    local lvl = 1
    for i, need in ipairs(levels) do
        if xp >= need then lvl = i end
    end
    return lvl
end

--- Fortschritt zur naechsten Stufe: aktuelle XP, Schwelle der naechsten Stufe (nil = hoechste)
function L.NextLevel(xp, levels)
    local lvl = L.Level(xp, levels)
    return levels[lvl + 1]
end

--- Qualitaetsstufe aus Stufe, Skill-Check und Zufall (0..1). Rueckgabe: tier-Tabelle aus cfg.Tiers
function L.RollQuality(level, passed, rnd, cfg)
    local score = (L.Int(level) - 1) * cfg.LevelWeight + (passed and cfg.SkillBonus or 0) + (tonumber(rnd) or 0) * cfg.Random
    local best = cfg.Tiers[1]
    for _, t in ipairs(cfg.Tiers) do
        if score >= t.min then best = t end
    end
    return best
end

function L.TierOf(key, tiers)
    for _, t in ipairs(tiers) do if t.key == key then return t end end
    return nil
end

--- Esse: verbleibende Sekunden Hitze
function L.HeatLeft(untilTs, now)
    return math.max(0, L.Int(untilTs) - L.Int(now))
end

--- Neues Hitzeende nach Nachlegen (gedeckelt). Rueckgabe: until | nil, Grund
function L.AddHeat(untilTs, now, minutes, maxMinutes)
    local base = math.max(L.Int(untilTs), L.Int(now))
    local newUntil = base + L.Int(minutes) * 60
    if newUntil > L.Int(now) + L.Int(maxMinutes) * 60 then return nil, 'forge_full' end
    return newUntil
end

--- Reicht das Material? have = { item = Anzahl }, inputs = { item = je Durchgang }, batch = Durchgaenge
function L.HasInputs(have, inputs, batch)
    for item, n in pairs(inputs) do
        if L.Int(have[item]) < n * batch then return false, item end
    end
    return true
end

--- Repariert werden duerfen Gegenstaende mit passendem Praefix und Haltbarkeit unter dem Maximum
function L.Repairable(name, meta, prefixes)
    if type(name) ~= 'string' then return false end
    local ok = false
    for _, p in ipairs(prefixes) do
        if name:sub(1, #p) == p then ok = true break end
    end
    if not ok then return false end
    local d = type(meta) == 'table' and tonumber(meta.durability) or nil
    return d ~= nil and d < L.MaxDurability(meta) - 0.5
end

--- Hoechste Haltbarkeit eines Gegenstands (nach Qualitaet, sonst 100)
function L.MaxDurability(meta, tiers)
    local q = type(meta) == 'table' and meta.quality
    if tiers and q then
        local t = L.TierOf(q, tiers)
        if t then return t.durability end
    end
    if type(meta) == 'table' and tonumber(meta.max_durability) then return tonumber(meta.max_durability) end
    return 100
end

--- Materialbedarf fuer eine Reparatur
function L.RepairMaterial(durability, maxDur, perMaterial)
    local missing = math.max(0, (tonumber(maxDur) or 100) - (tonumber(durability) or 0))
    if missing <= 0 then return 0 end
    return math.ceil(missing / math.max(1, perMaterial))
end

--- Zustand der Hufeisen in Prozent (100 = neu, 0 = abgelaufen)
function L.ShoeWear(shodAt, days, now)
    shodAt, days, now = L.Int(shodAt), math.max(1, L.Int(days)), L.Int(now)
    if shodAt <= 0 then return 0 end
    local used = (now - shodAt) / (days * 86400)
    return math.max(0, math.min(100, math.floor((1 - used) * 100 + 0.5)))
end

--- Ankaufpreis je Stueck nach Qualitaet
function L.BuyPrice(base, quality, factors)
    local f = (quality and factors[quality]) or 1.0
    return math.floor(L.Int(base) * f)
end

--- Wie viele Stueck passen noch unter den Tagesdeckel?
function L.CapCount(unit, count, sold, cap)
    unit, count = L.Int(unit), L.Int(count)
    if unit <= 0 then return 0 end
    local left = math.max(0, L.Int(cap) - L.Int(sold))
    return math.min(count, math.floor(left / unit))
end

function L.DayKey(t) return os.date('!%Y%m%d', L.Int(t)) end
