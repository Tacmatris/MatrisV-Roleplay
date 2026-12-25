--[[
    Rucksäcke (klein / mittel / groß) – serverseitige Logik
    Einstellungen: data/backpacks.lua

    * Ein Rucksack ist ein normales Item, das per "Benutzen" an-/abgelegt wird.
    * Der Status steht in den Item-Metadaten (`equipped = true`) und wird deshalb
      automatisch mit dem Inventar gespeichert.
    * Slot-Anzahl und Tragkraft werden daraus bei jedem Laden / jeder Änderung
      neu berechnet (Backpack.apply) – die Datenbank speichert nur Items.
]]

local cfg = shared.backpacks
local Backpack = { cfg = cfg }

---@type table
local Inventory
local function inventory()
    Inventory = Inventory or require 'modules.inventory.server'
    return Inventory
end

local function notify(src, kind, text)
    if src then
        TriggerClientEvent('ox_lib:notify', src, { type = kind, description = text, duration = 6000 })
    end
end

local function kg(grams)
    local v = grams / 1000
    return v == math.floor(v) and tostring(math.floor(v)) or ('%.1f'):format(v)
end

local function describe(def)
    local m = cfg.messages
    return m.descriptionOn:format(def.slots, def.weight > 0 and m.extraWeight:format(kg(def.weight)) or '')
end

---Basis-Tragkraft ohne Rucksack
function Backpack.baseWeight()
    return cfg.baseWeight or shared.playerweight
end

---@param name string
---@return table?
function Backpack.get(name)
    return cfg.items[name]
end

---Ist dieser Slot ein angelegter Rucksack?
---@param slotData table?
function Backpack.isEquipped(slotData)
    return slotData ~= nil and cfg.items[slotData.name] ~= nil and slotData.metadata ~= nil and slotData.metadata.equipped == true
end

---Sucht den angelegten Rucksack (niedrigster Slot gewinnt)
---@return number? slot, table? definition, table? slotData
function Backpack.find(inv)
    local foundSlot, foundData

    for slot, v in pairs(inv.items) do
        if Backpack.isEquipped(v) and (not foundSlot or slot < foundSlot) then
            foundSlot, foundData = slot, v
        end
    end

    if foundSlot then
        return foundSlot, cfg.items[foundData.name], foundData
    end
end

local function highestSlot(inv, ignoreSlot)
    local highest = 0

    for slot in pairs(inv.items) do
        if slot ~= ignoreSlot and slot > highest then highest = slot end
    end

    return highest
end

---Berechnet Slots & Tragkraft neu und gibt sie an den Client weiter.
---Items werden nie "abgeschnitten": liegt noch etwas in einem Slot, der durch den
---Wegfall des Rucksacks verschwinden würde, bleibt die Slot-Zahl bis dahin höher.
---@param inv OxInventory
function Backpack.apply(inv)
    if not inv or not inv.player then return end

    local _, def = Backpack.find(inv)
    local slots = cfg.baseSlots + (def and def.slots or 0)
    local weight = Backpack.baseWeight() + (def and def.weight or 0)
    local highest = highestSlot(inv)

    inv.backpackDebt = highest > slots or nil

    if highest > slots then slots = highest end

    local Inv = inventory()

    if inv.slots ~= slots then Inv.SetSlotCount(inv, slots) end
    if inv.maxWeight ~= weight then Inv.SetMaxWeight(inv, weight) end

    inv.player.slots = inv.slots
    inv.player.maxWeight = inv.maxWeight
end

---Aufrufen, wenn sich Slots geändert haben könnten (nur bei offener "Schuld" nötig)
function Backpack.refresh(inv)
    if inv and inv.player and inv.backpackDebt then
        Backpack.apply(inv)
    end
end

local function setEquipped(inv, slot, def, state)
    local item = inv.items[slot]
    local metadata = table.clone(item.metadata or {})

    metadata.equipped = state or nil
    metadata.description = state and describe(def) or nil

    inventory().SetMetadata(inv, slot, metadata)
end

---Anlegen / Ablegen (wird beim Benutzen des Items aufgerufen)
---@param inv OxInventory
---@param slot number
---@return boolean
function Backpack.toggle(inv, slot)
    local item = inv.items[slot]
    local def = item and cfg.items[item.name]
    local src = inv.id
    local m = cfg.messages

    if not def then return false end

    if not Backpack.isEquipped(item) then
        -- anlegen
        if Backpack.find(inv) then
            notify(src, 'error', m.alreadyWearing)
            return false
        end

        setEquipped(inv, slot, def, true)
        Backpack.apply(inv)
        notify(src, 'success', m.equipped:format(item.label, def.slots, def.weight > 0 and m.extraWeight:format(kg(def.weight)) or ''))
        return true
    end

    -- ablegen: dahinter darf nichts mehr liegen und alles muss ins Basis-Limit passen
    local baseSlots = cfg.baseSlots

    if highestSlot(inv) > baseSlots then
        notify(src, 'error', m.notEmpty:format(baseSlots + 1, baseSlots))
        return false
    end

    if inv.weight > Backpack.baseWeight() then
        notify(src, 'error', m.tooHeavy:format(kg(Backpack.baseWeight())))
        return false
    end

    setEquipped(inv, slot, def, false)
    Backpack.apply(inv)
    notify(src, 'inform', m.unequipped:format(item.label))
    return true
end

---Darf dieser Slot das Inventar verlassen (verschieben, weitergeben, wegwerfen)?
---Sendet bei "nein" direkt eine Meldung.
function Backpack.canLeave(inv, slotData)
    if Backpack.isEquipped(slotData) then
        notify(inv.player and inv.id, 'error', cfg.messages.cannotMove)
        return false
    end

    return true
end

exports('GetBackpack', function(inv)
    inv = inventory()(inv)
    if not inv then return end

    local slot, def, data = Backpack.find(inv)
    return slot and { slot = slot, name = data.name, slots = def.slots, weight = def.weight } or nil
end)

return Backpack
