--[[
    rm_fair_circus :: server/main.lua
    Wanderjahrmarkt: Aufenthalt je Ort (danach Weiterzug, frueher durch fair.manage), Tagespass am Tor, Tombola (signierte Lose,
    Ziehung beim Weiterzug), Manege (Auftritt mit fair.perform, Praemie nach fremdem Publikum, Trinkgeld), Direktion, Ansicht.
    Spiele, Punkte und Preisbude: server/games.lua.

    Anti-Exploit: Tombola-Topf liegt in der DB (rm_fair_stays.tombola_pot) und wird genau einmal gezogen (drawn 0 -> 1 bedingt);
    Losnummern und Verkaufsgrenze per bedingtem UPDATE; Pass mit Primaerschluessel (Aufenthalt, Charakter, Tag).
]]

Fair = { Ready = false, Stay = nil, Site = nil, PassCache = {}, Show = nil, TipAt = {} }
local F = Fair
local C = Config
local L = FairLogic
local RES = GetCurrentResourceName()

function F.Now() return os.time() end
function F.Audit(src, action, data, sev) RM.Audit(src, 'fair', action, data, sev or 0) end
function F.Cid(src) return src and RM.GetCid(src) or nil end
function F.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function F.Money(c) return RM.FormatMoney(c) end

function F.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not F.Ready or not F.Stay then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function F.SiteById(id)
    for _, s in ipairs(C.Sites) do if s.id == id then return s end end
    return nil
end

--- Weltkoordinate einer Bude am aktuellen Ort
function F.Point(name)
    local s, p = F.Site, C.Points[name]
    if not s or not p then return nil end
    return vector3(L.PointAt(s.center, s.heading, p.offset))
end

function F.At(src, name, radius)
    local pos, p = RM.GetCoords(src), F.Point(name)
    return pos ~= nil and p ~= nil and #(pos - p) <= (radius or (C.Radius + 1.5))
end

function F.OnSite(src)
    local pos = RM.GetCoords(src)
    return pos ~= nil and F.Site ~= nil and #(pos - F.Site.center) <= C.SiteRadius
end

---------------------------------------------------------------------------
-- Job-Creator und Kasse
---------------------------------------------------------------------------
function F.HasJob() return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) ~= nil end

function F.Has(src, cap)
    if not F.HasJob() then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) }) == true
end

function F.Use(src, cap)
    if not F.HasJob() then return false, 'no_job' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) })
end

function F.IsMember(src) return F.HasJob() and RM.SafeExport('rm_job_creator', 'IsMember', false, src, C.Job) == true end

function F.Funds() return F.HasJob() and (tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, C.Job)) or 0) or 0 end

function F.Take(amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if not F.HasJob() then return false end
    return RM.Jobs.RemoveJobFunds(C.Job, amount, reason) == true
end

function F.Give(amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if F.HasJob() and RM.Jobs.AddJobFunds(C.Job, amount, reason) then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, F.Site and F.Site.city or 'valentine', amount, reason) == true
end

--- Einnahme: Vergnuegungssteuer an die Stadt des Ortes, Rest in die Kasse. Rueckgabe: Steuer
function F.Income(gross, reason)
    gross = L.Int(gross)
    if gross <= 0 then return 0 end
    local tax = 0
    if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, F.Site.city, 'amusement', gross, reason)) end
    if tax < 0 or tax > gross then tax = 0 end
    F.Give(gross - tax, reason)
    return tax
end

