-- Wachen und Brandmeldeanlagen aus data/stations.json, dazu die Server-Seite von /stationcreator und die Spinde
Stations = {}

local FILE = 'data/stations.json'
local KINDS = { garages = true, spawnPoints = true, lockers = true, alarms = true, decor = true }
local data = { stations = {}, bma = {} }
local broken = false       -- Datei ist da, aber unlesbar: dann nichts überschreiben

local function point(value)
    local c = Util.vec3(value)
    if not c then return nil end
    return { x = Util.round(c.x, 2), y = Util.round(c.y, 2), z = Util.round(c.z, 2), h = Util.round((Util.number(value.h or value.w, -720, 720) or 0.0) % 360, 1) }
end

-- Radius eines Props: um so viel darf man weiter von seiner Mitte weg sein
local function size(value)
    local r = Util.number(value, 0, 1000)
    return r and Util.round(math.min(math.max(r, 0.4), 3.0), 2) or nil
end

-- Aussehen eines Punkts: NPC oder Objekt, das jeder Client selbst hinstellt, oder etwas, das in der Welt schon da ist
local function cleanLook(raw)
    if type(raw) ~= 'table' then return nil end
    local model = math.type(raw.model) == 'integer' and raw.model or type(raw.model) == 'string' and #raw.model <= 60 and raw.model:match('^[%w_%-%.]+$') or nil
    local r = size(raw.r)
    if raw.kind == 'world' then return { kind = 'world', model = model, r = r } end
    if raw.kind ~= 'npc' and raw.kind ~= 'object' or not model then return nil end
    local look = { kind = raw.kind, model = model, r = raw.kind == 'object' and r or nil }
    if raw.kind == 'npc' then
        for _, pose in ipairs(Config.Creator.poses) do if pose.scenario == raw.scenario then look.scenario = raw.scenario end end
    end
    return look
end

-- Deko ohne NPC oder Objekt gibt es nicht
local function stationPoint(kind, coords, look)
    local p = point(coords)
    if not p then return nil end
    p.look = kind ~= 'spawnPoints' and cleanLook(look) or nil
    if kind == 'decor' and (not p.look or p.look.kind == 'world') then return nil end
    return p
end

