-- Echte Brände: Brennende und explodierte Fahrzeuge werden zu einem Brand, der alarmiert und gelöscht werden muss
local cfg = Config.RealFires
if not cfg or not cfg.enabled then return end

local mine = {}             -- [Brand] = true
local asked, askId = {}, 0  -- offene Fragen nach dem Boden: [Nummer] = { source, coords, spec, expires }

local function ignite(source, coords, spec)
    if Util.count(mine) >= cfg.max or #Bridge.firefighters() < cfg.minOnDuty or Fires.nearest(coords, cfg.radius) then return end
    local id = Fires.start({
        coords = coords, type = spec.type, size = spec.size, max = spec.max, label = spec.label, bucket = GetPlayerRoutingBucket(source),
        cause = { kind = 'unknown' }, voice = 'vehicle_fire',
    }, source)
    if id then mine[id] = true end
end

AddEventHandler('ms_firejob:fireEnded', function(fire) mine[fire.id] = nil end)

AddEventHandler('explosionEvent', function(sender, event)
    sender = tonumber(sender)
    local spec = sender and type(event) == 'table' and cfg.explosions[event.explosionType]
    if not spec or WasEventCanceled() or not GetPlayerName(sender) then return end
    local coords = Util.vec3({ x = event.posX, y = event.posY, z = event.posZ })
    if not coords or not FW.near(sender, coords, 300.0) or Fires.nearest(coords, cfg.radius) or not FW.throttle(sender, 'explosion', 5000) then return end
    askId = askId + 1
    asked[askId] = { source = sender, coords = coords, spec = spec, expires = os.time() + 10 }
    TriggerClientEvent('ms_firejob:realfire:ground', sender, askId, coords)
end)

-- Höhe des Bodens. Kein Boden in der Nähe: in der Luft oder im Wasser explodiert, dort brennt nichts weiter.
RegisterNetEvent('ms_firejob:realfire:ground', function(id, z)
    local q = asked[id]
    if not q or q.source ~= source then return end
    asked[id] = nil
    z = Util.number(z)
    if z and math.abs(z - q.coords.z) <= 5.0 then ignite(source, vec3(q.coords.x, q.coords.y, z), q.spec) end
end)

-- Das eigene Fahrzeug brennt
RegisterNetEvent('ms_firejob:realfire:vehicle', function(netId, z)
    local source, entity = source, FW.vehicle(netId)
    z = Util.number(z)
    if not entity or not z or not FW.throttle(source, 'vehicleFire', 60000) then return end
    local c = GetEntityCoords(entity)
    if math.abs(z - c.z) <= 5.0 and FW.near(source, c, 100.0) then ignite(source, vec3(c.x, c.y, z), cfg.vehicle) end
end)

CreateThread(function()
    while true do
        Wait(10000)
        for id, q in pairs(asked) do if q.expires < os.time() then asked[id] = nil end end
    end
end)