function F.PayCid(cid, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

--- Nachricht an alle auf dem Platz
function F.Announce(msg, ntype)
    if not F.Site then return end
    for _, id in ipairs(RM.GetPlayersInRadius(F.Site.center, C.SiteRadius + 30.0) or {}) do RM.Notify(id, msg, ntype or 'info', 7000) end
end

---------------------------------------------------------------------------
-- Zustand fuer die Clients (nur bei Aenderung)
---------------------------------------------------------------------------
function F.Publish()
    local s, st = F.Site, F.Stay
    if not s or not st then GlobalState.rm_fair = nil return end
    GlobalState.rm_fair = {
        stay = st.id, site = s.id, label = s.label, x = s.center.x, y = s.center.y, z = s.center.z, heading = s.heading, endsAt = st.ends_at,
        show = F.Show and { name = F.Show.name, endsAt = F.Show.endsAt } or nil,
    }
end

---------------------------------------------------------------------------
-- Aufenthalte
---------------------------------------------------------------------------
local function rowToStay(r)
    return { id = tonumber(r.id), site = r.site, started_at = tonumber(r.started_at), ends_at = tonumber(r.ends_at), ended = tonumber(r.ended) == 1,
        tombola_pot = tonumber(r.tombola_pot) or 0, lots_sold = tonumber(r.lots_sold) or 0, drawn = tonumber(r.drawn) == 1 }
end

function F.NewStay(site, by)
    local t = F.Now()
    local id = MySQL.insert.await('INSERT INTO rm_fair_stays (site, started_at, ends_at, moved_by) VALUES (?, ?, ?, ?)', { site.id, t, t + C.Stay.Hours * 3600, by or '' })
    if not id then return false end
    F.Stay = { id = id, site = site.id, started_at = t, ends_at = t + C.Stay.Hours * 3600, ended = false, tombola_pot = 0, lots_sold = 0, drawn = false }
    F.Site = site
    F.PassCache = {}
    F.Publish()
    RM.Log('INFO', 'Jahrmarkt: Aufbau %s (Aufenthalt %d)', site.label, id)
    return true
end

--- Tombola eines Aufenthalts ziehen (genau einmal)
function F.Draw(stayId, siteId)
    local n = MySQL.update.await('UPDATE rm_fair_stays SET drawn = 1 WHERE id = ? AND drawn = 0', { stayId })
    if (n or 0) ~= 1 then return nil end
    local row = MySQL.single.await('SELECT tombola_pot FROM rm_fair_stays WHERE id = ?', { stayId }) or {}
    local pot = tonumber(row.tombola_pot) or 0
    local count = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM rm_fair_lots WHERE stay_id = ?', { stayId })) or 0
    local t = F.Now()
    if count == 0 or pot <= 0 then
        MySQL.insert.await('INSERT IGNORE INTO rm_fair_draws (stay_id, site, pot, drawn_at, paid) VALUES (?, ?, ?, ?, 1)', { stayId, siteId, pot, t })
        if pot > 0 then F.Give(pot, ('fair_tombola_nolots:%d'):format(stayId)) end
        return { number = 0, pot = pot }
    end
    local pick = math.random(0, count - 1)
    local lot = MySQL.single.await('SELECT number, cid, name FROM rm_fair_lots WHERE stay_id = ? ORDER BY number LIMIT 1 OFFSET ?', { stayId, pick })
    if not lot then return nil end
    local prize, share = L.TombolaSplit(pot, C.Tombola.FairShareBp)
    MySQL.insert.await('INSERT INTO rm_fair_draws (stay_id, site, number, cid, name, pot, prize, share, drawn_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { stayId, siteId, tonumber(lot.number), lot.cid, lot.name, pot, prize, share, t })
    if F.PayCid(lot.cid, prize, ('fair_tombola:%d'):format(stayId)) then
        MySQL.update.await('UPDATE rm_fair_draws SET paid = 1 WHERE stay_id = ?', { stayId })
    else
        RM.Log('ERROR', 'Tombola %d: Auszahlung an %s fehlgeschlagen (%s)', stayId, lot.cid, F.Money(prize))
    end
    F.Income(share, ('fair_tombola_share:%d'):format(stayId))
    local winner = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, lot.cid)
    winner = tonumber(type(winner) == 'table' and (winner.source or winner.src) or winner)
    if winner and GetPlayerName(winner) then RM.Notify(winner, ('Euer Los Nr. %d gewinnt die Tombola: %s!'):format(tonumber(lot.number), F.Money(prize)), 'success', 10000) end
    F.Audit(nil, 'tombola_draw', { stay = stayId, number = tonumber(lot.number), cid = lot.cid, pot = pot, prize = prize, share = share })
    return { number = tonumber(lot.number), name = lot.name, pot = pot, prize = prize }
end

--- Aufenthalt beenden, Tombola ziehen, am naechsten Ort aufbauen
function F.EndStay(by, nextSite)
    return RM.WithLock('fair_stay', function()
        local st = F.Stay
        if not st then return false, 'not_ready' end
        local n = MySQL.update.await('UPDATE rm_fair_stays SET ended = 1 WHERE id = ? AND ended = 0', { st.id })
        if (n or 0) ~= 1 then return false, 'already_moved' end
        if F.Show then F.EndShow('moved') end
        local res = F.Draw(st.id, st.site)
        if res and res.number > 0 then F.Announce(('Tombola-Ziehung: Los Nr. %d gewinnt %s. Der Jahrmarkt zieht weiter.'):format(res.number, F.Money(res.prize)), 'success')
        else F.Announce('Der Jahrmarkt baut ab und zieht weiter.', 'info') end
        if Games then Games.Sessions = {} end
        local okN = F.NewStay(nextSite or L.NextSite(C.Sites, st.site), by and F.Cid(by) or '')
        F.Audit(by, 'fair_move', { from = st.site, to = F.Site and F.Site.id, stay = st.id })
        return okN, okN and res or 'db_error'
    end)
end

function F.Load()
    local r = MySQL.single.await('SELECT * FROM rm_fair_stays WHERE ended = 0 ORDER BY id DESC LIMIT 1')
    if r and F.SiteById(r.site) then
        F.Stay, F.Site = rowToStay(r), F.SiteById(r.site)
        F.Publish()
    else
        if r then MySQL.update.await('UPDATE rm_fair_stays SET ended = 1 WHERE id = ?', { r.id }) end
        F.NewStay(C.Sites[1], 'system')
    end
    -- nicht gezogene, beendete Aufenthalte (Absturz beim Weiterzug) nachholen
    for _, x in ipairs(MySQL.query.await('SELECT id, site FROM rm_fair_stays WHERE ended = 1 AND drawn = 0') or {}) do F.Draw(tonumber(x.id), x.site) end
end

CreateThread(function()
    while true do
        Wait(60000)
        if F.Ready and F.Stay and F.Now() >= F.Stay.ends_at then F.EndStay(nil, nil) end
    end
end)

---------------------------------------------------------------------------
-- Tagespass
---------------------------------------------------------------------------
function F.HasPass(src)
    if F.IsMember(src) then return true end
    local cid = F.Cid(src)
    if not cid then return false end
    local key = cid .. ':' .. L.DayKey()
    if F.PassCache[key] then return true end
    local ok = MySQL.scalar.await('SELECT 1 FROM rm_fair_passes WHERE stay_id = ? AND cid = ? AND day_key = ?', { F.Stay.id, cid, L.DayKey() }) ~= nil
    if ok then F.PassCache[key] = true end
    return ok
end

F.Callback('fPass', function(src)
    if not F.At(src, 'gate') then return false, 'not_at_gate' end
    local cid = F.Cid(src)
    if not cid then return false, 'not_loaded' end
    if F.HasPass(src) then return false, 'already_have_pass' end
    return RM.WithLock('fair_pass:' .. cid, function()
        local price = C.Pass.Price
        if not RM.Bridge.RemoveMoney(src, price, 'cash', 'fair_pass') then return false, 'not_enough_money' end
        local n = MySQL.update.await('INSERT IGNORE INTO rm_fair_passes (stay_id, cid, day_key, price, created_at) VALUES (?, ?, ?, ?, ?)',
            { F.Stay.id, cid, L.DayKey(), price, F.Now() })
        if (n or 0) ~= 1 then
            RM.Bridge.AddMoney(src, price, 'cash', 'fair_pass_refund')
            return false, 'already_have_pass'
        end
        F.PassCache[cid .. ':' .. L.DayKey()] = true
        F.Income(price, 'fair_pass')
        F.Audit(src, 'pass', { stay = F.Stay.id, price = price })
        return true, { view = F.View(src), result = { label = 'Tagespass gekauft. Viel Vergnuegen!' } }
    end)
end)

---------------------------------------------------------------------------
-- Tombola
---------------------------------------------------------------------------
local function myLots(cid)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT number FROM rm_fair_lots WHERE stay_id = ? AND cid = ? ORDER BY number', { F.Stay.id, cid }) or {}) do out[#out + 1] = tonumber(r.number) end
    return out
end

F.Callback('fLots', function(src, qty)
    if not F.At(src, 'tombola') then return false, 'not_at_tombola' end
    if not F.HasPass(src) then return false, 'no_pass' end
    qty = RM.V.Int(qty, 1, C.Tombola.MaxPerPurchase)
    if not qty then return false, 'invalid_count' end
    local cid = F.Cid(src)
    if not cid then return false, 'not_loaded' end
    if not RM.Bridge.CanCarryItem(src, C.Items.Lot, qty) then return false, 'cannot_carry' end
    local st = F.Stay
    return RM.WithLock('fair_tombola:' .. st.id, function()
        if st ~= F.Stay or st.ended then return false, 'already_moved' end
        if #myLots(cid) + qty > C.Tombola.MaxPerCid then return false, 'lot_limit' end
        local cur = MySQL.single.await('SELECT lots_sold, ended FROM rm_fair_stays WHERE id = ?', { st.id })
        if not cur or tonumber(cur.ended) == 1 then return false, 'already_moved' end
        local sold = tonumber(cur.lots_sold) or 0
        if sold + qty > C.Tombola.MaxLots then return false, 'sold_out' end
        local price = C.Tombola.Price
        if not RM.Bridge.RemoveMoney(src, price * qty, 'cash', 'fair_tombola') then return false, 'not_enough_money' end
        local n = MySQL.update.await('UPDATE rm_fair_stays SET lots_sold = lots_sold + ?, tombola_pot = tombola_pot + ? WHERE id = ? AND ended = 0 AND lots_sold = ?',
            { qty, price * qty, st.id, sold })
        if (n or 0) ~= 1 then
            RM.Bridge.AddMoney(src, price * qty, 'cash', 'fair_tombola_refund')
            return false, 'lock_timeout'
        end
        st.lots_sold = sold + qty
        local issued, numbers = 0, {}
        for i = 1, qty do
            local number = sold + i
            local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Lot, {
                type = 'tombola_lot', holder_cid = cid, holder = F.Name(src), issuer_job = C.Job,
                data = { stay = st.id, number = number, site = st.site },
            }, {
                label = ('Tombola-Los Nr. %d'):format(number),
                description = ('Wanderjahrmarkt, %s. Ziehung beim Weiterzug. Der Gewinn geht an den Kaeufer.'):format(F.Site.label),
            })
            if not okD then break end
            MySQL.insert.await('INSERT INTO rm_fair_lots (stay_id, number, cid, name, serial, price, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
                { st.id, number, cid, F.Name(src), tostring(serial), price, F.Now() })
            issued = i
            numbers[#numbers + 1] = number
        end
        local missing = qty - issued
        if missing > 0 then
            MySQL.update.await('UPDATE rm_fair_stays SET tombola_pot = tombola_pot - ? WHERE id = ? AND tombola_pot >= ?', { price * missing, st.id, price * missing })
            RM.Bridge.AddMoney(src, price * missing, 'cash', 'fair_tombola_refund')
        end
        if issued == 0 then return false, 'document_failed' end
        st.tombola_pot = st.tombola_pot + price * issued
        F.Audit(src, 'lots', { stay = st.id, numbers = numbers })
        return true, { view = F.View(src), result = { label = ('Los(e) Nr. %s gekauft.'):format(table.concat(numbers, ', ')) } }
    end)
end)

---------------------------------------------------------------------------
-- Manege: Auftritt, Praemie, Trinkgeld
---------------------------------------------------------------------------
function F.EndShow(why)
    local sh = F.Show
    if not sh then return end
    F.Show = nil
    local aud = L.Audience(sh.samples, sh.seen)
    local ranFull = F.Now() >= sh.endsAt - 5
    local stoppedOk = why == 'stopped' and F.Now() - sh.startedAt >= C.Perform.MinMinutes * 60
    local premium = 0
    if (ranFull or stoppedOk) and aud >= C.Perform.MinAudience then
        premium = math.min(C.Perform.PremiumMax, C.Perform.PerGuest * aud)
        if not F.Take(premium, ('fair_show:%d'):format(sh.id)) then premium = 0
        elseif not F.PayCid(sh.cid, premium, ('fair_show:%d'):format(sh.id)) then F.Give(premium, 'fair_show_return') premium = 0 end
    end
    MySQL.update.await('UPDATE rm_fair_shows SET ended_at = ?, audience = ?, premium = ? WHERE id = ?', { F.Now(), aud, premium, sh.id })
    local psrc = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, sh.cid)
    psrc = tonumber(type(psrc) == 'table' and (psrc.source or psrc.src) or psrc)
    if psrc and GetPlayerName(psrc) then
        RM.Notify(psrc, premium > 0 and ('Auftritt beendet: %d Zuschauer, Praemie %s.'):format(aud, F.Money(premium))
            or ('Auftritt beendet: %d Zuschauer, keine Praemie.'):format(aud), premium > 0 and 'success' or 'info', 8000)
    end
    F.Audit(psrc, 'show_end', { show = sh.id, audience = aud, premium = premium, why = why })
    F.Publish()
