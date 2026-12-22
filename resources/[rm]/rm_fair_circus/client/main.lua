--[[
    rm_fair_circus :: client/main.lua
    Baut am aktuellen Ort (GlobalState.rm_fair) Buden-Interaktionen, Blip und lokale Aufbauten auf; beim Weiterzug alles neu.
    Aufbauten nur in der Naehe, nicht vernetzt. Der Client entscheidet nichts: Spiele werden vom Server nachgerechnet.
]]

local RES = GetCurrentResourceName()
local cur = { stay = nil, site = nil, handles = {}, blip = nil, props = {}, spawned = false }

local REASONS = { not_ready = 'Der Jahrmarkt baut noch auf.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    too_far = 'Ihr seid nicht auf dem Festplatz.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function pointAt(s, offset)
    return vector3(FairLogic.PointAt(vector3(s.x, s.y, s.z), s.heading, offset))
end

local function open(point)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':fView')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.focus = point
        RM.NUI.Open('fair', data, true)
    end)
end

---------------------------------------------------------------------------
-- Aufbauten (lokal)
---------------------------------------------------------------------------
local function clearProps()
    for _, o in ipairs(cur.props) do if DoesEntityExist(o) then DeleteObject(o) end end
    cur.props = {}
    cur.spawned = false
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash, false)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(50) end
    return HasModelLoaded(hash)
end

local function spawnProps(s)
    for _, p in ipairs(Config.Props.List) do
        local hash = joaat(p.model)
        if loadModel(hash) then
            local pos = pointAt(s, p.offset)
            local obj = CreateObject(hash, pos.x, pos.y, pos.z, false, false, false, false, false)
            if obj and obj ~= 0 then
                SetEntityHeading(obj, (s.heading + p.heading) % 360.0)
                if p.offset.z == 0.0 then PlaceObjectOnGroundProperly(obj, false) end
                FreezeEntityPosition(obj, true)
                cur.props[#cur.props + 1] = obj
            end
            SetModelAsNoLongerNeeded(hash)
        elseif Config.Debug then
            print(('[rm_fair_circus] Modell nicht vorhanden: %s'):format(p.model))
        end
    end
    cur.spawned = true
end

CreateThread(function()
    while true do
        Wait(2000)
        local s = cur.site
        if s then
            local d = #(GetEntityCoords(PlayerPedId()) - vector3(s.x, s.y, s.z))
            if d <= Config.Props.Radius and not cur.spawned then spawnProps(s)
            elseif d > Config.Props.Radius + 20.0 and cur.spawned then clearProps() end
        end
    end
end)

---------------------------------------------------------------------------
-- Aufbau je Ort
---------------------------------------------------------------------------
local function teardown()
    for _, h in ipairs(cur.handles) do RM.Interact.Remove(h) end
    cur.handles = {}
    if cur.blip and DoesBlipExist(cur.blip) then RemoveBlip(cur.blip) end
    cur.blip = nil
    clearProps()
end

local function build(s)
    teardown()
    cur.site, cur.stay = s, s and s.stay or nil
    if not s then return end
    for name, p in pairs(Config.Points) do
        cur.handles[#cur.handles + 1] = RM.Interact.Add({ id = ('fair_%s_%d'):format(name, s.stay), coords = pointAt(s, p.offset),
            radius = name == 'ring' and 4.0 or Config.Radius, label = p.label, title = 'Wanderjahrmarkt', icon = p.icon,
            onUse = function() open(name) end }, Config.UseTarget)
    end
    cur.blip = RM.AddBlip(vector3(s.x, s.y, s.z), Config.Blip.Sprite, 'Wanderjahrmarkt: ' .. tostring(s.label))
end

local function sync(value)
    local s = type(value) == 'table' and value or nil
    if (s and s.stay) ~= cur.stay then build(s)
    elseif s then cur.site = s end
end

AddStateBagChangeHandler('rm_fair', 'global', function(_, _, value)
    CreateThread(function() sync(value) end)
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    sync(GlobalState.rm_fair)
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('fc:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() then
            local s = cur.site
            if IsEntityDead(PlayerPedId()) or (s and #(GetEntityCoords(PlayerPedId()) - vector3(s.x, s.y, s.z)) > Config.SiteRadius + 15.0) then RM.NUI.Close() end
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    teardown()
end)
