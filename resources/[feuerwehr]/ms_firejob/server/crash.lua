-- Echte Unfälle: Spieler klemmen nach einem schweren Aufprall im Auto fest.
-- Jeder Client meldet nur seinen eigenen Aufprall und kann damit nur sich selbst einklemmen. Ob es dazu kommt, entscheidet der
-- Server. Befreit wird mit den Werkzeugen aus server/tools.lua: abstützen, Tür aufspreizen, aufschneiden, herausziehen.
Crash = {}
local cfg = Config.Crash
local trapped = {}     -- [source] = { entity, net, scene, since, gone, free, identifier }
local scenes = {}      -- [id] = { coords, bucket, helpers, rescued, closed }
local rolls = {}       -- [netId] = { time, hit }: alle im Fahrzeug teilen sich einen Wurf
local cooldown = {}    -- [identifier] = os.time, ab dann wieder möglich
local sceneId = 0
local accidents, reported = {}, {}     -- Unfälle ohne Eingeklemmte: [Nummer] = { coords, bucket, time, involved, call }, [identifier] = os.time, ab dann wieder

-- Feuerwehrleute, die helfen könnten: im Dienst und nicht selbst eingeklemmt
local function helpers(source)
    local n = 0
    for _, other in ipairs(Bridge.firefighters()) do
        if other ~= source and not trapped[other] and GetPlayerRoutingBucket(other) == GetPlayerRoutingBucket(source) then n = n + 1 end
    end
    return n
end

function Crash.count(entity)
    local n = 0
    for _, t in pairs(trapped) do if t.entity == entity then n = n + 1 end end
    return n
end

local function sceneFor(coords, bucket)
    for _, scene in pairs(scenes) do
        if scene.bucket == bucket and #(scene.coords - coords) <= cfg.sceneRadius then return scene end
    end
    sceneId = sceneId + 1
    local scene = { id = sceneId, coords = coords, bucket = bucket, helpers = {}, rescued = 0 }
    scenes[sceneId] = scene
    SetTimeout(math.floor(cfg.alarmDelay * 1000), function()
        if scenes[scene.id] ~= scene then return end
        local n = 0
        for _, t in pairs(trapped) do if t.scene == scene then n = n + 1 end end
        -- Der Unfall ist schon gemeldet, jetzt klemmt dort doch jemand fest
        for id, a in pairs(accidents) do
            if a.bucket == bucket and #(a.coords - scene.coords) <= cfg.sceneRadius then
                accidents[id] = nil
                if a.call then Alarm.close(a.call) end
            end
        end
        Alarm.create({
            title = 'Verkehrsunfall, Person eingeklemmt', text = n > 1 and ('%d Personen sind eingeklemmt.'):format(n) or 'Eine Person ist eingeklemmt.', coords = scene.coords,
            code = 'TH', prio = 1, medical = true, crash = scene.id, voice = 'accident',
        })
    end)
    return scene
end

local function trap(source, entity, net)
    local coords, bucket = GetEntityCoords(entity), GetPlayerRoutingBucket(source)
    local player = Bridge.player(source)
    trapped[source] = { entity = entity, net = net, scene = sceneFor(coords, bucket), since = os.time(), gone = 0, identifier = player and player.identifier }
    local state = Entity(entity).state
    if Crash.count(entity) == 1 then
        state:set('ms_firejob_open', nil, true)
        state:set('ms_firejob_cut', nil, true)
    end
    state:set('ms_firejob_trapped', Crash.count(entity), true)
    SetVehicleDoorsLocked(entity, 2)      -- sonst könnte jemand die Person einfach herausziehen
    TriggerClientEvent('ms_firejob:crash:trapped', source, true)
    TriggerEvent('ms_firejob:onCrash', source, net, coords)
end

local function closeScene(scene)
    for _, t in pairs(trapped) do if t.scene == scene then return end end
    if not scenes[scene.id] then return end
    scenes[scene.id] = nil
    Alarm.closeFor('crash', scene.id, scene.rescued > 0 and 'alle Personen befreit' or 'niemand mehr eingeklemmt')
    if scene.rescued == 0 then return end
    for source in pairs(scene.helpers) do
        if GetPlayerName(source) then
            Bridge.addMoney(source, Config.Scenarios.account, cfg.reward, 'Feuerwehreinsatz')
            FW.notify(source, 'success', ('Einsatz abgeschlossen. Prämie: %d $'):format(cfg.reward), 'Verkehrsunfall')
        end
    end
