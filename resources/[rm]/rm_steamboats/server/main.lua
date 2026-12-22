--[[
    rm_steamboats :: server/main.lua
    Kern: Hilfen, Anleger, Fahrkarten (Deck/Kabine), Passage mit dem Liniendampfer (RM.Travel), Ansicht, Exporte, Start.
    Spielerdampfer: server/boats.lua. Hafenhandel und Zoll: server/harbor.lua.
]]

Boats = { Ready = false, PierById = {}, Graph = nil, Busy = {} }
local B = Boats
local C = Config
local L = BoatLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function B.Audit(src, action, data, sev) RM.Audit(src, 'steamboats', action, data, sev or 0) end
function B.Cid(src) return src and RM.GetCid(src) or nil end
function B.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function B.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function B.Money(c) return RM.FormatMoney(c) end
function B.Pier(id) return B.PierById[id] end
function B.PierLabel(id) local p = B.PierById[id] return p and p.label or tostring(id) end

function B.Has(src, cap, ctx)
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx) == true
end
function B.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.Jobs.UseCapability(src, cap, ctx)
end
function B.OnDuty(src) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, C.Job) == true end
function B.JobExists(job) return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, job) ~= nil end

--- Anleger, an dessen Punkt (counter | dock | desk | boat) der Spieler steht
function B.PierAt(src, kind, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    kind = kind or 'counter'
    radius = radius or (kind == 'dock' and C.Travel.BoardRadius or (C.Radius + 1.5))
    for _, p in ipairs(C.Piers) do
        local v = p[kind]
        if v and #(pos - vector3(v.x, v.y, v.z)) <= radius then return p end
    end
    return nil
end

--- Naechster Anleger zu einer Position
function B.NearestPier(pos)
    local best, bd
    for _, p in ipairs(C.Piers) do
        local d = #(pos - vector3(p.dock.x, p.dock.y, p.dock.z))
        if not bd or d < bd then best, bd = p, d end
    end
    return best, bd
end

function B.Route(a, b)
    if a == b then return nil end
    return RM.Routes.Find(B.Graph, a, b)
end

--- Einnahmen: Stadtanteil an die Stadt des Anlegers, Rest an die Reederei (ohne Job komplett an die Stadt)
function B.Revenue(pierId, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    local p = B.Pier(pierId)
    local city = p and p.city or 'state'
    local cityPart = math.floor(amount * C.Revenue.CityShare)
    local rest = amount - cityPart
    if rest > 0 and B.JobExists(C.Job) and RM.Jobs.AddJobFunds(C.Job, rest, reason) then rest = 0 end
    if cityPart + rest > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, cityPart + rest, reason) end
end

function B.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not B.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

function B.Target(src, target, radius)
    target = RM.V.ServerId(target)
    if not target or target == src or not GetPlayerName(target) or not RM.IsPlayerLoaded(target) then return nil, 'invalid_target' end
    local a, b = RM.GetCoords(src), RM.GetCoords(target)
    if not a or not b or #(a - b) > (radius or 3.0) then return nil, 'target_too_far' end
    return target
end

--- Zustimmung eines anderen Spielers ([G]/[X] beim Gegenueber)
function B.Ask(target, title, text, yes, no)
    local answer = RM.AskClient(target, RES .. ':ask', C.ConsentTimeoutMs, { title = title, text = text, yes = yes, no = no })
    return answer == true
end

---------------------------------------------------------------------------
-- Fahrkarten
---------------------------------------------------------------------------
function B.Tickets(src, inv)
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, inv or src, C.Items.Ticket, { type = 'steamboat_ticket' }) or {}) do
        local d = e.doc and e.doc.data or {}
        local cls = L.ClassOf(C.Fares.Classes, d.class)
        out[#out + 1] = { slot = e.slot, status = e.status, statusLabel = e.statusLabel, from = d.from, to = d.to, fromLabel = B.PierLabel(d.from),
            toLabel = B.PierLabel(d.to), class = d.class, classLabel = cls and cls.label or tostring(d.class), minutes = L.Int(d.minutes),
            price = L.Int(d.price), validUntil = e.doc and L.Int(e.doc.valid_until) or 0, holder = e.doc and e.doc.holder or '', serial = e.doc and e.doc.serial }
    end
    return out
