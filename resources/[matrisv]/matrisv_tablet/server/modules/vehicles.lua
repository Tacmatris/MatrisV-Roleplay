-- MyCar aus owned_vehicles. Position und Schloss kommen von den Fahrzeugen auf der Karte.
-- Modellname, Farbe und Karosserie ergänzt client/bridge.lua, das kann nur der Client.
local function spawned()
    local map = {}
    for _, v in ipairs(GetAllVehicles()) do map[Util.trim(GetVehicleNumberPlateText(v))] = v end
    return map
end

local function round(n) return math.floor(n + 0.5) end
local function pct(v, max) return math.max(0, math.min(100, round((tonumber(v) or max) / max * 100))) end

Router.provide('cars', function(owner)
    local rows = MySQL.query.await('SELECT * FROM owned_vehicles WHERE owner = ?', { owner }) or {}
    local out, world = {}, spawned()
    for _, r in ipairs(rows) do
        if r.type == nil or r.type == 'car' then
            local plate, p = Util.trim(r.plate), Util.decode(r.vehicle) or {}
            local ent = world[plate]
            local car = {
                plate = plate, hash = p.model, paint = p.color1, garage = r.parking or r.garage,
                fuel = pct(p.fuelLevel, 100), engine = pct(p.engineHealth, 1000), body = pct(p.bodyHealth, 1000), locked = true,
            }
            if ent then
                local c = GetEntityCoords(ent)
                car.state, car.x, car.y, car.locked = 'out', round(c.x), round(c.y), GetVehicleDoorLockStatus(ent) == 2
                car.engine, car.body, car.on = pct(GetVehicleEngineHealth(ent), 1000), pct(GetVehicleBodyHealth(ent), 1000), GetIsVehicleEngineRunning(ent)
            elseif r.stored == true or r.stored == 1 then
                car.state = 'garage'
            elseif r.pound and r.pound ~= '' then
                car.state, car.garage = 'impound', r.pound
            else
                car.state, car.garage = 'garage', car.garage or 'Nicht auf der Karte'
            end
            out[#out + 1] = car
        end
    end
    return out
end)

for _, action in ipairs({ 'lock', 'trunk', 'engine', 'horn' }) do
    Router.register('vehicle:' .. action, { ownerOnly = true }, function(ctx, p)
        local plate = Util.trim(Util.text(p.plate, 12))
        if not MySQL.scalar.await('SELECT 1 FROM owned_vehicles WHERE owner = ? AND TRIM(plate) = ?', { ctx.owner, plate }) then return Util.fail('Dieses Fahrzeug gehört dir nicht.') end
        local ent = spawned()[plate]
        if not ent then return Util.fail('Das Fahrzeug steht nicht auf der Straße.') end
        if #(GetEntityCoords(ent) - GetEntityCoords(GetPlayerPed(ctx.source))) > Config.VehicleDistance then return Util.fail('Das Fahrzeug ist außer Reichweite.') end
        -- Der Client, der das Fahrzeug gerade berechnet, führt die Aktion aus
        TriggerClientEvent('matrisv_tablet:vehicle', NetworkGetEntityOwner(ent), NetworkGetNetworkIdFromEntity(ent), action, p.on == true)
    end)
end
