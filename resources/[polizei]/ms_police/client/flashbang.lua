-- Blendgranate. Den Flug rechnet jeder Client gleich, ohne Netzwerk-Objekt. Wo sie knallt, meldet der Werfer.
local cfg = Config.Flashbang
local flying = {}       -- [Wurf] = { object, pos }
local blindUntil = 0
local EYES = { 'anim@heists@ornate_bank@thermal_charge', 'cover_eyes_loop' }

local function forward()
    local rot = GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    return vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
end

-- Trifft die Strecke eine Wand oder einen Gegenstand? 17 = Welt und Gegenstände
local function probe(from, to, ignore)
    local test = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 17, ignore, 4)
    local _, hit, at, normal = GetShapeTestResult(test)
    if hit == true or hit == 1 then return at, normal end
end

-- Flugbahn mit Abprallen, bis die Zeit um ist
local function simulate(id, from, velocity, ped)
    local throw = { pos = from }
    flying[id] = throw
    CreateThread(function()
        local model = Police.model(cfg.model)
        if not model or flying[id] ~= throw then return end
        throw.object = CreateObjectNoOffset(model, throw.pos.x, throw.pos.y, throw.pos.z, false, false, false)
        SetEntityCollision(throw.object, false, false)
        SetModelAsNoLongerNeeded(model)
    end)

    local last, stop = GetGameTimer(), GetGameTimer() + cfg.fuse
    while GetGameTimer() < stop and flying[id] == throw do
        Wait(0)
        local now = GetGameTimer()
        local dt = math.min((now - last) / 1000, 0.05)
        last = now
        velocity = velocity + vec3(0.0, 0.0, -9.8 * dt)
        local step = velocity * dt
        local to = throw.pos + step
        local at, normal = probe(throw.pos, to + step * 0.2, ped)
        if at then
            local into = velocity.x * normal.x + velocity.y * normal.y + velocity.z * normal.z
            velocity = (velocity - normal * (2 * into)) * 0.35
            throw.pos = at + normal * 0.05
            if #velocity < 0.6 then velocity = vec3(0.0, 0.0, 0.0) end
        else
            throw.pos = to
        end
        if throw.object then
            SetEntityCoordsNoOffset(throw.object, throw.pos.x, throw.pos.y, throw.pos.z, false, false, false)
            SetEntityRotation(throw.object, now % 720 / 2, 0.0, 0.0, 2, false)
        end
    end
    return throw.pos
end

local function clear(id)
    local throw = flying[id]
    if not throw then return end
    flying[id] = nil
    if throw.object and DoesEntityExist(throw.object) then DeleteEntity(throw.object) end
end

RegisterNetEvent('ms_police:flashbang:throw', function(id)
    local ped = cache.ped
    if cache.vehicle or lib.progressActive() or IsEntityDead(ped) or IsPedSwimming(ped) or IsPedFalling(ped) or IsPedRagdoll(ped) then
        return TriggerServerEvent('ms_police:flashbang:cancel', id)
    end
    exports.ox_inventory:closeInventory()
    if pcall(lib.requestAnimDict, 'weapons@projectile@', 5000) then
        TaskPlayAnim(ped, 'weapons@projectile@', 'throw_m_fb_stand', 8.0, -8.0, 900, 48, 0.0, false, false, false)
        RemoveAnimDict('weapons@projectile@')
    end
    Wait(450)
    local from = GetPedBoneCoords(ped, 57005, 0.0, 0.0, 0.0) -- rechte Hand
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    if probe(head, from, ped) then from = head end -- die Hand steckt in der Wand
    local velocity = forward() * cfg.speed + vec3(0.0, 0.0, 3.0)
    TriggerServerEvent('ms_police:flashbang:fly', id, from, velocity)
    TriggerServerEvent('ms_police:flashbang:land', id, simulate(id, from, velocity, ped))
    Wait(3000)
    clear(id)
end)

RegisterNetEvent('ms_police:flashbang:fly', function(id, from, velocity)
    if flying[id] then return end -- eigener Wurf
    simulate(id, from, velocity, 0)
    Wait(3000)
    clear(id)
end)

-- 0.0 = nichts abbekommen, 1.0 = direkt daneben und hingeschaut
local function exposure(coords)
    local head = GetPedBoneCoords(cache.ped, 31086, 0.0, 0.0, 0.0)
    local distance = #(head - coords)
    if distance > cfg.range or IsEntityDead(cache.ped) then return 0.0 end
    local from = coords + vec3(0.0, 0.0, 0.25)
    if probe(from, head, cache.ped) then return 0.0 end
    local view, dir = forward(), (coords - GetGameplayCamCoord()) / math.max(distance, 0.1)
    local looks = view.x * dir.x + view.y * dir.y + view.z * dir.z > 0.3
    return (1.0 - distance / cfg.range * 0.6) * (looks and 1.0 or 0.4)
end

local function blind(amount)
    local duration = math.floor(cfg.blind * amount * 1000)
    local running = blindUntil > GetGameTimer()
    blindUntil = math.max(blindUntil, GetGameTimer() + duration)
    ShakeGameplayCam('DRUNK_SHAKE', 2.5 * amount)
    if running then return end

    CreateThread(function()
        local covers = not cache.vehicle and pcall(lib.requestAnimDict, EYES[1], 3000)
        if covers then TaskPlayAnim(cache.ped, EYES[1], EYES[2], 8.0, -4.0, duration, 49, 0.0, false, false, false) end
        while GetGameTimer() < blindUntil do
            for _, control in ipairs({ 21, 22, 24, 25, 37, 44, 140, 141, 142, 257 }) do DisableControlAction(0, control, true) end
            DisablePlayerFiring(PlayerId(), true)
            Wait(0)
        end
        StopGameplayCamShaking(true)
        if covers then
            StopAnimTask(cache.ped, EYES[1], EYES[2], 2.0)
            RemoveAnimDict(EYES[1])
        end
    end)
end

RegisterNetEvent('ms_police:flashbang:bang', function(id, coords)
    clear(id)
    local distance = #(GetEntityCoords(cache.ped) - coords)
    local amount = exposure(coords)
    SendNUIMessage({ action = 'bang', volume = math.max(0.0, 1.0 - distance / 120.0) ^ 2, flash = amount, seconds = cfg.blind * amount })
    if amount > 0.0 then blind(amount) end

    CreateThread(function()
        local untilTime = GetGameTimer() + 180
        while GetGameTimer() < untilTime do
            DrawLightWithRange(coords.x, coords.y, coords.z + 0.3, 255, 255, 255, 25.0, 40.0)
            Wait(0)
        end
    end)
    if pcall(lib.requestNamedPtfxAsset, 'core', 3000) then
        UseParticleFxAsset('core')
        StartParticleFxNonLoopedAtCoord('exp_arc_grd_flashbang', coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 1.0, false, false, false)
        RemoveNamedPtfxAsset('core')
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for id in pairs(flying) do clear(id) end
    if blindUntil > GetGameTimer() then StopGameplayCamShaking(true) end
end)