end

B.Callback('buyTicket', function(src, to, classKey)
    local pier = B.PierAt(src, 'counter')
    if not pier then return false, 'not_at_counter' end
    if type(to) ~= 'string' or not B.Pier(to) or to == pier.id then return false, 'invalid_destination' end
    local cls = L.ClassOf(C.Fares.Classes, classKey)
    if not cls then return false, 'invalid_class' end
    local route = B.Route(pier.id, to)
    if not route then return false, 'no_route' end
    local price = L.Fare(route.minutes, cls.factor, C.Fares)
    local unused = 0
    for _, t in ipairs(B.Tickets(src)) do if t.status == 'valid' then unused = unused + 1 end end
    if unused >= C.Fares.MaxUnused then return false, 'too_many_tickets' end
    if not RM.Bridge.CanCarryItem(src, C.Items.Ticket, 1) then return false, 'cannot_carry' end
    local cid = B.Cid(src)
    return RM.WithLock('boat_ticket:' .. cid, function()
        if not RM.Bridge.RemoveMoney(src, price, 'cash', 'boat_ticket') then return false, 'insufficient_funds' end
        local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Ticket, {
            type = 'steamboat_ticket', holder_cid = cid, holder = B.Name(src), issuer_job = C.Job,
            valid_until = now() + C.Fares.ValidHours * 3600,
            data = { from = pier.id, to = to, class = cls.key, minutes = route.minutes, price = price },
        }, {
            label = ('Dampferkarte %s - %s'):format(B.PierLabel(pier.id), B.PierLabel(to)),
            description = ('%s, %d Min. Fahrzeit, %s. Gueltig %d Stunden ab Kauf.'):format(cls.label, route.minutes, B.Money(price), C.Fares.ValidHours),
        })
        if not ok then
            RM.Bridge.AddMoney(src, price, 'cash', 'boat_ticket_refund')
            return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
        end
        B.Revenue(pier.id, price, ('boat_ticket:%s'):format(serial))
        B.Audit(src, 'ticket_bought', { from = pier.id, to = to, class = cls.key, price = price, serial = serial })
        return true, { view = B.View(src), result = { label = 'Dampferkarte gekauft', amount = price } }
    end)
end, { rate = 4, window = 10000 })

