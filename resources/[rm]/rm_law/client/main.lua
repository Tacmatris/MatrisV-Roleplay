--[[
    rm_law :: client/main.lua
    Darstellung + Eingabe. Der Client entscheidet nichts: Rechte, Abstaende und Zustaende prueft der Server.
    Das Profil (welche Optionen sichtbar sind) kommt vom Server und wird nur bei Dienst-/Jobwechsel erneuert.
]]

local profile = {}
local zones, points, threads = {}, {}, {}
local cuffed, escortedBy, jailInfo = false, nil, nil

local REASONS = {
    too_far = 'Zu weit entfernt.', invalid_target = 'Niemand in der Naehe.', self = 'Nicht an dir selbst.',
    target_not_loaded = 'Diese Person ist nicht bereit.', not_ready = 'Das Sheriff-System startet noch.',
    no_capability = 'Dazu bist du nicht befugt.', not_on_duty = 'Du bist nicht im Dienst.',
    outside_jurisdiction = 'Ausserhalb deiner Zustaendigkeit.', mentor_required = 'Dazu brauchst du deinen Ausbilder in der Naehe.',
    target_immune = 'Diese Person geniesst Immunitaet.', quota_exhausted = 'Kontingent fuer heute erschoepft.',
    level_exceeds_limit = 'Diese Durchsuchungsstufe ist dir nicht erlaubt.', amount_exceeds_limit = 'Betrag ueber deinem Limit.',
    minutes_exceeds_limit = 'So lange darfst du nicht einsperren.', signoff_requested = 'Gegenzeichnung angefragt - warte auf Freigabe.',
    signoff_invalid = 'Freigabe ungueltig oder abgelaufen.', consent_denied = 'Zustimmung verweigert.',
    consent_pending = 'Diese Person wird gerade schon gefragt.', missing_cuffs = 'Du hast keine Handschellen.',
    missing_key = 'Du hast keinen Handschellen-Schluessel.', cooldown = 'Bitte kurz warten.', rate_limited = 'Bitte kurz warten.',
    target_not_restrained = 'Die Person muss gefesselt sein.', already_escorting = 'Du fuehrst schon jemanden ab.',
    target_in_jail = 'Die Person sitzt in Haft.', not_at_station = 'Das geht nur in der Dienststelle.',
    not_at_desk = 'Bezahlen nur am Schalter einer Dienststelle.', not_at_armory = 'Nur an der Waffenkammer.',
    not_at_handover = 'Ablieferung nur am Gefangenen-Eingang.', already_jailed = 'Die Person sitzt bereits.',
    invalid_minutes = 'Ungueltige Haftdauer.', invalid_args = 'Angaben unvollstaendig.', no_bounty = 'Auf diese Person ist kein Kopfgeld ausgesetzt.',
    alive_required = 'Nur lebend abzuliefern.', same_account = 'Nicht erlaubt.', timeout = 'Keine Antwort.',
    inspection_required = 'Zuerst die Papiere pruefen.', document_not_found = 'Dokument nicht mehr vorhanden.',
    posse_full = 'Dein Aufgebot ist voll.', already_in_posse = 'Gehoert schon zu einem Aufgebot.',
    posse_expired = 'Dein Aufgebot ist beendet.', posse_leader_too_far = 'Dein Anfuehrer ist zu weit weg.',
    posse_leader_off_duty = 'Dein Anfuehrer ist nicht im Dienst.', posse_member_cannot_lead = 'Als Hilfssheriff kannst du kein Aufgebot bilden.',
    too_many_open_fines = 'Zu viele offene Bussgelder.', jobs_unavailable = 'Job-System nicht verfuegbar.',
}

local function reason(r) return REASONS[r] or ('Nicht moeglich (' .. tostring(r) .. ').') end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

