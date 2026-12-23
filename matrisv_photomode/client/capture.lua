--[[ Auslöser, Automatik, Burst und Upload.
     Das Spielbild enthält keine NUI. Deshalb kommt das Rohbild von screenshot-basic,
     Effekte und Rahmen rechnet die eigene NUI hinein (html/fx.js). ]]

local Capture = {}
PM.Capture = Capture

local shotDone       -- Index der zuletzt fertig verarbeiteten Aufnahme
local pending        -- { images, meta } wartet auf Freigabe durch den Server

local function meta()
    local p = PM.anchor()
    local street = GetStreetNameFromHashKey((GetStreetNameAtCoord(p.x, p.y, p.z)))
    return {
        zone = GetLabelText(GetNameOfZone(p.x, p.y, p.z)),
        street = street,
        gameTime = ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()),
    }
end

--- Rohbild als Data-URI, nil wenn screenshot-basic fehlt oder nicht antwortet.
local function grab()
    local resource = Config.Capture.ScreenshotResource
    if GetResourceState(resource) ~= 'started' then return nil end
    local result, finished
    local ok = pcall(function()
        exports[resource]:requestScreenshot({ encoding = 'jpg', quality = 0.97 }, function(data)
            result, finished = data, true
        end)
    end)
    if not ok then return nil end
    local deadline = PM.now() + 5000
    while not finished and PM.now() < deadline do Wait(0) end
    if type(result) ~= 'string' or result:sub(1, 5) ~= 'data:' then return nil end
    return result
end

function Capture.shoot()
    if PM.capturing or PM.Keys.busy or not PM.active then return end
    PM.capturing = true
    local id = PM.session()
    CreateThread(function()
        PM.nui({ action = 'capture', on = true })
        local views = PM.s.burst and PM.Cam.burstViews() or { false }
        local info = meta()

        for i, view in ipairs(views) do
            if PM.session() ~= id then return end
            PM.Cam.override = view or nil
            PM.frames(view and Config.Capture.SettleFrames or 2)

            if PM.Lights.hasStrobe() then
                PM.Lights.strobe = true
                PM.frames(3)
            end
            local image = grab()
            if PM.session() ~= id then return end
            shotDone = nil
            PM.nui({
                action = 'shot', index = i, total = #views, image = image,
                regions = PM.Cam.regions(), meta = info,
            })
            local deadline = PM.now() + 6000
            while PM.session() == id and shotDone ~= i and PM.now() < deadline do Wait(0) end
            PM.Lights.strobe = false
        end

        if PM.session() ~= id then return end -- PM.exit hat bereits aufgeräumt
        PM.Lights.strobe, PM.Cam.override, PM.capturing = false, nil, false
        PM.nui({ action = 'capture', on = false })
    end)
end

--- Automatischer Auslöser: Linksklick, Schuss in der Nähe oder Event.
function Capture.trigger()
    if not PM.active or PM.capturing or not PM.s.autoTrigger then return end
    PM.s.autoTrigger = false -- löst genau einmal aus
    PM.nui({ action = 'values', values = { autoTrigger = false } })
    if not PM.Freeze.isStopped() and PM.s.freeze == 'live' then PM.Freeze.apply('full') end
    Capture.shoot()
end

function Capture.update()
    if not PM.s.autoTrigger or PM.capturing or PM.Keys.busy then return end
    if not PM.cursor and PM.tapped('click') then return Capture.trigger() end
    if PM.Freeze.isStopped() then return end
    local p, r = PM.anchor(), 40.0
    if PM.truthy(IsAnyPedShootingInArea(p.x - r, p.y - r, p.z - r, p.x + r, p.y + r, p.z + r, false, true)) then
        Capture.trigger()
    end
end

RegisterNetEvent('photomode:client:trigger', function() Capture.trigger() end)
exports('TriggerShutter', function() Capture.trigger() end)

PM.actions.shoot = function() Capture.shoot() end

RegisterNUICallback('shotDone', function(data, cb)
    cb('ok')
    shotDone = data.index
end)

---------------------------------------------------------------------------
-- Upload: erst Freigabe holen, dann Bilddaten senden. Funktioniert auch,
-- wenn der Fotomodus währenddessen geschlossen wird.
---------------------------------------------------------------------------

local function uploadResult(ok, text, group)
    PM.nui({ action = 'upload', ok = ok, group = group })
    PM.notify(text, ok and 'success' or 'error')
end

RegisterNUICallback('upload', function(data, cb)
    cb('ok')
    if pending or type(data.images) ~= 'table' or #data.images == 0 then
        return uploadResult(false, Config.Text.uploadFail, data.group)
    end
    pending = { images = data.images, group = data.group }
    pending.request = {
        count = #data.images, privacy = data.privacy,
        zone = data.meta and data.meta.zone, street = data.meta and data.meta.street,
        gameTime = data.meta and data.meta.gameTime,
    }
    TriggerServerEvent('photomode:server:requestUpload', pending.request)
    local mine = pending
    SetTimeout(300000, function()
        if pending == mine then
            pending = nil
            uploadResult(false, Config.Text.uploadFail, mine.group)
        end
    end)
end)

RegisterNetEvent('photomode:client:uploadGrant', function(token, reason, wait)
    if not pending then return end
    if not token and wait then
        -- Zu früh nach dem letzten Foto: automatisch noch einmal anmelden.
        local mine = pending
        return SetTimeout(wait + 250, function()
            if pending == mine then TriggerServerEvent('photomode:server:requestUpload', mine.request) end
        end)
    end
    if not token then
        local group = pending.group
        pending = nil
        return uploadResult(false, reason, group)
    end
    -- FiveM trennt Spieler, die mehr als etwa 150 Pakete (je 1 bis 2 KB) pro Sekunde senden.
    TriggerLatentServerEvent('photomode:server:upload', math.min(Config.Upload.BytesPerSecond, 100000), token, pending.images)
end)

RegisterNetEvent('photomode:client:uploadResult', function(ok, text)
    local group = pending and pending.group
    pending = nil
    uploadResult(ok, text, group)
end)
