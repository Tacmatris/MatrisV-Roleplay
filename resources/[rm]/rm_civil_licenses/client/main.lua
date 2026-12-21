--[[
    rm_civil_licenses :: client/main.lua
    Interaktionspunkte (ox_target oder RM.Points), Blips, Fortschritt & Szenarien, Zustimmungs-Prompts, Karren-Spawn,
    Auftrags-/Tour-Marker, Waescherei-Effekte, NUI-Steuerung.
    Der Client entscheidet nichts: Ort, Zeit, Werkzeug, Schein, Beute und Lohn prueft der Server.
]]

local blips, points, zones = {}, {}, {}
local dynPoints = { litter = {}, buskers = {} }
local taskPoint, taskBlip, tourPoint, tourBlip, hintBlip
local st = { progress = nil, task = nil, tour = nil, tourRole = nil, tourStep = 1, papers = false, busking = false, anchor = nil, tipPending = nil }
local threads = {}

---------------------------------------------------------------------------
-- Gruende (Meldungen fuer Aktionen in der Welt)
---------------------------------------------------------------------------
local REASONS = {
    too_far = 'Zu weit entfernt.', busy = 'Du bist gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.',
    dead = 'Abgebrochen.', target_left = 'Die Person ist weg.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    not_ready = 'Die Aemter oeffnen gleich.', not_loaded = 'Charakter noch nicht geladen.', invalid_input = 'Ungueltige Eingabe.',
    cooldown = 'Bitte etwas warten.', hourly_cap = 'Fuer diese Stunde ist genug verdient.', daily_cap = 'Fuer heute ist genug verdient.',
    no_customer = 'Gerade keine Kundschaft - gleich wieder.', fishing_license_required = 'Du brauchst einen eigenen, gueltigen Angelschein.',
    license_not_carried = 'Du traegst den Schein nicht bei dir.', license_invalid = 'Dein Schein ist ungueltig (ersetzt, widerrufen oder nicht deiner).',
    license_expired = 'Dein Schein ist abgelaufen.', license_revoked = 'Dein Schein wurde widerrufen.', no_license = 'Kein gueltiger Schein.',
    guide_license_required = 'Du brauchst einen gueltigen Guide-Schein.', rod_required = 'Du brauchst eine Angelrute.', bait_required = 'Du hast keinen Koeder.',
    depleted = 'Hier ist gerade alles abgeerntet.', wrong_season = 'Nicht in dieser Jahreszeit.', already_clean = 'Hier ist schon sauber.',
    treasury_empty = 'Die Stadtkasse ist leer.', payout_failed = 'Auszahlung fehlgeschlagen.', cannot_carry = 'Kein Platz im Inventar.',
    no_papers = 'Du hast keine Extrablaetter.', corner_cooldown = 'Hier hast du eben erst ausgerufen.', enough_papers = 'Du hast genug Zeitungen.',
    instrument_required = 'Du brauchst ein Instrument (Mundharmonika, Banjo, Fiedel).', spot_taken = 'Hier spielt schon jemand.',
    not_busking = 'Hier spielt niemand.', no_task = 'Kein Auftrag.', wrong_place = 'Falscher Ort.', task_expired = 'Auftrag abgelaufen.',
    envelope_missing = 'Der Umschlag fehlt.', nothing_to_sell = 'Nichts zum Verkaufen.', not_at_checkpoint = 'Du bist nicht am Erzaehlpunkt.',
    group_not_present = 'Warte, bis die Gruppe bei dir ist.', too_fast = 'Lass den Gaesten Zeit.', no_tour = 'Keine Fuehrung aktiv.',
    no_tourists = 'Niemand moechte mitkommen.', night_only = 'Geistertouren nur nachts.', not_at_start = 'Nur am Startpunkt der Tour.',
    already_on_tour = 'Du bist schon auf einer Fuehrung.', invalid_cart = 'Karren ungueltig.', invalid_token = 'Ungueltige Anfrage.',
    no_capability = 'Dazu bist du nicht befugt.', declined = 'Abgelehnt.', not_at_desk = 'Nur am Meldeamt.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function call(name, ...)
    return RM.TriggerCallbackTimeout('rm_civil_licenses:' .. name, 120000, ...)
end
local function run(name, okMsg, ...)
    local args = table.pack(...)
    CreateThread(function()
        local ok, data = call(name, table.unpack(args, 1, args.n))
        if not ok then RM.Notify(reason(data), 'error') elseif okMsg then RM.Notify(okMsg, 'success') end
    end)
end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

---------------------------------------------------------------------------
-- Blips, Punkte
---------------------------------------------------------------------------
local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
    return h
end

local function radiusBlip(c, radius)
    return Citizen.InvokeNative(0x45F13B7E0A15C880, -1282792512, c.x, c.y, c.z, radius or 12.0) -- BLIP_ADD_FOR_RADIUS
end

local function removeBlip(h) if h and DoesBlipExist(h) then RemoveBlip(h) end end

local function gpsTo(c)
    pcall(function()
        Citizen.InvokeNative(0x67EEDEA1B9BAFD94) -- CLEAR_GPS_MULTI_ROUTE
        if not c then return end
        Citizen.InvokeNative(0x3D3D15AF7BCAAF83, joaat('COLOR_YELLOW'), true, true) -- START_GPS_MULTI_ROUTE
        Citizen.InvokeNative(0x64C59DD6834FA942, c.x, c.y, c.z) -- ADD_POINT_TO_GPS_MULTI_ROUTE
        Citizen.InvokeNative(0x4426D65E029A4DC0, true) -- SET_GPS_MULTI_ROUTE_RENDER
    end)
end

--- Statischer Punkt: ox_target-Zone (wenn aktiv und erlaubt) oder RM.Points-Prompt
local function addStatic(def)
    if def.target ~= false and useTarget() then
        zones[#zones + 1] = exports.ox_target:addSphereZone({
            name = 'rm_civil:' .. def.id, coords = def.coords, radius = def.zone or 1.2,
            options = { { name = 'rm_civil:' .. def.id, label = def.label, icon = def.icon or 'fa-solid fa-hand',
                distance = (def.radius or Config.InteractRadius) + 0.5, onSelect = function() def.onUse() end,
                canInteract = def.canUse and function() return def.canUse() end or nil } },
        })
    else
        points[#points + 1] = RM.Points.Add({ coords = def.coords, radius = def.radius or Config.InteractRadius, key = RM.Keys.E,
            label = def.label, title = def.title or def.label, onUse = function() def.onUse() end,
            canUse = def.canUse and function() return def.canUse() end or nil })
    end
