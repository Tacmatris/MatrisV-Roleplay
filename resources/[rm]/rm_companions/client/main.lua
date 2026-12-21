--[[
    rm_companions :: client/main.lua
    Zwinger-Punkte und Blips, Hund erzeugen (Server-Token), Befehle (Fuss, Sitz, Bleib, Wache) als reine Darstellung,
    Streicheln/Ausbilden/Heimschicken per ox_target am Hund, Bewusstlos-Meldung, K9 mit Faehrten-Anzeige, NUI.
    Der Client entscheidet nichts: Werte, Besitz und Faehrten kommen vom Server.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { anchor = nil, progress = nil, dog = nil, k9 = nil, trail = nil, dogBlip = nil }
local threads = {}

local REASONS = {
    not_at_kennel = 'Nur an einem Hundezwinger.', not_owner = 'Das ist nicht dein Hund.', not_in_kennel = 'Der Hund ist nicht im Zwinger.',
    wrong_kennel = 'Der Hund ist in einem anderen Zwinger.', dog_injured = 'Der Hund ist verletzt.', dog_out = 'Du hast schon einen Hund dabei.',
    spawn_pending = 'Einen Moment ...', not_out = 'Du hast keinen Hund dabei.', dog_downed = 'Dein Hund ist bewusstlos.', dog_too_far = 'Der Hund muss mit zum Zwinger.',
    call_cooldown = 'Dein Hund ist noch unterwegs zu dir.', no_dog = 'Kein passender Hund in der Naehe.', no_capability = 'Dazu bist du nicht befugt.',
    no_treat = 'Du brauchst Leckerli.', fully_trained = 'Der Hund kann schon alles.', dog_tired = 'Der Hund braucht eine Pause.', owner_not_here = 'Der Besitzer muss dabei sein.',
    declined = 'Abgelehnt.', moved = 'Abgebrochen: du hast dich bewegt.', dog_moved = 'Abgebrochen: der Hund ist weggelaufen.', cancelled = 'Abgebrochen.',
    busy = 'Gerade beschaeftigt.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Der Zwinger oeffnet gleich.',
    not_loaded = 'Charakter noch nicht geladen.', jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.', invalid_spawn = 'Bereitstellen fehlgeschlagen.',
    not_at_station = 'Nur an einer Sheriff-Station oder einem Zwinger.', k9_already_out = 'Dein Spuerhund ist schon draussen.', pool_exhausted = 'Kein Spuerhund frei.',
    no_k9 = 'Du hast keinen Spuerhund dabei.', k9_too_far = 'Dein Spuerhund muss bei dir sein.', trail_cooldown = 'Der Hund braucht einen Moment.',
    no_trail = 'Der Hund findet keine Faehrte.', not_on_duty = 'Nur im Dienst.', locked = 'Das hat dein Hund noch nicht gelernt.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function entOf(netId)
    netId = tonumber(netId)
    if not netId or not NetworkDoesNetworkIdExist(netId) then return nil end
    local e = NetToPed(netId)
    if e and e ~= 0 and DoesEntityExist(e) then return e end
    return nil
end

local function requestControl(ent, ms)
    if NetworkHasControlOfEntity(ent) then return true end
    NetworkRequestControlOfEntity(ent)
    local waited = 0
    while not NetworkHasControlOfEntity(ent) and waited < (ms or 1000) do
        Wait(50)
        waited = waited + 50
        NetworkRequestControlOfEntity(ent)
    end
    return NetworkHasControlOfEntity(ent)
end

--- Aktiver Begleiter: eigener Hund, sonst Spuerhund
local function active()
    if st.dog then return st.dog end
    return st.k9
end

---------------------------------------------------------------------------
-- Blips, NUI
---------------------------------------------------------------------------
local function sprite(s) return type(s) == 'number' and s or joaat(s) end
local function addBlip(coords, spr, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, sprite(spr), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
end
local function dropDogBlip()
    if st.dogBlip and DoesBlipExist(st.dogBlip) then RemoveBlip(st.dogBlip) end
    st.dogBlip = nil
end
local function dogBlip(ent, name)
    dropDogBlip()
    local ok, h = pcall(Citizen.InvokeNative, 0x23F74C2FDA6E7C61, sprite(Config.Blips.dog), ent, Citizen.ResultAsInteger()) -- BLIP_ADD_FOR_ENTITY
    if ok and h and h ~= 0 then
        pcall(Citizen.InvokeNative, 0x9CB1A1623062F402, h, name)
        st.dogBlip = h
    end
end

local function openKennel(anchor)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback(RES .. ':open')
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open('kennel', data, true)
end

---------------------------------------------------------------------------
-- Befehle (nur Darstellung beim Besitzer)
---------------------------------------------------------------------------
local function playDogScenario(ent, name)
    pcall(Citizen.InvokeNative, 0x524B54361229154F, ent, GetHashKey(name), -1, true, false, false, false) -- TASK_START_SCENARIO_IN_PLACE_HASH
end

local function command(cmd, quiet)
    local a = active()
    if not a then return quiet or RM.Notify(reason('not_out'), 'error') end
    if a.unlocked and a.unlocked[cmd] == false then return quiet or RM.Notify(reason('locked'), 'error') end
    local ent = entOf(a.netId)
    if not ent or IsEntityDead(ent) then return end
    CreateThread(function()
        if not requestControl(ent, 800) then return end
        a.mode = cmd
        ClearPedTasks(ent)
        if cmd == 'follow' then
            SetBlockingOfNonTemporaryEvents(ent, true)
            pcall(TaskFollowToOffsetOfEntity, ent, PlayerPedId(), 0.6, -1.4, 0.0, 2.5, -1, 1.2, true, false, false, false, false, false)
        elseif cmd == 'sit' then
            playDogScenario(ent, Config.Scenarios.dogSit)
        elseif cmd == 'stay' then
            pcall(TaskStandStill, ent, -1)
        elseif cmd == 'guard' then
            SetBlockingOfNonTemporaryEvents(ent, false)
            pcall(TaskGuardCurrentPosition, ent, 8.0, 8.0, true)
        end
    end)
end

---------------------------------------------------------------------------
-- Hund erzeugen (Server-Token)
---------------------------------------------------------------------------
local function startLoops()
    if threads.watch then return end
    threads.watch = true
    CreateThread(function()
        local lastFollow = 0
        while st.dog or st.k9 do
            Wait(1000)
            local list = {}
            if st.dog then list[#list + 1] = st.dog end
            if st.k9 then list[#list + 1] = st.k9 end
            for _, a in ipairs(list) do
                local ent = entOf(a.netId)
                if ent then
                    if a.kind == 'dog' and IsEntityDead(ent) and not a.downSent then
                        a.downSent = true
                        RM.TriggerCallback(RES .. ':dogDown', a.id)
                    elseif a.mode == 'follow' and not IsEntityDead(ent) and not st.trail and GetGameTimer() - lastFollow > 4000 then
                        local d = #(GetEntityCoords(ent) - GetEntityCoords(PlayerPedId()))
                        if d > 8.0 and d < 120.0 then
                            lastFollow = GetGameTimer()
                            command('follow', true)
                        end
                    end
                end
            end
        end
        threads.watch = nil
    end)
end

RegisterNetEvent(RES .. ':spawn', function(p)
    if type(p) ~= 'table' or type(p.token) ~= 'string' or type(p.model) ~= 'string' or type(p.coords) ~= 'table' then return end
    CreateThread(function()
        local hash = RM.LoadModel(p.model, 8000)
        if not hash then
            RM.TriggerCallback(RES .. ':spawned', p.token, 0)
            return RM.Notify('Der Hund konnte nicht geladen werden.', 'error')
        end
        local c = p.coords
        local x, y, z, w = tonumber(c.x) or 0.0, tonumber(c.y) or 0.0, tonumber(c.z) or 0.0, tonumber(c.w) or 0.0
        if p.ground then
            local found, gz = GetGroundZFor_3dCoord(x, y, z + 5.0, false)
            if found then z = gz end
        end
        local ent = CreatePed(hash, x, y, z, w, true, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        local waited = 0
        while (not ent or ent == 0 or not NetworkGetEntityIsNetworked(ent)) and waited < 3000 do
            Wait(50)
            waited = waited + 50
            if ent and ent ~= 0 and not NetworkGetEntityIsNetworked(ent) then NetworkRegisterEntityAsNetworked(ent) end
        end
        if not ent or ent == 0 then
            RM.TriggerCallback(RES .. ':spawned', p.token, 0)
            return RM.Notify(reason('invalid_spawn'), 'error')
        end
        pcall(Citizen.InvokeNative, 0x283978A15512B2FE, ent, true) -- _SET_RANDOM_OUTFIT_VARIATION
        PlaceEntityOnGroundProperly(ent)
        SetEntityAsMissionEntity(ent, true, true)
        SetBlockingOfNonTemporaryEvents(ent, true)
        if p.name then pcall(Citizen.InvokeNative, 0x4A48B6E03BABB4AC, ent, tostring(p.name)) end -- _SET_PED_PROMPT_NAME
        local netId = NetworkGetNetworkIdFromEntity(ent)
        SetNetworkIdExistsOnAllMachines(netId, true)
        local ok, data = RM.TriggerCallback(RES .. ':spawned', p.token, netId)
        if not ok then
            if DoesEntityExist(ent) then DeleteEntity(ent) end
            return RM.Notify(reason(data), 'error')
        end
        local rec = { kind = p.k9 and 'k9' or 'dog', id = p.id, netId = netId, name = p.name, unlocked = type(p.unlocked) == 'table' and p.unlocked or {}, mode = 'follow' }
        if p.k9 then
            st.k9 = rec
            RM.Notify(('%s ist bei dir. /%s nimmt eine Faehrte auf.'):format(p.label or 'Der Spuerhund', Config.Commands.Trail), 'success', 8000)
        else
            st.dog = rec
            dogBlip(ent, p.name or 'Hund')
            if p.kind ~= 'dog_call' then RM.Notify(('%s ist bei dir.'):format(p.name or 'Dein Hund'), 'success') end
        end
        command('follow', true)
        startLoops()
    end)
end)

RegisterNetEvent(RES .. ':gone', function(kind, id)
    if kind == 'dog' and st.dog and st.dog.id == id then
        st.dog = nil
        dropDogBlip()
    end
end)
RegisterNetEvent(RES .. ':k9Gone', function(netId)
    if st.k9 and st.k9.netId == netId then
        st.k9 = nil
        st.trail = nil
        RM.Notify('Der Spuerhund ist zurueck auf der Wache.', 'info')
    end
end)
RegisterNetEvent(RES .. ':revive', function(netId)
    local ent = entOf(netId)
    if not ent then return end
    CreateThread(function()
        if not requestControl(ent, 1500) then return end
        ReviveInjuredPed(ent)
        SetEntityHealth(ent, GetEntityMaxHealth(ent), 0)
        ClearPedTasksImmediately(ent)
        if st.dog and st.dog.netId == netId then
            st.dog.downSent = nil
            command('follow', true)
        end
    end)
end)
RegisterNetEvent(RES .. ':renamed', function(netId, name)
    local ent = entOf(netId)
    if ent then pcall(Citizen.InvokeNative, 0x4A48B6E03BABB4AC, ent, tostring(name)) end
    if st.dog and st.dog.netId == netId then st.dog.name = tostring(name) end
end)
RegisterNetEvent(RES .. ':trained', function(netId, unlocked)
    if st.dog and st.dog.netId == netId and type(unlocked) == 'table' then st.dog.unlocked = unlocked end
end)

---------------------------------------------------------------------------
-- Rufen, Heimschicken, Streicheln, Ausbilden
---------------------------------------------------------------------------
local function call()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':call')
        if not ok then return RM.Notify(reason(data), 'error') end
        if type(data) == 'table' and data.mode == 'call' then command('follow', true)
        else RM.Notify('Dein Hund kommt.', 'info') end
    end)
end
local function dismiss()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':dismiss')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify('Dein Hund laeuft nach Hause.', 'info')
    end)
end
local function pet(ent)
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':pet', NetworkGetNetworkIdFromEntity(ent))
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify('Der Hund wedelt mit dem Schwanz.', 'success')
    end)
end
local function train(ent)
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':train', 90000, NetworkGetNetworkIdFromEntity(ent))
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('%s hat dazugelernt (+%d): Gehorsam %d.'):format(data.name or 'Der Hund', data.gain or 0, data.obedience or 0), 'success')
        if st.dog and st.dog.netId == NetworkGetNetworkIdFromEntity(ent) then st.dog.unlocked = data.unlocked or st.dog.unlocked end
    end)
