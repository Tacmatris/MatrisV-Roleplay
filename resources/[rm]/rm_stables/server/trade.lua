--[[
    rm_stables :: server/trade.lua
    Pferdehandel und Wagenkauf.

    Schutz:
      * Besitzwechsel nur per bedingtem UPDATE (WHERE owner_cid = Verkaeufer AND status = 'stabled'); scheitert es, wird erstattet.
      * Kaeufer zahlt zuerst (Bank/Bargeld), Verkaeufer erhaelt erst nach erfolgreichem Besitzwechsel (Preis - Handelsabgabe).
      * NPC-Ankauf hoechstens 50 % des Werts (gezuechtet 30 %), erst nach 24 h Besitz, Tageskappe je Charakter.
      * Stall-Job kauft mit stable.trade (max_amount) aus der Job-Kasse, nie vom eigenen Haendler (self_approval).
      * Stall-Bestand nur im Preisband um den Wert; Mitglieder des Stall-Jobs kaufen nicht aus dem eigenen Bestand.
      * Papiere des Vorbesitzers werden widerrufen, der Kaeufer erhaelt neue.
]]

local V, C, L = Stables, Config, StablesLogic
local T = C.Trade
local DAY = 86400

local function ctxAt(stable) return { job = C.Job, coords = stable.coords } end

