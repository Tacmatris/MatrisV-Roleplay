--[[
    rm_hunting_tanning :: client/main.lua
    Haeuten (ox_target auf Tiermodellen oder Prompt am toten Tier), eigene Fallen als lokale Props (nur der Besitzer sieht sie),
    Gerberei/Haendler-Punkte, NUI, Fortschritt mit [X] Abbrechen, Wildhut-Markierungen. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local handles, blips, trapProps, trapPoints, wardenBlips = {}, {}, {}, {}, {}
local st = { progress = nil, traps = {} }
local threads = {}
local Models = {}

local REASONS = {
    not_ready = 'Die Jagd ist gleich bereit.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    no_animal = 'Hier liegt kein Tier.', not_huntable = 'Das laesst sich nicht verwerten.', not_dead = 'Das Tier lebt noch.', too_far = 'Zu weit weg.',
    already_skinned = 'Schon gehaeutet.', no_knife = 'Du brauchst ein Messer.', cannot_carry = 'Du kannst nicht mehr tragen.', moved = 'Abgebrochen: du hast dich bewegt.',
    cancelled = 'Abgebrochen.', busy = 'Du arbeitest schon.', not_networked = 'Das Tier ist nicht greifbar - kurz warten.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView(tab)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        RM.NUI.Open('hunt', data, true)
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

RegisterNUICallback('ht:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Haeuten
---------------------------------------------------------------------------
local skinning = false
local function skin(ent)
    if skinning or not ent or ent == 0 or not DoesEntityExist(ent) then return end
    if not NetworkGetEntityIsNetworked(ent) then return RM.Notify(reason('not_networked'), 'error') end
    skinning = true
    CreateThread(function()
        local ok, res = RM.TriggerCallback(RES .. ':skin', NetworkGetNetworkIdFromEntity(ent))
        skinning = false
        if not ok then return RM.Notify(reason(res), 'error') end
        local tierLabel = ({ poor = 'mangelhaft', good = 'gut', perfect = 'perfekt', legendary = 'legendaer' })[res.tier] or ''
        RM.Notify(('%s gehaeutet (%s): %s'):format(res.label, tierLabel, table.concat(res.items or {}, ', ')), res.legal and 'success' or 'warning', 8000)
    end)
end

local function closestCarcass(maxDist)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local best, bestD
    local ok, pool = pcall(GetGamePool, 'CPed')
    if not ok or type(pool) ~= 'table' then return nil end
    for _, e in ipairs(pool) do
        if e ~= ped and not IsPedHuman(e) and Models[GetEntityModel(e) % 0x100000000] and IsEntityDead(e) then
            local d = #(GetEntityCoords(e) - pc)
            if d <= maxDist and (not bestD or d < bestD) then best, bestD = e, d end
        end
    end
    return best
end

local function promptLoop()
    -- Grobe Suche alle 1,2 s; Prompt-Schleife mit Wait(0) nur, solange ein totes Tier in Reichweite liegt
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local p = RM.Prompts.Create({ key = RM.Keys.E, label = 'Haeuten', group = group })
        while true do
            local ent = (not IsPedOnMount(PlayerPedId()) and not IsPedInAnyVehicle(PlayerPedId(), false)) and closestCarcass(Config.SkinRadius) or nil
            if ent then
                local untilT = GetGameTimer() + 1200
                while GetGameTimer() < untilT and DoesEntityExist(ent) do
                    Wait(0)
                    if not RM.NUI.IsOpen() and not st.progress and not skinning then
                        RM.Prompts.ShowGroup(group, 'Erlegtes Tier')
                        if RM.Prompts.Completed(p) then skin(ent) break end
                    end
                end
            else
                Wait(1200)
            end
        end
    end)
end

RegisterCommand(Config.Commands.Skin, function()
    local ent = closestCarcass(Config.SkinRadius)
    if not ent then return RM.Notify(reason('no_animal'), 'error') end
    skin(ent)
end, false)

---------------------------------------------------------------------------
-- Eigene Fallen (lokale Props, nicht vernetzt)
---------------------------------------------------------------------------
local function clearTraps()
    for id, obj in pairs(trapProps) do
        if DoesEntityExist(obj) then DeleteObject(obj) end
        trapProps[id] = nil
    end
    for _, h in pairs(trapPoints) do RM.Interact.Remove(h) end
    trapPoints = {}
end

local function loadModel(hash)
    if not IsModelValid(hash) then return false end
    RequestModel(hash)
    local t = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
    return HasModelLoaded(hash)
end

local function refreshTraps()
    local ok, list = RM.TriggerCallback(RES .. ':traps')
    if not ok or type(list) ~= 'table' then return end
    clearTraps()
    st.traps = list
    for _, t in ipairs(list) do
        local c = vector3(t.x, t.y, t.z)
        trapPoints[t.id] = RM.Interact.Add({ id = 'hunt_trap_' .. t.id, coords = c, radius = Config.Traps.Radius, label = t.label,
            title = 'Deine Falle', icon = 'fa-solid fa-paw', onUse = function() openView('traps') end }, Config.UseTarget)
    end
end

CreateThread(function()
    while true do
        local pc = GetEntityCoords(PlayerPedId())
        for _, t in ipairs(st.traps) do
            local c = vector3(t.x, t.y, t.z)
            local near = #(pc - c) <= Config.Traps.DrawDistance
            local obj = trapProps[t.id]
            if near and not obj and t.prop then
                local hash = GetHashKey(t.prop)
                if loadModel(hash) then
                    obj = CreateObject(hash, c.x, c.y, c.z, false, false, false)
                    SetEntityHeading(obj, t.heading or 0.0)
                    PlaceObjectOnGroundProperly(obj)
                    FreezeEntityPosition(obj, true)
                    SetModelAsNoLongerNeeded(hash)
                    trapProps[t.id] = obj
                end
            elseif not near and obj then
                if DoesEntityExist(obj) then DeleteObject(obj) end
                trapProps[t.id] = nil
            end
        end
        Wait(2500)
    end
end)

RegisterNUICallback('ht:place', function(data, cb)
    data = type(data) == 'table' and data or {}
    CreateThread(function()
        local ped = PlayerPedId()
        local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.0, 0.0)
        local okG, gz = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 1.0, false)
        if okG and gz and gz ~= 0.0 then pos = vector3(pos.x, pos.y, gz) end
        local ok, res, extra = RM.TriggerCallback(RES .. ':placeTrap', data.kind, { x = pos.x, y = pos.y, z = pos.z }, GetEntityHeading(ped), data.bait)
        if ok then refreshTraps() end
        cb({ ok = ok, data = res, extra = extra })
    end)
end)

RegisterNUICallback('ht:trap', function(data, cb)
    data = type(data) == 'table' and data or {}
    CreateThread(function()
        local name = data.action == 'pickup' and 'pickupTrap' or 'checkTrap'
        local ok, res, extra = RM.TriggerCallback(RES .. ':' .. name, data.id, data.bait)
        if ok then refreshTraps() end
        cb({ ok = ok, data = res, extra = extra })
    end)
end)

RegisterNUICallback('ht:traps', function(_, cb)
    CreateThread(function()
        refreshTraps()
        cb({ ok = true, data = st.traps })
    end)
end)

---------------------------------------------------------------------------
-- Wildhut: fremde Fallen in der Naehe zeitweise markieren
---------------------------------------------------------------------------
local function clearWardenBlips()
    for _, b in ipairs(wardenBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    wardenBlips = {}
end

RegisterNUICallback('ht:wardenTraps', function(_, cb)
    CreateThread(function()
        local ok, list = RM.TriggerCallback(RES .. ':wardenTraps')
        clearWardenBlips()
        if ok and type(list) == 'table' then
            for _, t in ipairs(list) do wardenBlips[#wardenBlips + 1] = RM.AddBlip(vector3(t.x, t.y, t.z), 'blip_ambient_hunter', 'Fremde Falle') end
            SetTimeout(180000, clearWardenBlips)
        end
        cb({ ok = ok, data = list })
    end)
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    local all = {}
    for _, a in pairs(Config.Animals) do
        for _, m in ipairs(a.models) do
            Models[GetHashKey(m) % 0x100000000] = true
            all[#all + 1] = m
        end
    end
    if RM.Interact.UseTarget(Config.UseTarget) then
        exports.ox_target:addModel(all, { {
            name = 'rm_hunt_skin', label = 'Haeuten', icon = 'fa-solid fa-paw', distance = Config.SkinRadius,
            canInteract = function(entity) return IsEntityDead(entity) and not skinning end,
            onSelect = function(d) skin(d.entity) end,
        } })
    else
        promptLoop()
    end
    for _, s in ipairs(Config.Tannery.Stations) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'hunt_tan_' .. s.id, coords = s.coords, radius = Config.Tannery.Radius, label = 'Gerberei',
            title = s.label, icon = 'fa-solid fa-scroll', onUse = function() openView('tannery') end }, Config.UseTarget)
        if s.blip then blips[#blips + 1] = RM.AddBlip(s.coords, Config.Blips.Tannery, s.label) end
    end
    for _, t in ipairs(Config.Traders) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'hunt_trade_' .. t.id, coords = t.coords, radius = Config.Trade.Radius, label = 'Handeln',
            title = t.label, icon = 'fa-solid fa-coins', onUse = function() openView('trade') end }, Config.UseTarget)
        if t.blip then blips[#blips + 1] = RM.AddBlip(t.coords, Config.Blips.Trader, t.label) end
    end
    local f = Config.Fence
    handles[#handles + 1] = RM.Interact.Add({ id = 'hunt_fence', coords = f.coords, radius = Config.Trade.Radius, label = 'Leise fragen',
        title = f.label, icon = 'fa-solid fa-mask', onUse = function() openView('trade') end }, Config.UseTarget)
    if f.blip then blips[#blips + 1] = RM.AddBlip(f.coords, Config.Blips.Trader, f.label) end
    refreshTraps()
end)

RegisterCommand(Config.Commands.Traps, function() openView('traps') end, false)
RegisterCommand(Config.Commands.Inspect, function() openView('warden') end, false)

RegisterNUICallback('ht:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    clearTraps()
    clearWardenBlips()
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    if RM.Interact.UseTarget(Config.UseTarget) then
        local all = {}
        for _, a in pairs(Config.Animals) do for _, m in ipairs(a.models) do all[#all + 1] = m end end
        pcall(function() exports.ox_target:removeModel(all, 'rm_hunt_skin') end)
    end
end)
