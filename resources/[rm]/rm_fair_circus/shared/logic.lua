--[[
    rm_fair_circus :: shared/logic.lua
    Reine Logik: deterministischer Zufall (xorshift32, identisch in html/fairlogic.js), Schiessbude (Ziele, Bahnen, Trefferpruefung),
    Kraftprobe (Dreieckspendel), Plausibilitaet der Abgaben, Buden-Koordinaten, Punkte-Tagesgrenze, Tombola-Ziehung.
    Getestet in tests/test_teil8.lua (inkl. Abgleich mit der JS-Fassung ueber node, falls vorhanden).
]]

FairLogic = {}
local L = FairLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end

---------------------------------------------------------------------------
-- xorshift32 (gleiche Bitfolge wie JS: x ^= x << 13; x ^= x >>> 17; x ^= x << 5; x >>>= 0)
---------------------------------------------------------------------------
local M32 = 0xFFFFFFFF

function L.Rng(seed)
    local x = (L.Int(seed) & M32)
    if x == 0 then x = 0x9E3779B9 end
    return function()
        x = x ~ ((x << 13) & M32)
        x = x ~ (x >> 17)
        x = x ~ ((x << 5) & M32)
        x = x & M32
        return x / 4294967296.0
    end
end

--- floor-Modulo, gleich in JS (a - Math.floor(a / m) * m)
function L.Wrap(a, m) return a - math.floor(a / m) * m end

