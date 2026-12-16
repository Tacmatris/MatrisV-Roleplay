local Slots = require 'server.list.slotslist'

-- NX-Coinshop verwaltet gekaufte Slots, per Tebex-ID freigeschaltete Slots, VIP-Slots und den Bestandsschutz.
local COINSHOP_RESOURCE = 'NX-Coinshop'

local function coinshopSlots(src)
    if GetResourceState(COINSHOP_RESOURCE) ~= 'started' then return nil end
    local ok, total = pcall(function()
        return exports[COINSHOP_RESOURCE]:GetCharacterSlots(src)
    end)
    if ok and tonumber(total) then return math.floor(tonumber(total)) end
    Debug('NX-Coinshop GetCharacterSlots failed: ' .. tostring(total), 'error')
    return nil
end

function GetNumberCharactersSlot(src)
    local characterSlot = Config.DefaultSlots

    if Slots.DiscordPerm.status then
        characterSlot = ReqDiscord(src)
    elseif next(Slots.List) then
        local license = Framework:GetIdentifier(src)
        for i = 1, #Slots.List do
            local v = Slots.List[i]
            if v.license == license then
                characterSlot = v.totalSlot
                Debug('Found slot list total slot' .. characterSlot, 'info')
                break
            end
        end
    end

    -- Der höhere Wert gewinnt (manuelle Liste / Discord-Rollen bleiben als Override nutzbar)
    local fromShop = coinshopSlots(src)
    if fromShop and fromShop > characterSlot then characterSlot = fromShop end

    return characterSlot
end

lib.callback.register('um-multicharacter:callback:CustomDeleteCharacterAccess', function(source)
    if not source then return end

    if not next(Slots.CustomDeleteCharacterAccess.list) or not Slots.CustomDeleteCharacterAccess.status then
        return Config.DeleteButton
    end

    local license = Framework:GetIdentifier(source)

    for i = 1, #Slots.CustomDeleteCharacterAccess.list do
        local list = Slots.CustomDeleteCharacterAccess.list[i]
        if list == license then
            return true
        end
    end

    return false
end)
