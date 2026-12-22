--[[
    rm_railroad :: server/main.lua
    Kern: Hilfen, Fahrkarten (gesiegelte Dokumente), Mitfahren im Linienzug, Schaffnerdienst, Streckensperren, Ansagen,
    Abfahrtstafel und Ansicht.

    Server-Autoritaet:
      * Preis, Route und Reisezeit rechnet nur der Server (Netz aus Config.Lines).
      * Eine Fahrkarte ist ein gesiegeltes Dokument. Mitfahren loest sie atomar ein (rm_documents: valid -> redeemed);
        eine kopierte Fahrkarte faehrt kein zweites Mal.
      * Schaffner-Aktionen pruefen Capability, Abstand und Ziel; eine Strafe braucht die Zustimmung des Fahrgasts.
]]

Rail = { Ready = false, Busy = {}, Closures = {}, Announcements = {}, Trains = {}, Pending = {}, StationById = {}, LineById = {} }
local R = Rail
local C = Config
local L = RailLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function R.Audit(src, action, data, sev) RM.Audit(src, 'railroad', action, data, sev or 0) end
function R.Cid(src) return src and RM.GetCid(src) or nil end
function R.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function R.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function R.Count(src, item) return L.Int(RM.Bridge.GetItemCount(src, item)) end
function R.Money(c) return RM.FormatMoney(c) end

function R.Has(src, cap, ctx)
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    local ok = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx)
    return ok == true
end
function R.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.Jobs.UseCapability(src, cap, ctx)
end
function R.OnDuty(src) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, C.Job) == true end
function R.JobExists()
    return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) ~= nil
end

function R.Station(id) return R.StationById[id] end
function R.Line(id) return R.LineById[id] end
function R.StationLabel(id) local s = R.StationById[id] return s and s.label or tostring(id) end

--- Bahnhof, an dessen Schalter/Bahnsteig/Frachtschalter der Spieler steht. kind: 'counter' | 'platform' | 'freight'
function R.StationAt(src, kind)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    local radius = kind == 'platform' and C.Travel.BoardRadius or (C.Radius + 1.5)
    for _, s in ipairs(C.Stations) do
        local p = s[kind]
        if p and #(pos - vector3(p.x, p.y, p.z)) <= radius then return s end
    end
    return nil
end

--- Naechster Bahnhof (irgendein Punkt) im Umkreis
function R.NearStation(src, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    local best, bestD
    for _, s in ipairs(C.Stations) do
        for _, kind in ipairs({ 'counter', 'platform', 'freight' }) do
            local p = s[kind]
            local d = p and #(pos - vector3(p.x, p.y, p.z)) or math.huge
            if d <= (radius or 30.0) and (not bestD or d < bestD) then best, bestD = s, d end
        end
    end
    return best
end

function R.Log(kind, line, station, cid, text, amount)
    MySQL.insert('INSERT INTO rm_rail_log (kind, line, station, actor_cid, text, amount, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { kind, line or '', station or '', cid or '', tostring(text or ''):sub(1, 200), L.Int(amount), now() })
end

--- Einnahmen verbuchen: Stadtanteil an die Stadt des Bahnhofs, Rest an die Bahnkasse (ohne Bahn-Job komplett an die Stadt)
function R.Revenue(stationId, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    local st = R.Station(stationId)
    local city = st and st.city or 'state'
    local cityPart, rest = L.Split(amount, C.Revenue.CityShare)
    if rest > 0 and R.JobExists() then
        local ok = RM.Jobs.AddJobFunds(C.Job, rest, reason)
        if not ok then cityPart = cityPart + rest end
    else
        cityPart = cityPart + rest
    end
    if cityPart > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, cityPart, reason) end
end

function R.Timed(src, seconds, label, anim, check)
    if R.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    R.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if check then
            local okC, whyC = check()
            if not okC then ok, why = false, whyC or 'interrupted' break end
        end
    end
    R.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

function R.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not R.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

R.Callback('cancel', function(src)
    local job = R.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

--- Anderer Spieler in Reichweite (Server-ID vom Client, Abstand prueft der Server)
function R.Target(src, target, radius)
    target = RM.V.ServerId(target)
    if not target or target == src or not GetPlayerName(target) or not RM.IsPlayerLoaded(target) then return nil, 'invalid_target' end
    local a, b = RM.GetCoords(src), RM.GetCoords(target)
    if not a or not b or #(a - b) > (radius or 4.0) then return nil, 'target_too_far' end
    return target
end

function R.Ask(target, title, text, yes, no)
    local answer = RM.AskClient(target, RES .. ':ask', C.ConsentTimeoutMs, { title = title, text = text, yes = yes, no = no })
    return answer == true
end

---------------------------------------------------------------------------
-- Netz, Sperren, Zustand fuer Clients (nur bei Aenderung)
---------------------------------------------------------------------------
function R.RouteOf(from, to) return L.Route(R.Graph, from, to) end

function R.PublishClosures()
    local out = {}
    for line, c in pairs(R.Closures) do
        if L.Int(c['until']) > now() then out[line] = { ['until'] = c['until'], reason = c.reason } end
    end
    GlobalState.rm_rail_closures = out
end

function R.PublishTrains()
    local out = {}
    for netId, t in pairs(R.Trains) do
        out[tostring(netId)] = { line = t.line, label = R.Line(t.line).label, driver = t.name, station = t.lastStation, cid = t.cid }
    end
    GlobalState.rm_trains = out
end

function R.IsClosed(lineId) return L.Closed(R.Closures, lineId, now()) end

---------------------------------------------------------------------------
-- Fahrkarten
---------------------------------------------------------------------------
local function myTickets(src)
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'rail_ticket' }) or {}) do
        local d = e.doc and e.doc.data or {}
        local cls = L.ClassOf(C.Fares.Classes, d.class)
        out[#out + 1] = { slot = e.slot, status = e.status, statusLabel = e.statusLabel, from = d.from, to = d.to,
            fromLabel = R.StationLabel(d.from), toLabel = R.StationLabel(d.to), class = d.class, classLabel = cls and cls.label or d.class,
            minutes = L.Int(d.minutes), holder = e.doc and e.doc.holder or '', validUntil = e.doc and e.doc.valid_until or 0, serial = e.doc and e.doc.serial }
    end
    return out