--- Mitfahren mit dem Liniendampfer: Karte am Abfahrtsanleger einloesen, Reise mit Abblende
B.Callback('board', function(src, slot)
    local pier = B.PierAt(src, 'dock')
    if not pier then return false, 'not_at_dock' end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    if RM.Travel.IsTraveling(src) then return false, 'traveling' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'steamboat_ticket' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'ticket_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        B.Audit(src, 'ticket_forged', { slot = slot, serial = entry.doc and entry.doc.serial }, 3)
        return false, 'ticket_forged'
    end
    if entry.status ~= 'valid' then return false, 'ticket_invalid' end
    local d = entry.doc.data or {}
    if d.from ~= pier.id then return false, 'wrong_pier' end
    local dest = B.Pier(d.to)
    if not dest then return false, 'invalid_destination' end
    local route = B.Route(pier.id, d.to)
    if not route then return false, 'no_route' end
    local ok, why = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, src, C.Items.Ticket, slot, entry.doc.serial, 'boat_board')
    if not ok then return false, why or 'ticket_invalid' end
    local p = dest.dock
    local seconds = L.TravelSeconds(route.minutes, C.Travel)
    local okT, whyT = RM.Travel.Start(src, { x = p.x, y = p.y, z = p.z, h = p.w }, seconds, ('Ueberfahrt nach %s'):format(dest.label), {
        onArrive = function(s) RM.Notify(s, ('Angelegt: %s.'):format(dest.label), 'success') end,
    })
    if not okT then
        B.Audit(src, 'board_travel_failed', { serial = entry.doc.serial, why = whyT }, 1)
        return false, whyT
    end
    B.Audit(src, 'boarded', { from = pier.id, to = d.to, serial = entry.doc.serial, seconds = seconds })
    return true, { travel = true, seconds = seconds }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function B.View(src)
    local pier = B.PierAt(src, 'counter') or B.PierAt(src, 'dock') or B.PierAt(src, 'desk') or B.PierAt(src, 'boat', C.Boats.PierRadius)
    local view = {
        pier = pier and { id = pier.id, label = pier.label, port = pier.port == true, atCounter = B.PierAt(src, 'counter') ~= nil,
            atDock = B.PierAt(src, 'dock') ~= nil, atDesk = pier.port == true and B.PierAt(src, 'desk') ~= nil } or nil,
        classes = C.Fares.Classes, tickets = B.Tickets(src),
        caps = { captain = B.Has(src, C.Caps.Captain), port = B.Has(src, C.Caps.Port) },
        onDuty = B.OnDuty(src), now = now(),
    }
    if pier then
        local fares = {}
        for _, p in ipairs(C.Piers) do
            local r = p.id ~= pier.id and B.Route(pier.id, p.id) or nil
            if r then
                local prices = {}
                for _, c in ipairs(C.Fares.Classes) do prices[#prices + 1] = { key = c.key, label = c.label, price = L.Fare(r.minutes, c.factor, C.Fares) } end
                local via = {}
                for i = 2, #r.stations - 1 do via[#via + 1] = B.PierLabel(r.stations[i]) end
                fares[#fares + 1] = { id = p.id, label = p.label, minutes = r.minutes, prices = prices, via = via }
            end
        end
        table.sort(fares, function(a, b) return a.minutes < b.minutes end)
        view.fares = fares
    end
    local lines = {}
    for _, ln in ipairs(C.Lines) do
        local stops = {}
        for i, id in ipairs(ln.piers) do stops[#stops + 1] = { id = id, label = B.PierLabel(id), minutes = i > 1 and L.Int(ln.minutes[i - 1]) or 0 } end
        lines[#lines + 1] = { id = ln.id, label = ln.label, stops = stops }
    end
    view.lines = lines
    if B.ExtendBoats then B.ExtendBoats(src, view, pier) end
    if B.ExtendHarbor then B.ExtendHarbor(src, view, pier) end
    return view
end

B.Callback('view', function(src) return true, B.View(src) end, { rate = 10, window = 10000 })

B.Callback('cancel', function(src)
    local job = B.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
exports('IsReady', function() return B.Ready == true end)
exports('GetPiers', function()
    local out = {}
    for _, p in ipairs(C.Piers) do out[#out + 1] = { id = p.id, label = p.label, city = p.city, port = p.port == true } end
    return out
end)
exports('GetRoute', function(a, b)
    local r = B.Route(a, b)
    return r and { piers = r.stations, minutes = r.minutes, lines = r.lines } or nil
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
RegisterCommand(C.Commands.Schedule, function(src)
    if src <= 0 or not B.Ready then return end
    TriggerClientEvent(RES .. ':openSchedule', src)
end, false)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_steamboats: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_steamboats.sql' }) then
        RM.Log('ERROR', 'rm_steamboats: Migration fehlgeschlagen.')
        return
    end
    for _, p in ipairs(C.Piers) do B.PierById[p.id] = p end
    for _, ln in ipairs(C.Lines) do
        for _, id in ipairs(ln.piers) do
            if not B.PierById[id] then RM.Log('ERROR', 'rm_steamboats: Linie %s nennt unbekannten Anleger %s', ln.id, id) end
        end
    end
    B.Graph = RM.Routes.Build(C.Lines, 'piers')
    if B.InitHarbor then B.InitHarbor() end
    B.Ready = true
    RM.Log('INFO', 'rm_steamboats bereit: %d Anleger, %d Linien.', #C.Piers, #C.Lines)
end)
