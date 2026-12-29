-- Geräte aufstellen: Vorschau beim Platzieren, Anzeige und Bedienung der aufgestellten
Place = {}
local props = {}       -- [id] = { data, coords, entity }
local zones = {}       -- [id] = Blip der Sperrzone
local ghost
local placing = false

function Place.coords(id)
    return props[id] and props[id].coords
end

-- ---------------------------------------------------------------------------
-- Vorschau
-- ---------------------------------------------------------------------------
local BLOCKED = { 14, 15, 16, 17, 24, 25, 37, 38, 140, 141, 142, 174, 175, 177, 200, 257 }

RegisterNetEvent('ms_firejob:place', function(item)
    local cfg = Config.Placeables[item]
    if placing or not cfg then return end
    Inv.close()
    local model = FW.model(cfg.models)
    if not model then return FW.notify('error', 'Das Modell fehlt auf diesem Server. Siehe Config.Placeables.') end
    placing = true
    local at = GetEntityCoords(cache.ped)
    ghost = CreateObjectNoOffset(model, at.x, at.y, at.z - 10.0, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    SetEntityAlpha(ghost, 180, false)
    local min = GetModelDimensions(model)
    local heading = GetEntityHeading(cache.ped)
    FW.hint('place', ('**%s**  \n[E] Hinstellen  \n[Mausrad] Drehen  \n[Rücktaste] Abbrechen'):format(cfg.label))

    while placing do
        Wait(0)
        for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
        if IsEntityDead(cache.ped) or cache.vehicle or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end
        if IsDisabledControlJustPressed(0, 15) then heading = heading + 10.0 end
        if IsDisabledControlJustPressed(0, 14) then heading = heading - 10.0 end
        heading = heading % 360.0
        local coords, hit = FW.aim(20.0, 1)
        local near = hit and #(coords - GetEntityCoords(cache.ped)) <= Config.PlaceReach
        SetEntityCoordsNoOffset(ghost, coords.x, coords.y, coords.z - min.z, false, false, false)
        SetEntityHeading(ghost, heading)
        local r, g = near and 60 or 220, near and 180 or 50
        DrawMarker(1, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.2, r, g, 60, 120, false, false, 2, false, nil, nil, false)
        if near and IsDisabledControlJustPressed(0, 38) then
            FW.request('place', 'set', item, coords, heading)
            break
        end
    end
    placing = false
    FW.delete(ghost)
    ghost = nil
    FW.hint('place', nil)
end)

-- ---------------------------------------------------------------------------
-- Aufgestellte Geräte
-- ---------------------------------------------------------------------------
local function options(id, cfg)
    local function option(name, label, icon, check, run, item)
        return {
            name = 'ms_firejob:' .. name, label = label, icon = 'fa-solid fa-' .. icon, distance = 2.5, items = item,
            canInteract = function() return not cache.vehicle and check() end, onSelect = run,
        }
    end
    local list = {}
    local function free() return Bridge.isFire() and Water.held() == nil end
    if cfg.kind == 'distributor' then
        list[1] = option('dist:in', 'B-Leitung anschließen', 'plug', function()
            local h = Water.held()
            return Bridge.isFire() and h ~= nil and h.kind == 'B' and h.from.t == 'truck'
        end, function() FW.request('water', 'connectDist', id) end)
        list[2] = option('dist:out', 'C-Leitung abnehmen', 'faucet-drip', free, function() FW.request('water', 'takeDist', id) end, Config.Items.hoseC)
        list[3] = option('dist:off', 'B-Leitung lösen', 'rotate-left', free, function() FW.request('water', 'detach', 'dist', id) end)
    elseif cfg.kind == 'tent' then
        list[1] = option('decon', 'Dekontaminieren', 'shower', function() return true end, function() FW.request('place', 'decon', id) end)
    end
    list[#list + 1] = option('take', ('%s abbauen'):format(cfg.label), 'hand', free, function() FW.request('place', 'take', id) end)
    return list
end

Stream.on('prop', {
    enter = function(id, d)
        local cfg = Config.Placeables[d.item]
        if not cfg then return end
        local p = { data = d, cfg = cfg, coords = vec3(d.x, d.y, d.z) }
        props[id] = p
        CreateThread(function()
            local model = FW.model(cfg.models)
            local min = model and GetModelDimensions(model) or vec3(0.0, 0.0, 0.0)
            local entity = model and FW.object(cfg.models, p.coords - vec3(0.0, 0.0, min.z), d.h)
            if not entity then return end
            if props[id] ~= p then return FW.delete(entity) end
            p.entity = entity
            exports.ox_target:addLocalEntity(entity, options(id, cfg))
        end)
    end,
    leave = function(id)
        local p = props[id]
        if not p then return end
        props[id] = nil
        if p.entity then
            exports.ox_target:removeLocalEntity(p.entity)
            FW.delete(p.entity)
        end
    end,
})

-- Sperrzone auf der Karte, für alle in der Umgebung
Stream.on('zone', {
    enter = function(id, d)
        local blip = AddBlipForRadius(d.x, d.y, d.z, d.radius)
        SetBlipColour(blip, 1)
        SetBlipAlpha(blip, 110)
        zones[id] = blip
        FW.notify('warning', 'In der Nähe ist eine Sperrzone der Feuerwehr. Bitte Abstand halten.')
    end,
    leave = function(id)
        if zones[id] then RemoveBlip(zones[id]) end
        zones[id] = nil
    end,
})

-- Licht vom Lichtmast und Geräusch vom Lüfter
CreateThread(function()
    local lamps, refresh = {}, 0
    while true do
        if GetGameTimer() > refresh then
            refresh, lamps = GetGameTimer() + 700, {}
            local me, fan = GetEntityCoords(cache.ped), math.huge
            for _, p in pairs(props) do
                local d = #(p.coords - me)
                if p.data.item == 'fire_light' and d < 60.0 then lamps[#lamps + 1] = p.coords + vec3(0.0, 0.0, 2.2) end
                if p.cfg.kind == 'fan' and d < fan then fan = d end
            end
            Hud.loop('fan', fan < 25.0 and Util.round((1.0 - fan / 25.0) * 0.5, 2) or 0.0)
        end
        for _, l in ipairs(lamps) do DrawLightWithRange(l.x, l.y, l.z, 255, 244, 214, 22.0, 2.5) end
        Wait(#lamps > 0 and 0 or 700)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE then FW.delete(ghost) end
end)
