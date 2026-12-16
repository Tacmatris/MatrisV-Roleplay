-- Serverseitige Sperre: unabhaengig vom Multicharacter-UI darf kein Char in
-- einem gesperrten Slot gespielt werden. Char, Inventar (ox_inventory) und
-- Fahrzeuge bleiben unangetastet in der Datenbank und sind nach dem
-- Freischalten sofort wieder da.

if not Config.KickLockedCharacters then return end

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer)
    local src = tonumber(playerId)
    if not src or not xPlayer then return end

    local charIdentifier = xPlayer.identifier or (xPlayer.getIdentifier and xPlayer.getIdentifier())
    local slot, base = DB.parseCharIdentifier(charIdentifier)
    if not slot then return end

    -- Der Hash im Char muss zum echten license-Identifier der Verbindung passen.
    local realBase = Slots.baseFromSource(src)
    if realBase and base ~= realBase then
        print(('^1[matris_slots] %s: Char %s passt nicht zur Lizenz %s, getrennt.^0'):format(GetPlayerName(src) or '?', charIdentifier, realBase))
        DropPlayer(src, 'Ungueltiger Charakter.')
        return
    end

    if not Slots.isSlotUnlocked(base, slot) then
        print(('^3[matris_slots] %s hat gesperrten Slot %d geladen, getrennt.^0'):format(GetPlayerName(src) or '?', slot))
        -- ox_inventory speichert beim Drop wie gewohnt, es geht nichts verloren.
        DropPlayer(src, Config.Locale.locked_kick)
    end
end)
