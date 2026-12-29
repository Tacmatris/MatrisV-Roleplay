-- Einsatzstellen: Unfall, Baum, Ölspur, Gefahrgut, Tier- und Höhenrettung, Brand mit Menschenrettung
--
-- Eine Einsatzstelle besteht aus Objekten und Aufgaben. Der Server hält den Stand und prüft jeden Schritt, die Clients in der
-- Nähe bauen die Objekte lokal auf. So entstehen keine Netzwerk-Entities und niemand kann etwas überspringen.
--   Objekt:  { kind = 'vehicle' | 'ped' | 'prop' | 'puddle', model, x, y, z, h, ... }
--   Aufgabe: { obj, label, item, consume, needs = { Aufgaben davor }, skill, time, anim, gear = 'abc', apply = function(m) }
--   Personen mit rescue = true können getragen und an einem Rettungsfahrzeug übergeben werden, sobald needs erledigt ist.
Missions = { list = {} }

local cfg, items = Config.Scenarios, Config.Items
local nextId = 0
local builders = {}

local LABELS = {
    fire = 'Brand', rescue_fire = 'Brand, Menschenleben in Gefahr', accident = 'Verkehrsunfall, Person eingeklemmt', tree = 'Baum auf Straße', oil = 'Ölspur',
    hazmat = 'Gefahrgut ausgelaufen', cat = 'Katze auf Dach', crane = 'Person auf Kran', hiker = 'Wanderer abgestürzt',
}
local SNAP = { accident = 'road', tree = 'road', oil = 'road', hazmat = 'road', cat = 'roof', hiker = 'ground' }

-- Punkt relativ zur Einsatzstelle: rechts, vorne, oben, Drehung
local function at(m, right, forward, up, turn)
    local h = math.rad(m.heading)
    return {
        x = m.coords.x + right * math.cos(h) - forward * math.sin(h), y = m.coords.y + right * math.sin(h) + forward * math.cos(h),
        z = m.coords.z + (up or 0.0), h = (m.heading + (turn or 0.0)) % 360.0,
    }
end

local function object(m, id, kind, model, place, extra)
    local o = extra or {}
    o.kind, o.model, o.x, o.y, o.z, o.h = kind, model, place.x, place.y, place.z, place.h
    m.objects[id] = o
    return o
end