---------------------------------------------------------------------------
-- Schiessbude
---------------------------------------------------------------------------
--- Ziele aus dem Seed. Rueckgabe: Liste { lane, y, value, speed, dir, x0, appear, life }
function L.GalleryTargets(seed, g)
    local r = L.Rng(seed)
    local out = {}
    for i = 1, g.Targets do
        local lane = 1 + math.floor(r() * #g.Lanes)
        local speed = g.SpeedMin + r() * (g.SpeedMax - g.SpeedMin)
        local dir = r() < 0.5 and -1 or 1
        local x0 = r() * g.Width
        local appear = math.floor(r() * (g.DurationMs * 0.6))
        local life = g.LifeMinMs + math.floor(r() * (g.LifeMaxMs - g.LifeMinMs))
        out[i] = { lane = lane, y = g.Lanes[lane], value = g.LaneValues[lane], speed = speed, dir = dir, x0 = x0, appear = appear, life = life }
    end
    return out
end

--- Position eines Ziels zum Zeitpunkt t (ms). nil = nicht sichtbar
function L.TargetPos(tg, t, g)
    if t < tg.appear or t > tg.appear + tg.life then return nil end
    local span = g.Width + 2 * g.Radius
    local x = L.Wrap(tg.x0 + tg.dir * tg.speed * (t - tg.appear), span) - g.Radius
    return x, tg.y
end

--- Abgaben pruefen: shots = { {t, x, y}, ... } aufsteigend, Abstand, Anzahl, Bereich. Rueckgabe: Liste | nil, Grund
function L.ValidShots(shots, g)
    if type(shots) ~= 'table' then return nil, 'invalid_shots' end
    if #shots > g.MaxShots then return nil, 'too_many_shots' end
    local out, last = {}, -math.huge
    for i = 1, #shots do
        local s = shots[i]
        if type(s) ~= 'table' then return nil, 'invalid_shots' end
        local t, x, y = math.tointeger(tonumber(s[1] or s.t)), tonumber(s[2] or s.x), tonumber(s[3] or s.y)
        if not t or not x or not y or x ~= x or y ~= y then return nil, 'invalid_shots' end
        if t < 0 or t > g.DurationMs then return nil, 'shot_out_of_time' end
        if x < -g.Radius or x > g.Width + g.Radius or y < 0 or y > g.Height then return nil, 'invalid_shots' end
        if t - last < g.MinShotGapMs then return nil, 'shots_too_fast' end
        last = t
        out[i] = { t = t, x = x, y = y }
    end
    return out
end

--- Server rechnet nach. Rueckgabe: { hits, points, hitList = { [ziel] = schuss } }
function L.GallerySimulate(seed, shots, g)
    local targets = L.GalleryTargets(seed, g)
    local hit, hits, points = {}, 0, 0
    local r2 = g.Radius * g.Radius
    for si, s in ipairs(shots) do
        for ti, tg in ipairs(targets) do
            if not hit[ti] then
                local x, y = L.TargetPos(tg, s.t, g)
                if x then
                    local dx, dy = s.x - x, s.y - y
                    if dx * dx + dy * dy <= r2 then
                        hit[ti] = si
                        hits = hits + 1
                        points = points + tg.value
                        break
                    end
                end
            end
        end
    end
    return { hits = hits, points = points, hitList = hit }
end

---------------------------------------------------------------------------
-- Kraftprobe (Dreieckspendel 0..100)
---------------------------------------------------------------------------
function L.StrengthParams(seed, s)
    local r = L.Rng(seed)
    local period = s.PeriodMinMs + math.floor(r() * (s.PeriodMaxMs - s.PeriodMinMs))
    local phase = r()
    return { period = period, phase = phase }
end

function L.StrengthValue(p, t)
    local q = L.Wrap(t / p.period + p.phase, 1)
    local v = q < 0.5 and q * 2 or 2 - q * 2
    return math.floor(v * 100)
end

function L.StrengthBand(value, bands)
    for _, b in ipairs(bands) do if value >= b.min then return b end end
    return bands[#bands]
end

---------------------------------------------------------------------------
-- Zeit-Plausibilitaet: elapsed = Serverzeit seit Spielstart (ms), lastT = groesster Zeitstempel der Abgabe
---------------------------------------------------------------------------
function L.TimingOk(elapsed, lastT, durationMs, tol)
    if elapsed > durationMs + tol.LateMs then return false, 'too_late' end
    if lastT and elapsed + tol.ClockMs < lastT then return false, 'too_early' end
    return true
end

--- Punkte unter Tagesgrenze. Rueckgabe: gutgeschrieben, neuer Tagesstand
function L.CapPoints(earnedToday, add, cap)
    earnedToday, add = math.max(0, L.Int(earnedToday)), math.max(0, L.Int(add))
    local room = math.max(0, cap - earnedToday)
    local got = math.min(room, add)
    return got, earnedToday + got
end

---------------------------------------------------------------------------
-- Ort und Buden
---------------------------------------------------------------------------
--- Versatz um die Ausrichtung des Platzes drehen. Rueckgabe: x, y, z (Weltkoordinaten)
function L.PointAt(center, heading, offset)
    local a = math.rad(heading or 0.0)
    local c, s = math.cos(a), math.sin(a)
    local x = offset.x * c - offset.y * s
    local y = offset.x * s + offset.y * c
    return center.x + x, center.y + y, center.z + offset.z
end

function L.DayKey(t) return os.date('!%Y%m%d', t or os.time()) end

--- Naechster Ort der Reise (Index, zyklisch)
function L.NextSite(sites, currentId)
    for i, s in ipairs(sites) do
        if s.id == currentId then return sites[i % #sites + 1] end
    end
    return sites[1]
end

---------------------------------------------------------------------------
-- Tombola
---------------------------------------------------------------------------
--- Gewinn und Anteil. Rueckgabe: prize, share
function L.TombolaSplit(pot, shareBp)
    pot = math.max(0, L.Int(pot))
    local share = pot * L.Int(shareBp) // 10000
    return pot - share, share
end

--- Vorstellung in der Manege: Zuschauer, die in mindestens der Haelfte der Proben da waren
function L.Audience(samples, seen)
    local need = math.max(1, samples // 2)
    local n = 0
    for _, c in pairs(seen) do if c >= need then n = n + 1 end end
    return n
end
