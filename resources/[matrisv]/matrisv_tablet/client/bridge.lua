-- Verbindung zwischen Oberfläche und Spiel
Bridge = { apps = {} }
local torchOn = false

-- Modellname, Farbe und Form kennt nur der Client -----------------------------
local KIND = { [3] = 'coupe', [4] = 'coupe', [5] = 'coupe', [6] = 'coupe', [7] = 'coupe', [9] = 'pickup', [10] = 'pickup', [11] = 'pickup', [12] = 'pickup', [20] = 'pickup' }
local PAINT = { [0] = '#0d1116', [1] = '#1c1d21', [4] = '#8c949a', [5] = '#a8adb1', [27] = '#c00e1a', [28] = '#da1918', [38] = '#f78616', [42] = '#ffcf20', [53] = '#155c2d', [55] = '#66b81f', [64] = '#47578f', [70] = '#0b9cf1', [88] = '#ffc91f', [111] = '#f2f2f0', [112] = '#eceff1', [131] = '#fcfcfc', [134] = '#ffffff', [135] = '#f21f99', [145] = '#4b2a72' }

local function describe(car)
    local hash = type(car.hash) == 'string' and GetHashKey(car.hash) or car.hash or 0
    local code = GetDisplayNameFromVehicleModel(hash)
    local label = GetLabelText(code)
    car.model = label ~= 'NULL' and label or code ~= 'CARNOTFOUND' and code or 'Fahrzeug'
    car.kind = KIND[GetVehicleClassFromName(hash)] or 'sedan'
    local c = car.paint
    car.color = type(c) == 'table' and ('#%02x%02x%02x'):format(c[1] or 90, c[2] or 90, c[3] or 90) or PAINT[c] or '#5c6b78'
    car.hash, car.paint = nil, nil
end

local function complete(data)
    if data and data.cars then for _, car in ipairs(data.cars) do describe(car) end end
    return data
end

-- Oberfläche -> Server --------------------------------------------------------
RegisterNUICallback('request', function(body, cb)
    ESX.TriggerServerCallback('matrisv_tablet:request', function(r)
        complete(r.data)
        cb(r)
    end, body.action, body.payload)
end)

-- Oberfläche -> Client --------------------------------------------------------
local local_ = {}
RegisterNUICallback('client', function(body, cb)
    local fn = local_[body.action]
    if fn then fn(body.payload or {}) end
    cb({ ok = fn ~= nil })
end)

local_.ready = function() for _, app in pairs(Bridge.apps) do SendNUIMessage({ type = 'registerApp', app = app }) end end
local_.close = function() Tablet.close(true) end
local_.walk = function(p) Tablet.walk(p.mode) end
local_.torch = function(p) Bridge.torch(p.on == true) end
local_.power = function(p) if not p.on then World.saveBattery() end end
local_.waypoint = function(p)
    if p.clear then return SetWaypointOff() end
    if tonumber(p.x) and tonumber(p.y) then SetNewWaypoint(p.x + 0.0, p.y + 0.0) end
end

local_.cam = function(p) Cam.start(p) end
local_.camTurn = function(p) Cam.turn(p) end
local_.camMove = function(p) Cam.move(p) end
local_.camStop = function() Cam.stop() end

function Bridge.torch(on)
    if on == torchOn then return end
    torchOn = on
    if not on then return end
    CreateThread(function()
        while torchOn do
            local ped = PlayerPedId()
            local from, dir = GetPedBoneCoords(ped, 60309, 0.0, 0.0, 0.0), GetEntityForwardVector(ped)
            DrawSpotLight(from.x, from.y, from.z, dir.x, dir.y, dir.z - 0.1, 255, 250, 235, 18.0, 4.0, 0.0, 28.0, 12.0)
            Wait(0)
        end
    end)
end

-- Server -> Oberfläche --------------------------------------------------------
RegisterNetEvent('matrisv_tablet:data', function(data) SendNUIMessage({ type = 'data', data = complete(data) }) end)

-- Steckt das Tablet in der Tasche, erscheint die Mitteilung als normale ESX-Meldung.
-- quiet = der Spieler hat sie schon auf anderem Weg bekommen
local function clean(s, max)
    s = tostring(s or ''):gsub('[~<>]', '')
    if #s <= max then return s end
    return (s:sub(1, max):gsub('[\xC0-\xFF][\x80-\xBF]*$', '')) .. '...' -- keinen Umlaut zerschneiden