--- Server-Callback mit Rueckmeldung. Lange Zeitgrenze, weil der Server ggf. auf die Zustimmung wartet.
local function act(name, okMsg, ...)
    local ok, data = RM.TriggerCallbackTimeout('rm_law:' .. name, Config.ConsentTimeoutMs + 10000, ...)
    if ok then
        if okMsg then RM.Notify(type(okMsg) == 'function' and okMsg(data) or okMsg, 'success') end
    else
        RM.Notify(reason(data), data == 'signoff_requested' and 'info' or 'error')
    end
    return ok, data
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

local function targetState(sid, key)
    local st = Player(sid).state
    return st and st[key]
end

local function charName(sid)
    local n = targetState(sid, 'rm_name')
    return type(n) == 'string' and n or ('#' .. tostring(sid))
end

---------------------------------------------------------------------------
-- Profil (Anzeige)
---------------------------------------------------------------------------
local refreshPending = false
local function refreshProfile()
    if refreshPending then return end
    refreshPending = true
    SetTimeout(750, function()
        refreshPending = false
        local ok, data = RM.TriggerCallback('rm_law:profile')
        if ok and type(data) == 'table' then profile = data end
    end)
end

RegisterNetEvent('rm:playerLoaded', refreshProfile)
RegisterNetEvent('rm_job_creator:state', refreshProfile)
AddStateBagChangeHandler('rm_posse', ('player:%d'):format(GetPlayerServerId(PlayerId())), function() refreshProfile() end)

---------------------------------------------------------------------------
-- Handlungen
---------------------------------------------------------------------------
local Actions = {}

function Actions.cuff(sid)
    act('cuff', function(d) return d.cuffed and 'Gefesselt.' or 'Fesseln geloest.' end, sid)
end

function Actions.escort(sid)
    act('escort', function(d) return d.escorted and 'Du fuehrst die Person ab.' or 'Abfuehren beendet.' end, sid)
end

function Actions.search(sid, level, warrantless)
    act('search', nil, sid, level, warrantless == true)
end

function Actions.documents(sid)
    local ok, data = act('documents', nil, sid)
    if ok then RM.NUI.Open('documents', data, true) end
end

function Actions.fine(sid)
    RM.NUI.Open('fine', { target = sid, name = charName(sid) }, true)
end

function Actions.jail(sid)
    RM.NUI.Open('sentence', { target = sid, max = Config.Jail.MaxMinutes, name = charName(sid) }, true)
end

function Actions.posse(sid)
    act('posseAdd', function(d) return ('Aufgebot: %d Hilfssheriff(s).'):format(d.members) end, sid)
end

function Actions.override(sid)
    act('overrideImmunity', 'Immunitaet aufgehoben.', sid)
end

function Actions.handover(sid)
    act('bountyHandover', function(d)
        if d.payout > 0 then return ('Kopfgeld kassiert: %s'):format(RM.FormatMoney(d.payout)) end
        return 'Gefangener uebergeben (keine Auszahlung im Dienst).'
    end, sid)
end

local function openRecords()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_law:dashboard')
    if not ok then return RM.Notify(reason(data), 'error') end
    RM.NUI.Open('records', data, true)
end

local function openMyFines()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_law:myFines')
    if not ok then return RM.Notify(reason(data), 'error') end
    RM.NUI.Open('myfines', data, true)
end

