local ESX = exports['es_extended']:getSharedObject()

local RESOURCE <const> = GetCurrentResourceName()
local DATA_FILE <const> = 'blips.json'

local base, baseOrder = {}, {}   -- Blips aus der config.lua
local saved = {}                 -- im Spiel angelegt oder geändert (blips.json)
local runtime = {}               -- von anderen Ressourcen per Export angelegt
local editors = {}               -- Spieler mit geöffnetem Creator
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

local function loadSaved()
    local raw = LoadResourceFile(RESOURCE, DATA_FILE)
    if not raw or raw == '' then return end

    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' or type(data.blips) ~= 'table' then
        local backup = ('blips.defekt-%d.json'):format(os.time())
        SaveResourceFile(RESOURCE, backup, raw, -1)
        print(('^1[ms_blip] %s ist beschädigt. Der Inhalt wurde als %s gesichert.^7'):format(DATA_FILE, backup))
        return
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

    return SaveResourceFile(RESOURCE, DATA_FILE, json.encode({ version = 1, blips = list }, { indent = true }), -1)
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
        if canSee(blip, jobName, identifier) then list[#list + 1] = publicCopy(blip) end
    end
    TriggerClientEvent('ms_blip:client:sync', src, list)
end

local function editorList()
    local list = {}
    for _, blip in ipairs(mergedBlips()) do list[#list + 1] = publicCopy(blip) end
    return list
end

local function syncAll()
    local merged = mergedBlips()
    for _, src in ipairs(GetPlayers()) do sync(tonumber(src), nil, merged) end

    if next(editors) then
        local list = editorList()
        for src in pairs(editors) do TriggerClientEvent('ms_blip:client:editorList', src, list) end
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

-- Holt alle im Creator gelöschten config.lua-Blips zurück.
function actions.restoreDeleted()
    for id, blip in pairs(saved) do
        if blip.deleted then saved[id] = nil end
    end
    return true
end

function actions.import(src, data)
    if type(data.blips) ~= 'table' or #data.blips == 0 or #data.blips > 1000 then return false, 'import' end

    local checked = {}
    for index, entry in ipairs(data.blips) do
        local blip, err = sanitize(entry)
        if not blip then return false, 'import', { index = index, field = err } end
        checked[index] = blip
    end

    local owner = identifierOf(src)
    for _, blip in ipairs(checked) do
        local id = newId()
        blip.id, blip.source, blip.owner = id, 'custom', owner
        blip.created, blip.rev = os.time(), nextRevision()
        saved[id] = blip
    end
    return true, #checked
end

RegisterNetEvent('ms_blip:server:action', function(requestId, name, data)
    local src = source
    local action = type(name) == 'string' and actions[name]
    if type(requestId) ~= 'number' or not action then return end

    if not isAdmin(src) then
        print(('^3[ms_blip] %s (%d) hat ohne Berechtigung "%s" aufgerufen.^7'):format(GetPlayerName(src) or '?', src, name))
        TriggerClientEvent('ms_blip:client:result', src, requestId, false, 'permission')
        return
    end

    local ok, result, detail = action(src, type(data) == 'table' and data or {})
    if ok then
        local written = persist()
        syncAll()
        if not written then
            print(('^1[ms_blip] %s konnte nicht geschrieben werden. Schreibrechte des Ordners prüfen.^7'):format(DATA_FILE))
            ok, result = false, 'write'
        end
    end
    TriggerClientEvent('ms_blip:client:result', src, requestId, ok, result, detail)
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
    TriggerClientEvent('ms_blip:client:openEditor', src, editorList(), jobList())
end, false)

RegisterNetEvent('ms_blip:server:editorClosed', function()
    editors[source] = nil
end)

-- Spielerereignisse --------------------------------------------------------------

RegisterNetEvent('ms_blip:server:ready', function()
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

loadConfig()
loadSaved()