end

CreateThread(function()
    while true do
        Wait(F.Show and C.Perform.SampleSeconds * 1000 or 10000)
        local sh = F.Show
        if sh then
            local psrc = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, sh.cid)
            psrc = tonumber(type(psrc) == 'table' and (psrc.source or psrc.src) or psrc)
            local ring = F.Point('ring')
            if not psrc or not GetPlayerName(psrc) or not RM.IsNear(psrc, ring, C.RingRadius * 2) then
                F.EndShow('performer_left')
            else
                sh.samples = sh.samples + 1
                for _, id in ipairs(RM.GetPlayersInRadius(ring, C.RingRadius + 6.0, psrc) or {}) do
                    local cid = F.Cid(id)
                    if cid and not F.IsMember(id) then sh.seen[cid] = (sh.seen[cid] or 0) + 1 end
                end
                if F.Now() >= sh.endsAt then F.EndShow('time') end
            end
        end
    end
end)

F.Callback('fPerformStart', function(src, minutes)
    if not F.Has(src, 'fair.perform') then return false, 'no_capability' end
    if not F.At(src, 'ring', C.RingRadius) then return false, 'not_at_ring' end
    if F.Show then return false, 'ring_busy' end
    minutes = RM.V.Int(minutes, C.Perform.MinMinutes, C.Perform.MaxMinutes)
    if not minutes then return false, 'invalid_duration' end
    local cid = F.Cid(src)
    local last = tonumber(MySQL.scalar.await('SELECT MAX(started_at) FROM rm_fair_shows WHERE cid = ?', { cid })) or 0
    if F.Now() - last < C.Perform.CooldownMinutes * 60 then return false, 'cooldown' end
    local okU, whyU = F.Use(src, 'fair.perform')
    if not okU then return false, whyU end
    return RM.WithLock('fair_show', function()
        if F.Show then return false, 'ring_busy' end
        local t = F.Now()
        local id = MySQL.insert.await('INSERT INTO rm_fair_shows (stay_id, cid, name, started_at) VALUES (?, ?, ?, ?)', { F.Stay.id, cid, F.Name(src), t })
        if not id then return false, 'db_error' end
        F.Show = { id = id, cid = cid, name = F.Name(src), startedAt = t, endsAt = t + minutes * 60, samples = 0, seen = {} }
        F.Publish()
        F.Announce(('In der Manege: %s! Vorstellung beginnt.'):format(F.Name(src)), 'info')
        F.Audit(src, 'show_start', { show = id, minutes = minutes })
        return true, { view = F.View(src), result = { label = 'Manege frei!' } }
    end)
end)