end

---------------------------------------------------------------------------
-- K9: Faehrte
---------------------------------------------------------------------------
local function k9Out()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':k9Info')
        if not ok then return RM.Notify(reason(data), 'error') end
        if data.mine then return RM.Notify(reason('k9_already_out'), 'error') end
        local pick
        for _, e in ipairs(data.entries or {}) do if (e.out or 0) < (e.maxOut or 1) then pick = e break end end
        if not pick then return RM.Notify(reason('pool_exhausted'), 'error') end
        local ok2, why = RM.TriggerCallback(RES .. ':k9Out', pick.job, pick.model)
        if not ok2 then RM.Notify(reason(why), 'error') end
    end)
end

local function showTrail(points, seconds, netId)
    st.trail = { points = points, ends = GetGameTimer() + seconds * 1000 }
    -- Hund laeuft die Wegpunkte ab
    CreateThread(function()
        local ent = entOf(netId)
        if not ent or not requestControl(ent, 800) then return end
        ClearPedTasks(ent)
        for _, p in ipairs(points) do
            if not st.trail or not DoesEntityExist(ent) then break end
            pcall(TaskFollowNavMeshToCoord, ent, p.x, p.y, p.z, 2.0, -1, 2.0, 0, 0.0)
            local t0 = GetGameTimer()
            while st.trail and DoesEntityExist(ent) and #(GetEntityCoords(ent) - vector3(p.x, p.y, p.z)) > 3.0 and GetGameTimer() - t0 < 20000 do
                Wait(250)
            end
        end
    end)
    -- Markierungen nur fuer den Hundefuehrer, nur waehrend der Anzeige
    CreateThread(function()
        while st.trail and GetGameTimer() < st.trail.ends do
            Wait(0) -- nur waehrend eine Faehrte angezeigt wird
            local pc = GetEntityCoords(PlayerPedId())
            for _, p in ipairs(st.trail.points) do
                local v = vector3(p.x, p.y, p.z)
                if #(v - pc) < 80.0 then
                    Citizen.InvokeNative(0x2A32FAA57B937173, 0x94FDAE17, p.x, p.y, p.z - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                        0.5, 0.5, 0.25, 170, 120, 60, 140, false, false, 2, false, 0, 0, false) -- DRAW_MARKER
                end
            end
        end
        st.trail = nil
        if st.k9 then command('follow', true) end
    end)
