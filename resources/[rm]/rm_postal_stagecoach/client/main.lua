--[[
    rm_postal_stagecoach :: client/main.lua
    Schalter und Kutschenhaltestellen (ox_target oder Prompt; an der Haltestelle immer Prompt, damit es auch vom Kutschbock geht),
    NUI, Fortschritt, Eilbote (NPC, laeuft zum Empfaenger). Der Client entscheidet nichts: Porto, Faecher und Zustellung prueft der Server.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { progress = nil, courier = nil }
local threads = {}

local REASONS = {
    not_ready = 'Die Post oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    no_courier = 'Der Bote ist schon weiter.', cannot_carry = 'Ihr koennt nichts mehr tragen. Die Sendung liegt im Postfach.',
    moved = 'Abgebrochen: Ihr habt Euch bewegt.', cancelled = 'Abgebrochen.', busy = 'Ihr seid beschaeftigt.', traveling = 'Ihr seid schon unterwegs.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(tab)
    if RM.NUI.IsOpen() or RM.Traveling then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('post', data, true)
    end)
end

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
-- Eilbote: NPC erscheint in einiger Entfernung, laeuft zum Empfaenger, [G] nimmt die Sendung an
---------------------------------------------------------------------------
local function removeCourier(c)
    if c and c.ped and DoesEntityExist(c.ped) then
        SetEntityAsMissionEntity(c.ped, true, true)
        DeletePed(c.ped)
    end
end

local function spawnPoint(distance)
    local pc = GetEntityCoords(PlayerPedId())
    for _ = 1, 8 do
        local a = math.random() * math.pi * 2
        local x, y = pc.x + math.cos(a) * distance, pc.y + math.sin(a) * distance
        local found, z = GetGroundZFor_3dCoord(x, y, pc.z + 50.0, false)
        if found and math.abs(z - pc.z) < 15.0 then return vector3(x, y, z) end
    end
    return vector3(pc.x + 6.0, pc.y + 6.0, pc.z)
end

RegisterNetEvent(RES .. ':courier', function(d)
    if type(d) ~= 'table' or not tonumber(d.id) then return end
    if st.courier then
        -- ein Bote zur Zeit; der zweite meldet sich sofort ab (Sendung bleibt im Fach)
        CreateThread(function() RM.TriggerCallback(RES .. ':courierGone', tonumber(d.id)) end)
        return
    end
    local c = { id = tonumber(d.id), deadline = GetGameTimer() + math.max(20, math.min(180, tonumber(d.timeout) or 75)) * 1000,
        radius = math.max(1.5, math.min(5.0, tonumber(d.radius) or 2.5)), label = d.kind == 'telegram' and 'Telegramm' or 'Eilbrief' }
    st.courier = c
    CreateThread(function()
        local model = GetHashKey(tostring(d.model or 'a_m_m_valtownfolk_01'))
        if not RM.LoadModel(model) then
            st.courier = nil
            RM.TriggerCallback(RES .. ':courierGone', c.id)
            return
        end
        local pos = spawnPoint(math.max(10.0, math.min(60.0, tonumber(d.distance) or 35.0)))
        c.ped = CreatePed(model, pos.x, pos.y, pos.z, 0.0, false, false, false, false)
        SetModelAsNoLongerNeeded(model)
        if not c.ped or c.ped == 0 then
            st.courier = nil
            RM.TriggerCallback(RES .. ':courierGone', c.id)
            return
        end
        Citizen.InvokeNative(0x283978A15512B2FE, c.ped, true) -- SET_RANDOM_OUTFIT_VARIATION
        SetBlockingOfNonTemporaryEvents(c.ped, true)
        SetEntityInvincible(c.ped, true)
        RM.Notify(('Ein Bote mit einem %s fuer Euch ist unterwegs.'):format(c.label), 'info')
        local group = RM.Prompts.CreateGroup()
        local take = RM.Prompts.Create({ key = RM.Keys.G, label = 'Annehmen', group = group })
        local taken, lastTask = false, 0
        while st.courier == c and GetGameTimer() < c.deadline and DoesEntityExist(c.ped) do
            local me = PlayerPedId()
            local dist = #(GetEntityCoords(me) - GetEntityCoords(c.ped))
            if dist <= c.radius + 1.0 then
                Wait(0) -- nur in Reichweite des Boten
                if GetGameTimer() - lastTask > 3000 then
                    ClearPedTasks(c.ped)
                    TaskTurnPedToFaceEntity(c.ped, me, 2000)
                    lastTask = GetGameTimer()
                end
                RM.Prompts.ShowGroup(group, ('Bote: %s'):format(c.label))
                if RM.Prompts.Completed(take) then
                    local ok, res = RM.TriggerCallback(RES .. ':courierTake', c.id)
                    if ok then RM.Notify(type(res) == 'table' and res.label or 'Erhalten.', 'success') else RM.Notify(reason(res), 'error') end
                    taken = true
                    break
                end
            else
                if GetGameTimer() - lastTask > 2500 then
                    TaskGoToEntity(c.ped, me, -1, c.radius, 2.0, 0, 0)
                    lastTask = GetGameTimer()
                end
                Wait(400)
            end
        end
        RM.Prompts.Delete(take)
        if not taken then RM.TriggerCallback(RES .. ':courierGone', c.id) end
        if DoesEntityExist(c.ped) then
            TaskWanderStandard(c.ped, 10.0, 10)
            local ped = c.ped
            SetTimeout(8000, function() removeCourier({ ped = ped }) end)
        end
        if st.courier == c then st.courier = nil end
    end)
end)

---------------------------------------------------------------------------
-- NUI-Rueckrufe
---------------------------------------------------------------------------
RegisterNUICallback('po:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('po:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

RegisterNUICallback('po:nearest', function(_, cb)
    local id = RM.GetClosestPlayer(Config.Postman.Radius)
    cb({ ok = id ~= nil, target = id })
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, o in ipairs(Config.Offices) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'counter_' .. o.id, coords = o.counter, radius = Config.Radius, label = 'Postschalter',
            title = o.label, icon = 'fa-solid fa-envelope', onUse = function() openView('box') end }, Config.UseTarget)
        local c = o.coach
        handles[#handles + 1] = RM.Interact.Add({ id = 'coach_' .. o.id, coords = vector3(c.x, c.y, c.z), radius = 4.0, label = 'Postkutsche',
            title = o.label, icon = 'fa-solid fa-horse', onUse = function() openView('coach') end }, false)
        if o.blip then blips[#blips + 1] = RM.AddBlip(o.counter, Config.BlipSprite, o.label) end
    end
end)

RegisterNetEvent(RES .. ':openRead', function() openView('read') end)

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
    removeCourier(st.courier)
end)
