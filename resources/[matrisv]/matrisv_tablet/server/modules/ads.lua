-- Marktplatz: Kleinanzeigen und Stellenangebote für alle Spieler. Kontakt läuft über Mail.
local cfg = Lib.config('Ads', { max = 5, days = 14, price = 0 })
local CATS = { cars = true, home = true, jobs = true, service = true, other = true }

Router.provide('ads', function(owner, ctx)
    local out, admin = {}, Lib.isAdmin(ctx.xPlayer)
    for _, a in ipairs(MySQL.query.await('SELECT a.*, m.address FROM matrisv_tablet_ads a LEFT JOIN matrisv_tablet_mailboxes m ON m.owner = a.owner WHERE a.date > ? ORDER BY a.id DESC LIMIT 150', { Util.now() - cfg.days * 86400000 }) or {}) do
        out[#out + 1] = { id = tostring(a.id), name = a.name, cat = a.cat, title = a.title, text = a.body, price = a.price, img = a.img, date = a.date, addr = a.address, own = a.owner == owner, mine = admin or a.owner == owner }
    end
    return out
end)

Router.register('ads:create', { ownerOnly = true }, function(ctx, p)
    local title, body, price = Lib.line(p.title, 60), Util.trim(Util.text(p.text, 1000)), Lib.int(p.price or 0, 0, 2000000000)
    if title == '' or body == '' then return Util.fail('Titel und Beschreibung dürfen nicht leer sein.') end
    if not CATS[p.cat] or not price then return Util.fail('Die Angaben sind unvollständig.') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_ads WHERE owner = ? AND date > ?', { ctx.owner, Util.now() - cfg.days * 86400000 }) or 0) >= cfg.max then return Util.fail(('Mehr als %d Anzeigen gleichzeitig gehen nicht.'):format(cfg.max)) end
    if cfg.price > 0 and not Lib.take(ctx.xPlayer, cfg.price, 'Kleinanzeige') then return Util.fail(('Eine Anzeige kostet %d $.'):format(cfg.price)) end
    local img = p.photo and p.photo ~= '' and MySQL.scalar.await('SELECT img FROM matrisv_tablet_photos WHERE id = ? AND owner = ?', { Lib.int(p.photo, 1, 4294967295) or 0, ctx.owner }) or ''
    Mail.address(ctx.owner)
    local id = MySQL.insert.await("INSERT INTO matrisv_tablet_ads (owner, name, cat, title, body, price, img, date) VALUES (?, ?, ?, ?, ?, ?, NULLIF(?, ''), ?)",
        { ctx.owner, p.cat == 'jobs' and Lib.isBoss(ctx.xPlayer.getJob()) and ctx.xPlayer.getJob().label or Lib.name(ctx.owner), p.cat, title, body, price, img, Util.now() })
    Lib.pushAll('ads')
    return { id = tostring(id) }
end)

Router.register('ads:delete', { ownerOnly = true }, function(ctx, p)
    if MySQL.update.await('DELETE FROM matrisv_tablet_ads WHERE id = ? AND (owner = ? OR ?)', { Lib.id(p) or 0, ctx.owner, Lib.isAdmin(ctx.xPlayer) and 1 or 0 }) ~= 1 then return Util.fail('Diese Anzeige kannst du nicht löschen.') end
    Lib.pushAll('ads')
end)
