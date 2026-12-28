-- Absperrungen, Kegel und Scheinwerfer: Jeder Client stellt sie selbst auf, keine Netzwerk-Objekte
local cfg = Config.Props
local props = {}   -- [id] = { point, object }

local function pickup(id, label)
    if not Police.progress(('%s abbauen'):format(label), cfg.pickupTime, { dict = 'pickup_object', clip = 'pickup_low', flag = 1 }) then return end
    local ok, message = lib.callback.await('ms_police:props:pickup', false, id)
    if not ok then Police.notify('error', message) end
end

local function delete(prop)
    if not prop.object then return end
    exports.ox_target:removeLocalEntity(prop.object)
    DeleteEntity(prop.object)
    prop.object = nil
end

local function create(prop, data)
    local look = cfg.items[data.item]
    local model = Police.model(look.model)
    if not model or props[data.id] ~= prop or not prop.inside or prop.object then return end

    local object = CreateObjectNoOffset(model, data.coords.x, data.coords.y, data.coords.z - 0.98, false, false, false)
    prop.object = object
    SetEntityHeading(object, data.heading)
    FreezeEntityPosition(object, true)
    SetModelAsNoLongerNeeded(model)
    exports.ox_target:addLocalEntity(object, {
        {
            name = 'ms_police_prop',
            icon = 'fa-solid fa-road-barrier',
            label = ('%s abbauen'):format(look.label),
            distance = 2.0,
            canInteract = function() return not cfg.policeOnly or Police.isOfficer() end,
            onSelect = function() pickup(data.id, look.label) end,
        },
    })

    -- Weit weg fehlt noch die Kollision der Straße, dann klappt es erst beim Näherkommen
    while prop.object == object and not PlaceObjectOnGroundProperly(object) do Wait(500) end
    if prop.object == object then FreezeEntityPosition(object, true) end
end

local function add(data)
    if props[data.id] or not cfg.items[data.item] then return end
    local prop = {}
    props[data.id] = prop
    prop.point = lib.points.new({ coords = data.coords, distance = 120.0 })
    function prop.point:onEnter()
        prop.inside = true
        CreateThread(function() create(prop, data) end)
    end
    function prop.point:onExit()
        prop.inside = false
        delete(prop)
    end
end

RegisterNetEvent('ms_police:props:add', add)
RegisterNetEvent('ms_police:props:remove', function(id)
    local prop = props[id]
    if not prop then return end
    props[id] = nil
    prop.point:remove()
    delete(prop)
end)

CreateThread(function()
    for _, data in ipairs(lib.callback.await('ms_police:props:list', false) or {}) do add(data) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, prop in pairs(props) do
        if prop.object then DeleteEntity(prop.object) end
    end
end)
