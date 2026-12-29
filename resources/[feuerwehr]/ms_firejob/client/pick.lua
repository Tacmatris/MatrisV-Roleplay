-- Zielen für den /stationcreator: etwas in der Umgebung auswählen oder ein Modell mit Vorschau hinstellen
Pick = {}
local cfg = Config.Creator
local active, ghost, outlined = false, nil, nil
local BLOCKED = { 14, 15, 16, 17, 24, 25, 37, 38, 47, 140, 141, 142, 172, 173, 174, 175, 177, 200, 257 }

local function outline(entity)
    if outlined == entity then return end
    if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end
    outlined = entity
    if not entity then return end
    SetEntityDrawOutlineColor(60, 180, 255, 255)
    SetEntityDrawOutline(entity, true)
end

local function cleanup()
    outline(nil)
    FW.delete(ghost)
    ghost = nil
    FW.hint('pick', nil)
    active = false
end

-- Stelle im Visier. 1 = Welt, 4 und 8 = Peds, 16 = Objekte
local function aim(flags)
    local from = GetGameplayCamCoord()
    local to = from + FW.camDirection() * cfg.reach
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, cache.ped, 4)
    local _, hit, coords, normal, entity = GetShapeTestResult(handle)
    if hit ~= true and hit ~= 1 then return nil end
    return coords, normal, entity
end

local function cancelled()
    for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
    return IsEntityDead(cache.ped) or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200)
end

-- Name des Modells, notfalls die Nummer
local function modelOf(entity)
    local name = GetEntityArchetypeName(entity)
    return type(name) == 'string' and name ~= '' and name or GetEntityModel(entity)
end

-- Etwas in der Umgebung auswählen. Gibt eines davon zurück, nil bei Abbruch:
--   { coords, look }           diese Stelle. look = { kind = 'world', model } bei Wand und Objekt, nil am Boden
--   { copy = 'npc' | 'object', model, h }   dieses Modell soll noch einmal hingestellt werden
-- options: decor = nur Kopien, still = nur Stellen (keine Kopien)
function Pick.choose(title, options)
    if active then return nil end
    active = true
    options = options or {}
    local result
    while not result do
        Wait(0)
        if cancelled() then break end
        local at, normal, entity = aim(29)
        local kind = at and entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) or 0
        if kind == 2 or kind == 1 and (IsPedAPlayer(entity) or options.still) then at = nil end
        if kind ~= 1 and kind ~= 3 then entity = nil end
        outline(at and kind == 3 and entity or nil)

        local floor = at and not entity and normal.z > 0.7
        local use, copy
        if at and kind == 1 then copy = 'npc'
        elseif at and kind == 3 then copy, use = not options.still and 'object' or nil, not options.decor
        elseif at then use = not options.decor end

        local lines = { ('**%s**'):format(title) }
        lines[2] = kind == 1 and copy and ('NPC: %s'):format(modelOf(entity)) or kind == 3 and at and ('Objekt: %s'):format(modelOf(entity)) or floor and 'Boden' or at and 'Wand' or 'Ziel auf ein Objekt, eine Wand oder einen NPC'
        if use then lines[#lines + 1] = '[E] Auswählen' end
        if copy then lines[#lines + 1] = '[G] Kopie davon hinstellen' end
        lines[#lines + 1] = '[Rücktaste] Abbrechen'
        FW.hint('pick', table.concat(lines, '  \n'))

        if at then
            DrawMarker(28, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.08, 0.08, 0.08, 60, 180, 255, 180, false, false, 2, false, nil, nil, false)
            if kind == 1 then
                local c = GetEntityCoords(entity)
                DrawMarker(2, c.x, c.y, c.z + 1.2, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.25, 0.25, 0.25, 60, 180, 255, 200, true, true, 2, false, nil, nil, false)
            end
            local _, rot = FW.camDirection()
            if use and IsDisabledControlJustPressed(0, 38) then
                -- Punkte am Boden liegen wie überall auf Höhe der Hüfte
                result = { coords = { x = at.x, y = at.y, z = at.z + (floor and 1.0 or 0.0), h = (rot.z + 180.0) % 360.0 }, look = not floor and { kind = 'world', model = entity and modelOf(entity) or nil } or nil }
            elseif copy and IsDisabledControlJustPressed(0, 47) then
                result = { copy = copy, model = modelOf(entity), h = GetEntityHeading(entity) }
            end
        end
    end
    cleanup()
    return result
end

-- Modell mit Vorschau hinstellen. kind: 'npc', 'object' oder 'vehicle'. Gibt { x, y, z, h } zurück, z ist wie beim Stehen 1 m über dem Boden.
function Pick.place(title, kind, name, heading)
    if active then return nil end
    active = true
    local model = FW.model(name)
    if not model then
        active = false
        return FW.notify('error', ('Das Modell %s gibt es auf diesem Server nicht.'):format(name))
    end
    local c = GetEntityCoords(cache.ped)
    local lift = kind == 'npc' and 1.0 or -GetModelDimensions(model).z
    if kind == 'npc' then ghost = CreatePed(4, model, c.x, c.y, c.z - 20.0, 0.0, false, false)
    elseif kind == 'vehicle' then ghost = CreateVehicle(model, c.x, c.y, c.z - 20.0, 0.0, false, false)
    else ghost = CreateObjectNoOffset(model, c.x, c.y, c.z - 20.0, false, false, false) end
    SetModelAsNoLongerNeeded(model)
    if kind == 'npc' then
        SetPedDefaultComponentVariation(ghost)
        SetBlockingOfNonTemporaryEvents(ghost, true)
    end
    FreezeEntityPosition(ghost, true)
    SetEntityCollision(ghost, false, false)
    SetEntityAlpha(ghost, 190, false)
    heading = heading or GetEntityHeading(cache.ped)
    local height, result = 0.0, nil
    FW.hint('pick', ('**%s**  \n[E] Hinstellen  \n[Mausrad] oder [←] [→] Drehen%s  \n[Rücktaste] Abbrechen'):format(title, kind == 'object' and '  \n[↑] [↓] Höhe' or ''))

    while not result do
        Wait(0)
        if cancelled() then break end
        if IsDisabledControlJustPressed(0, 15) then heading = heading + 10.0 end
        if IsDisabledControlJustPressed(0, 14) then heading = heading - 10.0 end
        if IsDisabledControlPressed(0, 174) then heading = heading + 60.0 * GetFrameTime() end
        if IsDisabledControlPressed(0, 175) then heading = heading - 60.0 * GetFrameTime() end
        if kind == 'object' then
            if IsDisabledControlPressed(0, 172) then height = math.min(height + 0.5 * GetFrameTime(), 5.0) end
            if IsDisabledControlPressed(0, 173) then height = math.max(height - 0.5 * GetFrameTime(), -5.0) end
        end
        heading = heading % 360.0
        local at = aim(17)
        if at then
            local rad = math.rad(heading)
            SetEntityCoordsNoOffset(ghost, at.x, at.y, at.z + lift + height, false, false, false)
            SetEntityHeading(ghost, heading)
            DrawLine(at.x, at.y, at.z + 0.2, at.x - math.sin(rad) * 2.0, at.y + math.cos(rad) * 2.0, at.z + 0.2, 60, 180, 255, 255)
            if IsDisabledControlJustPressed(0, 38) then result = { x = at.x, y = at.y, z = at.z + 1.0 + height, h = heading } end
        end
    end
    cleanup()
    return result
end

AddEventHandler('onResourceStop', function(resource) if resource == RESOURCE then cleanup() end end)
