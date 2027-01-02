-- Blips und Namen der anderen Spieler

Blips = { on = false }
Names = { on = false }

local NAME_DISTANCE = 100.0

-- ---------------------------------------------------------------------------
-- Blips
-- ---------------------------------------------------------------------------
local blips = {} -- [Server-ID] = Blip

local function createBlip(id, name, x, y, z)
    local blip = AddBlipForCoord(x, y, z)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 0)
    SetBlipScale(blip, 0.85)
    SetBlipCategory(blip, 7) -- "Andere Spieler" in der Legende
    AddTextEntry('ms_aduty_blip_' .. id, ('[%s] %s'):format(id, name:gsub('~', '')))
    BeginTextCommandSetBlipName('ms_aduty_blip_' .. id)
    EndTextCommandSetBlipName(blip)
    return blip
end

local function clearBlips()
    for id, blip in pairs(blips) do
        RemoveBlip(blip)
        blips[id] = nil
    end
end

function Blips.Set(state)
    if Blips.on == state then return end
    Blips.on = state
    if not state then return clearBlips() end

    -- Spieler in der Nähe bewegen sich flüssig, der Rest springt jede Sekunde mit der Meldung vom Server
    CreateThread(function()
        while Blips.on do
            for id, blip in pairs(blips) do
                local player = GetPlayerFromServerId(id)
                local ped = player ~= -1 and GetPlayerPed(player) or 0
                if ped ~= 0 then SetBlipCoords(blip, GetEntityCoords(ped)) end
            end
            Wait(100)
        end
    end)
end

RegisterNetEvent('ms_aduty:positions', function(list)
    if not Blips.on then return end

    local own, seen = GetPlayerServerId(PlayerId()), {}
    for _, entry in ipairs(list) do
        local id, name, x, y, z = table.unpack(entry)
        if id ~= own then
            seen[id] = true
            if not blips[id] then
                blips[id] = createBlip(id, name, x, y, z)
            elseif GetPlayerFromServerId(id) == -1 then
                SetBlipCoords(blips[id], x, y, z)
            end
        end
    end
    for id, blip in pairs(blips) do
        if not seen[id] then
            RemoveBlip(blip)
            blips[id] = nil
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Namen
-- ---------------------------------------------------------------------------
local tags = {} -- [Spieler] = { tag, ped }

local function removeTag(player)
    RemoveMpGamerTag(tags[player].tag)
    tags[player] = nil
end

local function updateTags()
    local ownPed, seen = PlayerPedId(), {}
    local coords = GetEntityCoords(ownPed)

    for _, player in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(player)
        if ped ~= 0 and ped ~= ownPed and #(coords - GetEntityCoords(ped)) < NAME_DISTANCE then
            seen[player] = true
            -- Nach Respawn oder Skinwechsel hat der Spieler eine neue Figur, das alte Schild hängt dann in der Luft
            if tags[player] and tags[player].ped ~= ped then removeTag(player) end
            if not tags[player] then
                local text = ('%s [%s]'):format(GetPlayerName(player), GetPlayerServerId(player))
                local tag = CreateFakeMpGamerTag(ped, text, false, false, '', 0)
                SetMpGamerTagVisibility(tag, 0, true)
                tags[player] = { tag = tag, ped = ped }
            end
        end
    end
    for player in pairs(tags) do
        if not seen[player] then removeTag(player) end
    end
end

function Names.Set(state)
    if Names.on == state then return end
    Names.on = state
    if not state then
        for player in pairs(tags) do removeTag(player) end
        return
    end

    CreateThread(function()
        while Names.on do
            updateTags()
            Wait(250)
        end
    end)
end
