local RESOURCE = GetCurrentResourceName()

local myFaction = nil
local recording = false
local terminalOpen = false
local terminalCoords = nil
local blips = {}

local function send(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end

local function toast(text, kind)
    send('toast', { text = text, kind = kind or 'info' })
end

local function apiUrl()
    local base = Config.PublicUrl ~= '' and Config.PublicUrl or ('http://' .. GetCurrentServerEndpoint())
    return ('%s/%s'):format((base:gsub('/+$', '')), RESOURCE)
end

---------------------------------------------------------------------------
-- Tasten
---------------------------------------------------------------------------

local function sendAlert(kind)
    if not myFaction or IsPauseMenuActive() then return end
    TriggerServerEvent('matris_bodycam:alert', kind)
end

RegisterCommand('matris_panic', function() sendAlert('panic') end, false)
RegisterCommand('matris_standort', function() sendAlert('location') end, false)
local function toggleBodycam()
    if (myFaction or recording) and not IsPauseMenuActive() then
        TriggerServerEvent('matris_bodycam:toggle')
    end
end
RegisterCommand('bodycam', toggleBodycam, false)

RegisterKeyMapping('matris_panic', 'Panikbutton', 'keyboard', Config.Keys.panic)
RegisterKeyMapping('matris_standort', 'Standort senden', 'keyboard', Config.Keys.location)
RegisterKeyMapping('bodycam', 'Bodycam an/aus', 'keyboard', Config.Keys.bodycam)

-- fuer ox_inventory, siehe _items/ox_inventory.lua
exports('useBodycam', function() toggleBodycam() end)
exports('usePanikbutton', function() sendAlert('panic') end)

---------------------------------------------------------------------------
-- Bodycam
---------------------------------------------------------------------------

RegisterNetEvent('matris_bodycam:start', function(data)
    local info = Config.Factions[data.faction]
    recording = true
    send('recordStart', {
        api = apiUrl(),
        token = data.token,
        name = data.name,
        rank = data.rank,
        short = info.short,
        recording = Config.Recording,
        live = Config.Live,
    })
end)

local stopTexts = {
    manual = 'Bodycam beendet. Video wird archiviert.',
    job = 'Bodycam beendet, weil du nicht mehr im Dienst bist. Video wird archiviert.',
    limit = 'Bodycam hat die maximale Dauer erreicht. Video wird archiviert.',
}

RegisterNetEvent('matris_bodycam:stop', function(reason)
    recording = false
    send('recordStop')
    toast(stopTexts[reason] or stopTexts.manual)
end)

RegisterNetEvent('matris_bodycam:live', function(active)
    send('recordLive', { active = active })
end)

RegisterNetEvent('matris_bodycam:notify', toast)

---------------------------------------------------------------------------
-- Panik und Standort empfangen
---------------------------------------------------------------------------

local HUD_COLOUR_RED = 6
local pendingPanic = nil -- { name, coords, expires }
local confirmedAt = -1000

AddTextEntry('MBC_LOCATION', '~a~ hat seinen Standort durchgegeben')
AddTextEntry('MBC_PANIC', '~a~ ist in Gefahr, bestätige mit ~h~[E]~h~ um ihm zu helfen')
AddTextEntry('MBC_PANIC_SELF', 'Du hast deinen Panikbutton ausgelöst')
AddTextEntry('MBC_PANIC_CONFIRMED', 'Wegpunkt zu ~a~ gesetzt')

--- Native GTA-Benachrichtigung mit Titel. colour faerbt den Hintergrund.
local function nativeMessage(title, entry, name, colour)
    if colour then ThefeedSetNextPostBackgroundColor(colour) end
    BeginTextCommandThefeedPost(entry)
    if name then AddTextComponentSubstringPlayerName(name) end
    EndTextCommandThefeedPostMessagetext('CHAR_CALL911', 'CHAR_CALL911', colour ~= nil, 0, title, '')
    EndTextCommandThefeedPostTicker(false, true)
end

local function showBlip(key, title, settings, coords, colour)
    -- pro Spieler und Art nur ein Blip, ein neuer ersetzt den alten
    if blips[key] then RemoveBlip(blips[key]) end

    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, settings.blipSprite)
    SetBlipColour(blip, colour)
    SetBlipScale(blip, settings.blipScale)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(title)
    EndTextCommandSetBlipName(blip)

    blips[key] = blip
    SetTimeout(settings.duration * 1000, function()
        if blips[key] == blip then
            RemoveBlip(blip)
            blips[key] = nil
        end
    end)
    return blip
