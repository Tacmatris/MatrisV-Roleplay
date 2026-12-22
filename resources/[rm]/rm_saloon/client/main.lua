--[[
    rm_saloon :: client/main.lua
    Tresen und Spieltische (ox_target oder Prompt), Blips, NUI (Bar, Blackjack, Poker), Zustimmungs-Abfrage.
    Der Client entscheidet nichts: Karten, Preise und Bestand kommen vom Server, Aktionen gehen als Callbacks zurueck.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { view = nil, table = nil }
local asking = false

local REASONS = { not_ready = 'Der Saloon oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    not_at_bar = 'Ihr steht nicht am Tresen.', not_at_table = 'Ihr steht nicht am Tisch.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function open(view, cbName, tableId)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. cbName, tableId)
        if not ok then return RM.Notify(reason(data), 'error') end
        st.view, st.table = view, tableId
        RM.NUI.Open(view, data, true)
    end)
end

---------------------------------------------------------------------------
-- Zustimmung ([G] / [X])
---------------------------------------------------------------------------
local function askPrompt(title, text, yesLabel, noLabel, timeoutMs)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = yesLabel or 'Ja', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = noLabel or 'Nein', group = group })
    if text then RM.Notify(('%s - [G] %s / [X] %s'):format(text, yesLabel or 'Ja', noLabel or 'Nein'), 'info', timeoutMs) end
    local deadline = GetGameTimer() + (timeoutMs or Config.ConsentTimeoutMs) - 500
    local answer = false
    while GetGameTimer() < deadline do
        Wait(0) -- nur waehrend der Abfrage
        RM.Prompts.ShowGroup(group, title)
        if RM.Prompts.Completed(yes) then answer = true break end
        if RM.Prompts.Completed(no) then break end
    end
    RM.Prompts.Delete(yes)
    RM.Prompts.Delete(no)
    asking = false
    return answer
end

RM.OnServerRequest(RES .. ':ask', function(req)
    req = type(req) == 'table' and req or {}
    if RM.NUI.IsOpen() then RM.NUI.Close() end
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Annehmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
end)

---------------------------------------------------------------------------
-- Tischzustand vom Server
---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':bj', function(v)
    if type(v) ~= 'table' or not RM.NUI.IsOpen() or st.view ~= 'blackjack' then return end
    if type(v.table) == 'table' and v.table.id == st.table then RM.NUI.Send('state', v) end
end)

RegisterNetEvent(RES .. ':pk', function(v)
    if type(v) ~= 'table' or not RM.NUI.IsOpen() or st.view ~= 'poker' then return end
    if type(v.table) == 'table' and v.table.id == st.table then RM.NUI.Send('state', v) end
end)

RegisterNetEvent(RES .. ':pkTurn', function(d)
    if type(d) ~= 'table' then return end
    if RM.NUI.IsOpen() and st.view == 'poker' and st.table == d.table then return end
    RM.Notify(('%s: Ihr seid am Zug.'):format(tostring(d.label or 'Pokertisch')), 'info', 6000)
end)

---------------------------------------------------------------------------
-- NUI-Rueckrufe
---------------------------------------------------------------------------
RegisterNUICallback('sa:close', function(_, cb)
    st.view, st.table = nil, nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, sal in ipairs(Config.Saloons) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'bar_' .. sal.id, coords = sal.bar, radius = Config.Radius, label = 'Am Tresen bestellen',
            title = sal.label, icon = 'fa-solid fa-wine-bottle', onUse = function() open('bar', 'view') end }, Config.UseTarget)
        for _, tb in ipairs(sal.tables or {}) do
            local isBj = tb.kind == 'blackjack'
            handles[#handles + 1] = RM.Interact.Add({ id = 'table_' .. tb.id, coords = tb.coords, radius = Config.Radius,
                label = isBj and 'Siebzehn und Vier spielen' or 'Pokertisch', title = tb.label, icon = 'fa-solid fa-diamond',
                onUse = function()
                    if isBj then open('blackjack', 'bjView', tb.id) else open('poker', 'pkView', tb.id) end
                end }, Config.UseTarget)
        end
        if sal.blip then blips[#blips + 1] = RM.AddBlip(sal.bar, Config.Blip.Saloon, sal.label) end
    end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then
            st.view, st.table = nil, nil
            RM.NUI.Close()
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
