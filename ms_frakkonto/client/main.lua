local ESX
local playerJob

Points = {}        -- [id] = Punkt vom Server
SpawnedProps = {}  -- [entity] = Punkt-ID

local handles = {} -- [id] = { zone = ..., spawner = ..., entity = ... }

---------------------------------------------------------------------
-- Ein- und Auszahlen
---------------------------------------------------------------------

local function canWithdraw(vault)
    return playerJob and playerJob.name == vault.job and playerJob.grade >= vault.grade
end

local function openDialog(point, action)
    local vault = Vaults[point.vault]
    local description

    if action == 'withdraw' then
        local balance = lib.callback.await('ms_frakkonto:getBalance', false, point.id)
        if not balance then return ESX.ShowNotification('Keine Berechtigung.') end
        description = 'Kontostand: ' .. FormatMoney(balance)
    end

    local input = lib.inputDialog(vault.label, {
        {
            type = 'number',
            label = ActionLabels[action] .. ' ($)',
            description = description,
            icon = 'dollar-sign',
            min = 1,
            required = true
        }
    })
    if not input or not input[1] then return end

    TriggerServerEvent('ms_frakkonto:transaction', point.id, action, input[1])
end

---------------------------------------------------------------------
-- Target
---------------------------------------------------------------------

local function optionName(id, action)
    return ('ms_frakkonto:%s:%s'):format(id, action)
end

local function buildOptions(point)
    local vault = Vaults[point.vault]
    local coords = vector3(point.x, point.y, point.z)
    local options = {}

    -- Bei markierten Props darf nur genau dieses eine Prop reagieren
    local function isRightEntity(entity)
        return point.type ~= 'mark' or #(GetEntityCoords(entity) - coords) < 0.5
    end

    if ActionAllowed(point.action, 'deposit') then
        options[#options + 1] = {
            name = optionName(point.id, 'deposit'),
            icon = 'fa-solid fa-money-bill-transfer',
            label = 'Einzahlen: ' .. vault.label,
            distance = Config.TargetDistance,
            canInteract = isRightEntity,
            onSelect = function() openDialog(point, 'deposit') end
        }
    end

    if ActionAllowed(point.action, 'withdraw') then
        options[#options + 1] = {
            name = optionName(point.id, 'withdraw'),
            icon = 'fa-solid fa-sack-dollar',
            label = 'Auszahlen: ' .. vault.label,
            distance = Config.TargetDistance,
            canInteract = function(entity)
                return canWithdraw(vault) and isRightEntity(entity)
            end,
            onSelect = function() openDialog(point, 'withdraw') end
        }
    end

    return options
end

---------------------------------------------------------------------
-- Punkte
---------------------------------------------------------------------

local function despawnProp(handle)
    handle.active = false
    if not handle.entity then return end
    exports.ox_target:removeLocalEntity(handle.entity)
    SpawnedProps[handle.entity] = nil
    if DoesEntityExist(handle.entity) then DeleteEntity(handle.entity) end
    handle.entity = nil
end

local function spawnProp(point, handle)
    handle.active = true

    CreateThread(function()
        local model = joaat(point.model)
        if not IsModelInCdimage(model) then
            return print(('^3[ms_frakkonto] Prop "%s" (Punkt %s) gibt es nicht^0'):format(point.model, point.id))
        end

        lib.requestModel(model, 10000)
        -- Während des Ladens kann der Spieler weggegangen oder der Punkt gelöscht worden sein
        if not handle.active or handle.entity then return end

        local entity = CreateObjectNoOffset(model, point.x, point.y, point.z, false, false, false)
        SetEntityHeading(entity, point.heading)
        FreezeEntityPosition(entity, true)
        SetEntityInvincible(entity, true)
        SetModelAsNoLongerNeeded(model)

        handle.entity = entity
        SpawnedProps[entity] = point.id
        exports.ox_target:addLocalEntity(entity, buildOptions(point))
    end)
end

local function removePoint(id)
    local point, handle = Points[id], handles[id]
    if not point then return end

    if point.type == 'zone' then
        exports.ox_target:removeZone(handle.zone)
    elseif point.type == 'mark' then
        exports.ox_target:removeModel(point.model, { optionName(id, 'deposit'), optionName(id, 'withdraw') })
    else
        handle.spawner:remove()
        despawnProp(handle)
    end

    Points[id], handles[id] = nil, nil
end

local function setPoint(point)
    removePoint(point.id)
    if not Vaults[point.vault] then return end

    -- Natives brauchen Kommazahlen
    for _, key in ipairs({ 'x', 'y', 'z', 'heading' }) do point[key] = point[key] + 0.0 end

    local handle = {}
    Points[point.id], handles[point.id] = point, handle

    if point.type == 'zone' then
        handle.zone = exports.ox_target:addSphereZone({
            coords = vector3(point.x, point.y, point.z),
            radius = Config.ZoneRadius,
            options = buildOptions(point)
        })
    elseif point.type == 'mark' then
        exports.ox_target:addModel(point.model, buildOptions(point))
    else
        handle.spawner = lib.points.new({
            coords = vector3(point.x, point.y, point.z),
            distance = Config.PropSpawnDistance,
            onEnter = function() spawnProp(point, handle) end,
            onExit = function() despawnProp(handle) end
        })
    end
end

RegisterNetEvent('ms_frakkonto:setPoint', setPoint)
RegisterNetEvent('ms_frakkonto:removePoint', removePoint)

RegisterNetEvent('esx:playerLoaded', function(data)
    playerJob = data and data.job or playerJob
end)

RegisterNetEvent('esx:setJob', function(job)
    playerJob = job
end)

CreateThread(function()
    ESX = LoadESX()
    local data = ESX.GetPlayerData()
    playerJob = playerJob or data and data.job

    for _, point in ipairs(lib.callback.await('ms_frakkonto:getPoints', false) or {}) do
        if not Points[point.id] then setPoint(point) end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    -- Zonen und Optionen räumt ox_target selbst auf
    for entity in pairs(SpawnedProps) do
        if DoesEntityExist(entity) then DeleteEntity(entity) end
    end
end)
