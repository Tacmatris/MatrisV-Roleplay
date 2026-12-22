--[[
    rm_church_legacy :: client/main.lua
    Pulte (Kirche/Notariat), Grabstellen (Interaktion), Grabsteine/Blumen nur in der Naehe (2-s-Schleife), Zustimmungs-Prompts,
    Befehl /todesfeststellung [ID] (Arzt). Der Server prueft alles.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local graves = {}       -- plot -> Daten (GlobalState)
local props = {}        -- plot -> { stone, flower }
local asking = false
local view = nil

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    no_capability = 'Dazu fehlt Euch das Recht (oder Ihr seid nicht im Dienst).', target_not_present = 'Die Person steht nicht bei Euch.',
    no_recorded_death = 'Es ist kein Todesfall dieser Person erfasst.', declined = 'Abgelehnt.', already_deceased = 'Bereits fuer verstorben erklaert.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local PlotById = {}
for _, cem in ipairs(Config.Cemeteries) do for _, p in ipairs(cem.plots) do PlotById[p.id] = p end end

---------------------------------------------------------------------------
-- Zustimmung
---------------------------------------------------------------------------
local function askPrompt(title, text, timeoutMs)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = 'Zustimmen', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = 'Ablehnen', group = group })
    RM.Notify(('%s - [G] Zustimmen / [X] Ablehnen'):format(text), 'info', timeoutMs)
    local deadline = GetGameTimer() + timeoutMs - 500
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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), Config.AskTimeoutMs)
end)

---------------------------------------------------------------------------
-- Oeffnen
---------------------------------------------------------------------------
local function open(cb, name, ...)
    if RM.NUI.IsOpen() then return end
    local args = table.pack(...)
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. cb, table.unpack(args, 1, args.n))
        if not ok then return RM.Notify(reason(data), 'error') end
        view = name
        RM.NUI.Open(name, data, true)
    end)
end

RegisterNUICallback('cl:close', function(_, cb)
    view = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterCommand(Config.Commands.Declare, function(_, args)
    local target = tonumber(args[1] or '')
    if not target then return RM.Notify('Nutzung: /' .. Config.Commands.Declare .. ' [Spieler-ID]', 'info') end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':xDeclare', target)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.Notify(data.label, 'success', 8000)
    end)
end, false)

---------------------------------------------------------------------------
-- Grabsteine, Blumen (nur in der Naehe)
---------------------------------------------------------------------------
local function spawnProp(model, coords, heading)
    local hash = RM.LoadModel(model, 5000)
    if not hash then return nil end
    local obj = CreateObject(hash, coords.x, coords.y, coords.z - 1.0, false, false, false)
    SetEntityHeading(obj, heading or 0.0)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
    SetModelAsNoLongerNeeded(hash)
    return obj
end

local function clearProps(plot)
    local p = props[plot]
    if not p then return end
    for _, e in pairs(p) do if DoesEntityExist(e) then DeleteEntity(e) end end
    props[plot] = nil
end

AddStateBagChangeHandler('rm_legacy_graves', 'global', function(_, _, value)
    graves = type(value) == 'table' and value or {}
    for plot, p in pairs(props) do
        local g = graves[plot]
        if not g then clearProps(plot) elseif (g.flowers and not p.flower) or (not g.flowers and p.flower) then clearProps(plot) end
    end
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    graves = GlobalState.rm_legacy_graves or {}
    while true do
        local me = GetEntityCoords(PlayerPedId())
        for plot, p in pairs(PlotById) do
            local near = #(me - p.coords) <= Config.Grave.DrawDistance
            if near and graves[plot] and not props[plot] then
                local set = { stone = spawnProp(Config.Grave.Prop, p.coords, p.heading) }
                if graves[plot].flowers then
                    local rad = math.rad(p.heading or 0.0)
                    set.flower = spawnProp(Config.Flowers.Prop, p.coords + vector3(-math.sin(rad) * 0.6, math.cos(rad) * 0.6, 0.0), p.heading)
                end
                props[plot] = set
            elseif props[plot] and (not near or not graves[plot]) then
                clearProps(plot)
            end
        end
        Wait(2000)
    end
end)

RegisterNetEvent(RES .. ':ceremony', function(plot, seconds)
    local p = PlotById[plot]
    if not p or #(GetEntityCoords(PlayerPedId()) - p.coords) > 30.0 then return end
    RM.Notify('Eine Beerdigung findet statt. Bitte haltet einen Moment inne.', 'info', math.min(30, tonumber(seconds) or 10) * 1000)
end)

---------------------------------------------------------------------------
-- Interaktionen
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, d in ipairs(Config.Desks) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'legacy_desk_' .. d.id, coords = d.coords, radius = Config.Radius, label = d.label,
            title = d.label, icon = 'fa-solid fa-book-bible', onUse = function() open('dView', 'desk', d.id) end }, Config.UseTarget)
        if d.blip then blips[#blips + 1] = RM.AddBlip(d.coords, Config.Blip.Desk, d.label) end
    end
    for _, cem in ipairs(Config.Cemeteries) do
        for _, p in ipairs(cem.plots) do
            handles[#handles + 1] = RM.Interact.Add({ id = 'legacy_plot_' .. p.id, coords = p.coords, radius = Config.Grave.Radius, label = 'Grabstelle',
                title = cem.label, icon = 'fa-solid fa-cross', onUse = function() open('gView', 'grave', p.id) end }, Config.UseTarget)
        end
    end
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and view and IsEntityDead(PlayerPedId()) then
            view = nil
            RM.NUI.Close()
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    for plot in pairs(props) do clearProps(plot) end
end)