end
R.MyTickets = myTickets

R.Callback('buyTicket', function(src, to, classKey)
    local st = R.StationAt(src, 'counter')
    if not st then return false, 'not_at_counter' end
    if type(to) ~= 'string' or not R.Station(to) or to == st.id then return false, 'invalid_destination' end
    local cls = L.ClassOf(C.Fares.Classes, classKey)
    if not cls then return false, 'invalid_class' end
    local route = R.RouteOf(st.id, to)
    if not route then return false, 'no_route' end
    if L.RouteClosed(route, R.Closures, now()) then return false, 'line_closed' end
    local price = L.Fare(route.minutes, cls.factor, C.Fares)
    local cid = R.Cid(src)
    local unused = 0
    for _, t in ipairs(myTickets(src)) do if t.status == 'valid' then unused = unused + 1 end end
    if unused >= C.Tickets.MaxUnusedPerCharacter then return false, 'too_many_tickets' end
    if not RM.Bridge.CanCarryItem(src, C.Items.Ticket, 1) then return false, 'cannot_carry' end
    return RM.WithLock('rail_ticket:' .. cid, function()
        if not RM.Bridge.RemoveMoney(src, price, 'cash', 'rail_ticket') then return false, 'insufficient_funds' end
        local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Ticket, {
            type = 'rail_ticket', holder_cid = cid, holder = R.Name(src), issuer_job = C.Job,
            valid_until = now() + C.Tickets.ValidHours * 3600,
            data = { from = st.id, to = to, class = cls.key, minutes = route.minutes, price = price },
        }, {
            label = ('Fahrkarte %s - %s'):format(R.StationLabel(st.id), R.StationLabel(to)),
            description = ('%s, %d Min. Fahrzeit, %s. Gueltig %d Stunden ab Kauf.'):format(cls.label, route.minutes, R.Money(price), C.Tickets.ValidHours),
        })
        if not ok then
            RM.Bridge.AddMoney(src, price, 'cash', 'rail_ticket_refund')
            return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
        end
        R.Revenue(st.id, price, ('rail_ticket:%s'):format(serial))
        R.Log('ticket', route.lines[1], st.id, cid, ('%s -> %s (%s)'):format(st.id, to, cls.key), price)
        R.Audit(src, 'ticket_bought', { from = st.id, to = to, class = cls.key, price = price, serial = serial })
        return true, { view = R.View(src), result = { label = 'Fahrkarte gekauft', amount = price } }
    end)
end, { rate = 4, window = 10000 })

