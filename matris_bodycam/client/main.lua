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

local function streetAt(coords)
    local street, crossing = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local text = GetStreetNameFromHashKey(street)
    if crossing ~= 0 then text = ('%s / %s'):format(text, GetStreetNameFromHashKey(crossing)) end
    return text
end

---------------------------------------------------------------------------
-- Tasten
---------------------------------------------------------------------------

local function sendAlert(kind)
    if not myFaction or IsPauseMenuActive() then return end
    TriggerServerEvent('matris_bodycam:alert', kind, streetAt(GetEntityCoords(PlayerPedId())))
end

RegisterCommand('matris_panic', function() sendAlert('panic') end, false)
RegisterCommand('matris_standort', function() sendAlert('location') end, false)
RegisterCommand('bodycam', function()
    if (myFaction or recording) and not IsPauseMenuActive() then
        TriggerServerEvent('matris_bodycam:toggle')
    end
end, false)

RegisterKeyMapping('matris_panic', 'Panikbutton', 'keyboard', Config.Keys.panic)
RegisterKeyMapping('matris_standort', 'Standort senden', 'keyboard', Config.Keys.location)
RegisterKeyMapping('bodycam', 'Bodycam an/aus', 'keyboard', Config.Keys.bodycam)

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
        label = info.label,
        short = info.short,
        color = info.color,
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

RegisterNetEvent('matris_bodycam:alert', function(alert)
    local isPanic = alert.kind == 'panic'
    local settings = isPanic and Config.Panic or Config.Location
    local info = Config.Factions[alert.faction]

    -- pro Spieler und Art nur ein Blip, ein neuer ersetzt den alten
    local key = alert.kind .. alert.sender
    if blips[key] then RemoveBlip(blips[key]) end

    local blip = AddBlipForCoord(alert.coords.x, alert.coords.y, alert.coords.z)
    SetBlipSprite(blip, settings.blipSprite)
    SetBlipColour(blip, settings.blipColor or info.blipColor)
    SetBlipScale(blip, settings.blipScale)
    SetBlipAsShortRange(blip, false)
    SetBlipFlashes(blip, isPanic)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(('%s: %s %s'):format(isPanic and 'PANIK' or 'Standort', info.short, alert.name))
    EndTextCommandSetBlipName(blip)

    blips[key] = blip
    SetTimeout(settings.duration * 1000, function()
        if blips[key] == blip then
            RemoveBlip(blip)
            blips[key] = nil
        end
    end)

    send('alert', {
        kind = alert.kind,
        name = alert.name,
        short = info.short,
        color = info.color,
        street = alert.street,
        volume = settings.volume,
    })
end)

---------------------------------------------------------------------------
-- Terminal
---------------------------------------------------------------------------

RegisterNetEvent('matris_bodycam:faction', function(faction)
    myFaction = faction
end)

RegisterNetEvent('matris_bodycam:terminalOpened', function(faction, coords, cams)
    local info = Config.Factions[faction]
    terminalOpen = true
    terminalCoords = coords
    SetNuiFocus(true, true)
    send('terminalOpen', { api = apiUrl(), label = info.label, short = info.short, color = info.color, cams = cams })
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

RegisterNUICallback('watch', function(data, cb)
    TriggerServerEvent('matris_bodycam:watch', tonumber(data.id))
    cb('ok')
end)

local function helpText(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

CreateThread(function()
    while true do
        local wait = 1000

        if terminalOpen then
            wait = 250
            local ped = PlayerPedId()
            if IsEntityDead(ped) or #(GetEntityCoords(ped) - terminalCoords) > Config.Terminal.distance + 1.0 then
                TriggerServerEvent('matris_bodycam:terminalClose')
            end
        elseif myFaction then
            local pos = GetEntityCoords(PlayerPedId())
            for _, coords in ipairs(Config.Factions[myFaction].terminals) do
                local distance = #(pos - coords)
                if distance < Config.Terminal.drawDistance then
                    wait = 0
                    DrawMarker(27, coords.x, coords.y, coords.z - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                        0.8, 0.8, 0.8, 76, 141, 255, 140, false, false, 2, false, nil, nil, false)
                    if distance < Config.Terminal.distance then
                        helpText('Drücke ~INPUT_CONTEXT~ für das Bodycam-Terminal')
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
