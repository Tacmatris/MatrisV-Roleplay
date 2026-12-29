-- Aufgestellte Gegenstände: Jeder Client stellt sie selbst auf, keine Netzwerk-Objekte

-- Stellt ein Modell auf, sobald man in die Nähe kommt, und hängt die ox_target-Optionen daran.
-- Gibt eine Funktion zurück, die alles wieder entfernt.
local standing = {}
function Police.stand(modelName, coords, heading, options)
    local entry = {}
    standing[entry] = true

    local function delete()
        if not entry.object then return end
        exports.ox_target:removeLocalEntity(entry.object)
        DeleteEntity(entry.object)
        entry.object = nil
    end

    local function create()
        local model = Police.model(modelName)
        if not model or not standing[entry] or not entry.inside or entry.object then return end
        local object = CreateObjectNoOffset(model, coords.x, coords.y, coords.z - 0.98, false, false, false)
        entry.object = object
        SetEntityHeading(object, heading)
        FreezeEntityPosition(object, true)
        SetModelAsNoLongerNeeded(model)
        exports.ox_target:addLocalEntity(object, options)
        -- Weit weg fehlt noch die Kollision der Straße, dann klappt es erst beim Näherkommen
        while entry.object == object and not PlaceObjectOnGroundProperly(object) do Wait(500) end
        if entry.object == object then FreezeEntityPosition(object, true) end
    end

    local point = lib.points.new({ coords = vec3(coords.x, coords.y, coords.z), distance = 120.0 })
    function point:onEnter()
        entry.inside = true
        CreateThread(create)
    end
    function point:onExit()
        entry.inside = false
        delete()
    end

    return function()
        standing[entry] = nil
        point:remove()
        delete()
    end
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for entry in pairs(standing) do
        if entry.object then DeleteEntity(entry.object) end
    end
end)

-- ---------------------------------------------------------------------------
-- Absperrungen, Kegel und Scheinwerfer
-- ---------------------------------------------------------------------------
local cfg = Config.Props
local props = {}   -- [id] = Funktion zum Entfernen

local function pickup(id, label)
    if not Police.progress(('%s abbauen'):format(label), cfg.pickupTime, { dict = 'pickup_object', clip = 'pickup_low', flag = 1 }) then return end
    local ok, message = lib.callback.await('ms_police:props:pickup', false, id)
    if not ok then Police.notify('error', message) end
end

local function add(data)
    local look = cfg.items[data.item]
    if props[data.id] or not look then return end
    props[data.id] = Police.stand(look.model, data.coords, data.heading, {
        {
            name = 'ms_police_prop',
            icon = 'fa-solid fa-road-barrier',
            label = ('%s abbauen'):format(look.label),
            distance = 2.0,
            canInteract = function() return not cfg.policeOnly or Police.isOfficer() end,
            onSelect = function() pickup(data.id, look.label) end,
        },
    })
end

-- Mehrere hintereinander, bis man abbricht oder keine mehr dabei hat
RegisterNetEvent('ms_police:props:deploy', function(item)
    local look = cfg.items[item]
    if not look or cache.vehicle or lib.progressActive() or Police.placing() then return end
    exports.ox_inventory:closeInventory()
    local heading
    while true do
        local at = Police.place(look.label, 'object', look.model, { heading = heading, reach = cfg.reach })
        if not at then return end
        heading = at.w
        if not Police.progress(('%s aufstellen'):format(look.label), cfg.placeTime, { dict = 'pickup_object', clip = 'putdown_low', flag = 1 }) then return end
        local ok, message, left = lib.callback.await('ms_police:props:place', false, item, vec3(at.x, at.y, at.z), heading)
        if not ok then return Police.notify('error', message or 'Das hat nicht geklappt.') end
        if not left then return end
    end
end)

RegisterNetEvent('ms_police:props:add', add)
RegisterNetEvent('ms_police:props:remove', function(id)
    if props[id] then props[id]() end
    props[id] = nil
end)

CreateThread(function()
    for _, data in ipairs(lib.callback.await('ms_police:props:list', false) or {}) do add(data) end
end)
