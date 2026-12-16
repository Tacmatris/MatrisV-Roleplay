-- Target-Abstraktion: ox_target | qb-target | 3dtext
-- Einheitliches Options-Format:
-- { name, label, icon, distance, onSelect = function(entity) end, canInteract = function(entity) end }
Target = {}

local mode = Config.Target
if mode == 'ox_target' and GetResourceState('ox_target') ~= 'started' then
    mode = GetResourceState('qb-target') == 'started' and 'qb-target' or '3dtext'
end
Target.mode = mode

local function toOx(options)
    local out = {}
    for i, o in ipairs(options) do
        out[i] = {
            name = o.name or ('fz_%s_%d'):format(o.label, i), label = o.label, icon = o.icon, distance = o.distance or 2.5,
            onSelect = function(data) o.onSelect(data.entity, data) end,
            canInteract = o.canInteract and function(entity) return o.canInteract(entity) end or nil,
        }
    end
    return out
end

local function toQb(options)
    local out, dist = {}, 2.5
    for i, o in ipairs(options) do
        dist = math.max(dist, o.distance or 2.5)
        out[i] = {
            label = o.label, icon = o.icon and ('fas fa-%s'):format(o.icon) or nil,
            action = function(entity) o.onSelect(entity) end,
            canInteract = o.canInteract and function(entity) return o.canInteract(entity) end or nil,
        }
    end
    return { options = out, distance = dist }
end

local function optionNames(options)
    local names = {}
    for i, o in ipairs(options) do names[i] = o.name or ('fz_%s_%d'):format(o.label, i) end
    return names
end

---------------------------------------------------------------------
-- 3D-Text-Fallback (nur in Reichweite aktiv)
---------------------------------------------------------------------
local textPoints = {}

local function textPoint(getCoords, options, key)
    local maxDist = 0.0
    for _, o in ipairs(options) do maxDist = math.max(maxDist, o.distance or 2.5) end
    local point = lib.points.new({
        coords = getCoords(),
        distance = maxDist,
        nearby = function(self)
            local coords = getCoords()
            local available = {}
            for _, o in ipairs(options) do
                if not o.canInteract or o.canInteract(self.entity) then available[#available + 1] = o end
            end
            if #available == 0 then return end
            local label = #available == 1 and available[1].label or _L('target_more', #available)
            Utils.drawText3D(coords + vector3(0, 0, 0.9), ('[~g~E~w~] %s'):format(label))
            if IsControlJustReleased(0, 38) then
                if #available == 1 then return available[1].onSelect(self.entity) end
                local ctx = {}
                for i, o in ipairs(available) do ctx[i] = { title = o.label, icon = o.icon, onSelect = function() o.onSelect(self.entity) end } end
                lib.registerContext({ id = 'fz_target', title = _L('title'), options = ctx })
                lib.showContext('fz_target')
            end
        end,
    })
    textPoints[key] = point
    return point
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
function Target.addEntity(entity, options)
    if mode == 'ox_target' then
        exports.ox_target:addLocalEntity(entity, toOx(options))
    elseif mode == 'qb-target' then
        exports['qb-target']:AddTargetEntity(entity, toQb(options))
    else
        local p = textPoint(function() return GetEntityCoords(entity) end, options, entity)
        p.entity = entity
    end
end

function Target.removeEntity(entity, options)
    if mode == 'ox_target' then
        exports.ox_target:removeLocalEntity(entity, options and optionNames(options) or nil)
    elseif mode == 'qb-target' then
        exports['qb-target']:RemoveTargetEntity(entity)
    elseif textPoints[entity] then
        textPoints[entity]:remove()
        textPoints[entity] = nil
    end
end

local zoneCounter = 0
function Target.addSphere(coords, radius, options)
    zoneCounter = zoneCounter + 1
    local name = ('fz_zone_%d'):format(zoneCounter)
    if mode == 'ox_target' then
        return exports.ox_target:addSphereZone({ coords = coords, radius = radius, debug = Config.Debug, options = toOx(options) })
    elseif mode == 'qb-target' then
        exports['qb-target']:AddCircleZone(name, coords, radius, { name = name, debugPoly = Config.Debug, useZ = true }, toQb(options))
        return name
    end
    textPoint(function() return coords end, options, name)
    return name
end

function Target.removeZone(id)
    if not id then return end
    if mode == 'ox_target' then exports.ox_target:removeZone(id)
    elseif mode == 'qb-target' then exports['qb-target']:RemoveZone(id)
    elseif textPoints[id] then textPoints[id]:remove() textPoints[id] = nil end
end

--- Option auf allen Spielern (Fallback: Befehl mit Spieler-ID)
function Target.addGlobalPlayer(options, fallbackCommand)
    if mode == 'ox_target' then
        exports.ox_target:addGlobalPlayer(toOx(options))
    elseif mode == 'qb-target' then
        exports['qb-target']:AddGlobalPlayer(toQb(options))
    elseif fallbackCommand then
        RegisterCommand(fallbackCommand, function(_, args)
            local id = tonumber(args[1])
            local player = id and GetPlayerFromServerId(id)
            if not player or player == -1 then return Utils.notify(_L('player_not_found'), 'error') end
            options[1].onSelect(GetPlayerPed(player))
        end, false)
    end
end
