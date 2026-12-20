--[[
    rm_doctor :: client/main.lua
    Darstellung + Eingabe + Schadens-Hinweise. Der Client entscheidet nichts: Verletzungen, Heilung, Material,
    Rechte und Abstaende prueft der Server. Schleifen mit Wait(0) laufen nur, solange sie gebraucht werden
    (Fortschritt mit Abbruch-Taste, Beinbruch, Zustimmungs-Abfrage).
]]

local profile = {}
local injuries = {}
local zones, points, blips, threads = {}, {}, {}, {}
local progress = nil
local myBag = ('player:%d'):format(GetPlayerServerId(PlayerId()))

local REASONS = {
    too_far = 'Zu weit entfernt.', invalid_target = 'Niemand in der Naehe.', self = 'Nicht an dir selbst.',
    target_not_loaded = 'Diese Person ist nicht bereit.', not_ready = 'Das Arzt-System startet noch.',
    no_capability = 'Dazu bist du nicht befugt.', not_on_duty = 'Du bist nicht im Dienst.',
    outside_jurisdiction = 'Ausserhalb deiner Zustaendigkeit.', mentor_required = 'Dazu brauchst du deinen Ausbilder in der Naehe.',
    target_immune = 'Diese Person geniesst Immunitaet.', quota_exhausted = 'Kontingent fuer heute erschoepft.',
    skill_failed = 'Die Hand hat gezittert - der Eingriff ist misslungen.', consent_denied = 'Der Patient lehnt ab.',
    consent_pending = 'Der Patient wird gerade schon gefragt.', consent_required = 'Zuerst untersuchen (Zustimmung des Patienten).',
    injury_not_found = 'Diese Verletzung ist bereits versorgt.', untreatable = 'So nicht behandelbar.', unknown_injury = 'Unbekannte Verletzung.',
    clinic_required = 'Das geht nur in einer Praxis.', missing_items = 'Dir fehlt Material.', busy = 'Es laeuft bereits eine Behandlung.',
    cancelled = 'Abgebrochen.', moved = 'Abgebrochen - du hast dich bewegt.', target_left = 'Der Patient ist weg.',
    target_alive = 'Die Person lebt.', target_dead = 'Nicht moeglich, solange du bewusstlos bist.', revive_failed = 'Wiederbelebung fehlgeschlagen.',
    not_at_desk = 'Nur am Schalter einer Praxis.', doctors_available = 'Ein Arzt ist im Dienst - bitte /arzt rufen.',
    nothing_to_treat = 'Dir fehlt nichts.', npc_disabled = 'Derzeit keine Behandlung am Schalter.', cooldown = 'Bitte kurz warten.',
    rate_limited = 'Bitte kurz warten.', price_changed = 'Der Preis hat sich geaendert.', insufficient_funds = 'Nicht genug Bargeld.',
    payment_failed = 'Bezahlung fehlgeschlagen.', timeout = 'Keine Antwort.', signoff_requested = 'Gegenzeichnung angefragt - warte auf Freigabe.',
    signoff_invalid = 'Freigabe ungueltig oder abgelaufen.', jobs_unavailable = 'Job-System nicht verfuegbar.',
    no_death = 'Kein passender Todesfall verzeichnet.', already_examined = 'Bereits obduziert.', already_certified = 'Totenschein bereits ausgestellt.',
    was_revived = 'Die Person wurde wiederbelebt.', cannot_carry = 'Du kannst das Dokument nicht tragen.', document_failed = 'Dokument fehlgeschlagen.',
    implausible = 'Nicht moeglich.', invalid_args = 'Angaben unvollstaendig.',
}

local function reason(r, extra)
    local msg = REASONS[r] or ('Nicht moeglich (' .. tostring(r) .. ').')
    if r == 'missing_items' and type(extra) == 'table' and #extra > 0 then msg = msg .. ' (' .. table.concat(extra, ', ') .. ')' end
    return msg
end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

