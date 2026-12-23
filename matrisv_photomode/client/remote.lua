--[[ Darstellung anderer Spieler im Fotomodus.

     Der Fotograf soll seine eigene Aktion fotografieren können, während andere ihn in
     T-Pose sehen. Deshalb wird nicht sein Charakter animiert: Jeder Client blendet den
     echten Ped lokal aus und zeigt an derselben Stelle eine lokale Kopie in der Pose. ]]

local Remote = {}
PM.Remote = Remote

local active = {}     -- [serverId] = { clone, ped, vehicle }
local running = false

function Remote.isActive(serverId)
    if not serverId then return false end
    if serverId == GetPlayerServerId(PlayerId()) then return PM.active end
    return active[serverId] ~= nil
end

local function removeClone(data)
    if data.clone and DoesEntityExist(data.clone) then DeleteEntity(data.clone) end
    data.clone = nil
end

local function restore(data)
    removeClone(data)
    if data.ped and DoesEntityExist(data.ped) then SetEntityCollision(data.ped, true, true) end
    if data.vehicle and DoesEntityExist(data.vehicle) then
        FreezeEntityPosition(data.vehicle, false)
        SetEntityCollision(data.vehicle, true, true)
    end
    data.ped, data.vehicle = nil, nil
end

local function createClone(data, ped, pose)
    if not HasAnimDictLoaded(pose.dict) then
        RequestAnimDict(pose.dict)
        return
    end
    local clone = ClonePed(ped, false, false, true)
    if not clone or clone == 0 then return end
    local p = GetEntityCoords(ped)
    SetEntityAsMissionEntity(clone, true, true)
    SetEntityCollision(clone, false, false)
    SetEntityCoordsNoOffset(clone, p.x, p.y, p.z, false, false, false)
    SetEntityHeading(clone, GetEntityHeading(ped))
    FreezeEntityPosition(clone, true)
    SetEntityInvincible(clone, true)
    SetBlockingOfNonTemporaryEvents(clone, true)
    SetPedCanRagdoll(clone, false)
    TaskPlayAnim(clone, pose.dict, pose.name, 8.0, -8.0, -1, 1, 0.0, false, false, false)
    data.clone = clone
end

local function drawLabel(p)
    SetDrawOrigin(p.x, p.y, p.z, 0)
    SetTextScale(0.0, 0.34)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(242, 184, 75, 235)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(Config.Remote.Text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function updatePlayer(serverId, data, origin, passive, pose)
    local player = GetPlayerFromServerId(serverId)
    local ped = player ~= -1 and GetPlayerPed(player) or 0
    if ped == 0 or not DoesEntityExist(ped) then
        if data.ped then restore(data) end
        return false
    end
    if data.ped and data.ped ~= ped then restore(data) end

    local pos = GetEntityCoords(ped)
    local dist = #(pos - origin)
    if dist > Config.Remote.PoseDistance then
        if data.ped then restore(data) end
        return false
    end
    data.ped = ped

    local inVehicle = PM.truthy(IsPedInAnyVehicle(ped, false))
    if passive then
        -- Ohne Kollision treffen weder Kugeln und Fahrzeuge noch der Raycast von ox_target.
        SetEntityCollision(ped, false, true)
        if inVehicle then
            local vehicle = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(vehicle, -1) == ped then
                data.vehicle = vehicle
                FreezeEntityPosition(vehicle, true)
                SetEntityCollision(vehicle, false, true)
            end
        end
    end

    if pose and not inVehicle then
        if not data.clone or not DoesEntityExist(data.clone) then createClone(data, ped, pose) end
        if data.clone then
            SetEntityLocallyInvisible(ped)
            if #(GetEntityCoords(data.clone) - pos) > 0.5 then
                SetEntityCoordsNoOffset(data.clone, pos.x, pos.y, pos.z, false, false, false)
            end
        end
    elseif data.clone then
        removeClone(data)
    end

    if dist < Config.Remote.TextDistance and not PM.active then
        drawLabel(vector3(pos.x, pos.y, pos.z + 1.15))
    end
    return true
end

local function run()
    if running then return end
    running = true
    CreateThread(function()
        local passive = Config.Protection.Mode == 'passive'
        local pose = Config.Remote.Pose and Config.Poses[Config.Remote.Pose] or nil
        while next(active) do
            local near = false
            -- In der eigenen angehaltenen Szene bleibt alles, wie es war.
            if PM.active and PM.Freeze.isStopped() then
                for _, data in pairs(active) do
                    if data.clone and data.ped and DoesEntityExist(data.ped) then
                        SetEntityLocallyInvisible(data.ped)
                        near = true
                    end
                end
            else
                local origin = GetEntityCoords(PlayerPedId())
                for serverId, data in pairs(active) do
                    near = updatePlayer(serverId, data, origin, passive, pose) or near
                end
            end
            Wait(near and 0 or 500)
        end
        if pose then RemoveAnimDict(pose.dict) end
        running = false
    end)
end

local function setActive(serverId, on)
    if serverId == GetPlayerServerId(PlayerId()) then return end
    if on and not active[serverId] then
        active[serverId] = {}
        run()
    elseif not on and active[serverId] then
        restore(active[serverId])
        active[serverId] = nil
    end
end

AddStateBagChangeHandler('inPhotoMode', nil, function(bagName, _, value)
    local serverId = tonumber(bagName:match('^player:(%d+)$'))
    if serverId then setActive(serverId, value == true) end
end)

RegisterNetEvent('onPlayerDropped', function(serverId) setActive(tonumber(serverId), false) end)

CreateThread(function()
    for _, player in ipairs(GetActivePlayers()) do
        local serverId = GetPlayerServerId(player)
        if Player(serverId).state.inPhotoMode then setActive(serverId, true) end
    end
end)

function Remote.reset()
    for _, data in pairs(active) do restore(data) end
    active = {}
end
