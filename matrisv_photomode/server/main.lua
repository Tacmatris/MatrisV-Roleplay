--[[ Server: Zustand, Schutz, Uploads, Audit-Log und Wettbewerb.
     Alles, was vom Client kommt, gilt als unzuverlässig und wird hier geprüft. ]]

--- Webhook aus server/webhook.lua, sonst server.cfg (photomode_webhook_gallery, _audit),
--- sonst der mit dem Konsolenbefehl photowebhook gespeicherte.
local function webhook(kind)
    for _, url in ipairs({
        Webhooks and Webhooks[kind] or '',
        GetConvar('photomode_webhook_' .. kind, ''),
        GetResourceKvpString('webhook:' .. kind) or '',
    }) do
        url = url:gsub('[%s"\']', '')
        if url:match('^https://') then return url end
    end
end

local ACE     = 'photomode.staff'

local active = {}       -- [src] = Startzeit
local combat = {}       -- [src] = Zeitpunkt des letzten Kampfes
local lastEnter = {}    -- [src] = Zeitpunkt des letzten Startversuchs
local uploads = {}      -- [license] = Zeitpunkt, ab dem wieder hochgeladen werden darf
local grants = {}       -- [src] = { token, expires, info }
local recent = {}       -- [src] = { time, coords } nach dem Beenden, für noch wartende Fotos

local function now() return GetGameTimer() end

---------------------------------------------------------------------------
-- Spieler
---------------------------------------------------------------------------

local function isStaff(src)
    if src == 0 or IsPlayerAceAllowed(src, ACE) then return true end
    local xPlayer = ESX.GetPlayerFromId(src)
    return xPlayer ~= nil and Config.StaffGroups[xPlayer.getGroup()] == true
end

local function license(src)
    return GetPlayerIdentifierByType(src, 'license') or ('src:%s'):format(src)
end

local function notify(src, text, kind)
    if src == 0 then return print(('[photomode] %s'):format(text)) end
    TriggerClientEvent('photomode:client:notify', src, text, kind)
end

local function setState(src, on)
    local ped = GetPlayerPed(src)
    recent[src] = not on and ped ~= 0 and { time = now(), coords = GetEntityCoords(ped) } or nil
    active[src] = on and now() or nil
    if GetPlayerName(src) then Player(src).state:set('inPhotoMode', on, true) end
end

local function forceExit(src, reason)
    if not active[src] then return end
    setState(src, false)
    TriggerClientEvent('photomode:client:forceExit', src, reason)
end

exports('IsPlayerInPhotoMode', function(serverId) return active[tonumber(serverId) or -1] ~= nil end)
exports('ExitPhotoMode', function(serverId) forceExit(tonumber(serverId)) end)

---------------------------------------------------------------------------
-- Start und Ende
---------------------------------------------------------------------------

RegisterNetEvent('photomode:server:perms', function()
    local src = source
    TriggerClientEvent('photomode:client:perms', src, isStaff(src))
end)

RegisterNetEvent('photomode:server:setState', function(on)
    local src = source
    if on ~= true then
        if active[src] then setState(src, false) end
        return
    end

    local staff = isStaff(src)
    local function reply(ok, reason) TriggerClientEvent('photomode:client:stateResult', src, ok, reason, staff) end

    if lastEnter[src] and now() - lastEnter[src] < 1000 then return reply(false, Config.Text.tooFast) end
    lastEnter[src] = now()

    local ped = GetPlayerPed(src)
    if not ESX.GetPlayerFromId(src) or ped == 0 or GetEntityHealth(ped) <= 0 or Player(src).state.isDead then
        return reply(false, Config.Text.dead)
    end
    if combat[src] and not (staff and Config.Combat.StaffBypass) then
        local left = Config.Combat.Cooldown - (now() - combat[src]) / 1000
        if left > 0 then return reply(false, Config.Text.combat:format(math.ceil(left))) end
    end

    setState(src, true)
    reply(true)
end)

AddEventHandler('playerDropped', function()
    local src = source
    active[src], combat[src], lastEnter[src], grants[src], recent[src] = nil, nil, nil, nil, nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(active) do setState(src, false) end
end)

---------------------------------------------------------------------------
-- Kampf und Schutz (OneSync-Events)
---------------------------------------------------------------------------

local function markCombat(src) if src then combat[src] = now() end end

