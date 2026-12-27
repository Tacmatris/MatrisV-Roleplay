-- Gleisgeometrie und Fahrplan. Reine Mathematik, ohne Natives: jeder Client errechnet aus der Netzwerkzeit
-- dieselbe Zugposition, dadurch ist kein Netzwerkverkehr nötig.
MetroPath = {}
local M, pi = EH.metro, math.pi
local X0, Y0, X1, Y1, R = table.unpack(M.ring)
local T = M.track

local function build(dir)
    local segs, len = {}, 0.0
    local function line(x, y, a, l) segs[#segs + 1] = { s = len, l = l, x = x, y = y, a = a } len = len + l end
    local function arc(cx, cy, a0, sg, r) segs[#segs + 1] = { s = len, l = r * pi / 2, cx = cx, cy = cy, a0 = a0, sg = sg, r = r } len = len + r * pi / 2 end
    local LX, LY = X1 - X0 - 2 * R, Y1 - Y0 - 2 * R
    if dir == 1 then        -- gegen den Uhrzeigersinn, äußeres Gleis
        local r = R + T
        line(X1 + T, Y0 + R, pi / 2, LY)  arc(X1 - R, Y1 - R, 0.0, 1, r)
        line(X1 - R, Y1 + T, pi, LX)      arc(X0 + R, Y1 - R, pi / 2, 1, r)
        line(X0 - T, Y1 - R, -pi / 2, LY) arc(X0 + R, Y0 + R, pi, 1, r)
        line(X0 + R, Y0 - T, 0.0, LX)     arc(X1 - R, Y0 + R, -pi / 2, 1, r)
    else                    -- im Uhrzeigersinn, inneres Gleis
        local r = R - T
        line(X0 + T, Y0 + R, pi / 2, LY)  arc(X0 + R, Y1 - R, pi, -1, r)
        line(X0 + R, Y1 - T, 0.0, LX)     arc(X1 - R, Y1 - R, pi / 2, -1, r)
        line(X1 - T, Y1 - R, -pi / 2, LY) arc(X1 - R, Y0 + R, 0.0, -1, r)
        line(X1 - R, Y0 + T, pi, LX)      arc(X0 + R, Y0 + R, -pi / 2, -1, r)
    end
    return { segs = segs, len = len }
end

function MetroPath.point(P, s)
    s = s % P.len
    for i = #P.segs, 1, -1 do
        local g = P.segs[i]
        if s >= g.s then
            local d = s - g.s
            if g.r then
                local a = g.a0 + g.sg * d / g.r
                return g.cx + g.r * math.cos(a), g.cy + g.r * math.sin(a), a + g.sg * pi / 2
            end
            return g.x + d * math.cos(g.a), g.y + d * math.sin(g.a), g.a
        end
    end
end

-- Haltepunkte (Zugmitte) entlang des Weges finden
local function stops(P, dir)
    local L = {}
    for i, st in ipairs(M.stations) do
        for _, g in ipairs(P.segs) do
            if not g.r then
                local dx, dy = st.x - g.x, st.y - g.y
                local d = dx * math.cos(g.a) + dy * math.sin(g.a)
                local q = math.abs(-dx * math.sin(g.a) + dy * math.cos(g.a))
                if d > 0 and d < g.l and q < T + 1 then L[#L + 1] = { i = i, s = g.s + d } end
            end
        end
    end
    table.sort(L, function(a, b) return a.s < b.s end)
    return L
end

local function plan(cfg, dir)
    local P = build(dir)
    P.stops = stops(P, dir)
    local t, n = 0.0, #P.stops
    P.legs = {}
    for k = 1, n do
        local a, b = P.stops[k], P.stops[k % n + 1]
        local d = (b.s - a.s) % P.len
        local v, acc = cfg.maxSpeed, cfg.accel
        if d < v * v / acc then v = math.sqrt(d * acc) end
        local ta = v / acc
        local tc = (d - v * v / acc) / v
        P.legs[k] = { t = t, from = a, to = b, d = d, v = v, ta = ta, tc = tc, run = 2 * ta + tc }
        t = t + cfg.dwell + 2 * ta + tc
    end
    P.cycle = t
    return P
end

function MetroPath.init(cfg) MetroPath.dir = { plan(cfg, 1), plan(cfg, 2) } MetroPath.cfg = cfg end

-- Zustand eines Zuges: Position s (Zugmitte), Tempo v, Türöffnung 0..1, Halt (oder nil), nächster Halt
function MetroPath.state(dir, n, now)
    local P, cfg = MetroPath.dir[dir], MetroPath.cfg
    local t = (now + P.cycle * (n - 1) / cfg.trainsPerDirection) % P.cycle
    local leg = P.legs[1]
    for k = #P.legs, 1, -1 do if t >= P.legs[k].t then leg = P.legs[k] break end end
    local q = t - leg.t
    if q < cfg.dwell then
        local o = math.min(1.0, math.max(0.0, (q - 1.0) / 1.5), 1.0)
        local c = math.min(1.0, math.max(0.0, (cfg.dwell - 1.5 - q) / 1.5))
        return leg.from.s, 0.0, math.min(o, c), leg.from.i, leg.to.i, cfg.dwell - q
    end
    q = q - cfg.dwell
    local s, v
    if q < leg.ta then s, v = .5 * cfg.accel * q * q, cfg.accel * q
    elseif q < leg.ta + leg.tc then s, v = .5 * leg.v * leg.ta + leg.v * (q - leg.ta), leg.v
    else local r = math.max(0.0, leg.run - q) s, v = leg.d - .5 * cfg.accel * r * r, cfg.accel * r end
    return (leg.from.s + s) % P.len, v, 0.0, nil, leg.to.i, leg.run - q
end
