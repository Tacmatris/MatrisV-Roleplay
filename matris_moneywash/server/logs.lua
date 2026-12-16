--[[
    ================================================================
      matris_moneywash – Discord-Webhook-Logs (nur Server)
    ================================================================
    Webhook-URLs stehen bewusst HIER und nicht in config.lua,
    weil config.lua an alle Clients ausgeliefert wird.

    Leere URL = Kategorie wird an 'default' gesendet.
    Ist auch 'default' leer, wird nur in die Serverkonsole geloggt.
]]

Logs = {}

local Webhooks = {
    default  = '',
    wash     = '',   -- Sortieren, Waschen, Trocknen, Auspacken, Ausschuss, Farbpatronen
    business = '',   -- Business-Kassen & Alibi-Belege
    theft    = '',   -- Aufbrechen fremder Maschinen
    police   = '',   -- Razzien, Beschlagnahmungen, Kontrollen, Dispatches
    misc     = '',   -- Informant, Geldtransporter, Chemiker, Wartung
    exploit  = '',   -- Anti-Exploit-Meldungen
}

local BotName = 'MatrisV Geldwäsche'
local BotAvatar = ''

local Colors = {
    success = 3066993,  -- grün
    info    = 3447003,  -- blau
    warning = 15105570, -- orange
    danger  = 15158332, -- rot
    police  = 1752220,  -- türkis
    exploit = 10038562, -- lila
}

-- Kleine Warteschlange, um Discord-Rate-Limits (HTTP 429) zu vermeiden
local Queue = {}
local Sending = false

local function FormatMoney(amount)
    local formatted = tostring(math.floor(tonumber(amount) or 0))
    local k
    repeat
        formatted, k = formatted:gsub('^(-?%d+)(%d%d%d)', '%1.%2')
    until k == 0
    return formatted .. ' $'
end
Logs.FormatMoney = FormatMoney

--- Sammelt alle relevanten Identifier eines Spielers
---@param src number
---@return table
function Logs.GetIdentifiers(src)
    local ids = { license = 'unbekannt', discord = 'unbekannt', steam = 'unbekannt', fivem = 'unbekannt' }
    if not src or src <= 0 then return ids end
    for i = 0, GetNumPlayerIdentifiers(src) - 1 do
        local id = GetPlayerIdentifier(src, i)
        if id then
            if id:find('^license:') then ids.license = id
            elseif id:find('^discord:') then ids.discord = id
            elseif id:find('^steam:') then ids.steam = id
            elseif id:find('^fivem:') then ids.fivem = id end
        end
    end
    return ids
end

local function ProcessQueue()
    if Sending then return end
    Sending = true
    CreateThread(function()
        while #Queue > 0 do
            local entry = table.remove(Queue, 1)
            PerformHttpRequest(entry.url, function(status)
                if status ~= 200 and status ~= 204 and Config.Debug then
                    print(('[matris_moneywash] Webhook-Fehler (HTTP %s)'):format(status))
                end
            end, 'POST', json.encode(entry.payload), { ['Content-Type'] = 'application/json' })
            Wait(1250)
        end
        Sending = false
    end)
end

--- Sendet einen Log-Eintrag
---@param category string  Schlüssel aus Webhooks
---@param title string
---@param src number|nil   Spieler (für Name & Identifier)
---@param fields table|nil { {name, value, inline}, ... } oder { ['Name'] = 'Wert' }
---@param color string|nil Schlüssel aus Colors
function Logs.Send(category, title, src, fields, color)
    local embedFields = {}

    if src and src > 0 then
        local ids = Logs.GetIdentifiers(src)
        local charName = Logs.CharNameResolver and Logs.CharNameResolver(src) or 'unbekannt'
        local identifier = Logs.IdentifierResolver and Logs.IdentifierResolver(src) or 'unbekannt'
        embedFields[#embedFields + 1] = { name = 'Spieler', value = ('%s (ID %s)'):format(GetPlayerName(src) or 'unbekannt', src), inline = true }
        embedFields[#embedFields + 1] = { name = 'Charakter', value = charName, inline = true }
        embedFields[#embedFields + 1] = { name = 'Identifier', value = identifier, inline = true }
        embedFields[#embedFields + 1] = { name = 'Lizenz', value = ids.license, inline = false }
        if ids.discord ~= 'unbekannt' then
            embedFields[#embedFields + 1] = { name = 'Discord', value = ('<@%s>'):format(ids.discord:gsub('discord:', '')), inline = true }
        end
    end

    if fields then
        if fields[1] then
            for _, f in ipairs(fields) do
                embedFields[#embedFields + 1] = { name = tostring(f[1] or f.name), value = tostring(f[2] or f.value), inline = f[3] ~= false and f.inline ~= false }
            end
        else
            for k, v in pairs(fields) do
                embedFields[#embedFields + 1] = { name = tostring(k), value = tostring(v), inline = true }
            end
        end
    end

    -- Konsole
    local consoleLine = ('[matris_moneywash][%s] %s'):format(category, title)
    if src then consoleLine = consoleLine .. (' | %s (%s)'):format(GetPlayerName(src) or '?', src) end
    print(consoleLine)

    local url = Webhooks[category]
    if not url or url == '' then url = Webhooks.default end
    if not url or url == '' then return end

    Queue[#Queue + 1] = {
        url = url,
        payload = {
            username = BotName,
            avatar_url = BotAvatar ~= '' and BotAvatar or nil,
            embeds = { {
                title = title,
                color = Colors[color or 'info'] or Colors.info,
                fields = embedFields,
                footer = { text = ('matris_moneywash • %s'):format(os.date('%d.%m.%Y %H:%M:%S')) },
            } },
        },
    }
    ProcessQueue()
end
