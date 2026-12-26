-- Geräte und Sitzungen. Jeder Charakter hat ein Tablet mit Seriennummer, PIN, Einstellungen und Akku.
Device = { sessions = {} }
local tries = {}

local function newSerial()
    local hex = '0123456789ABCDEF'
    local s = {}
    for i = 1, 6 do local n = math.random(1, 16) s[i] = hex:sub(n, n) end
    return ('MV-%s-%s'):format(table.concat(s, '', 1, 4), table.concat(s, '', 5, 6))
end

function Device.bySerial(serial)
    return MySQL.single.await('SELECT * FROM matrisv_tablets WHERE serial = ?', { serial })
end

function Device.forOwner(owner)
    local d = MySQL.single.await('SELECT * FROM matrisv_tablets WHERE owner = ?', { owner })
    for _ = 1, 5 do
        if d then return d end
        MySQL.query.await('INSERT IGNORE INTO matrisv_tablets (serial, owner) VALUES (?, ?)', { newSerial(), owner })
        d = MySQL.single.await('SELECT * FROM matrisv_tablets WHERE owner = ?', { owner })
    end
    return d
end

function Device.ox() return Config.Item and GetResourceState('ox_inventory') == 'started' end

-- Hat der Spieler sein eigenes Tablet dabei? Nur dann erreichen ihn Mitteilungen.
local serials = {}
function Device.carried(source)
    local x = ESX.GetPlayerFromId(source)
    if not x then return false end
    if not Config.Item then return true end
    if not Device.ox() then
        local item = x.getInventoryItem(Config.Item)
        return item ~= nil and (item.count or 0) > 0
    end
    local own = serials[x.identifier]
    if not own then own = Device.forOwner(x.identifier).serial serials[x.identifier] = own end
    for _, s in pairs(exports.ox_inventory:GetSlotsWithItem(source, Config.Item) or {}) do
        local serial = s.metadata and s.metadata.serial
        if not serial or serial == own then return true end
    end
    return false
end

-- Daten verlassen den Server erst nach dem Entsperren, nicht schon beim Öffnen
function Device.open(source, serial)
    local xPlayer = ESX.GetPlayerFromId(source)
    local cur = Device.sessions[source]
    if not xPlayer or cur and cur.active then return false end
    local d = serial and Device.bySerial(serial) or not serial and Device.forOwner(xPlayer.identifier)
    if not d then return false end
    local isOwner = d.owner == xPlayer.identifier
    -- gesperrt oder gelöscht über "Wo ist?": gilt für jeden außer dem Besitzer
    local lost = not isOwner and Tracking.state(d.serial) or 'ok'
    Tracking.opened(source, d.serial, isOwner)
    Device.sessions[source] = { serial = d.serial, owner = d.owner, unlocked = false, active = true }
    TriggerClientEvent('matrisv_tablet:open', source, {
        device = { serial = d.serial, owner = isOwner, hasPin = d.pin ~= nil, battery = d.battery, lost = (lost == 'locked' or lost == 'wiped') and lost or nil },
        settings = lost ~= 'wiped' and Util.decode(d.settings) or nil,
        config = { places = Config.Places or nil },
    })
    return true
end

Router.register('device:unlock', { locked = true }, function(ctx, p)
    local ses = ctx.session
    local d = Device.bySerial(ses.serial)
    if not d then return Util.fail('Dieses Tablet ist nicht mehr registriert.') end
    if ses.owner ~= ctx.xPlayer.identifier then
        local state = Tracking.state(ses.serial)
        if state == 'locked' or state == 'wiped' then return Util.fail('Der Besitzer hat dieses Tablet gesperrt.') end
    end

    if d.pin and p.face then
        local s = Util.decode(d.settings) or {}
        if ses.owner ~= ctx.xPlayer.identifier or s.faceId == false then return Util.fail('Gesicht nicht erkannt') end
    elseif d.pin then
        local t = tries[d.serial] or { n = 0, till = 0 }
        tries[d.serial] = t
        if t.till > os.time() then return Util.fail('Zu viele Versuche.', { wait = t.till - os.time() }) end
        t.n = t.n + 1 -- vor der Prüfung zählen, damit parallele Anfragen nichts umgehen
        if t.n >= Config.PinTries then t.n, t.till = 0, os.time() + Config.PinWait end
        if type(p.pin) ~= 'string' or not p.pin:match('^%d%d%d%d$') or not VerifyPasswordHash(p.pin, d.pin) then
            if t.till > os.time() then return Util.fail('Zu viele Versuche.', { wait = Config.PinWait }) end
            return Util.fail(('Falsche PIN. Noch %d Versuche.'):format(Config.PinTries - t.n))
        end
        tries[d.serial] = nil
    end

    ses.unlocked = true
    return { data = Router.collect(ctx) }
end)

Router.register('pin:set', {}, function(ctx, p)
    local d = Device.bySerial(ctx.session.serial)
    if d.pin then
        local t = tries[d.serial] or { n = 0, till = 0 }
        tries[d.serial] = t
        if t.till > os.time() then return Util.fail(('Zu viele Versuche. Warte %d Sekunden.'):format(t.till - os.time())) end
        t.n = t.n + 1
        if t.n >= Config.PinTries then t.n, t.till = 0, os.time() + Config.PinWait end
        if type(p.current) ~= 'string' or not VerifyPasswordHash(p.current, d.pin) then return Util.fail('Die aktuelle PIN ist falsch.') end
        tries[d.serial] = nil
    end
    if p.pin and (type(p.pin) ~= 'string' or not p.pin:match('^%d%d%d%d$')) then return Util.fail('Die PIN braucht genau vier Ziffern.') end
    if p.pin then
        MySQL.update.await('UPDATE matrisv_tablets SET pin = ? WHERE serial = ?', { GetPasswordHash(p.pin), d.serial })
    else
        MySQL.update.await('UPDATE matrisv_tablets SET pin = NULL WHERE serial = ?', { d.serial })
    end
end)

Router.register('settings:save', {}, function(ctx, p)
    local s = json.encode(p)
    if #s > 12000 then return Util.fail('Die Einstellungen sind zu groß.') end
    MySQL.update.await('UPDATE matrisv_tablets SET settings = ? WHERE serial = ?', { s, ctx.session.serial })
end)

RegisterNetEvent('matrisv_tablet:battery', function(pct)
    local src = source
    local ses = Device.sessions[src]
    if not ses or type(pct) ~= 'number' or pct ~= pct or Util.limited(src, 'battery', 6, 60) then return end
    MySQL.update('UPDATE matrisv_tablets SET battery = ? WHERE serial = ?', { math.floor(math.max(0, math.min(100, pct))), ses.serial })
end)

-- Nach dem Schließen ist das Tablet wieder gesperrt. Drei Sekunden Luft, weil die
-- Oberfläche Einstellungen und Notizen leicht verzögert speichert.
RegisterNetEvent('matrisv_tablet:closed', function()
    local ses = Device.sessions[source]
    if not ses then return end
    ses.active = false
    SetTimeout(3000, function() ses.unlocked = false end)
end)
