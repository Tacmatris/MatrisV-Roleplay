-- Drehleiter: Wer an der Steuerung steht, bewegt den Korb. Die Leiter selbst zeichnet jeder Client zwischen Drehkranz und Korb.
Ladder = {}
local cfg = Config.Ladder
local ladders = {}      -- [netId des Fahrzeugs] = { basket, operator, riders }
local ride              -- { truck, basket, seat, operator, entity, vehicle, data, yaw, pitch, reach }

Stream.on('ladder', {
    enter = function(id, d) ladders[id] = d end,
    update = function(id, d) ladders[id] = d end,
    leave = function(id) ladders[id] = nil end,
})

-- Korb, in dem dieser Spieler steht
function Ladder.basket() return ride and ride.entity end

local function ladderData(vehicle)
    local data = Water.config(vehicle)
    return data and data.ladder
end

local function basketIndex()
    for i, name in ipairs(cfg.basket) do if IsModelInCdimage(joaat(name)) then return i end end
end

local function net(entity) return NetworkGetNetworkIdFromEntity(entity) end

local function option(name, label, icon, check, run)
    return {
        name = 'ms_firejob:' .. name, label = label, icon = 'fa-solid fa-' .. icon, distance = 5.0,
        canInteract = function(entity) return Bridge.isFire() and not cache.vehicle and not ride and ladderData(entity) ~= nil and check(ladders[net(entity)]) end,
        onSelect = function(data) run(net(data.entity)) end,
    }
end

