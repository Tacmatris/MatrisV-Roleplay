local KVP_STATUS = 'status'

-- Der zuletzt per Befehl gesetzte Status bleibt über Neustarts erhalten.
-- Config.StartAktiv zählt nur, solange noch nie ein Befehl benutzt wurde.
local gespeichert = GetResourceKvpString(KVP_STATUS)
local an = Config.StartAktiv
if gespeichert then an = gespeichert == 'an' end
local proSekunde = Config.RaketenProSekunde

-- GlobalState wird automatisch an alle Spieler verteilt, auch an später beitretende.
local function veroeffentliche()
    GlobalState.matris_silvester = { an = an, proSekunde = proSekunde }
end

local function setzeStatus(neu)
    an = neu
    SetResourceKvp(KVP_STATUS, an and 'an' or 'aus')
    veroeffentliche()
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
        setzeStatus(aktion == 'an')
        antworte(quelle, an and 'Feuerwerk läuft für alle.'
            or 'Feuerwerk ist für alle aus und bleibt aus, bis du es wieder anmachst.')
    elseif wert and wert >= 0.1 and wert <= 10 then
        proSekunde = wert
        setzeStatus(true)
        antworte(quelle, ('Feuerwerk läuft mit %.1f Raketen pro Sekunde.'):format(wert))
    elseif aktion == 'test' and quelle ~= 0 then
        TriggerClientEvent('matris_silvester:test', quelle)
    else
        antworte(quelle, ('Benutzung: /%s an | aus | 0.1-10 (Raketen pro Sekunde) | test'):format(Config.AdminBefehl))
    end
end, true)

veroeffentliche()
