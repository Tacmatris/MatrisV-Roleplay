--[[
    rm_cartography :: client/main.lua
    Zeichentische (ox_target oder Prompt), Entdeckerbuch (NUI), Blips nur fuer entdeckte oder gelernte Landmarken, Hinweise.
    Der Client meldet keine Positionen: das Raster fuellt der Server aus der Spielerposition.
]]

local RES = GetCurrentResourceName()
local handles, blips, lmBlips = {}, {}, {}
local st = { progress = nil }
local threads = {}

local REASONS = { not_ready = 'Die Gesellschaft oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(tab)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('carto', data, true)
    end)
end

local function addLandmarkBlip(lm)
    if type(lm) ~= 'table' or not lm.id or lmBlips[lm.id] then return end
    lmBlips[lm.id] = RM.AddBlip(vector3(lm.x + 0.0, lm.y + 0.0, (lm.z or 0.0) + 0.0), Config.Blip.Landmark, lm.label)
end

local function loadBlips()
    CreateThread(function()
        local ok, list = RM.TriggerCallback(RES .. ':myLandmarks')
        if not ok or type(list) ~= 'table' then return end
        for _, b in pairs(lmBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
        lmBlips = {}
        for _, lm in ipairs(list) do addLandmarkBlip(lm) end
    end)
end

RegisterNetEvent(RES .. ':discovered', function(d)
    if type(d) ~= 'table' or type(d.landmark) ~= 'table' then return end
    addLandmarkBlip(d.landmark)
    if d.learned then return end
    local text = ('Entdeckt: %s'):format(tostring(d.landmark.label))
    if d.first then text = text .. ' - als Erste(r) ueberhaupt!' end
    if tonumber(d.reward) and d.reward > 0 then text = text .. (' Praemie: %s'):format(RM.FormatMoney(d.reward)) end
    RM.Notify(text, 'success', 8000)
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
end)

RegisterNetEvent(RES .. ':firstFound', function(d)
    if type(d) ~= 'table' then return end
    RM.Notify(('Die Geographische Gesellschaft meldet: %s hat als Erste(r) %s erreicht.'):format(tostring(d.name), tostring(d.label)), 'info', 7000)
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

---------------------------------------------------------------------------
-- NUI-Rueckrufe
---------------------------------------------------------------------------
RegisterNUICallback('ca:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('ca:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, t in ipairs(Config.Tables) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'table_' .. t.id, coords = t.coords, radius = Config.Radius, label = 'Zeichentisch',
            title = t.label, icon = 'fa-solid fa-map', onUse = function() openView('table') end }, Config.UseTarget)
        if t.blip then blips[#blips + 1] = RM.AddBlip(t.coords, Config.Blip.Table, t.label) end
    end
    loadBlips()
end)

RegisterNetEvent('rm:playerLoaded', function() Wait(2000) loadBlips() end)
RegisterNetEvent(RES .. ':openBook', function() openView('map') end)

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
    for _, b in pairs(lmBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
