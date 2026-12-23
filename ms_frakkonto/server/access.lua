-- Wird als erstes geladen und braucht weder ESX, ox_lib noch die Datenbank. So antwortet
-- der Creator-Befehl auch dann, wenn beim Rest des Scripts etwas schiefgeht.

ServerReady = false -- setzt server/main.lua, sobald alles geladen ist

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
        local discordId = getDiscordId(src)
        if not discordId then
            return 'Keine Berechtigung: FiveM hat keine Discord-ID von dir. Starte Discord vor FiveM und verbinde dich neu.'
        end
        return ('Keine Berechtigung. Deine Discord-ID: %s'):format(discordId)
    end
    if not hasOxLibUI() then
        return 'ox_lib ist ohne Oberfläche installiert. Lade die ox_lib.zip aus den GitHub-Releases, nicht den Quellcode.'
    end
    if not ServerReady then
        return 'Das Script ist nicht vollständig geladen. Der Fehler steht in der Serverkonsole.'
    end
end

RegisterCommand(Config.CreatorCommand, function(src)
    if src == 0 then return print('Dieser Befehl geht nur ingame.') end

    local problem = getProblem(src)
    print(('[ms_frakkonto] /%s von Spieler %s: %s'):format(Config.CreatorCommand, src, problem or 'wird geöffnet'))
    if problem then
        return TriggerClientEvent('chat:addMessage', src, { color = { 231, 76, 60 }, args = { 'Kassen-Creator', problem } })
    end
    TriggerClientEvent('ms_frakkonto:openCreator', src)
end, false)

print(('[ms_frakkonto] Befehl /%s ist bereit'):format(Config.CreatorCommand))
