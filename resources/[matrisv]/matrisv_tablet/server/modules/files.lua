-- Dateien, Fotos und Bilder. Bilder liegen einmal in matrisv_tablet_images, alles andere verweist darauf.
-- Eine Bildnummer ist zufällig und lang: Wer sie kennt, hat das Bild geschickt bekommen und darf es sehen.
local cfg = Lib.config('Photos', { max = 60, maxFiles = 100, maxBytes = 200000 })
Files, Images = {}, {}
local FOLDERS = { ['Dokumente'] = true, ['Verträge'] = true, ['Beweise'] = true }

function Images.valid(id) return type(id) == 'string' and #id == 24 and id:match('^%x+$') ~= nil end
function Images.exists(id) return Images.valid(id) and MySQL.scalar.await('SELECT 1 FROM matrisv_tablet_images WHERE id = ?', { id }) ~= nil end

-- Das Bild kommt als "latent event", große Datenmengen blockieren dadurch die Verbindung nicht
RegisterNetEvent('matrisv_tablet:image', function(token, data)
    local src = source
    local ses, xPlayer = Device.sessions[src], ESX.GetPlayerFromId(src)
    local function answer(id) TriggerClientEvent('matrisv_tablet:image', src, token, id) end
    if type(token) ~= 'number' or not ses or not ses.unlocked or not xPlayer then return end
    if Util.limited(src, 'image', 12, 60) or type(data) ~= 'string' or #data > cfg.maxBytes or not data:match('^data:image/jpeg;base64,[%w+/]+=*$') then return answer(false) end
    local id = Lib.token()
    MySQL.insert.await('INSERT INTO matrisv_tablet_images (id, owner, data, created) VALUES (?, ?, ?, ?)', { id, xPlayer.identifier, data, Util.now() })
    answer(id)
end)

Router.register('image:get', { limit = 120 }, function(_, p)
    if not Images.valid(p.id) then return Util.fail('Dieses Bild gibt es nicht.') end
    local data = MySQL.scalar.await('SELECT data FROM matrisv_tablet_images WHERE id = ?', { p.id })
    return data and { src = data } or Util.fail('Dieses Bild gibt es nicht mehr.')
end)

-- Beim Start: Bilder löschen, auf die nichts mehr verweist. Anhänge in Mails und Akten stehen als Text in JSON.
Schema.onReady(function()
    MySQL.update.await([[DELETE FROM matrisv_tablet_images WHERE created < ?
        AND id NOT IN (SELECT img FROM matrisv_tablet_photos)
        AND id NOT IN (SELECT img FROM matrisv_tablet_files WHERE img IS NOT NULL)
        AND id NOT IN (SELECT img FROM matrisv_tablet_news WHERE img IS NOT NULL)
        AND id NOT IN (SELECT img FROM matrisv_tablet_ads WHERE img IS NOT NULL)
        AND NOT EXISTS (SELECT 1 FROM matrisv_tablet_mails m WHERE m.files LIKE CONCAT('%', matrisv_tablet_images.id, '%'))
        AND NOT EXISTS (SELECT 1 FROM matrisv_tablet_records r WHERE r.file LIKE CONCAT('%', matrisv_tablet_images.id, '%'))]], { Util.now() - 86400000 })
end)

