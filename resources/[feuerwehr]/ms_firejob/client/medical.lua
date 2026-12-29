-- Trage, Rollstuhl und Krücken. Die Bedienung sehen nur Feuerwehr und Rettungsdienst, der Server prüft es noch einmal.
local cfg = Config.Medical
local pushing          -- { net, kind, entity }
local lying            -- { net, kind, entity }
local crutch = false

local PUSH = { 'anim@heists@box_carry@', 'idle' }

local function state(entity) return Entity(entity).state.ms_firejob_med end
local function net(entity) return NetworkGetNetworkIdFromEntity(entity) end

local function free() return Bridge.isMedic() and not cache.vehicle and not pushing and not lying end

-- Rettungswagen in der Nähe, an dessen Heck man steht
local vehicles = {}
for model, data in pairs(cfg.stretcher.vehicles) do vehicles[joaat(model) & 0xFFFFFFFF] = data end

local function atRear(vehicle)
    local data = vehicles[GetEntityModel(vehicle) & 0xFFFFFFFF]
    if not data then return false end
    local min = GetModelDimensions(GetEntityModel(vehicle))
    return #(GetOffsetFromEntityInWorldCoords(vehicle, 0.0, min.y, 0.0) - GetEntityCoords(cache.ped)) < math.max(2.2, data.detection * 0.6)
end

local function nearestRescueVehicle()
    for _, v in ipairs(lib.getNearbyVehicles(GetEntityCoords(cache.ped), 10.0, false)) do
        if atRear(v.vehicle) then return v.vehicle end
    end
end

local function nearestPerson(distance)
    local id = lib.getClosestPlayer(GetEntityCoords(cache.ped), distance, false)
    return id and GetPlayerServerId(id)
end

-- ---------------------------------------------------------------------------
-- Optionen an Trage und Rollstuhl
-- ---------------------------------------------------------------------------
local function option(name, label, icon, check, run)
    return {
        name = 'ms_firejob:med:' .. name, label = label, icon = 'fa-solid fa-' .. icon, distance = 2.5,
        canInteract = function(entity)
            local s = state(entity)
            return s ~= nil and check(s, entity) and true or false
        end,
        onSelect = function(data) run(data.entity, state(data.entity)) end,
    }
end

local function lay(entity, pose)
    local target = nearestPerson(4.0)
    if not target then return FW.notify('error', 'Es ist niemand nah genug.') end
    FW.request('med', 'lay', net(entity), target, pose)
end

local function layMenu(entity)
    local options = {}
    for i, pose in ipairs(cfg.stretcher.poses) do options[i] = { title = pose.label, icon = 'bed-pulse', onSelect = function() lay(entity, i) end } end
    lib.registerContext({ id = 'ms_firejob_stretcher', title = 'Nächste Person', options = options })
    lib.showContext('ms_firejob_stretcher')
end

local function extrasMenu(entity)
    local options = {}
    for extra, label in pairs(cfg.stretcher.extras) do
        if DoesExtraExist(entity, extra) then
            local on = IsVehicleExtraTurnedOn(entity, extra)
            options[#options + 1] = { title = label, icon = on and 'square-check' or 'square', onSelect = function()
                if not FW.control(entity) then return end
                SetVehicleExtra(entity, extra, on)      -- letzter Wert: true = aus
                if extra == 11 then SetVehicleExtra(entity, 12, not on) end
                extrasMenu(entity)
            end }
        end
    end
    if #options == 0 then return FW.notify('inform', 'Diese Trage hat kein Zubehör.') end
    table.sort(options, function(a, b) return a.title < b.title end)
    lib.registerContext({ id = 'ms_firejob_extras', title = 'Zubehör der Trage', options = options })
    lib.showContext('ms_firejob_extras')
end

local options = {
    option('push', 'Schieben', 'hand', function(s) return free() and not s.pusher and not s.loaded end, function(entity) FW.request('med', 'push', net(entity)) end),
    option('lay', 'Person auf die Trage legen', 'bed-pulse', function(s) return free() and s.kind == 'stretcher' and not s.patient end, layMenu),
    option('sit', 'Person in den Rollstuhl setzen', 'wheelchair', function(s) return free() and s.kind == 'wheelchair' and not s.patient end, function(entity) lay(entity, 1) end),
    option('up', 'Person aufstehen lassen', 'person-walking', function(s) return free() and s.patient ~= nil end, function(entity) FW.request('med', 'up', net(entity)) end),
    option('extras', 'Zubehör', 'suitcase-medical', function(s, entity) return free() and s.kind == 'stretcher' and IsEntityAVehicle(entity) end, extrasMenu),
    option('remove', 'Zusammenklappen', 'box-archive', function(s) return free() and not s.patient and not s.pusher and not s.loaded end, function(entity) FW.request('med', 'remove', net(entity)) end),
}
exports.ox_target:addModel({ cfg.stretcher.model, cfg.stretcher.fallback, cfg.wheelchair.model }, options)

