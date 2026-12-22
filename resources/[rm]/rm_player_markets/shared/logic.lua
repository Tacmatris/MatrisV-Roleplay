--[[
    rm_player_markets :: shared/logic.lua
    Reine Logik (ohne Natives): Sperrzonen, Marktplaetze, Abstaende, Kosten, Eingaben, Abbau-Regeln. Getestet in tests/test_teil9.lua.
]]

MarketLogic = {}
local L = MarketLogic

function L.Int(v)
    local n = math.tointeger(tonumber(v) or 0)
    if not n then n = math.floor(tonumber(v) or 0) end
    return n
end

local function v3(c)
    if type(c) ~= 'table' and type(c) ~= 'userdata' and type(c) ~= 'vector3' then return nil end
    local x, y, z = tonumber(c.x), tonumber(c.y), tonumber(c.z)
    if not (x and y and z) then return nil end
    return x, y, z
end

function L.Dist2D(a, b)
    local ax, ay = v3(a)
    local bx, by = v3(b)
    if not ax or not bx then return math.huge end
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function L.Dist3D(a, b)
    local ax, ay, az = v3(a)
    local bx, by, bz = v3(b)
    if not ax or not bx then return math.huge end
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

--- Abstand (2D) eines Punktes zur Strecke a-b
function L.DistToSegment(p, a, b)
    local px, py = v3(p)
    local ax, ay = v3(a)
    local bx, by = v3(b)
    if not px or not ax or not bx then return math.huge end
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local t = len2 > 0 and (((px - ax) * dx + (py - ay) * dy) / len2) or 0
    t = math.max(0, math.min(1, t))
    local cx, cy = ax + t * dx, ay + t * dy
    return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

--- Liegt der Punkt in einer Sperrzone? Rueckgabe: Bezeichnung | nil
function L.Forbidden(p, cfg)
    cfg = cfg or {}
    for _, f in ipairs(cfg.points or {}) do
        if L.Dist2D(p, f.coords) <= (f.radius or 0) then return f.label or 'Sperrzone' end
    end
    for _, s in ipairs(cfg.segments or {}) do
        if L.DistToSegment(p, s.a, s.b) <= (s.width or 0) then return s.label or 'Sperrzone' end
    end
    return nil
end

function L.ZoneAt(p, zones)
    local best, bestD
    for _, z in ipairs(zones or {}) do
        local d = L.Dist2D(p, z.coords)
        if d <= z.radius and (not bestD or d < bestD) then best, bestD = z, d end
    end
    return best
end

function L.CityAt(p, cities)
    local best, bestD
    for _, c in ipairs(cities or {}) do
        local d = L.Dist2D(p, c.coords)
        if d <= c.radius and (not bestD or d < bestD) then best, bestD = c.city, d end
    end
    return best or 'state'
end

--- Abstand zu bestehenden Staenden (Liste mit x, y, z). Rueckgabe: true | false
function L.SpacingOk(p, stalls, min, exceptId)
    for _, s in pairs(stalls or {}) do
        if s.id ~= exceptId and L.Dist2D(p, { x = s.x, y = s.y, z = s.z }) < min then return false end
    end
    return true
end

--- Name: UTF-8-sicher, ohne Steuerzeichen und spitze Klammern, Leerraum zusammengefasst
function L.Clean(v, max)
    if type(v) ~= 'string' then return nil end
    if not utf8.len(v) then return nil end
    local s = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

function L.ValidName(v, cfg)
    local s = L.Clean(v, cfg.NameMax)
    if not s or utf8.len(s) < cfg.NameMin then return nil end
    return s
end

local function inList(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

--- Eingaben zum Aufstellen. Rueckgabe: { name, hours, mode } | nil, Grund
function L.ValidSetup(input, cfg, modes)
    if type(input) ~= 'table' then return nil, 'invalid_input' end
    local name = L.ValidName(input.name, cfg)
    if not name then return nil, 'invalid_name' end
    local hours = math.tointeger(tonumber(input.hours))
    if not hours or not inList(cfg.Hours, hours) then return nil, 'invalid_duration' end
    local mode = type(input.mode) == 'string' and input.mode or ''
    if not modes[mode] then return nil, 'invalid_mode' end
    return { name = name, hours = hours, mode = mode }
end

--- Kosten fuer eine Laufzeit. Rueckgabe: gesamt, Standgeld/Pacht, Lohn
function L.Cost(hours, zone, mode, cfg)
    local rate = zone and zone.rentPerHour or cfg.Outside.RentPerHour
    local rent = L.Int(rate) * L.Int(hours)
    local wage = mode == 'npc' and L.Int(cfg.Npc.wagePerHour) * L.Int(hours) or 0
    return rent + wage, rent, wage
end

--- Verlaengerung innerhalb der Hoechstdauer?
function L.CanExtend(createdAt, endsAt, extra, maxHours)
    extra = math.tointeger(tonumber(extra))
    if not extra or extra <= 0 then return false end
    return (L.Int(endsAt) + extra * 3600) - L.Int(createdAt) <= maxHours * 3600
end

function L.ValidPrice(p, cfg)
    p = math.tointeger(tonumber(p))
    if not p or p < cfg.PriceMin or p > cfg.PriceMax then return nil end
    return p
end

function L.ItemAllowed(name, cfg)
    if type(name) ~= 'string' or name == '' then return false end
    if cfg.AllowItems and cfg.AllowItems[name] then return true end
    if cfg.DenyItems and cfg.DenyItems[name] then return false end
    for _, p in ipairs(cfg.DenyPrefix or {}) do
        if name:sub(1, #p) == p then return false end
    end
    return true
end

--- Darf die Obrigkeit abbauen? needsLicense: Stand ausserhalb eines freien Marktplatzes.
--- Rueckgabe: true, Grund | false
function L.RemovalAllowed(needsLicense, licenseValid, forbiddenLabel, expired)
    if forbiddenLabel then return true, 'forbidden_zone' end
    if expired then return true, 'expired' end
    if needsLicense and not licenseValid then return true, 'no_license' end
    return false
end

--- Kasse: passt der Betrag noch hinein?
function L.TillRoom(till, amount, max)
    return L.Int(till) + L.Int(amount) <= L.Int(max)
end

--- Steuer begrenzen: nie negativ, nie mehr als der Umsatz
function L.ClampTax(tax, gross)
    tax = L.Int(tax)
    if tax < 0 or tax > L.Int(gross) then return 0 end
    return tax
end

--- Meldung an die Warenboerse (ganzzahlig, 0 = nichts melden)
function L.EconomyDelta(count, factor)
    return math.floor(L.Int(count) * (tonumber(factor) or 0) + 0.5)
end
