-- Alle Spuren leben auf dem Server. Wer sie hinterlassen hat, erfährt kein Client.
-- traces[id] = { id, type, coords, bucket, expires, ... }
Traces = {}

local traces, nextId = {}, 0
local counts = { scene = 0, tracks = 0 }   -- Schuh- und Reifenspuren zählen für sich, sonst verdrängen sie den Tatort
local vehiclePrints = {}   -- [Kennzeichen] = { entity, model, seats = { [Sitz] = { expires, list = { { id, time } } } } }
local weaponPrints = {}    -- [Waffenspur] = { { id, time } }, Kopie der Datenbank
local weaponLifted = {}    -- [Waffenspur] = Zeitpunkt der letzten Sicherung
local gloves = {}          -- [Spieler] = true, solange er Handschuhe trägt
local shoes = {}           -- [Spieler] = 'male:24:3', was er gerade an den Füßen hat
local fired = {}           -- [Identifier] = Zeitpunkt des letzten Schusses, für den Schmauchspurentest

local noCasings, printModels, revolvers = {}, {}, {}
for _, name in ipairs(Config.Casings.noCasings) do noCasings[name] = true end
for _, name in ipairs(Config.Bullets.withoutCasings) do revolvers[name] = true end
for model, label in pairs(Config.Prints.models) do printModels[joaat(model) & 0xFFFFFFFF] = label end

local function group(kind)
    return (kind == 'shoe' or kind == 'tyre') and 'tracks' or 'scene'
end

local function drop(id)
    local trace = traces[id]
    if trace then
        traces[id] = nil
        counts[group(trace.type)] = counts[group(trace.type)] - 1
    end
end

local function add(kind, coords, bucket, minutes, data)
    local own = group(kind)
    if counts[own] >= (own == 'tracks' and Config.Tracks.max or Config.Evidence.maxTraces) then
        local oldest
        for id, trace in pairs(traces) do
            if group(trace.type) == own and (not oldest or id < oldest) then oldest = id end
        end
        drop(oldest)
    end
    nextId = nextId + 1
    data.id, data.type, data.coords, data.bucket = nextId, kind, coords, bucket
    data.time, data.expires = os.time(), os.time() + minutes * 60
    traces[nextId] = data
    counts[own] = counts[own] + 1
    return data
end

function Traces.restore(trace)
    if not traces[trace.id] then
        traces[trace.id] = trace
        counts[group(trace.type)] = counts[group(trace.type)] + 1
    end
end

-- Wo ist die Spur jetzt? Projektile in Fahrzeugen fahren mit. nil, wenn es das Fahrzeug nicht mehr gibt.
local function place(trace)
    if not trace.entity then return trace.coords end
    if DoesEntityExist(trace.entity) and GetEntityModel(trace.entity) == trace.model then return GetEntityCoords(trace.entity) end
end