--- Lange Server-Aufrufe (Zustimmung, Skill-Check, getaktete Behandlung)
local function longCall(name, okMsg, ...)
    local ok, data, extra = RM.TriggerCallbackTimeout('rm_doctor:' .. name, 90000, ...)
    if ok then
        if okMsg then RM.Notify(type(okMsg) == 'function' and okMsg(data) or okMsg, 'success') end
    else
        RM.Notify(reason(data, extra), data == 'signoff_requested' and 'info' or 'error', 7000)
    end
    return ok, data, extra
end

local function serverIdOfPed(ped)
    if not ped or ped == 0 or not IsPedAPlayer(ped) then return nil end
    local idx = NetworkGetPlayerIndexFromPed(ped)
    if not idx or idx == -1 then return nil end
    return GetPlayerServerId(idx)
end

local function closest()
    local id = RM.GetClosestPlayer(Config.ActionDistance)
    if not id then RM.Notify(reason('invalid_target'), 'error') end
    return id
end

local function pedDead(ped, sid)
    if IsEntityDead(ped) or IsPedDeadOrDying(ped, true) then return true end
    local st = sid and Player(sid).state or LocalPlayer.state
    if st then
        if st.rm_dead == true then return true end
        for _, k in ipairs(Config.DeadStateKeys) do if st[k] == true then return true end end
    end
    return false
end

---------------------------------------------------------------------------
-- Profil (welche Optionen angezeigt werden)
---------------------------------------------------------------------------
local refreshPending = false
local function refreshProfile()
    if refreshPending then return end
    refreshPending = true
    SetTimeout(750, function()
        refreshPending = false
        local ok, data = RM.TriggerCallback('rm_doctor:profile')
        if ok and type(data) == 'table' then profile = data end
    end)
end
RegisterNetEvent('rm:playerLoaded', refreshProfile)
RegisterNetEvent('rm_job_creator:state', refreshProfile)

---------------------------------------------------------------------------
-- Verletzungen (vom Server) + Auswirkungen
---------------------------------------------------------------------------
local function sev(kind)
    local s = 0
    for _, i in ipairs(injuries) do if i.kind == kind and i.severity > s then s = i.severity end end
    return s
end

local lastHealth, drainUntil = nil, 0

local function drain(ped, amount, minHealth)
    local h = GetEntityHealth(ped)
    if h <= minHealth then return end
    local nh = math.max(minHealth, h - amount)
    drainUntil = GetGameTimer() + 1200        -- eigener Abzug ist kein neuer Schaden
    SetEntityHealth(ped, nh, 0)
    lastHealth = nh
end

local function effectsLoop()
    if threads.effects then return end
    threads.effects = true
    CreateThread(function()
        local E = Config.Injury.Effects
        local nextBleed = GetGameTimer() + E.bleeding.IntervalMs
        local nextPoison = GetGameTimer() + E.poison.IntervalMs
        local nextIll = GetGameTimer() + E.illness.IntervalMs
        while sev('bleeding') > 0 or sev('poison') > 0 or sev('illness') >= E.illness.BlurFrom do
            Wait(1000)
            local ped = PlayerPedId()
            if not pedDead(ped) then
                local now = GetGameTimer()
                if now >= nextBleed then
                    nextBleed = now + E.bleeding.IntervalMs
                    local s = sev('bleeding')
                    if s > 0 then drain(ped, s * E.bleeding.DrainPerSeverity, E.bleeding.MinHealth) end
                end
                if now >= nextPoison then
                    nextPoison = now + E.poison.IntervalMs
                    local s = sev('poison')
                    if s > 0 then drain(ped, s * E.poison.DrainPerSeverity, E.poison.MinHealth) end
                end
                if now >= nextIll then
                    nextIll = now + E.illness.IntervalMs
                    if sev('illness') >= E.illness.BlurFrom then RM.Notify('Dir ist elend zumute - du solltest einen Arzt aufsuchen.', 'warning') end
                end
            end
        end
        threads.effects = nil
    end)
end

