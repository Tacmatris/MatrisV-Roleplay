-- Eigene Bilder als Blip-Symbole.
-- GTA kann einem Blip kein eigenes Bild geben. Deshalb zeichnet overlay.gfx das Bild in
-- der Kartenebene des Spiels an derselben Stelle. Der echte Blip bleibt darunter bestehen
-- und kümmert sich um Name, Legende, Auswahl und Infokarte.

Symbols = {}

local TXD <const> = ('ms_blip_icons_%d'):format(GetGameTimer())

local overlay, txd
local images = {}        -- [id] = Data-URL vom Server
local requested = {}
local files = {}         -- [Symbol] = Datei aus html/images, fertig angepasst (false = unlesbar)
local fileTries = {}
local textures = {}      -- [Symbol] = Texturname
local textureCount = 0
local items = {}         -- [Blip-ID] = { slot, data, blip }
local slotCount = 0
local resendUntil = 0

-- Bilder vom Server ---------------------------------------------------------------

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
    resendUntil = GetGameTimer() + 5000
end)

-- Wartet, bis die Bilder da sind, und gibt sie als { [id] = Data-URL } zurück.
function Symbols.load(ids)
    requestImages(ids)
    local timeout = GetGameTimer() + 15000
    local result
    repeat
        local complete = true
        result = {}
        for _, id in ipairs(ids) do
            result[id] = images[id]
            if not images[id] then complete = false end
        end
        if not complete then Wait(50) end
    until complete or GetGameTimer() > timeout
    return result
end

-- Dateien aus html/images -------------------------------------------------------------
-- Die unsichtbare Oberfläche schneidet sie zu und bringt sie auf 128 x 128 Pixel, damit
-- jede Bildgröße funktioniert und keine riesigen Texturen im Speicher liegen.

local function requestFile(symbol)
    local try = fileTries[symbol] or { count = 0, at = 0 }
    fileTries[symbol] = try
    if try.count >= 15 or GetGameTimer() < try.at then return end

    -- Kurz nach dem Start hört die Oberfläche noch nicht zu, daher mehrere Versuche.
    try.count, try.at = try.count + 1, GetGameTimer() + 2000
    resendUntil = math.max(resendUntil, GetGameTimer() + 3000)
    SendNUIMessage({ action = 'normalize', symbol = symbol })
end

RegisterNUICallback('normalized', function(data, cb)
    cb('ok')
    if files[data.symbol] then return end
    files[data.symbol] = data.data
    resendUntil = GetGameTimer() + 5000
    if not data.data then
        print(('^3[ms_blip] html/%s fehlt oder ist kein Bild. Es bleibt das GTA-Symbol.^7'):format(data.symbol))
    end
end)

-- Zeichnen ----------------------------------------------------------------------------

local function textureFor(symbol)
    if textures[symbol] then return textures[symbol] end

    local source
    local id = symbol:match('^icon:(%w+)$')
    if id then
        source = images[id]
        if not source then
            requestImages({ id })
            return nil
        end
    else
        source = files[symbol]
        if source == nil then requestFile(symbol) end
        if not source then return nil end
    end

    txd = txd or CreateRuntimeTxd(TXD)
    textureCount = textureCount + 1
    local name = ('icon%d'):format(textureCount)
    local handle = CreateRuntimeTextureFromImage(txd, name, source)
    if not handle or handle == 0 then return nil end
    textures[symbol] = name
    return name
end

-- Ein Bild, das (noch) nicht geladen ist, meldet das Spiel als winzige Ersatztextur.
local function isReady(texture)
    local size = GetTextureResolution(TXD, texture)
    return size.x >= 8.0 and size.y >= 8.0
end

local function hideSprite(item, hidden)
    if not Config.CustomIcons.hideSprite then return end
    if (item.hidden or false) ~= hidden and DoesBlipExist(item.blip) then
        item.hidden = hidden
        SetBlipAlpha(item.blip, hidden and 0 or 255)
    end
end

local function removeFromMap(slot)
    if overlay and CallMinimapScaleformFunction(overlay, 'REMOVE_ICON') then
        ScaleformMovieMethodAddParamInt(slot)
        EndScaleformMovieMethod()
    end
end

local ONLY_MAP <const>, ONLY_MINIMAP <const> = { [3] = true }, { [5] = true, [9] = true }

local function draw(item, paused)
    local data = item.data
    if (paused and ONLY_MINIMAP[data.display]) or (not paused and ONLY_MAP[data.display]) then
        removeFromMap(item.slot)
        return
    end

    local texture = textureFor(data.symbol)
    if not texture or not isReady(texture) then return end

    if CallMinimapScaleformFunction(overlay, 'SET_ICON') then
        ScaleformMovieMethodAddParamInt(item.slot)
        ScaleformMovieMethodAddParamTextureNameString(TXD)
        ScaleformMovieMethodAddParamTextureNameString(texture)
        ScaleformMovieMethodAddParamFloat(data.coords.x + 0.0)
        ScaleformMovieMethodAddParamFloat(data.coords.y + 0.0)
        ScaleformMovieMethodAddParamFloat(data.scale * (paused and Config.CustomIcons.mapSize or Config.CustomIcons.minimapSize))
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

local function confirm()
    local current = {}
    for id, item in pairs(items) do current[id] = item end
    for id, item in pairs(current) do
        if items[id] == item then
            local drawn = isDrawn(item)
            if items[id] == item then
                item.drawn = drawn
                hideSprite(item, drawn)
            end
        end
    end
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

function Symbols.set(data, blip)
    if not Config.CustomIcons.enabled then return end
    slotCount = slotCount + 1
    items[data.id] = { slot = slotCount, data = data, blip = blip }
    resendUntil = GetGameTimer() + 5000
end

function Symbols.remove(id)
    local item = items[id]
    if not item then return end
    items[id] = nil
    removeFromMap(item.slot)
end

CreateThread(function()
    if not Config.CustomIcons.enabled then return end
    while not next(items) do Wait(500) end

    local id = AddMinimapOverlay('overlay.gfx')
    local timeout = GetGameTimer() + 15000
    while not HasMinimapOverlayLoaded(id) do
        if GetGameTimer() > timeout then
            print('^1[ms_blip] overlay.gfx konnte nicht geladen werden. Es bleiben die GTA-Symbole sichtbar.^7')
            return
        end
        Wait(100)
    end
    overlay = id
    resendUntil = GetGameTimer() + 5000

    -- Das Overlay gibt keine Rückmeldung. Nach jeder Änderung werden die Symbole daher
    -- einige Sekunden lang wiederholt gesendet, unveränderte kosten dabei nichts.
    local wasPaused = false
    while true do
        local paused = IsPauseMenuActive() and true or false
        if paused ~= wasPaused then
            wasPaused = paused
            resendUntil = GetGameTimer() + 3000
        end
        if GetGameTimer() < resendUntil then
            for _, item in pairs(items) do draw(item, paused) end
            confirm()
            Wait(250)
        else
            Wait(100)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, item in pairs(items) do removeFromMap(item.slot) end
end)
