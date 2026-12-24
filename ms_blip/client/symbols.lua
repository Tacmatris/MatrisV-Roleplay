-- Eigene Bilder als Blip-Symbole.
-- GTA kann einem Blip kein eigenes Bild geben. Deshalb zeichnet overlay.gfx das Bild in
-- der Kartenebene des Spiels an derselben Stelle. Der echte Blip bleibt darunter bestehen
-- und kümmert sich um Name, Legende, Auswahl und Infokarte.

Symbols = {}

-- Eigener Name pro Start: Nach einem Neustart der Ressource lässt sich ein alter Name
-- nicht noch einmal verwenden.
local TXD <const> = ('ms_blip_icons_%d'):format(GetGameTimer())
local ONLY_MAP <const>, ONLY_MINIMAP <const> = { [3] = true }, { [5] = true, [9] = true }

local overlay            -- erst gesetzt, wenn geladen
local running = false
local items = {}         -- [Blip-ID] = { slot, data, blip, drawn, hidden }
local slotCount = 0
local activeUntil = 0    -- bis dahin werden die Symbole wiederholt gesendet

local function keepSending(duration)
    activeUntil = math.max(activeUntil, GetGameTimer() + duration)
end

-- Gespeicherte Bilder vom Server ------------------------------------------------------

local images = {}        -- [id] = Data-URL
local requested = {}

