--[[
    rm_wrangler :: client/main.lua
    Koppel-Punkte und Blips, Wildpferde erzeugen (im Auftrag des Servers), Halfter anlegen (ox_target oder /halfter),
    Fuehren am Halfter, Abliefern, Fortschritt mit [X] Abbrechen, NUI. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { anchor = nil, progress = nil, lead = nil, leadBlip = nil }
local threads = {}

local REASONS = {
    not_wild = 'Kein Wildpferd in Reichweite.', too_far = 'Zu weit entfernt.', no_capability = 'Dazu bist du nicht befugt (Job/Dienst/Tagesquote).',
    capture_cooldown = 'Lass dem Tier einen Moment.', already_leading = 'Du fuehrst schon ein Pferd.', no_lasso = 'Du brauchst ein Lasso.',
    no_halter = 'Du brauchst ein Halfter.', busy = 'Gerade beschaeftigt.', spooked = 'Das Tier ist noch scheu.', skill_failed = 'Das Pferd hat sich losgerissen!',
    not_leading = 'Du fuehrst kein Pferd.', not_at_corral = 'Nur an einer Koppel.', horse_gone = 'Das Pferd ist weg.', horse_too_far = 'Das Pferd muss mit in die Koppel.',
    corral_full = 'Die Koppel ist voll.', not_member = 'Nur fuer die Wildpferde-Faenger.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.',
    rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Die Koppel oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.',
    jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.', db_error = 'Datenbankfehler.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function isWild(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) or GetEntityType(ent) ~= 1 or not NetworkGetEntityIsNetworked(ent) then return false end
    return Entity(ent).state.rm_wild ~= nil and not IsEntityDead(ent)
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

---------------------------------------------------------------------------
-- Blips, NUI
---------------------------------------------------------------------------
local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, type(sprite) == 'number' and sprite or joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
end

local function openCorral(anchor)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback(RES .. ':open')
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open('corral', data, true)
end

---------------------------------------------------------------------------
-- Wildpferd erzeugen (Server-Auftrag; der Server prueft die Meldung)
---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':spawnWild', function(p)
    if type(p) ~= 'table' or type(p.token) ~= 'string' or type(p.model) ~= 'string' then return end
    CreateThread(function()
        local hash = RM.LoadModel(p.model, 8000)
        if not hash then return RM.TriggerCallback(RES .. ':wildSpawned', p.token, 0) end
        local x, y, z = tonumber(p.x) or 0.0, tonumber(p.y) or 0.0, tonumber(p.z) or 0.0
        pcall(RequestCollisionAtCoord, x, y, z)
        local found, gz = false, z
        for _ = 1, 10 do
            found, gz = GetGroundZFor_3dCoord(x, y, z + 150.0, false)
            if found then break end
            Wait(100)
        end
        if not found then gz = z end
        local ent = CreatePed(hash, x, y, gz + 0.5, tonumber(p.heading) or 0.0, true, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        local waited = 0
        while (not ent or ent == 0 or not NetworkGetEntityIsNetworked(ent)) and waited < 3000 do
            Wait(50)
            waited = waited + 50
            if ent and ent ~= 0 and not NetworkGetEntityIsNetworked(ent) then NetworkRegisterEntityAsNetworked(ent) end
        end
        if not ent or ent == 0 then return RM.TriggerCallback(RES .. ':wildSpawned', p.token, 0) end
        pcall(Citizen.InvokeNative, 0x283978A15512B2FE, ent, true) -- _SET_RANDOM_OUTFIT_VARIATION
        PlaceEntityOnGroundProperly(ent)
        SetEntityAsMissionEntity(ent, true, true)
        pcall(TaskWanderInArea, ent, tonumber(p.cx) or x, tonumber(p.cy) or y, tonumber(p.cz) or z, (tonumber(p.radius) or 100.0) * 0.8, 10.0, 6.0, 1)
        local netId = NetworkGetNetworkIdFromEntity(ent)
        SetNetworkIdExistsOnAllMachines(netId, true)
        local ok = RM.TriggerCallback(RES .. ':wildSpawned', p.token, netId)
        if not ok and DoesEntityExist(ent) then DeleteEntity(ent) end
    end)
end)

---------------------------------------------------------------------------
-- Einfangen
---------------------------------------------------------------------------
local function capture(ent)
    if not isWild(ent) then return RM.Notify(reason('not_wild'), 'error') end
    if st.lead then return RM.Notify(reason('already_leading'), 'error') end
    local netId = NetworkGetNetworkIdFromEntity(ent)
    CreateThread(function()
        -- Geschicklichkeitstest laeuft im Job-Creator (bis ~20 s)
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':capture', 45000, netId)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(('Halfter sitzt: %s (%s). Bring es in %d Minuten zu einer Koppel.'):format(data.label or 'Wildpferd', data.tier or '', data.minutes or 15), 'success', 8000)
    end)
end

local function closestWild(maxDist)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local best, bestD
    local ok, pool = pcall(GetGamePool, 'CPed')
    if ok and type(pool) == 'table' then
        for _, e in ipairs(pool) do
            if isWild(e) then
                local d = #(GetEntityCoords(e) - pc)
                if d <= maxDist and (not bestD or d < bestD) then best, bestD = e, d end
            end
        end
    end
    return best
end

RegisterNetEvent(RES .. ':spooked', function(netId)
    local ent = NetworkDoesNetworkIdExist(netId) and NetToPed(netId) or 0
    if ent == 0 or not DoesEntityExist(ent) then return end
    if requestControl(ent, 500) then pcall(TaskSmartFleePed, ent, PlayerPedId(), 150.0, 15000, 0, 3.0, 0) end
end)

---------------------------------------------------------------------------
-- Fuehren am Halfter
---------------------------------------------------------------------------
local function dropLeadBlip()
    if st.leadBlip and DoesBlipExist(st.leadBlip) then RemoveBlip(st.leadBlip) end
    st.leadBlip = nil
end

local function leadLoop()
    if threads.lead then return end
    threads.lead = true
    CreateThread(function()
        local lastTask, warned = 0, {}
        while st.lead do
            Wait(1000)
            local l = st.lead
            if not l then break end
            local ent = NetworkDoesNetworkIdExist(l.netId) and NetToPed(l.netId) or 0
            if ent ~= 0 and DoesEntityExist(ent) then
                if not st.leadBlip then
                    local ok, h = pcall(Citizen.InvokeNative, 0x23F74C2FDA6E7C61, Config.Blips.led, ent, Citizen.ResultAsInteger()) -- BLIP_ADD_FOR_ENTITY
                    if ok and h and h ~= 0 then
                        pcall(Citizen.InvokeNative, 0x9CB1A1623062F402, h, l.label or 'Wildpferd')
                        st.leadBlip = h
                    end
                end
                if GetGameTimer() - lastTask > 5000 and requestControl(ent, 300) then
                    lastTask = GetGameTimer()
                    SetBlockingOfNonTemporaryEvents(ent, true)
                    pcall(TaskFollowToOffsetOfEntity, ent, PlayerPedId(), 0.0, -2.5, 0.0, 2.0, -1, 1.5, true, false, false, false, false, false)
                end
            end
            local left = math.floor((l.ends - GetGameTimer()) / 1000)
            for _, mark in ipairs({ 300, 60 }) do
                if left <= mark and not warned[mark] then
                    warned[mark] = true
                    RM.Notify(('Noch %d Minute(n), dann reisst sich das Pferd los.'):format(math.max(1, math.floor(mark / 60))), 'warning')
                end
            end
        end
        dropLeadBlip()
        threads.lead = nil
    end)
end

RegisterNetEvent(RES .. ':lead', function(p)
    if type(p) ~= 'table' then return end
    st.lead = { netId = tonumber(p.netId) or 0, id = p.id, label = tostring(p.label or 'Wildpferd'), ends = GetGameTimer() + (tonumber(p.seconds) or 900) * 1000 }
    -- Naechste Koppel nennen
    local pc = GetEntityCoords(PlayerPedId())
    local best, bestD
    for _, c in ipairs(type(p.corrals) == 'table' and p.corrals or {}) do
        local d = #(vector3(tonumber(c.x) or 0.0, tonumber(c.y) or 0.0, tonumber(c.z) or 0.0) - pc)
        if not bestD or d < bestD then best, bestD = c, d end
    end
    if best then RM.Notify(('Naechste Koppel: %s (%d m).'):format(tostring(best.label), math.floor(bestD)), 'info', 8000) end
    leadLoop()
end)

local END_TEXT = { delivered = 'Abgeliefert - das Pferd steht auf der Koppel.', let_go = 'Du hast das Pferd laufen lassen.' }
RegisterNetEvent(RES .. ':leadEnd', function(netId, why)
    if st.lead and st.lead.netId == netId then st.lead = nil end
    dropLeadBlip()
    if END_TEXT[why] then RM.Notify(END_TEXT[why], why == 'delivered' and 'success' or 'info') end
end)

local function deliver()
    if not st.lead then return RM.Notify(reason('not_leading'), 'error') end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':deliver')
        if not ok then RM.Notify(reason(data), 'error') end
    end)
