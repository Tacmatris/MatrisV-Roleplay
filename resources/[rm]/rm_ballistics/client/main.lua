--[[
    rm_ballistics :: client/main.lua
    Register/Labor-Punkte, Befehle (/spuren, /verwischen, /projektil, /feilen), Spurenanzeige (nur waehrend der Anzeige),
    Zustimmungs-Prompt, Fortschritt mit [X] Abbrechen, NUI. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { anchor = nil, progress = nil, traces = nil }
local threads = {}

local REASONS = {
    no_capability = 'Dazu bist du nicht befugt (Job/Dienst/Quote).', cooldown = 'Bitte kurz warten.', too_far = 'Zu weit entfernt.',
    trace_gone = 'Die Spur ist nicht mehr da.', no_bag = 'Du brauchst einen Beweisbeutel.', nothing_here = 'Hier gibt es keine Spuren zu beseitigen.',
    invalid_target = 'Niemand in Reichweite.', target_too_far = 'Die Person ist zu weit entfernt.', no_bullet = 'Kein bergbares Projektil.',
    declined = 'Abgelehnt.', no_weapon = 'Du hast keine Feuerwaffe in der Hand.', serial_removed = 'Die Nummer ist bereits entfernt.',
    no_file = 'Du brauchst eine Metallfeile.', busy = 'Gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.',
    dead = 'Abgebrochen.', left = 'Abgebrochen.', not_at_office = 'Nur am Waffenregister.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    not_ready = 'Das Register oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.',
    lock_timeout = 'Gerade beschaeftigt - bitte erneut.', cannot_carry = 'Du kannst das nicht mehr tragen.',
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

local function openOffice(anchor)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback(RES .. ':open')
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open('office', data, true)
end

---------------------------------------------------------------------------
-- Spurenanzeige (nur fuer Ermittler, nur fuer Config.Traces.ShowSeconds)
---------------------------------------------------------------------------
local function collect(id)
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':collect', 30000, id)
        if not ok then return RM.Notify(reason(data), 'error') end
        if st.traces then
            for i, t in ipairs(st.traces.list) do
                if t.id == id then table.remove(st.traces.list, i) break end
            end
        end
        RM.Notify('Spur gesichert und eingetuetet.', 'success')
    end)
end

local function showTraces(list, seconds)
    st.traces = { list = list, ends = GetGameTimer() + seconds * 1000 }
    if threads.traces then return end
    threads.traces = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local take = RM.Prompts.Create({ key = RM.Keys.E, label = 'Spur sichern', group = group })
        local col = Config.Traces.MarkerColor
        while st.traces and GetGameTimer() < st.traces.ends and #st.traces.list > 0 do
            Wait(0) -- nur waehrend Spuren angezeigt werden
            local pc = GetEntityCoords(PlayerPedId())
            local nearest, nd
            for _, t in ipairs(st.traces.list) do
                local v = vector3(t.x, t.y, t.z)
                local d = #(v - pc)
                if d < 40.0 then
                    Citizen.InvokeNative(0x2A32FAA57B937173, 0x94FDAE17, t.x, t.y, t.z - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                        0.35, 0.35, 0.15, col.r, col.g, col.b, col.a, false, false, 2, false, 0, 0, false) -- DRAW_MARKER
                end
                if d <= Config.Collect.Radius and (not nd or d < nd) then nearest, nd = t, d end
            end
            if nearest and not st.progress then
                RM.Prompts.ShowGroup(group, ('%d Huelse(n), %s, %s'):format(nearest.shots or 1, nearest.weapon or '?', nearest.age or ''))
                if RM.Prompts.Completed(take) then
                    collect(nearest.id)
                    Wait(1000)
                end
            end
        end
        RM.Prompts.Delete(take)
        st.traces = nil
        threads.traces = nil
    end)
end

RegisterCommand(Config.Commands.Traces, function()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':traces')
        if not ok then return RM.Notify(reason(data), 'error') end
        local list = type(data.traces) == 'table' and data.traces or {}
        if #list == 0 then return RM.Notify('Keine Spuren in der Naehe.', 'info') end
        RM.Notify(('%d Spur(en) in der Naehe. Mit [E] sichern (Beweisbeutel noetig).'):format(#list), 'success', 6000)
        showTraces(list, tonumber(data.seconds) or 90)
    end)
end, false)

RegisterCommand(Config.Commands.Wipe, function()
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':wipe', 30000)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('%d Spur(en) beseitigt.'):format(tonumber(data.count) or 0), 'success')
    end)
end, false)

RegisterCommand(Config.Commands.Bullet, function()
    local target = RM.GetClosestPlayer(Config.Bullet.Radius)
    if not target then return RM.Notify(reason('invalid_target'), 'error') end
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':bullet', 60000, target)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('Projektil geborgen.%s'):format((tonumber(data.left) or 0) > 0 and (' Noch %d in der Wunde.'):format(data.left) or ''), 'success')
    end)
end, false)

RegisterCommand(Config.Commands.File, function()
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':file', 30000)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('Die Nummer von %s ist weggefeilt.'):format(data.weapon or 'der Waffe'), 'success')
    end)
end, false)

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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Zustimmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
end)

---------------------------------------------------------------------------
-- Fortschritt ([X] = Abbrechen)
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
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
local function setup()
    for id, o in pairs(Config.Offices) do
        if Config.Blips.office then addBlip(o.coords, Config.Blips.office, o.label) end
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_ballistics:' .. id, coords = o.coords, radius = 1.4,
                options = { { name = 'rm_ballistics:open:' .. id, label = 'Waffenregister & Labor', icon = 'fa-solid fa-magnifying-glass',
                    distance = Config.InteractRadius + 0.5, onSelect = function() openOffice(o.coords) end } },
            })
        else
            points[#points + 1] = RM.Points.Add({ coords = o.coords, radius = Config.InteractRadius, key = RM.Keys.E, label = 'Waffenregister & Labor',
                title = o.label, onUse = function() openOffice(o.coords) end })
        end
    end
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    setup()
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('bal:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)
RegisterNUICallback('bal:hide', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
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
    st.traces = nil
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
