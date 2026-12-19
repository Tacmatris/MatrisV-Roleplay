--[[
    rm_job_creator :: client/main.lua
    Befehle, NUI-Steuerung, Einstellungs-Angebote, Skill-Checks.
    Der Client entscheidet nichts: Alle Aktionen laufen ueber Server-Callbacks (rm:call-Proxy aus lib/client.lua).
]]

local JobState = { active = nil, memberships = {}, delegations = {} }
local pendingHire = nil      -- { promise, timeoutAt }
local pendingSkill = nil     -- promise
local VIEW = 'jobcreator'

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
local REASONS = {
    rate_limited = 'Zu viele Anfragen - bitte kurz warten.', not_loaded = 'Charakter noch nicht geladen.',
    no_permission = 'Keine Berechtigung.', no_job = 'Du hast keinen Beruf.', cooldown = 'Bitte kurz warten.',
    timeout = 'Server antwortet nicht.', not_in_duty_zone = 'Dienstbeginn nur im Dienstgebiet moeglich.',
    weather_forbidden = 'Bei diesem Wetter ist kein Dienst moeglich.', suspended = 'Du bist suspendiert.',
    undercover_disabled = 'Undercover ist fuer diesen Beruf nicht freigegeben.',
}

local function reasonText(r)
    return REASONS[r] or tostring(r or 'Unbekannter Fehler')
end

local function openUi(view, data)
    RM.NUI.Open(VIEW, { view = view, data = data, state = JobState, commands = Config.Commands }, true)
end

local function fetchAndOpen(view, cbName, ...)
    local ok, data = RM.TriggerCallback(cbName, ...)
    if not ok then
        RM.Notify(reasonText(data), 'error')
        return
    end
    openUi(view, data)
end

--- Spieler in der Naehe (Server-ID + Charaktername aus repliziertem State-Bag)
local function nearbyPlayers(radius)
    local out = {}
    local myC = GetEntityCoords(PlayerPedId())
    for _, pid in ipairs(GetActivePlayers()) do
        if pid ~= PlayerId() then
            local ped = GetPlayerPed(pid)
            local d = #(myC - GetEntityCoords(ped))
            if d <= radius then
                local sid = GetPlayerServerId(pid)
                local st = Player(sid).state
                out[#out + 1] = { id = sid, name = st and st.rm_name or ('Fremder #' .. sid), dist = math.floor(d * 10 + 0.5) / 10 }
            end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return out
end

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------
RegisterCommand(Config.Commands.MyJobs, function()
    if RM.NUI.IsOpen() then return end
    fetchAndOpen('jobs', 'rm_job_creator:myJobs')
end, false)

RegisterCommand(Config.Commands.Duty, function()
    local ok, res = RM.TriggerCallback('rm_job_creator:toggleDuty')
    if ok then
        RM.Notify(res == 'on' and 'Dienst begonnen.' or 'Dienst beendet.', 'success')
    else
        RM.Notify(reasonText(res), 'error')
    end
end, false)

RegisterCommand(Config.Commands.Signoffs, function()
    if RM.NUI.IsOpen() then return end
    fetchAndOpen('signoff', 'rm_job_creator:myJobs')
end, false)

RegisterCommand(Config.Commands.Boss, function(_, args)
    if RM.NUI.IsOpen() then return end
    local jobKey = args[1]
    if not jobKey then
        for _, m in ipairs(JobState.memberships or {}) do
            if m.isBoss then jobKey = m.name break end
        end
        jobKey = jobKey or (JobState.active and JobState.active.name)
    end
    if not jobKey or jobKey == 'unemployed' then
        RM.Notify('Kein Beruf mit Leitungsrechten gefunden.', 'error')
        return
    end
    fetchAndOpen('boss', 'rm_job_creator:bossData', jobKey)
end, false)

RegisterCommand(Config.Commands.Admin, function()
    if RM.NUI.IsOpen() then return end
    fetchAndOpen('admin', 'rm_job_creator:adminList')
end, false)

CreateThread(function()
    Wait(2000)
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.MyJobs, 'Deine Berufe, Dienst und Rechte')
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.Duty, 'Dienst beginnen/beenden (Hauptberuf)')
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.Signoffs, 'Offene Gegenzeichnungen')
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.Boss, 'Leitung: Personal, Kasse, Vertraege', { { name = 'job', help = 'Job-Schluessel (optional)' } })
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.Admin, 'Job-Creator (Admin)')
end)

