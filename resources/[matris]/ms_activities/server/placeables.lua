-- Platzierbare Inventar-Items (Zelt, Stuhl, Lagerfeuer, Tische, Minigolf, Würfelbecher)
-- Item wird beim Platzieren entfernt und beim Abbauen zurückgegeben.
Placeables = { kinds = {}, objects = {}, nextId = 1 }

local function publicObj(o)
    return { id = o.id, kind = o.kind, coords = o.coords, heading = o.heading, rot = o.rot, owner = o.owner, data = o.data }
end

--- def = { item, label, limit, validate(src, extra) -> ok, data|err, canPickup(src, obj) -> ok, err, onPlace(obj, src), onRemove(obj) }
function Placeables.registerKind(kind, def)
    def.kind = kind
    Placeables.kinds[kind] = def
    Bridge.registerUsable(def.item, function(src)
        if FZ.getBusy(src) then return FZ.notify(src, _L('busy'), 'error') end
        if not Bridge.hasItem(src, def.item) then return end
        FZ.emit(src, 'client:placeStart', kind)
    end)
end

function Placeables.get(id) return Placeables.objects[id] end

--- DB-Daten: Bodenneigung wird zusammen mit den Modul-Daten gespeichert
local function dbData(o)
    local d = {}
    for k, v in pairs(o.data or {}) do d[k] = v end
    if o.rot then d._rot = { o.rot.x, o.rot.y } end
    return json.encode(d)
end

function Placeables.update(id, data)
    local o = Placeables.objects[id]
    if not o then return end
    o.data = data
    if Config.Placement.Persist then
        MySQL.update('UPDATE freizeit_placeables SET data = ? WHERE id = ?', { dbData(o), id })
    end
    FZ.emit(-1, 'client:placeableUpdate', id, data)
end

function Placeables.remove(id)
    local o = Placeables.objects[id]
    if not o then return end
    Placeables.objects[id] = nil
    if Config.Placement.Persist then MySQL.update('DELETE FROM freizeit_placeables WHERE id = ?', { id }) end
    FZ.emit(-1, 'client:placeableRemove', id)
    local def = Placeables.kinds[o.kind]
    if def and def.onRemove then pcall(def.onRemove, o) end
end

--- Objekte eines Typs in Reichweite
function Placeables.nearby(kind, coords, radius)
    local out = {}
    for _, o in pairs(Placeables.objects) do
        if (not kind or o.kind == kind) and #(o.coords - coords) <= radius then out[#out + 1] = o end
    end
    return out
end

local function countOwned(ident)
    local n = 0
    for _, o in pairs(Placeables.objects) do if o.owner == ident then n = n + 1 end end
    return n
end

FZ.callback('placeable:place', 1000, function(src, kind, coords, heading, extra, rot)
    local def = Placeables.kinds[kind]
    if not def then return false end
    if type(coords) ~= 'vector3' and type(coords) ~= 'table' then return false end
    local x, y, z, h = FZ.num(coords.x), FZ.num(coords.y), FZ.num(coords.z), FZ.num(heading, -720, 720)
    if not (x and y and z and h) then return false end
    local pos = vector3(x, y, z)
    local ped = FZ.coords(src)
    if not ped or #(ped - pos) > Config.Placement.MaxDistance or math.abs(ped.z - z) > 3.0 then
        FZ.flag(src, 'placeables', 'Platzierung außerhalb der Reichweite')
        return false
    end
    if FZ.getBusy(src) then return false, _L('busy') end
    for _, o in pairs(Placeables.objects) do
        if #(o.coords - pos) < Config.Placement.MinSpacing then return false, _L('place_too_close') end
    end
    local ident = Bridge.getIdentifier(src)
    if countOwned(ident) >= Config.Placement.MaxPerPlayer then return false, _L('place_limit') end
    local ok, data = true, {}
    if def.validate then
        ok, data = def.validate(src, extra, pos)
        if not ok then return false, data end
    end
    if not Bridge.removeItem(src, def.item, 1) then return false, _L('missing_item') end

    local maxTilt = Config.Placement.MaxTilt or 20.0
    local rx = type(rot) == 'table' and FZ.num(rot[1], -maxTilt, maxTilt) or 0.0
    local ry = type(rot) == 'table' and FZ.num(rot[2], -maxTilt, maxTilt) or 0.0
    local obj = { kind = kind, item = def.item, owner = ident, coords = pos, heading = h % 360.0, rot = vector2(rx or 0.0, ry or 0.0), data = data or {} }
    if Config.Placement.Persist then
        obj.id = MySQL.insert.await('INSERT INTO freizeit_placeables (kind, item, owner, x, y, z, heading, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            { kind, def.item, ident, x, y, z, obj.heading, dbData(obj) })
    else
        obj.id = Placeables.nextId
        Placeables.nextId = Placeables.nextId + 1
    end
    Placeables.objects[obj.id] = obj
    if def.onPlace then pcall(def.onPlace, obj, src) end
    FZ.emit(-1, 'client:placeableAdd', publicObj(obj))
    return true
end)

FZ.callback('placeable:pickup', 1000, function(src, id)
    id = FZ.int(id)
    local o = id and Placeables.objects[id]
    if not o then return false end
    if not FZ.isNear(src, o.coords, 4.0) then return false end
    local admin = IsPlayerAceAllowed(src, Config.Placement.AdminAce)
    if o.owner ~= Bridge.getIdentifier(src) and not admin then return false, _L('place_not_owner') end
    local def = Placeables.kinds[o.kind]
    if def.canPickup then
        local ok, err = def.canPickup(src, o)
        if not ok then return false, err end
    end
    if not Bridge.canCarry(src, o.item, 1) then return false, _L('cant_carry') end
    Placeables.remove(id)
    Bridge.addItem(src, o.item, 1)
    return true
end)

FZ.callback('placeable:all', 2000, function()
    local list = {}
    for _, o in pairs(Placeables.objects) do list[#list + 1] = publicObj(o) end
    return list
end)

AddEventHandler(Shared.ev('server:dbReady'), function()
    if not Config.Placement.Persist then return end
    local rows = MySQL.query.await('SELECT * FROM freizeit_placeables') or {}
    for _, r in ipairs(rows) do
        if Placeables.kinds[r.kind] then
            Placeables.objects[r.id] = {
                id = r.id, kind = r.kind, item = r.item, owner = r.owner,
                coords = vector3(r.x, r.y, r.z), heading = r.heading,
                data = r.data and json.decode(r.data) or {},
            }
            local o = Placeables.objects[r.id]
            if o.data._rot then o.rot, o.data._rot = vector2(o.data._rot[1] or 0.0, o.data._rot[2] or 0.0), nil end
            local def = Placeables.kinds[r.kind]
            if def.onLoad then pcall(def.onLoad, Placeables.objects[r.id]) end
        end
    end
    print(('^2[%s]^7 %d platzierte Objekte geladen'):format(RES, #rows))
end)
