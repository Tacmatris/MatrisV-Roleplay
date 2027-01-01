local offen = false

-- Wird von ox_inventory beim Benutzen des Items aufgerufen (client.export in data/items.lua)
exports('oeffnen', function()
    if offen then return end
    offen = true

    SetNuiFocus(true, true)
    SendNUIMessage({ aktion = 'oeffnen' })
end)

RegisterNUICallback('schliessen', function(_, cb)
    cb({})
    if not offen then return end
    offen = false

    SetNuiFocus(false, false)

    -- Sonst öffnet dasselbe ESC direkt danach das Pausemenü
    local ende = GetGameTimer() + 400
    while GetGameTimer() < ende do
        DisableControlAction(0, 199, true)
        DisableControlAction(0, 200, true)
        Wait(0)
    end
end)

AddEventHandler('onResourceStop', function(ressource)
    if offen and ressource == GetCurrentResourceName() then
        SetNuiFocus(false, false)
    end
end)
