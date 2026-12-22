--[[
    rm_tournaments :: server/shooting.lua
    Zielschiessen: Die Schuetzen treten nacheinander am Stand an. Der Server waehlt die Zielplaetze (Zufall) und gibt jedes Ziel
    fuer ein festes Zeitfenster frei (Ereignis an Schuetzen und Zuschauer, die es lokal aufstellen). Trifft der Schuetze, meldet
    sein Client den Einschlag; der Server prueft:
      - richtiger Schuetze, richtiges Ziel, Zeitfenster (mit Spielraum), jedes Ziel nur einmal, Mindestabstand zwischen Treffern,
      - Schuetze steht im Stand, Ziel ist weit genug entfernt, Einschlag liegt im Zielkreis, erlaubte Waffe in der Hand.
    Abgelehnte Meldungen werden gezaehlt; der Kampfrichter sieht sie und bestaetigt das Ergebnis (oder disqualifiziert).
]]

Shooting = {}
local SH = Shooting
local T = Tourn
local C = Config
local L = TournLogic
local RES = GetCurrentResourceName()

local function entryName(run, eid) local e = T.EntryById(run.t, eid) return e and e.name or '?' end

local function summary(run)
    local list = {}
    for _, eid in ipairs(run.order) do
        local s = run.score[eid]
        list[#list + 1] = { name = entryName(run, eid), points = s.points, hits = s.hits, rejected = s.rejected, state = s.dq and 'dq' or s.state }
    end
    return { kind = 'shooting', current = run.order[run.cur] and entryName(run, run.order[run.cur]) or nil, standings = list }
end

local function near(run, src) return RM.IsNear(src, run.c.stand, run.c.spectatorRadius) end

local function audience(run, extra)
    local list = RM.GetPlayersInRadius(run.c.stand, run.c.spectatorRadius) or {}
    if extra then
        local seen = false
        for _, id in ipairs(list) do if id == extra then seen = true end end
        if not seen then list[#list + 1] = extra end
    end
    return list
end

local function disqualify(run, eid, why)
    local s = run.score[eid]
    if not s or s.dq then return end
    s.dq, s.why = true, why
    if run.order[run.cur] == eid then run.phase = 'next' end
    T.Audit(T.SrcOf(s.cid), 'shooting_dq', { tournament = run.t.id, entry = eid, why = why }, 2)
end

local function results(run)
    local out = {}
    for _, eid in ipairs(run.order) do
        local s = run.score[eid]
        out['e' .. eid] = { result = (s.state == 'done' and not s.dq) and s.points or nil, hits = s.hits, dq = s.dq or nil, dnf = (s.state ~= 'done' and not s.dq) or nil,
            detail = s.dq and ('disqualifiziert: ' .. tostring(s.why)) or ('%d Punkte, %d Treffer, %d abgelehnt'):format(s.points, s.hits, s.rejected) }
    end
    return out
end

function SH.Start(t, c, refSrc)
    local run = { t = t, c = c, course = c.id, order = {}, score = {}, cur = 0, phase = 'next', Summary = summary, Near = near, Disqualify = disqualify }
    for _, e in ipairs(t.entries) do
        run.order[#run.order + 1] = e.id
        run.score[e.id] = { cid = e.cid, points = 0, hits = 0, rejected = 0, state = 'waiting', hit = {} }
    end
    -- Reihenfolge auslosen
    for i = #run.order, 2, -1 do
        local j = math.random(1, i)
        run.order[i], run.order[j] = run.order[j], run.order[i]
    end
    T.Runs[t.id] = run
    CreateThread(function() SH.Loop(run) end)
    return true
end

local function beginRun(run, eid, src)
    local c = run.c
    run.phase, run.t0 = 'shooting', GetGameTimer()
    run.slots = L.PickSlots(function(n) return math.random(1, n) end, #c.slots, c.targets)
    run.emitted = 0
    run.shooter = src
    run.score[eid].state = 'shooting'
    for _, id in ipairs(audience(run, src)) do
        TriggerClientEvent(RES .. ':shootRun', id, { tid = run.t.id, name = entryName(run, eid), shooter = src, readyMs = c.readySeconds * 1000, targets = c.targets })
    end
end

function SH.Loop(run)
    local t, c = run.t, run.c
    while T.Runs[t.id] == run and t.status == 'running' do
        Wait(200)
        local now = GetGameTimer()
        if run.phase == 'next' then
            local prev = run.order[run.cur]
            if prev and run.score[prev].state == 'shooting' then run.score[prev].state = 'done' end
            run.cur = run.cur + 1
            local eid = run.order[run.cur]
            if not eid then
                T.RunFinished(t, results(run))
                return
            end
            if run.score[eid].dq then
                run.phase = 'next'
            else
                run.phase, run.waitSince = 'wait', now
                local s = T.SrcOf(run.score[eid].cid)
                if s then RM.Notify(s, ('%s: Ihr seid dran. Tretet an den Stand.'):format(t.title), 'info', 8000) end
            end
        elseif run.phase == 'wait' then
            local eid = run.order[run.cur]
            local s = T.SrcOf(run.score[eid].cid)
            if s and RM.IsNear(s, c.stand, c.standRadius) then
                beginRun(run, eid, s)
            elseif now - run.waitSince > c.standGraceSeconds * 1000 then
                run.score[eid].state = 'absent'
                run.phase = 'next'
            end
        elseif run.phase == 'shooting' then
            local eid = run.order[run.cur]
            local el = now - run.t0
            local nextIdx = run.emitted + 1
            if nextIdx <= c.targets then
                local from = L.TargetWindow(nextIdx, c)
                if el >= from then
                    run.emitted = nextIdx
                    local pos = c.slots[run.slots[nextIdx]]
                    for _, id in ipairs(audience(run, run.shooter)) do
                        TriggerClientEvent(RES .. ':target', id, { tid = t.id, idx = nextIdx, x = pos.x, y = pos.y, z = pos.z, ms = c.targetSeconds * 1000,
                            model = c.model, stand = { x = c.stand.x, y = c.stand.y }, mine = id == run.shooter })
                    end
                end
            end
            local s = T.SrcOf(run.score[eid].cid)
            if not s then
                run.score[eid].state = 'absent'
                run.phase = 'next'
            elseif not RM.IsNear(s, c.stand, c.standRadius + 1.5) and el > c.readySeconds * 1000 then
                disqualify(run, eid, 'Stand verlassen')
            elseif el >= L.RunLength(c) then
                RM.Notify(s, ('Durchgang beendet: %d Punkte, %d Treffer.'):format(run.score[eid].points, run.score[eid].hits), 'success', 8000)
                run.score[eid].state = 'done'
                run.phase = 'next'
            end
        end
    end
end

--- Treffermeldung des Schuetzen. impact = { x, y, z }
T.Callback('tHit', function(src, id, idx, impact)
    local t = Tourn.List[RM.V.Int(id, 1, 2 ^ 31) or -1]
    local run = t and T.Runs[t.id]
    if not run or run.Summary ~= summary or run.phase ~= 'shooting' then return false, 'no_run' end
    local c = run.c
    local eid = run.order[run.cur]
    local sc = eid and run.score[eid]
    if not sc or run.shooter ~= src or T.SrcOf(sc.cid) ~= src then return false, 'not_your_turn' end
    local function reject(why)
        sc.rejected = sc.rejected + 1
        T.Audit(src, 'shot_rejected', { tournament = t.id, idx = idx, why = why }, sc.rejected >= 3 and 2 or 1)
        return false, why
    end
    idx = RM.V.Int(idx, 1, c.targets)
    if not idx or idx > run.emitted then return reject('invalid_target') end
    if sc.hit[idx] then return reject('already_hit') end
    local now = GetGameTimer()
    local from, to = L.TargetWindow(idx, c)
    local el = now - run.t0
    if el < from - 250 or el > to + 1500 then return reject('target_gone') end
    if sc.lastHit and now - sc.lastHit < c.minHitGapMs then return reject('too_fast') end
    if type(impact) ~= 'table' then return reject('invalid_input') end
    local ix, iy, iz = tonumber(impact.x), tonumber(impact.y), tonumber(impact.z)
    if not ix or not iy or not iz or ix ~= ix or iy ~= iy or iz ~= iz then return reject('invalid_input') end
    if not RM.IsNear(src, c.stand, c.standRadius + 0.5) then return reject('not_at_stand') end
    local tp = c.slots[run.slots[idx]]
    if #(c.stand - tp) < c.minDistance then return reject('too_close') end
    local ped = GetPlayerPed(src)
    local okW, w = pcall(GetSelectedPedWeapon, ped)
    if okW and w and w ~= 0 then
        c.weaponHashes = c.weaponHashes or (function() local h = {} for i, n in ipairs(c.weapons) do h[i] = GetHashKey(n) end return h end)()
        if not L.WeaponAllowed(w, c.weaponHashes) then return reject('weapon_not_allowed') end
    end
    local dist = #(vector3(ix, iy, iz) - tp)
    local pts = L.ShotPoints(dist, c.targetRadius)
    if pts <= 0 then return reject('missed') end
    sc.hit[idx] = true
    sc.lastHit = now
    sc.hits = sc.hits + 1
    sc.points = sc.points + pts
    return true, { points = pts, total = sc.points }
end, { rate = 20, window = 10000 })
