-- Brücke zu ox_inventory. Wer ein anderes Inventar nutzt, passt nur diese Datei an.
Inv = {}
local ox = exports.ox_inventory

if not IsDuplicityVersion() then
    -- ------------------------------------------------------------------ Client
    function Inv.count(item)
        return tonumber(ox:Search('count', item)) or 0
    end

    function Inv.has(item) return Inv.count(item) > 0 end
    function Inv.close() ox:closeInventory() end

    -- Ziel von client.export = 'ms_firejob.useItem' in der items.lua. Der Server prüft und entscheidet.
    exports('useItem', function(data, slot)
        TriggerServerEvent('ms_firejob:useItem', data.name, slot and slot.slot)
    end)
    return
end

-- ---------------------------------------------------------------------- Server
function Inv.slots(source, item)
    local slots = ox:Search(source, 'slots', item)
    return type(slots) == 'table' and slots or {}
end

function Inv.count(source, item)
    return tonumber(ox:Search(source, 'count', item)) or 0
end

function Inv.has(source, item) return Inv.count(source, item) > 0 end

function Inv.slot(source, slot)
    return ox:GetSlot(source, slot)
end

function Inv.remove(source, item, count, slot)
    return ox:RemoveItem(source, item, count or 1, nil, slot) and true or false
end

function Inv.add(source, item, count, metadata)
    if not ox:CanCarryItem(source, item, count or 1, metadata) then return false end
    return ox:AddItem(source, item, count or 1, metadata) and true or false
end

function Inv.setMetadata(source, slot, metadata)
    ox:SetMetadata(source, slot, metadata)
end

function Inv.weapon(source)
    local weapon = ox:GetCurrentWeapon(source)
    return weapon and weapon.name or nil
end

function Inv.exists(item)
    return ox:Items(item) ~= nil
end

function Inv.label(item)
    local data = ox:Items(item)
    return data and data.label or item
end
