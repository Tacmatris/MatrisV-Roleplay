--[[
    rm_tournaments :: server/race.lua
    Rennen: alle Teilnehmer am Start (Startkreis), Countdown, dann verfolgt der Server alle 500 ms die Positionen:
    Kontrollpunkte in Reihenfolge, Zielzeit mit Serveruhr, Geschwindigkeits-Plausibilitaet (Teleport/Fahrzeug = Disqualifikation),
    Fruehstart (Startkreis vor dem Startschuss verlassen) = Disqualifikation, Zeitlimit und Verbindungsabbruch = ohne Wertung.
    Der Client zeigt nur den naechsten Kontrollpunkt an; er meldet nichts.
]]

Race = {}
local R = Race
local T = Tourn
local C = Config
local L = TournLogic
local RES = GetCurrentResourceName()

local function summary(run)
    local list = {}
    for eid, p in pairs(run.p) do
        local e = T.EntryById(run.t, eid)
        list[#list + 1] = { name = e and e.name or '?', cp = p.next - 1, of = #run.c.checkpoints, time = p.time, state = p.dq and 'dq' or (p.dnf and 'dnf' or (p.time and 'finished' or 'racing')) }
    end
    table.sort(list, function(a, b)
        if (a.time ~= nil) ~= (b.time ~= nil) then return a.time ~= nil end
        if a.time and b.time then return a.time < b.time end
        return a.cp > b.cp
    end)
    return { kind = 'race', started = GetGameTimer() >= run.goAt, standings = list }
end

local function near(run, src) return RM.IsNear(src, run.c.start, 80.0) end

local function send(run, eid, event, payload)
    local p = run.p[eid]
    local s = p and T.SrcOf(p.cid)
    if s then TriggerClientEvent(RES .. ':' .. event, s, payload) end
end

local function disqualify(run, eid, why)
    local p = run.p[eid]
    if not p or p.dq or p.time then return end
    p.dq, p.why = true, why
    send(run, eid, 'raceEnd', { tid = run.t.id, label = ('Disqualifiziert: %s'):format(why) })
    T.Audit(T.SrcOf(p.cid), 'race_dq', { tournament = run.t.id, entry = eid, why = why }, 2)
end

local function results(run)
    local out = {}
    for eid, p in pairs(run.p) do
        out['e' .. eid] = { result = p.time, dq = p.dq or nil, dnf = (not p.time and not p.dq) or nil,
            detail = p.dq and ('disqualifiziert: ' .. tostring(p.why)) or (p.time and ('%d:%05.2f'):format(p.time // 60000, (p.time % 60000) / 1000) or ('ohne Wertung' .. (p.why and (': ' .. p.why) or ''))) }
    end
    return out
end

function R.Start(t, c, refSrc)
    local run = { t = t, c = c, course = c.id, p = {}, goAt = GetGameTimer() + C.Tournament.CountdownSeconds * 1000, deadline = 0, Summary = summary, Near = near, Disqualify = disqualify }
    run.deadline = run.goAt + c.maxMinutes * 60000
    local present = 0
    for _, e in ipairs(t.entries) do
        local s = T.SrcOf(e.cid)
        local p = { cid = e.cid, next = 1 }
        if s and RM.IsNear(s, c.start, c.startRadius) then present = present + 1 else p.dnf, p.why = true, 'nicht am Start' end
        run.p[e.id] = p
    end
    if present < 2 then return false, 'too_few_present' end
    T.Runs[t.id] = run
    for eid, p in pairs(run.p) do
        if not p.dnf then
            send(run, eid, 'race', { tid = t.id, title = t.title, course = c.id, goIn = C.Tournament.CountdownSeconds * 1000, next = 1 })
        else
            send(run, eid, 'raceEnd', { tid = t.id, label = 'Ihr wart nicht am Start - ohne Wertung.' })
        end
    end
    for _, id in ipairs(RM.GetPlayersInRadius(c.start, 60.0) or {}) do
        if id ~= refSrc then RM.Notify(id, ('%s: Startschuss in %d Sekunden!'):format(t.title, C.Tournament.CountdownSeconds), 'info', 6000) end
    end
    CreateThread(function() R.Loop(run) end)
    return true
end

function R.Loop(run)
    local t, c = run.t, run.c
    while T.Runs[t.id] == run and t.status == 'running' do
        Wait(500)
        local now = GetGameTimer()
        local active = 0
        for eid, p in pairs(run.p) do
            if not p.dnf and not p.dq and not p.time then
                local s = T.SrcOf(p.cid)
                local ped = s and GetPlayerPed(s)
                if not s or not ped or ped == 0 then
                    p.dnf, p.why = true, 'Verbindung verloren'
                else
                    local pos = GetEntityCoords(ped)
                    if now < run.goAt then
                        if #(pos - c.start) > c.startRadius + 2.0 then disqualify(run, eid, 'Fruehstart') end
                    else
                        if not L.SpeedOk(p.prev, pos, now - (p.prevT or now), c.maxSpeed) then
                            disqualify(run, eid, 'unmoegliche Geschwindigkeit')
                        else
                            local nx = L.CheckpointStep(pos, c.checkpoints, p.next)
                            if nx ~= p.next then
                                p.next = nx
                                if nx > #c.checkpoints then
                                    p.time = now - run.goAt
                                    send(run, eid, 'raceEnd', { tid = t.id, label = ('Im Ziel! Zeit %d:%05.2f'):format(p.time // 60000, (p.time % 60000) / 1000) })
                                else
                                    send(run, eid, 'raceCp', { tid = t.id, next = nx })
                                end
                            end
                        end
                    end
                    p.prev, p.prevT = pos, now
                    if not p.dq and not p.time then active = active + 1 end
                end
            end
        end
        if now >= run.deadline then
            for eid, p in pairs(run.p) do
                if not p.time and not p.dq and not p.dnf then
                    p.dnf, p.why = true, 'Zeitlimit'
                    send(run, eid, 'raceEnd', { tid = t.id, label = 'Zeitlimit erreicht - ohne Wertung.' })
                end
            end
            active = 0
        end
        if active == 0 and now >= run.goAt then
            T.RunFinished(t, results(run))
            return
        end
    end
end