end
local function notify(n)
    if type(n) ~= 'table' then return end
    if not Tablet.open then
        n.silent = true
        if not n.quiet then
            local text = clean(n.text, 180)
            ESX.ShowNotification(('~h~%s~h~%s%s'):format(clean(n.title, 80), text ~= '' and '~n~' or '', text))
            PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
        end
    end
    SendNUIMessage({ type = 'notify', data = n })
end
RegisterNetEvent('matrisv_tablet:notify', notify)

RegisterNetEvent('matrisv_tablet:close', function() Tablet.close() end)

-- Wo ist?: Das Tablet klingelt, auch Leute in der Nähe hören es
RegisterNetEvent('matrisv_tablet:ping', function()
    for _ = 1, 6 do
        PlaySoundFromEntity(-1, 'TIMER_STOP', PlayerPedId(), 'HUD_MINI_GAME_SOUNDSET', true, 0)
        Wait(900)
    end
end)

-- Native Meldung über der Minimap, mit Tablet-Bild. Sieht jeder, auch ohne Tablet.
local PIC = 'matrisv_tablet'
CreateThread(function()
    CreateRuntimeTextureFromImage(CreateRuntimeTxd(PIC), PIC, 'web/assets/tablet.png')
    -- Ein GTA-Textbaustein fasst nur 99 Bytes, deshalb zwei für den Namen und acht für die Erklärung
    AddTextEntry('MATRISV_EVENT', '~h~~a~~a~~h~~n~~a~~a~~a~~a~~a~~a~~a~~a~')
end)

-- Spielertext: GTA-Steuerzeichen und HTML entfernen, dann in n Stücke teilen, ohne Umlaute zu zerschneiden
local function pieces(text, n)
    text = text:gsub('[~<>]', ''):gsub('%s+', ' ')
    local out = {}
    for i = 1, n do
        local stop = math.min(#text, 96)
        while stop > 0 and stop < #text and (text:byte(stop + 1) & 0xC0) == 0x80 do stop = stop - 1 end
        out[i], text = text:sub(1, stop), text:sub(stop + 1)
    end
    if text ~= '' then out[n] = out[n]:gsub('[^%w]*%w*$', '') .. ' ...' end
    return out
end

RegisterNetEvent('matrisv_tablet:event', function(e)
    BeginTextCommandThefeedPost('MATRISV_EVENT')
    for _, s in ipairs(pieces(e.title, 2)) do AddTextComponentSubstringPlayerName(s) end
    for _, s in ipairs(pieces(e.text, 8)) do AddTextComponentSubstringPlayerName(s) end
    EndTextCommandThefeedPostMessagetext(PIC, PIC, false, 0, 'Neues Event', e.when)
    PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', true)
    if e.by ~= GetPlayerServerId(PlayerId()) then
        SendNUIMessage({ type = 'notify', data = { app = 'events', icon = 'confetti', color = '#a82a68', title = 'Neues Event: ' .. e.title, text = e.text, silent = true, param = { sel = e.id } } })
    end
end)

RegisterNetEvent('matrisv_tablet:vehicle', function(net, action, on)
    if not NetworkDoesNetworkIdExist(net) then return end
    local veh = NetworkGetEntityFromNetworkId(net)
    if veh == 0 then return end
    if action == 'lock' then
        SetVehicleDoorsLocked(veh, on and 2 or 1)
        SetVehicleLights(veh, 2) Wait(200) SetVehicleLights(veh, 0)
    elseif action == 'trunk' then
        if on then SetVehicleDoorOpen(veh, 5, false, false) else SetVehicleDoorShut(veh, 5, false) end
    elseif action == 'engine' then
        SetVehicleEngineOn(veh, on, false, true)
    elseif action == 'horn' then
        StartVehicleHorn(veh, 1500, GetHashKey('HELDDOWN'), false)
    end
end)

-- Exports ---------------------------------------------------------------------
-- exports.matrisv_tablet:RegisterApp({ id, name, icon, tint, text, url })
exports('RegisterApp', function(app)
    if type(app) ~= 'table' or type(app.id) ~= 'string' or type(app.url) ~= 'string' then return false end
    Bridge.apps[app.id] = app
    SendNUIMessage({ type = 'registerApp', app = app })
    return true
end)
exports('Notify', notify)
exports('Open', function() Tablet.request() end)
exports('Close', function() Tablet.close() end)
exports('IsOpen', function() return Tablet.open end)
