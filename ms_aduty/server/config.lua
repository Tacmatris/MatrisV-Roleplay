ServerConfig = {}

-- Diese ESX-Gruppen dürfen das Menü öffnen
ServerConfig.Groups = {
    mod = true,
    admin = true,
    superadmin = true,
    owner = true,
}

-- Diese Discord-IDs bekommen auch die Outfits mit restricted = true.
-- FiveM kennt die Discord-ID nur, wenn Discord beim Verbinden auf dem PC läuft.
ServerConfig.OutfitDiscordIds = {
    ['1175405940430868504'] = true,
    ['959751289108070480'] = true,
    ['1176161668846329928'] = true,
}

-- Schlüssel für das Adminfahrzeug
ServerConfig.GiveKeys = function(source, vehicle, plate)
    for _, name in ipairs({ 'ms_carkeys', 'nx_carkeys' }) do
        if GetResourceState(name) == 'started' then
            return exports[name]:GiveTempKey(source, plate)
        end
    end
    if GetResourceState('qbx_vehiclekeys') == 'started' then
        exports.qbx_vehiclekeys:GiveKeys(source, vehicle)
    end
end
