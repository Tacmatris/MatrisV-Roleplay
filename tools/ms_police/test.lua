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
function type(v) return rawtype(v) == 'table' and getmetatable(v) == V and (rawget(v, 'w') and 'vector4' or 'vector3') or rawtype(v) end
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
function DoesEntityExist(e) return entities[e] ~= nil or byPed(e) ~= nil end
function DeleteEntity(e) entities[e] = nil end
function CreateVehicleServerSetter(model, kind, x, y, z, h)
    local e = 5000 + math.random(1, 1e6)
    local new = { coords = vec3(x, y, z), heading = h, plate = 'ALT', kind = kind }
    if slowSpawn then CreateThread(function() Wait(60) entities[e] = new end) else entities[e] = new end
    return e
end
function SetVehicleNumberPlateText(e, plate) SetPlate = function() entities[e].plate = plate end end -- FiveM setzt es verzögert
function GetVehicleNumberPlateText(e) return entities[e].plate .. ' ' end
function NetworkGetNetworkIdFromEntity(e) return e end
function NetworkGetEntityFromNetworkId(e) return entities[e] and e or byPed(e) and e or 0 end
function GetEntityType(e) return byPed(e) and 1 or entities[e].type or 2 end
function GetEntityModel(e) return entities[e].model or 1 end
function GetEntityVelocity(e) return entities[e].velocity or vec3(0.0, 0.0, 0.0) end
function GetEntitySpeed(e) return entities[e].speed or 0.0 end
function GetVehicleType(e) return entities[e].kind or 'automobile' end
function GetResourceMetadata() return '2.0.0' end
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
local function inventory(id)
    if rawtype(id) == 'table' then id = id.id:gsub('%s+$', '') end -- Fahrzeug wie bei ox_inventory: { id = 'trunk' .. Kennzeichen, netid }
    return players[id] and players[id].inv or stash[id]
end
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
function ox:GetContainerFromSlot(id, slot) local c = inventory(id)[slot].metadata.container; return { id = c, items = stash[c] } end
local drops = {}
function ox:GetDrops() return drops end
local jobs = { police = { label = 'Polizei', grades = { ['0'] = { grade = 0, label = 'Anwärter', salary = 100 }, ['1'] = { grade = 1, label = 'Officer', salary = 200 } } },
    mechanic = { label = 'Mechaniker', grades = { ['0'] = { grade = 0, label = 'Azubi', salary = 100 } } } }
local pendingGrades = {}
local money, vault = {}, {} -- Kassen: esx_addonaccount und ms_frakkonto
AddEventHandler('esx_addonaccount:getSharedAccount', function(name, cb)
    cb(money[name] and { money = money[name], removeMoney = function(n) money[name] = money[name] - n end, addMoney = function(n) money[name] = money[name] + n end } or nil)
end)
local admins = {}
function IsPlayerAceAllowed(src, ace) return ace == 'command.policecreator' and admins[src] == true end
function GetPlayerName(id) return 'Spieler ' .. id end
function SetEntityCoords(e, x, y, z) local p = byPed(e); if p then p.coords = vec3(x, y, z) else entities[e].coords = vec3(x, y, z) end end
exports = setmetatable({
    es_extended = { getSharedObject = function() return {
        GetJobs = function() return jobs end,
        CreateJob = function(name, label, grades)
            local list = {}
            for _, g in ipairs(grades) do list[tostring(g.grade)] = g end
            jobs[name] = { label = label, grades = list }
        end,
        RefreshJobs = function() for _, apply in ipairs(pendingGrades) do apply() end pendingGrades = {} end,
        GetPlayerFromId = function(id) return players[id] and players[id].x end,
        GetPlayerFromIdentifier = function(id) for _, p in pairs(players) do if p.x.identifier == id then return p.x end end end,
        RegisterUsableItem = function(item, cb) usable[item] = cb end,
    } end },
    ox_inventory = ox,
    ms_carkeys = { GiveTempKey = function(_, src, plate) keys[plate] = src end, SetJobVehicle = function(_, entity, job) Entity(entity).state:set('keyJob', job, true) return true end },
    ms_frakkonto = {
        GetBalance = function(_, job) return vault[job] end,
        RemoveMoney = function(_, job, amount) if vault[job] < amount then return false end vault[job] = vault[job] - amount return true end,
        AddMoney = function(_, job, amount) vault[job] = vault[job] + amount return true end,
    },
}, { __call = function(t, name, fn) t[name] = fn end })

