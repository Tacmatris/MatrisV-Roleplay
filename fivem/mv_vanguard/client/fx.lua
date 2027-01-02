-- Zeichnet alles Sichtbare am Anzug: Triebwerke, Waffenformen, Strahlen, Raketen. Läuft bei jedem Spieler.
local C, K = Config.Color, Config.ColorCore
local beams, rockets, rings, chest = {}, {}, {}, {}

local function tri(a, b, c, col, alpha)
    DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, col[1], col[2], col[3], alpha)
    DrawPoly(c.x, c.y, c.z, b.x, b.y, b.z, a.x, a.y, a.z, col[1], col[2], col[3], alpha)
end

-- Band, das sich immer zur Kamera dreht. w2 = Breite am Ende
local function ribbon(a, b, w1, w2, col, alpha)
    local side = unit(cross(b - a, GetFinalRenderedCamCoord() - a))
    local s1, s2 = side * w1, side * w2
    tri(a + s1, a - s1, b + s2, col, alpha)
    tri(a - s1, b - s2, b + s2, col, alpha)
end

local function glowBeam(a, b, w, fade)
    ribbon(a, b, w * 2.6, w * 2.6, C, math.floor(50 * fade))
    ribbon(a, b, w * 1.3, w * 1.3, C, math.floor(140 * fade))
    ribbon(a, b, w * 0.5, w * 0.5, K, math.floor(245 * fade))
end

local function glowBall(p, r, alpha)
    DrawMarker(28, p.x, p.y, p.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, r, r, r, K[1], K[2], K[3], alpha, false, false, 2, false, nil, nil, false)
    DrawLightWithRange(p.x, p.y, p.z, C[1], C[2], C[3], r * 22.0, 2.2)
end

local function spark(dict, name, p, scale)
    RequestNamedPtfxAsset(dict)
    if not HasNamedPtfxAssetLoaded(dict) then return end
    UseParticleFxAsset(dict)
    StartParticleFxNonLoopedAtCoord(name, p.x, p.y, p.z, 0.0, 0.0, 0.0, scale, false, false, false)
end

local function sound(name, p)
    local d = #(GetGameplayCamCoord() - p)
    if d < 120.0 then ui('sound', { name = name, volume = 1.0 - d / 120.0 }) end
end

local function flame(from, dir, len)
    len = len * (0.85 + math.random() * 0.3)
    ribbon(from, from + dir * len, 0.07, 0.01, C, 150)
    ribbon(from, from + dir * len * 0.55, 0.035, 0.005, K, 235)
    DrawLightWithRange(from.x, from.y, from.z, C[1], C[2], C[3], 3.5, 1.6)
end

local function thrusters(ped, fly)
    local v = GetEntityVelocity(ped)
    local down = vector3(0.0, 0.0, -1.0)
    local dir = fly == 2 and unit(-v) or unit(down * 12.0 - v * 0.4)
    local len = fly == 2 and 1.5 or 0.6
    flame(bonePos(ped, BONE.footL), dir, len)
    flame(bonePos(ped, BONE.footR), dir, len)
    flame(bonePos(ped, BONE.handL), dir, len * 0.45)
    flame(bonePos(ped, BONE.handR), dir, len * 0.45)
end

-- Jede Waffe verändert den Anzug sichtbar
local shapes = {
    function(ped)
        glowBall(bonePos(ped, BONE.handR), 0.055, 200)
        glowBall(bonePos(ped, BONE.handL), 0.055, 200)
    end,
    function(ped)
        local p = bonePos(ped, BONE.chest) + GetEntityForwardVector(ped) * 0.2
        glowBall(p, 0.09 + 0.015 * math.sin(GetGameTimer() / 120), 220)
    end,
    function(ped)
        for _, b in ipairs({ BONE.armL, BONE.armR }) do
            local p = bonePos(ped, b) + vector3(0.0, 0.0, 0.16)
            local f = GetEntityForwardVector(ped)
            ribbon(p - f * 0.14, p + f * 0.14, 0.07, 0.07, C, 170)
            glowBall(p + f * 0.15, 0.03, 220)
        end
    end,
    function(ped)
        local hand = bonePos(ped, BONE.handR)
        local dir = unit(hand - bonePos(ped, BONE.foreR))
        ribbon(hand, hand + dir * 1.0, 0.085, 0.012, C, 130)
        ribbon(hand, hand + dir * 0.97, 0.03, 0.004, K, 240)
        DrawLightWithRange(hand.x, hand.y, hand.z, C[1], C[2], C[3], 2.5, 1.5)
    end,
    function(ped)
        local f = GetEntityForwardVector(ped)
        local r, up = cross(f, vector3(0.0, 0.0, 1.0)), vector3(0.0, 0.0, 1.0)
        local mid = bonePos(ped, BONE.foreL) + f * 0.3
        local prev
        for i = 0, 6 do
            local a = math.rad(i * 60 + 30)
            local p = mid + r * (math.cos(a) * 0.5) + up * (math.sin(a) * 0.72)
            if prev then
                tri(mid, prev, p, C, 55)
                ribbon(prev, p, 0.014, 0.014, K, 220)
            end
            prev = p
        end
    end,
}

