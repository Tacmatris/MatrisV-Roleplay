-- Platzierbare Objekte (Client): Props werden nur in Reichweite lokal gespawnt.
Placeables = { kinds = {}, objects = {} }

--- def = { model, label, options = function(obj) -> targetOptions, beforePlace = function() -> extra|false,
---         onSpawn(obj), onDespawn(obj), onUpdate(obj) }
function Placeables.registerKind(kind, def)
    Placeables.kinds[kind] = def
end

local function pickupOption(obj, def)
    return {
        name = 'fz_pickup', label = _L('place_pickup', def.label), icon = 'hand',
        onSelect = function()
            if lib.progressBar({ duration = 2500, label = _L('place_picking'), canCancel = true,
                disable = { move = true, car = true, combat = true },
                anim = { dict = 'amb@medic@standing@kneel@base', clip = 'base' } }) then
                local ok, err = Utils.call('placeable:pickup', obj.id)
                if not ok and err then Utils.notify(err, 'error') end
            end
        end,
    }
end

local function spawn(obj)
    local def = Placeables.kinds[obj.kind]
    if not def or obj.entity then return end
    local model = type(def.model) == 'function' and def.model(obj) or def.model
    -- Exakte, beim Platzieren gemessene Lage verwenden (in 80 m Entfernung ist die Boden-Kollision oft noch nicht geladen)
    obj.entity = Utils.spawnObject(model, obj.coords, obj.heading)
    SetEntityRotation(obj.entity, obj.rot and obj.rot.x or 0.0, obj.rot and obj.rot.y or 0.0, obj.heading, 2, false)
    local options = def.options and def.options(obj) or {}
    options[#options + 1] = pickupOption(obj, def)
    obj.targetOptions = options
    Target.addEntity(obj.entity, options)
    if def.onSpawn then def.onSpawn(obj) end
end

local function despawn(obj)
    if not obj.entity then return end
    local def = Placeables.kinds[obj.kind]
    if def and def.onDespawn then def.onDespawn(obj) end
    Target.removeEntity(obj.entity, obj.targetOptions)
    Utils.deleteEntity(obj.entity)
    obj.entity = nil
end

local function add(obj)
    if Placeables.objects[obj.id] then return end
    Placeables.objects[obj.id] = obj
    obj.point = lib.points.new({
        coords = obj.coords,
        distance = Config.Placement.RenderDistance,
        onEnter = function() spawn(obj) end,
        onExit = function() despawn(obj) end,
    })
end

local function remove(id)
    local obj = Placeables.objects[id]
    if not obj then return end
    despawn(obj)
    obj.point:remove()
    Placeables.objects[id] = nil
end

Utils.on('client:placeableAdd', add)
Utils.on('client:placeableRemove', remove)
Utils.on('client:placeableUpdate', function(id, data)
    local obj = Placeables.objects[id]
    if not obj then return end
    obj.data = data
    local def = Placeables.kinds[obj.kind]
    if obj.entity and def and def.onUpdate then def.onUpdate(obj) end
end)

--- Platzierung starten (vom Server nach Item-Nutzung ausgelöst)
Utils.on('client:placeStart', function(kind)
    local def = Placeables.kinds[kind]
    if not def or LocalPlayer.state.freizeitPlacing then return end
    if cache.vehicle then return Utils.notify(_L('not_in_vehicle'), 'error') end
    LocalPlayer.state.freizeitPlacing = true
    local extra
    if def.beforePlace then
        extra = def.beforePlace()
        if extra == false then LocalPlayer.state.freizeitPlacing = false return end
    end
    local model = type(def.model) == 'function' and def.model({ data = extra or {} }) or def.model
    local coords, heading, rot = Utils.placement(model, def.label)
    if coords then
        Utils.playAnim(cache.ped, 'amb@medic@standing@kneel@base', 'base', 1, 1500)
        local ok, err = Utils.call('placeable:place', kind, coords, heading, extra, rot and { rot.x, rot.y })
        if ok then Utils.notify(_L('place_done', def.label), 'success')
        elseif err then Utils.notify(err, 'error') end
    end
    LocalPlayer.state.freizeitPlacing = false
end)

function Placeables.loadAll()
    for _, obj in ipairs(Utils.call('placeable:all') or {}) do add(obj) end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, obj in pairs(Placeables.objects) do
        if obj.entity then Utils.deleteEntity(obj.entity) end
    end
end)
