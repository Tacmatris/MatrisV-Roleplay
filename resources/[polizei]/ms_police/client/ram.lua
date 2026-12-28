-- Ramme: Türen aus dem Türsystem von GTA finden und aufhalten
local LOCKED = { [1] = true, [2] = true, [4] = true }
local broken = {}   -- [Tür] = { till, before = Zustand vor dem Rammen }
local running = false

-- Nächste verschlossene Tür und ihr zweiter Flügel
lib.callback.register('ms_police:ram:find', function()
    local here, list = GetEntityCoords(cache.ped), {}
    for _, entry in ipairs(DoorSystemGetActive()) do
        local hash, entity = entry[1], entry[2]
        if LOCKED[DoorSystemGetDoorState(hash)] and entity and entity ~= 0 and DoesEntityExist(entity) then
            local min, max = GetModelDimensions(GetEntityModel(entity))
            local centre = (min + max) / 2   -- der Nullpunkt einer Tür liegt am Scharnier
            local coords = GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z)
            list[#list + 1] = { hash = hash, coords = coords, distance = #(coords - here) }
        end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    if not list[1] or list[1].distance > Config.Ram.distance then return {} end
    local second = list[2] and #(list[2].coords - list[1].coords) < 2.5 and list[2] or nil
    return { list[1], second }
end)

-- Das Türscript hält die Tür weiter für verschlossen und würde sie wieder schließen, deshalb hier aufhalten
RegisterNetEvent('ms_police:ram:open', function(hashes, seconds)
    for _, hash in ipairs(hashes) do
        broken[hash] = { till = GetGameTimer() + seconds * 1000, before = broken[hash] and broken[hash].before }
    end
    if running then return end
    running = true
    CreateThread(function()
        while next(broken) do
            for hash, door in pairs(broken) do
                local known = IsDoorRegisteredWithSystem(hash)
                if GetGameTimer() >= door.till then
                    if known and door.before then DoorSystemSetDoorState(hash, door.before, false, true) end
                    broken[hash] = nil
                elseif known then
                    local state = DoorSystemGetDoorState(hash)
                    if LOCKED[state] then
                        door.before = door.before or state
                        DoorSystemSetDoorState(hash, 0, false, true)
                    end
                end
            end
            Wait(250)
        end
        running = false
    end)
end)
