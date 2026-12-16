local visible = false
local characterLoaded = GetResourceState('es_extended') ~= 'started' and GetResourceState('qb-core') ~= 'started'
local pendingRedeems = {}
local shopIsAdmin = false
local redeemCounter = 0

local function setVisible(state)
    if state and not characterLoaded then
        -- Verhindert Fokus-Konflikte mit der Charakterauswahl
        return
    end
    visible = state
    SetNuiFocus(state, state)
    SendNUIMessage({ action = 'setVisible', visible = state })
end

RegisterCommand(ClientConfig.OpenCommand, function()
    setVisible(not visible)
end, false)

RegisterKeyMapping(ClientConfig.OpenCommand, 'Coinshop öffnen', 'keyboard', ClientConfig.OpenKey)

-- Charakterstatus (ESX / QBCore)
RegisterNetEvent('esx:playerLoaded', function() characterLoaded = true end)
RegisterNetEvent('esx:onPlayerLogout', function()
    characterLoaded = false
    if visible then setVisible(false) end
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() characterLoaded = true end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    characterLoaded = false
    if visible then setVisible(false) end
end)

CreateThread(function()
    -- Neustart der Ressource während des Spielens
    if GetResourceState('es_extended') == 'started' then
        local ok, ESX = pcall(function() return exports.es_extended:getSharedObject() end)
        if ok and ESX and ESX.IsPlayerLoaded and ESX.IsPlayerLoaded() then characterLoaded = true end
    elseif LocalPlayer.state.isLoggedIn then
        characterLoaded = true
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and visible then SetNuiFocus(false, false) end
end)

RegisterNUICallback('close', function(_, cb)
    setVisible(false)
    cb({})
end)

RegisterNUICallback('requestData', function(_, cb)
    TriggerServerEvent('nx_coinshop:requestData')
    cb({})
end)

local function forwardPackageId(eventName)
    return function(data, cb)
        if type(data) ~= 'table' or type(data.packageId) ~= 'string' or #data.packageId > 100 then
            cb({ ok = false, message = 'Ungültige Produkt-ID.' })
            return
        end
        TriggerServerEvent(eventName, data.packageId)
        cb({ ok = true })
    end
end

RegisterNUICallback('purchase', forwardPackageId('nx_coinshop:purchase'))
RegisterNUICallback('purchaseTebex', forwardPackageId('nx_coinshop:purchaseTebex'))
RegisterNUICallback('testPurchase', forwardPackageId('nx_coinshop:testPurchase'))

RegisterNUICallback('adminUpdate', function(data, cb)
    -- Latent: Produktbilder können einige hundert KB groß sein
    TriggerLatentServerEvent('nx_coinshop:adminUpdate', 500000, data)
    cb({ ok = true })
end)

