-- Blip-Creator: verbindet die Oberfläche (html/) mit Spiel und Server.

local open, aiming = false, false

-- Anfragen an den Server -----------------------------------------------------------------
-- Jede bekommt eine Antwort, spätestens nach 30 Sekunden die Meldung "timeout".

local LARGE <const> = { addIcon = true, import = true }   -- enthalten Bilder
local pending, lastRequest = {}, 0

local function answer(id, result)
    local cb = pending[id]
    pending[id] = nil
    if cb then cb(result) end
end

RegisterNUICallback('action', function(data, cb)
    lastRequest = lastRequest + 1
    local id = lastRequest
    pending[id] = cb
    if LARGE[data.name] then
        TriggerLatentServerEvent('ms_blip:server:action', 500000, id, data.name, data.data)
    else
        TriggerServerEvent('ms_blip:server:action', id, data.name, data.data)
    end
    SetTimeout(30000, function() answer(id, { ok = false, result = 'timeout' }) end)
end)

RegisterNetEvent('ms_blip:client:result', function(id, ok, result, detail)
    answer(id, { ok = ok, result = result, detail = detail })
end)

-- Liefert der Oberfläche die gespeicherten Bilder zu den angefragten IDs.
RegisterNUICallback('icons', function(data, cb)
    CreateThread(function() cb(Symbols.load(data.ids)) end)
end)

-- Öffnen und schließen -------------------------------------------------------------------

local function toTable(coords)
    return { x = coords.x, y = coords.y, z = coords.z }
end

-- Der Creator soll auch dann aufgehen, wenn ein fremder Blip nicht lesbar ist.
local function foreignBlips()
    local ok, result = pcall(function() return Foreign.scan() end)
    if ok then return result end
    print(('^3[ms_blip] Blips anderer Scripts nicht lesbar: %s^7'):format(result))
    return {}
end

RegisterNetEvent('ms_blip:client:openEditor', function(blips, jobs, icons, trash)
    if aiming then return Notify('Beende zuerst das Anvisieren (Rücktaste).') end
    open = true
    Blips.reveal()
    SendNUIMessage({
        action = 'open',
        blips = blips, jobs = jobs, icons = icons, trash = trash,
        foreign = foreignBlips(),
        player = toTable(GetEntityCoords(PlayerPedId()))
    })
    SetNuiFocus(true, true)   -- erst jetzt, sonst hinge der Mauszeiger bei einem Fehler fest
end)

RegisterNetEvent('ms_blip:client:editorList', function(blips, icons, trash)
    if not open then return end
    SendNUIMessage({ action = 'list', blips = blips, icons = icons, trash = trash, foreign = foreignBlips() })
end)

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    open = false
    SetNuiFocus(false, false)
    TriggerServerEvent('ms_blip:server:editorClosed')
end)

-- Positionen -------------------------------------------------------------------------------

-- Höhe des Bodens, falls die Stelle gerade geladen ist. Für die Karte ist sie
-- nebensächlich, sie steuert nur die Höhenpfeile auf der Minimap.
local function onGround(x, y)
    local found, z = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, 1500.0, false)
    return { x = x, y = y, z = found and z or 30.0 }
end

local positions = {
    player = function() return toTable(GetEntityCoords(PlayerPedId())) end,
    waypoint = function()
        local waypoint = GetFirstBlipInfoId(8)
        if not DoesBlipExist(waypoint) then return false end
        local coords = GetBlipInfoIdCoord(waypoint)
        return onGround(coords.x, coords.y)
    end,
    map = function(data)
        local x, y = tonumber(data.x), tonumber(data.y)
        return x and y and onGround(x, y) or false
    end
}

RegisterNUICallback('position', function(data, cb)
    local find = positions[data.kind]
    cb(find and find(data) or false)
end)

-- Anvisieren -------------------------------------------------------------------------------

local KEY_CONFIRM <const>, KEY_CANCEL <const>, KEY_PAUSE <const> = 38, 177, 200   -- E, Rücktaste, ESC
local RANGE <const> = 1000.0

local function aimedCoords()
    local rotation = GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
    local direction = vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    local from = GetGameplayCamCoord()
    local to = from + direction * RANGE

    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 | 16, PlayerPedId(), 7)
    local _, hit, coords = GetShapeTestResult(ray)
    if hit == 1 or hit == true then return coords end
end

-- Läuft, bis bestätigt oder abgebrochen wurde. Gibt die Position oder nil zurück.
local function aim()
    AddTextEntry('MSBLIP_AIM', '~INPUT_PICKUP~ Position übernehmen~n~~INPUT_CELLPHONE_CANCEL~ Abbrechen')
    while true do
        Wait(0)
        DisablePlayerFiring(PlayerId(), true)
        for _, key in ipairs({ KEY_CONFIRM, KEY_CANCEL, KEY_PAUSE }) do DisableControlAction(0, key, true) end

        local coords = aimedCoords()
        if coords then
            DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25, 0.25, 0.25,
                93, 182, 229, 180, false, false, 2, false, nil, nil, false)
        end
        BeginTextCommandDisplayHelp('MSBLIP_AIM')
        EndTextCommandDisplayHelp(0, false, false, -1)

        if coords and IsDisabledControlJustPressed(0, KEY_CONFIRM) then return toTable(coords) end
        if IsDisabledControlJustPressed(0, KEY_CANCEL) or IsEntityDead(PlayerPedId()) then return nil end
    end
end

RegisterNUICallback('aim', function(_, cb)
    cb('ok')
    if aiming then return end
    aiming = true
    SetNuiFocus(false, false)

    CreateThread(function()
        -- Auch nach einem Fehler muss der Creator zurückkommen.
        local ok, result = pcall(aim)
        if not ok then print(('^1[ms_blip] Anvisieren abgebrochen: %s^7'):format(result)) end
        aiming = false
        SendNUIMessage({ action = 'aimed', coords = ok and result or nil })
        SetNuiFocus(true, true)
    end)
end)