F.Callback('fPerformStop', function(src)
    local sh = F.Show
    if not sh or sh.cid ~= F.Cid(src) then return false, 'not_your_show' end
    RM.WithLock('fair_show', function() if F.Show == sh then F.EndShow('stopped') end end)
    return true, { view = F.View(src) }
end)

F.Callback('fTip', function(src, amount)
    local sh = F.Show
    if not sh then return false, 'no_show' end
    if not F.At(src, 'ring', C.RingRadius + 6.0) then return false, 'not_at_ring' end
    local target = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, sh.cid)
    target = tonumber(type(target) == 'table' and (target.source or target.src) or target)
    if not target or target == src or not GetPlayerName(target) then return false, 'invalid_target' end
    amount = RM.V.Int(amount, 1, C.Perform.TipMax)
    if not amount then return false, 'invalid_amount' end
    local t = GetGameTimer()
    if F.TipAt[src] and t - F.TipAt[src] < C.Perform.TipCooldownSeconds * 1000 then return false, 'cooldown' end
    F.TipAt[src] = t
    if not RM.SafeExport('rm_core_bridge', 'TransferMoney', false, src, target, amount, 'cash', 'fair_tip') then return false, 'not_enough_money' end
    RM.Notify(target, ('%s wirft Euch %s in den Hut.'):format(F.Name(src), F.Money(amount)), 'success')
    F.Audit(src, 'tip', { show = sh.id, amount = amount })
    return true, { view = F.View(src), result = { label = 'Trinkgeld in den Hut geworfen.' } }
