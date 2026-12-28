-- Alle Spuren leben auf dem Server. Wer sie hinterlassen hat, erfährt kein Client.
-- traces[id] = { id, type, coords, bucket, expires, ... }
Traces = {}

local traces, traceCount, nextId = {}, 0, 0
local vehiclePrints = {}   -- [Kennzeichen] = { entity, seats = { [Sitz] = { expires, list = { { id, time } } } } }
local weaponPrints = {}    -- [Waffenspur] = { { id, time } }, Kopie der Datenbank
local weaponLifted = {}    -- [Waffenspur] = Zeitpunkt der letzten Sicherung
local gloves = {}          -- [Spieler] = true, solange er Handschuhe trägt

local noCasings, printModels = {}, {}
for _, name in ipairs(Config.Casings.noCasings) do noCasings[name] = true end
for model, label in pairs(Config.Prints.models) do printModels[joaat(model) & 0xFFFFFFFF] = label end

local function drop(id)
    if traces[id] then
        traces[id] = nil
        traceCount = traceCount - 1
    end
end
Traces.drop = drop

local function add(kind, coords, bucket, minutes, data)
    if traceCount >= Config.Evidence.maxTraces then
        local oldest
        for id in pairs(traces) do
            if not oldest or id < oldest then oldest = id end
        end
        drop(oldest)
    end
    nextId = nextId + 1
    data.id, data.type, data.coords, data.bucket = nextId, kind, coords, bucket
    data.time, data.expires = os.time(), os.time() + minutes * 60
    traces[nextId] = data
    traceCount = traceCount + 1
    return data
end

function Traces.restore(trace)
    if not traces[trace.id] then
        traces[trace.id] = trace
        traceCount = traceCount + 1
    end
end

local function findNear(kind, coords, bucket, distance, match)
    for _, trace in pairs(traces) do
        if trace.type == kind and trace.bucket == bucket and #(trace.coords - coords) <= distance and match(trace) then
            return trace
        end
    end
end

local function extend(trace, minutes)
    trace.time, trace.expires = os.time(), os.time() + minutes * 60
end