end

RegisterCommand(Config.Commands.Halter, function() capture(closestWild(Config.Capture.Radius)) end, false)
RegisterCommand(Config.Commands.Deliver, function() deliver() end, false)
RegisterCommand(Config.Commands.LetGo, function()
    if not st.lead then return RM.Notify(reason('not_leading'), 'error') end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':letGo')
        if not ok then RM.Notify(reason(data), 'error') end
    end)
end, false)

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
    for id, c in pairs(Config.Corrals) do
        addBlip(c.coords, Config.Blips.corral, c.label)
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_wrangler:' .. id, coords = c.coords, radius = 1.6,
                options = {
                    { name = 'rm_wrangler:open:' .. id, label = 'Koppel', icon = 'fa-solid fa-horse', distance = Config.InteractRadius + 0.5,
                        onSelect = function() openCorral(c.coords) end },
                    { name = 'rm_wrangler:deliver:' .. id, label = 'Pferd abliefern', icon = 'fa-solid fa-flag-checkered', distance = Config.InteractRadius + 0.5,
                        canInteract = function() return st.lead ~= nil end, onSelect = function() deliver() end },
                },
            })
        else
            points[#points + 1] = RM.Points.Add({ coords = c.coords, radius = Config.InteractRadius, key = RM.Keys.E, label = 'Koppel / Abliefern', title = c.label,
                onUse = function() if st.lead then deliver() else openCorral(c.coords) end end })
        end
    end
    if Config.Blips.herds then
        for _, z in pairs(Config.Herds) do addBlip(z.center, Config.Blips.herds, z.label) end
    end
    if useTarget() then
        pcall(function()
            exports.ox_target:addGlobalPed({ {
                name = 'rm_wrangler:halter', label = 'Halfter anlegen', icon = 'fa-solid fa-horse-head', distance = Config.Capture.Radius,
                canInteract = function(entity) return st.lead == nil and isWild(entity) end,
                onSelect = function(data) capture(data.entity) end,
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
RegisterNUICallback('wr:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)
RegisterNUICallback('wr:hide', function(_, cb)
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
    dropLeadBlip()
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
        pcall(function() exports.ox_target:removeGlobalPed('rm_wrangler:halter') end)
    end
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
