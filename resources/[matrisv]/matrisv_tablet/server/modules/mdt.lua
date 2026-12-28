-- MDT: Akten, Fahndungen und Strafzettel (Polizei), Patientenakten (Rettungsdienst), Kostenvoranschläge (Werkstatt)
local cfg = Lib.config('MDT', { hourRate = 120, wantedDays = 30, fines = {
    { 'Geschwindigkeit bis 20 km/h', 120 }, { 'Geschwindigkeit über 30 km/h', 480 }, { 'Rotlichtverstoß', 260 }, { 'Fahren ohne Führerschein', 1200 },
    { 'Falschparken', 80 }, { 'Fahrerflucht', 1500 }, { 'Beleidigung', 400 }, { 'Körperverletzung', 2500 }, { 'Diebstahl', 1800 },
    { 'Widerstand gegen Beamte', 1800 }, { 'Illegaler Waffenbesitz', 5000 }, { 'Raub', 10000 },
} })
MDT = {}
local BLOOD = { '0+', 'A+', 'B+', '0−', 'A−', 'AB+', 'B−', 'AB−' }
local KINDS = { police = true, ambulance = true, mechanic = true }
local issued = {} -- zuletzt ausgestellte Strafzettel je Fraktion

-- Rückgabe: Art der Einheit, Job. Alles im MDT gehört dem Besitzer des Tablets.
local function unit(ctx, kind)
    local job = Lib.worker(ctx)
    local k = job and Lib.kind(job.name)
    if not KINDS[k] or kind and k ~= kind then return nil end
    return k, job
end
local DENIED = 'Dafür hast du keine Berechtigung.'

