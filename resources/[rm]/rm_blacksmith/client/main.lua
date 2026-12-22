--[[
    rm_blacksmith :: client/main.lua
    Schmieden (ox_target oder Prompt), NUI, naechstes Pferd fuer den Hufbeschlag (Netz-ID; der Server prueft Besitz und Abstand),
    Fortschritt mit [X] Abbrechen, Zustimmungs-Abfragen. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { progress = nil }
local threads = {}

local REASONS = {
    not_ready = 'Die Schmiede oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    not_at_forge = 'Du stehst an keiner Schmiede.', lock_timeout = 'Gerade beschaeftigt - bitte erneut.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('forge', data, true)
    end)
end

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompts, kein NUI-Fokus)
---------------------------------------------------------------------------
local asking = false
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
-- Fortschritt ([X] = Abbrechen); NUI bleibt offen und zeigt den Balken ohne Fokus-Wechsel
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
                RM.Prompts.ShowGroup(group, st.progress.label)
                if RM.Prompts.Completed(cancel) then
                    RM.TriggerCallback(RES .. ':cancel')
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
    RM.NUI.Send('progress', { seconds = seconds, label = st.progress.label })
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
end)

RegisterNUICallback('bs:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Naechstes registriertes Pferd (rm_stables setzt den State-Bag rm_horse)
---------------------------------------------------------------------------
local function closestHorse(maxDist)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local best, bestD
    local ok, pool = pcall(GetGamePool, 'CPed')
    if ok and type(pool) == 'table' then
        for _, e in ipairs(pool) do
            if e ~= ped and DoesEntityExist(e) and NetworkGetEntityIsNetworked(e) and Entity(e).state.rm_horse ~= nil then
                local d = #(GetEntityCoords(e) - pc)
                if d <= maxDist and (not bestD or d < bestD) then best, bestD = e, d end
            end
        end
    end
    return best
end

RegisterNUICallback('bs:horse', function(_, cb)
    local e = closestHorse(Config.Shoeing.Radius)
    cb({ ok = e ~= nil, netId = e and NetworkGetNetworkIdFromEntity(e) or nil })
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, s in ipairs(Config.Stations) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'forge_' .. s.id, coords = s.coords, radius = Config.Radius, label = 'Schmiede',
            title = s.label, icon = 'fa-solid fa-hammer', onUse = openView }, Config.UseTarget)
        if s.blip then blips[#blips + 1] = RM.AddBlip(s.coords, Config.BlipSprite, s.label) end
    end
end)

RegisterNUICallback('bs:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

-- Esse an/aus: offene Ansicht auffrischen (State-Sync nur bei Aenderung)
AddStateBagChangeHandler('rm_forges', 'global', function()
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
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
