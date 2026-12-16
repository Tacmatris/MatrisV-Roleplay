if not Config.EnableCarnival then return end
-- KIRMES (Client): Riesenrad & Achterbahn mit Kamera-Modi, Buden-Minispiele, Preisstand
local cfg = Config.Carnival
local W, C = cfg.FerrisWheel, cfg.Coaster
local wheel, cabins = nil, {}
local riding = false

---------------------------------------------------------------------
-- Kamera-Modi (Taste C wechselt): 1 Standard, 2 Fahrgast, 3 Totale
---------------------------------------------------------------------
local function cameraController(getAnchor, overviewPos, lookAt)
    local mode, cam = 1, nil
    local function setMode(m)
        if cam then RenderScriptCams(false, true, 300, true, true) DestroyCam(cam, false) cam = nil end
        mode = m
        if m == 2 then
            cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
            AttachCamToEntity(cam, getAnchor(), 0.0, -0.3, 1.4, true)
            SetCamFov(cam, 70.0)
            RenderScriptCams(true, true, 300, true, true)
        elseif m == 3 then
            cam = Utils.createCam(overviewPos, lookAt, 45.0)
        end
    end
    return {
        update = function()
            if IsControlJustPressed(0, 26) then setMode(mode % 3 + 1) end -- C
            if mode == 2 and cam then
                local rot = GetEntityRotation(cache.ped, 2)
                local x = GetDisabledControlNormal(0, 2) * -20.0
                local z = GetDisabledControlNormal(0, 1) * -40.0
                SetCamRot(cam, rot.x + x, 0.0, rot.z + z, 2)
            end
        end,
        stop = function() setMode(1) end,
    }
end

---------------------------------------------------------------------
-- Riesenrad: nutzt das vorhandene Rad am Pier. Der Server gibt den Takt
-- vor (GlobalState.fzWheel): fahren -> anhalten. Ein-/Ausstieg nur im Stillstand.
---------------------------------------------------------------------
local STEP = 360.0 / W.cabins
local wheelState = GlobalState.fzWheel
local moveStart = GetGameTimer()
local mapWheel, ownWheel, wheelOrigRot = false, false, nil
local center, fwd = W.center, vector3(0.0, 1.0, 0.0)
local nextAcquire, acquireTries = 0, 0
local lastDrawnAngle

local function syncMoveStart()
    -- Beim Betreten während einer Fahrt: Fortschritt grob über die Uhrzeit schätzen
    if wheelState and wheelState.phase == 'move' and wheelState.t then
        moveStart = GetGameTimer() - math.max(0, GetCloudTimeAsInt() - wheelState.t) * 1000
    end
end
syncMoveStart()

AddStateBagChangeHandler('fzWheel', 'global', function(_, _, value)
    wheelState = value
    moveStart = GetGameTimer()
end)

local function wheelStopped() return wheelState ~= nil and wheelState.phase == 'stop' end

local function wheelAngle()
    if not wheelState then return 0.0 end
    local base = wheelState.total * STEP
    if wheelState.phase ~= 'move' then return base end
    local p = Shared.clamp((GetGameTimer() - moveStart) / (W.moveTime * 1000), 0.0, 1.0)
    local eased = p < 0.5 and 2 * p * p or 1 - ((-2 * p + 2) ^ 2) / 2 -- sanft anfahren/abbremsen
    return base + eased * W.stepsPerMove * STEP
end

local function cabinPos(i, angle)
    local a = math.rad((W.cabinAngleOffset or 0.0) + angle + (i - 1) * STEP)
    return center + fwd * (math.cos(a) * W.radius) + vector3(0.0, 0.0, math.sin(a) * W.radius)
end

local function setFrame(heading)
    local h = math.rad(heading)
    fwd = vector3(-math.sin(h), math.cos(h), 0.0)
end

--- Vorhandenes Kartenrad suchen (Kartenobjekte werden lokal gedreht, nichts wird ersetzt)
local function acquireWheel()
    if W.useMapWheel then
        local obj = GetClosestObjectOfType(W.center.x, W.center.y, W.center.z, 30.0, W.wheelModel, false, false, false)
        if obj ~= 0 and not (ownWheel and obj == wheel) then
            wheel, mapWheel, ownWheel = obj, true, false
            wheelOrigRot = wheelOrigRot or GetEntityRotation(obj, 2)
            center = GetEntityCoords(obj)
            setFrame(wheelOrigRot.z)
            return true
        end
        acquireTries = acquireTries + 1
        if acquireTries < 5 then return false end
    end
    -- Ersatz, falls auf dem Server kein Kartenrad existiert
    CreateModelHide(W.center.x, W.center.y, W.center.z, 30.0, W.wheelModel, true)
    wheel = Utils.spawnObject(W.wheelModel, W.center, W.heading or 0.0)
    wheelOrigRot = GetEntityRotation(wheel, 2)
    center, ownWheel, mapWheel = W.center, true, false
    setFrame(W.heading or 0.0)
    return true
