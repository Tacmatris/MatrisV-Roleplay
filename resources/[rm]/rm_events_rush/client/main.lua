--[[
    rm_events_rush :: client/main.lua
    Baut aus GlobalState.rm_rush Blips (Gebiet, Claims) und Interaktionen (Arbeitsstellen, Uebersicht) auf - nur bei Aenderung.
    Probieraemter: feste Interaktionen. Fortschritt mit [X] = Abbrechen. Der Server prueft alles.
]]

local RES = GetCurrentResourceName()
local built = { handles = {}, blips = {} }
local fixed = { handles = {}, blips = {} }
local st = { progress = nil }
local threads = {}

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', busy = 'Ihr seid beschaeftigt.',
    rush_over = 'Das Vorkommen ist vorbei.', not_in_rush = 'Ihr seid nicht im Gebiet.', not_at_spot = 'Hier ist keine Arbeitsstelle.', no_license = 'Ohne Schuerfschein geht es nicht.',
    no_tool = 'Euch fehlt das Werkzeug.', foreign_claim = 'Das ist ein fremder Claim.', spot_cooldown = 'Diese Stelle gibt gerade nichts her - versucht eine andere.',
    node_empty = 'Die Ader ist vorerst leer.', daily_limit = 'Fuer heute habt Ihr genug geschuerft.', inventory_full = 'Ihr koennt nichts mehr tragen.',
    moved = 'Abgebrochen: bewegt.', cancelled = 'Abgebrochen.', dead = 'Abgebrochen.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

---------------------------------------------------------------------------
-- Fortschritt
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
                local left = math.max(0, math.ceil((st.progress.ends - GetGameTimer()) / 1000))
                RM.Prompts.ShowGroup(group, ('%s (%d s)'):format(st.progress.label, left))
                if RM.Prompts.Completed(cancel) then
                    RM.TriggerCallback(RES .. ':rCancel')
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
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function()
    st.progress = nil
    ClearPedTasks(PlayerPedId())
end)

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------
local function work(id, spot)
    if st.progress then return end
    CreateThread(function()
        local ok, res = RM.TriggerCallback(RES .. ':rWork', id, spot)
        if not ok then return RM.Notify(reason(res), 'error') end
        RM.Notify(res.label .. (res.wear and ' Das Werkzeug ist dabei zerbrochen.' or ''), res.found and 'success' or 'info', 5000)
    end)
end

local function openRush(id)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':rView', id)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('rush', data, true)
    end)
end

local function openAssay(id)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':aView', id)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('assay', data, true)
    end)
end

---------------------------------------------------------------------------
-- Aufbau aus dem GlobalState
---------------------------------------------------------------------------
local function clear(set)
    for _, h in ipairs(set.handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(set.blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    set.handles, set.blips = {}, {}
end

local function radiusBlip(center, radius)
    local ok, b = pcall(Citizen.InvokeNative, 0x45F13B7E0A15C880, -1282792512, center.x, center.y, center.z, radius + 0.0) -- BLIP_ADD_FOR_RADIUS
    if ok and b and b ~= 0 then return b end
    return nil
end

local WORK = { pan = 'Gold waschen', sieve = 'Sieben', mine = 'Erz abbauen' }

local function build(state)
    clear(built)
    if type(state) ~= 'table' then return end
    for _, ev in ipairs(state.list or {}) do
        local center = vector3(ev.center.x, ev.center.y, ev.center.z)
        built.blips[#built.blips + 1] = RM.AddBlip(center, ev.blip or Config.Blip.Center, ('%s: %s'):format(ev.label, ev.siteLabel))
        local rb = radiusBlip(center, ev.radius)
        if rb then built.blips[#built.blips + 1] = rb end
        built.handles[#built.handles + 1] = RM.Interact.Add({ id = ('rush_%d_center'):format(ev.id), coords = center, radius = Config.Radius + 1.0,
            label = 'Vorkommen & Claim', title = ev.label, icon = 'fa-solid fa-map-location-dot', onUse = function() openRush(ev.id) end }, Config.UseTarget)
        for i, p in ipairs(ev.spots or {}) do
            built.handles[#built.handles + 1] = RM.Interact.Add({ id = ('rush_%d_spot_%d'):format(ev.id, i), coords = vector3(p.x, p.y, p.z), radius = Config.Work.SpotRadius - 0.5,
                label = WORK[ev.method] or 'Arbeiten', title = ev.label, icon = 'fa-solid fa-gem', onUse = function() work(ev.id, i) end }, Config.UseTarget)
        end
        for i, c in ipairs(ev.claims or {}) do
            if i > 24 then break end
            local b = radiusBlip(vector3(c.x, c.y, c.z), c.r or Config.Claims.Radius)
            if b then built.blips[#built.blips + 1] = b end
        end
    end
end

AddStateBagChangeHandler('rm_rush', 'global', function(_, _, value) build(value) end)

RegisterCommand('claim', function()
    local state = GlobalState.rm_rush
    local pos = GetEntityCoords(PlayerPedId())
    for _, ev in ipairs(state and state.list or {}) do
        if #(pos - vector3(ev.center.x, ev.center.y, ev.center.z)) <= ev.radius then return openRush(ev.id) end
    end
    RM.Notify('Hier ist kein Vorkommen.', 'error')
end, false)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('ru:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, o in ipairs(Config.Assay.Offices) do
        fixed.handles[#fixed.handles + 1] = RM.Interact.Add({ id = 'assay_' .. o.id, coords = o.coords, radius = Config.Radius, label = 'Probieramt',
            title = o.label, icon = 'fa-solid fa-scale-balanced', onUse = function() openAssay(o.id) end }, Config.UseTarget)
        if o.blip then fixed.blips[#fixed.blips + 1] = RM.AddBlip(o.coords, Config.Blip.Assay, o.label) end
    end
    build(GlobalState.rm_rush)
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    clear(built)
    clear(fixed)
end)
