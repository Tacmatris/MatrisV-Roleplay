-- Verwaltet alle Blips, prüft jede Eingabe und verteilt jedem Spieler nur, was er sehen darf.

local ESX = exports['es_extended']:getSharedObject()

local RESOURCE <const> = GetCurrentResourceName()
local DATA_FILE <const> = 'blips.json'
local ICON_FILE <const> = 'icons.json'
local MAX_ICON_LENGTH <const> = 120000      -- Zeichen; ein Symbol hat 128 x 128 Pixel
local MAX_DOWNLOAD <const> = 8 * 1024 * 1024
local PNG_PREFIX <const> = 'data:image/png;base64,'
local SAME_PLACE <const> = 1.5              -- Meter

-- Fehlt etwas in der config.lua, zum Beispiel nach einem Update, gilt der Standardwert.
if type(Config) ~= 'table' then
    print('^1[ms_blip] Die config.lua enthält einen Fehler und wurde nicht geladen. Es gelten nur die Blips aus dem Creator.^7')
    Config = {}
end
Config.EditorCommand = Config.EditorCommand or 'blipcreator'
Config.AcePermission = Config.AcePermission or 'ms_blip.admin'
Config.AdminGroups = Config.AdminGroups or { 'admin', 'superadmin' }
Config.Blips = Config.Blips or {}

local base, baseOrder = {}, {}   -- Blips aus der config.lua
local saved = {}                 -- im Spiel angelegt oder geändert (blips.json)
local unreadable = {}            -- fehlerhafte Einträge aus blips.json, bleiben in der Datei erhalten
local runtime = {}               -- von anderen Ressourcen per Export angelegt
local removed = {}               -- ausgeblendete Blips anderer Scripts: [Schlüssel] = { sprite, x, y, ... }
local icons = {}                 -- eigene Symbole: [id] = PNG als Data-URL (icons.json)
local editors = {}               -- Spieler mit geöffnetem Creator
local delivered = {}             -- [Spieler][id] = true, jedes Symbol geht nur einmal raus

-- An der Revision erkennt der Client, ob sich ein Blip geändert hat.
local revision = os.time()
local function nextRevision()
    revision = revision + 1
    return revision
end

local function log(color, message, ...)
    print(('^%d[ms_blip] %s^7'):format(color, message:format(...)))
end

local function sortedBy(list, key)
    table.sort(list, function(a, b) return a[key] < b[key] end)
    return list
end

-- Prüfung ----------------------------------------------------------------------------------

local function number(value, min, max, default)
    if value == nil then value = default end
    value = tonumber(value)
    if not value or value ~= value or value < min or value > max then return nil end
    return value + 0.0
end

local function integer(value, min, max, default)
    value = number(value, min, max, default)
    return value and math.floor(value)
end

local function text(value, maxLength)
    if value == nil then return '' end
    if type(value) ~= 'string' then return nil end
    value = value:gsub('\r', ''):match('^%s*(.-)%s*$')
    local length = utf8.len(value)
    if not length or length > maxLength then return nil end
    return value
end

local function image(value)
    value = text(value, 500)
    if not value or value == '' then return value end
    if value:match('^https://[^%s"\'<>]+$') or value:match('^images/[%w_%-%.]+$') then return value end
    return nil
end

-- Eigenes Symbol: Datei aus html/images oder ein im Creator gespeichertes Bild.
local IMAGE_FILES <const> = { png = true, jpg = true, jpeg = true, webp = true, gif = true }

local function symbol(value)
    value = text(value, 200)
    if not value or value == '' then return value end
    local extension = value:match('^images/[%w_%-%.]+%.(%a+)$')
    if extension and IMAGE_FILES[extension:lower()] then return value end
    local id = value:match('^icon:(%w+)$')
    if id then return icons[id] and value or '' end
    return nil
end

-- Versteht vector3, vector4, { x = , y = , z = } und { 1.0, 2.0, 3.0 }.
local function position(value)
    local kind = type(value)
    local x, y, z
    if kind == 'vector3' or kind == 'vector4' or (kind == 'table' and value.x ~= nil) then
        x, y, z = value.x, value.y, value.z
    elseif kind == 'vector2' then
        x, y = value.x, value.y
    elseif kind == 'table' then
        x, y, z = value[1], value[2], value[3]
    end
    x, y, z = number(x, -16000, 16000), number(y, -16000, 16000), number(z, -1000, 3000, 30)
    return x and y and z and { x = x, y = y, z = z }
