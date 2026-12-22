--[[
    rm_convoys :: shared/logic.lua
    Reine Logik (testbar ohne Spiel): Ladung je Wagen, Mittelpunkt und Zusammenhalt, Wegpunkte, Ereigniswahl, Lohnplan, Tagesgrenze.
    Getestet in tests/test_teil7.lua.
]]

ConvoyLogic = {}
local L = ConvoyLogic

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

--- Kisten fuer ein Wagenmodell
function L.Capacity(model, caps)
    caps = caps or {}
    local n = caps[tostring(model or '')]
    return L.Int(n or caps.Default or 4)
end

local function dist(a, b)
    local dx, dy, dz = (a.x or 0) - (b.x or 0), (a.y or 0) - (b.y or 0), (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
L.Dist = dist

--- Mittelpunkt einer Liste von Punkten {x, y, z}
function L.Centroid(points)
    local n, x, y, z = 0, 0, 0, 0
    for _, p in ipairs(points or {}) do
        n = n + 1
        x, y, z = x + p.x, y + p.y, z + p.z
    end
    if n == 0 then return nil end
    return { x = x / n, y = y / n, z = z / n }
end

--- Weiter zum naechsten Wegpunkt? Rueckgabe: neuer Index (1-basiert, #wps + 1 = alle passiert)
function L.Advance(idx, wps, pos, radius)
    idx = L.Int(idx)
    if idx < 1 then idx = 1 end
    local wp = wps[idx]
    if wp and dist(pos, wp) <= radius then return idx + 1 end
    return idx
end

--- Ereignis nach Gewichten waehlen; r in [0, 1)
function L.PickEvent(weights, r)
    local keys, total = {}, 0
    for k, w in pairs(weights or {}) do
        if L.Int(w) > 0 then
            keys[#keys + 1] = k
            total = total + L.Int(w)
        end
    end
    table.sort(keys)
    if total <= 0 then return nil end
    local pick = (tonumber(r) or 0) * total
    for _, k in ipairs(keys) do
        pick = pick - L.Int(weights[k])
        if pick < 0 then return k end
    end
    return keys[#keys]
end

--- Lohnplan. input = { wagons = { {cid, crates} }, riders = { {cid, ticks} }, totalTicks, leaderCid, perCrate }, cfg = Config.Pay + MinEscortRatio
--- Rueckgabe: payments { {cid, kind, amount} }, company (Cent), pool (Cent)
function L.PayPlan(input, cfg)
    local pays, pool, arrived = {}, 0, 0
    for _, w in ipairs(input.wagons or {}) do
        local a = math.max(0, L.Int(w.crates)) * math.max(0, L.Int(input.perCrate))
        if a > 0 then
            pays[#pays + 1] = { cid = w.cid, kind = 'wagon', amount = a }
            pool = pool + a
            arrived = arrived + 1
        end
    end
    local eligible = {}
    local total = math.max(1, L.Int(input.totalTicks))
    for _, r in ipairs(input.riders or {}) do
        if L.Int(r.ticks) / total >= (cfg.MinEscortRatio or 0.5) then eligible[#eligible + 1] = r.cid end
    end
    local riderPool = math.floor(pool * L.Clamp(tonumber(cfg.RiderShare) or 0, 0, 1))
    if #eligible > 0 and riderPool > 0 then
        local each = math.floor(riderPool / #eligible)
        for _, cid in ipairs(eligible) do
            if each > 0 then pays[#pays + 1] = { cid = cid, kind = 'rider', amount = each } end
        end
    end
    if input.leaderCid and arrived > 0 and input.leaderPresent ~= false then
        pays[#pays + 1] = { cid = input.leaderCid, kind = 'leader', amount = L.Int(cfg.LeaderBonus) + L.Int(cfg.LeaderPerWagon) * arrived }
    end
    local company = math.floor(pool * L.Clamp(tonumber(cfg.CompanyShare) or 0, 0, 1))
    return pays, company, pool
end

--- Betrag unter der Tagesgrenze
function L.CapAmount(amount, earnedToday, cap)
    return math.max(0, math.min(L.Int(amount), L.Int(cap) - L.Int(earnedToday)))
end

--- Zufallszeit bis zum naechsten Ereignis (Sekunden); r in [0, 1)
function L.NextEventIn(minM, maxM, r)
    minM, maxM = L.Int(minM), math.max(L.Int(minM), L.Int(maxM))
    return math.floor((minM + (maxM - minM) * L.Clamp(tonumber(r) or 0, 0, 1)) * 60)
end

L.STATUS = { forming = 'sammelt sich', moving = 'unterwegs', finished = 'angekommen', aborted = 'abgebrochen' }
L.EVENT = { axle = 'Achsbruch', storm = 'Unwetter', ford = 'Furt', ambush = 'Hinterhalt', raid = 'Ueberfall', stray = 'zurueckgefallen', drop = 'ausgeschieden', arrive = 'angekommen' }
