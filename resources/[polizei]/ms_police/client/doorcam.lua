-- Tür-Kamera: schiebt eine kleine Kamera unter der Tür durch
local cfg = Config.DoorCam
local cam
local KNEEL = { 'amb@medic@standing@kneel@base', 'base' }

-- Hoch, breit und dünn: So sieht eine Tür aus, ein Schrank oder Automat nicht
local function isDoor(entity)
    local min, max = GetModelDimensions(GetEntityModel(entity))
    local x, y, z = max.x - min.x, max.y - min.y, max.z - min.z
    return z >= 1.7 and math.min(x, y) <= 0.6 and math.max(x, y) >= 0.6 and math.max(x, y) <= 6.0
end

local function centreOf(entity)
    local min, max = GetModelDimensions(GetEntityModel(entity))
    return GetOffsetFromEntityInWorldCoords(entity, (min.x + max.x) / 2, (min.y + max.y) / 2, (min.z + max.z) / 2)
end

local function findDoor()
    local here, ahead = GetEntityCoords(cache.ped), GetEntityForwardVector(cache.ped)
    for _, height in ipairs({ 0.0, 0.5, -0.5 }) do
        local from = here + vec3(0.0, 0.0, height)
        local to = from + ahead * (cfg.distance + 0.4)
        local test = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 16, cache.ped, 4) -- 16 = Gegenstände
        local _, hit, _, _, entity = GetShapeTestResult(test)
        if (hit == true or hit == 1) and entity ~= 0 and GetEntityType(entity) == 3 and isDoor(entity) then return entity end
    end

    -- Schräg davor: nächste Tür aus dem Türsystem
    local best, distance = nil, cfg.distance
    for _, entry in ipairs(DoorSystemGetActive()) do
        local entity = entry[2]
        if entity and entity ~= 0 and DoesEntityExist(entity) then
            local gap = #(centreOf(entity).xy - here.xy)
            if gap <= distance and math.abs(centreOf(entity).z - here.z) < 2.0 then best, distance = entity, gap end
        end
    end
    return best
end

-- Stelle kurz hinter der Tür am Boden und die Blickrichtung in den Raum
local function behind(door)
    local min, max = GetModelDimensions(GetEntityModel(door))
    local cx, cy = (min.x + max.x) / 2, (min.y + max.y) / 2
    local centre = GetOffsetFromEntityInWorldCoords(door, cx, cy, min.z)
    local thinX = max.x - min.x < max.y - min.y
    local side = GetOffsetFromEntityInWorldCoords(door, cx + (thinX and 1.0 or 0.0), cy + (thinX and 0.0 or 1.0), min.z)
    local normal = side - centre
    local toDoor = centre - GetEntityCoords(cache.ped)
    if normal.x * toDoor.x + normal.y * toDoor.y < 0 then normal = normal * -1.0 end
    return centre + normal * 0.3 + vec3(0.0, 0.0, 0.08), math.deg(math.atan(-normal.x, normal.y))
end

local function close()
    if not cam then return end
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(cam, false)
    cam = nil
    ClearTimecycleModifier()
    ClearFocus()
    Police.hint(nil)
    StopAnimTask(cache.ped, KNEEL[1], KNEEL[2], 3.0)
end

local function open(door)
    local coords, heading = behind(door)
    local start, health = GetEntityCoords(cache.ped), GetEntityHealth(cache.ped)
    local yaw, pitch = 0.0, 8.0

    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', coords.x, coords.y, coords.z, pitch, 0.0, heading, 75.0, false, 2)
    SetFocusPosAndVel(coords.x, coords.y, coords.z, 0.0, 0.0, 0.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    SetTimecycleModifier('scanline_cam_cheap')
    SetTimecycleModifierStrength(1.2)
    Police.hint('[E] Kamera zurückziehen')
    if pcall(lib.requestAnimDict, KNEEL[1], 3000) then
        TaskPlayAnim(cache.ped, KNEEL[1], KNEEL[2], 4.0, -4.0, -1, 1, 0.0, false, false, false)
        RemoveAnimDict(KNEEL[1])
    end

    local untilTime = GetGameTimer() + cfg.maxTime * 1000
    while cam and GetGameTimer() < untilTime do
        DisableAllControlActions(0)
        for _, control in ipairs({ 245, 249 }) do EnableControlAction(0, control, true) end -- Chat und Sprechen
        HideHudAndRadarThisFrame()
        yaw = math.max(-cfg.turn, math.min(cfg.turn, yaw - GetDisabledControlNormal(0, 1) * 5.0))
        pitch = math.max(-5.0, math.min(45.0, pitch - GetDisabledControlNormal(0, 2) * 5.0))
        SetCamRot(cam, pitch, 0.0, heading + yaw, 2)

        local ped = cache.ped
        if IsDisabledControlJustPressed(0, 38) or IsDisabledControlJustPressed(0, 177) or IsEntityDead(ped) or IsPedRagdoll(ped)
            or GetEntityHealth(ped) < health or #(GetEntityCoords(ped) - start) > 1.0 then
            break
        end
        Wait(0)
    end
    close()
end

RegisterNetEvent('ms_police:doorcam', function()
    if cam or cache.vehicle or lib.progressActive() or IsEntityDead(cache.ped) or IsPedSwimming(cache.ped) then return end
    exports.ox_inventory:closeInventory()
    local door = findDoor()
    if not door then return Police.notify('error', 'Stell dich direkt vor eine Tür.', 'Tür-Kamera') end
    if not Police.progress('Kamera unter der Tür durchschieben', 2500, { dict = KNEEL[1], clip = KNEEL[2], flag = 1 }) then return end
    if DoesEntityExist(door) then open(door) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then close() end
end)
