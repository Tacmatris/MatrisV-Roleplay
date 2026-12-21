--[[
    rm_vet_breeding :: client/main.lua
    Praxis-Punkte, Blips, Untersuchen (ox_target-Option an Pferden/Hunden oder /untersuchen), NUI,
    Fortschritt mit [X] Abbrechen, Zustimmungs-Abfragen. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { anchor = nil, progress = nil }
local threads = {}

local REASONS = {
    not_at_clinic = 'Nur in einer Tierarztpraxis.', not_at_practice = 'Nur in einer Praxis oder an einem Stall.', no_animal = 'Kein registriertes Tier in der Naehe.',
    too_far = 'Zu weit entfernt.', no_capability = 'Dazu bist du nicht befugt (Job/Dienst).', busy = 'Du bist gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.',
    animal_moved = 'Abgebrochen: das Tier ist weggelaufen.', cancelled = 'Abgebrochen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    not_ready = 'Die Praxis oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function isPatient(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) or GetEntityType(ent) ~= 1 or not NetworkGetEntityIsNetworked(ent) then return false end
    local s = Entity(ent).state
    return s.rm_horse ~= nil or s.rm_dog ~= nil
end

---------------------------------------------------------------------------
-- Blips, Punkte, NUI
---------------------------------------------------------------------------
local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
end

local function openView(cbName, view, anchor, ...)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback(RES .. ':' .. cbName, ...)
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open(view, data, true)
end

local function examine(ent)
    if not isPatient(ent) then return RM.Notify(reason('no_animal'), 'error') end
    CreateThread(function() openView('examine', 'exam', GetEntityCoords(PlayerPedId()), NetworkGetNetworkIdFromEntity(ent)) end)
end

local function closestPatient(maxDist)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local best, bestD
    local ok, pool = pcall(GetGamePool, 'CPed')
    if ok and type(pool) == 'table' then
        for _, e in ipairs(pool) do
            if e ~= ped and isPatient(e) then
                local d = #(GetEntityCoords(e) - pc)
                if d <= maxDist and (not bestD or d < bestD) then best, bestD = e, d end
            end
        end
    end
    return best
end

RegisterCommand(Config.Commands.Examine, function() examine(closestPatient(Config.TreatRadius)) end, false)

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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Annehmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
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
            Wait(0) -- nur waehrend einer laufenden Behandlung
            RM.Prompts.ShowGroup(group, st.progress.label or 'Behandlung')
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
    st.progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Behandlung') }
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
    for id, c in pairs(Config.Clinics) do
        addBlip(c.coords, Config.Blips.clinic, c.label)
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_vet:' .. id, coords = c.coords, radius = 1.4,
                options = { { name = 'rm_vet:' .. id, label = 'Tierarztpraxis', icon = 'fa-solid fa-stethoscope', distance = Config.InteractRadius + 0.5,
                    onSelect = function() openView('open', 'clinic', c.coords) end } },
            })
        else
            points[#points + 1] = RM.Points.Add({ coords = c.coords, radius = Config.InteractRadius, key = RM.Keys.E, label = 'Tierarztpraxis', title = c.label,
                onUse = function() openView('open', 'clinic', c.coords) end })
        end
    end
    if useTarget() then
        pcall(function()
            exports.ox_target:addGlobalPed({ {
                name = 'rm_vet:examine', label = 'Untersuchen', icon = 'fa-solid fa-stethoscope', distance = Config.TreatRadius,
                canInteract = function(entity) return isPatient(entity) end,
                onSelect = function(data) examine(data.entity) end,
            } })
        end)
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
RegisterNUICallback('vet:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)
RegisterNUICallback('vet:hide', function(_, cb)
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
        pcall(function() exports.ox_target:removeGlobalPed('rm_vet:examine') end)
    end
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
