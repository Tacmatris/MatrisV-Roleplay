local RESOURCE = GetCurrentResourceName()
local media = exports[RESOURCE] -- Funktionen aus server/media.js

-- so weit darf man von der Terminal-Koordinate weg sein (Reichweite + Zone + Lag-Reserve)
local TERMINAL_RANGE = Config.Terminal.distance + Config.Terminal.targetRadius + 0.5

local officers = {}  -- [src] = Fraktion
local cams = {}      -- [src] = { id, faction, name, started, live }
local terminals = {} -- [src] = { faction, coords, token }
local cooldowns = {} -- [src] = { [aktion] = GetGameTimer() }
local nextCamId = 0

local function notify(src, text, kind)
    TriggerClientEvent('matris_bodycam:notify', src, text, kind or 'info')
end

--- true, wenn die Aktion erlaubt ist. Sonst false + restliche Sekunden.
local function checkCooldown(src, action, seconds)
    local list = cooldowns[src] or {}
    cooldowns[src] = list
    local now = GetGameTimer()
    if list[action] and now < list[action] then
        return false, math.ceil((list[action] - now) / 1000)
    end
    list[action] = now + seconds * 1000
    return true
end

-- Webhooks an media.js geben und beim Start melden, wo noch etwas fehlt
CreateThread(function()
    Wait(500) -- bis media.js geladen ist
    local function clean(url) return type(url) == 'string' and url:match('^%s*(.-)%s*$') or '' end

    local webhooks = { default = clean(Config.DefaultWebhook) }
    for faction, url in pairs(Config.Webhooks or {}) do webhooks[faction] = clean(url) end
    media:setWebhooks(webhooks)

    for name, url in pairs(webhooks) do
        if name ~= 'default' and not Config.Factions[name] then
            print(('^3[matris_bodycam] config_webhooks.lua: Den Job "%s" gibt es in der config.lua nicht.^0'):format(name))
        end
        if url ~= '' and not url:find('^https://[%w%.]*discord[app]*%.com/api/webhooks/%d+/[%w_%-]+') then
            print(('^3[matris_bodycam] config_webhooks.lua: Der Webhook bei "%s" sieht nicht wie ein Discord-Webhook aus.^0'):format(name))
        end
    end
    for faction in pairs(Config.Factions) do
        local url = webhooks[faction] or ''
        if url == '' then url = webhooks.default end
        if url == '' then url = GetConvar('matris_bodycam_webhook_' .. faction, '') end
        if url == '' then url = GetConvar('matris_bodycam_webhook', '') end
        if url == '' then
            print(('^3[matris_bodycam] Kein Discord-Webhook fuer "%s". Aufnahmen bleiben auf dem Server liegen, bis einer in config_webhooks.lua steht.^0'):format(faction))
        end
    end
end)

