-- Absperrungen, Kegel, Scheinwerfer und Fackeln. Wie beim Nagelband stellt jeder Client sie selbst auf.
local cfg = Config.Props
local props, nextId = {}, 0

local function public(prop)
    return { id = prop.id, item = prop.item, coords = prop.coords, heading = prop.heading }
end

local function mayUse(source)
    return not cfg.policeOnly or Police.officer(source) ~= nil
end

local function countOwn(identifier)
    local count = 0
    for _, prop in pairs(props) do
        if prop.owner == identifier then count = count + 1 end
    end
    return count
end

local function remove(id)
    props[id] = nil
    TriggerClientEvent('ms_police:props:remove', -1, id)
end

local function placeable(source)
    local coords, ped = Police.coords(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not coords or not xPlayer or not mayUse(source) then return nil, 'Damit kannst du nicht umgehen.' end
    if GetVehiclePedIsIn(ped, false) ~= 0 or GetPlayerRoutingBucket(source) ~= 0 then return nil, 'Hier kannst du nichts aufstellen.' end
    if countOwn(xPlayer.identifier) >= cfg.maxPerOfficer then return nil, 'Du hast schon genug aufgestellt.' end
    return coords, ped
end

for item in pairs(cfg.items) do
    ESX.RegisterUsableItem(item, function(source)
        local coords, reason = placeable(source)
        if not coords then return Police.notify(source, 'error', reason) end
        TriggerClientEvent('ms_police:props:deploy', source, item)
    end)
end

-- Gibt Erfolg, Meldung und ob noch ein weiteres Item da ist zurück
lib.callback.register('ms_police:props:place', function(source, item, at, heading)
    heading = tonumber(heading)
    if type(item) ~= 'string' or not cfg.items[item] or type(at) ~= 'vector3' or not heading or not (math.abs(heading) <= 720) then
        return false, 'Das geht hier nicht.'
    end
    local own, reason = placeable(source)
    if not own then return false, reason end
    if not (#(own - at) <= cfg.reach + 1.0) then return false, 'Das ist zu weit weg.' end
    if not Police.throttle(source, 'props', cfg.placeTime - 300) then return false, 'Nicht so schnell.' end
    if not exports.ox_inventory:RemoveItem(source, item, 1) then return false, 'Das hast du nicht mehr dabei.' end

    nextId = nextId + 1
    props[nextId] = {
        id = nextId, item = item, coords = at, heading = heading % 360.0,
        owner = ESX.GetPlayerFromId(source).identifier,
        expires = os.time() + (cfg.items[item].lifetime or cfg.lifetime) * 60,
    }
    TriggerClientEvent('ms_police:props:add', -1, public(props[nextId]))
    return true, nil, Police.hasItem(source, item)
end)

lib.callback.register('ms_police:props:pickup', function(source, id)
    local prop = props[id]
    if not prop then return false, 'Das steht nicht mehr hier.' end
    if not mayUse(source) or not Police.near(source, prop.coords, 4.0) then return false, 'Das geht gerade nicht.' end
    if not exports.ox_inventory:CanCarryItem(source, prop.item, 1) then return false, 'Du kannst das nicht mehr tragen.' end
    remove(id)
    exports.ox_inventory:AddItem(source, prop.item, 1)
    return true
end)

lib.callback.register('ms_police:props:list', function()
    local list = {}
    for _, prop in pairs(props) do list[#list + 1] = public(prop) end
    return list
end)

CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for id, prop in pairs(props) do
            if prop.expires <= now then remove(id) end
        end
    end
end)