local function fractureLoop()
    if threads.fracture then return end
    threads.fracture = true
    CreateThread(function()
        while sev('fracture') >= Config.Injury.Effects.fracture.NoSprintFrom do
            Wait(0)
            DisableControlAction(0, 0x8FFC75D6, true)   -- INPUT_SPRINT
            DisableControlAction(0, 0xD9D0E1C0, true)   -- INPUT_JUMP
        end
        threads.fracture = nil
    end)
end

RegisterNetEvent('rm_doctor:injuries', function(list)
    injuries = type(list) == 'table' and list or {}
    for _, i in ipairs(injuries) do i.severity = tonumber(i.severity) or 1 end
    effectsLoop()
    fractureLoop()
end)

---------------------------------------------------------------------------
-- Schadens-Hinweise + Tod (Abfrage alle 500 ms, Meldung gebuendelt)
---------------------------------------------------------------------------
local HINT_RANK = { gun = 5, fire = 4, melee = 3, animal = 3, fall = 2, other = 1 }
local pending, pendingHint, pendingBone, pendingAt = 0, nil, nil, 0
local lastFallAt, wasDead = 0, false

local function detectBone(ped)
    local ok, hit, bone = pcall(GetPedLastDamageBone, ped)
    if not ok or not hit then return 'body' end
    for group, ids in pairs(Config.BoneGroups) do
        for _, id in ipairs(ids) do if id == bone then return group end end
    end
    return 'body'
end

local function detectHint(ped)
    if IsEntityOnFire(ped) then return 'fire' end
    local ok, r = pcall(function()
        if HasEntityBeenDamagedByWeapon(ped, 0, 1) then return 'melee' end   -- 1 = beliebige Nahkampfwaffe
        if HasEntityBeenDamagedByWeapon(ped, 0, 2) then return 'gun' end     -- 2 = beliebige Waffe
        return nil
    end)
    if ok and r then
        pcall(Citizen.InvokeNative, 0xAC678E40BE7C74D2, ped)                 -- CLEAR_ENTITY_LAST_WEAPON_DAMAGE
        return r
    end
    if GetGameTimer() - lastFallAt < 2500 then return 'fall' end
    return 'other'
end

local function flush()
    local delta, hint, bone = pending, pendingHint or 'other', pendingBone or 'body'
    pending, pendingHint, pendingBone, pendingAt = 0, nil, nil, 0
    if delta < Config.Injury.MinDelta then return end
    CreateThread(function() RM.TriggerCallback('rm_doctor:reportDamage', hint, math.floor(delta), bone) end)
end

local function onDeath(ped)
    if pending > 0 then flush() end
    local okC, cause = pcall(GetPedCauseOfDeath, ped)
    SetTimeout(1000, function()
        RM.TriggerCallback('rm_doctor:died', okC and cause or 0)
    end)
end

CreateThread(function()
    while GetResourceState('rm_core_bridge') ~= 'started' do Wait(500) end
    while true do
        Wait(500)
        if LocalPlayer.state.rm_cid then
            local ped = PlayerPedId()
            local dead = pedDead(ped)
            if dead and not wasDead then
                wasDead = true
                onDeath(ped)
            elseif not dead and wasDead then
                wasDead = false
                lastHealth = nil
                SetTimeout(1500, function() RM.TriggerCallback('rm_doctor:alive') end)
            end
            if not dead then
                if IsPedFalling(ped) or IsPedRagdoll(ped) then lastFallAt = GetGameTimer() end
                local h = GetEntityHealth(ped)
                if lastHealth and h < lastHealth and GetGameTimer() > drainUntil then
                    pending = pending + (lastHealth - h)
                    local hint = detectHint(ped)
                    if not pendingHint or HINT_RANK[hint] > HINT_RANK[pendingHint] then pendingHint = hint end
                    if not pendingBone or pendingBone == 'body' then pendingBone = detectBone(ped) end
                    if pendingAt == 0 then pendingAt = GetGameTimer() end
                end
                lastHealth = h
                if pending > 0 and GetGameTimer() - pendingAt > 1500 then flush() end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Fortschritt (Behandlung) - Abbruch mit [X]
---------------------------------------------------------------------------
local SCENARIO = {
    treat = 'WORLD_HUMAN_CROUCH_INSPECT', surgery = 'WORLD_HUMAN_CROUCH_INSPECT', revive = 'WORLD_HUMAN_CROUCH_INSPECT',
    autopsy = 'WORLD_HUMAN_CROUCH_INSPECT',
}

local function playScenario(name)
    local sc = SCENARIO[name]
    if not sc then return end
    -- TASK_START_SCENARIO_IN_PLACE_HASH(ped, scenarioHash, duration, playEnterAnim, p4, p5, p6)
    pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(sc), -1, true, false, false, false)