local function positionOf(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

---------------------------------------------------------------------------
-- Terminal
---------------------------------------------------------------------------

local function camListFor(faction)
    local list = {}
    for _, cam in pairs(cams) do
        if cam.faction == faction then
            list[#list + 1] = { id = cam.id, name = cam.name, seconds = os.time() - cam.started }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function pushCamList(faction)
    local list = camListFor(faction)
    for src, terminal in pairs(terminals) do
        if terminal.faction == faction then
            TriggerClientEvent('matris_bodycam:terminalList', src, list)
        end
    end
end

--- Livebilder nur senden lassen, solange jemand das Terminal der Fraktion offen hat.
local function updateLiveState(faction)
    local watched = false
    for _, terminal in pairs(terminals) do
        if terminal.faction == faction then watched = true break end
    end

    for camSrc, cam in pairs(cams) do
        if cam.faction == faction and cam.live ~= watched then
            cam.live = watched
            TriggerClientEvent('matris_bodycam:live', camSrc, watched)
        end
    end
end

local function closeTerminal(src)
    local terminal = terminals[src]
    if not terminal then return end
    terminals[src] = nil
    media:unwatch(terminal.token)
    updateLiveState(terminal.faction)
    TriggerClientEvent('matris_bodycam:terminalClosed', src)
end

---------------------------------------------------------------------------
-- Bodycam
---------------------------------------------------------------------------

local function startCam(src, faction, name, badge, needsItem)
    nextCamId = nextCamId + 1
    local info = Config.Factions[faction]
    local cam = { id = nextCamId, faction = faction, name = name, started = os.time(), live = false, needsItem = needsItem }

    local token = media:openRecording(cam.id, {
        player = src,
        name = name,
        faction = faction,
        label = info.label,
        short = info.short,
        color = info.color,
        started = cam.started,
    }, {
        bitrate = Config.Recording.bitrate,
        maxPartMB = Config.Recording.maxPartMB,
    })

    if not token then
        notify(src, 'Bodycam konnte nicht gestartet werden.', 'error')
        return
    end

    cams[src] = cam
    TriggerClientEvent('matris_bodycam:start', src, { token = token, faction = faction, rank = badge.rank, name = badge.name })
    updateLiveState(faction) -- ist ein Terminal offen, erscheint das Bild dort sofort
    pushCamList(faction)
end

local function stopCam(src, reason)
    local cam = cams[src]
    if not cam then return end
    cams[src] = nil

    media:closeRecording(cam.id, reason)
    if reason ~= 'disconnect' then
        TriggerClientEvent('matris_bodycam:stop', src, reason)
    end
    pushCamList(cam.faction)
end

local function hasBodycamItem(src)
    if HasItem(src, Config.BodycamItem) then return true end
    notify(src, 'Du hast keine Bodycam dabei.', 'error')
    return false
end

--- needsItem = false nur beim Befehl, wenn die Config das erlaubt
local function toggleCam(src, needsItem)
    if cams[src] then
        stopCam(src, 'manual')
        return
    end

    local faction, name, badge = GetOfficer(src)
    if not faction then
        notify(src, 'Du bist nicht im Dienst oder darfst keine Bodycam tragen.', 'error')
        return
    end
    if needsItem and not hasBodycamItem(src) then return end
    if not checkCooldown(src, 'bodycam', 3) then return end
    startCam(src, faction, name, badge, needsItem)
end

-- ox_inventory meldet die Benutzung ueber den Client, ESX und QBCore direkt hier
RegisterNetEvent('matris_bodycam:toggle', function() toggleCam(source, true) end)
OnItemUsed(Config.BodycamItem, function(src) toggleCam(src, true) end)

if Config.BodycamCommand.name ~= '' then
    RegisterCommand(Config.BodycamCommand.name, function(src)
        if src > 0 then toggleCam(src, Config.BodycamCommand.needsItem) end -- 0 = Serverkonsole
    end, false)
end

-- kommt aus media.js, sobald ein Video fertig bei Discord liegt (oder nicht)
AddEventHandler('matris_bodycam:archived', function(player, ok)
    if not player or not GetPlayerName(player) then return end
    if ok then
        notify(player, 'Bodycam-Video wurde archiviert.', 'success')
    else
        notify(player, 'Bodycam-Video konnte nicht archiviert werden. Bitte der Serverleitung melden.', 'error')
    end
end)

---------------------------------------------------------------------------
-- Fraktion aktuell halten
---------------------------------------------------------------------------

local function refreshOfficer(src, force)
    if not GetPlayerName(src) then return nil end
    local faction, name = GetOfficer(src)

    if force or officers[src] ~= faction then
        officers[src] = faction
        TriggerClientEvent('matris_bodycam:faction', src, faction)
    end
    -- Job gewechselt oder ausser Dienst: Zugriff auf den alten Kanal sofort beenden
    if cams[src] and cams[src].faction ~= faction then stopCam(src, 'job') end
    if terminals[src] and terminals[src].faction ~= faction then closeTerminal(src) end

    return faction, name
end

OnOfficerChanged(refreshOfficer)

RegisterNetEvent('matris_bodycam:ready', function()
    local src = source
    if checkCooldown(src, 'ready', 2) then refreshOfficer(src, true) end
end)

-- Sicherheitsnetz, falls ein Framework-Fork die ueblichen Events nicht ausloest
CreateThread(function()
    while true do
        Wait(20000)
        for _, id in ipairs(GetPlayers()) do
            refreshOfficer(tonumber(id))
            Wait(50)
        end
    end
end)

CreateThread(function()
    while true do
        Wait(2000)
        local now = os.time()

        local expired = {}
        for src, cam in pairs(cams) do
            if now - cam.started >= Config.Recording.maxMinutes * 60 then expired[#expired + 1] = src end
        end
        for _, src in ipairs(expired) do stopCam(src, 'limit') end

        -- Item abgegeben: ohne Item koennte der Spieler die Bodycam nicht mehr ausschalten
        local lost = {}
        for src, cam in pairs(cams) do
            if cam.needsItem and not HasItem(src, Config.BodycamItem) then lost[#lost + 1] = src end
        end
        for _, src in ipairs(lost) do stopCam(src, 'item') end

        local left = {}
        for src, terminal in pairs(terminals) do
            local pos = positionOf(src)
            if not pos or #(pos - terminal.coords) > TERMINAL_RANGE + 2.0 then left[#left + 1] = src end
        end
        for _, src in ipairs(left) do closeTerminal(src) end
    end
end)

---------------------------------------------------------------------------
-- Terminal-Events
---------------------------------------------------------------------------

RegisterNetEvent('matris_bodycam:terminalOpen', function()
    local src = source
    if not checkCooldown(src, 'terminal', 1) then return end
    closeTerminal(src) -- falls der Server es noch fuer offen haelt, der Spieler aber nicht

    local faction = refreshOfficer(src)
    if not faction then
        notify(src, 'Du bist nicht im Dienst oder hast keinen Zugriff auf dieses Terminal.', 'error')
        return
    end
    local pos = positionOf(src)
    if not pos then
        notify(src, 'Terminal nicht verfügbar. Bitte der Serverleitung melden (OneSync).', 'error')
        return
    end

    for _, coords in ipairs(Config.Factions[faction].terminals) do
        if #(pos - coords) <= TERMINAL_RANGE then
            -- das Token gilt nur fuer die Bodycams dieser Fraktion
            local token = media:watch(faction)
            terminals[src] = { faction = faction, coords = coords, token = token }
            TriggerClientEvent('matris_bodycam:terminalOpened', src, faction, coords, camListFor(faction), token)
            updateLiveState(faction)
            return
        end
    end
    notify(src, 'Du bist zu weit vom Terminal entfernt.', 'error')
end)

RegisterNetEvent('matris_bodycam:terminalClose', function()
    closeTerminal(source)
end)

---------------------------------------------------------------------------
-- Panik und Standort
---------------------------------------------------------------------------

local alertSettings = { panic = Config.Panic, location = Config.Location }

RegisterNetEvent('matris_bodycam:alert', function(kind)
    local src = source
    local settings = type(kind) == 'string' and alertSettings[kind]
    if not settings then return end

    local faction, name = refreshOfficer(src)
    if not faction then return end

    local ok, remaining = checkCooldown(src, kind, settings.cooldown)
    if not ok then
        notify(src, ('Bitte noch %d Sekunden warten.'):format(remaining), 'error')
        return
    end

    -- Position kommt vom Server, nicht vom Spieler
    local pos = positionOf(src)
    if not pos then return end

    local alert = {
        kind = kind,
        sender = src,
        name = name,
        faction = faction,
        coords = pos,
    }
    for target, targetFaction in pairs(officers) do
        if settings.scope == 'all' or targetFaction == faction then
            TriggerClientEvent('matris_bodycam:alert', target, alert)
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    stopCam(src, 'disconnect')
    closeTerminal(src)
    officers[src] = nil
    cooldowns[src] = nil
end)
