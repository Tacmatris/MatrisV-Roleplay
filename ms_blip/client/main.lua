Blips = {
    entries = {},    -- [id] = { data, blip, zone }
    byHandle = {}    -- [Blip-Handle] = data, für die Infokarte
}

local HIDDEN_KEY <const> = 'ms_blip:hidden'
local list = {}
local hidden = GetResourceKvpInt(HIDDEN_KEY) == 1

function Notify(message)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

-- Blips anlegen und entfernen ---------------------------------------------------

local function hasCard(data)
    return (data.description or '') ~= '' or (data.image or '') ~= ''
end

local function createIcon(data)
    local blip = AddBlipForCoord(data.coords.x, data.coords.y, data.coords.z)
    SetBlipSprite(blip, data.sprite)
    SetBlipDisplay(blip, data.display)
    SetBlipScale(blip, data.scale + 0.0)
    SetBlipColour(blip, data.color)
    SetBlipAsShortRange(blip, data.shortRange)

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(data.label)
    EndTextCommandSetBlipName(blip)

    -- Nur "Mission-Creator-Blips" melden der Karte, dass man auf sie zeigt.
    if hasCard(data) then SetBlipAsMissionCreatorBlip(blip, true) end
    return blip
end

local function createZone(data)
    local zone, c = data.zone, data.coords
    local blip
    if zone.shape == 'circle' then
        blip = AddBlipForRadius(c.x, c.y, c.z, zone.radius + 0.0)
    else
        blip = AddBlipForArea(c.x, c.y, c.z, zone.width + 0.0, zone.height + 0.0)
        SetBlipRotation(blip, zone.rotation)
    end
    SetBlipColour(blip, zone.color)
    SetBlipAlpha(blip, zone.alpha)
    SetBlipDisplay(blip, data.display)
    SetBlipAsShortRange(blip, data.shortRange)
    SetBlipHiddenOnLegend(blip, true)
    return blip
end

local function remove(id)
    local entry = Blips.entries[id]
    if not entry then return end
    Symbols.remove(id)
    for _, blip in ipairs({ entry.blip or 0, entry.zone or 0 }) do
        if blip ~= 0 then
            Blips.byHandle[blip] = nil
            if DoesBlipExist(blip) then RemoveBlip(blip) end
        end
    end
    Blips.entries[id] = nil
end

local function create(data)
    local entry = { data = data }
    if data.zone then entry.zone = createZone(data) end
    if data.showIcon then
        entry.blip = createIcon(data)
        if hasCard(data) then Blips.byHandle[entry.blip] = data end
        if (data.symbol or '') ~= '' then Symbols.set(data, entry.blip) end
    end
    Blips.entries[data.id] = entry
end

-- Gleicht die Karte mit der Liste ab und fasst nur an, was sich geändert hat.
local function rebuild()
    local wanted = {}
    if not hidden then
        for _, data in ipairs(list) do wanted[data.id] = data end
    end

    local obsolete = {}
    for id, entry in pairs(Blips.entries) do
        if not wanted[id] or wanted[id].rev ~= entry.data.rev then obsolete[#obsolete + 1] = id end
    end
    for _, id in ipairs(obsolete) do remove(id) end

    if hidden then return end
    for _, data in ipairs(list) do
        if not Blips.entries[data.id] then create(data) end
    end
end

RegisterNetEvent('ms_blip:client:sync', function(blips)
    list = blips
    rebuild()
end)

RegisterNetEvent('ms_blip:client:notify', Notify)

RegisterCommand(Config.ToggleCommand, function()
    hidden = not hidden
    SetResourceKvpInt(HIDDEN_KEY, hidden and 1 or 0)
    rebuild()
    Notify(hidden and 'Blips ausgeblendet.' or 'Blips eingeblendet.')
end, false)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, entry in pairs(Blips.entries) do
        if entry.blip then RemoveBlip(entry.blip) end
        if entry.zone then RemoveBlip(entry.zone) end
    end
end)

-- Karten-Fix ------------------------------------------------------------------------
-- Die Karte im Pausemenü lädt erst beim Öffnen. Blips, die vorher angelegt wurden,
-- übernimmt sie dabei nicht zuverlässig, daher half bisher nur Schließen und erneutes
-- Öffnen. Hier werden die Blips einmal neu angemeldet, sobald die Karte bereit ist.

local function setDisplay(visible)
    for _, entry in pairs(Blips.entries) do
        local display = visible and entry.data.display or 0
        if entry.blip then SetBlipDisplay(entry.blip, display) end
        if entry.zone then SetBlipDisplay(entry.zone, display) end
    end
end

local function refreshBlips()
    setDisplay(false)
    Wait(0)
    setDisplay(true)
end

local PAUSE_MENU_READY <const> = 15

local function refreshOnOpen(passes)
    local timeout = GetGameTimer() + 5000
    while GetPauseMenuState() ~= PAUSE_MENU_READY and GetGameTimer() < timeout do
        if not IsPauseMenuActive() then return false end
        Wait(0)
    end

    local readyAt = GetGameTimer()
    for _, delay in ipairs(passes) do
        while GetGameTimer() - readyAt < delay do
            if not IsPauseMenuActive() then return false end
            Wait(0)
        end
        refreshBlips()
    end
    return true
end

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(100) end
    TriggerServerEvent('ms_blip:server:ready')

    if not Config.MapFix.enabled then return end

    if Config.MapFix.warmup then
        while not IsScreenFadedIn() or not DoesEntityExist(PlayerPedId()) do Wait(500) end
        SetBigmapActive(true, false)
        Wait(0)
        SetBigmapActive(false, false)
    end

    local firstOpen = true
    while true do
        if IsPauseMenuActive() then
            local done = refreshOnOpen(firstOpen and Config.MapFix.firstOpenPasses or Config.MapFix.passes)
            if done then firstOpen = false end
            while IsPauseMenuActive() do Wait(100) end
        end
        Wait(50)
    end
end)
