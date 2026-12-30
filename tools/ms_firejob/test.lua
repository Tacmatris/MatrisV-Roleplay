-- Test für ms_firejob ohne Spiel. Aufruf aus dem Hauptordner der Repository:
--   lua5.4 tools/ms_firejob/test.lua <Teil 1 bis 14> [Datei mit gültigen Client-Natives, einer je Zeile]
-- Die Teile sind unabhängig und können gleichzeitig laufen. 10 und 11 brauchen eine leere Datenbank (siehe db.lua), je Teil eine eigene.
local here = arg[0]:match('^(.*)/[^/]+$') or '.'
package.path = here .. '/?.lua;' .. package.path
local M = require('fivem')
local DB = require('db')
M.path = os.getenv('MS_FIREJOB') or (here .. '/../../resources/[feuerwehr]/ms_firejob')
M.ground = 30.0
local vec = M.vec
local part = tonumber(arg[1]) or error('Welcher Teil? 1 bis 14')
math.randomseed(7)

-- ---------------------------------------------------------------- JSON
local json = {}
function json.encode(v)
    if type(v) == 'table' then
        local out = {}
        if #v > 0 or next(v) == nil then
            for i, x in ipairs(v) do out[i] = json.encode(x) end
            return '[' .. table.concat(out, ',') .. ']'
        end
        for k, x in pairs(v) do out[#out + 1] = json.encode(tostring(k)) .. ':' .. json.encode(x) end
        table.sort(out)
        return '{' .. table.concat(out, ',') .. '}'
    elseif type(v) == 'string' then
        return '"' .. v:gsub('[\\"]', '\\%0'):gsub('\n', '\\n') .. '"'
    end
    return tostring(v)
end
function json.decode(s)
    local i = 1
    local function ws() i = s:find('%S', i) or #s + 1 end
    local value
    local function str()
        local out = {}
        i = i + 1
        while s:sub(i, i) ~= '"' do
            if i > #s then error('Text offen') end
            if s:sub(i, i) == '\\' then i = i + 1 out[#out + 1] = s:sub(i, i) == 'n' and '\n' or s:sub(i, i) else out[#out + 1] = s:sub(i, i) end
            i = i + 1
        end
        i = i + 1
        return table.concat(out)
    end
    function value()
        ws()
        local c = s:sub(i, i)
        if c == '"' then return str() end
        if c == '{' or c == '[' then
            local r, close = {}, c == '{' and '}' or ']'
            i = i + 1
            ws()
            while s:sub(i, i) ~= close do
                if c == '{' then local k = str() ws() assert(s:sub(i, i) == ':') i = i + 1 r[k] = value() else r[#r + 1] = value() end
                ws()
                if s:sub(i, i) == ',' then i = i + 1 ws() elseif s:sub(i, i) ~= close then error('JSON kaputt') end
            end
            i = i + 1
            return r
        end
        for word, v in pairs({ ['true'] = true, ['false'] = false }) do if s:sub(i, i + #word - 1) == word then i = i + #word return v end end
        local n = s:match('^-?[%d.eE+-]+', i)
        assert(n, 'JSON kaputt')
        i = i + #n
        return tonumber(n)
    end
    return value()
end
M.json = json

-- ---------------------------------------------------------------- Inventar und Framework
local Items = {}
for name, def in pairs(assert(loadfile(M.path .. '/install/items.lua'))()) do Items[name] = def end
Items.WEAPON_FIREEXTINGUISHER = { label = 'Feuerlöscher', stack = false }

local inv = {}
M.inventory = inv
local function slots(source) return M.players[source].items end
-- Exports liefern in FiveM immer Kopien
local function copy(v)
    if type(v) ~= 'table' then return v end
    local r = {}
    for k, x in pairs(v) do r[k] = copy(x) end
    return r
end
function inv.count(source, item)
    local n = 0
    for _, s in pairs(slots(source)) do if s.name == item then n = n + s.count end end
    return n
end
local ox = {
    Search = function(_, source, kind, item)
        if kind == 'count' then return inv.count(source, item) end
        local l = {}
        for _, s in pairs(slots(source)) do if s.name == item then l[#l + 1] = copy(s) end end
        table.sort(l, function(a, b) return a.slot < b.slot end)
        return l
    end,
    GetSlot = function(_, source, slot) return copy(slots(source)[slot]) end,
    CanCarryItem = function(_, source) return not M.players[source].full end,
    AddItem = function(_, source, item, count, metadata)
        assert(Items[item], 'Unbekanntes Item ' .. tostring(item))
        if Items[item].stack and not metadata then
            for _, s in pairs(slots(source)) do if s.name == item and not s.metadata then s.count = s.count + count return true end end
        end
        for _ = 1, Items[item].stack and 1 or count do
            local slot = 1
            while slots(source)[slot] do slot = slot + 1 end
            slots(source)[slot] = { name = item, slot = slot, count = Items[item].stack and count or 1, metadata = copy(metadata) }
        end
        return true
    end,
    RemoveItem = function(_, source, item, count, _, slot)
        if slot then
            local s = slots(source)[slot]
            if not s or s.name ~= item or s.count < count then return false end
            s.count = s.count - count
            if s.count == 0 then slots(source)[slot] = nil end
            return true
        end
        if inv.count(source, item) < count then return false end
        for id, s in pairs(slots(source)) do
            if s.name == item and count > 0 then
                local n = math.min(count, s.count)
                s.count, count = s.count - n, count - n
                if s.count == 0 then slots(source)[id] = nil end
            end
        end
        return true
    end,
    SetMetadata = function(_, source, slot, metadata) slots(source)[slot].metadata = copy(metadata) end,
    GetCurrentWeapon = function(_, source) return M.players[source].weapon and { name = M.players[source].weapon } end,
    Items = function(_, item) return Items[item] end,
}

local usable, dispatched, evidence = {}, {}, {}
local ESX = {
    GetPlayerFromId = function(source)
        local p = M.players[source]
        if not p then return nil end
        return {
            identifier = 'char1:' .. source, getName = function() return p.name end, job = { name = p.job.name, label = p.job.name, grade = p.job.grade, grade_name = p.job.gradeName, onDuty = p.job.duty },
            addAccountMoney = function(_, amount) p.money = p.money + amount end,
        }
    end,
    RegisterUsableItem = function(item, f) usable[item] = f end,
    GetJobs = function() return { fire = { grades = { ['0'] = { grade = 0 }, ['3'] = { grade = 3 } } } } end,
}
for _, r in ipairs({ 'es_extended', 'ox_lib', 'ox_target', 'ox_inventory', 'ms_police', 'oxmysql', 'matrisv_tablet', 'ms_firejob_assets' }) do M.resources[r] = true end
local NAMES = { [5] = 'QBCore', [6] = 'Qbox', [7] = 'Standalone' }
if part >= 5 and part <= 7 then
    M.resources.es_extended, M.resources.ms_police, M.resources.matrisv_tablet = nil, nil, nil
    if part == 5 then M.resources['qb-core'] = true elseif part == 6 then M.resources.qbx_core = true else M.aces = { [1] = 'ms_firejob.fire' } end
end
local function qbPlayer(source)
    local p = M.players[source]
    return p and {
        PlayerData = { citizenid = 'QB' .. source, charinfo = { firstname = 'Test', lastname = 'Person' }, job = { name = p.job.name, label = p.job.name, grade = { level = p.job.grade }, onduty = p.job.duty } },
        Functions = { AddMoney = function(_, amount) p.money = p.money + amount end },
    }
end
local withDB = part == 10 or part == 11
if withDB then
    assert(DB.command, 'Dieser Teil braucht MS_FIREJOB_DB, siehe tools/ms_firejob/db.lua')
    for _, t in ipairs({ 'vehicles', 'reports', 'report_crew' }) do assert(DB.run('query', 'DROP TABLE IF EXISTS `ms_firejob_' .. t .. '`', {})) end
elseif part ~= 3 then
    M.resources.oxmysql = nil
end
local vault = { fire = 100000 }     -- Fraktionskasse
if part == 10 then M.resources.ms_frakkonto = true end
local external = {
    ms_frakkonto = {
        GetBalance = function(_, job) return vault[job] end,
        RemoveMoney = function(_, job, n) if vault[job] < n then return false end vault[job] = vault[job] - n return true end,
        AddMoney = function(_, job, n) vault[job] = vault[job] + n return true end,
    },
    ['qb-core'] = { GetCoreObject = function() return { Functions = { GetPlayer = qbPlayer, CreateUseableItem = function(item, f) usable[item] = f end } } end },
    qbx_core = { GetPlayer = function(_, source) return qbPlayer(source) end, CreateUseableItem = function(_, item, f) usable[item] = f end },
    es_extended = { getSharedObject = function() return ESX end }, ox_inventory = ox,
    ms_police = { LeavePrint = function(_, source) return not M.players[source].gloves end },
    -- Teil 3 zählt nur Beweise mit und hat sonst eine leere Datenbank
    oxmysql = withDB and DB or { insert = function(_, query, values, cb) if not query:find('ms_firejob_', 1, true) then evidence[#evidence + 1] = { query, values } end cb(#evidence) end, query = function(_, _, _, cb) cb({}) end, update = function(_, _, _, cb) cb(0) end },
    matrisv_tablet = { Dispatch = function(_, d) local c = {} for k, v in pairs(d) do c[k] = v end dispatched[#dispatched + 1] = c end },
}

local natives = {}
if arg[2] then for line in io.lines(arg[2]) do natives[line] = true end
else setmetatable(natives, { __index = function(_, k) return type(k) == 'string' and k:match('^%u%l') ~= nil end }) end

-- ---------------------------------------------------------------- Prüfungen
local count, failed = 0, 0
local function check(name, ok, info)
    count = count + 1
    if not ok then failed = failed + 1 print(('FEHLER  %s%s'):format(name, info ~= nil and ('  ->  ' .. tostring(info)) or '')) end
end
local function report()
    print(('\nTeil %d: %d Prüfungen, %d Fehler, %d Laufzeitfehler, %.0f Minuten simuliert'):format(part, count, failed, #M.errors, M.time / 60000))
    for i = 1, math.min(#M.errors, 12) do print('  ' .. M.errors[i]) end
    os.exit(failed == 0 and #M.errors == 0 and 0 or 1)
end
local function section(name) print('- ' .. name) end
local function last(p) return p.notes[#p.notes] end
local function said(p, text) for i = #p.notes, math.max(1, #p.notes - 8), -1 do if p.notes[i]:find(text, 1, true) then return true end end return false end
local function give(p, item, n, metadata) ox.AddItem(nil, p.source, item, n or 1, metadata) end
local function has(p, item) return inv.count(p.source, item) end
local function move(p, x, y, z) local e = M.entities[p.ped] e.coords = vec(x, y, z or M.ground + 1.0) end
local function ask(p, name, ...) return M.await(p.env, p.env.lib.callback.await, 'ms_firejob:' .. name, false, ...) end
local function use(p, item) p.env.exported.useItem({ name = item }, nil) M.run(600) end
local function wait(s) M.run(s * 1000) end
local function until_(seconds, f) local stop = M.time + seconds * 1000 while M.time < stop do if f() then return true end M.run(500) end return f() end

local S = M.server({
    exports = external, files = { ['data/stations.json'] = (part == 10 or part >= 12) and json.encode({ bma = {}, stations = { {
        id = 'wache1', label = 'Testwache', group = 'A', x = 500.0, y = 0.0, z = 30.0, garages = { { x = 506.0, y = 0.0, z = 30.0 } }, spawnPoints = { { x = 512.0, y = 0.0, z = 30.0, h = 90.0 } },
        lockers = {}, alarms = {},
    } } }) or assert(io.open(M.path .. '/data/stations.json')):read('a') },
    config = function(c) c.Scenarios.enabled = false c.BMA.falseAlarm.enabled = false end,
})
local C, X = S.Config, S.exported
wait(5)
check('alle Items aus der Config stehen in install/items.lua', not table.concat(M.printed, '\n'):find('fehlen:', 1, true), M.printed[1])

-- Teile 5 bis 7: dasselbe Script auf QBCore, Qbox und ohne Framework
if part >= 5 and part <= 7 then
    local p = M.join(1, { job = { name = part == 7 and 'none' or 'fire', grade = 2, duty = true } }, natives)
    wait(12)
    check(NAMES[part] .. ' erkannt', S.Bridge.framework == ({ [5] = 'qb', [6] = 'qbx', [7] = 'standalone' })[part], S.Bridge.framework)
    check('Rolle stimmt', p.env.Bridge.isFire(), p.job.name)
    check('Item benutzbar', part == 7 or usable.scba ~= nil)
    S.Bridge.addMoney(1, 'bank', 50, 'Test')
    check('Auszahlung', part == 7 or p.money == 50, p.money)
    p.job.duty = false
    if part < 7 then S.fire(nil, 'QBCore:Server:SetDuty', 1, false) wait(1) check('außer Dienst', not p.env.Bridge.isFire()) end
    report()
end

local events = {}
for _, name in ipairs({ 'onFireStarted', 'onFireSpread', 'onFireExtinguished', 'onAlarm', 'onMissionStarted', 'onMissionEnded', 'onArsonEvidence', 'onBMA', 'onMayday' }) do
    S.AddEventHandler('ms_firejob:' .. name, function(...) events[name] = { n = (events[name] and events[name].n or 0) + 1, ... } end)
end

local fw = M.join(1, { job = { name = 'fire', grade = 3 }, admin = true }, natives)
local fw2 = M.join(2, { job = { name = 'fire', grade = 0 }, coords = vec(3.0, 0.0, 31.0) }, natives)
local medic = M.join(3, { job = { name = 'ambulance', grade = 0 }, coords = vec(0.0, 3.0, 31.0) }, natives)
local civ = M.join(4, { coords = vec(0.0, -3.0, 31.0) }, natives)
local far = M.join(5, { coords = vec(3000.0, 3000.0, 31.0) }, natives)
wait(13)

section('Rollen')
check('Feuerwehr erkannt', fw.env.Bridge.isFire() and fw.env.Bridge.isMedic() and fw.env.Bridge.isForensic())
check('Rettungsdienst nur medizinisch', not medic.env.Bridge.isFire() and medic.env.Bridge.isMedic())
check('Zivil nichts', not civ.env.Bridge.isFire() and not civ.env.Bridge.isMedic())

local function run(p, m)
    -- arbeitet alle Aufgaben ab, die das Zielkreuz anbietet
    for _ = 1, 30 do
        local acted = false
        for e, list in pairs(p.targets) do
            for _, o in ipairs(list) do
                if o.name:find('ms_firejob:task:' .. m .. ':', 1, true) and M.options(p, e)[o.label] then
                    move(p, M.place(e).x + 0.5, M.place(e).y)
                    wait(0.5)
                    M.choose(p, e, o.label)
                    wait(14)
                    acted = true
                    break
                end
            end
            if acted then break end
        end
        if not acted then for _, z in pairs(p.zones) do for _, o in ipairs(z.options) do
            if not acted and o.name:find('ms_firejob:task:' .. m .. ':', 1, true) and M.options(p, z)[o.label] then
                move(p, z.coords.x, z.coords.y) wait(0.5) M.choose(p, z, o.label) wait(14) acted = true
            end
        end end end
        if not acted then return end
    end
end
local function begin(kind, x) return S.Missions.start(kind, { coords = vec(x, 100.0, 30.0), label = 'Test' }) end
local function put(item) use(fw, item) fw.cam = vec(-35.0, 0.0, -90.0) wait(0.3) fw.keys[38] = 'once' wait(2) end
-- hält wie ein Mensch auf die nächste Flamme
local function hose(p, seconds, id)
    p.keys[24] = true
    local done = until_(seconds, function()
        local _, node = p.env.Fires.nearest(vec(20.0, 0.0, 30.0))
        if node then
            local d = node.pos + vec(0.0, 0.0, 0.4) - (M.place(p.ped) + vec(0.0, 0.0, 0.6))
            p.cam = vec(math.deg(math.atan(d.z, #d.xy)), 0.0, math.deg(math.atan(-d.x, d.y)))
        end
        return X.GetFire(id) == nil
    end)
    p.keys[24] = nil
    return done
end
local function newTruck() return M.entity(2, 'firetruk', 0.0, 10.0, 31.0, 0.0, true) end   -- schaut nach Norden, Heck bei y = 5.7

local function tests()
if part == 1 then
section('Feuer und Reichweite')
local id = X.StartFire({ coords = vec(20.0, 0.0, 30.0), type = 'normal', size = 6, max = 10, label = 'Testbrand' })
wait(3)
check('Brand läuft', X.GetFire(id) ~= nil and events.onFireStarted[1] == id)
local distance = M.await(fw.env, function() return (fw.env.Fires.nearest(vec(20.0, 0.0, 30.0))) end)
check('Client in der Nähe sieht ihn', distance < 1.0, distance)
check('Client weit weg sieht nichts', M.await(far.env, function() return far.env.Fires.nearest(vec(20.0, 0.0, 30.0)) end) == math.huge)
check('Weit weg entstehen keine Partikel', far.fx == nil and (fw.fx or 0) > 0)
wait(30)
check('breitet sich aus', X.GetFire(id).nodes >= 5, X.GetFire(id).nodes)
check('Event Ausbreitung', events.onFireSpread ~= nil)
check('Alarm an Feuerwehr', said(fw, 'Testbrand') or said(fw, '/einsatz'))
check('Dispatch an das Tablet', dispatched[1] and dispatched[1].job == 'fire')
check('Zivil bekommt keinen Alarm', #civ.notes == 0, civ.notes[1])
local hp = M.entities[civ.ped].health or 200
move(civ, 20.5, 0.0)
wait(3)
check('Hitze verletzt', (M.entities[civ.ped].health or 200) < hp, M.entities[civ.ped].health)
move(civ, 0.0, -3.0)

section('Feuerlöscher')
S.source = nil
fw2.env.TriggerServerEvent('ms_firejob:extinguish', vec(20.0, 0.0, 30.0))
local small = X.StartFire({ coords = vec(6.0, 0.0, 30.0), size = 1, max = 1, alarm = false })
wait(1)
civ.weapon = nil
civ.env.TriggerServerEvent('ms_firejob:extinguish', vec(6.0, 0.0, 30.0))
check('ohne Löscher in der Hand passiert nichts', X.GetFire(small) ~= nil)
civ.weapon = 'WEAPON_FIREEXTINGUISHER'
for _ = 1, 25 do civ.env.TriggerServerEvent('ms_firejob:extinguish', vec(6.0, 0.0, 30.0)) wait(0.5) end
check('Löscher löscht', X.GetFire(small) == nil and events.onFireExtinguished[3] == 'extinguished')
civ.weapon = nil

section('Fahrzeug, Schlauch, Pumpe')
local truck = newTruck()
move(fw, 0.0, 5.0)
check('Zivil sieht keine Pumpe', next(M.options(civ, truck)) == nil)
check('ohne Schlauch keine Option', M.options(fw, truck)['B-Leitung abnehmen'] == nil)
give(fw, 'hose_b', 3) give(fw, 'hose_c', 3) give(fw, 'hose_distributor') give(fw, 'suction_hose')
M.choose(fw, truck, 'C-Leitung abnehmen (Schnellangriff)')
wait(1)
check('Leitung in der Hand', fw.env.Water.held() ~= nil and has(fw, 'hose_c') == 2)
check('Seil wird gezeichnet', (fw.ropes or 0) > 0)
move(fw, 10.0, 0.0)
fw.cam = vec(-3.0, 0.0, -90.0)
fw.keys[24] = true
wait(2)
check('ohne Strahlrohr kein Wasser', said(fw, 'Ohne Strahlrohr'))
fw.keys[24] = nil
give(fw, 'fire_nozzle')
wait(1)
fw.keys[24] = true
wait(3)
check('ohne Pumpe kein Druck', (fw.jets or 0) == 0)
fw.keys[24] = nil
local before = X.GetTruckTank(truck).water
move(fw2, 0.0, 5.0)
M.choose(fw2, truck, 'Pumpe bedienen')
fw2.menus.ms_firejob_pump.onCheck(1, true)
fw2.menus.ms_firejob_pump.onSideScroll(2, 5)
fw2.menus.ms_firejob_pump.onSideScroll(2, 6)
wait(8)
local tank = X.GetTruckTank(truck)
check('Pumpe läuft mit letztem Wert', tank.on and tank.bar == 8, tank.bar)
local out = hose(fw, 300, id)
check('Strahl löscht den Brand', out, X.GetFire(id) and X.GetFire(id).nodes)
check('Strahl ist sichtbar', (fw.jets or 0) > 0 and (fw2.jets or 0) > 0)
check('Tank wird leerer', X.GetTruckTank(truck).water < before, X.GetTruckTank(truck).water)
check('Einsatz geschlossen', said(fw, 'Feuer aus'))

section('Tank leer: Druck bricht ab')
fw.keys[24] = true
local emptied = until_(1200, function() return X.GetTruckTank(truck).water < 1 end)
wait(10)
check('Tank läuft leer', emptied, X.GetTruckTank(truck).water)
check('Druck fällt auf 0', X.GetTruckTank(truck).eff == 0, X.GetTruckTank(truck).eff)
fw.keys[24] = nil

section('Hydrant')
local hydrant = M.entity(3, 'prop_fire_hydrant_1', -20.0, 5.0, 30.0, 0.0, false)
move(fw2, -20.0, 6.0)
give(fw2, 'hose_b', 1)
M.choose(fw2, hydrant, 'Standrohr setzen und B-Leitung anschließen')
wait(1)
move(fw2, 0.0, 5.0)
wait(1)
M.choose(fw2, truck, 'Wasserversorgung anschließen')
wait(20)
check('Hydrant füllt den Tank', X.GetTruckTank(truck).water > 100 and X.GetTruckTank(truck).supply == 'hydrant', X.GetTruckTank(truck).water)
check('Druck ist wieder da', X.GetTruckTank(truck).eff > 7, X.GetTruckTank(truck).eff)

section('Schaum auf Fettbrand')
local oil = X.StartFire({ coords = vec(20.0, 0.0, 30.0), type = 'oil', size = 3, max = 6, alarm = false })
wait(3)
fw.keys[24] = true
wait(12)
check('Wasser facht an', X.GetFire(oil) ~= nil and said(fw, 'Wasser facht den Brand an'))
wait(60)
M.await(fw2.env, function() return fw2.env.FW.request('water', 'pump', truck, { mix = 6 }) end)
check('Schaum löscht', hose(fw, 240, oil), X.GetFire(oil) and X.GetFire(oil).nodes)
check('Schaum wird verbraucht', X.GetTruckTank(truck).foam < 200, X.GetTruckTank(truck).foam)
fw.keys[24] = nil
wait(1)
fw.keys[73] = 'once'
wait(1)
check('Schlauch aufgerollt', fw.env.Water.held() == nil and has(fw, 'hose_c') == 3, has(fw, 'hose_c'))

section('Verteiler')
move(fw, 0.0, 0.0)
use(fw, 'hose_distributor')
fw.cam = vec(-40.0, 0.0, 180.0)
wait(0.3)
fw.keys[38] = 'once'
wait(3)
check('Verteiler steht', has(fw, 'hose_distributor') == 0)
local dist
for e, o in pairs(fw.targets) do for _, x in ipairs(o) do if x.label == 'C-Leitung abnehmen' then dist = e end end end
check('Verteiler ist bedienbar', dist ~= nil)
local dc = M.place(dist)
move(fw, 0.0, 5.0)
M.choose(fw, truck, 'B-Leitung abnehmen')
wait(1)
move(fw, dc.x, dc.y + 1.0)
wait(1)
M.choose(fw, dist, 'B-Leitung anschließen')
wait(1)
M.choose(fw, dist, 'C-Leitung abnehmen')
wait(2)
local tested = X.StartFire({ coords = vec(20.0, 0.0, 30.0), size = 2, max = 3, alarm = false })
move(fw, 10.0, 0.0)
fw.cam = vec(-3.0, 0.0, -90.0)
wait(2)
check('Löschen über den Verteiler', hose(fw, 120, tested))
move(fw, dc.x, dc.y + 1.0)
wait(1)
M.await(fw.env, function() return fw.env.FW.request('place', 'take', 1) end)
check('Verteiler mit Schläuchen bleibt', said(fw, 'Es hängen noch Schläuche'))
fw.keys[73] = 'once'
wait(1)
M.choose(fw, dist, 'B-Leitung lösen')
wait(1)
M.choose(fw, dist, 'Verteiler abbauen')
wait(1)
check('Verteiler zurück', has(fw, 'hose_distributor') == 1 and has(fw, 'hose_b') == 3, last(fw))

section('Offenes Gewässer')
local truck2 = M.entity(2, 'firetruk', 200.0, 10.0, 31.0, 0.0, true)
M.water = 208.0
move(fw, 200.0, 5.0)
wait(2)
M.choose(fw, truck2, 'Saugschlauch ins Wasser legen')
wait(2)
check('Saugleitung liegt', X.GetTruckTank(truck2).supply == 'open' and has(fw, 'suction_hose') == 0, last(fw))
M.water = nil
move(fw, 200.0, 5.0)
M.choose(fw, truck2, 'Leitungen abbauen')
check('Saugschlauch zurück', has(fw, 'suction_hose') == 1)
M.entities[truck2] = nil

section('Schlauch zu kurz')
move(fw, 0.0, 5.0)
wait(2)
M.choose(fw, truck, 'C-Leitung abnehmen (Schnellangriff)')
move(fw, 0.0, -80.0)
wait(2)
check('Schlauch reißt ab', fw.env.Water.held() == nil and said(fw, 'zu kurz'))

section('Atemschutz')
move(fw, 0.0, 0.0)
give(fw, 'scba', 1, { bar = 60 }) give(fw, 'scba_bottle', 1)
use(fw, 'scba')
wait(8)
check('Luft läuft', X.GetAir(1) ~= nil and X.GetAir(1) < 60, X.GetAir(1))
check('Modell am Rücken', fw2.env.Attach.get(1, 'scba') ~= nil)
wait(20)
local warned = said(fw, 'Rückzug antreten')
check('Warnung bei wenig Luft', warned)
use(fw, 'scba_bottle')
wait(7)
check('Flasche gewechselt', X.GetAir(1) > 290 and has(fw, 'scba_bottle') == 1, X.GetAir(1))
local smoke = X.StartFire({ coords = vec(4.0, 0.0, 30.0), size = 1, max = 1, alarm = false })
wait(2)
M.entities[fw.ped].health = 200
wait(4)
check('Atemschutz hält Rauch ab', M.entities[fw.ped].health == 200, M.entities[fw.ped].health)
use(fw, 'scba')
wait(1)
check('abgelegt, Druck im Item', X.GetAir(1) == nil and M.players[1].items ~= nil)
wait(3)
check('ohne Atemschutz schadet der Rauch', M.entities[fw.ped].health < 200, M.entities[fw.ped].health)
use(civ, 'scba')
X.StopFire(smoke)
M.entities[fw.ped].health = 200
end

if part == 2 then
local truck = newTruck()
section('Drehleiter und Rettung aus dem Obergeschoss')
S.Config.Locations.rescue_fire[1] = { coords = vec(30.0, 10.0, 30.0), victim = S.vec4(0.0, 25.0, 42.0, 0.0), label = 'Hochhaus', type = 'normal' }
local mission = S.Missions.start('rescue_fire', S.Config.Locations.rescue_fire[1])
wait(3)
check('Rettungsdienst über Tablet', dispatched[#dispatched].job == 'ambulance')
move(fw, 0.0, 5.0)
M.choose(fw, truck, 'Drehleiter klarmachen')
wait(2)
M.choose(fw, truck, 'In den Korb steigen')
wait(1)
local basket = fw.env.Ladder.basket()
check('im Korb', basket ~= nil and M.entities[fw.ped].attached.to == basket)
check('Fahrzeug steht fest', M.entities[truck].frozen)
-- wie ein Mensch: erst heben, dann drehen, dann ausfahren
local function drive(goal)
    local turret = M.world(truck, 0.0, -1.5, 1.9)
    local function pose(at)
        local d = at - turret
        return math.deg(math.atan(-d.x, d.y)), math.deg(math.asin(d.z / #d)), #d
    end
    local yaw, pitch, reach = pose(goal)
    local function hold(index, wanted, up, down, slack)
        for _ = 1, 1500 do
            local gap = wanted - select(index, pose(M.place(basket)))
            if index == 1 then gap = (gap + 180) % 360 - 180 end
            if math.abs(gap) < slack then break end
            fw.keys[gap > 0 and up or down] = true
            M.step(50)
            fw.keys[up], fw.keys[down] = nil, nil
        end
    end
    if pitch < 10 then hold(3, 6.0, 172, 173, 0.3) end
    hold(2, math.max(pitch, 10), 32, 33, 1.0)
    hold(1, yaw, 34, 35, 1.0)
    hold(3, reach, 172, 173, 0.3)
    hold(2, pitch, 32, 33, 1.0)
    return #(M.place(basket) - goal)
end
local gap = drive(vec(0.0, 25.0, 43.0))
check('Korb erreicht das Obergeschoss', gap < 3.0, gap)
check('Leiter nicht länger als erlaubt', #(M.place(basket) - M.world(truck, 0.0, -1.5, 1.9)) <= 30.1)
wait(1)
fw.keys[23] = 'once'
wait(1)
check('Aussteigen in der Höhe geht nicht', fw.env.Ladder.basket() ~= nil and said(fw, 'zu tief'))
fw.keys[38] = 'once'
wait(2)
check('Person im Korb', said(fw, 'Person ist im Korb'), last(fw))
fw.keys[74] = 'once'
wait(2)
check('Wenderohr besetzt', fw.env.Water.held() ~= nil and fw.env.Water.held().kind == 'M', last(fw))
fw.keys[74] = 'once'
wait(2)
check('Wenderohr verlassen', fw.env.Water.held() == nil)
drive(vec(0.0, 1.5, 31.5))
wait(1)
fw.keys[23] = 'once'
wait(2)
check('ausgestiegen am Boden', fw.env.Ladder.basket() == nil and math.abs(M.place(fw.ped).z - 31.0) < 0.6, M.place(fw.ped).z)
check('Einfahren', (M.choose(fw, truck, 'Leiter einfahren')) == nil and M.entities[basket] == nil, last(fw))
wait(2)
local person
for e, o in pairs(fw.targets) do for _, x in ipairs(o) do if x.label == 'Person tragen' then person = e end end end
check('Person liegt am Boden', person ~= nil)
move(fw, M.place(person).x, M.place(person).y)
M.choose(fw, person, 'Person tragen')
wait(2)
check('wird getragen', M.entities[person].attached and M.entities[person].attached.to == fw.ped)
move(fw, 0.0, 4.0)
wait(1)
fw.keys[38] = 'once'
wait(2)
check('übergeben', said(fw, 'an den Rettungsdienst übergeben'), last(fw))
check('Einsatz läuft noch, es brennt', S.Missions.list[mission] ~= nil)
X.StopFire(S.Missions.list[mission].fire)
wait(2)
check('Einsatz abgeschlossen mit Prämie', S.Missions.list[mission] == nil and fw.money == 500, fw.money)

section('Verkehrsunfall')
move(fw, 0.0, 100.0) move(fw2, 2.0, 100.0)
local crash = begin('accident', 0.0)
wait(5)
check('auf die Straße gelegt', S.Missions.list[crash].pending == nil and S.Missions.list[crash].coords.x == 3.0)
run(fw, crash)
check('ohne Werkzeug geht nichts', S.Missions.list[crash].tasks.stable.done == nil)
for _, i in ipairs({ 'vehicle_stabilisers', 'hydraulic_spreader', 'jaws_of_life', 'fire_medkit' }) do give(fw, i) end
local ok = ask(fw, 'mission', 'task', crash, 'cut')
check('Reihenfolge lässt sich nicht überspringen', ok == false)
fw.answers.skill = false
local car
for e, list in pairs(fw.targets) do for _, o in ipairs(list) do if o.label == 'Fahrzeug abstützen' and o.name:find('task') then car = e end end end
run(fw, crash)
check('Stabilisieren braucht kein Geschick, die Tür schon', S.Missions.list[crash].tasks.stable.done and not S.Missions.list[crash].tasks.door.done)
fw.answers.skill = true
run(fw, crash)
local v = S.Missions.list[crash].objects.victim
check('Person ist befreit', v.seat == nil, last(fw))
check('Sanitätstasche verbraucht, Schere noch da', has(fw, 'fire_medkit') == 0 and has(fw, 'jaws_of_life') == 1)
wait(2)
-- mit der Trage in den Rettungswagen
local rtw = M.entity(2, 'ambulance', 20.0, 100.0, 31.0, 0.0, true)
move(medic, 5.0, 95.0)
give(medic, 'stretcher')
use(medic, 'stretcher')
wait(5)
local bed
for e, x in pairs(M.entities) do if x.net and x.model == M.joaat('trump-stretcher') then bed = e end end
check('Trage steht', bed ~= nil and has(medic, 'stretcher') == 0, last(medic))
check('Zivil sieht keine Trage-Optionen', next(M.options(civ, bed)) == nil)
local victim
for e, o in pairs(fw.targets) do for _, x in ipairs(o) do if x.name:find('carry:' .. crash) then victim = e end end end
move(fw, M.place(victim).x, M.place(victim).y)
M.choose(fw, victim, 'Person tragen')
wait(1)
move(fw, M.place(bed).x, M.place(bed).y + 1.0)
wait(1)
fw.keys[47] = 'once'
wait(2)
check('auf der Trage', S.Missions.list[crash].objects.victim.carrier.stretcher == true, last(fw))
move(medic, M.place(bed).x, M.place(bed).y + 1.0)
wait(1)
M.choose(medic, bed, 'Schieben')
wait(2)
check('Trage wird geschoben', M.entities[bed].attached and M.entities[bed].attached.to == medic.ped)
move(medic, 20.0, 98.5)
wait(1)
medic.keys[38] = 'once'
wait(4)
check('Trage im RTW', M.entities[bed].attached and M.entities[bed].attached.to == rtw, last(medic))
check('Unfall abgeschlossen', S.Missions.list[crash] == nil and events.onMissionEnded[3] == true)
move(medic, 20.0, 98.5)
M.choose(medic, rtw, 'Trage herausholen')
wait(2)
medic.keys[73] = 'once'
wait(2)
check('Trage losgelassen', M.entities[bed].attached == nil and M.entities[bed].frozen)

section('Patient, Rollstuhl, Krücken: nur Feuerwehr und Rettungsdienst')
move(civ, M.place(bed).x + 1.0, M.place(bed).y)
for _, op in ipairs({ { 'push', bed }, { 'lay', bed, 4, 1 }, { 'remove', bed }, { 'unload', rtw }, { 'load', bed, rtw }, { 'crutch', 3, 10 } }) do
    wait(0.5)
    local fine, text = ask(civ, 'med', table.unpack(op))
    check('Zivil darf nicht: ' .. op[1], fine == false and tostring(text):find('Feuerwehr und Rettungsdienst') ~= nil, text)
end
give(civ, 'wheelchair')
use(civ, 'wheelchair')
wait(4)
check('Zivil kann keinen Rollstuhl aufklappen', has(civ, 'wheelchair') == 1 and said(civ, 'nur Feuerwehr und Rettungsdienst'))
M.choose(medic, bed, 'Person auf die Trage legen')
M.await(medic.env, medic.menu.options[1].onSelect)
wait(2)
check('Patient liegt', M.entities[civ.ped].attached and M.entities[civ.ped].attached.to == bed, last(medic))
civ.keys[73] = 'once'
wait(2)
check('Patient darf selbst aufstehen', M.entities[civ.ped].attached == nil)
give(medic, 'crutch')
medic.answers.input = { 5 }
use(medic, 'crutch')
wait(2)
check('Krücken angelegt', has(medic, 'crutch') == 0 and fw.env.Attach ~= nil and said(civ, 'Krücken'), last(medic))
wait(310)
check('Krücken laufen ab', said(civ, 'wieder ohne Krücken'))
M.choose(medic, bed, 'Zusammenklappen')
check('Trage zurück im Inventar', has(medic, 'stretcher') == 1 and M.entities[bed] == nil, last(medic))
medic.job = { name = 'unemployed', grade = 0 }
S.fire(nil, 'esx:setJob', 3)
wait(1)
check('Jobwechsel nimmt die Rechte sofort', not medic.env.Bridge.isMedic() and ask(medic, 'med', 'unload', rtw) == false)

section('Weitere Einsätze')
for _, case in ipairs({
    { 'tree', { 'fire_chainsaw' }, 1 }, { 'oil', { 'oil_binder' }, 4 }, { 'cat', { 'animal_carrier' }, 1 },
}) do
    move(fw, 0.0, 100.0)
    wait(50)
    for _, i in ipairs(case[2]) do give(fw, i, case[3]) end
    local m, money = begin(case[1], 0.0), fw.money
    wait(4)
    run(fw, m)
    check('Einsatz ' .. case[1], S.Missions.list[m] == nil and fw.money == money + C.Scenarios.reward[case[1]], last(fw))
end

move(fw, 0.0, 100.0)
wait(50)
local crane = S.Missions.start('crane', { coords = vec(0.0, 100.0, 90.0), drop = vec(5.0, 100.0, 30.0), label = 'Test' })
wait(3)
give(fw, 'rescue_rope')
move(fw, 0.5, 100.0, 91.0)
wait(1)
for _, id in ipairs({ 'calm', 'rope' }) do ask(fw, 'mission', 'task', crane, id) wait(14) end
check('Kran: Person abgeseilt', S.Missions.list[crane].objects.victim.z == 30.0, last(fw))
move(fw, 5.0, 100.0)
wait(1)
ask(fw, 'mission', 'carry', crane, 'victim')
move(fw, 19.0, 97.0)
wait(1)
ask(fw, 'mission', 'put')
wait(1)
check('Kran: Einsatz fertig', S.Missions.list[crane] == nil, last(fw))
ox.RemoveItem(nil, 1, 'rescue_rope', 1)

move(fw, 0.0, 100.0)
wait(50)
local hiker = begin('hiker', 0.0)
give(fw, 'fire_medkit') give(fw, 'rescue_rope')
wait(4)
run(fw, hiker)
check('Wanderer gesichert', S.Missions.list[hiker].tasks.secure.done == true, last(fw))
S.Missions.stopAll()
end

if part == 3 then
section('Gefahrgut')
move(fw, 40.0, 100.0) move(fw2, 40.0, 104.0)
wait(50)
local haz = begin('hazmat', 0.0)
wait(4)
local hc = S.Missions.list[haz].coords
move(fw2, hc.x, hc.y)
wait(3)
check('ohne Anzug verseucht', said(fw2, 'verseucht'), last(fw2))
M.entities[fw2.ped].health = 200
move(fw2, 40.0, 104.0)
wait(120)
check('Verseuchung tötet außerhalb der Zone nicht', M.entities[fw2.ped].health >= 110 and M.entities[fw2.ped].health < 200, M.entities[fw2.ped].health)
for _, i in ipairs({ 'gas_detector', 'leak_kit', 'chem_binder', 'abc_suit', 'barrier_tape', 'decon_tent' }) do give(fw, i) end
run(fw, haz)
check('ohne ABC-Anzug keine Arbeit', S.Missions.list[haz].tasks.measure.done == nil and said(fw, 'ABC-Schutzanzug'))
move(fw, 30.0, 100.0)
use(fw, 'abc_suit')
wait(10)
check('Anzug an', fw.env.Gear.suit() == 'abc', last(fw))
put('barrier_tape')
check('Sperrzone steht', S.Missions.list[haz].tasks.cordon.done == true and has(fw, 'barrier_tape') == 0, last(fw))
check('Zonen-Hinweis an andere', said(civ, 'Sperrzone'))
use(fw, 'scba')
wait(8)
run(fw, haz)
check('Gefahrgut abgeschlossen', S.Missions.list[haz] == nil, last(fw))
move(fw, 40.0, 100.0)
put('decon_tent')
-- Modelle sind lokal, jeder Client hat seins
local function tentOf(p) for e, o in pairs(p.targets) do for _, x in ipairs(o) do if x.label == 'Dekontaminieren' then return e end end end end
local tent = tentOf(fw)
move(fw2, M.place(tent).x, M.place(tent).y)
wait(2)
M.choose(fw2, tentOf(fw2), 'Dekontaminieren')
wait(14)
check('dekontaminiert', said(fw2, 'wieder sauber'), last(fw2))
use(fw, 'abc_suit')
wait(10)
check('verseuchter Anzug warnt', said(fw, 'Der Anzug war verseucht'), last(fw))
M.choose(fw, tent, 'Dekontaminieren')
wait(14)
use(fw, 'scba')

section('Brandstiftung und Ermittlung')
move(fw, 400.0, 3.0) move(civ, 400.0, 0.0)
wait(60)
give(civ, 'fire_accelerant', 2)
use(civ, 'fire_accelerant')
wait(8)
check('Beschleuniger verbraucht', has(civ, 'fire_accelerant') == 1, last(civ))
wait(10)
local arson = X.IsFireNear(vec(400.0, 0.0, 30.0), 5.0)
check('Brandstiftung brennt', arson ~= nil and X.GetFire(arson).type == 'oil')
use(civ, 'fire_accelerant')
check('Abklingzeit', said(civ, 'zu auffällig') and has(civ, 'fire_accelerant') == 1)
move(civ, 420.0, 0.0)
S.Fires.cool(vec(400.0, 0.0, 30.0), 50.0, 100000.0, 'foam', 1)
wait(3)
local scene
for _, z in pairs(fw.zones) do for _, o in ipairs(z.options) do if o.label == 'Brandort untersuchen' and z.coords.x == 400.0 then scene = z end end end
check('Brandort da, ohne Koffer keine Option', scene ~= nil and M.options(fw, scene)['Brandort untersuchen'] == nil)
give(fw, 'forensics_kit') give(fw, 'evidence_bag')
move(fw, 400.0, 1.0)
fw.answers.skill = { true, false, true, false, false }
M.choose(fw, scene, 'Brandort untersuchen')
wait(12)
check('zwei Treffer reichen nicht', said(fw, 'Nur 2 von 5') and #evidence == 0, last(fw))
fw.answers.skill = { true, false, true, true, false }
M.choose(fw, scene, 'Brandort untersuchen')
wait(12)
local bag
for _, s in pairs(fw.items) do if s.name == 'evidence_bag' then bag = s end end
check('Beweismittelbeutel mit Daten', bag and bag.metadata and bag.metadata.cause == 'arson' and bag.metadata.accelerant == 'Brandbeschleuniger', last(fw))
check('Abdruck passt zum Täter', bag and bag.metadata and bag.metadata.fingerprint == X.GetFingerprintCode(4) and not bag.metadata.fingerprint:find('char1'))
check('Akte für das Polizeilabor', #evidence == 1 and evidence[1][2][2]:find('char1:4', 1, true) ~= nil and bag.metadata.evidence == 1)
check('Event an andere Scripts', events.onArsonEvidence ~= nil and events.onArsonEvidence[1] == 1)

section('Molotow')
S.source = 4
S.fire(nil, 'explosionEvent', '4', { explosionType = 3, posX = 425.0, posY = 0.0, posZ = 30.0 })
S.source = nil
check('Molotow legt einen Brand', X.IsFireNear(vec(425.0, 0.0, 30.0), 3.0) ~= nil)
X.StopAllFires()
end

-- Creator-Fenster: so ruft web/creator.js das Spiel auf
local nui, send, place, panel, message
if part == 4 or part >= 13 then
    function nui(name, body)
        local answer
        M.await(fw.env, function() fw.callbacks[name](json.decode(json.encode(body or {})), function(r) answer = json.decode(json.encode(r)) end) end)
        return answer
    end
    function send(action, data, here) wait(0.3) return nui('creatorSend', { action = action, data = data, here = here }) end
    function panel() S.commands.stationcreator.run(1) wait(0.5) end
    function message() for i = #fw.nui, 1, -1 do if fw.nui[i].type == 'creator' then return fw.nui[i] end end end
    -- Fenster schließt sich, dann Tasten drücken, bis { placed } kommt
    function place(body, ...)
        wait(0.3)
        local before = #fw.nui
        fw.env.CreateThread(function() fw.callbacks.creatorPlace(json.decode(json.encode(body)), function() end) end)
        for _, k in ipairs({ ... }) do M.run(300, 50) if type(k) == 'function' then k() else fw.keys[k] = 'once' end end
        for _ = 1, 40 do
            M.run(200, 50)
            for i = before + 1, #fw.nui do
                if fw.nui[i].type == 'creator' and fw.nui[i].placed ~= nil then
                    for _, k in ipairs({ 38, 47, 172, 173, 174, 175, 177 }) do fw.keys[k] = nil end
                    return fw.nui[i].placed
                end
            end
        end
        error('hängt: ' .. json.encode(body))
    end
end

if part == 4 then
section('/stationcreator')
check('nur mit ACE-Recht', S.commands.stationcreator.options.restricted == 'group.admin')
local good, why = ask(civ, 'creator', 'addStation', { label = 'Hack', coords = { x = 0, y = 0, z = 0 } })
check('Zivil abgelehnt', good == false and why == 'Keine Berechtigung.' and S.files['data/stations.json']:find('Hack') == nil)
move(fw, 500.0, 0.0)
local function menu(title) for _, o in ipairs(fw.menu.options) do if o.title == title then return M.await(fw.env, o.onSelect) end end error('Menüpunkt fehlt: ' .. title .. ' in ' .. fw.menu.id) end
local r = send('addStation', { label = 'Wache 1', group = 'B' }, true)
check('ohne offenes Fenster geht nichts', r.ok == false and #S.Stations.list() == 0)
panel()
check('Fenster ist offen und hat den Fokus', fw.focus == true and message().open and message().kinds[1].key == 'garages')
r = send('addStation', { label = 'Wache 1', group = 'B' }, true)
local id = r.id
check('Wache angelegt', r.ok and r.data.stations[1].label == 'Wache 1' and r.data.stations[1].x == 500.0, r.error)
local function point(kind, x, y)
    move(fw, x, y)
    M.entities[fw.ped].heading = 90.0
    place({ type = 'point', id = id, kind = kind }, 47)
end
point('garages', 505.0, 0.0)
point('spawnPoints', 512.0, 0.0)
point('lockers', 495.0, 0.0)
point('alarms', 490.0, 0.0)
local saved = json.decode(S.files['data/stations.json'])
check('gespeichert mit Blickrichtung', #saved.stations == 1 and saved.stations[1].group == 'B' and saved.stations[1].spawnPoints[1].h == 90.0 and saved.stations[1].spawnPoints[1].x == 512.0, S.files['data/stations.json'])
check('Sicherung der alten Datei', S.files['data/stations.backup.json'] ~= nil)
local function zone(p, label) for _, z in pairs(p.zones) do if M.options(p, z)[label] then return z end end end
wait(1)
check('live bei allen, ohne Neustart', zone(fw2, 'Spind öffnen') ~= nil and #far.env.Stations.list() == 1)
check('Zivil sieht keinen Spind', zone(civ, 'Spind öffnen') == nil)
move(fw, 506.0, 1.0) place({ type = 'point', id = id, kind = 'garages', slot = 1 }, 47)
check('Punkt versetzt', S.Stations.list()[1].garages[1].x == 506.0 and #S.Stations.list()[1].garages == 1)
send('deletePoint', { id = id, kind = 'garages', index = 1 })
check('Punkt gelöscht', #S.Stations.list()[1].garages == 0)
place({ type = 'point', id = id, kind = 'garages' }, 47)
check('Name geändert', send('editStation', { id = id, label = 'Wache Mitte', group = 'B' }).data.stations[1].label == 'Wache Mitte')
move(fw, 600.0, 0.0)
place({ type = 'point', bma = { label = 'Bahama Mamas', radius = 25 } }, 47)
check('BMA gespeichert', json.decode(S.files['data/stations.json']).bma[1].label == 'Bahama Mamas')
nui('creatorClose')
check('Schließen gibt den Fokus zurück', fw.focus == false)

section('Wache: Spind, Garage, Terminal')
move(fw, 495.0, 0.0)
local function openLocker() M.choose(fw, zone(fw, 'Spind öffnen'), 'Spind öffnen') end
openLocker()
menu('Einsatzkleidung anziehen')
check('Schutzkleidung an', fw.env.Gear.suit() == 'turnout', last(fw))
openLocker()
menu('PA-Flaschen tauschen')
wait(7)
local full = true
for _, s in pairs(fw.items) do if s.name == 'scba' or s.name == 'scba_bottle' then full = full and s.metadata.bar == 300 end end
check('Flaschen voll', full, last(fw))
openLocker()
menu('Ausrüstung nehmen')
local n = has(fw, 'WEAPON_FIREEXTINGUISHER')
menu('WEAPON_FIREEXTINGUISHER')
check('Ausrüstung genommen', has(fw, 'WEAPON_FIREEXTINGUISHER') == n + 1, last(fw))
local too = ask(fw, 'locker', 'take', S.Stations.list()[1].id, 1, 'WEAPON_FIREEXTINGUISHER')
check('nicht mehr als erlaubt', too == false)
wait(1)
check('fremdes Item nicht aus dem Spind', ask(fw, 'locker', 'take', S.Stations.list()[1].id, 1, 'fire_accelerant') == false)
check('Zivil nicht am Spind', ask(civ, 'locker', 'take', S.Stations.list()[1].id, 1, 'scba') == false)
give(fw, 'hose_b', 2) give(fw, 'evidence_bag', 1, { evidence = 7 })
openLocker()
menu('Alles zurücklegen')
local kept = 0
for _, s in pairs(fw.items) do if s.name == 'evidence_bag' then kept = kept + 1 end end
check('zurückgelegt, Beweise bleiben', has(fw, 'hose_b') == 0 and kept == 1, last(fw))

move(fw, 506.0, 1.0)
M.choose(fw, zone(fw, 'Fahrzeughalle'), 'Fahrzeughalle')
menu('LF 20')
wait(3)
local own = M.entities[fw.ped].vehicle
check('Fahrzeug am Ausparkpunkt mit Fahrer', own and M.entities[own].plate:find('^FW') and M.entities[own].coords.x == 512.0 and M.entities[own].heading == 90.0, last(fw))
fw.env.ClearPedTasksImmediately(fw.ped)
move(fw, 506.0, 1.0)
check('nur ein Fahrzeug', select(2, ask(fw, 'garage', 'spawn', S.Stations.list()[1].id, 1, 'c1')):find('schon ein Fahrzeug') ~= nil)
M.choose(fw, zone(fw, 'Fahrzeug einparken'), 'Fahrzeug einparken')
check('eingeparkt', M.entities[own] == nil, last(fw))
move(fw2, 506.0, 1.0)
check('Rang wird geprüft', select(2, ask(fw2, 'garage', 'spawn', S.Stations.list()[1].id, 1, 'c4')) == 'Dein Rang reicht dafür nicht.')

move(fw, 490.0, 0.0)
fw.answers.input = { 'B', 'Technische Hilfe', 'Baum', '2', false }
give(fw2, 'fire_pager')
move(fw2, 900.0, 0.0)
M.await(fw2.env, function() return fw2.env.FW.request('alarm', 'group', 'B') end)
wait(3)
fw2.nui = {}
M.choose(fw, zone(fw, 'Alarm auslösen'), 'Alarm auslösen')
wait(1)
local gong, pager
for _, x in ipairs(fw.nui) do if x.sound == 'gong' then gong = true end end
for _, x in ipairs(fw2.nui) do if x.sound == 'pager' then pager = true end end
check('Gong in der Wache, Melder außerhalb', gong and pager, last(fw))
M.await(fw2.env, fw2.commands.einsatz)
local call = fw2.menu.options[1]
check('Einsatzliste', call.title == 'Technische Hilfe', call.title)
M.await(fw2.env, call.onSelect)
for _, o in ipairs(fw2.menu.options) do if o.title == 'Einsatz schließen' then M.await(fw2.env, o.onSelect) end end
check('Einsatz geschlossen', said(fw, 'beendet von'), last(fw))

section('Brandmeldeanlage')
move(fw, 600.0, 1.0) move(civ, 600.0, -1.0)
wait(3)
M.choose(civ, zone(civ, 'Druckknopfmelder drücken'), 'Druckknopfmelder drücken')
wait(1)
check('Vandalismus löst aus', events.onBMA[2]:find('Vandalismus') and events.onBMA[3] == false)
M.choose(fw, zone(fw, 'Brandmeldeanlage auslesen'), 'Brandmeldeanlage auslesen')
check('Anlage zeigt die Ursache', said(fw, 'Vandalismus'))
M.choose(fw, zone(fw, 'Anlage zurückstellen'), 'Anlage zurückstellen')
wait(7)
check('zurückgestellt', said(fw, 'Fehlalarm bestätigt'), last(fw))
wait(1)
check('Knopf hat Abklingzeit', ask(civ, 'bma', 'press', S.Stations.list() and json.decode(S.files['data/stations.json']).bma[1].id) == false)
events.onAlarm = nil
local real = X.StartFire({ coords = vec(605.0, 0.0, 30.0), size = 1, max = 2 })
wait(25)
check('echter Brand meldet sich genau einmal', events.onAlarm and events.onAlarm.n == 1 and events.onBMA[3] == true, events.onAlarm and events.onAlarm.n)
M.choose(fw, zone(fw, 'Anlage zurückstellen'), 'Anlage zurückstellen')
check('bei Feuer nicht rückstellbar', said(fw, 'Es brennt noch'))
X.StopFire(real)

section('Werkzeuge an echten Fahrzeugen')
local truck = newTruck()
local wreck = M.entity(2, 'asea', 700.0, 0.0, 31.0, 0.0, true)
M.entities[civ.ped].vehicle, M.entities[civ.ped].seat, M.entities[wreck].seats[-1] = wreck, -1, civ.ped
move(fw, 701.0, 0.0)
wait(1)
check('ohne Spreizer keine Option', M.options(fw, wreck)['Tür aufspreizen'] == nil)
check('Server prüft das Item auch', select(2, ask(fw, 'tools', 'spread', wreck, 0)) == 'Dafür brauchst du einen Spreizer.')
check('Person erst nach dem Öffnen', select(2, ask(fw, 'tools', 'pull', wreck, -1)):find('erst geöffnet') ~= nil)
give(fw, 'hydraulic_spreader') give(fw, 'jaws_of_life')
fw.answers.skill = true
wait(1)
M.choose(fw, wreck, 'Tür aufspreizen')
wait(10)
check('Tür offen', next(M.entities[wreck].doors) ~= nil and S.Entity(wreck).state.ms_firejob_open == true, last(fw))
check('Spreizer nicht mehr in der Hand', not (S.Player(1).state.ms_firejob_props or {}).spreader)
M.choose(fw, wreck, 'Person herausziehen')
wait(6)
check('Insasse draußen', M.entities[civ.ped].vehicle == nil, last(fw))
M.choose(fw, wreck, 'Karosserie aufschneiden')
wait(12)
check('aufgeschnitten', M.entities[wreck].doors[3] == true, last(fw))

section('Schummeln')
civ.env.TriggerServerEvent('ms_firejob:spray:hit', vec(0.0, 0.0, 30.0), 0, 0)
civ.env.TriggerServerEvent('ms_firejob:action:cancel', 99999)
check('fremde Handlung', ask(civ, 'action:finish', 1, 5) == false)
check('Pumpe aus der Ferne', ask(fw, 'water', 'pump', truck, { on = false }) == false)
check('kaputte Eingaben', ask(fw, 'place', 'set', 'decon_tent', { x = 0 / 0, y = 1, z = 1 }, 'x') == false and ask(fw, 'water', 'gibtsnicht') == false)
give(fw, 'fire_cone')
check('Aufstellen nur in Reichweite', ask(fw, 'place', 'set', 'fire_cone', vec(0.0, 0.0, 30.0), 0.0) == false)

section('Verlassen und Aufräumen')
move(fw2, 0.0, 5.0) give(fw2, 'hose_c')
wait(2)
M.choose(fw2, truck, 'C-Leitung abnehmen (Schnellangriff)')
M.leave(2)
wait(3)
check('Leitung nach Verbindungsabbruch weg', next(fw.env.Water) ~= nil and S.Water.holding(2) == false)
S.fire(nil, 'onResourceStop', 'ms_firejob')
M.await(fw.env, function() fw.env.fire('', 'onResourceStop', 'ms_firejob') end)
fw.env.__dead = true
local left = 0
for _, e in pairs(M.entities) do if e.owner == 1 and not e.net then left = left + 1 end end
check('Client räumt alle eigenen Modelle ab', left <= 2, left)
end

if part == 9 then
section('Echte Unfälle: wann jemand festklemmt')
C.Crash.chance = 1
local function sit(p, vehicle, seat) M.entities[p.ped].vehicle, M.entities[p.ped].seat, M.entities[vehicle].seats[seat] = vehicle, seat, p.ped end
local function out(p) p.env.ClearPedTasksImmediately(p.ped) end
local function state(e) return S.Entity(e).state end
local function duty(on) for _, p in ipairs({ fw, fw2 }) do p.job.duty = on S.Bridge.refresh(p.source) end end
local function trappedNow(p) return X.IsTrapped(p.source) end
-- fährt mit `from` km/h und hat 100 ms später noch `to`
local function hit(vehicle, from, to, damage)
    local e = M.entities[vehicle]
    e.speed, e.body = from / 3.6, 1000.0
    M.run(400, 50)
    e.speed, e.body = to / 3.6, 1000.0 - damage
    M.run(1500, 50)
    e.speed = 0.0
end
local car = M.entity(2, 'asea', 1000.0, 0.0, 31.0, 0.0, true)
sit(civ, car, -1) sit(far, car, 0)
wait(1)
hit(car, 80, 0, 300)
check('unter der Schwelle nichts', not trappedNow(civ))
hit(car, 150, 100, 300)
check('leichter Rempler nichts', not trappedNow(civ))
hit(car, 150, 0, 0)
check('Teleport oder Einfrieren ohne Schaden nichts', not trappedNow(civ))
M.entities[car].kind = 'bike'
hit(car, 150, 0, 300)
check('auf dem Motorrad klemmt niemand', not trappedNow(civ))
M.entities[car].kind = nil
wait(4)
duty(false)
hit(car, 150, 0, 300)
check('ohne Feuerwehr im Dienst nichts', not trappedNow(civ))
duty(nil)
wait(4)
move(fw, 0.0, 0.0) move(fw2, 0.0, 5.0)
events.onAlarm = nil
hit(car, 150, 0, 300)
check('schwerer Aufprall: alle im Auto klemmen fest', trappedNow(civ) and trappedNow(far) and state(car).ms_firejob_trapped == 2, state(car).ms_firejob_trapped)
check('Hinweis und gesperrtes Aussteigen', civ.textui and civ.textui:find('eingeklemmt') and M.time - (civ.disabled[75] or 0) < 200 and M.entities[car].running == false, civ.textui)
check('Türen zu', M.entities[car].lock == 2)
wait(6)
check('ein Alarm für beide', events.onAlarm and events.onAlarm.n == 1 and events.onAlarm[2].text:find('2 Personen'), events.onAlarm and events.onAlarm[2].text)
local id = events.onAlarm[1]
check('nicht selbst befreien', ask(civ, 'crash', 'escape') == false and trappedNow(civ))
ask(fw, 'alarm', 'status', id, 'coming')
wait(1)
check('Eingeklemmte erfahren, dass Hilfe kommt', said(civ, 'Hilfe ist unterwegs') and said(far, 'Hilfe ist unterwegs'))

section('Befreien mit Werkzeug')
civ.env.TriggerServerEvent('ms_firejob:crash', car, 100)
move(fw, 1001.0, 0.0) move(fw2, 1001.0, 1.0)
wait(1)
fw.answers.skill = true
check('ohne Item nichts', M.options(fw, car)['Tür aufspreizen'] == nil and select(2, ask(fw, 'tools', 'spread', car, 0)) == 'Dafür brauchst du einen Spreizer.')
give(fw, 'vehicle_stabilisers') give(fw, 'hydraulic_spreader') give(fw, 'jaws_of_life')
wait(1)
check('erst abstützen', select(2, ask(fw, 'tools', 'spread', car, 0)):find('Stützt') ~= nil)
M.choose(fw, car, 'Fahrzeug abstützen')
wait(12)
check('steht', state(car).ms_firejob_stable == true, last(fw))
check('Stützen bleiben, solange jemand drin ist', select(2, ask(fw, 'tools', 'stabilise', car)):find('eingeklemmt') ~= nil)
check('erst spreizen, dann schneiden', select(2, ask(fw, 'tools', 'cut', car)):find('Tür') ~= nil)
M.choose(fw, car, 'Tür aufspreizen')
wait(14)
check('Tür offen, aber niemand kann sie herauszerren', state(car).ms_firejob_open and M.entities[car].lock == 2, M.entities[car].lock)
check('noch nicht herausziehen', select(2, ask(fw, 'tools', 'pull', car, -1)):find('klemmt noch') ~= nil)
M.choose(fw, car, 'Karosserie aufschneiden')
wait(16)
check('aufgeschnitten', state(car).ms_firejob_cut == true, last(fw))
local before = fw.money
M.choose(fw, car, 'Person herausziehen')
wait(8)
check('erste Person frei', not trappedNow(civ) and M.entities[civ.ped].vehicle == nil and state(car).ms_firejob_trapped == 1 and civ.textui == nil, last(fw))
check('Einsatz läuft weiter', fw.money == before and trappedNow(far))
local ended
S.AddEventHandler('ms_firejob:callEnded', function(call, text) ended = { call, text } end)
M.choose(fw2, car, 'Person herausziehen')
wait(8)
check('zweite Person frei, Türen wieder normal', not trappedNow(far) and state(car).ms_firejob_trapped == nil and M.entities[car].lock == 1)
check('Prämie für beide', fw.money == before + C.Crash.reward and fw2.money == C.Crash.reward, fw.money)
check('Einsatz geschlossen mit Beteiligten', ended and ended[2] == 'alle Personen befreit' and ended[1].crew['char1:1'].rescued == 1 and ended[1].crew['char1:2'].rescued == 1, ended and ended[2])
M.choose(fw, car, 'Stützen entfernen')
wait(12)

section('Abklingzeit, Selbstbefreiung, Sonderfälle')
sit(civ, car, -1)
M.run(2000, 50)
hit(car, 150, 0, 300)
check('nicht gleich noch einmal', not trappedNow(civ))
local function test(p) S.commands.unfall.run(1, { id = p.source }) end
move(fw, 0.0, 0.0)
test(civ)
wait(2)
check('/unfall', trappedNow(civ) and state(car).ms_firejob_open == nil and state(car).ms_firejob_cut == nil)
wait(C.Crash.maxMinutes * 60 + 3)
check('nach zehn Minuten geht es allein', civ.textui and civ.textui:find('[X]', 1, true) ~= nil, civ.textui)
civ.keys[73] = 'once'
wait(2)
check('selbst befreit', not trappedNow(civ) and ended[2] == 'niemand mehr eingeklemmt', ended[2])
test(civ)
wait(1)
M.entities[car].burning = true
wait(3)
check('aus dem brennenden Auto kommt man heraus', not trappedNow(civ))
M.entities[car].burning = nil
test(civ)
wait(2)
duty(false)
wait(3)
check('keine Feuerwehr mehr da: sofort frei', civ.textui and civ.textui:find('[X]', 1, true) ~= nil)
duty(nil)
out(civ)
wait(5)
check('Respawn löst auf', not trappedNow(civ) and M.entities[car].lock == 1)
sit(civ, car, -1)
test(civ)
wait(2)
M.leave(4)
wait(1)
check('Verbindungsabbruch räumt auf', state(car).ms_firejob_trapped == nil and M.entities[car].lock == 1)
check('Zivil kann niemanden melden, in dessen Auto er nicht sitzt', (function() medic.env.TriggerServerEvent('ms_firejob:crash', car, 200) wait(1) return not trappedNow(medic) end)())
end

if part == 10 then
section('Fuhrpark: kaufen')
local id = S.Stations.list()[1].id
-- der Server bremst schnelle Anfragen, ein Mensch klickt langsamer
local function open(p) wait(1) M.await(p.env, p.env.Garage.open, id, 1) return p.menu end
local function find(menu, title) for _, o in ipairs(menu.options) do if o.title:find(title, 1, true) then return o end end end
local function pick(p, menu, title) wait(1) return M.await(p.env, assert(find(menu, title), 'Menüpunkt fehlt: ' .. title).onSelect) end
local function rows() return DB.run('query', 'SELECT * FROM `ms_firejob_vehicles` ORDER BY `id`', {}) end
move(fw, 506.0, 1.0) move(fw2, 506.0, 2.0) move(civ, 506.0, 3.0)
check('leer: Hinweis und Kaufen nur für die Leitung', open(fw).options[1].title == 'Noch keine Fahrzeuge' and find(fw.menu, 'Fahrzeug kaufen') and not find(open(fw2), 'Fahrzeug kaufen'))
check('Zivil kommt nicht an die Garage', ask(civ, 'garage', 'open', id, 1) == false)
open(fw)
local shop = fw.menus.ms_firejob_shop
check('Kontostand mit Punkten', shop.options[1].title == 'Fraktionskasse: 100.000 $', shop.options[1].title)
check('zu teuer ist gesperrt', find(shop, 'Rettungshubschrauber').disabled == true and find(shop, 'LF 20').disabled == false)
pick(fw, shop, 'Kommandowagen')
check('gekauft und abgebucht', vault.fire == 65000 and #rows() == 1 and rows()[1].price == 35000 and rows()[1].plate:find('^FW%d%d%d%d%d%d$'), last(fw))
wait(1)
check('zu wenig Geld', select(2, ask(fw, 'garage', 'buy', id, 1, 'c4', 'polmav', 450000)):find('nicht genug') and vault.fire == 65000)
wait(1)
check('falscher Preis vom Client', select(2, ask(fw, 'garage', 'buy', id, 1, 'c3', 'lguard', 1)):find('geändert') and vault.fire == 65000)
check('ohne Rang kein Kauf', ask(fw2, 'garage', 'buy', id, 1, 'c1', 'firetruk', 0) == false and #rows() == 1)
wait(1)
DB.broken = 'INSERT INTO `ms_firejob_vehicles`'
ask(fw, 'garage', 'buy', id, 1, 'c3', 'lguard', 35000)
DB.broken = nil
check('Datenbankfehler: Geld zurück', vault.fire == 65000 and #rows() == 1, vault.fire)
check('Fehler steht in der Konsole', #M.errors == 1 and M.errors[1]:find('Testfehler') ~= nil)
M.errors = {}
fw2.job.gradeName = 'boss'
check('Chef-Rang nach Namen', S.Bridge.isBoss(2))
fw2.job.gradeName = nil
wait(1)
pick(fw, fw.menus.ms_firejob_shop, 'LF 20')
check('kostenloses Fahrzeug', #rows() == 2 and vault.fire == 65000, last(fw))

section('Fuhrpark: fahren und Tuning')
local list = open(fw2)
check('Rang wird angezeigt und geprüft', find(list, 'Kommandowagen').disabled == true and ask(fw2, 'garage', 'spawn', id, 1, 1) == false)
pick(fw2, list, 'LF 20')
wait(8)
local car = M.entities[fw2.ped].vehicle
local plate = rows()[2].plate
check('ausgeparkt mit festem Kennzeichen', car and M.entities[car].plate == plate, last(fw2))
M.entities[car].props = { modEngine = 3, color1 = 27, color2 = { 1, 2, 3 }, livery = 2, plate = 'HACK', model = 5, engineHealth = 1, fuelLevel = 3, modUnsinn1 = 4 }
wait(20)
local saved = json.decode(rows()[2].props)
check('Tuning gespeichert, der Rest nicht', saved.modEngine == 3 and saved.color1 == 27 and saved.color2[3] == 3 and saved.plate == nil and saved.model == nil and saved.fuelLevel == nil and saved.engineHealth == nil, rows()[2].props)
check('nicht zweimal draußen', select(2, ask(fw, 'garage', 'spawn', id, 1, 2)):find('unterwegs') ~= nil)
check('unterwegs steht in der Liste', find(open(fw), 'LF 20').disabled and find(fw.menu, 'zurückholen') ~= nil)
check('Verkauf erst nach dem Einparken', find(fw.menus.ms_firejob_unit_2, 'Verkaufen').disabled == true and ask(fw, 'garage', 'sell', id, 1, 2) == false)
check('Zurückholen nicht mit Insassen', select(2, ask(fw, 'garage', 'recall', id, 1, plate)):find('sitzt noch') ~= nil)
check('Tuning nur vom Fahrer', ask(civ, 'fleet', 'tuning', car, { modEngine = 1 }) == false)
fw2.env.ClearPedTasksImmediately(fw2.ped)
M.choose(fw2, assert((function() for _, z in pairs(fw2.zones) do if M.options(fw2, z)['Fahrzeug einparken'] then return z end end end)()), 'Fahrzeug einparken')
check('eingeparkt', M.entities[car] == nil, last(fw2))
move(fw2, 506.0, 2.0)
pick(fw2, open(fw2), 'LF 20')
wait(8)
car = M.entities[fw2.ped].vehicle
check('Tuning ist wieder dran', car and M.entities[car].props.modEngine == 3 and M.entities[car].props.color1 == 27, last(fw2))
fw2.env.ClearPedTasksImmediately(fw2.ped)
move(fw2, 506.0, 2.0)
wait(1)
pick(fw2, open(fw2), 'zurückholen')
check('zurückgeholt', M.entities[car] == nil and find(open(fw2), 'LF 20').disabled ~= true, last(fw2))

section('Fuhrpark: verwalten')
open(fw)
fw.answers.input = { "Florian 1'; DROP", 2 }
pick(fw, fw.menus.ms_firejob_unit_2, 'Name und Rang')
check('umbenannt, Rang geändert', rows()[2].label == "Florian 1'; DROP" and rows()[2].grade == 2, rows()[2].label)
wait(1)
pick(fw, fw.menus.ms_firejob_unit_1, 'Verkaufen')
check('verkauft, halber Preis zurück', #rows() == 1 and vault.fire == 65000 + 17500, vault.fire)
wait(1)
check('nicht zweimal verkaufen', ask(fw, 'garage', 'sell', id, 1, 1) == false and vault.fire == 82500)
end

if part == 10 then
section('Creator: Fahrzeuge in die Garage stellen')
local id = S.Stations.list()[1].id
local function rows() return DB.run('query', 'SELECT * FROM `ms_firejob_vehicles` ORDER BY `id`', {}) end
local function create(action, d) wait(0.3) return ask(fw, 'creator', action, d) end
local before, money = #rows(), vault.fire
check('Zivil nicht', ask(civ, 'creator', 'addUnit', { id = id, vehicle = 'c1', job = 'fire' }) == false and #rows() == before)
check('nur für Feuerwehrjobs', create('addUnit', { id = id, vehicle = 'c1', job = 'police' }) == false and #rows() == before)
local ok, plate, view = create('addUnit', { id = id, vehicle = 'c4', job = 'fire' })
local row = rows()[#rows()]
check('eingesetzt, ohne die Kasse', ok and row.plate == plate and row.model == 'polmav' and row.type == 'heli' and row.price == 0 and vault.fire == money, plate)
local seen
for _, u in ipairs(view.units) do if u.plate == plate then seen = u end end
check('steht im Fenster', seen and seen.station == id and seen.out == false and #view.vehicles == #C.Garage.vehicles)
move(fw, 506.0, 1.0)
wait(1)
M.await(fw.env, fw.env.Garage.open, id, 1)
local option
for _, o in ipairs(fw.menu.options) do if o.title == 'Rettungshubschrauber' then option = o end end
check('steht in der Garage', option ~= nil and not option.disabled)
M.await(fw.env, option.onSelect)
wait(4)
check('unterwegs lässt es sich nicht entfernen', select(2, create('deleteUnit', { unit = seen.id })) == 'Das Fahrzeug ist gerade unterwegs.' and #rows() == before + 1)
fw.env.ClearPedTasksImmediately(fw.ped)
move(fw, 506.0, 1.0)
wait(1)
check('eingeparkt', ask(fw, 'garage', 'store', id, 1) == true, last(fw))
check('verschenktes Fahrzeug bringt kein Geld', (wait(1) or ask(fw, 'garage', 'sell', id, 1, seen.id)) == true and vault.fire == money and #rows() == before, last(fw))
ok, plate = create('addUnit', { id = id, vehicle = 'c1', job = 'fire' })
check('entfernen', create('deleteUnit', { unit = rows()[#rows()].id }) == true and #rows() == before)
create('saveVehicle', { id = 'c3', model = 'lguard', label = 'ELW 1', price = 5000, grade = 0, type = 'automobile' })
wait(1)
M.await(fw.env, fw.env.Garage.open, id, 1)
local offer
for _, o in ipairs(fw.menus.ms_firejob_shop.options) do if o.title == 'ELW 1' then offer = o end end
check('neuer Preis gilt an der Garage', offer and offer.description:find('5.000 $', 1, true) and select(2, ask(fw, 'garage', 'buy', id, 1, 'c3', 'lguard', 35000)):find('geändert') ~= nil)
wait(1)
M.await(fw.env, offer.onSelect)
check('gekauft', vault.fire == money - 5000 and rows()[#rows()].label == 'ELW 1', vault.fire)
end

if part == 11 then
section('Einsatzberichte')
local function count(t) return DB.run('query', 'SELECT COUNT(*) AS n FROM `ms_firejob_' .. t .. '`', {})[1].n end
local truck = newTruck()
move(fw, 0.0, 5.0)
local fire = X.StartFire({ coords = vec(20.0, 0.0, 30.0), size = 1, max = 1, dispatch = true })
wait(5)
X.StopFire(fire)
wait(2)
check('niemand dabei: kein Bericht', count('reports') == 0)
fire = X.StartFire({ coords = vec(20.0, 0.0, 30.0), size = 2, max = 2, dispatch = true })
wait(4)
M.await(fw2.env, function() return fw2.env.FW.request('alarm', 'status', events.onAlarm[1], 'there') end)
wait(50)
give(fw, 'WEAPON_FIREEXTINGUISHER')
give(fw, 'hose_c') give(fw, 'fire_nozzle')
M.choose(fw, truck, 'C-Leitung abnehmen (Schnellangriff)')
M.await(fw.env, function() return fw.env.FW.request('water', 'pump', truck, { on = true, pressure = 8 }) end)
wait(8)
hose(fw, 90, fire)
wait(3)
check('Brand gelöscht', X.GetFire(fire) == nil)
check('Bericht mit beiden Beteiligten', count('reports') == 1 and count('report_crew') == 2, count('report_crew'))
local r = DB.run('query', 'SELECT * FROM `ms_firejob_reports`', {})[1]
check('Inhalt', r.kind == 'fire' and r.result == 'Feuer aus' and r.arrival >= 1 and r.arrival < 10 and r.ended > r.started, r.result)

-- der Server bremst schnelle Anfragen, ein Mensch klickt langsamer
local function pick(p, title) wait(1) for _, o in ipairs(p.menu.options) do if o.title:find(title, 1, true) then return M.await(p.env, o.onSelect) end end error('Menüpunkt fehlt: ' .. title) end
M.await(fw2.env, fw2.commands.einsatzberichte)
check('Liste', #fw2.menu.options == 1 and fw2.menu.options[1].description:find('Text fehlt'), fw2.menu.options[1].description)
fw2.answers.input = { "Zimmerbrand im 2. OG.\nEine Person gerettet: 'Müller' \\ ^1rot" }
local title = fw2.menu.options[1].title
pick(fw2, title)
check('Beteiligte im Bericht', #fw2.menu.options[3].metadata == 2, #fw2.menu.options[3].metadata)
pick(fw2, 'Bericht schreiben')
r = DB.run('query', 'SELECT * FROM `ms_firejob_reports`', {})[1]
check('Text gespeichert, Umbruch und Umlaut bleiben', r.text == "Zimmerbrand im 2. OG.\nEine Person gerettet: 'Müller' \\ 1rot" and r.author == 'Spieler 2', r.text)
pick(fw2, 'Bericht lesen')
check('Text wird gezeigt', said(fw2, 'Zimmerbrand'))
wait(1)
check('Zivil und Rettungsdienst nicht', ask(civ, 'reports', 'list', 0) == false and ask(medic, 'reports', 'get', 1) == false)
civ.job = { name = 'fire', grade = 0 }
S.Bridge.refresh(4)
wait(1)
check('Wer nicht dabei war, liest nur', select(2, ask(civ, 'reports', 'get', 1)).write == false and ask(civ, 'reports', 'save', 1, 'x') == false)
check('zu langer Text', ask(fw2, 'reports', 'save', 1, ('x'):rep(3000)) == false)
wait(1)
check('gleicher Text ist kein Fehler', ask(fw2, 'reports', 'save', 1, 'abc') == true and (wait(1) or ask(fw2, 'reports', 'save', 1, 'abc') == true))
check('keine Kennungen beim Client', select(2, ask(fw2, 'reports', 'get', 1)).crew[1].identifier == nil)

section('Technische Hilfe zählt, Statistik')
move(fw, 0.0, 100.0)
local crash = begin('accident', 0.0)
wait(5)
for _, i in ipairs({ 'vehicle_stabilisers', 'hydraulic_spreader', 'jaws_of_life', 'fire_medkit' }) do give(fw, i) end
fw.answers.skill = true
if fw.env.Water.held() then M.await(fw.env, function() fw.env.Water.drop() end) end
run(fw, crash)
S.Missions.stopAll()
wait(2)
check('zweiter Bericht', count('reports') == 2, count('reports'))
wait(1)
local _, stats = ask(fw, 'reports', 'stats', 30)
check('Summen', stats.calls == 2 and stats.fire == 1 and stats.tech == 1 and stats.hasArrival, stats.calls)
check('Rangliste', #stats.crew == 2 and stats.crew[1].name == 'Spieler 1' and stats.crew[1].calls == 2 and stats.crew[1].me and not stats.crew[2].me, stats.crew[1].name)
DB.run('update', 'UPDATE `ms_firejob_reports` SET `ended` = `ended` - 864000 WHERE `id` = 1', {})
wait(1)
check('Zeitraum', select(2, ask(fw, 'reports', 'stats', 7)).calls == 1)
wait(1)
M.await(fw.env, fw.commands.einsatzstatistik)
pick(fw, 'Gesamt')
check('Menü', fw.menu.title == 'Statistik: Gesamt' and fw.menu.options[1].title == '2 Einsätze', fw.menu.title)
end

if part == 12 then
section('Hydrantenkarte')
local function hydrant(x, y, model) return M.entity(3, model or 'prop_fire_hydrant_1', x, y, 30.0, 0.0, false) end
hydrant(10.0, 0.0) hydrant(60.0, 0.0) hydrant(10.5, 0.4) hydrant(400.0, 0.0) hydrant(20.0, 0.0, 'prop_bin_01a')
move(fw, 0.0, 0.0) move(fw2, 5.0, 0.0) move(civ, 400.0, 0.0)
wait(12)
M.await(fw.env, fw.commands.hydranten)
check('gefunden, doppelte und fremde nicht', said(fw, '2 Hydranten') and fw.blips and fw.blips >= 2, last(fw))
check('Zivil trägt nichts ein und sieht nichts', ask(civ, 'hydrants', 'map', true) == false and ask(civ, 'hydrants', 'found', { { model = 'prop_fire_hydrant_1', x = 400.0, y = 0.0, z = 30.0 } }) == false)
check('nur in Reichweite und nur echte Modelle', (function()
    ask(fw2, 'hydrants', 'found', { { model = 'prop_fire_hydrant_1', x = 2000.0, y = 0.0, z = 30.0 }, { model = 'quatsch', x = 5.0, y = 5.0, z = 30.0 }, 'x', { model = 'prop_fire_hydrant_1', x = 0 / 0, y = 1, z = 1 } })
    wait(1)
    return #select(2, ask(fw2, 'hydrants', 'map', true)) == 2
end)())
local before = fw.blips
move(fw2, 390.0, 0.0)
wait(8)
check('neue kommen live dazu', fw.blips - before == 3, fw.blips - before)
local _, near = ask(fw, 'hydrants', 'near', vec(50.0, 0.0, 30.0))
check('nächste zum Einsatzort', #near == 3 and near[1].distance == 10 and near[1].flow == C.Water.hydrants.prop_fire_hydrant_1, near[1] and near[1].distance)
wait(60)
local file = json.decode(S.files['data/hydrants.json'])
check('gespeichert', #file == 3 and file[1].model == 'prop_fire_hydrant_1', S.files['data/hydrants.json'])
fw.job.duty = false S.Bridge.refresh(1)
wait(8)
check('nach Dienstende weg', fw.env.Hydrants.shown() == false)
fw.job.duty = nil S.Bridge.refresh(1)
wait(1)

section('Durchsage')
local function heard(p) for i = #p.nui, 1, -1 do if p.nui[i].type == 'announce' then return p.nui[i] end end return {} end
local function clips(p) return table.concat(heard(p).clips or {}, ',') end
local function alarm(o) fw.nui, fw2.nui = {}, {} o.coords = o.coords or vec(500.0, 0.0, 30.0) X.TriggerAlarm(o) wait(1) end
move(fw, 500.0, 0.0) move(fw2, 1500.0, 0.0) move(civ, 505.0, 0.0)
M.await(fw2.env, function() return fw2.env.FW.request('alarm', 'group', 'A') end)
give(fw2, 'fire_pager')
wait(1)
alarm({ title = 'Verkehrsunfall, Person eingeklemmt', prio = 1, group = 'A' })
check('Gong, Löschzug, Stichwort, Priorität', heard(fw).sound == 'gong' and clips(fw) == 'zug_a,unfall,prio' and not heard(fw).radio, clips(fw))
check('Zivil in der Wache hört mit', clips(civ) == 'zug_a,unfall,prio')
check('Melder spricht mit Funkklang', heard(fw2).sound == 'pager' and heard(fw2).radio == true and clips(fw2) == 'zug_a,unfall,prio', clips(fw2))
alarm({ title = 'Eigenes Stichwort', prio = 2, group = 'all' })
check('unbekanntes Stichwort: nur der erste Teil', heard(fw).sound == 'gong_all' and clips(fw) == 'vollalarm', clips(fw))
C.Announcement.enabled = false
alarm({ title = 'Gefahrgut', prio = 1, group = 'A' })
check('abschaltbar, der Gong bleibt', heard(fw).sound == 'gong' and heard(fw).clips == nil)
C.Announcement.enabled = true
local missing = {}
local function file(name) local f = name and io.open(M.path .. '/web/voice/' .. name .. '.ogg') if f then f:close() elseif name then missing[#missing + 1] = name end end
for _, name in pairs(C.Announcement.keywords) do file(name) end
for _, name in pairs(C.Announcement.groups) do file(name) end
file(C.Announcement.otherGroup) file(C.Announcement.urgent)
check('alle Sprachdateien vorhanden', #missing == 0, table.concat(missing, ', '))
for _, preset in ipairs(C.Alarm.presets) do check('Ansage für ' .. tostring(preset.title or preset), C.Announcement.keywords[preset.title or preset] ~= nil) end
for _, kind in ipairs(S.Missions.types()) do check('Ansage für ' .. kind, C.Announcement.keywords[kind] ~= nil) end
end

if part == 13 then
section('Creator: Prop in der Umgebung')
for _, n in ipairs(C.Creator.npcs) do M.peds[M.joaat(n.model)] = true end
M.peds[M.joaat('u_m_y_baygor')] = true
local wall = vec(0, 1, 0)
local function station() return S.Stations.list()[1] end
local id = station().id
local function targetOf(p, label) for e in pairs(p.targets) do if M.options(p, e)[label] then return e end end end
local function zone(p, label) for _, z in pairs(p.zones) do if M.options(p, z)[label] then return z end end end
move(fw, 495.0, 0.0) move(fw2, 500.0, 3.0) move(civ, 500.0, -3.0)
wait(1)
panel()

local cabinet = M.entity(3, 'prop_cabinet_01', 497.0, 2.0, 30.5, 45.0, false)
fw.aim = { at = vec(497.0, 1.6, 30.9), normal = wall, entity = cabinet }
local r = place({ type = 'world', id = id, kind = 'lockers' }, function()
    check('Fenster zu beim Zielen', fw.focus == false and message().visible == false)
    check('Prop wird umrandet und benannt', M.entities[cabinet].outline == true and fw.textui:find('prop_cabinet_01', 1, true) and fw.textui:find('durchschalten', 1, true), fw.textui)
end, 38)
local p = station().lockers[1]
check('Spind hängt am Prop, mit Größe', p and p.look.kind == 'world' and p.look.model == 'prop_cabinet_01' and p.x == 497.0 and p.y == 2.0 and p.z == 30.5 and p.look.r == 0.87, p and p.look.r)
check('Fenster zeigt den neuen Stand', r.ok and #r.data.stations[1].lockers == 1 and fw.focus == true)
check('Umrandung und Hinweis wieder weg', M.entities[cabinet].outline == false and fw.textui == nil)
wait(1)
local z = zone(fw2, 'Spind öffnen')
check('Spind geht dort auf', z ~= nil and zone(civ, 'Spind öffnen') == nil)
move(fw2, 497.0, -2.5)
check('Server rechnet die Größe mit', ask(fw2, 'locker', 'suit', id, 1, true) == true)
move(fw2, 497.0, -5.0) wait(0.3)
check('aber nicht mehr', ask(fw2, 'locker', 'suit', id, 1, false) == false)
move(fw2, 500.0, 3.0)

check('Abbrechen ändert nichts', place({ type = 'world', id = id, kind = 'lockers' }, 177) == false and #station().lockers == 1 and fw.focus == true)

section('Creator: mit den Pfeiltasten durchschalten')
local near, far1 = M.entity(3, 'prop_bench_01a', 495.0, 1.0, 30.5, 0.0, false), M.entity(3, 'prop_table_04', 495.0, 14.0, 30.5, 0.0, false)
local held = M.entity(3, 'prop_laptop_01a', 495.0, 0.5, 30.5, 0.0, false)
M.entities[held].attached = { to = fw.ped }
M.entity(3, 'prop_weit_weg', 495.0, 40.0, 30.5, 0.0, false)
fw.aim = { at = vec(498.0, 0.0, 30.0) }
place({ type = 'world', id = id, kind = 'lockers' }, 175, function() check('das nächste zuerst', M.entities[near].outline == true, fw.textui) end, 175,
    function() check('weiter', M.entities[cabinet].outline == true and M.entities[near].outline == false, fw.textui) end, 174, 174,
    function() check('rückwärts herum bis zum letzten in Reichweite', M.entities[far1].outline == true, fw.textui) end, 38)
check('per Pfeiltaste genommen', station().lockers[2] and station().lockers[2].look.model == 'prop_table_04')

section('Creator: Punkte')
place({ type = 'point', id = id, kind = 'lockers', slot = 2 }, 38)
check('Boden: normaler Punkt auf Hüfthöhe', station().lockers[2].look == nil and station().lockers[2].z == 31.0 and station().lockers[2].x == 498.0)
fw.aim = { at = vec(498.0, 5.0, 31.4), normal = wall }
place({ type = 'point', id = id, kind = 'lockers', slot = 2 }, 38)
check('Wand: Punkt genau dort, ohne Kreis', station().lockers[2].z == 31.4 and station().lockers[2].look.kind == 'world')

section('Creator: NPCs')
local function npc(more, ...)
    local body = { type = 'npc', id = id, kind = 'alarms', models = { 's_m_y_fireman_01', 'gibtsnicht', 's_m_m_doctor_01' }, index = 1 }
    for k, v in pairs(more) do body[k] = v end
    return place(body, ...)
end
fw.aim = { at = vec(503.0, 4.0, 30.0) }
npc({ heading = 0 }, 14, 14, 14, 38)
p = station().alarms[1]
check('NPC gespeichert', p and p.look.kind == 'npc' and p.look.model == 's_m_y_fireman_01' and p.look.scenario == 'WORLD_HUMAN_CLIPBOARD' and p.z == 31.0 and p.x == 503.0)
check('mit dem Mausrad gedreht', p.h == 30.0, p.h)
wait(3)
local ped = targetOf(fw2, 'Alarm auslösen')
check('NPC steht bei anderen und ist das Terminal', ped and M.entities[ped].model == M.joaat('s_m_y_fireman_01') and M.entities[ped].scenario == 'WORLD_HUMAN_CLIPBOARD' and M.entities[ped].frozen and not M.entities[ped].net)
check('Zivil sieht den NPC, aber keine Option', targetOf(civ, 'Alarm auslösen') == nil and (function() for _, e in pairs(M.entities) do if e.owner == 4 and e.scenario then return true end end end)() == true)
check('weit weg gibt es ihn nicht', (function() for _, e in pairs(M.entities) do if e.owner == 5 and e.scenario then return false end end return true end)())
move(fw2, 700.0, 0.0) wait(3)
check('verschwindet mit Abstand', targetOf(fw2, 'Alarm auslösen') == nil and M.entities[ped] == nil)
move(fw2, 500.0, 3.0) wait(3)
check('kommt wieder', targetOf(fw2, 'Alarm auslösen') ~= nil)
npc({ slot = 1, scenario = '' }, 175, function() check('Blättern überspringt, was es nicht gibt', fw.textui:find('s_m_m_doctor_01', 1, true) and fw.textui:find('(3/3)', 1, true), fw.textui) end, 47)
p = station().alarms[1]
check('anderes Modell auf meiner Position', #station().alarms == 1 and p.look.model == 's_m_m_doctor_01' and p.x == 495.0 and p.look.scenario == nil)

local street = M.entity(1, 'u_m_y_baygor', 510.0, 5.0, 31.0, 0.0, false)
fw.aim = { at = vec(510.0, 5.0, 31.2), normal = wall, entity = street }
move(fw, 505.0, 0.0)
place({ type = 'world', id = id, kind = 'garages' }, 47, function() fw.aim = { at = vec(511.0, 6.0, 30.0) } end, 38)
p = station().garages[2]
check('NPC aus der Umgebung kopiert', p and p.look.kind == 'npc' and p.look.model == 'u_m_y_baygor' and p.x == 511.0, last(fw))
fw.aim = { at = vec(500.0, -3.0, 31.2), normal = wall, entity = civ.ped }
place({ type = 'world', id = id, kind = 'garages' }, 47, 38, 177)
check('Spieler lassen sich nicht auswählen', #station().garages == 2)

section('Creator: Props und Deko')
fw.aim = { at = vec(501.0, 1.0, 30.0) }
check('unbekanntes Modell', place({ type = 'object', id = id, kind = 'decor', models = { 'gibtsnicht' } }) == false and #station().decor == 0 and said(fw, 'Das Modell gibtsnicht gibt es'))
fw.keys[172] = 20
place({ type = 'object', id = id, kind = 'decor', models = { 'prop_table_03' } }, function() M.run(1500, 50) end, 38)
p = station().decor[1]
check('Deko mit Höhe', p and p.look.kind == 'object' and p.z == 31.5, p and p.z)
wait(3)
local desk
for e, x in pairs(M.entities) do if x.owner == 2 and x.type == 3 and x.model == M.joaat('prop_table_03') then desk = e end end
check('Prop steht richtig, ohne Option', desk and math.abs(M.entities[desk].coords.z - 31.0) < 0.01 and fw2.targets[desk] == nil, desk and M.entities[desk].coords.z)
move(fw, 495.0, 0.0)
fw.aim = { at = vec(497.0, 1.6, 30.9), normal = wall, entity = cabinet }
place({ type = 'world', id = id, kind = 'decor' }, 38, function() fw.aim = { at = vec(499.0, 1.0, 30.0) } end, 38)
check('Deko: vorhandenes Prop wird kopiert', station().decor[2] and station().decor[2].look.kind == 'object' and station().decor[2].look.model == 'prop_cabinet_01' and station().decor[2].x == 499.0)
fw.aim = { at = vec(502.0, 2.0, 30.0) }
place({ type = 'object', id = id, kind = 'lockers', models = { 'prop_ohne_kollision' } }, 38)
wait(4)
local function zoneAt(p, x) for _, v in pairs(p.zones) do if v.coords.x == x then return v end end end
check('Prop ohne Kollision bekommt eine Zone', zoneAt(fw2, 502.0) ~= nil and M.options(fw2, zoneAt(fw2, 502.0))['Spind öffnen'] ~= nil)
move(fw2, 700.0, 0.0) wait(3)
check('Zone geht mit dem Prop weg', zoneAt(fw2, 502.0) == nil)
move(fw2, 500.0, 3.0)

fw.aim = { at = vec(520.0, 0.0, 30.0) }
place({ type = 'point', id = id, kind = 'spawnPoints' }, 38)
check('Ausparkpunkt mit Fahrzeug-Vorschau', #station().spawnPoints == 2 and station().spawnPoints[2].x == 520.0 and station().spawnPoints[2].look == nil)
local ghosts = 0
for _, e in pairs(M.entities) do if e.owner == 1 and e.type == 2 then ghosts = ghosts + 1 end end
check('Vorschau ist weg', ghosts == 0, ghosts)

section('Creator: Brandmeldeanlage')
fw.aim = { at = vec(497.0, 1.6, 30.9), normal = wall, entity = cabinet }
r = place({ type = 'world', bma = { label = 'Rathaus', radius = 25 } }, 47, 38)
local bma = json.decode(S.files['data/stations.json']).bma[1]
check('Bedienfeld am Prop', bma and bma.x == 497.0 and bma.r == 0.87 and r.id == bma.id)
wait(2)
check('auslesen geht dort', zone(fw2, 'Brandmeldeanlage auslesen') and zone(fw2, 'Brandmeldeanlage auslesen').radius == 0.87)
fw.aim = { at = vec(498.0, 5.0, 31.4), normal = wall }
place({ type = 'point', bma = { id = bma.id, label = 'Rathaus', radius = 30 } }, 38)
bma = json.decode(S.files['data/stations.json']).bma
check('an die Wand versetzt', #bma == 1 and bma[1].z == 31.4 and bma[1].radius == 30 and bma[1].r == nil)

section('Creator: Prüfung am Server')
local missing = nui('creatorModels', { npc = { 's_m_y_fireman_01', 'prop_table_03' }, object = { 'gibtsnicht', 'prop_table_03', 's_m_y_fireman_01' } })
check('Auswahl zeigt nur, was es gibt', #missing == 3, json.encode(missing))
local function set(kind, look, index) wait(0.3) return ask(fw, 'creator', 'setPoint', { id = id, kind = kind, index = index, coords = { x = 500.0, y = 1.0, z = 31.0 }, look = look }) end
check('Zivil nicht', ask(civ, 'creator', 'setPoint', { id = id, kind = 'lockers', coords = { x = 1, y = 1, z = 31 }, look = { kind = 'npc', model = 's_m_y_cop_01' } }) == false)
check('Deko braucht ein Modell', set('decor', nil) == false and set('decor', { kind = 'npc', model = '<x>' }) == false and set('decor', { kind = 'world' }) == false)
check('unbekannte Haltung fällt weg', set('decor', { kind = 'npc', model = 's_m_y_cop_01', scenario = 'BOESE', extra = 1 }) == true and station().decor[3].look.scenario == nil and station().decor[3].look.extra == nil)
check('Größe ist begrenzt', set('lockers', { kind = 'world', model = 'x', r = 900 }) == true and station().lockers[#station().lockers].look.r == 3.0)
check('fehlendes Modell: Punkt bleibt benutzbar', set('lockers', { kind = 'object', model = 'gibtsnicht' }) == true and (wait(3) or zoneAt(fw2, 500.0) ~= nil))
local text = S.files['data/stations.json']
check('gespeichert und wieder lesbar', json.decode(text).stations[1].alarms[1].look.model == 's_m_m_doctor_01' and #json.decode(text).stations[1].decor == 3)
M.await(fw.env, function() fw.env.fire('', 'onResourceStop', 'ms_firejob') end)
local left = 0
for _, e in pairs(M.entities) do if e.owner == 1 then left = left + 1 end end
check('Client räumt alles ab und gibt den Fokus zurück', left == 0 and fw.focus == false, left)
end

if part == 8 then
section('Überwachungstafel')
local truck = newTruck()
local function board(p) for i = #p.nui, 1, -1 do if p.nui[i].type == 'board' then return p.nui[i].rows end end end
local function pick(p, title) for _, o in ipairs(p.menu.options) do if o.title == title then return M.await(p.env, o.onSelect) end end error('Menüpunkt fehlt: ' .. title .. ' in ' .. p.menu.id) end
local function sounds(p, name) for _, x in ipairs(p.nui) do if x.name == name and (x.type == 'sound' or x.volume > 0) then return true end end return false end
local function volume(p, name) for i = #p.nui, 1, -1 do if p.nui[i].type == 'loop' and p.nui[i].name == name then return p.nui[i].volume end end return 0 end
-- wer arbeitet, bewegt sich
local function busy(p, seconds, x, y) for i = 1, seconds do move(p, x + i % 2, y) wait(1) end end

check('Zivil sieht die Tafel nicht', M.options(civ, truck)['Atemschutzüberwachung'] == nil)
check('Zivil kommt auch am Server nicht vorbei', ask(civ, 'monitor', 'open', truck) == false)
move(fw, 300.0, 10.0)
check('ohne Tafel und ohne Fahrzeug nichts', select(2, ask(fw, 'monitor', 'open', truck)):find('Überwachungstafel') ~= nil)
move(fw, 0.0, 5.0)
move(fw2, 100.0, 0.0)
give(fw2, 'scba', 1, { bar = 200 })
use(fw2, 'scba')
busy(fw2, 8, 100.0, 0.0)
M.choose(fw, truck, 'Atemschutzüberwachung')
wait(1)
local rows = board(fw)
check('Gerät auf der Tafel', rows and #rows == 1 and rows[1].name == 'Spieler 2' and rows[1].bar < 200 and rows[1].bar > 190 and rows[1].state == 'ok', rows and rows[1] and rows[1].state)
check('Restzeit plausibel', rows[1].left >= 5 and rows[1].left <= 10, rows[1].left)
pick(fw, 'Spieler 2')
pick(fw, 'Angriffstrupp')
busy(fw2, 2, 100.0, 0.0)
check('Trupp eingetragen', board(fw)[1].team == 'Angriffstrupp' and said(fw2, 'Angriffstrupp'))
check('nur Trupps aus der Config', ask(fw, 'monitor', 'team', 2, 'Quatsch') == false)
wait(1)     -- der Server bremst schnelle Anfragen
pick(fw, 'Spieler 2')
pick(fw, 'Angriffstrupp')
busy(fw2, 2, 100.0, 0.0)
check('Trupp ausgetragen', board(fw)[1].team == nil)
pick(fw, 'Spieler 2')
pick(fw, 'Angriffstrupp')
pick(fw, 'Alle zurückziehen')
wait(1)
check('Rückzug kommt mit Ton an', said(fw2, 'Sofort zurückziehen') and sounds(fw2, 'withdraw'), last(fw2))
check('ohne offene Tafel kein Rückzug', ask(medic, 'monitor', 'withdraw', 2) == false and ask(civ, 'monitor', 'withdraw', 'all') == false)
busy(fw2, 2, 800.0, 0.0)
check('außer Reichweite: kein Funk', board(fw)[1].state == 'lost', board(fw)[1].state)
check('ohne Funk kein Befehl', ask(fw, 'monitor', 'withdraw', 2) == false)
busy(fw2, 2, 100.0, 0.0)
check('Funk wieder da', board(fw)[1].state == 'ok')
move(fw, 60.0, 5.0)
busy(fw2, 2, 100.0, 0.0)
check('Tafel am Fahrzeug bleibt dort', board(fw) == nil and said(fw, 'Verbindung zur Überwachungstafel'))
give(fw, 'scba_board')
use(fw, 'scba_board')
busy(fw2, 2, 100.0, 0.0)
check('mit Item überall', board(fw) and #board(fw) == 1)

section('Totmannwarner')
busy(fw2, 45, 100.0, 0.0)
check('wer sich bewegt, löst nichts aus', board(fw)[1].state == 'ok')
wait(32)
check('Voralarm', board(fw)[1].state == 'pre' and volume(fw2, 'prealarm') > 0 and fw2.textui:find('[J]', 1, true) ~= nil, board(fw)[1].state)
check('noch kein Alarm für andere', not said(fw, 'Keine Bewegung'))
move(fw2, 103.0, 0.0)
wait(2)
check('Bewegung beendet den Voralarm', board(fw)[1].state == 'ok' and volume(fw2, 'prealarm') == 0)
wait(32)
M.await(fw2.env, fw2.binds.ms_firejob_pass.onPressed)
wait(2)
check('Taste beendet den Voralarm', board(fw)[1].state == 'ok')
move(civ, 110.0, 0.0)
move(medic, 1000.0, 0.0)
S.Entity(fw2.ped)
wait(45)
check('Alarm', board(fw)[1].state == 'alarm' and events.onMayday and events.onMayday[1] == 2, board(fw)[1].state)
check('Einsatzleitung bekommt Mayday mit Ort', said(fw, 'Keine Bewegung') and said(fw, 'Angriffstrupp') and sounds(fw, 'mayday'), last(fw))
check('auch Zivilisten hören es in der Nähe', volume(civ, 'pass') > 0.4 and #civ.notes == 0, volume(civ, 'pass'))
check('weit weg hört man nichts', volume(medic, 'pass') == 0)
move(fw2, 108.0, 0.0)
wait(3)
check('Bewegung allein stellt den Alarm nicht ab', board(fw)[1].state == 'alarm')
check('Zivil kann ihn nicht abstellen', M.options(civ, fw2.ped)['Totmannwarner abstellen'] == nil and ask(civ, 'monitor', 'reset', 2) == false)
M.await(fw2.env, fw2.binds.ms_firejob_pass.onPressed)
wait(2)
check('selbst quittiert', board(fw)[1].state == 'ok' and volume(civ, 'pass') == 0 and said(fw, 'ist wohlauf'))

-- bewusstlos
M.entities[fw2.ped].health = 0
wait(45)
check('Alarm bei Bewusstlosen', board(fw)[1].state == 'alarm')
M.await(fw2.env, fw2.binds.ms_firejob_pass.onPressed)
wait(1)
check('Bewusstlose können nicht quittieren', board(fw)[1].state == 'alarm')
check('nicht aus der Ferne', ask(fw, 'monitor', 'reset', 2) == false)
move(fw, 109.0, 0.0)
wait(2)
M.choose(fw, fw2.ped, 'Totmannwarner abstellen')
wait(60)
check('gefunden, bleibt still', board(fw)[1].state == 'ok', board(fw)[1].state)
M.entities[fw2.ped].health = 200
move(fw2, 112.0, 0.0)
wait(45)
check('danach wieder scharf', board(fw)[1].state == 'alarm')
M.await(fw2.env, fw2.binds.ms_firejob_pass.onPressed)

section('Mayday, Arbeit im Stehen, Abmelden')
wait(1)
M.await(fw2.env, fw2.commands.mayday)
wait(2)
check('Notfallknopf', board(fw)[1].state == 'alarm' and said(fw, 'Notfallknopf'))
M.await(civ.env, civ.commands.mayday)
check('ohne Gerät kein Mayday', said(civ, 'kein Atemschutzgerät'))
use(fw2, 'scba')
wait(2)
check('abgelegt: Alarm und Zeile weg', #board(fw) == 0 and volume(civ, 'pass') == 0)
move(fw2, 0.0, 5.0)
use(fw2, 'scba')
wait(8)
give(fw2, 'hose_c') give(fw2, 'fire_nozzle')
M.choose(fw2, truck, 'C-Leitung abnehmen (Schnellangriff)')
fw2.keys[24] = true
wait(60)
check('Löschen im Stehen ist kein Notfall', board(fw)[1].state == 'ok', board(fw)[1].state)
fw2.keys[24] = nil
wait(45)
check('danach schon', board(fw)[1].state == 'alarm')
M.leave(2)
wait(3)
check('Verbindungsabbruch räumt auf', #board(fw) == 0 and volume(fw, 'pass') == 0 and said(fw, 'Funkkontakt verloren'), last(fw))
pick(fw, 'Tafel ausblenden')
wait(1)
check('Tafel ausgeblendet', board(fw) == nil)
end
if part == 14 then
section('Atemschutzflasche')
local function wear(p, list) M.entities[p.ped].wear = list end
local function tank() return fw2.env.Attach.get(1, 'scba') end
wear(fw, { [11] = 5, [8] = 15 })
give(fw, 'scba', 1, { bar = 300 }) use(fw, 'scba')
wait(8)
local t = tank()
check('auf normaler Kleidung hängt das Gerät am Rücken', X.GetAir(1) ~= nil and t ~= nil, last(fw))
-- Drehreihenfolge wie in GTA: 2 = Y, dann X, dann Z. x des Knochens zeigt die Wirbelsäule hinauf.
check('aufrecht: richtige Drehreihenfolge', M.entities[t].attached.order == 2 and C.Carry.scba.rot.x == 180.0 and C.Carry.scba.rot.y == 90.0)
wear(fw, { [11] = 314, [8] = 151 })
wait(2)
check('Kleidung mit Flasche: kein zweites Gerät', tank() == nil and X.GetAir(1) ~= nil)
wear(fw, { [11] = 60, [8] = 151 })
wait(2)
check('auch mit anderer Jacke', tank() == nil)
wear(fw, { [11] = 60, [8] = 15 })
wait(2)
check('umgezogen: Gerät ist wieder da', tank() ~= nil)
M.entities[fw.ped].model = M.joaat('s_m_y_fireman_01')
wait(2)
check('Feuerwehr-Ped hat seine eigene', tank() == nil)
M.entities[fw.ped].model = M.joaat('mp_m_freemode_01')
C.Outfits.turnout.male.components[8] = nil
fw2.env.Config.Outfits.turnout.male.components[8] = nil
wear(fw, { [11] = 314, [8] = 15 })
wait(2)
check('eigene Einsatzkleidung mit bottle = true', tank() == nil)
fw2.env.Config.Outfits.turnout.bottle = false
wait(2)
check('bottle = false: Gerät hängt wieder', tank() ~= nil)
use(fw, 'scba')
wait(2)
check('abgelegt', tank() == nil)

section('Meldung bei jedem Brand')
local alarms = {}
S.AddEventHandler('ms_firejob:onAlarm', function(_, call) alarms[#alarms + 1] = call end)
local function fresh() alarms = {} end
local function lastAlarm() return alarms[#alarms] end
move(fw, 0.0, 0.0) move(fw2, 3.0, 0.0) move(civ, 1500.0, 0.0)
S.commands.feuer.run(1, { aktion = 'start' })
wait(4)
check('/feuer start alarmiert', #alarms == 1 and said(fw2, 'Gemeldet: Feststoffbrand'), last(fw2))
X.StopAllFires()
wait(1)
fresh()
local function boom(p, kind, x, z) S.source = p.source S.fire(nil, 'explosionEvent', tostring(p.source), { explosionType = kind, posX = x, posY = 0.0, posZ = z or 30.8 }) S.source = nil end
boom(civ, 7, 1505.0)
wait(5)
check('explodiertes Auto brennt und alarmiert', #alarms == 1 and lastAlarm().title == 'Fahrzeugbrand' and math.abs(lastAlarm().z - 30.0) < 0.01 and X.IsFireNear(vec(1505.0, 0.0, 30.0), 2.0) ~= nil, #alarms)
local clips = {}
for _, x in ipairs(fw.nui) do if x.type == 'announce' then clips = x.clips end end
boom(civ, 7, 1510.0)
wait(6)
check('dieselbe Stelle nur einmal', #alarms == 1 and #X.GetFires() == 1, #alarms)
boom(civ, 7, 1540.0, 80.0)
wait(6)
check('in der Luft explodiert: kein Brand', #X.GetFires() == 1)
boom(civ, 18, 1560.0)
boom(civ, 7, 2500.0)
wait(6)
check('Schüsse und weit entfernte Explosionen zählen nicht', #X.GetFires() == 1)
X.StopAllFires()
wait(1)
fresh()
local function sit(p, vehicle, seat) M.entities[p.ped].vehicle, M.entities[p.ped].seat, M.entities[vehicle].seats[seat] = vehicle, seat, p.ped end
local car = M.entity(2, 'asea', 1600.0, 0.0, 30.6, 0.0, true)
sit(civ, car, -1)
wait(3)
M.entities[car].engine, M.entities[car].speed = -200.0, 20.0
wait(4)
check('fährt noch: abwarten', #alarms == 0)
M.entities[car].speed = 0.0
civ.env.ClearPedTasksImmediately(civ.ped)
wait(7)
check('brennendes Auto alarmiert, auch nach dem Aussteigen', #alarms == 1 and lastAlarm().title == 'Fahrzeugbrand' and lastAlarm().x == 1600.0, #alarms)
X.StopAllFires()
M.entities[car].engine = nil
for _, p in ipairs({ fw, fw2 }) do p.job.duty = false S.Bridge.refresh(p.source) end
wait(60)
fresh()
boom(civ, 7, 1505.0)
wait(6)
check('ohne Feuerwehr im Dienst brennt nichts weiter', #X.GetFires() == 0 and #alarms == 0)
for _, p in ipairs({ fw, fw2 }) do p.job.duty = nil S.Bridge.refresh(p.source) end
S.exported.RegisterBMA({ label = 'Bank', coords = vec(700.0, 0.0, 30.0), radius = 25.0 })
X.StartFire({ coords = vec(702.0, 0.0, 30.0), size = 1, max = 1 })
wait(22)
check('Brandmeldeanlage meldet', #alarms == 1 and lastAlarm().title == 'BMA-Alarm: Bank', #alarms)
X.StopAllFires()
wait(2)
X.StartFire({ coords = vec(705.0, 0.0, 30.0), size = 1, max = 1, label = 'Tresorraum' })
wait(22)
check('Anlage nicht zurückgestellt: neuer Brand kommt trotzdem an', #alarms == 2 and lastAlarm().title == 'Tresorraum', #alarms)
X.StopAllFires()
X.RemoveBMA(1)

section('Meldung bei jedem Unfall')
C.Crash.chance = 0
local function hit(vehicle, from, to, damage)
    local e = M.entities[vehicle]
    e.speed, e.body = from / 3.6, 1000.0
    M.run(400, 50)
    e.speed, e.body = to / 3.6, 1000.0 - damage
    M.run(1500, 50)
    e.speed = 0.0
end
fresh()
sit(civ, car, -1) sit(medic, car, 0)
wait(1)
hit(car, 45, 0, 300)
wait(7)
check('kleiner Rempler: keine Meldung', #alarms == 0)
local before = #dispatched
hit(car, 70, 0, 300)
wait(7)
check('Unfall ohne Eingeklemmte wird gemeldet', #alarms == 1 and lastAlarm().title == 'Verkehrsunfall' and lastAlarm().prio == 2 and not X.IsTrapped(4), #alarms)
check('Feuerwehr sieht es, Rettungsdienst über das Tablet', said(fw, 'Schwerer Aufprall') and dispatched[#dispatched].job == 'ambulance' and #dispatched == before + 2, last(fw))
check('Unfallfahrer bekommt Bescheid', said(civ, 'der Leitstelle gemeldet'), last(civ))
hit(car, 70, 0, 300)
wait(7)
check('dieselbe Person meldet nicht gleich wieder', #alarms == 1)
sit(far, M.entity(2, 'asea', 1620.0, 0.0, 30.6, 0.0, true), -1)
M.run(1000, 50)
hit(M.entities[far.ped].vehicle, 80, 0, 300)
wait(7)
check('zweites Auto an derselben Stelle ist derselbe Einsatz', #alarms == 1)
wait(C.Crash.report.minutes * 60 + 65)
M.await(fw.env, fw.commands.einsatz)
local open = 0
for _, o in ipairs(fw.menu.options) do if o.title == 'Verkehrsunfall' then open = open + 1 end end
check('schließt sich, wenn niemand ausrückt', open == 0)
fresh()
local bike = M.entity(2, 'bike', 1800.0, 0.0, 30.6, 0.0, true)
M.entities[bike].kind, M.entities[bike].class = 'bike', 8
move(far, 1800.0, 0.0)
civ.env.ClearPedTasksImmediately(civ.ped) far.env.ClearPedTasksImmediately(far.ped)
sit(far, bike, -1)
M.run(1000, 50)
M.entities[bike].speed = 100 / 3.6
M.run(400, 50)
M.entities[bike].speed, M.entities[bike].hit = 0.0, true
far.env.ClearPedTasksImmediately(far.ped)
wait(8)
check('vom Motorrad geschleudert', #alarms == 1 and lastAlarm().title == 'Verkehrsunfall', #alarms)
fresh()
C.Crash.chance = 1
S.source = nil
wait(1)
sit(medic, car, -1)
M.entities[car].coords = vec(2200.0, 0.0, 30.6)
wait(200)
hit(car, 150, 0, 300)
wait(8)
check('klemmt jemand fest, kommt nur diese Meldung', X.IsTrapped(3) and #alarms == 1 and lastAlarm().title == 'Verkehrsunfall, Person eingeklemmt', lastAlarm() and lastAlarm().title)
X.FreeTrapped(3)
medic.env.ClearPedTasksImmediately(medic.ped)
check('Schummeln: fremdes Auto', (function() fresh() medic.env.TriggerServerEvent('ms_firejob:crash', bike, 200, 200) wait(8) return #alarms == 0 end)())

section('Creator: Fahrzeuge')
local id = S.Stations.list()[1].id
local function station() return S.Stations.list()[1] end
move(fw, 495.0, 0.0) move(fw2, 500.0, 3.0)
wait(1)
panel()
check('Liste aus der config.lua', #message().data.vehicles == #C.Garage.vehicles and message().data.vehicles[1].id == 'c1' and message().data.units == nil and message().jobs[1] == 'fire')
local cars = nui('creatorVehicles')
check('Auswahl kennt alle Fahrzeuge vom Server, Einsatzfahrzeuge zuerst', #cars == 6 and cars[1].group == 'Einsatzfahrzeuge' and cars[1].model == 'ambulance' and cars[1].label == 'Ambulance' and cars[5].group == 'Alle Fahrzeuge' and cars[2].label == nil, json.encode(cars))
local r = send('saveVehicle', { model = 'gibtsnicht', label = 'X', price = 0, grade = 0 })
check('unbekanntes Modell', r.ok == false and r.error:find('gibtsnicht') ~= nil and S.files['data/stations.json']:find('vehicles') == nil, r.error)
r = send('saveVehicle', { model = 'Eigenes_HLF', label = 'HLF 20/16', price = 90000, grade = 2, livery = 3, truck = { water = 3000, foam = 150 } })
local new = S.Stations.vehicle(r.id)
check('eigenes Löschfahrzeug aufgenommen', r.ok and #r.data.vehicles == #C.Garage.vehicles + 1 and new.model == 'eigenes_hlf' and new.type == 'automobile' and new.livery == 3 and new.truck.water == 3000 and new.truck.y == -0.5, r.error)
local saved = json.decode(S.files['data/stations.json'])
check('gespeichert', #saved.vehicles == 5 and saved.vehicles[5].label == 'HLF 20/16')
r = send('saveVehicle', { model = 'polmav', label = 'Christoph 1', price = 0, grade = 0, type = 'automobile' })
check('Art kommt vom Modell', S.Stations.vehicle(r.id).type == 'heli')
check('löschen', send('deleteVehicle', { id = r.id }).ok and S.Stations.vehicle(r.id) == nil and #S.Stations.vehicles() == 5)
check('ändern', send('saveVehicle', { id = new.id, model = 'eigenes_hlf', label = 'HLF 1', price = 0, grade = 0, truck = { water = 3000, foam = 150 } }).ok and S.Stations.vehicle(new.id).label == 'HLF 1' and #S.Stations.vehicles() == 5)
wait(0.3)
check('Server nimmt keinen Unsinn', ask(fw, 'creator', 'saveVehicle', { model = '<b>', label = 'x' }) == false and (wait(0.3) or ask(fw, 'creator', 'saveVehicle', { model = 'asea', label = '' })) == false)
wait(0.3)
ask(fw, 'creator', 'saveVehicle', { id = 'c2', model = 'ambulance', label = 'RTW', price = 1e30, grade = -5, type = 'ufo', truck = { water = 1e9, foam = 'x', y = 400 } })
local odd = S.Stations.vehicle('c2')
check('Werte sind begrenzt', odd.price == 0 and odd.grade == 0 and odd.type == 'automobile' and odd.truck.water == 2000 and odd.truck.foam == 0 and odd.truck.y == -4.3)
check('Zivil nicht', ask(civ, 'creator', 'deleteVehicle', { id = 'c1' }) == false and S.Stations.vehicle('c1') ~= nil)
check('ohne Datenbank kein Einsetzen', send('addUnit', { id = id, vehicle = 'c1', job = 'fire' }).ok == false)

section('Creator: Garage einrichten')
while #station().garages > 0 do send('deletePoint', { id = id, kind = 'garages', index = 1 }) end
while #station().spawnPoints > 0 do send('deletePoint', { id = id, kind = 'spawnPoints', index = 1 }) end
fw.aim = { at = vec(506.0, 0.0, 30.0) }
r = place({ type = 'point', id = id, kind = 'garages', spawns = true }, 38, function() fw.aim = { at = vec(530.0, 0.0, 30.0) } M.run(600, 50) end, 38,
    function() fw.aim = { at = vec(515.0, 0.0, 30.0) } M.run(600, 50) check('sagt, was dran ist', fw.textui and fw.textui:find('2. Ausparkpunkt', 1, true), fw.textui) end, 38, function() M.run(600, 50) end, 177)
check('Garage und zwei Ausparkpunkte in einem Zug', r and r.ok and #station().garages == 1 and #station().spawnPoints == 2 and station().spawnPoints[2].x == 515.0, #station().spawnPoints)
r = place({ id = id, kind = 'garages', spawns = true }, function() fw.aim = { at = vec(545.0, 0.0, 30.0) } M.run(600, 50) end, 38, function() M.run(600, 50) end, 177)
check('weitere Ausparkpunkte', r and r.ok and #station().spawnPoints == 3 and #station().garages == 1)
check('sofort abgebrochen ändert nichts', place({ id = id, kind = 'garages', spawns = true }, function() M.run(600, 50) end, 177) == false and #station().spawnPoints == 3)
fw.aim = { at = vec(508.0, 8.0, 30.0) }
r = place({ type = 'vehicle', id = id, kind = 'decor', models = { 'eigenes_hlf' }, heading = 90 }, 38)
check('Fahrzeug als Deko', r and r.ok and station().decor[1] and station().decor[1].look.kind == 'vehicle' and station().decor[1].look.model == 'eigenes_hlf' and station().decor[1].h == 90.0)
check('Fahrzeuge nur als Deko', (wait(0.3) or ask(fw, 'creator', 'setPoint', { id = id, kind = 'lockers', coords = { x = 500.0, y = 1.0, z = 31.0 }, look = { kind = 'vehicle', model = 'asea' } })) and station().lockers[1].look == nil)
wait(3)
local parked
for e, x in pairs(M.entities) do if x.owner == 2 and x.type == 2 and x.model == M.joaat('eigenes_hlf') then parked = e end end
check('steht bei anderen, abgeschlossen und fest', parked and M.entities[parked].frozen and M.entities[parked].lock == 2 and not M.entities[parked].net)
move(fw2, 508.0, 7.0)
check('geparktes Deko-Fahrzeug hat keine Pumpe', M.options(fw2, parked)['Pumpe bedienen'] == nil and M.options(fw2, parked)['Atemschutzüberwachung'] == nil)
nui('creatorClose')
move(fw, 506.0, 1.0)
wait(1)
M.await(fw.env, fw.env.Garage.open, id, 1)
local option
for _, o in ipairs(fw.menu.options) do if o.title == 'HLF 1' then option = o end end
check('neues Fahrzeug steht in der Garage, mit Tankinhalt', option and option.description:find('3000 l Wasser', 1, true), option and option.description)
M.await(fw.env, option.onSelect)
wait(3)
local own = M.entities[fw.ped].vehicle
check('erscheint am nächsten Ausparkpunkt', own and M.entities[own].coords.x == 515.0 and M.entities[own].model == M.joaat('eigenes_hlf'), last(fw))
fw.env.ClearPedTasksImmediately(fw.ped)
local at = fw.env.GetOffsetFromEntityInWorldCoords(own, 0.0, -1.0, 0.0)
move(fw, at.x, at.y)
wait(1)
check('eigenes Löschfahrzeug hat Pumpe und Tafel', M.options(fw, own)['Pumpe bedienen'] ~= nil and M.options(fw, own)['Atemschutzüberwachung'] ~= nil)
give(fw, 'hose_b', 1)
local okB, why = ask(fw, 'water', 'takeTruck', own, 'B')
check('Schlauch lässt sich abnehmen, Tank ist voll', okB ~= false and X.GetTruckTank(own) ~= nil, tostring(why))
wait(1)
S.Stations.vehicle(new.id).truck = nil
end
end

local fine, reason = xpcall(tests, debug.traceback)
if not fine then failed = failed + 1 print('ABBRUCH ' .. reason) end
report()
