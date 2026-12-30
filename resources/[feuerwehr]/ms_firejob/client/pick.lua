-- Zielen für den /stationcreator, Bedienung wie beim /invcreator: ein vorhandenes Prop auswählen oder NPC, Prop und Punkt hinstellen
Pick = {}
local cfg = Config.Creator
local active, ghost, outlined = false, nil, nil
local BLOCKED = { 14, 15, 16, 17, 21, 24, 25, 27, 37, 38, 47, 140, 141, 142, 172, 173, 174, 175, 177, 200, 257 }

local function outline(entity)
    if outlined == entity then return end
    if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end
    outlined = entity
    if not entity then return end
    SetEntityDrawOutlineColor(248, 106, 102, 255)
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
local function aim(range, flags)
    local from = GetGameplayCamCoord()
    local to = from + FW.camDirection() * range
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, cache.ped, 4)
    local _, hit, coords, normal, entity = GetShapeTestResult(handle)
    if hit ~= true and hit ~= 1 then return nil end
    return coords, normal, entity ~= 0 and entity or nil
end

local function pressed(...)
    for _, control in ipairs({ ... }) do if IsDisabledControlJustPressed(0, control) then return true end end
    return false
end

local function cancelled()
    for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
    return IsEntityDead(cache.ped) or pressed(177, 200)
end

