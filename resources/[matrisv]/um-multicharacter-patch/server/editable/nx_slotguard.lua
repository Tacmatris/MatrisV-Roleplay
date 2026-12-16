--[[
    NX-Coinshop Slot-Schutz (serverseitig)
    Falls ein Cheater die NUI manipuliert und mehr Charaktere erstellt als erlaubt,
    wird der neue Charakter direkt nach dem Erstellen erkannt, gelöscht und der Spieler gekickt.
]]

local Guard = {
    Enabled = true,
    DeleteExcessCharacter = true,
    KickMessage = 'Du hast keinen freien Charakter-Slot. Slots kannst du im Coinshop oder per Tebex-ID freischalten.'
}

if not Guard.Enabled then return end

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer, isNew)
    if not isNew or not xPlayer then return end
    local src = playerId

    local license = Framework:GetIdentifier(src)
    if type(license) ~= 'string' or not license:match('^%x+$') then return end

    local count = MySQL.scalar.await('SELECT COUNT(*) FROM users WHERE identifier LIKE ?', { Config.Prefix .. '%:' .. license })
    local allowed = GetNumberCharactersSlot(src)
    count = tonumber(count) or 0

    if count <= allowed then return end

    print(('[um-multicharacter] ^1Slot-Limit umgangen: %s (%s) hat %d Charaktere, erlaubt sind %d.^7'):format(
        GetPlayerName(src) or src, license, count, allowed))
    if AddLogs then
        AddLogs(src, 'slotguard', ('Slot-Limit umgangen: %d/%d Charaktere'):format(count, allowed), 'red')
    end

    if Guard.DeleteExcessCharacter and type(xPlayer.identifier) == 'string' then
        MySQL.update.await('DELETE FROM users WHERE identifier = ?', { xPlayer.identifier })
    end
    DropPlayer(src, Guard.KickMessage)
end)
