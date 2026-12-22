--[[
    rm_convoys :: server/main.lua
    Trecks: planen (convoy.lead, im Dienst, am Treckbuero), beitreten (eigener Wagen als Fahrer oder Begleitreiter am Sammelplatz),
    losfahren, Aufsicht unterwegs (alle TickSeconds: Wegpunkte, Zusammenhalt, Zeitgrenzen), Ankunft und Lohn.
    Ereignisse, Reparatur, Ueberfall und Hehler: server/events.lua.

    Anti-Exploit: Position, Wagen und Fortschritt kommen nur vom Server (Entitaeten-Koordinaten, Besitz ueber rm_stables).
    Lohn erst nach der Mindestdauer, gedeckelt je Charakter und Tag, bezahlt aus der Kasse der Zielstadt (kein Gelddrucken).
    Ein Treck lebt im Speicher; nach einem Neustart gilt er als abgebrochen (Treckbuch).
]]

Treck = { Ready = false, Convoys = {}, OfficeById = {}, RouteById = {}, Busy = {}, MemberOf = {}, WagonIn = {} }
local T = Treck
local C = Config
local L = ConvoyLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function T.Audit(src, action, data, sev) RM.Audit(src, 'convoys', action, data, sev or 0) end
function T.Cid(src) return src and RM.GetCid(src) or nil end
function T.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function T.Money(c) return RM.FormatMoney(c) end
function T.Office(id) return T.OfficeById[id] end
function T.OfficeLabel(id) local o = T.OfficeById[id] return o and o.label or tostring(id) end
function T.OnDuty(src) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, C.Job) == true end
function T.JobExists() return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) ~= nil end
function T.Has(src, cap, ctx)
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx) == true
end
function T.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.Jobs.UseCapability(src, cap, ctx)
end

function T.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not T.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

function T.Entity(netId)
    netId = math.tointeger(tonumber(netId))
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    return ent
end

local function vec(v) return { x = v.x, y = v.y, z = v.z } end

