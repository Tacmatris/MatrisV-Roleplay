--[[
    rm_ballistics :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil5.lua.
]]
BallisticsLogic = {}
local L = BallisticsLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

--- Feuerwaffe nach Namens-Praefix (ox-Waffenname in Grossbuchstaben)
function L.IsFirearm(name, prefixes)
    if type(name) ~= 'string' then return false end
    name = name:upper()
    for _, p in ipairs(prefixes or {}) do
        if name:sub(1, #p) == p then return true end
    end
    return false
end

--- Seriennummer brauchbar? (ox: 6 Ziffern + 3 Buchstaben + 6 Ziffern; eigene Formate 4-32 Zeichen)
function L.ValidSerial(serial, removed)
    if type(serial) ~= 'string' then return false end
    if removed and serial == removed then return false end
    return #serial >= 4 and #serial <= 32 and serial:match('^[%w%-]+$') ~= nil
end

--- Riefenbild-Kennung aus einem Hex-HMAC: 12 Zeichen in 3 Gruppen (z. B. "A1F-03C-9DE-77B")
function L.FormatFp(hex)
    if type(hex) ~= 'string' or #hex < 12 then return nil end
    local s = hex:sub(1, 12):upper()
    return ('%s-%s-%s-%s'):format(s:sub(1, 3), s:sub(4, 6), s:sub(7, 9), s:sub(10, 12))
end

function L.ValidFp(fp)
    return type(fp) == 'string' and fp:match('^%x%x%x%-%x%x%x%-%x%x%x%-%x%x%x$') ~= nil
end

local function dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
L.Dist = dist

--- Passende Spur zum Zusammenfassen: gleiche Kennung, nah und frisch genug (juengste gewinnt)
function L.FindMerge(scenes, fp, pos, now, radius, seconds)
    local best, bestT
    for id, s in pairs(scenes or {}) do
        if s.fp == fp and s.status == 'scene' and now - (s.lastAt or s.createdAt or 0) <= seconds and dist(s, pos) <= radius then
            local t = s.lastAt or s.createdAt or 0
            if not bestT or t > bestT then best, bestT = id, t end
        end
    end
    return best
end

--- Abgelaufene Spuren und Ueberhang (aelteste zuerst) bestimmen. Rueckgabe: Liste der zu entfernenden IDs
function L.Prune(scenes, now, expireSeconds, maxActive)
    local drop, alive = {}, {}
    for id, s in pairs(scenes or {}) do
        if now - (s.createdAt or 0) > expireSeconds then drop[#drop + 1] = id else alive[#alive + 1] = { id = id, t = s.createdAt or 0 } end
    end
    if #alive > maxActive then
        table.sort(alive, function(a, b) if a.t == b.t then return a.id < b.id end return a.t < b.t end)
        for i = 1, #alive - maxActive do drop[#drop + 1] = alive[i].id end
    end
    table.sort(drop)
    return drop
end

--- Spuren in Reichweite, naechste zuerst (fuer Anzeige und Sichern)
function L.Nearby(scenes, pos, radius, limit)
    local out = {}
    for id, s in pairs(scenes or {}) do
        if s.status == 'scene' then
            local d = dist(s, pos)
            if d <= radius then out[#out + 1] = { id = id, d = d } end
        end
    end
    table.sort(out, function(a, b) if a.d == b.d then return a.id < b.id end return a.d < b.d end)
    if limit and #out > limit then for i = #out, limit + 1, -1 do out[i] = nil end end
    return out
end

--- Alter grob beschreiben (der Ermittler sieht keine Sekunden)
function L.AgeLabel(seconds)
    seconds = L.Int(seconds)
    if seconds < 300 then return 'frisch' end
    if seconds < 1800 then return 'unter einer halben Stunde' end
    if seconds < 3600 then return 'unter einer Stunde' end
    return 'mehrere Stunden'
end

--- Projektil-Liste eines Opfers: neues vorne, abgelaufene raus, hoechstens max
function L.PushBullet(list, entry, now, expireSeconds, max)
    local out = { entry }
    for _, b in ipairs(list or {}) do
        if #out >= max then break end
        if now - (b.at or 0) <= expireSeconds then out[#out + 1] = b end
    end
    return out
end

--- Zwei Kennungen vergleichen
function L.SameFp(a, b) return L.ValidFp(a) and a == b end
