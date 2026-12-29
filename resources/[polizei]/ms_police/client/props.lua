-- Aufgestellte Gegenstände: Jeder Client stellt sie selbst auf, keine Netzwerk-Objekte

-- Stellt ein Modell auf, sobald man in die Nähe kommt, und hängt die ox_target-Optionen daran.
-- effect(object) startet einen Effekt und gibt eine Funktion zurück, die ihn beendet.
-- Gibt eine Funktion zurück, die alles wieder entfernt.
local standing = {}
local objects = {}   -- [Objekt] = true

-- Dünne und kleine Modelle trifft ox_target kaum. Eine Zone um das Objekt fängt den Blick daneben auf,
-- schaut man genau auf ein aufgestelltes Objekt, zählt nur dieses.
local function addZone(object, model, options)
    local low, high = GetModelDimensions(model)
    local size, middle = high - low, (low + high) / 2
    local around = {}
    for i, option in ipairs(options) do
        local copy = {}
        for key, value in pairs(option) do copy[key] = value end
        copy.canInteract = function(entity, ...)
            return not objects[entity or 0] and (not option.canInteract or option.canInteract(entity, ...))
        end
        around[i] = copy
    end
    return exports.ox_target:addSphereZone({
        coords = GetOffsetFromEntityInWorldCoords(object, middle.x, middle.y, middle.z),
        radius = math.max(0.5, math.min(1.2, math.max(size.x, size.y, size.z) / 2)),
        options = around,
    })
end

function Police.stand(modelName, coords, heading, options, effect)
    local entry = {}
    standing[entry] = true

    local function delete()
        if not entry.object then return end
        if entry.stop then entry.stop() end
        if entry.zone then exports.ox_target:removeZone(entry.zone, true) end
        exports.ox_target:removeLocalEntity(entry.object)
        objects[entry.object] = nil
        DeleteEntity(entry.object)
        entry.object, entry.stop, entry.zone = nil, nil, nil
    end

    local function create()
        local model = Police.model(modelName)
        if not model or not standing[entry] or not entry.inside or entry.object then return end
        local object = CreateObjectNoOffset(model, coords.x, coords.y, coords.z - 0.98, false, false, false)
        entry.object, objects[object] = object, true
        SetEntityHeading(object, heading)
        FreezeEntityPosition(object, true)
        SetModelAsNoLongerNeeded(model)
        exports.ox_target:addLocalEntity(object, options)
        entry.stop = effect and effect(object, model)
        -- Weit weg fehlt noch die Kollision der Straße, dann klappt es erst beim Näherkommen
        while entry.object == object and not PlaceObjectOnGroundProperly(object) do Wait(500) end
        if entry.object ~= object then return end
        FreezeEntityPosition(object, true)
        entry.zone = addZone(object, model, options)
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
        if entry.stop then entry.stop() end
        if entry.object then DeleteEntity(entry.object) end
    end
end)

-- ---------------------------------------------------------------------------
-- Absperrungen, Kegel, Scheinwerfer und Fackeln
-- ---------------------------------------------------------------------------
local cfg = Config.Props
local props = {}   -- [id] = Funktion zum Entfernen

-- Brennende Fackel: Funken, Rauch und flackerndes Licht
local function burn(object, model)
    local fx, burning = nil, true
    local flame = cfg.flame
    local _, high = GetModelDimensions(model)
    CreateThread(function()
        if not pcall(lib.requestNamedPtfxAsset, flame.asset, 5000) then return end
        while burning and DoesEntityExist(object) do
            local coords = GetEntityCoords(object)
            local near = #(coords - GetEntityCoords(cache.ped)) < flame.lightDistance
            if not fx or not DoesParticleFxLoopedExist(fx) then
                UseParticleFxAsset(flame.asset)
                fx = StartParticleFxLoopedOnEntity(flame.name, object, 0.0, 0.0, high.z, 0.0, 0.0, 0.0, flame.scale, false, false, false)
            end
            if near then
                DrawLightWithRange(coords.x, coords.y, coords.z + high.z + 0.2, 255, 60, 30, 7.0, 2.0 + math.random() * 1.5)
            end
            Wait(near and 0 or 500)
        end
        if fx then StopParticleFxLooped(fx, false) end
        RemoveNamedPtfxAsset(flame.asset)
    end)
    return function()
        burning = false
        if fx then StopParticleFxLooped(fx, false) end
        fx = nil
    end
end

local function pickup(id, label)
    if not Police.progress(('%s aufheben'):format(label), cfg.pickupTime, { dict = 'pickup_object', clip = 'pickup_low', flag = 1 }) then return end
    local ok, message = lib.callback.await('ms_police:props:pickup', false, id)
    if not ok then Police.notify('error', message) end
end

local function add(data)
    local look = cfg.items[data.item]
    if props[data.id] or not look then return end
    props[data.id] = Police.stand(look.model, data.coords, data.heading, {
        {
            name = 'ms_police_prop',
            icon = 'fa-solid fa-hand',
            label = ('%s aufheben'):format(look.label),
            distance = 2.5,
            canInteract = function() return not cfg.policeOnly or Police.isOfficer() end,
            onSelect = function() pickup(data.id, look.label) end,
        },
    }, look.burns and burn or nil)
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