---------------------------------------------------------------------------
-- Zielmenue an Spielern (ox_target) + Befehle als Alternative
---------------------------------------------------------------------------
local function playerOption(name, label, icon, can, fn)
    return {
        name = 'rm_law:' .. name, label = label, icon = icon, distance = Config.ActionDistance,
        canInteract = function(entity)
            local sid = serverIdOfPed(entity)
            return sid ~= nil and can(sid)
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
        playerOption('cuff', 'Fesseln / Loesen', 'fa-solid fa-link', function() return profile.cuff end, Actions.cuff),
        playerOption('escort', 'Abfuehren', 'fa-solid fa-person-walking-arrow-right',
            function(sid) return profile.escort and targetState(sid, 'rm_cuffed') == true end, Actions.escort),
        playerOption('frisk', 'Abtasten', 'fa-solid fa-hand', function() return (profile.search or 0) >= 1 end,
            function(sid) Actions.search(sid, 1) end),
        playerOption('search', 'Taschen durchsuchen', 'fa-solid fa-magnifying-glass', function() return (profile.search or 0) >= 2 end,
            function(sid) Actions.search(sid, 2) end),
        playerOption('search4', 'Durchsuchen ohne Beschluss', 'fa-solid fa-triangle-exclamation', function() return profile.warrantless end,
            function(sid) Actions.search(sid, 2, true) end),
        playerOption('docs', 'Papiere pruefen', 'fa-solid fa-id-card', function() return profile.docs end, Actions.documents),
        playerOption('fine', 'Bussgeld ausstellen', 'fa-solid fa-file-invoice-dollar', function() return profile.fine end, Actions.fine),
        playerOption('jail', 'Einsperren', 'fa-solid fa-dungeon',
            function(sid) return profile.jail and targetState(sid, 'rm_cuffed') == true end, Actions.jail),
        playerOption('posse', 'Ins Aufgebot berufen', 'fa-solid fa-star', function() return profile.posse end, Actions.posse),
        playerOption('override', 'Immunitaet aufheben', 'fa-solid fa-scale-balanced', function() return profile.override end, Actions.override),
        playerOption('handover', 'Kopfgeld abliefern', 'fa-solid fa-sack-dollar',
            function(sid) return profile.handover and targetState(sid, 'rm_cuffed') == true end, Actions.handover),
    })
end

local C = Config.Commands
RegisterCommand(C.Records, openRecords, false)
RegisterCommand(C.MyFines, openMyFines, false)
RegisterCommand(C.Cuff, function() local s = closest() if s then Actions.cuff(s) end end, false)
RegisterCommand(C.Escort, function() local s = closest() if s then Actions.escort(s) end end, false)
RegisterCommand(C.Documents, function() local s = closest() if s then Actions.documents(s) end end, false)
RegisterCommand(C.Search, function(_, args)
    local s = closest()
    if not s then return end
    local level = tonumber(args[1]) == 1 and 1 or 2
    Actions.search(s, level, args[2] == 'ohne')
end, false)
RegisterCommand('aufgebot_verlassen', function() act('posseRemove', 'Du hast das Aufgebot verlassen.', false) end, false)

---------------------------------------------------------------------------
-- Zustimmung (Server fragt den Buerger) - RedM-Prompts, kein NUI-Fokus
---------------------------------------------------------------------------
local asking = false
RM.OnServerRequest('rm_law:ask', function(req)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = 'Zustimmen', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = 'Ablehnen', group = group })
    local title = ('%s bittet: %s'):format(tostring(req and req.officer or 'Sheriff'), tostring(req and req.text or 'Zustimmung'))
    RM.Notify(title .. ' - [G] zustimmen / [X] ablehnen', 'info', Config.ConsentTimeoutMs)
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
end)

---------------------------------------------------------------------------
-- Gefesselt: Steuerung sperren (Schleife laeuft NUR solange gefesselt)
---------------------------------------------------------------------------
local function setHandcuffs(on)
    local ped = PlayerPedId()
    Citizen.InvokeNative(0xDF1AF8B5D56542FA, ped, on, false) -- SET_ENABLE_HANDCUFFS
    if on then ClearPedTasks(ped) end
end

local function cuffLoop()
    if threads.cuff then return end
    threads.cuff = true
    CreateThread(function()
        local ped = PlayerPedId()
        local ticks = 0
        while cuffed do
            Wait(0)
            for _, ctrl in ipairs(Config.Cuff.DisabledControls) do DisableControlAction(0, ctrl, true) end
            ticks = ticks + 1
            if ticks >= 120 then
                ticks = 0
                if PlayerPedId() ~= ped then ped = PlayerPedId() setHandcuffs(true) end
            end
        end
        setHandcuffs(false)
        threads.cuff = nil
    end)
