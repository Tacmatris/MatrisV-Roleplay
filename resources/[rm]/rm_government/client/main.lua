--[[
    rm_government :: client/main.lua
    Amtsstuben (ox_target oder RM.Points-Prompt), Blips, NUI-Steuerung, Zustimmung (Steuereintreiber), Amtsblatt-Befehl.
    Der Client entscheidet nichts: Rechte, Zustaendigkeit und Betraege prueft der Server.
]]

local blips, points, zones = {}, {}, {}
local currentOffice

local REASONS = {
    not_at_office = 'Nur in einer Amtsstube.', not_ready = 'Die Verwaltung oeffnet gleich.', rate_limited = 'Bitte kurz warten.',
    timeout = 'Keine Antwort vom Amt.',
}
local function reason(code) return REASONS[code] or ('Amt: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function nearestOffice(extra)
    local pc = GetEntityCoords(PlayerPedId())
    for id, o in pairs(Config.Offices) do
        if #(pc - o.coords) <= Config.OfficeRadius + (extra or 0) then return id, o end
    end
    return nil
end

local function openOffice()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_government:open')
    if not ok then return RM.Notify(reason(data), 'error') end
    currentOffice = data.office and data.office.id or nearestOffice(1.0)
    RM.NUI.Open('office', data, true)
end

local function openGazette()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_government:gazette', false)
    if not ok then return RM.Notify(reason(data), 'error') end
    currentOffice = nil
    RM.NUI.Open('gazette', data, true)
end

RegisterCommand(Config.Commands.Gazette, openGazette, false)

---------------------------------------------------------------------------
-- Zustimmung (Steuereintreiber)
---------------------------------------------------------------------------
local asking = false
RM.OnServerRequest('rm_government:ask', function(req)
    req = type(req) == 'table' and req or {}
    if asking then return false end
    asking = true
    local title = tostring(req.title or 'Amt')
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = 'Bezahlen', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = 'Ablehnen', group = group })
    RM.Notify(('%s - [G] Bezahlen / [X] Ablehnen'):format(tostring(req.text or '')), 'info', Config.ConsentTimeoutMs)
    local deadline = GetGameTimer() + Config.ConsentTimeoutMs - 500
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
end)

---------------------------------------------------------------------------
-- Blips & Interaktion
---------------------------------------------------------------------------
local function setup()
    for id, o in pairs(Config.Offices) do
        if o.blip then
            local c = o.coords
            local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, c.x, c.y, c.z) -- BLIP_ADD_FOR_COORDS
            SetBlipSprite(h, joaat(Config.BlipSprite), true)
            Citizen.InvokeNative(0x9CB1A1623062F402, h, o.label) -- _SET_BLIP_NAME
            blips[#blips + 1] = h
        end
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_government:' .. id, coords = o.coords, radius = 1.2,
                options = {
                    { name = 'rm_government:open:' .. id, label = 'Amtsstube', icon = 'fa-solid fa-landmark', distance = Config.OfficeRadius + 0.5, onSelect = openOffice },
                },
            })
        else
            points[#points + 1] = RM.Points.Add({
                coords = o.coords, radius = Config.OfficeRadius, key = RM.Keys.E, label = 'Amtsstube', title = o.label, onUse = openOffice,
            })
        end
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
RegisterNUICallback('gov:close', function(_, cb)
    currentOffice = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('gov:closest', function(_, cb)
    local sid, dist = RM.GetClosestPlayer(3.5)
    cb({ ok = sid ~= nil, data = sid or 'no_player_near', extra = dist })
end)

CreateThread(function()
    while true do
        if currentOffice and RM.NUI.IsOpen() then
            local o = Config.Offices[currentOffice]
            local ped = PlayerPedId()
            if not o or #(GetEntityCoords(ped) - o.coords) > Config.OfficeRadius + 4.0 or IsEntityDead(ped) then
                currentOffice = nil
                RM.NUI.Close()
            end
            Wait(500)
        else
            Wait(1500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for _, h in ipairs(blips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
end)
