--[[
    rm_steamboats :: shared/logic.lua
    Reine Logik (testbar ohne Spiel): Fahrpreise, Reisedauer, Zoll und Abgaben, Preisstreuung, Hafenplan, Obergrenzen.
    Getestet in tests/test_teil7.lua.
]]

BoatLogic = {}
local L = BoatLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

function L.Clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end

function L.ClassOf(classes, key)
    for _, c in ipairs(classes or {}) do
        if c.key == key then return c end
    end
    return nil
end

function L.Fare(minutes, factor, cfg)
    local base = math.max(L.Int(cfg.Minimum), L.Int(minutes) * L.Int(cfg.PerMinute))
    return math.floor(base * (tonumber(factor) or 1) + 0.5)
end

function L.TravelSeconds(minutes, cfg)
    return L.Clamp(math.floor(L.Int(minutes) * (cfg.SecondsPerMinute or 2) + 0.5), cfg.MinSeconds or 10, cfg.MaxSeconds or 120)
end

--- Zoll in Prozent (ganzzahlig, gedeckelt)
function L.DutyRate(pct, cfg)
    return L.Clamp(L.Int(pct), L.Int(cfg.Min), L.Int(cfg.Max))
end

--- Einfuhr: Rueckgabe Warenpreis, Zoll, Summe (Cent)
function L.ImportCost(price, qty, dutyPct)
    local base = math.max(0, L.Int(price)) * math.max(0, L.Int(qty))
    local duty = math.floor(base * math.max(0, L.Int(dutyPct)) / 100 + 0.5)
    return base, duty, base + duty
end

--- Ausfuhr: Rueckgabe Bruttoerloes, Abgabe, Auszahlung (Cent)
function L.ExportPayout(price, qty, dutyPct, factor)
    local gross = math.max(0, L.Int(price)) * math.max(0, L.Int(qty))
    local levy = math.floor(gross * math.max(0, L.Int(dutyPct)) * (tonumber(factor) or 0) / 100 + 0.5)
    return gross, levy, gross - levy
end

--- Preis fuer einen Besuch: Grundpreis * (1 +- spread) mit Zufall r in [0, 1]
function L.VisitPrice(base, spread, r)
    spread = L.Clamp(tonumber(spread) or 0, 0, 0.9)
    local f = 1 - spread + 2 * spread * L.Clamp(tonumber(r) or 0.5, 0, 1)
    return math.max(1, math.floor(L.Int(base) * f + 0.5))
end

--- Erlaubte Menge: begrenzt durch Restbestand, Rest der Obergrenze je Charakter und (optional) Tagesdeckel in Cent
function L.AllowedQty(want, left, perCharLeft, price, dailyLeft)
    local q = math.min(L.Int(want), L.Int(left), L.Int(perCharLeft))
    if dailyLeft and L.Int(price) > 0 then q = math.min(q, math.floor(L.Int(dailyLeft) / L.Int(price))) end
    return math.max(0, q)
end

--- Naechster Hafen und naechstes Schiff (rundum)
function L.NextIndex(i, n)
    if n <= 0 then return nil end
    i = L.Int(i)
    if i < 1 or i >= n then return 1 end
    return i + 1
end

function L.Split3(amount, cityShare, captainShare)
    amount = math.max(0, L.Int(amount))
    local city = math.floor(amount * L.Clamp(tonumber(cityShare) or 0, 0, 1))
    local cap = math.floor(amount * L.Clamp(tonumber(captainShare) or 0, 0, 1))
    if city + cap > amount then cap = amount - city end
    return city, cap, amount - city - cap
end
