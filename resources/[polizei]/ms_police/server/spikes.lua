-- strips[id] = { id, coords, heading, owner, expires }
local strips = {}
local nextId = 0
local cfg = Config.Spikes

local function public(strip)
    return { id = strip.id, coords = strip.coords, heading = strip.heading }
end

local function remove(id)
    strips[id] = nil
    TriggerClientEvent('ms_police:spikes:remove', -1, id)
end

local function mayUse(source)
    return not cfg.policeOnly or Police.officer(source) ~= nil
end

local function countOwn(identifier)
    local count = 0
    for _, strip in pairs(strips) do
        if strip.owner == identifier then count = count + 1 end
    end
    return count
end

ESX.RegisterUsableItem(cfg.item, function(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return end
    if not mayUse(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    if countOwn(xPlayer.identifier) >= cfg.maxPerOfficer then
        return Police.notify(source, 'error', 'Du hast schon genug Nagelbänder ausgelegt.')
    end
    TriggerClientEvent('ms_police:spikes:deploy', source)
end)

lib.callback.register('ms_police:spikes:place', function(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    local coords, ped = Police.coords(source)
    if not xPlayer or not coords or not mayUse(source) then return false end
    if GetVehiclePedIsIn(ped, false) ~= 0 or GetPlayerRoutingBucket(source) ~= 0 then return false end
    if countOwn(xPlayer.identifier) >= cfg.maxPerOfficer then return false end
    if not exports.ox_inventory:RemoveItem(source, cfg.item, 1) then return false end

    nextId = nextId + 1
    strips[nextId] = {
        id = nextId,
        coords = coords,
        heading = GetEntityHeading(ped),
        owner = xPlayer.identifier,
        expires = os.time() + cfg.lifetime * 60,
    }
    TriggerClientEvent('ms_police:spikes:add', -1, public(strips[nextId]))
    return true
end)

lib.callback.register('ms_police:spikes:pickup', function(source, id)
    local strip = strips[id]
    if not strip or not mayUse(source) or not Police.near(source, strip.coords, 14.0) then return false end
    if not exports.ox_inventory:CanCarryItem(source, cfg.item, 1) then
        Police.notify(source, 'error', 'Du kannst das nicht mehr tragen.')
        return false
    end
    remove(id)
    exports.ox_inventory:AddItem(source, cfg.item, 1)
    return true
end)

lib.callback.register('ms_police:spikes:list', function()
    local list = {}
    for _, strip in pairs(strips) do list[#list + 1] = public(strip) end
    return list
end)

CreateThread(function()
    while true do
        Wait(30000)
        local now = os.time()
        for id, strip in pairs(strips) do
            if strip.expires <= now then remove(id) end
        end
    end
end)