end

local function openView(cbName, view, anchor, ...)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_civil_licenses:' .. cbName, ...)
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open(view, data, true)
end

---------------------------------------------------------------------------
-- Lokale Ja/Nein-Abfrage (RedM-Prompts, kein NUI-Fokus)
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

RM.OnServerRequest('rm_civil_licenses:ask', function(req)
    req = type(req) == 'table' and req or {}
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Annehmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
end)

---------------------------------------------------------------------------
-- Fortschritt & Szenarien ([X] = Abbrechen bzw. Beenden)
---------------------------------------------------------------------------
local function playScenario(anim)
    local name = Config.Scenarios[anim] or Config.Busking.Scenarios[anim]
    if not name then return end
    -- TASK_START_SCENARIO_IN_PLACE_HASH(ped, scenarioHash, duration, playEnterAnim, p4, p5, p6)
    pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(name), -1, true, false, false, false)
end

local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = st.progress and st.progress.open and 'Beenden' or 'Abbrechen', group = group })
        while st.progress and GetGameTimer() < st.progress.ends + 2000 do
            Wait(0) -- nur waehrend einer laufenden Taetigkeit
            if not st.progress.passive then
                RM.Prompts.ShowGroup(group, st.progress.label or 'Taetigkeit')
                if RM.Prompts.Completed(cancel) then
                    RM.TriggerCallback('rm_civil_licenses:cancel')
                    Wait(500)
                end
            end
        end
        RM.Prompts.Delete(cancel)
        threads.progress = nil
    end)
end

RegisterNetEvent('rm_civil_licenses:progress', function(p)
    if type(p) ~= 'table' then return end
    local seconds = math.max(1, math.min(900, tonumber(p.seconds) or 5))
    st.progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Taetigkeit'), passive = p.passive == true, open = p.open == true }
    RM.NUI.Send('progress', { seconds = seconds, label = st.progress.label, passive = st.progress.passive, open = st.progress.open })
    if not st.progress.passive then playScenario(p.anim) end
    progressLoop()
end)