end

local function trail()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':trail')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('Der Hund hat Witterung aufgenommen (Spur etwa %d Minuten alt).'):format(math.max(1, math.floor((data.age or 60) / 60))), 'success', 8000)
        showTrail(type(data.points) == 'table' and data.points or {}, tonumber(data.seconds) or 90, data.netId)
    end)
end

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------
local CMD = Config.Commands
RegisterCommand(CMD.Call, call, false)
RegisterCommand(CMD.Dismiss, dismiss, false)
RegisterCommand(CMD.Follow, function() command('follow') end, false)
RegisterCommand(CMD.Sit, function() command('sit') end, false)
RegisterCommand(CMD.Stay, function() command('stay') end, false)
RegisterCommand(CMD.Guard, function() command('guard') end, false)
RegisterCommand(CMD.K9, k9Out, false)
RegisterCommand(CMD.K9Return, function()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':k9Return')
        if not ok then RM.Notify(reason(data), 'error') end
    end)
end, false)
RegisterCommand(CMD.Trail, trail, false)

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
local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = 'Abbrechen', group = group })
        while st.progress and GetGameTimer() < st.progress.ends + 2000 do
            Wait(0) -- nur waehrend einer laufenden Arbeit
            RM.Prompts.ShowGroup(group, st.progress.label or 'Ausbildung')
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
    st.progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Ausbildung') }
    RM.NUI.Send('progress', { seconds = seconds, label = st.progress.label })
    local name = Config.Scenarios[p.anim or '']
    if name then pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(name), -1, true, false, false, false) end
    if st.dog then command('sit', true) end
    progressLoop()