local function pick(list) return list[math.random(#list)] end
local CARS = { 'asea', 'premier', 'blista', 'primo', 'stanier', 'emperor', 'ingot' }
local PEOPLE = { 'a_m_m_business_01', 'a_f_y_business_01', 'a_m_y_hipster_01', 'a_f_m_downtown_01', 'a_m_m_skater_01' }
local LYING = { dict = 'dead', clip = 'dead_a' }

function builders.accident(m)
    object(m, 'car1', 'vehicle', pick(CARS), at(m, 0.0, 0.0, 0.0, 25.0), { wreck = 0.9 })
    object(m, 'car2', 'vehicle', pick(CARS), at(m, 1.2, 5.2, 0.0, 150.0), { wreck = 0.7 })
    object(m, 'victim', 'ped', pick(PEOPLE), at(m, 0.0, 0.0), { seat = { 'car1', -1 }, rescue = true, needs = { 'free' }, pose = LYING })
    m.tasks = {
        stable = { obj = 'car1', label = 'Fahrzeug abstützen', icon = 'angle-up', item = items.stabilisers, time = 5000, anim = 'kneel', apply = function() m.objects.car1.stable = true end },
        door = { obj = 'car1', label = 'Tür aufspreizen', icon = 'door-open', item = items.spreader, needs = { 'stable' }, time = 7000, carry = 'spreader', sound = 'spreader',
            skill = Config.Tools.spreadSkill, anim = 'heavy', apply = function() m.objects.car1.doors = { 0 } end },
        cut = { obj = 'car1', label = 'Karosserie aufschneiden', icon = 'scissors', item = items.cutter, needs = { 'door' }, time = 9000, carry = 'spreader', sound = 'spreader',
            skill = Config.Tools.cutSkill, anim = 'heavy', apply = function() m.objects.car1.doors = { 0, 2 } end },
        aid = { obj = 'victim', label = 'Erstversorgung', icon = 'kit-medical', item = items.aid, consume = true, needs = { 'door' }, time = 6000, anim = 'kneel' },
        free = { obj = 'car1', label = 'Person befreien', icon = 'person-falling', needs = { 'cut', 'aid' }, time = 5000, anim = 'hand', apply = function()
            local v, spot = m.objects.victim, at(m, -2.2, 0.0)
            v.seat, v.x, v.y, v.z, v.h = nil, spot.x, spot.y, spot.z, spot.h
        end },
    }
    m.medical = true
end

function builders.tree(m)
    object(m, 'tree', 'prop', { 'prop_tree_fallen_01', 'prop_tree_fallen_02', 'prop_logpile_07b', 'prop_log_01' }, at(m, 0.0, 0.0, 0.0, 90.0), { ground = true })
    m.tasks = {}
    for i, label in ipairs({ 'Äste absägen', 'Stamm durchsägen', 'Reste zerlegen und räumen' }) do
        m.tasks['cut' .. i] = {
            obj = 'tree', label = label, icon = 'tree', item = items.chainsaw, needs = i > 1 and { 'cut' .. i - 1 } or nil, time = 9000, skill = { 'easy', 'easy', 'medium' },
            anim = 'heavy', carry = 'chainsaw', sound = 'chainsaw', apply = i == 3 and function() m.objects.tree.hidden = true end or nil,
        }
    end
end

function builders.oil(m)
    m.tasks = {}
    for i = 1, 4 do
        local id = 'oil' .. i
        object(m, id, 'puddle', nil, at(m, Util.random(-1.2, 1.2), (i - 1) * 5.0), { size = Util.random(2.6, 3.8) })
        m.tasks[id] = { obj = id, label = 'Ölbindemittel streuen', icon = 'broom', item = items.binder, consume = true, time = 7000, anim = 'sweep',
            apply = function() m.objects[id].hidden = true end }
    end
end

local SUBSTANCES = {
    { name = 'Ammoniak', un = 1005 }, { name = 'Chlor', un = 1017 }, { name = 'Salzsäure', un = 1789 }, { name = 'Schwefelsäure', un = 1830 },
}
function builders.hazmat(m)
    local substance = pick(SUBSTANCES)
    object(m, 'truck', 'vehicle', 'benson', at(m, 0.0, -5.0), { wreck = 0.3 })
    for i = 1, 3 do object(m, 'barrel' .. i, 'prop', { 'prop_barrel_02b', 'prop_barrel_01a' }, at(m, (i - 2) * 1.6, 1.0 + i * 0.4), { ground = true, leak = i == 2 }) end
    m.zone = { radius = 14.0 }
    m.tasks = {
        cordon = { label = 'Sperrzone einrichten (Absperrband aufstellen)', auto = function() return Place.near('tape', m.coords, 45.0) ~= nil end },
        measure = { obj = 'barrel2', label = 'Stoff messen', icon = 'gauge', item = items.detector, gear = 'abc', time = 6000, anim = 'hand',
            result = ('%s, UN %d. Leck abdichten und Stoff binden.'):format(substance.name, substance.un) },
        seal = { obj = 'barrel2', label = 'Leck abdichten', icon = 'wrench', item = items.leakKit, consume = true, gear = 'abc', needs = { 'measure' }, time = 10000,
            skill = { 'easy', 'medium', 'medium' }, anim = 'kneel', apply = function() m.objects.barrel2.leak = nil m.zone.radius = 7.0 end },
        bind = { obj = 'barrel2', label = 'Chemikalienbinder ausbringen', icon = 'spray-can', item = items.chemBinder, consume = true, gear = 'abc', needs = { 'seal' }, time = 9000,
            anim = 'sweep', apply = function() m.zone = nil end },
    }
end

function builders.cat(m)
    object(m, 'cat', 'ped', 'a_c_cat_01', at(m, 0.0, 0.0), { animal = true })
    m.tasks = {
        catch = { obj = 'cat', label = 'Katze einfangen', icon = 'cat', item = items.carrier, time = 5000, skill = { 'easy', 'easy' }, anim = 'pickup',
            result = 'Die Katze sitzt in der Box. Gut gemacht!', apply = function() m.objects.cat.hidden = true end },
    }
end

function builders.crane(m)
    local drop = m.location.drop or m.coords
    object(m, 'victim', 'ped', pick(PEOPLE), at(m, 0.0, 0.0), { rescue = true, scared = true, needs = {} })
    m.tasks = {
        calm = { obj = 'victim', label = 'Person ansprechen und beruhigen', icon = 'comments', time = 6000, anim = 'hand' },
        rope = { obj = 'victim', label = 'Sichern und abseilen', icon = 'person-falling-burst', item = items.rope, needs = { 'calm' }, time = 9000, skill = { 'easy', 'medium', 'medium' },
            anim = 'heavy', optional = true, result = 'Die Person ist unten. Bring sie zum Rettungsfahrzeug.', apply = function()
                local v = m.objects.victim
                v.x, v.y, v.z = drop.x, drop.y, drop.z
            end },
    }
    m.medical = true
end

function builders.hiker(m)
    object(m, 'victim', 'ped', pick(PEOPLE), at(m, 0.0, 0.0), { rescue = true, needs = { 'secure' }, pose = LYING })
    m.tasks = {
        aid = { obj = 'victim', label = 'Erstversorgung', icon = 'kit-medical', item = items.aid, consume = true, time = 7000, anim = 'kneel' },
        secure = { obj = 'victim', label = 'Im Rettungsgurt sichern', icon = 'link', item = items.rope, needs = { 'aid' }, time = 6000, skill = { 'easy', 'medium' }, anim = 'kneel' },
    }
    m.medical = true
end

function builders.fire(m)
    m.fire = Fires.start({
        coords = m.coords, type = m.location.type, size = 8, max = 30, label = m.location.label, alarm = false,
        cause = { kind = pick({ 'technical', 'technical', 'negligence', 'cooking' }) }, bucket = m.bucket,
    })
end

function builders.rescue_fire(m)
    builders.fire(m)
    local v = m.location.victim or vec4(m.coords.x, m.coords.y, m.coords.z, 0.0)
    object(m, 'victim', 'ped', pick(PEOPLE), { x = v.x, y = v.y, z = v.z, h = v.w or 0.0 }, { rescue = true, scared = true, needs = {}, snap = m.location.snapVictim })
    m.medical = true
end

-- ---------------------------------------------------------------------------
-- Ablauf
-- ---------------------------------------------------------------------------
local function snapshot(m)
    if m.pending then return { type = m.type, snap = m.pending, x = m.coords.x, y = m.coords.y, z = m.coords.z } end
    local tasks = {}
    for id, t in pairs(m.tasks) do
        tasks[id] = { obj = t.obj, label = t.label, icon = t.icon, item = t.item, needs = t.needs, gear = t.gear, done = t.done or false, optional = t.optional }
    end
    return { type = m.type, label = m.label, x = m.coords.x, y = m.coords.y, z = m.coords.z, objects = m.objects, tasks = tasks, zone = m.zone }
end

local function push(m) Scope.push('mission', m.id, snapshot(m)) end

local function build(m)
    m.objects, m.tasks, m.pending = {}, {}, nil
    builders[m.type](m)
    push(m)
end

local function finish(m, success)
    if not Missions.list[m.id] then return end
    Missions.list[m.id] = nil
    Alarm.closeFor('mission', m.id, success and 'abgeschlossen' or 'abgebrochen')
    if not success and m.fire then Fires.stop(m.fire, 'stopped') end
    -- noch kurz stehen lassen, dann räumt der Abschleppdienst
    SetTimeout(success and 45000 or 500, function() Scope.remove('mission', m.id) end)
    if success then
        for source in pairs(m.helpers) do
            if GetPlayerName(source) then
                Bridge.addMoney(source, cfg.account, cfg.reward[m.type] or 0, 'Feuerwehreinsatz')
                FW.notify(source, 'success', ('Einsatz abgeschlossen. Prämie: %d $'):format(cfg.reward[m.type] or 0), m.label)
            end
        end
    end
    TriggerEvent('ms_firejob:onMissionEnded', m.id, m.type, success == true)
end

local function help(m, source, rescued)
    m.helpers[source] = true
    Alarm.join('mission', m.id, source, rescued)
end

local function ready(m, needs)
    for _, id in ipairs(needs or {}) do
        if m.tasks[id] and not m.tasks[id].done then return false end
    end
    return true
end

local function check(m)
    if m.pending or (m.fire and Fires.list[m.fire]) then return end
    for _, t in pairs(m.tasks) do if not t.done and not t.optional then return end end
    for _, o in pairs(m.objects) do if o.rescue and not o.delivered then return end end
    finish(m, true)
end

-- location = Eintrag aus Config.Locations, group = Löschzug oder nil
function Missions.start(kind, location, bucket)
    if not builders[kind] or not location then return nil end
    if (kind == 'fire' or kind == 'rescue_fire') and Util.count(Fires.list) >= Config.Fire.max then return nil end
    nextId = nextId + 1
    local m = {
        id = nextId, type = kind, location = location, label = ('%s, %s'):format(LABELS[kind], location.label or 'unbekannter Ort'),
        coords = vec3(location.coords.x, location.coords.y, location.coords.z), heading = location.heading or 0.0, bucket = bucket or 0,
        started = os.time(), helpers = {}, objects = {}, tasks = {},
    }
    Missions.list[m.id] = m
    m.pending = not location.exact and SNAP[kind] or nil
    Scope.add('mission', m.id, function() return m.coords end, Config.LOD.mission, function() return snapshot(m) end, m.bucket)
    if not m.pending then build(m) end
    local medical = Util.has({ 'rescue_fire', 'accident', 'crane', 'hiker' }, kind)
    Alarm.create({
        title = LABELS[kind], text = location.label, coords = m.coords, place = location.label, mission = m.id, fire = m.fire, medical = medical,
        prio = medical and 1 or 2, code = (kind == 'fire' or kind == 'rescue_fire') and 'F-BRAND' or kind == 'hazmat' and 'ABC' or 'TH',
        voice = kind,
    })
    TriggerEvent('ms_firejob:onMissionStarted', m.id, kind, m.coords)
    return m.id
end

-- Ein Client vor Ort hat den Punkt auf Fahrbahn, Dach oder Boden gelegt
RegisterNetEvent('ms_firejob:mission:snapped', function(id, coords, heading)
    local source = source
    local m = Missions.list[tonumber(id)]
    if not m or not m.pending then return end
    if not Util.has(Scope.subs('mission', m.id), source) then return end
    coords = Util.vec3(coords)
    local limit = m.pending == 'road' and 120.0 or 60.0
    if coords and #(coords.xy - m.coords.xy) <= limit and math.abs(coords.z - m.coords.z) <= 90.0 then
        m.coords, m.heading = coords, Util.number(heading, -360, 360) or m.heading
    end
    build(m)
end)

-- Personen auf Dächern: Höhe der Dachfläche, genauso vom ersten Client
RegisterNetEvent('ms_firejob:mission:height', function(id, objId, z)
    local source = source
    local m = Missions.list[tonumber(id)]
    local o = m and m.objects[objId]
    z = Util.number(z)
    if not o or not o.snap or not z or not Util.has(Scope.subs('mission', m.id), source) then return end
    o.snap = nil
    if math.abs(z - o.z) <= 90.0 then o.z = z end
    push(m)
end)

local function victimCoords(o)
    if o.carrier and o.carrier.t == 'net' then
        local entity = NetworkGetEntityFromNetworkId(o.carrier.id)
        if entity ~= 0 and DoesEntityExist(entity) then return GetEntityCoords(entity) end
    end
    return vec3(o.x, o.y, o.z)
end

local carrying = {}   -- [source] = { m, obj }

local function putDown(source)
    local c = carrying[source]
    if not c then return nil end
    carrying[source] = nil
    local o, coords = c.m.objects[c.obj], FW.coords(source)
    if not o then return nil end
    o.carrier = nil
    if coords then o.x, o.y, o.z, o.h = coords.x, coords.y, coords.z - 0.95, GetEntityHeading(GetPlayerPed(source)) end
    return c.m, o, coords
end

FW.on('mission', {
    task = function(source, id, taskId)
        local m = Missions.list[tonumber(id)]
        local t = m and m.tasks[taskId]
        if not t or t.done or t.auto then return false, 'Das ist schon erledigt.' end
        if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
        if not ready(m, t.needs) then return false, 'Dafür fehlt noch ein Schritt davor.' end
        if t.gear and Gear.suit(source) ~= t.gear then return false, 'Ohne ABC-Schutzanzug gehst du da nicht ran!' end
        if t.item and not Inv.has(source, t.item) then return false, ('Dir fehlt: %s'):format(Inv.label(t.item)) end
        local o = m.objects[t.obj]
        if not o or o.hidden or not FW.near(source, victimCoords(o), 7.0) then return false, 'Du bist zu weit weg.' end
        if t.by and t.by ~= source and FW.busy(t.by) then return false, 'Daran arbeitet schon jemand.' end
        t.by = source
        if t.carry then Attach.set(source, t.carry, true) end
        if t.sound then FW.sound(vec3(o.x, o.y, o.z), t.sound, 30.0, m.bucket) end
        local function clean()
            t.by = nil
            if t.carry then Attach.set(source, t.carry, false) end
        end
        local started = FW.action(source, { label = t.label, time = t.time, skill = t.skill, anim = t.anim, cancel = clean, finish = function()
            clean()
            if t.done or not Missions.list[m.id] then return false, 'Das ist schon erledigt.' end
            if t.item and (t.consume and not Inv.remove(source, t.item, 1) or not t.consume and not Inv.has(source, t.item)) then return false, 'Das Material fehlt.' end
            t.done = true
            help(m, source)
            if t.apply then t.apply(m) end
            push(m)
            check(m)
            return true, t.result or ('%s: erledigt.'):format(t.label)
        end })
        if not started then clean() end
        return started
    end,

    carry = function(source, id, objId)
        local m = Missions.list[tonumber(id)]
        local o = m and m.objects[objId]
        if not o or not o.rescue or o.delivered or o.seat then return false end
        if not FW.isMedic(source) and not FW.isFire(source) then return false, 'Das darf nur der Rettungsdienst oder die Feuerwehr.' end
        if not ready(m, o.needs) then return false, 'Die Person muss erst versorgt und gesichert werden.' end
        if carrying[source] or Ladder.of(source) then return false, 'Das geht gerade nicht.' end
        if o.carrier and o.carrier.t == 'player' then return false, 'Die Person wird schon getragen.' end
        if not FW.near(source, victimCoords(o), 5.0) then return false, 'Du bist zu weit weg.' end
        carrying[source] = { m = m, obj = objId }
        o.carrier = { t = 'player', id = source }
        help(m, source)
        push(m)
        TriggerClientEvent('ms_firejob:mission:carrying', source, true)
        return true
    end,

    put = function(source)
        local m, o, coords = putDown(source)
        if not m then return false end
        TriggerClientEvent('ms_firejob:mission:carrying', source, false)
        local delivered = coords and FW.rescueVehicleNear(coords, 12.0)
        if delivered then
            o.delivered, o.hidden = true, true
            help(m, source, 1)
        end
        push(m)
        check(m)
        return true, delivered and 'Person an den Rettungsdienst übergeben.' or 'Zum Übergeben an ein Rettungsfahrzeug bringen.'
    end,

    -- Getragene Person auf eine Trage in der Nähe legen. Übergeben ist sie, sobald die Trage im Rettungswagen steht.
    stretcher = function(source)
        local coords = FW.coords(source)
        local net = carrying[source] and coords and Medical.stretcherNear(coords, 3.5)
        if not net then return false, 'Hier steht keine freie Trage.' end
        local m, o = putDown(source)
        if not m then return false end
        TriggerClientEvent('ms_firejob:mission:carrying', source, false)
        o.carrier = { t = 'net', id = net, stretcher = true }
        o.by = source
        push(m)
        return true, 'Person liegt auf der Trage. Bring sie zum Rettungswagen.'
    end,

    -- Aus dem Obergeschoss in den Korb der Drehleiter
    basket = function(source, id, objId)
        local m = Missions.list[tonumber(id)]
        local o = m and m.objects[objId]
        if not o or not o.rescue or o.delivered or o.carrier or o.seat then return false end
        local basket = Ladder.basketNear(source, vec3(o.x, o.y, o.z))
        if not basket then return false, 'Der Korb ist zu weit weg.' end
        if not ready(m, o.needs) then return false, 'Die Person muss erst versorgt und gesichert werden.' end
        o.carrier = { t = 'net', id = basket }
        help(m, source)
        push(m)
        return true, 'Person ist im Korb. Jetzt vorsichtig nach unten.'
    end,
})

-- Jede Sekunde: automatische Aufgaben, Gefahrenzone, Zeitlimit
CreateThread(function()
    while true do
        Wait(1000)
        for _, m in pairs(Missions.list) do
            if not m.pending then
                for _, t in pairs(m.tasks) do
                    if t.auto and not t.done and t.auto() then
                        t.done = true
                        push(m)
                        check(m)
                    end
                end
                if m.zone then
                    for _, source in ipairs(Scope.subs('mission', m.id)) do
                        if FW.near(source, m.coords, m.zone.radius) then Gear.contaminate(source, true) end
                    end
                end
                for _, o in pairs(m.objects) do
                    -- Korb weg, Person bleibt dort liegen
                    if o.carrier and o.carrier.t == 'net' then
                        local entity = NetworkGetEntityFromNetworkId(o.carrier.id)
                        if entity == 0 or not DoesEntityExist(entity) then
                            o.carrier = nil
                            push(m)
                        else
                            local c = GetEntityCoords(entity)
                            o.x, o.y, o.z = c.x, c.y, c.z
                            if o.carrier.stretcher and Medical.loaded(o.carrier.id) then
                                o.carrier, o.delivered, o.hidden = nil, true, true
                                help(m, o.by, 1)
                                push(m)
                                check(m)
                            end
                        end
                    end
                end
            end
            if os.time() - m.started > cfg.timeout * 60 then finish(m, false) end
        end
    end
end)

AddEventHandler('ms_firejob:fireEnded', function(fire)
    for _, m in pairs(Missions.list) do
        if m.fire == fire.id then
            for source in pairs(fire.helpers) do help(m, source) end
            check(m)
        end
    end
end)

local function dropCarried(source)
    local m = putDown(source)
    if m then push(m) end
end
AddEventHandler('playerDropped', function() dropCarried(source) end)
AddEventHandler('ms_firejob:offDuty', function(source)
    dropCarried(source)
    TriggerClientEvent('ms_firejob:mission:carrying', source, false)
end)

function Missions.stopAll()
    local list = {}
    for _, m in pairs(Missions.list) do list[#list + 1] = m end
    for _, m in ipairs(list) do finish(m, false) end
end

function Missions.types()
    local list = {}
    for kind in pairs(builders) do list[#list + 1] = kind end
    table.sort(list)
    return list
end

function Missions.random()
    local kind = Util.weighted(cfg.weights)
    local places = kind and Config.Locations[kind]
    if not places or #places == 0 then return nil end
    -- nicht zweimal am selben Ort
    local place = pick(places)
    for _, m in pairs(Missions.list) do if #(m.coords - place.coords) < 150.0 then return nil end end
    return Missions.start(kind, place)
end

CreateThread(function()
    while cfg.enabled do
        Wait(math.floor(Util.random(cfg.interval[1], cfg.interval[2]) * 60000))
        if #Bridge.firefighters() >= cfg.minOnDuty and Util.count(Missions.list) < cfg.maxActive then Missions.random() end
    end
end)

exports('StartMission', function(kind, coords, label)
    coords = Util.vec3(coords)
    return coords and Missions.start(kind, { coords = coords, label = label, exact = true }) or nil
end)