end)

---------------------------------------------------------------------------
-- Direktion (fair.manage)
---------------------------------------------------------------------------
F.Callback('fMove', function(src, siteId)
    if not F.Has(src, 'fair.manage') then return false, 'no_capability' end
    if not F.OnSite(src) then return false, 'too_far' end
    local site = F.SiteById(siteId)
    if not site or site.id == F.Site.id then return false, 'invalid_site' end
    if F.Now() - F.Stay.started_at < C.Stay.MinHours * 3600 then return false, 'too_early_move' end
    local okU, whyU = F.Use(src, 'fair.manage')
    if not okU then return false, whyU end
    local ok, res = F.EndStay(src, site)
    if not ok then return false, res end
    return true, { view = F.View(src), result = { label = ('Abbau angeordnet. Naechster Halt: %s.'):format(site.label) } }
end)

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function lastDraws()
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT site, number, name, pot, prize, drawn_at FROM rm_fair_draws ORDER BY drawn_at DESC LIMIT 6') or {}) do
        local s = F.SiteById(r.site)
        out[#out + 1] = { site = s and s.label or r.site, number = tonumber(r.number), name = r.name, pot = tonumber(r.pot), prize = tonumber(r.prize), at = tonumber(r.drawn_at) }
    end
    return out
end

function F.View(src)
    local cid = F.Cid(src)
    local at = {}
    for name in pairs(C.Points) do at[name] = F.At(src, name, name == 'ring' and C.RingRadius + 6.0 or nil) end
    local manager = F.Has(src, 'fair.manage')
    local sites
    if manager then
        sites = {}
        for _, s in ipairs(C.Sites) do if s.id ~= F.Site.id then sites[#sites + 1] = { id = s.id, label = s.label } end end
    end
    return {
        stay = { id = F.Stay.id, site = F.Site.id, label = F.Site.label, startedAt = F.Stay.started_at, endsAt = F.Stay.ends_at,
            canMoveAt = F.Stay.started_at + C.Stay.MinHours * 3600 },
        at = at, onSite = F.OnSite(src), pass = F.HasPass(src), isMember = F.IsMember(src),
        points = Games and Games.PointsOf(cid) or { points = 0, earnedToday = 0 }, cap = C.Games.MaxPointsPerDay,
        prizes = Games and Games.PrizeList() or {},
        fees = { pass = C.Pass.Price, gallery = C.Games.Gallery.Fee, strength = C.Games.Strength.Fee, fortune = C.Games.Fortune.Fee },
        tombola = { price = C.Tombola.Price, pot = F.Stay.tombola_pot, sold = F.Stay.lots_sold, max = C.Tombola.MaxLots, maxPerCid = C.Tombola.MaxPerCid,
            maxPerPurchase = C.Tombola.MaxPerPurchase, shareBp = C.Tombola.FairShareBp, mine = myLots(cid) },
        draws = lastDraws(),
        show = F.Show and { name = F.Show.name, endsAt = F.Show.endsAt, mine = F.Show.cid == cid } or nil,
        isPerformer = F.Has(src, 'fair.perform'), isManager = manager, sites = sites, funds = manager and F.Funds() or nil,
        perform = { min = C.Perform.MinMinutes, max = C.Perform.MaxMinutes, perGuest = C.Perform.PerGuest, premiumMax = C.Perform.PremiumMax,
            minAudience = C.Perform.MinAudience, tipMax = C.Perform.TipMax },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash') or 0, now = F.Now(),
    }
end

F.Callback('fView', function(src)
    if not F.OnSite(src) then return false, 'too_far' end
    return true, F.View(src)
end)

---------------------------------------------------------------------------
-- Exporte und Start
---------------------------------------------------------------------------
exports('IsReady', function() return F.Ready end)
exports('GetFairSite', function()
    if not F.Site or not F.Stay then return nil end
    return { id = F.Site.id, label = F.Site.label, center = F.Site.center, city = F.Site.city, startedAt = F.Stay.started_at, endsAt = F.Stay.ends_at }
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_fair.sql' }) then
        RM.Log('ERROR', 'rm_fair_circus: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    F.Load()
    F.Ready = true
    if not F.HasJob() then RM.Log('WARN', 'rm_fair_circus: Job %s fehlt im Job-Creator - Einnahmen gehen an die Stadtkasse, Manege und Direktion gesperrt.', C.Job) end
end)

AddEventHandler('playerDropped', function() F.TipAt[source] = nil end)
