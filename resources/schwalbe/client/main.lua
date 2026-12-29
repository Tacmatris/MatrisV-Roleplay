local MODEL  = `schwalbe`
local NEEDLE = `schwalbe_needle`
local ANGLE_ZERO, ANGLE_SPAN = 125.0, 250.0      -- muss zum Zifferblatt passen (tools/schwalbe/textures.py)

local bikes   = {}      -- [Fahrzeug] = { needle = Objekt, bone = Index, kmh = Zahl }

local function dropNeedle(data)
    if data.needle and DoesEntityExist(data.needle) then
        DeleteEntity(data.needle)
    end
    data.needle = nil
end

local function makeNeedle(veh, data)
    if not HasModelLoaded(NEEDLE) then
        RequestModel(NEEDLE)
        return
    end
    local bone = GetEntityBoneIndexByName(veh, 'misc_e')
    if bone == -1 then return end
    local pos = GetEntityCoords(veh)
    local obj = CreateObjectNoOffset(NEEDLE, pos.x, pos.y, pos.z, false, false, false)
    if obj == 0 then return end
    SetEntityCollision(obj, false, false)
    data.needle, data.bone, data.angle = obj, bone, nil
end

-- Lack: Standardfarbe -> Werkston, sonst Werkston wieder entfernen
local function isFactory(r, g, b)
    local c = Config.FactoryRGB
    return r == c[1] and g == c[2] and b == c[3]
end

local function updatePaint(veh)
    local prim, sec = GetVehicleColours(veh)
    local c = Config.FactoryRGB
    if not GetIsVehiclePrimaryColourCustom(veh) then
        if prim == Config.FactoryIndex then SetVehicleCustomPrimaryColour(veh, c[1], c[2], c[3]) end
    elseif prim ~= Config.FactoryIndex and isFactory(GetVehicleCustomPrimaryColour(veh)) then
        ClearVehicleCustomPrimaryColour(veh)
    end
    if not GetIsVehicleSecondaryColourCustom(veh) then
        if sec == Config.FactoryIndex then SetVehicleCustomSecondaryColour(veh, c[1], c[2], c[3]) end
    elseif sec ~= Config.FactoryIndex and isFactory(GetVehicleCustomSecondaryColour(veh)) then
        ClearVehicleCustomSecondaryColour(veh)
    end
end

local function isOn(veh, extra)
    local v = IsVehicleExtraTurnedOn(veh, extra)
    return v == true or v == 1
end

-- extra_1 = Staender unten, extra_2 = Staender oben
local function updateStand(veh)
    local driver = GetPedInVehicleSeat(veh, -1)
    local down = driver == 0 or not DoesEntityExist(driver)
    if isOn(veh, 1) == down and isOn(veh, 2) ~= down then return end
    SetVehicleAutoRepairDisabled(veh, true)      -- sonst repariert das Umschalten das Fahrzeug
    SetVehicleExtra(veh, 1, not down)
    SetVehicleExtra(veh, 2, down)
end

-- Fahrzeuge in der Naehe suchen, Lack und Staender pflegen
CreateThread(function()
    while true do
        local me = GetEntityCoords(PlayerPedId())
        local seen = {}
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(veh) == MODEL then
                seen[veh] = true
                local data = bikes[veh] or { kmh = 0.0 }
                bikes[veh] = data
                if NetworkHasControlOfEntity(veh) or not NetworkGetEntityIsNetworked(veh) then
                    if Config.FactoryPaint then updatePaint(veh) end
                    if Config.AutoStand then updateStand(veh) end
                end
                if #(GetEntityCoords(veh) - me) < Config.NeedleDistance then
                    if not (data.needle and DoesEntityExist(data.needle)) then makeNeedle(veh, data) end
                else
                    dropNeedle(data)
                end
            end
        end
        for veh, data in pairs(bikes) do
            if not seen[veh] then
                dropNeedle(data)
                bikes[veh] = nil
            end
        end
        Wait(next(bikes) and 250 or 1000)
    end
end)

-- Nadel jeden Frame nachfuehren
CreateThread(function()
    while true do
        local active = false
        for veh, data in pairs(bikes) do
            if data.needle and DoesEntityExist(data.needle) and DoesEntityExist(veh) then
                active = true
                local target = math.min(GetEntitySpeed(veh) * 3.6, Config.DialMax * 1.03)
                data.kmh = data.kmh + (target - data.kmh) * math.min(1.0, GetFrameTime() * 7.0)
                local angle = ANGLE_ZERO - data.kmh / Config.DialMax * ANGLE_SPAN
                if not data.angle or math.abs(angle - data.angle) > 0.05 or not IsEntityAttachedToEntity(data.needle, veh) then
                    data.angle = angle
                    AttachEntityToEntity(data.needle, veh, data.bone, 0.0, 0.0, 0.0, 0.0, 0.0, angle, false, false, false, false, 2, true)
                end
            end
        end
        Wait(active and 0 or 300)
    end
end)

if Config.TestCommand then
    RegisterCommand('schwalbe', function()
        RequestModel(MODEL)
        while not HasModelLoaded(MODEL) do Wait(0) end
        local ped = PlayerPedId()
        local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.0, 0.3)
        local veh = CreateVehicle(MODEL, pos.x, pos.y, pos.z, GetEntityHeading(ped) + 90.0, true, false)
        SetVehicleModKit(veh, 0)
        SetVehicleOnGroundProperly(veh)
        SetModelAsNoLongerNeeded(MODEL)
    end, false)
end

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, data in pairs(bikes) do dropNeedle(data) end
end)
