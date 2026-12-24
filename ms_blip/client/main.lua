-- Blips auf der Karte: anlegen, abgleichen, Karten-Fix und Blips anderer Scripts.

Blips = {
    entries = {},    -- [id] = { data, blip, zone }
    byHandle = {}    -- [Blip-Handle] = data, für die Infokarte
}
Foreign = {}         -- Blips anderer Scripts

-- Einstellungen ---------------------------------------------------------------------
-- Fehlt etwas in der config.lua, zum Beispiel nach einem Update, gilt der Standardwert.

if type(Config) ~= 'table' then
    print('^1[ms_blip] Die config.lua enthält einen Fehler und wurde nicht geladen. Es gelten die Standardwerte.^7')
    Config = {}
end

local function fill(target, defaults)
    for key, value in pairs(defaults) do
        if type(target[key]) ~= type(value) then
            target[key] = value
        elseif type(value) == 'table' and #value == 0 then
            fill(target[key], value)
        end
    end
end

fill(Config, {
    ToggleCommand = 'blips',
    CheckCommand = 'blipcheck',
    CustomIcons = { enabled = true, mapSize = 28, minimapSize = 28, hideSprite = false },
    MapFix = { enabled = true, firstOpenPasses = { 0, 300, 900 }, passes = { 0 }, warmup = false },
    Blips = {}
})

-- Fehlt die Datei, kennt FiveM die neue Dateiliste noch nicht. Die Blips kommen trotzdem.
if not Symbols then
    print('^1[ms_blip] client/symbols.lua wurde nicht geladen. Bitte in der Server-Konsole "refresh" und dann "ensure ms_blip" eingeben.^7')
    Symbols = { set = function() end, remove = function() end, load = function() return {} end, status = function() return 'nicht geladen' end }
end

function Notify(message)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

-- Anlegen und entfernen ----------------------------------------------------------------

local HIDDEN_KEY <const> = 'ms_blip:ausgeblendet'

local list = {}             -- was auf der Karte stehen soll
local source = 'keine'      -- woher die Liste stammt
local trashCount = 0
local ready = false         -- Spieler ist im Spiel, vorher wird nichts angelegt
local hidden = GetResourceKvpInt(HIDDEN_KEY) == 1

local function hasCard(data)
    return (data.description or '') ~= '' or (data.image or '') ~= ''
end

-- Der Blip steht sofort im Eintrag, damit er auch nach einem Fehler verwaltet bleibt.
local function createIcon(entry, x, y, z)
    local data = entry.data
    local blip = AddBlipForCoord(x, y, z)
    entry.blip = blip
    SetBlipSprite(blip, data.sprite)
    SetBlipDisplay(blip, data.display)
    SetBlipScale(blip, data.scale + 0.0)
    SetBlipColour(blip, data.color)
    SetBlipAsShortRange(blip, data.shortRange)

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(data.label)
    EndTextCommandSetBlipName(blip)

    if hasCard(data) then
        -- Nur "Mission-Creator-Blips" melden der Karte, dass man auf sie zeigt.
        SetBlipAsMissionCreatorBlip(blip, true)
        Blips.byHandle[blip] = data
    end
    if (data.symbol or '') ~= '' then Symbols.set(data, blip) end
end

local function createZone(entry, x, y, z)
    local data, zone = entry.data, entry.data.zone
    if zone.shape == 'circle' then
        entry.zone = AddBlipForRadius(x, y, z, zone.radius + 0.0)
    else
        entry.zone = AddBlipForArea(x, y, z, zone.width + 0.0, zone.height + 0.0)
        SetBlipRotation(entry.zone, zone.rotation)
    end
    SetBlipColour(entry.zone, zone.color)
    SetBlipAlpha(entry.zone, zone.alpha)
    SetBlipDisplay(entry.zone, data.display)
    SetBlipAsShortRange(entry.zone, data.shortRange)
    SetBlipHiddenOnLegend(entry.zone, true)
end

local function create(data)
    local entry = { data = data }
    Blips.entries[data.id] = entry
    local x, y, z = data.coords.x + 0.0, data.coords.y + 0.0, data.coords.z + 0.0
    if data.zone then createZone(entry, x, y, z) end
    if data.showIcon then createIcon(entry, x, y, z) end
end

local function delete(blip)
    if not blip then return end
    Blips.byHandle[blip] = nil
    if DoesBlipExist(blip) then RemoveBlip(blip) end
end

local function remove(id)
    local entry = Blips.entries[id]
    if not entry then return end
    Blips.entries[id] = nil
    delete(entry.blip)
    delete(entry.zone)
    Symbols.remove(id)
end

