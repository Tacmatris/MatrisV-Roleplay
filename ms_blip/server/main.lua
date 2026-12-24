local ESX = exports['es_extended']:getSharedObject()

local RESOURCE <const> = GetCurrentResourceName()
local DATA_FILE <const> = 'blips.json'
local ICON_FILE <const> = 'icons.json'
local MAX_ICON_LENGTH <const> = 120000      -- Zeichen; ein Symbol hat 128 x 128 Pixel
local MAX_DOWNLOAD <const> = 8 * 1024 * 1024
local PNG_PREFIX <const> = 'data:image/png;base64,'

local base, baseOrder = {}, {}   -- Blips aus der config.lua
local saved = {}                 -- im Spiel angelegt oder geändert (blips.json)
local runtime = {}               -- von anderen Ressourcen per Export angelegt
local removed = {}               -- ausgeblendete Blips anderer Scripts: [Schlüssel] = { sprite, x, y, ... }
local editors = {}               -- Spieler mit geöffnetem Creator
local icons = {}                 -- eigene Symbole: [id] = PNG als Data-URL (icons.json)
local delivered = {}             -- [Spieler][id] = true, jedes Symbol geht nur einmal raus
local revision = os.time()

local function nextRevision()
    revision = revision + 1
    return revision
end

-- Prüfung ---------------------------------------------------------------------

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
    if not value then return nil end
    if value == '' or value:match('^https://[^%s"\'<>]+$') then return value end
    if value:match('^images/[%w_%-%.]+$') then return value end
    return nil
end

local IMAGE_FILES <const> = { png = true, jpg = true, jpeg = true, webp = true, gif = true }

-- Eigenes Symbol: Datei aus html/images oder ein im Creator gespeichertes Bild.
local function symbol(value)
    value = text(value, 200)
    if not value or value == '' then return value end
    local extension = value:match('^images/[%w_%-%.]+%.(%a+)$')
    if extension and IMAGE_FILES[extension:lower()] then return value end
    local id = value:match('^icon:(%w+)$')
    if id then return icons[id] and value or '' end
    return nil
end

local function sanitizeZone(zone, color)
    if type(zone) ~= 'table' then return nil end

    local result = {
        shape = zone.shape,
        color = integer(zone.color, 0, 85, color),
        alpha = integer(zone.alpha, 0, 255, 100)
    }

    if zone.shape == 'circle' then
        result.radius = number(zone.radius, 1, 10000, 100)
        if not result.radius then return nil, 'zone' end
    elseif zone.shape == 'rect' then
        result.width = number(zone.width, 1, 10000, 100)
        result.height = number(zone.height, 1, 10000, 100)
        result.rotation = integer(zone.rotation, 0, 360, 0)
        if not (result.width and result.height and result.rotation) then return nil, 'zone' end
    else
        return nil, 'zone'
    end

    if not (result.color and result.alpha) then return nil, 'zone' end
    return result
end