---------------------------------------------------------------------------
-- NUI-Callbacks (lokal, ohne Server-Rechte)
---------------------------------------------------------------------------
RegisterNUICallback('nearbyPlayers', function(body, cb)
    local r = tonumber(type(body) == 'table' and body.radius) or Config.Hire.MaxDistance
    cb({ ok = true, data = nearbyPlayers(math.min(math.max(r, 1.0), 15.0)) })
end)

RegisterNUICallback('myCoords', function(_, cb)
    local c = GetEntityCoords(PlayerPedId())
    cb({ ok = true, data = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100 } })
end)

RegisterNUICallback('hireAnswer', function(body, cb)
    if pendingHire then
        local p = pendingHire
        pendingHire = nil
        p.promise:resolve(type(body) == 'table' and body.accept == true)
    end
    cb({ ok = true })
end)

RegisterNUICallback('skillResult', function(body, cb)
    if pendingSkill then
        local p = pendingSkill
        pendingSkill = nil
        local keys = {}
        if type(body) == 'table' and type(body.keys) == 'table' then
            for i = 1, math.min(#body.keys, 16) do
                if type(body.keys[i]) == 'string' then keys[i] = body.keys[i]:upper():sub(1, 1) end
            end
        end
        p:resolve(keys)
    end
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Server-Anfragen
---------------------------------------------------------------------------
local function restoreFocus()
    if RM.NUI.IsOpen() then SetNuiFocus(true, true) else SetNuiFocus(false, false) end
end

RM.OnServerRequest('rm_job_creator:hireOffer', function(offer)
    if pendingHire then return false end
    if type(offer) ~= 'table' then return false end
    local p = promise.new()
    pendingHire = { promise = p }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'hireOffer', data = offer, timeoutSec = Config.Hire.OfferTimeoutSec })
    SetTimeout(Config.Hire.OfferTimeoutSec * 1000, function()
        if pendingHire and pendingHire.promise == p then
            pendingHire = nil
            SendNUIMessage({ action = 'hireOfferClose' })
            p:resolve(false)
        end
    end)
    local accepted = Citizen.Await(p)
    SendNUIMessage({ action = 'hireOfferClose' })
    restoreFocus()
    return accepted == true
end)

RM.OnServerRequest('rm_job_creator:skillCheck', function(req)
    if pendingSkill or type(req) ~= 'table' or type(req.sequence) ~= 'table' then return { keys = {} } end
    local p = promise.new()
    pendingSkill = p
    -- Tastatur an NUI, kein Mauszeiger; Spielsteuerung ist waehrenddessen blockiert (kurz)
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'skillCheck', data = { sequence = req.sequence, windowMs = req.windowMs } })
    local total = #req.sequence * (tonumber(req.windowMs) or 1500) + 3000
    SetTimeout(total, function()
        if pendingSkill == p then
            pendingSkill = nil
            SendNUIMessage({ action = 'skillCheckClose' })
            p:resolve({})
        end
    end)
    local keys = Citizen.Await(p)
    SendNUIMessage({ action = 'skillCheckClose' })
    restoreFocus()
    return { keys = keys }
end)

---------------------------------------------------------------------------
-- Server-Events
---------------------------------------------------------------------------
RegisterNetEvent('rm_job_creator:state', function(state)
    if type(state) ~= 'table' then return end
    JobState = state
    if RM.NUI.IsOpen() then RM.NUI.Send('state', JobState) end
end)

RegisterNetEvent('rm_job_creator:signoffNew', function(view)
    if RM.NUI.IsOpen() then RM.NUI.Send('signoffNew', view) end
end)

RegisterNetEvent('rm_job_creator:signoffClosed', function(id)
    if RM.NUI.IsOpen() then RM.NUI.Send('signoffClosed', id) end
end)

RegisterNetEvent('rm_job_creator:flagNew', function(info)
    if type(info) ~= 'table' then return end
    RM.Notify(('Neues Audit-Flag (%s): %s'):format(tostring(info.job), tostring(info.flag)), 'warning', 8000)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if pendingHire then pendingHire.promise:resolve(false) pendingHire = nil end
    if pendingSkill then pendingSkill:resolve({}) pendingSkill = nil end
    SetNuiFocus(false, false)
end)

---------------------------------------------------------------------------
-- Client-Exports (nur Anzeige; Rechte prueft ausschliesslich der Server)
---------------------------------------------------------------------------
exports('GetJob', function() return JobState.active end)
exports('GetMemberships', function() return JobState.memberships end)
exports('IsOnDuty', function()
    return JobState.active ~= nil and JobState.active.onDuty == true
end)
