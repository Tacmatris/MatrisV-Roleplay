-- Hängt Modelle an Hände und Rücken der Spieler in der Nähe: Strahlrohr, Atemschutzgerät, Spreizer, Krücke.
-- Was jemand trägt, steht im State Bag "ms_firejob_props". Die Modelle sind lokal und kosten kein Netzwerk.
Attach = {}
local shown = {}    -- [server id] = { ped, props = { [Name] = entity } }

local function clear(id)
    for _, entity in pairs(shown[id] and shown[id].props or {}) do FW.delete(entity) end
    shown[id] = nil
end

function Attach.get(id, name)
    return shown[id] and shown[id].props[name]
end

local function add(ped, name)
    local c = Config.Carry[name]
    local model = c and FW.model(c.models)
    if not model or not DoesEntityExist(ped) then return nil end
    local at = GetEntityCoords(ped)
    local entity = CreateObjectNoOffset(model, at.x, at.y, at.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityCollision(entity, false, false)
    AttachEntityToEntity(entity, ped, c.boneIndex or GetPedBoneIndex(ped, c.bone), c.pos.x, c.pos.y, c.pos.z, c.rot.x, c.rot.y, c.rot.z, true, true, false, true, 1, true)
    return entity
end

local function update(player)
    local id, ped = GetPlayerServerId(player), GetPlayerPed(player)
    local wanted = Player(id).state.ms_firejob_props
    local near = ped ~= 0 and #(GetEntityCoords(ped) - GetEntityCoords(cache.ped)) < 70.0
    if not near or type(wanted) ~= 'table' or not next(wanted) then
        if shown[id] then clear(id) end
        return
    end
    if shown[id] and shown[id].ped ~= ped then clear(id) end
    shown[id] = shown[id] or { ped = ped, props = {} }
    local inVehicle = IsPedInAnyVehicle(ped, false)
    for name, entity in pairs(shown[id].props) do
        if not wanted[name] or not DoesEntityExist(entity) or (inVehicle and name ~= 'scba') then
            FW.delete(entity)
            shown[id].props[name] = nil
        end
    end
    for name in pairs(wanted) do
        if not shown[id].props[name] and not (inVehicle and name ~= 'scba') then
            local entity = add(ped, name)
            -- während des Ladens kann der Spieler verschwunden sein
            if entity and shown[id] then shown[id].props[name] = entity elseif entity then FW.delete(entity) return end
        end
    end
end

CreateThread(function()
    while true do
        local present = {}
        for _, player in ipairs(GetActivePlayers()) do
            present[GetPlayerServerId(player)] = true
            update(player)
        end
        for id in pairs(shown) do if not present[id] then clear(id) end end
        Wait(700)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for id in pairs(shown) do clear(id) end
end)
