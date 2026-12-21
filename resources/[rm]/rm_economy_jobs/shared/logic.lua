--[[
    rm_economy_jobs :: shared/logic.lua
    Reine Rechenlogik ohne Seiteneffekte (Server nutzt sie, Unit-Tests pruefen sie).
]]

EcoLogic = {}
local EL = EcoLogic

function EL.Int(v) return math.tointeger(tonumber(v)) or 0 end

local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end
EL.Clamp = clamp

--- Ganzzahl im Bereich (nur echte Zahlen, keine Strings). Rueckgabe: n | nil
function EL.Count(v, min, max)
    if type(v) ~= 'number' then return nil end
    local n = math.tointeger(v)
    if not n or n < (min or 1) or n > (max or math.maxinteger) then return nil end
    return n
end

---------------------------------------------------------------------------
-- Warenboerse
---------------------------------------------------------------------------
--- Preisfaktor fuer einen Lagerbestand
function EL.PriceFactor(m, c, stock)
    local target = math.max(1, c.target or 1)
    local f = 1 + (m.Elasticity or 0.5) * (target - (tonumber(stock) or 0)) / target
    return clamp(f, m.MinFactor or 0.4, m.MaxFactor or 1.6)
end

--- Verkaufspreis je Stueck (mind. 1 Cent)
function EL.UnitPrice(m, c, stock)
    return math.max(1, math.floor(c.base * EL.PriceFactor(m, c, stock) + 0.5))
end

--- Erloes fuer n Stueck: jedes Stueck erhoeht den Bestand (Preis faellt waehrend des Verkaufs)
function EL.SellTotal(m, c, stock, n)
    local total = 0
    for i = 0, n - 1 do total = total + EL.UnitPrice(m, c, stock + i) end
    return total
end

--- Einkaufspreis fuer n Stueck (Spread obendrauf; jedes Stueck senkt den Bestand). nil, Grund wenn zu wenig Lager.
function EL.BuyTotal(m, c, stock, n)
    if c.buy == false then return nil, 'not_buyable' end
    if (tonumber(stock) or 0) < n then return nil, 'insufficient_stock' end
    local total = 0
    for i = 1, n do total = total + math.ceil(EL.UnitPrice(m, c, stock - i) * (1 + (m.Spread or 0))) end
    return total
end

--- Drift Richtung Ziel nach hours Stunden: target + (stock - target) * (1 - rate)^hours
function EL.Drift(stock, target, rate, hours)
    if hours <= 0 then return stock end
    local k = (1 - clamp(rate or 0, 0, 1)) ^ hours
    return target + (stock - target) * k
end

---------------------------------------------------------------------------
-- Auftraege
---------------------------------------------------------------------------
--- Stueckpreis im erlaubten Band um den Basispreis? Rueckgabe: true | false, Grund, min, max
function EL.OrderPriceOk(o, c, unit)
    if not c then return false, 'not_tradeable' end
    local lo = math.max(1, math.floor(c.base * o.MinFactor))
    local hi = math.max(lo, math.floor(c.base * o.MaxFactor + 0.5))
    if type(unit) ~= 'number' or math.tointeger(unit) == nil then return false, 'invalid_price', lo, hi end
    if unit < lo or unit > hi then return false, 'price_out_of_band', lo, hi end
    return true, nil, lo, hi
end

---------------------------------------------------------------------------
-- Gewinnung
---------------------------------------------------------------------------
--- Vorrat einer Stelle nachwachsen lassen. st: { charges, last }. Rueckgabe: neue Tabelle
function EL.Regen(st, max, regenMinutes, now)
    local charges, last = tonumber(st.charges) or max, tonumber(st.last) or now
    if charges >= max then return { charges = max, last = now } end
    local step = math.max(1, (regenMinutes or 5) * 60)
    local gained = (now - last) // step
    if gained <= 0 then return { charges = charges, last = last } end
    local newCharges = math.min(max, charges + gained)
    return { charges = newCharges, last = newCharges >= max and now or last + gained * step }
end

--- Beute einer Aktion. rand(a, b) -> Ganzzahl, roll() -> [0,1). factor skaliert Mengen (mind. 1).
function EL.RollLoot(loot, factor, rand, roll)
    local out = {}
    for _, l in ipairs(loot) do
        if not l.chance or roll() < l.chance then
            local n = rand(l.min or 1, l.max or l.min or 1)
            n = math.max(1, math.floor(n * (factor or 1) + 0.5))
            out[#out + 1] = { item = l.item, count = n }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Felder
---------------------------------------------------------------------------
--- Reifezeitpunkt oder nil, 'wrong_season'
function EL.CropReadyAt(crop, season, sownAt)
    local f = crop.seasons and crop.seasons[season]
    if not f or f <= 0 then return nil, 'wrong_season' end
    return sownAt + math.floor(crop.growHours * 3600 / f + 0.5)
end

--- row: { crop, ready_at }. Rueckgabe: 'empty' | 'growing' | 'ready' | 'withered'
function EL.FieldState(row, now, witherHours)
    if not row or not row.crop or row.crop == '' then return 'empty' end
    local ready = tonumber(row.ready_at) or 0
    if now < ready then return 'growing' end
    if now >= ready + (witherHours or 24) * 3600 then return 'withered' end
    return 'ready'
end

---------------------------------------------------------------------------
-- Verarbeitung
---------------------------------------------------------------------------
--- Wie viele Durchgaenge sind moeglich? have(item) -> Bestand. Rueckgabe: n (0 = keine Zutaten)
function EL.MaxBatches(recipe, have, maxSeconds)
    local n = math.max(1, (maxSeconds or 60) // math.max(1, recipe.seconds))
    for item, need in pairs(recipe.inputs) do
        n = math.min(n, (have(item) or 0) // need)
    end
    return math.max(0, n)
end

---------------------------------------------------------------------------
-- Verdienst-Kappen
---------------------------------------------------------------------------
--- entry: { start, sum } | nil. Rueckgabe: erlaubter Betrag (0..amount), neuer Eintrag
function EL.CapTake(entry, now, window, cap, amount)
    if not entry or now - (entry.start or 0) >= window then entry = { start = now, sum = 0 } end
    local room = math.max(0, cap - entry.sum)
    local take = math.min(room, math.max(0, amount))
    return take, { start = entry.start, sum = entry.sum + take }
end

--- Groesste Stueckzahl, deren Erloes in room passt (Erloese steigen monoton mit n)
function EL.FitCount(m, c, stock, n, room)
    local total, fit = 0, 0
    for i = 0, n - 1 do
        local p = EL.UnitPrice(m, c, stock + i)
        if total + p > room then break end
        total = total + p
        fit = i + 1
    end
    return fit, total
end

return EL
