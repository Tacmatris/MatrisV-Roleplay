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
    AttachEntityToEntity(entity, ped, c.boneIndex or GetPedBoneIndex(ped, c.bone), c.pos.x, c.pos.y, c.pos.z, c.rot.x, c.rot.y, c.rot.z, true, true, false, true, c.order or 1, true)
    return entity
end

local bottlePeds = {}
for _, model in ipairs(Config.ScbaClothes and Config.ScbaClothes.peds or {}) do bottlePeds[joaat(model) & 0xFFFFFFFF] = true end

-- Trägt jemand Kleidung, zu der schon eine Atemschutzflasche gehört? Dann kommt kein zweites Gerät auf den Rücken.
local function hasBottle(ped)
    local model = GetEntityModel(ped) & 0xFFFFFFFF
    if bottlePeds[model] then return true end
    local sex = model == joaat('mp_m_freemode_01') & 0xFFFFFFFF and 'male' or model == joaat('mp_f_freemode_01') & 0xFFFFFFFF and 'female'
    if not sex then return false end
    for component, drawables in pairs(Config.ScbaClothes and Config.ScbaClothes[sex] or {}) do
        if Util.has(drawables, GetPedDrawableVariation(ped, component)) then return true end
    end
    for _, outfit in pairs(Config.Outfits) do
        -- Jacke und Unterteil genügen, Helm und Handschuhe setzt mancher ab
        local parts = outfit.bottle and outfit[sex] and outfit[sex].components
        if parts and parts[11] and parts[11][1] == GetPedDrawableVariation(ped, 11) and (not parts[8] or parts[8][1] == GetPedDrawableVariation(ped, 8)) then return true end
    end
    return false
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
    local bottle = wanted.scba and hasBottle(ped)
    local function show(name)
        if name == 'scba' then return not bottle end
        return not inVehicle
    end
    for name, entity in pairs(shown[id].props) do
        if not wanted[name] or not DoesEntityExist(entity) or not show(name) then
            FW.delete(entity)
            shown[id].props[name] = nil
        end
    end
    for name in pairs(wanted) do
        if not shown[id].props[name] and show(name) then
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