end

local myBag = ('player:%d'):format(GetPlayerServerId(PlayerId()))

AddStateBagChangeHandler('rm_cuffed', myBag, function(_, _, value)
    cuffed = value == true
    if cuffed then
        setHandcuffs(true)
        cuffLoop()
    end
end)

---------------------------------------------------------------------------
-- Abgefuehrt: an den Beamten anhaengen (eigener Ped -> nur dieser Client kann das)
---------------------------------------------------------------------------
local function detach()
    local ped = PlayerPedId()
    if IsEntityAttached(ped) then DetachEntity(ped, true, false) end
end

local function escortLoop()
    if threads.escort then return end
    threads.escort = true
    CreateThread(function()
        local attachedTo
        while escortedBy do
            local player = GetPlayerFromServerId(escortedBy)
            local officerPed = player ~= -1 and GetPlayerPed(player) or 0
            if officerPed ~= 0 and DoesEntityExist(officerPed) then
                if attachedTo ~= officerPed or not IsEntityAttached(PlayerPedId()) then
                    AttachEntityToEntity(PlayerPedId(), officerPed, 0, 0.35, 0.55, 0.0, 0.0, 0.0, 0.0,
                        false, false, false, true, 2, true, false, false)
                    attachedTo = officerPed
                end
            end
            Wait(500)
        end
        detach()
        threads.escort = nil
    end)
end

AddStateBagChangeHandler('rm_escorted_by', myBag, function(_, _, value)
    escortedBy = (type(value) == 'number' and value > 0) and value or nil
    if escortedBy then escortLoop() else detach() end
end)

---------------------------------------------------------------------------
-- Haft: Teleport + Restzeit-Anzeige (NUI ohne Fokus)
---------------------------------------------------------------------------
RegisterNetEvent('rm_law:jailed', function(info)
    if type(info) ~= 'table' or type(info.coords) ~= 'table' then return end
    jailInfo = info
    local ped = PlayerPedId()
    detach()
    SetEntityCoords(ped, info.coords.x + 0.0, info.coords.y + 0.0, info.coords.z + 0.0, false, false, false, false)
    RM.NUI.Send('jail', { seconds = info.seconds, reason = info.reason, station = info.station })
end)

RegisterNetEvent('rm_law:released', function()
    jailInfo = nil
    RM.NUI.Send('jailEnd', {})
end)