-- Produktbilder aus der Datenbank nachladen
RegisterNUICallback('requestImages', function(data, cb)
    if type(data) == 'table' and type(data.ids) == 'table' then
        local ids = {}
        for index = 1, math.min(#data.ids, 40) do
            local id = data.ids[index]
            if type(id) == 'string' and #id <= 32 then ids[#ids + 1] = id end
        end
        if #ids > 0 then TriggerServerEvent('nx_coinshop:requestImages', ids) end
    end
    cb({})
end)

RegisterNetEvent('nx_coinshop:images', function(images)
    SendNUIMessage({ action = 'images', images = images })
end)

RegisterNUICallback('grantCoins', function(data, cb)
    TriggerServerEvent('nx_coinshop:grantCoins', data)
    cb({ ok = true })
end)

RegisterNUICallback('syncTebex', function(_, cb)
    TriggerServerEvent('nx_coinshop:syncTebex')
    cb({ ok = true })
end)

RegisterNUICallback('purchaseHistory', function(data, cb)
    TriggerServerEvent('nx_coinshop:purchaseHistory', data)
    cb({ ok = true })
end)

-- Tebex-Transaktions-ID einlösen (Antwort kommt asynchron vom Server)
local function requestRedeem(code, context)
    redeemCounter = redeemCounter + 1
    local requestId = redeemCounter
    local p = promise.new()
    pendingRedeems[requestId] = p
    TriggerServerEvent('nx_coinshop:redeemCode', requestId, code, context)
    SetTimeout(20000, function()
        if pendingRedeems[requestId] then
            pendingRedeems[requestId] = nil
            p:resolve({ ok = false, message = 'Der Server antwortet nicht. Versuche es erneut.' })
        end
    end)
    return Citizen.Await(p)
end

RegisterNetEvent('nx_coinshop:redeemResult', function(requestId, result, context)
    if context ~= 'shop' then return end
    local p = pendingRedeems[requestId]
    if p then
        pendingRedeems[requestId] = nil
        p:resolve(result)
    end
end)

RegisterNUICallback('redeemCode', function(data, cb)
    if type(data) ~= 'table' or type(data.code) ~= 'string' or #data.code > 64 then
        cb({ ok = false, message = 'Ungültiger Code.' })
        return
    end
    cb(requestRedeem(data.code, 'shop'))
end)

RegisterNetEvent('nx_coinshop:data', function(payload)
    if type(payload) == 'table' then
        shopIsAdmin = payload.admin == true
        payload.vehiclePhoto = shopIsAdmin and GetResourceState('screenshot-basic') == 'started'
    end
    SendNUIMessage({ action = 'data', data = payload })
end)

RegisterNetEvent('nx_coinshop:purchaseHistory', function(payload)
    SendNUIMessage({ action = 'purchaseHistory', data = payload })
end)

RegisterNetEvent('nx_coinshop:notice', function(payload)
    SendNUIMessage({ action = 'notice', notice = payload })
end)

RegisterNetEvent('nx_coinshop:openCheckout', function(url)
    if type(url) == 'string' and url:match('^https://[%w%-%.]+/package/%d+$') then
        SendNUIMessage({ action = 'openCheckout', url = url })
    end
end)

---------------------------------------------------------------------------
-- Fahrzeugfoto vor Greenscreen (nur Admins, benötigt screenshot-basic)
-- Das Fahrzeug wird lokal (nicht vernetzt) hoch über dem Spieler erzeugt, von einer
-- grünen Box umgeben und mit einer Skriptkamera fotografiert. Den Hintergrund
-- entfernt anschließend die NUI (Chroma-Key) und fügt das Bild ins Produkt ein.
---------------------------------------------------------------------------

local capturing = false

local function drawGreenTriangle(a, b, c)
    -- beide Seiten zeichnen, damit die Wand von innen sichtbar ist
    DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, 0, 255, 0, 255)
    DrawPoly(c.x, c.y, c.z, b.x, b.y, b.z, a.x, a.y, a.z, 0, 255, 0, 255)
end

local function drawGreenQuad(a, b, c, d)
    drawGreenTriangle(a, b, c)
    drawGreenTriangle(a, c, d)
end

local function drawGreenBox(center, size)
    local x0, x1 = center.x - size, center.x + size
    local y0, y1 = center.y - size, center.y + size
    local z0, z1 = center.z - size, center.z + size
    local p000, p100, p110, p010 = vector3(x0, y0, z0), vector3(x1, y0, z0), vector3(x1, y1, z0), vector3(x0, y1, z0)
    local p001, p101, p111, p011 = vector3(x0, y0, z1), vector3(x1, y0, z1), vector3(x1, y1, z1), vector3(x0, y1, z1)
    drawGreenQuad(p000, p100, p110, p010) -- Boden
    drawGreenQuad(p001, p101, p111, p011) -- Decke
    drawGreenQuad(p000, p100, p101, p001)
    drawGreenQuad(p010, p110, p111, p011)
    drawGreenQuad(p000, p010, p011, p001)
    drawGreenQuad(p100, p110, p111, p101)
end

local function requestScreenshot()
    local p, done = promise.new(), false
    exports['screenshot-basic']:requestScreenshot({ encoding = 'png' }, function(data)
        if done then return end
        done = true
        p:resolve(data)
    end)
    SetTimeout(10000, function()
        if done then return end
        done = true
        p:resolve(nil)
    end)
    return Citizen.Await(p)
end

