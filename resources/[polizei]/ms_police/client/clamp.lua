-- Parkkralle: Der Zustand steht am Fahrzeug. Jeder Client zeigt die Kralle selbst an, der Fahrer kommt nicht vom Fleck.
local cfg = Config.Clamp
local shown = {}      -- [Fahrzeug] = Objekt oder false, wenn es das Modell nicht gibt
local blocking = false

local function clamped(vehicle)
    return Entity(vehicle).state.ms_police_clamp == true
end

local function show(vehicle)
    shown[vehicle] = false
    local model = Police.model(cfg.model)
    if not model or not DoesEntityExist(vehicle) then return end
    local c = GetEntityCoords(vehicle)
    local object = CreateObjectNoOffset(model, c.x, c.y, c.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    local bone = GetEntityBoneIndexByName(vehicle, 'wheel_lf')
    AttachEntityToEntity(object, vehicle, bone ~= -1 and bone or 0, cfg.offset.x, cfg.offset.y, cfg.offset.z,
        cfg.rot.x, cfg.rot.y, cfg.rot.z, false, false, false, false, 2, true)
    shown[vehicle] = object
end

local function hide(vehicle)
    local object = shown[vehicle]
    shown[vehicle] = nil
    if object and DoesEntityExist(object) then DeleteEntity(object) end
end

local function block(vehicle)
    if blocking then return end
    blocking = true
    Police.notify('error', 'An deinem Rad hängt eine Parkkralle. Nur die Polizei kann sie lösen.', 'Parkkralle')
    CreateThread(function()
        while cache.vehicle == vehicle and cache.seat == -1 and DoesEntityExist(vehicle) and clamped(vehicle) do
            for _, control in ipairs({ 71, 72, 76, 136, 137 }) do DisableControlAction(0, control, true) end -- Gas, Bremse, Handbremse, Pedale
            SetVehicleHandbrake(vehicle, true)
            SetVehicleEngineOn(vehicle, false, true, true)
            Wait(0)
        end
        if DoesEntityExist(vehicle) then
            SetVehicleHandbrake(vehicle, false)
            SetVehicleEngineOn(vehicle, false, true, false) -- false am Ende: springt beim Gasgeben wieder von selbst an
        end
        blocking = false
    end)
end

CreateThread(function()
    while true do
        Wait(700)
        for _, vehicle in ipairs(GetGamePool('CVehicle')) do
            if NetworkGetEntityIsNetworked(vehicle) and clamped(vehicle) then
                if shown[vehicle] == nil then show(vehicle) end
                if cache.vehicle == vehicle and cache.seat == -1 then block(vehicle) end
            elseif shown[vehicle] ~= nil then
                hide(vehicle)
            end
        end
        for vehicle in pairs(shown) do
            if not DoesEntityExist(vehicle) then hide(vehicle) end
        end
    end
end)

local function send(event)
    return function(data) TriggerServerEvent(event, NetworkGetNetworkIdFromEntity(data.entity)) end
end

local function canUse(entity)
    return not cache.vehicle and Police.isOfficer() and NetworkGetEntityIsNetworked(entity) and clamped(entity)
end

exports.ox_target:addGlobalVehicle({
    {
        name = 'ms_police_clamp_remove', icon = 'fa-solid fa-lock-open', label = 'Parkkralle lösen', distance = 2.5,
        canInteract = canUse, onSelect = send('ms_police:clamp:remove'),
    },
    {
        name = 'ms_police_clamp_tow', icon = 'fa-solid fa-truck-pickup', label = 'Abschleppen lassen', distance = 2.5,
        canInteract = canUse, onSelect = send('ms_police:clamp:tow'),
    },
})

-- Formular von jg-advancedgarages, wie /iv
RegisterNetEvent('ms_police:clamp:form', function()
    TriggerEvent('jg-advancedgarages:client:show-impound-form')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for vehicle in pairs(shown) do hide(vehicle) end
    if blocking and cache.vehicle then
        SetVehicleHandbrake(cache.vehicle, false)
        SetVehicleEngineOn(cache.vehicle, false, true, false)
    end
end)
