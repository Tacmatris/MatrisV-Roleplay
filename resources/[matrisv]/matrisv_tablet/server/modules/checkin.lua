-- Tickets, VIP-Karten und Termine: Jemand stellt sie aus, der Gast checkt beim Aussteller oder dessen Kollegen ein
local cfg = Lib.config('Tickets', { maxPerPlayer = 30, distance = 10.0 })
local KINDS = { 'Ticket', 'VIP', 'Termin', 'Ausweis' }

Router.provide('checkin', function(owner)
    local passes, log = {}, {}
    for _, t in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_tickets WHERE owner = ? ORDER BY id DESC', { owner }) or {}) do
        passes[#passes + 1] = { id = tostring(t.id), title = t.title, sub = t.sub, kind = t.kind, uses = t.uses, date = t.date }
    end
    for _, c in ipairs(MySQL.query.await('SELECT title, date FROM matrisv_tablet_checkins WHERE owner = ? ORDER BY id DESC LIMIT 10', { owner }) or {}) do log[#log + 1] = { title = c.title, date = c.date } end
    return { passes = passes, log = log }
end)

local function log(owner, title) MySQL.insert.await('INSERT INTO matrisv_tablet_checkins (owner, title, date) VALUES (?, ?, ?)', { owner, Util.text(title, 100), Util.now() }) end

Router.register('ticket:issue', { ownerOnly = true }, function(ctx, p)
    local title, uses = Lib.line(p.title, 60), Lib.int(p.uses, 0, 100)
    if title == '' or not uses or not Lib.has(KINDS, p.kind) then return Util.fail('Die Angaben sind unvollständig.') end
    local x, err = Lib.nearby(ctx, p.target, cfg.distance)
    if not x then return Util.fail(err) end
    if Util.limited(ctx.source, 'ticket', 15, 60) then return Util.fail('Warte einen Moment, bevor du weitere Tickets ausstellst.') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_tickets WHERE owner = ?', { x.identifier }) or 0) >= cfg.maxPerPlayer then return Util.fail('Diese Person hat schon zu viele Tickets.') end
    local job = ctx.xPlayer.getJob()
    MySQL.insert.await('INSERT INTO matrisv_tablet_tickets (owner, issuer, job, title, sub, kind, uses, date) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { x.identifier, ctx.owner, job.name ~= 'unemployed' and job.name or '', title, Lib.line(p.sub, 80), p.kind, uses, Util.now() })
    Lib.pushOwner(x.identifier, 'checkin')
    Lib.notify(x.source, { app = 'checkin', icon = 'ticket', color = '#171c21', title = ('%s von %s'):format(p.kind, Lib.name(ctx.owner)), text = title })
end)

Router.register('checkin:nfc', { ownerOnly = true }, function(ctx, p)
    local t = MySQL.single.await('SELECT * FROM matrisv_tablet_tickets WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
    if not t then return Util.fail('Dieses Ticket gibt es nicht mehr.') end
    if Util.limited(ctx.source, 'nfc', 4, 20) then return Util.fail('Warte einen Moment.') end
    local staff
    for _, x in pairs(Lib.players()) do
        if x.source ~= ctx.source and (x.identifier == t.issuer or t.job ~= '' and x.getJob().name == t.job) and Lib.gap(ctx.source, x.source) <= cfg.distance then staff = x break end
    end
    if not staff then return Util.fail('Hier ist niemand, der dein Ticket prüfen kann. Geh näher an den Einlass.') end
    if t.uses > 0 then
        -- 1 = letztes Mal, danach verschwindet das Ticket. 0 = unbegrenzt gültig
        local n = t.uses == 1 and MySQL.update.await('DELETE FROM matrisv_tablet_tickets WHERE id = ? AND uses = 1', { t.id }) or MySQL.update.await('UPDATE matrisv_tablet_tickets SET uses = uses - 1 WHERE id = ? AND uses > 1', { t.id })
        if n ~= 1 then return Util.fail('Dieses Ticket ist schon verbraucht.') end
    end
    log(ctx.owner, t.title)
    local text = ('%s: %s%s'):format(t.kind, t.title, t.sub ~= '' and ', ' .. t.sub or '')
    staff.showNotification(('~g~Gültig.~s~ %s. %s'):format(Lib.name(ctx.owner), text))
    TriggerClientEvent('matrisv_tablet:notify', staff.source, { app = 'checkin', icon = 'check-circle', color = '#13803f', title = 'Eingecheckt: ' .. Lib.name(ctx.owner), text = text, quiet = true })
    return { data = Router.collect(ctx, { checkin = true }) }
end)

Router.register('ticket:drop', { ownerOnly = true }, function(ctx, p)
    MySQL.update.await('DELETE FROM matrisv_tablet_tickets WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
    return { data = Router.collect(ctx, { checkin = true }) }
end)
