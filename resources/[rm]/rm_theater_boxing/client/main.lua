--[[
    rm_theater_boxing :: client/main.lua
    Interaktionspunkte (Theaterkasse, Einlass, Buehne, Promoter-Buero, Wettschalter, Ring), Blips, Zustimmungs-Abfrage,
    Buehnenlicht waehrend einer Vorstellung und Kampfanzeige ohne Fokus. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { venue = nil, kind = nil, refreshAt = 0, hud = nil }
local asking = false

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', too_far = 'Zu weit entfernt.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function open(v)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local cb = v.kind == 'theater' and 'thView' or 'bxView'
        local ok, data = RM.TriggerCallback(RES .. ':' .. cb, v.id)
        if not ok then return RM.Notify(reason(data), 'error') end
        st.venue, st.kind = v.id, v.kind
        RM.NUI.Open(v.kind, data, true)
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
-- Ereignisse vom Server
---------------------------------------------------------------------------
--- Offene Ansicht neu laden (hoechstens einmal je Sekunde)
local function refresh(venueId)
    if not RM.NUI.IsOpen() or st.venue ~= venueId then return end
    local t = GetGameTimer()
    if t < st.refreshAt then return end
    st.refreshAt = t + 1000
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. (st.kind == 'theater' and 'thView' or 'bxView'), venueId)
        if ok and RM.NUI.IsOpen() and st.venue == venueId then RM.NUI.Send('state', data) end
    end)
end

RegisterNetEvent(RES .. ':bout', function(venueId, d)
    if type(d) ~= 'table' then return end
    if d.note then RM.Notify(tostring(d.note), 'info', 5000) end
    refresh(venueId)
end)

RegisterNetEvent(RES .. ':curtain', function(venueId, d)
    if type(d) ~= 'table' then return end
    RM.Notify(d.up and ('Vorhang auf: %s'):format(tostring(d.title)) or ('Vorhang zu: %s'):format(tostring(d.title)), 'info', 6000)
    refresh(venueId)
end)

RegisterNUICallback('tb:close', function(_, cb)
    st.venue, st.kind = nil, nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Buehnenlicht (nur waehrend einer Vorstellung und nur in der Naehe)
---------------------------------------------------------------------------
local function stageState(id)
    local all = GlobalState.rm_stages
    return type(all) == 'table' and all[id] or nil
end

if Config.Light.Enabled then
    CreateThread(function()
        while true do
            Wait(2000)
            for _, v in ipairs(Config.Venues) do
                local s = v.kind == 'theater' and stageState(v.id)
                if s and s.phase == 'running' and #(GetEntityCoords(PlayerPedId()) - v.stage) <= Config.Light.Radius then
                    local check = 0
                    while true do
                        Wait(0) -- Licht muss jedes Bild gezeichnet werden
                        DrawLightWithRange(v.stage.x, v.stage.y, v.stage.z + 4.0, 255, 228, 170, Config.Light.Range, Config.Light.Intensity)
                        check = check + 1
                        if check >= 60 then
                            check = 0
                            local cur = stageState(v.id)
                            if not cur or cur.phase ~= 'running' or #(GetEntityCoords(PlayerPedId()) - v.stage) > Config.Light.Radius then break end
                        end
                    end
                end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Kampfanzeige (ohne Fokus, nur bei Aenderung gesendet)
---------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(1000)
        local show = nil
        local pos = GetEntityCoords(PlayerPedId())
        for _, v in ipairs(Config.Venues) do
            if v.kind == 'boxing' then
                local s = stageState(v.id)
                if s and s.bout and #(pos - v.ring.center) <= v.spectatorRadius then
                    show = { venue = v.label, a = s.a, b = s.b, round = s.round, rounds = s.rounds, phase = s.phase, endsAt = s.endsAt }
                end
            end
        end
        local key = show and json.encode(show) or ''
        if key ~= st.hud then
            st.hud = key
            if show then show.now = GetCloudTimeAsInt() end -- Abgleich der Uhr fuer den Countdown
            RM.NUI.Send('hud', show or false)
        end
    end
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, v in ipairs(Config.Venues) do
        local list
        if v.kind == 'theater' then
            list = { { 'office', v.boxOffice, 'Theaterkasse', 'fa-solid fa-ticket' }, { 'entrance', v.entrance, 'Einlass', 'fa-solid fa-door-open' },
                { 'stage', v.stage, 'Buehne & Saal', 'fa-solid fa-masks-theater' } }
        else
            list = { { 'office', v.office, 'Promoter-Buero', 'fa-solid fa-file-signature' }, { 'bets', v.bets, 'Wettschalter', 'fa-solid fa-coins' },
                { 'ring', v.ring.center, 'Ring', 'fa-solid fa-hand-fist' } }
        end
        for _, p in ipairs(list) do
            handles[#handles + 1] = RM.Interact.Add({ id = v.id .. '_' .. p[1], coords = p[2], radius = Config.Radius, label = p[3], title = v.label, icon = p[4],
                onUse = function() open(v) end }, Config.UseTarget)
        end
        if v.blip then blips[#blips + 1] = RM.AddBlip(v.kind == 'theater' and v.boxOffice or v.office, v.kind == 'theater' and Config.Blip.Theater or Config.Blip.Boxing, v.label) end
    end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then
            st.venue, st.kind = nil, nil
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
