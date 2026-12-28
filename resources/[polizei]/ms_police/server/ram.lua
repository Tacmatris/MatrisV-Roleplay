-- Ramme: öffnet die nächste verschlossene Tür. Reihenfolge: Config.Ram.findDoor, ox_doorlock, sonst das Türsystem
-- von GTA. Das benutzen die meisten Türscripts, deshalb muss ms_police sie nicht kennen.
local cfg = Config.Ram

local function oxDoors()
    return GetResourceState('ox_doorlock') == 'started' and exports.ox_doorlock:getAllDoors() or {}
end

local function doorCoords(door)
    return door.coords and vec3(door.coords.x, door.coords.y, door.coords.z)
end

local function protected(coords, name)
    for _, entry in ipairs(cfg.protected) do
        if type(entry) == 'string' then
            if entry == name then return true end
        elseif #(vec3(entry.x, entry.y, entry.z) - coords) < 2.0 then
            return true
        end
    end
    return false
end

local function oxDoor(coords)
    local best, distance = nil, cfg.distance
    for _, door in pairs(oxDoors()) do
        local c = door.state == 1 and doorCoords(door)
        local gap = c and #(c - coords)
        if gap and gap <= distance and not protected(c, door.name) then best, distance = door, gap end
    end
    return best and function() return exports.ox_doorlock:setDoorState(best.id, 0) end
end

-- Türen aus ox_doorlock stehen auch im Türsystem von GTA, dort aber ohne Namen
local function oxName(coords)
    local name, distance = nil, 2.0
    for _, door in pairs(oxDoors()) do
        local c = doorCoords(door)
        local gap = c and #(c - coords)
        if gap and gap < distance then name, distance = door.name, gap end
    end
    return name
end

-- Der Server kennt das Türsystem nicht. Der Client nennt die Türen, der Server prüft den Abstand.
local function gameDoor(source, coords)
    local found = lib.callback.await('ms_police:ram:find', source)
    local hashes = {}
    for i = 1, type(found) == 'table' and math.min(#found, 2) or 0 do -- zwei Flügel einer Tür
        local door = type(found[i]) == 'table' and found[i] or {}
        if math.type(door.hash) == 'integer' and type(door.coords) == 'vector3' and #(door.coords - coords) <= 6.0
            and not protected(door.coords, oxName(door.coords)) then
            hashes[#hashes + 1] = door.hash
        end
    end
    return #hashes > 0 and function() TriggerClientEvent('ms_police:ram:open', -1, hashes, cfg.openTime) end or nil
end

-- Gibt eine Funktion zurück, die die Tür öffnet, sonst nil
local function lockedDoor(source, coords)
    return cfg.findDoor(source, coords) or oxDoor(coords) or gameDoor(source, coords)
end

ESX.RegisterUsableItem(cfg.item, function(source)
    if not Police.officer(source, cfg.jobs) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    local coords, ped = Police.coords(source)
    if not coords or GetVehiclePedIsIn(ped, false) ~= 0 or not lockedDoor(source, coords) then
        return Police.notify(source, 'error', 'Hier ist keine verschlossene Tür.')
    end
    Police.action(source, { label = 'Tür auframmen', time = cfg.time, anim = 'ram', prop = 'ram', finish = function()
        local at = Police.officer(source, cfg.jobs) and Police.coords(source)
        local open = at and lockedDoor(source, at)
        if not open or open() == false then return false, 'Die Tür gibt nicht nach.' end
        TriggerEvent('ms_police:doorRammed', source, at)
        return true, 'Die Tür ist offen.'
    end })
end)