local function removeAll()
    local ids = {}
    for id in pairs(Blips.entries) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do remove(id) end
end

-- Gleicht die Karte mit der Liste ab und fasst nur an, was sich geändert hat.
local function rebuild()
    if hidden or not ready then return removeAll() end

    local wanted = {}
    for _, data in ipairs(list) do wanted[data.id] = data end

    local obsolete = {}
    for id, entry in pairs(Blips.entries) do
        if not wanted[id] or wanted[id].rev ~= entry.data.rev then obsolete[#obsolete + 1] = id end
    end
    for _, id in ipairs(obsolete) do remove(id) end

    for _, data in ipairs(list) do
        if not Blips.entries[data.id] then
            -- Ein fehlerhafter Blip darf die übrigen nicht aufhalten.
            local ok, problem = pcall(create, data)
            if not ok then print(('^1[ms_blip] Blip "%s" ist fehlerhaft: %s^7'):format(data.label, problem)) end
        end
    end
end

-- Liste vom Server ---------------------------------------------------------------------

RegisterNetEvent('ms_blip:client:sync', function(blips, inTrash)
    list, source, trashCount = blips, 'Server', inTrash or 0
    rebuild()
end)

RegisterNetEvent('ms_blip:client:notify', Notify)

-- Notlösung, falls der Server nicht antwortet: die Blips direkt aus der config.lua.
local function configBlips()
    local result = {}
    for index, entry in ipairs(Config.Blips) do
        if type(entry) == 'table' and entry.coords and entry.label and (entry.visibility or 'all') == 'all' then
            result[#result + 1] = {
                id = 'config_' .. index, rev = 0,
                label = entry.label,
                description = entry.description or '',
                image = entry.image or '',
                symbol = entry.symbol or '',
                coords = entry.coords,
                sprite = entry.sprite or 1,
                color = entry.color or 0,
                scale = entry.scale or 0.7,
                display = entry.display or 4,
                shortRange = entry.shortRange ~= false,
                showIcon = true
            }
        end
    end
    return result
end

local function requestList()
    for attempt = 1, 20 do
        TriggerServerEvent('ms_blip:server:ready')
        local retryAt = GetGameTimer() + 5000
        while source ~= 'Server' and GetGameTimer() < retryAt do Wait(100) end
        if source == 'Server' then return end

        if attempt == 3 then
            print('^3[ms_blip] Der Server antwortet nicht. Es werden die Blips aus der config.lua angezeigt.^7')
            list, source = configBlips(), 'config.lua (Server antwortet nicht)'
            rebuild()
        end
    end
end

-- Aus- und einblenden --------------------------------------------------------------------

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

RegisterCommand(Config.ToggleCommand, function()
    setHidden(not hidden)
    Notify(hidden and ('Blips ausgeblendet. Mit /%s kommen sie zurück.'):format(Config.ToggleCommand) or 'Blips eingeblendet.')
end, false)

-- Verbindungstest: kleine Anfragen und der Weg für Bilder laufen getrennt.
local answered = {}

RegisterNetEvent('ms_blip:client:pong', function(kind) answered[kind] = GetGameTimer() end)

-- Welche Zeilen von ElectronAC stehen in diesem und in den anderen Scripts?
local function anticheatLines()
    local own, others = {}, {}
    for index = 0, GetNumResources() - 1 do
        local resource = GetResourceByFindIndex(index)
        local target = resource == GetCurrentResourceName() and own or others
        for _, key in ipairs(resource and { 'shared_script', 'server_script', 'client_script' } or {}) do
            for entry = 0, GetNumResourceMetadata(resource, key) - 1 do
                local file = GetResourceMetadata(resource, key, entry)
                if file and file:find('^@ElectronAC/') then
                    local line = ("%s '%s'"):format(key, file)
                    target[line] = (target[line] or 0) + 1
                end
            end
        end
    end
    return own, others
end

local function printAnticheat()
    local own, others = anticheatLines()
    local wrong = false
    print('[ms_blip] ElectronAC-Zeilen in ms_blip:')
    for line in pairs(own) do
        print('[ms_blip]     ' .. line)
        if next(others) and not others[line] then wrong = true end
    end
    print('[ms_blip] ElectronAC-Zeilen in deinen anderen Scripts:')
    for line, count in pairs(others) do
        print(('[ms_blip]     %s (in %d Scripts)'):format(line, count))
        if not own[line] then wrong = true end
    end
    if wrong then
        print('^1[ms_blip] Die Zeilen unterscheiden sich. Ganz oben in ms_blip/fxmanifest.lua die Zeilen der anderen Scripts eintragen, dann refresh und ensure ms_blip.^7')
    end
end

local function testConnection()
    local started = GetGameTimer()
    answered = {}
    TriggerServerEvent('ms_blip:server:ping', 'small')
    TriggerLatentServerEvent('ms_blip:server:ping', 500000, 'large')
    while not (answered.small and answered.large) and GetGameTimer() - started < 5000 do Wait(50) end

    local function outcome(kind)
        return answered[kind] and ('Antwort nach %d ms'):format(answered[kind] - started) or 'KEINE ANTWORT'
    end
    print(('[ms_blip] Verbindung zum Server: %s, für Bilder: %s'):format(outcome('small'), outcome('large')))
    if not answered.small then
        print('^1[ms_blip] Anfragen des Spiels kommen nicht beim Server an.^7')
        printAnticheat()
    elseif not answered.large then
        print('^1[ms_blip] Bilder kommen nicht an. In der server.cfg darf sv_enableNetEventReassembly nicht auf false stehen.^7')
    end
end

-- Zeigt in der F8-Konsole, wo Blips verloren gehen.
RegisterCommand(Config.CheckCommand, function()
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

    local version = GetResourceMetadata(GetCurrentResourceName(), 'version', 0) or '?'
    print(('[ms_blip] Version %s, Spieler bereit: %s'):format(version, ready and 'ja' or 'NEIN'))
    print(('[ms_blip] Quelle: %s, Blips: %d, gelöscht (Papierkorb): %d'):format(source, #list, trashCount))
    print(('[ms_blip] Angelegt: %d, sichtbar: %d, per /%s ausgeblendet: %s'):format(created, visible, Config.ToggleCommand, hidden and 'JA' or 'nein'))
    print(('[ms_blip] Mit eigenem Bild: %d, Overlay: %s'):format(own, Symbols.status()))
    if #missing > 0 then print('[ms_blip] Nicht angelegt: ' .. table.concat(missing, ', ')) end
    Notify(('Blips: %d erhalten, %d angelegt, %d sichtbar. Details in der F8-Konsole.'):format(#list, created, visible))
    CreateThread(testConnection)
end, false)

-- Karten-Fix -----------------------------------------------------------------------------
-- Die Karte im Pausemenü lädt erst beim Öffnen. Blips, die vorher angelegt wurden,
-- übernimmt sie dabei nicht zuverlässig, daher half bisher nur Schließen und erneutes
-- Öffnen. Hier werden die Blips neu angemeldet, sobald die Karte bereit ist.

local PAUSE_MENU_READY <const> = 15

local function setDisplay(visible)
    for _, entry in pairs(Blips.entries) do
        local display = visible and entry.data.display or 0
        if entry.blip then SetBlipDisplay(entry.blip, display) end
        if entry.zone then SetBlipDisplay(entry.zone, display) end
    end
end

-- Einmal komplett neu anlegen, sonst genügt kurzes Aus- und Einblenden.
local function refresh(recreate)
    if recreate then removeAll() else setDisplay(false) end
    Wait(0)
    if recreate then rebuild() else setDisplay(true) end
end

-- Gibt false zurück, wenn die Karte vorher geschlossen wurde.
local function refreshOnOpen(first)
    local timeout = GetGameTimer() + 5000
    while GetPauseMenuState() ~= PAUSE_MENU_READY and GetGameTimer() < timeout do
        if not IsPauseMenuActive() then return false end
        Wait(0)
    end

    local readyAt = GetGameTimer()
    for index, delay in ipairs(first and Config.MapFix.firstOpenPasses or Config.MapFix.passes) do
        while GetGameTimer() - readyAt < delay do
            if not IsPauseMenuActive() then return false end
            Wait(0)
        end
        refresh(first and index == 1)
    end
    return true
end

local function watchPauseMap()
    local first = true
    while true do
        if IsPauseMenuActive() then
            if refreshOnOpen(first) then first = false end
            while IsPauseMenuActive() do Wait(100) end
        end
        Wait(50)
    end
end

-- Blips anderer Scripts --------------------------------------------------------------------
-- Gelöscht werden sie nicht wirklich, denn das andere Script legt sie bei jedem Start neu
-- an. Der Server merkt sich Symbol und Position, und jeder Spieler blendet sie dann aus.

local MAX_SPRITE <const> = 1100
local TOLERANCE <const> = 1.5                                        -- Meter
local GAME_SPRITES <const> = { [6] = true, [7] = true, [8] = true }  -- Spieler, Norden, Wegpunkt
local MOVING_TYPES <const> = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true }

local rules = {}         -- [Symbol] = { { x, y }, ... }
local suppressed = {}    -- [Blip] = ursprüngliche Anzeige

local function isRemoved(sprite, coords)
    for _, rule in ipairs(rules[sprite] or {}) do
        if math.abs(rule.x - coords.x) < TOLERANCE and math.abs(rule.y - coords.y) < TOLERANCE then return true end
    end
    return false
end

-- Feststehende Blips mit diesem Symbol, die nicht von ms_blip stammen.
local function foreignBlips(sprite)
    local own = {}
    for _, entry in pairs(Blips.entries) do
        if entry.blip then own[entry.blip] = true end
        if entry.zone then own[entry.zone] = true end
    end

    local found, seen = {}, {}
    local blip = GetFirstBlipInfoId(sprite)
    while DoesBlipExist(blip) and not seen[blip] do
        seen[blip] = true
        if not own[blip] and not MOVING_TYPES[GetBlipInfoIdType(blip)] then found[#found + 1] = blip end
        blip = GetNextBlipInfoId(sprite)
    end
    return found
end

local function enforce()
    for sprite in pairs(rules) do
        for _, blip in ipairs(foreignBlips(sprite)) do
            local display = GetBlipInfoIdDisplay(blip)
            if display ~= 0 and isRemoved(sprite, GetBlipInfoIdCoord(blip)) then
                suppressed[blip] = display
                SetBlipDisplay(blip, 0)
            end
        end
    end
end

RegisterNetEvent('ms_blip:client:removed', function(removed)
    rules = {}
    for _, rule in ipairs(removed) do
        rules[rule.sprite] = rules[rule.sprite] or {}
        table.insert(rules[rule.sprite], rule)
    end

    local keep = {}
    for blip, display in pairs(suppressed) do
        if DoesBlipExist(blip) then
            if isRemoved(GetBlipSprite(blip), GetBlipInfoIdCoord(blip)) then
                keep[blip] = display
            else
                SetBlipDisplay(blip, display)
            end
        end
    end
    suppressed = keep
    enforce()
end)

-- Für den Creator: alle sichtbaren Blips, die dort nicht verwaltet werden.
function Foreign.scan()
    local known, result = {}, {}

    -- Per Export angelegte Blips gehören ebenfalls einem anderen Script. Bei ihnen ist
    -- der Name bekannt, und der Server lässt sie nach dem Löschen selbst weg.
    for id, entry in pairs(Blips.entries) do
        local data = entry.data
        if data.source == 'resource' and entry.blip then
            result[#result + 1] = { key = id, sprite = data.sprite, color = data.color, coords = data.coords, label = data.label }
        end
    end

    for sprite = 0, MAX_SPRITE do
        for _, blip in ipairs(GAME_SPRITES[sprite] and {} or foreignBlips(sprite)) do
            local coords = GetBlipInfoIdCoord(blip)
            local key = ('%d_%d_%d'):format(sprite, math.floor(coords.x + 0.5), math.floor(coords.y + 0.5))
            if GetBlipInfoIdDisplay(blip) ~= 0 and not known[key] and not isRemoved(sprite, coords) then
                known[key] = true
                result[#result + 1] = {
                    key = key,
                    sprite = sprite,
                    color = GetBlipColour(blip),
                    coords = { x = coords.x, y = coords.y, z = coords.z },
                    place = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
                }
            end
        end
    end
    return result
end

-- Ablauf --------------------------------------------------------------------------------------

-- Erst wenn der Spieler wirklich im Spiel ist. Blips aus dem Ladebildschirm übernimmt die
-- Karte sonst nicht.
CreateThread(function()
    local timeout = GetGameTimer() + 60000
    while GetGameTimer() < timeout and not (NetworkIsSessionStarted() and NetworkIsPlayerActive(PlayerId())
        and DoesEntityExist(PlayerPedId()) and not GetIsLoadingScreenActive()) do
        Wait(200)
    end
    ready = true
    rebuild()
    if hidden then Notify(('Deine Blips sind ausgeblendet. Mit /%s kommen sie zurück.'):format(Config.ToggleCommand)) end

    if not Config.MapFix.enabled then return end
    if Config.MapFix.warmup then
        while not IsScreenFadedIn() do Wait(500) end
        SetBigmapActive(true, false)
        Wait(0)
        SetBigmapActive(false, false)
    end
    watchPauseMap()
end)

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(100) end
    requestList()
end)

-- Andere Scripts legen ihre Blips oft erst später oder erneut an.
CreateThread(function()
    while true do
        enforce()
        Wait(IsPauseMenuActive() and 250 or 1500)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeAll()
    for blip, display in pairs(suppressed) do
        if DoesBlipExist(blip) then SetBlipDisplay(blip, display) end
    end
end)
