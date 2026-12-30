-- Kern des Servers: Rechte, Meldungen, Handlungen mit Fortschritt, benutzbare Items
FW = {}
RESOURCE = GetCurrentResourceName()

function FW.notify(source, kind, text, title)
    if source and source > 0 then
        TriggerClientEvent('ox_lib:notify', source, { type = kind, title = title, description = text, duration = 6000 })
    end
end

function FW.coords(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped), ped
end

function FW.near(source, coords, distance)
    local own = FW.coords(source)
    return own ~= nil and coords ~= nil and #(own - vec3(coords.x, coords.y, coords.z)) <= distance
end

function FW.isFire(source) return Bridge.hasJob(source, Config.FireJobs) end
function FW.isMedic(source) return Bridge.hasJob(source, Config.MedicalJobs) end
function FW.isForensic(source) return Bridge.hasJob(source, Config.ForensicJobs) end
function FW.isAdmin(source) return source == 0 or IsPlayerAceAllowed(source, 'command.stationcreator') end

function FW.inVehicle(source)
    local ped = GetPlayerPed(source)
    return ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0
end

-- Einfache Bremse je Spieler und Vorgang
local last = {}
function FW.throttle(source, key, ms)
    local now = GetGameTimer()
    last[source] = last[source] or {}
    if last[source][key] and now - last[source][key] < ms then return false end
    last[source][key] = now
    return true
end

-- Fahrzeug zu einer Netzwerk-ID, nil wenn es keins ist
function FW.vehicle(netId)
    netId = math.tointeger(tonumber(netId) or 0)
    if not netId or netId <= 0 then return nil end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 2 then return entity, netId end
end

-- Punkt am Fahrzeug (rechts, vorne, oben) in der Welt. Neigung bleibt außen vor, das reicht für Abstände.
function FW.offset(entity, offset)
    local c, h = GetEntityCoords(entity), math.rad(GetEntityHeading(entity))
    return vec3(c.x + offset.x * math.cos(h) - offset.y * math.sin(h), c.y + offset.x * math.sin(h) + offset.y * math.cos(h), c.z + offset.z)
end

-- [Hash des Modells] = Eintrag aus Config.Vehicles oder aus dem /stationcreator
local truckModels, rescueModels = {}, {}

-- trucks = Löschfahrzeuge aus dem /stationcreator, garage = alle Fahrzeuge der Garagen
function FW.setVehicles(trucks, garage)
    truckModels, rescueModels = {}, {}
    for model, cfg in pairs(Config.Vehicles) do
        cfg.model = model
        truckModels[joaat(model) & 0xFFFFFFFF] = cfg
    end
    for _, t in ipairs(trucks) do truckModels[joaat(t.model) & 0xFFFFFFFF] = Util.truck(t) end
    for hash in pairs(truckModels) do rescueModels[hash] = true end
    for _, model in ipairs(Config.RescueVehicles) do rescueModels[joaat(model) & 0xFFFFFFFF] = true end
    for _, v in ipairs(garage) do rescueModels[joaat(v.model) & 0xFFFFFFFF] = true end
end
FW.setVehicles({}, {})

function FW.truckConfig(entity) return truckModels[GetEntityModel(entity) & 0xFFFFFFFF] end

function FW.rescueVehicleNear(coords, distance)
    for _, vehicle in ipairs(GetAllVehicles()) do
        if rescueModels[GetEntityModel(vehicle) & 0xFFFFFFFF] and #(GetEntityCoords(vehicle) - coords) <= distance then return vehicle end
    end
end

-- ---------------------------------------------------------------------------
-- Handlungen mit Fortschrittsanzeige. Der Client zeigt sie nur an, Bedingungen, Dauer und Ergebnis bestimmt der Server.
-- action = { label, time, anim, prop, skill = { 'easy', ... }, soft = true (Treffer zählen statt abbrechen),
--            finish = function(hits) return ok, Text oder Zeilen, Titel end, cancel = function() end }
-- ---------------------------------------------------------------------------
local actions, actionId = {}, 0

function FW.busy(source)
    local a = actions[source]
    return a ~= nil and GetGameTimer() < a.expires
end

