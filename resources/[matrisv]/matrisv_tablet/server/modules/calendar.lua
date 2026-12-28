-- Kalender: eigene Termine und Einsatzpläne, die die Leitung für die ganze Fraktion einträgt
local LENS, COLORS = { min = 5, max = 1440 }, { own = '#5a57b0', job = '#2867a8' }

Router.provide('calendar', function(owner, ctx)
    local job = Lib.worker(ctx)
    local out = {}
    for _, k in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_calendar WHERE (owner = ? OR job = ?) AND date > ? ORDER BY date LIMIT 300', { owner, job and job.name or '', Util.now() - 40 * 86400000 }) or {}) do
        out[#out + 1] = { id = k.id, title = k.title, date = k.date, len = k.len, where = k.place, color = k.color, remind = k.remind, team = k.job ~= nil, mine = k.owner == owner }
    end
    return out
end)

Router.register('calendar:save', {}, function(ctx, p)
    local title = Lib.line(p.title, 80)
    local date, len, remind = Lib.int(p.date, 1, 1e14), Lib.int(p.len, LENS.min, LENS.max), Lib.int(p.remind, 0, 1440)
    if title == '' then return Util.fail('Der Titel fehlt.') end
    if type(p.id) ~= 'string' or #p.id > 32 or not p.id:match('^%w+$') or not date or not len or not remind then return Util.fail('Die Angaben sind unvollständig.') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_calendar WHERE owner = ? AND date > ?', { ctx.owner, Util.now() }) or 0) >= 100 then return Util.fail('Dein Kalender ist voll. Lösche zuerst alte Termine.') end
    local job
    if p.team then
        job = Lib.worker(ctx)
        if not job or not Lib.isBoss(job) then return Util.fail('Termine für alle trägt nur die Leitung ein.') end
    end
    MySQL.query.await([[INSERT INTO matrisv_tablet_calendar (owner, id, job, title, date, len, place, color, remind) VALUES (?, ?, NULLIF(?, ''), ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE title = VALUES(title), date = VALUES(date), len = VALUES(len), place = VALUES(place), remind = VALUES(remind)]],
        { ctx.owner, p.id, job and job.name or '', title, date, len, Lib.line(p.where, 80), job and COLORS.job or COLORS.own, remind })
    if job then
        for _, x in pairs(ESX.GetExtendedPlayers('job', job.name)) do
            if x.source ~= ctx.source then Lib.notify(x.source, { app = 'calendar', icon = 'calendar-blank', color = COLORS.job, title = 'Neuer Termin: ' .. title, text = job.label }) end
        end
        Lib.pushAll('calendar', function(x) return x.getJob().name == job.name end)
    end
end)

Router.register('calendar:delete', {}, function(ctx, p)
    if type(p.id) ~= 'string' then return Util.fail('Diesen Termin gibt es nicht.') end
    local job = Lib.worker(ctx)
    local boss = job and Lib.isBoss(job) and job.name or ''
    if MySQL.update.await('DELETE FROM matrisv_tablet_calendar WHERE id = ? AND (owner = ? OR job = ?)', { p.id, ctx.owner, boss }) < 1 then return Util.fail('Diesen Termin kannst du nicht löschen.') end
    if job then Lib.pushAll('calendar', function(x) return x.getJob().name == job.name end) end
end)
