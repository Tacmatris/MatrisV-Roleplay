-- Webseiten der Fraktionen: Der Chef hinterlegt einen echten Link, alle sehen ihn als QR-Code
-- Vorgaben, falls eine ältere config.lua ohne Config.Links im Einsatz ist
local cfg = { maxPerJob = 5, grades = { 'boss' }, exclude = { 'unemployed' }, blocked = {}, adminGroups = { 'admin', 'superadmin' } }
for k, v in pairs(Config.Links or {}) do cfg[k] = v end

MySQL.ready(function()
    MySQL.query.await(LoadResourceFile(GetCurrentResourceName(), 'sql/links.sql'))
end)

local function has(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

local function isAdmin(xPlayer) return has(cfg.adminGroups, xPlayer.getGroup()) end

local function canAdd(xPlayer)
    local job = xPlayer.getJob()
    return not has(cfg.exclude, job.name) and (has(cfg.grades, job.grade_name) or isAdmin(xPlayer))
end

local function rows()
    return MySQL.query.await('SELECT * FROM matrisv_tablet_links ORDER BY label, id LIMIT 200') or {}
end

-- mine = darf ändern und löschen
local function view(list, xPlayer)
    local out, add, admin, job = {}, canAdd(xPlayer), isAdmin(xPlayer), xPlayer.getJob().name
    for _, l in ipairs(list) do
        out[#out + 1] = { id = l.id, label = l.label, title = l.title, url = l.url, mine = admin or (add and l.job == job) }
    end
    return { canAdd = add, list = out }
end

Router.provide('links', function(_, ctx) return view(rows(), ctx.xPlayer) end)

local function pushAll()
    local list = rows()
    for source, ses in pairs(Device.sessions) do
        local xPlayer = ses.active and ses.unlocked and ESX.GetPlayerFromId(source)
        if xPlayer then TriggerClientEvent('matrisv_tablet:data', source, { links = view(list, xPlayer) }) end
    end
end

-- Nur echte Domains mit https. Keine IP-Adressen, Zugangsdaten oder Ports.
local function checkUrl(v)
    local url = Util.trim(type(v) == 'string' and v or '')
    if #url > 300 then return nil, 'Die Adresse ist zu lang.' end
    if url:find('[%c%s"\'<>\\`]') then return nil, 'Die Adresse enthält ungültige Zeichen.' end
    local host, rest = url:match('^https://([%w%.%-]+)(.*)$')
    if not host or not host:find('^%w') or not host:find('%.%a[%w%-]*%w$') or host:find('%.%.') or not (rest == '' or rest:find('^[/?#]')) then
        return nil, 'Trag eine Adresse mit https:// ein, zum Beispiel https://deine-seite.de.'
    end
    host = host:lower()
    for _, b in ipairs(cfg.blocked) do
        b = b:lower()
        if host == b or host:sub(-#b - 1) == '.' .. b then return nil, 'Diese Webseite ist auf dem Server gesperrt.' end
    end
    return url
end

Router.register('links:save', { ownerOnly = true }, function(ctx, p)
    if not canAdd(ctx.xPlayer) then return Util.fail('Webseiten hinterlegt nur die Leitung deiner Fraktion.') end
    local title = Util.trim(Util.text(p.title, 40))
    if title == '' then return Util.fail('Der Name fehlt.') end
    local url, err = checkUrl(p.url)
    if not url then return Util.fail(err) end

    local job, id = ctx.xPlayer.getJob(), math.tointeger(tonumber(p.id))
    if id then
        local l = MySQL.single.await('SELECT job FROM matrisv_tablet_links WHERE id = ?', { id })
        if not l then return Util.fail('Diese Webseite gibt es nicht mehr.') end
        if l.job ~= job.name and not isAdmin(ctx.xPlayer) then return Util.fail('Diese Webseite gehört einer anderen Fraktion.') end
        MySQL.update.await('UPDATE matrisv_tablet_links SET title = ?, url = ? WHERE id = ?', { title, url, id })
    else
        local n = MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_links WHERE job = ?', { job.name }) or 0
        if n >= cfg.maxPerJob then return Util.fail(('Deine Fraktion hat schon %d Webseiten. Lösch zuerst eine.'):format(n)) end
        id = MySQL.insert.await('INSERT INTO matrisv_tablet_links (job, label, title, url, created_by) VALUES (?, ?, ?, ?, ?)',
            { job.name, job.label, title, url, ctx.owner })
        if not id then return Util.fail('Die Webseite ließ sich nicht speichern.') end
    end
    pushAll()
    return { id = id }
end)

Router.register('links:delete', { ownerOnly = true }, function(ctx, p)
    local id = math.tointeger(tonumber(p.id))
    local l = id and MySQL.single.await('SELECT job FROM matrisv_tablet_links WHERE id = ?', { id })
    if not l then return Util.fail('Diese Webseite gibt es nicht mehr.') end
    if not isAdmin(ctx.xPlayer) and not (canAdd(ctx.xPlayer) and l.job == ctx.xPlayer.getJob().name) then
        return Util.fail('Diese Webseite gehört einer anderen Fraktion.')
    end
    MySQL.update.await('DELETE FROM matrisv_tablet_links WHERE id = ?', { id })
    pushAll()
end)
