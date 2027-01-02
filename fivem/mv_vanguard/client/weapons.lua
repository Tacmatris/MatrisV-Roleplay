local BULLET = joaat(Config.BulletWeapon)
local ready = {}
local leftHand, chargeStart, beamEnd, beamTick, targets, lastScan, seed = false, nil, nil, 0, {}, 0, 0

local function use(key, cost, cooldown)
    local now = GetGameTimer()
    if (ready[key] or 0) > now then return false end
    if Suit.energy < cost then
        ready[key] = now + 400
        ui('sound', { name = 'empty', volume = 0.6 })
        return false
    end
    Suit.energy = Suit.energy - cost
    ready[key] = now + cooldown
    return true
end

local function shoot(ped, from, to, damage)
    if not HasWeaponAssetLoaded(BULLET) then return RequestWeaponAsset(BULLET, 31, 0) end
    -- ein Stück hinter den Zielpunkt, damit die Kugel sicher trifft
    local e = to + unit(to - from) * 0.5
    ShootSingleBulletBetweenCoords(from.x, from.y, from.z, e.x, e.y, e.z, damage, true, BULLET, ped, false, true, 2000.0)
end

local function aimPose(ped)
    if Suit.fly == 2 then return end
    RequestAnimDict('guard_reactions')
    if HasAnimDictLoaded('guard_reactions') then
        TaskPlayAnim(ped, 'guard_reactions', '1hand_aiming_cycle', 8.0, -4.0, 500, 48, 0.0, false, false, false)
    end
end

local function faceAim(ped)
    if Suit.fly == 0 then SetEntityHeading(ped, GetGameplayCamRot(2).z) end
end

local function firePulse(ped, w)
    if not held(24) or not use('pulse', w.cost, w.cooldown) then return end
    faceAim(ped)
    aimPose(ped)
    leftHand = Suit.fly > 0 and not leftHand
    local from = bonePos(ped, leftHand and BONE.handL or BONE.handR)
    local to, entity = aimPoint(ped, w.range)
    shoot(ped, from, to, w.damage)
    fx('pulse', from, to)
    if entity ~= 0 and IsEntityAVehicle(entity) then
        NetworkRequestControlOfEntity(entity)
        local f = unit(to - from) * w.force
        ApplyForceToEntityCenterOfMass(entity, 1, f.x, f.y, f.z + 2.0, false, false, true, false)
    end
end

local function stopBeam()
    chargeStart = nil
    if beamEnd then
        beamEnd = nil
        Suit.beam = false
        ui('loop', { name = 'beam', on = false })
    end
end

local function fireBeam(ped, w)
    local now = GetGameTimer()
    if not held(24) then return stopBeam() end
    if beamEnd then
        if now > beamEnd then
            ready.beam = now + w.cooldown
            return stopBeam()
        end
        faceAim(ped)
        if now >= beamTick then
            beamTick = now + 110
            local from = bonePos(ped, BONE.chest) + GetEntityForwardVector(ped) * 0.25
            local to = aimPoint(ped, w.range)
            shoot(ped, from, to, w.damage)
            fx('beam', from, to)
        end
        return
    end
    if not chargeStart then
        if use('beam', w.cost, w.charge) then
            chargeStart = now
            ui('sound', { name = 'charge', volume = 0.8 })
        end
    elseif now - chargeStart >= w.charge then
        beamEnd, beamTick, Suit.beam = now + w.duration, 0, true
        ShakeGameplayCam('DRONE_BOOST_SHAKE', 0.3)
        ui('loop', { name = 'beam', on = true })
    end
end

