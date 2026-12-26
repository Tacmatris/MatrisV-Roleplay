-- Weazel News: Artikel, Eilmeldungen und ein Livestream (Link zu YouTube oder Twitch)
local cfg = Lib.config('News', { max = 60 })
local live

local function reporter(ctx)
    local job = Lib.worker(ctx)
    return job and Lib.kind(job.name) == 'reporter' and job or nil
end

local function view(owner, ctx)
    local out, job = {}, reporter(ctx)
    local newest = Util.now() - 6 * 3600000
    for i, a in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_news ORDER BY id DESC LIMIT ?', { cfg.max }) or {}) do
        out[i] = { id = tostring(a.id), title = a.title, cat = a.cat, author = a.author, body = a.body, img = a.img, date = a.date, breaking = a.cat == 'Eilmeldung' and a.date > newest, mine = job and (a.owner == owner or Lib.isBoss(job)) or nil }
    end
    return out
end
Router.provide('news', view)
Router.provide('newsroom', function(_, ctx) return { reporter = reporter(ctx) ~= nil, live = live } end)

local CATS = { 'Stadt', 'Wirtschaft', 'Sport', 'Eilmeldung' }
Router.register('news:publish', { ownerOnly = true }, function(ctx, p)
    if not reporter(ctx) then return Util.fail('Artikel schreibt nur die Redaktion.') end
    local title, body = Lib.line(p.title, 120), Util.trim(Util.text(p.body, 6000))
    if title == '' or body == '' then return Util.fail('Überschrift und Text dürfen nicht leer sein.') end
    if Util.limited(ctx.source, 'news', 3, 120) then return Util.fail('Warte einen Moment bis zum nächsten Artikel.') end
    local img = p.photo and p.photo ~= '' and MySQL.scalar.await('SELECT img FROM matrisv_tablet_photos WHERE id = ? AND owner = ?', { Lib.int(p.photo, 1, 4294967295) or 0, ctx.owner }) or ''
    local cat = Lib.has(CATS, p.cat) and p.cat or 'Stadt'
    local id = MySQL.insert.await("INSERT INTO matrisv_tablet_news (owner, author, title, cat, body, img, date) VALUES (?, ?, ?, ?, ?, NULLIF(?, ''), ?)", { ctx.owner, Lib.name(ctx.owner), title, cat, body, img, Util.now() })
    if cat == 'Eilmeldung' then
        for _, x in pairs(Lib.players()) do Lib.notify(x.source, { app = 'news', icon = 'megaphone', color = '#c62832', title = 'Weazel News Eilmeldung', text = title, param = { sel = tostring(id) } }) end
    end
    Lib.pushAll('news')
    return { id = tostring(id) }
end)

Router.register('news:delete', { ownerOnly = true }, function(ctx, p)
    local job = reporter(ctx)
    if not job then return Util.fail('Das darf nur die Redaktion.') end
    if MySQL.update.await('DELETE FROM matrisv_tablet_news WHERE id = ? AND (owner = ? OR ?)', { Lib.id(p) or 0, ctx.owner, Lib.isBoss(job) and 1 or 0 }) ~= 1 then return Util.fail('Diesen Artikel kannst du nicht löschen.') end
    Lib.pushAll('news')
end)

Router.register('news:live', { ownerOnly = true }, function(ctx, p)
    if not reporter(ctx) then return Util.fail('Das darf nur die Redaktion.') end
    if not p.url then live = nil
    else
        local url, title = Util.trim(Util.text(p.url, 300)), Lib.line(p.title, 80)
        if not url:match('^https://[%w%.%-]+/[^%s"\'<>\\]*$') then return Util.fail('Der Link muss mit https:// beginnen.') end
        live = { url = url, title = title ~= '' and title or 'Weazel News Live', by = Lib.name(ctx.owner), date = Util.now() }
        for _, x in pairs(Lib.players()) do Lib.notify(x.source, { app = 'news', icon = 'broadcast', color = '#8f1420', title = 'Weazel News ist live', text = live.title, param = { live = true } }) end
    end
    Lib.pushAll('newsroom')
end)
