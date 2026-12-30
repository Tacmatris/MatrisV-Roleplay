-- Einsätze und Alarmierung: Löschzug A, Löschzug B oder Vollalarm
Alarm = {}
local cfg = Config.Alarm
local calls, nextId = {}, 0

local STATUS = { coming = 'rückt aus', there = 'am Einsatzort', done = 'Einsatz beendet' }

local function public(call)
    local units = {}
    for source, status in pairs(call.units) do units[#units + 1] = { name = call.names[source], status = STATUS[status] } end
    table.sort(units, function(a, b) return a.name < b.name end)
    return {
        id = call.id, title = call.title, text = call.text, x = call.coords.x, y = call.coords.y, z = call.coords.z, group = call.group, prio = call.prio,
        place = call.place, time = call.time, units = units, code = call.code,
    }
end

local function members(group)
    local list = Bridge.firefighters(group ~= 'all' and group or nil)
    -- niemand in diesem Löschzug: lieber alle alarmieren als keinen
    return #list > 0 and list or Bridge.firefighters()
end

-- Löschzug der nächsten Wache, ohne Wachen Vollalarm
local function nearestGroup(coords)
    local best, gap
    for _, station in ipairs(Stations.list()) do
        local d = #(coords - vec3(station.x, station.y, station.z))
        if not gap or d < gap then best, gap = station, d end
    end
    return best and cfg.groups[best.group] and best.group or 'all'
end

-- Dateinamen der gesprochenen Durchsage (web/voice), nil = keine
local function speech(call, voice)
    local a = Config.Announcement
    if not a or not a.enabled then return nil end
    local clips = { a.groups[call.group] or a.otherGroup }
    clips[#clips + 1] = a.keywords[voice or ''] or a.keywords[call.title]
    if call.prio == 1 and a.urgent then clips[#clips + 1] = a.urgent end
    return clips
end

local function gong(call, clips)
    local heard = {}
    for source, p in pairs(Scope.positions()) do
        for _, station in ipairs(Stations.list()) do
            if (call.group == 'all' or station.group == call.group) and #(p.coords - vec3(station.x, station.y, station.z)) <= cfg.gongRadius then
                heard[source] = true
                TriggerClientEvent('ms_firejob:announce', source, call.group == 'all' and 'gong_all' or 'gong', clips)
                break
            end
        end
    end
    return heard
end

-- options = { title, text, coords, code, prio = 1..3, group = 'A' | 'B' | 'all' | nil (nächste Wache), place, medical, fire, mission,
--             voice = Schlüssel aus Config.Announcement.keywords, minutes = schließt sich nach dieser Zeit, wenn niemand ausgerückt ist }
function Alarm.create(options)
    local coords = Util.vec3(options.coords)
    if not coords then return nil end
    nextId = nextId + 1
    local call = {
        id = nextId, title = Util.text(options.title, 80) or 'Einsatz', text = Util.text(options.text, 300), coords = coords, code = Util.text(options.code, 12) or 'F-1',
        prio = math.floor(Util.number(options.prio, 1, 3) or 2), place = Util.text(options.place, 60), medical = options.medical == true,
        group = (options.group == 'all' or cfg.groups[options.group]) and options.group or nearestGroup(coords),
        fire = options.fire, mission = options.mission, crash = options.crash, accident = options.accident, bma = options.bma, minutes = Util.number(options.minutes, 1, 600), time = os.time(), units = {}, names = {}, crew = {},
    }
    calls[call.id] = call
    local clips = speech(call, options.voice)
    local data, heard = public(call), gong(call, clips)
    for source in pairs(call.fire and Fires.list[call.fire] and Fires.list[call.fire].helpers or {}) do Alarm.join('fire', call.fire, source) end
    for _, source in ipairs(members(call.group)) do
        local pager = not heard[source] and cfg.pagerEverywhere and Inv.has(source, Config.Items.pager)
        TriggerClientEvent('ms_firejob:alarm', source, data, pager, pager and Config.Announcement.pager and clips or nil)
    end
    local ok, err = pcall(Config.OnDispatch, call)
    if not ok then print(('^1[ms_firejob] Config.OnDispatch: %s^0'):format(err)) end
    TriggerEvent('ms_firejob:onAlarm', call.id, data)
    return call.id
end

-- Mitglied eines Einsatzes. present = war wirklich dort und zählt für Bericht und Statistik
local function crew(call, source, present)
    local player = Bridge.player(source)
    if not player then return nil end
    local c = call.crew[player.identifier]
    if not c then
        c = { name = player.name, since = os.time(), rescued = 0 }
        call.crew[player.identifier] = c
    end
    if present then
        c.present = true
        call.arrived = call.arrived or os.time()
    end
    return c
end

-- Jemand arbeitet an einem Einsatz mit. key = 'fire' | 'mission' | 'crash' | 'bma', rescued = gerettete Personen
function Alarm.join(key, value, source, rescued)
    for _, call in pairs(calls) do
        if call[key] == value and FW.isFire(source) then
            local c = crew(call, source, true)
            if c and rescued then c.rescued = c.rescued + rescued end
        end
    end
end

function Alarm.close(id, text)
    local call = calls[id]
    if not call then return false end
    calls[id] = nil
    TriggerEvent('ms_firejob:callEnded', call, text)
    for _, source in ipairs(Bridge.firefighters()) do TriggerClientEvent('ms_firejob:alarm:closed', source, id, text and ('%s: %s'):format(call.title, text)) end
    return true
end

function Alarm.closeFor(key, value, text)
    for id, call in pairs(calls) do if call[key] == value then Alarm.close(id, text) end end
end

FW.on('alarm', {
    list = function(source)
        if not FW.isFire(source) then return false end
        local out = {}
        for _, call in pairs(calls) do out[#out + 1] = public(call) end
        table.sort(out, function(a, b) return a.id > b.id end)
        return true, out
    end,

    status = function(source, id, status)
        local call = calls[tonumber(id)]
        if not call or not STATUS[status] or not FW.isFire(source) then return false, 'Diesen Einsatz gibt es nicht mehr.' end
        call.units[source], call.names[source] = status, Bridge.name(source)
        crew(call, source, status == 'there' and FW.near(source, call.coords, Config.Reports.presentRadius))
        if call.crash and status == 'coming' then Crash.tell(call.crash, 'Hilfe ist unterwegs. Halte durch!') end
        for _, other in ipairs(Bridge.firefighters()) do
            if other ~= source then FW.notify(other, 'inform', ('%s %s'):format(call.names[source], STATUS[status]), call.title) end
        end
        return true, 'Status gemeldet.'
    end,

    close = function(source, id)
        local call = calls[tonumber(id)]
        if not call or not FW.isFire(source) then return false end
        if call.fire and Fires.list[call.fire] then return false, 'Dort brennt es noch.' end
        Alarm.close(call.id, ('beendet von %s'):format(Bridge.name(source)))
        return true
    end,

    -- Alarm-Terminal in der Wache
    trigger = function(source, stationId, index, data)
        if not FW.isFire(source) or type(data) ~= 'table' then return false end
        if not Stations.at(source, stationId, 'alarms', index) then return false, 'Du bist zu weit vom Terminal weg.' end
        if not FW.throttle(source, 'trigger', 15000) then return false, 'Du hast gerade erst alarmiert.' end
        local coords = Util.vec3(data.coords) or FW.coords(source)
        local id = Alarm.create({ title = data.title, text = data.text, coords = coords, group = data.group, prio = data.prio, code = 'F-WACHE' })
        return id ~= nil, id and 'Alarm ausgelöst.'
    end,

    group = function(source, group)
        if not FW.isFire(source) or not cfg.groups[group] then return false end
        Bridge.setGroup(source, group)
        return true, ('Du gehörst jetzt zu %s.'):format(cfg.groups[group])
    end,
})

FW.item(Config.Items.pager, function(source)
    if FW.isFire(source) then TriggerClientEvent('ms_firejob:alarm:menu', source) end
end)

-- Alarm für einen Brand. options wie bei Fires.start
function Alarm.fire(fire, options)
    if not Fires.list[fire.id] then return end
    return Alarm.create({
        title = fire.label, text = ('Gemeldet: %s'):format(Config.FireTypes[fire.type].label), coords = fire.origin, code = options.medical and 'F-MENSCH' or 'F-BRAND',
        prio = 1, fire = fire.id, medical = options.medical, group = options.group, place = options.place, voice = options.voice or options.medical and 'rescue_fire' or 'fire',
    })
end

AddEventHandler('ms_firejob:fireStarted', function(fire, dispatch, options)
    -- Gebäude mit Brandmeldeanlage alarmieren selbst (server/bma.lua)
    if dispatch and not BMA.covering(fire.origin, fire.bucket) then SetTimeout(3000, function() Alarm.fire(fire, options) end) end
end)

AddEventHandler('ms_firejob:fireEnded', function(fire, reason)
    for id, call in pairs(calls) do
        -- Einsatzstellen enden erst, wenn auch alle Personen gerettet sind (server/missions.lua)
        if call.fire == fire.id and not call.mission then Alarm.close(id, reason == 'extinguished' and 'Feuer aus' or 'erledigt') end
    end
end)

CreateThread(function()
    while true do
        Wait(60000)
        for id, call in pairs(calls) do
            local minutes = call.minutes and next(call.units) == nil and call.minutes or cfg.keepMinutes
            if os.time() - call.time > minutes * 60 and not (call.fire and Fires.list[call.fire]) then Alarm.close(id) end
        end
    end
end)

AddEventHandler('playerDropped', function()
    for _, call in pairs(calls) do call.units[source] = nil end
end)

exports('TriggerAlarm', Alarm.create)
exports('CloseAlarm', function(id) return Alarm.close(id) end)
exports('GetOnDutyCount', function(group) return #Bridge.firefighters(group) end)
exports('IsFirefighter', FW.isFire)
