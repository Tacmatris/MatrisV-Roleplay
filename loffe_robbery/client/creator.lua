local RAY_DISTANCE = 12.0
local placing = false
local ghost

local KEY_CONFIRM, KEY_CANCEL = 38, 194 -- E, Rücktaste
local KEY_UP, KEY_DOWN = 172, 173
local WHEEL_UP, WHEEL_DOWN = 15, 14
local BLOCKED_CONTROLS = { 14, 15, 16, 17, 24, 25, 27, 37, 38, 44, 140, 141, 142, 172, 173, 194, 257 }

local HINTS = {
    ped = { 'Verkäufer platzieren', 'Mausrad: drehen', 'Pfeil hoch/runter: Höhe', 'E: hier hinstellen', 'Rücktaste: abbrechen' },
    safe = { 'Tresor platzieren', 'Mausrad: drehen', 'Pfeil hoch/runter: Höhe', 'E: hier hinstellen', 'Rücktaste: abbrechen' },
    register = { 'Kasse auswählen', 'Kasse anschauen', 'E: diese Kasse ausrauben', 'Rücktaste: abbrechen' }
}

local function setCreatorVisible(visible)
    SendNUIMessage({ action = visible and 'showCreator' or 'hideCreator' })
    SetNuiFocus(visible, visible)
end

-- Strahl von der Kamera nach vorne
local function raycast(flags)
    local from = GetFinalRenderedCamCoord()
    local rot = GetFinalRenderedCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    local direction = vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    local to = from + direction * RAY_DISTANCE

    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, PlayerPedId(), 7)
    local _, hit, coords, _, entity = GetShapeTestResult(handle)
    if hit == 1 or hit == true then return coords, entity end
end

local function findRegister(coords, entity)
    for model in pairs(Config.Registers) do
        local object = GetClosestObjectOfType(coords.x, coords.y, coords.z, 1.0, joaat(model), false, false, false)
        if object ~= 0 then return object end
    end
    -- Kassen aus eigenen MLOs
    if entity and entity ~= 0 and GetEntityType(entity) == 3 then return entity end
end

local function blockControls()
    for _, control in ipairs(BLOCKED_CONTROLS) do DisableControlAction(0, control, true) end
    DisablePlayerFiring(PlayerId(), true)
end

local function removeGhost()
    if ghost and DoesEntityExist(ghost) then DeleteEntity(ghost) end
    ghost = nil
end

local function createGhost(kind, model)
    local hash = LoadModel(kind == 'ped' and Config.Shopkeeper or model)
    if not hash then return false end
    local coords = GetEntityCoords(PlayerPedId())
    if kind == 'ped' then
        ghost = CreatePed(4, hash, coords.x, coords.y, coords.z, 0.0, false, false)
        SetBlockingOfNonTemporaryEvents(ghost, true)
    else
        ghost = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)
    end
    SetModelAsNoLongerNeeded(hash)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    SetEntityAlpha(ghost, 190, false)
    return true, hash
end

-- Rückgabe: { x, y, z, h } bzw. { x, y, z, model } oder nil bei Abbruch
local function place(kind, model)
    local heading = (GetEntityHeading(PlayerPedId()) + 180.0) % 360.0
    local height, baseOffset = 0.0, 0.0

    if kind ~= 'register' then
        local ok, hash = createGhost(kind, model)
        if not ok then
            Notify('~r~Das Modell konnte nicht geladen werden.')
            return nil
        end
        if kind == 'safe' then baseOffset = -GetModelDimensions(hash).z end
    end

    while true do
        Wait(0)
        blockControls()
        if IsDisabledControlJustPressed(0, KEY_CANCEL) or IsPedDeadOrDying(PlayerPedId(), true) then return nil end

        local coords, entity = raycast(kind == 'register' and 17 or 1)

        if kind == 'register' then
            local register = coords and findRegister(coords, entity)
            if register then
                local pos = GetEntityCoords(register)
                DrawMarker(2, pos.x, pos.y, pos.z + 0.65, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.2, 0.2, 0.2, 214, 170, 84, 220, true, true, 2, false, nil, nil, false)
                if IsDisabledControlJustPressed(0, KEY_CONFIRM) then
                    return { x = pos.x, y = pos.y, z = pos.z, model = GetEntityModel(register) }
                end
            end
        elseif coords then
            if IsDisabledControlJustPressed(0, WHEEL_UP) then heading = (heading + 5.0) % 360.0 end
            if IsDisabledControlJustPressed(0, WHEEL_DOWN) then heading = (heading - 5.0) % 360.0 end
            if IsDisabledControlPressed(0, KEY_UP) then height = height + 0.005 end
            if IsDisabledControlPressed(0, KEY_DOWN) then height = height - 0.005 end

            local z = coords.z + baseOffset + height
            if kind == 'ped' then
                SetEntityCoords(ghost, coords.x, coords.y, z, false, false, false, false)
            else
                SetEntityCoordsNoOffset(ghost, coords.x, coords.y, z, false, false, false)
            end
            SetEntityHeading(ghost, heading)

            if IsDisabledControlJustPressed(0, KEY_CONFIRM) then
                return { x = coords.x, y = coords.y, z = z, h = heading }
            end
        end
    end
end

RegisterNetEvent('loffe_robbery:openCreator', function(data)
    if CreatorOpen or not ESX then return end
    CreatorOpen = true
    local coords = GetEntityCoords(PlayerPedId())
    data.action = 'openCreator'
    data.player = { x = coords.x, y = coords.y, z = coords.z }
    SendNUIMessage(data)
    SetNuiFocus(true, true)
end)

RegisterNUICallback('place', function(data, cb)
    cb('ok')
    if not CreatorOpen or placing or not HINTS[data.kind] then return end
    placing = true

    CreateThread(function()
        setCreatorVisible(false)
        SendNUIMessage({ action = 'hint', lines = HINTS[data.kind] })
        local result = place(data.kind, data.model)
        removeGhost()
        SendNUIMessage({ action = 'hint' })
        SendNUIMessage({ action = 'placed', kind = data.kind, result = result })
        setCreatorVisible(true)
        placing = false
    end)
end)

RegisterNUICallback('teleport', function(data, cb)
    cb('ok')
    if not CreatorOpen or type(data.x) ~= 'number' then return end
    -- einen Meter vor den Verkäufer, mit Blick zu ihm
    local heading = math.rad((data.h or 0) + 0.0)
    local me = PlayerPedId()
    SetEntityCoords(me, data.x - math.sin(heading) * 1.8, data.y + math.cos(heading) * 1.8, data.z + 0.0, false, false, false, false)
    SetEntityHeading(me, ((data.h or 0) + 180.0) % 360.0)
end)

RegisterNUICallback('saveStore', function(data, cb)
    ESX.TriggerServerCallback('loffe_robbery:saveStore', cb, data)
end)

RegisterNUICallback('deleteStore', function(data, cb)
    ESX.TriggerServerCallback('loffe_robbery:deleteStore', cb, data.id)
end)

RegisterNUICallback('closeCreator', function(_, cb)
    cb('ok')
    CreatorOpen = false
    SetNuiFocus(false, false)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    removeGhost()
    if CreatorOpen then SetNuiFocus(false, false) end
end)