end

local function clearPendingPanic()
    pendingPanic = nil
    send('terminalPanic')
end

local function confirmPanic()
    local panic = pendingPanic
    if not panic then return end
    clearPendingPanic()
    confirmedAt = GetGameTimer()
    SetNewWaypoint(panic.coords.x, panic.coords.y)
    nativeMessage('PANIK', 'MBC_PANIC_CONFIRMED', panic.name)
end

--- Wartet auf E, bis bestaetigt wurde, die Zeit um ist oder ein neuerer Alarm kommt.
local function waitForConfirm(panic)
    CreateThread(function()
        while pendingPanic == panic do
            if GetGameTimer() > panic.expires then
                clearPendingPanic()
            elseif IsControlJustPressed(0, 38) then
                confirmPanic()
            end
            Wait(0)
        end
    end)
end

local function receivePanic(alert, name)
    local blip = showBlip('panic' .. alert.sender, 'PANIK: ' .. name, Config.Panic, alert.coords, Config.Panic.blipColor)
    CreateThread(function()
        while blips['panic' .. alert.sender] == blip do
            PulseBlip(blip)
            Wait(1000)
        end
    end)
    send('beep', { volume = Config.Panic.volume })

    if alert.sender == GetPlayerServerId(PlayerId()) then
        nativeMessage('PANIK', 'MBC_PANIC_SELF', nil, HUD_COLOUR_RED)
        return
    end

    nativeMessage('PANIK', 'MBC_PANIC', name, HUD_COLOUR_RED)
    pendingPanic = {
        name = name,
        coords = alert.coords,
        expires = GetGameTimer() + Config.Panic.duration * 1000,
    }
    -- das offene Terminal verdeckt native Nachrichten, deshalb dort zusaetzlich anzeigen
    if terminalOpen then send('terminalPanic', { name = name }) end
    waitForConfirm(pendingPanic)
end

RegisterNetEvent('matris_bodycam:alert', function(alert)
    local name = alert.name:gsub('~', '') -- ~ wuerde in GTA-Texten als Formatierung gelten
    if alert.kind == 'panic' then
        receivePanic(alert, name)
    else
        showBlip('location' .. alert.sender, '10-28: ' .. name, Config.Location, alert.coords,
            Config.Factions[alert.faction].blipColor)
        nativeMessage('Meldung 10-28', 'MBC_LOCATION', name)
    end
end)

---------------------------------------------------------------------------
-- Terminal
---------------------------------------------------------------------------

local targetZones = {} -- ox_target-Zonen der eigenen Fraktion, leer = Marker und E

local function refreshTargets()
    local running = GetResourceState('ox_target') == 'started'
    for _, id in ipairs(targetZones) do
        if running then exports.ox_target:removeZone(id, true) end
    end
    targetZones = {}
    if not running or not Config.Terminal.oxTarget or not myFaction then return end

    for i, coords in ipairs(Config.Factions[myFaction].terminals) do
        targetZones[i] = exports.ox_target:addSphereZone({
            coords = coords,
            radius = Config.Terminal.targetRadius,
            options = {
                {
                    name = 'matris_bodycam_terminal',
                    icon = 'fa-solid fa-video',
                    label = 'Bodycam-Terminal öffnen',
                    distance = Config.Terminal.distance,
                    canInteract = function() return not terminalOpen end,
                    onSelect = function() TriggerServerEvent('matris_bodycam:terminalOpen') end,
                },
            },
        })
    end
