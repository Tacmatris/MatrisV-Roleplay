--[[
    rm_theater_boxing :: server/theater.lua
    Spielplan (theater.manage), Kartenverkauf (signierte Karte document_theater_ticket mit Platznummer), Einlass
    (Karte wird eingeloest), Trinkgeld an Darsteller im Saal, Bewertung 1-5 einmal je Zuschauer, Gage aus der Kasse.

    Anti-Exploit:
      - Verkauf: Geld zuerst, dann "sold = sold + n WHERE sold + n <= capacity" (bedingt), dann Karten; Rueckbuchung bei Fehlern.
      - Einlass: RedeemDocument (atomar, Kopien scheitern) und Publikum-Zeile mit Primaerschluessel (show, cid).
      - Gage: nur nach dem Ende, nur einmal (gage_paid 0 -> 1 bedingt) und nur bei Mindestpublikum fremder Zuschauer.
      - Bewertung: "rating IS NULL" bedingt, nur eingelassene Zuschauer, nicht das Ensemble.
]]

Theater = { Shows = {}, TipAt = {} }
local T = Theater
local S = Stage
local C = Config
local L = StageLogic

local function showRow(id) return T.Shows[tonumber(id)] end

local function ensembleOf(sh)
    local out = {}
    for _, e in ipairs(sh.ensemble or {}) do out[#out + 1] = { cid = e.cid, name = e.name } end
    return out
end

local function inEnsemble(sh, cid)
    for _, e in ipairs(sh.ensemble or {}) do if e.cid == cid then return true end end
    return false
end

local function phase(sh) return L.Phase(sh, S.Now(), C.Shows) end

function T.GetShow(id)
    local sh = showRow(id)
    if not sh then return nil end
    return { id = sh.id, venue = sh.venue, title = sh.title, starts_at = sh.starts_at, duration = sh.duration, price = sh.price,
        capacity = sh.capacity, sold = sh.sold, status = sh.status, phase = phase(sh) }
end

local function syncStage(v)
    local cur = nil
    for _, sh in pairs(T.Shows) do
        if sh.venue == v.id then
            local ph = phase(sh)
            if ph == 'running' or ph == 'doors' then
                if not cur or ph == 'running' then cur = { title = sh.title, phase = ph, starts_at = sh.starts_at, show = sh.id } end
            end
        end
    end
    S.SetState(v.id, cur)
end

local function save(sh)
    MySQL.update.await('UPDATE rm_theater_shows SET title = ?, text = ?, ensemble = ? WHERE id = ?',
        { sh.title, sh.text, RM.JsonEncode(sh.ensemble or {}), sh.id })
end

--- Zustand einer Vorstellung in der DB setzen (bedingt), Rueckgabe: true wenn genau eine Zeile
local function setStatus(sh, from, to)
    local n = MySQL.update.await('UPDATE rm_theater_shows SET status = ? WHERE id = ? AND status = ?', { to, sh.id, from })
    if (n or 0) ~= 1 then return false end
    sh.status = to
    return true
end

--- Vorstellung absagen (nur 'planned'): Kartenpreise aus der Kasse zurueck, Karten gesperrt. Rueckgabe: true, erstattet | false
function T.Cancel(sh, v, by, why)
    if not setStatus(sh, 'planned', 'cancelled') then return false, 'show_closed' end
    local refunded = 0
    if C.Shows.RefundOnCancel then
        for _, r in ipairs(MySQL.query.await('SELECT id, cid, amount, serials FROM rm_theater_sales WHERE show_id = ? AND refunded = 0', { sh.id }) or {}) do
            local n = MySQL.update.await('UPDATE rm_theater_sales SET refunded = 1 WHERE id = ? AND refunded = 0', { r.id })
            if (n or 0) == 1 then
                local amt = tonumber(r.amount) or 0
                if S.Take(v, amt, ('theater_refund:%d'):format(sh.id)) then
                    if S.PayCid(r.cid, amt, 'theater_refund') then refunded = refunded + amt
                    else
                        S.Give(v, amt, ('theater_refund_failed:%d'):format(sh.id))
                        MySQL.update.await('UPDATE rm_theater_sales SET refunded = 0 WHERE id = ?', { r.id })
                    end
                else
                    MySQL.update.await('UPDATE rm_theater_sales SET refunded = 0 WHERE id = ?', { r.id })
                    RM.Log('WARN', 'Theater %d: Kasse reicht nicht fuer Erstattung an %s (%s)', sh.id, r.cid, S.Money(amt))
                end
                for serial in tostring(r.serials or ''):gmatch('[^,]+') do RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, serial, 'show_cancelled', by) end
            end
        end
    end
    syncStage(v)
    S.Audit(by, 'show_cancel', { show = sh.id, refunded = refunded, why = why }, 1)
    return true, refunded
