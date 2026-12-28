-- Spürhund. Jeder Client stellt die Hunde in der Nähe selbst dar (keine Netzwerk-Objekte).
-- Was der Hund gerade tut, steht im Zustand seines Beamten, siehe server/dog.lua.
local cfg = Config.Dog
local dogs = {}   -- [Server-ID] = { ped, handler, key }

local SIT = { 'creatures@rottweiler@amb@world_dog_sitting@base', 'base' }
local BARK = { 'creatures@rottweiler@amb@world_dog_barking@idle_a', 'idle_a' }

local function stateOf(id)
    local state = Player(id).state.ms_police_dog
    return type(state) == 'table' and state or nil
end

local function play(dog, anim)
    if not pcall(lib.requestAnimDict, anim[1], 5000) or not DoesEntityExist(dog.ped) then return end
    TaskPlayAnim(dog.ped, anim[1], anim[2], 4.0, -4.0, -1, 1, 0.0, false, false, false)
    RemoveAnimDict(anim[1])
end

local function remove(id)
    local dog = dogs[id]
    if not dog then return end
    dogs[id] = nil
    if DoesEntityExist(dog.ped) then DeleteEntity(dog.ped) end
end

local function create(id, handler)
    local model = Police.model(cfg.model)
    if not model or not DoesEntityExist(handler) or not stateOf(id) then return end
    local c = GetOffsetFromEntityInWorldCoords(handler, 0.8, -1.5, 0.0)
    local ped = CreatePed(28, model, c.x, c.y, c.z - 0.9, GetEntityHeading(handler), false, false) -- 28 = Tier
    SetModelAsNoLongerNeeded(model)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, false)
    SetPedCanBeTargetted(ped, false)
    dogs[id] = { ped = ped, handler = handler }
    return dogs[id]
end

local function follow(dog)
    ClearPedTasks(dog.ped)
    TaskFollowToOffsetOfEntity(dog.ped, dog.handler, 0.7, -0.8, 0.0, 3.0, -1, 1.2, true)
    dog.tasked = GetGameTimer()
end

local function targetOf(state)
    if not state.net or not NetworkDoesEntityExistWithNetworkId(state.net) then return nil end
    local entity = NetworkGetEntityFromNetworkId(state.net)
    return entity ~= 0 and DoesEntityExist(entity) and entity or nil
end

-- Von Ecke zu Ecke um das Fahrzeug oder die Person herum, bis der Zustand wechselt
local function sniffAround(dog, entity)
    local key = dog.key
    local min, max = GetModelDimensions(GetEntityModel(entity))
    local gap = GetEntityType(entity) == 2 and 0.6 or 0.5
    local corners = {
        { min.x - gap, max.y + gap }, { max.x + gap, max.y + gap }, { max.x + gap, min.y - gap }, { min.x - gap, min.y - gap },
    }
    local function corner(i) return GetOffsetFromEntityInWorldCoords(entity, corners[i][1], corners[i][2], 0.0) end

    local index, best = 1, nil
    for i = 1, 4 do
        local distance = #(corner(i) - GetEntityCoords(dog.ped))
        if not best or distance < best then index, best = i, distance end
    end
    while dog.key == key and DoesEntityExist(dog.ped) and DoesEntityExist(entity) do
        local to = corner(index)
        TaskGoStraightToCoord(dog.ped, to.x, to.y, to.z, 2.0, 4000, GetEntityHeading(dog.ped), 0.2)
        local untilTime = GetGameTimer() + 3500
        while dog.key == key and GetGameTimer() < untilTime and DoesEntityExist(dog.ped) and #(GetEntityCoords(dog.ped).xy - to.xy) > 0.8 do Wait(100) end
        index = index % 4 + 1
    end
end

local function alert(dog, entity)
    local key = dog.key
    ClearPedTasks(dog.ped)
    if entity then
        local d = GetEntityCoords(entity) - GetEntityCoords(dog.ped)
        TaskAchieveHeading(dog.ped, math.deg(math.atan(-d.x, d.y)), 800)
        Wait(800)
    end
    for _ = 1, 3 do
        if dog.key ~= key or not DoesEntityExist(dog.ped) then return end
        play(dog, BARK)
        PlayAnimalVocalization(dog.ped, 3, 'BARK') -- 3 = Hund
        Wait(1200)
    end
    if dog.key == key then play(dog, SIT) end
end

local function update(id, handler, state)
    local dog = dogs[id]
    if dog and (dog.handler ~= handler or not DoesEntityExist(dog.ped)) then
        remove(id)
        dog = nil
    end
    dog = dog or create(id, handler)
    if not dog then return end

    local key = ('%s:%s'):format(state.mode, state.net or 0)
    if dog.key ~= key then
        dog.key = key
        local entity = targetOf(state)
        if state.mode == 'search' and entity then
            CreateThread(function() sniffAround(dog, entity) end)
        elseif state.mode == 'alert' then
            CreateThread(function() alert(dog, entity) end)
        else
            follow(dog)
        end
        return
    end
    if state.mode ~= 'follow' then return end

    -- Hängengeblieben oder abgehängt
    local distance = #(GetEntityCoords(dog.ped) - GetEntityCoords(handler))
    if distance > 35.0 then
        local c = GetOffsetFromEntityInWorldCoords(handler, 0.8, -1.5, 0.0)
        SetEntityCoordsNoOffset(dog.ped, c.x, c.y, c.z - 0.4, false, false, false)
        follow(dog)
    elseif distance > 4.0 and GetEntitySpeed(dog.ped) < 0.2 and GetGameTimer() - dog.tasked > 2000 then
        follow(dog)
    end
end

CreateThread(function()
    while true do
        Wait(400)
        local seen = {}
        for _, player in ipairs(GetActivePlayers()) do
            local id = GetPlayerServerId(player)
            local state, handler = stateOf(id), GetPlayerPed(player)
            -- Im Fahrzeug sitzt der Hund unsichtbar mit drin
            if state and handler ~= 0 and not IsPedInAnyVehicle(handler, false) then
                seen[id] = true
                update(id, handler, state)
            end
        end
        for id in pairs(dogs) do
            if not seen[id] then remove(id) end
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Ansetzen
-- ---------------------------------------------------------------------------
local function ready()
    local state = stateOf(cache.serverId)
    return state ~= nil and state.mode == 'follow' and not cache.vehicle and Police.isOfficer(cfg.jobs)
end

local function option(name)
    return {
        {
            name = name,
            icon = 'fa-solid fa-dog',
            label = 'Spürhund ansetzen',
            distance = 4.0,
            canInteract = ready,
            onSelect = function(data)
                if NetworkGetEntityIsNetworked(data.entity) then
                    TriggerServerEvent('ms_police:dog:search', NetworkGetNetworkIdFromEntity(data.entity))
                end
            end,
        },
    }
end
exports.ox_target:addGlobalVehicle(option('ms_police_dog_vehicle'))
exports.ox_target:addGlobalPlayer(option('ms_police_dog_player'))

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for id in pairs(dogs) do remove(id) end
end)
