Blips = {
    entries = {},    -- [id] = { data, blip, zone }
    byHandle = {}    -- [Blip-Handle] = data, für die Infokarte
}

local HIDDEN_KEY <const> = 'ms_blip:ausgeblendet'
local list = {}
local received = false
local hidden = GetResourceKvpInt(HIDDEN_KEY) == 1

-- Fehlt die Datei, kennt FiveM die neue Dateiliste noch nicht. Die Blips sollen trotzdem kommen.
if not Symbols then
    print('^1[ms_blip] client/symbols.lua wurde nicht geladen. Bitte in der Server-Konsole "refresh" und dann "ensure ms_blip" eingeben.^7')
    Symbols = { set = function() end, remove = function() end, load = function() return {} end, status = function() return 'nicht geladen' end }
end

function Notify(message)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

-- Blips anlegen und entfernen ---------------------------------------------------

local function hasCard(data)
    return (data.description or '') ~= '' or (data.image or '') ~= ''
end

-- Der Blip steht sofort im Eintrag, damit er auch nach einem Fehler verwaltet bleibt.
local function createIcon(data, entry)
    local blip = AddBlipForCoord(data.coords.x + 0.0, data.coords.y + 0.0, data.coords.z + 0.0)
    entry.blip = blip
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
end

local function createZone(data, entry)
    local zone = data.zone
    local c = vector3(data.coords.x + 0.0, data.coords.y + 0.0, data.coords.z + 0.0)
    local blip
    if zone.shape == 'circle' then
        blip = AddBlipForRadius(c.x, c.y, c.z, zone.radius + 0.0)
    else
        blip = AddBlipForArea(c.x, c.y, c.z, zone.width + 0.0, zone.height + 0.0)
        SetBlipRotation(blip, zone.rotation)
    end
    entry.zone = blip
    SetBlipColour(blip, zone.color)
    SetBlipAlpha(blip, zone.alpha)
    SetBlipDisplay(blip, data.display)
    SetBlipAsShortRange(blip, data.shortRange)
    SetBlipHiddenOnLegend(blip, true)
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
    Blips.entries[data.id] = entry
    if data.zone then createZone(data, entry) end
    if data.showIcon then
        createIcon(data, entry)
        if hasCard(data) then Blips.byHandle[entry.blip] = data end
        if (data.symbol or '') ~= '' then Symbols.set(data, entry.blip) end
    end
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
        if not Blips.entries[data.id] then
            -- Ein fehlerhafter Blip darf die übrigen nicht aufhalten.
            local ok, problem = pcall(create, data)
            if not ok then print(('^1[ms_blip] Blip "%s" ist fehlerhaft: %s^7'):format(data.label, problem)) end
        end
    end
end

local function setHidden(state)
    hidden = state
    SetResourceKvpInt(HIDDEN_KEY, hidden and 1 or 0)
    rebuild()
end

-- Beim Öffnen des Creators: Wer Blips bearbeitet, will sie auch sehen.
function Blips.reveal()
    if not hidden then return end
    setHidden(false)
    Notify('Deine Blips waren ausgeblendet und sind jetzt wieder sichtbar.')
end

RegisterNetEvent('ms_blip:client:sync', function(blips)
    list = blips
    received = true
    rebuild()
end)

RegisterNetEvent('ms_blip:client:notify', Notify)

RegisterCommand(Config.ToggleCommand, function()
    setHidden(not hidden)
    Notify(hidden and ('Blips ausgeblendet. Mit /%s kommen sie zurück.'):format(Config.ToggleCommand) or 'Blips eingeblendet.')
end, false)

-- Zeigt in der F8-Konsole, wo Blips verloren gehen.
RegisterCommand(Config.CheckCommand or 'blipcheck', function()
    local created, visible, own = 0, 0, 0
    local missing = {}
    for _, data in ipairs(list) do
        local entry = Blips.entries[data.id]
        local handle = entry and (entry.blip or entry.zone)
        if handle and DoesBlipExist(handle) then
            created = created + 1
            if GetBlipInfoIdDisplay(handle) ~= 0 and GetBlipAlpha(handle) > 0 then visible = visible + 1 end
        else
            missing[#missing + 1] = data.label
        end
        if (data.symbol or '') ~= '' then own = own + 1 end
    end
    print(('[ms_blip] Version %s'):format(GetResourceMetadata(GetCurrentResourceName(), 'version', 0) or '?'))
    print(('[ms_blip] Vom Server erhalten: %s, Blips: %d'):format(received and 'ja' or 'NEIN', #list))
    print(('[ms_blip] Angelegt: %d, sichtbar: %d, per /%s ausgeblendet: %s'):format(created, visible, Config.ToggleCommand, hidden and 'JA' or 'nein'))
    print(('[ms_blip] Mit eigenem Bild: %d, Overlay: %s'):format(own, Symbols.status()))
    if #missing > 0 then print('[ms_blip] Nicht angelegt: ' .. table.concat(missing, ', ')) end
    Notify(('Blips: %d erhalten, %d angelegt, %d sichtbar. Details in der F8-Konsole.'):format(#list, created, visible))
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

-- Beim ersten Öffnen werden die Blips komplett neu angelegt, so wie es ein Script täte,
-- das erst bei offener Karte startet. Danach reicht kurzes Aus- und Einblenden.
local function refreshBlips(recreate)
    if recreate then
        local ids = {}
        for id in pairs(Blips.entries) do ids[#ids + 1] = id end
        for _, id in ipairs(ids) do remove(id) end
        Wait(0)
        rebuild()
        return
    end
    setDisplay(false)
    Wait(0)
    setDisplay(true)
end

local PAUSE_MENU_READY <const> = 15

local function refreshOnOpen(passes, recreate)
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
        refreshBlips(recreate)
    end
    return true
end

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(100) end
    -- Wiederholen, bis die Liste da ist, falls Server oder ESX noch nicht so weit waren.
    CreateThread(function()
        for _ = 1, 20 do
            TriggerServerEvent('ms_blip:server:ready')
            local retryAt = GetGameTimer() + 5000
            while not received and GetGameTimer() < retryAt do Wait(100) end
            if received then break end
        end
        if hidden then Notify(('Deine Blips sind ausgeblendet. Mit /%s kommen sie zurück.'):format(Config.ToggleCommand)) end
    end)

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
            local done = refreshOnOpen(firstOpen and Config.MapFix.firstOpenPasses or Config.MapFix.passes, firstOpen)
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