local models = {}
for model in pairs(cfg.stretcher.vehicles) do models[#models + 1] = model end
exports.ox_target:addModel(models, {
    {
        name = 'ms_firejob:med:unload', label = 'Trage herausholen', icon = 'fa-solid fa-truck-medical', distance = 4.0,
        canInteract = function(entity) return free() and atRear(entity) end,
        onSelect = function(data) FW.request('med', 'unload', net(data.entity)) end,
    },
})

-- ---------------------------------------------------------------------------
-- Schieben und Verladen
-- ---------------------------------------------------------------------------
-- Extra 1 = Fahrgestell beim Schieben, Extra 2 = abgestellt oder verladen
local function setHandle(entity, out)
    if not IsEntityAVehicle(entity) then return end
    SetVehicleExtra(entity, 1, not out)
    SetVehicleExtra(entity, 2, out)
end

local function settle(entity)
    if IsEntityAVehicle(entity) then SetVehicleOnGroundProperly(entity) else PlaceObjectOnGroundProperly(entity) end
    FreezeEntityPosition(entity, true)
end

RegisterNetEvent('ms_firejob:med:ground', function(netId)
    local entity = FW.netEntity(netId, 4000)
    if not entity or not FW.control(entity) then return end
    SetEntityAsMissionEntity(entity, true, true)
    if IsEntityAVehicle(entity) then
        SetVehicleDoorsLocked(entity, 2)
        SetVehicleUndriveable(entity, true)
        SetEntityInvincible(entity, true)
    end
    setHandle(entity, false)
    settle(entity)
end)

RegisterNetEvent('ms_firejob:med:push', function(netId, kind)
    CreateThread(function()
        local entity = FW.netEntity(netId, 4000)
        if not entity or not FW.control(entity) then return FW.request('med', 'release') end
        local mine = { net = netId, kind = kind, entity = entity }
        pushing = mine
        if IsEntityAttached(entity) then DetachEntity(entity, true, false) end
        FreezeEntityPosition(entity, false)
        if kind == 'stretcher' then
            setHandle(entity, true)
            AttachEntityToEntity(entity, cache.ped, 0, -0.05, 1.3, -0.345, 180.0, 180.0, 180.0, false, false, true, false, 2, true)
        else
            AttachEntityToEntity(entity, cache.ped, GetPedBoneIndex(cache.ped, 28422), 0.0, -0.3, -0.73, 195.0, 180.0, 180.0, false, false, true, false, 2, true)
        end
        FW.hint('push', kind == 'stretcher' and '[X] Loslassen  \n[E] In den Rettungswagen schieben' or '[X] Loslassen')
        while pushing == mine and DoesEntityExist(entity) do
            Wait(0)
            for _, control in ipairs({ 21, 22, 23, 24, 25, 38, 73, 140, 141, 142, 257 }) do DisableControlAction(0, control, true) end
            if not IsEntityPlayingAnim(cache.ped, PUSH[1], PUSH[2], 3) then FW.anim(cache.ped, PUSH[1], PUSH[2], 50) end
            if IsDisabledControlJustPressed(0, 73) or IsEntityDead(cache.ped) or IsPedRagdoll(cache.ped) then
                FW.request('med', 'release')
                Wait(400)
            elseif kind == 'stretcher' and IsDisabledControlJustPressed(0, 38) then
                local vehicle = nearestRescueVehicle()
                if vehicle then FW.request('med', 'load', netId, net(vehicle)) else FW.notify('error', 'Stell dich ans Heck eines Rettungswagens.') end
                Wait(400)
            end
        end
        if pushing == mine then pushing = nil end
        FW.hint('push', nil)
        StopAnimTask(cache.ped, PUSH[1], PUSH[2], 2.0)
    end)
end)

RegisterNetEvent('ms_firejob:med:release', function(netId)
    pushing = nil
    local entity = FW.netEntity(netId, 1000)
    if not entity or not FW.control(entity) then return end
    DetachEntity(entity, true, false)
    local h = GetEntityHeading(entity)
    SetEntityRotation(entity, 0.0, 0.0, h, 2, true)
    setHandle(entity, false)
    settle(entity)
end)

RegisterNetEvent('ms_firejob:med:load', function(netId, vehicleNet, depth, height)
    pushing = nil
    local entity, vehicle = FW.netEntity(netId, 1000), FW.netEntity(vehicleNet, 1000)
    if not entity or not vehicle or not FW.control(entity) then return end
    DetachEntity(entity, true, false)
    setHandle(entity, false)
    AttachEntityToEntity(entity, vehicle, 0, 0.0, depth, height, 0.0, 0.0, 0.0, false, false, true, false, 2, true)
end)

-- ---------------------------------------------------------------------------
-- Patient
-- ---------------------------------------------------------------------------
RegisterNetEvent('ms_firejob:med:lie', function(netId, kind, index)
    CreateThread(function()
        local entity = FW.netEntity(netId, 3000)
        if not entity then return FW.request('med', 'up', netId) end
        local mine = { net = netId, kind = kind, entity = entity }
        lying = mine
        local pose = kind == 'wheelchair' and cfg.wheelchair.pose or cfg.stretcher.poses[index]
        ClearPedTasksImmediately(cache.ped)
        AttachEntityToEntity(cache.ped, entity, 0, pose.offset.x, pose.offset.y, pose.offset.z, 0.0, 0.0, pose.heading, false, false, false, false, 2, true)
        local roll = kind == 'wheelchair' and cfg.wheelchair.patientMayRoll
        FW.hint('lie', roll and '[X] Aufstehen  \n[Pfeiltasten] Rollen' or '[X] Aufstehen')
        while lying == mine and DoesEntityExist(entity) do
            Wait(0)
            for _, control in ipairs({ 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 73, 75, 140, 141, 142, 257 }) do DisableControlAction(0, control, true) end
            if not IsEntityDead(cache.ped) and not IsEntityPlayingAnim(cache.ped, pose.dict, pose.clip, 3) then FW.anim(cache.ped, pose.dict, pose.clip, 1) end
            if roll and not (state(entity) or {}).pusher then
                local forward = (IsControlPressed(0, 172) and 1 or 0) - (IsControlPressed(0, 173) and 0.6 or 0)
                local turn = (IsControlPressed(0, 174) and 1 or 0) - (IsControlPressed(0, 175) and 1 or 0)
                if (forward ~= 0 or turn ~= 0) and (NetworkHasControlOfEntity(entity) or NetworkRequestControlOfEntity(entity)) then
                    -- das Modell schaut nach hinten, deshalb -Y
                    local to = GetOffsetFromEntityInWorldCoords(entity, 0.0, -forward * 0.9 * GetFrameTime(), 0.0)
                    local found, z = GetGroundZFor_3dCoord(to.x, to.y, to.z + 1.0, false)
                    if found and math.abs(z - to.z) < 1.0 then
                        SetEntityHeading(entity, GetEntityHeading(entity) + turn * 45.0 * GetFrameTime())
                        SetEntityCoordsNoOffset(entity, to.x, to.y, to.z, false, false, false)
                    end
                end
            end
            if IsDisabledControlJustPressed(0, 73) then
                FW.request('med', 'up', netId)
                Wait(400)
            end
        end
        FW.hint('lie', nil)
        if lying == mine then lying = nil end
        if IsEntityAttached(cache.ped) then
            local spot = DoesEntityExist(entity) and GetOffsetFromEntityInWorldCoords(entity, 1.0, 0.0, 0.0) or GetEntityCoords(cache.ped)
            DetachEntity(cache.ped, true, false)
            local found, z = GetGroundZFor_3dCoord(spot.x, spot.y, spot.z + 1.0, false)
            SetEntityCoords(cache.ped, spot.x, spot.y, found and z or spot.z - 0.5, false, false, false, false)
        end
        if not IsEntityDead(cache.ped) then ClearPedTasks(cache.ped) end
    end)
end)

RegisterNetEvent('ms_firejob:med:up', function() lying = nil end)

-- ---------------------------------------------------------------------------
-- Krücken
-- ---------------------------------------------------------------------------
RegisterNetEvent('ms_firejob:med:crutch', function(on)
    if crutch == on then return end
    crutch = on
    if not on then return ResetPedMovementClipset(cache.ped, 0.5) end
    CreateThread(function()
        local clipset, refresh = cfg.crutch.clipset, 0
        while crutch do
            Wait(0)
            DisableControlAction(0, 21, true)
            DisableControlAction(0, 22, true)
            if GetGameTimer() > refresh then
                refresh = GetGameTimer() + 2000
                if GetPedMovementClipset(cache.ped) ~= joaat(clipset) and pcall(lib.requestAnimSet, clipset, 5000) then SetPedMovementClipset(cache.ped, clipset, 0.5) end
            end
        end
    end)
end)

RegisterNetEvent('ms_firejob:med:prescribe', function()
    Inv.close()
    local target = nearestPerson(3.0)
    if not target then return FW.notify('error', 'Es ist niemand nah genug.') end
    if (Player(target).state.ms_firejob_props or {}).crutch then return FW.request('med', 'crutch', target) end
    local range = cfg.crutch.minutes
    local input = lib.inputDialog('Krücken anpassen', { { type = 'slider', label = 'Dauer in Minuten', min = range[1], max = range[2], step = 5, default = cfg.crutch.default } })
    if input then FW.request('med', 'crutch', target, input[1]) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    if crutch then ResetPedMovementClipset(cache.ped, 0.0) end
    if pushing and DoesEntityExist(pushing.entity) then DetachEntity(pushing.entity, true, false) end
    if lying then DetachEntity(cache.ped, true, false) ClearPedTasks(cache.ped) end
end)
