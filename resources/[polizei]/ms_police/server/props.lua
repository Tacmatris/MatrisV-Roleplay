-- Absperrungen, Kegel und Scheinwerfer. Wie beim Nagelband stellt jeder Client sie selbst auf.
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

for item, look in pairs(cfg.items) do
    ESX.RegisterUsableItem(item, function(source)
        local coords, reason = placeable(source)
        if not coords then return Police.notify(source, 'error', reason) end
        Police.action(source, { label = ('%s aufstellen'):format(look.label), time = cfg.placeTime, anim = 'putdown', finish = function()
            local at, ped = placeable(source)
            if not at then return false, ped end
            if not exports.ox_inventory:RemoveItem(source, item, 1) then return false, 'Das hast du nicht mehr dabei.' end

            nextId = nextId + 1
            local heading = GetEntityHeading(ped)
            local rad = math.rad(heading)
            props[nextId] = {
                id = nextId, item = item, heading = heading,
                coords = at + vec3(-math.sin(rad), math.cos(rad), 0.0) * cfg.gap,
                owner = ESX.GetPlayerFromId(source).identifier,
                expires = os.time() + cfg.lifetime * 60,
            }
            TriggerClientEvent('ms_police:props:add', -1, public(props[nextId]))
            return true
        end })
    end)
end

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
        Wait(60000)
        local now = os.time()
        for id, prop in pairs(props) do
            if prop.expires <= now then remove(id) end
        end
    end
end)