function T.OfficeAt(src, kind, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    kind = kind or 'desk'
    radius = radius or (kind == 'muster' and C.Forming.MusterRadius or (C.Radius + 1.5))
    for _, o in ipairs(C.Offices) do
        local p = o[kind]
        if p and #(pos - vector3(p.x, p.y, p.z)) <= radius then return o end
    end
    return nil
end

--- Wagen, den der Spieler gerade lenkt (Fahrersitz) und der ihm gehoert. Rueckgabe: netId, ent, info | nil, Grund
function T.DrivenWagon(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil, 'no_wagon' end
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 then return nil, 'no_wagon' end
    if GetPedInVehicleSeat(veh, -1) ~= ped then return nil, 'not_driver' end
    local netId = NetworkGetNetworkIdFromEntity(veh)
    local info = RM.SafeExport('rm_stables', 'GetWagonByNet', nil, netId)
    if type(info) ~= 'table' then return nil, 'not_own_wagon' end
    if info.owner_cid ~= T.Cid(src) then return nil, 'not_own_wagon' end
    return netId, veh, info
end

function T.Log(c, kind, text)
    c.events[#c.events + 1] = { at = now(), kind = kind, text = text }
    if #c.events > 30 then table.remove(c.events, 1) end
end

function T.Each(c, fn)
    for _, m in pairs(c.members) do
        if not m.dropped then fn(m) end
    end
end

function T.Notify(c, text, kind)
    T.Each(c, function(m)
        if m.src and GetPlayerName(m.src) then RM.Notify(m.src, text, kind or 'info') end
    end)
end

function T.Waypoints(c)
    local list = {}
    for _, w in ipairs(c.route.waypoints) do list[#list + 1] = vec(w) end
    local dest = T.Office(c.route.to)
    list[#list + 1] = vec(dest.muster)
    return list
end

function T.SendTrek(c, m)
    if not m.src or not GetPlayerName(m.src) then return end
    TriggerClientEvent(RES .. ':trek', m.src, { id = c.id, label = c.route.label, status = c.status, role = m.role, idx = m.wp,
        waypoints = c.status == 'moving' and T.Waypoints(c) or nil, muster = vec(T.Office(c.route.from).muster), arrived = m.arrived == true })
end

function T.Publish()
    local list = {}
    for id, c in pairs(T.Convoys) do
        local w, r = 0, 0
        T.Each(c, function(m) if m.role == 'wagon' then w = w + 1 else r = r + 1 end end)
        list[#list + 1] = { id = id, label = c.route.label, status = c.status, from = c.route.from, leader = c.leaderName, wagons = w, riders = r, departAt = c.departAt }
    end
    GlobalState.rm_convoys = list
end

local function setWagonState(m, c, broken)
    local ent = m.net and T.Entity(m.net)
    if ent then Entity(ent).state:set('rm_convoy', c and { id = c.id, broken = broken == true, owner = m.cid } or nil, true) end
end
T.SetWagonState = setWagonState

---------------------------------------------------------------------------
-- Planen, Beitreten, Verlassen, Losfahren
---------------------------------------------------------------------------
T.Callback('plan', function(src, routeId, minutes)
    local office = T.OfficeAt(src, 'desk')
    if not office then return false, 'not_at_desk' end
    local route = type(routeId) == 'string' and T.RouteById[routeId] or nil
    if not route or route.from ~= office.id then return false, 'invalid_route' end
    minutes = RM.V.Int(minutes, C.Forming.DepartMin, C.Forming.DepartMax)
    if not minutes then return false, 'invalid_minutes' end
    if not T.OnDuty(src) then return false, 'not_on_duty' end
    local cid = T.Cid(src)
    if T.MemberOf[cid] then return false, 'already_in_convoy' end
    for _, c in pairs(T.Convoys) do if c.leaderCid == cid then return false, 'already_leading' end end
    local ok, why = T.Use(src, C.Caps.Lead, { route = route.id })
    if not ok then return false, why end
    local id = MySQL.insert.await('INSERT INTO rm_convoy_log (route, leader_cid, leader_name, status, created_at) VALUES (?, ?, ?, ?, ?)',
        { route.id, cid, T.Name(src), 'forming', now() })
    if not id then return false, 'db_error' end
    T.Convoys[id] = { id = id, route = route, status = 'forming', leaderCid = cid, leaderSrc = src, leaderName = T.Name(src), departAt = now() + minutes * 60,
        createdAt = now(), members = {}, events = {}, totalTicks = 0, raided = {} }
    T.Log(T.Convoys[id], 'plan', ('Treck geplant, Abfahrt in %d Min.'):format(minutes))
    T.Audit(src, 'convoy_planned', { id = id, route = route.id, minutes = minutes })
    T.Publish()
    return true, { view = T.View(src), result = { label = ('Treck %s geplant'):format(route.label) } }
end, { rate = 3, window = 10000 })

T.Callback('join', function(src, convoyId, role)
    convoyId = RM.V.Int(convoyId, 1, 2 ^ 31)
    local c = convoyId and T.Convoys[convoyId]
    if not c or c.status ~= 'forming' then return false, 'convoy_not_forming' end
    if role ~= 'wagon' and role ~= 'rider' then return false, 'invalid_role' end
    local office = T.OfficeAt(src, 'muster')
    if not office or office.id ~= c.route.from then return false, 'not_at_muster' end
    local cid = T.Cid(src)
    if T.MemberOf[cid] then return false, 'already_in_convoy' end
    local w, r = 0, 0
    T.Each(c, function(m) if m.role == 'wagon' then w = w + 1 else r = r + 1 end end)
    local m = { cid = cid, src = src, name = T.Name(src), role = role, wp = 1, ticks = 0, joinedAt = now() }
    if role == 'wagon' then
        if w >= C.Forming.MaxWagons then return false, 'convoy_full' end
        local netId, _, info = T.DrivenWagon(src)
        if not netId then return false, info end
        if T.WagonIn[netId] then return false, 'wagon_in_convoy' end
        m.net, m.wagonId, m.model, m.label = netId, info.id, info.model, info.name or info.label
        m.cap = L.Capacity(info.model, C.Capacity)
        m.crates = m.cap
        T.WagonIn[netId] = c.id
    else
        if r >= C.Forming.MaxRiders then return false, 'convoy_full' end
    end
    c.members[cid] = m
    T.MemberOf[cid] = c.id
    if m.net then setWagonState(m, c, false) end
    T.Log(c, 'join', ('%s schliesst sich an (%s)'):format(m.name, role == 'wagon' and ('Wagen, %d Kisten'):format(m.crates) or 'Begleitreiter'))
    if c.leaderSrc and c.leaderSrc ~= src and GetPlayerName(c.leaderSrc) then
        RM.Notify(c.leaderSrc, ('%s schliesst sich dem Treck an.'):format(m.name), 'info')
    end
    T.Audit(src, 'convoy_joined', { id = c.id, role = role, wagon = m.wagonId, crates = m.crates })
    T.SendTrek(c, m)
    T.Publish()
    return true, { view = T.View(src), result = { label = role == 'wagon' and ('Wagen mit %d Kisten beladen'):format(m.crates) or 'Als Begleitreiter eingetragen' } }
end, { rate = 4, window = 10000 })

--- Mitglied ausscheiden lassen (Ladung eines Wagens verfaellt)
function T.Drop(c, m, why)
    if m.dropped then return end
    m.dropped = why
    if m.net then
        setWagonState(m, nil)
        T.WagonIn[m.net] = nil
    end
    T.MemberOf[m.cid] = nil
    T.Log(c, 'drop', ('%s scheidet aus (%s)'):format(m.name, tostring(why)))
    if m.src and GetPlayerName(m.src) then
        RM.Notify(m.src, ('Ihr seid aus dem Treck ausgeschieden (%s).'):format(tostring(why)), 'warning')
        TriggerClientEvent(RES .. ':trekEnd', m.src, { id = c.id })
    end
end

function T.Abort(c, why)
    c.status = 'aborted'
    T.Each(c, function(m) T.Drop(c, m, why) end)
    for cid in pairs(c.members) do T.MemberOf[cid] = nil end
    MySQL.update.await('UPDATE rm_convoy_log SET status = ?, events = ?, finished_at = ? WHERE id = ?', { 'aborted', json.encode(c.events), now(), c.id })
    T.Convoys[c.id] = nil
    T.Publish()
end

T.Callback('leave', function(src)
    local cid = T.Cid(src)
    local c = T.Convoys[T.MemberOf[cid] or 0]
    if not c then
        for _, x in pairs(T.Convoys) do if x.leaderCid == cid and x.status == 'forming' then c = x end end
        if not c then return false, 'not_in_convoy' end
    end
    if c.status == 'forming' and c.leaderCid == cid then
        T.Notify(c, ('Der Treck %s wurde abgesagt.'):format(c.route.label), 'warning')
        T.Abort(c, 'disbanded')
        T.Audit(src, 'convoy_disbanded', { id = c.id })
        return true, { view = T.View(src), result = { label = 'Treck abgesagt' } }
    end
    local m = c.members[cid]
    if not m then return false, 'not_in_convoy' end
    if c.status == 'forming' then
        if m.net then setWagonState(m, nil) T.WagonIn[m.net] = nil end
        c.members[cid] = nil
        T.MemberOf[cid] = nil
        TriggerClientEvent(RES .. ':trekEnd', src, { id = c.id })
    else
        T.Drop(c, m, 'left')
    end
    T.Audit(src, 'convoy_left', { id = c.id, status = c.status })
    T.Publish()
    return true, { view = T.View(src), result = { label = 'Treck verlassen' } }
end, { rate = 3, window = 10000 })

T.Callback('start', function(src)
    local cid = T.Cid(src)
    local c
    for _, x in pairs(T.Convoys) do if x.leaderCid == cid and x.status == 'forming' then c = x end end
    if not c then return false, 'not_leader' end
    if now() < c.departAt then return false, 'too_early' end
    local muster = T.Office(c.route.from).muster
    local wagons = 0
    T.Each(c, function(m)
        if m.role == 'wagon' then
            local ent = T.Entity(m.net)
            if not ent or #(GetEntityCoords(ent) - muster) > C.Forming.MusterRadius * 1.5 then
                T.Drop(c, m, 'not_at_muster')
            else
                wagons = wagons + 1
            end
        end
    end)
    if wagons < C.Forming.MinWagons then return false, 'not_enough_wagons' end
    c.status = 'moving'
    c.startedAt = now()
    c.nextEventAt = now() + L.NextEventIn(C.Events.EveryMinMinutes, C.Events.EveryMaxMinutes, math.random())
    T.Log(c, 'start', ('Abfahrt mit %d Wagen'):format(wagons))
    MySQL.update.await("UPDATE rm_convoy_log SET status = 'moving', started_at = ? WHERE id = ?", { c.startedAt, c.id })
    T.Each(c, function(m) T.SendTrek(c, m) end)
    T.Notify(c, ('Der Treck %s bricht auf. Haltet zusammen!'):format(c.route.label), 'success')
    T.Audit(src, 'convoy_started', { id = c.id, wagons = wagons })
    T.Publish()
    return true, { view = T.View(src), result = { label = 'Treck unterwegs' } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Lohn
---------------------------------------------------------------------------
local function earnedToday(cid)
    return L.Int(MySQL.scalar.await("SELECT COALESCE(SUM(amount), 0) FROM rm_convoy_ledger WHERE cid = ? AND kind IN ('wagon','rider','leader') AND created_at > ?",
        { cid, now() - 86400 }))
end

--- Zahlung aus der Zielstadt (Ersatz: Gesellschaftskasse). Rueckgabe: gezahlter Betrag
local function pay(c, cid, kind, amount, city)
    amount = L.CapAmount(amount, earnedToday(cid), C.Pay.DailyCap)
    if amount <= 0 then return 0 end
    local reason = ('convoy_%s:%d'):format(kind, c.id)
    local from
    if RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, city, amount, reason) then from = 'city'
    elseif T.JobExists() and RM.Jobs.RemoveJobFunds(C.Job, amount, reason) then from = 'job'
    else return 0 end
    local src = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid)
    local ok
    if src then ok = RM.Bridge.AddMoney(src, amount, 'cash', reason) else ok = RM.Bridge.AddMoneyOffline(cid, amount, 'cash', reason) end
    if not ok then
        if from == 'city' then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, reason .. '_refund')
        else RM.Jobs.AddJobFunds(C.Job, amount, reason .. '_refund') end
        return 0
    end
    MySQL.insert.await('INSERT INTO rm_convoy_ledger (cid, convoy_id, kind, amount, created_at) VALUES (?, ?, ?, ?, ?)', { cid, c.id, kind, amount, now() })
    return amount
end

function T.Finish(c)
    c.status = 'finished'
    local dest = T.Office(c.route.to)
    local wagons, riders, crates, arrived = {}, {}, 0, 0
    local nW, nR = 0, 0
    for _, m in pairs(c.members) do
        if m.role == 'wagon' then nW = nW + 1 else nR = nR + 1 end
        if not m.dropped then
            if m.role == 'wagon' and m.arrived then
                wagons[#wagons + 1] = { cid = m.cid, crates = m.crates }
                crates = crates + L.Int(m.crates)
                arrived = arrived + 1
            elseif m.role == 'rider' then
                riders[#riders + 1] = { cid = m.cid, ticks = m.ticks }
            end
        end
    end
    local leader = c.members[c.leaderCid]
    local leaderPresent = leader ~= nil and not leader.dropped and (leader.arrived or (leader.role == 'rider' and leader.ticks / math.max(1, c.totalTicks) >= C.Trek.MinEscortRatio))
    local pays, company = L.PayPlan({ wagons = wagons, riders = riders, totalTicks = c.totalTicks, leaderCid = c.leaderCid, leaderPresent = leaderPresent,
        perCrate = c.route.perCrate }, { RiderShare = C.Pay.RiderShare, LeaderBonus = C.Pay.LeaderBonus, LeaderPerWagon = C.Pay.LeaderPerWagon,
        CompanyShare = C.Pay.CompanyShare, MinEscortRatio = C.Trek.MinEscortRatio })
    local total, got = 0, {}
    for _, p in ipairs(pays) do
        local a = pay(c, p.cid, p.kind, p.amount, dest.city)
        total = total + a
        got[p.cid] = (got[p.cid] or 0) + a
        if a < p.amount then T.Log(c, 'pay', ('Lohn gekuerzt (%s): %s statt %s'):format(p.kind, T.Money(a), T.Money(p.amount))) end
    end
    if company > 0 and T.JobExists() and RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, dest.city, company, ('convoy_company:%d'):format(c.id)) then
        if not RM.Jobs.AddJobFunds(C.Job, company, ('convoy_company:%d'):format(c.id)) then
            RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, dest.city, company, ('convoy_company_refund:%d'):format(c.id))
        end
    end
    T.Log(c, 'arrive', ('Angekommen: %d Wagen, %d Kisten, %s Lohn'):format(arrived, crates, T.Money(total)))
    for cid, m in pairs(c.members) do
        if m.net then setWagonState(m, nil) T.WagonIn[m.net] = nil end
        T.MemberOf[cid] = nil
        if m.src and GetPlayerName(m.src) then
            RM.Notify(m.src, ('Treck %s am Ziel. Euer Lohn: %s.'):format(c.route.label, T.Money(got[cid] or 0)), 'success')
            TriggerClientEvent(RES .. ':trekEnd', m.src, { id = c.id })
        end
    end
    MySQL.update.await('UPDATE rm_convoy_log SET status = ?, wagons = ?, riders = ?, arrived = ?, crates = ?, paid = ?, events = ?, finished_at = ? WHERE id = ?',
        { arrived > 0 and 'finished' or 'aborted', nW, nR, arrived, crates, total, json.encode(c.events), now(), c.id })
    RM.Audit(nil, 'convoys', 'convoy_finished', { id = c.id, route = c.route.id, arrived = arrived, crates = crates, paid = total }, 0)
    T.Convoys[c.id] = nil
    T.Publish()
end

---------------------------------------------------------------------------
-- Aufsicht unterwegs
---------------------------------------------------------------------------
local function tick(c)
    local t = now()
    local wps = T.Waypoints(c)
    local points, active, arrived = {}, {}, 0
    T.Each(c, function(m)
        if m.role == 'wagon' then
            if m.arrived then
                arrived = arrived + 1
            else
                local ent = T.Entity(m.net)
                if not ent then
                    T.Drop(c, m, 'wagon_lost')
                else
                    local p = GetEntityCoords(ent)
                    m.pos = p
                    points[#points + 1] = p
                    active[#active + 1] = m
                end
            end
        end
    end)
    local center = L.Centroid(points)
    local radius = C.Trek.CohesionRadius * ((c.stormUntil and c.stormUntil > t) and C.Events.StormCohesionFactor or 1)
    for _, m in ipairs(active) do
        if center and L.Dist(m.pos, center) > radius then
            m.strayAt = m.strayAt or t
            if t - m.strayAt > C.Trek.StrayGraceSeconds then
                T.Drop(c, m, 'stray')
            elseif t - m.strayAt < C.Trek.TickSeconds + 1 and m.src then
                RM.Notify(m.src, 'Ihr fallt zurueck! Schliesst zum Treck auf.', 'warning')
            end
        else
            m.strayAt = nil
        end
        if not m.dropped and m.broken and t > m.broken then T.Drop(c, m, 'broken') end
        if not m.dropped and not m.broken then
            local last = #wps
            local radiusW = m.wp >= last and C.Forming.MusterRadius or C.Trek.WaypointRadius
            local nextIdx = L.Advance(m.wp, wps, m.pos, radiusW)
            if nextIdx ~= m.wp then
                m.wp = nextIdx
                if m.wp > last then
                    m.arrived = true
                    m.arrivedAt = t
                    arrived = arrived + 1
                    T.Log(c, 'arrive', ('%s erreicht %s'):format(m.name, T.OfficeLabel(c.route.to)))
                end
                T.SendTrek(c, m)
            end
        end
    end
    c.totalTicks = c.totalTicks + 1
    T.Each(c, function(m)
        if m.role == 'rider' and m.src then
            local p = RM.GetCoords(m.src)
            local ref = center or vec(T.Office(c.route.to).muster)
            if p and L.Dist(p, ref) <= radius then m.ticks = m.ticks + 1 end
        end
    end)
    local stillActive = 0
    T.Each(c, function(m) if m.role == 'wagon' and not m.arrived then stillActive = stillActive + 1 end end)
    local minDone = t - c.startedAt >= c.route.minMinutes * 60
    if stillActive == 0 then
        if arrived == 0 then
            T.Notify(c, 'Kein Wagen hat das Ziel erreicht. Der Treck ist gescheitert.', 'error')
            T.Abort(c, 'failed')
        elseif minDone then
            T.Finish(c)
        elseif not c.waitNotified then
            c.waitNotified = true
            T.Notify(c, 'Am Ziel. Der Treckmeister rechnet ab, sobald die Mindestfahrzeit um ist.', 'info')
        end
        return
    end
    if t - c.startedAt > c.route.minMinutes * 60 * C.Trek.MaxMinutesFactor then
        for _, m in ipairs(active) do if not m.dropped and not m.arrived then T.Drop(c, m, 'timeout') end end
        if arrived > 0 then T.Finish(c) else T.Abort(c, 'timeout') end
        return
    end
    if T.FireEvent and c.nextEventAt and t >= c.nextEventAt then
        c.nextEventAt = t + L.NextEventIn(C.Events.EveryMinMinutes, C.Events.EveryMaxMinutes, math.random())
        T.FireEvent(c, active)
    end
end

CreateThread(function()
    while not T.Ready do Wait(1000) end
    while true do
        Wait(C.Trek.TickSeconds * 1000)
        for _, c in pairs(T.Convoys) do
            if c.status == 'moving' then
                local ok, err = pcall(tick, c)
                if not ok then RM.Log('ERROR', 'rm_convoys: Fehler im Treck %d: %s', c.id, tostring(err)) end
            elseif c.status == 'forming' and now() - c.createdAt > C.Forming.TimeoutMinutes * 60 then
                T.Notify(c, ('Der Treck %s ist nicht aufgebrochen und wurde aufgeloest.'):format(c.route.label), 'warning')
                T.Abort(c, 'timeout')
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function memberOut(m, t)
    return { name = m.name, role = m.role, crates = m.crates, cap = m.cap, label = m.label, wp = m.wp, arrived = m.arrived == true,
        broken = m.broken ~= nil, brokenUntil = m.broken, stray = m.strayAt ~= nil, dropped = m.dropped, ticks = m.ticks }
end

function T.ConvoyOut(c, forMember)
    local members = {}
    for _, m in pairs(c.members) do members[#members + 1] = memberOut(m, now()) end
    table.sort(members, function(a, b) return (a.role == 'wagon' and 0 or 1) < (b.role == 'wagon' and 0 or 1) end)
    local events = {}
    for i = #c.events, math.max(1, #c.events - 9), -1 do events[#events + 1] = c.events[i] end
    return { id = c.id, label = c.route.label, routeId = c.route.id, from = T.OfficeLabel(c.route.from), to = T.OfficeLabel(c.route.to), status = c.status,
        statusLabel = L.STATUS[c.status], leader = c.leaderName, departAt = c.departAt, startedAt = c.startedAt, minMinutes = c.route.minMinutes,
        perCrate = c.route.perCrate, waypoints = #c.route.waypoints + 1, members = members, events = forMember and events or nil, totalTicks = c.totalTicks }
end

function T.View(src)
    local cid = T.Cid(src)
    local office = T.OfficeAt(src, 'desk') or T.OfficeAt(src, 'muster')
    local view = { caps = { lead = T.Has(src, C.Caps.Lead) }, onDuty = T.OnDuty(src), now = now(), dailyCap = C.Pay.DailyCap, earnedToday = earnedToday(cid) }
    if office then
        view.office = { id = office.id, label = office.label, atDesk = T.OfficeAt(src, 'desk') ~= nil, atMuster = T.OfficeAt(src, 'muster') ~= nil }
        local routes = {}
        for _, r in ipairs(C.Routes) do
            if r.from == office.id then routes[#routes + 1] = { id = r.id, label = r.label, to = T.OfficeLabel(r.to), minMinutes = r.minMinutes, perCrate = r.perCrate,
                waypoints = #r.waypoints + 1 } end
        end
        view.routes = routes
        local netId, _, info = T.DrivenWagon(src)
        view.wagon = netId and { label = info.name or info.label, model = info.model, crates = L.Capacity(info.model, C.Capacity), busy = T.WagonIn[netId] ~= nil } or nil
    end
    local list = {}
    for _, c in pairs(T.Convoys) do list[#list + 1] = T.ConvoyOut(c, false) end
    table.sort(list, function(a, b) return a.id > b.id end)
    view.convoys = list
    local mine = T.Convoys[T.MemberOf[cid] or 0]
    if not mine then for _, c in pairs(T.Convoys) do if c.leaderCid == cid then mine = c end end end
    view.mine = mine and T.ConvoyOut(mine, true) or nil
    view.isLeader = mine ~= nil and mine.leaderCid == cid
    view.forming = { min = C.Forming.DepartMin, max = C.Forming.DepartMax, default = C.Forming.DepartDefault }
    if T.ExtendView then T.ExtendView(src, view) end
    return view
end

T.Callback('view', function(src) return true, T.View(src) end, { rate = 10, window = 10000 })

T.Callback('history', function(src)
    local rows = MySQL.query.await('SELECT id, route, leader_name, status, wagons, riders, arrived, crates, paid, started_at, finished_at FROM rm_convoy_log ORDER BY id DESC LIMIT 20') or {}
    local out = {}
    for _, r in ipairs(rows) do
        local route = T.RouteById[r.route]
        out[#out + 1] = { id = L.Int(r.id), label = route and route.label or r.route, leader = r.leader_name, status = r.status, statusLabel = L.STATUS[r.status] or r.status,
            wagons = L.Int(r.wagons), riders = L.Int(r.riders), arrived = L.Int(r.arrived), crates = L.Int(r.crates), paid = L.Int(r.paid),
            started = L.Int(r.started_at), finished = L.Int(r.finished_at) }
    end
    return true, out
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ereignisse der Spieler
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    T.Busy[src] = nil
    for _, c in pairs(T.Convoys) do
        for cid, m in pairs(c.members) do
            if m.src == src and not m.dropped then
                if c.status == 'forming' then
                    if m.net then setWagonState(m, nil) T.WagonIn[m.net] = nil end
                    c.members[cid] = nil
                    T.MemberOf[cid] = nil
                else
                    T.Drop(c, m, 'disconnected')
                end
            end
        end
        if c.leaderSrc == src then c.leaderSrc = nil end
        if c.status == 'forming' and not c.leaderSrc then
            T.Notify(c, 'Der Treckfuehrer ist fort. Der Treck wird aufgeloest.', 'warning')
            T.Abort(c, 'leader_left')
        end
    end
    T.Publish()
end)

---------------------------------------------------------------------------
-- Exporte und Start
---------------------------------------------------------------------------
exports('IsReady', function() return T.Ready == true end)
exports('GetConvoy', function(id)
    local c = T.Convoys[math.tointeger(tonumber(id)) or 0]
    return c and T.ConvoyOut(c, false) or nil
end)
exports('GetActiveConvoys', function()
    local out = {}
    for _, c in pairs(T.Convoys) do out[#out + 1] = T.ConvoyOut(c, false) end
    return out
end)
exports('GetConvoyOf', function(cid) return T.MemberOf[cid] end)

RegisterCommand(C.Commands.Convoy, function(src)
    if src <= 0 or not T.Ready then return end
    TriggerClientEvent(RES .. ':openTrek', src)
end, false)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_convoys: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_convoys.sql' }) then
        RM.Log('ERROR', 'rm_convoys: Migration fehlgeschlagen.')
        return
    end
    for _, o in ipairs(C.Offices) do T.OfficeById[o.id] = o end
    for _, r in ipairs(C.Routes) do
        if not T.OfficeById[r.from] or not T.OfficeById[r.to] then
            RM.Log('ERROR', 'rm_convoys: Route %s nennt unbekanntes Buero.', r.id)
        else
            T.RouteById[r.id] = r
        end
    end
    local n = MySQL.update.await("UPDATE rm_convoy_log SET status = 'aborted', finished_at = ? WHERE status IN ('forming','moving')", { now() })
    if L.Int(n) > 0 then RM.Log('INFO', 'rm_convoys: %d unterbrochene Trecks als abgebrochen vermerkt (Neustart).', n) end
    MySQL.update.await('DELETE FROM rm_convoy_ledger WHERE created_at < ?', { now() - 14 * 86400 })
    T.Ready = true
    T.Publish()
    RM.Log('INFO', 'rm_convoys bereit: %d Bueros, %d Routen.', #C.Offices, #C.Routes)
end)
