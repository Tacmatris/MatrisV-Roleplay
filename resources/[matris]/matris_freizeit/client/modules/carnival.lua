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
-- Riesenrad (Rotation über Netzwerkzeit synchron auf allen Clients)
---------------------------------------------------------------------
local function wheelAngle()
    return (GetNetworkTimeAccurate() % (W.rotationTime * 1000)) / (W.rotationTime * 1000) * 360.0
end

local function cabinPos(i, angle)
    local a = math.rad(angle + (i - 1) * (360.0 / W.cabins))
    return W.center + vector3(0.0, math.cos(a) * W.radius, math.sin(a) * W.radius)
end

if W.enabled then
    if W.hideMapProp then
        CreateModelHide(W.center.x, W.center.y, W.center.z, 30.0, W.wheelModel, true)
        CreateModelHide(W.center.x, W.center.y, W.center.z, 30.0, W.cabinModel, true)
    end
    lib.points.new({
        coords = W.center, distance = 220.0,
        onEnter = function()
            wheel = Utils.spawnObject(W.wheelModel, W.center, 0.0)
            for i = 1, W.cabins do cabins[i] = Utils.spawnObject(W.cabinModel, cabinPos(i, 0.0), 0.0) end
        end,
        onExit = function()
            Utils.deleteEntity(wheel) wheel = nil
            for _, c in ipairs(cabins) do Utils.deleteEntity(c) end
            cabins = {}
        end,
        nearby = function()
            if not wheel then return end
            local ang = wheelAngle()
            SetEntityRotation(wheel, -ang, 0.0, 0.0, 2, false)
            for i, c in ipairs(cabins) do
                local p = cabinPos(i, ang)
                SetEntityCoordsNoOffset(c, p.x, p.y, p.z, false, false, false)
            end
        end,
    })
end

local function bottomCabin()
    local ang, best, bestZ = wheelAngle(), 1, math.huge
    for i = 1, W.cabins do
        local z = cabinPos(i, ang).z
        if z < bestZ then best, bestZ = i, z end
    end
    return best
end

local function rideWheel()
    if riding or not wheel then return end
    local method = Utils.choosePayment(W.price)
    if not method then return end
    local ok, err = Utils.call('carn:ride', 'wheel', method)
    if not ok then return err and Utils.notify(err, 'error') end
    riding = true
    local idx = bottomCabin()
    local cabin = cabins[idx]
    AttachEntityToEntity(cache.ped, cabin, 0, 0.0, 0.0, -0.5, 0.0, 0.0, 90.0, false, false, false, false, 2, true)
    Utils.playAnim(cache.ped, 'anim@mp_ferris_wheel', 'idle_a_player_one', 1)
    local camCtl = cameraController(function() return cabin end, W.center + vector3(-45.0, -30.0, 5.0), W.center)
    lib.showTextUI(_L('carn_ride_help'), { position = 'left-center' })
    local endAt = GetGameTimer() + W.rideTime * 1000
    while riding do
        Wait(0)
        camCtl.update()
        if GetGameTimer() > endAt and bottomCabin() == idx then break end
        if not DoesEntityExist(cabin) then break end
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
local function rideCoaster()
    if riding then return end
    local method = Utils.choosePayment(C.price)
    if not method then return end
    local ok, err = Utils.call('carn:ride', 'coaster', method)
    if not ok then return err and Utils.notify(err, 'error') end
    riding = true
    local pts = C.track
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
        onSelect = function() CreateThread(rideWheel) end, canInteract = function() return not riding end } })
end
if C.enabled then
    Target.addSphere(C.boarding, 1.5, { { name = 'fz_coaster', label = _L('carn_coaster', Shared.formatMoney(C.price)), icon = 'train',
        onSelect = function() CreateThread(rideCoaster) end, canInteract = function() return not riding end } })
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    if riding then DetachEntity(cache.ped, true, false) end
    Utils.deleteEntity(wheel)
    for _, c in ipairs(cabins) do Utils.deleteEntity(c) end
end)