--- Mitfahren im Linienzug: Fahrkarte am Abfahrtsbahnsteig einloesen, Reise mit Abblende
R.Callback('board', function(src, slot)
    local st = R.StationAt(src, 'platform')
    if not st then return false, 'not_at_platform' end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    if RM.Travel.IsTraveling(src) then return false, 'traveling' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'rail_ticket' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'ticket_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        R.Audit(src, 'ticket_forged', { slot = slot, serial = entry.doc and entry.doc.serial }, 3)
        return false, 'ticket_forged'
    end
    if entry.status ~= 'valid' then return false, 'ticket_invalid' end
    local d = entry.doc.data or {}
    if d.from ~= st.id then return false, 'wrong_station' end
    local dest = R.Station(d.to)
    if not dest then return false, 'invalid_destination' end
    local route = R.RouteOf(st.id, d.to)
    if not route then return false, 'no_route' end
    if L.RouteClosed(route, R.Closures, now()) then return false, 'line_closed' end
    local ok, why = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, src, C.Items.Ticket, slot, entry.doc.serial, 'rail_board')
    if not ok then return false, why or 'ticket_invalid' end
    local p = dest.platform
    local seconds = L.TravelSeconds(route.minutes, C.Travel)
    local okT, whyT = RM.Travel.Start(src, { x = p.x, y = p.y, z = p.z, h = p.w }, seconds, ('Fahrt nach %s'):format(dest.label), {
        onArrive = function(s) RM.Notify(s, ('Ankunft: %s.'):format(dest.label), 'success') end,
    })
    if not okT then
        R.Audit(src, 'board_travel_failed', { serial = entry.doc.serial, why = whyT }, 1)
        return false, whyT
    end
    R.Audit(src, 'boarded', { from = st.id, to = d.to, serial = entry.doc.serial, seconds = seconds })
    return true, { travel = true, seconds = seconds }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Schaffner: Fahrkarten pruefen, lochen, Schwarzfahrer
