RegisterNUICallback('renameItem', function(data, cb)
    if not data.slot or not data.newLabel then
        cb(false)
        return
    end

    local success = lib.callback.await('ox_inventory:renameItem', false, data.slot, data.newLabel)
    cb({ success = success })
end)
