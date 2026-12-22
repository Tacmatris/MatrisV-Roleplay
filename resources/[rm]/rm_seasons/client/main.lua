--[[
    rm_seasons :: client/main.lua
    Depots des Stadtbedarfs (ox_target oder Prompt), /almanach, NUI. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}

local REASONS = {
    not_ready = 'Der Almanach ist gleich da.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    lock_timeout = 'Gerade beschaeftigt - bitte erneut.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openAlmanac()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':almanac')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('almanac', data, true)
    end)
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    if not Config.Demand.Enabled then return end
    for _, d in ipairs(Config.Demand.Depots) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'depot_' .. d.id, coords = d.coords, radius = Config.Demand.Radius, label = 'Stadtbedarf',
            title = d.label, icon = 'fa-solid fa-boxes-stacked', onUse = openAlmanac }, Config.UseTarget)
        if d.blip then blips[#blips + 1] = RM.AddBlip(d.coords, Config.BlipSprite, d.label) end
    end
end)

RegisterCommand(Config.Commands.Almanac, openAlmanac, false)

RegisterNUICallback('se:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

-- Ereignisse/Kalender geaendert (State-Sync nur bei Aenderung): offene Ansicht auffrischen.
-- Den Text der Meldung schickt der Server selbst per Notify.
for _, bag in ipairs({ 'rm_season_events', 'rm_calendar' }) do
    AddStateBagChangeHandler(bag, 'global', function()
        if RM.NUI.IsOpen() then RM.NUI.Send('refresh', {}) end
    end)
end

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
end)
