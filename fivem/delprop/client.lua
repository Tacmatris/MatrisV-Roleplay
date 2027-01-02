local KEY_DELETE <const> = 38  -- E
local KEY_EXIT <const> = 194   -- Rücktaste
local RAY_FLAGS <const> = 1 | 16 | 256 -- Welt, Objekte, Vegetation

-- Nur Props in der Nähe werden ausgeblendet, damit auch lange Listen kein Problem sind.
local HIDE_DISTANCE <const> = 600.0
local UNHIDE_DISTANCE <const> = 700.0
local SWEEP_DISTANCE <const> = 100.0

local props = {} -- [id] = { id, model, name, coords, hidden }
local selecting = false

AddTextEntry('DELPROP_HELP', '~a~~n~~INPUT_PICKUP~ Löschen~n~~INPUT_FRONTEND_RRIGHT~ Beenden')

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

---------------------------------------------------------------- Ausblenden

local function setHidden(prop, hidden)
    if prop.hidden == hidden then return end
    prop.hidden = hidden
    local c = prop.coords
    if hidden then
        CreateModelHide(c.x, c.y, c.z, Config.Radius, prop.model, true)
    else
        RemoveModelHide(c.x, c.y, c.z, Config.Radius, prop.model, false)
    end
end

-- CreateModelHide wirkt auf Props der Map. Von Scripts gespawnte Props am selben
-- Platz werden hier gelöscht.
local function sweep(prop)
    local c = prop.coords
    local obj = GetClosestObjectOfType(c.x, c.y, c.z, Config.Radius, prop.model, false, false, false)
    if obj == 0 or not IsEntityVisible(obj) or IsEntityAttached(obj) then return end
    -- Netzwerk-Props löscht nur der Client, dem sie gerade gehören.
    if NetworkGetEntityIsNetworked(obj) and not NetworkHasControlOfEntity(obj) then return end

    SetEntityAsMissionEntity(obj, true, true)
    DeleteEntity(obj)
    if DoesEntityExist(obj) then
        SetEntityVisible(obj, false, false)
        SetEntityCollision(obj, false, false)
    end
end

local function addProp(data)
    props[data.id] = {
        id = data.id, model = data.model, name = data.name,
        coords = vector3(data.x, data.y, data.z), hidden = false,
    }
end

CreateThread(function()
    TriggerServerEvent('delprop:request')
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, prop in pairs(props) do
            local dist = #(pos - prop.coords)
            if dist < HIDE_DISTANCE then
                setHidden(prop, true)
            elseif dist > UNHIDE_DISTANCE then
                setHidden(prop, false)
            end
            if dist < SWEEP_DISTANCE then sweep(prop) end
        end
        Wait(500)
    end
end)

---------------------------------------------------------------- Auswahl

local function aimedProp()
    local from, rot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    local dir = vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    local to = from + dir * Config.AimDistance

    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, RAY_FLAGS, PlayerPedId(), 4)
    local _, _, _, _, entity = GetShapeTestResult(ray)
    if entity and entity ~= 0 and GetEntityType(entity) == 3 and not IsEntityAttached(entity) then
        return entity
    end
end

local function propName(entity)
    local name = GetEntityArchetypeName(entity)
    return name and name ~= '' and name or tostring(GetEntityModel(entity))
end

local function startSelection()
    selecting = true
    local target
    SetEntityDrawOutlineColor(255, 40, 40, 255)

    while selecting do
        local entity = aimedProp()
        if entity ~= target then
            if target and DoesEntityExist(target) then SetEntityDrawOutline(target, false) end
            if entity then SetEntityDrawOutline(entity, true) end
            target = entity
        end

        BeginTextCommandDisplayHelp('DELPROP_HELP')
        AddTextComponentSubstringPlayerName(target and propName(target) or 'Kein löschbarer Prop im Visier')
        EndTextCommandDisplayHelp(0, false, false, -1)

        DisableControlAction(0, KEY_DELETE, true)
        DisableControlAction(0, KEY_EXIT, true)
        if IsDisabledControlJustPressed(0, KEY_EXIT) then
            selecting = false
        elseif target and IsDisabledControlJustPressed(0, KEY_DELETE) then
            local c = GetEntityCoords(target)
            TriggerServerEvent('delprop:add', GetEntityModel(target), propName(target), c.x, c.y, c.z)
        end
        Wait(0)
    end

    if target and DoesEntityExist(target) then SetEntityDrawOutline(target, false) end
    ClearAllHelpMessages()
end

---------------------------------------------------------------- Events

RegisterNetEvent('delprop:notify', notify)

RegisterNetEvent('delprop:toggle', function()
    if selecting then
        selecting = false
    else
        startSelection()
    end
end)

RegisterNetEvent('delprop:sync', function(list)
    for _, prop in pairs(props) do setHidden(prop, false) end
    props = {}
    for _, data in ipairs(list) do addProp(data) end
end)

RegisterNetEvent('delprop:added', addProp)

RegisterNetEvent('delprop:removed', function(id)
    if not props[id] then return end
    setHidden(props[id], false)
    props[id] = nil
end)

RegisterNetEvent('delprop:undoNearest', function()
    local pos = GetEntityCoords(PlayerPedId())
    local nearest, best = nil, Config.UndoDistance
    for id, prop in pairs(props) do
        local dist = #(pos - prop.coords)
        if dist <= best then nearest, best = id, dist end
    end
    if not nearest then return notify('Kein gelöschter Prop in der Nähe.') end
    TriggerServerEvent('delprop:restore', nearest)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, prop in pairs(props) do setHidden(prop, false) end
end)