end

-- how: 'rescued' von der Feuerwehr, 'self' selbst befreit, 'left' nicht mehr im Fahrzeug
local function release(source, how)
    local t = trapped[source]
    if not t then return end
    trapped[source] = nil
    if t.identifier then cooldown[t.identifier] = os.time() + cfg.cooldown * 60 end
    if DoesEntityExist(t.entity) then
        local n = Crash.count(t.entity)
        Entity(t.entity).state:set('ms_firejob_trapped', n > 0 and n or nil, true)
        if n == 0 then SetVehicleDoorsLocked(t.entity, 1) end
    end
    if how == 'rescued' then t.scene.rescued = t.scene.rescued + 1 end
    if GetPlayerName(source) then TriggerClientEvent('ms_firejob:crash:trapped', source, false, how) end
    TriggerEvent('ms_firejob:onCrashReleased', source, how)
    closeScene(t.scene)
end

-- Wer mit Werkzeug mitgeholfen hat (server/tools.lua)
function Crash.help(entity, helper)
    for _, t in pairs(trapped) do
        if t.entity == entity then
            t.scene.helpers[helper] = true
            Alarm.join('crash', t.scene.id, helper)
            return
        end
    end
end

-- Spieler zu einem Ped, wenn er festklemmt
function Crash.byPed(ped)
    for source in pairs(trapped) do if GetPlayerPed(source) == ped then return source end end
end

function Crash.rescued(source, helper)
    local t = trapped[source]
    if not t then return end
    t.scene.helpers[helper] = true
    Alarm.join('crash', t.scene.id, helper, 1)
    release(source, 'rescued')
end

-- Meldung an alle Eingeklemmten, zum Beispiel wenn jemand ausrückt (server/alarm.lua)
function Crash.tell(scene, text)
    for source, t in pairs(trapped) do if t.scene.id == scene then FW.notify(source, 'inform', text, 'Feuerwehr') end end
end

local function reassure(source)
    if GetPlayerName(source) and #Bridge.firefighters() > 0 then FW.notify(source, 'inform', 'Dein Unfall wurde der Leitstelle gemeldet.', 'Feuerwehr') end
end