end

local function drawWheel(force)
    local ang = wheelAngle()
    if not force and ang == lastDrawnAngle then return end -- steht still: nichts zu tun
    lastDrawnAngle = ang
    SetEntityRotation(wheel, wheelOrigRot.x + (W.rotationSign or 1) * ang, wheelOrigRot.y, wheelOrigRot.z, 2, false)
    for i, c in ipairs(cabins) do
        local p = cabinPos(i, ang)
        SetEntityCoordsNoOffset(c, p.x, p.y, p.z, false, false, false)
    end
end

local function releaseWheel()
    if mapWheel and wheel and DoesEntityExist(wheel) and wheelOrigRot then
        SetEntityRotation(wheel, wheelOrigRot.x, wheelOrigRot.y, wheelOrigRot.z, 2, false)
    elseif ownWheel then
        Utils.deleteEntity(wheel)
    end
    for _, c in ipairs(cabins) do Utils.deleteEntity(c) end
    wheel, cabins, mapWheel, ownWheel, lastDrawnAngle = nil, {}, false, false, nil
end

if W.enabled then
    -- Statische Kartengondeln ausblenden; bewegliche Gondeln desselben Modells werden lokal gesetzt
    CreateModelHide(W.center.x, W.center.y, W.center.z, 30.0, W.cabinModel, true)
    lib.points.new({
        coords = W.center, distance = 220.0,
        onExit = releaseWheel,
        nearby = function()
            if not wheel or not DoesEntityExist(wheel) then
                -- Kartenobjekte können beim Streaming neu erzeugt werden -> neu suchen (max. 1x/s)
                if GetGameTimer() < nextAcquire then return end
                nextAcquire = GetGameTimer() + 1000
                wheel = nil
                if not acquireWheel() then return end
                if #cabins == 0 then
                    for i = 1, W.cabins do cabins[i] = Utils.spawnObject(W.cabinModel, cabinPos(i, 0.0), 0.0, { noCollision = true }) end
                end
                drawWheel(true)
                return
            end
            drawWheel(false)
        end,
    })
end

local function rideWheel()
    if riding or not wheel then return end
    if not wheelStopped() then return Utils.notify(_L('carn_wheel_moving'), 'error') end
    local method = Utils.choosePayment(W.price)
    if not method then return end
    local ok, idx, startTotal = Utils.call('carn:ride', 'wheel', method)
    if not ok then return idx and Utils.notify(idx, 'error') end
    local cabin = cabins[idx]
    if not cabin or not DoesEntityExist(cabin) then
        Utils.emit('carn:rideEnd')
        return
    end
    riding = true
    DoScreenFadeOut(300) Wait(300)
    AttachEntityToEntity(cache.ped, cabin, 0, 0.0, 0.0, -0.5, 0.0, 0.0, 90.0, false, false, false, false, 2, true)
    Utils.playAnim(cache.ped, 'anim@mp_ferris_wheel', 'idle_a_player_one', 1)
    DoScreenFadeIn(300)
    local camCtl = cameraController(function() return cabin end, center + fwd * -45.0 + vector3(-30.0, 0.0, 5.0), center)
    lib.showTextUI(_L('carn_wheel_help'), { position = 'left-center' })
    local target = startTotal + W.cabins * (W.revolutions or 1)
    local exitHint = false
    while riding do
        Wait(0)
        camCtl.update()
        DisableControlAction(0, 23, true) -- F (Aussteigen) gesperrt
        -- Aussteigen nur, wenn das Rad hält und die eigene Gondel unten an der Plattform steht
        local atBottom = wheelStopped() and Shared.wheelBottomCabin(wheelState.total) == idx
        if atBottom and wheelState.total ~= startTotal then
            if wheelState.total >= target then
                Utils.notify(_L('carn_wheel_exit'), 'inform')
                break
            end
            if not exitHint then
                exitHint = true
                lib.showTextUI(_L('carn_wheel_can_exit'), { position = 'left-center' })
            end
            if IsControlJustPressed(0, 38) then break end -- E: freiwillig aussteigen
        elseif exitHint then
            exitHint = false
            lib.showTextUI(_L('carn_wheel_help'), { position = 'left-center' })
        end
        if not DoesEntityExist(cabin) then
            cabin = cabins[idx]
            if not cabin or not DoesEntityExist(cabin) then break end
            AttachEntityToEntity(cache.ped, cabin, 0, 0.0, 0.0, -0.5, 0.0, 0.0, 90.0, false, false, false, false, 2, true)
        end
    end
    camCtl.stop()
    lib.hideTextUI()
    DetachEntity(cache.ped, true, false)
    ClearPedTasks(cache.ped)
    Utils.fadeTeleport(vector3(W.exit.x, W.exit.y, W.exit.z - 1.0), W.exit.w)
    Utils.emit('carn:rideEnd')
    riding = false