RegisterNetEvent('rm_civil_licenses:progressEnd', function(ok)
    local wasPassive = st.progress and st.progress.passive
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    if not wasPassive then ClearPedTasks(PlayerPedId()) end
end)

---------------------------------------------------------------------------
-- Waescherei-Effekte beim Kunden
---------------------------------------------------------------------------
RegisterNetEvent('rm_civil_licenses:laundryDone', function(d)
    d = type(d) == 'table' and d or {}
    local ped = PlayerPedId()
    if d.service == 'clean' or d.service == 'mend' then
        pcall(Citizen.InvokeNative, 0x8FE22675A5A45817, ped) -- CLEAR_PED_BLOOD_DAMAGE
        pcall(Citizen.InvokeNative, 0x6585D955A68452A5, ped) -- CLEAR_PED_ENV_DIRT
        pcall(Citizen.InvokeNative, 0x9C720776DAA43E7E, ped) -- CLEAR_PED_WETNESS
    end
    if d.service == 'mend' then
        pcall(Citizen.InvokeNative, 0x523C79AEEFCC4A2A, ped, 10, 'ALL') -- CLEAR_PED_DAMAGE_DECAL_BY_ZONE
    end
    if d.service == 'dye' then TriggerEvent('rm_civil_licenses:dye', tostring(d.color or '')) end
end)

---------------------------------------------------------------------------
-- Handkarren bereitstellen (Server prueft Netz-ID, Modell und Ort)
---------------------------------------------------------------------------
RegisterNetEvent('rm_civil_licenses:spawnCart', function(d)
    if type(d) ~= 'table' or type(d.spawn) ~= 'table' and type(d.spawn) ~= 'vector4' then return end
    CreateThread(function()
        local hash = RM.LoadModel(d.model, 8000)
        if not hash then call('cartSpawned', d.id, d.token, 0) return end
        local s = d.spawn
        local veh = CreateVehicle(hash, s.x, s.y, s.z, s.w or 0.0, true, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        local waited = 0
        while (not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh)) and waited < 4000 do Wait(50) waited = waited + 50 end
        local netId = DoesEntityExist(veh) and NetworkGetNetworkIdFromEntity(veh) or 0
        if netId ~= 0 then SetNetworkIdExistsOnAllMachines(netId, true) end
        local ok, why = call('cartSpawned', d.id, d.token, netId)
        if not ok then
            if DoesEntityExist(veh) then DeleteEntity(veh) end
            RM.Notify(reason(why), 'error')
        end
    end)
end)

---------------------------------------------------------------------------
-- Auftraege (Tageloehner, Boten)
---------------------------------------------------------------------------
local function clearTaskMarker()
    if taskPoint then RM.Points.Remove(taskPoint) taskPoint = nil end
    removeBlip(taskBlip) taskBlip = nil
    gpsTo(nil)
end

local function setTask(t)
    clearTaskMarker()
    st.task = t
    RM.NUI.Send('task', t)
    if not t then return end
    local target, label, cb
    if t.kind == 'labor' then
        local s = t.steps[t.step]
        if not s then return end
        target, label, cb = vector3(s.x, s.y, s.z), s.label, 'laborStep'
    else
        target, label, cb = vector3(t.dest.x, t.dest.y, t.dest.z), ('Umschlag abgeben: %s'):format(t.dest.label), 'errandDeliver'
    end
    taskBlip = radiusBlip(target, 10.0)
    gpsTo(target)
    taskPoint = RM.Points.Add({ coords = target, radius = t.kind == 'labor' and Config.DayLabor.StepRadius or Config.Errands.Radius, key = RM.Keys.E,
        label = label, title = t.label, onUse = function() run(cb) end })
end

RegisterNetEvent('rm_civil_licenses:task', function(t) if type(t) == 'table' then setTask(t) end end)
RegisterNetEvent('rm_civil_licenses:taskEnd', function(status)
    setTask(nil)
    if status == 'expired' then RM.Notify('Auftrag abgelaufen.', 'warning') end
end)

RegisterCommand('auftrag_abbrechen', function() if st.task then run('taskCancel', 'Auftrag abgebrochen.') end end, false)

---------------------------------------------------------------------------
-- Stadtfuehrungen
---------------------------------------------------------------------------
local function clearTourMarker()
    if tourPoint then RM.Points.Remove(tourPoint) tourPoint = nil end
    removeBlip(tourBlip) tourBlip = nil