end

---------------------------------------------------------------------------
-- Laden und automatisches Ende
---------------------------------------------------------------------------
function T.Load()
    local cutoff = S.Now() - 7 * 86400
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_theater_shows WHERE starts_at >= ? OR status IN ('planned','running')", { cutoff }) or {}) do
        r.id = tonumber(r.id)
        r.starts_at, r.duration, r.price = tonumber(r.starts_at), tonumber(r.duration), tonumber(r.price)
        r.capacity, r.sold, r.revenue = tonumber(r.capacity), tonumber(r.sold), tonumber(r.revenue) or 0
        r.gage_paid = tonumber(r.gage_paid) == 1
        r.ensemble = RM.JsonDecode(r.ensemble, {}) or {}
        if S.Venue(r.venue) then T.Shows[r.id] = r end
    end
    for _, v in ipairs(C.Venues) do if v.kind == 'theater' then syncStage(v) end end
end

CreateThread(function()
    while true do
        Wait(30000)
        if S.Ready then
            local t = S.Now()
            for id, sh in pairs(T.Shows) do
                if (sh.status == 'planned' or sh.status == 'running') and phase(sh) == 'ended' then
                    if sh.status == 'planned' then
                        -- nie begonnen: absagen und erstatten (keine Gage fuer eine Vorstellung, die nicht stattfand)
                        RM.WithLock('theater_sell:' .. id, function() return T.Cancel(sh, S.Venue(sh.venue), nil, 'never_started') end)
                    elseif setStatus(sh, 'running', 'ended') then
                        S.Audit(nil, 'show_auto_end', { show = id })
                    end
                end
                if (sh.status == 'ended' or sh.status == 'cancelled') and t - sh.starts_at > 7 * 86400 then T.Shows[id] = nil end
            end
            for _, v in ipairs(C.Venues) do if v.kind == 'theater' then syncStage(v) end end
        end
    end
end)

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function myTickets(src)
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'theater_ticket' }) or {}) do
        local d = e.doc and e.doc.data or {}
        local sh = showRow(d.show)
        out[#out + 1] = { slot = e.slot, status = e.status, statusLabel = e.statusLabel, show = L.Int(d.show), seat = L.Int(d.seat),
            title = sh and sh.title or tostring(d.title or '?'), startsAt = sh and sh.starts_at or L.Int(d.starts_at), venue = d.venue }
    end
    return out
end

local function audienceOf(id)
    local r = MySQL.single.await('SELECT COUNT(*) AS n, SUM(staff = 0) AS guests, AVG(rating) AS avg, COUNT(rating) AS rated FROM rm_theater_audience WHERE show_id = ?', { id }) or {}
    return { count = tonumber(r.n) or 0, guests = tonumber(r.guests) or 0, avg = r.avg and math.floor(tonumber(r.avg) * 10 + 0.5) / 10 or nil, rated = tonumber(r.rated) or 0 }
end