local function requestImages(ids)
    local missing = {}
    for _, id in ipairs(ids) do
        if not images[id] and not requested[id] then
            requested[id] = true
            missing[#missing + 1] = id
        end
    end
    if #missing > 0 then TriggerServerEvent('ms_blip:server:icons', missing) end
end

RegisterNetEvent('ms_blip:client:icon', function(id, data)
    images[id] = data
    keepSending(5000)
end)

-- Wartet, bis die Bilder da sind, und gibt sie als { [id] = Data-URL } zurück.
function Symbols.load(ids)
    requestImages(ids)
    local timeout = GetGameTimer() + 15000
    while true do
        local result, complete = {}, true
        for _, id in ipairs(ids) do
            result[id] = images[id]
            complete = complete and images[id] ~= nil
        end
        if complete or GetGameTimer() > timeout then return result end
        Wait(50)
    end
end

-- Dateien aus html/images -------------------------------------------------------------
-- Die unsichtbare Oberfläche schneidet sie zu und bringt sie auf 128 x 128 Pixel, damit
-- jede Bildgröße funktioniert und keine riesigen Texturen im Speicher liegen.

local files = {}         -- [Symbol] = Data-URL, false = unlesbar
local tries = {}

local function requestFile(symbol)
    local try = tries[symbol] or { count = 0, at = 0 }
    tries[symbol] = try
    if try.count >= 15 or GetGameTimer() < try.at then return end

    -- Kurz nach dem Start hört die Oberfläche noch nicht zu, daher mehrere Versuche.
    try.count, try.at = try.count + 1, GetGameTimer() + 2000
    keepSending(3000)
    SendNUIMessage({ action = 'normalize', symbol = symbol })
end

RegisterNUICallback('normalized', function(data, cb)
    cb('ok')
    if files[data.symbol] ~= nil then return end
    files[data.symbol] = data.data or false
    keepSending(5000)
    if not data.data then
        print(('^3[ms_blip] html/%s fehlt oder ist kein Bild. Es bleibt das GTA-Symbol.^7'):format(data.symbol))
    end
end)

-- Texturen ----------------------------------------------------------------------------

local txd
local textures = {}      -- [Symbol] = Texturname
local textureCount = 0

local function pictureOf(symbol)
    local id = symbol:match('^icon:(%w+)$')
    if id then
        if not images[id] then requestImages({ id }) end
        return images[id]
    end
    if files[symbol] == nil then requestFile(symbol) end
    return files[symbol]
end

local function textureOf(symbol)
    if textures[symbol] then return textures[symbol] end
    local picture = pictureOf(symbol)
    if not picture then return nil end

    txd = txd or CreateRuntimeTxd(TXD)
    textureCount = textureCount + 1
    local name = ('icon%d'):format(textureCount)
    local handle = CreateRuntimeTextureFromImage(txd, name, picture)
    if not handle or handle == 0 then return nil end
    textures[symbol] = name
    return name
end

-- Ein Bild, das (noch) nicht geladen ist, meldet das Spiel als winzige Ersatztextur.
local function isReady(texture)
    local size = GetTextureResolution(TXD, texture)
    return size.x >= 8.0 and size.y >= 8.0
end

-- Zeichnen ----------------------------------------------------------------------------

local function removeFromMap(slot)
    if overlay and CallMinimapScaleformFunction(overlay, 'REMOVE_ICON') then
        ScaleformMovieMethodAddParamInt(slot)
        EndScaleformMovieMethod()
    end
end

local function draw(item, paused)
    local data = item.data
    if (paused and ONLY_MINIMAP[data.display]) or (not paused and ONLY_MAP[data.display]) then
        return removeFromMap(item.slot)
    end

    local texture = textureOf(data.symbol)
    if not texture or not isReady(texture) then return end

    if CallMinimapScaleformFunction(overlay, 'SET_ICON') then
        local size = paused and Config.CustomIcons.mapSize or Config.CustomIcons.minimapSize
        ScaleformMovieMethodAddParamInt(item.slot)
        ScaleformMovieMethodAddParamTextureNameString(TXD)
        ScaleformMovieMethodAddParamTextureNameString(texture)
        ScaleformMovieMethodAddParamFloat(data.coords.x + 0.0)
        ScaleformMovieMethodAddParamFloat(data.coords.y + 0.0)
        ScaleformMovieMethodAddParamFloat(data.scale * size + 0.0)
        EndScaleformMovieMethod()
    end
end

-- Fragt das Overlay, ob es das Bild wirklich zeigt. FiveM selbst meldet ein Overlay auch
-- dann als geladen, wenn es nicht funktioniert. Ohne ein Ja bleibt das GTA-Symbol sichtbar.
local function isDrawn(item)
    if not CallMinimapScaleformFunction(overlay, 'IS_DRAWN') then return false end
    ScaleformMovieMethodAddParamInt(item.slot)
    local answer = EndScaleformMovieMethodReturnValue()
    local timeout = GetGameTimer() + 250
    while not IsScaleformMovieMethodReturnValueReady(answer) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    return GetScaleformMovieMethodReturnValueInt(answer) > 0
end

local function confirm(id, item)
    local drawn = isDrawn(item)
    if items[id] ~= item then return end      -- inzwischen entfernt
    item.drawn = drawn
    if Config.CustomIcons.hideSprite and (item.hidden or false) ~= drawn and DoesBlipExist(item.blip) then
        item.hidden = drawn
        SetBlipAlpha(item.blip, drawn and 0 or 255)
    end
end

local function loadOverlay()
    local id = AddMinimapOverlay('overlay.gfx')
    local timeout = GetGameTimer() + 15000
    while not HasMinimapOverlayLoaded(id) do
        if GetGameTimer() > timeout then return nil end
        Wait(100)
    end
    return id
end

-- Das Overlay meldet Änderungen nicht von selbst. Nach jeder Änderung werden die Symbole
-- daher einige Sekunden lang wiederholt gesendet, unveränderte kosten dabei nichts.
local function run()
    overlay = loadOverlay()
    if not overlay then
        print('^1[ms_blip] overlay.gfx konnte nicht geladen werden. Es bleiben die GTA-Symbole sichtbar.^7')
        return
    end
    keepSending(5000)

    local wasPaused = false
    while true do
        local paused = IsPauseMenuActive() and true or false
        if paused ~= wasPaused then
            wasPaused = paused
            keepSending(3000)
        end
        if GetGameTimer() < activeUntil then
            local current = {}
            for id, item in pairs(items) do current[id] = item end
            for _, item in pairs(current) do draw(item, paused) end
            for id, item in pairs(current) do confirm(id, item) end
            Wait(250)
        else
            Wait(100)
        end
    end
end

-- Schnittstelle -----------------------------------------------------------------------

function Symbols.set(data, blip)
    if not Config.CustomIcons.enabled then return end
    slotCount = slotCount + 1
    items[data.id] = { slot = slotCount, data = data, blip = blip }
    keepSending(5000)
    if not running then
        running = true
        CreateThread(run)
    end
end

function Symbols.remove(id)
    local item = items[id]
    if not item then return end
    items[id] = nil
    removeFromMap(item.slot)
end

function Symbols.status()
    if not Config.CustomIcons.enabled then return 'abgeschaltet' end
    if not next(items) then return 'nicht benutzt' end
    if not overlay then return 'NICHT GELADEN' end
    local total, drawn, textured = 0, 0, 0
    for _, item in pairs(items) do
        total = total + 1
        if item.drawn then drawn = drawn + 1 end
        if textures[item.data.symbol] then textured = textured + 1 end
    end
    return ('geladen, Bilder bereit: %d/%d, gezeichnet: %d/%d'):format(textured, total, drawn, total)
end