-- Nur bekannte Felder übernehmen, damit eine von Hand geänderte Datei nichts kaputt macht
local function cleanStation(raw)
    local at = point(raw)
    local label = Util.text(raw.label, 50)
    if not at or not label or type(raw.id) ~= 'string' then return nil end
    local s = { id = raw.id, label = label, group = Config.Alarm.groups[raw.group] and raw.group or Config.Alarm.defaultGroup, x = at.x, y = at.y, z = at.z, h = at.h }
    for kind in pairs(KINDS) do
        s[kind] = {}
        for _, p in ipairs(type(raw[kind]) == 'table' and raw[kind] or {}) do s[kind][#s[kind] + 1] = type(p) == 'table' and stationPoint(kind, p, p.look) or nil end
    end
    return s
end

local function load()
    local text = LoadResourceFile(RESOURCE, FILE)
    if not text or Util.trim(text) == '' then return end
    local ok, raw = pcall(json.decode, text)
    if not ok or type(raw) ~= 'table' then
        broken = true
        return print(('^1[ms_firejob] %s ist kein gültiges JSON. Solange das so ist, wird nichts gespeichert.^0'):format(FILE))
    end
    for _, station in ipairs(raw.stations or {}) do data.stations[#data.stations + 1] = cleanStation(station) end
    for _, b in ipairs(raw.bma or {}) do
        local at, label = point(b), Util.text(b.label, 60)
        if at and label and type(b.id) == 'string' then
            data.bma[#data.bma + 1] = { id = b.id, label = label, radius = Util.number(b.radius, 3, 150) or 25.0, x = at.x, y = at.y, z = at.z, r = size(b.r) }
        end
    end
end

local function sync(target)
    TriggerClientEvent('ms_firejob:stations', target, data.stations)
end

local function save()
    if broken then return false, 'data/stations.json ist beschädigt. Datei reparieren oder löschen und das Script neu starten.' end
    local old = LoadResourceFile(RESOURCE, FILE)
    if old and Util.trim(old) ~= '' then SaveResourceFile(RESOURCE, 'data/stations.backup.json', old, -1) end
    if not SaveResourceFile(RESOURCE, FILE, json.encode(data, { indent = true }), -1) then return false, 'data/stations.json konnte nicht gespeichert werden.' end
    for source in pairs(Scope.ready()) do sync(source) end
    BMA.load(data.bma)
    return true
end

function Stations.list() return data.stations end

function Stations.get(id)
    for i, station in ipairs(data.stations) do if station.id == id then return station, i end end
end

-- Steht der Spieler an diesem Punkt? Gibt Wache und Punkt zurück.
function Stations.at(source, id, kind, index, distance)
    local station = KINDS[kind] and Stations.get(id)
    local p = station and station[kind][tonumber(index) or 0]
    if p and FW.near(source, p, (distance or 4.0) + (p.look and p.look.r or 0.0)) then return station, p end
end

load()
BMA.load(data.bma)
AddEventHandler('ms_firejob:playerReady', sync)

-- ---------------------------------------------------------------------------
-- /stationcreator
-- ---------------------------------------------------------------------------
lib.addCommand('stationcreator', { help = 'Feuerwachen und Brandmeldeanlagen einrichten', restricted = 'group.admin' }, function(source)
    if source > 0 then TriggerClientEvent('ms_firejob:creator', source, data) end
end)

local function newId(prefix) return ('%s%d%03d'):format(prefix, os.time(), math.random(0, 999)) end

local function bmaBy(id)
    for i, b in ipairs(data.bma) do if b.id == id then return b, i end end
end

local creator = {}

function creator.addStation(d)
    local at, label = point(d.coords), Util.text(d.label, 50)
    if not at or not label then return false, 'Name oder Position fehlt.' end
    local station = cleanStation({ id = newId('w'), label = label, group = d.group, x = at.x, y = at.y, z = at.z, h = at.h })
    data.stations[#data.stations + 1] = station
    return true, station.id
end

function creator.editStation(d)
    local station = Stations.get(d.id)
    if not station then return false, 'Diese Wache gibt es nicht mehr.' end
    local at = d.coords and point(d.coords)
    station.label = Util.text(d.label, 50) or station.label
    station.group = Config.Alarm.groups[d.group] and d.group or station.group
    if at then station.x, station.y, station.z, station.h = at.x, at.y, at.z, at.h end
    return true
end

function creator.deleteStation(d)
    local _, i = Stations.get(d.id)
    if not i then return false, 'Diese Wache gibt es nicht mehr.' end
    table.remove(data.stations, i)
    return true
end

-- index = vorhandenen Punkt ändern, sonst neuer Punkt. look = Aussehen, siehe cleanLook
function creator.setPoint(d)
    local station = Stations.get(d.id)
    if not station or not KINDS[d.kind] then return false, 'Diese Wache gibt es nicht mehr.' end
    local at = stationPoint(d.kind, d.coords, d.look)
    if not at then return false, 'Position oder Modell stimmt nicht.' end
    local list = station[d.kind]
    if d.index then
        if not list[d.index] then return false, 'Diesen Punkt gibt es nicht mehr.' end
        list[d.index] = at
    else
        if #list >= Config.Station.maxPoints then return false, 'Mehr Punkte gehen nicht.' end
        list[#list + 1] = at
    end
    return true
end

function creator.deletePoint(d)
    local station = Stations.get(d.id)
    if not station or not KINDS[d.kind] or not station[d.kind][d.index] then return false, 'Diesen Punkt gibt es nicht mehr.' end
    table.remove(station[d.kind], d.index)
    return true
end

function creator.saveBMA(d)
    local b = d.id and bmaBy(d.id)
    if d.id and not b then return false, 'Diese Anlage gibt es nicht mehr.' end
    local at, label = d.coords and point(d.coords), Util.text(d.label, 60)
    if not b then
        if not at or not label then return false, 'Name oder Position fehlt.' end
        b = { id = newId('b'), radius = 25.0 }
        data.bma[#data.bma + 1] = b
    end
    b.label, b.radius = label or b.label, Util.number(d.radius, 3, 150) or b.radius
    if at then b.x, b.y, b.z, b.r = at.x, at.y, at.z, size(d.r) end
    return true, b.id
end

function creator.deleteBMA(d)
    local _, i = bmaBy(d.id)
    if not i then return false, 'Diese Anlage gibt es nicht mehr.' end
    table.remove(data.bma, i)
    return true
end

lib.callback.register('ms_firejob:creator', function(source, action, d)
    if not FW.isAdmin(source) then
        print(('^3[ms_firejob] %s (%s) wollte ohne Recht den /stationcreator benutzen.^0'):format(GetPlayerName(source), source))
        return false, 'Keine Berechtigung.'
    end
    if not creator[action] or type(d) ~= 'table' then return false, 'Unbekannte Aktion.' end
    if broken then return save() end
    local ok, result = creator[action](d)
    if not ok then return false, result, data end
    local saved, reason = save()
    if not saved then return false, reason, data end
    print(('[ms_firejob] /stationcreator: %s von %s (%s)'):format(action, GetPlayerName(source), source))
    return true, result, data
end)

-- ---------------------------------------------------------------------------
-- Spind
-- ---------------------------------------------------------------------------
local function atLocker(source, id, index)
    return FW.isFire(source) and Stations.at(source, id, 'lockers', index)
end

FW.on('locker', {
    suit = function(source, id, index, on)
        if not atLocker(source, id, index) then return false, 'Du bist zu weit vom Spind weg.' end
        if Gear.suit(source) == 'abc' then return false, 'Zieh erst den ABC-Anzug aus.' end
        Gear.setSuit(source, on and 'turnout' or nil)
        TriggerClientEvent('ms_firejob:outfit', source, on and 'turnout' or nil)
        return true, on and 'Einsatzkleidung angelegt.' or 'Privatkleidung angelegt.'
    end,

    refill = function(source, id, index)
        if not atLocker(source, id, index) then return false, 'Du bist zu weit vom Spind weg.' end
        FW.action(source, { label = 'PA-Flaschen tauschen', time = Config.PA.swapTime, anim = 'hand', finish = function()
            if not atLocker(source, id, index) then return false, 'Du bist zu weit vom Spind weg.' end
            Gear.refill(source)
            return true, ('Alle Flaschen haben wieder %d bar.'):format(Config.PA.fullBar)
        end })
        return true
    end,

    take = function(source, id, index, item)
        if not atLocker(source, id, index) then return false, 'Du bist zu weit vom Spind weg.' end
        for _, entry in ipairs(Config.Locker) do
            if entry.item == item then
                if Inv.count(source, item) >= entry.max then return false, 'Davon hast du genug dabei.' end
                local pa = item == Config.Items.scba or item == Config.Items.bottle
                if not Inv.add(source, item, 1, pa and { bar = Config.PA.fullBar, description = ('Druck: %d bar'):format(Config.PA.fullBar) } or nil) then return false, 'Kein Platz im Inventar.' end
                return true, ('%s genommen.'):format(Inv.label(item))
            end
        end
        return false
    end,

    -- Alles zurücklegen, was aus dem Spind kommt. Volle Beweismittelbeutel bleiben.
    store = function(source, id, index)
        if not atLocker(source, id, index) then return false, 'Du bist zu weit vom Spind weg.' end
        Gear.takeOff(source, true)
        local n = 0
        for _, entry in ipairs(Config.Locker) do
            for _, slot in pairs(Inv.slots(source, entry.item)) do
                if not (slot.metadata and slot.metadata.evidence) and Inv.remove(source, entry.item, slot.count, slot.slot) then n = n + slot.count end
            end
        end
        return n > 0, n > 0 and ('%d Teile zurückgelegt.'):format(n) or 'Du hast nichts aus dem Spind dabei.'
    end,
})