-- Datenbank -------------------------------------------------------------------------
local db = { setup = nil, evidence = {}, persons = {}, prints = {}, fleet = {}, fleetId = 0, fleetWrites = 0 }
local function sql(q, p)
    p = p or {}
    if q:find('ms_police_setup') then
        if db.down then error('Datenbank weg') end
        if q:find('^SELECT') then return db.setup and { data = db.setup } end
        if q:find('^INSERT') then db.setup = p[1] elseif q:find('^DELETE') then db.setup = nil end
    elseif q:find('ms_police_vehicles') then
        if db.fleetDown then error('Datenbank weg') end
        if q:find('^INSERT') then
            db.fleetId = db.fleetId + 1
            local row = { id = db.fleetId }
            for i, name in ipairs({ 'plate', 'job', 'garage', 'model', 'label', 'grade', 'type', 'category', 'price', 'props', 'bought_by' }) do row[name] = p[i] end
            db.fleet[#db.fleet + 1] = row
            return row.id
        elseif q:find('^SELECT') then return db.fleet end
        for i, row in ipairs(db.fleet) do
            if row.id == p[#p] then
                if q:find('^DELETE') then table.remove(db.fleet, i) end
                if q:find('SET `props`') then row.props = p[1]; db.fleetWrites = db.fleetWrites + 1 end
                if q:find('SET `label`') then row.label, row.grade = p[1], p[2] end
                if q:find('SET `garage`') then row.garage = p[1] end
                return 1
            end
        end
        return 0
    elseif q:find('UPDATE `job_grades`') then
        pendingGrades[1] = function() local g = jobs[p[3]].grades[tostring(p[4])]; g.label, g.salary = p[1], p[2] end
    elseif q:find('INTO `job_grades`') then
        pendingGrades[1] = function() jobs[p[1]].grades[tostring(p[2])] = { grade = p[2], label = p[4], salary = p[5] } end
    elseif q:find('SELECT `identifier`, `held_at`') then
        local l = {}
        for key, at in pairs(db.prints) do local t, id = key:match('^(%w+)|(.+)$'); if t == p[1] then l[#l + 1] = { identifier = id, held_at = at } end end
        return l
    elseif q:find('INTO `ms_police_weapon_prints`') then db.prints[p[1] .. '|' .. p[2]] = p[3]
    elseif q:find('DELETE FROM `ms_police_weapon_prints` WHERE `trace`') then
        for key in pairs(db.prints) do if key:match('^%w+') == p[1] then db.prints[key] = nil end end
    elseif q:find('INTO `ms_police_evidence`') then
        db.evidence[#db.evidence + 1] = { id = #db.evidence + 1, type = p[1], data = p[2], officer = p[3] }
        return #db.evidence
    elseif q:find('INTO `ms_police_persons`') then db.persons[p[1]] = p[2]
    elseif q:find('SELECT `identifier`, `name`') then
        local l = {}
        for _, id in ipairs(p[1]) do if db.persons[id] then l[#l + 1] = { identifier = id, name = db.persons[id] } end end
        return l
    elseif q:find('LIKE') then
        local l = {}
        for id = #db.evidence, 1, -1 do
            local r = db.evidence[id].result
            if r and id ~= p[2] and r:find(p[1]:gsub('%%', ''), 1, true) then l[#l + 1] = { id = id } end
        end
        return l
    elseif q:find('`user_licenses`') then
        local l = {}
        for i = #(db.licenses or {}), 1, -1 do
            local row = db.licenses[i]
            if row.owner == p[1] then
                for _, t in ipairs(p[2]) do if t == row.type then l[#l + 1] = row; if q:find('^DELETE') then table.remove(db.licenses, i) end break end end
            end
        end
        return l
    elseif q:find('SELECT `type`') then return db.evidence[p[1]]
    elseif q:find('FROM `owned_vehicles`') then return (db.owned or {})[p[1]]
    elseif q:find('FROM `users`') then return p[1]:find('^char') and 1 or nil
    elseif q:find('INTO `billing`') then db.bills[#db.bills + 1] = p return 700 + #db.bills
    elseif q:find('`owned_vehicles`') then db.towed = { q, p[1], p[2] }
    elseif q:find('SET `result`') then db.evidence[p[2]].result = p[1]
    end
end
local function method() return setmetatable({ await = function(...) Wait(1); return sql(...) end }, { __call = function(_, ...) return sql(...) end }) end
MySQL = { query = method(), single = method(), insert = method(), update = method(), prepare = method(), scalar = method() }

local gameDoors = {}
lib = { callback = { register = function(name, fn) callbacks[name] = fn end, await = function(name) assert(name == 'ms_police:ram:find'); return gameDoors end }, addCommand = function(name, _, fn) commands[name] = fn end }

-- Server laden ------------------------------------------------------------------------
newPlayer(1, 'Olaf Streife', 'police', 4, vec3(454.6, -1017.4, 28.4))
newPlayer(2, 'Toni Täter', 'unemployed', 0, vec3(0.0, 0.0, 30.0))
for _, f in ipairs({ 'config', 'shared/util', 'server/main', 'server/setup', 'server/treasury', 'server/fleet', 'server/garage', 'server/spikes', 'server/shield', 'server/traces', 'server/evidence', 'server/lab',
    'server/clean', 'server/tests', 'server/props', 'server/ram', 'server/dog', 'server/clamp', 'server/flashbang', 'server/speedcam', 'server/items' }) do
    dofile(ROOT .. f .. '.lua')
end
run(100)
local printed, realPrint = '', print
print = function(...) printed = printed .. table.concat({ ... }, ' ') end
run(3100)
print = realPrint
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

-- Fuhrpark: kaufen
local police = Config.Garages[1]
local function offer(model) for i, v in ipairs(police.vehicles) do if v.model == model then return i end end end
local function buy(src, model, price, id) run(1000) return call('ms_police:fleet:buy', src, id or 'missionrow', offer(model), model, price) end
local function open(src, id) return call('ms_police:garage:open', src, id or 'missionrow') end
local function spawn(src, unit, id) return call('ms_police:garage:spawn', src, id or 'missionrow', unit) end

check('Preise aus der Liste', police.vehicles[offer('riot')].price == 113000 and police.vehicles[offer('police')].price == 0)
check('Zivilist sieht und kauft nichts', open(2) == nil and buy(2, 'police', 0) == false)
local ok, err = buy(1, 'onx_polbuff', 56850)
check('ohne Kasse kein Kauf', not ok and err == 'Dein Job hat keine Fraktionskasse.' and #db.fleet == 0)
money.society_police = 60000
check('Käufer sieht die Kasse', open(1).buyer and open(1).balance == 60000)
check('falscher Preis vom Client', buy(1, 'onx_polbuff', 1) == false and money.society_police == 60000)
run(1000)
ok, err = buy(1, 'riot', 113000)
check('zu wenig Geld', not ok and err == 'In der Fraktionskasse ist nicht genug Geld.' and money.society_police == 60000)
cop.x.job.grade = 0
check('niedriger Rang kauft nicht', buy(1, 'onx_polbuff', 56850) == false and open(1).buyer == false and open(1).balance == nil)
cop.x.job.grade_name = 'boss'
check('Chef-Rang kauft', open(1).buyer)
cop.x.job.grade, cop.x.job.grade_name = 4, nil
run(1000)
ok, err = buy(1, 'onx_polbuff', 56850)
check('Kauf aus der Kasse', ok and #err == 8 and money.society_police == 3150 and #db.fleet == 1 and db.fleet[1].job == 'police')
run(1000)
db.fleetDown = true
local quiet = print
print = function() end
ok = buy(1, 'police2', 0)
police.vehicles[offer('police2')].price = 3000
run(1000)
check('Datenbank weg: Geld zurück', buy(1, 'police2', 3000) == false and money.society_police == 3150 and #open(1).units == 1)
db.fleetDown, print = false, quiet
do -- zwei Käufe im selben Augenblick
    newPlayer(3, 'Berta Boss', 'police', 4, cop.coords)
    run(1000)
    local a, b
    CreateThread(function() a = callbacks['ms_police:fleet:buy'](1, 'missionrow', offer('police2'), 'police2', 3000) end)
    CreateThread(function() b = callbacks['ms_police:fleet:buy'](3, 'missionrow', offer('police2'), 'police2', 3000) end)
    run(100)
    check('gleichzeitig: nur einer kauft', (a and not b or b and not a) and money.society_police == 150 and #db.fleet == 2)
end
police.vehicles[offer('police2')].price = 0

-- ausparken
local buff = db.fleet[1].id
_, err = spawn(2, buff)
check('Zivilist bekommt kein Fahrzeug', err ~= nil and next(entities) == nil)
check('Name und Rang ändern', call('ms_police:fleet:edit', 1, 'missionrow', buff, 'Adam 12', 5) and db.fleet[1].label == 'Adam 12')
_, err = spawn(1, buff)
check('Rang zu niedrig', err == 'Dein Rang reicht dafür nicht.')
call('ms_police:fleet:edit', 1, 'missionrow', buff, 'Adam 12', 2)
check('unsinnige Bezeichnung', call('ms_police:fleet:edit', 1, 'missionrow', buff, '  ', 2) == false and call('ms_police:fleet:edit', 1, 'missionrow', buff, 'X', 0 / 0) == false)
cop.x.job.onDuty = false
_, err = spawn(1, buff)
check('außer Dienst gesperrt', err ~= nil)
cop.x.job.onDuty = true
cop.x.job.name, cop.x.job.grade_name = 'lssd', 'boss'
police.jobs.lssd = 0
check('anderer Job an derselben Garage', #open(1).units == 0 and spawn(1, buff) == nil and call('ms_police:fleet:sell', 1, 'missionrow', buff) == false)
cop.x.job.name, cop.x.job.grade_name, police.jobs.lssd = 'police', nil, nil
local unit
do -- zwei wollen dasselbe Fahrzeug
    local a, b
    slowSpawn = true
    CreateThread(function() b = callbacks['ms_police:garage:spawn'](3, 'missionrow', buff) end)
    CreateThread(function() a = callbacks['ms_police:garage:spawn'](1, 'missionrow', buff) end) -- der letzte Thread läuft zuerst
    run(300)
    slowSpawn = nil
    local count = 0
    for _ in pairs(entities) do count = count + 1 end
    check('ein Fahrzeug steht nur einmal draußen', count == 1 and a and not b)
    unit = a
end
check('festes Kennzeichen', unit.plate == db.fleet[1].plate and entities[unit.netId] ~= nil)
check('Schlüssel für den ganzen Job', states['e' .. unit.netId].keyJob == 'police' and keys[unit.plate] == nil)
local other = db.fleet[2].id
_, err = spawn(1, other)
check('Limit greift, auch bevor das Kennzeichen da ist', err == 'Du hast schon ein Dienstfahrzeug draußen.')
SetPlate()
local list = open(1).units
check('Liste zeigt den Fahrer', #list == 2 and list[1].out.own and list[1].out.name == 'Olaf Streife' and list[2].out == nil and open(3).units[1].out.own == false)
check('Verkauf erst nach dem Einparken', call('ms_police:fleet:sell', 1, 'missionrow', buff) == false and #db.fleet == 2)

-- Tuning
local function tuning(src, props) return call('ms_police:fleet:tuning', src, unit.netId, props) end
check('Aussteiger zählt nicht als Fahrer', call('ms_police:fleet:enter', 1, unit.netId) == false)
cop.vehicle, cop.seat = unit.netId, -1
check('Tuning erst, wenn das alte dran ist', tuning(1, { modEngine = 3 }) == false)
local known, props = call('ms_police:fleet:enter', 1, unit.netId)
check('neuer Fahrer bekommt das gespeicherte Tuning', known and type(props) == 'table')
check('nur der Fahrer', call('ms_police:fleet:ready', 3, unit.netId) == false and call('ms_police:fleet:ready', 1, unit.netId))
known, props = call('ms_police:fleet:enter', 1, unit.netId)
check('danach nicht noch einmal', known and props == nil)
check('Fremder speichert nichts', tuning(2, { modEngine = 3 }) == false and tuning(3, { modEngine = 3 }) == false)
tuning(1, { modEngine = 3, modTurbo = true, modAPlate = 2, color1 = { 10, 20, 30 }, color2 = 5, neonEnabled = { true, false, true, false }, wheelSize = 0.7, extras = { [1] = 0, ['5'] = 1 },
    livery = 2, engineHealth = 100, dirtLevel = 9, plate = 'HACKER', model = 5, modXenon = { 1, {} }, modEvil = 'text', modHuge = 1 / 0, [7] = 1 })
run(6000)
local saved = json.decode(db.fleet[1].props)
check('Tuning gespeichert', saved.modEngine == 3 and saved.modTurbo == true and saved.modAPlate == 2 and saved.color1[3] == 30 and saved.neonEnabled[3] == true
    and saved.wheelSize == 0.7 and saved.extras['1'] == 0 and saved.extras['5'] == 1 and saved.livery == 2)
check('Schaden, Kennzeichen und Unsinn nicht', saved.engineHealth == nil and saved.dirtLevel == nil and saved.plate == nil and saved.model == nil and saved.modEvil == nil
    and saved.modHuge == nil and #saved.modXenon == 1 and saved[7] == nil)
local writes = db.fleetWrites
tuning(1, saved); run(6000)
check('gleiches Tuning schreibt nicht', db.fleetWrites == writes)
tuning(1, { modEngine = 4 }); run(6000)
check('ohne Extras bleiben die alten', json.decode(db.fleet[1].props).extras['5'] == 1 and json.decode(db.fleet[1].props).modEngine == 4)
db.fleetDown = true
tuning(1, { modEngine = 2 }); run(6000)
db.fleetDown = false
run(6000)
check('Tuning übersteht einen Ausfall der Datenbank', json.decode(db.fleet[1].props).modEngine == 2)

-- einparken
ok, err = call('ms_police:garage:store', 1, 'missionrow')
check('zu weit vom Einparkpunkt', not ok)
cop.coords = police.returns[1]
stash['trunk' .. unit.plate] = { { name = 'money', count = 5 } }
hooks.openInventory({ source = 1, inventoryType = 'trunk', inventoryId = 'trunk' .. unit.plate })
ok, err = call('ms_police:garage:store', 1, 'missionrow')
check('voller Kofferraum fragt nach', not ok and err == 'items')
police.jobs = { lssd = 0, police = 0 }
check('Einparken bestätigt', call('ms_police:garage:store', 1, 'missionrow', true) == true and entities[unit.netId] == nil)
police.jobs = { police = 0 }
cop.vehicle = 0
cop.coords = vec3(454.6, -1017.4, 28.4)
unit = spawn(1, buff)
check('kommt getunt wieder raus', unit and unit.plate == db.fleet[1].plate and unit.props.modEngine == 2)
check('Fremder kann nicht abmelden', not call('ms_police:garage:lost', 2, 'missionrow', unit.plate))
check('Verlust melden: steht wieder in der Garage', call('ms_police:garage:lost', 1, 'missionrow', unit.plate) and entities[unit.netId] == nil and open(1).units[1].out == nil)
unit = spawn(1, buff)
DeleteEntity(unit.netId) -- abgeschleppt
check('abgeschleppt: wieder in der Garage', open(1).units[1].out == nil)
do -- ms_carkeys ohne die Erweiterung
    local new = exports.ms_carkeys.SetJobVehicle
    exports.ms_carkeys.SetJobVehicle = nil
    print = function() end
    unit = spawn(1, buff)
    print = quiet
    exports.ms_carkeys.SetJobVehicle = new
    check('altes ms_carkeys: Schlüssel für den Fahrer', keys[unit.plate] == 1)
    call('ms_police:garage:lost', 1, 'missionrow', unit.plate)
end

-- verkaufen, Fraktionskasse aus ms_frakkonto
print = function() end
started.ms_frakkonto = true
vault.police = 100000
run(1000)
check('ms_frakkonto geht vor', open(1).balance == 100000 and buy(1, 'onx_polmonar', 32000) and vault.police == 68000 and money.society_police == 150)
check('Verkauf in die Kasse', call('ms_police:fleet:sell', 1, 'missionrow', db.fleet[3].id) and vault.police == 84000 and #db.fleet == 2)
vault.police = nil
check('ohne Kasse dort: society', open(1).balance == 150)
started.ms_frakkonto = nil
check('Verkauf nicht doppelt', call('ms_police:fleet:sell', 1, 'missionrow', other) and not call('ms_police:fleet:sell', 1, 'missionrow', other) and money.society_police == 1650 and #db.fleet == 1)
do -- Garage gelöscht: Fahrzeuge tauchen in den anderen Garagen des Jobs auf
    local heli = Config.Garages[2]
    cop.coords = vec3(461.1, -981.5, 43.7)
    check('steht nur in seiner Garage', #open(1, 'missionrow_heli').units == 0)
    table.remove(Config.Garages, 1)
    check('Garage weg, Fahrzeug nicht', #open(1, heli.id).units == 1)
    table.insert(Config.Garages, 1, police)
    cop.coords = vec3(454.6, -1017.4, 28.4)
end
do -- Neustart
    dofile(ROOT .. 'server/fleet.lua'); run(100)
    check('nach Neustart samt Tuning da', Fleet.unit(buff).plate == db.fleet[1].plate and Fleet.unit(buff).props.modEngine == 2 and Fleet.unit(buff).label == 'Adam 12')
end
print = quiet
players[3] = nil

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
    local by = { casing = {}, bullet = {}, blood = {}, print = {}, shoe = {}, tyre = {} }
    for _, t in ipairs(call('ms_police:evidence:scan', 1)) do table.insert(by[t.type], t) end
    return by
end
local seen = scan()
check('5 Hülsen als eine Spur, Revolver wirft keine aus', #seen.casing == 1 and seen.casing[1].count == 5 and seen.casing[1].ammo == '9mm')
check('zwei Blutspuren, eine Lache', #seen.blood == 2)
check('Abdruck an Auto und Kasse', #seen.print == 2)
local leak = false
for _, list in pairs(seen) do for _, t in ipairs(list) do if t.person or t.prints or t.list or t.weapon or t.serial or t.shoe or t.tyre or t.owner then leak = true end end end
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

-- Mit ox_target an einer bestimmten Person
do
    local function target(src, item, id)
        local before = #sent
        run(600); net(src, 'ms_police:person', item, id)
        for n = before + 1, #sent do if sent[n].name == 'ms_police:action' then return sent[n].args[2] end end
    end
    check('ohne Gerät kein Test', target(1, 'breathalyzer', 2) == nil and lastNotify(1) == 'Das hast du nicht dabei.')
    give(cop, 60, 'breathalyzer'); give(crook, 60, 'breathalyzer')
    newPlayer(3, 'Nah Dran', 'unemployed', 0, cop.coords + vec3(0.2, 0.0, 0.0))
    check('Zivilist testet niemanden', target(2, 'breathalyzer', 1) == nil)
    check('zu weit, selbst, gibt es nicht, Unsinn', target(1, 'breathalyzer', 1) == nil and target(1, 'breathalyzer', 99) == nil
        and target(1, 'gold', 2) == nil and target(1, 'breathalyzer', {}) == nil)
    crook.coords = cop.coords + vec3(50.0, 0.0, 0.0)
    check('Person zu weit weg', target(1, 'breathalyzer', 2) == nil)
    crook.coords = cop.coords + vec3(1.0, 0.0, 0.0)
    check('getestet wird die gewählte Person, nicht die nächste', target(1, 'breathalyzer', 2) == 'Atemalkohol messen' and lastNotify(2) == 'Ein Beamter lässt dich in das Messgerät pusten.' and lastNotify(3) == nil)
    run(4000)
    check('Ergebnis kommt', select(2, call('ms_police:action:finish', 1, sent[#sent].args[1]))[1] == '0,00 ‰: nüchtern')
    players[3], cop.inv[60], crook.inv[60] = nil, nil, nil
end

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
local function breath() return select(2, use(1, 'breathalyzer'))[1] end
check('nüchtern', breath() == '0,00 ‰: nüchtern')
local function drink(amount) run(600); net(2, 'ms_police:drank', amount) end
drink(150000)
check('ein Bier: 0,45 Promille', breath() == '0,45 ‰: unter der Grenze')
drink(150000)
check('zwei Bier: über der Grenze', breath() == '0,90 ‰: über der Grenze')
os.time = function(t) return t and realTime(t) or realTime() + 6 * 60 end
check('nach sechs Minuten 0,3 Promille weniger', breath() == '0,60 ‰: über der Grenze')
os.time = realTime
drink('viel'); drink(0 / 0); drink(nil)
check('Unsinn ändert nichts', breath() == '0,90 ‰: über der Grenze')
drink(90000000)
check('mehr als voll geht nicht', breath() == '3,00 ‰: über der Grenze')
drink(-100000000)
check('Ausnüchterungsmittel wirkt', breath() == '0,00 ‰: nüchtern')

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
give(crook, 21, 'cleaning_cloth', nil, 2)
give(crook, 22, 'bleach')
check('zu früh fertig wischt nichts weg', not use(2, 'cleaning_cloth', 0) and #scan().blood == 1 and crook.inv[21].count == 2)
check('Lappen verbraucht, ohne Hinweis auf Spuren', use(2, 'cleaning_cloth') == true and crook.inv[21].count == 1)
seen = scan()
check('rag bleibt frei für andere Scripts', usable.rag == nil)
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
usable.barrier(2)
local spotAt = cop.coords + vec3(2.0, 0.0, 0.0)
local function put(src, item, at, heading) run(1500); return call('ms_police:props:place', src, item, at, heading) end
check('Zivilist stellt nichts auf', lastNotify(2) == 'Damit kannst du nicht umgehen.' and put(2, 'barrier', spotAt, 0.0) == false)
usable.barrier(1)
check('Client fragt nach dem Platz', sent[#sent].name == 'ms_police:props:deploy' and sent[#sent].args[1] == 'barrier')
check('Unsinn wird abgelehnt', not put(1, 'barrier', nil, 0.0) and not put(1, 'barrier', spotAt, 0 / 0) and not put(1, 'gold', spotAt, 0.0) and not put(1, {}, spotAt, 0.0)
    and not put(1, 'barrier', vec3(0 / 0, 0.0, 0.0), 0.0) and not put(1, 'cone', spotAt, 0.0) and cop.inv[23].count == 2)
check('nicht zu weit weg', put(1, 'barrier', cop.coords + vec3(20.0, 0.0, 0.0), 0.0) == false and cop.inv[23].count == 2)
local okP, _, more = put(1, 'barrier', spotAt, 450.0)
check('Absperrung steht, eine ist noch da', okP and more == true and cop.inv[23].count == 1)
check('nicht mehrere auf einmal', call('ms_police:props:place', 1, 'barrier', spotAt, 0.0) == false and cop.inv[23].count == 1)
local placed = call('ms_police:props:list', 1)
check('steht genau dort', #placed == 1 and placed[1].item == 'barrier' and #(placed[1].coords - spotAt) < 0.01 and placed[1].heading == 90.0)
check('Zivilist baut nichts ab', not call('ms_police:props:pickup', 2, placed[1].id))
check('Abbauen gibt das Item zurück, nur einmal', call('ms_police:props:pickup', 1, placed[1].id) and not call('ms_police:props:pickup', 1, placed[1].id) and cop.inv[23].count == 2)
do -- Warnfackel brennt 20 Minuten, die Absperrung steht dann noch
    give(cop, 24, 'flare', nil, 3)
    usable.flare(1)
    check('Fackel fragt nach dem Platz', sent[#sent].name == 'ms_police:props:deploy' and sent[#sent].args[1] == 'flare')
    local realTime, shift = os.time, 0
    os.time = function(...) return ... and realTime(...) or realTime() + shift end
    put(1, 'flare', spotAt, 0.0); put(1, 'flare', spotAt, 0.0); put(1, 'barrier', spotAt, 0.0)
    local burning = call('ms_police:props:list', 1)
    check('Fackeln brennen, Items weg', #burning == 3 and cop.inv[24].count == 1)
    local id = burning[1].item == 'flare' and burning[1].id or burning[2].id
    check('Fackel aufheben', call('ms_police:props:pickup', 1, id) and cop.inv[24].count == 2)
    shift = 19 * 60; run(6000)
    check('nach 19 Minuten noch da', #call('ms_police:props:list', 1) == 2)
    shift = 20 * 60 + 30; run(6000)
    local rest = call('ms_police:props:list', 1)
    check('nach 20 Minuten aus, Absperrung bleibt', #rest == 1 and rest[1].item == 'barrier' and cop.inv[24].count == 2)
    call('ms_police:props:pickup', 1, rest[1].id)
    os.time = realTime
end

-- Ramme
check('ohne verschlossene Tür passiert nichts', select(2, use(1, 'police_raidram')) == 'Hier ist keine verschlossene Tür.')
local doors = {
    { id = 1, name = 'offen', state = 0, coords = cop.coords }, { id = 2, name = 'razzia', state = 1, coords = cop.coords + vec3(1.0, 0, 0) },
    { id = 3, name = 'tresor', state = 1, coords = cop.coords + vec3(0.5, 0, 0) }, { id = 4, name = 'weit', state = 1, coords = cop.coords + vec3(9.0, 0, 0) },
}
exports.ox_doorlock = { getAllDoors = function() return doors end, setDoorState = function(_, id, state) doors[id].state = state; return true end }
started.ox_doorlock = true
gameDoors = { { hash = 11, coords = cop.coords + vec3(1.0, 0, 0) }, { hash = 12, coords = cop.coords + vec3(2.0, 0, 0) }, { hash = 13, coords = cop.coords } }
started.ox_doorlock = nil
check('Tür aus dem Türsystem von GTA geht bei allen auf', use(1, 'police_raidram') == true)
local opened
for _, e in ipairs(sent) do if e.name == 'ms_police:ram:open' then opened = e end end
check('beide Flügel, nicht mehr', opened.target == -1 and #opened.args[1] == 2 and opened.args[1][1] == 11 and opened.args[2] == Config.Ram.openTime)
Config.Ram.protected = { cop.coords + vec3(1.0, 0, 0) }
gameDoors = { { hash = 11, coords = cop.coords + vec3(1.0, 0, 0) }, { hash = 14, coords = cop.coords + vec3(50.0, 0, 0) }, 'x' }
check('geschützte und weit entfernte Türen bleiben zu', select(2, use(1, 'police_raidram')) == 'Hier ist keine verschlossene Tür.')
started.ox_doorlock, gameDoors = true, {}
Config.Ram.protected = { 'tresor' }
gameDoors = { { hash = 21, coords = cop.coords + vec3(0.5, 0, 0) } }
doors[2].state = 0
check('nach Namen geschützte Tür bleibt auch im Türsystem von GTA zu', select(2, use(1, 'police_raidram')) == 'Hier ist keine verschlossene Tür.')
doors[2].state, gameDoors = 1, {}
check('Zivilist rammt nicht', select(2, use(2, 'police_raidram')) == 'Damit kannst du nicht umgehen.')
check('nächste erlaubte Tür geht auf', use(1, 'police_raidram') == true and doors[2].state == 0 and doors[3].state == 1 and doors[4].state == 1)
Config.Ram.findDoor = function() return function() doors.custom = true end end
check('eigene Türen über die Config', use(1, 'police_raidram') == true and doors.custom)

-- Schuhabdrücke und Reifenspuren
cop.coords, crook.coords = vec3(600.0, 0.0, 30.0), vec3(600.0, 0.0, 30.0)
net(2, 'ms_police:step')
check('ohne gemeldete Schuhe kein Abdruck', #scan().shoe == 0)
net(2, 'ms_police:shoes', 'male', 24, 3)
net(1, 'ms_police:shoes', 'female', 5, 0)
net(2, 'ms_police:shoes', 'male', 'x', 3)
net(2, 'ms_police:shoes', 'male:24:3|', 1, 1)
local function step(x) run(650); crook.coords = vec3(600.0 + x, 0.0, 30.0); net(2, 'ms_police:step') end
step(0); step(0.5)
check('zwei Schritte an derselben Stelle sind ein Abdruck', #scan().shoe == 1)
run(650); net(1, 'ms_police:step')
check('Beamte im Dienst zertrampeln nichts', #scan().shoe == 1)
crook.vehicle = 79; step(5); crook.vehicle = 0
check('aus dem Auto kein Schuhabdruck', #scan().shoe == 1)
local shoe = scan().shoe[1]
for i = 1, 20 do step(-i * 5) end
local far = 0
for x = 0, 100, 5 do cop.coords = vec3(600.0 - x, 0.0, 30.0); for _, t in ipairs(scan().shoe) do if t.coords.x == 600.0 - x then far = far + 1 end end end
check('höchstens zwölf Abdrücke je Person, die ältesten gehen', far == Config.Tracks.perPerson)
step(0)
cop.coords = vec3(600.0, 0.0, 30.0)
shoe = scan().shoe[1]
check('Abdruck hat Richtung, aber keinen Namen', shoe.heading == 0.0 and not shoe.owner and not shoe.shoe)
check('Schuhabdruck gesichert', collect(shoe.id) == true)

entities[79].coords, entities[79].type = vec3(600.0, 2.0, 30.0), 2
crook.vehicle, crook.seat = 79, 0
run(650); net(2, 'ms_police:skid', 4, 12, 9)
check('Beifahrer hinterlässt keine Reifenspur', #scan().tyre == 0)
crook.seat = -1
run(650); net(2, 'ms_police:skid', 4, 1.5, 9); net(2, 'ms_police:skid', 'x', 1, 9)
check('Unsinn ergibt keine Reifenspur', #scan().tyre == 0)
run(650); net(2, 'ms_police:skid', 4, 12, 9)
check('Reifenspur', #scan().tyre == 1)
check('Reifenspur gesichert', collect(scan().tyre[1].id) == true)
crook.vehicle = 0

cop.coords = Config.Lab.locations[1].coords
text = ''
for _, it in ipairs(call('ms_police:lab:list', 1)) do if it.kind == 'bag' and not it.done then text = text .. analyse(it.slot) .. '\n' end end
check('Labor nennt den Schuh', text:find('Sohle SP%-%w+') and text:find('Schuh: Modell 24, Farbe 3, Herren', 1, true))
check('Labor nennt den Reifen', text:find('Profil RP%-%w+') and text:find('Reifentyp: Geländereifen, Zubehörfelge Nr. 12', 1, true) and text:find('Fahrzeugklasse: Geländewagen', 1, true))
local bare, stock
CreateThread(function() bare, stock = Evidence.shoeLines('male:34:0')[2], Evidence.tyreLines('0:-1:1:55')[2] end); run(50)
check('barfuß und Serienreifen', bare == 'Schuh: barfuß, Herren' and stock == 'Reifentyp: Sportreifen, Serienfelge')
crook.coords = cop.coords
good, lines = use(1, 'fingerprint_scanner')
check('Scanner vergleicht die Schuhe', good and lines[3]:find('gleiche Sohle in B%-'))

-- Spuren am Boden verdrängen keine Beweise
cop.coords, crook.coords = vec3(700.0, 0.0, 30.0), vec3(700.0, 0.0, 30.0)
run(800); net(2, 'ms_police:bleed')
Config.Tracks.max, Config.Tracks.perPerson = 3, 99
for i = 1, 40 do step(100 + i * 4) end
cop.coords = vec3(700.0, 0.0, 30.0); local blood = #scan().blood; cop.coords = crook.coords
check('volle Schuhspuren lassen das Blut liegen', blood == 1 and #scan().shoe > 0)
cop.coords = vec3(700.0, 0.0, 30.0); crook.coords = cop.coords

-- Nummer eines gelöschten Fahrzeugs wird neu vergeben
entities[90] = { coords = vec3(701.0, 0.0, 30.0), plate = 'ALT1', model = 11 }
crook.vehicle, crook.seat = 90, -1
run(400); net(2, 'ms_police:gloves', false); net(2, 'ms_police:vehicleEntered'); crook.vehicle = 0
check('Abdruck am Auto', #scan().print == 1)
entities[90] = { coords = vec3(701.0, 0.0, 30.0), plate = 'NEU1', model = 12 }
check('fremdes Auto erbt keine Abdrücke', #scan().print == 0)
entities[91] = { coords = vec3(709.0, 0.0, 30.0), plate = 'BUS', model = 13 }
crook.weapon = 1
give(cop, 40, 'evidence_bag', nil, 5)
shoot(1, { { net = 91, pos = vec3(0.0, -7.0, 0.5) } })
cop.coords = vec3(700.5, 0.0, 30.0)
check('Projektil am Heck eines Busses lässt sich sichern', #scan().bullet == 1 and collect(scan().bullet[1].id) == true)
crook.weapon = nil
entities[90], entities[91] = nil, nil

-- Spürhund
local function dog() return Player(1).state.ms_police_dog end
local function search(id, wait) net(1, 'ms_police:dog:search', id); run(wait or Config.Dog.searchTime + 50) end
check('Zivilist hat keinen Hund', select(2, use(2, 'k9_whistle')) == 'Der Hund hört nicht auf dich.')
search(79)
check('ohne Hund keine Suche', not dog())
check('Hund kommt', use(1, 'k9_whistle') == true and dog().mode == 'follow')
cop.coords, crook.coords = vec3(800.0, 0.0, 30.0), vec3(801.0, 0.0, 30.0)
crook.inv = { [1] = { name = 'bread', slot = 1, count = 1, metadata = {} }, [2] = { name = 'WEAPON_FLASHLIGHT', slot = 2, count = 1, metadata = {} }, [3] = { name = 'weed_papers', slot = 3, count = 1, metadata = {} } }
search(crook.ped)
check('sauber: nichts gefunden', lastNotify(1) == 'Dein Hund findet nichts.' and lastNotify(2) == 'Ein Spürhund beschnuppert dich.' and dog().mode == 'follow')
crook.inv[4] = { name = 'paperbag', slot = 4, count = 1, metadata = { container = 'tasche' } }
stash.tasche = { { name = 'weed_bag', slot = 1, count = 1, metadata = {} } }
search(crook.ped, 100)
check('Hund sucht erst', dog().mode == 'search' and dog().net == crook.ped)
run(Config.Dog.searchTime)
check('Drogen in der Tasche im Inventar', lastNotify(1) == 'Dein Hund schlägt an: Drogen.' and dog().mode == 'alert')
run(8100)
check('danach folgt er wieder', dog().mode == 'follow')
entities[95] = { coords = vec3(802.0, 0.0, 30.0), plate = 'DEALER', model = 3 }
stash.trunkDEALER = { { name = 'WEAPON_PISTOL', slot = 1, metadata = {} } }
stash.gloveDEALER = { { name = 'lemon_joint', slot = 1, metadata = {} } }
search(95)
check('Kofferraum und Handschuhfach', lastNotify(1) == 'Dein Hund schlägt an: Drogen und Waffen.')
run(8100)
search(95, 100); entities[95].coords = vec3(900.0, 0.0, 30.0); run(Config.Dog.searchTime)
check('Auto fährt weg: Spur verloren', lastNotify(1) == 'Dein Hund hat die Spur verloren.' and dog().mode == 'follow')
search(95)
check('zu weit weg', lastNotify(1) == 'Das ist zu weit weg.')
entities[95].coords = vec3(802.0, 0.0, 30.0)
search(95, 100)
usable.k9_whistle(1)
run(Config.Dog.searchTime)
check('während der Suche weggeschickt: kein Ergebnis', dog() == false and lastNotify(1) == 'Dein Hund läuft zurück.')
use(1, 'k9_whistle')
cop.x.job = { name = 'unemployed', grade = 0 }
TriggerEvent('esx:setJob', 1)
check('Job weg, Hund weg', dog() == false)
cop.x.job = { name = 'police', grade = 4, onDuty = true }

-- Parkkralle und Abschleppen
give(cop, 30, 'wheel_clamp', nil, 2)
local function clamp() return Entity(95).state.ms_police_clamp end
check('Zivilist legt keine Kralle an', select(2, use(2, 'wheel_clamp')) == 'Damit kannst du nicht umgehen.')
entities[95].speed = 9.0
check('nicht am fahrenden Auto', select(2, use(1, 'wheel_clamp')) == 'Das Fahrzeug bewegt sich.')
entities[95].speed, entities[95].kind = 0.0, 'heli'
check('nicht am Hubschrauber', select(2, use(1, 'wheel_clamp')) == 'An diesem Fahrzeug hält keine Parkkralle.')
entities[95].kind = nil
net(1, 'ms_police:clamp:tow', 95)
check('ohne Kralle kein Abschleppen', sent[#sent].name ~= 'ms_police:action')
do -- verschwindet beim Benutzen, bei Abbruch oder Fehlschlag kommt sie zurück
    usable.wheel_clamp(1)
    local id = sent[#sent].args[1]
    check('Kralle verschwindet sofort', cop.inv[30].count == 1 and not clamp())
    net(2, 'ms_police:action:cancel', id); net(1, 'ms_police:action:cancel', id + 1)
    check('fremder Abbruch zählt nicht', cop.inv[30].count == 1)
    net(1, 'ms_police:action:cancel', id); net(1, 'ms_police:action:cancel', id)
    check('Abbruch gibt sie einmal zurück', cop.inv[30].count == 2)
    check('Abbruch: fertig melden geht nicht mehr', call('ms_police:action:finish', 1, id) == false and cop.inv[30].count == 2 and not clamp())
    check('zu früh fertig: zurück', use(1, 'wheel_clamp', 0) == false and cop.inv[30].count == 2 and not clamp())
    usable.wheel_clamp(1)
    entities[95].speed = 9.0
    run(Config.Clamp.placeTime)
    check('fährt währenddessen los: zurück', call('ms_police:action:finish', 1, sent[#sent].args[1]) == false and cop.inv[30].count == 2)
    entities[95].speed = 0.0
    usable.wheel_clamp(1); run(Config.Clamp.placeTime + 6000) -- meldet sich nie
    usable.wheel_clamp(1)
    check('nie zurückgemeldet: nur eine ist weg', cop.inv[30].count == 1)
    net(1, 'ms_police:action:cancel', sent[#sent].args[1])
end
check('Kralle sitzt', use(1, 'wheel_clamp') == true and clamp() == true and cop.inv[30].count == 1)
check('keine zweite', select(2, use(1, 'wheel_clamp')) == 'Hier hängt schon eine Parkkralle.' and cop.inv[30].count == 1)
local function act(src, name, ...) -- wie use, aber über ein Ereignis aus ox_target
    local before = #sent
    net(src, name, ...)
    if #sent == before or sent[#sent].name ~= 'ms_police:action' then return nil, lastNotify(src) end
    local a = sent[#sent].args
    run(a[3])
    return call('ms_police:action:finish', src, a[1])
end
check('Zivilist löst sie nicht', act(2, 'ms_police:clamp:remove', 95) == nil and clamp() == true)
check('Beamter löst sie und bekommt sie zurück', act(1, 'ms_police:clamp:remove', 95) == true and clamp() == false and cop.inv[30].count == 2)
use(1, 'wheel_clamp')
crook.vehicle, crook.seat = 95, 1
check('nicht mit Insassen abschleppen', select(2, act(1, 'ms_police:clamp:tow', 95)) == 'Es sitzt noch jemand im Fahrzeug.' and entities[95] ~= nil)
crook.vehicle = 0
check('ohne bekannte Garage verschwindet nur das Fahrzeug', act(1, 'ms_police:clamp:tow', 95) == true and entities[95] == nil and not db.towed and cop.inv[30].count == 2)
entities[96], started.esx_garage = { coords = vec3(802.0, 0.0, 30.0), plate = 'PARKER', model = 3 }, true
use(1, 'wheel_clamp')
check('esx_garage: steht auf dem Hof', act(1, 'ms_police:clamp:tow', 96) == true and db.towed[2] == 'los_santos' and db.towed[3] == 'PARKER')

-- jg-advancedgarages: Das Formular holt das Fahrzeug ab, die Kralle kommt erst dann zurück
started['jg-advancedgarages'], db.towed = true, nil
local function forms() local n = 0; for _, e in ipairs(sent) do if e.name == 'ms_police:clamp:form' then n = n + 1 end end; return n end
entities[97] = { coords = vec3(802.0, 0.0, 30.0), plate = 'JGAUTO', model = 3 }
db.owned = { JGAUTO = 'char:zivi' }
use(1, 'wheel_clamp')
local before = cop.inv[30].count
check('jg: Formular geht auf, Auto und Kralle bleiben', act(1, 'ms_police:clamp:tow', 97) == true and forms() == 1 and entities[97] ~= nil
    and Entity(97).state.ms_police_clamp == true and cop.inv[30].count == before and not db.towed)
run(2000); act(1, 'ms_police:clamp:tow', 97)
entities[97] = nil; run(1100)
check('jg holt das Auto: Kralle kommt einmal zurück', forms() == 2 and cop.inv[30].count == before + 1)
entities[98] = { coords = vec3(802.0, 0.0, 30.0), plate = 'JGAUTO', model = 3 }
use(1, 'wheel_clamp'); act(1, 'ms_police:clamp:tow', 98); act(1, 'ms_police:clamp:remove', 98); run(1100)
entities[98] = nil; run(1100)
check('jg abgebrochen und Kralle gelöst: nur eine zurück', cop.inv[30].count == before + 1)
entities[99] = { coords = vec3(802.0, 0.0, 30.0), plate = 'NPCAUTO', model = 3 }
use(1, 'wheel_clamp')
check('jg: Auto ohne Besitzer verschwindet einfach', act(1, 'ms_police:clamp:tow', 99) == true and forms() == 3 and entities[99] == nil and cop.inv[30].count == before + 1)
started['jg-advancedgarages'] = nil

check('fehlende Items stehen in der Konsole', printed:find('wheel_clamp', 1, true) and printed:find('items.lua fehlen', 1, true) and not printed:find('bread', 1, true))

-- Blitzer
local SC, startClock = Config.SpeedCamera, clock
os.time = function(t) return t and realTime(t) or realTime() + (clock - startClock) // 1000 end
give(cop, 32, 'speed_camera', nil, 2)
usable.speed_camera(2)
check('Zivilist stellt keinen Blitzer auf', lastNotify(2) == 'Damit kannst du nicht umgehen.' and call('ms_police:speed:place', 2, 80, 'X') == false)
usable.speed_camera(1)
check('Blitzer: Client fragt nach dem Tempo', sent[#sent].name == 'ms_police:speed:deploy')
check('Unsinn als Tempo', call('ms_police:speed:place', 1, 5, 'X') == false and call('ms_police:speed:place', 1, 'x', 'X') == false and cop.inv[32].count == 2)
check('Blitzer steht', call('ms_police:speed:place', 1, 80.0, 'Route 68') == true and cop.inv[32].count == 1)
check('nur einer je Beamter', call('ms_police:speed:place', 1, 80, 'Route 68') == false and cop.inv[32].count == 1)
local cam = call('ms_police:speed:list', 1)[1]
check('Client bekommt keinen Besitzer', cam.limit == 80 and cam.owner == nil and cam.fixed == false and #(cam.coords - (cop.coords + vec3(0.0, 1.0, 0.0))) < 0.01)
entities[94] = { coords = cam.coords + vec3(0.0, 10.0, 0.0), plate = 'RASER 1 ', model = 3, velocity = vec3(0.0, 33.0, 0.0) }
db.owned['RASER 1'], db.bills = 'char:cop', {}
local function pass(speed, wait) run((wait or SC.cooldown + 1) * 1000); net(2, 'ms_police:speed:pass', cam.id, speed); run(50) end
pass(120)
check('zu Fuß blitzt es nicht', #db.bills == 0)
crook.vehicle, crook.seat = 94, 0
pass(120)
check('Beifahrer zahlt nicht', #db.bills == 0)
crook.seat = -1
entities[94].velocity = vec3(0.0, 23.0, 0.0)
pass(85)
check('Toleranz wird abgezogen', #db.bills == 0)
entities[94].velocity = vec3(0.0, 33.0, 0.0)
pass(120)
check('Rechnung geht an den Halter', #db.bills == 1 and db.bills[1][1] == 'char:cop' and db.bills[1][4] == 'society_police'
    and db.bills[1][6] == 480 and db.bills[1][5] == 'Blitzer Route 68: 120 statt 80 km/h, RASER 1')
pass(120, 5)
check('nicht zweimal hintereinander', #db.bills == 1)
pass(10)
check('zu wenig gemeldet: Server misst selbst', #db.bills == 2 and db.bills[2][5]:find('119 statt 80', 1, true))
db.owned['RASER 1'] = 'police'
pass(120)
check('Firmenwagen: Fahrer zahlt', db.bills[3][1] == crook.x.identifier)
entities[94].coords = cam.coords + vec3(300.0, 0.0, 0.0)
pass(120)
check('weit weg blitzt nichts', #db.bills == 3)
entities[94].coords = cam.coords + vec3(0.0, 10.0, 0.0)
crook.x.job = { name = 'ambulance', grade = 0 }
pass(120)
check('Rettungsdienst darf', #db.bills == 3)
crook.x.job = { name = 'unemployed', grade = 0 }
local hits = call('ms_police:speed:hits', 1, cam.id)
check('Messungen am Gerät', #hits == 4 and hits[2]:find('RASER 1 mit 120 km/h', 1, true) and call('ms_police:speed:hits', 2, cam.id) == nil)
crook.vehicle = 0
check('Zivilist baut nicht ab', call('ms_police:speed:pickup', 2, cam.id) == false)
check('Beamter baut ab', call('ms_police:speed:pickup', 1, cam.id) == true and cop.inv[32].count == 2 and #call('ms_police:speed:list', 1) == 0)

-- Kasse des Aufstellers, Führerschein weg, Meldung ans CAD
local cadHits, cadPhotos = {}, 0
started.ms_cad = true
exports.ms_cad = { TakeSpeedPhoto = function(_, src) cadPhotos = cadPhotos + 1 return 'foto' .. src end, ReportSpeeding = function(_, hit) cadHits[#cadHits + 1] = hit end }
cop.x.job.name = 'sahp'
call('ms_police:speed:place', 1, 80, '<img src=x>Route 68')
cam = call('ms_police:speed:list', 1)[1]
crook.vehicle, crook.seat, db.bills, db.owned['RASER 1'] = 94, -1, {}, 'char:cop'
entities[94].coords = cam.coords + vec3(0.0, 10.0, 0.0)
db.licenses = { { owner = crook.x.identifier, type = 'drive' }, { owner = crook.x.identifier, type = 'dmv' }, { owner = 'char:cop', type = 'drive' } }
local removed = {}
AddEventHandler('esx_license:removeLicense', function(target, kind) removed[#removed + 1] = target .. kind end)
pass(144)
check('59 zu viel: Führerschein bleibt', db.bills[1][6] == 900 and #db.licenses == 3 and cadHits[1].licence == false)
check('Geld geht an den Job des Aufstellers', db.bills[1][4] == 'society_sahp' and cadHits[1].job == 'sahp')
check('kein HTML im Blitzernamen', db.bills[1][5]:find('Blitzer img src=xRoute 68:', 1, true) == 1)
pass(146)
check('61 zu viel: nur der Führerschein des Fahrers ist weg, Theorie bleibt', db.bills[2][6] == 1800 and #db.licenses == 2 and db.licenses[1].type == 'dmv' and db.licenses[2].owner == 'char:cop' and #removed == 1 and removed[1] == '2drive')
local hit = cadHits[2]
check('CAD bekommt alles', cadPhotos == 2 and hit.photo == 'foto2' and hit.plate == 'RASER 1' and hit.speed == 146 and hit.limit == 80 and hit.over == 61 and hit.bill == 702 and hit.licence == true
    and hit.holder == 'char:cop' and hit.driver == crook.x.identifier and hit.coords.y == entities[94].coords.y)
for i = #sent, 1, -1 do if sent[i].name == 'ms_police:speed:flash' and sent[i].target == 2 then check('Blitz wartet auf das Foto', sent[i].args[2] == true and sent[i].args[3] == true) break end end
pass(146)
check('kein Führerschein mehr: wird auch nicht gemeldet', cadHits[3].licence == false and #db.licenses == 2)
exports.ms_cad = { TakeSpeedPhoto = function() error('No such export') end, ReportSpeeding = function() error('No such export') end }
print = function() end
pass(146)
print = realPrint
check('altes CAD stört die Rechnung nicht', #db.bills == 4)
local keepFines = {}
for i, step in ipairs(SC.fines) do keepFines[i] = step; SC.fines[i] = nil end
SC.fines[1] = { from = 30, fine = 0 }
pass(146)
check('Bußgeld 0: keine Rechnung', #db.bills == 4)
for i, step in ipairs(keepFines) do SC.fines[i] = step end
started.ms_cad, exports.ms_cad = nil, nil
crook.vehicle = 0
cop.x.job.name = 'police'
call('ms_police:speed:pickup', 1, cam.id)
call('ms_police:speed:place', 1, 80, 'Route 68'); run((SC.lifetime + 2) * 60000)
check('Blitzer läuft ab', #call('ms_police:speed:list', 1) == 0)
os.time = realTime

-- Blendgranate und Tür-Kamera
local function count(name) local n = 0; for _, e in ipairs(sent) do if e.name == name then n = n + 1 end end; return n end
give(cop, 31, 'flashbang', nil, 5)
usable.flashbang(2)
check('Zivilist wirft nicht', count('ms_police:flashbang:throw') == 0)
usable.flashbang(1)
local id = sent[#sent].args[1]
check('Wurf verbraucht eine', sent[#sent].name == 'ms_police:flashbang:throw' and cop.inv[31].count == 4)
net(1, 'ms_police:flashbang:cancel', id)
check('nicht geworfen: Item zurück, nur einmal', cop.inv[31].count == 5 and (net(1, 'ms_police:flashbang:cancel', id) or cop.inv[31].count == 5))
run(6000); usable.flashbang(1); id = sent[#sent].args[1]
net(1, 'ms_police:flashbang:land', id, cop.coords)
net(1, 'ms_police:flashbang:fly', id, cop.coords + vec3(99.0, 0, 0), vec3(0, 14.0, 3.0))
net(1, 'ms_police:flashbang:fly', id, cop.coords, vec3(0, 900.0, 3.0))
check('erfundener Wurf wird verworfen', count('ms_police:flashbang:fly') == 0 and count('ms_police:flashbang:bang') == 0)
net(1, 'ms_police:flashbang:fly', id, cop.coords, vec3(0, 14.0, 3.0))
check('alle in der Nähe sehen den Flug', count('ms_police:flashbang:fly') == 2)
net(1, 'ms_police:flashbang:cancel', id)
net(1, 'ms_police:flashbang:land', id, cop.coords)
check('nicht vor der Zeit, kein Item zurück', count('ms_police:flashbang:bang') == 0 and cop.inv[31].count == 4)
run(Config.Flashbang.fuse)
net(1, 'ms_police:flashbang:land', id, cop.coords + vec3(500.0, 0, 0))
check('nicht am anderen Ende der Karte', count('ms_police:flashbang:bang') == 0)
net(1, 'ms_police:flashbang:land', id, cop.coords + vec3(10.0, 0, 0))
net(1, 'ms_police:flashbang:land', id, cop.coords + vec3(10.0, 0, 0))
check('ein Knall für beide', count('ms_police:flashbang:bang') == 2)
usable.door_camera(2)
check('Tür-Kamera nur für Beamte', count('ms_police:doorcam') == 0)
usable.door_camera(1)
check('Tür-Kamera', count('ms_police:doorcam') == 1)

-- Police Creator: Server --------------------------------------------------------------
local function creator(src, action, data) return call('ms_police:creator', src, action, data) end
-- Was JSON nicht kann: Schlüssel, die weder Text noch 1..n sind, und Vektoren
local function jsonSafe(t)
    if type(t) == 'vector3' or type(t) == 'vector4' then return false end
    if type(t) ~= 'table' then return true end
    for k, v in pairs(t) do
        if rawtype(k) ~= 'string' and not (#t > 0 and k <= #t) or not jsonSafe(v) then return false end
    end
    return true
end
local garagesBefore, jobsTable, fleetSize = #Config.Garages, Config.Jobs, #Config.Garages[1].vehicles
check('Creator ohne Rechte', creator(1, 'saveJob', { name = 'mechanic', grade = 0 }) == false and creator(1, 'data') == false and Config.Jobs.mechanic == nil)
admins[1] = true
local ok2, _, st = creator(1, 'data')
check('Creator lädt den Stand der config.lua', ok2 and #st.garages == garagesBefore and st.jobs.police == 0 and st.esx.police.grades[2].label == 'Officer' and not st.stored)
check('unbekannte Aktion', creator(1, 'gibtsnicht') == false and creator(1, nil) == false)
check('vorhandenen Job hinzufügen', creator(1, 'saveJob', { name = 'mechanic', grade = 1 }) and Config.Jobs.mechanic == 1 and Config.Jobs == jobsTable)
check('alle Clients bekommen den Job', sent[#sent].name == 'ms_police:setup' and sent[#sent].target == -1 and sent[#sent].args[1].jobs.mechanic == 1)
check('unbekannter Job', creator(1, 'saveJob', { name = 'gibtsnicht', grade = 0 }) == false)
check('neuer Job', creator(1, 'createJob', { name = 'lspd', label = 'LSPD', grades = { { label = 'Officer', salary = 500 }, { label = 'Chief', salary = 900 } } })
    and Config.Jobs.lspd == 0 and jobs.lspd.grades['1'].label == 'Chief')
check('neuer Job: falscher Name, doppelt, ohne Rang', creator(1, 'createJob', { name = 'LS PD', label = 'X', grades = { { label = 'A', salary = 1 } } }) == false
    and creator(1, 'createJob', { name = 'lspd', label = 'X', grades = { { label = 'A', salary = 1 } } }) == false
    and creator(1, 'createJob', { name = 'fib', label = 'FIB', grades = {} }) == false and jobs.fib == nil)
check('Rang ändern', creator(1, 'saveGrade', { job = 'lspd', grade = 1, label = 'Commander', salary = 950 }) and jobs.lspd.grades['1'].label == 'Commander')
check('Rang anhängen', creator(1, 'saveGrade', { job = 'lspd', label = 'Boss', salary = 1500 }) and jobs.lspd.grades['2'].label == 'Boss')
check('Kaufrecht: nur Polizeijobs', creator(1, 'saveBuyer', { name = 'lspd', grade = 1 }) and Config.Fleet.buyers.lspd == 1 and creator(1, 'saveBuyer', { name = 'unemployed', grade = 1 }) == false)
check('Rang: Gehalt muss stimmen, nur Polizeijobs', creator(1, 'saveGrade', { job = 'lspd', grade = 1, label = 'X', salary = -5 }) == false
    and creator(1, 'saveGrade', { job = 'unemployed', label = 'X', salary = 5 }) == false)

local okG, gid = creator(1, 'saveGarage', { label = 'LSPD Nord', jobs = { lspd = 0 }, ped = { model = 's_m_y_cop_01', coords = vec4(10.0, 20.0, 30.0, 400.0) },
    spawns = { vec4(1.0, 2.0, 3.0, 90.0), 'Unsinn', { x = 1 / 0, y = 0, z = 0 } }, returns = { vec3(5.0, 6.0, 7.0) },
    vehicles = { { model = 'onx_polbuff', label = 'Buffalo', grade = 1, type = 'panzer', category = 'Zivil', livery = 2, extras = { [1] = true, [5] = false }, colours = { 0, 12 } }, { label = 'ohne Modell' } } })
local g = Config.Garages[#Config.Garages]
check('neue Garage', okG and g.id == gid and #Config.Garages == garagesBefore + 1 and g.ped.coords.w == 40.0 and #g.spawns == 1 and #g.returns == 1)
check('Fahrzeug aufgeräumt', #g.vehicles == 1 and g.vehicles[1].type == 'automobile' and g.vehicles[1].extras[1] == true and g.vehicles[1].extras[5] == false and g.vehicles[1].colours[2] == 12)
check('Garage ohne NPC-Punkt', creator(1, 'saveGarage', { label = 'X', ped = {} }) == false and creator(1, 'saveGarage', { id = 'weg', label = 'X', ped = g.ped }) == false)
check('gespeichert und JSON-tauglich', db.setup ~= nil and jsonSafe(json.decode(db.setup)))

creator(1, 'saveCams', { list = { { name = 'A', coords = vec4(0.0, 0.0, 30.0, 0.0), limit = 80 }, { name = 'kaputt' } } })
local fixedCams = call('ms_police:speed:list', 1)
check('fester Blitzer steht', #Config.SpeedCamera.fixed == 1 and #fixedCams == 1 and fixedCams[1].fixed and fixedCams[1].limit == 80)
creator(1, 'saveCams', { list = { { name = 'A', coords = vec4(0.0, 0.0, 30.0, 0.0), limit = 100 } } })
fixedCams = call('ms_police:speed:list', 1)
check('fester Blitzer geändert, nicht doppelt', #fixedCams == 1 and fixedCams[1].limit == 100)
creator(1, 'saveCams', { list = { { name = 'A', coords = vec4(0.0, 0.0, 30.0, 0.0), limit = 100, job = 'lssd' } } })
check('fester Blitzer mit eigener Kasse', Config.SpeedCamera.fixed[1].job == 'lssd')
local finesTable, oldFines = Config.SpeedCamera.fines, #Config.SpeedCamera.fines
check('Bußgelder: sortiert und geprüft', creator(1, 'saveFines', { list = { { from = 40, fine = 700, licence = true }, { from = 1, fine = 50 }, { from = 1, fine = 99 }, { from = 'x', fine = 1 }, { from = 5, fine = -1 } } })
    and finesTable == Config.SpeedCamera.fines and oldFines == 6 and #finesTable == 2 and finesTable[1].fine == 50 and not finesTable[1].licence and finesTable[2].licence)
creator(1, 'saveFines', { list = { { 10, 60 }, { 20, 120 }, { 999, 1800 } } })
check('alte Schreibweise der Bußgelder', #finesTable == 3 and finesTable[1].from == 1 and finesTable[2].from == 11 and finesTable[3].from == 21 and finesTable[3].fine == 1800)
creator(1, 'saveLabs', { list = { { coords = vec3(1.0, 2.0, 3.0) } } })
check('Labor', #Config.Lab.locations == 1 and Config.Lab.locations[1].radius == 1.2)

-- Neustart: Die config.lua gilt nicht mehr, der Stand aus der Datenbank schon
local function restart() dofile(ROOT .. 'config.lua'); dofile(ROOT .. 'server/setup.lua'); run(100) end
local keepEvents, realprint2 = events, print
events, print = {}, function() end
restart()
g = Config.Garages[#Config.Garages]
check('nach Neustart alles da', Config.Jobs.lspd == 0 and Config.Jobs.mechanic == 1 and g.id == gid and type(g.ped.coords) == 'vector4' and g.ped.coords.w == 40.0
    and type(g.returns[1]) == 'vector3' and g.vehicles[1].extras[1] == true and g.vehicles[1].extras[5] == false and #Config.Garages[1].vehicles == fleetSize and Config.Fleet.buyers.lspd == 1)
do -- Stand von vor 1.7.0 ohne Preise
    for _, garage in ipairs(json.decode(db.setup).garages) do for _, v in ipairs(garage.vehicles) do v.price = nil end end
    restart()
    check('alte Garagen bekommen die Preise der config.lua', Config.Garages[1].vehicles[8].price == 56850 and Config.Garages[1].vehicles[1].price == 0 and Config.Garages[#Config.Garages].vehicles[1].price == 56850)
end
db.down = true
restart()
db.down = false -- beim Speichern ist sie wieder da
check('Datenbank weg: config.lua gilt, Speichern gesperrt', #Config.Garages == garagesBefore and creator(1, 'saveJob', { name = 'mechanic', grade = 0 }) == false)
restart()
check('Stand hat den Ausfall überlebt', Config.Jobs.lspd == 0)
check('Job entfernen', creator(1, 'removeJob', { name = 'lspd' }) and Config.Jobs.lspd == nil and Config.Fleet.buyers.lspd == nil and Config.Garages[#Config.Garages].jobs.lspd == nil and jobs.lspd ~= nil)
check('Garage löschen', creator(1, 'deleteGarage', { id = gid }) and #Config.Garages == garagesBefore)
check('teleportieren', creator(1, 'teleport', { coords = vec4(100.0, 200.0, 30.0, 0.0) }) and cop.coords.x == 100.0 and creator(1, 'teleport', {}) == false)
check('zurücksetzen', creator(1, 'reset') and Config.Jobs.mechanic == nil and #Config.Lab.locations == 2 and #Config.SpeedCamera.fixed == 0 and db.setup == nil)

-- Police Creator: Menü gegen den echten Server --------------------------------------------
do
    local serverPolice, notes, menus, current, answers, keysDown, spawned, gone = Police, {}, {}, nil, {}, {}, {}, 0
    local aimAt = vec3(50.0, 60.0, 30.0)
    cache = { ped = cop.ped, vehicle = false, serverId = 1 }
    Police = setmetatable({ hint = function() end, model = function(m) return m end,
        notify = function(kind, text) notes[#notes + 1] = kind .. ': ' .. tostring(text) end }, { __index = serverPolice })
    local copy
    copy = function(v) -- über das Netz kommt immer eine Kopie an
        if rawtype(v) ~= 'table' or getmetatable(v) == V then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = copy(x) end
        return out
    end
    lib.callback.await = function(name, _, ...)
        local out = table.pack(callbacks[name](1, table.unpack(copy({ ... }), 1, select('#', ...))))
        return table.unpack(copy(out), 1, out.n)
    end
    lib.registerContext = function(m) menus[m.id] = m end
    lib.showContext = function(id) current = assert(menus[id], id) end
    lib.inputDialog = function(title, rows)
        local answer = assert(table.remove(answers, 1), 'keine Antwort für ' .. title)
        for i, row in ipairs(rows) do assert(row.type and row.label, title .. i) end
        return answer ~= 'cancel' and answer or nil
    end
    lib.alertDialog = function() return 'confirm' end
    for _, n in ipairs({ 'DisableControlAction', 'DrawMarker', 'DrawLine', 'SetModelAsNoLongerNeeded', 'FreezeEntityPosition', 'SetEntityCollision', 'SetEntityAlpha',
        'SetBlockingOfNonTemporaryEvents', 'SetEntityCoordsNoOffset', 'SetEntityHeading' }) do _G[n] = function() end end
    function IsEntityDead() return false end
    function IsDisabledControlPressed() return false end
    function IsDisabledControlJustPressed(_, c) if keysDown[1] == c then table.remove(keysDown, 1) return true end return false end
    function GetGameplayCamCoord() return vec3(50.0, 50.0, 32.0) end
    function GetGameplayCamRot() return vec3(-10.0, 0.0, 0.0) end
    function StartExpensiveSynchronousShapeTestLosProbe() return 1 end
    function GetShapeTestResult() return 2, true, aimAt end
    function GetModelDimensions() return vec3(-1.0, -2.0, -0.5), vec3(1.0, 2.0, 1.0) end
    local function make(kind) return function() spawned[#spawned + 1] = kind; entities[7000 + #spawned] = { coords = vec3(0, 0, 0) }; return 7000 + #spawned end end
    CreatePed, CreateVehicle, CreateObjectNoOffset = make('ped'), make('vehicle'), make('object')
    local realDelete = DeleteEntity
    DeleteEntity = function(e) gone = gone + 1; realDelete(e) end
    function IsModelInCdimage(m) return m ~= joaat('fehlt') end
    function IsModelAPed() return true end
    function IsModelAVehicle() return true end
    dofile(ROOT .. 'client/place.lua')
    dofile(ROOT .. 'client/creator.lua')

    local function click(title, ...)
        answers = { ... }
        for _, o in ipairs(current.options) do
            if o.title == title then
                assert(not o.disabled, title .. ' ist gesperrt')
                CreateThread(function() o.onSelect() end)
                run(400)
                assert(#answers == 0 and #keysDown == 0, title .. ': nicht alles verbraucht, zuletzt ' .. tostring(notes[#notes]))
                return
            end
        end
        error(('%s fehlt in %s'):format(title, current.title))
    end
    local function back() assert(current.onBack)(); current = assert(menus[current.menu]) end

    TriggerEvent = function() end
    for _, fn in ipairs(events['ms_police:creator:open']) do CreateThread(fn) end
    run(50)
    check('Creator öffnet', current and current.title == 'Police Creator')
    click('Jobs')
    click('Neuen Job anlegen', { 'fib', 'FIB', 'Agent = 700\nDirektor: 5\n' })
    check('falsche Rangzeile wird gemeldet', jobs.fib == nil and notes[#notes]:find('Direktor: 5', 1, true) ~= nil)
    click('Neuen Job anlegen', { 'fib', 'FIB', 'Agent = 700\n\nDirektor = 1500' })
    check('Job über das Menü', current.title == 'FIB' and Config.Jobs.fib == 0 and jobs.fib.grades['1'].salary == 1500)
    click('1: Direktor', { 'Chef', 1600 })
    check('Rang über das Menü', jobs.fib.grades['1'].label == 'Chef')
    click('Dienstfahrzeuge kaufen', { '1' })
    check('Kaufrecht über das Menü', Config.Fleet.buyers.fib == 1 and current.options[2].description:find('Ab Rang 1', 1, true) ~= nil)
    click('Dienstfahrzeuge kaufen', { 'none' })
    check('Kaufrecht wieder nur für die Leitung', Config.Fleet.buyers.fib == nil)
    back(); back()
    check('Zurück zeigt den neuen Stand', current.title == 'Police Creator' and current.options[1].description == '7 Polizeijobs')

    click('Garagen')
    keysDown = { 38, 38, 38, 177, 38, 177 } -- NPC, zwei Stellplätze, fertig, ein Einparkpunkt, fertig
    click('Neue Garage', { 'FIB Zentrale', { 'fib' }, 's_m_y_cop_01', 'missionrow', true })
    local fib = Config.Garages[#Config.Garages]
    check('Garage in einem Rutsch platziert', current.title == 'FIB Zentrale' and fib.jobs.fib == 0 and #fib.spawns == 2 and #fib.returns == 1 and #fib.vehicles == fleetSize and fib.blip.sprite == 357)
    check('Höhe wie bei /polpos', fib.ped.coords.z == 31.0 and fib.spawns[1].z == 31.0 and fib.returns[1].z == 31.0)
    check('Vorschau wird immer gelöscht', #spawned == 4 and gone == 4 and spawned[1] == 'ped' and spawned[2] == 'vehicle')
    click('Jobs und Ränge', { 'none', '1', 'none', 'none', '0', 'none', 'none' }) -- bp, fib, hls, lssd, police, sahp, usms
    fib = Config.Garages[#Config.Garages]
    check('Ränge je Job', fib.jobs.fib == 1 and fib.jobs.police == 0 and fib.jobs.bp == nil)
    click('Fahrzeuge')
    click('Fahrzeug hinzufügen', { 'fehlt', 'X', 0, 'automobile', '', nil, 0 })
    check('Modell, das es nicht gibt', #Config.Garages[#Config.Garages].vehicles == fleetSize and notes[#notes]:find('fehlt', 1, true) ~= nil)
    click('Fahrzeug hinzufügen', { 'SwatCat ', '', 2, 'automobile', 'Sonstige', nil, 95500 })
    local added = Config.Garages[#Config.Garages].vehicles[fleetSize + 1]
    check('Fahrzeug über das Menü', added.model == 'swatcat' and added.label == 'swatcat' and added.grade == 2 and added.category == 'Sonstige' and added.price == 95500)
    click('swatcat'); click('Löschen')
    check('Fahrzeug gelöscht', #Config.Garages[#Config.Garages].vehicles == fleetSize and current.title == 'Fahrzeuge')
    back()
    click('Stellplätze'); click('Stellplatz 2')
    aimAt = vec3(70.0, 60.0, 30.0); keysDown = { 38 }
    click('Versetzen')
    check('Stellplatz versetzt', Config.Garages[#Config.Garages].spawns[2].x == 70.0 and Config.Garages[#Config.Garages].spawns[1].x == 50.0)
    back(); click('Garage löschen')
    check('Garage über das Menü gelöscht', #Config.Garages == garagesBefore and current.title == 'Garagen')

    -- bestehende Garage aus der config.lua bearbeiten
    click('Fuhrpark Mission Row')
    click('Name und Karte', { 'Fuhrpark MRPD', false, 357, 38, 0.7 })
    check('bestehende Garage bearbeitet', Config.Garages[1].label == 'Fuhrpark MRPD' and Config.Garages[1].blip == nil and Config.Garages[1].id == 'missionrow')
    keysDown = { 177 }
    click('NPC versetzen')
    check('Abbrechen ändert nichts', Config.Garages[1].ped.coords.x == 454.6)
    back(); back()
    click('Feste Blitzer'); keysDown = { 38 }
    click('Hinzufügen', { 'Highway', 120, 'lssd' })
    check('Blitzer über das Menü', Config.SpeedCamera.fixed[1].limit == 120 and spawned[#spawned] == 'object' and Config.SpeedCamera.fixed[#Config.SpeedCamera.fixed].job == 'lssd')
    back(); click('Bußgelder')
    local steps = #Config.SpeedCamera.fines
    click('Hinzufügen', { 250, 5000, true })
    check('Bußgeld über das Menü, ohne Ort', #Config.SpeedCamera.fines == steps + 1 and Config.SpeedCamera.fines[steps + 1].licence and current.title == 'Bußgelder')
    click('Hinzufügen', { 250, 1, false })
    check('gleiche Grenze zweimal geht nicht', #Config.SpeedCamera.fines == steps + 1 and notes[#notes]:find('schon eine Zeile', 1, true) ~= nil)
    click('Ab 250 km/h zu schnell'); click('Löschen')
    check('Bußgeld gelöscht', #Config.SpeedCamera.fines == steps)
    back(); click('Labore'); keysDown = { 38 }
    click('Hinzufügen', { 1.5 })
    check('Labor sitzt genau im Visier', Config.Lab.locations[3].coords.z == 30.0 and Config.Lab.locations[3].radius == 1.5)
    back(); click('Auf config.lua zurücksetzen')
    check('alles zurückgesetzt', Config.Garages[1].label == 'Fuhrpark Mission Row' and Config.Jobs.fib == nil and current.options[6].disabled)

    -- Absperrungen platzieren
    lib.points = { new = function(p) p.remove = function() end return p end }
    lib.progressActive = function() return false end
    Police.progress = function() Wait(1500) return true end
    exports.ox_inventory.closeInventory = function() end
    dofile(ROOT .. 'client/props.lua')
    local function deploy() for _, fn in ipairs(events['ms_police:props:deploy']) do CreateThread(function() fn('cone_big') end) end end
    give(cop, 61, 'cone_big', nil, 3)
    aimAt = cop.coords + vec3(1.0, 1.0, -1.0); keysDown = { 38, 38, 177 }
    local first = gone
    deploy(); run(8000)
    check('zwei hintereinander, dann Rücktaste', cop.inv[61].count == 1 and #call('ms_police:props:list', 1) == 2 and #keysDown == 0 and gone == first + 3)
    aimAt = cop.coords + vec3(15.0, 0.0, -1.0); keysDown = { 38 }
    deploy(); run(500)
    check('zu weit weg lässt sich nicht setzen', cop.inv[61].count == 1 and #keysDown == 1)
    aimAt = cop.coords + vec3(1.0, 0.0, -1.0); run(4000)
    check('nach dem letzten ist Schluss', cop.inv[61] == nil and #call('ms_police:props:list', 1) == 3 and not Police.placing() and gone == first + 4)
    Police, DeleteEntity = serverPolice, realDelete
end
print = realprint2

-- Client: Reifen über Nagelband --------------------------------------------------------
threads, events = {}, {}
local objects, burst, wheelPos = {}, {}, {}
cache = { ped = 1, vehicle = 900, seat = -1, serverId = 1 }
Police = { isOfficer = function() return true end, model = function(m) return m end }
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
point:onEnter()
run(5)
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

-- Einrollen, während jemand daneben fährt: Ein gelöschtes Objekt liefert (0,0,0) und läge damit mitten im Band
local realOffset = GetOffsetFromEntityGivenWorldCoords
function GetOffsetFromEntityGivenWorldCoords(o, ...) return entities[o] and realOffset(o, ...) or vec3(0.0, 0.0, 0.0) end
burst = {}
wheelPos = { wheel_lf = vec3(150.0, 100.0, 30.35), wheel_rf = vec3(151.0, 100.0, 30.35) }
run(450)
entities[1], entities[2] = nil, nil
run(900)
check('eingerolltes Band zerstört keine Reifen', next(burst) == nil)

print(('%d bestanden, %d fehlgeschlagen'):format(passed, failed))
os.exit(failed == 0)
