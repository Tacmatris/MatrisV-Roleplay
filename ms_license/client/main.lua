local isOpen = false
local closeAt = 0

local function closeCard()
    if not isOpen then return end
    isOpen = false
    SendNUIMessage({ action = 'hide' })
end

local function openCard(cardType, meta)
    SendNUIMessage({ action = 'show', type = cardType, meta = meta })
    closeAt = Config.AutoClose > 0 and (GetGameTimer() + Config.AutoClose * 1000) or 0

    if isOpen then return end
    isOpen = true

    -- Wie jsfour-idcard: kein NUI-Fokus, Spieler kann sich frei bewegen.
    CreateThread(function()
        while isOpen do
            for i = 1, #Config.CloseKeys do
                local key = Config.CloseKeys[i]
                if IsControlJustReleased(0, key) or IsDisabledControlJustReleased(0, key) then
                    closeCard()
                    break
                end
            end
            if closeAt > 0 and GetGameTimer() >= closeAt then
                closeCard()
            end
            Wait(0)
        end
    end)
end

CreateThread(function()
    Wait(500)
    SendNUIMessage({ action = 'setup', config = Config.Display })
end)

RegisterNetEvent('ms_license:client:show', function(cardType, meta, label, fromOther)
    openCard(cardType, meta)
    if fromOther then
        lib.notify({ type = 'inform', description = Config.Locale.shown_to_you:format(label) })
    end
end)

RegisterNetEvent('ms_license:client:notify', function(data)
    lib.notify(data)
end)