--- Spieler hinter einer Netzwerk-ID, falls es sich um einen Spieler-Ped handelt.
local function playerFromNet(netId)
    if not netId or netId == 0 then return nil end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity == 0 or not DoesEntityExist(entity) or not IsPedAPlayer(entity) then return nil end
    return NetworkGetEntityOwner(entity)
end

AddEventHandler('weaponDamageEvent', function(sender, data)
    local attacker = tonumber(sender)
    if attacker and active[attacker] then return CancelEvent() end
    markCombat(attacker)

    local hits = data.hitGlobalIds
    if type(hits) ~= 'table' or #hits == 0 then hits = { data.hitGlobalId } end
    for _, netId in ipairs(hits) do
        local victim = playerFromNet(netId)
        if victim then
            if not active[victim] then
                markCombat(victim)
            elseif Config.Protection.Mode == 'exitOnHit' then
                markCombat(victim)
                forceExit(victim, Config.Text.hit)
            else
                CancelEvent()
            end
        end
    end
end)

AddEventHandler('startProjectileEvent', function(sender)
    local src = tonumber(sender)
    if src and active[src] then return CancelEvent() end
    markCombat(src)
end)

AddEventHandler('explosionEvent', function(sender, ev)
    local src = tonumber(sender)
    if src and active[src] then return CancelEvent() end
    markCombat(src)
    if not ev or not ev.posX then return end
    local center = vector3(ev.posX, ev.posY, ev.posZ)
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local ped = GetPlayerPed(id)
        if ped ~= 0 and not active[id] and #(GetEntityCoords(ped) - center) <= Config.Combat.ExplosionRadius then
            markCombat(id)
        end
    end
end)

-- Herausziehen oder Abbrechen von Animationen durch fremde Clients
AddEventHandler('clearPedTasksEvent', function(sender, data)
    local victim = data and playerFromNet(data.pedId)
    if victim and active[victim] and victim ~= tonumber(sender) then CancelEvent() end
end)

---------------------------------------------------------------------------
-- Wettbewerb
---------------------------------------------------------------------------

GlobalState.photoContest = json.decode(GetResourceKvpString('contest') or 'null') or false

local function contest() return GlobalState.photoContest or nil end

local function announce(text)
    if Config.Contest.Announce then TriggerClientEvent('photomode:client:announce', -1, text) end
end

local function setContest(src, on, tag)
    if on then
        tag = tostring(tag or ''):gsub('[^%w_]', ''):sub(1, 30)
        if tag == '' then tag = Config.Contest.DefaultTag end
        local value = { tag = tag, id = os.time() }
        GlobalState.photoContest = value
        SetResourceKvp('contest', json.encode(value))
        announce(Config.Text.contestOn:format(tag))
    elseif contest() then
        local old = contest().tag
        GlobalState.photoContest = false
        DeleteResourceKvp('contest')
        announce(Config.Text.contestOff:format(old))
    end
    print(('[photomode] Wettbewerb %s durch %s'):format(on and 'gestartet' or 'beendet', src == 0 and 'Konsole' or GetPlayerName(src)))
end

RegisterNetEvent('photomode:server:contest', function(on, tag)
    local src = source
    if not isStaff(src) then return notify(src, Config.Text.noPerm, 'error') end
    setContest(src, on == true, tag)
end)

local function photoId(number) return ('%s-%03d'):format(Config.Contest.IdPrefix, number) end

local function entryKey(id) return 'entry:' .. id end

