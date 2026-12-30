-- Echte Brände: meldet, wenn das eigene Fahrzeug brennt, und misst für den Server den Boden an einer Explosion
local cfg = Config.RealFires
if not cfg or not cfg.enabled then return end

local function ground(c)
    local found, z = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.5, false)
    if not found then return nil end
    local wet, level = GetWaterHeight(c.x, c.y, c.z + 1.5)
    if (wet == true or wet == 1) and level > z + 0.3 then return nil end
    return z
end

RegisterNetEvent('ms_firejob:realfire:ground', function(id, coords)
    TriggerServerEvent('ms_firejob:realfire:ground', id, ground(coords) or false)
end)

-- Auch kurz nach dem Aussteigen, aus einem brennenden Auto steigt man ja aus
CreateThread(function()
    local vehicle, until_, reported = nil, 0, nil
    while true do
        Wait(1500)
        if cache.vehicle and cache.seat == -1 then vehicle, until_ = cache.vehicle, GetGameTimer() + 60000 end
        if vehicle and (GetGameTimer() > until_ or not DoesEntityExist(vehicle)) then vehicle = nil end
        if vehicle and vehicle ~= reported and NetworkGetEntityIsNetworked(vehicle) then
            local health = GetVehicleEngineHealth(vehicle)
            if (IsEntityOnFire(vehicle) or health < 0.0 and health > -3900.0) and GetEntitySpeed(vehicle) < 4.0 and GetEntitySubmergedLevel(vehicle) < 0.3 then
                local z = ground(GetEntityCoords(vehicle))
                if z then
                    reported = vehicle
                    TriggerServerEvent('ms_firejob:realfire:vehicle', NetworkGetNetworkIdFromEntity(vehicle), z)
                end
            end
        end
    end
end)