local function captureVehicle(model)
    if GetResourceState('screenshot-basic') ~= 'started' then
        return nil, 'Die Ressource screenshot-basic ist nicht gestartet.'
    end
    if type(model) ~= 'string' or not model:match('^[%w_]+$') then return nil, 'Ungültiges Fahrzeugmodell.' end
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        return nil, ('Das Fahrzeugmodell "%s" existiert nicht.'):format(model)
    end

    RequestModel(hash)
    local deadline = GetGameTimer() + 15000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return nil, 'Das Fahrzeugmodell konnte nicht geladen werden.' end
        Wait(0)
    end

    local origin = GetEntityCoords(PlayerPedId()) + vector3(0.0, 0.0, 220.0)
    local vehicle = CreateVehicle(hash, origin.x, origin.y, origin.z, 0.0, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not vehicle or vehicle == 0 then return nil, 'Das Fahrzeug konnte nicht erstellt werden.' end

    local studioActive, cam = true, nil
    local ok, result, err = pcall(function()
        FreezeEntityPosition(vehicle, true)
        SetEntityCollision(vehicle, false, false)
        SetEntityInvincible(vehicle, true)
        SetVehicleDirtLevel(vehicle, 0.0)
        SetVehicleEngineOn(vehicle, false, true, true)
        SetVehicleLights(vehicle, 1)
        SetEntityLodDist(vehicle, 0xFFFF)
        SetVehicleLodMultiplier(vehicle, 10.0)

        local minimum, maximum = GetModelDimensions(hash)
        local centerLocal = (minimum + maximum) / 2
        local radius = #(maximum - minimum) / 2
        local fov = 35.0
        local distance = radius / math.sin(math.rad(fov / 2)) * 1.02
        -- 3/4-Ansicht von vorne links, leicht erhöht
        local direction = vector3(-0.62, 0.72, 0.28)
        direction = direction / #direction
        local camLocal = centerLocal + direction * distance
        local target = GetOffsetFromEntityInWorldCoords(vehicle, centerLocal.x, centerLocal.y, centerLocal.z)
        local camPos = GetOffsetFromEntityInWorldCoords(vehicle, camLocal.x, camLocal.y, camLocal.z)
        local boxSize = distance + radius + 4.0

        SetOverrideWeather('EXTRASUNNY')
        SetFocusPosAndVel(target.x, target.y, target.z, 0.0, 0.0, 0.0)
        cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', camPos.x, camPos.y, camPos.z, 0.0, 0.0, 0.0, fov, false, 2)
        PointCamAtCoord(cam, target.x, target.y, target.z)
        SetCamActive(cam, true)
        RenderScriptCams(true, false, 0, true, true)

        CreateThread(function()
            while studioActive do
                drawGreenBox(target, boxSize)
                HideHudAndRadarThisFrame()
                NetworkOverrideClockTime(12, 0, 0)
                Wait(0)
            end
        end)

        -- Texturen und Beleuchtung laden lassen
        Wait(1500)
        local image = requestScreenshot()
        if type(image) ~= 'string' or not image:match('^data:image/') then
            return nil, 'Der Screenshot ist fehlgeschlagen.'
        end
        return image
    end)

    studioActive = false
    Wait(0)
    RenderScriptCams(false, false, 0, true, true)
    if cam then DestroyCam(cam, false) end
    ClearFocus()
    ClearOverrideWeather()
    NetworkClearClockTimeOverride()
    if DoesEntityExist(vehicle) then DeleteEntity(vehicle) end

    if not ok then return nil, 'Fehler beim Fotografieren: ' .. tostring(result) end
    return result, err
end

RegisterNUICallback('captureVehicle', function(data, cb)
    if not shopIsAdmin then return cb({ ok = false, message = 'Keine Berechtigung.' }) end
    if capturing then return cb({ ok = false, message = 'Es wird bereits ein Foto erstellt.' }) end
    capturing = true
    local image, err = captureVehicle(type(data) == 'table' and data.model or nil)
    capturing = false
    if not image then return cb({ ok = false, message = err or 'Das Foto ist fehlgeschlagen.' }) end
    cb({ ok = true, image = image })
end)