-- Sucht einen Spieler im Umkreis; Spieler vor einem werden bevorzugt.
local function getTargetPlayer()
    local ped = cache.ped
    local coords = GetEntityCoords(ped)
    local nearby = lib.getNearbyPlayers(coords, Config.ShowDistance, false)
    if #nearby == 0 then return nil end

    local forward = GetEntityForwardVector(ped)
    local best, bestScore

    for i = 1, #nearby do
        local p = nearby[i]
        if p.id ~= cache.playerId and IsEntityVisible(p.ped) then
            local dir = p.coords - coords
            local dist = #dir
            local score = dist
            if Config.PreferFacing > 0 and dist > 0.01 then
                local dot = (forward.x * dir.x + forward.y * dir.y) / math.max(#vector2(dir.x, dir.y), 0.01)
                local angle = math.deg(math.acos(math.max(-1.0, math.min(1.0, dot))))
                if angle > Config.PreferFacing then score = score + 100.0 end
            end
            if not bestScore or score < bestScore then
                best, bestScore = p, score
            end
        end
    end

    return best and GetPlayerServerId(best.id) or nil
end

-- ox_inventory: Linksklick / "Benutzen"
-- data = Item-Definition, slot = { name, slot, metadata }
exports('useLicense', function(data, slot)
    if not slot or not slot.slot then return end
    TriggerServerEvent('ms_license:server:use', slot.slot, getTargetPlayer())
end)

-- ox_inventory: Rechtsklick -> "Selbst ansehen"
exports('viewLicense', function(slotId)
    if not slotId then return end
    exports.ox_inventory:closeInventory()
    TriggerServerEvent('ms_license:server:use', slotId, false)
end)

exports('closeLicense', closeCard)

-- ===================== Passfoto =====================
-- Der Server fragt beim Ausstellen ein Foto an. Maske, Brille usw. werden kurz
-- abgenommen, ein Headshot gemacht, in der NUI zu einem Bild umgewandelt und
-- danach alles wieder angezogen.
local pendingPhoto

RegisterNUICallback('photoCaptured', function(data, cb)
    if pendingPhoto then
        pendingPhoto:resolve(data and data.image or false)
        pendingPhoto = nil
    end
    cb('ok')
end)

local function stripFace(ped)
    local saved = { props = {}, comps = {} }
    for _, prop in ipairs(Config.Photo.RemoveProps) do
        saved.props[prop] = { GetPedPropIndex(ped, prop), GetPedPropTextureIndex(ped, prop) }
        ClearPedProp(ped, prop)
    end
    for _, comp in ipairs(Config.Photo.RemoveComponents) do
        saved.comps[comp] = { GetPedDrawableVariation(ped, comp), GetPedTextureVariation(ped, comp), GetPedPaletteVariation(ped, comp) }
        SetPedComponentVariation(ped, comp, 0, 0, 0)
    end
    return saved
end

local function restoreFace(ped, saved)
    for prop, v in pairs(saved.props) do
        if v[1] == -1 then
            ClearPedProp(ped, prop)
        else
            SetPedPropIndex(ped, prop, v[1], v[2], true)
        end
    end
    for comp, v in pairs(saved.comps) do
        SetPedComponentVariation(ped, comp, v[1], v[2], v[3])
    end
end

-- NUI verarbeitet ein Bild (zuschneiden / schärfen) und gibt eine Data-URL zurück
local function nuiProcess(msg)
    local p = promise.new()
    pendingPhoto = p
    SendNUIMessage(msg)
    SetTimeout(6000, function()
        if pendingPhoto == p then
            pendingPhoto = nil
            p:resolve(false)
        end
    end)
    return Citizen.Await(p)
end

local function useScreenshot()
    local m = Config.Photo.Method
    return m == 'screenshot' or (m == 'auto' and GetResourceState('screenshot-basic') == 'started')
end

-- Scharfes Foto: Kamera vor dem Gesicht + screenshot-basic, Hintergrund unscharf
local function screenshotPhoto(ped)
    local P = Config.Photo
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) -- SKEL_Head
    local fwd = GetEntityForwardVector(ped)
    local pos = head + fwd * P.CamDistance + vector3(0.0, 0.0, 0.03)

    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, P.CamFov, false, 0)
    PointCamAtCoord(cam, head.x, head.y, head.z - 0.04)
    SetCamUseShallowDofMode(cam, true)
    SetCamNearDof(cam, P.CamDistance - 0.25)
    SetCamFarDof(cam, P.CamDistance + 0.35)
    SetCamDofStrength(cam, 1.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)

    local wasFrozen = IsEntityPositionFrozen(ped)
    FreezeEntityPosition(ped, true)

    local running = true
    CreateThread(function()
        while running do
            SetUseHiDof()
            HideHudAndRadarThisFrame()
            Wait(0)
        end
    end)

    Wait(450) -- Kamera + Kleidung fertig rendern lassen

    local p = promise.new()
    exports['screenshot-basic']:requestScreenshot({ encoding = 'jpg', quality = 0.95 }, function(data) p:resolve(data) end)
    SetTimeout(5000, function() p:resolve(false) end)
    local shot = Citizen.Await(p)
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)

    running = false
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(cam, false)
    if not wasFrozen then FreezeEntityPosition(ped, false) end

    if type(shot) ~= 'string' then return false end
    return nuiProcess({ action = 'cropPhoto', image = shot, width = P.Width, height = P.Height })
end

-- Ausweichlösung ohne screenshot-basic: GTA-Headshot, hochskaliert und nachgeschärft
local function headshotPhoto(ped)
    local handle = RegisterPedheadshotTransparent(ped)
    local timeout = GetGameTimer() + 4000
    while not (IsPedheadshotReady(handle) and IsPedheadshotValid(handle)) and GetGameTimer() < timeout do
        Wait(50)
    end
    local ready = IsPedheadshotReady(handle) and IsPedheadshotValid(handle)
    local txd = ready and GetPedheadshotTxdString(handle)
    local image = false
    if txd then
        PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
        image = nuiProcess({ action = 'capture', txd = txd })
    end
    UnregisterPedheadshot(handle)
    return image
end

-- Server fordert ein Foto an; das (große) Bild geht per Latent-Event zurück
lib.callback.register('ms_license:takePhoto', function(token)
    if not Config.Photo.Enabled then return false end
    local ped = cache.ped
    local saved = stripFace(ped)
    Wait(250) -- Kleidung muss erst gestreamt werden

    local ok, image = pcall(function()
        if useScreenshot() then
            return screenshotPhoto(ped) or headshotPhoto(ped)
        end
        return headshotPhoto(ped)
    end)
    restoreFace(ped, saved)

    if not ok or type(image) ~= 'string' then return false end
    TriggerLatentServerEvent('ms_license:photo:upload', 200000, token, image)
    return true
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then closeCard() end
end)