end

RegisterNetEvent('matris_bodycam:faction', function(faction)
    myFaction = faction
    refreshTargets()
end)

AddEventHandler('onClientResourceStart', function(name)
    if name == 'ox_target' then refreshTargets() end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name == 'ox_target' then targetZones = {} end -- bis zum Neustart wieder Marker und E
end)

RegisterNetEvent('matris_bodycam:terminalOpened', function(faction, coords, cams)
    local info = Config.Factions[faction]
    terminalOpen = true
    terminalCoords = coords
    SetNuiFocus(true, true)
    send('terminalOpen', { api = apiUrl(), label = info.label, short = info.short, color = info.color, cams = cams })
    if pendingPanic then send('terminalPanic', { name = pendingPanic.name }) end
end)

RegisterNetEvent('matris_bodycam:terminalList', function(cams)
    send('terminalList', { cams = cams })
end)

RegisterNetEvent('matris_bodycam:watching', function(camId, token)
    send('terminalWatch', { id = camId, token = token })
end)

RegisterNetEvent('matris_bodycam:terminalClosed', function()
    terminalOpen = false
    SetNuiFocus(false, false)
    send('terminalClose')
end)

RegisterNUICallback('close', function(_, cb)
    TriggerServerEvent('matris_bodycam:terminalClose')
    cb('ok')
end)

-- E im offenen Terminal: dort kommen Spieltasten nicht im Spiel an
RegisterNUICallback('confirmPanic', function(_, cb)
    confirmPanic()
    cb('ok')
end)

RegisterNUICallback('watch', function(data, cb)
    TriggerServerEvent('matris_bodycam:watch', tonumber(data.id))
    cb('ok')
end)

AddTextEntry('MBC_TERMINAL', 'Drücke ~INPUT_CONTEXT~ für das Bodycam-Terminal')

--- Hinweis direkt am Terminal, denn oben links sitzt die Bodycam-Anzeige.
local function terminalHint(coords)
    SetFloatingHelpTextWorldPosition(1, coords.x, coords.y, coords.z + 0.4)
    SetFloatingHelpTextStyle(1, 1, 2, -1, 3, 0)
    BeginTextCommandDisplayHelp('MBC_TERMINAL')
    EndTextCommandDisplayHelp(2, false, false, -1)
end

CreateThread(function()
    while true do
        local wait = 1000

        if terminalOpen then
            wait = 250
            local ped = PlayerPedId()
            if IsEntityDead(ped) or #(GetEntityCoords(ped) - terminalCoords) > Config.Terminal.distance + Config.Terminal.targetRadius + 0.5 then
                TriggerServerEvent('matris_bodycam:terminalClose')
            end
        elseif myFaction and #targetZones == 0 then
            local pos = GetEntityCoords(PlayerPedId())
            for _, coords in ipairs(Config.Factions[myFaction].terminals) do
                local distance = #(pos - coords)
                if distance < Config.Terminal.drawDistance then
                    wait = 0
                    DrawMarker(27, coords.x, coords.y, coords.z - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                        0.8, 0.8, 0.8, 76, 141, 255, 140, false, false, 2, false, nil, nil, false)
                    -- bei offenem Panikalarm gehoert E der Bestaetigung
                    if distance < Config.Terminal.distance and not pendingPanic and GetGameTimer() - confirmedAt > 1000 then
                        terminalHint(coords)
                        if IsControlJustReleased(0, 38) then
                            TriggerServerEvent('matris_bodycam:terminalOpen')
                        end
                    end
                end
            end
        end

        Wait(wait)
    end
end)

-- Beim Betreten des Servers und nach einem Neustart der Resource die Fraktion abfragen
CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    TriggerServerEvent('matris_bodycam:ready')
end)

AddEventHandler('onResourceStop', function(name)
    if name == RESOURCE and terminalOpen then SetNuiFocus(false, false) end
end)