end

local function zoneOf(input, color)
    local zone = {
        shape = input.shape,
        color = integer(input.color, 0, 85, color),
        alpha = integer(input.alpha, 0, 255, 100)
    }
    if zone.shape == 'circle' then
        zone.radius = number(input.radius, 1, 10000, 100)
        return zone.color and zone.alpha and zone.radius and zone
    elseif zone.shape == 'rect' then
        zone.width = number(input.width, 1, 10000, 100)
        zone.height = number(input.height, 1, 10000, 100)
        zone.rotation = integer(input.rotation, 0, 360, 0)
        return zone.color and zone.alpha and zone.width and zone.height and zone.rotation and zone
    end
end

local function jobsOf(input)
    local jobs = {}
    for _, job in ipairs(type(input) == 'table' and input or {}) do
        if type(job) == 'string' and #job <= 60 and job:match('^[%w_%-]+$') and #jobs < 50 then jobs[#jobs + 1] = job end
    end
    return #jobs > 0 and jobs or nil
end

-- Liefert einen geprüften Blip oder nil und das fehlerhafte Feld.
local function sanitize(input)
    if type(input) ~= 'table' then return nil, 'invalid' end

    local blip = {
        label = text(input.label, 80),
        description = text(input.description, 600),
        image = image(input.image),
        symbol = symbol(input.symbol),
        coords = position(input.coords),
        sprite = integer(input.sprite, 0, 2000, 1),
        color = integer(input.color, 0, 85, 0),
        scale = number(input.scale, 0.1, 3, 0.7),
        display = integer(input.display, 2, 10, 4),
        shortRange = input.shortRange ~= false,
        showIcon = input.showIcon ~= false,
        visibility = input.visibility or 'all'
    }

    if not blip.label or blip.label == '' then return nil, 'label' end
    for _, field in ipairs({ 'description', 'image', 'symbol', 'coords' }) do
        if not blip[field] then return nil, field end
    end
    if not (blip.sprite and blip.color and blip.scale and blip.display) then return nil, 'style' end

    if type(input.zone) == 'table' then
        blip.zone = zoneOf(input.zone, blip.color) or nil
        if not blip.zone then return nil, 'zone' end
    end
    if not blip.showIcon and not blip.zone then return nil, 'empty' end

    if blip.visibility == 'jobs' then
        blip.jobs = jobsOf(input.jobs)
        if not blip.jobs then return nil, 'jobs' end
    elseif blip.visibility ~= 'all' and blip.visibility ~= 'owner' then
        return nil, 'visibility'
    end
    return blip
end

-- Beschreibt einen Blip eines anderen Scripts. Er hat keine ID, daher zählen Symbol und Position.
local function foreignRule(input)
    if type(input) ~= 'table' then return nil end
    local sprite = integer(input.sprite, 0, 2000)
    local x, y = number(input.x, -16000, 16000), number(input.y, -16000, 16000)
    if not (sprite and x and y) then return nil end
    return {
        id = ('ext_%d_%d_%d'):format(sprite, math.floor(x + 0.5), math.floor(y + 0.5)),
        sprite = sprite, x = x, y = y,
        color = integer(input.color, 0, 85, 0) or 0,
        label = text(input.label, 120) or ('Symbol %d'):format(sprite)
    }
end

