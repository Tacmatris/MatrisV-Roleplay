local RESOURCE = GetCurrentResourceName()
local media = exports[RESOURCE] -- Funktionen aus server/media.js

-- so weit darf man von der Terminal-Koordinate weg sein (Reichweite + Zone + Lag-Reserve)
local TERMINAL_RANGE = Config.Terminal.distance + Config.Terminal.targetRadius + 0.5

local officers = {}  -- [src] = Fraktion
local cams = {}      -- [src] = { id, faction, name, started, live }
local terminals = {} -- [src] = { faction, coords, camSrc, token }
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

--- Livebild nur senden lassen, wenn auch jemand zuschaut.
local function updateLiveState(camSrc)
    local cam = cams[camSrc]
    if not cam then return end

    local watched = false
    for _, terminal in pairs(terminals) do
        if terminal.camSrc == camSrc then watched = true break end
    end

    if cam.live ~= watched then
        cam.live = watched
        TriggerClientEvent('matris_bodycam:live', camSrc, watched)
    end
end

local function stopWatching(src)
    local terminal = terminals[src]
    if not terminal or not terminal.token then return end
    local camSrc = terminal.camSrc
    media:unwatch(terminal.token)
    terminal.token, terminal.camSrc = nil, nil
    updateLiveState(camSrc)
end

local function closeTerminal(src)
    if not terminals[src] then return end
    stopWatching(src)
    terminals[src] = nil
    TriggerClientEvent('matris_bodycam:terminalClosed', src)
end

---------------------------------------------------------------------------
-- Bodycam
---------------------------------------------------------------------------

local function startCam(src, faction, name, badge)
    nextCamId = nextCamId + 1
    local info = Config.Factions[faction]
    local cam = { id = nextCamId, faction = faction, name = name, started = os.time(), live = false }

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
    pushCamList(faction)
end

local function stopCam(src, reason)
    local cam = cams[src]
    if not cam then return end
    cams[src] = nil

    for viewer, terminal in pairs(terminals) do
        if terminal.camSrc == src then stopWatching(viewer) end
    end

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

local function toggleCam(src)
    if cams[src] then
        stopCam(src, 'manual')
        return
    end

    local faction, name, badge = GetOfficer(src)
    if not faction or not hasBodycamItem(src) then return end
    if not checkCooldown(src, 'bodycam', 3) then return end
    startCam(src, faction, name, badge)
end

-- ox_inventory meldet die Benutzung ueber den Client, ESX und QBCore direkt hier
RegisterNetEvent('matris_bodycam:toggle', function() toggleCam(source) end)
OnItemUsed(Config.BodycamItem, function(src) toggleCam(src) end)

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
        for src in pairs(cams) do
            if not HasItem(src, Config.BodycamItem) then lost[#lost + 1] = src end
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
    if terminals[src] or not checkCooldown(src, 'terminal', 1) then return end

    local faction = refreshOfficer(src)
    local pos = positionOf(src)
    if not faction or not pos then return end

    for _, coords in ipairs(Config.Factions[faction].terminals) do
        if #(pos - coords) <= TERMINAL_RANGE then
            terminals[src] = { faction = faction, coords = coords }
            TriggerClientEvent('matris_bodycam:terminalOpened', src, faction, coords, camListFor(faction))
            return
        end
    end
end)

RegisterNetEvent('matris_bodycam:terminalClose', function()
    closeTerminal(source)
end)

RegisterNetEvent('matris_bodycam:watch', function(camId)
    local src = source
    if not terminals[src] or not checkCooldown(src, 'watch', 0.25) then return end

    local faction = refreshOfficer(src)
    local terminal = terminals[src]
    if not terminal then return end
    stopWatching(src)

    for camSrc, cam in pairs(cams) do
        if cam.id == camId and cam.faction == faction then
            terminal.token = media:watch(cam.id)
            terminal.camSrc = camSrc
            TriggerClientEvent('matris_bodycam:watching', src, cam.id, terminal.token)
            updateLiveState(camSrc)
            return
        end
    end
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
    if terminals[src] then
        stopWatching(src)
        terminals[src] = nil
    end
    officers[src] = nil
    cooldowns[src] = nil
end)
