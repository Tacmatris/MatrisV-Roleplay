-- Wird als erstes geladen und braucht weder ESX, ox_lib noch die Datenbank. So antwortet
-- der Creator-Befehl auch dann, wenn beim Rest des Scripts etwas schiefgeht.

ServerReady = false -- setzt server/main.lua, sobald alles geladen ist
ServerError = nil   -- Fehlermeldung, falls das Laden abgebrochen ist

local function getDiscordId(src)
    for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
        local id = identifier:match('^discord:(%d+)$')
        if id then return id end
    end
end

function IsCreator(src)
    local discordId = getDiscordId(src)
    for _, allowed in ipairs(Config.CreatorDiscordIds) do
        if discordId == allowed then return true end
    end

    if IsPlayerAceAllowed(src, 'ms_frakkonto.creator') then return true end
    if Config.CreatorAllowAce and IsPlayerAceAllowed(src, 'command') then return true end

    local xPlayer = ESX and ESX.GetPlayerFromId(src)
    local group = xPlayer and xPlayer.getGroup()
    for _, allowed in ipairs(Config.CreatorGroups) do
        if group == allowed then return true end
    end
    return false
end

-- Der Pfad der Oberfläche unterscheidet sich je nach ox_lib-Version
local function hasOxLibUI()
    local page = GetResourceMetadata('ox_lib', 'ui_page', 0)
    return not page or page:find('^http') ~= nil or LoadResourceFile('ox_lib', page) ~= nil
end

-- Grund, warum sich der Creator nicht öffnen lässt, oder nil
local function getProblem(src)
    if not IsCreator(src) then
        local xPlayer = ESX and ESX.GetPlayerFromId(src)
        return ('Keine Berechtigung. Deine Gruppe: %s, deine Discord-ID: %s'):format(
            xPlayer and xPlayer.getGroup() or 'unbekannt', getDiscordId(src) or 'unbekannt')
    end
    for _, name in ipairs({ 'es_extended', 'ox_lib', 'ox_target' }) do
        local state = GetResourceState(name)
        if state ~= 'started' then
            return ('"%s" läuft nicht (Status: %s). Das Script braucht es.'):format(name, state)
        end
    end
    if not hasOxLibUI() then
        return 'ox_lib ist ohne Oberfläche installiert. Lade die ox_lib.zip aus den GitHub-Releases, nicht den Quellcode.'
    end
    if ServerError then return 'Fehler beim Laden: ' .. ServerError end
    if not ServerReady then return 'Warte noch auf die Datenbank. Läuft mysql-async oder oxmysql?' end
end

RegisterCommand(Config.CreatorCommand, function(src)
    if src == 0 then return print('Dieser Befehl geht nur ingame.') end

    local problem = getProblem(src)
    print(('[ms_frakkonto] /%s von Spieler %s: %s'):format(Config.CreatorCommand, src, problem or 'wird geöffnet'))
    if problem then
        TriggerClientEvent('ms_frakkonto:hint', src, problem)
        return TriggerClientEvent('chat:addMessage', src, { color = { 231, 76, 60 }, args = { 'Kassen-Creator', problem } })
    end
    TriggerClientEvent('ms_frakkonto:openCreator', src)
end, false)

print(('^2[ms_frakkonto] Version %s gestartet, Befehl /%s ist bereit^0'):format(
    GetResourceMetadata(GetCurrentResourceName(), 'version', 0), Config.CreatorCommand))
