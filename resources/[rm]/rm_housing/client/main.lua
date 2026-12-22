--[[
    rm_housing :: client/main.lua
    Grundbuchaemter, Hauseingaenge und Lager (ox_target oder Prompt), Tuerschloesser aus GlobalState, /haus, NUI,
    Fortschritt mit [X] Abbrechen, Zustimmungs-Abfragen. Der Client entscheidet nichts - jede Aktion prueft der Server.

    Tueren je Immobilie (config.lua, doors):
      hash  -> Eintrag im Tuersystem (AddDoorToSystemNew + DoorSystemSetDoorState)
      model -> naechstes Tuer-Objekt dieses Modells an coords wird eingefroren (Fallback)
]]

local RES = GetCurrentResourceName()
local handles, blips, myBlips = {}, {}, {}
local st = { progress = nil }
local threads = {}

local REASONS = {
    not_ready = 'Das Grundbuchamt oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    lock_timeout = 'Gerade beschaeftigt - bitte erneut.', not_at_door = 'Du stehst an keiner Haustuer.', no_key = 'Du hast keinen passenden Schluessel.',
    not_at_storage = 'Hier ist kein Lager.', no_access = 'Das Lager ist verschlossen.', cooldown = 'Bitte kurz warten.', busy = 'Du bist gerade beschaeftigt.',
    moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', dead = 'Abgebrochen.', need_lockpick = 'Dazu brauchst du einen Dietrich.',
    lockpick_failed = 'Das Schloss gibt nicht nach.', door_open = 'Die Tuer ist nicht verschlossen.', have_key = 'Du hast doch einen Schluessel.',
    nobody_lives_here = 'Hier wohnt niemand.', occupant_offline = 'Hier ist gerade niemand zu Hause - es lohnt nicht.',
    target_cooldown = 'Hier wurde eben erst eingebrochen.', not_enough_law = 'Zu wenige Gesetzeshueter im Dienst.', not_enough_rivals = 'Zu wenige Gesetzeshueter im Dienst.',
    too_many_participants = 'Zu viele Beteiligte.', break_in_first = 'Zuerst muss die Tuer auf.',
    too_late = 'Zu spaet - die Tuer ist wieder zu.', already_open = 'Die Truhe ist schon offen.', no_warrant = 'Kein Durchsuchungsbeschluss gegen die Bewohner.',
    signoff_requested = 'Gegenzeichnung angefragt - ein Vorgesetzter muss zustimmen.', no_capability = 'Dazu bist du nicht befugt (Job/Dienst).',
    jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.', disabled = 'Abgeschaltet.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function openView()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('housing', data, true)
    end)
end

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompts, kein NUI-Fokus)
---------------------------------------------------------------------------
local asking = false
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
    if RM.NUI.IsOpen() then RM.NUI.Close() end
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Annehmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
end)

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
            Wait(0) -- nur waehrend einer laufenden Handlung
            RM.Prompts.ShowGroup(group, st.progress.label)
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
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function()
    st.progress = nil
    ClearPedTasks(PlayerPedId())
end)

---------------------------------------------------------------------------
-- Haus: Eingang und Lager
---------------------------------------------------------------------------
local function openStorage()
    CreateThread(function()
        local ok, data, extra = RM.TriggerCallback(RES .. ':storage')
        if ok then return end
        if data == 'no_access' and type(extra) == 'table' and extra.canBreak then
            -- Nach aufgebrochener Tuer: Truhe aufbrechen? (Der Server prueft, ob das ueberhaupt erlaubt ist.)
            if askPrompt('Lager', 'Die Truhe ist verschlossen. Aufbrechen?', 'Aufbrechen', 'Lassen', 10000) then
                local okB, why = RM.TriggerCallback(RES .. ':burgleStash')
                if not okB then return RM.Notify(reason(why), 'error') end
                RM.TriggerCallback(RES .. ':storage')
            end
            return
        end
        RM.Notify(reason(data), 'error')
    end)
end

---------------------------------------------------------------------------
-- Tueren (Zustand aus GlobalState, nur in der Naehe angewendet)
---------------------------------------------------------------------------
local applied, registered = {}, {}