end

local function refreshTour()
    clearTourMarker()
    local t = st.tour
    if not t then return end
    local cp = t.checkpoints[st.tourStep]
    if not cp then return end
    local c = vector3(cp.x, cp.y, cp.z)
    tourBlip = radiusBlip(c, Config.Guides.CheckpointRadius)
    if st.tourRole == 'guide' then
        tourPoint = RM.Points.Add({ coords = c, radius = Config.Guides.CheckpointRadius, key = RM.Keys.E, label = ('Erzaehlen: %s'):format(cp.title or ''),
            title = t.label, onUse = function() run('tourNext') end })
    end
    RM.NUI.Send('tourInfo', { label = t.label, step = st.tourStep, total = t.total, role = st.tourRole, next = cp.title })
end

RegisterNetEvent('rm_civil_licenses:tourBegin', function(t, role)
    if type(t) ~= 'table' then return end
    st.tour, st.tourRole, st.tourStep = t, role, 1
    RM.Notify(role == 'guide' and ('Fuehrung "%s" beginnt. Fuehre die Gruppe zur ersten Station.'):format(t.label)
        or ('Fuehrung "%s" mit %s beginnt.'):format(t.label, tostring(t.guide)), 'info')
    refreshTour()
end)
RegisterNetEvent('rm_civil_licenses:tourStep', function(step)
    st.tourStep = tonumber(step) or st.tourStep
    refreshTour()
end)
RegisterNetEvent('rm_civil_licenses:tourText', function(p) RM.NUI.Send('tourText', p) end)
RegisterNetEvent('rm_civil_licenses:tourEnd', function(d)
    d = type(d) == 'table' and d or {}
    st.tour, st.tourRole = nil, nil
    clearTourMarker()
    RM.NUI.Send('tourInfo', nil)
    if d.reason and d.reason ~= 'done' then RM.Notify('Die Fuehrung ist beendet.', 'info') end
end)
RegisterNetEvent('rm_civil_licenses:tipOffer', function(d)
    st.tipPending = d
    CreateThread(function()
        local waited = 0
        while RM.NUI.IsOpen() and waited < 60000 do Wait(500) waited = waited + 500 end
        if st.tipPending and not RM.NUI.IsOpen() then
            st.anchor = nil
            RM.NUI.Open('tip', st.tipPending, true)
            st.tipPending = nil
        end
    end)
end)
RegisterCommand('fuehrung_verlassen', function() if st.tour then run('tourStop', 'Fuehrung verlassen.') end end, false)

---------------------------------------------------------------------------
-- Dynamische Punkte: Unrat (GlobalState) und Strassenmusiker (Spenden)
---------------------------------------------------------------------------
local litterCfg = {}
for _, s in ipairs(Config.Sanitation.Spots) do litterCfg[s.id] = s end

local function rebuildLitter(list)
    for _, id in pairs(dynPoints.litter) do RM.Points.Remove(id) end
    dynPoints.litter = {}
    for _, id in ipairs(type(list) == 'table' and list or {}) do
        local s = litterCfg[id]
        if s then
            dynPoints.litter[id] = RM.Points.Add({ coords = s.coords, radius = 2.0, key = RM.Keys.E,
                label = s.kind == 'carcass' and 'Kadaver wegschaffen' or 'Unrat beseitigen', title = 'Sanitaetsdienst',
                onUse = function() run('cleanup', nil, id) end })
        end
    end
end

local function rebuildBuskers(list)
    for _, id in pairs(dynPoints.buskers) do RM.Points.Remove(id) end
    dynPoints.buskers = {}
    local me = GetPlayerServerId(PlayerId())
    st.busking = false
    for _, b in ipairs(type(list) == 'table' and list or {}) do
        if b.src == me then
            st.busking = true
        else
            dynPoints.buskers[#dynPoints.buskers + 1] = RM.Points.Add({ coords = vector3(b.x, b.y, b.z), radius = 4.0, key = RM.Keys.E,
                label = 'In den Hut spenden', title = ('Strassenmusik: %s'):format(tostring(b.name or '')),
                onUse = function()
                    if RM.NUI.IsOpen() then return end
                    st.anchor = nil
                    RM.NUI.Open('donate', { busker = b.src, name = b.name, max = Config.Busking.DonationMax }, true)
                end })
        end
    end
end

