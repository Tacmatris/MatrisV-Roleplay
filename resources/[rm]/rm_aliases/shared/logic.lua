--[[
    rm_aliases :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil5.lua.
]]
AliasLogic = {}
local L = AliasLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

--- Rufzeichen pruefen und normalisieren. Rueckgabe: anzeige, schluessel | nil, grund
function L.CleanAlias(name, cfg, reserved)
    if type(name) ~= 'string' then return nil, 'invalid_alias' end
    name = name:gsub('[%c<>]', ''):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(name)
    if not len or len < cfg.MinLength or len > cfg.MaxLength then return nil, 'invalid_alias' end
    -- Buchstaben (auch Umlaute), Leerzeichen, Apostroph, Bindestrich, Punkt
    for _, cp in utf8.codes(name) do
        local ok = (cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122) or cp == 32 or cp == 39 or cp == 45 or cp == 46
            or cp == 196 or cp == 214 or cp == 220 or cp == 228 or cp == 246 or cp == 252 or cp == 223
        if not ok then return nil, 'invalid_alias' end
    end
    if not name:match('%a') then return nil, 'invalid_alias' end
    local key = name:lower():gsub('[%s%.%-\']', '')
    key = key:gsub('\195\164', 'ae'):gsub('\195\182', 'oe'):gsub('\195\188', 'ue'):gsub('\195\132', 'ae'):gsub('\195\150', 'oe'):gsub('\195\156', 'ue'):gsub('\195\159', 'ss')
    if #key < 3 then return nil, 'invalid_alias' end
    for _, r in ipairs(reserved or {}) do
        if key:find(r, 1, true) then return nil, 'alias_reserved' end
    end
    return name, key
end

--- Stufe zur Ruchlosigkeit
function L.Level(points, levels)
    local best = levels[1]
    for _, lv in ipairs(levels) do
        if points >= lv.min then best = lv end
    end
    return best
end

--- Punkte einer Tat (Standard je Art, Uebergabe gedeckelt)
function L.Points(kind, points, kinds, maxPerEvent)
    local k = kinds[kind] or kinds.other
    local p = L.Int(points)
    if p <= 0 then p = k.points end
    return math.max(1, math.min(maxPerEvent, p)), k.label
end

--- Neue Ruchlosigkeit (gedeckelt)
function L.Add(current, points, max) return math.max(0, math.min(max, L.Int(current) + L.Int(points))) end

--- Abbau fuer verstrichene Sekunden (nur nach Ruhephase)
function L.Decay(current, secondsQuiet, elapsed, perHour, quietSeconds)
    current = L.Int(current)
    if current <= 0 or secondsQuiet < quietSeconds then return current end
    local d = math.floor(perHour * elapsed / 3600)
    return math.max(0, current - d)
end

--- Soll-Kopfgeld zur Ruchlosigkeit
function L.BountyTarget(points, cfg)
    points = L.Int(points)
    if points < cfg.MinNotoriety then return 0 end
    return math.min(cfg.Max, points * cfg.PerPoint)
end

--- Buchung der Treuhand: positiv = aus der Kasse nachschiessen, negativ = zurueckbuchen, 0 = nichts (kleine Schritte warten,
--- ausser das Ziel ist 0: dann alles zurueck)
function L.BountyDelta(escrow, target, minStep)
    escrow, target = L.Int(escrow), L.Int(target)
    local d = target - escrow
    if d == 0 then return 0 end
    if target == 0 then return -escrow end
    if math.abs(d) < minStep then return 0 end
    return d
end

--- Fahndungsstufe fuer unmaskierte Taten
function L.WantedLevel(points, perLevel, maxLevel)
    return math.max(1, math.min(maxLevel or 5, math.ceil(L.Int(points) / perLevel)))
end

--- Regionen-Aufschluesselung fortschreiben (JSON-Tabelle key -> Punkte), hoechstens 8 Eintraege
function L.AddRegion(regions, region, points)
    regions = type(regions) == 'table' and regions or {}
    region = type(region) == 'string' and region or 'unknown'
    regions[region] = L.Int(regions[region]) + L.Int(points)
    local n = 0
    for _ in pairs(regions) do n = n + 1 end
    if n > 8 then
        local lowK, lowV
        for k, v in pairs(regions) do
            if k ~= region and (not lowV or v < lowV or (v == lowV and k < lowK)) then lowK, lowV = k, v end
        end
        if lowK then regions[lowK] = nil end
    end
    return regions
end

--- Haupt-Region (meiste Punkte)
function L.TopRegion(regions)
    local bestK, bestV
    for k, v in pairs(regions or {}) do
        if not bestV or v > bestV or (v == bestV and k < bestK) then bestK, bestV = k, v end
    end
    return bestK
end

--- Ruchlosigkeit nach Auslieferung
function L.AfterClaim(points, keepPercent) return math.floor(L.Int(points) * keepPercent / 100) end

--- Wann zuletzt gesehen (grob)
function L.SeenLabel(seconds)
    seconds = L.Int(seconds)
    if seconds < 900 then return 'gerade eben' end
    if seconds < 3600 then return 'vor unter einer Stunde' end
    if seconds < 86400 then return 'heute' end
    if seconds < 604800 then return 'diese Woche' end
    return 'vor laengerer Zeit'
end
