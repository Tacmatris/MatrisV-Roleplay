--[[
    rm_convoys :: client/main.lua
    Treckbueros und Sammelplaetze, NUI, Wegpunkt mit GPS-Linie, Achsbruch (Wagen steht still), Reparatur- und Ueberfall-Prompt
    an Treckwagen in der Naehe, Hinterhalt (NPC-Banditen beim Treckfuehrer). Der Client entscheidet nichts:
    Position, Fortschritt, Ladung und Beute prueft der Server.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local st = { progress = nil, trek = nil, wpBlip = nil, frozen = nil, ambush = {} }
local threads = {}

local REASONS = {
    not_ready = 'Das Treckbuero oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    not_broken = 'Der Wagen ist heil.', not_member = 'Ihr gehoert nicht zu diesem Treck.', too_far = 'Zu weit weg.', need_wheel = 'Ihr braucht ein Wagenrad.',
    no_convoy = 'Kein Treckwagen.', own_convoy = 'Das ist Euer eigener Treck.', no_cargo = 'Der Wagen ist leer.', target_cooldown = 'Dieser Wagen wurde schon ausgeraubt.',
    wagon_moving = 'Der Wagen faehrt noch.', cooldown = 'Noch nicht wieder moeglich.', not_enough_rivals = 'Zu wenige Gesetzeshueter im Dienst.',
    too_many_participants = 'Zu viele Beteiligte.', cannot_carry = 'Ihr koennt nichts mehr tragen.', moved = 'Abgebrochen: Ihr habt Euch bewegt.',
    cancelled = 'Abgebrochen.', busy = 'Ihr seid beschaeftigt.', dead = 'Abgebrochen.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(tab)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('convoy', data, true)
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
-- Wegpunkt und GPS-Linie (nur wenn die Natives vorhanden sind)
---------------------------------------------------------------------------
local function clearRoute()
    if st.wpBlip and DoesBlipExist(st.wpBlip) then RemoveBlip(st.wpBlip) end
    st.wpBlip = nil
    if ClearGpsMultiRoute then pcall(ClearGpsMultiRoute) end
end

local function showWaypoint(t)
    clearRoute()
    if not t or t.status ~= 'moving' or t.arrived or type(t.waypoints) ~= 'table' then return end
    local wp = t.waypoints[tonumber(t.idx) or 1]
    if not wp then return end
    st.wpBlip = RM.AddBlip(vector3(wp.x, wp.y, wp.z), 'blip_ambient_waypoint', ('Treck: Wegpunkt %d/%d'):format(tonumber(t.idx) or 1, #t.waypoints))
    if StartGpsMultiRoute and AddPointToGpsMultiRoute and SetGpsMultiRouteRender then
        pcall(function()
            StartGpsMultiRoute(GetHashKey('COLOR_YELLOW'), true, false)
            for i = tonumber(t.idx) or 1, #t.waypoints do
                local p = t.waypoints[i]
                AddPointToGpsMultiRoute(p.x + 0.0, p.y + 0.0, p.z + 0.0)
            end
            SetGpsMultiRouteRender(true)
        end)
    end
end

RegisterNetEvent(RES .. ':trek', function(t)
    if type(t) ~= 'table' then return end
    local wasMoving = st.trek and st.trek.status == 'moving'
    st.trek = t
    showWaypoint(t)
    if t.arrived then RM.Notify('Ihr habt das Ziel erreicht.', 'success')
    elseif t.status == 'moving' and wasMoving then RM.Notify(('Wegpunkt erreicht. Weiter zu %d/%d.'):format(t.idx, #t.waypoints), 'info') end
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
end)

local function unfreeze()
    if st.frozen and DoesEntityExist(st.frozen) then FreezeEntityPosition(st.frozen, false) end
    st.frozen = nil
end

RegisterNetEvent(RES .. ':trekEnd', function()
    st.trek = nil
    clearRoute()
    unfreeze()
    if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
end)

---------------------------------------------------------------------------
-- Hinterhalt: NPC-Banditen beim Treckfuehrer (vernetzt, damit alle sie sehen)
---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':ambush', function(d)
    if type(d) ~= 'table' or type(d.coords) ~= 'table' then return end
    local count = math.max(1, math.min(8, tonumber(d.count) or 3))
    local models = type(d.models) == 'table' and d.models or {}
    if #models == 0 then return end
    CreateThread(function()
        local rel = GetHashKey('REL_CRIMINALS')
        SetRelationshipBetweenGroups(5, rel, GetHashKey('PLAYER'))
        SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), rel)
        local spawned = {}
        for i = 1, count do
            local hash = GetHashKey(tostring(models[math.random(1, #models)]))
            if RM.LoadModel(hash) then
                local x, y = d.coords.x + math.random(-8, 8), d.coords.y + math.random(-8, 8)
                local found, z = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, (d.coords.z or 0.0) + 50.0, false)
                local ped = CreatePed(hash, x + 0.0, y + 0.0, (found and z or d.coords.z) + 0.0, 0.0, true, true, false, false)
                SetModelAsNoLongerNeeded(hash)
                if ped and ped ~= 0 then
                    Citizen.InvokeNative(0x283978A15512B2FE, ped, true) -- SET_RANDOM_OUTFIT_VARIATION
                    SetPedRelationshipGroupHash(ped, rel)
                    GiveWeaponToPed_2(ped, GetHashKey('WEAPON_REPEATER_CARBINE'), 60, true, true, 0, false, 0.5, 1.0, 0, false, 0.0, false)
                    TaskCombatHatedTargetsAroundPed(ped, 150.0, 0, 16)
                    spawned[#spawned + 1] = ped
                end
            end
            Wait(150)
        end
        st.ambush[#st.ambush + 1] = spawned
        Wait(((tonumber(d.seconds) or 90) + 60) * 1000)
        for _, ped in ipairs(spawned) do
            if DoesEntityExist(ped) then
                SetEntityAsMissionEntity(ped, true, true)
                DeletePed(ped)
            end
        end
    end)
end)

---------------------------------------------------------------------------
-- Treckwagen in der Naehe: Reparatur (Mitglieder, Achsbruch) oder Ueberfall (Fremde)
---------------------------------------------------------------------------
local function nearestConvoyWagon(maxDist)
    local me = GetEntityCoords(PlayerPedId())
    local best, bd, bs
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local s = Entity(veh).state.rm_convoy
        if type(s) == 'table' then
            local d = #(GetEntityCoords(veh) - me)
            if d <= maxDist and (not bd or d < bd) then best, bd, bs = veh, d, s end
        end
    end
    return best, bs
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    local gFix, gRob = RM.Prompts.CreateGroup(), RM.Prompts.CreateGroup()
    local fix = RM.Prompts.Create({ key = RM.Keys.G, label = 'Rad wechseln', group = gFix, hold = 1200 })
    local rob = RM.Prompts.Create({ key = RM.Keys.G, label = 'Ueberfallen', group = gRob, hold = 2000 })
    while true do
        local sleep = 1500
        local ped = PlayerPedId()
        if not RM.NUI.IsOpen() and not st.progress and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) then
            local veh, s = nearestConvoyWagon(Config.Raid.Radius)
            if veh then
                local member = st.trek ~= nil and st.trek.id == s.id
                if member and s.broken then
                    sleep = 0 -- nur am beschaedigten eigenen Treckwagen
                    RM.Prompts.ShowGroup(gFix, 'Treckwagen')
                    if RM.Prompts.Completed(fix, true) then
                        local ok, res = RM.TriggerCallbackTimeout(RES .. ':repair', (Config.Events.RepairSeconds + 15) * 1000, NetworkGetNetworkIdFromEntity(veh))
                        if ok then RM.Notify(res.result and res.result.label or 'Repariert.', 'success') else RM.Notify(reason(res), 'error') end
                        Wait(800)
                    end
                elseif not member then
                    sleep = 0 -- nur am fremden Treckwagen
                    RM.Prompts.ShowGroup(gRob, 'Fremder Treckwagen')
                    if RM.Prompts.Completed(rob, true) then
                        local ok, res = RM.TriggerCallbackTimeout(RES .. ':rob', (Config.Raid.Seconds + 20) * 1000, NetworkGetNetworkIdFromEntity(veh))
                        if ok then RM.Notify(res.result and res.result.label or 'Beute gemacht.', 'success') else RM.Notify(reason(res), 'error') end
                        Wait(800)
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- Achsbruch: eigener Wagen steht still, bis er repariert ist
CreateThread(function()
    while true do
        local sleep = 3000
        if st.trek then
            sleep = 1000
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            local s = veh ~= 0 and Entity(veh).state.rm_convoy or nil
            if type(s) == 'table' and s.broken then
                if st.frozen ~= veh then
                    FreezeEntityPosition(veh, true)
                    st.frozen = veh
                    RM.Notify('Achsbruch! Der Wagen steht, bis jemand das Rad wechselt.', 'warning')
                end
            elseif st.frozen then
                unfreeze()
            end
        elseif st.frozen then
            unfreeze()
        end
        Wait(sleep)
    end
end)

---------------------------------------------------------------------------
-- NUI-Rueckrufe
---------------------------------------------------------------------------
RegisterNUICallback('cv:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('cv:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, o in ipairs(Config.Offices) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'desk_' .. o.id, coords = o.desk, radius = Config.Radius, label = 'Treckbuero',
            title = o.label, icon = 'fa-solid fa-route', onUse = function() openView('board') end }, Config.UseTarget)
        handles[#handles + 1] = RM.Interact.Add({ id = 'muster_' .. o.id, coords = o.muster, radius = 8.0, label = 'Sammelplatz',
            title = o.label, icon = 'fa-solid fa-horse', onUse = function() openView('board') end }, false)
        if o.blip then blips[#blips + 1] = RM.AddBlip(o.desk, Config.BlipSprite, o.label) end
    end
    if Config.Fence.Enabled then
        handles[#handles + 1] = RM.Interact.Add({ id = 'fence', coords = Config.Fence.coords, radius = Config.Radius, label = 'Leise reden',
            title = Config.Fence.Label, icon = 'fa-solid fa-mask', onUse = function() openView('fence') end }, Config.UseTarget)
    end
end)

RegisterNetEvent(RES .. ':openTrek', function() openView('trek') end)

AddStateBagChangeHandler('rm_convoys', 'global', function()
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
    clearRoute()
    unfreeze()
    for _, list in ipairs(st.ambush) do
        for _, ped in ipairs(list) do if DoesEntityExist(ped) then DeletePed(ped) end end
    end
end)
