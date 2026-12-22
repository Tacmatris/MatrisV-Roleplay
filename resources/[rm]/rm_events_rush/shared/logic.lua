--[[
    rm_events_rush :: shared/logic.lua
    Reine Logik ohne Natives (Unit-Tests): Vorratsstufen, Fundwuerfel, Claim-Abstaende, Saettigungspreis mit Halbwertszeit,
    Aderladungen, Tagesgrenzen, Planer-Wuerfel. Getestet in tests/test_teil8.lua.
]]

RushLogic = {}
local L = RushLogic

function L.Int(v) v = tonumber(v) or 0 if v ~= v then return 0 end return math.floor(v) end
local function dist2(a, b) local dx, dy = a.x - b.x, a.y - b.y return math.sqrt(dx * dx + dy * dy) end
L.Dist2 = dist2

--- Vorrat in 10-%-Stufen (0..10) fuer die oeffentliche Anzeige
function L.Stage(left, total)
    left, total = L.Int(left), L.Int(total)
    if total <= 0 or left <= 0 then return 0 end
    return math.max(1, math.min(10, math.ceil(left * 10 / total)))
end

--- Gewichteter Fund. roll in [0,1). bonusBp erhoeht die Chance auf einen Fund (nil-Eintraege werden seltener).
function L.Roll(yields, roll, bonusBp)
    local total, list = 0, {}
    local f = 1 + L.Int(bonusBp) / 10000
    for i, y in ipairs(yields) do
        local w = tonumber(y.weight) or 0
        if y.item then w = w * f end
        list[i] = w
        total = total + w
    end
    if total <= 0 then return nil end
    local x = math.max(0, math.min(0.999999, tonumber(roll) or 0)) * total
    for i, w in ipairs(list) do
        if x < w then return yields[i] end
        x = x - w
    end
    return yields[#yields]
end

--- Liegt pos in einem Claim? Rueckgabe: claim | nil
function L.ClaimAt(claims, pos, radius)
    for _, c in ipairs(claims or {}) do
        if dist2(c, pos) <= (c.radius or radius) then return c end
    end
    return nil
end

--- Darf an pos ein neuer Claim entstehen? (im Ereignisgebiet, Abstand zu anderen Claims)
function L.ClaimOk(center, areaRadius, claims, pos, radius, minDistance)
    if dist2(center, pos) + radius > areaRadius then return false, 'outside_rush' end
    for _, c in ipairs(claims or {}) do
        if dist2(c, pos) < minDistance then return false, 'too_close_to_claim' end
    end
    return true
end

--- Saettigung abbauen: volume * 0.5^(dt / halfLife)
function L.Decay(volume, dtSeconds, halfLifeHours)
    volume = tonumber(volume) or 0
    if volume <= 0 then return 0 end
    local hl = (tonumber(halfLifeHours) or 1) * 3600
    if hl <= 0 then return 0 end
    local dt = math.max(0, tonumber(dtSeconds) or 0)
    return volume * (0.5 ^ (dt / hl))
end

--- Stueckpreis bei aktueller Saettigung: base * half / (half + volume), nicht unter floorBp
function L.UnitPrice(base, half, volume, floorBp)
    base, half = L.Int(base), math.max(1, tonumber(half) or 1)
    local p = base * half / (half + math.max(0, tonumber(volume) or 0))
    local floor = base * L.Int(floorBp) / 10000
    return math.max(L.Int(floor), L.Int(p))
end

--- Erloes fuer count Stueck (jedes Stueck erhoeht die Saettigung um 1). Rueckgabe: Summe, neue Saettigung
function L.SaleTotal(base, half, volume, count, floorBp)
    local sum = 0
    volume = math.max(0, tonumber(volume) or 0)
    for _ = 1, L.Int(count) do
        sum = sum + L.UnitPrice(base, half, volume, floorBp)
        volume = volume + 1
    end
    return sum, volume
end

--- Aderladungen nachladen: charges + floor(dt / (min*60)), gedeckelt
function L.Recharge(charges, since, now, max, minutes)
    charges, max = L.Int(charges), L.Int(max)
    if charges >= max then return max, now end
    local step = math.max(1, L.Int(minutes) * 60)
    local add = math.floor(math.max(0, now - since) / step)
    if add <= 0 then return charges, since end
    local n = math.min(max, charges + add)
    return n, n >= max and now or (since + add * step)
end

--- Planer: Chance je Pruefung aus Chance je Stunde
function L.ChancePerCheck(perHour, minutes)
    perHour = math.max(0, math.min(1, tonumber(perHour) or 0))
    local n = 60 / math.max(1, tonumber(minutes) or 60)
    return 1 - (1 - perHour) ^ (1 / n)
end

function L.DayKey(t) return os.date('!%Y-%m-%d', t) end

--- Tagesgrenze: wie viele Einheiten sind noch frei?
function L.Remaining(used, cap) return math.max(0, L.Int(cap) - L.Int(used)) end
