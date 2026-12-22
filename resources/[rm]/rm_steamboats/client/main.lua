--[[
    rm_steamboats :: client/main.lua
    Schalter, Anleger und Kontor (ox_target oder Prompt), NUI, Spielerdampfer erzeugen und abbauen, Zustimmungsabfrage,
    Hinweise bei Ankunft und Abfahrt von Handelsschiffen. Der Client entscheidet nichts: Preise, Karten, Zoll und Handel prueft der Server.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { boat = nil }

local REASONS = {
    not_ready = 'Die Reederei oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    invalid_token = 'Anforderung abgelaufen.', invalid_model = 'Falsches Boots-Modell (Konfiguration pruefen).', invalid_position = 'Das Boot liegt nicht am Liegeplatz.',
    not_owner = 'Das Boot gehoert nicht Euch.', invalid_entity = 'Boot nicht gefunden.', spawn_failed = 'Das Boot konnte nicht erzeugt werden.',
    not_at_mooring = 'Ihr steht an keinem Liegeplatz.', already_captain = 'Ihr fuehrt schon einen Dampfer.', too_many_boats = 'Es sind schon genug Dampfer unterwegs.',
    cooldown = 'Noch nicht wieder moeglich.', not_on_duty = 'Erst in den Dienst gehen.', no_capability = 'Dazu seid Ihr nicht befugt.', disabled = 'Abgeschaltet.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(tab)
    if RM.NUI.IsOpen() or RM.Traveling then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('boats', data, true)
    end)
end

---------------------------------------------------------------------------
-- Zustimmung ([G] / [X])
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
-- Spielerdampfer
---------------------------------------------------------------------------
local function deleteBoat(ent)
    if not ent or not DoesEntityExist(ent) then return end
    SetEntityAsMissionEntity(ent, true, true)
    DeleteVehicle(ent)
    if DoesEntityExist(ent) then DeleteEntity(ent) end
end

local function requestBoat(model)
    local ok, d = RM.TriggerCallbackTimeout(RES .. ':requestBoat', 10000, model)
    if not ok then return false, d end
    local hash = GetHashKey(d.model)
    if not RM.LoadModel(hash) then return false, 'spawn_failed' end
    local c = d.coords
    local ent = CreateVehicle(hash, c.x + 0.0, c.y + 0.0, c.z + 0.0, c.h + 0.0, true, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not ent or ent == 0 then return false, 'spawn_failed' end
    local timeout = GetGameTimer() + 5000
    while not NetworkGetEntityIsNetworked(ent) and GetGameTimer() < timeout do
        NetworkRegisterEntityAsNetworked(ent)
        Wait(50)
    end
    local netId = NetworkGetNetworkIdFromEntity(ent)
    SetNetworkIdExistsOnAllMachines(netId, true)
    local okR, why = RM.TriggerCallbackTimeout(RES .. ':boatSpawned', 10000, d.token, netId)
    if not okR then
        deleteBoat(ent)
        return false, why
    end
    st.boat = { ent = ent, netId = netId }
    SetPedIntoVehicle(PlayerPedId(), ent, -1)
    RM.Notify('Der Dampfer liegt bereit. Gute Fahrt, Kapitaen.', 'success')
    return true
end

RegisterNetEvent(RES .. ':deleteBoat', function(netId)
    netId = tonumber(netId)
    if st.boat and st.boat.netId == netId then
        deleteBoat(st.boat.ent)
        st.boat = nil
        return
    end
    if netId and NetworkDoesNetworkIdExist(netId) then deleteBoat(NetworkGetEntityFromNetworkId(netId)) end
end)

---------------------------------------------------------------------------
-- NUI-Rueckrufe
---------------------------------------------------------------------------
RegisterNUICallback('sb:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('sb:nearest', function(_, cb)
    local id = RM.GetClosestPlayer(Config.Boats.FareRadius)
    cb({ ok = id ~= nil, target = id })
end)

RegisterNUICallback('sb:requestBoat', function(data, cb)
    local model = type(data) == 'table' and data.model or nil
    RM.NUI.Close(true)
    CreateThread(function()
        local ok, why = requestBoat(model)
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
    for _, p in ipairs(Config.Piers) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'counter_' .. p.id, coords = p.counter, radius = Config.Radius, label = 'Dampferkarten',
            title = p.label, icon = 'fa-solid fa-ticket', onUse = function() openView('tickets') end }, Config.UseTarget)
        local d = p.dock
        handles[#handles + 1] = RM.Interact.Add({ id = 'dock_' .. p.id, coords = vector3(d.x, d.y, d.z), radius = Config.Radius + 1.5, label = 'Anleger',
            title = p.label, icon = 'fa-solid fa-ship', onUse = function() openView('board') end }, false)
        if p.port and p.desk then
            handles[#handles + 1] = RM.Interact.Add({ id = 'desk_' .. p.id, coords = p.desk, radius = Config.Radius, label = 'Hafenkontor',
                title = p.label, icon = 'fa-solid fa-anchor', onUse = function() openView('harbor') end }, Config.UseTarget)
        end
        if p.blip then blips[#blips + 1] = RM.AddBlip(p.counter, Config.BlipSprite, p.label) end
    end
end)

RegisterNetEvent(RES .. ':openSchedule', function() openView('lines') end)

-- Handelsschiffe: kurzer Hinweis fuer alle in der Naehe des Hafens
RegisterNetEvent(RES .. ':ship', function(d)
    if type(d) ~= 'table' then return end
    local pier
    for _, p in ipairs(Config.Piers) do if p.id == d.pier then pier = p end end
    if not pier or #(GetEntityCoords(PlayerPedId()) - pier.counter) > 600.0 then return end
    if d.arrive then
        RM.Notify(('%s aus %s hat in %s festgemacht. Das Hafenkontor handelt.'):format(tostring(d.ship), tostring(d.origin or 'Uebersee'), tostring(d.label)), 'info', 9000)
    else
        RM.Notify(('%s legt in %s ab.'):format(tostring(d.ship), tostring(d.label)), 'info', 7000)
    end
end)

AddStateBagChangeHandler('rm_harbor', 'global', function()
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        if st.boat and not DoesEntityExist(st.boat.ent) then st.boat = nil end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    if st.boat then deleteBoat(st.boat.ent) end
end)
