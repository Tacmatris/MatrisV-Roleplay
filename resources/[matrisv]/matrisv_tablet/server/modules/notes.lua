-- Notizen hängen am Besitzer des Tablets, nicht an der Person, die es gerade hält
Router.provide('notes', function(owner)
    local out = {}
    for _, n in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_notes WHERE owner = ? ORDER BY updated DESC', { owner }) or {}) do
        out[#out + 1] = { id = n.id, title = n.title, body = n.body, list = Util.decode(n.list) or {}, date = n.updated }
    end
    return out
end)

local function validId(id) return type(id) == 'string' and #id <= 32 and id:match('^%w+$') end

Router.register('notes:save', {}, function(ctx, p)
    if not validId(p.id) then return Util.fail('Diese Notiz lässt sich nicht speichern.') end
    local list = {}
    for i, e in ipairs(type(p.list) == 'table' and p.list or {}) do
        if i > 100 then break end
        if type(e) == 'table' then list[#list + 1] = { t = Util.text(e.t, 120), done = e.done == true } end
    end
    local known = MySQL.scalar.await('SELECT 1 FROM matrisv_tablet_notes WHERE owner = ? AND id = ?', { ctx.owner, p.id })
    if not known and (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_notes WHERE owner = ?', { ctx.owner }) or 0) >= Config.MaxNotes then
        return Util.fail('Der Speicher für Notizen ist voll. Lösche zuerst eine alte.')
    end
    MySQL.query.await([[INSERT INTO matrisv_tablet_notes (owner, id, title, body, list, updated) VALUES (?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE title = VALUES(title), body = VALUES(body), list = VALUES(list), updated = VALUES(updated)]],
        { ctx.owner, p.id, Util.text(p.title, 80), Util.text(p.body, 8000), json.encode(list), Util.now() })
end)

Router.register('notes:delete', {}, function(ctx, p)
    if not validId(p.id) then return Util.fail('Diese Notiz gibt es nicht.') end
    MySQL.update.await('DELETE FROM matrisv_tablet_notes WHERE owner = ? AND id = ?', { ctx.owner, p.id })
end)
