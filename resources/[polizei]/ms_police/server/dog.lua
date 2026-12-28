-- Spürhund. Der Server merkt sich nur den Zustand am Spieler, den Hund stellt jeder Client selbst dar.
-- state.ms_police_dog = false oder { mode = 'follow' | 'search' | 'alert', net = Netzwerk-ID des Ziels }
local cfg = Config.Dog
local searching = {}
local words, items, ignore = {}, {}, {}
for _, word in ipairs(cfg.drugWords) do words[word] = true end
for _, name in ipairs(cfg.drugItems) do items[name] = true end
for _, name in ipairs(cfg.ignore) do ignore[name] = true end

local function get(source)
    local state = Player(source).state.ms_police_dog
    return type(state) == 'table' and state or nil
end

local function set(source, value)
    Player(source).state:set('ms_police_dog', value, true)
end

local function smell(name)
    name = tostring(name)
    if ignore[name] then return nil end
    if name:sub(1, 7):upper() == 'WEAPON_' or name:sub(1, 5) == 'ammo-' then return 'weapon' end
    if items[name] then return 'drug' end
    for word in name:gmatch('[^_%-]+') do
        if words[word] then return 'drug' end
    end
end

-- Riecht auch in Taschen, die als Behälter im Inventar liegen
local function sniff(inventory, found, depth)
    local ok, slots = pcall(function() return exports.ox_inventory:GetInventoryItems(inventory) end)
    for _, slot in pairs(ok and type(slots) == 'table' and slots or {}) do
        if type(slot) == 'table' and slot.name then
            local kind = smell(slot.name)
            if kind then found[kind] = true end
            if depth < 2 and slot.metadata and slot.metadata.container then
                local good, bag = pcall(function() return exports.ox_inventory:GetContainerFromSlot(inventory, slot.slot) end)
                if good and type(bag) == 'table' and bag.id then sniff(bag.id, found, depth + 1) end
            end
        end
    end
end

-- Ziel aus der Netzwerk-ID: Fahrzeug oder Spieler. Gibt Entity und bei Spielern deren ID zurück.
local function target(source, net)
    local entity = math.type(net) == 'integer' and NetworkGetEntityFromNetworkId(net) or 0
    if entity == 0 or not DoesEntityExist(entity) or GetEntityRoutingBucket(entity) ~= GetPlayerRoutingBucket(source) then return nil end
    if GetEntityType(entity) == 2 then return entity end
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= source and GetPlayerPed(id) == entity then return entity, id end
    end
end

ESX.RegisterUsableItem(cfg.item, function(source)
    if get(source) then
        set(source, false)
        return Police.notify(source, 'inform', 'Dein Hund läuft zurück.')
    end
    if not Police.officer(source, cfg.jobs) then return Police.notify(source, 'error', 'Der Hund hört nicht auf dich.') end
    Police.action(source, { label = 'Hund rufen', time = 1500, anim = 'whistle', finish = function()
        if not Police.officer(source, cfg.jobs) then return false, 'Der Hund hört nicht auf dich.' end
        set(source, { mode = 'follow' })
        return true, 'Dein Hund ist da. Setze ihn mit ox_target auf ein Fahrzeug oder eine Person an.'
    end })
end)

RegisterNetEvent('ms_police:dog:search', function(net)
    local source = source
    if searching[source] or not get(source) or not Police.officer(source, cfg.jobs) then return end
    local entity, person = target(source, net)
    if not entity or not Police.near(source, GetEntityCoords(entity), 8.0) then
        return Police.notify(source, 'error', 'Das ist zu weit weg.', 'Spürhund')
    end

    searching[source] = true
    set(source, { mode = 'search', net = net })
    if person then Police.notify(person, 'inform', 'Ein Spürhund beschnuppert dich.') end
    Wait(cfg.searchTime)
    searching[source] = nil

    -- Inzwischen weggeschickt oder vom Server gegangen?
    local state = ESX.GetPlayerFromId(source) and get(source)
    if not state or state.mode ~= 'search' then return end
    local now, same = target(source, net)
    if now ~= entity or same ~= person or not Police.near(source, GetEntityCoords(entity), 15.0) then
        set(source, { mode = 'follow' })
        return Police.notify(source, 'error', 'Dein Hund hat die Spur verloren.', 'Spürhund')
    end

    local found = {}
    if person then
        sniff(person, found, 0)
    else
        local plate = GetVehicleNumberPlateText(entity)
        for _, kind in ipairs({ 'trunk', 'glove' }) do sniff({ id = kind .. plate, netid = net }, found, 1) end
    end
    if not get(source) then return end

    if not found.drug and not found.weapon then
        set(source, { mode = 'follow' })
        return Police.notify(source, 'inform', 'Dein Hund findet nichts.', 'Spürhund')
    end
    set(source, { mode = 'alert', net = net })
    local what = found.drug and found.weapon and 'Drogen und Waffen' or found.drug and 'Drogen' or 'Waffen'
    Police.notify(source, 'success', ('Dein Hund schlägt an: %s.'):format(what), 'Spürhund')
    Wait(8000)
    state = ESX.GetPlayerFromId(source) and get(source)
    if state and state.mode == 'alert' then set(source, { mode = 'follow' }) end
end)

-- Dienstende, Jobwechsel oder Charakterwechsel: Der Hund geht
AddEventHandler('esx:setJob', function(source)
    if get(source) and not Police.officer(source, cfg.jobs) then set(source, false) end
end)

AddEventHandler('esx:playerLogout', function(source)
    if get(source) then set(source, false) end
end)

AddEventHandler('playerDropped', function()
    searching[source] = nil
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do
        if get(id) then set(id, false) end
    end
end)