--- Spieler im Umkreis des Stalls (fuer Verkauf/Ankauf)
V.OverviewParts.nearby = function(src, cid, stableId, stable)
    local out = {}
    for _, s in ipairs(RM.GetPlayersInRadius(stable.coords, 8.0, src)) do
        if RM.IsPlayerLoaded(s) then out[#out + 1] = { id = s, name = V.Name(s) } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function stockRows(stableId, listedOnly)
    local sql = "SELECT * FROM rm_horses WHERE owner_cid = ? AND stable = ? AND status = 'stabled'" .. (listedOnly and ' AND sale_price > 0' or '') .. ' ORDER BY id'
    local out = {}
    for _, r in ipairs(MySQL.query.await(sql, { C.JobOwner, stableId }) or {}) do out[#out + 1] = V.Decode(r) end
    return out
end

V.OverviewParts.stock = function(src, cid, stableId)
    local out, now = {}, os.time()
    for _, h in ipairs(stockRows(stableId, true)) do
        local o = V.HorseOut(h, stableId, now)
        o.price = h.sale_price
        o.tax = V.TaxOf(C.Stables[stableId].city, 'sales', h.sale_price)
        out[#out + 1] = o
    end
    return out
end

V.OverviewParts.job = function(src, cid, stableId, stable)
    if not V.IsMember(src, C.Job) then return nil end
    local ctx = ctxAt(stable)
    local job = {
        onDuty = V.OnDuty(src, C.Job), manage = V.Has(src, 'stable.manage', ctx), trade = V.Has(src, 'stable.trade', ctx),
        care = V.Has(src, 'stable.care', ctx), funds = V.JobFunds(C.Job), stockMax = C.Limits.StockMax, stock = {}, recovering = {},
    }
    local now = os.time()
    for _, h in ipairs(stockRows(stableId, false)) do
        local o = V.HorseOut(h, stableId, now)
        o.bandMin, o.bandMax = L.StockBand(C, o.value)
        o.salePrice = h.sale_price
        job.stock[#job.stock + 1] = o
    end
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_horses WHERE stable = ? AND status = 'injured' AND recover_at > ? ORDER BY recover_at", { stableId, now }) or {}) do
        local h = V.Decode(r)
        if not V.Out[h.id] then
            job.recovering[#job.recovering + 1] = { id = h.id, name = h.name, breedLabel = (C.Breeds[h.breed] or {}).label or h.breed, recoverAt = h.recover_at }
        end
    end
    return job
end

---------------------------------------------------------------------------
-- Gemeinsame Pruefungen
---------------------------------------------------------------------------
--- Pferd des Spielers, im Stall und hier eingestellt
local function ownHorseHere(cid, id, stableId)
    local h = V.GetHorse(id)
    if not h or h.owner_cid ~= cid then return nil, 'not_owner' end
    if h.status ~= 'stabled' or V.Out[id] then return nil, 'not_stabled' end
    if h.stable ~= stableId then return nil, 'wrong_stable' end
    return h
end

---------------------------------------------------------------------------
-- NPC-Ankauf
---------------------------------------------------------------------------
V.Callback('sellNpc', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_sell', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:h:' .. id, function()
        local h, err = ownHorseHere(cid, id, stableId)
        if not h then return false, err end
        local now = os.time()
        if now - h.acquired_at < T.BuybackMinOwnedHours * 3600 then return false, 'too_new' end
        if V.IsPregnant(id) then return false, 'pregnant' end
        if not V.EntityInvEmpty('saddlebag', 'rmh_' .. id) then return false, 'saddlebag_not_empty' end
        local price = L.Buyback(C, V.HorseValue(h, now), h.origin)
        if price <= 0 then return false, 'no_value' end
        if V.CapRoom(cid, 'npc_horse', DAY, T.BuybackDailyCap) < price then return false, 'daily_cap' end
        local n = MySQL.update.await("UPDATE rm_horses SET status = 'sold', owner_cid = 'npc', sale_price = 0 WHERE id = ? AND owner_cid = ? AND status = 'stabled'", { id, cid })
        if (n or 0) ~= 1 then return false, 'horse_changed' end
        V.CapAdd(cid, 'npc_horse', DAY, price)
        if not V.GiveCash(src, price, ('Pferdeverkauf %s'):format(h.name)) then
            MySQL.update.await("UPDATE rm_horses SET status = 'stabled', owner_cid = ? WHERE id = ? AND status = 'sold' AND owner_cid = 'npc'", { cid, id })
            V.CapGiveBack(cid, 'npc_horse', price)
            return false, 'payout_failed'
        end
        V.RevokePapers(h, 'An den Stall verkauft', src)
        V.LogTrade('npc_sell', id, nil, cid, 'npc', price, 0, stableId)
        V.Audit(src, 'horse_npc_sell', { horse = id, price = price, origin = h.origin })
        RM.Notify(src, ('%s an den Stall verkauft: %s.'):format(h.name, V.Money(price)), 'success')
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Spieler-zu-Spieler-Verkauf
---------------------------------------------------------------------------
V.Callback('sellPlayer', function(src, id, target, price)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    target = RM.V.ServerId(target)
    price = RM.V.Int(price, 1, T.P2PMaxPrice)
    if not id or not target or not price or target == src then return false, 'invalid_input' end
    if not RM.IsPlayerLoaded(target) or not RM.ArePlayersNear(src, target, 8.0) then return false, 'target_too_far' end
    if not RM.Cooldown(src, 'stb_p2p', 8000) then return false, 'rate_limited' end
    local cid, tcid = V.Cid(src), V.Cid(target)
    if not tcid or tcid == cid then return false, 'invalid_input' end
    return RM.WithLock('stables:h:' .. id, function()
        local h, err = ownHorseHere(cid, id, stableId)
        if not h then return false, err end
        if os.time() - h.acquired_at < T.SaleCooldownHours * 3600 then return false, 'sale_cooldown' end
        if V.CountHorses(tcid) >= C.Limits.MaxHorses then return false, 'buyer_horse_limit' end
        local tax = V.TaxOf(stable.city, T.TaxKind, price)
        local breedLabel = (C.Breeds[h.breed] or {}).label or h.breed
        local text = ('%s bietet dir %s an (%s, %s, %d Tage alt) fuer %s. Die Satteltaschen gehen mit.'):format(V.Name(src), h.name, breedLabel,
            L.GENDERS[h.gender] or h.gender, math.floor(L.AgeDays(h.birth_at, os.time())), V.Money(price))
        if not V.Ask(target, 'Pferdekauf', text, 'Kaufen', 'Ablehnen') then return false, 'declined' end
        if not RM.ArePlayersNear(src, target, 8.0) or V.StableAt(src) ~= stableId then return false, 'target_too_far' end
        return RM.WithLock('stables:owner:' .. tcid, function()
            if V.CountHorses(tcid) >= C.Limits.MaxHorses then return false, 'buyer_horse_limit' end
            local okPay, via = V.Pay(target, price, ('Pferdekauf %s'):format(h.name))
            if not okPay then return false, 'buyer_insufficient_funds' end
            local n = MySQL.update.await([[UPDATE rm_horses SET owner_cid = ?, acquired_at = ?, sale_price = 0, stolen = 0
                WHERE id = ? AND owner_cid = ? AND status = 'stabled']], { tcid, os.time(), id, cid })
            if (n or 0) ~= 1 then
                V.Payout(tcid, price, 'Pferdekauf erstattet', via)
                return false, 'horse_changed'
            end
            if not V.Payout(cid, price - tax, ('Pferdeverkauf %s'):format(h.name)) then
                RM.Log('ERROR', 'Verkaufserloes %d fuer %s konnte nicht gutgeschrieben werden (Pferd %d).', price - tax, cid, id)
                V.Audit(src, 'horse_payout_failed', { horse = id, amount = price - tax }, 2)
            end
            V.BookTax(stable.city, T.TaxKind, tax, 'horse_p2p')
            h.owner_cid = tcid
            local serial = V.IssueHorsePapers(target, h, stable.label)
            if not serial then V.RevokePapers(h, 'Verkauft an ' .. tcid, src) end
            V.LogTrade('p2p', id, nil, cid, tcid, price, tax, stableId)
            V.Audit(src, 'horse_p2p_sell', { horse = id, buyer = tcid, price = price, tax = tax })
            RM.Notify(target, ('%s gehoert jetzt dir.%s'):format(h.name, serial and ' Neue Papiere liegen in deiner Tasche.' or ' Papiere bitte am Stall ausstellen lassen.'), 'success', 8000)
            RM.Notify(src, ('%s verkauft: %s (abzgl. Abgabe %s).'):format(h.name, V.Money(price - tax), V.Money(tax)), 'success')
            return true, V.Overview(src, stableId)
        end)
    end)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Stall-Job: Ankauf aus der Job-Kasse (stable.trade)
---------------------------------------------------------------------------
V.Callback('jobOffers', function(src, target)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    target = RM.V.ServerId(target)
    if not target or target == src then return false, 'invalid_input' end
    if not V.Has(src, 'stable.trade', ctxAt(stable)) then return false, 'no_capability' end
    if not RM.ArePlayersNear(src, target, 8.0) then return false, 'target_too_far' end
    local tcid = V.Cid(target)
    if not tcid then return false, 'invalid_input' end
    local out, now = {}, os.time()
    for _, h in ipairs(V.HorsesOf(tcid)) do
        if h.status == 'stabled' and h.stable == stableId and not V.Out[h.id] then
            local o = V.HorseOut(h, stableId, now)
            o.maxPrice = L.JobBuyMax(C, o.value)
            o.tooNew = now - h.acquired_at < T.SaleCooldownHours * 3600
            out[#out + 1] = o
        end
    end
    return true, { target = target, name = V.Name(target), horses = out }
end, { rate = 5, window = 10000 })

V.Callback('jobBuy', function(src, target, id, price)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    target = RM.V.ServerId(target)
    id = RM.V.Int(id, 1)
    price = RM.V.Int(price, 1, T.P2PMaxPrice)
    if not target or not id or not price or target == src then return false, 'invalid_input' end
    if not RM.ArePlayersNear(src, target, 8.0) then return false, 'target_too_far' end
    if not RM.Cooldown(src, 'stb_jobbuy', 6000) then return false, 'rate_limited' end
    local cid, tcid = V.Cid(src), V.Cid(target)
    if not tcid then return false, 'invalid_input' end
    if tcid == cid then return false, 'self_approval' end
    return RM.WithLock('stables:h:' .. id, function()
        local h, err = ownHorseHere(tcid, id, stableId)
        if not h then return false, err == 'not_owner' and 'invalid_input' or err end
        local now = os.time()
        if now - h.acquired_at < T.SaleCooldownHours * 3600 then return false, 'sale_cooldown' end
        if price > L.JobBuyMax(C, V.HorseValue(h, now)) then return false, 'price_out_of_band' end
        if L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_horses WHERE owner_cid = ? AND status <> 'sold'", { C.JobOwner })) >= C.Limits.StockMax then
            return false, 'stock_full'
        end
        if not V.EntityInvEmpty('saddlebag', 'rmh_' .. id) then return false, 'saddlebag_not_empty' end
        local okCap, capWhy = V.Use(src, 'stable.trade', { job = C.Job, amount = price, coords = stable.coords })
        if not okCap then return false, capWhy or 'no_capability' end
        local tax = V.TaxOf(stable.city, T.TaxKind, price)
        local text = ('%s (%s) moechte %s fuer %s ankaufen (abzgl. Abgabe %s).'):format(V.Name(src), stable.label, h.name, V.Money(price), V.Money(tax))
        if not V.Ask(target, 'Pferdeankauf', text, 'Verkaufen', 'Ablehnen') then return false, 'declined' end
        local okTake, takeWhy = V.JobTake(C.Job, price, 'horse_buy:' .. id)
        if not okTake then return false, takeWhy end
        local n = MySQL.update.await([[UPDATE rm_horses SET owner_cid = ?, acquired_at = ?, sale_price = 0, stolen = 0
            WHERE id = ? AND owner_cid = ? AND status = 'stabled']], { C.JobOwner, os.time(), id, tcid })
        if (n or 0) ~= 1 then
            V.JobPut(C.Job, price, 'horse_buy_refund:' .. id)
            return false, 'horse_changed'
        end
        if not V.Payout(tcid, price - tax, ('Pferdeverkauf %s'):format(h.name)) then
            V.Audit(target, 'horse_payout_failed', { horse = id, amount = price - tax }, 2)
        end
        V.BookTax(stable.city, T.TaxKind, tax, 'horse_job_buy')
        V.RevokePapers(h, 'An den Stall verkauft', src)
        V.LogTrade('job_buy', id, nil, tcid, C.JobOwner, price, tax, stableId)
        V.Audit(src, 'horse_job_buy', { horse = id, seller = tcid, price = price })
        RM.Notify(target, ('%s an den Stall verkauft: %s.'):format(h.name, V.Money(price - tax)), 'success')
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Stall-Bestand bepreisen (stable.manage) und verkaufen
---------------------------------------------------------------------------
V.Callback('stockPrice', function(src, id, price)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    price = RM.V.Int(price, 0, T.P2PMaxPrice)
    if not id or not price then return false, 'invalid_input' end
    local okCap, capWhy = V.Use(src, 'stable.manage', ctxAt(stable))
    if not okCap then return false, capWhy or 'no_capability' end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= C.JobOwner or h.stable ~= stableId or h.status ~= 'stabled' then return false, 'invalid_input' end
        if price > 0 then
            local lo, hi = L.StockBand(C, V.HorseValue(h))
            if price < lo or price > hi then return false, 'price_out_of_band' end
        end
        MySQL.update.await('UPDATE rm_horses SET sale_price = ? WHERE id = ? AND owner_cid = ?', { price, id, C.JobOwner })
        V.Audit(src, 'stock_price', { horse = id, price = price })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 6, window = 10000 })

V.Callback('stockRename', function(src, id, name)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    name = L.ValidName(name, C.Limits.NameMin, C.Limits.NameMax)
    if not id or not name then return false, 'invalid_name' end
    local okCap, capWhy = V.Use(src, 'stable.manage', ctxAt(stable))
    if not okCap then return false, capWhy or 'no_capability' end
    local n = MySQL.update.await("UPDATE rm_horses SET name = ? WHERE id = ? AND owner_cid = ? AND stable = ? AND status = 'stabled'", { name, id, C.JobOwner, stableId })
    if (n or 0) ~= 1 then return false, 'invalid_input' end
    return true, V.Overview(src, stableId)
end, { rate = 6, window = 10000 })

V.Callback('buyStock', function(src, id, expected)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    expected = RM.V.Int(expected, 1)
    if not id or not expected then return false, 'invalid_input' end
    if V.IsMember(src, C.Job) then return false, 'self_approval' end
    if not RM.Cooldown(src, 'stb_buy', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:owner:' .. cid, function()
        return RM.WithLock('stables:h:' .. id, function()
            local h = V.GetHorse(id)
            if not h or h.owner_cid ~= C.JobOwner or h.stable ~= stableId or h.status ~= 'stabled' or h.sale_price <= 0 then return false, 'not_for_sale' end
            if h.sale_price ~= expected then return false, 'price_changed' end
            if V.CountHorses(cid) >= C.Limits.MaxHorses then return false, 'horse_limit' end
            local tax = V.TaxOf(stable.city, 'sales', expected)
            local okPay, via = V.Pay(src, expected + tax, ('Pferdekauf %s'):format(h.name))
            if not okPay then return false, via or 'insufficient_funds' end
            local n = MySQL.update.await([[UPDATE rm_horses SET owner_cid = ?, acquired_at = ?, sale_price = 0
                WHERE id = ? AND owner_cid = ? AND sale_price = ? AND status = 'stabled']], { cid, os.time(), id, C.JobOwner, expected })
            if (n or 0) ~= 1 then
                V.Payout(cid, expected + tax, 'Pferdekauf erstattet', via)
                return false, 'horse_changed'
            end
            if not V.JobPut(C.Job, expected, 'horse_sell:' .. id) then
                RM.Log('ERROR', 'Erloes %d fuer Pferd %d konnte nicht in die Stall-Kasse gebucht werden.', expected, id)
                V.Audit(src, 'stock_payout_failed', { horse = id, amount = expected }, 2)
            end
            V.BookTax(stable.city, 'sales', tax, 'horse_stock')
            h.owner_cid = cid
            local serial = V.IssueHorsePapers(src, h, stable.label)
            V.LogTrade('stock_sell', id, nil, C.JobOwner, cid, expected, tax, stableId)
            V.Audit(src, 'horse_stock_buy', { horse = id, price = expected, tax = tax })
            RM.Notify(src, ('%s gehoert jetzt dir.%s'):format(h.name, serial and ' Die Papiere liegen in deiner Tasche.' or ' Papiere bitte am Stall ausstellen lassen.'), 'success', 8000)
            return true, V.Overview(src, stableId)
        end)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Wagen: Kauf, Papiere, NPC-Ankauf
---------------------------------------------------------------------------
function V.GetWagon(id)
    id = math.tointeger(tonumber(id))
    if not id or id < 1 then return nil end
    local r = MySQL.single.await('SELECT * FROM rm_wagons WHERE id = ?', { id })
    if not r then return nil end
    r.id, r.transfer_at, r.acquired_at = L.Int(r.id), L.Int(r.transfer_at), L.Int(r.acquired_at)
    if r.status == 'transfer' and r.transfer_at > 0 and r.transfer_at <= os.time() then
        local n = MySQL.update.await("UPDATE rm_wagons SET status = 'stabled', transfer_at = 0 WHERE id = ? AND status = 'transfer'", { r.id })
        if (n or 0) == 1 then r.status, r.transfer_at = 'stabled', 0 end
    end
    return r
end

function V.CountWagons(cid)
    return L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_wagons WHERE owner_cid = ? AND status <> 'sold'", { cid }))
end

V.OverviewParts.wagonShop = function(src, cid, stableId, stable)
    if not stable.wagons then return nil end
    local out = {}
    for i, w in ipairs(C.Wagons) do
        out[#out + 1] = { idx = i, model = w.model, label = w.label, price = w.price, tax = V.TaxOf(stable.city, 'sales', w.price), license = w.license }
    end
    return out
end

function V.IssueWagonPapers(src, w, issuer)
    local cid = V.Cid(src)
    local entry = L.WagonEntry(C, w.model) or { label = w.model }
    local holder = V.Name(src)
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.WagonPapers, {
        type = 'wagon_papers', holder_cid = cid, holder = holder, issuer = issuer or 'Stallregister', issuer_job = C.Job,
        data = { wagon = w.id, name = w.name, model = entry.label, owner = holder },
    }, {
        label = ('Wagenpapiere: %s'):format(w.name),
        description = ('%s (%s). Eigentuemer: %s. Register-Nr. %d.'):format(w.name, entry.label, holder, w.id),
    })
    if not ok then return nil end
    if (w.papers_serial or '') ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, w.papers_serial, 'Ersetzt durch ' .. serial, src) end
    MySQL.update.await('UPDATE rm_wagons SET papers_serial = ? WHERE id = ?', { serial, w.id })
    return serial
end

V.Callback('buyWagon', function(src, idx, name)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    if not stable.wagons then return false, 'no_wagons_here' end
    idx = RM.V.Int(idx, 1, #C.Wagons)
    local entry = idx and C.Wagons[idx]
    name = L.ValidName(name, C.Limits.NameMin, C.Limits.NameMax)
    if not entry or not name then return false, 'invalid_name' end
    if not RM.Cooldown(src, 'stb_buy', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:wagons:' .. cid, function()
        if V.CountWagons(cid) >= C.Limits.MaxWagons then return false, 'wagon_limit' end
        local tax = V.TaxOf(stable.city, 'sales', entry.price)
        local okPay, via = V.Pay(src, entry.price + tax, ('Wagenkauf %s'):format(entry.label))
        if not okPay then return false, via or 'insufficient_funds' end
        local now = os.time()
        local id = MySQL.insert.await("INSERT INTO rm_wagons (owner_cid, model, name, stable, status, acquired_at, created_at) VALUES (?, ?, ?, ?, 'stabled', ?, ?)",
            { cid, entry.model, name, stableId, now, now })
        if not id then
            V.Payout(cid, entry.price + tax, 'Wagenkauf storniert', via)
            return false, 'db_error'
        end
        V.BookTax(stable.city, 'sales', tax, 'wagon_buy')
        V.LogTrade('wagon_buy', nil, id, 'npc', cid, entry.price, tax, stableId)
        V.IssueWagonPapers(src, { id = id, model = entry.model, name = name, papers_serial = '' }, stable.label)
        V.Audit(src, 'wagon_buy', { wagon = id, model = entry.model, price = entry.price })
        RM.Notify(src, ('%s gekauft. Er steht im %s.'):format(entry.label, stable.label), 'success')
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

V.Callback('sellWagonNpc', function(src, id)
    local stableId, _, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_sell', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:w:' .. id, function()
        local w = V.GetWagon(id)
        if not w or w.owner_cid ~= cid then return false, 'not_owner' end
        if w.status ~= 'stabled' or V.WagonsOut[id] then return false, 'not_stabled' end
        if w.stable ~= stableId then return false, 'wrong_stable' end
        if not V.EntityInvEmpty('wagon', 'rmw_' .. id) then return false, 'wagon_not_empty' end
        local entry = L.WagonEntry(C, w.model)
        local price = entry and math.floor(entry.price * C.WagonBuybackFactor) or 0
        local n = MySQL.update.await("UPDATE rm_wagons SET status = 'sold', owner_cid = 'npc' WHERE id = ? AND owner_cid = ? AND status = 'stabled'", { id, cid })
        if (n or 0) ~= 1 then return false, 'wagon_changed' end
        if price > 0 and not V.GiveCash(src, price, ('Wagenverkauf %s'):format(w.name)) then
            MySQL.update.await("UPDATE rm_wagons SET status = 'stabled', owner_cid = ? WHERE id = ? AND status = 'sold'", { cid, id })
            return false, 'payout_failed'
        end
        if (w.papers_serial or '') ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, w.papers_serial, 'An den Stall verkauft', src) end
        V.LogTrade('wagon_npc_sell', nil, id, cid, 'npc', price, 0, stableId)
        V.Audit(src, 'wagon_npc_sell', { wagon = id, price = price })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })
