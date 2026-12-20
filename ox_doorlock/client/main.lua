if not LoadResourceFile(cache.resource, 'web/build/index.html') then
    error(
    'Unable to load UI. Build ox_doorlock or download the latest release.\n	^3https://github.com/overextended/ox_doorlock/releases/latest/download/ox_doorlock.zip^0')
end

if not lib.checkDependency('ox_lib', '3.30.4', true) then return end

local RedM = require 'client.redm'

---Returns the door leaves (one for a single door, two for a double door).
local function getLeaves(door)
    return door.doors or { door }
end

local function applyDoorState(door)
    local leaves = getLeaves(door)

    for i = 1, #leaves do
        RedM.apply(leaves[i], door.state, door)
    end
end

local function createDoor(door)
    door.zone = RedM.zoneText(door.coords)
    applyDoorState(door)
end

local nearbyDoors = {}
local Entity = Entity

lib.callback('ox_doorlock:getDoors', false, function(data)
    doors = data

    for _, door in pairs(data) do
        createDoor(door)
    end

    while true do
        table.wipe(nearbyDoors)
        local coords = GetEntityCoords(cache.ped)

        for _, door in pairs(doors) do
            local double = door.doors
            door.distance = #(coords - door.coords)

            if double then
                if door.distance < 80 then
                    for i = 1, 2 do
                        if not double[i].entity and IsModelValid(double[i].model) then
                            local entity = GetClosestObjectOfType(double[i].coords.x, double[i].coords.y,
                                double[i].coords.z, 1.0, double[i].model, false, false, false)

                            if entity ~= 0 then
                                double[i].entity = entity
                                Entity(entity).state.doorId = door.id
                                RedM.apply(double[i], door.state, door)
                            end
                        end
                    end

                    if door.distance < 20 then
                        nearbyDoors[#nearbyDoors + 1] = door
                    end
                else
                    for i = 1, 2 do
                        double[i].entity = nil
                    end
                end
            elseif door.distance < 80 then
                if not door.entity and IsModelValid(door.model) then
                    local entity = GetClosestObjectOfType(door.coords.x, door.coords.y, door.coords.z, 1.0, door.model,
                        false, false, false)

                    if entity ~= 0 then
                        local min, max = GetModelDimensions(door.model)
                        local points = {
                            GetOffsetFromEntityInWorldCoords(entity, min.x, min.y, min.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, min.x, min.y, max.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, min.x, max.y, max.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, min.x, max.y, min.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, max.x, min.y, min.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, max.x, min.y, max.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, max.x, max.y, max.z).xy,
                            GetOffsetFromEntityInWorldCoords(entity, max.x, max.y, min.z).xy
                        }

                        local centroid = vec2(0, 0)

                        for i = 1, 8 do
                            centroid += points[i]
                        end

                        centroid = centroid / 8
                        door.coords = vec3(centroid.x, centroid.y, door.coords.z)
                        door.entity = entity
                        Entity(entity).state.doorId = door.id
                        RedM.apply(door, door.state, door)
                    end
                end

                if door.distance < 20 then
                    nearbyDoors[#nearbyDoors + 1] = door
                end
            elseif door.entity then
                door.entity = nil
            end
        end

        Wait(500)
    end
end)

RegisterNetEvent('ox_doorlock:setState', function(id, state, source, data)
    if not doors then return end

    if data then
        doors[id] = data
        createDoor(data)

        if NuiHasLoaded then
            SendNuiMessage(json.encode({
                action = 'updateDoorData',
                data = data
            }))
        end
    end

    if Config.Notify and source == cache.serverId then
        if state == 0 then
            lib.notify({
                type = 'success',
                icon = 'unlock',
                description = locale('unlocked_door')
            })
        else
            lib.notify({
                type = 'success',
                icon = 'lock',
                description = locale('locked_door')
            })
        end
    end

    local door = data or doors[id]
    door.state = state

    local leaves = getLeaves(door)

    for i = 1, #leaves do
        RedM.apply(leaves[i], door.state, door)
    end

    if door.state == 1 then
        for i = 1, #leaves do
            RedM.waitClosed(leaves[i])
        end
    end

    if door.state == state and door.distance and door.distance < 20 then
        -- RedM cannot load custom game audio banks, sounds are always played through NUI
        local volume = (Config.SoundVolume or 0.6) / math.max(door.distance / 2, 0.01)
        if volume > 1 then volume = 1 end
        local sound = state == 0 and door.unlockSound or door.lockSound or 'door-bolt-4'

        SendNUIMessage({
            action = 'playSound',
            data = {
                sound = sound,
                volume = volume
            }
        })
    end
end)

RegisterNetEvent('ox_doorlock:editDoorlock', function(id, data)
    if source == '' then return end

    local door = doors[id]
    local double = door.doors
    local doorState = data and data.state or 0

    if data then
        data.zone = door.zone or RedM.zoneText(door.coords)

        -- hacky method to resolve a bug with "closest door" by forcing a distance recalculation
        if door.distance < 20 then door.distance = 80 end
    elseif ClosestDoor?.id == id then
        ClosestDoor = nil
    end

    local leaves = getLeaves(door)

    if data then
        -- keep the found entities so the fallback (frozen door) can be applied straight away
        local newLeaves = getLeaves(data)

        for i = 1, #newLeaves do
            newLeaves[i].entity = newLeaves[i].entity or (leaves[i] and leaves[i].entity)
            RedM.apply(newLeaves[i], doorState, data)
        end
    else
        for i = 1, #leaves do
            RedM.release(leaves[i])

            if leaves[i].entity then
                Entity(leaves[i].entity).state.doorId = nil
            end
        end
    end

    doors[id] = data

    if NuiHasLoaded then
        SendNuiMessage(json.encode({
            action = 'updateDoorData',
            data = data or id
        }))
    end
end)

ClosestDoor = nil

lib.callback.register('ox_doorlock:inputPassCode', function()
    return ClosestDoor?.passcode and lib.inputDialog(locale('door_lock'), {
        {
            type = 'input',
            label = locale('passcode'),
            password = true,
            icon = 'lock'
        },
    })?[1]
end)

local lastTriggered = 0

local function useClosestDoor()
    if not ClosestDoor then return false end

    local gameTimer = GetGameTimer()

    if gameTimer - lastTriggered > 500 then
        lastTriggered = gameTimer
        TriggerServerEvent('ox_doorlock:setState', ClosestDoor.id, ClosestDoor.state == 1 and 0 or 1)
    end
end

CreateThread(function()
    local keyName = tostring(Config.InteractKey or 'G'):upper()
    local interactKey = RedM.resolveKey(Config.InteractKey or 'G')
    local lockDoor = locale('lock_door', keyName)
    local unlockDoor = locale('unlock_door', keyName)
    local showUI
    -- RDR3 has no SET_DRAW_ORIGIN, so 3D sprites are only drawn when the runtime provides it
    local drawSprite = SetDrawOrigin and Config.DrawSprite or nil

    if drawSprite then
        local sprite1 = drawSprite[0]?[1]
        local sprite2 = drawSprite[1]?[1]

        if sprite1 then
            RequestStreamedTextureDict(sprite1, true)
        end

        if sprite2 then
            RequestStreamedTextureDict(sprite2, true)
        end
    end

    local SetDrawOrigin = SetDrawOrigin
    local ClearDrawOrigin = ClearDrawOrigin
    local DrawSprite = drawSprite and DrawSprite

    while true do
        local num = #nearbyDoors

        if num > 0 then
            local ratio = drawSprite and (GetAspectRatio and GetAspectRatio(true) or (16 / 9))
            for i = 1, num do
                local door = nearbyDoors[i]

                if door.distance < door.maxDistance then
                    if door.distance < (ClosestDoor?.distance or 10) then
                        ClosestDoor = door
                    end

                    if drawSprite and not door.hideUi then
                        local sprite = drawSprite[door.state]

                        if sprite then
                            SetDrawOrigin(door.coords.x, door.coords.y, door.coords.z)
                            DrawSprite(sprite[1], sprite[2], sprite[3], sprite[4], sprite[5], sprite[6] * ratio,
                                sprite[7], sprite[8], sprite[9], sprite[10], sprite[11])
                            ClearDrawOrigin()
                        end
                    end
                end
            end
        else
            ClosestDoor = nil
        end

        if ClosestDoor and ClosestDoor.distance < ClosestDoor.maxDistance then
            if Config.DrawTextUI and not ClosestDoor.hideUi and ClosestDoor.state ~= showUI then
                lib.showTextUI(ClosestDoor.state == 0 and lockDoor or unlockDoor)
                showUI = ClosestDoor.state
            end

            if not PickingLock and (IsControlJustReleased(0, interactKey) or IsDisabledControlJustReleased(0, interactKey)) then
                useClosestDoor()
            end
        elseif showUI then
            lib.hideTextUI()
            showUI = nil
        end

        Wait(num > 0 and 0 or 500)
    end
end)

exports('useClosestDoor', useClosestDoor)
exports('getClosestDoor', function() return ClosestDoor end)