--- Alle Einträge des laufenden Wettbewerbs, nach Stimmen sortiert.
local function ranking()
    local current, out = contest(), {}
    if not current then return out end
    local cursor = StartFindKvp('entry:')
    while cursor ~= -1 do
        local key = FindKvp(cursor)
        if not key then break end
        local entry = json.decode(GetResourceKvpString(key) or 'null')
        if entry and entry.contest == current.id then out[#out + 1] = entry end
    end
    if cursor ~= -1 then EndFindKvp(cursor) end
    table.sort(out, function(a, b) return a.votes > b.votes end)
    return out
end

RegisterCommand('photocontest', function(src, args)
    if not isStaff(src) then return notify(src, Config.Text.noPerm, 'error') end
    local sub = args[1]
    if sub == 'on' then
        setContest(src, true, args[2])
    elseif sub == 'off' or sub == 'top' then
        local list = ranking()
        for i = 1, math.min(#list, 5) do
            notify(src, ('%d. #%s – %s (%d Stimmen)'):format(i, list[i].id, list[i].name, list[i].votes))
        end
        if sub == 'off' then setContest(src, false) end
    else
        notify(src, '/photocontest on <Hashtag> | off | top')
    end
end, false)

RegisterCommand('photovote', function(src, args)
    if src == 0 then return end
    local current = contest()
    if not current then return notify(src, Config.Text.voteNone, 'error') end

    local number = tonumber((tostring(args[1] or ''):match('(%d+)$')))
    local id = number and photoId(number)
    local entry = id and json.decode(GetResourceKvpString(entryKey(id)) or 'null')
    if not entry or entry.contest ~= current.id then return notify(src, Config.Text.voteUnknown, 'error') end

    local voter = license(src)
    if entry.license == voter then return notify(src, Config.Text.voteSelf, 'error') end
    -- Eine Stimme pro Spieler und Foto
    local voteKey = ('vote:%s:%s'):format(id, voter)
    if GetResourceKvpString(voteKey) then return notify(src, Config.Text.voteTwice:format('#' .. id), 'error') end

    SetResourceKvp(voteKey, '1')
    entry.votes = entry.votes + 1
    SetResourceKvp(entryKey(id), json.encode(entry))
    notify(src, Config.Text.voteOk:format('#' .. id), 'success')
end, false)

RegisterCommand('photomodekick', function(src, args)
    if not isStaff(src) then return notify(src, Config.Text.noPerm, 'error') end
    local target = tonumber(args[1])
    if target then forceExit(target, Config.Text.kicked) end
end, false)

---------------------------------------------------------------------------
-- Bilddaten
---------------------------------------------------------------------------

local ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local SEXTET = {}
for i = 1, #ALPHABET do SEXTET[ALPHABET:byte(i)] = i - 1 end

--- Base64 in Häppchen dekodieren, damit der Server-Thread nicht hängt.
local function decodeBase64(text)
    if #text == 0 or #text % 4 ~= 0 or text:find('[^%w%+/=]') then return nil end
    local padding = text:sub(-2) == '==' and 2 or text:sub(-1) == '=' and 1 or 0
    if text:find('=', 1, true) and text:find('=', 1, true) ~= #text - padding + 1 then return nil end
    SEXTET[61] = 0
    local chunks, byte, char = {}, string.byte, string.char
    for start = 1, #text, 32768 do
        local part, n = {}, 0
        for i = start, math.min(start + 32767, #text), 4 do
            local a, b, c, d = byte(text, i, i + 3)
            local v = SEXTET[a] << 18 | SEXTET[b] << 12 | SEXTET[c] << 6 | SEXTET[d]
            n = n + 1
            part[n] = char(v >> 16, v >> 8 & 255, v & 255)
        end
        chunks[#chunks + 1] = table.concat(part)
        Wait(0)
    end
    local data = table.concat(chunks)
    return data:sub(1, #data - padding)
end

local function imageType(data)
    if data:sub(1, 3) == '\xFF\xD8\xFF' then return 'jpg', 'image/jpeg' end
    if data:sub(1, 8) == '\x89PNG\r\n\x1A\n' then return 'png', 'image/png' end
    if data:sub(1, 4) == 'RIFF' and data:sub(9, 12) == 'WEBP' then return 'webp', 'image/webp' end
end

---------------------------------------------------------------------------
-- Discord
---------------------------------------------------------------------------

--- Text aus Spielerhand für Discord entschärfen.
local function clean(value, max)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('%c', ' ')
    -- auf ganze UTF-8-Zeichen kürzen
    local stop = utf8.len(value) and utf8.offset(value, (max or 80) + 1)
    if not utf8.len(value) then return nil end
    if stop then value = value:sub(1, stop - 1) end
    value = value:gsub('([\\%*_~`|>%[%]#@<])', '\\%1')
    return value ~= '' and value or nil
end

local function post(url, payload, files, cb)
    payload.allowed_mentions = { parse = {} }
    local boundary = ('----photomode%d%d'):format(os.time(), math.random(100000, 999999))
    local body = { ('--%s\r\nContent-Disposition: form-data; name="payload_json"\r\nContent-Type: application/json\r\n\r\n%s\r\n'):format(boundary, json.encode(payload)) }
    for i, file in ipairs(files or {}) do
        body[#body + 1] = ('--%s\r\nContent-Disposition: form-data; name="files[%d]"; filename="%s"\r\nContent-Type: %s\r\n\r\n'):format(boundary, i - 1, file.name, file.mime)
        body[#body + 1] = file.data
        body[#body + 1] = '\r\n'
    end
    body[#body + 1] = ('--%s--\r\n'):format(boundary)

    body = table.concat(body)

    local function send(try)
        PerformHttpRequest(url .. (url:find('?', 1, true) and '&' or '?') .. 'wait=true', function(status, response, _, err)
            status = tonumber(status) or 0
            -- Discord bremst oder ist kurz nicht erreichbar: später erneut versuchen.
            if (status == 429 or status >= 500) and try < 3 then
                local after = tonumber((tostring(response or err or ''):match('"retry_after":%s*([%d%.]+)'))) or 3
                return SetTimeout(math.floor(math.min(after, 20) * 1000) + 500, function() send(try + 1) end)
            end
            cb(status, response, err)
        end, 'POST', body, { ['Content-Type'] = 'multipart/form-data; boundary=' .. boundary })
    end
    send(1)
end

local function delivered(status) return status >= 200 and status < 300 end

--- Verständlicher Grund, bei anderen Fehlern mit der Antwort von Discord.
local function reason(status, err)
    if status == 401 or status == 403 or status == 404 then
        return ('URL ist falsch oder der Webhook wurde gelöscht (HTTP %d)'):format(status)
    elseif status == 413 then
        return 'Bild ist für Discord zu groß, Config.Capture.MaxWidth oder Quality senken (HTTP 413)'
    elseif status == 429 then
        return 'Discord nimmt gerade keine weiteren Nachrichten an (HTTP 429)'
    elseif status == 0 then
        return 'Discord hat nicht innerhalb von 5 Sekunden geantwortet (Internetverbindung oder Firewall des Servers prüfen)'
    end
    return ('Discord antwortet mit HTTP %d %s'):format(status, tostring(err or ''):sub(1, 300))
end

-- Kleines Testbild, damit der Test auch den Bildversand prüft.
local TEST_IMAGE = 'iVBORw0KGgoAAAANSUhEUgAAAEAAAAAkCAIAAAC2bqvFAAAAOklEQVR42u3PQQkAAAgEsOtnYXOZwAw+hcEKLNP1WgQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEbhaGjJ4AUZp9FwAAAABJRU5ErkJggg=='

local function testWebhook(src, kind)
    local url = webhook(kind)
    if not url then
        return notify(src, ('Webhook %s: nicht eingetragen'):format(kind), 'error')
    end
    CreateThread(function() -- decodeBase64 wartet zwischendurch
        local files = kind == 'gallery' and { { name = 'test.png', mime = 'image/png', data = decodeBase64(TEST_IMAGE) } } or nil
        post(url, { username = Config.ServerName, content = 'Test: Der Fotomodus ist verbunden.' }, files, function(status, _, err)
            local ok = delivered(status)
            notify(src, ('Webhook %s: %s'):format(kind, ok and 'funktioniert' or reason(status, err)), ok and 'success' or 'error')
        end)
    end)
end

-- photowebhook                      Test
-- photowebhook gallery|audit "URL"  speichern und testen, nur in der Serverkonsole
RegisterCommand('photowebhook', function(src, args)
    if not isStaff(src) then return notify(src, Config.Text.noPerm, 'error') end
    local kind, url = args[1], args[2]
    if not kind then
        testWebhook(src, 'gallery')
        return testWebhook(src, 'audit')
    end
    if src ~= 0 then return notify(src, 'Die URL lässt sich nur in der Serverkonsole eintragen.', 'error') end
    if (kind ~= 'gallery' and kind ~= 'audit') or not url or not url:match('^https://[%w%.]+/api/.*webhooks/%d+/[%w_%-]+') then
        return notify(src, 'So geht es: photowebhook gallery "https://discord.com/api/webhooks/..." (mit Anführungszeichen)', 'error')
    end
    SetResourceKvp('webhook:' .. kind, url)
    if webhook(kind) ~= url then
        notify(src, 'Gespeichert, aber der Eintrag in server/webhook.lua oder server.cfg hat Vorrang.', 'error')
    end
    testWebhook(src, kind)
end, false)

--- Wird vor dem Versand zusammengestellt, damit ein Disconnect den Eintrag nicht verhindert.
local function auditFields(src, xPlayer, coords, info)
    local job = xPlayer.getJob() or {}
    local ids = {}
    for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
        -- IP-Adressen gehören nicht in ein Discord-Log
        if identifier:sub(1, 3) ~= 'ip:' then ids[#ids + 1] = identifier end
    end
    return {
        { name = 'Charakter', value = clean(xPlayer.getName(), 60) or '-', inline = true },
        { name = 'Spieler', value = ('%s (ID %d)'):format(clean(GetPlayerName(src) or '-', 60) or '-', src), inline = true },
        { name = 'Job', value = ('%s – %s'):format(job.label or job.name or '-', job.grade_label or job.grade_name or '-'), inline = true },
        { name = 'Koordinaten', value = ('`vector3(%.2f, %.2f, %.2f)`'):format(coords.x, coords.y, coords.z), inline = false },
        { name = 'Öffentlich sichtbar', value = info.privacy == 'full' and 'Name, Ort, Zeit, Koordinaten' or 'nur Name', inline = true },
        { name = 'Identifier', value = '```' .. table.concat(ids, '\n') .. '```', inline = false },
    }
end

local function sendAudit(id, fields, imageUrl)
    local url = webhook('audit')
    if not url then return end
    post(url, {
        username = 'Fotomodus Audit',
        flags = 4096, -- stille Nachricht ohne Benachrichtigung
        embeds = { {
            title = '#' .. id, color = 0x5B6470, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
            image = imageUrl and { url = imageUrl } or nil, fields = fields,
        } },
    }, nil, function(status, _, err)
        if not delivered(status) then print(('[photomode] Audit-Webhook: %s'):format(reason(status, err))) end
    end)
end

---------------------------------------------------------------------------
-- Upload
---------------------------------------------------------------------------

RegisterNetEvent('photomode:server:requestUpload', function(info)
    local src = source
    local function deny(text, wait) TriggerClientEvent('photomode:client:uploadGrant', src, nil, text, wait) end

    if not webhook('gallery') then return deny(Config.Text.uploadOff) end
    if type(info) ~= 'table' then return deny(Config.Text.uploadBad) end
    local count = math.tointeger(tonumber(info.count) or 0)
    if not count or count < 1 or count > Config.Upload.MaxImages then return deny(Config.Text.uploadBad) end
    -- Nur wer im Fotomodus ist oder ihn gerade verlassen hat, darf einen Upload anmelden.
    local ped = GetPlayerPed(src)
    local left = not active[src] and recent[src] or nil
    if left and now() - left.time > 600000 then left = nil end
    if ped == 0 or not (active[src] or left) then return deny(Config.Text.uploadBad) end

    local owner = license(src)
    local wait = (uploads[owner] or 0) - now()
    if wait > 0 then return deny(Config.Text.uploadWait:format(math.ceil(wait / 1000)), wait) end
    uploads[owner] = now() + Config.Upload.Cooldown * 1000

    local privacy = Config.Privacy.Mode
    if privacy == 'player' then privacy = info.privacy == 'full' and 'full' or 'name' end

    local token = ('%d:%d:%d'):format(src, now(), math.random(1, 2147483647))
    grants[src] = {
        token = token, expires = now() + 300000, count = count, privacy = privacy, owner = owner,
        coords = left and left.coords or GetEntityCoords(ped), -- Position aus Serversicht, nicht vom Client
        zone = clean(info.zone, 60), street = clean(info.street, 60),
        gameTime = type(info.gameTime) == 'string' and info.gameTime:match('^%d%d:%d%d$') or nil,
    }
    TriggerClientEvent('photomode:client:uploadGrant', src, token)
end)

RegisterNetEvent('photomode:server:upload', function(token, images)
    local src = source
    local grant = grants[src]
    grants[src] = nil
    local function finish(ok, text)
        -- Nach einem Fehler darf der Spieler es bald noch einmal versuchen.
        if not ok and grant then uploads[grant.owner] = now() + 10000 end
        TriggerClientEvent('photomode:client:uploadResult', src, ok, text)
    end

    local xPlayer = ESX.GetPlayerFromId(src)
    if not grant or grant.token ~= token or now() > grant.expires or not xPlayer then return finish(false, Config.Text.uploadFail) end
    if type(images) ~= 'table' or #images ~= grant.count then return finish(false, Config.Text.uploadBad) end
    local name = xPlayer.getName()
    -- Ein Fehler im Team-Log darf das Foto nicht aufhalten.
    local auditOk, audit = pcall(auditFields, src, xPlayer, grant.coords, grant)
    if not auditOk then
        print(('[photomode] Team-Log unvollständig: %s'):format(audit))
        audit = { { name = 'Spieler', value = ('ID %d'):format(src), inline = true } }
    end

    local files = {}
    for i = 1, grant.count do
        local raw = images[i]
        if type(raw) ~= 'string' or #raw > Config.Upload.MaxImageBytes * 4 / 3 + 4 then return finish(false, Config.Text.uploadBad) end
        local data = decodeBase64(raw)
        local ext, mime
        if data then ext, mime = imageType(data) end
        if not ext then return finish(false, Config.Text.uploadBad) end
        files[i] = { name = ('foto_%d.%s'):format(i, ext), mime = mime, data = data }
    end

    local number = GetResourceKvpInt('photoCounter') + 1
    SetResourceKvpInt('photoCounter', number)
    local id, current = photoId(number), contest()

    local fields = {}
    if grant.privacy == 'full' then
        local place = grant.zone or 'Unbekannt'
        if grant.street then place = place .. ', ' .. grant.street end
        fields[#fields + 1] = { name = 'Ort', value = place, inline = true }
        if grant.gameTime then fields[#fields + 1] = { name = 'Uhrzeit', value = grant.gameTime, inline = true } end
        fields[#fields + 1] = { name = 'Koordinaten', value = ('%.1f, %.1f, %.1f'):format(grant.coords.x, grant.coords.y, grant.coords.z), inline = true }
    end
    if current then
        fields[#fields + 1] = { name = 'Abstimmen', value = ('`/photovote %s`'):format(id), inline = false }
    end

    -- Embeds mit gleicher URL fasst Discord zu einer Bildergalerie zusammen.
    local embeds = {}
    for i, file in ipairs(files) do
        embeds[i] = { url = 'https://discord.com/#' .. id, image = { url = 'attachment://' .. file.name } }
    end
    embeds[1].title = '#' .. id
    embeds[1].color = current and 0xF2B84B or 0x8A93A0
    embeds[1].author = { name = name }
    embeds[1].footer = { text = Config.ServerName }
    if #fields > 0 then embeds[1].fields = fields end

    local url = webhook('gallery')
    if not url then return finish(false, Config.Text.uploadOff) end
    post(url, {
        username = Config.ServerName, content = current and ('#' .. current.tag) or nil, embeds = embeds,
    }, files, function(status, response, err)
        if not delivered(status) then
            local why = reason(status, err)
            print(('^1[photomode] Galerie-Webhook: %s^0'):format(why))
            return finish(false, isStaff(src) and ('%s (%s)'):format(Config.Text.uploadFail, why) or Config.Text.uploadFail)
        end
        if current then
            SetResourceKvp(entryKey(id), json.encode({ id = id, name = name, license = grant.owner, contest = current.id, votes = 0 }))
        end
        finish(true, Config.Text.uploadDone:format('#' .. id))

        local ok, message = pcall(json.decode, response or '')
        local image = ok and message and message.embeds and message.embeds[1] and message.embeds[1].image
        sendAudit(id, audit, image and image.url)
    end)
end)

---------------------------------------------------------------------------

CreateThread(function()
    if not webhook('gallery') then print('^1[photomode] Kein Webhook eingetragen, Fotos kommen nicht in Discord an. Hier eingeben: photowebhook gallery "https://discord.com/api/webhooks/..."^0') end
    if not webhook('audit') then print('[photomode] Hinweis: Kein Audit-Webhook eingetragen, es wird kein Team-Log geschrieben.') end
    if GetResourceState(Config.Capture.ScreenshotResource) == 'missing' then
        print(('[photomode] Hinweis: %s fehlt. Fotos werden direkt über die NUI aufgenommen.'):format(Config.Capture.ScreenshotResource))
    end
end)