-- Nummern von Fahrzeugen vergibt FiveM neu, deshalb zählt auch das Modell
local function vehicleHere(entry, bucket)
    return DoesEntityExist(entry.entity) and GetEntityModel(entry.entity) == entry.model and GetEntityRoutingBucket(entry.entity) == bucket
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
-- impacts = { { pos = Weltposition } oder { net = Netzwerk-ID, pos = Lage am Fahrzeug } }
local function leaveBullets(source, impacts, weapon, ammo)
    local cfg, bucket, own = Config.Bullets, GetPlayerRoutingBucket(source), Police.coords(source)
    if not own then return end
    for i = 1, math.min(#impacts, 5) do
        local impact = type(impacts[i]) == 'table' and impacts[i] or {}
        local pos, entity, coords = impact.pos, nil, impact.pos
        local ok = type(pos) == 'vector3'
        if ok and impact.net then
            entity = math.type(impact.net) == 'integer' and NetworkGetEntityFromNetworkId(impact.net) or 0
            ok = entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 2
                and GetEntityRoutingBucket(entity) == bucket and #pos <= 12.0
            coords = ok and GetEntityCoords(entity)
        end
        if ok and #(coords - own) <= cfg.range then
            local found
            for _, trace in pairs(traces) do
                if trace.type == 'bullet' and trace.weapon == weapon and trace.bucket == bucket and trace.entity == entity
                    and #((trace.offset or trace.coords) - pos) <= cfg.mergeDistance then
                    found = trace
                    break
                end
            end
            if found then
                found.count = found.count + 1
                extend(found, cfg.lifetime)
            else
                add('bullet', coords, bucket, cfg.lifetime, {
                    weapon = weapon, ammo = ammo, count = 1, entity = entity, offset = entity and pos,
                    model = entity and GetEntityModel(entity),
                    label = entity and ('Fahrzeug %s'):format(Util.trim(GetVehicleNumberPlateText(entity))),
                })
            end
        end
    end
end

RegisterNetEvent('ms_police:shots', function(count, impacts)
    local source = source
    count = math.min(math.floor(tonumber(count) or 0), 40)
    impacts = type(impacts) == 'table' and impacts or {}
    if count < 1 and #impacts == 0 or not Police.throttle(source, 'shots', 200) then return end

    local weapon = exports.ox_inventory:GetCurrentWeapon(source)
    if not weapon or noCasings[weapon.name] and not revolvers[weapon.name] then return end
    local item = exports.ox_inventory:Items(weapon.name)
    local id, coords = identifier(source), Police.coords(source)
    if not id or not coords or not item or not item.ammoname then return end

    fired[id] = os.time()
    local ammo = exports.ox_inventory:Items(item.ammoname)
    ammo = ammo and ammo.label or item.ammoname
    local bucket = GetPlayerRoutingBucket(source)
    local trace = Traces.weaponTrace(source, weapon)
    leaveBullets(source, impacts, trace, ammo)
    if count < 1 or noCasings[weapon.name] then return end

    local found = findNear('casing', coords, bucket, Config.Casings.mergeDistance, function(t) return t.weapon == trace end)
    if found then
        found.count = found.count + count
        return extend(found, Config.Casings.lifetime)
    end

    add('casing', coords, bucket, Config.Casings.lifetime, {
        weapon = trace,
        ammo = ammo,
        serial = weapon.metadata.serial,
        registered = weapon.metadata.registered,
        count = count,
    })
end)

-- Sekunden seit dem letzten Schuss, nil ohne Schmauchspuren an den Händen
function Traces.lastShot(id)
    return fired[id] and os.time() - fired[id]
end

function Traces.washHands(source)
    local id = identifier(source)
    if id then fired[id] = nil end
end

RegisterNetEvent('ms_police:washed', function()
    if Config.Residue.swimmingWashes then Traces.washHands(source) end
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
    entry.entity, entry.model = entity, GetEntityModel(entity)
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

-- ---------------------------------------------------------------------------
-- Schuhabdrücke und Reifenspuren. Ob der Boden weich ist oder der Reifen rutscht, sieht nur der Client.
-- ---------------------------------------------------------------------------
local function small(value, max)
    return math.type(value) == 'integer' and value >= -1 and value <= max
end

-- sex = 'male', 'female' oder die Nummer einer anderen Figur
RegisterNetEvent('ms_police:shoes', function(sex, drawable, texture)
    if (sex == 'male' or sex == 'female' or math.type(sex) == 'integer') and small(drawable, 5000) and small(texture, 500) then
        shoes[source] = ('%s:%d:%d'):format(sex, drawable, texture)
    end
end)

function Traces.shoes(source)
    return shoes[source]
end

local function leaveTrack(kind, coords, bucket, owner, max, data)
    -- Wer hin und her läuft, hinterlässt an derselben Stelle keinen zweiten
    local found = findNear(kind, coords, bucket, 2.0, function(t) return t.owner == owner and t[kind] == data[kind] end)
    if found then
        found.heading = data.heading
        return extend(found, Config.Tracks.lifetime)
    end
    local count, oldest = 0, nil
    for id, trace in pairs(traces) do
        if trace.type == kind and trace.owner == owner then
            count = count + 1
            if not oldest or id < oldest then oldest = id end
        end
    end
    if count >= max then drop(oldest) end
    data.owner = owner
    add(kind, coords, bucket, Config.Tracks.lifetime, data)
end

local function ignored(source)
    return Config.Tracks.ignoreOfficers and Police.officer(source) ~= nil
end

RegisterNetEvent('ms_police:step', function()
    local source = source
    if not shoes[source] or not Police.throttle(source, 'step', 600) or ignored(source) then return end
    local id = identifier(source)
    local coords, ped = Police.coords(source)
    if not id or not coords or GetVehiclePedIsIn(ped, false) ~= 0 then return end
    leaveTrack('shoe', coords, GetPlayerRoutingBucket(source), id, Config.Tracks.perPerson,
        { shoe = shoes[source], heading = GetEntityHeading(ped) })
end)

-- wheel = Art der Felge, profile = Nummer der Felge (-1 = Serie), class = Fahrzeugklasse
RegisterNetEvent('ms_police:skid', function(wheel, profile, class)
    local source = source
    if not small(wheel, 50) or not small(profile, 1000) or not small(class, 50) then return end
    if not Police.throttle(source, 'skid', 600) or ignored(source) then return end
    local _, ped = Police.coords(source)
    local vehicle = ped and GetVehiclePedIsIn(ped, false) or 0
    if vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then return end
    -- Serienreifen unterscheiden sich je Modell, gekaufte Felgen sind überall gleich
    local model = profile == -1 and GetEntityModel(vehicle) or 0
    leaveTrack('tyre', GetEntityCoords(vehicle), GetEntityRoutingBucket(vehicle), vehicle, Config.Tracks.perVehicle,
        { tyre = ('%d:%d:%d:%d'):format(wheel, profile, class, model), heading = GetEntityHeading(vehicle) })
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

local function registerHook()
    pcall(function()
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

-- Alle Waffen mit Kennung in einem Inventar: { { trace, label }, ... }
local function weaponsIn(inventory)
    local list = {}
    local ok, items = pcall(function() return exports.ox_inventory:GetInventoryItems(inventory) end)
    for _, slot in pairs(ok and type(items) == 'table' and items or {}) do
        local trace = type(slot) == 'table' and slot.metadata and slot.metadata.trace
        if trace then list[#list + 1] = { trace = trace, label = slot.label or slot.name } end
    end
    return list
end

-- Waffen mit frischen Abdrücken, die in einem Drop am Boden liegen
local function dropWeapons(dropId)
    local list = {}
    for _, weapon in ipairs(weaponsIn(dropId)) do
        weapon.list = Traces.weaponPrints(weapon.trace)
        if weapon.list[1] and weapon.list[1].time > (weaponLifted[weapon.trace] or 0) then list[#list + 1] = weapon end
    end
    return list
end

-- ---------------------------------------------------------------------------
-- Tatort reinigen. removes = { blood = true, print = true }
-- ---------------------------------------------------------------------------
function Traces.clean(source, radius, removes)
    local coords, ped = Police.coords(source)
    if not coords then return end
    local bucket = GetPlayerRoutingBucket(source)
    for id, trace in pairs(traces) do
        if removes[trace.type] and trace.bucket == bucket and #(trace.coords - coords) <= radius then drop(id) end
    end
    if not removes.print then return end

    local inside = GetVehiclePedIsIn(ped, false)
    for plate, entry in pairs(vehiclePrints) do
        if vehicleHere(entry, bucket) and (entry.entity == inside or #(GetEntityCoords(entry.entity) - coords) <= radius + 2.5) then
            vehiclePrints[plate] = nil
        end
    end

    -- Eigene Waffen und solche, die daneben am Boden liegen
    local weapons = weaponsIn(source)
    for dropId, record in pairs(weaponDrops()) do
        local c = type(record) == 'table' and record.coords
        if c and #(vec3(c.x, c.y, c.z) - coords) <= radius then
            for _, weapon in ipairs(weaponsIn(dropId)) do weapons[#weapons + 1] = weapon end
        end
    end
    for _, weapon in ipairs(weapons) do
        weaponPrints[weapon.trace] = {}
        MySQL.prepare('DELETE FROM `ms_police_weapon_prints` WHERE `trace` = ?', { weapon.trace })
    end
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
        local at = trace.bucket == bucket and place(trace)
        if at and #(at - coords) <= range then
            list[#list + 1] = {
                id = id, type = trace.type, coords = at, label = trace.label,
                net = trace.entity and NetworkGetNetworkIdFromEntity(trace.entity), offset = trace.offset,
                count = trace.count or trace.list and #trace.list, ammo = trace.ammo, pool = trace.pool, heading = trace.heading,
            }
        end
    end

    for plate, entry in pairs(vehiclePrints) do
        if vehicleHere(entry, bucket) and #(GetEntityCoords(entry.entity) - coords) <= range then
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

local LONG_REACH = 12.0   -- bis zur Mitte des Fahrzeugs, Busse und Lkw sind lang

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
        local at = trace and trace.bucket == bucket and place(trace)
        if not at then return nil end
        drop(id)
        local data = trace.type == 'print' and { label = trace.label, prints = trace.list }
            or trace.type == 'blood' and { person = trace.person }
            or trace.type == 'shoe' and { shoe = trace.shoe }
            or trace.type == 'tyre' and { tyre = trace.tyre }
            or trace.type == 'bullet' and { weapon = trace.weapon, ammo = trace.ammo, count = trace.count, label = trace.label }
            or { weapon = trace.weapon, ammo = trace.ammo, serial = trace.serial, registered = trace.registered, count = trace.count }
        data.time = trace.time
        return { type = trace.type, coords = at, reach = trace.entity and LONG_REACH, data = data }, function() Traces.restore(trace) end
    end

    local plate, seat = tostring(id):match('^veh:(.+):([^:]+)$')
    if plate then
        seat = tonumber(seat) or seat
        local entry = vehiclePrints[plate]
        local surface = entry and entry.seats[seat]
        if not surface or not vehicleHere(entry, bucket) then return nil end
        entry.seats[seat] = nil
        local place = seat == 'boot' and 'Kofferraum' or seat == -1 and 'Fahrertür' or 'Beifahrer-/Fondtür'
        return {
            type = 'print', coords = GetEntityCoords(entry.entity), reach = LONG_REACH,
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
            if trace.expires <= now or not place(trace) then drop(id) end
        end
        for plate, entry in pairs(vehiclePrints) do
            for seat, surface in pairs(entry.seats) do
                if surface.expires <= now then entry.seats[seat] = nil end
            end
            if not next(entry.seats) then vehiclePrints[plate] = nil end
        end
        for id, time in pairs(fired) do
            if now - time > Config.Residue.lifetime * 60 then fired[id] = nil end
        end
    end
end)

AddEventHandler('playerDropped', function()
    gloves[source], shoes[source] = nil, nil
end)
