--[[
    rm_gangs_turf :: client/main.lua
    Radius-Blips der Reviere (aus GlobalState 'rm_turf', nur bei Aenderung neu), /revier, /schutzgeld, Zustimmung, Fortschritt, NUI.
    Der Client entscheidet nichts: Einfluss, Halter und Zahlungen fuehrt der Server.
]]

local RES = GetCurrentResourceName()
local blips = {}
local st = { progress = nil }
local threads = {}
local asking = false

local REASONS = {
    no_capability = 'Dazu bist du nicht befugt (Bande/Rang/Quote).', not_in_zone = 'Du stehst in keinem Revier.', not_your_turf = 'Das ist nicht euer Revier.',
    no_store = 'Hier ist kein Laden, der zahlt.', store_paid = 'Dieser Laden hat heute schon gezahlt.', invalid_target = 'Niemand in Reichweite.',
    target_too_far = 'Die Person ist zu weit entfernt.', not_business_boss = 'Die Person leitet kein Geschaeft.', cuffed = 'Gefesselt geht das nicht.',
    busy = 'Gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', dead = 'Abgebrochen.', left = 'Abgebrochen.',
    cannot_carry = 'Du kannst das nicht mehr tragen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Gleich verfuegbar.',
    not_loaded = 'Charakter noch nicht geladen.', lock_timeout = 'Gerade beschaeftigt - bitte erneut.', quota_exhausted = 'Fuer heute ist euer Kontingent erschoepft.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

---------------------------------------------------------------------------
-- Blips
---------------------------------------------------------------------------
local function clearBlips()
    for _, h in pairs(blips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    blips = {}
end

local function drawBlips(state)
    if not Config.Blips.Enabled then return end
    clearBlips()
    state = type(state) == 'table' and state or {}
    for id, z in pairs(Config.Zones) do
        local s = state[id] or {}
        local h = Citizen.InvokeNative(0x45F13B7E0A15C880, Config.Blips.Style, z.center.x, z.center.y, z.center.z, z.radius + 0.0) -- BLIP_ADD_FOR_RADIUS
        if h and h ~= 0 then
            local mod = s.war and Config.Blips.War or (s.owner and Config.Blips.Owned or Config.Blips.Free)
            Citizen.InvokeNative(0x662D364ABF16DE2F, h, joaat(mod)) -- BLIP_ADD_MODIFIER
            local name = s.owner and ('%s (%s)'):format(z.label, tostring(s.owner)) or (z.label .. ' (frei)')
            if s.war then name = name .. ' - Revierkrieg!' end
            Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
            blips[id] = h
        end
    end
end

AddStateBagChangeHandler('rm_turf', 'global', function(_, _, value)
    drawBlips(value)
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1000)
    drawBlips(GlobalState.rm_turf)
end)

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------
RegisterCommand(Config.Commands.Menu, function()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':open')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('turf', data, true)
    end)
end, false)

local function nearStore()
    local pos = GetEntityCoords(PlayerPedId())
    for _, z in pairs(Config.Zones) do
        for _, s in ipairs(z.stores or {}) do
            if #(pos - s.coords) <= Config.Extort.Radius then return true end
        end
    end
    return false
end

RegisterCommand(Config.Commands.Extort, function()
    if st.progress or RM.NUI.IsOpen() then return end
    CreateThread(function()
        if nearStore() then
            local ok, data = RM.TriggerCallbackTimeout(RES .. ':extort', 60000)
            if not ok then return RM.Notify(reason(data), 'error') end
            return RM.Notify(('%s zahlt: $%d Schwarzgeld.'):format(data.store or 'Der Laden', data.dollars or 0), 'success', 8000)
        end
        local target = RM.GetClosestPlayer(Config.Protection.OfferRadius)
        if not target then return RM.Notify(reason('invalid_target'), 'error') end
        local ok, data = RM.TriggerCallback(RES .. ':offerTarget', target)
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('offer', data, true)
    end)
end, false)

---------------------------------------------------------------------------
-- Zustimmung ([G] / [X])
---------------------------------------------------------------------------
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
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Zustimmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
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
    if type(p.anim) == 'string' then
        pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(p.anim), -1, true, false, false, false) -- TASK_START_SCENARIO_IN_PLACE_HASH
    end
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('turf:close', function(_, cb)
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
    clearBlips()
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
