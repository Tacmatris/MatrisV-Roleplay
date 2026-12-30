-- Schiebt die Raeder passend zu den Kotfluegelverbreiterungen nach aussen (Meter je Seite).
-- Nutzt ihr schon ein Skript fuer Spurbreite, hier auf false stellen.
local ENABLED = true
local MODEL = `dinkasre`
local FRONT = { [2] = 0.012, [3] = 0.028, [4] = 0.028, [5] = 0.028, [6] = 0.045, [7] = 0.05, [8] = 0.028 }  -- Slot 8
local REAR = { [2] = 0.012, [3] = 0.028, [4] = 0.028, [5] = 0.028, [6] = 0.045, [7] = 0.05 }  -- Slot 9
local RANGE = 80.0

local base = {}

local function apply(veh)
    local front = FRONT[GetVehicleMod(veh, 8)] or 0.0
    local rear = REAR[GetVehicleMod(veh, 9)] or 0.0
    local known = base[veh]
    if not known then
        if front == 0.0 and rear == 0.0 then return end
        known = {}
        for wheel = 0, 3 do known[wheel] = GetVehicleWheelXOffset(veh, wheel) end
        base[veh] = known
    end
    for wheel = 0, 3 do
        local x = known[wheel]
        local add = wheel < 2 and front or rear
        local target = x + (x < 0.0 and -add or add)
        if math.abs(GetVehicleWheelXOffset(veh, wheel) - target) > 0.001 then
            SetVehicleWheelXOffset(veh, wheel, target)
        end
    end
end

CreateThread(function()
    while ENABLED do
        local origin = GetFinalRenderedCamCoord()
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(veh) == MODEL and #(GetEntityCoords(veh) - origin) < RANGE then
                apply(veh)
            end
        end
        for veh in pairs(base) do
            if not DoesEntityExist(veh) then base[veh] = nil end
        end
        Wait(500)
    end
end)