local function hint(title, lines)
    lines[#lines + 1] = '[Rücktaste] Abbrechen'
    FW.hint('pick', ('**%s**  \n%s'):format(title, table.concat(lines, '  \n')))
end

-- Name des Modells, notfalls die Nummer
local function modelOf(entity)
    local ok, name = pcall(GetEntityArchetypeName, entity)
    return ok and type(name) == 'string' and name ~= '' and name or GetEntityModel(entity)
end

-- Mitte und Radius. Der Nullpunkt liegt je nach Prop unten, oben oder in der Mitte.
function Pick.bounds(entity)
    local min, max = GetModelDimensions(GetEntityModel(entity))
    return GetOffsetFromEntityInWorldCoords(entity, (min.x + max.x) / 2, (min.y + max.y) / 2, (min.z + max.z) / 2), #(max - min) / 2
end

-- Props und NPCs, die in der Welt stehen. Nichts, was jemand in der Hand hat, und keine Spieler.
local function usable(entity, npcs)
    if not entity or not DoesEntityExist(entity) or IsEntityAttached(entity) then return false end
    local kind = GetEntityType(entity)
    return kind == 3 or kind == 1 and npcs and not IsPedAPlayer(entity) and not IsPedInAnyVehicle(entity, false)
end

-- Alles Auswählbare in der Nähe, das Nächste zuerst
local function nearby(npcs)
    local me, list = GetEntityCoords(cache.ped), {}
    for _, pool in ipairs(npcs and { 'CObject', 'CPed' } or { 'CObject' }) do
        for _, entity in ipairs(GetGamePool(pool)) do
            if usable(entity, npcs) and IsEntityVisible(entity) then
                local center, radius = Pick.bounds(entity)
                local d = #(me - center)
                -- Kleinkram wie Zigarettenstummel überspringen
                if d <= (cfg.pickDistance or 15.0) and radius > 0.12 then list[#list + 1] = { entity = entity, d = d } end
            end
        end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    return list
end

-- Etwas auswählen, das schon da steht: anschauen oder mit den Pfeiltasten durchschalten. Gibt eines davon zurück, nil bei Abbruch:
--   { coords, look }                        dieses Prop benutzen
--   { copy = 'npc' | 'object', model, h }   dieses Modell noch einmal hinstellen
-- mode: nil = benutzen oder kopieren, 'copy' = nur kopieren (Deko), 'use' = nur benutzen (Brandmeldeanlage)
local function choose(title, mode)
    local npcs, range = mode ~= 'use', cfg.pickDistance or 15.0
    local selected, last
    while true do
        Wait(0)
        if cancelled() then return nil end
        local _, _, seen = aim(range, npcs and 29 or 17)
        if not usable(seen, npcs) then seen = nil end
        -- Die Auswahl per Pfeiltaste bleibt, bis man etwas anderes anschaut
        if seen ~= last then
            last = seen
            selected = seen or selected
        end

        local step = pressed(175) and 1 or pressed(174) and -1
        if step then
            local list = nearby(npcs)
            local at = step == 1 and 0 or 1
            for i, entry in ipairs(list) do if entry.entity == selected then at = i end end
            if #list > 0 then selected = list[(at - 1 + step) % #list + 1].entity
            else FW.notify('error', 'In deiner Nähe steht nichts Passendes.') end
        end
        if selected and (not usable(selected, npcs) or #(GetEntityCoords(cache.ped) - Pick.bounds(selected)) > range + 5.0) then selected = nil end

        local ped = selected and GetEntityType(selected) == 1
        outline(selected and not ped and selected or nil)
        if ped then
            local c = GetEntityCoords(selected)
            DrawMarker(2, c.x, c.y, c.z + 1.2, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.25, 0.25, 0.25, 248, 106, 102, 220, true, true, 2, false, nil, nil, false)
        end

        local use, copy = selected and not ped and mode ~= 'copy', selected and mode ~= 'use'
        local lines = { selected and ('%s: %s'):format(ped and 'NPC' or 'Prop', modelOf(selected)) or npcs and 'Schau ein Prop oder einen NPC an' or 'Schau ein Prop an' }
        if use then lines[#lines + 1] = '[E] Dieses Prop nehmen' end
        if copy then lines[#lines + 1] = use and '[G] Kopie davon hinstellen' or '[E] Kopie davon hinstellen' end
        lines[#lines + 1] = npcs and '[←] [→] Props und NPCs in der Nähe durchschalten' or '[←] [→] Props in der Nähe durchschalten'
        hint(title, lines)

        if selected then
            local e, g = pressed(38), pressed(47)
            if e and use then
                local center, radius = Pick.bounds(selected)
                return { coords = { x = center.x, y = center.y, z = center.z, h = GetEntityHeading(selected) }, look = { kind = 'world', model = modelOf(selected), r = radius } }
            elseif copy and (g or e) then
                return { copy = ped and 'npc' or 'object', model = modelOf(selected), h = GetEntityHeading(selected) }
            end
        end
    end
end

local CHECK = {
    npc = function(hash) return IsModelAPed(hash) end,
    object = function(hash) return not IsModelAPed(hash) and not IsModelAVehicle(hash) end,
    vehicle = function(hash) return IsModelAVehicle(hash) end,
}

function Pick.valid(kind, model)
    local hash = type(model) == 'number' and model or joaat(model)
    return IsModelInCdimage(hash) and CHECK[kind](hash) and true or false
end

-- Vorschau. Gibt auch den Abstand vom Boden zum Nullpunkt des Modells zurück.
local function spawn(kind, name)
    local model = Pick.valid(kind, name) and FW.model(name)
    if not model then return nil end
    local c = GetEntityCoords(cache.ped)
    local entity
    if kind == 'npc' then entity = CreatePed(4, model, c.x, c.y, c.z - 20.0, 0.0, false, false)
    elseif kind == 'vehicle' then entity = CreateVehicle(model, c.x, c.y, c.z - 20.0, 0.0, false, false)
    else entity = CreateObjectNoOffset(model, c.x, c.y, c.z - 20.0, false, false, false) end
    SetModelAsNoLongerNeeded(model)
    if entity == 0 then return nil end
    if kind == 'npc' then
        SetPedDefaultComponentVariation(entity)
        SetBlockingOfNonTemporaryEvents(entity, true)
    end
    FreezeEntityPosition(entity, true)
    SetEntityCollision(entity, false, false)
    SetEntityAlpha(entity, 200, false)
    return entity, kind == 'npc' and 1.0 or -GetModelDimensions(model).z
end

-- NPC, Objekt, Fahrzeug oder Punkt hinstellen, bei mehreren Modellen lässt sich hier blättern.
-- Gibt { x, y, z, h } und das Aussehen zurück. z liegt wie beim Stehen 1 m über dem Boden, an Wänden und auf Objekten genau dort.
local function place(title, kind, models, index, heading)
    local free = kind == 'point'
    local lift, base, model = 0.0, 0.0, nil
    heading = heading or (GetEntityHeading(cache.ped) + (kind == 'vehicle' and 0.0 or 180.0)) % 360.0

    -- Das Modell an dieser Stelle der Liste, oder in Blätterrichtung das nächste, das es gibt
    local function use(step)
        FW.delete(ghost)
        ghost, model = nil, nil
        for _ = 1, #models do
            ghost, base = spawn(kind, models[index])
            if ghost then
                model = models[index]
                break
            end
            index = (index - 1 + step) % #models + 1
        end
        if not ghost then return false end
        local lines = { ('%s'):format(model), '[E] Hier hinstellen', '[G] Auf meine Position', '[Mausrad] Drehen, mit [Shift] fein' }
        if kind ~= 'vehicle' then lines[#lines + 1] = '[↑] [↓] Höhe' end
        if #models > 1 then lines[#lines + 1] = ('[←] [→] Anderes Modell (%d/%d)'):format(index, #models) end
        hint(title, lines)
        return true
    end

    if free then hint(title, { '[E] Hier setzen', '[G] Meine Position nehmen' })
    elseif not use(1) then
        FW.notify('error', ('Das Modell %s gibt es auf diesem Server nicht.'):format(models[1] or '?'))
        return nil
    end

    local function done(x, y, z, h, spot)
        local look = spot
        if kind == 'npc' then look = { kind = 'npc', model = model }
        elseif kind == 'vehicle' then look = { kind = 'vehicle', model = model }
        elseif kind == 'object' then look = { kind = 'object', model = model, r = select(2, Pick.bounds(ghost)) } end
        return { x = x, y = y, z = z, h = h }, look
    end

    while true do
        Wait(0)
        if cancelled() then return nil end
        local step = IsDisabledControlPressed(0, 21) and 1.0 or 10.0
        if pressed(14, 16) then heading = (heading + step) % 360.0 end
        if pressed(15, 17) then heading = (heading - step) % 360.0 end
        if ghost and kind ~= 'vehicle' then
            if IsDisabledControlPressed(0, 172) then lift = math.min(lift + 0.5 * GetFrameTime(), 3.0) end
            if IsDisabledControlPressed(0, 173) then lift = math.max(lift - 0.5 * GetFrameTime(), -3.0) end
        end
        if ghost and #models > 1 then
            local turn = pressed(175) and 1 or pressed(174) and -1
            if turn then
                index = (index - 1 + turn) % #models + 1
                if not use(turn) then return nil end
            end
        end
        if pressed(47) then
            local entity = cache.vehicle or cache.ped
            local c = GetEntityCoords(entity)
            return done(c.x, c.y, c.z + lift, GetEntityHeading(entity))
        end

        local at, normal, entity = aim(cfg.reach, 17)
        if at then
            local rad = math.rad(heading)
            if ghost then
                SetEntityCoordsNoOffset(ghost, at.x, at.y, at.z + base + lift, false, false, false)
                SetEntityHeading(ghost, heading)
                DrawLine(at.x, at.y, at.z + 0.2, at.x - math.sin(rad) * 2.0, at.y + math.cos(rad) * 2.0, at.z + 0.2, 248, 106, 102, 255)
            else
                DrawMarker(28, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.12, 0.12, 248, 106, 102, 160, false, false, 2, false, nil, nil, false)
            end
            if pressed(38) then
                local wall = free and (normal.z <= 0.7 or entity and GetEntityType(entity) == 3)
                return done(at.x, at.y, at.z + (wall and 0.0 or 1.0) + lift, heading, wall and { kind = 'world' } or nil)
            end
        end
    end
end

-- Immer nur eines zur Zeit, und danach ist alles wieder weg, auch nach einem Fehler
local function guard(fn, ...)
    if active then return nil end
    active = true
    local result = table.pack(pcall(fn, ...))
    cleanup()
    if not result[1] then
        print(('^1[ms_firejob] Creator: %s^0'):format(result[2]))
        return nil
    end
    return table.unpack(result, 2, result.n)
end

function Pick.choose(...) return guard(choose, ...) end
function Pick.place(...) return guard(place, ...) end

AddEventHandler('onResourceStop', function(resource) if resource == RESOURCE then cleanup() end end)
