--[[
    rm_aliases :: client/main.lua
    Befehle (/rufzeichen, /maske, /fahndungsbuch, /demaskieren, /kopfgeld), Masken-Anzeige ohne Fokus, Fortschritt, NUI.
    Der Client entscheidet nichts: Maske, Ruchlosigkeit und Kopfgeld fuehrt der Server.
]]

local RES = GetCurrentResourceName()
local CMD = Config.Commands
local st = { masked = false, progress = nil }
local threads = {}

local REASONS = {
    no_alias = 'Waehle zuerst ein Rufzeichen (/rufzeichen).', no_mask = 'Du brauchst ein Halstuch zum Maskieren.', cuffed = 'Gefesselt geht das nicht.',
    no_capability = 'Dazu bist du nicht befugt (Job/Dienst).', invalid_target = 'Niemand in Reichweite.', target_too_far = 'Die Person ist zu weit entfernt.',
    not_masked = 'Die Person ist nicht maskiert.', target_not_restrained = 'Die Person muss gefesselt sein.', not_at_station = 'Nur in einer Dienststelle.',
    self_claim = 'Das geht nicht.', no_bounty = 'Auf diese Person ist kein Kopfgeld ausgesetzt.', not_identified = 'Unmaskiert und nicht enttarnt: Du kannst nicht beweisen, wer das ist.',
    recently_claimed = 'Diese Person wurde gerade erst ausgeliefert.', payout_failed = 'Auszahlung fehlgeschlagen.', busy = 'Gerade beschaeftigt.',
    moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', left = 'Abgebrochen.', rate_limited = 'Bitte kurz warten.',
    timeout = 'Keine Antwort.', not_ready = 'Gleich verfuegbar.', not_loaded = 'Charakter noch nicht geladen.', lock_timeout = 'Gerade beschaeftigt.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(cb, view)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. cb)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open(view, data, true)
    end)
end

RegisterCommand(CMD.Menu, function() openView('open', 'self') end, false)
RegisterCommand(CMD.Board, function() openView('board', 'board') end, false)

RegisterCommand(CMD.Mask, function()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':mask', not st.masked)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(data.masked and ('Maskiert als "%s".'):format(data.alias or '?') or 'Maske abgenommen.', 'info')
    end)
end, false)

RegisterCommand(CMD.Unmask, function()
    local target = RM.GetClosestPlayer(Config.Unmask.Radius)
    if not target then return RM.Notify(reason('invalid_target'), 'error') end
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':unmask', 30000, target)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('Unter der Maske: %s - bekannt als "%s".'):format(data.name or '?', data.alias or '?'), 'success', 10000)
    end)
end, false)

RegisterCommand(CMD.Claim, function()
    local target = RM.GetClosestPlayer(Config.Bounty.HandoverRadius)
    if not target then return RM.Notify(reason('invalid_target'), 'error') end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':claim', target)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('"%s" ausgeliefert. Kopfgeld: %s'):format(data.alias or '?', RM.FormatMoney(data.amount or 0)), 'success', 10000)
    end)
end, false)

-- Maskenzustand (vom Server)
RegisterNetEvent(RES .. ':masked', function(alias)
    st.masked = alias and true or false
    RM.NUI.Send('mask', { alias = alias or false })
end)

---------------------------------------------------------------------------
-- Fortschritt ([X] = Abbrechen)
---------------------------------------------------------------------------
local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = 'Abbrechen', group = group })
        while st.progress and GetGameTimer() < st.progress.ends + 2000 do
            Wait(0) -- nur waehrend einer laufenden Arbeit
            RM.Prompts.ShowGroup(group, st.progress.label or 'Arbeit')
            if RM.Prompts.Completed(cancel) then
                RM.TriggerCallback(RES .. ':cancel')
                Wait(500)
            end
        end
        RM.Prompts.Delete(cancel)
        threads.progress = nil
    end)
end

RegisterNetEvent(RES .. ':progress', function(p)
    if type(p) ~= 'table' then return end
    local seconds = math.max(1, math.min(300, tonumber(p.seconds) or 5))
    st.progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Arbeit') }
    RM.NUI.Send('progress', { seconds = seconds, label = st.progress.label })
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('al:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    st.progress = nil
end)
