--[[ Kameras: Überwachung, Drohne, Fotomodus. Die Oberfläche zeigt das Spielbild als WebGL-Textur,
     hier wird nur eingestellt, von wo aus das Spiel gezeichnet wird. Dazu das Hochladen der Fotos. ]]
Cam = {}
local cam, view
local DRONE_RANGE = 300.0

local function stop()
    if not cam then return end
    RenderScriptCams(false, false, 0, true, false)
    DestroyCam(cam, false)
    cam, view = nil, nil
    ClearFocus()
    ClearTimecycleModifier()
end
Cam.stop = stop

local function apply()
    if not cam then return end
    if view.photo then
        -- Am Kopf der Spielfigur. Im Selfie-Modus eine Armlänge davor, mit Blick zurück.
        local ped = PlayerPedId()
        local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
        local yaw = math.rad(view.rz)
        local gap = view.selfie and -0.85 or 0.45
        view.x, view.y, view.z = head.x - math.sin(yaw) * gap, head.y + math.cos(yaw) * gap, head.z + 0.05
    end
    SetCamCoord(cam, view.x, view.y, view.z)
    SetCamRot(cam, view.rx, 0.0, view.rz, 2)
    SetCamFov(cam, view.fov)
end

local function run()
    local mine = cam
    CreateThread(function()
        while cam == mine and Tablet.open do
            HideHudAndRadarThisFrame()
            local v = view
            if v.drone and v.move then
                local dt, yaw = GetFrameTime() * 14.0, math.rad(v.rz)
                local x = v.x + (-math.sin(yaw) * v.move.f + math.cos(yaw) * v.move.r) * dt
                local y = v.y + (math.cos(yaw) * v.move.f + math.sin(yaw) * v.move.r) * dt
                local z = v.z + v.move.u * dt
                if #(vector3(x, y, z) - v.home) < DRONE_RANGE then
                    local ok, ground = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
                    if not ok or z > ground + 1.5 then v.x, v.y, v.z = x, y, z end
                end
                SetFocusPosAndVel(v.x, v.y, v.z, 0.0, 0.0, 0.0)
            end
            apply()
            Wait(0)
        end
        if cam == mine then stop() end
    end)
end

local function num(v, d) return (tonumber(v) or d) + 0.0 end

-- p: { x, y, z, rx, rz, fov } oder { photo = true, selfie } oder { drone = true }
function Cam.start(p)
    stop()
    if not Tablet.open or IsPauseMenuActive() then return end
    local ped = PlayerPedId()
    if p.photo then
        view = { photo = true, selfie = p.selfie == true, rx = 0.0, rz = GetEntityHeading(ped) + (p.selfie and 180.0 or 0.0), fov = 50.0 }
    elseif p.drone then
        local c = GetEntityCoords(ped)
        view = { drone = true, home = c, x = c.x, y = c.y, z = c.z + 25.0, rx = -25.0, rz = GetEntityHeading(ped), fov = 60.0 }
    else
        view = { x = num(p.x, 0), y = num(p.y, 0), z = num(p.z, 0), rx = num(p.rx, -20), rz = num(p.rz, 0), fov = num(p.fov, 60) }
    end
    view.rx0, view.rz0 = view.rx, view.rz
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    apply()
    if not view.photo then
        SetFocusPosAndVel(view.x, view.y, view.z, 0.0, 0.0, 0.0)
        SetTimecycleModifier('scanline_cam_cheap')
        SetTimecycleModifierStrength(0.6)
    end
    RenderScriptCams(true, false, 0, true, false)
    run()
end

-- Ziehen dreht, Zoom ändert den Bildwinkel. Feste Kameras schwenken nur in ihrem Bereich.
function Cam.turn(p)
    if not view then return end
    view.rz = view.rz - num(p.dx, 0)
    view.rx = math.max(-85.0, math.min(60.0, view.rx - num(p.dy, 0)))
    if not view.photo and not view.drone then
        view.rz = math.max(view.rz0 - 70.0, math.min(view.rz0 + 70.0, view.rz))
        view.rx = math.max(view.rx0 - 35.0, math.min(view.rx0 + 35.0, view.rx))
    end
    if p.zoom then view.fov = math.max(12.0, math.min(75.0, 60.0 / math.max(0.8, num(p.zoom, 1)))) end
end

function Cam.move(p)
    if not view or not view.drone then return end
    local m = { f = math.max(-1.0, math.min(1.0, num(p.f, 0))), r = math.max(-1.0, math.min(1.0, num(p.r, 0))), u = math.max(-1.0, math.min(1.0, num(p.u, 0))) }
    view.move = (m.f ~= 0 or m.r ~= 0 or m.u ~= 0) and m or nil
end

-- Fotos hochladen. "Latent" schickt das Bild in kleinen Stücken, das Spiel stockt dabei nicht.
local waiting, token = {}, 0
RegisterNUICallback('image', function(body, cb)
    if type(body.data) ~= 'string' then return cb({ ok = false, message = 'Das Foto ist leer.' }) end
    token = token + 1
    local id = token
    waiting[id] = cb
    TriggerLatentServerEvent('matrisv_tablet:image', 250000, id, body.data)
    SetTimeout(20000, function()
        if waiting[id] then waiting[id] = nil cb({ ok = false, message = 'Das Hochladen hat zu lange gedauert.' }) end
    end)
end)
RegisterNetEvent('matrisv_tablet:image', function(id, image)
    local cb = waiting[id]
    waiting[id] = nil
    if cb then cb(image and { ok = true, id = image } or { ok = false, message = 'Das Foto ließ sich nicht speichern.' }) end
end)

-- Hilfe beim Eintragen eigener Kameras in die config.lua: hinstellen, umsehen, Befehl eingeben
RegisterCommand('tabletkamera', function()
    local c, r = GetGameplayCamCoord(), GetGameplayCamRot(2)
    print(("{ name = 'Name', group = 'Geschäfte', info = 'Raum', x = %.2f, y = %.2f, z = %.2f, rx = %.1f, rz = %.1f },"):format(c.x, c.y, c.z, r.x, r.z))
    ESX.ShowNotification('Die Kamerazeile steht jetzt in der F8-Konsole.')
end, false)

AddEventHandler('onResourceStop', function(name) if name == GetCurrentResourceName() then stop() end end)