local function identifier(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    return xPlayer and xPlayer.identifier
end

-- ---------------------------------------------------------------------------
-- Waffen: Jede Waffe bekommt beim ersten Anfassen eine unsichtbare Kennung in den Metadaten.
-- Die Seriennummer reicht nicht, weil illegale Waffen und Schlagwaffen keine haben.
-- ---------------------------------------------------------------------------
function Traces.weaponTrace(source, weapon)
    local metadata = weapon.metadata or {}
    if metadata.trace then return metadata.trace end
    metadata.trace = ('%s%s'):format(Util.code(os.time()), Util.code(math.random(0, 0xFFFFFFF)))
    exports.ox_inventory:SetMetadata(source, weapon.slot, metadata)
    return metadata.trace
end

function Traces.weaponPrints(trace)
    if not weaponPrints[trace] then
        local rows = MySQL.query.await(
            'SELECT `identifier`, `held_at` FROM `ms_police_weapon_prints` WHERE `trace` = ? ORDER BY `held_at` DESC LIMIT ?',
            { trace, Config.Prints.perSurface }) or {}
        if not weaponPrints[trace] then
            local list = {}
            for i, row in ipairs(rows) do list[i] = { id = row.identifier, time = row.held_at } end
            weaponPrints[trace] = list
        end
    end
    return weaponPrints[trace]
end

RegisterNetEvent('ms_police:weaponHeld', function()
    local source = source
    if gloves[source] or not Police.throttle(source, 'weapon', 500) then return end
    local id = identifier(source)
    local weapon = id and exports.ox_inventory:GetCurrentWeapon(source)
    if not weapon then return end

    local item = exports.ox_inventory:Items(weapon.name)
    if not item or item.throwable then return end

    Police.waitReady()
    local trace, now = Traces.weaponTrace(source, weapon), os.time()
    Util.touch(Traces.weaponPrints(trace), id, now, Config.Prints.perSurface)
    MySQL.prepare(
        'INSERT INTO `ms_police_weapon_prints` (`trace`, `identifier`, `held_at`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `held_at` = VALUES(`held_at`)',
        { trace, id, now })
end)

-- ---------------------------------------------------------------------------
-- Patronenhülsen und Blut. Ort und Waffe bestimmt der Server, der Client meldet nur, dass etwas passiert ist.
-- ---------------------------------------------------------------------------
RegisterNetEvent('ms_police:shots', function(count)
    local source = source
    count = math.min(math.floor(tonumber(count) or 0), 40)
    if count < 1 or not Police.throttle(source, 'shots', 200) then return end

    local weapon = exports.ox_inventory:GetCurrentWeapon(source)
    if not weapon or noCasings[weapon.name] then return end
    local item = exports.ox_inventory:Items(weapon.name)
    if not item or not item.ammoname then return end

    local coords = Police.coords(source)
    local bucket = GetPlayerRoutingBucket(source)
    local trace = Traces.weaponTrace(source, weapon)
    local found = findNear('casing', coords, bucket, Config.Casings.mergeDistance, function(t) return t.weapon == trace end)
    if found then
        found.count = found.count + count
        return extend(found, Config.Casings.lifetime)
    end

    local ammo = exports.ox_inventory:Items(item.ammoname)
    add('casing', coords, bucket, Config.Casings.lifetime, {
        weapon = trace,
        ammo = ammo and ammo.label or item.ammoname,
        serial = weapon.metadata.serial,
        registered = weapon.metadata.registered,
        count = count,
    })
end)

local function leaveBlood(source, pool)
    local id = identifier(source)
    local coords = Police.coords(source)
    if not id or not coords then return end
    local bucket = GetPlayerRoutingBucket(source)
    local found = findNear('blood', coords, bucket, 1.0, function(t) return t.person == id end)
    if found then
        found.pool = found.pool or pool
        return extend(found, Config.Blood.lifetime)
    end
    add('blood', coords, bucket, Config.Blood.lifetime, { person = id, pool = pool })
end

RegisterNetEvent('ms_police:bleed', function(pool)
    if Police.throttle(source, 'bleed', 700) then leaveBlood(source, pool == true) end
end)

-- ---------------------------------------------------------------------------
-- Fingerabdrücke an Fahrzeugen und Gegenständen
-- ---------------------------------------------------------------------------
RegisterNetEvent('ms_police:gloves', function(state)
    gloves[source] = state == true or nil
end)

local function touchVehicle(source, entity, seat)
    local id = identifier(source)
    if not id or gloves[source] then return end
    local plate = Util.trim(GetVehicleNumberPlateText(entity))
    if plate == '' then return end

    local entry = vehiclePrints[plate] or { seats = {} }
    vehiclePrints[plate] = entry
    entry.entity = entity
    local surface = entry.seats[seat] or { list = {} }
    entry.seats[seat] = surface
    surface.expires = os.time() + Config.Prints.lifetime * 60
    Util.touch(surface.list, id, os.time(), Config.Prints.perSurface)
end

RegisterNetEvent('ms_police:vehicleEntered', function()
    local source = source
    if not Police.throttle(source, 'vehicle', 300) then return end
    local _, ped = Police.coords(source)
    local entity = ped and GetVehiclePedIsIn(ped, false) or 0
    if entity == 0 then return end
    for seat = -1, 6 do
        if GetPedInVehicleSeat(entity, seat) == ped then return touchVehicle(source, entity, seat) end
    end
end)

local function leavePrint(source, coords, label)
    local id = identifier(source)
    if not id or gloves[source] then return false end
    label = tostring(label or 'Gegenstand')
    coords = vec3(coords.x, coords.y, coords.z)
    local bucket = GetPlayerRoutingBucket(source)
    local found = findNear('print', coords, bucket, 0.8, function(t) return t.label == label end)
    if found then
        extend(found, Config.Prints.lifetime)
    else
        found = add('print', coords, bucket, Config.Prints.lifetime, { label = label, list = {} })
    end
    Util.touch(found.list, id, os.time(), Config.Prints.perSurface)
    return true
end

RegisterNetEvent('ms_police:touch', function(model, coords)
    local source = source
    local label = math.type(model) == 'integer' and printModels[model & 0xFFFFFFFF]
    if not label or type(coords) ~= 'vector3' or not Police.throttle(source, 'touch', 1500) then return end
    if Police.near(source, coords, 3.0) then leavePrint(source, coords, label) end
end)

local hooked
local function registerHook()
    hooked = pcall(function()
        exports.ox_inventory:registerHook('openInventory', function(payload)
            local source, kind = payload.source, payload.inventoryType
            local plate = (kind == 'trunk' or kind == 'glovebox') and Util.trim(tostring(payload.inventoryId):sub(6))
            if plate then Police.inventoryOpened(plate) end

            local label = Config.Prints.inventories[kind]
            local coords, ped = Police.coords(source)
            if not label or not coords then return end

            if kind == 'trunk' then
                for _, vehicle in ipairs(GetAllVehicles()) do
                    if #(GetEntityCoords(vehicle) - coords) < 10.0 and Util.trim(GetVehicleNumberPlateText(vehicle)) == plate then
                        return touchVehicle(source, vehicle, 'boot')
                    end
                end
            elseif kind ~= 'glovebox' then
                local heading = math.rad(GetEntityHeading(ped))
                leavePrint(source, coords + vec3(-math.sin(heading) * 0.5, math.cos(heading) * 0.5, 0.0), label)
            end
        end)
    end)
end

CreateThread(registerHook)
AddEventHandler('onResourceStart', function(resource)
    if resource ~= 'ox_inventory' then return end
    Wait(2000)
    registerHook()
end)

-- Für eigene Scripts, zum Beispiel beim Ladenraub:
-- exports.ms_police:LeavePrint(source, coords, 'Tresor')  -- false, wenn der Spieler Handschuhe trägt
-- exports.ms_police:LeaveBlood(source, true)              -- true = Lache, sonst Tropfen
exports('LeavePrint', leavePrint)
exports('LeaveBlood', function(source, pool) leaveBlood(source, pool == true) end)

-- ---------------------------------------------------------------------------
-- Was sieht ein Beamter mit Taschenlampe?
-- ---------------------------------------------------------------------------
local dropCache, dropTime = {}, 0
local function weaponDrops()
    if GetGameTimer() - dropTime > 2000 then
        dropTime = GetGameTimer()
        local ok, drops = pcall(function() return exports.ox_inventory:GetDrops() end)
        dropCache = ok and type(drops) == 'table' and drops or {}
    end
    return dropCache
end

-- Waffen mit frischen Abdrücken, die in einem Drop am Boden liegen
local function dropWeapons(dropId)
    local list = {}
    local ok, items = pcall(function() return exports.ox_inventory:GetInventoryItems(dropId) end)
    for _, slot in pairs(ok and type(items) == 'table' and items or {}) do
        local trace = type(slot) == 'table' and slot.metadata and slot.metadata.trace
        if trace then
            local prints = Traces.weaponPrints(trace)
            if prints[1] and prints[1].time > (weaponLifted[trace] or 0) then
                list[#list + 1] = { trace = trace, label = slot.label or slot.name, list = prints }
            end
        end
    end
    return list
end

function Traces.canSee(source)
    if not Police.officer(source) then return false end
    local weapon = exports.ox_inventory:GetCurrentWeapon(source)
    return weapon ~= nil and weapon.name == Config.Evidence.flashlight
end

function Traces.visible(source)
    local list = {}
    local coords = Police.coords(source)
    if not coords then return list end
    local bucket, range = GetPlayerRoutingBucket(source), Config.Evidence.viewDistance + 6.0

    for id, trace in pairs(traces) do
        if trace.bucket == bucket and #(trace.coords - coords) <= range then
            list[#list + 1] = {
                id = id, type = trace.type, coords = trace.coords, label = trace.label,
                count = trace.count or trace.list and #trace.list, ammo = trace.ammo, pool = trace.pool,
            }
        end
    end

    for plate, entry in pairs(vehiclePrints) do
        if DoesEntityExist(entry.entity) and GetEntityRoutingBucket(entry.entity) == bucket
            and #(GetEntityCoords(entry.entity) - coords) <= range then
            for seat, surface in pairs(entry.seats) do
                list[#list + 1] = {
                    id = ('veh:%s:%s'):format(plate, seat), type = 'print', seat = seat,
                    net = NetworkGetNetworkIdFromEntity(entry.entity), count = #surface.list,
                }
            end
        end
    end

    for dropId, record in pairs(weaponDrops()) do
        local c = type(record) == 'table' and record.coords
        if c and #(vec3(c.x, c.y, c.z) - coords) <= range then
            for _, weapon in ipairs(dropWeapons(dropId)) do
                list[#list + 1] = {
                    id = ('drop:%s:%s'):format(dropId, weapon.trace), type = 'print',
                    coords = vec3(c.x, c.y, c.z), label = weapon.label, count = #weapon.list, ground = true,
                }
            end
        end
    end

    return list
end

local function copy(list)
    local out = {}
    for i, entry in ipairs(list) do out[i] = { id = entry.id, time = entry.time } end
    return out
end

-- Nimmt eine Spur vom Tatort. Gibt { type, coords, data } und eine Funktion zum Zurücklegen zurück.
function Traces.take(source, id)
    local bucket = GetPlayerRoutingBucket(source)

    if type(id) == 'number' then
        local trace = traces[id]
        if not trace or trace.bucket ~= bucket then return nil end
        drop(id)
        local data = trace.type == 'print' and { label = trace.label, prints = trace.list }
            or trace.type == 'blood' and { person = trace.person }
            or { weapon = trace.weapon, ammo = trace.ammo, serial = trace.serial, registered = trace.registered, count = trace.count }
        data.time = trace.time
        return { type = trace.type, coords = trace.coords, data = data }, function() Traces.restore(trace) end
    end

    local plate, seat = tostring(id):match('^veh:(.+):([^:]+)$')
    if plate then
        seat = tonumber(seat) or seat
        local entry = vehiclePrints[plate]
        local surface = entry and entry.seats[seat]
        if not surface or not DoesEntityExist(entry.entity) or GetEntityRoutingBucket(entry.entity) ~= bucket then return nil end
        entry.seats[seat] = nil
        local place = seat == 'boot' and 'Kofferraum' or seat == -1 and 'Fahrertür' or 'Beifahrer-/Fondtür'
        return {
            type = 'print', coords = GetEntityCoords(entry.entity), reach = 7.0,
            data = { label = ('Fahrzeug %s, %s'):format(plate, place), prints = surface.list, time = surface.list[1].time },
        }, function() entry.seats[seat] = entry.seats[seat] or surface end
    end

    local dropId, weaponTrace = tostring(id):match('^drop:(.+):([^:]+)$')
    local record = dropId and weaponDrops()[dropId]
    if not record then return nil end
    for _, weapon in ipairs(dropWeapons(dropId)) do
        if weapon.trace == weaponTrace then
            local before = weaponLifted[weaponTrace]
            weaponLifted[weaponTrace] = os.time()
            return {
                type = 'print', coords = vec3(record.coords.x, record.coords.y, record.coords.z),
                data = { label = weapon.label, prints = copy(weapon.list), weapon = weaponTrace, time = weapon.list[1].time },
            }, function() weaponLifted[weaponTrace] = before end
        end
    end
end

CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for id, trace in pairs(traces) do
            if trace.expires <= now then drop(id) end
        end
        for plate, entry in pairs(vehiclePrints) do
            for seat, surface in pairs(entry.seats) do
                if surface.expires <= now then entry.seats[seat] = nil end
            end
            if not next(entry.seats) then vehiclePrints[plate] = nil end
        end
    end
end)

AddEventHandler('playerDropped', function()
    gloves[source] = nil
end)
