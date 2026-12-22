--[[
    rm_smuggler_tunnels :: client/main.lua
    Eingaenge (nur die, die der Server diesem Spieler nennt), Haendler/Abnehmer, /tunnel, /tunnelsuche, Durchgang (Ueberblendung),
    Fortschritt, NUI. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local entrancePoints, dealerPoints, lawBlips = {}, {}, {}
local st = { progress = nil }
local threads = {}

local REASONS = {
    no_tunnels = 'Du kennst keine Tunnel.', no_entrance = 'Hier ist kein Eingang, den du kennst.', no_access = 'Der Durchgang ist dir versperrt.',
    not_usable = 'Der Tunnel ist nicht begehbar.', cuffed = 'Gefesselt geht das nicht.', mounted = 'Steig zuerst ab.', need_materials = 'Es fehlt Material.',
    not_your_tunnel = 'Dieser Tunnel gehoert einer anderen Bande.', sealed_recently = 'Die Versiegelung ist noch zu frisch.', nothing_to_repair = 'Der Tunnel ist in Ordnung.',
    not_discovered = 'Dieser Eingang ist dem Gesetz nicht bekannt.', no_capability = 'Dazu bist du nicht befugt.', cooldown = 'Bitte spaeter erneut.',
    busy = 'Gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', dead = 'Abgebrochen.', left = 'Abgebrochen.',
    rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Gleich verfuegbar.', not_loaded = 'Charakter noch nicht geladen.',
    lock_timeout = 'Gerade beschaeftigt - bitte erneut.', quota_exhausted = 'Fuer heute ist dein Kontingent erschoepft.', no_dealer = 'Hier handelt niemand.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

---------------------------------------------------------------------------
-- Eingaenge (vom Server, nur fuer Berechtigte)
---------------------------------------------------------------------------
local function clearEntrances()
    for _, id in ipairs(entrancePoints) do RM.Points.Remove(id) end
    entrancePoints = {}
    for _, h in ipairs(lawBlips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    lawBlips = {}
end

local openEntrance

local function refresh()
    local ok, list = RM.TriggerCallback(RES .. ':mine')
    if not ok or type(list) ~= 'table' then return end
    clearEntrances()
    for _, t in ipairs(list) do
        for _, side in ipairs({ 'a', 'b' }) do
            local c = t[side]
            if type(c) == 'vector3' then
                local label = t.role == 'law' and 'Tunnel untersuchen' or (t.usable and 'Tunnel' or 'Tunnel (unbegehbar)')
                entrancePoints[#entrancePoints + 1] = RM.Points.Add({ coords = c, radius = Config.EntranceRadius, key = RM.Keys.E, label = label, title = t.label,
                    onUse = function() openEntrance() end })
                if t.role == 'law' then
                    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, c.x, c.y, c.z) -- BLIP_ADD_FOR_COORDS
                    SetBlipSprite(h, joaat('blip_ambient_hitching_post'), true)
                    Citizen.InvokeNative(0x9CB1A1623062F402, h, ('Tunnel (%s)'):format(t.statusLabel or '?')) -- _SET_BLIP_NAME
                    lawBlips[#lawBlips + 1] = h
                end
            end
        end
    end
end

openEntrance = function()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':entrance')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('entrance', data, true)
    end)
end

local function openDealer()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':smuggleInfo')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('dealer', data, true)
    end)
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(2000)
    for _, list in ipairs({ Config.Smuggling.Suppliers, Config.Smuggling.Buyers }) do
        for _, p in pairs(list) do
            dealerPoints[#dealerPoints + 1] = RM.Points.Add({ coords = p.coords, radius = Config.Smuggling.Radius, key = RM.Keys.E, label = 'Handeln', title = p.label,
                onUse = function() openDealer() end })
        end
    end
    while true do
        refresh()
        Wait(300000) -- alle 5 Minuten (und nach jeder Handlung)
    end
end)

RegisterNetEvent('rm:playerLoaded', function() SetTimeout(3000, function() CreateThread(refresh) end) end)

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------
RegisterCommand(Config.Commands.Menu, function()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':open')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('book', data, true)
    end)
end, false)

RegisterCommand(Config.Commands.Search, function()
    if st.progress then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':search', 60000)
        if not ok then return RM.Notify(reason(data), 'error') end
        if data.found then
            RM.Notify(('Gefunden: %s. Der Eingang ist markiert.'):format(data.label or 'ein Tunnel'), 'success', 9000)
            refresh()
        else
            RM.Notify(data.hint and 'Frische Spuren im Boden - hier muss etwas sein. Weitersuchen.' or 'Nichts gefunden.', 'info', 7000)
        end
    end)
end, false)

---------------------------------------------------------------------------
-- Handlungen mit Dauer (NUI schliesst, Fortschritt ohne Fokus)
---------------------------------------------------------------------------
local LONG = {
    travel = { cb = 'travel', ok = 'Ihr kommt am anderen Ende heraus.' },
    repair = { cb = 'repair', ok = 'Der Tunnel ist abgestuetzt und begehbar.' },
    seal = { cb = 'seal', ok = 'Der Tunnel ist versiegelt.' },
}

RegisterNUICallback('tn:act', function(body, cb)
    local a = type(body) == 'table' and LONG[body.action]
    cb({ ok = a ~= nil })
    if not a then return end
    RM.NUI.Close(true)
    CreateThread(function()
        local mounted = Citizen.InvokeNative(0x460BC76A0E10655E, PlayerPedId()) -- IS_PED_ON_MOUNT
        if body.action == 'travel' and Config.Travel.DismountRequired and mounted then
            return RM.Notify(reason('mounted'), 'error')
        end
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':' .. a.cb, 90000)
        if not ok then return RM.Notify(reason(data), 'error') end
        if body.action ~= 'travel' then RM.Notify(a.ok, 'success', 7000) end
        refresh()
    end)
end)

RegisterNetEvent(RES .. ':teleport', function(dest)
    if type(dest) ~= 'vector3' then return end
    local ped = PlayerPedId()
    DoScreenFadeOut(800)
    local t = GetGameTimer() + 1500
    while not IsScreenFadedOut() and GetGameTimer() < t do Wait(50) end
    SetEntityCoords(ped, dest.x, dest.y, dest.z, false, false, false, false)
    Wait(800)
    DoScreenFadeIn(800)
    RM.Notify('Ihr kommt am anderen Ende heraus.', 'success', 5000)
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
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('tn:close', function(_, cb)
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
    clearEntrances()
    for _, id in ipairs(dealerPoints) do RM.Points.Remove(id) end
    if not IsScreenFadedIn() then DoScreenFadeIn(0) end
end)
