-- Der Server ist die einzige Stelle, die State Bags schreibt. Clients duerfen nur bitten.
local hash = joaat(Config.Model)

local allowed = {
    mode = function(v) return Config.Modes[v] ~= nil end,
    wing = function(v) return Config.Aero.states[v] ~= nil end,
    wingBroken = function(v, veh)
        if type(v) ~= 'boolean' then return false end
        return v or GetVehicleBodyHealth(veh) >= 950.0 -- "repariert" nur, wenn es stimmt
    end,
}

-- Einfache Drossel: hoechstens 15 Anfragen in 3 Sekunden pro Spieler
local buckets = {}
local function throttled(src)
    local now = GetGameTimer()
    local b = buckets[src]
    if not b or now - b.start > 3000 then
        buckets[src] = { start = now, count = 1 }
        return false
    end
    b.count = b.count + 1
    return b.count > 15
end

local function resolve(netId)
    if type(netId) ~= 'number' then return end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh and veh ~= 0 and DoesEntityExist(veh) and GetEntityModel(veh) == hash then return veh end
end

RegisterNetEvent('avarongt:server:setState', function(netId, kind, value)
    local src = source
    if throttled(src) then return end
    local check = type(kind) == 'string' and allowed[kind]
    local veh = check and value ~= nil and resolve(netId)
    if not veh or GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end
    if check(value, veh) then Entity(veh).state:set('avarongt_' .. kind, value, true) end
end)

-- Beim Aussteigen ist der Fahrersitz schon leer, deshalb eigener Weg: nur zuruecksetzen, nur aus der Naehe.
RegisterNetEvent('avarongt:server:resetWing', function(netId)
    local src = source
    if throttled(src) then return end
    local veh = resolve(netId)
    if not veh then return end
    local driver = GetPedInVehicleSeat(veh, -1)
    if driver ~= 0 and driver ~= GetPlayerPed(src) then return end
    if #(GetEntityCoords(veh) - GetEntityCoords(GetPlayerPed(src))) > 50.0 then return end
    Entity(veh).state:set('avarongt_wing', 'rest', true)
end)

AddEventHandler('playerDropped', function() buckets[source] = nil end)
