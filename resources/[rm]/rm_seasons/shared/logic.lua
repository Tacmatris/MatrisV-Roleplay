--[[
    rm_seasons :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil6.lua.
]]
SeasonLogic = {}
local L = SeasonLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

local function clamp(v, mn, mx) return math.max(mn, math.min(mx, v)) end

L.MONTHS = { 'Januar', 'Februar', 'Maerz', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember' }
L.MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
L.SEASON_MONTHS = { spring = { 3, 4, 5 }, summer = { 6, 7, 8 }, autumn = { 9, 10, 11 }, winter = { 12, 1, 2 } }

--- Index einer Jahreszeit in der Reihenfolge (nil = unbekannt)
function L.IndexOf(order, season)
    for i, s in ipairs(order) do if s == season then return i end end
    return nil
end

function L.Next(order, season)
    local i = L.IndexOf(order, season)
    if not i then return order[1] end
    return order[i % #order + 1]
end

--- Jahr nach einem Wechsel: Wer vorwaerts ueber das Jahresende (oder auf eine fruehere Saison) springt, beginnt ein neues Jahr.
function L.YearAfter(order, old, new, year)
    local a, b = L.IndexOf(order, old), L.IndexOf(order, new)
    if not a or not b or a == b then return year end
    if b < a then return year + 1 end
    return year
end

--- Kalenderdatum aus Saisonbeginn und Saisonlaenge (Sekunden). Der Winter beginnt im Dezember des laufenden Jahres.
--- Rueckgabe: { day, month, monthLabel, year, label, seasonDay, seasonDays, progress }
function L.Date(season, startedAt, now, period, year)
    local months = L.SEASON_MONTHS[season] or L.SEASON_MONTHS.spring
    period = math.max(3600, L.Int(period))
    local frac = clamp((L.Int(now) - L.Int(startedAt)) / period, 0, 0.99999)
    local total = 0
    for _, m in ipairs(months) do total = total + L.MONTH_DAYS[m] end
    local idx = math.floor(frac * total)
    local month, day = months[#months], L.MONTH_DAYS[months[#months]]
    for _, m in ipairs(months) do
        if idx < L.MONTH_DAYS[m] then month, day = m, idx + 1 break end
        idx = idx - L.MONTH_DAYS[m]
    end
    local y = L.Int(year)
    if season == 'winter' and month ~= 12 then y = y + 1 end
    local seasonDays = math.max(1, math.floor(period / 86400 + 0.5))
    return {
        day = day, month = month, monthLabel = L.MONTHS[month], year = y,
        label = ('%d. %s %d'):format(day, L.MONTHS[month], y),
        seasonDay = math.min(seasonDays, math.floor(frac * seasonDays) + 1), seasonDays = seasonDays,
        progress = math.floor(frac * 100),
    }
end

--- Muss die Jahreszeit (im Fuehrungsmodus) weiterschalten?
function L.ShouldAdvance(startedAt, now, period)
    return L.Int(now) - L.Int(startedAt) >= math.max(3600, L.Int(period))
end

---------------------------------------------------------------------------
-- Warengruppen und Faktoren
---------------------------------------------------------------------------
--- Index item -> Gruppe aus den exakten Namen (Praefixe werden in CategoryOf geprueft)
function L.BuildIndex(categories)
    local idx = {}
    for key, c in pairs(categories or {}) do
        for _, it in ipairs(c.items or {}) do idx[it] = key end
    end
    return idx
end

function L.CategoryOf(item, categories, index)
    if type(item) ~= 'string' then return nil end
    if index and index[item] then return index[item] end
    local best, bestLen
    for key, c in pairs(categories or {}) do
        for _, p in ipairs(c.prefixes or {}) do
            if item:sub(1, #p) == p and (not bestLen or #p > bestLen) then best, bestLen = key, #p end
        end
    end
    return best
end

--- Gilt ein Ereignis an diesem Ort? Landesweite Ereignisse gelten ueberall, regionale nur in ihrer Region.
function L.EventApplies(e, region)
    if not e.region or e.region == '' then return true end
    return region ~= nil and e.region == region
end

--- Faktor = Saisonwert x passende Ereignisse, gerundet und begrenzt. eventsOnly = ohne Saison-Grundwert
function L.Factor(seasonCfg, kind, key, events, region, range, eventsOnly)
    local f = 1.0
    if not eventsOnly and seasonCfg and type(seasonCfg[kind]) == 'table' and tonumber(seasonCfg[kind][key]) then
        f = tonumber(seasonCfg[kind][key])
    end
    for _, e in ipairs(events or {}) do
        if L.EventApplies(e, region) and type(e[kind]) == 'table' and tonumber(e[kind][key]) then f = f * tonumber(e[kind][key]) end
    end
    range = range or { Min = 0.25, Max = 3.0 }
    -- Ertrag 0 (z. B. Ackerbau im Winter) bleibt 0; sonst begrenzen
    if f <= 0 then return 0 end
    return math.floor(clamp(f, range.Min, range.Max) * 1000 + 0.5) / 1000
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
--- Stuendliche Wahrscheinlichkeit aus Tageswahrscheinlichkeit
function L.HourlyChance(perDay)
    perDay = clamp(tonumber(perDay) or 0, 0, 1)
    if perDay >= 1 then return 1 end
    return 1 - (1 - perDay) ^ (1 / 24)
end

--- Kandidaten fuer einen Wurf: passende Saison, nicht schon aktiv
function L.EventCandidates(events, season, active)
    local out = {}
    for key, e in pairs(events or {}) do
        local okSeason = false
        for _, s in ipairs(e.seasons or {}) do if s == season then okSeason = true break end end
        if okSeason and not (active and active[key]) then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

function L.RollHours(hours, rnd)
    local a, b = L.Int(hours and hours[1] or 12), L.Int(hours and hours[2] or 24)
    if b < a then a, b = b, a end
    a = math.max(1, a)
    b = math.max(a, b)
    return a + math.min(b - a, math.floor(clamp(tonumber(rnd) or 0, 0, 1) * (b - a + 1)))
end

---------------------------------------------------------------------------
-- Stadtbedarf
---------------------------------------------------------------------------
--- Stueckpreis bei Saisonbeginn: Grundpreis x Faktor x Aufschlag (mind. 1 Cent)
function L.DemandBase(base, factor, premium)
    return math.max(1, math.floor(L.Int(base) * (tonumber(factor) or 1) * (tonumber(premium) or 1) + 0.5))
end

--- Stueckpreis bei Lieferung: nie ueber dem aktuellen Einkaufspreis der Boerse (kein Kreislauf Boerse -> Stadt)
function L.DemandUnit(frozen, buyQuote)
    frozen = math.max(1, L.Int(frozen))
    local q = L.Int(buyQuote)
    if q > 1 then return math.max(1, math.min(frozen, q - 1)) end
    return frozen
end

--- Liefermenge: min(gewuenscht, vorhanden, Rest, je Lieferung, Tagesdeckel / Stueckpreis)
function L.DeliverCount(wanted, have, left, maxPer, capLeft, unit)
    wanted, have, left, maxPer = L.Int(wanted), L.Int(have), L.Int(left), L.Int(maxPer)
    unit = math.max(1, L.Int(unit))
    local byCap = math.floor(math.max(0, L.Int(capLeft)) / unit)
    return math.max(0, math.min(wanted, have, left, maxPer, byCap))
end

function L.DayKey(t)
    return tonumber(os.date('!%Y%m%d', L.Int(t))) or 0
end

--- Trend-Pfeil fuer die Anzeige
function L.Trend(f)
    f = tonumber(f) or 1
    if f >= 1.05 then return 'up' end
    if f <= 0.95 then return 'down' end
    return 'flat'
end
