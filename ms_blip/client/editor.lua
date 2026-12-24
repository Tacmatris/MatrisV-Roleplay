-- Blip-Creator: verbindet die Oberfläche (html/) mit Spiel und Server.

local open, aiming = false, false
local pending, lastRequest = {}, 0

local LARGE <const> = { addIcon = true, import = true }   -- enthalten Bilder

local function request(name, data, cb)
    lastRequest = lastRequest + 1
    local id = lastRequest
    pending[id] = cb
    if LARGE[name] then
        TriggerLatentServerEvent('ms_blip:server:action', 500000, id, name, data)
    else
        TriggerServerEvent('ms_blip:server:action', id, name, data)
    end

    SetTimeout(30000, function()
        if pending[id] then
            pending[id] = nil
            cb({ ok = false, result = 'timeout' })
        end
    end)
end

RegisterNetEvent('ms_blip:client:result', function(id, ok, result, detail)
    local cb = pending[id]
    pending[id] = nil
    if cb then cb({ ok = ok, result = result, detail = detail }) end
end)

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
    if aiming then
        Notify('Beende zuerst das Anvisieren (Rücktaste).')
        return
    end
    open = true
    Blips.reveal()
    SendNUIMessage({
        action = 'open',
        blips = blips,
        jobs = jobs,
        icons = icons,
        trash = trash,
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
    open = false
    SetNuiFocus(false, false)
    TriggerServerEvent('ms_blip:server:editorClosed')
    cb('ok')
end)

RegisterNUICallback('action', function(data, cb)
    request(data.name, data.data, cb)
end)

-- Liefert der Oberfläche die gespeicherten Bilder zu den angefragten IDs.
RegisterNUICallback('icons', function(data, cb)
    CreateThread(function() cb(Symbols.load(data.ids)) end)
end)

-- Höhe des Bodens, falls die Stelle gerade geladen ist. Für die Karte ist sie
-- nebensächlich, sie steuert nur die Höhenpfeile auf der Minimap.
local function groundAt(x, y)
    local found, z = GetGroundZFor_3dCoord(x, y, 1500.0, false)
    return found and z or 30.0
end

RegisterNUICallback('position', function(data, cb)
    if data.kind == 'player' then
        cb(toTable(GetEntityCoords(PlayerPedId())))
    elseif data.kind == 'waypoint' then
        local waypoint = GetFirstBlipInfoId(8)
        if not DoesBlipExist(waypoint) then return cb(false) end
        local coords = GetBlipInfoIdCoord(waypoint)
        cb({ x = coords.x, y = coords.y, z = groundAt(coords.x, coords.y) })
    elseif data.kind == 'map' and tonumber(data.x) and tonumber(data.y) then
        cb({ x = data.x, y = data.y, z = groundAt(data.x + 0.0, data.y + 0.0) })
    else
        cb(false)
    end
end)

-- Anvisieren ---------------------------------------------------------------------------

local KEY_CONFIRM <const>, KEY_CANCEL <const> = 38, 177   -- E, Rücktaste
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

RegisterNUICallback('aim', function(_, cb)
    cb('ok')
    if aiming then return end
    aiming = true
    SetNuiFocus(false, false)

    CreateThread(function()
        AddTextEntry('MSBLIP_AIM', '~INPUT_PICKUP~ Position übernehmen~n~~INPUT_CELLPHONE_CANCEL~ Abbrechen')
        local result
        while true do
            Wait(0)
            DisablePlayerFiring(PlayerId(), true)
            DisableControlAction(0, KEY_CONFIRM, true)
            DisableControlAction(0, KEY_CANCEL, true)
            DisableControlAction(0, 200, true)

            local coords = aimedCoords()
            if coords then
                DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25, 0.25, 0.25,
                    93, 182, 229, 180, false, false, 2, false, nil, nil, false)
            end

            BeginTextCommandDisplayHelp('MSBLIP_AIM')
            EndTextCommandDisplayHelp(0, false, false, -1)

            if coords and IsDisabledControlJustPressed(0, KEY_CONFIRM) then
                result = toTable(coords)
                break
            elseif IsDisabledControlJustPressed(0, KEY_CANCEL) or IsEntityDead(PlayerPedId()) then
                break
            end
        end

        aiming = false
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'aimed', coords = result })
    end)
end)