end

local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = 'Abbrechen', group = group })
        while progress and GetGameTimer() < progress.ends + 2000 do
            Wait(0)
            RM.Prompts.ShowGroup(group, progress.label or 'Behandlung')
            if RM.Prompts.Completed(cancel) then
                RM.TriggerCallback('rm_doctor:cancel')
                break
            end
        end
        RM.Prompts.Delete(cancel)
        threads.progress = nil
    end)
end

RegisterNetEvent('rm_doctor:progress', function(p)
    if type(p) ~= 'table' then return end
    local seconds = math.max(1, math.min(120, tonumber(p.seconds) or 5))
    progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Behandlung'), patient = p.patient == true }
    RM.NUI.Send('progress', { seconds = seconds, label = progress.label, patient = progress.patient })
    if not progress.patient then playScenario(p.anim) end
    progressLoop()
end)

RegisterNetEvent('rm_doctor:progressEnd', function(ok)
    local wasPatient = progress and progress.patient
    progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    if not wasPatient then ClearPedTasks(PlayerPedId()) end
end)

---------------------------------------------------------------------------
-- Fragen des Servers (Zustimmung / Rechnung) - RedM-Prompts, kein NUI-Fokus
---------------------------------------------------------------------------
local asking = false
local function askPrompt(title, yesLabel, noLabel)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = yesLabel, group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = noLabel, group = group })
    RM.Notify(('%s - [G] %s / [X] %s'):format(title, yesLabel, noLabel), 'info', Config.ConsentTimeoutMs)
    local deadline = GetGameTimer() + Config.ConsentTimeoutMs - 500
    local answer = false
    while GetGameTimer() < deadline do
        Wait(0)
        RM.Prompts.ShowGroup(group, title)
        if RM.Prompts.Completed(yes) then answer = true break end
        if RM.Prompts.Completed(no) then break end
    end
    RM.Prompts.Delete(yes)
    RM.Prompts.Delete(no)
    asking = false
    return answer
end

RM.OnServerRequest('rm_doctor:ask', function(req)
    req = type(req) == 'table' and req or {}
    return askPrompt(('%s bittet: %s'):format(tostring(req.doctor or 'Arzt'), tostring(req.text or 'Untersuchung')), 'Erlauben', 'Ablehnen')
end)

RM.OnServerRequest('rm_doctor:bill', function(req)
    req = type(req) == 'table' and req or {}
    return askPrompt(('Rechnung von %s: %s (%s)'):format(tostring(req.doctor or 'Arzt'), RM.FormatMoney(tonumber(req.amount) or 0),
        tostring(req.reason or '')), 'Jetzt bezahlen', 'Spaeter')
end)

---------------------------------------------------------------------------
-- Ansichten
---------------------------------------------------------------------------
local function openChart(sid)
    if RM.NUI.IsOpen() then return end
    local ok, data = longCall('chart', nil, sid)
    if ok then RM.NUI.Open('chart', data, true) end
end

local function openSelf()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_doctor:self')
    if not ok then return RM.Notify(reason(data), 'error') end
    RM.NUI.Open('self', data, true)
end

local function openBills()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_doctor:myBills')
    if not ok then return RM.Notify(reason(data), 'error') end
    RM.NUI.Open('bills', data, true)
