--[[
    rm_laundering :: client/main.lua
    Handelsregister (Blip) und Kontore (ohne Blip) als Punkte/ox_target, /firma, Zustimmung, Fortschritt, NUI.
    Der Client entscheidet nichts: Firma, Waschgang und Pruefung fuehrt der Server.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { anchor = nil, progress = nil }
local threads = {}
local asking = false

local REASONS = {
    not_at_place = 'Nur am Handelsregister oder in einem Kontor.', busy = 'Gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.',
    cancelled = 'Abgebrochen.', left = 'Abgebrochen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Gleich verfuegbar.',
    not_loaded = 'Charakter noch nicht geladen.', lock_timeout = 'Gerade beschaeftigt - bitte erneut.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, type(sprite) == 'number' and sprite or joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
end

local function openMenu(anchor)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':open')
        if not ok then return RM.Notify(reason(data), 'error') end
        st.anchor = anchor or GetEntityCoords(PlayerPedId())
        RM.NUI.Open('launder', data, true)
    end)
end

RegisterCommand(Config.Commands.Menu, function() openMenu(nil) end, false)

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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Zustimmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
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
-- Aufbau
---------------------------------------------------------------------------
local function addPoint(id, coords, label, title)
    if useTarget() then
        zones[#zones + 1] = exports.ox_target:addSphereZone({
            name = 'rm_laundering:' .. id, coords = coords, radius = 1.4,
            options = { { name = 'rm_laundering:open:' .. id, label = label, icon = 'fa-solid fa-book', distance = Config.InteractRadius + 0.5,
                onSelect = function() openMenu(coords) end } },
        })
    else
        points[#points + 1] = RM.Points.Add({ coords = coords, radius = Config.InteractRadius, key = RM.Keys.E, label = label, title = title,
            onUse = function() openMenu(coords) end })
    end
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    for id, r in pairs(Config.Registry) do
        if Config.Blips.registry then addBlip(r.coords, Config.Blips.registry, r.label) end
        addPoint('reg:' .. id, r.coords, 'Handelsregister', r.label)
    end
    for id, o in pairs(Config.Offices) do addPoint('office:' .. id, o.coords, 'Kontor', o.label) end
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('lnd:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

-- Naechste Person (Server-ID) fuer die Uebertragung; der Server prueft Abstand und Zustimmung erneut
RegisterNUICallback('lnd:closest', function(_, cb)
    local id = RM.GetClosestPlayer(Config.Company.TransferRadius)
    cb({ ok = id ~= nil, data = id or 'invalid_target' })
end)

CreateThread(function()
    while true do
        if st.anchor and RM.NUI.IsOpen() then
            local ped = PlayerPedId()
            if #(GetEntityCoords(ped) - st.anchor) > Config.InteractRadius + 6.0 or IsEntityDead(ped) then
                st.anchor = nil
                RM.NUI.Close()
            end
            Wait(500)
        else
            Wait(1500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(blips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
end)