local function applyDoor(key, d, locked)
    if d.hash then
        local hash = type(d.hash) == 'string' and joaat(d.hash) or d.hash
        if not registered[key] then
            pcall(Citizen.InvokeNative, 0xD99229FE93B46286, hash, 1, 1, 0, 0, 0, 0) -- ADD_DOOR_TO_SYSTEM_NEW
            registered[key] = true
        end
        pcall(Citizen.InvokeNative, 0x6BAB9442830C7F53, hash, locked and 1 or 0) -- DOOR_SYSTEM_SET_DOOR_STATE
        return true
    elseif d.model then
        local obj = GetClosestObjectOfType(d.coords.x, d.coords.y, d.coords.z, 1.5, joaat(d.model), false, false, false)
        if obj and obj ~= 0 then
            FreezeEntityPosition(obj, locked)
            return true
        end
        return false -- noch nicht gestreamt -> spaeter erneut
    end
    return true -- ohne hash/model kein sichtbares Schloss
end

local function doorLoop()
    while true do
        local doors = GlobalState.rm_house_doors or {}
        local pc = GetEntityCoords(PlayerPedId())
        local anyNear = false
        for id, p in pairs(Config.Properties) do
            local locked = doors[id]
            if locked ~= nil and p.doors then
                for i, d in ipairs(p.doors) do
                    local key = id .. ':' .. i
                    if d.coords and #(pc - d.coords) <= Config.DoorRange then
                        anyNear = true
                        if applied[key] ~= locked then
                            if applyDoor(key, d, locked) then applied[key] = locked end
                        end
                    elseif applied[key] ~= nil then
                        applied[key] = nil -- beim naechsten Betreten erneut setzen (Objekte werden neu gestreamt)
                    end
                end
            end
        end
        Wait(anyNear and 1000 or 3000)
    end
end

AddStateBagChangeHandler('rm_house_doors', 'global', function()
    applied = {} -- Zustandswechsel sofort beim naechsten Durchlauf anwenden
end)

---------------------------------------------------------------------------
-- Blips der eigenen Immobilien
---------------------------------------------------------------------------
local function refreshMyBlips()
    local ok, list = RM.TriggerCallback(RES .. ':mine')
    if not ok or type(list) ~= 'table' then return end
    for _, b in ipairs(myBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    myBlips = {}
    for _, e in ipairs(list) do
        if e.coords then myBlips[#myBlips + 1] = RM.AddBlip(vector3(e.coords.x, e.coords.y, e.coords.z), Config.Blips.Owned, e.label) end
    end
end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, o in ipairs(Config.Offices) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'office_' .. o.id, coords = o.coords, radius = Config.Radius.Office, label = 'Grundbuchamt',
            title = o.label, icon = 'fa-solid fa-scroll', onUse = openView }, Config.UseTarget)
        if o.blip then blips[#blips + 1] = RM.AddBlip(o.coords, Config.Blips.Office, o.label) end
    end
    for id, p in pairs(Config.Properties) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'door_' .. id, coords = p.entrance, radius = Config.Radius.Entrance, label = 'Haustuer',
            title = p.label, icon = 'fa-solid fa-door-closed', onUse = openView }, Config.UseTarget)
        if p.storage then
            handles[#handles + 1] = RM.Interact.Add({ id = 'storage_' .. id, coords = p.storage, radius = Config.Radius.Storage, label = 'Lager',
                title = p.label, icon = 'fa-solid fa-box-archive', onUse = openStorage }, Config.UseTarget)
        end
        if Config.Blips.ShowForSale then blips[#blips + 1] = RM.AddBlip(p.entrance, Config.Blips.ForSale, p.label) end
    end
    CreateThread(doorLoop)
    while not GlobalState.rm_housing_ready do Wait(2000) end
    refreshMyBlips()
end)

RegisterNetEvent('rm:playerLoaded', function()
    SetTimeout(4000, refreshMyBlips)
end)

RegisterCommand(Config.Commands.Menu, openView, false)

RegisterNUICallback('ho:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('ho:changed', function(_, cb)
    CreateThread(refreshMyBlips)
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
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    for _, b in ipairs(myBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