end

local function openDesk()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_doctor:desk')
    if not ok then return RM.Notify(reason(data), 'error') end
    RM.NUI.Open('desk', data, true)
end

local function npcDoctor()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_doctor:npcQuote')
    if not ok then return RM.Notify(reason(data), 'error') end
    RM.NUI.Open('npc', data, true)
end

local Actions = {}
function Actions.revive(sid) longCall('revive', 'Wiederbelebt.', sid) end
function Actions.autopsy(sid)
    local ok, data = longCall('autopsy', 'Obduktion abgeschlossen - Bericht in deiner Tasche.', sid)
    if ok then RM.NUI.Open('report', data, true) end
end
function Actions.deathCertificate(sid) longCall('deathCertificate', 'Totenschein ausgestellt.', sid, false) end

-- Lange Handlungen aus der NUI: Fokus abgeben (Animation/Fortschritt sichtbar), danach Akte neu oeffnen
RegisterNUICallback('doctor:action', function(body, cb)
    cb({ ok = true })
    body = type(body) == 'table' and body or {}
    local kind, target, id = body.kind, tonumber(body.target), tonumber(body.id)
    RM.NUI.Close(true)
    CreateThread(function()
        if kind == 'treat' and target and id then
            local ok, data = longCall('treat', 'Behandlung abgeschlossen.', target, id)
            if ok and type(data) == 'table' then RM.NUI.Open('chart', data, true) end
        elseif kind == 'revive' and target then
            Actions.revive(target)
        elseif kind == 'autopsy' and target then
            Actions.autopsy(target)
        elseif kind == 'deathCertificate' and target then
            Actions.deathCertificate(target)
        elseif kind == 'npc' then
            longCall('npcTreat', function(d) return ('Behandelt - %s bezahlt.'):format(RM.FormatMoney(d.fee)) end, tonumber(body.fee) or 0)
        end
    end)
end)