---------------------------------------------------------------------------
R.Callback('inspect', function(src, target)
    if not R.Has(src, C.Caps.Conduct) then return false, 'no_capability' end
    local t, why = R.Target(src, target, C.Fines.Radius)
    if not t then return false, why end
    local list = myTickets(t)
    RM.Notify(t, 'Der Schaffner prueft deine Fahrkarte.', 'info')
    R.Audit(src, 'ticket_inspect', { target = R.Cid(t), count = #list })
    return true, { target = t, name = R.Name(t), tickets = list }
end, { rate = 6, window = 10000 })

R.Callback('punch', function(src, target, slot)
    if not R.Has(src, C.Caps.Conduct) then return false, 'no_capability' end
    local t, why = R.Target(src, target, C.Fines.Radius)
    if not t then return false, why end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, t, C.Items.Ticket, { type = 'rail_ticket' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'ticket_not_found' end
    if entry.status ~= 'valid' then return false, 'ticket_invalid' end
    local ok, whyR = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, t, C.Items.Ticket, slot, entry.doc.serial, 'rail_punched')
    if not ok then return false, whyR or 'ticket_invalid' end
    RM.Notify(t, 'Deine Fahrkarte wurde gelocht. Gute Fahrt!', 'success')
    R.Audit(src, 'ticket_punched', { target = R.Cid(t), serial = entry.doc.serial })
    return true, { target = t, name = R.Name(t), tickets = myTickets(t) }
end, { rate = 6, window = 10000 })

R.Callback('fine', function(src, target, amount)
    if not R.Has(src, C.Caps.Conduct) then return false, 'no_capability' end
    local t, why = R.Target(src, target, C.Fines.Radius)
    if not t then return false, why end
    amount = RM.V.Int(amount, 1, C.Fines.Max)
    if not amount then return false, 'invalid_amount' end
    if not RM.Cooldown(src, 'rail_fine', C.Fines.CooldownSeconds * 1000) then return false, 'cooldown' end
    local st = R.NearStation(src, 400.0)
    local yes = R.Ask(t, 'Fahrpreis nachloesen', ('Der Schaffner verlangt %s fuer die Fahrt ohne gueltige Fahrkarte.'):format(R.Money(amount)), 'Bezahlen', 'Ablehnen')
    if not yes then
        R.Audit(src, 'fine_declined', { target = R.Cid(t), amount = amount }, 1)
        return false, 'declined'
    end
    if not R.Target(src, t, C.Fines.Radius * 2) then return false, 'target_too_far' end
    if not RM.Bridge.RemoveMoney(t, amount, 'cash', 'rail_fine') then return false, 'target_insufficient_funds' end
    R.Revenue(st and st.id or C.Lines[1].stations[1], amount, 'rail_fine')
    R.Log('fine', '', st and st.id or '', R.Cid(src), ('Nachloesung %s'):format(R.Cid(t)), amount)
    RM.Notify(t, ('Du hast %s nachgeloest.'):format(R.Money(amount)), 'info')
    R.Audit(src, 'fine_paid', { target = R.Cid(t), amount = amount }, 1)
    return true, { result = { label = 'Fahrpreis nachgeloest', amount = amount } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Fahrdienstleitung: Sperren & Ansagen
---------------------------------------------------------------------------
R.Callback('closeLine', function(src, lineId, minutes, reason)
    local line = type(lineId) == 'string' and R.Line(lineId) or nil
    if not line then return false, 'unknown_line' end
    minutes = RM.V.Int(minutes, 5, C.Closure.MaxMinutes)
    if not minutes then return false, 'invalid_minutes' end
    reason = RM.V.Text(reason, C.Closure.ReasonMax) or ''
    if reason == '' then return false, 'reason_required' end
    local ok, why = R.Use(src, C.Caps.Dispatch)
    if not ok then return false, why end
    local untilAt = now() + minutes * 60
    R.Closures[line.id] = { ['until'] = untilAt, reason = reason }
    MySQL.insert.await('REPLACE INTO rm_rail_closures (line, until_at, reason, actor_cid) VALUES (?, ?, ?, ?)', { line.id, untilAt, reason, R.Cid(src) })
    R.PublishClosures()
    R.Announce(('%s gesperrt fuer %d Minuten: %s'):format(line.label, minutes, reason), src)
    R.Log('closure', line.id, '', R.Cid(src), reason, minutes)
    R.Audit(src, 'line_closed', { line = line.id, minutes = minutes, reason = reason }, 1)
    return true, { view = R.View(src) }
end, { rate = 3, window = 10000 })

R.Callback('openLine', function(src, lineId)
    local line = type(lineId) == 'string' and R.Line(lineId) or nil
    if not line then return false, 'unknown_line' end
    if not R.Has(src, C.Caps.Dispatch) then return false, 'no_capability' end
    if not R.Closures[line.id] then return false, 'not_closed' end
    R.Closures[line.id] = nil
    MySQL.update.await('DELETE FROM rm_rail_closures WHERE line = ?', { line.id })
    R.PublishClosures()
    R.Announce(('%s ist wieder frei.'):format(line.label), src)
    R.Audit(src, 'line_opened', { line = line.id })
    return true, { view = R.View(src) }
end, { rate = 3, window = 10000 })

function R.Announce(text, src)
    text = RM.V.Text(text, C.Announce.MaxLength)
    if not text or text == '' then return false end
    table.insert(R.Announcements, 1, { text = text, at = now(), by = src and R.Name(src) or 'Fahrdienstleitung' })
    while #R.Announcements > C.Announce.Keep do table.remove(R.Announcements) end
    TriggerClientEvent(RES .. ':announce', -1, text)
    return true
end

R.Callback('announce', function(src, text)
    if not R.Has(src, C.Caps.Dispatch) then return false, 'no_capability' end
    text = RM.V.Text(text, C.Announce.MaxLength)
    if not text or #text < 3 then return false, 'invalid_text' end
    if not RM.Cooldown(src, 'rail_announce', C.Announce.CooldownSeconds * 1000) then return false, 'cooldown' end
    R.Announce(text, src)
    R.Log('announce', '', '', R.Cid(src), text, 0)
    R.Audit(src, 'announce', { text = text })
    return true, { view = R.View(src) }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function linesView()
    local out = {}
    local t = now()
    for _, ln in ipairs(C.Lines) do
        local c = R.Closures[ln.id]
        local closed = L.Closed(R.Closures, ln.id, t)
        local trains = {}
        for netId, tr in pairs(R.Trains) do
            if tr.line == ln.id then trains[#trains + 1] = { netId = netId, driver = tr.name, station = tr.lastStation and R.StationLabel(tr.lastStation) or nil } end
        end
        local stops = {}
        for i, s in ipairs(ln.stations) do stops[#stops + 1] = { id = s, label = R.StationLabel(s), minutes = ln.minutes[i - 1] } end
        out[#out + 1] = { id = ln.id, label = ln.label, stops = stops, closed = closed, closedUntil = closed and c['until'] or nil,
            closedReason = closed and c.reason or nil, trains = trains, depot = ln.depot, depotLabel = R.StationLabel(ln.depot) }
    end
    return out
end

local function faresFrom(stationId)
    local out = {}
    for _, s in ipairs(C.Stations) do
        if s.id ~= stationId then
            local route = R.RouteOf(stationId, s.id)
            if route then
                local prices = {}
                for _, cls in ipairs(C.Fares.Classes) do prices[#prices + 1] = { key = cls.key, label = cls.label, price = L.Fare(route.minutes, cls.factor, C.Fares) } end
                local via = {}
                for i = 2, #route.stations - 1 do via[#via + 1] = R.StationLabel(route.stations[i]) end
                out[#out + 1] = { id = s.id, label = s.label, minutes = route.minutes, prices = prices, via = via,
                    closed = L.RouteClosed(route, R.Closures, now()) ~= nil, changes = math.max(0, #route.lines - 1) }
            end
        end
    end
    table.sort(out, function(a, b) return a.minutes < b.minutes end)
    return out
end

function R.View(src)
    local st = R.NearStation(src, 30.0)
    local here = st and {
        id = st.id, label = st.label,
        atCounter = R.StationAt(src, 'counter') ~= nil,
        atPlatform = R.StationAt(src, 'platform') ~= nil,
        atFreight = R.StationAt(src, 'freight') ~= nil,
    } or nil
    local conduct = R.Has(src, C.Caps.Conduct)
    local view = {
        station = here,
        lines = linesView(),
        announcements = R.Announcements,
        fares = st and faresFrom(st.id) or {},
        classes = C.Fares.Classes,
        tickets = myTickets(src),
        caps = { conduct = conduct, freight = R.Has(src, C.Caps.Freight), dispatch = R.Has(src, C.Caps.Dispatch) },
        onDuty = R.OnDuty(src),
        fineMax = C.Fines.Max, fineDefault = C.Fines.Default,
        closureMax = C.Closure.MaxMinutes,
        trainsEnabled = C.Trains.Enabled,
        myTrain = R.TrainView and R.TrainView(src) or nil,
        freight = R.FreightView and R.FreightView(src, st) or nil,
        stations = {},
    }
    for _, s in ipairs(C.Stations) do view.stations[#view.stations + 1] = { id = s.id, label = s.label } end
    return view
end

R.Callback('view', function(src) return true, R.View(src) end, { rate = 10, window = 10000 })

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
exports('IsReady', function() return R.Ready == true end)
exports('GetStations', function()
    local out = {}
    for _, s in ipairs(C.Stations) do out[#out + 1] = { id = s.id, label = s.label, city = s.city, coords = s.counter } end
    return out
end)
exports('GetRoute', function(from, to)
    if not R.Ready then return nil end
    return R.RouteOf(from, to)
end)
exports('IsLineClosed', function(lineId) return R.IsClosed(lineId) end)
exports('GetTrains', function()
    local out = {}
    for netId, t in pairs(R.Trains) do out[#out + 1] = { netId = netId, line = t.line, cid = t.cid, station = t.lastStation } end
    return out
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
RegisterCommand(C.Commands.Board, function(src)
    if src <= 0 or not R.Ready then return end
    TriggerClientEvent(RES .. ':openBoard', src)
end, false)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_railroad: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_railroad.sql' }) then
        RM.Log('ERROR', 'rm_railroad: Migration fehlgeschlagen.')
        return
    end
    for _, s in ipairs(C.Stations) do R.StationById[s.id] = s end
    for _, ln in ipairs(C.Lines) do
        R.LineById[ln.id] = ln
        for _, s in ipairs(ln.stations) do
            if not R.StationById[s] then RM.Log('ERROR', 'rm_railroad: Linie %s nennt unbekannten Bahnhof %s', ln.id, s) end
        end
        if not R.StationById[ln.depot] then RM.Log('ERROR', 'rm_railroad: Depot %s der Linie %s unbekannt', tostring(ln.depot), ln.id) end
    end
    R.Graph = L.BuildGraph(C.Lines)
    for _, r in ipairs(MySQL.query.await('SELECT line, until_at, reason FROM rm_rail_closures WHERE until_at > ?', { now() }) or {}) do
        R.Closures[r.line] = { ['until'] = L.Int(r.until_at), reason = r.reason }
    end
    R.PublishClosures()
    R.PublishTrains()
    if R.OnStart then R.OnStart() end
    R.Ready = true
    RM.Log('INFO', 'rm_railroad bereit: %d Bahnhoefe, %d Linien.', #C.Stations, #C.Lines)
end)

-- Abgelaufene Sperren: Zustand nur bei Aenderung neu veroeffentlichen
CreateThread(function()
    while true do
        Wait(60000)
        if R.Ready then
            local changed = false
            for line, c in pairs(R.Closures) do
                if L.Int(c['until']) <= now() then
                    R.Closures[line] = nil
                    changed = true
                end
            end
            if changed then
                MySQL.update('DELETE FROM rm_rail_closures WHERE until_at <= ?', { now() })
                R.PublishClosures()
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local job = R.Busy[src]
    if job then job.cancelled = true end
end)
