-- =====================================================================
--  Wirkung auf Ziele: Knockback, Schaden, Glasbruch, Einfrieren, EMP
--
--  In OneSync darf nur der Besitzer ein Entity bewegen. Gehört das Ziel uns,
--  wirkt der Stoß sofort. Sonst geht er über den Server an den Besitzer.
--
--  Aufbau eines Treffers: f = Geschwindigkeit, r = Ragdoll in ms,
--                         d = Schaden, g = Scheiben zerstören
-- =====================================================================

Impact = { selfFrozen = false }

-- Alle Fahrzeuge und Personen im Umkreis, nächste zuerst
function Impact.Find(center, radius, filter)
    local found = {}

    local function collect(pool, isPed)
        for _, entity in ipairs(GetGamePool(pool)) do
            -- Insassen werden über ihr Fahrzeug getroffen
            if entity ~= cache.ped and not (isPed and IsPedInAnyVehicle(entity, false)) then
                local coords = GetEntityCoords(entity)
                local distance = #(coords - center)
                if distance <= radius and (not filter or filter(coords, entity)) then
                    found[#found + 1] = { entity = entity, coords = coords, distance = distance, isPed = isPed }
                end
            end
        end
    end

    collect('CPed', true)
    collect('CVehicle', false)
    table.sort(found, function(a, b) return a.distance < b.distance end)
    return found
end

-- Filter für einen Kegel vor dem Spieler
function Impact.Cone(origin, dir, minDot)
    return function(coords)
        local to = coords - origin
        local distance = #to
        if distance < 1.2 then return true end
        local dot = (to.x * dir.x + to.y * dir.y + to.z * dir.z) / distance
        return dot >= minDot
    end
end

-- Richtung vom Zentrum weg, waagerecht, plus Auftrieb
function Impact.Away(center, coords, force, up)
    local out = Util.Normalize(vector3(coords.x - center.x, coords.y - center.y, 0.0))
    return vector3(out.x * force, out.y * force, up)
end

local function applyVehicle(vehicle, hit)
    if hit.d then
        SetVehicleEngineHealth(vehicle, GetVehicleEngineHealth(vehicle) - hit.d)
        SetVehicleBodyHealth(vehicle, math.max(0.0, GetVehicleBodyHealth(vehicle) - hit.d))
    end
    if hit.g then
        for window = 0, 7 do SmashVehicleWindow(vehicle, window) end
    end
    if hit.f then
        ActivatePhysics(vehicle) -- geparkte Autos "schlafen", sonst passiert nichts
        ApplyForceToEntity(vehicle, 1, hit.f.x, hit.f.y, hit.f.z, 0.0, 0.0, 0.25, 0, false, true, true, true, false)
    end
end

-- Treffer auf Entities anwenden, die uns gehören
local function applyBatch(batch)
    CreateThread(function()
        local pushed = {}
        for _, item in ipairs(batch) do
            local entity, hit = item.entity, item.hit
            if DoesEntityExist(entity) then
                if IsEntityAVehicle(entity) then
                    applyVehicle(entity, hit)
                elseif IsEntityAPed(entity) then
                    -- Eigenschutz: Wer selbst Kräfte aktiv hat, wird nicht umgeworfen
                    if entity ~= cache.ped or not Core.any then
                        if hit.r then SetPedToRagdoll(entity, math.floor(hit.r), math.floor(hit.r), 0, false, false, false) end
                        if hit.d then ApplyDamageToPed(entity, math.floor(hit.d), true) end
                        if hit.f then pushed[#pushed + 1] = item end
                    end
                elseif hit.f then
                    ApplyForceToEntity(entity, 1, hit.f.x, hit.f.y, hit.f.z, 0.0, 0.0, 0.0, 0, false, true, true, true, false)
                end
            end
        end

        if #pushed == 0 then return end
        Wait(40) -- der Ragdoll muss erst beginnen, sonst bremst das Laufsystem den Stoß aus
        for _, item in ipairs(pushed) do
            if DoesEntityExist(item.entity) then
                -- Ragdolls bestehen aus vielen Teilen: eine gemeinsame Geschwindigkeit
                -- schleudert den ganzen Körper, ApplyForce nur ein einzelnes Gelenk.
                local f = item.hit.f
                SetEntityVelocity(item.entity, f.x, f.y, f.z)
            end
        end
    end)
end

-- makeHit(target) liefert den Treffer oder nil, um das Ziel auszulassen
function Impact.Push(powerId, targets, makeHit)
    local own, remote = {}, {}
    for _, target in ipairs(targets) do
        local hit = makeHit(target)
        if hit then
            if not NetworkGetEntityIsNetworked(target.entity) or NetworkHasControlOfEntity(target.entity) then
                own[#own + 1] = { entity = target.entity, hit = hit }
            elseif #remote < Config.Security.MaxTargets then
                hit.n = NetworkGetNetworkIdFromEntity(target.entity)
                remote[#remote + 1] = hit
            end
        end
    end
    if #own > 0 then applyBatch(own) end
    if #remote > 0 then TriggerServerEvent(EVENT .. 'server:impact', powerId, remote) end
end

local function entityFromNet(netId)
    if not NetworkDoesNetworkIdExist(netId) then return nil end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity == 0 or not DoesEntityExist(entity) then return nil end
    return entity
end

-- Vom Server geprüfte Treffer, deren Ziel uns gehört
RegisterNetEvent(EVENT .. 'client:impact', function(hits)
    if GetInvokingResource() then return end
    local batch = {}
    for _, hit in ipairs(hits) do
        local entity = entityFromNet(hit.n)
        if entity then batch[#batch + 1] = { entity = entity, hit = hit } end
    end
    applyBatch(batch)
end)

-- ---------------------------------------------------------------------
--  Zustände vom Server: Einfrieren und EMP (an / aus)
-- ---------------------------------------------------------------------

local disabledVehicles = {}

local function freezeSelf(state)
    Impact.selfFrozen = state
    FreezeEntityPosition(cache.ped, state)
    if not state then return end
    CreateThread(function()
        while Impact.selfFrozen do
            -- Ped gewechselt (Respawn, Skin): der neue ist nicht eingefroren
            if not IsEntityPositionFrozen(cache.ped) then
                Impact.selfFrozen = false
                break
            end
            DisableAllControlActions(0)
            EnableControlAction(0, 1, true)    -- umsehen
            EnableControlAction(0, 2, true)
            EnableControlAction(0, 199, true)  -- Pausemenü
            EnableControlAction(0, 200, true)
            EnableControlAction(0, 245, true)  -- Chat
            EnableControlAction(0, 249, true)  -- Push-to-Talk
            Wait(0)
        end
    end)
end

local function setFrozen(entity, state)
    if entity == cache.ped then
        if state and Core.any then return end -- Eigenschutz
        if state ~= Impact.selfFrozen then freezeSelf(state) end
        return
    end

    FreezeEntityPosition(entity, state)
    if IsEntityAVehicle(entity) then
        if disabledVehicles[entity] then return end -- EMP wirkt noch, Motor bleibt aus
        SetVehicleUndriveable(entity, state)
        if state then
            SetVehicleEngineOn(entity, false, true, true)
        elseif not IsVehicleSeatFree(entity, -1) then
            SetVehicleEngineOn(entity, true, false, false)
        end
    elseif IsEntityAPed(entity) and not IsPedAPlayer(entity) then
        SetBlockingOfNonTemporaryEvents(entity, state)
        if state then
            TaskStandStill(entity, Config.Freeze.Duration)
        else
            ClearPedTasks(entity)
        end
    end
end

local function setEmp(vehicle, state)
    disabledVehicles[vehicle] = state or nil
    SetVehicleUndriveable(vehicle, state)
    if state then
        SetVehicleEngineOn(vehicle, false, true, true)
        for _, wheel in ipairs({ 0, 1, 4, 5 }) do -- vorne links/rechts, hinten links/rechts
            if math.random() < Config.Emp.TyreBurstChance then
                SetVehicleTyreBurst(vehicle, wheel, false, 1000.0)
            end
        end
    elseif not IsVehicleSeatFree(vehicle, -1) then
        SetVehicleEngineOn(vehicle, true, false, false)
    end
end

RegisterNetEvent(EVENT .. 'client:status', function(netId, kind, state)
    if GetInvokingResource() then return end
    local entity = entityFromNet(netId)
    if not entity then return end
    if kind == 'freeze' then
        setFrozen(entity, state)
    elseif kind == 'emp' and IsEntityAVehicle(entity) then
        setEmp(entity, state)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if Impact.selfFrozen then FreezeEntityPosition(cache.ped, false) end
    for vehicle in pairs(disabledVehicles) do
        if DoesEntityExist(vehicle) then SetVehicleUndriveable(vehicle, false) end
    end
end)