-- Fotos ----------------------------------------------------------------------
Router.provide('photos', function(owner)
    local out = {}
    for _, p in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_photos WHERE owner = ? ORDER BY id DESC', { owner }) or {}) do
        out[#out + 1] = { id = tostring(p.id), name = p.name, album = p.album, img = p.img, date = p.date }
    end
    return out
end)

local function photo(ctx, p) return MySQL.single.await('SELECT * FROM matrisv_tablet_photos WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner }) end
local function album(v) v = Lib.line(v, 30) return v ~= '' and v ~= 'Alle' and v or 'Privat' end

Router.register('photos:save', {}, function(ctx, p)
    if not Images.exists(p.img) then return Util.fail('Das Foto ist nicht angekommen. Versuch es noch einmal.') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_photos WHERE owner = ?', { ctx.owner }) or 0) >= cfg.max then return Util.fail('Der Fotospeicher ist voll. Lösche zuerst alte Bilder.') end
    local name = Lib.line(p.name, 80)
    MySQL.insert.await('INSERT INTO matrisv_tablet_photos (owner, name, album, img, date) VALUES (?, ?, ?, ?, ?)', { ctx.owner, name ~= '' and name or 'Foto', album(p.album), p.img, Util.now() })
    return { data = Router.collect(ctx, { photos = true }) }
end)

Router.register('photos:edit', {}, function(ctx, p)
    local name = Lib.line(p.name, 80)
    if name == '' then return Util.fail('Der Name fehlt.') end
    if not photo(ctx, p) then return Util.fail('Dieses Foto gibt es nicht mehr.') end
    MySQL.update.await('UPDATE matrisv_tablet_photos SET name = ?, album = ? WHERE id = ? AND owner = ?', { name, album(p.album), Lib.id(p), ctx.owner })
end)

Router.register('photos:delete', {}, function(ctx, p)
    MySQL.update.await('DELETE FROM matrisv_tablet_photos WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
end)

-- Dateien --------------------------------------------------------------------
local function size(f)
    if f.url then return 'Link' elseif f.img then return 'Foto' end
    return ('%d KB'):format(math.max(1, math.ceil(#(f.body or '') / 1024)))
end

Router.provide('files', function(owner)
    local out = {}
    for _, f in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_files WHERE owner = ? ORDER BY id DESC', { owner }) or {}) do
        out[#out + 1] = { id = tostring(f.id), name = f.name, kind = f.kind, folder = f.folder, text = f.body, url = f.url, img = f.img, size = size(f), date = f.date }
    end
    return out
end)

-- Datei ohne Besitzer, so reist sie als Anhang
function Files.copy(owner, id)
    local f = MySQL.single.await('SELECT * FROM matrisv_tablet_files WHERE id = ? AND owner = ?', { Lib.int(id, 1, 4294967295) or 0, owner })
    return f and { name = f.name, kind = f.kind, text = f.body, url = f.url, img = f.img }
end

function Files.add(owner, f, folder)
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_files WHERE owner = ?', { owner }) or 0) >= cfg.maxFiles then return nil, 'Der Speicher für Dateien ist voll.' end
    local id = MySQL.insert.await('INSERT INTO matrisv_tablet_files (owner, name, kind, folder, body, url, img, date) VALUES (?, ?, ?, ?, NULLIF(?, \'\'), NULLIF(?, \'\'), NULLIF(?, \'\'), ?)',
        { owner, Util.text(f.name, 100), f.kind, FOLDERS[folder] and folder or 'Dokumente', f.text or '', f.url or '', f.img or '', Util.now() })
    return tostring(id)
end

local function added(ctx, f, folder)
    local id, err = Files.add(ctx.owner, f, folder)
    if not id then return Util.fail(err) end
    return { id = id, data = Router.collect(ctx, { files = true }) }
end

Router.register('files:add', {}, function(ctx, p)
    local name, url = Lib.line(p.name, 100), Util.trim(Util.text(p.url, 400))
    if name == '' then return Util.fail('Der Name fehlt.') end
    if not url:match('^https://[%w%.%-]+[/?#]?[^%s"\'<>\\]*$') then return Util.fail('Der Link muss mit https:// beginnen.') end
    return added(ctx, { name = name, kind = 'link', url = url }, p.folder)
end)

Router.register('files:write', {}, function(ctx, p)
    local name, body = Lib.line(p.name, 100), Util.trim(Util.text(p.text, 4000))
    if name == '' or body == '' then return Util.fail('Name und Text dürfen nicht leer sein.') end
    return added(ctx, { name = name, kind = 'text', text = body }, p.folder)
end)

Router.register('files:photo', {}, function(ctx, p)
    local f = photo(ctx, p)
    if not f then return Util.fail('Dieses Foto gibt es nicht mehr.') end
    return added(ctx, { name = f.name, kind = 'image', img = f.img }, 'Beweise')
end)

Router.register('files:delete', {}, function(ctx, p)
    MySQL.update.await('DELETE FROM matrisv_tablet_files WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
end)

Router.register('files:send', {}, function(ctx, p)
    local f = Files.copy(ctx.owner, p.file)
    if not f then return Util.fail('Diese Datei gibt es nicht mehr.') end
    local x, err = Lib.nearby(ctx, p.target)
    if not x then return Util.fail(err) end
    if Util.limited(ctx.source, 'send', 10, 60) then return Util.fail('Warte einen Moment, bevor du mehr verschickst.') end
    local id, full = Files.add(x.identifier, f, 'Dokumente')
    if not id then return Util.fail(full and 'Bei dieser Person ist der Speicher voll.') end
    Lib.pushOwner(x.identifier, 'files')
    Lib.notify(x.source, { app = 'files', icon = 'folder', color = '#2069b3', title = ('Datei von %s'):format(Lib.name(ctx.xPlayer.identifier)), text = f.name, param = { sel = id } })
end)
