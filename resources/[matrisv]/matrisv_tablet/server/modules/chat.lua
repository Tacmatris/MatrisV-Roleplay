-- Chat: ein Raum je Fraktion und Einzelchats über die Mailadresse
local cfg = Lib.config('Chat', { keepDays = 14, exclude = { 'unemployed' } })

Schema.onReady(function() MySQL.update.await('DELETE FROM matrisv_tablet_chat WHERE date < ?', { Util.now() - cfg.keepDays * 86400000 }) end)

local function direct(a, b) return a < b and a .. '|' .. b or b .. '|' .. a end

-- Raum aus der Oberfläche ('team' oder Kürzel einer Person) in Schlüssel und Gegenüber übersetzen
local function resolve(ctx, id)
    if id == 'team' then
        local job = Lib.worker(ctx)
        if not job or Lib.has(cfg.exclude, job.name) then return nil end
        return 'job:' .. job.name, 'job:' .. job.name, job
    end
    local other = Persons.find(id)
    if not other or other == ctx.owner then return nil end
    return direct(ctx.owner, other), other
end

local function room(ctx, id, key, mark, name, seen)
    local last = MySQL.single.await('SELECT * FROM matrisv_tablet_chat WHERE room = ? ORDER BY id DESC LIMIT 1', { key })
    seen = seen or MySQL.scalar.await('SELECT seen FROM matrisv_tablet_contacts WHERE owner = ? AND other = ?', { ctx.owner, mark }) or 0
    local unread = last and last.id > seen and MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_chat WHERE room = ? AND id > ? AND owner <> ?', { key, seen, ctx.owner }) or 0
    return { id = id, name = name, team = id == 'team', last = last and last.body or nil, by = last and last.name or nil, date = last and last.date or nil, unread = unread }
end

Router.provide('chat', function(owner, ctx)
    local out = {}
    local key, mark, job = resolve(ctx, 'team')
    if key then out[1] = room(ctx, 'team', key, mark, job.label) end
    for _, c in ipairs(MySQL.query.await("SELECT * FROM matrisv_tablet_contacts WHERE owner = ? AND other NOT LIKE 'job:%' LIMIT 60", { owner }) or {}) do
        out[#out + 1] = room(ctx, Persons.token(c.other), direct(owner, c.other), c.other, Lib.name(c.other), c.seen)
    end
    return out
end)

local function read(owner, mark, id)
    MySQL.query.await('INSERT INTO matrisv_tablet_contacts (owner, other, seen) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE seen = GREATEST(seen, VALUES(seen))', { owner, mark, id })
end

Router.register('chat:open', { ownerOnly = true }, function(ctx, p)
    local key, mark = resolve(ctx, p.room)
    if not key then return Util.fail('Diesen Chat gibt es nicht mehr.') end
    local out = {}
    for _, m in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_chat WHERE room = ? ORDER BY id DESC LIMIT 80', { key }) or {}) do
        table.insert(out, 1, { id = m.id, name = m.name, text = m.body, date = m.date, me = m.owner == ctx.owner })
    end
    read(ctx.owner, mark, #out > 0 and out[#out].id or 0)
    return { messages = out }
end)

Router.register('chat:start', { ownerOnly = true }, function(ctx, p)
    local address = Util.trim(Util.text(p.address, 90)):lower()
    if not address:find('@') then address = address .. '@' .. Config.Mail.domain end
    local other = MySQL.scalar.await('SELECT owner FROM matrisv_tablet_mailboxes WHERE address = ?', { address })
    if not other and p.target then local x = Lib.nearby(ctx, p.target) other = x and x.identifier end
    if not other or other == ctx.owner then return Util.fail('Unter dieser Adresse gibt es niemanden.') end
    read(ctx.owner, other, 0)
    return { room = Persons.token(other), data = Router.collect(ctx, { chat = true }) }
end)

Router.register('chat:remove', { ownerOnly = true }, function(ctx, p)
    local _, mark = resolve(ctx, p.room)
    if not mark or p.room == 'team' then return Util.fail('Diesen Chat kannst du nicht entfernen.') end
    MySQL.update.await('DELETE FROM matrisv_tablet_contacts WHERE owner = ? AND other = ?', { ctx.owner, mark })
    return { data = Router.collect(ctx, { chat = true }) }
end)

Router.register('chat:send', { ownerOnly = true }, function(ctx, p)
    local text = Util.trim(Util.text(p.text, 500))
    local key, mark, job = resolve(ctx, p.room)
    if not key then return Util.fail('Diesen Chat gibt es nicht mehr.') end
    if text == '' then return Util.fail('Die Nachricht ist leer.') end
    if Util.limited(ctx.source, 'chat', 12, 20) then return Util.fail('Du schreibst sehr schnell. Warte einen Moment.') end
    local me = Lib.name(ctx.owner)
    local id = MySQL.insert.await('INSERT INTO matrisv_tablet_chat (room, owner, name, body, date) VALUES (?, ?, ?, ?, ?)', { key, ctx.owner, me, text, Util.now() })
    read(ctx.owner, mark, id)
    local m = { id = id, name = me, text = text, date = Util.now() }

    local function hand(x, room, title)
        local ses = Device.sessions[x.source]
        if ses and ses.active and ses.unlocked and ses.owner == x.identifier then TriggerClientEvent('matrisv_tablet:data', x.source, { message = { room = room, m = m } }) end
        Lib.notify(x.source, { app = 'chat', icon = 'chat-circle', color = '#13803f', title = title, text = Util.text(text, 90), param = { sel = room } })
    end
    if job then
        for _, x in pairs(ESX.GetExtendedPlayers('job', job.name)) do if x.source ~= ctx.source then hand(x, 'team', ('%s, %s'):format(me, job.label)) end end
    else
        read(mark, ctx.owner, 0) -- der Chat erscheint auch beim Gegenüber
        local x = Lib.online(mark)
        if x then hand(x, Persons.token(ctx.owner), me) end
    end
    return { id = id }
end)
