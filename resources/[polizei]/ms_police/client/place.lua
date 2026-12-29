-- In der Welt platzieren, mit Vorschau. Für Absperrungen und den /policecreator.
local placing = false
local ghost

local BLOCKED = { 14, 15, 16, 17, 24, 25, 37, 38, 47, 140, 141, 142, 174, 175, 177, 200, 257 }

local function removeGhost()
    if ghost then DeleteEntity(ghost) end
    ghost = nil
end

local function aim()
    local from, rot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    local to = from + vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)) * 40.0
    -- 1 = Welt, 16 = Objekte
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 17, cache.ped, 4)
    local _, hit, coords = GetShapeTestResult(handle)
    return (hit == true or hit == 1) and coords or nil
end

-- kind: 'ped', 'vehicle' und 'object' zeigen eine Vorschau, 'spot' ist ein Punkt am Boden, 'point' genau die Stelle im Visier.
-- Gespeichert wird wie bei /polpos die Höhe eines stehenden Spielers, nur bei 'point' die Stelle selbst.
-- options: heading, others = schon gesetzte Punkte, turn = Grad, um die das Modell verdreht ist, reach = so weit weg höchstens (Meter)
function Police.place(label, kind, modelName, options)
    if placing then return nil end
    placing = true
    local reach = options.reach

    local lift = 0.0
    local model = modelName and Police.model(modelName)
    if model then
        local c = GetEntityCoords(cache.ped)
        if kind == 'ped' then
            ghost, lift = CreatePed(4, model, c.x, c.y, c.z - 20.0, 0.0, false, false), 1.0
        elseif kind == 'vehicle' then
            ghost, lift = CreateVehicle(model, c.x, c.y, c.z - 20.0, 0.0, false, false), -GetModelDimensions(model).z
        else
            ghost, lift = CreateObjectNoOffset(model, c.x, c.y, c.z - 20.0, false, false, false), -GetModelDimensions(model).z
        end
        SetModelAsNoLongerNeeded(model)
        FreezeEntityPosition(ghost, true)
        SetEntityCollision(ghost, false, false)
        SetEntityAlpha(ghost, 190, false)
        if kind == 'ped' then SetBlockingOfNonTemporaryEvents(ghost, true) end
    end

    local turns = kind ~= 'spot' and kind ~= 'point'
    local heading = options.heading or GetEntityHeading(cache.ped)
    Police.hint(('%s  \n[E] Setzen%s%s  \n[Rücktaste] Fertig'):format(label,
        turns and '  \n[Mausrad] oder [Pfeiltasten] Drehen' or '', reach and '' or '  \n[G] Meine Position nehmen'))

    local result
    while not result do
        Wait(0)
        for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
        if IsEntityDead(cache.ped) or reach and cache.vehicle or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end

        if IsDisabledControlJustPressed(0, 15) then heading = heading + 10.0 end
        if IsDisabledControlJustPressed(0, 14) then heading = heading - 10.0 end
        if IsDisabledControlPressed(0, 174) then heading = heading + 1.0 end
        if IsDisabledControlPressed(0, 175) then heading = heading - 1.0 end
        heading = heading % 360.0

        for _, other in ipairs(options.others or {}) do
            DrawMarker(1, other.x, other.y, other.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 0.6, 240, 160, 40, 120, false, false, 2, false, nil, nil, false)
        end

        local at = aim()
        if at then
            if ghost then
                SetEntityCoordsNoOffset(ghost, at.x, at.y, at.z + lift, false, false, false)
                SetEntityHeading(ghost, heading + (options.turn or 0.0))
            end
            local near = not reach or #(at - GetEntityCoords(cache.ped)) <= reach
            local r, g, b = 40, 110, 220
            if not near then r, g, b = 220, 50, 40 end
            if kind == 'point' then
                DrawMarker(28, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.15, 0.15, 0.15, r, g, b, 160, false, false, 2, false, nil, nil, false)
            else
                DrawMarker(1, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 0.4, r, g, b, 140, false, false, 2, false, nil, nil, false)
            end
            if turns then
                -- Strich in Blickrichtung
                local rad = math.rad(heading)
                DrawLine(at.x, at.y, at.z + 0.3, at.x - math.sin(rad) * 4.0, at.y + math.cos(rad) * 4.0, at.z + 0.3, r, g, b, 255)
            end
            if near and IsDisabledControlJustPressed(0, 38) then
                result = vec4(at.x, at.y, at.z + (kind == 'point' and 0.0 or 1.0), heading)
            end
        end
        if not reach and IsDisabledControlJustPressed(0, 47) then
            local entity = cache.vehicle or cache.ped
            local c = GetEntityCoords(entity)
            result = vec4(c.x, c.y, c.z, GetEntityHeading(entity))
        end
    end

    removeGhost()
    Police.hint(nil)
    placing = false
    return result
end

function Police.placing()
    return placing
end

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then removeGhost() end
end)