RegisterNUICallback('doctor:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Zielmenue an Spielern (ox_target) + Befehle
---------------------------------------------------------------------------
local function playerOption(name, label, icon, can, fn)
    return {
        name = 'rm_doctor:' .. name, label = label, icon = icon, distance = Config.ActionDistance,
        canInteract = function(entity)
            local sid = serverIdOfPed(entity)
            return sid ~= nil and can(sid, entity)
        end,
        onSelect = function(data)
            local sid = serverIdOfPed(data.entity)
            if sid then fn(sid) end
        end,
    }
end

local function setupTarget()
    if not useTarget() then return end
    exports.ox_target:addGlobalPlayer({
        playerOption('chart', 'Untersuchen', 'fa-solid fa-stethoscope', function() return profile.medic end, openChart),
        playerOption('revive', 'Wiederbeleben', 'fa-solid fa-heart-pulse',
            function(sid, ent) return profile.revive and pedDead(ent, sid) end, Actions.revive),
        playerOption('autopsy', 'Leichenschau', 'fa-solid fa-book-skull',
            function(sid, ent) return profile.autopsy and pedDead(ent, sid) end, Actions.autopsy),
        playerOption('deathcert', 'Totenschein ausstellen', 'fa-solid fa-cross',
            function(sid, ent) return profile.deathCertificate and pedDead(ent, sid) end, Actions.deathCertificate),
    })
end

local CMD = Config.Commands
RegisterCommand(CMD.Chart, function() local s = closest() if s then openChart(s) end end, false)
RegisterCommand(CMD.Self, openSelf, false)
RegisterCommand(CMD.Bills, openBills, false)

---------------------------------------------------------------------------
-- Praxen: Schalter + Lager, Karten-Symbole
---------------------------------------------------------------------------
local function clinicActions(id)
    return {
        desk = {
            { label = 'Behandlung am Schalter', fn = npcDoctor },
            { label = 'Arztrechnungen bezahlen', fn = openBills },
            { label = 'Praxisbuch', can = function() return profile.medic end, fn = openDesk },
        },
        storage = {
            { label = 'Praxislager oeffnen', can = function() return profile.storage end, fn = function()
                TriggerServerEvent('rm_core_bridge:openStash', { stash = 'rm_doctor_storage_' .. id })
            end },
        },
    }
end

local KIND_ICON = { desk = 'fa-solid fa-house-medical', storage = 'fa-solid fa-box-open' }
local KIND_LABEL = { desk = 'Schalter', storage = 'Lager' }

local menuActions
local function openMenu(title, list)
    if RM.NUI.IsOpen() then return end
    local items, fns = {}, {}
    for _, a in ipairs(list) do
        if not a.can or a.can() then
            items[#items + 1] = a.label
            fns[#fns + 1] = a.fn
        end
    end
    if #fns == 0 then return end
    if #fns == 1 then return fns[1]() end
    menuActions = fns
    RM.NUI.Open('menu', { title = title, items = items }, true)
end

RegisterNUICallback('doctor:menu', function(body, cb)
    cb({ ok = true })
    local fn = menuActions and menuActions[tonumber(type(body) == 'table' and body.index) or 0]
    menuActions = nil
    RM.NUI.Close(true)
    if fn then CreateThread(fn) end
end)

local function addBlip(cl)
    -- BLIP_ADD_FOR_COORDS(blipHash, x, y, z)
    local blip = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, cl.desk.x, cl.desk.y, cl.desk.z)
    SetBlipSprite(blip, GetHashKey(Config.BlipSprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, blip, cl.label) -- _SET_BLIP_NAME
    blips[#blips + 1] = blip
end

local function setupClinics()
    for id, cl in pairs(Config.Clinics) do
        if cl.blip then addBlip(cl) end
        for kind, list in pairs(clinicActions(id)) do
            local coords = cl[kind]
            if coords then
                if useTarget() then
                    local options = {}
                    for i, a in ipairs(list) do
                        options[#options + 1] = {
                            name = ('rm_doctor:%s:%s:%d'):format(id, kind, i), label = a.label, icon = KIND_ICON[kind],
                            distance = Config.DeskRadius + 0.5,
                            canInteract = a.can and function() return a.can() == true end or nil,
                            onSelect = function() a.fn() end,
                        }
                    end
                    zones[#zones + 1] = exports.ox_target:addSphereZone({
                        name = ('rm_doctor:%s:%s'):format(id, kind), coords = coords, radius = 1.0, options = options,
                    })
                else
                    points[#points + 1] = RM.Points.Add({
                        coords = coords, radius = Config.DeskRadius, title = cl.label, label = KIND_LABEL[kind], key = RM.Keys.E,
                        canUse = function()
                            for _, a in ipairs(list) do if not a.can or a.can() then return true end end
                            return false
                        end,
                        onUse = function() openMenu(cl.label .. ' - ' .. KIND_LABEL[kind], list) end,
                    })
                end
            end
        end
    end
    if not useTarget() then RM.Points.Start() end
end

---------------------------------------------------------------------------
-- Quarantaene-Anzeige (NUI ohne Fokus)
---------------------------------------------------------------------------
RegisterNetEvent('rm_doctor:quarantine', function(info)
    if type(info) ~= 'table' then return end
    RM.NUI.Send('quarantine', { seconds = tonumber(info.seconds) or 0, reason = info.reason, clinic = info.clinic })
end)
RegisterNetEvent('rm_doctor:quarantineEnd', function() RM.NUI.Send('quarantineEnd', {}) end)

---------------------------------------------------------------------------
-- Start / Stop
---------------------------------------------------------------------------
CreateThread(function()
    while GetResourceState('rm_core_bridge') ~= 'started' do Wait(500) end
    setupTarget()
    setupClinics()
    refreshProfile()
    wasDead = pedDead(PlayerPedId())
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    progress = nil
    injuries = {}
    if useTarget() then
        pcall(function() exports.ox_target:removeGlobalPlayer() end)
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
    for _, p in ipairs(points) do RM.Points.Remove(p) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
