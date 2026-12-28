-- Schuhabdrücke und Reifenspuren. Der Client sieht nur, ob der Boden weich ist oder der Reifen rutscht.
local cfg = Config.Tracks

-- Bodenarten, in denen man Abdrücke hinterlässt
local SOFT = {
    [0xA0EBF7E4] = true, [0x1E6D775E] = true, [0x363CBCD5] = true, [0x8E4D8AFF] = true, [0x1E5E7A48] = true, [0x4CCC2AFF] = true, -- Sand
    [0x8C8308CA] = true, [0xCBA23987] = true, [0x608ABC80] = true, [0x5C67C62A] = true,                                           -- Schnee
    [0x8C31B7EA] = true, [0x129ECA2A] = true, [0x61826E7A] = true, [0x42251DC0] = true, [0x0D4C07E2] = true, [0x5E73A22E] = true, -- Schlamm, Sumpf
    [0x8F9CD58F] = true, [0xD63CCDDB] = true, [0x4434DFE7] = true, [0x216FF3F0] = true, [0xEABD174E] = true,                      -- Erde, Lehm, tiefer Kies
    [0xE47A3E41] = true, [0x4F747B87] = true, [0xB34E900D] = true, [0x8653C6CD] = true,                                           -- Gras, Laub
}

local function softBelow(entity)
    local c = GetEntityCoords(entity)
    local test = StartExpensiveSynchronousShapeTestLosProbe(c.x, c.y, c.z, c.x, c.y, c.z - 2.5, 1, entity, 4)
    local _, hit, _, _, material = GetShapeTestResultIncludingMaterial(test)
    return (hit == true or hit == 1) and SOFT[material & 0xFFFFFFFF] == true
end

local reported
local function reportShoes()
    local ped = cache.ped
    local model = GetEntityModel(ped)
    local sex = model == joaat('mp_m_freemode_01') and 'male' or model == joaat('mp_f_freemode_01') and 'female' or model
    local drawable, texture = GetPedDrawableVariation(ped, 6), GetPedTextureVariation(ped, 6)
    local key = ('%s:%s:%s'):format(sex, drawable, texture)
    if key ~= reported then
        reported = key
        TriggerServerEvent('ms_police:shoes', sex, drawable, texture)
    end
end

local lastStep, lastSkid

local function walk()
    local ped = cache.ped
    local coords = GetEntityCoords(ped)
    if lastStep and #(coords - lastStep) < cfg.stepDistance then return end
    if not IsPedOnFoot(ped) or IsPedSwimming(ped) or IsEntityInWater(ped) or IsPedFalling(ped) or IsPedRagdoll(ped) or IsPedClimbing(ped) then return end
    if (Police.marksUntil or 0) < GetGameTimer() and not softBelow(ped) then return end
    lastStep = coords
    TriggerServerEvent('ms_police:step')
end

local TYRELESS = { [14] = true, [15] = true, [16] = true, [21] = true } -- Boot, Hubschrauber, Flugzeug, Zug

local function skidding(vehicle)
    if IsVehicleInBurnout(vehicle) then return true end
    local speed = GetEntitySpeedVector(vehicle, true)
    if #speed < 5.0 then return false end
    if math.abs(speed.x) > 3.5 or IsControlPressed(0, 76) then return true end -- quer oder Handbremse
    return speed.y > 14.0 and IsControlPressed(0, 72) or softBelow(vehicle)     -- Vollbremsung oder weicher Boden
end

local function drive(vehicle)
    local coords = GetEntityCoords(vehicle)
    if lastSkid and #(coords - lastSkid) < cfg.skidDistance then return end
    local class = GetVehicleClass(vehicle)
    if TYRELESS[class] or not IsVehicleOnAllWheels(vehicle) or IsEntityInWater(vehicle) or not skidding(vehicle) then return end
    lastSkid = coords
    TriggerServerEvent('ms_police:skid', GetVehicleWheelType(vehicle), GetVehicleMod(vehicle, 23), class) -- 23 = Vorderräder
end

CreateThread(function()
    while true do
        Wait(cache.vehicle and 200 or 500)
        reportShoes()
        if not (cfg.ignoreOfficers and Police.isOfficer()) then
            if not cache.vehicle then
                walk()
            elseif cache.seat == -1 then
                drive(cache.vehicle)
            end
        end
    end
end)