local function addRocket(shooter, from, to, netId, seed, mine)
    CreateThread(function()
        local hash = loadModel('w_lr_homing_rocket')
        if not hash then return end
        local obj = CreateObjectNoOffset(hash, from.x, from.y, from.z, false, false, false)
        SetEntityCollision(obj, false, false)
        SetModelAsNoLongerNeeded(hash)
        local dir = unit(to - from)
        local side = unit(cross(dir, vector3(0.0, 0.0, 1.0)))
        local n = (math.floor(seed) % 6) - 2.5
        rockets[#rockets + 1] = {
            obj = obj, from = from, to = to, net = netId, mine = mine, shooter = shooter, last = from, trail = {},
            bend = from + dir * (#(to - from) * 0.35) + side * (n * 2.2) + vector3(0.0, 0.0, 4.0 + (n * n) * 0.25),
            start = GetGameTimer(), time = math.max(350, #(to - from) / 85.0 * 1000),
        }
    end)
end

local function stepRocket(r, now)
    if r.net and NetworkDoesNetworkIdExist(r.net) then
        local e = NetworkGetEntityFromNetworkId(r.net)
        if DoesEntityExist(e) then r.to = GetEntityCoords(e) end
    end
    local t = math.min(1.0, (now - r.start) / r.time)
    local u = 1.0 - t
    local p = r.from * (u * u) + r.bend * (2 * u * t) + r.to * (t * t)
    if #(p - r.last) > 0.01 then
        local d = unit(p - r.last)
        SetEntityCoordsNoOffset(r.obj, p.x, p.y, p.z, false, false, false)
        SetEntityRotation(r.obj, math.deg(math.asin(d.z)), 0.0, math.deg(math.atan(-d.x, d.y)), 2, true)
    end
    table.insert(r.trail, 1, p)
    r.trail[15] = nil
    for i = 1, #r.trail - 1 do
        ribbon(r.trail[i], r.trail[i + 1], 0.09, 0.09, i < 4 and K or C, math.floor(200 * (1 - i / 15)))
    end
    r.last = p
    if t < 1.0 then return true end
    DeleteEntity(r.obj)
    if r.mine then
        AddOwnedExplosion(PlayerPedId(), p.x, p.y, p.z, 4, Config.Weapons[3].scale, true, false, 0.5)
    end
    return false
end

-- Wirkung auf Dinge, die dieser Client steuert. So klappt es auch bei fremden Spielern und Fahrzeugen.
local function shove(shooter, from, range, force, damage)
    local me = PlayerPedId()
    local function hit(e)
        local d = GetEntityCoords(e) - from
        if #d > range then return end
        local push = unit(d + vector3(0.0, 0.0, 0.8)) * (force * (1.1 - #d / range))
        if IsEntityAPed(e) then
            if IsPedInAnyVehicle(e, false) or IsEntityDead(e) then return end
            SetPedToRagdoll(e, 2500, 2500, 0, false, false, false)
            ApplyDamageToPed(e, damage, false)
        end
        SetEntityVelocity(e, push.x, push.y, push.z)
    end
    if shooter ~= GetPlayerServerId(PlayerId()) then hit(me) end
    for _, pool in ipairs({ 'CPed', 'CVehicle' }) do
        for _, e in ipairs(GetGamePool(pool)) do
            if not (IsEntityAPed(e) and IsPedAPlayer(e)) and NetworkGetEntityIsNetworked(e) and NetworkHasControlOfEntity(e) then hit(e) end
        end
    end
end

local function emp(from)
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if NetworkGetEntityIsNetworked(v) and NetworkHasControlOfEntity(v) and #(GetEntityCoords(v) - from) < Config.Emp.range then
            SetVehicleEngineOn(v, false, true, true)
            SetVehicleUndriveable(v, true)
            SetTimeout(Config.Emp.duration, function()
                if DoesEntityExist(v) then SetVehicleUndriveable(v, false) end
            end)
        end
    end
end

local play = {
    pulse = function(_, from, to)
        beams[#beams + 1] = { from, to, GetGameTimer(), 170, 0.045 }
        spark('core', 'ent_dst_elec_fire_sp', to, 0.8)
        sound('pulse', from)
    end,
    beam = function(src, _, to) chest[src] = { to = to, time = GetGameTimer() } end,
    rocket = function(src, from, to, netId, seed, mine)
        addRocket(src, from, to, netId, seed or 0, mine)
        sound('rocket', from)
    end,
    blade = function(_, from) sound('blade', from) end,
    push = function(src, from)
        rings[#rings + 1] = { from, GetGameTimer(), Config.Weapons[5].range }
        sound('push', from)
        shove(src, from, Config.Weapons[5].range, Config.Weapons[5].force, 15)
    end,
    slam = function(src, from)
        rings[#rings + 1] = { from, GetGameTimer(), 8.0 }
        spark('core', 'ent_dst_concrete_large', from, 1.5)
        sound('slam', from)
        shove(src, from, 7.0, 15.0, 30)
    end,
    emp = function(_, from)
        rings[#rings + 1] = { from, GetGameTimer(), Config.Emp.range }
        sound('emp', from)
        emp(from)
    end,
}

-- Eigener Effekt: sofort hier zeigen, dann über den Server an die anderen
function fx(kind, from, to, netId, seed)
    play[kind](GetPlayerServerId(PlayerId()), from, to, netId, seed, true)
    TriggerServerEvent('vanguard:fx', kind, unpack3(from), unpack3(to), netId, seed)
end

RegisterNetEvent('vanguard:fx', function(src, kind, from, to, netId, seed)
    if play[kind] then play[kind](src, pack3(from), pack3(to), netId, seed, false) end
end)

CreateThread(function()
    while true do
        local busy = #beams > 0 or #rockets > 0 or #rings > 0
        local now = GetGameTimer()

        for _, pid in ipairs(GetActivePlayers()) do
            local src = GetPlayerServerId(pid)
            local s = Player(src).state.vanguard
            local ped = GetPlayerPed(pid)
            if s and DoesEntityExist(ped) and #(GetEntityCoords(ped) - GetFinalRenderedCamCoord()) < 350.0 then
                busy = true
                if s.fly > 0 then thrusters(ped, s.fly) end
                if shapes[s.weapon] then shapes[s.weapon](ped) end
                local c = chest[src]
                if c and now - c.time < 260 then
                    local from = bonePos(ped, BONE.chest) + GetEntityForwardVector(ped) * 0.22
                    glowBeam(from, c.to, 0.16 + math.random() * 0.03, 1.0)
                    DrawLightWithRange(c.to.x, c.to.y, c.to.z, C[1], C[2], C[3], 8.0, 4.0)
                end
            end
        end

        for i = #beams, 1, -1 do
            local b = beams[i]
            local fade = 1.0 - (now - b[3]) / b[4]
            if fade <= 0 then table.remove(beams, i) else glowBeam(b[1], b[2], b[5], fade) end
        end
        for i = #rockets, 1, -1 do
            if not stepRocket(rockets[i], now) then table.remove(rockets, i) end
        end
        for i = #rings, 1, -1 do
            local p, t, range = rings[i][1], (now - rings[i][2]) / 600, rings[i][3]
            if t >= 1.0 then
                table.remove(rings, i)
            else
                local d = range * 2 * t
                DrawMarker(1, p.x, p.y, p.z - 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, d, d, 1.2, C[1], C[2], C[3], math.floor(150 * (1 - t)), false, false, 2, false, nil, nil, false)
                DrawLightWithRange(p.x, p.y, p.z, C[1], C[2], C[3], range, 5.0 * (1 - t))
            end
        end
        Wait(busy and 0 or 300)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, r in ipairs(rockets) do DeleteEntity(r.obj) end
end)

-- für den leeren Anzug, der an- und abfliegt
DrawFlame = flame
