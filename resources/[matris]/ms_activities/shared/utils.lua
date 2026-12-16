-- Gemeinsame Hilfsfunktionen (Client + Server)
RES = GetCurrentResourceName()
Shared = {}

--- Lokalisierung: _L('key', ...)
function _L(key, ...)
    local str = Config.Strings and Config.Strings[key]
    if not str then return key end
    if select('#', ...) > 0 then
        local ok, res = pcall(string.format, str, ...)
        return ok and res or str
    end
    return str
end

--- Event-Namen mit Ressourcen-Präfix
function Shared.ev(name) return ('%s:%s'):format(RES, name) end

function Shared.round(n, dec)
    local m = 10 ^ (dec or 0)
    return math.floor(n * m + 0.5) / m
end

function Shared.clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function Shared.formatMoney(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub('(%d%d%d)', '%1.'):reverse()
    return (out:gsub('^%.', '')) .. ' $'
end

function Shared.formatTime(ms)
    ms = math.floor(ms or 0)
    return ('%d:%02d.%03d'):format(ms // 60000, (ms // 1000) % 60, ms % 1000)
end

--- Gewichtete Zufallsauswahl (Liste von Tabellen mit .weight)
function Shared.weighted(list, weightFn)
    local total = 0
    for i = 1, #list do total = total + (weightFn and weightFn(list[i]) or list[i].weight or 1) end
    if total <= 0 then return nil end
    local r = math.random() * total
    for i = 1, #list do
        r = r - (weightFn and weightFn(list[i]) or list[i].weight or 1)
        if r <= 0 then return list[i], i end
    end
    return list[#list], #list
end

--- Vorwärts-/Rechts-Vektor aus Heading (Grad)
function Shared.forward(heading)
    local r = math.rad(heading)
    return vector3(-math.sin(r), math.cos(r), 0.0)
end

function Shared.right(heading)
    local r = math.rad(heading)
    return vector3(math.cos(r), math.sin(r), 0.0)
end

--- Lokalen Offset (x rechts, y vorne, z oben) in Weltkoordinaten umrechnen
function Shared.offset(origin, heading, x, y, z)
    local f, r = Shared.forward(heading), Shared.right(heading)
    return vector3(origin.x, origin.y, origin.z) + r * (x or 0.0) + f * (y or 0.0) + vector3(0.0, 0.0, z or 0.0)
end

--- Abstand Punkt <-> Strecke (2D)
function Shared.distToSegment2D(p, a, b)
    local abx, aby = b.x - a.x, b.y - a.y
    local apx, apy = p.x - a.x, p.y - a.y
    local len = abx * abx + aby * aby
    local t = len > 0 and Shared.clamp((apx * abx + apy * aby) / len, 0.0, 1.0) or 0.0
    local cx, cy = a.x + abx * t, a.y + aby * t
    return math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2)
end

--- Catmull-Rom Interpolation
function Shared.catmull(p0, p1, p2, p3, t)
    local t2, t3 = t * t, t * t * t
    return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
end

function Shared.tableCount(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function Shared.isAccount(a) return a == 'cash' or a == 'bank' or a == 'chips' end

function Shared.accountLabel(a)
    return a == 'chips' and _L('acc_chips') or a == 'bank' and _L('acc_bank') or _L('acc_cash')
end

--- Riesenrad: Index der Gondel, die bei gegebener Schrittzahl unten an der Plattform steht
function Shared.wheelBottomCabin(total)
    local W = Config.Carnival and Config.Carnival.FerrisWheel
    local n = W.cabins
    local stepAngle = 360.0 / n
    local base = math.floor((270.0 - (W.cabinAngleOffset or 0.0)) / stepAngle + 0.5)
    return ((base - total) % n) + 1
end
