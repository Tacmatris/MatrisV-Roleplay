--[[
    rm_photography :: client/main.lua
    Studios (Theke, Dunkelkammer, Portrait-Platz), Zeitungsstaende, Befehle /kamera [Bildunterschrift], /fotos, /zeitung.
    Fortschritt mit [X] = Abbrechen, Zustimmung zum Portrait mit [G]/[X]. Der Server prueft alles.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { progress = nil }
local threads = {}
local asking = false

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', busy = 'Ihr seid beschaeftigt.',
    no_camera = 'Ihr habt keine Kamera dabei.', no_plate = 'Euch fehlt eine Fotoplatte.', camera_cooldown = 'Die Kamera braucht einen Moment.',
    restricted_area = 'Hier ist Fotografieren verboten.', no_press_pass = 'Hier nur mit gueltigem Presseausweis.', moved = 'Verwackelt - Ihr habt Euch bewegt.',
    cancelled = 'Abgebrochen.', inventory_full = 'Ihr koennt nichts mehr tragen.', no_paper = 'Diese Zeitung habt Ihr nicht dabei.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

---------------------------------------------------------------------------
-- Fortschritt
---------------------------------------------------------------------------
local function playScenario(anim)
    local name = Config.Scenarios[anim]
    if not name then return end
    pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(name), -1, true, false, false, false) -- TASK_START_SCENARIO_IN_PLACE_HASH
end

local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = 'Abbrechen', group = group })
        while st.progress and GetGameTimer() < st.progress.ends + 2000 do
            Wait(0) -- nur waehrend einer laufenden Arbeit
            if not RM.NUI.IsOpen() then
                local left = math.max(0, math.ceil((st.progress.ends - GetGameTimer()) / 1000))
                RM.Prompts.ShowGroup(group, ('%s (%d s)'):format(st.progress.label, left))
                if RM.Prompts.Completed(cancel) then
                    RM.TriggerCallback(RES .. ':pCancel')
                    Wait(500)
                end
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
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    ClearPedTasks(PlayerPedId())
    if ok then PlaySoundFrontend('Camera_Shoot', 'Phone_Soundset_Franklin', true, 0) end
end)

RegisterNetEvent(RES .. ':pose', function(d)
    RM.Notify(('Stillhalten fuer das Portrait (%d s)!'):format(tonumber(type(d) == 'table' and d.seconds) or 10), 'info', 5000)
end)

---------------------------------------------------------------------------
-- Zustimmung (Portrait)
---------------------------------------------------------------------------
local function askPrompt(title, text, timeoutMs)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = 'Annehmen', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = 'Ablehnen', group = group })
    RM.Notify(('%s - [G] Annehmen / [X] Ablehnen'):format(text), 'info', timeoutMs)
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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), Config.Portrait.AskTimeout)
end)

---------------------------------------------------------------------------
-- Oeffnen
---------------------------------------------------------------------------
local function open(cb, view, ...)
    if RM.NUI.IsOpen() then return end
    local args = table.pack(...)
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. cb, table.unpack(args, 1, args.n))
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open(view, data, true)
    end)
end

local function openStudio(id, tab)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':pStudio', id)
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('studio', data, true)
    end)
end

RegisterCommand(Config.Commands.Camera, function(_, args)
    if st.progress then return end
    local caption = table.concat(args or {}, ' ')
    CreateThread(function()
        local ok, res = RM.TriggerCallback(RES .. ':pShoot', caption ~= '' and caption or nil)
        if not ok then return RM.Notify(reason(res), 'error') end
        RM.Notify(('Platte belichtet (%s, %d Person%s im Bild). Entwickeln im Studio.'):format(res.place, res.subjects, res.subjects == 1 and '' or 'en'), 'success', 6000)
    end)
end, false)

RegisterCommand(Config.Commands.Photos, function() open('pPhotos', 'album') end, false)
RegisterCommand(Config.Commands.Paper, function() open('pPapers', 'reader') end, false)

RegisterNUICallback('ph:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, s in ipairs(Config.Studios) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'studio_' .. s.id, coords = s.counter, radius = Config.Radius, label = 'Redaktion & Studio',
            title = s.label, icon = 'fa-solid fa-newspaper', onUse = function() openStudio(s.id, 'desk') end }, Config.UseTarget)
        handles[#handles + 1] = RM.Interact.Add({ id = 'darkroom_' .. s.id, coords = s.darkroom, radius = Config.Radius, label = 'Dunkelkammer',
            title = s.label, icon = 'fa-solid fa-flask', onUse = function() openStudio(s.id, 'darkroom') end }, Config.UseTarget)
        handles[#handles + 1] = RM.Interact.Add({ id = 'portrait_' .. s.id, coords = s.portrait, radius = Config.Radius, label = 'Portrait aufnehmen',
            title = s.label, icon = 'fa-solid fa-camera', onUse = function() openStudio(s.id, 'portrait') end }, Config.UseTarget)
        if s.blip then blips[#blips + 1] = RM.AddBlip(s.counter, Config.Blip.Studio, s.label) end
    end
    for _, s in ipairs(Config.Paper.Stands) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'stand_' .. s.id, coords = s.coords, radius = Config.Radius, label = 'Zeitung kaufen',
            title = s.label, icon = 'fa-solid fa-newspaper', onUse = function() open('pStand', 'stand', s.id) end }, Config.UseTarget)
        if s.blip then blips[#blips + 1] = RM.AddBlip(s.coords, Config.Blip.Stand, s.label) end
    end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