end

---------------------------------------------------------------------
-- Achterbahn (Catmull-Rom-Strecke, Geschwindigkeit nach Höhe)
---------------------------------------------------------------------
--- Aufgenommene Strecke (GlobalState) hat Vorrang vor der Config-Strecke
local function coasterTrack()
    local rec = GlobalState.fzCoasterTrack
    if type(rec) == 'table' and #rec >= 4 then
        local pts = {}
        for i, p in ipairs(rec) do pts[i] = vector3(p[1], p[2], p[3]) end
        return pts
    end
    return C.track
end

-- Strecke aufnehmen (Admin, im Noclip die Schiene abfliegen)
local recording
Utils.on('client:coasterRecord', function(action)
    if action == 'start' then
        if recording then return end
        recording = {}
        lib.showTextUI(_L('coaster_recording', 0), { position = 'left-center', icon = 'route' })
        CreateThread(function()
            local last
            while recording do
                local pos = GetEntityCoords(cache.ped) + vector3(0.0, 0.0, C.recordOffsetZ or -0.95)
                if not last or #(pos - last) >= (C.recordSpacing or 2.5) then
                    last = pos
                    recording[#recording + 1] = { pos.x, pos.y, pos.z }
                    lib.showTextUI(_L('coaster_recording', #recording), { position = 'left-center', icon = 'route' })
                end
                for i = 2, #recording do
                    local a, b = recording[i - 1], recording[i]
                    DrawLine(a[1], a[2], a[3], b[1], b[2], b[3], 255, 200, 0, 255)
                end
                Wait(0)
            end
            lib.hideTextUI()
        end)
    elseif action == 'stopp' and recording then
        local pts = recording
        recording = nil
        if #pts < 4 then return Utils.notify(_L('coaster_track_short'), 'error') end
        Utils.emit('coaster:saveTrack', pts)
    elseif action == 'abbrechen' then
        recording = nil
    end
end)

local function rideCoaster()
    if riding then return end
    local method = Utils.choosePayment(C.price)
    if not method then return end
    local ok, err = Utils.call('carn:ride', 'coaster', method)
    if not ok then return err and Utils.notify(err, 'error') end
    riding = true
    local pts = coasterTrack()
    local n = #pts
    local maxZ = -math.huge
    for _, p in ipairs(pts) do maxZ = math.max(maxZ, p.z) end
    local cart = Utils.spawnObject(C.cartModel, pts[1], 0.0, { noCollision = true })
    AttachEntityToEntity(cache.ped, cart, 0, 0.0, 0.0, 0.6, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
    Utils.playAnim(cache.ped, 'safe@trevor@ig_8', 'ig_8_huff_gas_player', 1)
    local camCtl = cameraController(function() return cart end, pts[1] + vector3(40.0, 40.0, 25.0), pts[math.floor(n / 2)])
    lib.showTextUI(_L('carn_ride_help'), { position = 'left-center' })
    local function P(i) return pts[((i - 1) % n) + 1] end
    local seg, t, prev = 1, 0.0, pts[1]
    while riding and seg <= n do
        Wait(0)
        camCtl.update()
        local pos = Shared.catmull(P(seg - 1), P(seg), P(seg + 1), P(seg + 2), t)
        local speed = Shared.clamp(math.sqrt(C.speed.min ^ 2 + 2.0 * 9.81 * math.max(0.0, maxZ - pos.z)), C.speed.min, C.speed.max)
        local segLen = math.max(#(P(seg + 1) - P(seg)), 0.1)
        t = t + (speed * GetFrameTime()) / segLen
        if t >= 1.0 then t, seg = t - 1.0, seg + 1 end
        local dir = pos - prev
        if #dir > 0.001 then
            local heading = math.deg(math.atan(-dir.x, dir.y))
            local pitch = math.deg(math.atan(dir.z, #vector2(dir.x, dir.y)))
            SetEntityCoordsNoOffset(cart, pos.x, pos.y, pos.z, false, false, false)
            SetEntityRotation(cart, pitch, 0.0, heading, 2, false)
        end
        prev = pos
    end
    camCtl.stop()
    lib.hideTextUI()
    DetachEntity(cache.ped, true, false)
    ClearPedTasks(cache.ped)
    Utils.deleteEntity(cart)
    Utils.fadeTeleport(vector3(C.exit.x, C.exit.y, C.exit.z - 1.0), C.exit.w)
    Utils.emit('carn:rideEnd')
    riding = false
end

---------------------------------------------------------------------
-- Buden
---------------------------------------------------------------------
local function playBooth(b)
    local ok, token = Utils.call('carn:play', b.id, cfg.PayMethod)
    if not ok then return token and Utils.notify(token, 'error') end
    local successes = 0
    if b.id == 'hammer' then
        Utils.notify(_L('carn_hammer_help'), 'inform')
        local hammer = Utils.attachProp(cache.ped, `prop_tool_sledgeham`, 28422, vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0))
        for _, diff in ipairs({ 'easy', 'medium', 'medium', 'hard' }) do
            if not lib.skillCheck(diff) then break end
            successes = successes + 1
        end
        Utils.playAnim(cache.ped, 'melee@large_wpn@streamed_core', 'ground_attack_on_spot', 0, 1500)
        Wait(1600)
        Utils.deleteEntity(hammer)
    elseif b.id == 'cans' then
        local base = Shared.offset(b.coords.xyz, b.coords.w, 0.0, 2.5, 0.9)
        local cans = {}
        local layout = { { -0.12, 0 }, { 0.0, 0 }, { 0.12, 0 }, { -0.06, 1 }, { 0.06, 1 }, { 0.0, 2 } }
        for i, l in ipairs(layout) do
            cans[i] = Utils.spawnObject(b.model, Shared.offset(base, b.coords.w, l[1], 0.0, l[2] * 0.13), b.coords.w, { freeze = false })
        end
        for throw = 1, 3 do
            Utils.playAnim(cache.ped, 'melee@unarmed@streamed_variations', 'plyr_takedown_front_slap', 0, 900)
            if lib.skillCheck({ 'medium' }) then
                successes = successes + 1
                for i = (throw - 1) * 2 + 1, math.min(#cans, throw * 2) do
                    ApplyForceToEntity(cans[i], 1, 0.0, 3.0, 0.5, 0.0, 0.0, 0.0, 0, true, true, true, false, true)
                end
            end
            Wait(600)
        end
        Wait(1200)
        for _, c in ipairs(cans) do Utils.deleteEntity(c) end
    else
        lib.progressBar({ duration = 3000, label = _L('carn_ducks_fishing'), disable = { move = true, combat = true },
            anim = { dict = 'amb@prop_human_bum_bin@idle_b', clip = 'idle_d' } })
    end
    local res, tickets, info = Utils.call('carn:result', token, successes)
    if not res then return end
    local detail = b.id == 'hammer' and _L('carn_hammer_score', info) or b.id == 'cans' and _L('carn_cans_hits', info) or ''
    Utils.notify(('%s %s'):format(detail, tickets > 0 and _L('carn_tickets_won', tickets) or _L('carn_no_tickets')), tickets > 0 and 'success' or 'inform')
end

for _, b in ipairs(cfg.Booths) do
    Utils.pedPoint(b.coords, cfg.PedModel, {
        { name = 'fz_carn_' .. b.id, label = _L('carn_play', b.label, Shared.formatMoney(b.price)), icon = 'ticket', onSelect = function() CreateThread(function() playBooth(b) end) end },
    }, 'WORLD_HUMAN_CLIPBOARD')
end

Utils.pedPoint(cfg.PrizeBooth, cfg.PedModel, {
    { name = 'fz_carn_prizes', label = _L('carn_prizes'), icon = 'gift', onSelect = function()
        local opts = {}
        for i, p in ipairs(cfg.Prizes) do
            opts[i] = { title = p.label, description = _L('carn_costs_tickets', p.tickets), icon = 'gift', onSelect = function()
                local ok, label = Utils.call('carn:prize', i)
                if ok then Utils.notify(_L('carn_prize_got', label), 'success') elseif label then Utils.notify(label, 'error') end
            end }
        end
        lib.registerContext({ id = 'fz_carn_prizes', title = _L('carn_prizes'), options = opts })
        lib.showContext('fz_carn_prizes')
    end },
}, 'WORLD_HUMAN_STAND_IMPATIENT', { sprite = 266, color = 27, label = _L('carn_title') })

if W.enabled then
    Target.addSphere(W.boarding, 1.5, { { name = 'fz_wheel', label = _L('carn_wheel', Shared.formatMoney(W.price)), icon = 'dharmachakra',
        onSelect = function() CreateThread(rideWheel) end, canInteract = function() return not riding and wheelStopped() end } })
end
if C.enabled then
    Target.addSphere(C.boarding, 1.5, { { name = 'fz_coaster', label = _L('carn_coaster', Shared.formatMoney(C.price)), icon = 'train',
        onSelect = function() CreateThread(rideCoaster) end, canInteract = function() return not riding end } })
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    if riding then DetachEntity(cache.ped, true, false) end
    releaseWheel()
end)