local function dropAction(source)
    local action = actions[source]
    actions[source] = nil
    if action and action.cancel then action.cancel() end
end

function FW.action(source, action)
    if FW.busy(source) then
        FW.notify(source, 'error', 'Du bist noch beschäftigt.')
        return false
    end
    dropAction(source)
    actionId = actionId + 1
    action.id, action.start = actionId, GetGameTimer()
    action.expires = action.start + action.time + 10000 + (action.skill and #action.skill * 12000 or 0)
    actions[source] = action
    TriggerClientEvent('ms_firejob:action', source, {
        id = actionId, label = action.label, time = action.time, anim = action.anim, prop = action.prop, skill = action.skill, soft = action.soft,
    })
    return true
end

RegisterNetEvent('ms_firejob:action:cancel', function(id)
    local source = source
    if actions[source] and actions[source].id == id then dropAction(source) end
end)

lib.callback.register('ms_firejob:action:finish', function(source, id, hits)
    local action = actions[source]
    if not action or action.id ~= id then return false, 'Abgebrochen.' end
    if GetGameTimer() - action.start < action.time - 500 then
        dropAction(source)
        return false, 'Abgebrochen.'
    end
    actions[source] = nil
    local rounds = action.skill and #action.skill or 0
    return action.finish(math.floor(Util.number(hits, 0, rounds) or 0))
end)

-- ---------------------------------------------------------------------------
-- Modelle in der Hand oder am Körper (Config.Carry). Steht im State Bag, jeder Client hängt sie selbst an.
-- ---------------------------------------------------------------------------
Attach = {}
local carried = {}

function Attach.set(source, name, state)
    local own = carried[source] or {}
    if (own[name] or false) == (state or false) then return end
    own[name] = state or nil
    carried[source] = own
    local copy = {}
    for key in pairs(own) do copy[key] = true end
    if GetPlayerName(source) then Player(source).state:set('ms_firejob_props', copy, true) end
end

-- ---------------------------------------------------------------------------
-- Benutzbare Items. FW.item(name, function(source, slotId, slot) end)
-- ---------------------------------------------------------------------------
local items = {}

local function useItem(source, name, slotId)
    local handler = items[name]
    if not handler or not FW.throttle(source, 'item', 500) then return end
    local slot = slotId and Inv.slot(source, slotId)
    if not slot or slot.name ~= name then
        for _, candidate in pairs(Inv.slots(source, name)) do slot = candidate break end
    end
    if not slot or slot.name ~= name then return end
    handler(source, slot.slot, slot)
end

function FW.item(name, handler)
    items[name] = handler
    Bridge.registerUsable(name, function(source, slot) useItem(source, name, slot) end)
end

RegisterNetEvent('ms_firejob:useItem', function(name, slot)
    if type(name) == 'string' then useItem(source, name, math.tointeger(tonumber(slot) or 0)) end
end)

-- ---------------------------------------------------------------------------
-- Anfragen der Clients: FW.on('water', { op = function(source, ...) return ok, Text end })
-- ---------------------------------------------------------------------------
function FW.on(name, handlers)
    lib.callback.register('ms_firejob:' .. name, function(source, op, ...)
        local handler = handlers[op]
        if not handler or not FW.throttle(source, name .. op, 250) then return false end
        return handler(source, ...)
    end)
end

AddEventHandler('playerDropped', function()
    local source = source
    dropAction(source)
    last[source], carried[source] = nil, nil
end)

-- Prüft beim Start, ob ox_inventory alle Items kennt
CreateThread(function()
    Wait(4000)
    local wanted, missing = {}, {}
    for _, item in pairs(Config.Items) do wanted[item] = true end
    for item in pairs(Config.Placeables) do wanted[item] = true end
    for item in pairs(Config.Arson.items) do wanted[item] = true end
    for item in pairs(wanted) do
        if not Inv.exists(item) then missing[#missing + 1] = item end
    end
    table.sort(missing)
    if #missing > 0 then
        print(('^3[ms_firejob] In ox_inventory/data/items.lua fehlen: %s. Die Zeilen stehen in install/items.lua.^0'):format(table.concat(missing, ', ')))
    end
    print(('[ms_firejob] Framework: %s'):format(Bridge.framework))
end)
