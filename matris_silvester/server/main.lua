local an = Config.StartAktiv
local proSekunde = Config.RaketenProSekunde

-- GlobalState wird automatisch an alle Spieler verteilt, auch an später beitretende.
local function veroeffentliche()
    GlobalState.matris_silvester = { an = an, proSekunde = proSekunde }
end

local function antworte(quelle, text)
    if quelle == 0 then
        print('[matris_silvester] ' .. text)
    else
        TriggerClientEvent('chat:addMessage', quelle, { color = { 255, 200, 90 }, args = { 'Feuerwerk', text } })
    end
end

RegisterCommand(Config.AdminBefehl, function(quelle, args)
    local aktion = args[1] and args[1]:lower()
    local wert = tonumber(aktion)

    if aktion == 'an' or aktion == 'aus' then
        an = aktion == 'an'
        veroeffentliche()
        antworte(quelle, an and 'Feuerwerk läuft.' or 'Feuerwerk gestoppt.')
    elseif wert and wert >= 0.1 and wert <= 10 then
        an, proSekunde = true, wert
        veroeffentliche()
        antworte(quelle, ('Feuerwerk läuft mit %.1f Raketen pro Sekunde.'):format(wert))
    elseif aktion == 'test' and quelle ~= 0 then
        TriggerClientEvent('matris_silvester:test', quelle)
    else
        antworte(quelle, ('Benutzung: /%s an | aus | 0.1-10 (Raketen pro Sekunde) | test'):format(Config.AdminBefehl))
    end
end, true)

veroeffentliche()