end)
RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
    if st.dog then command('follow', true) end
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
local function isMine(ent)
    local a = st.dog
    return a ~= nil and entOf(a.netId) == ent
end
local function isMyK9(ent) return st.k9 ~= nil and entOf(st.k9.netId) == ent end
local function isForeignDog(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) or not NetworkGetEntityIsNetworked(ent) then return false end
    return Entity(ent).state.rm_dog ~= nil and not isMine(ent)
end

local function setup()
    for id, k in pairs(Config.Kennels) do
        addBlip(k.coords, Config.Blips.kennel, k.label)
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_companions:' .. id, coords = k.coords, radius = 1.4,
                options = { { name = 'rm_companions:' .. id, label = 'Hundezwinger', icon = 'fa-solid fa-dog', distance = Config.InteractRadius + 0.5,
                    onSelect = function() openKennel(k.coords) end } },
            })
        else
            points[#points + 1] = RM.Points.Add({ coords = k.coords, radius = Config.InteractRadius, key = RM.Keys.E, label = 'Hundezwinger', title = k.label,
                onUse = function() openKennel(k.coords) end })
        end
    end
    if not useTarget() then return end
    pcall(function()
        local opts = {}
        local function add(name, label, icon, can, fn)
            opts[#opts + 1] = { name = 'rm_companions:' .. name, label = label, icon = icon, distance = Config.Care.ActionRadius,
                canInteract = function(entity) return can(entity) end, onSelect = function(data) fn(data.entity) end }
        end
        local function mineOrK9(e) return isMine(e) or isMyK9(e) end
        add('follow', 'Fuss', 'fa-solid fa-person-walking', mineOrK9, function() command('follow') end)
        add('sit', 'Sitz', 'fa-solid fa-chair', mineOrK9, function() command('sit') end)
        add('stay', 'Bleib', 'fa-solid fa-hand', mineOrK9, function() command('stay') end)
        add('guard', 'Wache', 'fa-solid fa-shield-dog', mineOrK9, function() command('guard') end)
        add('pet', 'Streicheln', 'fa-solid fa-heart', isMine, pet)
        add('train', 'Ausbilden', 'fa-solid fa-bone', function(e) return isMine(e) or isForeignDog(e) end, train)
        add('home', 'Heimschicken', 'fa-solid fa-house', isMine, function() dismiss() end)
        add('trail', 'Faehrte aufnehmen', 'fa-solid fa-paw', isMyK9, function() trail() end)
        exports.ox_target:addGlobalPed(opts)
    end)
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    setup()
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('cmp:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)
RegisterNUICallback('cmp:hide', function(_, cb)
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
    dropDogBlip()
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
        for _, n in ipairs({ 'follow', 'sit', 'stay', 'guard', 'pet', 'train', 'home', 'trail' }) do
            pcall(function() exports.ox_target:removeGlobalPed('rm_companions:' .. n) end)
        end
    end
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
