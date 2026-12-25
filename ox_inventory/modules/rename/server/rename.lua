lib.callback.register('ox_inventory:renameItem', function(source, slot, newLabel)
    local inventory = exports.ox_inventory:GetInventory(source)
    if not inventory then return false end

    local item = inventory.items[slot]
    if not item then return false end

    -- Vérifier si l'item peut être renommé
    if not item.metadata then item.metadata = {} end

    -- Mettre à jour le label personnalisé
    item.metadata.label = newLabel

    -- Synchroniser l'inventaire avec le client
    exports.ox_inventory:SetMetadata(source, slot, item.metadata)

    return true
end)
