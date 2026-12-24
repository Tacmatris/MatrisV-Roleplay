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

-- Blips anderer Scripts ----------------------------------------------------------------
-- Im Creator auflisten und auf Wunsch ausblenden.
-- Gelöscht werden sie nicht wirklich, denn das andere Script legt sie bei jedem Start neu
-- an. Der Server merkt sich Symbol und Position, und jeder Spieler blendet sie dann aus.

Foreign = {}

local MAX_SPRITE <const> = 1100
local TOLERANCE <const> = 1.5                                        -- Meter
local GAME_SPRITES <const> = { [6] = true, [7] = true, [8] = true }  -- Spieler, Norden, Wegpunkt
local MOVING_TYPES <const> = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true }

local rules = {}         -- [Symbol] = { { x, y }, ... }
local hiddenBlips = {}   -- [Blip] = ursprüngliche Anzeige

local function ownHandles()
    local own = {}
    for _, entry in pairs(Blips.entries) do
        if entry.blip then own[entry.blip] = true end
        if entry.zone then own[entry.zone] = true end
    end
    return own
end

local function blipsWithSprite(sprite)
    local found, seen = {}, {}
    local blip = GetFirstBlipInfoId(sprite)
    while DoesBlipExist(blip) and not seen[blip] do
        seen[blip] = true
        found[#found + 1] = blip
        blip = GetNextBlipInfoId(sprite)
    end
    return found
end

local function isRemoved(sprite, coords)
    for _, rule in ipairs(rules[sprite] or {}) do
        if math.abs(rule.x - coords.x) < TOLERANCE and math.abs(rule.y - coords.y) < TOLERANCE then return true end
    end
    return false
end

local function enforce()
    if not next(rules) and not next(hiddenBlips) then return end
    local own = ownHandles()

    for sprite in pairs(rules) do
        for _, blip in ipairs(blipsWithSprite(sprite)) do
            if not own[blip] and not MOVING_TYPES[GetBlipInfoIdType(blip)] and isRemoved(sprite, GetBlipInfoIdCoord(blip)) then
                local display = GetBlipInfoIdDisplay(blip)
                if display ~= 0 then
                    hiddenBlips[blip] = display
                    SetBlipDisplay(blip, 0)
                end
            end
        end
    end
end

local function show(blip)
    if DoesBlipExist(blip) then SetBlipDisplay(blip, hiddenBlips[blip]) end
    hiddenBlips[blip] = nil
end

RegisterNetEvent('ms_blip:client:removed', function(list)
    rules = {}
    for _, rule in ipairs(list) do
        rules[rule.sprite] = rules[rule.sprite] or {}
        table.insert(rules[rule.sprite], rule)
    end

    -- Zurückgeholte Blips wieder einblenden
    local restore = {}
    for blip in pairs(hiddenBlips) do
        if not DoesBlipExist(blip) or not isRemoved(GetBlipSprite(blip), GetBlipInfoIdCoord(blip)) then
            restore[#restore + 1] = blip
        end
    end
    for _, blip in ipairs(restore) do show(blip) end
    enforce()
end)

-- Alle sichtbaren, feststehenden Blips, die nicht im Creator verwaltet werden.
function Foreign.scan()
    local own, known, list = ownHandles(), {}, {}

    -- Per Export angelegte Blips gehören ebenfalls einem anderen Script. Bei ihnen ist
    -- der Name bekannt, und der Server lässt sie nach dem Löschen selbst weg.
    for id, entry in pairs(Blips.entries) do
        local data = entry.data
        if data.source == 'resource' and entry.blip then
            list[#list + 1] = { key = id, sprite = data.sprite, color = data.color, coords = data.coords, label = data.label }
        end
    end

    for sprite = 0, MAX_SPRITE do
        if not GAME_SPRITES[sprite] then
            for _, blip in ipairs(blipsWithSprite(sprite)) do
                if not own[blip] and not MOVING_TYPES[GetBlipInfoIdType(blip)] and GetBlipInfoIdDisplay(blip) ~= 0 then
                    local coords = GetBlipInfoIdCoord(blip)
                    local key = ('%d_%d_%d'):format(sprite, math.floor(coords.x + 0.5), math.floor(coords.y + 0.5))
                    if not known[key] and not isRemoved(sprite, coords) then
                        known[key] = true
                        list[#list + 1] = {
                            key = key,
                            sprite = sprite,
                            color = GetBlipColour(blip),
                            coords = { x = coords.x, y = coords.y, z = coords.z },
                            place = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
                        }
                    end
                end
            end
        end
    end
    return list
end

-- Andere Scripts legen ihre Blips oft erst später oder erneut an.
CreateThread(function()
    while true do
        enforce()
        Wait(IsPauseMenuActive() and 250 or 1500)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for blip, display in pairs(hiddenBlips) do
        if DoesBlipExist(blip) then SetBlipDisplay(blip, display) end
    end
end)