AddStateBagChangeHandler('rm_civil_litter', 'global', function(_, _, value) rebuildLitter(value) end)
AddStateBagChangeHandler('rm_civil_buskers', 'global', function(_, _, value) rebuildBuskers(value) end)

---------------------------------------------------------------------------
-- Einrichtung
---------------------------------------------------------------------------
local function setup()
    -- Meldeaemter
    for id, d in pairs(Config.Desks) do
        if d.blip then addBlip(d.coords, Config.Blips.desk, d.label) end
        addStatic({ id = 'desk:' .. id, coords = d.coords, label = 'Meldeamt', title = d.label, icon = 'fa-solid fa-id-card',
            onUse = function() openView('open', 'desk', d.coords) end })
    end
    -- Sammlerhaendler
    for _, d in ipairs(Config.Collectors.Dealers) do
        if d.blip then addBlip(d.coords, Config.Blips.dealer, d.label) end
        addStatic({ id = 'dealer:' .. d.id, coords = d.coords, label = 'Muenzen & Marken', title = d.label, icon = 'fa-solid fa-coins',
            onUse = function() openView('dealerOpen', 'dealer', d.coords, d.id) end })
    end
    -- Abdeckereien
    for _, k in ipairs(Config.Sanitation.Knackers) do
        if k.blip then addBlip(k.coords, Config.Blips.knacker, k.label) end
        addStatic({ id = 'knacker:' .. k.id, coords = k.coords, label = 'Kadaver abgeben', title = k.label, icon = 'fa-solid fa-skull',
            onUse = function() run('knackerSell', nil, k.id) end })
    end
    -- Waescherei
    for _, w in ipairs(Config.Laundry.Spots) do
        if w.blip then addBlip(w.coords, Config.Blips.laundry, w.label) end
        addStatic({ id = 'laundry:' .. w.id, coords = w.coords, label = 'Waescherei', title = w.label, icon = 'fa-solid fa-soap',
            onUse = function() openView('laundryOpen', 'laundry', w.coords, w.id) end })
    end
    -- Bienenstoecke & Beete
    for _, h in ipairs(Config.Apiary.Hives) do
        addStatic({ id = 'hive:' .. h.id, coords = h.coords, label = 'Bienenstock', title = h.label, icon = 'fa-solid fa-jar',
            onUse = function() openView('plotOpen', 'plot', h.coords, h.id) end })
    end
    for _, b in ipairs(Config.HerbGarden.Beds) do
        addStatic({ id = 'bed:' .. b.id, coords = b.coords, label = 'Kraeuterbeet', title = b.label, icon = 'fa-solid fa-seedling',
            onUse = function() openView('plotOpen', 'plot', b.coords, b.id) end })
    end
    -- Schuhputzer
    for _, s in ipairs(Config.Starter.Shoeshine.Spots) do
        addStatic({ id = 'shine:' .. s.id, coords = s.coords, label = 'Schuhe putzen', title = s.label, icon = 'fa-solid fa-shoe-prints',
            onUse = function() run('shine', nil, s.id) end })
    end
    -- Zeitungen
    for _, s in ipairs(Config.Starter.Newspaper.Stands) do
        addStatic({ id = 'paper:' .. s.id, coords = s.coords, label = 'Extrablaetter holen', title = s.label, icon = 'fa-solid fa-newspaper',
            onUse = function()
                CreateThread(function()
                    local ok, data = call('paperTake', s.id)
                    if ok then st.papers = true return end
                    if data == 'enough_papers' and askPrompt(s.label, 'Restliche Zeitungen abgeben?', 'Abgeben', 'Behalten', 8000) then
                        local okR = call('paperReturn', s.id)
                        if okR then st.papers = false RM.Notify('Zeitungen abgegeben.', 'info') end
                        return
                    end
                    if not ok then RM.Notify(reason(data), 'error') end
                end)
            end })
    end
    for _, c in ipairs(Config.Starter.Newspaper.Corners) do
        addStatic({ id = 'corner:' .. c.id, coords = c.coords, radius = 3.0, target = false, label = 'Extrablatt ausrufen', title = 'Zeitungsjunge',
            canUse = function() return st.papers end,
            onUse = function()
                CreateThread(function()
                    local ok, data = call('paperSell', c.id)
                    if not ok then
                        if data == 'no_papers' then st.papers = false end
                        RM.Notify(reason(data), 'error')
                    elseif type(data) == 'table' and (tonumber(data.left) or 0) <= 0 then
                        st.papers = false
                    end
                end)
            end })
    end
    -- Strassenmusik
    for _, b in ipairs(Config.Busking.Spots) do
        addStatic({ id = 'busk:' .. b.id, coords = b.coords, radius = Config.Busking.SpotRadius, label = 'Musizieren', title = b.label, icon = 'fa-solid fa-music',
            onUse = function()
                if st.busking then RM.TriggerCallback('rm_civil_licenses:cancel') return end
                run('buskStart', 'Du spielst auf - [X] beendet den Auftritt.', b.id)
            end })
    end
    -- Angelplaetze & Sammelstellen (immer als Prompt im Umkreis)
    for _, f in ipairs(Config.Fishing.Spots) do
        addStatic({ id = 'fish:' .. f.id, coords = f.coords, radius = f.radius or 25.0, target = false, label = 'Angeln', title = f.label,
            onUse = function() if not st.progress then run('fish', nil, f.id) end end })
    end
    for _, n in ipairs(Config.Gathering.Nodes) do
        addStatic({ id = 'gather:' .. n.id, coords = n.coords, radius = 2.5, target = false, label = 'Sammeln', title = n.label,
            onUse = function() run('gather', nil, n.id) end })
    end
    -- Startpunkte der Fuehrungen
    for key, t in pairs(Config.Guides.Tours) do
        addStatic({ id = 'tour:' .. key, coords = t.start, radius = 3.0, label = 'Stadtfuehrung', title = t.label, icon = 'fa-solid fa-map-signs',
            onUse = function() openView('tourList', 'tours', t.start) end })
    end
    rebuildLitter(GlobalState.rm_civil_litter)
    rebuildBuskers(GlobalState.rm_civil_buskers)
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    setup()
end)

