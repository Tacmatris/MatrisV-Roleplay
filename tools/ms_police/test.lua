-- Testet ms_police ohne Spiel: spielt die Serverabläufe und das Nagelband mit nachgebauten Schnittstellen durch.
-- Aufruf im Hauptordner des Repos: lua5.4 tools/ms_police/test.lua
local ROOT = 'resources/[polizei]/ms_police/'
local passed, failed = 0, 0
local function check(name, ok)
    if ok then passed = passed + 1 else failed = failed + 1; print('FEHLER: ' .. name) end
end

-- Nachgebaute Lua-Umgebung von FiveM ------------------------------------------
local V = {}
V.__index = function(v, k) if k == 'xy' then return vec3(v.x, v.y, 0.0) end end
V.__add = function(a, b) return vec3(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return vec3(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, n) return vec3(a.x * n, a.y * n, a.z * n) end
V.__div = function(a, n) return vec3(a.x / n, a.y / n, a.z / n) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vec3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vec4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
local rawtype = type
function type(v) return rawtype(v) == 'table' and getmetatable(v) == V and 'vector3' or rawtype(v) end
function joaat(text)
    local h = 0
    for i = 1, #text do
        h = (h + text:lower():byte(i)) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h = h ~ (h >> 6)
    end
    h = (h + (h << 3)) & 0xFFFFFFFF
    h = h ~ (h >> 11)
    return (h + (h << 15)) & 0xFFFFFFFF
end

local clock = 100000
local threads = {}
function GetGameTimer() return clock end
function Wait(ms) coroutine.yield(ms or 0) end
function CreateThread(fn) threads[#threads + 1] = { co = coroutine.create(fn), due = clock } end
local function run(ms)
    local stop = clock + ms
    while clock <= stop do
        for i = #threads, 1, -1 do
            local t = threads[i]
            if t.due <= clock then
                local ok, wait = coroutine.resume(t.co)
                if not ok then error(debug.traceback(t.co, wait)) end
                if coroutine.status(t.co) == 'dead' then table.remove(threads, i) else t.due = clock + math.max(wait or 0, 1) end
            end
        end
        clock = clock + 1
    end
end

local events, callbacks, usable, commands, sent = {}, {}, {}, {}, {}
function AddEventHandler(name, fn) events[name] = events[name] or {}; table.insert(events[name], fn) end
function RegisterNetEvent(name, fn) if fn then AddEventHandler(name, fn) end end
function TriggerEvent(name, ...) for _, fn in ipairs(events[name] or {}) do fn(...) end end
function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
local function net(src, name, ...)
    source = src
    local args = table.pack(...)
    for _, fn in ipairs(events[name] or {}) do CreateThread(function() source = src; fn(table.unpack(args, 1, args.n)) end) end
    run(5)
end
local function call(name, src, ...)
    local args, out = table.pack(...), nil
    CreateThread(function() out = table.pack(callbacks[name](src, table.unpack(args, 1, args.n))) end)
    run(50)
    return table.unpack(out, 1, out.n)
end
local function lastNotify(target)
    for i = #sent, 1, -1 do
        if sent[i].name == 'ox_lib:notify' and sent[i].target == target then return sent[i].args[1].description end
    end
end

json = {}
do -- es genügt, Tabellen unverändert wiederzugeben
    local store = {}
    function json.encode(t) store[#store + 1] = t; return 'json:' .. #store end
    function json.decode(s) return store[tonumber(s:sub(6))] end
end
local kvp = {}
function GetResourceKvpString(k) return kvp[k] end
function SetResourceKvp(k, v) kvp[k] = v end
function GetCurrentResourceName() return 'ms_police' end
local started = { ms_carkeys = true }
function GetResourceState(name) return started[name] and 'started' or 'missing' end

-- Welt --------------------------------------------------------------------------
local players, entities, states = {}, {}, {}
local function newPlayer(id, name, job, grade, coords)
    players[id] = { ped = 1000 + id, coords = coords, heading = 0.0, bucket = 0, inv = {}, state = {}, vehicle = 0,
        x = { source = id, identifier = 'char1:' .. name:lower():gsub(' ', ''), job = { name = job, grade = grade, onDuty = true }, getName = function() return name end } }
end
local function byPed(ped) for _, p in pairs(players) do if p.ped == ped then return p end end end
function GetPlayers() local l = {}; for id in pairs(players) do l[#l + 1] = tostring(id) end; return l end
function GetPlayerPed(id) local p = players[tonumber(id)]; return p and p.ped or 0 end
function GetEntityCoords(e) local p = byPed(e); return p and p.coords or entities[e].coords end
function GetEntityHeading(e) local p = byPed(e); return p and p.heading or entities[e].heading end
function GetEntityHealth() return 200 end
function GetPlayerRoutingBucket(id) return players[tonumber(id)].bucket end
function GetEntityRoutingBucket() return 0 end
function GetVehiclePedIsIn(ped) return byPed(ped).vehicle end
function GetPedInVehicleSeat(v, seat) for _, p in pairs(players) do if p.vehicle == v and p.seat == seat then return p.ped end end return 0 end
function GetAllVehicles() local l = {}; for e in pairs(entities) do l[#l + 1] = e end; return l end
function DoesEntityExist(e) return entities[e] ~= nil end
function DeleteEntity(e) entities[e] = nil end
function CreateVehicleServerSetter(model, kind, x, y, z, h)
    local e = 5000 + math.random(1, 1e6)
    entities[e] = { coords = vec3(x, y, z), heading = h, plate = 'ALT', kind = kind }
    return e
end
function SetVehicleNumberPlateText(e, plate) SetPlate = function() entities[e].plate = plate end end -- FiveM setzt es verzögert
function GetVehicleNumberPlateText(e) return entities[e].plate .. ' ' end
function NetworkGetNetworkIdFromEntity(e) return e end
function NetworkGetEntityFromNetworkId(e) return entities[e] and e or byPed(e) and e or 0 end
function GetEntityType(e) return byPed(e) and 1 or entities[e].type or 2 end
function GetEntityModel(e) return entities[e].model or 1 end
GlobalState = {}
local function bag(key)
    states[key] = states[key] or {}
    return { state = setmetatable({}, { __index = function(_, k)
        if k == 'set' then return function(_, n, v) states[key][n] = v end end
        return states[key][k]
    end }) }
end
function Entity(e) return bag('e' .. e) end
function Player(id) return bag('p' .. tonumber(id)) end

-- ox_inventory --------------------------------------------------------------------
local ITEMS = {
    WEAPON_PISTOL = { label = 'Pistole', ammoname = 'ammo-9' }, WEAPON_REVOLVER = { label = 'Revolver', ammoname = 'ammo-44' },
    WEAPON_FLASHLIGHT = { label = 'Taschenlampe' }, WEAPON_GRENADE = { label = 'Granate', throwable = true }, ['ammo-9'] = { label = '9mm' }, ['ammo-44'] = { label = '.44' },
}
local ox, hooks, keys, stash = {}, {}, {}, {}
local function inventory(id) return players[id] and players[id].inv or stash[id] end
function ox:Items(name) return ITEMS[name] end
function ox:GetCurrentWeapon(src) return players[src].inv[players[src].weapon or 0] end
function ox:SetMetadata(id, slot, metadata) inventory(id)[slot].metadata = metadata end
function ox:GetSlot(id, slot) return inventory(id)[slot] end
function ox:GetInventoryItems(id) return inventory(id) end
function ox:Search(id, _, name) local l = {}; for _, s in pairs(inventory(id)) do if s.name == name then l[#l + 1] = s end end; return l end
function ox:CanCarryItem() return true end
function ox:RemoveItem(id, name, count, _, slot)
    for i, s in pairs(inventory(id)) do
        if s.name == name and (not slot or i == slot) and s.count >= count then
            s.count = s.count - count
            if s.count == 0 then inventory(id)[i] = nil end
            return true
        end
    end
    return false
end
function ox:AddItem(id, name, count, metadata)
    if players[id].full and metadata then return false end
    for _, s in pairs(inventory(id)) do
        if s.name == name and not metadata and not next(s.metadata) then s.count = s.count + count; return true end
    end
    local i = 1
    while inventory(id)[i] do i = i + 1 end
    inventory(id)[i] = { name = name, count = count, slot = i, metadata = metadata or {}, label = ITEMS[name] and ITEMS[name].label or name }
    return true
end
function ox:registerHook(name, fn) hooks[name] = fn end
local drops = {}
function ox:GetDrops() return drops end
exports = setmetatable({
    es_extended = { getSharedObject = function() return {
        GetPlayerFromId = function(id) return players[id] and players[id].x end,
        RegisterUsableItem = function(item, cb) usable[item] = cb end,
        GetUsableItems = function() return { rag = true } end,
    } end },
    ox_inventory = ox,
    ms_carkeys = { GiveTempKey = function(_, src, plate) keys[plate] = src end },
}, { __call = function(t, name, fn) t[name] = fn end })

-- Datenbank -------------------------------------------------------------------------
local db = { evidence = {}, persons = {}, prints = {}, cases = {}, links = {} }
local function sql(q, p)
    p = p or {}
    if q:find('SELECT `identifier`, `held_at`') then
        local l = {}
        for key, at in pairs(db.prints) do local t, id = key:match('^(%w+)|(.+)$'); if t == p[1] then l[#l + 1] = { identifier = id, held_at = at } end end
        return l
    elseif q:find('INTO `ms_police_weapon_prints`') then db.prints[p[1] .. '|' .. p[2]] = p[3]
    elseif q:find('DELETE FROM `ms_police_weapon_prints` WHERE `trace`') then
        for key in pairs(db.prints) do if key:match('^%w+') == p[1] then db.prints[key] = nil end end
    elseif q:find('INTO `ms_police_evidence`') then
        db.evidence[#db.evidence + 1] = { id = #db.evidence + 1, type = p[1], data = p[2], officer = p[3], result = p[4] }
        return #db.evidence
    elseif q:find('INTO `ms_police_persons`') then db.persons[p[1]] = p[2]
    elseif q:find('SELECT `identifier`, `name`') then
        local l = {}
        for _, id in ipairs(p[1]) do if db.persons[id] then l[#l + 1] = { identifier = id, name = db.persons[id] } end end
        return l
    elseif q:find('SELECT e%.') then
        local l = {}
        for id = #db.evidence, 1, -1 do
            local e, hit = db.evidence[id], q:find('1 = 1', 1, true)
            if q:find('WHERE e.`id` = ?', 1, true) then hit = id == p[1]
            elseif q:find('e.`id` IN (?)', 1, true) then hit = Util.has(p[1], id)
            elseif q:find('l.`case_id` = ?', 1, true) then hit = db.links[id] == p[1]
            elseif not hit then -- PersonEvidence
                local function has(i) return e.result and e.result:find(p[i]:gsub('%%', ''), 1, true) end
                hit = has(1) or has(2) or (e.type == 'gsr' or e.type == 'alcohol') and p[3]:find(json.decode(e.data).person, 1, true)
            end
            if hit then
                local case = db.links[id]
                l[#l + 1] = { id = id, type = e.type, data = e.data, officer = e.officer, result = e.result, case_id = case, case_title = case and db.cases[case].title }
            end
        end
        return q:find('WHERE e.`id` = ?', 1, true) and l[1] or l
    elseif q:find('INTO `ms_police_cases`') then db.cases[#db.cases + 1] = { id = #db.cases + 1, title = p[1], note = p[2], officer = p[3], closed = 0, created_at = 1 }; return #db.cases
    elseif q:find('UPDATE `ms_police_cases`') then local c = db.cases[p[4]]; c.title, c.note, c.closed = p[1], p[2], p[3]
    elseif q:find('SELECT c%.') then return db.cases
    elseif q:find('FROM `ms_police_cases` WHERE') then return db.cases[p[1]]
    elseif q:find('SELECT 1 FROM `ms_police_evidence`') then return db.evidence[p[1]] and 1
    elseif q:find('INTO `ms_police_case_evidence`') then db.links[p[1]] = p[2]
    elseif q:find('DELETE FROM `ms_police_case_evidence`') then db.links[p[1]] = nil
    elseif q:find('LIKE') then
        local l = {}
        for id = #db.evidence, 1, -1 do
            local r = db.evidence[id].result
            if r and id ~= p[2] and r:find(p[1]:gsub('%%', ''), 1, true) then l[#l + 1] = { id = id } end
        end
        return l
    elseif q:find('SELECT `type`') then return db.evidence[p[1]]
    elseif q:find('SET `result`') then db.evidence[p[2]].result = p[1]
    end
end
local function method() return setmetatable({ await = function(...) Wait(1); return sql(...) end }, { __call = function(_, ...) return sql(...) end }) end
MySQL = { query = method(), scalar = method(), single = method(), insert = method(), update = method(), prepare = method() }

lib = { callback = { register = function(name, fn) callbacks[name] = fn end }, addCommand = function(name, _, fn) commands[name] = fn end }

-- Server laden ------------------------------------------------------------------------
newPlayer(1, 'Olaf Streife', 'police', 4, vec3(454.6, -1017.4, 28.4))
newPlayer(2, 'Toni Täter', 'unemployed', 0, vec3(0.0, 0.0, 30.0))
for _, f in ipairs({ 'config', 'shared/util', 'server/main', 'server/garage', 'server/spikes', 'server/shield', 'server/traces', 'server/evidence', 'server/lab',
    'server/clean', 'server/tests', 'server/props', 'server/ram', 'server/files' }) do
    dofile(ROOT .. f .. '.lua')
end
run(100)
local cop, crook = players[1], players[2]
local function give(p, slot, name, metadata, count) p.inv[slot] = { name = name, slot = slot, count = count or 1, metadata = metadata or {}, label = ITEMS[name] and ITEMS[name].label or name } end

-- Item benutzen und den Fortschritt abwarten. wait = 0 bricht zu früh ab.
local function use(src, item, wait)
    usable[item](src)
    local started = sent[#sent]
    if started.name ~= 'ms_police:action' then return nil, lastNotify(src) end
    run(wait or started.args[3])
    return call('ms_police:action:finish', src, started.args[1])
end

-- Hilfsfunktionen
check('Strecke kreuzt Band', Util.segmentHitsBox(-5, 0, 5, 0, -0.3, -2, 0.3, 2))
check('Strecke daneben', not Util.segmentHitsBox(-5, 3, 5, 3, -0.3, -2, 0.3, 2))
check('Strecke endet davor', not Util.segmentHitsBox(-5, 0, -1, 0, -0.3, -2, 0.3, 2))
check('Rad steht auf Band', Util.segmentHitsBox(0, 0, 0, 0, -0.3, -2, 0.3, 2))
check('Code hat 7 Zeichen', #Util.code(4294967295) == 7 and #Util.code(0) == 7)

-- Garage
local _, err = call('ms_police:garage:spawn', 2, 'missionrow', 1)
check('Zivilist bekommt kein Fahrzeug', err ~= nil and next(entities) == nil)
_, err = call('ms_police:garage:spawn', 1, 'missionrow', 8)
check('Rang zu niedrig', err == 'Dein Rang reicht dafür nicht.')
cop.x.job.onDuty = false
_, err = call('ms_police:garage:spawn', 1, 'missionrow', 1)
check('außer Dienst gesperrt', err ~= nil)
cop.x.job.onDuty = true
local unit = call('ms_police:garage:spawn', 1, 'missionrow', 1)
check('Fahrzeug steht, Kennzeichen 8 Zeichen', unit and #unit.plate == 8 and entities[unit.netId] ~= nil)
check('Schlüssel vergeben', keys[unit.plate] == 1)
_, err = call('ms_police:garage:spawn', 1, 'missionrow', 1)
check('Limit greift, auch bevor das Kennzeichen da ist', err == 'Du hast schon ein Dienstfahrzeug draußen.')
SetPlate()
check('Liste zeigt Fahrzeug', #call('ms_police:garage:out', 1, 'missionrow') == 1)
cop.vehicle, cop.seat = unit.netId, -1
local ok, reason = call('ms_police:garage:store', 1, 'missionrow')
check('zu weit vom Einparkpunkt', not ok)
cop.coords = Config.Garages[1].returns[1]
stash['trunk' .. unit.plate] = { { name = 'money', count = 5 } }
hooks.openInventory({ source = 1, inventoryType = 'trunk', inventoryId = 'trunk' .. unit.plate })
ok, reason = call('ms_police:garage:store', 1, 'missionrow')
check('voller Kofferraum fragt nach', not ok and reason == 'items')
check('Einparken bestätigt', call('ms_police:garage:store', 1, 'missionrow', true) == true and entities[unit.netId] == nil)
cop.vehicle = 0
cop.coords = vec3(454.6, -1017.4, 28.4)
unit = call('ms_police:garage:spawn', 1, 'missionrow', 1)
check('Fremder kann nicht abmelden', not call('ms_police:garage:lost', 2, 'missionrow', unit.plate))
check('Verlust melden', call('ms_police:garage:lost', 1, 'missionrow', unit.plate) and entities[unit.netId] == nil)

-- Nagelband
give(cop, 10, 'spike_strips', nil, 3)
give(crook, 10, 'spike_strips')
usable.spike_strips(2)
check('Zivilist kann kein Nagelband', lastNotify(2) == 'Damit kannst du nicht umgehen.' and not call('ms_police:spikes:place', 2))
check('Nagelband 1 und 2', call('ms_police:spikes:place', 1) and call('ms_police:spikes:place', 1))
check('drittes abgelehnt, Item bleibt', not call('ms_police:spikes:place', 1) and cop.inv[10].count == 1)
local strips = call('ms_police:spikes:list', 1)
check('Einrollen gibt Item zurück', call('ms_police:spikes:pickup', 1, strips[1].id) and cop.inv[10].count == 2)
check('nicht doppelt einrollbar', not call('ms_police:spikes:pickup', 1, strips[1].id) and cop.inv[10].count == 2)

-- Schild
usable.metal_riot_shield(1)
check('Schild hoch', Player(1).state.ms_police_shield == 'metal_riot_shield')
usable.metal_riot_shield(1)
check('Schild runter', Player(1).state.ms_police_shield == false)
usable.metal_riot_shield(2)
check('Zivilist ohne Schild', not Player(2).state.ms_police_shield)

-- Tatort: Täter schießt, blutet, fasst Auto und Kasse an
give(crook, 1, 'WEAPON_PISTOL', { ammo = 10, serial = '123POL456', registered = 'Toni Täter' })
give(crook, 2, 'WEAPON_REVOLVER', { ammo = 6 })
crook.weapon = 1
net(2, 'ms_police:weaponHeld')
check('Waffe hat Kennung und Abdruck', crook.inv[1].metadata.trace ~= nil and next(db.prints) ~= nil)
net(2, 'ms_police:shots', 3); run(300)
net(2, 'ms_police:shots', 2); run(300)
crook.weapon = 2
net(2, 'ms_police:shots', 4); run(300)
crook.weapon = 1
net(2, 'ms_police:bleed'); run(800)
crook.coords = vec3(4.0, 0.0, 30.0)
net(2, 'ms_police:bleed', true)
entities[77] = { coords = vec3(2.0, 2.0, 30.0), heading = 0.0, plate = 'TAETER1' }
crook.vehicle, crook.seat = 77, -1
net(2, 'ms_police:vehicleEntered')
crook.vehicle = 0
net(2, 'ms_police:touch', joaat('prop_till_01'), vec3(4.5, 0.5, 30.0)); run(1600)
net(2, 'ms_police:touch', joaat('prop_till_01'), vec3(400.0, 0.5, 30.0)); run(1600)
net(2, 'ms_police:touch', 12345, vec3(4.5, 0.5, 30.0)); run(1600)
net(2, 'ms_police:gloves', true)
net(2, 'ms_police:touch', joaat('prop_atm_01'), vec3(3.5, 0.5, 30.0))
check('Handschuhe: kein Abdruck', exports.LeavePrint(2, vec3(3.0, 0.0, 30.0), 'Tresor') == false)

cop.coords = vec3(1.0, 0.0, 30.0)
check('ohne Taschenlampe keine Spuren', call('ms_police:evidence:scan', 1) == false)
give(cop, 1, 'WEAPON_FLASHLIGHT'); cop.weapon = 1
give(crook, 5, 'WEAPON_FLASHLIGHT'); crook.weapon = 5
check('Zivilist mit Taschenlampe sieht nichts', call('ms_police:evidence:scan', 2) == false)
crook.weapon = 1

local function scan()
    local by = { casing = {}, bullet = {}, blood = {}, print = {} }
    for _, t in ipairs(call('ms_police:evidence:scan', 1)) do table.insert(by[t.type], t) end
    return by
end
local seen = scan()
check('5 Hülsen als eine Spur, Revolver wirft keine aus', #seen.casing == 1 and seen.casing[1].count == 5 and seen.casing[1].ammo == '9mm')
check('zwei Blutspuren, eine Lache', #seen.blood == 2)
check('Abdruck an Auto und Kasse', #seen.print == 2)
local leak = false
for _, list in pairs(seen) do for _, t in ipairs(list) do if t.person or t.prints or t.list or t.weapon or t.serial then leak = true end end end
check('Client erfährt nicht, von wem die Spur ist', not leak)

-- Waffe am Boden
drops['drop-1'] = { coords = vec3(1.0, 1.0, 30.0) }
stash['drop-1'] = { crook.inv[1] }
run(2100)
seen = scan()
check('Waffe am Boden zeigt Abdrücke', #seen.print == 3)

-- Sichern
_, err = call('ms_police:evidence:collect', 1, seen.casing[1].id, 'Grove Street')
check('ohne Beutel geht nichts', err == 'Du hast keinen leeren Beweismittelbeutel dabei.' and #scan().casing == 1)
give(cop, 2, 'evidence_bag', nil, 10)
cop.full = true
run(1100)
ok, err = call('ms_police:evidence:collect', 1, seen.casing[1].id, 'Grove Street')
check('kein Platz: Spur und Beutel bleiben', not ok and #scan().casing == 1 and cop.inv[2].count == 10)
cop.full = false
local function collect(id) run(1100); return call('ms_police:evidence:collect', 1, id, 'Grove Street') end
check('Hülsen gesichert', collect(seen.casing[1].id) == true and #scan().casing == 0 and cop.inv[2].count == 9)
check('Spur nur einmal', collect(seen.casing[1].id) == false)
local empties = cop.inv[2]
cop.inv[2] = nil
ok, err = collect(seen.blood[1].id)
check('voller Beutel wird nie verbraucht', not ok and err:find('keinen leeren') and #scan().blood == 2)
cop.inv[2] = empties
for _, t in ipairs(seen.blood) do collect(t.id) end
for _, t in ipairs(seen.print) do collect(t.id) end
seen = scan()
check('Tatort leer', #seen.casing + #seen.blood + #seen.print == 0)
check('sechs volle Beutel, Rest leer', cop.inv[2].count == 4 and #ox:Search(1, 'slots', 'evidence_bag') == 7)

-- Labor
check('Labor nur vor Ort', call('ms_police:lab:list', 1) == false)
cop.coords = Config.Lab.locations[1].coords
local items = call('ms_police:lab:list', 1)
check('Labor listet volle Beutel', #items == 6)
local function analyse(slot) run(1100); local good, lines = call('ms_police:lab:analyse', 1, slot); return good and table.concat(lines, '\n') or '' end
local all = {}
for _, it in ipairs(items) do all[#all + 1] = analyse(it.slot) end
local text = table.concat(all, '\n')
check('DNA, FP und BAL im Ergebnis', text:find('DNA%-') and text:find('FP%-') and text:find('BAL%-'))
check('ohne Kartei kein Name bei DNA und Abdruck', not text:find('[DF][NP]A?%-%w+: Toni') and text:find('nicht in der Kartei'))
check('registrierte Waffe erkannt', text:find('123POL456') ~= nil)
check('Querverweis zwischen Spuren', text:find('auch in B%-') ~= nil)

-- Erkennungsdienst
local ok2, why = use(1, 'fingerprint_scanner')
check('niemand in der Nähe', not ok2 and why == 'Es steht niemand nah genug bei dir.')
crook.coords = cop.coords + vec3(1.0, 0.0, 0.0)
check('Abkürzen geht nicht', not use(1, 'fingerprint_scanner', 0) and next(db.persons) == nil)
local good, lines, name = use(1, 'fingerprint_scanner')
check('Person erfasst mit Treffern', good and name == 'Erfasst: Toni Täter' and lines[1]:find('Treffer in B%-') and lines[2]:find('Treffer in B%-'))
text = ''
for _, it in ipairs(items) do text = text .. analyse(it.slot) end
check('jetzt nennt das Labor den Namen', text:find('Toni Täter') and not text:find('nicht in der Kartei'))

-- Ablaufzeit
cop.coords = vec3(1.0, 0.0, 30.0); crook.coords = vec3(1.0, 0.0, 30.0)
net(2, 'ms_police:gloves', false)
net(2, 'ms_police:bleed')
check('neue Blutspur', #scan().blood == 1)
local realTime = os.time
os.time = function(t) return t and realTime(t) or realTime() + Config.Blood.lifetime * 60 + 5 end
run(60500)
check('Spur verschwindet nach Ablauf', #scan().blood == 0)
os.time = realTime

-- Einschüsse und Schmauch
local function shoot(count, impacts) run(300); net(2, 'ms_police:shots', count, impacts); run(50) end
crook.inv[1] = { name = 'WEAPON_PISTOL', slot = 1, count = 1, metadata = stash['drop-1'][1].metadata, label = 'Pistole' }
drops, stash['drop-1'] = {}, nil
cop.coords, crook.coords, crook.weapon = vec3(200.0, 0.0, 30.0), vec3(200.0, 0.0, 30.0), 1
entities[78] = { coords = vec3(204.0, 0.0, 30.0), heading = 0.0, plate = 'OPFER1', model = 5 }
shoot(3, { { pos = vec3(205.0, 3.0, 31.0) }, { pos = vec3(205.1, 3.0, 31.0) }, { net = 78, pos = vec3(1.0, 0.5, 0.2) } })
seen = scan()
local wall, car = seen.bullet[1], seen.bullet[2]
if wall and wall.net then wall, car = car, wall end
check('zwei Treffer in der Wand sind eine Spur, einer steckt im Auto', #seen.bullet == 2 and wall.count == 2 and car.net == 78 and car.offset.x == 1.0)
entities[80] = { coords = vec3(203.0, 0.0, 30.0), plate = '', type = 3 }
shoot(1, { { pos = vec3(900.0, 0.0, 30.0) }, { net = 999, pos = vec3(0, 0, 0) }, { net = 78, pos = vec3(90.0, 0, 0) }, { net = 80, pos = vec3(0, 0, 0) }, { pos = 'x' } })
shoot(1, 'x')
check('erfundene Einschläge zählen nicht', #scan().bullet == 2)
cop.coords = vec3(900.0, 0.0, 30.0)
check('Einschlag außer Reichweite zählt nicht', #scan().bullet == 0)
entities[78].coords = vec3(190.0, 0.0, 30.0)
cop.coords = vec3(191.0, 0.0, 30.0)
check('Projektil fährt mit dem Auto mit', collect(car.id) == true and #scan().bullet == 1)
cop.coords = vec3(204.0, 2.0, 30.0)
check('Projektil aus der Wand', collect(wall.id) == true and #scan().bullet == 0)
crook.weapon = 2
shoot(1, { { pos = vec3(205.0, -3.0, 31.0) } })
seen = scan()
check('Revolver: Projektil, aber keine neue Hülse', #seen.bullet == 1 and seen.bullet[1].ammo == '.44' and #seen.casing == 1)
collect(seen.casing[1].id)
entities[78] = nil
cop.coords = Config.Lab.locations[1].coords
text = ''
for _, it in ipairs(call('ms_police:lab:list', 1)) do text = text .. analyse(it.slot) .. '\n' end
check('Projektil: Kaliber und Treffer zur Hülse', text:find('Kaliber: 9mm') and text:find('Ballistik BAL%-%w+ %(auch in B%-'))

give(cop, 20, 'gsr_test', nil, 5)
check('Schmauchtest braucht eine Person', not use(1, 'gsr_test') and cop.inv[20].count == 5)
crook.coords = cop.coords
local gsr
good, gsr, name = use(1, 'gsr_test')
check('Schütze positiv, Test verbraucht', good and gsr[1] == 'Positiv: deutliche Schmauchspuren' and name == 'Schmauchspurentest' and cop.inv[20].count == 4)
os.time = function(t) return t and realTime(t) or realTime() + 30 * 60 end
good, gsr = use(1, 'gsr_test')
check('nach 30 Minuten nur noch schwach', gsr[1] == 'Positiv: schwache Schmauchspuren')
os.time = function(t) return t and realTime(t) or realTime() + 46 * 60 end
good, gsr = use(1, 'gsr_test')
check('nach 46 Minuten negativ', gsr[1] == 'Negativ: keine Schmauchspuren')
os.time = realTime
net(2, 'ms_police:washed')
good, gsr = use(1, 'gsr_test')
check('Schwimmen wäscht Schmauch ab', gsr[1] == 'Negativ: keine Schmauchspuren')
check('Zivilist kann nicht testen', select(2, use(2, 'gsr_test')) == 'Damit kannst du nicht umgehen.')

-- Alkoholtest
check('ohne Messwert kein Protokoll', select(2, use(1, 'breathalyzer')) == 'Das Gerät zeigt keinen Wert an.')
local drunk = 300000
AddEventHandler('esx_status:getStatus', function(src, status, cb) if src == 2 and status == 'drunk' then cb({ name = status, val = drunk }) end end)
good, gsr = use(1, 'breathalyzer')
check('0,90 Promille über der Grenze', good and gsr[1] == '0,90 ‰: über der Grenze')
drunk = 0
good, gsr = use(1, 'breathalyzer')
check('nüchtern', gsr[1] == '0,00 ‰: nüchtern')

-- Reinigen
cop.coords, crook.coords = vec3(300.0, 0.0, 30.0), vec3(300.0, 0.0, 30.0)
entities[79] = { coords = vec3(302.0, 0.0, 30.0), heading = 0.0, plate = 'FLUCHT', model = 6 }
crook.weapon = 1
net(2, 'ms_police:weaponHeld')
local function mess()
    run(800)
    net(2, 'ms_police:bleed')
    crook.vehicle, crook.seat = 79, -1; net(2, 'ms_police:vehicleEntered'); crook.vehicle = 0
    run(1600)
    net(2, 'ms_police:touch', joaat('prop_till_01'), vec3(300.5, 0.5, 30.0))
end
mess()
shoot(1)
exports.LeavePrint(2, vec3(308.0, 0.0, 30.0), 'Tresor')
seen = scan()
check('Tatort vor dem Putzen', #seen.blood == 1 and #seen.print == 3 and #seen.casing == 1)
give(crook, 21, 'rag', nil, 2)
give(crook, 22, 'bleach')
check('zu früh fertig wischt nichts weg', not use(2, 'rag', 0) and #scan().blood == 1 and crook.inv[21].count == 2)
check('Lappen verbraucht, ohne Hinweis auf Spuren', use(2, 'rag') == true and crook.inv[21].count == 1)
seen = scan()
check('Blut, Kasse und Auto sauber, Hülse und Tresor weiter weg bleiben', #seen.blood == 0 and #seen.print == 1 and #seen.casing == 1)
local wiped = true
for key in pairs(db.prints) do if key:match('^%w+') == crook.inv[1].metadata.trace then wiped = false end end
check('eigene Waffe abgewischt', wiped and #Traces.weaponPrints(crook.inv[1].metadata.trace) == 0)
use(2, 'bleach')
cop.coords = crook.coords
good, gsr = use(1, 'gsr_test')
check('Bleiche wäscht auch die Hände', gsr[1] == 'Negativ: keine Schmauchspuren' and not crook.inv[22])

-- Absperrungen
give(cop, 23, 'barrier', nil, 2)
check('Zivilist stellt nichts auf', select(2, use(2, 'barrier')) == 'Damit kannst du nicht umgehen.')
check('Absperrung steht', use(1, 'barrier') == true and cop.inv[23].count == 1)
local placed = call('ms_police:props:list', 1)
check('steht vor dem Beamten', #placed == 1 and placed[1].item == 'barrier' and math.abs(#(placed[1].coords - cop.coords) - Config.Props.gap) < 0.01)
check('Zivilist baut nichts ab', not call('ms_police:props:pickup', 2, placed[1].id))
check('Abbauen gibt das Item zurück, nur einmal', call('ms_police:props:pickup', 1, placed[1].id) and not call('ms_police:props:pickup', 1, placed[1].id) and cop.inv[23].count == 2)

-- Ramme
check('ohne Türsystem keine Tür', select(2, use(1, 'police_raidram')) == 'Hier ist keine verschlossene Tür.')
local doors = {
    { id = 1, name = 'offen', state = 0, coords = cop.coords }, { id = 2, name = 'razzia', state = 1, coords = cop.coords + vec3(1.0, 0, 0) },
    { id = 3, name = 'tresor', state = 1, coords = cop.coords + vec3(0.5, 0, 0) }, { id = 4, name = 'weit', state = 1, coords = cop.coords + vec3(9.0, 0, 0) },
}
exports.ox_doorlock = { getAllDoors = function() return doors end, setDoorState = function(_, id, state) doors[id].state = state; return true end }
started.ox_doorlock = true
Config.Ram.protected = { 'tresor' }
check('Zivilist rammt nicht', select(2, use(2, 'police_raidram')) == 'Damit kannst du nicht umgehen.')
check('nächste erlaubte Tür geht auf', use(1, 'police_raidram') == true and doors[2].state == 0 and doors[3].state == 1 and doors[4].state == 1)
Config.Ram.findDoor = function() return function() doors.custom = true end end
check('eigene Türen über die Config', use(1, 'police_raidram') == true and doors.custom)

-- Beweise und Fälle fürs Tablet
local function export(...)
    local args, out = table.pack(...), nil
    CreateThread(function() out = table.pack(exports[args[1]](table.unpack(args, 2, args.n))) end)
    run(100)
    return table.unpack(out, 1, out.n)
end
local listed = export('EvidenceList', '')
local function hasIdentifier(value)
    if rawtype(value) == 'string' then return value:find('char1:', 1, true) ~= nil end
    if rawtype(value) == 'table' then for _, v in pairs(value) do if hasIdentifier(v) then return true end end end
    return false
end
check('Liste enthält alle Beweise und keine Identifier', #listed == #db.evidence and not hasIdentifier(listed))
local bullet
for _, e in ipairs(listed) do if e.kind == 'bullet' and e.label:find('9mm') then bullet = e end end
local item = export('EvidenceGet', bullet.id)
check('Beweis mit Treffern', item.done and #item.hits > 0 and item.hits[1].no:find('^B%-') and not item.lines[1]:find('auch in'))
local bloodItem
for _, e in ipairs(listed) do if e.kind == 'blood' then bloodItem = export('EvidenceGet', e.id) end end
check('Blutspur nennt die erfasste Person', bloodItem.persons[1].name == 'Toni Täter')
local kinds = {}
for _, e in ipairs(export('PersonEvidence', crook.x.identifier)) do kinds[e.kind] = true end
check('Personenakte: Blut, Abdrücke und Tests, keine Hülsen', kinds.blood and kinds.print and kinds.gsr and kinds.alcohol and not kinds.casing)
check('nicht erfasste Person hat keine Beweise', export('PersonEvidence', cop.x.identifier) == nil)
local case = export('CaseSave', nil, 'Überfall Grove Street', '', false, 'Olaf Streife')
check('Beweis dem Fall zuordnen', export('CaseAssign', bullet.id, case) == true and #export('CaseGet', case).evidence == 1 and export('EvidenceGet', bullet.id).case.no == 'F-0001')
check('unbekannter Fall wird abgelehnt', export('CaseAssign', bullet.id, 99) == false)
export('CaseSave', case, 'Überfall Grove Street', 'Geständnis', true, 'Olaf Streife')
check('Fall geschlossen', export('CaseList')[1].closed == true)
export('CaseAssign', bullet.id, nil)
check('Beweis wieder herausgenommen', #export('CaseGet', case).evidence == 0)

-- Client: Reifen über Nagelband --------------------------------------------------------
threads, events = {}, {}
local objects, burst, wheelPos = {}, {}, {}
cache = { ped = 1, vehicle = 900, seat = -1, serverId = 1 }
Police = { isOfficer = function() return true end }
local point
lib = { requestModel = function() end, requestAnimDict = function() end, points = { new = function(p) point = p; p.remove = function() end; return p end },
    callback = { await = function() return { { id = 1, coords = vec3(100.0, 100.0, 31.0), heading = 30.0 } } end } }
exports.ox_target = { addSphereZone = function() return 1 end, removeZone = function() end }
function GetModelDimensions() return vec3(-0.3, -1.85, -0.05), vec3(0.3, 1.85, 0.1) end
function CreateObjectNoOffset(_, x, y, z) objects[#objects + 1] = { coords = vec3(x, y, z) }; entities[#objects] = objects[#objects]; return #objects end
function SetEntityHeading(o, h) objects[o].heading = h end
function PlaceObjectOnGroundProperly() return true end
for _, n in ipairs({ 'FreezeEntityPosition', 'SetEntityCollision', 'PlayEntityAnim', 'SetModelAsNoLongerNeeded' }) do _G[n] = function() end end
function GetGamePool() return {} end
function GetEntityBoneIndexByName(_, bone) return wheelPos[bone] and bone or -1 end
function GetWorldPositionOfEntityBone(_, bone) return wheelPos[bone] end
function IsVehicleTyreBurst(_, i) return burst[i] == true end
function SetVehicleTyreBurst(_, i) burst[i] = true end
function GetOffsetFromEntityGivenWorldCoords(o, x, y, z)
    local e = objects[o]
    local r, dx, dy = math.rad(-e.heading), x - e.coords.x, y - e.coords.y
    return vec3(dx * math.cos(r) - dy * math.sin(r), dx * math.sin(r) + dy * math.cos(r), z - e.coords.z)
end
entities = { [900] = { coords = vec3(0, 0, 0) } }
dofile(ROOT .. 'client/spikes.lua')
run(5)
local enter = coroutine.create(function() point:onEnter() end)
assert(coroutine.resume(enter))
check('zwei Teile liegen in Blickrichtung', #objects == 2 and math.abs(#(objects[2].coords - objects[1].coords) - 3.7) < 0.01)

-- Mit 60 m/s und 30 Bildern je Sekunde quer darüber: 2 m je Bild, das Band ist nur 0,6 m breit
local fwd, side = vec3(-math.sin(math.rad(30)), math.cos(math.rad(30)), 0), vec3(math.cos(math.rad(30)), math.sin(math.rad(30)), 0)
local function drive(along)
    burst = {}
    for i = -40, 40 do
        local base = vec3(100.0, 100.0, 30.35) + fwd * along + side * (i * 2.0 + 0.9)
        wheelPos = { wheel_lf = base + fwd * 0.8, wheel_rf = base - fwd * 0.8, wheel_lr = base + fwd * 0.8 - side * 2.7, wheel_rr = base - fwd * 0.8 - side * 2.7 }
        run(33)
    end
    local n = 0
    for _ in pairs(burst) do n = n + 1 end
    return n
end
check('schnelles Fahrzeug verliert alle vier Reifen', drive(4.0) == 4)
check('nur eine Seite über dem Band', drive(0.4) == 2)
check('daneben passiert nichts', drive(-6.0) == 0)

print(('%d bestanden, %d fehlgeschlagen'):format(passed, failed))
os.exit(failed == 0)
