-- Ramme: öffnet die nächste verschlossene Tür aus ox_doorlock oder aus Config.Ram.findDoor
local cfg = Config.Ram

-- Gibt eine Funktion zurück, die die Tür öffnet, sonst nil
local function lockedDoor(source, coords)
    local open = cfg.findDoor(source, coords)
    if open then return open end
    if GetResourceState('ox_doorlock') ~= 'started' then return nil end

    local best, distance = nil, cfg.distance
    for _, door in pairs(exports.ox_doorlock:getAllDoors()) do
        local c = door.state == 1 and door.coords
        local gap = c and #(vec3(c.x, c.y, c.z) - coords)
        if gap and gap <= distance and not Util.has(cfg.protected, door.name) then best, distance = door, gap end
    end
    return best and function() return exports.ox_doorlock:setDoorState(best.id, 0) end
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