local function isIcon(data)
    return type(data) == 'string' and #data <= MAX_ICON_LENGTH
        and data:sub(1, #PNG_PREFIX + 11) == PNG_PREFIX .. 'iVBORw0KGgo'
        and data:find('^[%w+/]+=*$', #PNG_PREFIX + 1) ~= nil
end

local function iconId(blip)
    return blip.symbol and blip.symbol:match('^icon:(%w+)$')
end

-- Dateien ------------------------------------------------------------------------------------

-- Ist der Ordner schreibgeschützt, landet alles in der Datenbank des Servers (KVP).
-- Sonst wären gelöschte Blips nach dem Neustart wieder da.
local function writeFile(file, data)
    if SaveResourceFile(RESOURCE, file, data, -1) then
        DeleteResourceKvp(file)
        return true
    end
    SetResourceKvp(file, data)
    return GetResourceKvpString(file) == data
end

local function readFile(file)
    local raw = GetResourceKvpString(file) or LoadResourceFile(RESOURCE, file)
    if not raw or raw == '' then return nil end

    local ok, data = pcall(json.decode, raw)
    if ok and type(data) == 'table' then return data end

    local backup = file:gsub('%.json$', ('.defekt-%d.json'):format(os.time()))
    SaveResourceFile(RESOURCE, backup, raw, -1)
    log(1, '%s ist beschädigt. Der Inhalt wurde als %s gesichert.', file, backup)
end

local function saveIcons()
    return writeFile(ICON_FILE, json.encode(icons))
end

local function removedList()
    local list = {}
    for _, rule in pairs(removed) do list[#list + 1] = rule end
    return sortedBy(list, 'id')
end

local function saveBlips()
    local list = {}
    for _, blip in pairs(saved) do
        local copy = {}
        for key, value in pairs(blip) do
            if key ~= 'rev' and key ~= 'source' then copy[key] = value end
        end
        list[#list + 1] = copy
    end
    for _, entry in ipairs(unreadable) do
        if not saved[entry.id] then list[#list + 1] = entry end
    end
    local data = { version = 1, blips = sortedBy(list, 'id'), removed = removedList() }
    return writeFile(DATA_FILE, json.encode(data, { indent = true }))
end

local function loadIcons()
    for id, data in pairs(readFile(ICON_FILE) or {}) do
        if type(id) == 'string' and id:match('^%w+$') and isIcon(data) then icons[id] = data end
    end
end

local function loadConfig()
    local used = {}
    for index, entry in ipairs(Config.Blips) do
        local blip, problem = sanitize(entry)
        if blip then
            -- Die ID hängt am Namen, damit Änderungen aus dem Creator auch nach dem
            -- Umsortieren der config.lua noch zum richtigen Blip gehören.
            local slug = 'cfg_' .. blip.label:lower():gsub('[^%w]+', '_')
            used[slug] = (used[slug] or 0) + 1
            local id = used[slug] == 1 and slug or ('%s_%d'):format(slug, used[slug])

            blip.id, blip.source, blip.rev = id, 'config', nextRevision()
            base[id] = blip
            baseOrder[#baseOrder + 1] = id
        else
            log(1, 'Blip #%d in der config.lua ist ungültig (Feld: %s) und wird übersprungen.', index, problem)
        end
    end
end

local function restoreEntry(entry)
    if entry.deleted then return { id = entry.id, deleted = true } end

    local blip, problem = sanitize(entry)
    if not blip then
        log(3, 'Gespeicherter Blip %s ist ungültig (Feld: %s) und wird nicht angezeigt.', entry.id, problem)
        unreadable[#unreadable + 1] = entry
        return nil
    end
    blip.id, blip.owner, blip.created = entry.id, entry.owner, tonumber(entry.created) or 0
    blip.source, blip.rev = base[entry.id] and 'override' or 'custom', nextRevision()
    return blip
end

-- Gibt false zurück, wenn es keine lesbare Datei gibt.
local function loadBlips()
    local data = readFile(DATA_FILE)
    if not data or type(data.blips) ~= 'table' then return false end

    for _, entry in ipairs(data.blips) do
        if type(entry) == 'table' and type(entry.id) == 'string' then saved[entry.id] = restoreEntry(entry) end
    end
    for _, entry in ipairs(type(data.removed) == 'table' and data.removed or {}) do
        local rule = foreignRule(entry)
        if rule then removed[rule.id] = rule end
    end
    return true
end

local function dropUnusedIcons()
    local used, changed = {}, false
    for _, blip in pairs(saved) do
        local id = iconId(blip)
        if id then used[id] = true end
    end
    for id in pairs(icons) do
        if not used[id] then
            icons[id] = nil
            changed = true
        end
    end
    if changed then saveIcons() end
end

-- Listen -------------------------------------------------------------------------------------

-- Ohne Kennung des Erstellers, die geht andere Spieler nichts an.
local PRIVATE <const> = { owner = true, created = true, resource = true }

local function publicCopy(blip)
    local copy = {}
    for key, value in pairs(blip) do
        if not PRIVATE[key] then copy[key] = value end
    end
    return copy
end

-- config.lua mit allen Änderungen, danach die selbst angelegten Blips.
local function mergedBlips()
    local list, custom = {}, {}
    for _, id in ipairs(baseOrder) do
        local blip = saved[id] or base[id]
        if not blip.deleted then list[#list + 1] = blip end
    end
    for id, blip in pairs(saved) do
        -- "cfg_" ohne passenden Eintrag: Der Blip wurde in der config.lua entfernt
        -- oder umbenannt. Ausblenden, sonst wäre er doppelt auf der Karte.
        if not base[id] and not blip.deleted and id:sub(1, 4) ~= 'cfg_' then custom[#custom + 1] = blip end
    end
    table.sort(custom, function(a, b)
        if a.created ~= b.created then return a.created < b.created end
        return a.id < b.id
    end)
    for _, blip in ipairs(custom) do list[#list + 1] = blip end
    return list
end

-- Inhalt des Papierkorbs im Creator
local function trashList()
    local list = {}
    for _, id in ipairs(baseOrder) do
        if saved[id] and saved[id].deleted then
            local blip = base[id]
            list[#list + 1] = { id = id, label = blip.label, sprite = blip.sprite, color = blip.color }
        end
    end
    for _, rule in ipairs(removedList()) do
        list[#list + 1] = { id = rule.id, label = rule.label, sprite = rule.sprite, color = rule.color, foreign = true }
    end
    return list
end

local function editorList()
    local list = {}
    for _, blip in ipairs(mergedBlips()) do list[#list + 1] = publicCopy(blip) end
    return list
end

local function iconList()
    local ids = {}
    for id in pairs(icons) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

local function jobList()
    local ok, jobs = pcall(function() return ESX.GetJobs() end)
    local list = {}
    for name, job in pairs(ok and type(jobs) == 'table' and jobs or {}) do
        list[#list + 1] = { name = tostring(name), label = tostring(type(job) == 'table' and job.label or name) }
    end
    return sortedBy(list, 'label')
end

-- Verteilen ------------------------------------------------------------------------------------

local function identifierOf(src)
    return GetPlayerIdentifierByType(tostring(src), 'license')
end

local function canSee(blip, job, identifier)
    if blip.visibility == 'owner' then return blip.owner ~= nil and blip.owner == identifier end
    if blip.visibility ~= 'jobs' then return true end
    for _, name in ipairs(blip.jobs) do
        if name == job then return true end
    end
    return false
end

-- Wurde dieser per Export angelegte Blip im Creator gelöscht?
local function isRemoved(blip)
    for _, rule in pairs(removed) do
        if rule.sprite == blip.sprite and math.abs(rule.x - blip.coords.x) < SAME_PLACE
            and math.abs(rule.y - blip.coords.y) < SAME_PLACE then
            return true
        end
    end
    return false
end

-- `job` nur angeben, wenn er schon bekannt ist (false = keiner).
local function sync(src, job, merged)
    if job == nil then
        local ok, xPlayer = pcall(function() return ESX.GetPlayerFromId(src) end)
        job = ok and xPlayer and xPlayer.job and xPlayer.job.name or false
    end

    local identifier = identifierOf(src)
    local list = {}
    for _, blip in ipairs(merged or mergedBlips()) do
        if canSee(blip, job, identifier) then list[#list + 1] = publicCopy(blip) end
    end
    for _, blip in pairs(runtime) do
        if not isRemoved(blip) and canSee(blip, job, identifier) then list[#list + 1] = publicCopy(blip) end
    end
    TriggerClientEvent('ms_blip:client:sync', src, list, #trashList())
end

local function syncRemoved(target)
    local list = {}
    for _, rule in ipairs(removedList()) do list[#list + 1] = { sprite = rule.sprite, x = rule.x, y = rule.y } end
    TriggerClientEvent('ms_blip:client:removed', target, list)
end

local function syncAll()
    local merged = mergedBlips()
    for _, src in ipairs(GetPlayers()) do sync(tonumber(src), nil, merged) end

    if next(editors) then
        local blips, ids, trash = editorList(), iconList(), trashList()
        for src in pairs(editors) do TriggerClientEvent('ms_blip:client:editorList', src, blips, ids, trash) end
    end
end

-- Aktionen des Creators ---------------------------------------------------------------------------
-- Jede gibt true und ein Ergebnis zurück oder false, einen Fehlercode und Einzelheiten.

local actions = {}

local function randomId()
    return ('%x%04x'):format(os.time(), math.random(0, 0xffff))
end

local function newBlipId()
    local id
    repeat id = 'blip_' .. randomId() until not saved[id]
    return id
end

local function storeIcon(data)
    for id, existing in pairs(icons) do
        if existing == data then return id end
    end
    local id
    repeat id = randomId() until not icons[id]
    icons[id] = data
    return id
end

function actions.addIcon(_, data)
    if not isIcon(data.image) then return false, 'icon' end
    local id = storeIcon(data.image)
    if not saveIcons() then return false, 'write' end
    return true, id
end

function actions.save(src, data)
    local blip, problem = sanitize(data)
    if not blip then return false, problem end

    local id, existing = data.id, nil
    if id ~= nil then
        existing = type(id) == 'string' and (saved[id] or base[id])
        if not existing or existing.deleted then return false, 'missing' end
    end

    blip.id = id or newBlipId()
    blip.source = base[blip.id] and 'override' or 'custom'
    blip.owner = existing and existing.owner or identifierOf(src)
    blip.created = existing and existing.created or os.time()
    blip.rev = nextRevision()
    saved[blip.id] = blip
    return true, blip.id
end

function actions.delete(_, data)
    local id = data.id
    if type(id) ~= 'string' or not (saved[id] or base[id]) then return false, 'missing' end
    saved[id] = base[id] and { id = id, deleted = true } or nil
    return true
end

-- Setzt einen geänderten config.lua-Blip auf den Stand der Datei zurück.
function actions.reset(_, data)
    if type(data.id) ~= 'string' or not base[data.id] then return false, 'missing' end
    saved[data.id] = nil
    base[data.id].rev = nextRevision()
    return true
end

-- Blendet einen Blip eines anderen Scripts für alle Spieler aus.
function actions.removeForeign(_, data)
    local rule = foreignRule(data)
    if not rule then return false, 'invalid' end
    removed[rule.id] = rule
    syncRemoved(-1)
    return true
end

-- Holt einen Blip aus dem Papierkorb zurück.
function actions.restore(_, data)
    local id = data.id
    if type(id) ~= 'string' then return false, 'missing' end
    if removed[id] then
        removed[id] = nil
        syncRemoved(-1)
    elseif base[id] and saved[id] and saved[id].deleted then
        saved[id] = nil
    else
        return false, 'missing'
    end
    return true
end

-- Erst alles prüfen, dann speichern, damit ein fehlerhafter Import nichts hinterlässt.
function actions.import(src, data)
    if type(data.blips) ~= 'table' or #data.blips == 0 or #data.blips > 1000 then return false, 'import' end

    local images = type(data.icons) == 'table' and data.icons or {}
    for _, icon in pairs(images) do
        if not isIcon(icon) then return false, 'icon' end
    end

    local checked, pictures = {}, {}
    for index, entry in ipairs(data.blips) do
        local blip, problem = sanitize(entry)
        if not blip then return false, 'import', { index = index, field = problem } end
        checked[index] = blip
        local id = type(entry.symbol) == 'string' and iconId(entry)
        pictures[index] = id and images[id] or false
    end

    local owner, hasPictures = identifierOf(src), false
    for index, blip in ipairs(checked) do
        if pictures[index] then
            blip.symbol = 'icon:' .. storeIcon(pictures[index])
            hasPictures = true
        end
        blip.id, blip.source, blip.owner = newBlipId(), 'custom', owner
        blip.created, blip.rev = os.time(), nextRevision()
        saved[blip.id] = blip
    end
    if hasPictures and not saveIcons() then log(1, '%s konnte nicht geschrieben werden.', ICON_FILE) end
    return true, #checked
end

-- Bild aus dem Internet laden ------------------------------------------------------------------
-- Der Server holt das Bild einmal und reicht es an den Creator weiter. Der schneidet es zu,
-- gespeichert wird nur das fertige Symbol. Spieler rufen den Link nie auf.

local BASE64 <const> = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'

local function toBase64(data)
    local char = {}
    for i = 0, 63 do char[i] = BASE64:sub(i + 1, i + 1) end

    local out = {}
    for i = 1, #data - 2, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a << 16 | b << 8 | c
        out[#out + 1] = char[n >> 18] .. char[n >> 12 & 63] .. char[n >> 6 & 63] .. char[n & 63]
        if i % 150000 == 1 then Wait(0) end    -- große Bilder dürfen den Server nicht anhalten
    end

    local rest = #data % 3
    if rest == 1 then
        local n = data:byte(-1) << 16
        out[#out + 1] = char[n >> 18] .. char[n >> 12 & 63] .. '=='
    elseif rest == 2 then
        local a, b = data:byte(-2, -1)
        local n = a << 16 | b << 8
        out[#out + 1] = char[n >> 18] .. char[n >> 12 & 63] .. char[n >> 6 & 63] .. '='
    end
    return table.concat(out)
end

local function imageType(data)
    if data:sub(1, 8) == '\137PNG\r\n\26\n' then return 'image/png' end
    if data:sub(1, 3) == '\255\216\255' then return 'image/jpeg' end
    if data:sub(1, 4) == 'GIF8' then return 'image/gif' end
    if data:sub(1, 4) == 'RIFF' and data:sub(9, 12) == 'WEBP' then return 'image/webp' end
end

-- Nur öffentliche Adressen, damit niemand über den Creator interne Dienste abfragt.
local function isPublicLink(url)
    if type(url) ~= 'string' or #url > 1000 then return false end
    local host = url:match('^https://([%w%.%-]+)/')
    if not host or not host:find('%a[%w%-]*$') or not host:find('.', 1, true) then return false end
    host = host:lower()
    for _, ending in ipairs({ '%.local$', '%.internal$', '%.localhost$', '%.lan$' }) do
        if host:find(ending) then return false end
    end
    return true
end

local function fetchImage(src, requestId, url)
    local function reply(ok, result)
        TriggerLatentClientEvent('ms_blip:client:result', src, 2000000, requestId, ok, result)
    end
    if not isPublicLink(url) then return reply(false, 'link') end

    PerformHttpRequest(url, function(status, body)
        if status ~= 200 or type(body) ~= 'string' then return reply(false, 'download') end
        if #body > MAX_DOWNLOAD then return reply(false, 'tooBig') end
        local mime = imageType(body)
        if not mime then return reply(false, 'noImage') end
        CreateThread(function() reply(true, ('data:%s;base64,%s'):format(mime, toBase64(body))) end)
    end, 'GET')
end

-- Anfragen vom Client -----------------------------------------------------------------------------

local function isAdmin(src)
    if IsPlayerAceAllowed(tostring(src), Config.AcePermission) then return true end

    local xPlayer = ESX.GetPlayerFromId(src)
    local group = xPlayer and xPlayer.getGroup()
    for _, name in ipairs(Config.AdminGroups) do
        if name == group then return true end
    end
    return false
end

local function handleAction(src, requestId, name, data)
    local function reply(ok, result, detail)
        TriggerClientEvent('ms_blip:client:result', src, requestId, ok, result, detail)
    end

    if not isAdmin(src) then
        log(3, '%s (%d) hat ohne Berechtigung "%s" aufgerufen.', GetPlayerName(src) or '?', src, tostring(name))
        return reply(false, 'permission')
    end
    if name == 'fetchImage' then return fetchImage(src, requestId, data.url) end

    local action = type(name) == 'string' and actions[name]
    if not action then return reply(false, 'error') end

    local ok, result, detail = action(src, data)
    if ok and name ~= 'addIcon' then
        local written = saveBlips()
        syncAll()
        if not written then
            log(1, '%s konnte nicht geschrieben werden. Schreibrechte des Ordners prüfen.', DATA_FILE)
            return reply(false, 'write')
        end
    end
    reply(ok, result, detail)
end

RegisterNetEvent('ms_blip:server:action', function(requestId, name, data)
    local src = source
    if type(requestId) ~= 'number' then return end

    -- Auch bei einem Fehler im Script bekommt der Creator sofort eine Antwort.
    local fine, problem = pcall(handleAction, src, requestId, name, type(data) == 'table' and data or {})
    if not fine then
        print(('^1[ms_blip] Fehler bei "%s": %s^7'):format(tostring(name), problem))
        TriggerClientEvent('ms_blip:client:result', src, requestId, false, 'error')
    end
end)

RegisterCommand(Config.EditorCommand, function(src)
    if src == 0 then
        print('[ms_blip] Der Blip-Creator lässt sich nur im Spiel öffnen.')
        return
    end
    if not isAdmin(src) then
        TriggerClientEvent('ms_blip:client:notify', src, 'Dafür fehlt dir die Berechtigung.')
        return
    end
    editors[src] = true
    TriggerClientEvent('ms_blip:client:openEditor', src, editorList(), jobList(), iconList(), trashList())
end, false)

RegisterNetEvent('ms_blip:server:editorClosed', function()
    editors[source] = nil
end)

-- Verbindungstest für /blipcheck
RegisterNetEvent('ms_blip:server:ping', function(kind)
    if kind == 'small' then
        TriggerClientEvent('ms_blip:client:pong', source, kind)
    elseif kind == 'large' then
        TriggerLatentClientEvent('ms_blip:client:pong', source, 500000, kind)
    end
end)

RegisterNetEvent('ms_blip:server:ready', function()
    local src = source
    syncRemoved(src)
    sync(src)
end)

-- Clients holen sich nur die Bilder, die sie für ihre Blips brauchen.
RegisterNetEvent('ms_blip:server:icons', function(ids)
    local src = source
    if type(ids) ~= 'table' then return end
    delivered[src] = delivered[src] or {}
    for index = 1, math.min(#ids, 1000) do
        local id = ids[index]
        if type(id) == 'string' and icons[id] and not delivered[src][id] then
            delivered[src][id] = true
            TriggerLatentClientEvent('ms_blip:client:icon', src, 500000, id, icons[id])
        end
    end
end)

-- Spielerereignisse -------------------------------------------------------------------------------

AddEventHandler('esx:playerLoaded', function(src) sync(src) end)
AddEventHandler('esx:setJob', function(src, job) sync(src, job and job.name or false) end)
AddEventHandler('esx:playerLogout', function(src) sync(src, false) end)

AddEventHandler('playerDropped', function()
    editors[source] = nil
    delivered[source] = nil
end)

-- Exports für andere Ressourcen -------------------------------------------------------------------
-- Diese Blips werden nicht gespeichert und verschwinden mit der Ressource.

exports('addBlip', function(data)
    local blip, problem = sanitize(data)
    if not blip then return nil, problem end
    if blip.visibility == 'owner' then return nil, 'visibility' end

    blip.resource = GetInvokingResource() or RESOURCE
    blip.source, blip.rev = 'resource', nextRevision()
    blip.id = ('res_%s_%s'):format(blip.resource, data.id or blip.rev)
    runtime[blip.id] = blip
    syncAll()
    return blip.id
end)

exports('removeBlip', function(id)
    if not runtime[id] then return false end
    runtime[id] = nil
    syncAll()
    return true
end)

exports('getBlips', function()
    local list = editorList()
    for _, blip in pairs(runtime) do list[#list + 1] = publicCopy(blip) end
    return list
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE then return end
    local changed = false
    for id, blip in pairs(runtime) do
        if blip.resource == resource then
            runtime[id] = nil
            changed = true
        end
    end
    if changed then syncAll() end
end)

-- Start -------------------------------------------------------------------------------------------

loadIcons()
loadConfig()
-- Ist blips.json beschädigt, bleiben alle Bilder erhalten.
if loadBlips() then dropUnusedIcons() end

-- Nach einem Neustart der Ressource bekommen alle Spieler ihre Blips von selbst.
CreateThread(function()
    Wait(5000)
    syncRemoved(-1)
    syncAll()
end)