---------------------------------------------------------------------------
-- Dienststellen: Schalter, Waffenkammer, Asservaten, Gefangenen-Eingang
---------------------------------------------------------------------------
local function stationActions(id, st)
    return {
        desk = {
            { label = 'Dienstbuch', can = function() return profile.officer or profile.hunter end, fn = openRecords },
            { label = 'Bussgelder bezahlen', fn = openMyFines },
        },
        armory = {
            { label = 'Dienstausruestung empfangen', can = function() return profile.armory end, fn = function()
                local ok, d = act('equipmentIssue', nil)
                if ok then
                    local msg = #d.issued > 0 and ('Erhalten: ' .. table.concat(d.issued, ', ')) or 'Nichts Neues ausgegeben.'
                    if #d.skipped > 0 then
                        local s = {}
                        for _, x in ipairs(d.skipped) do s[#s + 1] = x.label .. ' (' .. x.why .. ')' end
                        msg = msg .. ' | Nicht ausgegeben: ' .. table.concat(s, ', ')
                    end
                    RM.Notify(msg, 'success', 9000)
                end
            end },
            { label = 'Dienstausruestung abgeben', fn = function()
                local ok, d = act('equipmentReturn', nil)
                if ok then
                    local msg = #d.returned > 0 and ('Abgegeben: ' .. table.concat(d.returned, ', ')) or 'Keine Dienstausruestung dabei.'
                    if #d.missing > 0 then msg = msg .. (' | %d Stueck fehlen noch (Dienstbuch).'):format(#d.missing) end
                    RM.Notify(msg, 'info', 9000)
                end
            end },
            { label = 'Waffenkammer oeffnen', can = function() return profile.armory end, fn = function()
                TriggerServerEvent('rm_core_bridge:openStash', { stash = 'rm_law_armory_' .. id })
            end },
        },
        evidence = {
            { label = 'Asservatenkammer oeffnen', can = function() return profile.evidence end, fn = function()
                TriggerServerEvent('rm_core_bridge:openStash', { stash = 'rm_law_evidence_' .. id })
            end },
        },
        handover = {
            { label = 'Gefangenen abliefern', can = function() return profile.handover end, fn = function()
                local s = closest()
                if s then Actions.handover(s) end
            end },
        },
    }
end

local KIND_ICON = { desk = 'fa-solid fa-book', armory = 'fa-solid fa-gun', evidence = 'fa-solid fa-box-archive', handover = 'fa-solid fa-handcuffs' }
local KIND_LABEL = { desk = 'Schalter', armory = 'Waffenkammer', evidence = 'Asservaten', handover = 'Gefangenen-Eingang' }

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

RegisterNUICallback('law:menu', function(body, cb)
    cb({ ok = true })
    local fn = menuActions and menuActions[tonumber(type(body) == 'table' and body.index) or 0]
    menuActions = nil
    RM.NUI.Close(true)
    if fn then CreateThread(fn) end
end)

local function setupStations()
    for id, st in pairs(Config.Stations) do
        for kind, list in pairs(stationActions(id, st)) do
            local coords = st[kind]
            if coords then
                if useTarget() then
                    local options = {}
                    for i, a in ipairs(list) do
                        options[#options + 1] = {
                            name = ('rm_law:%s:%s:%d'):format(id, kind, i), label = a.label, icon = KIND_ICON[kind],
                            distance = Config.StationRadius,
                            canInteract = a.can and function() return a.can() == true end or nil,
                            onSelect = function() a.fn() end,
                        }
                    end
                    zones[#zones + 1] = exports.ox_target:addSphereZone({
                        name = ('rm_law:%s:%s'):format(id, kind), coords = coords, radius = 1.0, options = options,
                    })
                else
                    -- Ein Prompt je Punkt; mehrere Moeglichkeiten -> kleines Auswahlmenue (Tastatur + Maus)
                    points[#points + 1] = RM.Points.Add({
                        coords = coords, radius = Config.StationRadius, title = st.label, label = KIND_LABEL[kind],
                        key = RM.Keys.E,
                        canUse = function()
                            for _, a in ipairs(list) do if not a.can or a.can() then return true end end
                            return false
                        end,
                        onUse = function() openMenu(st.label .. ' - ' .. KIND_LABEL[kind], list) end,
                    })
                end
            end
        end
    end
    if not useTarget() then RM.Points.Start() end
end

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('law:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Start / Stop
---------------------------------------------------------------------------
CreateThread(function()
    while GetResourceState('rm_core_bridge') ~= 'started' do Wait(500) end
    setupTarget()
    setupStations()
    refreshProfile()
    -- Zustaende nach Ressourcen-Neustart uebernehmen
    local st = LocalPlayer.state
    if st.rm_cuffed == true then cuffed = true setHandcuffs(true) cuffLoop() end
    if type(st.rm_escorted_by) == 'number' and st.rm_escorted_by > 0 then escortedBy = st.rm_escorted_by escortLoop() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    cuffed, escortedBy = false, nil
    setHandcuffs(false)
    detach()
    if useTarget() then
        pcall(function() exports.ox_target:removeGlobalPlayer() end)
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
    for _, p in ipairs(points) do RM.Points.Remove(p) end
end)
