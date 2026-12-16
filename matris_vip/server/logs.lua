--[[
    matris_vip – Discord-Webhook-Logs (nur Server)
    Webhook-URL steht bewusst HIER und nicht in config.lua,
    weil config.lua an alle Clients ausgeliefert wird.
    Leere URL = nur Serverkonsole.
]]

Logs = {}

local Webhook = ''
local BotName = 'MatrisV VIP'

local Colors = {
    success = 3066993,
    info    = 3447003,
    warning = 15105570,
    danger  = 15158332,
}

function Logs.Send(kind, title, description)
    print(('[matris_vip] %s: %s'):format(title, (description or ''):gsub('\n', ' | ')))
    if Webhook == '' then return end

    PerformHttpRequest(Webhook, function(status)
        if status ~= 200 and status ~= 204 then
            print(('[matris_vip] Webhook-Fehler: HTTP %s'):format(status))
        end
    end, 'POST', json.encode({
        username = BotName,
        embeds = { {
            title = title,
            description = description,
            color = Colors[kind] or Colors.info,
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        } },
    }), { ['Content-Type'] = 'application/json' })
end