local models = {}
for model, data in pairs(Config.Vehicles) do if data.ladder then models[#models + 1] = model end end
if #models > 0 then
    exports.ox_target:addModel(models, {
        option('ladder:deploy', 'Drehleiter klarmachen', 'up-right-and-down-left-from-center', function(l) return l == nil end, function(id)
            local index = basketIndex()
            if not index then return FW.notify('error', 'Kein Korb-Modell gefunden. Siehe Config.Ladder.basket.') end
            FW.request('ladder', 'deploy', id, index)
        end),
        option('ladder:enter', 'In den Korb steigen', 'elevator', function(l) return l ~= nil end, function(id) FW.request('ladder', 'enter', id) end),
        option('ladder:retract', 'Leiter einfahren', 'down-left-and-up-right-to-center', function(l) return l ~= nil and l.riders == 0 end, function(id)
            FW.request('ladder', 'retract', id)
        end),
    })
end

-- ---------------------------------------------------------------------------
-- Korb bewegen
-- ---------------------------------------------------------------------------
local function offsetOf(r)
    local yaw, pitch, turret = math.rad(r.yaw), math.rad(r.pitch), r.data.turret
    local flat = math.cos(pitch) * r.reach
    return turret + vec3(-math.sin(yaw) * flat, math.cos(yaw) * flat, math.sin(pitch) * r.reach)
end

-- Aus der Lage des Korbs zurückrechnen, damit auch der nächste an der Steuerung nahtlos weitermacht
local function readPose(r)
    local at = GetEntityCoords(r.entity)
    local o = GetOffsetFromEntityGivenWorldCoords(r.vehicle, at.x, at.y, at.z) - r.data.turret
    r.reach = Util.clamp(#o, r.data.min, r.data.max)
    r.yaw = math.deg(math.atan(-o.x, o.y))
    r.pitch = Util.clamp(math.deg(math.asin(Util.clamp(o.z / math.max(#o, 0.1), -1.0, 1.0))), r.data.minPitch, r.data.maxPitch)
end

local function blocked(r, from, to)
    local gap = #(to - from)
    if gap < 0.001 then return false end
    local reach = from + (to - from) / gap * (gap + 1.0)
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z + 0.5, reach.x, reach.y, reach.z + 0.5, 1, r.entity, 4)
    local _, hit = GetShapeTestResult(handle)
    return hit == true or hit == 1
end

local function operate(r, dt)
    local turn = (IsDisabledControlPressed(0, 34) and 1 or 0) - (IsDisabledControlPressed(0, 35) and 1 or 0)
    local lift = (IsDisabledControlPressed(0, 32) and 1 or 0) - (IsDisabledControlPressed(0, 33) and 1 or 0)
    local extend = (IsDisabledControlPressed(0, 172) and 1 or 0) - (IsDisabledControlPressed(0, 173) and 1 or 0)
    if turn == 0 and lift == 0 and extend == 0 then return false end
    if not NetworkHasControlOfEntity(r.entity) then
        NetworkRequestControlOfEntity(r.entity)
        return false
    end
    local yaw, pitch, reach = r.yaw, r.pitch, r.reach
    -- je weiter ausgefahren, desto langsamer dreht sie, sonst wird der Korb zu schnell
    local slow = Util.clamp(12.0 / r.reach, 0.35, 1.0)
    r.yaw = r.yaw + turn * cfg.turnSpeed * slow * dt
    r.pitch = Util.clamp(r.pitch + lift * cfg.pitchSpeed * slow * dt, r.data.minPitch, r.data.maxPitch)
    r.reach = Util.clamp(r.reach + extend * cfg.extendSpeed * dt, r.data.min, r.data.max)
    local o = offsetOf(r)
    local to = GetOffsetFromEntityInWorldCoords(r.vehicle, o.x, o.y, o.z)
    if blocked(r, GetEntityCoords(r.entity), to) then
        r.yaw, r.pitch, r.reach = yaw, pitch, reach
        return false
    end
    SetEntityCoordsNoOffset(r.entity, to.x, to.y, to.z, false, false, false)
    SetEntityHeading(r.entity, (GetEntityHeading(r.vehicle) + r.yaw) % 360.0)
    return true
end

local function attach(r)
    local min = GetModelDimensions(GetEntityModel(r.entity))
    r.turned = (GetGameplayCamRot(2).z - GetEntityHeading(r.entity)) % 360.0
    AttachEntityToEntity(cache.ped, r.entity, 0, (r.seat - (cfg.seats + 1) / 2) * 0.5, 0.0, min.z + 1.08, 0.0, 0.0, r.turned, false, false, false, true, 2, true)
end

-- Stelle zum Aussteigen: Boden oder Dach direkt unter oder neben dem Korb
local function exitSpot(r)
    local h = GetEntityHeading(r.entity)
    for _, angle in ipairs({ 0.0, 180.0, 90.0, 270.0 }) do
        local a = math.rad(h + angle)
        local at = GetEntityCoords(r.entity) + vec3(-math.sin(a) * 1.9, math.cos(a) * 1.9, 0.6)
        local handle = StartExpensiveSynchronousShapeTestLosProbe(at.x, at.y, at.z, at.x, at.y, at.z - 4.0, 1, cache.ped, 4)
        local _, hit, ground = GetShapeTestResult(handle)
        if hit == true or hit == 1 then return ground end
    end
end

local function hintText(r)
    local lines = { ('**Korb** %.0f m, %.0f°'):format(r.reach, r.pitch) }
    if r.operator then lines[#lines + 1] = '[W/S] Heben und senken, [A/D] Drehen  \n[Pfeil hoch/runter] Aus- und einfahren' end
    lines[#lines + 1] = Water.held() and '[H] Wenderohr verlassen' or '[H] Wenderohr besetzen'
    if Missions.near(r.entity) then lines[#lines + 1] = '**[E] Person in den Korb nehmen**' end
    lines[#lines + 1] = '[F] Aussteigen'
    return table.concat(lines, '  \n')
end

local BLOCKED = { 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 36, 37, 38, 44, 45, 74, 75, 140, 141, 142, 172, 173, 257, 263 }

local function run(r)
    attach(r)
    readPose(r)
    local nextHint, wasMoving = 0, false
    while ride == r do
        Wait(0)
        if not DoesEntityExist(r.entity) or not DoesEntityExist(r.vehicle) then break end
        for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
        if r.operator then
            local moving = operate(r, GetFrameTime())
            if moving ~= wasMoving then
                wasMoving = moving
                Hud.loop('motor', moving and 0.35 or 0.0)
            end
        end
        -- mit der Kamera drehen
        local want = (GetGameplayCamRot(2).z - GetEntityHeading(r.entity)) % 360.0
        if math.abs((want - r.turned + 180.0) % 360.0 - 180.0) > 12.0 or not IsEntityAttachedToEntity(cache.ped, r.entity) then attach(r) end

        if IsDisabledControlJustPressed(0, 74) then FW.request('ladder', 'monitor', Water.held() == nil) end
        if IsDisabledControlJustPressed(0, 38) then
            local mission, object = Missions.near(r.entity)
            if mission then FW.request('mission', 'basket', mission, object) end
        end
        if IsEntityDead(cache.ped) then FW.request('ladder', 'leave') Wait(500) end
        if IsDisabledControlJustPressed(0, 23) then
            local spot = exitSpot(r)
            if spot then
                r.exit = spot
                FW.request('ladder', 'leave')
                Wait(300)
            else
                FW.notify('error', 'Hier geht es zu tief runter. Fahr erst an den Boden oder an ein Dach.')
            end
        end
        if GetGameTimer() > nextHint then
            nextHint = GetGameTimer() + 300
            FW.hint('ladder', hintText(r))
        end
    end
    Hud.loop('motor', 0.0)
    FW.hint('ladder', nil)
    if ride == r then ride = nil end
    if IsEntityAttached(cache.ped) then DetachEntity(cache.ped, true, false) end
    if r.exit then SetEntityCoords(cache.ped, r.exit.x, r.exit.y, r.exit.z, false, false, false, false) end
end

RegisterNetEvent('ms_firejob:ladder:in', function(data)
    CreateThread(function()
        local basket, vehicle = FW.netEntity(data.basket, 5000), FW.netEntity(data.truck, 5000)
        if not basket or not vehicle then return FW.request('ladder', 'leave') end
        ride = { truck = data.truck, basket = data.basket, seat = data.seat, operator = data.operator, entity = basket, vehicle = vehicle, data = ladderData(vehicle) }
        if ride.operator then FW.control(basket) end
        if ride then run(ride) end
    end)
end)

RegisterNetEvent('ms_firejob:ladder:out', function() ride = nil end)

RegisterNetEvent('ms_firejob:ladder:operator', function()
    if not ride then return end
    ride.operator = true
    readPose(ride)
    FW.control(ride.entity)
    FW.notify('inform', 'Du hast jetzt die Steuerung.')
end)

-- ---------------------------------------------------------------------------
-- Leiter zeichnen
-- ---------------------------------------------------------------------------
local function quad(a, b, up, r, g, bl)
    local c, d = a + up, b + up
    DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, d.x, d.y, d.z, r, g, bl, 255)
    DrawPoly(a.x, a.y, a.z, d.x, d.y, d.z, c.x, c.y, c.z, r, g, bl, 255)
    DrawPoly(b.x, b.y, b.z, a.x, a.y, a.z, d.x, d.y, d.z, r, g, bl, 255)
    DrawPoly(d.x, d.y, d.z, a.x, a.y, a.z, c.x, c.y, c.z, r, g, bl, 255)
end

local function drawBoom(from, to)
    local dir = to - from
    local length = #dir
    if length < 1.0 then return end
    dir = dir / length
    local side = vec3(dir.y, -dir.x, 0.0)
    side = #side > 0.01 and side / #side * 0.32 or vec3(0.32, 0.0, 0.0)
    local up = vec3(0.0, 0.0, 0.14)
    quad(from + side, to + side, up, 190, 190, 195)
    quad(from - side, to - side, up, 190, 190, 195)
    for i = 0, math.floor(length / 0.5) do
        local a = from + dir * (i * 0.5) + up * 0.5
        DrawLine(a.x + side.x, a.y + side.y, a.z, a.x - side.x, a.y - side.y, a.z, 150, 150, 155, 255)
    end
end

CreateThread(function()
    local visible, refresh = {}, 0
    while true do
        if not next(ladders) then
            visible = {}
            Wait(1000)
        else
            if GetGameTimer() > refresh then
                refresh, visible = GetGameTimer() + 1000, {}
                for id, l in pairs(ladders) do
                    local vehicle, basket = FW.netEntity(id), FW.netEntity(l.basket)
                    local data = vehicle and ladderData(vehicle)
                    if basket and data and data.boom then visible[#visible + 1] = { vehicle, basket, data.turret } end
                end
            end
            for _, v in ipairs(visible) do
                if DoesEntityExist(v[1]) and DoesEntityExist(v[2]) then drawBoom(GetOffsetFromEntityInWorldCoords(v[1], v[3].x, v[3].y, v[3].z), GetEntityCoords(v[2])) end
            end
            Wait(#visible > 0 and 0 or 500)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE and ride then DetachEntity(cache.ped, true, false) end
end)
