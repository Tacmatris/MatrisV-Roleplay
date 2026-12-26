-- Events: Spieler kündigen an, alle auf dem Server bekommen eine native Meldung
local KINDS = { party = true, race = true, cars = true, market = true, sport = true, info = true }
-- Vorgaben, falls eine ältere config.lua ohne Config.Events im Einsatz ist
local cfg = { cooldown = 15, maxActive = 3, maxDays = 14, keepHours = 3, jobs = false, adminGroups = { 'admin', 'superadmin' } }
Config.Events = Config.Events or {}
for k, v in pairs(Config.Events) do cfg[k] = v end
local last = {} -- letzter Zeitpunkt je Charakter, gilt auch nach dem Absagen weiter

-- Legt die Tabelle beim Start an, ein Update braucht damit kein SQL von Hand
MySQL.ready(function()
    MySQL.query.await(LoadResourceFile(GetCurrentResourceName(), 'sql/events.sql'))
end)

local function cutoff() return Util.now() - cfg.keepHours * 3600000 end

local function isAdmin(xPlayer)
    for _, g in ipairs(cfg.adminGroups) do if xPlayer.getGroup() == g then return true end end
    return false
end

local function rows()
    return MySQL.query.await('SELECT * FROM matrisv_tablet_events WHERE date > ? ORDER BY date LIMIT 100', { cutoff() }) or {}
end

-- mine = darf absagen
local function view(list, xPlayer)
    local out, admin = {}, isAdmin(xPlayer)
    for _, e in ipairs(list) do
        out[#out + 1] = {
            id = e.id, title = e.title, text = e.text, kind = e.kind, host = e.host, date = e.date,
            place = e.place, x = e.x, y = e.y, mine = admin or e.owner == xPlayer.identifier,
        }
    end
    return out
end

Router.provide('events', function(_, ctx) return view(rows(), ctx.xPlayer) end)

-- Offene Tablets sofort aktualisieren, alle anderen laden die Liste beim Entsperren
local function pushAll()
    local list = rows()
    for source, ses in pairs(Device.sessions) do
        local xPlayer = ses.active and ses.unlocked and ESX.GetPlayerFromId(source)
        if xPlayer then TriggerClientEvent('matrisv_tablet:data', source, { events = view(list, xPlayer) }) end
    end
end

-- Uhrzeit in der Zeitzone des Spielers, Server laufen oft in UTC
local DAYS = { 'So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa' }
local function when(date, tz)
    local function at(ms) return os.date('!*t', math.floor(ms / 1000) - tz * 60) end
    local d, n = at(date), at(Util.now())
    local day = (d.yday == n.yday and d.year == n.year) and 'Heute' or ('%s %d.%d.'):format(DAYS[d.wday], d.day, d.month)
    return ('%s, %02d:%02d Uhr'):format(day, d.hour, d.min)
end

local function number(v, max)
    v = tonumber(v)
    if not v or v ~= v or v < -max or v > max then return nil end
    return math.floor(v)
end

Router.register('events:create', { ownerOnly = true }, function(ctx, p)
    local title, text = Util.trim(Util.text(p.title, 50)), Util.trim(Util.text(p.text, 500))
    local date, x, y = number(p.date, 1e14), number(p.x, 10000), number(p.y, 10000)
    if title == '' or text == '' then return Util.fail('Name und Erklärung dürfen nicht leer sein.') end
    if not KINDS[p.kind] or not date or not x or not y then return Util.fail('Die Angaben sind unvollständig.') end
    if date < Util.now() - 600000 then return Util.fail('Der Beginn liegt in der Vergangenheit.') end
    if date > Util.now() + cfg.maxDays * 86400000 then return Util.fail(('Events gehen höchstens %d Tage im Voraus.'):format(cfg.maxDays)) end

    if cfg.jobs then
        local job = ctx.xPlayer.getJob().name
        local allowed = false
        for _, j in ipairs(cfg.jobs) do if j == job then allowed = true end end
        if not allowed then return Util.fail('Mit deinem Job kannst du keine Events ankündigen.') end
    end

    local before, left = last[ctx.owner], 0
    if before and not isAdmin(ctx.xPlayer) then left = before + cfg.cooldown * 60 - os.time() end
    if left > 0 then return Util.fail(('Du hast gerade erst ein Event angekündigt. Warte noch %d Min.'):format(math.ceil(left / 60))) end
    last[ctx.owner] = os.time() -- vor der Datenbank setzen, damit Doppelklicks nichts verdoppeln
    local function abort(message) last[ctx.owner] = before return Util.fail(message) end

    local open = MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_events WHERE owner = ? AND date > ?', { ctx.owner, cutoff() }) or 0
    if open >= cfg.maxActive then return abort(('Du hast schon %d Events offen. Sag zuerst eins ab.'):format(open)) end

    local place = Util.trim(Util.text(p.place, 60))
    if place == '' then place = 'San Andreas' end
    local id = MySQL.insert.await('INSERT INTO matrisv_tablet_events (owner, host, title, text, kind, date, place, x, y) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { ctx.owner, ctx.xPlayer.getName(), title, text, p.kind, date, place, x, y })
    if not id then return abort('Das Event ließ sich nicht speichern.') end

    local label = when(date, number(p.tz, 840) or 0)
    TriggerClientEvent('matrisv_tablet:event', -1, { id = id, title = title, text = text, when = label, by = ctx.source })
    pushAll()
    return { id = id }
end)

Router.register('events:delete', { ownerOnly = true }, function(ctx, p)
    local id = number(p.id, 1e12)
    local e = id and MySQL.single.await('SELECT owner FROM matrisv_tablet_events WHERE id = ?', { id })
    if not e then return Util.fail('Dieses Event gibt es nicht mehr.') end
    if e.owner ~= ctx.owner and not isAdmin(ctx.xPlayer) then return Util.fail('Du kannst nur deine eigenen Events absagen.') end
    MySQL.update.await('DELETE FROM matrisv_tablet_events WHERE id = ?', { id })
    pushAll()
end)
