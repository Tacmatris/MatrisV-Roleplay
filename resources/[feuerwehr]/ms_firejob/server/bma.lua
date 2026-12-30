-- Brandmeldeanlagen: melden echte Brände und haben Fehlalarme
BMA = {}
local cfg = Config.BMA
local systems, runtime = {}, 0      -- [id] = { id, label, x, y, z, radius, alarm = { cause, real, time } }
local pressed = {}

local function data(b) return { label = b.label, x = b.x, y = b.y, z = b.z, r = b.r, alarm = b.alarm ~= nil } end

local function add(b)
    systems[b.id] = b
    b.coords = vec3(b.x, b.y, b.z)
    Scope.add('bma', b.id, b.coords, math.max(cfg.sirenRadius, b.radius) + 25.0, function() return data(b) end, b.bucket)
end

local function remove(id)
    if not systems[id] then return end
    systems[id] = nil
    Scope.remove('bma', id)
end

-- Anlagen aus data/stations.json, nach jeder Änderung im /stationcreator
function BMA.load(list)
    local keep = {}
    for _, entry in ipairs(list) do
        keep[entry.id] = true
        local old = systems[entry.id]
        if old then remove(entry.id) end
        add({ id = entry.id, label = entry.label, x = entry.x, y = entry.y, z = entry.z, r = entry.r, radius = entry.radius, alarm = old and old.alarm, stored = true })
    end
    for id, b in pairs(systems) do if b.stored and not keep[id] then remove(id) end end
end

function BMA.covering(coords, bucket)
    for _, b in pairs(systems) do
        if (b.bucket or 0) == (bucket or 0) and #(b.coords - coords) <= b.radius then return b end
    end
end

-- cause = was im Display steht, real = es brennt wirklich
function BMA.trigger(id, cause, real)
    local b = systems[id]
    if not b or b.alarm then return false end
    b.alarm = { cause = cause or 'Unbekannt', real = real == true, time = os.time() }
    Scope.push('bma', id, { alarm = true })
    b.call = Alarm.create({
        title = ('BMA-Alarm: %s'):format(b.label), text = 'Automatische Brandmeldung. Lage erkunden, Anlage auslesen und zurückstellen.', coords = b.coords, place = b.label,
        code = 'F-BMA', prio = 2, bma = id, voice = 'bma',
    })
    TriggerEvent('ms_firejob:onBMA', id, b.alarm.cause, b.alarm.real)
    return true
end

AddEventHandler('ms_firejob:fireStarted', function(fire, dispatch, options)
    local b = BMA.covering(fire.origin, fire.bucket)
    if not b then return end
    SetTimeout(math.floor(Util.random(cfg.detectDelay[1], cfg.detectDelay[2]) * 1000), function()
        if not Fires.list[fire.id] then return end
        -- Steht die Anlage noch vom letzten Mal auf Alarm, meldet sie nichts Neues. Der Brand soll trotzdem nicht unbemerkt bleiben.
        if not BMA.trigger(b.id, 'Rauch und Hitze, Brand bestätigt', true) and dispatch then Alarm.fire(fire, options) end
    end)
end)

FW.on('bma', {
    read = function(source, id)
        local b = systems[id]
        if not b or not FW.isFire(source) or not FW.near(source, b.coords, 4.0 + (b.r or 0.0)) then return false end
        if not b.alarm then return true, 'Anlage in Betrieb, keine Meldung.' end
        Alarm.join('bma', id, source)
        return true, ('Meldung von %s Uhr: %s'):format(os.date('%H:%M', b.alarm.time), b.alarm.cause)
    end,

    reset = function(source, id)
        local b = systems[id]
        if not b or not b.alarm or not FW.isFire(source) or not FW.near(source, b.coords, 4.0 + (b.r or 0.0)) then return false end
        if Fires.nearest(b.coords, b.radius) then return false, 'Es brennt noch! Die Anlage lässt sich nicht zurückstellen.' end
        FW.action(source, { label = 'Anlage zurückstellen', time = 5000, anim = 'hand', finish = function()
            if not b.alarm then return false, 'Ist schon zurückgestellt.' end
            local real = b.alarm.real
            Alarm.join('bma', id, source)
            b.alarm = nil
            Scope.push('bma', id, { alarm = false })
            if b.call then Alarm.close(b.call, real and 'BMA zurückgestellt' or 'Fehlalarm, BMA zurückgestellt') end
            b.call = nil
            return true, real and 'Anlage ist wieder scharf.' or 'Fehlalarm bestätigt, Anlage ist wieder scharf.'
        end })
        return true
    end,

    -- Druckknopfmelder, das kann jeder
    press = function(source, id)
        local b = systems[id]
        if not b or b.alarm or not FW.near(source, b.coords, 4.0 + (b.r or 0.0)) then return false end
        if (pressed[source] or 0) > os.time() then return false, 'Du hast den Melder gerade erst gedrückt.' end
        pressed[source] = os.time() + cfg.manualCooldown * 60
        local real = Fires.nearest(b.coords, b.radius) ~= nil
        if not real and GetResourceState('ms_police') == 'started' then
            pcall(function() exports.ms_police:LeavePrint(source, b.coords, 'Druckknopfmelder') end)
        end
        BMA.trigger(id, real and 'Druckknopfmelder, Brand' or 'Druckknopfmelder, Vandalismus', real)
        return true, 'Du hast den Feueralarm ausgelöst.'
    end,
})

-- Zufällige Fehlalarme
CreateThread(function()
    local f = cfg.falseAlarm
    while f.enabled do
        Wait(math.floor(Util.random(f.interval[1], f.interval[2]) * 60000))
        local ids = {}
        for id, b in pairs(systems) do if not b.alarm and (b.bucket or 0) == 0 then ids[#ids + 1] = id end end
        if #ids > 0 and #Bridge.firefighters() >= f.minOnDuty then BMA.trigger(ids[math.random(#ids)], Util.weighted(f.causes), false) end
    end
end)

AddEventHandler('playerDropped', function() pressed[source] = nil end)

-- exports.ms_firejob:RegisterBMA({ label = 'Bahama Mamas', coords = vec3(...), radius = 25.0, bucket = 0 })  -> ID
exports('RegisterBMA', function(options)
    local coords = type(options) == 'table' and Util.vec3(options.coords)
    if not coords then return nil end
    runtime = runtime + 1
    local id = 'r' .. runtime
    add({ id = id, label = Util.text(options.label, 60) or 'Objekt', x = coords.x, y = coords.y, z = coords.z, radius = Util.number(options.radius, 3, 150) or 25.0, bucket = options.bucket or 0 })
    return id
end)
exports('RemoveBMA', remove)
exports('TriggerBMA', function(id, cause, real) return BMA.trigger(id, Util.text(cause, 80), real) end)