local function myEntry(id, cid)
    return MySQL.single.await('SELECT entered_at, rating FROM rm_theater_audience WHERE show_id = ? AND cid = ?', { id, cid })
end

function T.View(src, v)
    local cid = S.Cid(src)
    local manager = S.Has(src, 'theater.manage', v)
    local shows = {}
    for _, sh in pairs(T.Shows) do
        if sh.venue == v.id then
            local ph = phase(sh)
            if manager or ph ~= 'cancelled' then
                local e = { id = sh.id, title = sh.title, text = sh.text, startsAt = sh.starts_at, duration = sh.duration, price = sh.price,
                    capacity = sh.capacity, sold = sh.sold, status = sh.status, phase = ph, ensemble = ensembleOf(sh), gagePaid = sh.gage_paid }
                if ph == 'running' or ph == 'ended' or ph == 'doors' then
                    local me = myEntry(sh.id, cid)
                    e.entered = me ~= nil
                    e.myRating = me and tonumber(me.rating) or nil
                    e.canRate = me ~= nil and me.rating == nil and not inEnsemble(sh, cid) and (ph == 'running' or ph == 'ended')
                        and S.Now() <= sh.starts_at + C.Shows.RateHours * 3600
                end
                if manager then e.audience = audienceOf(sh.id); e.revenue = sh.revenue end
                shows[#shows + 1] = e
            end
        end
    end
    table.sort(shows, function(a, b) return a.startsAt < b.startsAt end)

    local current = S.State[v.id]
    local performers = {}
    if current and S.AtVenue(src, v, true) then
        local sh = showRow(current.show)
        if sh then
            for _, e in ipairs(sh.ensemble or {}) do
                local p = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, e.cid)
                local psrc = tonumber(type(p) == 'table' and (p.source or p.src) or p)
                if psrc and psrc ~= src and RM.IsNear(psrc, v.hall.center, v.hall.radius) then performers[#performers + 1] = { id = psrc, name = e.name } end
            end
        end
    end

    return {
        kind = 'theater', venue = { id = v.id, label = v.label, seats = v.seats, hasJob = S.HasJob(v) },
        at = { office = S.Near(src, v.boxOffice), entrance = S.Near(src, v.entrance), hall = S.AtVenue(src, v, true) },
        shows = shows, tickets = myTickets(src), performers = performers, current = current,
        isManager = manager, funds = manager and S.Funds(v) or nil,
        staff = manager and S.OnDutyNear(v, v.stage, 60.0) or nil,
        limits = { minutesMin = C.Shows.LeadMinutesMin, minutesMax = C.Shows.LeadMinutesMax, durationMin = C.Shows.DurationMin, durationMax = C.Shows.DurationMax,
            priceMin = C.Shows.PriceMin, priceMax = C.Shows.PriceMax, maxEnsemble = C.Shows.MaxEnsemble, maxTickets = C.Shows.MaxTicketsPerPurchase,
            tipMax = C.Tips.Max, gageMax = C.Gage.MaxPerPerformer, minAudience = C.Gage.MinAudience },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash') or 0, now = S.Now(),
    }
end

local function theaterOf(src, venueId, wide)
    local v = S.Venue(venueId)
    if not v or v.kind ~= 'theater' then return nil, 'invalid_venue' end
    if not S.AtVenue(src, v, wide) then return nil, 'too_far' end
    return v
end

local function ok(src, v, extra)
    local out = { view = T.View(src, v) }
    if extra then for k, x in pairs(extra) do out[k] = x end end
    return true, out
end

S.Callback('thView', function(src, venueId)
    local v, err = theaterOf(src, venueId, true)
    if not v then return false, err end
    return true, T.View(src, v)
end)

---------------------------------------------------------------------------
-- Kartenverkauf und Einlass
---------------------------------------------------------------------------
S.Callback('thBuy', function(src, venueId, showId, qty)
    local v, err = theaterOf(src, venueId)
    if not v then return false, err end
    if not S.Near(src, v.boxOffice) then return false, 'not_at_office' end
    local sh = showRow(RM.V.Int(showId, 1, 2 ^ 31))
    if not sh or sh.venue ~= v.id then return false, 'invalid_show' end
    local ph = phase(sh)
    if ph ~= 'planned' and ph ~= 'doors' and ph ~= 'running' then return false, 'show_closed' end
    qty = RM.V.Int(qty, 1, C.Shows.MaxTicketsPerPurchase)
    if not qty then return false, 'invalid_count' end
    local cid = S.Cid(src)
    if not cid then return false, 'not_loaded' end
    if not RM.Bridge.CanCarryItem(src, C.Items.Ticket, qty) then return false, 'cannot_carry' end
    return RM.WithLock('theater_sell:' .. sh.id, function()
        local total = sh.price * qty
        if not RM.Bridge.RemoveMoney(src, total, 'cash', 'theater_ticket') then return false, 'not_enough_money' end
        local n = MySQL.update.await("UPDATE rm_theater_shows SET sold = sold + ? WHERE id = ? AND sold + ? <= capacity AND status IN ('planned','running')", { qty, sh.id, qty })
        if (n or 0) ~= 1 then
            RM.Bridge.AddMoney(src, total, 'cash', 'theater_ticket_refund')
            return false, 'sold_out'
        end
        local first = sh.sold
        sh.sold = sh.sold + qty
        local serials, issued = {}, 0
        for i, seat in ipairs(L.Seats(first, qty)) do
            local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Ticket, {
                type = 'theater_ticket', holder_cid = cid, holder = S.Name(src), issuer_job = v.job,
                valid_until = sh.starts_at + sh.duration + C.Shows.AutoEndGraceMinutes * 60 + 3600,
                data = { show = sh.id, seat = seat, venue = v.id, title = sh.title:sub(1, 48), starts_at = sh.starts_at },
            }, {
                label = ('Eintrittskarte: %s'):format(sh.title),
                description = ('%s, Platz %d. Beginn %s. Preis %s.'):format(v.label, seat, os.date('%d.%m. %H:%M', sh.starts_at), S.Money(sh.price)),
            })
            if not okD then break end
            issued = i
            serials[#serials + 1] = serial
        end
        local missing = qty - issued
        if missing > 0 then
            MySQL.update.await('UPDATE rm_theater_shows SET sold = sold - ? WHERE id = ? AND sold >= ?', { missing, sh.id, missing })
            sh.sold = sh.sold - missing
            RM.Bridge.AddMoney(src, sh.price * missing, 'cash', 'theater_ticket_refund')
        end
        if issued == 0 then return false, 'document_failed' end
        local gross = sh.price * issued
        S.Income(v, gross, ('theater_ticket:%d'):format(sh.id))
        MySQL.update.await('UPDATE rm_theater_shows SET revenue = revenue + ? WHERE id = ?', { gross, sh.id })
        sh.revenue = sh.revenue + gross
        MySQL.insert.await('INSERT INTO rm_theater_sales (show_id, cid, qty, amount, serials, created_at) VALUES (?, ?, ?, ?, ?, ?)',
            { sh.id, cid, issued, gross, table.concat(serials, ','):sub(1, 255), S.Now() })
        S.Audit(src, 'ticket_buy', { show = sh.id, qty = issued, amount = gross })
        return ok(src, v, { result = { label = ('%d Karte(n) gekauft.'):format(issued) } })
    end)
end)

S.Callback('thEnter', function(src, venueId, slot)
    local v, err = theaterOf(src, venueId)
    if not v then return false, err end
    if not S.Near(src, v.entrance) then return false, 'not_at_entrance' end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_input' end
    local cid = S.Cid(src)
    if not cid then return false, 'not_loaded' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Ticket, { type = 'theater_ticket' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'ticket_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        S.Audit(src, 'ticket_forged', { slot = slot, serial = entry.doc and entry.doc.serial }, 3)
        return false, 'ticket_forged'
    end
    if entry.status ~= 'valid' then return false, 'ticket_invalid' end
    local d = entry.doc.data or {}
    local sh = showRow(d.show)
    if not sh or sh.venue ~= v.id or d.venue ~= v.id then return false, 'wrong_venue' end
    local ph = phase(sh)
    if ph ~= 'doors' and ph ~= 'running' then return false, ph == 'planned' and 'doors_closed' or 'show_closed' end
    return RM.WithLock('theater_enter:' .. sh.id .. ':' .. cid, function()
        if myEntry(sh.id, cid) then return false, 'already_entered' end
        local okR, why = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, src, C.Items.Ticket, slot, entry.doc.serial, ('theater:%d'):format(sh.id))
        if not okR then return false, why or 'ticket_invalid' end
        local staff = (S.IsMember(src, v) or inEnsemble(sh, cid)) and 1 or 0
        MySQL.insert.await('INSERT IGNORE INTO rm_theater_audience (show_id, cid, entered_at, staff) VALUES (?, ?, ?, ?)', { sh.id, cid, S.Now(), staff })
        S.Audit(src, 'enter', { show = sh.id, seat = d.seat, serial = entry.doc.serial })
        return ok(src, v, { result = { label = ('Willkommen! Platz %d.'):format(L.Int(d.seat)) } })
    end)
end)

---------------------------------------------------------------------------
-- Publikum: Trinkgeld und Bewertung
---------------------------------------------------------------------------
S.Callback('thTip', function(src, venueId, target, amount)
    local v, err = theaterOf(src, venueId, true)
    if not v then return false, err end
    local cur = S.State[v.id]
    local sh = cur and showRow(cur.show)
    if not sh or phase(sh) ~= 'running' then return false, 'no_show' end
    target = RM.V.ServerId(target)
    if not target or target == src or not GetPlayerName(target) then return false, 'invalid_target' end
    if not inEnsemble(sh, S.Cid(target)) or not RM.IsNear(target, v.hall.center, v.hall.radius) then return false, 'not_performer' end
    amount = RM.V.Int(amount, 1, C.Tips.Max)
    if not amount then return false, 'invalid_amount' end
    local t = GetGameTimer()
    if T.TipAt[src] and t - T.TipAt[src] < C.Tips.CooldownSeconds * 1000 then return false, 'cooldown' end
    T.TipAt[src] = t
    local okT = RM.SafeExport('rm_core_bridge', 'TransferMoney', false, src, target, amount, 'cash', 'theater_tip')
    if not okT then return false, 'not_enough_money' end
    RM.Notify(target, ('%s gibt Euch %s Trinkgeld.'):format(S.Name(src), S.Money(amount)), 'success')
    S.Audit(src, 'tip', { show = sh.id, to = S.Cid(target), amount = amount })
    return ok(src, v, { result = { label = 'Trinkgeld gegeben.' } })
end)

S.Callback('thRate', function(src, venueId, showId, stars)
    local v, err = theaterOf(src, venueId, true)
    if not v then return false, err end
    local sh = showRow(RM.V.Int(showId, 1, 2 ^ 31))
    if not sh or sh.venue ~= v.id then return false, 'invalid_show' end
    stars = RM.V.Int(stars, 1, 5)
    if not stars then return false, 'invalid_input' end
    local ph = phase(sh)
    if (ph ~= 'running' and ph ~= 'ended') or S.Now() > sh.starts_at + C.Shows.RateHours * 3600 then return false, 'rating_closed' end
    local cid = S.Cid(src)
    if inEnsemble(sh, cid) then return false, 'own_show' end
    local n = MySQL.update.await('UPDATE rm_theater_audience SET rating = ? WHERE show_id = ? AND cid = ? AND rating IS NULL AND staff = 0', { stars, sh.id, cid })
    if (n or 0) ~= 1 then return false, 'cannot_rate' end
    S.Audit(src, 'rate', { show = sh.id, stars = stars })
    return ok(src, v, { result = { label = 'Danke fuer Eure Bewertung.' } })
end)

---------------------------------------------------------------------------
-- Intendanz (theater.manage)
---------------------------------------------------------------------------
local function manager(src, venueId)
    local v, err = theaterOf(src, venueId, true)
    if not v then return nil, err end
    if not S.HasJob(v) then return nil, 'no_job' end
    if not S.Has(src, 'theater.manage', v) then return nil, 'no_capability' end
    return v
end

local function ownShow(v, showId)
    local sh = showRow(RM.V.Int(showId, 1, 2 ^ 31))
    if not sh or sh.venue ~= v.id then return nil, 'invalid_show' end
    return sh
end

S.Callback('thPlan', function(src, venueId, input)
    local v, err = manager(src, venueId)
    if not v then return false, err end
    local sh, why = L.ValidShow(input, C.Shows, v.seats)
    if not sh then return false, why end
    local planned = 0
    for _, x in pairs(T.Shows) do if x.venue == v.id and (x.status == 'planned' or x.status == 'running') then planned = planned + 1 end end
    if planned >= C.Shows.MaxPlanned then return false, 'too_many_shows' end
    local okU, whyU = S.Use(src, 'theater.manage', v)
    if not okU then return false, whyU end
    local t = S.Now()
    local startsAt = t + sh.startIn
    local id = MySQL.insert.await('INSERT INTO rm_theater_shows (venue, title, text, starts_at, duration, price, capacity, ensemble, created_by, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { v.id, sh.title, sh.text, startsAt, sh.duration, sh.price, sh.capacity, '[]', S.Cid(src) or '', t })
    if not id then return false, 'db_error' end
    T.Shows[id] = { id = id, venue = v.id, title = sh.title, text = sh.text, starts_at = startsAt, duration = sh.duration, price = sh.price,
        capacity = sh.capacity, sold = 0, status = 'planned', ensemble = {}, created_by = S.Cid(src), gage_paid = false, revenue = 0, created_at = t }
    S.Audit(src, 'show_plan', { show = id, title = sh.title, starts_at = startsAt, price = sh.price })
    syncStage(v)
    return ok(src, v, { result = { label = 'Vorstellung eingeplant.' } })
end)

S.Callback('thEnsemble', function(src, venueId, showId, target, add)
    local v, err = manager(src, venueId)
    if not v then return false, err end
    local sh, e2 = ownShow(v, showId)
    if not sh then return false, e2 end
    if sh.status ~= 'planned' and sh.status ~= 'running' then return false, 'show_closed' end
    if add then
        target = RM.V.ServerId(target)
        if not target or not GetPlayerName(target) or not S.IsMember(target, v) then return false, 'not_member' end
        local cid = S.Cid(target)
        if inEnsemble(sh, cid) then return false, 'already_listed' end
        if #sh.ensemble >= C.Shows.MaxEnsemble then return false, 'ensemble_full' end
        sh.ensemble[#sh.ensemble + 1] = { cid = cid, name = S.Name(target) }
    else
        local cid = RM.V.Str(target, 64)
        local keep = {}
        for _, e in ipairs(sh.ensemble) do if e.cid ~= cid then keep[#keep + 1] = e end end
        sh.ensemble = keep
    end
    save(sh)
    S.Audit(src, 'ensemble', { show = sh.id, add = add and true or false, n = #sh.ensemble })
    return ok(src, v)
end)

S.Callback('thStart', function(src, venueId, showId)
    local v, err = manager(src, venueId)
    if not v then return false, err end
    local sh, e2 = ownShow(v, showId)
    if not sh then return false, e2 end
    if phase(sh) ~= 'doors' then return false, 'not_doors' end
    for _, x in pairs(T.Shows) do if x.venue == v.id and x.id ~= sh.id and x.status == 'running' then return false, 'stage_busy' end end
    if not setStatus(sh, 'planned', 'running') then return false, 'show_closed' end
    syncStage(v)
    S.Push(v, 'curtain', { show = sh.id, title = sh.title, up = true })
    S.Audit(src, 'show_start', { show = sh.id })
    return ok(src, v, { result = { label = 'Vorhang auf!' } })
end)

S.Callback('thFinish', function(src, venueId, showId)
    local v, err = manager(src, venueId)
    if not v then return false, err end
    local sh, e2 = ownShow(v, showId)
    if not sh then return false, e2 end
    if not setStatus(sh, 'running', 'ended') then return false, 'not_running' end
    syncStage(v)
    S.Push(v, 'curtain', { show = sh.id, title = sh.title, up = false })
    S.Audit(src, 'show_end', { show = sh.id })
    return ok(src, v, { result = { label = 'Vorhang zu. Applaus!' } })
end)

S.Callback('thCancel', function(src, venueId, showId)
    local v, err = manager(src, venueId)
    if not v then return false, err end
    local sh, e2 = ownShow(v, showId)
    if not sh then return false, e2 end
    local done, refunded = RM.WithLock('theater_sell:' .. sh.id, function() return T.Cancel(sh, v, src, 'manager') end)
    if not done then return false, refunded or 'show_closed' end
    return ok(src, v, { result = { label = ('Abgesagt. Erstattet: %s.'):format(S.Money(refunded)) } })
end)

S.Callback('thGage', function(src, venueId, showId, perPerformer)
    local v, err = manager(src, venueId)
    if not v then return false, err end
    local sh, e2 = ownShow(v, showId)
    if not sh then return false, e2 end
    if sh.status ~= 'ended' then return false, 'not_ended' end
    if sh.gage_paid then return false, 'already_paid' end
    perPerformer = RM.V.Int(perPerformer, 1, C.Gage.MaxPerPerformer)
    if not perPerformer then return false, 'invalid_amount' end
    if #sh.ensemble == 0 then return false, 'no_ensemble' end
    local aud = audienceOf(sh.id)
    if aud.guests < C.Gage.MinAudience then return false, 'audience_too_small' end
    local okU, whyU = S.Use(src, 'theater.manage', v)
    if not okU then return false, whyU end
    return RM.WithLock('theater_gage:' .. sh.id, function()
        local n = MySQL.update.await("UPDATE rm_theater_shows SET gage_paid = 1 WHERE id = ? AND gage_paid = 0 AND status = 'ended'", { sh.id })
        if (n or 0) ~= 1 then return false, 'already_paid' end
        local total = perPerformer * #sh.ensemble
        if not S.Take(v, total, ('theater_gage:%d'):format(sh.id)) then
            MySQL.update.await('UPDATE rm_theater_shows SET gage_paid = 0 WHERE id = ?', { sh.id })
            return false, 'not_enough_funds'
        end
        sh.gage_paid = true
        local paid = 0
        for _, e in ipairs(sh.ensemble) do
            if S.PayCid(e.cid, perPerformer, ('theater_gage:%d'):format(sh.id)) then paid = paid + perPerformer
            else RM.Log('ERROR', 'Gage fehlgeschlagen: Vorstellung %d an %s', sh.id, e.cid) end
        end
        if paid < total then S.Give(v, total - paid, ('theater_gage_return:%d'):format(sh.id)) end
        S.Audit(src, 'gage', { show = sh.id, per = perPerformer, total = paid })
        return ok(src, v, { result = { label = ('Gage ausgezahlt: %s.'):format(S.Money(paid)) } })
    end)
end)

AddEventHandler('playerDropped', function() T.TipAt[source] = nil end)