-- Meldung über einen Unfall, bei dem niemand festklemmt. Mehrere Autos an einer Stelle sind ein Einsatz.
local function report(source, player, entity, peak, drop)
    local r = cfg.report
    if not r or not r.enabled or peak < r.minSpeed or drop < r.minDrop or Util.has(r.ignoreJobs, player.job.name) or (reported[player.identifier] or 0) > os.time() then return end
    local coords, bucket = GetEntityCoords(entity), GetPlayerRoutingBucket(source)
    reported[player.identifier] = os.time() + r.cooldown * 60
    for _, a in pairs(accidents) do
        if a.bucket == bucket and #(a.coords - coords) <= cfg.sceneRadius then
            a.involved[#a.involved + 1] = source
            if a.call then reassure(source) end
            return
        end
    end
    local accident = { coords = coords, bucket = bucket, time = os.time(), involved = { source } }
    local id = #accidents + 1
    while accidents[id] do id = id + 1 end
    accidents[id] = accident
    SetTimeout(math.floor(cfg.alarmDelay * 1000), function()
        if accidents[id] ~= accident then return end
        for _, scene in pairs(scenes) do if scene.bucket == bucket and #(scene.coords - coords) <= cfg.sceneRadius then return end end
        accident.call = Alarm.create({
            title = 'Verkehrsunfall', text = 'Schwerer Aufprall gemeldet. Verletzte möglich.', coords = coords, code = 'TH-VU', prio = 2, medical = true, accident = id,
            voice = 'crash', minutes = r.minutes,
        })
        for _, person in ipairs(accident.involved) do reassure(person) end
    end)
end

-- peak = Tempo vor dem Aufprall, drop = so viel davon hat er weggenommen
RegisterNetEvent('ms_firejob:crash', function(netId, drop, peak)
    local source = source
    if trapped[source] or not FW.throttle(source, 'crash', 3000) then return end
    local entity, id = FW.vehicle(netId)
    drop = Util.number(drop, 0, 1000)
    peak = Util.number(peak, 0, 1000) or drop
    if not entity or not drop then return end
    local player, kind = Bridge.player(source), GetVehicleType(entity)
    if not player or kind ~= 'automobile' and kind ~= 'bike' then return end
    -- Vom Motorrad fliegt man beim Aufprall herunter
    if GetVehiclePedIsIn(GetPlayerPed(source), false) ~= entity and not (kind == 'bike' and FW.near(source, GetEntityCoords(entity), 60.0)) then return end
    report(source, player, entity, peak, drop)
    -- Ab hier geht es ums Einklemmen
    if not cfg.enabled or peak < cfg.minSpeed or drop < cfg.minDrop or kind ~= 'automobile' or GetEntityHealth(GetPlayerPed(source)) <= 0 then return end
    if Util.has(cfg.ignoreJobs, player.job.name) or (cooldown[player.identifier] or 0) > os.time() then return end
    if helpers(source) < math.max(1, cfg.minOnDuty) then return end
    local roll = rolls[id]
    if not roll or os.time() - roll.time > 5 then
        roll = { time = os.time(), hit = math.random() < cfg.chance }
        rolls[id] = roll
    end
    if roll.hit then trap(source, entity, id) end
end)

FW.on('crash', {
    -- Selbst befreien: wenn keine Hilfe kommen kann, es zu lange dauert oder das Auto brennt oder untergeht
    escape = function(source, danger)
        local t = trapped[source]
        if not t then return false end
        if danger ~= true and not t.free then return false, 'Du kommst hier nicht allein heraus.' end
        release(source, 'self')
        return true, danger == true and 'Du hast dich im letzten Moment losgerissen!' or 'Du hast dich selbst befreit.'
    end,
})

lib.addCommand('unfall', {
    help = 'Eine Person in ihrem Auto einklemmen (zum Testen)', restricted = 'group.admin', params = { { name = 'id', type = 'playerId', help = 'Server-ID, leer = du selbst', optional = true } },
}, function(source, args)
    local target = args.id or source
    if target == 0 or not GetPlayerName(target) then return end
    local vehicle = GetVehiclePedIsIn(GetPlayerPed(target), false)
    if vehicle == 0 or trapped[target] then return FW.notify(source, 'error', 'Die Person muss in einem Fahrzeug sitzen und darf noch nicht eingeklemmt sein.') end
    trap(target, vehicle, NetworkGetNetworkIdFromEntity(vehicle))
end)

CreateThread(function()
    while true do
        Wait(1000)
        for source, t in pairs(trapped) do
            local ped = GetPlayerPed(source)
            if not DoesEntityExist(t.entity) or ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= t.entity then
                t.gone = t.gone + 1      -- Respawn, Abschleppdienst oder ein anderes Script hat die Person herausgeholt
            else
                t.gone = 0
            end
            local free = os.time() - t.since > cfg.maxMinutes * 60 or helpers(source) == 0
            if free ~= (t.free or false) then
                t.free = free
                TriggerClientEvent('ms_firejob:crash:free', source, free)
            end
        end
        local left = {}
        for source, t in pairs(trapped) do if t.gone >= 3 then left[#left + 1] = source end end
        for _, source in ipairs(left) do release(source, 'left') end
        for id, roll in pairs(rolls) do if os.time() - roll.time > 10 then rolls[id] = nil end end
        for id, a in pairs(accidents) do if os.time() - a.time > (cfg.report and cfg.report.minutes or 15) * 60 then accidents[id] = nil end end
        for id, time in pairs(reported) do if time < os.time() then reported[id] = nil end end
    end
end)

AddEventHandler('ms_firejob:callEnded', function(call)
    if call.accident then accidents[call.accident] = nil end
end)

AddEventHandler('playerDropped', function() release(source, 'left') end)
AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for _, t in pairs(trapped) do
        if DoesEntityExist(t.entity) then
            SetVehicleDoorsLocked(t.entity, 1)
            Entity(t.entity).state:set('ms_firejob_trapped', nil, true)
        end
    end
end)

exports('IsTrapped', function(source) return trapped[source] ~= nil end)
exports('FreeTrapped', function(source) release(source, 'self') end)