local fineList
local function fines()
    if fineList then return fineList end
    local ok, rows = pcall(MySQL.query.await, 'SELECT label, amount FROM fine_types ORDER BY category, id LIMIT 120')
    fineList = {}
    for _, r in ipairs(ok and rows or {}) do fineList[#fineList + 1] = { r.label, r.amount } end
    if #fineList == 0 then fineList = cfg.fines end
    return fineList
end

local function wanted()
    local out = {}
    for _, w in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_wanted WHERE date > ? ORDER BY id DESC LIMIT 100', { Util.now() - cfg.wantedDays * 86400000 }) or {}) do
        out[#out + 1] = { id = tostring(w.id), name = w.name, crime = w.crime, danger = w.danger, reward = w.reward, seen = w.seen, by = w.author, date = w.date }
    end
    return out
end
MDT.wanted = wanted

local function quote(q)
    return { id = tostring(q.id), no = 'KV-' .. (100 + q.id), customer = q.customer, plate = q.plate, items = Util.decode(q.items) or {}, sum = q.amount, state = q.state, date = q.date, from = q.label }
end
local function quotes(job)
    local out = {}
    for _, q in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_quotes WHERE job = ? ORDER BY id DESC LIMIT 60', { job }) or {}) do out[#out + 1] = quote(q) end
    return out
end

local function summary(u, wantedNames)
    local name = Util.trim(('%s %s'):format(u.firstname or '', u.lastname or ''))
    return { id = Persons.token(u.identifier), no = Persons.number(u), name = name ~= '' and name or 'Unbekannt', wanted = wantedNames[name:lower()] and true or false }
end
local function wantedNames(list)
    local map = {}
    for _, w in ipairs(list) do map[w.name:lower()] = w end
    return map
end

-- Eine Person mit allem, was die Einheit sehen darf
local function person(kind, id)
    local u = MySQL.single.await('SELECT * FROM users WHERE identifier = ?', { id })
    if not u then return nil end
    local names = wantedNames(wanted())
    local p = summary(u, names)
    local w = names[p.name:lower()]
    p.dob, p.note, p.records, p.files, p.cars, p.full = Util.date(u.dateofbirth), w and w.crime or '', {}, {}, {}, true
    p.job = MySQL.scalar.await('SELECT label FROM jobs WHERE name = ?', { u.job }) or u.job
    for _, r in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_records WHERE subject = ? AND kind IN (?) ORDER BY id DESC LIMIT 100', { id, { kind, kind .. '_file' } }) or {}) do
        if r.kind == kind then p.records[#p.records + 1] = { id = tostring(r.id), what = r.what, info = r.info, by = r.author, date = r.date }
        else local f = Util.decode(r.file) if f then f.by, f.date = r.author, r.date p.files[#p.files + 1] = f end end
    end
    if kind == 'ambulance' then
        local m = MySQL.single.await('SELECT blood, allergy FROM matrisv_tablet_medical WHERE owner = ?', { id })
        local h = tonumber(p.id:sub(-4), 16) or 0
        p.med = { blood = m and m.blood or BLOOD[h % #BLOOD + 1], allergy = m and m.allergy or 'Keine bekannt' }
        p.wanted, p.note = nil, nil
    else
        for _, c in ipairs(MySQL.query.await('SELECT plate FROM owned_vehicles WHERE owner = ? LIMIT 50', { id }) or {}) do p.cars[#p.cars + 1] = Util.trim(c.plate) end
        for _, l in ipairs(MySQL.query.await('SELECT type FROM user_licenses WHERE owner = ?', { id }) or {}) do p.licenses = (p.licenses and p.licenses .. ', ' or '') .. l.type end
        p.evidence = kind == 'police' and Proof.person(id) or nil
    end
    return p
end

Router.provide('mdt', function(_, ctx)
    local kind, job = unit(ctx)
    if not kind then return nil end
    local out = { kind = kind, label = job.label, people = {}, rate = cfg.hourRate }
    if kind == 'police' then
        out.wanted, out.fines, out.issued = wanted(), fines(), issued[job.name] or {}
        out.objections = Fines and Fines.objections() or {}
        out.evidence = Proof.ready()
    elseif kind == 'mechanic' then out.quotes = quotes(job.name) end
    return out
end)

local function refresh(kind, what) Lib.pushAll(what or 'mdt', function(x) return Lib.kind(x.getJob().name) == kind end) end
local function mdt(ctx) return Router.collect(ctx, { mdt = true }) end

-- Akten ----------------------------------------------------------------------
Router.register('mdt:search', { ownerOnly = true }, function(ctx, p)
    local kind = unit(ctx)
    if not kind then return Util.fail(DENIED) end
    local q = Lib.line(p.q, 60)
    if #q < 2 then return { people = {} } end
    local like = '%' .. q:gsub('[%%_\\]', '\\%0') .. '%'
    -- Halter und Ausweisnummern einzeln suchen: Tabellen von ESX und Tablet können verschiedene Sortierungen haben
    local ids = { '' }
    for _, v in ipairs(MySQL.query.await('SELECT owner FROM owned_vehicles WHERE plate LIKE ? LIMIT 25', { like }) or {}) do ids[#ids + 1] = v.owner end
    for _, t in ipairs(MySQL.query.await("SELECT owner FROM matrisv_tablets WHERE REPLACE(serial, '-', '') LIKE ? LIMIT 25", { (like:upper():gsub('SA%-', 'MV'):gsub('%-', '')) }) or {}) do ids[#ids + 1] = t.owner end
    local rows = MySQL.query.await("SELECT * FROM users WHERE CONCAT_WS(' ', firstname, lastname) LIKE ? OR identifier IN (?) ORDER BY firstname LIMIT 25", { like, ids }) or {}
    local names, out = wantedNames(wanted()), {}
    for _, u in ipairs(rows) do out[#out + 1] = summary(u, kind == 'ambulance' and {} or names) end
    return { people = out }
end)

Router.register('mdt:person', { ownerOnly = true }, function(ctx, p)
    local kind = unit(ctx)
    local id = kind and Persons.find(p.id)
    local r = id and person(kind, id)
    return r and { person = r } or Util.fail(kind and 'Diese Akte gibt es nicht. Such noch einmal.' or DENIED)
end)

local function record(subject, kind, what, info, author, file)
    MySQL.insert.await("INSERT INTO matrisv_tablet_records (subject, kind, what, info, author, file, date) VALUES (?, ?, ?, ?, ?, NULLIF(?, ''), ?)", { subject, kind, what, info, author, file or '', Util.now() })
end

Router.register('mdt:record', { ownerOnly = true }, function(ctx, p)
    local kind = unit(ctx)
    if kind ~= 'police' and kind ~= 'ambulance' then return Util.fail(DENIED) end
    local id, what = Persons.find(p.id), Lib.line(p.what, 160)
    if not id then return Util.fail('Diese Akte gibt es nicht. Such noch einmal.') end
    if what == '' then return Util.fail('Der Eintrag ist leer.') end
    record(id, kind, what, Util.trim(Util.text(p.info, 500)), Lib.name(ctx.owner))
    return { person = person(kind, id) }
end)

Router.register('mdt:unrecord', { ownerOnly = true }, function(ctx, p)
    local kind, job = unit(ctx)
    if not kind or not Lib.isBoss(job) then return Util.fail('Einträge löscht nur die Leitung.') end
    local id = Persons.find(p.person)
    MySQL.update.await('DELETE FROM matrisv_tablet_records WHERE id = ? AND kind = ? AND subject = ?', { Lib.id(p) or 0, kind, id or '' })
    return { person = id and person(kind, id) }
end)

Router.register('mdt:medical', { ownerOnly = true }, function(ctx, p)
    if unit(ctx) ~= 'ambulance' then return Util.fail(DENIED) end
    local id, allergy = Persons.find(p.id), Lib.line(p.allergy, 120)
    if not id or not Lib.has(BLOOD, p.blood) then return Util.fail('Die Angaben sind unvollständig.') end
    MySQL.query.await('INSERT INTO matrisv_tablet_medical (owner, blood, allergy) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE blood = VALUES(blood), allergy = VALUES(allergy)', { id, p.blood, allergy ~= '' and allergy or 'Keine bekannt' })
    return { person = person('ambulance', id) }
end)

-- Datei aus der Dateien-App in eine Akte legen
Router.register('files:attach', { ownerOnly = true }, function(ctx, p)
    local kind = unit(ctx)
    if not kind then return Util.fail(DENIED) end
    local id, f = Persons.find(p.person), Files.copy(ctx.owner, p.file)
    if not id or not f then return Util.fail('Akte oder Datei gibt es nicht mehr.') end
    record(id, kind .. '_file', Util.text(f.name, 160), '', Lib.name(ctx.owner), json.encode(f))
end)

-- Fahndungen -----------------------------------------------------------------
Router.register('mdt:wanted', { ownerOnly = true }, function(ctx, p)
    if unit(ctx) ~= 'police' then return Util.fail(DENIED) end
    local name, crime, reward = Lib.line(p.name, 100), Lib.line(p.crime, 200), Lib.int(p.reward or 0, 0, 10000000)
    if name == '' or crime == '' or not reward then return Util.fail('Name und Grund dürfen nicht leer sein.') end
    MySQL.insert.await('INSERT INTO matrisv_tablet_wanted (name, crime, danger, reward, seen, author, date) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { name, crime, p.danger == 'hoch' and 'hoch' or 'mittel', reward, 'Noch keine Sichtung', Lib.name(ctx.owner), Util.now() })
    refresh('police')
    return { data = mdt(ctx) }
end)

Router.register('mdt:unwanted', { ownerOnly = true }, function(ctx, p)
    if unit(ctx) ~= 'police' then return Util.fail(DENIED) end
    MySQL.update.await('DELETE FROM matrisv_tablet_wanted WHERE id = ?', { Lib.id(p) or 0 })
    refresh('police')
    return { data = mdt(ctx) }
end)

Router.register('mdt:alert', { ownerOnly = true }, function(ctx, p)
    if unit(ctx) ~= 'police' then return Util.fail(DENIED) end
    local w = MySQL.single.await('SELECT * FROM matrisv_tablet_wanted WHERE id = ?', { Lib.id(p) or 0 })
    if not w then return Util.fail('Diese Fahndung gibt es nicht mehr.') end
    if Util.limited(ctx.source, 'alert', 3, 60) then return Util.fail('Warte einen Moment, bevor du noch einmal alarmierst.') end
    Lib.eachKind('police', function(x) Lib.notify(x.source, { app = 'mdt', icon = 'crosshair', color = '#c62832', title = 'Fahndung: ' .. w.name, text = w.crime, critical = true, param = { tab = 'wanted', sel = tostring(w.id) } }) end)
end)

-- Strafzettel gehen als Rechnung an die Person, das Geld in die Kasse der Fraktion
Router.register('mdt:fine', { ownerOnly = true }, function(ctx, p)
    local kind, job = unit(ctx, 'police')
    if not kind then return Util.fail(DENIED) end
    local id, sum, what, list = Persons.find(p.person), 0, {}, fines()
    if not id then return Util.fail('Wähle zuerst eine Person aus.') end
    for i, n in ipairs(type(p.fines) == 'table' and p.fines or {}) do
        local f = list[(Lib.int(n, 0, 500) or -1) + 1]
        if f and i <= 20 then sum, what[#what + 1] = sum + f[2], f[1] end
    end
    if #what == 0 then return Util.fail('Wähle mindestens ein Vergehen aus.') end
    if Util.limited(ctx.source, 'fine', 6, 60) then return Util.fail('Zu viele Strafzettel in kurzer Zeit.') end
    local label, me = table.concat(what, ', '), Lib.name(ctx.owner)
    Bills.create(id, ctx.owner, job.name, label, sum)
    local note = Lib.line(p.note, 200)
    record(id, 'police', Util.text(label, 160), ('Bußgeld %d $%s'):format(sum, note ~= '' and '. ' .. note or ''), me)
    issued[job.name] = issued[job.name] or {}
    table.insert(issued[job.name], 1, { who = Lib.name(id), what = label, sum = sum, date = Util.now() })
    issued[job.name][21] = nil
    refresh('police')
    return { data = mdt(ctx), sum = sum }
end)

-- Kostenvoranschläge ---------------------------------------------------------
Router.register('mdt:quote', { ownerOnly = true }, function(ctx, p)
    local kind, job = unit(ctx, 'mechanic')
    if not kind then return Util.fail(DENIED) end
    local plate, items, sum = Lib.line(p.plate, 12):upper(), {}, 0
    for i, e in ipairs(type(p.items) == 'table' and p.items or {}) do
        local name, price = Lib.line(type(e) == 'table' and e[1] or '', 80), Lib.int(type(e) == 'table' and e[2], 1, 1000000)
        if i <= 10 and name ~= '' and price then items[#items + 1], sum = { name, price }, sum + price end
    end
    if #items == 0 then return Util.fail('Trag mindestens eine Position ein.') end
    local owner
    if p.target then
        local x, err = Lib.nearby(ctx, p.target, 10.0)
        if not x then return Util.fail(err) end
        owner = x.identifier
    else owner = MySQL.scalar.await("SELECT owner FROM owned_vehicles WHERE REPLACE(plate, ' ', '') = ?", { (plate:gsub('%s', '')) }) end
    if not owner then return Util.fail('Zu diesem Kennzeichen gibt es keinen Halter. Wähle den Kunden in der Nähe aus.') end
    local id = MySQL.insert.await('INSERT INTO matrisv_tablet_quotes (job, label, owner, customer, plate, items, amount, state, date) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { job.name, job.label, owner, Lib.name(owner), plate, json.encode(items), sum, 'Offen', Util.now() })
    Lib.notifyOwner(owner, { app = 'billing', icon = 'file-text', color = '#a9730f', title = 'Kostenvoranschlag von ' .. job.label, text = ('%s, %d $'):format(plate, sum) })
    Lib.pushOwner(owner, 'offers')
    refresh('mechanic')
    return { id = tostring(id), data = mdt(ctx) }
end)

Router.provide('offers', function(owner)
    local out = {}
    for _, q in ipairs(MySQL.query.await("SELECT * FROM matrisv_tablet_quotes WHERE owner = ? AND state = 'Offen' ORDER BY id DESC LIMIT 20", { owner }) or {}) do out[#out + 1] = quote(q) end
    return out
end)

Router.register('offers:answer', { ownerOnly = true }, function(ctx, p)
    local n = MySQL.update.await("UPDATE matrisv_tablet_quotes SET state = ? WHERE id = ? AND owner = ? AND state = 'Offen'", { p.yes and 'Angenommen' or 'Abgelehnt', Lib.id(p) or 0, ctx.owner })
    if n ~= 1 then return Util.fail('Dieses Angebot ist nicht mehr offen.') end
    local job = MySQL.scalar.await('SELECT job FROM matrisv_tablet_quotes WHERE id = ?', { Lib.id(p) })
    for _, x in pairs(ESX.GetExtendedPlayers('job', job)) do Lib.notify(x.source, { app = 'mdt', icon = 'file-text', color = p.yes and '#13803f' or '#c62832', title = ('Angebot %s'):format(p.yes and 'angenommen' or 'abgelehnt'), text = Lib.name(ctx.owner), param = { tab = 'quotes', sel = tostring(Lib.id(p)) } }) end
    refresh('mechanic')
    return { data = Router.collect(ctx, { offers = true }) }
end)

Router.register('mdt:invoice', { ownerOnly = true }, function(ctx, p)
    local kind, job = unit(ctx, 'mechanic')
    if not kind then return Util.fail(DENIED) end
    local q = MySQL.single.await('SELECT * FROM matrisv_tablet_quotes WHERE id = ? AND job = ?', { Lib.id(p) or 0, job.name })
    if not q or MySQL.update.await("UPDATE matrisv_tablet_quotes SET state = 'Berechnet' WHERE id = ? AND state = 'Angenommen'", { q.id }) ~= 1 then return Util.fail('Dieses Angebot ist noch nicht angenommen oder schon berechnet.') end
    Bills.create(q.owner, ctx.owner, job.name, ('Reparatur %s'):format(q.plate), q.amount)
    refresh('mechanic')
    return { data = mdt(ctx) }
end)
