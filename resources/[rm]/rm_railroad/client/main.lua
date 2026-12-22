--[[
    rm_railroad :: client/main.lua
    Schalter, Bahnsteige und Frachtschalter (ox_target oder Prompt), NUI, Zug im Spielerdienst (Missionszug erzeugen,
    Fahrstufen), Ueberfall-Prompt an stehenden Zuegen, Ansagen. Der Client entscheidet nichts: Preise, Fahrkarten,
    Sendungen und Beute prueft der Server.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { progress = nil, train = nil, speed = 0.0, reverse = false }
local threads = {}

local REASONS = {
    not_ready = 'Die Bahn oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    invalid_token = 'Zug-Anforderung abgelaufen.', invalid_model = 'Falsches Lok-Modell (Konfiguration pruefen).', invalid_position = 'Zug steht nicht am Depot.',
    not_owner = 'Der Zug gehoert nicht dir.', invalid_entity = 'Zug nicht gefunden.', line_busy = 'Auf der Linie faehrt schon ein Zug.',
    no_train = 'Kein Zug.', train_moving = 'Der Zug faehrt noch.', own_train = 'Das ist dein eigener Zug.', need_tool = 'Dir fehlt Werkzeug (Brecheisen oder Dynamit).',
    no_cargo = 'Im Zug ist keine Fracht.', not_enough_rivals = 'Zu wenige Gesetzeshueter im Dienst.', too_many_participants = 'Zu viele Beteiligte.',
    cooldown = 'Noch nicht wieder moeglich.', target_cooldown = 'Dieser Zug wurde eben erst ueberfallen.', cannot_carry = 'Du kannst nichts mehr tragen.',
    moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', busy = 'Du bist beschaeftigt.', disabled = 'Abgeschaltet.',
    too_far_from_train = 'Du bist zu weit vom Zug entfernt.', traveling = 'Du bist schon unterwegs.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(tab)
    if RM.NUI.IsOpen() or RM.Traveling then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('rail', data, true)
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
-- Zug im Spielerdienst
---------------------------------------------------------------------------
local function deleteTrain(ent)
    if not ent or not DoesEntityExist(ent) then return end
    pcall(Citizen.InvokeNative, 0x0D3630FB07E8B570, Citizen.PointerValueIntInitialized(ent)) -- DELETE_MISSION_TRAIN
    if DoesEntityExist(ent) then
        SetEntityAsMissionEntity(ent, true, true)
        DeleteEntity(ent)
    end
end

local function setSpeed(ent, speed)
    local v = st.reverse and -speed or speed
    Citizen.InvokeNative(0x01021EB2E96B793C, ent, v + 0.0) -- SET_TRAIN_CRUISE_SPEED
    if speed <= 0.01 then Citizen.InvokeNative(0xDFBA6BBFF7CCAFBB, ent, 0.0) end -- SET_TRAIN_SPEED
end

local function driveLoop()
    if threads.drive then return end
    threads.drive = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local up = RM.Prompts.Create({ key = RM.Keys.R, label = 'Schneller', group = group })
        local down = RM.Prompts.Create({ key = RM.Keys.B, label = 'Langsamer', group = group })
        local stop = RM.Prompts.Create({ key = RM.Keys.X, label = 'Halten', group = group })
        local dir = RM.Prompts.Create({ key = RM.Keys.U, label = 'Fahrtrichtung', group = group })
        while st.train and DoesEntityExist(st.train.ent) do
            local ped = PlayerPedId()
            if GetPedInVehicleSeat(st.train.ent, -1) == ped then
                Wait(0) -- nur im Fuehrerstand
                RM.Prompts.ShowGroup(group, ('%s - Fahrstufe %.0f'):format(st.train.label or 'Zug', st.speed))
                if RM.Prompts.Completed(up) then
                    st.speed = RailLogic.StepSpeed(st.train.steps, st.speed, 1)
                    setSpeed(st.train.ent, st.speed)
                elseif RM.Prompts.Completed(down) then
                    st.speed = RailLogic.StepSpeed(st.train.steps, st.speed, -1)
                    setSpeed(st.train.ent, st.speed)
                elseif RM.Prompts.Completed(stop) then
                    st.speed = 0.0
                    setSpeed(st.train.ent, 0.0)
                elseif RM.Prompts.Completed(dir) then
                    if st.speed <= 0.01 then
                        st.reverse = not st.reverse
                        RM.Notify(st.reverse and 'Fahrtrichtung: rueckwaerts.' or 'Fahrtrichtung: vorwaerts.', 'info')
                    else
                        RM.Notify('Erst anhalten.', 'warning')
                    end
                end
            else
                Wait(750)
            end
        end
        RM.Prompts.Delete(up)
        RM.Prompts.Delete(down)
        RM.Prompts.Delete(stop)
        RM.Prompts.Delete(dir)
        threads.drive = nil
    end)
end

local function spawnTrain(info)
    local cfg = math.tointeger(info.config) or info.config
    local cars = Citizen.InvokeNative(0x635423D55CA84FC8, cfg, Citizen.ResultAsInteger()) or 0 -- GET_NUM_CARS_FROM_TRAIN_CONFIG
    for i = 0, cars - 1 do
        local m = Citizen.InvokeNative(0x8DF5F6A19F99F0D5, cfg, i, Citizen.ResultAsInteger()) -- GET_TRAIN_MODEL_FROM_TRAIN_CONFIG_BY_CAR_INDEX
        if m and m ~= 0 then RM.LoadModel(m, 8000) end
    end
    local c = info.coords
    local ent = Citizen.InvokeNative(0xC239DBD9A57D2A71, cfg, c.x + 0.0, c.y + 0.0, c.z + 0.0, true, false, true, false, Citizen.ResultAsInteger()) -- CREATE_MISSION_TRAIN
    local waited = 0
    while (not ent or ent == 0 or not DoesEntityExist(ent)) and waited < 5000 do Wait(100) waited = waited + 100 end
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    SetEntityAsMissionEntity(ent, true, true)
    Citizen.InvokeNative(0x9F29999DFDF2AEB8, ent, (tonumber(info.maxSpeed) or 18.0) + 0.0) -- SET_TRAIN_MAX_SPEED
    Citizen.InvokeNative(0x4182C037AA1F0091, ent, false) -- SET_TRAIN_STOPS_FOR_STATIONS
    setSpeed(ent, 0.0)
    waited = 0
    while not NetworkGetEntityIsNetworked(ent) and waited < 3000 do
        NetworkRegisterEntityAsNetworked(ent)
        Wait(100)
        waited = waited + 100
    end
    return ent
end

local function requestTrain(lineId)
    local ok, info = RM.TriggerCallback(RES .. ':requestTrain', lineId)
    if not ok then return false, info end
    local ent = spawnTrain(info)
    if not ent then return false, 'spawn_failed' end
    local netId = NetworkGetNetworkIdFromEntity(ent)
    local okS, res = RM.TriggerCallback(RES .. ':trainSpawned', info.token, netId)
    if not okS then
        deleteTrain(ent)
        return false, res
    end
    st.train = { ent = ent, netId = netId, steps = info.steps or Config.Trains.SpeedSteps, label = 'Zug' }
    st.speed, st.reverse = 0.0, false
    TaskWarpPedIntoVehicle(PlayerPedId(), ent, -1)
    driveLoop()
    RM.Notify('Zug bereit. [R] schneller, [B] langsamer, [X] halten, [U] Fahrtrichtung.', 'success', 9000)
    return true
end

RegisterNetEvent(RES .. ':deleteTrain', function(netId)
    local ent = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if ent and ent ~= 0 then deleteTrain(ent) end
    if st.train and st.train.netId == netId then st.train = nil end
end)

---------------------------------------------------------------------------
-- Ueberfall: Prompt an stehenden Spielerzuegen (State-Bag rm_train)
---------------------------------------------------------------------------
local function nearbyTrain(radius)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local ok, pool = pcall(GetGamePool, 'CVehicle')
    if not ok or type(pool) ~= 'table' then return nil end
    for _, e in ipairs(pool) do
        if DoesEntityExist(e) and NetworkGetEntityIsNetworked(e) and Entity(e).state.rm_train ~= nil then
            if #(GetEntityCoords(e) - pc) <= radius then return e end
        end
    end
    return nil
end

CreateThread(function()
    if not Config.Robbery.Enabled then return end
    local group = RM.Prompts.CreateGroup()
    local rob = RM.Prompts.Create({ key = RM.Keys.G, label = 'Frachtwagen aufbrechen', group = group, hold = 2000 })
    while true do
        local ent = (not IsPedInAnyVehicle(PlayerPedId(), false) and not RM.NUI.IsOpen()) and nearbyTrain(Config.Robbery.Radius + 25.0) or nil
        if ent and (not st.train or st.train.ent ~= ent) and GetEntitySpeed(ent) <= Config.Trains.StopSpeed then
            Wait(0) -- nur neben einem stehenden Zug
            RM.Prompts.ShowGroup(group, 'Zug')
            if RM.Prompts.Completed(rob, true) then
                local netId = NetworkGetNetworkIdFromEntity(ent)
                CreateThread(function()
                    local okR, res = RM.TriggerCallbackTimeout(RES .. ':rob', (Config.Robbery.Seconds + 20) * 1000, netId)
                    if okR then RM.Notify(res and res.result and res.result.label or 'Erbeutet.', 'success', 8000)
                    else RM.Notify(reason(res), 'error') end
                end)
                Wait(2000)
            end
        else
            Wait(1500)
        end
    end
end)

---------------------------------------------------------------------------
-- NUI-Rueckrufe
---------------------------------------------------------------------------
RegisterNUICallback('rr:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('rr:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

RegisterNUICallback('rr:nearest', function(_, cb)
    local id = RM.GetClosestPlayer(Config.Fines.Radius)
    cb({ ok = id ~= nil, target = id })
end)

RegisterNUICallback('rr:requestTrain', function(data, cb)
    local lineId = type(data) == 'table' and data.line or nil
    RM.NUI.Close(true)
    CreateThread(function()
        local ok, why = requestTrain(lineId)
        if not ok then RM.Notify(reason(why), 'error') end
    end)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, s in ipairs(Config.Stations) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'counter_' .. s.id, coords = s.counter, radius = Config.Radius, label = 'Fahrkartenschalter',
            title = s.label, icon = 'fa-solid fa-ticket', onUse = function() openView('tickets') end }, Config.UseTarget)
        local p = s.platform
        handles[#handles + 1] = RM.Interact.Add({ id = 'platform_' .. s.id, coords = vector3(p.x, p.y, p.z), radius = Config.Radius + 1.0, label = 'Bahnsteig',
            title = s.label, icon = 'fa-solid fa-train', onUse = function() openView('board') end }, Config.UseTarget)
        handles[#handles + 1] = RM.Interact.Add({ id = 'freight_' .. s.id, coords = s.freight, radius = Config.Radius, label = 'Frachtschalter',
            title = s.label, icon = 'fa-solid fa-boxes-stacked', onUse = function() openView('freight') end }, Config.UseTarget)
        if s.blip then blips[#blips + 1] = RM.AddBlip(s.counter, Config.BlipSprite, s.label) end
    end
end)

RegisterNetEvent(RES .. ':openBoard', function() openView('lines') end)

-- Ansagen nur in Bahnhofsnaehe oder im Zug anzeigen
RegisterNetEvent(RES .. ':announce', function(text)
    local pc = GetEntityCoords(PlayerPedId())
    local near = st.train ~= nil
    if not near then
        for _, s in ipairs(Config.Stations) do
            if #(pc - s.counter) < 120.0 then near = true break end
        end
    end
    if near then RM.Notify(('Bahnhofsansage: %s'):format(tostring(text)), 'info', 10000) end
end)

-- Zuege/Sperren geaendert: offene Ansicht auffrischen (State-Sync nur bei Aenderung)
AddStateBagChangeHandler('rm_trains', 'global', function()
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
end)
AddStateBagChangeHandler('rm_rail_closures', 'global', function()
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        if st.train and not DoesEntityExist(st.train.ent) then st.train = nil end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    if st.train then deleteTrain(st.train.ent) end
end)