---------------------------------------------------------------------------
-- Hinweis fuer Neulinge (Schuhputzer & Zeitungsjunge)
---------------------------------------------------------------------------
RegisterNetEvent('rm_civil_licenses:starterHint', function(d)
    if type(d) ~= 'table' or type(d.spots) ~= 'table' then return end
    local pc = GetEntityCoords(PlayerPedId())
    local best, bestD
    for _, s in ipairs(d.spots) do
        local dist = #(pc - vector3(s.x, s.y, s.z))
        if not bestD or dist < bestD then best, bestD = s, dist end
    end
    if not best then return end
    removeBlip(hintBlip)
    hintBlip = addBlip(vector3(best.x, best.y, best.z), Config.Blips.starter, best.label)
    RM.Notify(('Neu in der Stadt? Verdiene dir die ersten Dollar als %s - %s ist markiert. Bonus x%.1f fuer Neulinge.')
        :format(best.kind == 'shine' and 'Schuhputzer' or 'Zeitungsjunge', best.label, tonumber(d.bonus) or 1), 'info', 15000)
    SetTimeout(600000, function() removeBlip(hintBlip) hintBlip = nil end)
end)

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------
RegisterCommand(Config.Commands.Licenses, function() openView('myPapers', 'papers', nil) end, false)
RegisterCommand(Config.Commands.Office, function() openView('officeTools', 'office', nil) end, false)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('civ:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

--- NUI blendet sich fuer eine laengere Taetigkeit aus (Fortschritt bleibt sichtbar), Fokus freigeben
RegisterNUICallback('civ:hide', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterNUICallback('civ:closest', function(_, cb)
    local sid, dist = RM.GetClosestPlayer(3.5)
    cb({ ok = sid ~= nil, data = sid or 'no_player_near', extra = dist })
end)

CreateThread(function()
    while true do
        if st.anchor and RM.NUI.IsOpen() then
            local ped = PlayerPedId()
            if #(GetEntityCoords(ped) - st.anchor) > Config.InteractRadius + 5.0 or IsEntityDead(ped) then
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
    if res ~= RM.Resource then return end
    for _, h in ipairs(blips) do removeBlip(h) end
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    for _, id in pairs(dynPoints.litter) do RM.Points.Remove(id) end
    for _, id in pairs(dynPoints.buskers) do RM.Points.Remove(id) end
    clearTaskMarker()
    clearTourMarker()
    removeBlip(hintBlip)
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
    if st.progress and not st.progress.passive then ClearPedTasks(PlayerPedId()) end
end)
