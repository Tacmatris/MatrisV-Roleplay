--[[
    rm_elections :: client/main.lua
    Wahllokale und Anschlagtafeln (Interaktion + Blip), Befehl /wahlen (Uebersicht). Der Server prueft alles.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local view = nil

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    not_at_station = 'Ihr seid nicht im Wahllokal.', not_at_board = 'Ihr steht nicht an der Anschlagtafel.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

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

RegisterNUICallback('el:close', function(_, cb)
    view = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterCommand(Config.Commands.Overview, function() open('eOverview', 'overview') end, false)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for key, o in pairs(Config.Offices) do
        for _, s in ipairs(o.stations or {}) do
            handles[#handles + 1] = RM.Interact.Add({ id = 'election_station_' .. s.id, coords = s.coords, radius = Config.Radius, label = 'Wahllokal',
                title = s.label, icon = 'fa-solid fa-box-archive', onUse = function() open('eView', 'station', s.id) end }, Config.UseTarget)
            if Config.Blip.ShowStations then blips[#blips + 1] = RM.AddBlip(s.coords, Config.Blip.Station, s.label) end
        end
        for _, b in ipairs(o.boards or {}) do
            handles[#handles + 1] = RM.Interact.Add({ id = 'election_board_' .. b.id, coords = b.coords, radius = Config.Radius, label = 'Wahlplakate',
                title = b.label, icon = 'fa-solid fa-scroll', onUse = function() open('eBoard', 'board', b.id) end }, Config.UseTarget)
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
end)
