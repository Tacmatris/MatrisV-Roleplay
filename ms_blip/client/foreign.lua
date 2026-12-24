-- Blips anderer Scripts: im Creator auflisten und auf Wunsch ausblenden.
-- Gelöscht werden sie nicht wirklich, denn das andere Script legt sie bei jedem Start neu
-- an. Der Server merkt sich Symbol und Position, und jeder Spieler blendet sie dann aus.

Foreign = {}

local MAX_SPRITE <const> = 1100
local TOLERANCE <const> = 1.5                                        -- Meter
local GAME_SPRITES <const> = { [6] = true, [7] = true, [8] = true }  -- Spieler, Norden, Wegpunkt
local MOVING_TYPES <const> = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true }

local rules = {}         -- [Symbol] = { { x, y }, ... }
local hiddenBlips = {}   -- [Blip] = ursprüngliche Anzeige

local function ownHandles()
    local own = {}
    for _, entry in pairs(Blips.entries) do
        if entry.blip then own[entry.blip] = true end
        if entry.zone then own[entry.zone] = true end
    end
    return own
end

local function blipsWithSprite(sprite)
    local found, seen = {}, {}
    local blip = GetFirstBlipInfoId(sprite)
    while DoesBlipExist(blip) and not seen[blip] do
        seen[blip] = true
        found[#found + 1] = blip
        blip = GetNextBlipInfoId(sprite)
    end
    return found
end

local function isRemoved(sprite, coords)
    for _, rule in ipairs(rules[sprite] or {}) do
        if math.abs(rule.x - coords.x) < TOLERANCE and math.abs(rule.y - coords.y) < TOLERANCE then return true end
    end
    return false
end

local function enforce()
    if not next(rules) and not next(hiddenBlips) then return end
    local own = ownHandles()

    for sprite in pairs(rules) do
        for _, blip in ipairs(blipsWithSprite(sprite)) do
            if not own[blip] and not MOVING_TYPES[GetBlipInfoIdType(blip)] and isRemoved(sprite, GetBlipInfoIdCoord(blip)) then
                local display = GetBlipInfoIdDisplay(blip)
                if display ~= 0 then
                    hiddenBlips[blip] = display
                    SetBlipDisplay(blip, 0)
                end
            end
        end
    end
end

local function show(blip)
    if DoesBlipExist(blip) then SetBlipDisplay(blip, hiddenBlips[blip]) end
    hiddenBlips[blip] = nil
end

RegisterNetEvent('ms_blip:client:removed', function(list)
    rules = {}
    for _, rule in ipairs(list) do
        rules[rule.sprite] = rules[rule.sprite] or {}
        table.insert(rules[rule.sprite], rule)
    end

    -- Zurückgeholte Blips wieder einblenden
    local restore = {}
    for blip in pairs(hiddenBlips) do
        if not DoesBlipExist(blip) or not isRemoved(GetBlipSprite(blip), GetBlipInfoIdCoord(blip)) then
            restore[#restore + 1] = blip
        end
    end
    for _, blip in ipairs(restore) do show(blip) end
    enforce()
end)

-- Alle sichtbaren, feststehenden Blips, die nicht im Creator verwaltet werden.
function Foreign.scan()
    local own, known, list = ownHandles(), {}, {}

    -- Per Export angelegte Blips gehören ebenfalls einem anderen Script. Bei ihnen ist
    -- der Name bekannt, und der Server lässt sie nach dem Löschen selbst weg.
    for id, entry in pairs(Blips.entries) do
        local data = entry.data
        if data.source == 'resource' and entry.blip then
            list[#list + 1] = { key = id, sprite = data.sprite, color = data.color, coords = data.coords, label = data.label }
        end
    end

    for sprite = 0, MAX_SPRITE do
        if not GAME_SPRITES[sprite] then
            for _, blip in ipairs(blipsWithSprite(sprite)) do
                if not own[blip] and not MOVING_TYPES[GetBlipInfoIdType(blip)] and GetBlipInfoIdDisplay(blip) ~= 0 then
                    local coords = GetBlipInfoIdCoord(blip)
                    local key = ('%d_%d_%d'):format(sprite, math.floor(coords.x + 0.5), math.floor(coords.y + 0.5))
                    if not known[key] and not isRemoved(sprite, coords) then
                        known[key] = true
                        list[#list + 1] = {
                            key = key,
                            sprite = sprite,
                            color = GetBlipColour(blip),
                            coords = { x = coords.x, y = coords.y, z = coords.z },
                            place = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
                        }
                    end
                end
            end
        end
    end
    return list
end

-- Andere Scripts legen ihre Blips oft erst später oder erneut an.
CreateThread(function()
    while true do
        enforce()
        Wait(IsPauseMenuActive() and 250 or 1500)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for blip, display in pairs(hiddenBlips) do
        if DoesBlipExist(blip) then SetBlipDisplay(blip, display) end
    end
end)
