--[[
    rm_wrangler :: shared/logic.lua
    Reine Logik ohne Natives (Unit-Tests: tests/test_wrangler.lua).
]]

WranglerLogic = {}
local WL = WranglerLogic

WL.STATS = { 'health', 'stamina', 'speed', 'accel' }

function WL.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end
function WL.Clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

--- Gewichtete Auswahl. r in [0,1). Rueckgabe: Eintrag | nil
function WL.PickWeighted(list, r)
    local total = 0
    for _, e in ipairs(list or {}) do total = total + math.max(0, tonumber(e.weight) or 0) end
    if total <= 0 then return nil end
    local x = (tonumber(r) or 0) * total
    for _, e in ipairs(list) do
        local w = math.max(0, tonumber(e.weight) or 0)
        if x < w then return e end
        x = x - w
    end
    return list[#list]
end

--- Werte eines Wildpferds: Grundwert + Zufall(lo..hi), gedeckelt auf min(100, Grundwert + maxAbove), mindestens 1.
--- rnd(a, b) liefert eine ganze Zahl in [a, b] (math.random im Spiel, fest im Test).
function WL.RollStats(base, range, maxAbove, rnd)
    local out = {}
    base = type(base) == 'table' and base or {}
    local lo, hi = WL.Int((range or {})[1]), WL.Int((range or {})[2])
    if hi < lo then lo, hi = hi, lo end
    for _, k in ipairs(WL.STATS) do
        local b = WL.Clamp(WL.Int(base[k] or 50), 1, 100)
        local cap = math.min(100, b + math.max(0, WL.Int(maxAbove)))
        out[k] = WL.Clamp(b + WL.Int(rnd(lo, hi)), 1, cap)
    end
    return out
end

function WL.Gender(r) return (tonumber(r) or 0) < 0.5 and 'stallion' or 'mare' end

--- Gleichverteilter Punkt in einem Kreis (r1, r2 in [0,1))
function WL.PointInCircle(cx, cy, radius, r1, r2)
    local d = radius * math.sqrt(tonumber(r1) or 0)
    local a = 2 * math.pi * (tonumber(r2) or 0)
    return cx + d * math.cos(a), cy + d * math.sin(a)
end

--- Preise aus dem Wert (Cent): Haendler, Stall-Betrieb, Uebernahme
function WL.Prices(value, sale)
    value = math.max(0, WL.Int(value))
    return {
        npc = math.floor(value * sale.NpcFactor),
        stables = math.floor(value * sale.StablesFactor),
        keep = math.floor(value * sale.KeepFactor),
    }
end

--- Zureiten: neuer Fortschritt und ob das Tier fertig ist
function WL.BreakStep(progress, success, gain, failGain)
    local p = WL.Clamp(WL.Int(progress), 0, 100)
    local add = success and math.max(0, WL.Int(gain)) or math.max(0, WL.Int(failGain))
    p = math.min(100, p + add)
    return p, p >= 100
end

--- Ruhezeit zwischen zwei Einheiten. Rueckgabe: ok, Restsekunden
function WL.SessionReady(lastSession, now, cooldown)
    local left = WL.Int(lastSession) + WL.Int(cooldown) - WL.Int(now)
    if left > 0 then return false, left end
    return true, 0
end

--- Was ist in welchem Status erlaubt?
local ALLOWED = {
    breakIn = { corral = true },
    sellNpc = { broken = true },
    sellStables = { broken = true },
    keep = { broken = true },
    release = { corral = true, broken = true },
}
function WL.Allowed(action, status) return (ALLOWED[action] or {})[status] == true end

--- Restbetrag einer Kappe
function WL.CapLeft(used, cap) return math.max(0, WL.Int(cap) - WL.Int(used)) end

function WL.PickName(names, r)
    if type(names) ~= 'table' or #names == 0 then return 'Wildfang' end
    local i = WL.Clamp(math.floor((tonumber(r) or 0) * #names) + 1, 1, #names)
    return names[i]
end

--- Liegt ein Punkt (x,y) weit genug von allen Spielern (Liste {x,y}) entfernt?
function WL.FarFromAll(x, y, players, minDist)
    for _, p in ipairs(players or {}) do
        local dx, dy = x - p.x, y - p.y
        if dx * dx + dy * dy < minDist * minDist then return false end
    end
    return true
end

return WL
