-- Kameras aus der Config, Drohnen einzelner Jobs und selbst angebrachte Kameras
-- Eigene Kameras eintragen: im Spiel hinstellen, umsehen und den Befehl tabletkamera eingeben (siehe README).
local cfg = Lib.config('Cameras', { own = 2, list = {
    { name = 'Pacific Standard Bank', group = 'Geschäfte', info = 'Schalterhalle', x = 257.45, y = 210.07, z = 109.08, rx = -25.0, rz = 28.05 },
    { name = 'Pacific Standard Bank, Tresor', group = 'Geschäfte', info = 'Vorraum', x = 252.27, y = 225.52, z = 103.99, rx = -35.0, rz = -74.87, jobs = { 'police' } },
    { name = 'Juwelier Vangelico', group = 'Geschäfte', info = 'Verkaufsraum', x = -620.3, y = -224.31, z = 40.23, rx = -35.0, rz = 165.78 },
    { name = '24/7 Strawberry', group = 'Geschäfte', info = 'Kasse', x = 23.89, y = -1342.44, z = 31.67, rx = -35.0, rz = -142.92 },
    { name = '24/7 Vinewood', group = 'Geschäfte', info = 'Kasse', x = 383.4, y = 328.92, z = 105.54, rx = -35.0, rz = 118.59 },
    { name = 'LTD Grove Street', group = 'Geschäfte', info = 'Kasse', x = -53.14, y = -1746.71, z = 31.55, rx = -35.0, rz = -168.92 },
    { name = 'LTD Mirror Park', group = 'Geschäfte', info = 'Kasse', x = 1151.93, y = -320.39, z = 71.33, rx = -35.0, rz = -119.45 },
    { name = 'Legion Square', group = 'Öffentlich', info = 'Blick nach Süden', x = 196.0, y = -876.0, z = 45.0, rx = -20.0, rz = 180.0 },
    { name = 'Mission Row', group = 'Öffentlich', info = 'Haupteingang', x = 408.0, y = -999.0, z = 40.0, rx = -18.0, rz = -65.0 },
    { name = 'Drohne', group = 'Drohnen', info = 'Startet an deinem Standort', drone = true, jobs = { 'police', 'reporter' } },
} })

local function allowed(c, job)
    return not c.jobs or job and (Lib.has(c.jobs, job.name) or Lib.has(c.jobs, Lib.kind(job.name)))
end

Router.provide('cameras', function(owner, ctx)
    local job, out = Lib.worker(ctx), {}
    for i, c in ipairs(cfg.list) do
        if allowed(c, job) then out[#out + 1] = { id = 'c' .. i, name = c.name, group = c.group, info = c.info, x = c.x, y = c.y, z = c.z, rx = c.rx, rz = c.rz, fov = c.fov, drone = c.drone } end
    end
    for _, c in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_cams WHERE owner = ? OR job = ? ORDER BY id', { owner, job and job.name or '' }) or {}) do
        out[#out + 1] = { id = 'o' .. c.id, name = c.name, group = c.job and 'Fraktion' or 'Meine Kameras', info = 'Eigene Kamera', x = c.x, y = c.y, z = c.z, rx = -18.0, rz = c.heading, mine = c.owner == owner }
    end
    return out
end)

Router.register('cameras:add', { ownerOnly = true }, function(ctx, p)
    local name = Lib.line(p.name, 40)
    if name == '' then return Util.fail('Der Name fehlt.') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_cams WHERE owner = ?', { ctx.owner }) or 0) >= cfg.own then return Util.fail(('Du kannst höchstens %d eigene Kameras anbringen.'):format(cfg.own)) end
    local job = p.team and Lib.worker(ctx) or nil
    if job and not Lib.isBoss(job) then return Util.fail('Kameras für die Fraktion bringt nur die Leitung an.') end
    local ped = GetPlayerPed(ctx.source)
    local c = GetEntityCoords(ped)
    MySQL.insert.await("INSERT INTO matrisv_tablet_cams (owner, job, name, x, y, z, heading) VALUES (?, NULLIF(?, ''), ?, ?, ?, ?, ?)", { ctx.owner, job and job.name or '', name, c.x, c.y, c.z + 1.6, GetEntityHeading(ped) })
    return { data = Router.collect(ctx, { cameras = true }) }
end)

Router.register('cameras:remove', { ownerOnly = true }, function(ctx, p)
    local id = Lib.int(tostring(p.id):match('^o(%d+)$'), 1, 4294967295)
    MySQL.update.await('DELETE FROM matrisv_tablet_cams WHERE id = ? AND owner = ?', { id or 0, ctx.owner })
    return { data = Router.collect(ctx, { cameras = true }) }
end)
