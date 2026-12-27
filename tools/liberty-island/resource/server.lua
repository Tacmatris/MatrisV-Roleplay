-- Nur mit Berechtigung: add_ace group.admin command.liberty allow
RegisterCommand('liberty', function(source)
    if source > 0 then
        TriggerClientEvent('liberty-island:teleport', source)
    end
end, true)
