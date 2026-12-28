-- Mail: Jeder Charakter bekommt vorname.nachname@..., jede Fraktion jobname@... (geht an die Leitung)
local cfg = Lib.config('Mail', { domain = 'ls-mail.sa', max = 200 })
Mail = {}

local UML = { ['ä'] = 'ae', ['ö'] = 'oe', ['ü'] = 'ue', ['Ä'] = 'ae', ['Ö'] = 'oe', ['Ü'] = 'ue', ['ß'] = 'ss', ['é'] = 'e', ['è'] = 'e', ['á'] = 'a', ['à'] = 'a', ['ç'] = 'c', ['ñ'] = 'n' }
local function slug(s)
    for k, v in pairs(UML) do s = s:gsub(k, v) end
    return (s:lower():gsub('[^%w]+', '.'):gsub('^%.+', ''):gsub('%.+$', '')):sub(1, 50)
end

function Mail.address(owner)
    local found = MySQL.scalar.await('SELECT address FROM matrisv_tablet_mailboxes WHERE owner = ?', { owner })
    if found then return found end
    local name = slug(Lib.name(owner))
    if not name:find('%.') then name = name .. '.sa' end -- ohne Punkt sind Adressen den Fraktionen vorbehalten
    for i = 1, 50 do
        local address = ('%s%s@%s'):format(name, i > 1 and i or '', cfg.domain)
        MySQL.update.await('INSERT IGNORE INTO matrisv_tablet_mailboxes (owner, address) VALUES (?, ?)', { owner, address })
        found = MySQL.scalar.await('SELECT address FROM matrisv_tablet_mailboxes WHERE owner = ?', { owner })
        if found then return found end
    end
end

-- Empfänger zu einer Adresse: ein Charakter oder die Leitung einer Fraktion
local function receivers(address)
    local owner = MySQL.scalar.await('SELECT owner FROM matrisv_tablet_mailboxes WHERE address = ?', { address })
    if owner then return { owner } end
    local job = address:match('^([%w_%-]+)@' .. cfg.domain:gsub('%p', '%%%0') .. '$')
    if not job then return {} end
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT u.identifier FROM users u JOIN job_grades g ON g.job_name = u.job AND g.grade = u.job_grade WHERE u.job = ? AND g.name IN (?) LIMIT 20', { job, Config.Base.bossGrades }) or {}) do out[#out + 1] = r.identifier end
    return out
end

local function insert(owner, box, m, seen)
    MySQL.insert.await('INSERT INTO matrisv_tablet_mails (owner, box, sender, address, receiver, subject, body, files, date, seen) VALUES (?, ?, ?, ?, ?, ?, ?, NULLIF(?, \'\'), ?, ?)',
        { owner, box, m.from, m.addr, m.to, m.subject, m.body, m.files and #m.files > 0 and json.encode(m.files) or '', Util.now(), seen and 1 or 0 })
    -- Die ältesten Mails weichen, wenn das Postfach voll ist
    local n = MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_mails WHERE owner = ?', { owner }) or 0
    if n > cfg.max then MySQL.update.await('DELETE FROM matrisv_tablet_mails WHERE owner = ? ORDER BY date, id LIMIT ?', { owner, n - cfg.max }) end
end

-- Stellt eine Mail direkt zu. m = { from, addr, subject, body, files }
function Mail.deliver(owner, m)
    m.from, m.addr = m.from or 'Stadt Los Santos', m.addr or 'info@' .. cfg.domain
    m.subject, m.body = m.subject or 'Ohne Betreff', m.body or ''
    m.to = m.to or Mail.address(owner)
    insert(owner, 'in', m)
    Lib.pushOwner(owner, 'mails')
    Lib.notifyOwner(owner, { app = 'mail', icon = 'envelope-simple', color = '#1d5fc0', title = m.from, text = m.subject })
end

Router.provide('mails', function(owner)
    local out = {}
    for _, m in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_mails WHERE owner = ? ORDER BY date DESC, id DESC', { owner }) or {}) do
        local files = {}
        for i, f in ipairs(Util.decode(m.files) or {}) do files[i] = f.name end
        out[#out + 1] = { id = tostring(m.id), box = m.box, from = m.sender, addr = m.address, to = m.receiver, subject = m.subject, body = m.body, date = m.date, read = Lib.yes(m.seen), files = files }
    end
    return out
end)

Router.register('mail:send', {}, function(ctx, p)
    if Util.limited(ctx.source, 'mail', 6, 60) then return Util.fail('Du schreibst sehr schnell. Warte einen Moment.') end
    local to = Util.trim(Util.text(p.to, 90)):lower()
    local subject, body = Lib.line(p.subject, 120), Util.trim(Util.text(p.body, 4000))
    if subject == '' or body == '' then return Util.fail('Betreff und Nachricht dürfen nicht leer sein.') end
    local list = receivers(to)
    if #list == 0 then return Util.fail('Diese Adresse gibt es nicht.') end
    local files = {}
    if p.file and p.file ~= '' then
        files[1] = Files.copy(ctx.owner, p.file)
        if not files[1] then return Util.fail('Den Anhang gibt es nicht mehr.') end
    end
    local m = { from = Lib.name(ctx.owner), addr = Mail.address(ctx.owner), to = to, subject = subject, body = body, files = files }
    insert(ctx.owner, 'out', m, true)
    for _, owner in ipairs(list) do Mail.deliver(owner, m) end
    return { data = Router.collect(ctx, { mails = true }) }
end)

Router.register('mail:read', {}, function(ctx, p)
    MySQL.update.await('UPDATE matrisv_tablet_mails SET seen = 1 WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
end)

Router.register('mail:move', {}, function(ctx, p)
    if p.box ~= 'in' and p.box ~= 'archive' then return Util.fail('Diesen Ordner gibt es nicht.') end
    MySQL.update.await('UPDATE matrisv_tablet_mails SET box = ? WHERE id = ? AND owner = ?', { p.box, Lib.id(p) or 0, ctx.owner })
end)

Router.register('mail:delete', {}, function(ctx, p)
    MySQL.update.await('DELETE FROM matrisv_tablet_mails WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
end)

-- Anhang in die eigenen Dateien übernehmen
Router.register('mail:keep', {}, function(ctx, p)
    local files = Util.decode(MySQL.scalar.await('SELECT files FROM matrisv_tablet_mails WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })) or {}
    local f = files[Lib.int(p.index, 1, 20) or 0]
    if not f then return Util.fail('Diesen Anhang gibt es nicht mehr.') end
    local id, err = Files.add(ctx.owner, f, 'Dokumente')
    if not id then return Util.fail(err) end
    return { id = id, data = Router.collect(ctx, { files = true }) }
end)

-- exports.matrisv_tablet:SendMail(source oder identifier, { from, addr, subject, body })
exports('SendMail', function(who, m)
    local x = type(who) == 'number' and ESX.GetPlayerFromId(who)
    local owner = x and x.identifier or type(who) == 'string' and who
    if not owner or type(m) ~= 'table' then return false end
    Mail.deliver(owner, { from = Lib.line(m.from, 100) ~= '' and Lib.line(m.from, 100) or nil, addr = m.addr and Lib.line(m.addr, 90) or nil, subject = Lib.line(m.subject, 120), body = Util.text(m.body, 4000) })
    return true
end)
