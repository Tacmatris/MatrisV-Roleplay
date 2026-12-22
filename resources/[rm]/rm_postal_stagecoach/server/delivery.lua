--[[
    rm_postal_stagecoach :: server/delivery.lua
    Zustellung: Eilbote (NPC), Telegrafist, Abschrift von Telegrammen (Gegenzeichnung), Brieftraeger, Postkutscher,
    Kutschfahrten (NPC-Postkutsche mit Fahrschein), NPC-Takt fuer Laufzeiten und Zeitueberschreitungen.
]]

local P = Post
local C = Config
local L = PostLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

P.Busy = {}
P.Courier = {}      -- [mailId] = { src, cid, expires }

---------------------------------------------------------------------------
-- Zeitaktion (Server misst, Bewegung bricht ab)
---------------------------------------------------------------------------
function P.Timed(src, seconds, label, anim)
    if P.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    P.Busy[src] = job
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
    end
    P.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

P.Callback('cancel', function(src)
    local job = P.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Eingang: Benachrichtigung, Eilbote fuer Telegramme und Eilbriefe
---------------------------------------------------------------------------
function P.OnReady(id)
    local r = MySQL.single.await("SELECT id, kind, to_cid, to_box, from_name, courier, status FROM rm_post_mail WHERE id = ?", { id })
    if not r or r.status ~= 'ready' then return end
    local target = P.SrcOf(r.to_cid)
    if not target then return end
    if L.Int(r.courier) == 1 and C.Courier.Enabled and r.kind ~= 'parcel' and not P.Courier[L.Int(r.id)] then
        P.Courier[L.Int(r.id)] = { src = target, cid = r.to_cid, expires = now() + C.Courier.TimeoutSeconds }
        P.InCourier[L.Int(r.id)] = true
        local models = C.Courier.Models
        TriggerClientEvent(RES .. ':courier', target, { id = L.Int(r.id), kind = r.kind, from = r.from_name, model = models[math.random(1, #models)],
            distance = C.Courier.SpawnDistance, timeout = C.Courier.TimeoutSeconds, radius = C.Courier.ReachRadius })
        return
    end
    RM.Notify(target, ('Neue Post im Fach %s: %s von %s.'):format(r.to_box, L.KIND[r.kind] or r.kind, r.from_name), 'info')
end

local function endCourier(id)
    P.Courier[id] = nil
    P.InCourier[id] = nil
end

--- Uebergabe durch den Eilboten: nur der Empfaenger selbst, nur solange der Bote unterwegs ist
P.Callback('courierTake', function(src, id)
    id = RM.V.Int(id, 1, 2 ^ 31)
    local c = id and P.Courier[id]
    if not c or c.src ~= src or c.cid ~= P.Cid(src) then return false, 'no_courier' end
    local r = MySQL.single.await('SELECT * FROM rm_post_mail WHERE id = ?', { id })
    if not r or r.to_cid ~= c.cid then endCourier(id) return false, 'no_courier' end
    local ok, why = P.HandOver(src, r, 'ready', 'delivered', 'post_courier')
    endCourier(id)
    if not ok then
        RM.Notify(src, ('Der Bote legt die Sendung ins Fach %s.'):format(r.to_box), 'info')
        return false, why
    end
    P.Audit(src, 'courier_delivered', { id = id, kind = r.kind })
    return true, { label = ('%s von %s erhalten'):format(L.KIND[r.kind], r.from_name) }
end, { rate = 6, window = 10000 })

P.Callback('courierGone', function(src, id)
    id = RM.V.Int(id, 1, 2 ^ 31)
    local c = id and P.Courier[id]
    if c and c.src == src then
        endCourier(id)
        RM.Notify(src, 'Der Bote hat Euch nicht angetroffen. Die Sendung liegt im Postfach.', 'info')
    end
    return true
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Telegrafist: Warteschlange des eigenen Amts senden
---------------------------------------------------------------------------
P.Callback('transmit', function(src, id)
    local office = P.OfficeAt(src, 'counter')
    if not office then return false, 'not_at_counter' end
    id = RM.V.Int(id, 1, 2 ^ 31)
    if not id then return false, 'invalid_mail' end
    local r = MySQL.single.await("SELECT id, body, from_office, status, from_cid FROM rm_post_mail WHERE id = ? AND kind = 'telegram'", { id })
    if not r or r.status ~= 'queued' then return false, 'mail_changed' end
    if r.from_office ~= office.id then return false, 'wrong_office' end
    if r.from_cid == P.Cid(src) then return false, 'own_telegram' end
    local okU, why = P.Use(src, C.Caps.Operate, { office = office.id, mail = id })
    if not okU then return false, why end
    local ok, whyT = P.Timed(src, L.Clamp(L.Words(r.body), 4, 15), 'Morsen ...', 'telegraph')
    if not ok then return false, whyT end
    if MySQL.update.await("UPDATE rm_post_mail SET status = 'ready', eta = ?, updated_at = ? WHERE id = ? AND status = 'queued'", { now(), now(), id }) ~= 1 then
        return false, 'mail_changed'
    end
    local bonus = P.Bonus(C.TelegraphJob, src, C.Telegrams.OperatorBonus, ('post_operator:%d'):format(id))
    P.Audit(src, 'telegram_transmitted', { id = id, bonus = bonus })
    P.OnReady(id)
    return true, { view = P.View(src), result = { label = 'Telegramm gesendet', amount = bonus > 0 and bonus or nil } }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Abschrift: Telegramme an ein Fach lesen (telegraph.intercept, im Preset mit Gegenzeichnung)
---------------------------------------------------------------------------
local function grantIntercept(src, code)
    local cid = P.Cid(src)
    P.Intercepts[cid] = { box = code, untilAt = now() + C.Telegrams.InterceptKeepMinutes * 60 }
    P.Audit(src, 'intercept_granted', { box = code }, 2)
    RM.Notify(src, ('Abschrift fuer Fach %s freigegeben (%d Min.).'):format(code, C.Telegrams.InterceptKeepMinutes), 'success')
end

AddEventHandler(RES .. ':interceptSignoff', function(_, requesterSrc, payload, token, status)
    if status ~= 'approved' or type(payload) ~= 'table' then return end
    local code = L.ParseBox(payload.box)
    if not code or not GetPlayerName(requesterSrc) then return end
    local ok, why = P.Use(requesterSrc, C.Caps.Intercept, { signoffToken = token, box = code })
    if not ok then
        RM.Notify(requesterSrc, ('Abschrift nicht moeglich (%s).'):format(tostring(why)), 'error')
        return
    end
    grantIntercept(requesterSrc, code)
end)

P.Callback('intercept', function(src, boxCode)
    if not P.OfficeAt(src, 'counter') then return false, 'not_at_counter' end
    local toCid, code = P.CidOfBox(boxCode)
    if not code then return false, 'invalid_box' end
    if not toCid then return false, 'unknown_box' end
    local ctx = { box = code }
    local ok, why = P.Use(src, C.Caps.Intercept, ctx)
    if ok then
        grantIntercept(src, code)
        return true, { view = P.View(src), result = { label = ('Abschrift fuer %s freigegeben'):format(code) } }
    end
    if why ~= 'signoff_required' then return false, why end
    local okS, whyS = RM.SafeExport('rm_job_creator', 'RequestSignoff', false, src, C.Caps.Intercept, { box = code }, RES .. ':interceptSignoff', ctx)
    if not okS then return false, whyS or 'signoff_failed' end
    P.Audit(src, 'intercept_requested', { box = code }, 1)
    return true, { view = P.View(src), result = { label = 'Gegenzeichnung angefragt' } }
end, { rate = 3, window = 10000 })

P.Callback('interceptRead', function(src)
    local g = P.Intercepts[P.Cid(src)]
    if not g or g.untilAt < now() then return false, 'no_intercept' end
    if not P.OfficeAt(src, 'counter') then return false, 'not_at_counter' end
    local rows = MySQL.query.await("SELECT id, from_name, from_box, from_office, body, created_at FROM rm_post_mail WHERE to_box = ? AND kind = 'telegram' AND created_at > ? ORDER BY id DESC LIMIT 25",
        { g.box, now() - C.Telegrams.InterceptDays * 86400 }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = { id = L.Int(r.id), from = r.from_name, fromBox = r.from_box, office = P.OfficeLabel(r.from_office), text = r.body, date = L.Int(r.created_at) }
    end
    P.Audit(src, 'intercept_read', { box = g.box, count = #out }, 1)
    return true, { box = g.box, untilAt = g.untilAt, list = out }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Brieftraeger: Zustelltasche mit Post fuer Empfaenger, die gerade da sind
---------------------------------------------------------------------------
P.Callback('fillBag', function(src)
    local office = P.OfficeAt(src, 'counter')
    if not office then return false, 'not_at_counter' end
    local cid = P.Cid(src)
    local okU, why = P.Use(src, C.Caps.Deliver, { office = office.id })
    if not okU then return false, why end
    return RM.WithLock('post_bag:' .. cid, function()
        local have = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_post_mail WHERE carrier_cid = ? AND status = 'out'", { cid }))
        local room = C.Postman.BagMax - have
        if room <= 0 then return false, 'bag_full' end
        local rows = MySQL.query.await("SELECT id, to_cid FROM rm_post_mail WHERE to_office = ? AND status = 'ready' AND kind <> 'parcel' AND to_cid <> ? ORDER BY id LIMIT 60",
            { office.id, cid }) or {}
        local taken = 0
        for _, r in ipairs(rows) do
            if taken >= room then break end
            if not P.InCourier[L.Int(r.id)] and P.SrcOf(r.to_cid) then
                if MySQL.update.await("UPDATE rm_post_mail SET status = 'out', carrier_cid = ?, carrier_at = ?, updated_at = ? WHERE id = ? AND status = 'ready'",
                    { cid, now(), now(), r.id }) == 1 then taken = taken + 1 end
            end
        end
        if taken == 0 then return false, 'nothing_to_deliver' end
        P.Audit(src, 'bag_filled', { office = office.id, count = taken })
        return true, { view = P.View(src), result = { label = ('%d Sendung(en) in der Tasche'):format(taken) } }
    end)
end, { rate = 3, window = 10000 })

P.Callback('handDeliver', function(src, id, target)
    id = RM.V.Int(id, 1, 2 ^ 31)
    if not id then return false, 'invalid_mail' end
    local t, why = P.Target(src, target, C.Postman.Radius)
    if not t then return false, why end
    local cid = P.Cid(src)
    local r = MySQL.single.await('SELECT * FROM rm_post_mail WHERE id = ?', { id })
    if not r or r.status ~= 'out' or r.carrier_cid ~= cid then return false, 'mail_changed' end
    if r.to_cid ~= P.Cid(t) then return false, 'wrong_recipient' end
    local ok, whyH = P.HandOver(t, r, 'out', 'delivered', 'post_postman')
    if not ok then return false, whyH == 'cannot_carry' and 'recipient_full' or whyH end
    local bonus = P.Bonus(C.Job, src, C.Postman.Bonus, ('post_postman:%d'):format(id))
    RM.Notify(t, ('Der Brieftraeger bringt Euch: %s von %s.'):format(L.KIND[r.kind], r.from_name), 'success')
    P.Audit(src, 'hand_delivered', { id = id, to = r.to_box, bonus = bonus })
    return true, { view = P.View(src), result = { label = ('Zugestellt an %s'):format(P.Name(t)), amount = bonus > 0 and bonus or nil } }
end, { rate = 6, window = 10000 })

P.Callback('returnBag', function(src)
    if not P.OfficeAt(src, 'counter') then return false, 'not_at_counter' end
    local n = MySQL.update.await("UPDATE rm_post_mail SET status = 'ready', carrier_cid = '', updated_at = ? WHERE carrier_cid = ? AND status = 'out'", { now(), P.Cid(src) })
    if L.Int(n) == 0 then return false, 'bag_empty' end
    P.Audit(src, 'bag_returned', { count = n })
    return true, { view = P.View(src), result = { label = ('%d Sendung(en) zurueck ins Fach'):format(n) } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Postkutscher: Postsack an der Haltestelle laden und am Ziel abgeben (Fahrer einer Postkutsche)
---------------------------------------------------------------------------
local coachModels = {}
for _, m in ipairs(C.Coach.Models) do coachModels[joaat(m)] = true end

local function inCoach(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 then return false end
    return coachModels[GetEntityModel(veh)] == true
end

P.Callback('loadMail', function(src)
    local office = P.OfficeAt(src, 'coach')
    if not office then return false, 'not_at_stop' end
    if not inCoach(src) then return false, 'need_coach' end
    local cid = P.Cid(src)
    local okU, why = P.Use(src, C.Caps.Drive, { office = office.id })
    if not okU then return false, why end
    return RM.WithLock('post_coach:' .. cid, function()
        local have = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_post_mail WHERE carrier_cid = ? AND status = 'bagged'", { cid }))
        local room = C.Coach.BagMax - have
        if room <= 0 then return false, 'bag_full' end
        local n = MySQL.update.await(([[UPDATE rm_post_mail SET status = 'bagged', carrier_cid = ?, carrier_at = ?, updated_at = ?
            WHERE from_office = ? AND to_office <> from_office AND status = 'waiting' AND from_cid <> ? ORDER BY id LIMIT %d]]):format(room),
            { cid, now(), now(), office.id, cid })
        if L.Int(n) == 0 then return false, 'nothing_to_load' end
        P.Audit(src, 'mail_loaded', { office = office.id, count = n })
        return true, { view = P.View(src), result = { label = ('%d Sendung(en) im Postsack'):format(n) } }
    end)
end, { rate = 3, window = 10000 })

P.Callback('unloadMail', function(src)
    local office = P.OfficeAt(src, 'coach')
    if not office then return false, 'not_at_stop' end
    if not inCoach(src) then return false, 'need_coach' end
    local cid = P.Cid(src)
    return RM.WithLock('post_coach:' .. cid, function()
        local rows = MySQL.query.await("SELECT id, from_office, carrier_at FROM rm_post_mail WHERE carrier_cid = ? AND status = 'bagged' AND to_office = ?", { cid, office.id }) or {}
        if #rows == 0 then return false, 'nothing_for_here' end
        local done, early, ids = 0, 0, {}
        for _, r in ipairs(rows) do
            local minutes = P.Minutes(r.from_office, office.id) or 0
            if now() - L.Int(r.carrier_at) < minutes * C.Coach.MinSecondsPerMinute then
                early = early + 1
            elseif MySQL.update.await("UPDATE rm_post_mail SET status = 'ready', carrier_cid = '', eta = ?, updated_at = ? WHERE id = ? AND status = 'bagged' AND carrier_cid = ?",
                { now(), now(), r.id, cid }) == 1 then
                done = done + 1
                ids[#ids + 1] = L.Int(r.id)
            end
        end
        if done == 0 then return false, early > 0 and 'too_fast' or 'nothing_for_here' end
        local bonus = P.Bonus(C.Job, src, done * C.Coach.Bonus, ('post_coach:%s'):format(office.id))
        for _, id in ipairs(ids) do P.OnReady(id) end
        P.Audit(src, 'mail_unloaded', { office = office.id, count = done, early = early, bonus = bonus })
        return true, { view = P.View(src), result = { label = ('%d Sendung(en) abgegeben'):format(done), amount = bonus > 0 and bonus or nil } }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Kutschfahrten (NPC-Postkutsche)
---------------------------------------------------------------------------
local function myTickets(src)
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'coach_ticket' }) or {}) do
        local d = e.doc and e.doc.data or {}
        out[#out + 1] = { slot = e.slot, status = e.status, statusLabel = e.statusLabel, from = d.from, to = d.to, fromLabel = P.OfficeLabel(d.from),
            toLabel = P.OfficeLabel(d.to), minutes = L.Int(d.minutes), validUntil = e.doc and L.Int(e.doc.valid_until) or 0, holder = e.doc and e.doc.holder or '' }
    end
    return out
end

P.Callback('buyTicket', function(src, to)
    local office = P.OfficeAt(src, 'counter')
    if not office then return false, 'not_at_counter' end
    if type(to) ~= 'string' or not P.Office(to) or to == office.id then return false, 'invalid_destination' end
    local minutes = P.Minutes(office.id, to)
    if not minutes then return false, 'no_route' end
    local price = L.Fare(minutes, C.Fares)
    local unused = 0
    for _, t in ipairs(myTickets(src)) do if t.status == 'valid' then unused = unused + 1 end end
    if unused >= C.Fares.MaxUnused then return false, 'too_many_tickets' end
    if not RM.Bridge.CanCarryItem(src, C.Items.Ticket, 1) then return false, 'cannot_carry' end
    local cid = P.Cid(src)
    return RM.WithLock('post_ticket:' .. cid, function()
        if not RM.Bridge.RemoveMoney(src, price, 'cash', 'coach_ticket') then return false, 'insufficient_funds' end
        local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Ticket, {
            type = 'coach_ticket', holder_cid = cid, holder = P.Name(src), issuer_job = C.Job,
            valid_until = now() + C.Fares.ValidHours * 3600,
            data = { from = office.id, to = to, minutes = minutes, price = price },
        }, {
            label = ('Kutschfahrschein %s - %s'):format(P.OfficeLabel(office.id), P.OfficeLabel(to)),
            description = ('%d Min. Fahrzeit, %s. Gueltig %d Stunden ab Kauf.'):format(minutes, P.Money(price), C.Fares.ValidHours),
        })
        if not ok then
            RM.Bridge.AddMoney(src, price, 'cash', 'coach_ticket_refund')
            return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
        end
        P.Revenue(office.id, price, C.Job, ('coach_ticket:%s'):format(serial))
        P.Audit(src, 'coach_ticket', { from = office.id, to = to, price = price, serial = serial })
        return true, { view = P.View(src), result = { label = 'Fahrschein gekauft', amount = price } }
    end)
end, { rate = 4, window = 10000 })

P.Callback('board', function(src, slot)
    local office = P.OfficeAt(src, 'coach')
    if not office then return false, 'not_at_stop' end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    if RM.Travel.IsTraveling(src) then return false, 'traveling' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'coach_ticket' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'ticket_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        P.Audit(src, 'coach_ticket_forged', { slot = slot, serial = entry.doc and entry.doc.serial }, 3)
        return false, 'ticket_forged'
    end
    if entry.status ~= 'valid' then return false, 'ticket_invalid' end
    local d = entry.doc.data or {}
    if d.from ~= office.id then return false, 'wrong_office' end
    local dest = P.Office(d.to)
    if not dest then return false, 'invalid_destination' end
    local minutes = P.Minutes(office.id, d.to)
    if not minutes then return false, 'no_route' end
    local ok, why = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, src, C.Items.Ticket, slot, entry.doc.serial, 'coach_board')
    if not ok then return false, why or 'ticket_invalid' end
    local p = dest.coach
    local seconds = L.TravelSeconds(minutes, C.Travel)
    local okT, whyT = RM.Travel.Start(src, { x = p.x, y = p.y, z = p.z, h = p.w }, seconds, ('Kutschfahrt nach %s'):format(dest.label), {
        onArrive = function(s) RM.Notify(s, ('Ankunft: %s.'):format(dest.label), 'success') end,
    })
    if not okT then
        P.Audit(src, 'coach_travel_failed', { serial = entry.doc.serial, why = whyT }, 1)
        return false, whyT
    end
    P.Audit(src, 'coach_boarded', { from = office.id, to = d.to, serial = entry.doc.serial, seconds = seconds })
    return true, { travel = true, seconds = seconds }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht ergaenzen
---------------------------------------------------------------------------
function P.ExtendView(src, view, office)
    local cid = P.Cid(src)
    view.tickets = myTickets(src)
    if office then
        local fares = {}
        for _, o in ipairs(C.Offices) do
            local m = o.id ~= office.id and P.Minutes(office.id, o.id) or nil
            if m then fares[#fares + 1] = { id = o.id, label = o.label, minutes = m, price = L.Fare(m, C.Fares) } end
        end
        table.sort(fares, function(a, b) return a.minutes < b.minutes end)
        view.fares = fares
    end
    if view.caps.operate and office then
        local q = {}
        for _, r in ipairs(MySQL.query.await("SELECT id, from_name, to_box, to_office, body, created_at, from_cid FROM rm_post_mail WHERE kind = 'telegram' AND status = 'queued' AND from_office = ? ORDER BY id LIMIT 20", { office.id }) or {}) do
            q[#q + 1] = { id = L.Int(r.id), from = r.from_name, to = r.to_box, toOffice = P.OfficeLabel(r.to_office), words = L.Words(r.body), text = r.body,
                created = L.Int(r.created_at), own = r.from_cid == cid }
        end
        view.queue = q
    end
    if view.caps.deliver then
        local bag = {}
        for _, r in ipairs(MySQL.query.await("SELECT id, kind, to_cid, to_box, from_name FROM rm_post_mail WHERE carrier_cid = ? AND status = 'out' ORDER BY id", { cid }) or {}) do
            local t = P.SrcOf(r.to_cid)
            bag[#bag + 1] = { id = L.Int(r.id), kindLabel = L.KIND[r.kind], to = r.to_box, from = r.from_name, recipient = t and P.Name(t) or nil, online = t ~= nil }
        end
        view.bag = bag
        view.bagMax = C.Postman.BagMax
    end
    if view.caps.drive then
        local sack = {}
        for _, r in ipairs(MySQL.query.await("SELECT id, kind, to_office, from_office, carrier_at FROM rm_post_mail WHERE carrier_cid = ? AND status = 'bagged' ORDER BY to_office, id", { cid }) or {}) do
            local m = P.Minutes(r.from_office, r.to_office) or 0
            sack[#sack + 1] = { id = L.Int(r.id), kindLabel = L.KIND[r.kind], toOffice = P.OfficeLabel(r.to_office), to = r.to_office,
                readyAt = L.Int(r.carrier_at) + m * C.Coach.MinSecondsPerMinute }
        end
        view.sack = sack
        view.sackMax = C.Coach.BagMax
        if office then
            view.waitingHere = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_post_mail WHERE from_office = ? AND to_office <> from_office AND status = 'waiting'", { office.id }))
        end
        view.inCoach = inCoach(src)
    end
    local g = P.Intercepts[cid]
    view.intercept = g and g.untilAt > now() and { box = g.box, untilAt = g.untilAt } or nil
    view.now = now()
end

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
--- Amtliches Telegramm an eine Figur (sofort, mit Eilbote wenn online)
exports('SendSystemTelegram', function(toCid, fromName, text)
    if not P.Ready then return false, 'not_ready' end
    local box = P.Box(tostring(toCid or ''))
    if not box then return false, 'no_box' end
    text = L.CleanLine(text, C.Telegrams.MaxLength)
    if #text < 1 then return false, 'text_too_short' end
    local id = MySQL.insert.await([[INSERT INTO rm_post_mail (kind, mail_key, from_cid, from_name, from_box, to_box, to_cid, from_office, to_office,
        subject, body, courier, status, eta, created_at, updated_at) VALUES ('telegram', ?, 'system', ?, '', ?, ?, ?, ?, '', ?, 1, 'ready', ?, ?, ?)]],
        { L.Key(math.random), RM.V.Text(fromName, 64) or 'Telegraphenamt', box.code, toCid, box.office, box.office, text, now(), now(), now() })
    if id then P.OnReady(id) end
    return id ~= nil, id
end)

---------------------------------------------------------------------------
-- NPC-Takt: Laufzeiten, Telegraph ohne Personal, haengende Taschen und Postsaecke
---------------------------------------------------------------------------
CreateThread(function()
    while not P.Ready do Wait(1000) end
    while true do
        Wait(C.Mail.TickSeconds * 1000)
        local t = now()
        local due = MySQL.query.await("SELECT id FROM rm_post_mail WHERE status IN ('queued','waiting') AND eta <= ? ORDER BY id LIMIT 100", { t }) or {}
        for _, r in ipairs(due) do
            if MySQL.update.await("UPDATE rm_post_mail SET status = 'ready', updated_at = ? WHERE id = ? AND status IN ('queued','waiting') AND eta <= ?", { t, r.id, t }) == 1 then
                P.OnReady(L.Int(r.id))
            end
        end
        MySQL.update.await("UPDATE rm_post_mail SET status = 'ready', carrier_cid = '', updated_at = ? WHERE status = 'out' AND carrier_at < ?",
            { t, t - C.Postman.TimeoutMinutes * 60 })
        MySQL.update.await("UPDATE rm_post_mail SET status = 'waiting', carrier_cid = '', eta = ?, updated_at = ? WHERE status = 'bagged' AND carrier_at < ?",
            { t, t, t - C.Coach.TimeoutHours * 3600 })
        MySQL.update.await("DELETE FROM rm_post_mail WHERE kind = 'parcel' AND status = 'collected' AND updated_at < ?", { t - C.Mail.KeepDays * 86400 })
        for id, c in pairs(P.Courier) do
            if c.expires < t then endCourier(id) end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    P.Busy[src] = nil
    for id, c in pairs(P.Courier) do
        if c.src == src then endCourier(id) end
    end
end)

AddEventHandler('rm:playerLoaded', function(src, pub)
    if not P.Ready or type(pub) ~= 'table' or not pub.cid then return end
    local n = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_post_mail WHERE to_cid = ? AND status = 'ready'", { pub.cid }))
    if n > 0 then
        local b = P.Box(pub.cid)
        RM.Notify(src, ('Im Postfach %s liegen %d Sendung(en).'):format(b and b.code or '', n), 'info')
    end
end)
