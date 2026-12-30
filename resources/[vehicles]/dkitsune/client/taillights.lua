-- Farbiger Lichtschein der Rueckleuchten auf Strasse und Umgebung.
-- GTA kennt je Fahrzeugmodell nur eine Lichtfarbe, deshalb ist der rote Schein in carcols.meta (Lights 214)
-- abgeschaltet und wird hier passend zum eingebauten Tuningteil gezeichnet.
local MODEL = `dkitsune`
local MOD_TYPE = 2      -- VMT_BUMPER_R, Slot der Rueckleuchten
local RANGE = 60.0     -- Meter, bis zu denen der Schein gezeichnet wird

local COLORS = {
    [-1] = { 255, 12, 6 },    -- Rot (Serie)
    [0]  = { 255, 255, 255 }, -- Weiss
    [1]  = { 0, 225, 255 },   -- Cyan
    [2]  = { 255, 195, 0 },   -- Gelb
    [3]  = { 255, 50, 160 },  -- Pink
    [4]  = { 145, 30, 255 },  -- Lila
    [5]  = { 10, 35, 255 },   -- Dunkelblau
}

local nearby = {}

local function isOn(value)
    return value == true or value == 1
end

CreateThread(function()
    while true do
        local found = {}
        local origin = GetFinalRenderedCamCoord()
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(veh) == MODEL and #(GetEntityCoords(veh) - origin) < RANGE then
                found[#found + 1] = {
                    veh = veh,
                    color = COLORS[GetVehicleMod(veh, MOD_TYPE)] or COLORS[-1],
                    left = GetEntityBoneIndexByName(veh, 'taillight_l'),
                    right = GetEntityBoneIndexByName(veh, 'taillight_r'),
                }
            end
        end
        nearby = found
        Wait(500)
    end
end)

CreateThread(function()
    while true do
        if #nearby == 0 then
            Wait(500)
        else
            for _, v in ipairs(nearby) do
                if DoesEntityExist(v.veh) and GetIsVehicleEngineRunning(v.veh) and IsEntityVisible(v.veh) then
                    local _, low, high = GetVehicleLightsState(v.veh)
                    local power = (isOn(low) or isOn(high)) and 1.2 or 0.0
                    if GetVehicleWheelBrakePressure(v.veh, 0) > 0.05 then power = 3.0 end
                    if power > 0.0 then
                        local back = -GetEntityForwardVector(v.veh)
                        local c = v.color
                        for _, bone in ipairs({ v.left, v.right }) do
                            if bone ~= -1 then
                                local p = GetWorldPositionOfEntityBone(v.veh, bone) + back * 0.12
                                DrawSpotLight(p.x, p.y, p.z, back.x, back.y, back.z - 0.35, c[1], c[2], c[3], 5.0, power, 0.0, 65.0, 8.0)
                            end
                        end
                    end
                end
            end
            Wait(0)
        end
    end
end)
