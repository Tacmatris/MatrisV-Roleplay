--[[
    ox_target (RedM) :: shared/logic.lua
    Reine Logik ohne Natives (in Standard-Lua testbar): Zonen-Geometrie, Options-Normalisierung,
    Gruppen- und Item-Pruefung, Menue-Filter.
]]

TargetLogic = {}
local L = TargetLogic

---------------------------------------------------------------------------
-- Zonen
---------------------------------------------------------------------------
local function v3(t)
    if not t then return nil end
    return { x = t.x or t[1] or 0.0, y = t.y or t[2] or 0.0, z = t.z or t[3] or 0.0 }
end
L.Vec = v3

--- Punkt-in-Polygon (2D, Ray-Casting)
function L.PointInPoly(px, py, pts)
    local inside, j = false, #pts
    for i = 1, #pts do
        local xi, yi, xj, yj = pts[i].x, pts[i].y, pts[j].x, pts[j].y
        if ((yi > py) ~= (yj > py)) and (px < (xj - xi) * (py - yi) / ((yj - yi) ~= 0 and (yj - yi) or 1e-9) + xi) then
            inside = not inside
        end
        j = i
    end
    return inside
end

--- Erzeugt eine normalisierte Zone. kind: 'sphere' | 'box' | 'poly'
function L.MakeZone(kind, data)
    data = type(data) == 'table' and data or {}
    local z = { kind = kind, name = data.name, debug = data.debug == true, drawSprite = data.drawSprite }
    if kind == 'sphere' then
        z.coords = v3(data.coords)
        z.radius = tonumber(data.radius) or 2.0
        if not z.coords then return nil, 'coords fehlt' end
    elseif kind == 'box' then
        z.coords = v3(data.coords)
        local s = v3(data.size) or { x = 2.0, y = 2.0, z = 2.0 }
        z.size = { x = math.abs(s.x), y = math.abs(s.y), z = math.abs(s.z) }
        z.rotation = tonumber(data.rotation) or 0.0
        if not z.coords then return nil, 'coords fehlt' end
        local r = math.rad(z.rotation)
        z._cos, z._sin = math.cos(r), math.sin(r)
    elseif kind == 'poly' then
        z.points = {}
        local minZ, maxZ = math.huge, -math.huge
        for _, p in ipairs(type(data.points) == 'table' and data.points or {}) do
            local q = v3(p)
            z.points[#z.points + 1] = q
            if q.z < minZ then minZ = q.z end
            if q.z > maxZ then maxZ = q.z end
        end
        if #z.points < 3 then return nil, 'Polygon braucht mindestens 3 Punkte' end
        local thickness = tonumber(data.thickness) or 4.0
        z.minZ = minZ - thickness / 2
        z.maxZ = maxZ + thickness / 2
        local cx, cy = 0.0, 0.0
        for _, q in ipairs(z.points) do cx, cy = cx + q.x, cy + q.y end
        z.coords = { x = cx / #z.points, y = cy / #z.points, z = (minZ + maxZ) / 2 }
    else
        return nil, 'unbekannter Zonentyp'
    end
    return z
end

function L.ZoneContains(z, p)
    if not z or not p then return false end
    if z.kind == 'sphere' then
        local dx, dy, dz = p.x - z.coords.x, p.y - z.coords.y, p.z - z.coords.z
        return dx * dx + dy * dy + dz * dz <= z.radius * z.radius
    elseif z.kind == 'box' then
        local dx, dy, dz = p.x - z.coords.x, p.y - z.coords.y, p.z - z.coords.z
        -- In lokale Box-Koordinaten drehen (Rotation um Z, Grad wie Entity-Heading)
        local lx = dx * z._cos + dy * z._sin
        local ly = -dx * z._sin + dy * z._cos
        return math.abs(lx) <= z.size.x / 2 and math.abs(ly) <= z.size.y / 2 and math.abs(dz) <= z.size.z / 2
    elseif z.kind == 'poly' then
        if p.z < z.minZ or p.z > z.maxZ then return false end
        return L.PointInPoly(p.x, p.y, z.points)
    end
    return false
end

---------------------------------------------------------------------------
-- Optionen
---------------------------------------------------------------------------
local function isArray(t)
    return type(t) == 'table' and (#t > 0 or next(t) == nil)
end
L.IsArray = isArray

--- ox_target akzeptiert eine einzelne Option oder eine Liste davon
function L.NormalizeOptions(options, resource)
    if type(options) ~= 'table' then return {} end
    local list = (options.label or options.name or options.onSelect or options.event or options.serverEvent or options.export or options.command)
        and { options } or options
    local out = {}
    for _, o in ipairs(list) do
        if type(o) == 'table' and (o.label or o.openMenu) then
            o.resource = o.resource or resource
            out[#out + 1] = o
        end
    end
    return out
end

--- Entfernt Optionen nach Namen (nil = alle der Ressource bzw. alle)
function L.RemoveByName(list, names, resource)
    if not list then return end
    local set
    if type(names) == 'string' then set = { [names] = true }
    elseif type(names) == 'table' then set = {} for _, n in ipairs(names) do set[n] = true end end
    for i = #list, 1, -1 do
        local o = list[i]
        if (set and o.name and set[o.name]) or (not set and (not resource or o.resource == resource)) then
            table.remove(list, i)
        end
    end
end

function L.RemoveByResource(list, resource)
    for i = #list, 1, -1 do
        if list[i].resource == resource then table.remove(list, i) end
    end
end

--- groups: 'job' | { 'job1', 'job2' } | { job = minGrade }. mine: { [job] = grade }
function L.HasGroup(groups, mine)
    if groups == nil then return true end
    mine = mine or {}
    if type(groups) == 'string' then return mine[groups] ~= nil end
    if type(groups) ~= 'table' then return false end
    if isArray(groups) then
        for _, g in ipairs(groups) do if mine[g] ~= nil then return true end end
        return false
    end
    for g, minGrade in pairs(groups) do
        if mine[g] ~= nil and mine[g] >= (tonumber(minGrade) or 0) then return true end
    end
    return false
end

--- items: 'name' | { 'a', 'b' } | { name = count }. countFn(name) -> Anzahl
function L.HasItems(items, anyItem, countFn)
    if items == nil then return true end
    if not countFn then return false end
    local function ok(name, need) return (tonumber(countFn(name)) or 0) >= (need or 1) end
    if type(items) == 'string' then return ok(items, 1) end
    if type(items) ~= 'table' then return false end
    local any = false
    if isArray(items) then
        for _, name in ipairs(items) do
            local has = ok(name, 1)
            if anyItem and has then return true end
            if not anyItem and not has then return false end
            any = any or has
        end
    else
        for name, need in pairs(items) do
            local has = ok(name, tonumber(need) or 1)
            if anyItem and has then return true end
            if not anyItem and not has then return false end
            any = any or has
        end
    end
    return not anyItem or any
end

--- Filtert Optionen fuer das aktuelle Menue (menuName/openMenu wie ox_target)
function L.FilterMenu(options, currentMenu)
    local out = {}
    for _, o in ipairs(options) do
        if (o.menuName or nil) == (currentMenu or nil) then out[#out + 1] = o end
    end
    return out
end

--- Daten fuer die Auswahl ohne Funktionen (fuer Events, Server-Events, Exports)
function L.SelectionData(option, ctx)
    local data = {}
    for k, v in pairs(option) do
        local t = type(v)
        if t ~= 'function' and not (t == 'table' and rawget(v, '__cfx_functionReference')) and k ~= 'resource' then data[k] = v end
    end
    for k, v in pairs(ctx or {}) do data[k] = v end
    return data
end
