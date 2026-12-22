--[[
    rm_archives :: client/main.lua
    Archiv-Schalter (Interaktion + Blip), Item-Exporte fuer ox_inventory (Tagebuch schreiben/lesen, Memoiren lesen),
    Zustimmungs-Prompt fuer Abschriften. Der Server prueft alles.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local asking = false
local view = nil

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    no_journal = 'Kein Tagebuch in diesem Platz.', no_book = 'Kein Buch in diesem Platz.', unknown_book = 'Dieses Buch ist unbekannt.',
    not_at_archive = 'Ihr steht nicht am Archivschalter.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function askPrompt(title, text, timeoutMs)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = 'Zustimmen', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = 'Ablehnen', group = group })
    RM.Notify(('%s - [G] Zustimmen / [X] Ablehnen'):format(text), 'info', timeoutMs)
    local deadline = GetGameTimer() + timeoutMs - 500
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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), Config.AskTimeoutMs)
end)

local function open(cb, name, ...)
    if RM.NUI.IsOpen() then return end
    local args = table.pack(...)
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. cb, table.unpack(args, 1, args.n))
        if not ok then return RM.Notify(reason(data), 'error') end
        view = name
        RM.NUI.Open(name, data, true)
    end)
end

RegisterNUICallback('ar:close', function(_, cb)
    view = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

-- ox_inventory: client = { export = 'rm_archives.useJournal' } / 'rm_archives.useBook'
exports('useJournal', function(_, slot)
    local s = type(slot) == 'table' and tonumber(slot.slot) or nil
    if s then open('jOpen', 'journal', s) end
end)
exports('useBook', function(_, slot)
    local s = type(slot) == 'table' and tonumber(slot.slot) or nil
    if s then open('bOpen', 'book', s) end
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, a in ipairs(Config.Archives) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'archive_' .. a.id, coords = a.coords, radius = Config.Radius, label = a.label,
            title = a.label, icon = 'fa-solid fa-book', onUse = function() open('aView', 'archive', a.id) end }, Config.UseTarget)
        if a.blip then blips[#blips + 1] = RM.AddBlip(a.coords, Config.Blip.Archive, a.label) end
    end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and view and IsEntityDead(PlayerPedId()) then
            view = nil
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
