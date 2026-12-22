--[[
    rm_justice_crime :: client/main.lua
    Gerichtspunkte (Kanzlei, Richtertisch), /gericht, /ueberfall, Zustimmungs-Prompt, Fortschritt, Zuendschnur/Explosion, NUI.
    Der Client entscheidet nichts: Ziele, Rechte, Beute und Urteile prueft der Server.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { anchor = nil, progress = nil, fuses = {} }
local threads = {}
local asking = false

local REASONS = {
    no_capability = 'Dazu bist du nicht befugt (Job/Dienst/Quote).', not_at_court = 'Nur im Gericht (Kanzlei oder Richtertisch).', no_target = 'Hier gibt es nichts zu ueberfallen.',
    need_weapon = 'Ohne Feuerwaffe in der Hand nimmt dich niemand ernst.', need_lockpick = 'Du brauchst einen Dietrich.', lockpick_failed = 'Das Schloss haelt.',
    target_cooldown = 'Hier wurde erst kuerzlich zugeschlagen.', global_cooldown = 'Die Banken sind nach dem letzten Ueberfall noch in Alarmbereitschaft.',
    daily_cap = 'Fuer heute ist hier nichts mehr zu holen.', not_enough_rivals = 'Zu wenig Gesetzeshueter im Dienst fuer so eine Tat.',
    too_many_participants = 'Zu viele Beteiligte fuer die Zahl der Gesetzeshueter.', need_dynamite = 'Du brauchst Dynamit und einen Zuender.',
    heist_running = 'Gerade laeuft schon ein Bankueberfall.', vault_empty = 'Der Tresor ist leer.', vault_emptied = 'Der Tresor ist ausgeraeumt.',
    vault_closed = 'Zu spaet - der Tresor ist wieder gesichert.', fuse_burning = 'Die Zuendschnur brennt - in Deckung!', not_your_heist = 'Das ist nicht euer Ueberfall.',
    bank_unavailable = 'Die Bank ist geschlossen.', cuffed = 'Gefesselt geht das nicht.', dead = 'Abgebrochen.', busy = 'Gerade beschaeftigt.',
    moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', left = 'Abgebrochen.', cannot_carry = 'Du kannst das nicht mehr tragen.',
    rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Gleich verfuegbar.', not_loaded = 'Charakter noch nicht geladen.',
    lock_timeout = 'Gerade beschaeftigt - bitte erneut.', jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.', quota_exhausted = 'Fuer heute ist dein Kontingent erschoepft.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, type(sprite) == 'number' and sprite or joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
end

local function openCourt(anchor)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':open')
        if not ok then return RM.Notify(reason(data), 'error') end
        st.anchor = anchor
        RM.NUI.Open('court', data, true)
    end)
end

RegisterCommand(Config.Commands.Court, function() openCourt(nil) end, false)

RegisterCommand(Config.Commands.Rob, function()
    if st.progress then return end
    CreateThread(function()
        local ok, data, extra = RM.TriggerCallbackTimeout(RES .. ':rob', 180000)
        if not ok then
            local msg = reason(data)
            if type(extra) == 'table' and extra.left then msg = ('%s (%d Min.)'):format(msg, math.ceil(extra.left / 60)) end
            if type(extra) == 'table' and extra.maxParticipants then msg = ('%s Hoechstens %d Beteiligte.'):format(msg, extra.maxParticipants) end
            return RM.Notify(msg, 'error', 7000)
        end
        if data.kind == 'store' then
            RM.Notify(('Beute: $%d Schwarzgeld. Verschwinde!'):format(data.loot or 0), 'success', 8000)
        elseif data.kind == 'bank_fuse' then
            RM.Notify(('Zuendschnur brennt: %d Sekunden - in Deckung!'):format(data.seconds or 0), 'warning', 8000)
        elseif data.kind == 'bank_loot' then
            RM.Notify(('Beute: $%d Schwarzgeld. Noch %d Zuege im Tresor.'):format(data.loot or 0, data.left or 0), 'success', 8000)
        end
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
local function playScenario(anim)
    if type(anim) ~= 'string' or anim == '' then return end
    pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(anim), -1, true, false, false, false) -- TASK_START_SCENARIO_IN_PLACE_HASH
end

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
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
end)

---------------------------------------------------------------------------
-- Bankueberfall: Zuendschnur (Anzeige in der Naehe), Explosion (nur beim Ausloeser)
---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':fuse', function(bankId, coords, seconds)
    if type(coords) ~= 'vector3' then return end
    if #(GetEntityCoords(PlayerPedId()) - coords) > 120.0 then return end
    seconds = math.max(1, math.min(120, tonumber(seconds) or 30))
    st.fuses[tostring(bankId)] = GetGameTimer() + seconds * 1000
    RM.NUI.Send('fuse', { seconds = seconds })
end)

RegisterNetEvent(RES .. ':blast', function(coords, radius)
    if type(coords) ~= 'vector3' then return end
    -- ADD_EXPLOSION (x, y, z, Typ, Schaden, hoerbar, unsichtbar, Kamerawackeln) - Richtwert-Typ aus der Config
    AddExplosion(coords.x, coords.y, coords.z, Config.BankRobbery.ExplosionType, math.max(0.1, math.min(2.0, (tonumber(radius) or 6.0) / 6.0)), true, false, 1.0)
end)

RegisterNetEvent(RES .. ':vaultClosed', function(bankId)
    st.fuses[tostring(bankId)] = nil
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
local function setup()
    for id, c in pairs(Config.Courts) do
        if Config.Blips.court then addBlip(c.clerk, Config.Blips.court, c.label) end
        for _, spot in ipairs({ { key = 'clerk', coords = c.clerk, label = 'Gerichtskanzlei' }, { key = 'bench', coords = c.bench, label = 'Richtertisch' } }) do
            if useTarget() then
                zones[#zones + 1] = exports.ox_target:addSphereZone({
                    name = ('rm_justice:%s:%s'):format(id, spot.key), coords = spot.coords, radius = 1.4,
                    options = { { name = ('rm_justice:open:%s:%s'):format(id, spot.key), label = spot.label, icon = 'fa-solid fa-scale-balanced',
                        distance = Config.InteractRadius + 0.5, onSelect = function() openCourt(spot.coords) end } },
                })
            else
                points[#points + 1] = RM.Points.Add({ coords = spot.coords, radius = Config.InteractRadius, key = RM.Keys.E, label = spot.label,
                    title = c.label, onUse = function() openCourt(spot.coords) end })
            end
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
RegisterNUICallback('jc:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() then
            local ped = PlayerPedId()
            if IsEntityDead(ped) or (st.anchor and #(GetEntityCoords(ped) - st.anchor) > Config.InteractRadius + 6.0) then
                st.anchor = nil
                RM.NUI.Close()
            end
            Wait(500)
        else
            Wait(1500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(blips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