local function scan(ped, w)
    local list, here = {}, GetEntityCoords(ped)
    for _, pool in ipairs({ 'CPed', 'CVehicle' }) do
        for _, e in ipairs(GetGamePool(pool)) do
            local isPed = pool == 'CPed'
            local ok = e ~= ped and not IsEntityDead(e) and NetworkGetEntityIsNetworked(e)
            if ok and isPed then
                ok = not IsPedInAnyVehicle(e, false) and (Config.TargetPlayers or not IsPedAPlayer(e))
            elseif ok then
                local driver = GetPedInVehicleSeat(e, -1)
                ok = driver ~= 0 and (Config.TargetPlayers or not IsPedAPlayer(driver))
            end
            if ok then
                local c = GetEntityCoords(e)
                if #(c - here) < w.range then
                    local on, x, y = GetScreenCoordFromWorldCoord(c.x, c.y, c.z)
                    local d = (x - 0.5) ^ 2 + (y - 0.5) ^ 2
                    if on and d < 0.03 and HasEntityClearLosToEntity(ped, e, 17) then list[#list + 1] = { e, d } end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a[2] < b[2] end)
    targets = {}
    for i = 1, math.min(w.max, #list) do targets[i] = list[i][1] end
end

local function bracket(e)
    local c = GetEntityCoords(e)
    local on, x, y = GetScreenCoordFromWorldCoord(c.x, c.y, c.z)
    if not on then return end
    local h = math.max(0.018, math.min(0.09, 1.1 / math.max(1.0, #(c - GetFinalRenderedCamCoord()))))
    local w, t, col = h / GetAspectRatio(false), 0.0022, Config.Color
    local tx = t / GetAspectRatio(false)
    for _, sx in ipairs({ -1, 1 }) do
        DrawRect(x + sx * w, y, tx, h * 2, col[1], col[2], col[3], 220)
        for _, sy in ipairs({ -1, 1 }) do DrawRect(x + sx * w * 0.8, y + sy * h, w * 0.4, t, col[1], col[2], col[3], 220) end
    end
end

-- Halten erfasst Ziele, Loslassen feuert
local function fireRockets(ped, w)
    local now = GetGameTimer()
    if held(24) then
        if now - lastScan > 150 then
            lastScan = now
            local before = #targets
            scan(ped, w)
            if #targets > before then ui('sound', { name = 'lock', volume = 0.5 }) end
        end
        for _, e in ipairs(targets) do
            if DoesEntityExist(e) then bracket(e) end
        end
        return
    end
    if not IsDisabledControlJustReleased(0, 24) and not IsControlJustReleased(0, 24) then return end
    local list = targets
    targets = {}
    local count = math.max(1, #list)
    while count > 1 and Suit.energy < w.cost * count do count = count - 1 end
    if not use('rocket', w.cost * count, w.cooldown) then return end
    faceAim(ped)
    for i = 1, count do
        local from = bonePos(ped, i % 2 == 0 and BONE.armL or BONE.armR) + vector3(0.0, 0.0, 0.25)
        local e = list[i]
        seed = (seed + 1) % 6000
        if e and DoesEntityExist(e) then
            fx('rocket', from, GetEntityCoords(e), NetworkGetNetworkIdFromEntity(e), seed)
        else
            fx('rocket', from, (aimPoint(ped, w.range)), nil, seed)
        end
    end
end

local function fireBlade(ped, w)
    if not held(24) or not use('blade', w.cost, w.cooldown) then return end
    faceAim(ped)
    if Suit.fly < 2 then
        RequestAnimDict('melee@large_wpn@streamed_core')
        if HasAnimDictLoaded('melee@large_wpn@streamed_core') then
            TaskPlayAnim(ped, 'melee@large_wpn@streamed_core', 'long_0_attack', 8.0, -6.0, 650, 48, 0.1, false, false, false)
        end
    end
    local here, f = GetEntityCoords(ped), GetEntityForwardVector(ped)
    fx('blade', here, here + f)
    for _, pool in ipairs({ 'CPed', 'CVehicle' }) do
        for _, e in ipairs(GetGamePool(pool)) do
            local d = GetEntityCoords(e) - here
            if e ~= ped and #d < w.range and (d.x * f.x + d.y * f.y) > 0.25 * #d then
                shoot(ped, here + f * 0.35 + vector3(0.0, 0.0, 0.3), GetEntityCoords(e) + vector3(0.0, 0.0, 0.2), w.damage)
            end
        end
    end
end

local function fireShield(ped, w)
    if not pressed(24) or not use('shield', w.cost, w.cooldown) then return end
    local p = GetEntityCoords(ped)
    fx('push', p, p)
end

local fire = { firePulse, fireBeam, fireRockets, fireBlade, fireShield }

local function select(i)
    if i == Suit.weapon then return end
    stopBeam()
    targets = {}
    Suit.weapon = i
    ui('sound', { name = 'switch', volume = 0.6 })
end

local NUMBER_KEYS = { 157, 158, 160, 164, 165 }

function weaponTick(ped)
    for i, control in ipairs(NUMBER_KEYS) do
        if pressed(control) then select(i) end
    end
    if pressed(15) then select(Suit.weapon % #Config.Weapons + 1) end
    if pressed(14) then select((Suit.weapon - 2) % #Config.Weapons + 1) end

    fire[Suit.weapon](ped, Config.Weapons[Suit.weapon])

    if pressed(44) and use('emp', Config.Emp.cost, Config.Emp.cooldown) then
        local p = GetEntityCoords(ped)
        fx('emp', p, p)
    end
end

function weaponReset()
    stopBeam()
    targets, ready = {}, {}
end

function targetCount() return #targets end