-- Liefert einen geprüften Blip oder nil + Fehlercode.
local function sanitize(input)
    if type(input) ~= 'table' then return nil, 'invalid' end

    local label = text(input.label, 80)
    if not label or label == '' then return nil, 'label' end

    local description = text(input.description, 600)
    if not description then return nil, 'description' end

    local picture = image(input.image)
    if not picture then return nil, 'image' end

    local ownSymbol = symbol(input.symbol)
    if not ownSymbol then return nil, 'symbol' end

    local coords = input.coords
    local kind = type(coords)
    if kind ~= 'table' and kind ~= 'vector3' and kind ~= 'vector4' then return nil, 'coords' end
    local x = number(coords.x, -16000, 16000)
    local y = number(coords.y, -16000, 16000)
    local z = number(coords.z, -1000, 3000, 30)
    if not (x and y and z) then return nil, 'coords' end

    local sprite = integer(input.sprite, 0, 2000, 1)
    local color = integer(input.color, 0, 85, 0)
    local scale = number(input.scale, 0.1, 3, 0.7)
    local display = integer(input.display, 2, 10, 4)
    if not (sprite and color and scale and display) then return nil, 'style' end

    local zone, zoneError = sanitizeZone(input.zone, color)
    if zoneError then return nil, zoneError end
    if input.showIcon == false and not zone then return nil, 'empty' end

    local visibility = input.visibility or 'all'
    local jobs
    if visibility == 'jobs' then
        jobs = {}
        if type(input.jobs) == 'table' then
            for _, job in ipairs(input.jobs) do
                if type(job) == 'string' and #job <= 60 and job:match('^[%w_%-]+$') and #jobs < 50 then
                    jobs[#jobs + 1] = job
                end
            end
        end
        if #jobs == 0 then return nil, 'jobs' end
    elseif visibility ~= 'all' and visibility ~= 'owner' then
        return nil, 'visibility'
    end

    return {
        label = label,
        description = description,
        image = picture,
        coords = { x = x, y = y, z = z },
        sprite = sprite,
        symbol = ownSymbol,
        color = color,
        scale = scale,
        display = display,
        shortRange = input.shortRange ~= false,
        showIcon = input.showIcon ~= false,
        zone = zone,
        visibility = visibility,
        jobs = jobs
    }
end

-- Laden und Speichern ---------------------------------------------------------

local function loadConfig()
    local used = {}
    for index, entry in ipairs(Config.Blips or {}) do
        local blip, err = sanitize(entry)
        if blip then
            -- Die ID hängt am Namen, damit Änderungen aus dem Creator auch nach
            -- dem Umsortieren der config.lua noch zum richtigen Blip gehören.
            local slug = 'cfg_' .. blip.label:lower():gsub('[^%w]+', '_')
            used[slug] = (used[slug] or 0) + 1
            local id = used[slug] == 1 and slug or ('%s_%d'):format(slug, used[slug])

            blip.id, blip.source, blip.rev = id, 'config', nextRevision()
            base[id] = blip
            baseOrder[#baseOrder + 1] = id
        else
            print(('^1[ms_blip] Blip #%d in der config.lua ist ungültig (Feld: %s) und wird übersprungen.^7'):format(index, err))
        end
    end
end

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

-- Beschreibt einen Blip eines anderen Scripts. Er hat keine ID, daher zählen Symbol und Position.
local function foreignRule(input)
    if type(input) ~= 'table' then return nil end
    local sprite = integer(input.sprite, 0, 2000)
    local x, y = number(input.x, -16000, 16000), number(input.y, -16000, 16000)
    local label = text(input.label, 120)
    if not (sprite and x and y and label) then return nil end
    return {
        id = ('ext_%d_%d_%d'):format(sprite, math.floor(x + 0.5), math.floor(y + 0.5)),
        sprite = sprite, x = x, y = y,
        color = integer(input.color, 0, 85, 0) or 0,
        label = label
    }
end

local function readJson(file)
    local raw = GetResourceKvpString(file) or LoadResourceFile(RESOURCE, file)
    if not raw or raw == '' then return nil end

    local ok, data = pcall(json.decode, raw)
    if ok and type(data) == 'table' then return data end

    local backup = file:gsub('%.json$', ('.defekt-%d.json'):format(os.time()))
    SaveResourceFile(RESOURCE, backup, raw, -1)
    print(('^1[ms_blip] %s ist beschädigt. Der Inhalt wurde als %s gesichert.^7'):format(file, backup))
end

local function isIcon(data)
    return type(data) == 'string' and #data <= MAX_ICON_LENGTH
        and data:sub(1, #PNG_PREFIX + 11) == PNG_PREFIX .. 'iVBORw0KGgo'
        and data:find('^[%w+/]+=*$', #PNG_PREFIX + 1) ~= nil
end

local function loadIcons()
    for id, data in pairs(readJson(ICON_FILE) or {}) do
        if type(id) == 'string' and id:match('^%w+$') and isIcon(data) then icons[id] = data end
    end
end

local function persistIcons()
    return writeFile(ICON_FILE, json.encode(icons))
end

-- Entfernt beim Start Bilder, die kein Blip mehr benutzt.
local function dropUnusedIcons()
    local used = {}
    for _, blip in pairs(saved) do
        local id = blip.symbol and blip.symbol:match('^icon:(%w+)$')
        if id then used[id] = true end
    end
    local changed = false
    for id in pairs(icons) do
        if not used[id] then
            icons[id] = nil
            changed = true
        end
    end
    if changed then persistIcons() end
end

local function loadSaved()
    local data = readJson(DATA_FILE)
    if not data or type(data.blips) ~= 'table' then return false end

    for _, entry in ipairs(type(data.removed) == 'table' and data.removed or {}) do
        local rule = foreignRule(entry)
        if rule then removed[rule.id] = rule end
    end

    for _, entry in ipairs(data.blips) do
        if type(entry) == 'table' and type(entry.id) == 'string' then
            if entry.deleted then
                saved[entry.id] = { id = entry.id, deleted = true }
            else
                local blip, err = sanitize(entry)
                if blip then
                    blip.id = entry.id
                    blip.owner = entry.owner
                    blip.created = tonumber(entry.created) or 0
                    blip.source = base[entry.id] and 'override' or 'custom'
                    blip.rev = nextRevision()
                    saved[entry.id] = blip
                else
                    print(('^3[ms_blip] Gespeicherter Blip %s ist ungültig (Feld: %s).^7'):format(entry.id, err))
                end
            end
        end
    end
    return true
end

local function persist()
    local list = {}
    for _, blip in pairs(saved) do
        local copy = {}
        for key, value in pairs(blip) do
            if key ~= 'rev' and key ~= 'source' then copy[key] = value end
        end
        list[#list + 1] = copy
    end
    table.sort(list, function(a, b) return a.id < b.id end)

    local hidden = {}
    for _, rule in pairs(removed) do hidden[#hidden + 1] = rule end
    table.sort(hidden, function(a, b) return a.id < b.id end)

    return writeFile(DATA_FILE, json.encode({ version = 1, blips = list, removed = hidden }, { indent = true }))
end

-- Zusammenführen und Verteilen ------------------------------------------------

local function mergedBlips()
    local list = {}
    for _, id in ipairs(baseOrder) do
        local override = saved[id]
        if not override then
            list[#list + 1] = base[id]
        elseif not override.deleted then
            list[#list + 1] = override
        end
    end

    local custom = {}
    for id, blip in pairs(saved) do
        -- "cfg_" ohne passenden Eintrag: Der Blip wurde in der config.lua entfernt
        -- oder umbenannt. Ausblenden, sonst wäre er doppelt auf der Karte.
        if not base[id] and not blip.deleted and id:sub(1, 4) ~= 'cfg_' then
            custom[#custom + 1] = blip
        end
    end
    table.sort(custom, function(a, b)
        if a.created ~= b.created then return a.created < b.created end
        return a.id < b.id
    end)
    for _, blip in ipairs(custom) do list[#list + 1] = blip end

    return list
end

local function identifierOf(src)
    return GetPlayerIdentifierByType(tostring(src), 'license')
end

local function canSee(blip, job, identifier)
    if blip.visibility == 'owner' then
        return blip.owner ~= nil and blip.owner == identifier
    end
    if blip.visibility == 'jobs' then
        for _, name in ipairs(blip.jobs) do
            if name == job then return true end
        end
        return false
    end
    return true
end

-- Ohne Kennung des Erstellers, die geht andere Spieler nichts an.
local function publicCopy(blip)
    local copy = {}
    for key, value in pairs(blip) do
        if key ~= 'owner' and key ~= 'created' and key ~= 'resource' then copy[key] = value end
    end
    return copy
end

-- Wurde dieser per Export angelegte Blip im Creator gelöscht?
local function isRemoved(blip)
    for _, rule in pairs(removed) do
        if rule.sprite == blip.sprite and math.abs(rule.x - blip.coords.x) < 1.5 and math.abs(rule.y - blip.coords.y) < 1.5 then
            return true
        end
    end
    return false
end

-- Jeder Spieler bekommt nur die Blips, die er auch sehen darf.
local function sync(src, jobName, merged)
    if jobName == nil then
        local xPlayer = ESX.GetPlayerFromId(src)
        jobName = xPlayer and xPlayer.job and xPlayer.job.name or false
    end

    local identifier = identifierOf(src)
    local list = {}
    for _, blip in ipairs(merged or mergedBlips()) do
        if canSee(blip, jobName, identifier) then list[#list + 1] = publicCopy(blip) end
    end
    for _, blip in pairs(runtime) do
        if not isRemoved(blip) and canSee(blip, jobName, identifier) then list[#list + 1] = publicCopy(blip) end
    end
    TriggerClientEvent('ms_blip:client:sync', src, list)
end

local function editorList()
    local list = {}
    for _, blip in ipairs(mergedBlips()) do list[#list + 1] = publicCopy(blip) end
    return list
end

local function iconIds()
    local ids = {}
    for id in pairs(icons) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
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
    local hidden = {}
    for _, rule in pairs(removed) do hidden[#hidden + 1] = rule end
    table.sort(hidden, function(a, b) return a.id < b.id end)
    for _, rule in ipairs(hidden) do
        list[#list + 1] = { id = rule.id, label = rule.label, sprite = rule.sprite, color = rule.color, foreign = true }
    end
    return list
end

local function syncRemoved(target)
    local list = {}
    for _, rule in pairs(removed) do list[#list + 1] = { sprite = rule.sprite, x = rule.x, y = rule.y } end
    TriggerClientEvent('ms_blip:client:removed', target, list)
end

local function syncAll()
    local merged = mergedBlips()
    for _, src in ipairs(GetPlayers()) do sync(tonumber(src), nil, merged) end

    if next(editors) then
        local list = editorList()
        local ids, trash = iconIds(), trashList()
        for src in pairs(editors) do TriggerClientEvent('ms_blip:client:editorList', src, list, ids, trash) end
    end
end

-- Creator ------------------------------------------------------------------------

local function isAdmin(src)
    if IsPlayerAceAllowed(src, Config.AcePermission) then return true end

    local xPlayer = ESX.GetPlayerFromId(src)
    local group = xPlayer and xPlayer.getGroup()
    for _, name in ipairs(Config.AdminGroups) do
        if name == group then return true end
    end
    return false
end

local function jobList()
    local ok, jobs = pcall(function() return ESX.GetJobs() end)
    local list = {}
    if ok and type(jobs) == 'table' then
        for name, job in pairs(jobs) do
            list[#list + 1] = { name = name, label = type(job) == 'table' and job.label or name }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

local function newId()
    local id
    repeat id = ('blip_%x%04x'):format(os.time(), math.random(0, 0xffff)) until not saved[id]
    return id
end

local actions = {}

local function storeIcon(data)
    for id, existing in pairs(icons) do
        if existing == data then return id end
    end
    local id
    repeat id = ('%x%04x'):format(os.time(), math.random(0, 0xffff)) until not icons[id]
    icons[id] = data
    return id
end

function actions.addIcon(_, data)
    if not isIcon(data.image) then return false, 'icon' end
    local id = storeIcon(data.image)
    if not persistIcons() then return false, 'write' end
    return true, id
end

function actions.save(src, data)
    local blip, err = sanitize(data)
    if not blip then return false, err end

    local id = data.id
    local existing
    if id ~= nil then
        existing = type(id) == 'string' and (saved[id] or base[id])
        if not existing or existing.deleted then return false, 'missing' end
    else
        id = newId()
    end

    blip.id = id
    blip.source = base[id] and 'override' or 'custom'
    blip.owner = existing and existing.owner or identifierOf(src)
    blip.created = existing and existing.created or os.time()
    blip.rev = nextRevision()
    saved[id] = blip
    return true, id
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

function actions.import(src, data)
    if type(data.blips) ~= 'table' or #data.blips == 0 or #data.blips > 1000 then return false, 'import' end

    -- Mitgelieferte Bilder bekommen hier neue IDs. Erst prüfen, dann speichern,
    -- damit ein fehlerhafter Import nichts hinterlässt.
    local images = type(data.icons) == 'table' and data.icons or {}
    for _, icon in pairs(images) do
        if not isIcon(icon) then return false, 'icon' end
    end

    local checked, symbols = {}, {}
    for index, entry in ipairs(data.blips) do
        local id = type(entry) == 'table' and type(entry.symbol) == 'string' and entry.symbol:match('^icon:(%w+)$')
        if id and images[id] then symbols[index] = id end
        local blip, err = sanitize(entry)
        if not blip then return false, 'import', { index = index, field = err } end
        checked[index] = blip
    end

    local owner = identifierOf(src)
    for index, blip in ipairs(checked) do
        if symbols[index] then blip.symbol = 'icon:' .. storeIcon(images[symbols[index]]) end
        local id = newId()
        blip.id, blip.source, blip.owner = id, 'custom', owner
        blip.created, blip.rev = os.time(), nextRevision()
        saved[id] = blip
    end
    if next(symbols) and not persistIcons() then return false, 'write' end
    return true, #checked
end

-- Bild aus dem Internet laden ------------------------------------------------------
-- Der Server holt das Bild einmal und reicht es an den Creator weiter. Der schneidet
-- es zu, gespeichert wird nur das fertige Symbol. Spieler rufen den Link nie auf.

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
    return not (host:find('%.local$') or host:find('%.internal$') or host:find('%.localhost$') or host:find('%.lan$'))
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
        CreateThread(function()
            reply(true, ('data:%s;base64,%s'):format(mime, toBase64(body)))
        end)
    end, 'GET')
end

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

local function handleAction(src, requestId, name, data)
    local action = type(name) == 'string' and actions[name]
    if not action and name ~= 'fetchImage' then
        TriggerClientEvent('ms_blip:client:result', src, requestId, false, 'error')
        return
    end

    if not isAdmin(src) then
        print(('^3[ms_blip] %s (%d) hat ohne Berechtigung "%s" aufgerufen.^7'):format(GetPlayerName(src) or '?', src, name))
        TriggerClientEvent('ms_blip:client:result', src, requestId, false, 'permission')
        return
    end

    if name == 'fetchImage' then return fetchImage(src, requestId, data.url) end

    local ok, result, detail = action(src, data)
    if ok and name ~= 'addIcon' then
        local written = persist()
        syncAll()
        if not written then
            print(('^1[ms_blip] %s konnte nicht geschrieben werden. Schreibrechte des Ordners prüfen.^7'):format(DATA_FILE))
            ok, result = false, 'write'
        end
    end
    TriggerClientEvent('ms_blip:client:result', src, requestId, ok, result, detail)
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
    TriggerClientEvent('ms_blip:client:openEditor', src, editorList(), jobList(), iconIds(), trashList())
end, false)

RegisterNetEvent('ms_blip:server:editorClosed', function()
    editors[source] = nil
end)

-- Spielerereignisse --------------------------------------------------------------

RegisterNetEvent('ms_blip:server:ready', function()
    syncRemoved(source)
    sync(source)
end)

AddEventHandler('esx:playerLoaded', function(src)
    sync(src)
end)

AddEventHandler('esx:setJob', function(src, job)
    sync(src, job and job.name or false)
end)

AddEventHandler('esx:playerLogout', function(src)
    sync(src, false)
end)

AddEventHandler('playerDropped', function()
    editors[source] = nil
    delivered[source] = nil
end)

-- Exports für andere Ressourcen ---------------------------------------------------
-- Diese Blips werden nicht gespeichert und verschwinden mit der Ressource.

exports('addBlip', function(data)
    local blip, err = sanitize(data)
    if not blip then return nil, err end
    if blip.visibility == 'owner' then return nil, 'visibility' end

    local resource = GetInvokingResource() or RESOURCE
    local id = ('res_%s_%s'):format(resource, data.id or nextRevision())
    blip.id, blip.source, blip.resource, blip.rev = id, 'resource', resource, nextRevision()
    runtime[id] = blip
    syncAll()
    return id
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

loadIcons()
loadConfig()
-- Ist blips.json beschädigt, bleiben alle Bilder erhalten.
if loadSaved() then dropUnusedIcons() end
