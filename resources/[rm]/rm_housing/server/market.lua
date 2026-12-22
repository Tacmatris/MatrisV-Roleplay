--[[
    rm_housing :: server/market.lua
    Grundbuchamt: Kauf, Pacht, Miete, Auszug, Rueckgabe an die Stadt, Verkauf an Spieler, Untervermietung, Raeumungsgut,
    Makler (housing.broker), Grundbuch (housing.registry), Raeumung (housing.evict), Zwangsversteigerung (housing.foreclose),
    Mieten- und Steuerlauf.

    Geldfluss:
      Kauf/Pacht von der Stadt  -> Stadtkasse (abzgl. Maklerprovision -> Kasse des Maklerjobs)
      Rueckgabe an die Stadt    -> SellBackPercent des Kaufpreises aus der Stadtkasse (nur wenn gedeckt)
      Verkauf an Spieler        -> Kaeufer zahlt, Verkaeufer erhaelt Preis - Uebertragungsabgabe, Abgabe -> Stadtkasse
      Untermiete                -> Mieter zahlt, Eigentuemer erhaelt (Bank, sonst Bargeld)
      Grundsteuer               -> Steuerbescheid ueber rm_government (AddTaxDebt), nicht hier eingezogen
]]
local H = Housing
local C = Config
local L = HousingLogic

local function now() return os.time() end

local function countHeld(cid)
    local owned, leased = 0, 0
    for _, r in pairs(H.Rows) do
        if r.status == 'owned' and r.owner_cid == cid then owned = owned + 1 end
        if r.tenant_cid == cid then leased = leased + 1 end
    end
    return owned, leased
end

local function requireOffice(src, id)
    local office = H.OfficeAt(src)
    if not office then return nil, 'not_at_office' end
    if id and C.Properties[id].city ~= office.city then return nil, 'wrong_office' end
    return office
end

--- Verkaeufer/Kaeufer muessen nah beieinander stehen
local function nearTarget(src, target)
    target = RM.V.ServerId(target)
    if not target or target == src then return nil, 'invalid_target' end
    if not RM.ArePlayersNear(src, target, 4.0) then return nil, 'target_too_far' end
    if not H.Cid(target) then return nil, 'target_not_loaded' end
    return target
end

---------------------------------------------------------------------------
-- Ansicht am Grundbuchamt
---------------------------------------------------------------------------
function H.OfficeView(src, office)
    local cid = H.Cid(src)
    local caps = {
        broker = H.Has(src, C.Caps.Broker, { coords = office.coords }),
        registry = H.Has(src, C.Caps.Registry, { coords = office.coords }),
    }
    local _, evWhy = H.Has(src, C.Caps.Evict, {})
    local _, fcWhy = H.Has(src, C.Caps.Foreclose, {})
    caps.evict = H.Has(src, C.Caps.Evict, {}) or evWhy == 'signoff_required'
    caps.foreclose = H.Has(src, C.Caps.Foreclose, {}) or fcWhy == 'signoff_required'
    local list = {}
    local t = now()
    for id, p in pairs(C.Properties) do
        if p.city == office.city then
            local r = H.Rows[id]
            local e = { id = id, label = p.label, kind = H.KindLabel[p.kind] or p.kind, price = p.price, rent = p.rent, tier = p.tier,
                status = r.status, mine = L.RoleOf(r, cid) ~= nil, upgrades = #r.upgradeList }
            if caps.registry or caps.evict or caps.foreclose then
                e.owner = r.owner_name ~= '' and r.owner_name or nil
                e.tenant = r.tenant_name ~= '' and r.tenant_name or nil
                if r.tenant_cid ~= '' then
                    e.rentState = L.RentState(r.rent_paid_until, t, C.Rent.GraceDays)
                    e.paidUntil = r.rent_paid_until
                end
                if (caps.foreclose or caps.registry) and r.status == 'owned' and RM.IsStarted('rm_government') then
                    e.overdueTax = tonumber(RM.SafeExport('rm_government', 'GetOpenTaxDebt', 0, r.owner_cid, true)) or 0
                end
            end
            list[#list + 1] = e
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return { id = office.id, label = office.label, city = office.city, cityLabel = H.CityLabel(office.city), list = list, caps = caps,
        selfService = C.SelfService, commission = C.Broker.CommissionPercent, sellBackPercent = C.Sale.SellBackPercent,
        transferBp = C.Sale.TransferTaxBp, forecloseOverdue = C.Tax.ForecloseOverdue, limits = C.MaxPerCharacter }
end

---------------------------------------------------------------------------
-- Erwerb von der Stadt (Kauf / Pacht), selbst oder ueber Makler
---------------------------------------------------------------------------
local function canAcquire(cid, kind)
    local owned, leased = countHeld(cid)
    if kind == 'buy' and owned >= C.MaxPerCharacter.Owned then return false, 'owned_limit' end
    if kind == 'lease' and leased >= C.MaxPerCharacter.Leased then return false, 'lease_limit' end
    return true
end

--- Fuehrt Kauf/Pacht fuer buyerSrc aus. broker = { src, job } oder nil. Rueckgabe: true | false, Grund
local function acquire(buyerSrc, id, kind, periods, broker)
    local p = C.Properties[id]
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if row.status ~= 'free' then return false, 'not_available' end
        local cid = H.Cid(buyerSrc)
        if not cid then return false, 'not_loaded' end
        local okA, whyA = canAcquire(cid, kind)
        if not okA then return false, whyA end
        local amount
        if kind == 'buy' then
            amount = p.price
        else
            periods = RM.V.Int(periods, 1, C.Rent.MaxPrepayPeriods)
            if not periods then return false, 'invalid_periods' end
            amount = p.rent * periods
        end
        local okP, via = H.Pay(buyerSrc, amount, kind == 'buy' and 'house_buy' or 'house_lease')
        if not okP then return false, via or 'insufficient_funds' end
        local commission = broker and L.Percent(amount, C.Broker.CommissionPercent) or 0
        local t = now()
        local name = H.Name(buyerSrc)
        if kind == 'buy' then
            row.status, row.owner_cid, row.owner_name = 'owned', cid, name
            row.purchase_price, row.acquired_at = p.price, t
            row.tax_next_at = t + C.Rent.PeriodDays * 86400
        else
            row.status, row.tenant_cid, row.tenant_name = 'leased', cid, name
            row.tenant_rent, row.tenant_ends_at = 0, 0
            row.rent_paid_until = L.Prepay(0, t, periods, C.Rent.PeriodDays, C.Rent.MaxPrepayPeriods) or (t + periods * C.Rent.PeriodDays * 86400)
            row.acquired_at = t
        end
        row.key_gen, row.keys_issued, row.locked = row.key_gen + 1, 0, true
        if not H.Save(id) then
            H.Refund(buyerSrc, amount, via, 'house_refund')
            H.Load()
            return false, 'db_error'
        end
        H.Treasury(p.city, amount - commission, kind)
        if commission > 0 then RM.Jobs.AddJobFunds(broker.job, commission, ('house_commission:%s'):format(id)) end
        if kind == 'buy' then H.IssueDeed(buyerSrc, id) else H.IssueLease(buyerSrc, id) end
        H.Save(id)
        H.RegisterStash(id)
        H.Relock[id] = nil
        H.PublishDoor(id)
        H.Log(id, kind, cid, broker and H.Cid(broker.src) or '', amount, broker and ('Makler, Provision %d'):format(commission) or 'Selbstbedienung')
        H.Audit(buyerSrc, kind, { property = id, amount = amount, broker = broker and broker.src or nil, commission = commission }, 1)
        RM.Notify(buyerSrc, kind == 'buy' and ('Ihr habt "%s" fuer %s erworben.'):format(p.label, H.Money(amount))
            or ('Ihr habt "%s" gepachtet (%s fuer %d Wochen).'):format(p.label, H.Money(amount), periods), 'success', 9000)
        return true
    end)
end

H.Callback('buy', function(src, id)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    if not C.SelfService then return false, 'broker_only' end
    local office, why = requireOffice(src, id)
    if not office then return false, why end
    local ok, w = acquire(src, id, 'buy')
    if not ok then return false, w end
    return true, H.View(src)
end, { rate = 3, window = 10000 })

H.Callback('lease', function(src, id, periods)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    if not C.SelfService then return false, 'broker_only' end
    local office, why = requireOffice(src, id)
    if not office then return false, why end
    local ok, w = acquire(src, id, 'lease', periods)
    if not ok then return false, w end
    return true, H.View(src)
end, { rate = 3, window = 10000 })

--- Makler: verkauft oder verpachtet eine staedtische Immobilie an einen Spieler (Zustimmung des Kunden)
H.Callback('brokerDeal', function(src, id, kind, target, periods)
    id = RM.V.Key(id, 48)
    kind = RM.V.Enum(kind, { 'buy', 'lease' })
    if not H.Prop(id) or not kind then return false, 'invalid_input' end
    local office, why = requireOffice(src, id)
    if not office then return false, why end
    local t, tWhy = nearTarget(src, target)
    if not t then return false, tWhy end
    local okC, whyC, job = H.Has(src, C.Caps.Broker, { coords = office.coords })
    if not okC then return false, whyC or 'no_capability' end
    if H.Rows[id].status ~= 'free' then return false, 'not_available' end
    if not RM.Cooldown(src, 'house_broker', 8000) then return false, 'cooldown' end
    local p = C.Properties[id]
    local amount = kind == 'buy' and p.price or p.rent * (RM.V.Int(periods, 1, C.Rent.MaxPrepayPeriods) or 1)
    local text = kind == 'buy' and ('%s bietet Euch "%s" zum Kauf fuer %s an.'):format(H.Name(src), p.label, H.Money(amount))
        or ('%s bietet Euch "%s" zur Pacht an: %s fuer %d Wochen im Voraus.'):format(H.Name(src), p.label, H.Money(amount), RM.V.Int(periods, 1, C.Rent.MaxPrepayPeriods) or 1)
    if not H.Ask(t, 'Grundbuchamt', text, kind == 'buy' and 'Kaufen' or 'Pachten', 'Ablehnen') then return false, 'declined' end
    if not RM.ArePlayersNear(src, t, 5.0) then return false, 'target_too_far' end
    local okU, whyU = H.Use(src, C.Caps.Broker, { coords = office.coords })
    if not okU then return false, whyU end
    local ok, w = acquire(t, id, kind, periods, { src = src, job = job or C.Job })
    if not ok then return false, w end
    return true, H.View(src)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Miete zahlen, Auszug
---------------------------------------------------------------------------
H.Callback('payRent', function(src, id, periods)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    periods = RM.V.Int(periods, 1, C.Rent.MaxPrepayPeriods + 4)
    if not periods then return false, 'invalid_periods' end
    local role = H.Role(src, id)
    if role ~= 'tenant' and role ~= 'lessee' then return false, 'not_tenant' end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if H.Role(src, id) ~= role then return false, 'not_tenant' end
        if row.tenant_ends_at > 0 then return false, 'tenancy_ending' end
        local newUntil, perr = L.Prepay(row.rent_paid_until, now(), periods, C.Rent.PeriodDays, C.Rent.MaxPrepayPeriods)
        if not newUntil then return false, perr end
        local amount = H.RentOf(id) * periods
        local okP, via = H.Pay(src, amount, 'house_rent')
        if not okP then return false, via or 'insufficient_funds' end
        local old = row.rent_paid_until
        row.rent_paid_until = newUntil
        if not H.Save(id) then
            row.rent_paid_until = old
            H.Refund(src, amount, via, 'house_rent_refund')
            return false, 'db_error'
        end
        if row.status == 'leased' then
            H.Treasury(C.Properties[id].city, amount, 'rent')
        else
            H.Payout(row.owner_cid, amount, ('Miete %s'):format(H.Label(id)))
            local s = H.SrcOf(row.owner_cid)
            if s then RM.Notify(s, ('Mieteingang %s: %s'):format(H.Label(id), H.Money(amount)), 'success') end
        end
        H.Log(id, 'rent', H.Cid(src), row.status == 'leased' and '' or row.owner_cid, amount, ('%d Wochen'):format(periods))
        H.Audit(src, 'rent_paid', { property = id, amount = amount, periods = periods })
        return true, H.View(src)
    end)
end, { rate = 4, window = 10000 })

--- Mietverhaeltnis beenden (Mieter/Paechter, Lager muss leer sein)
local function endTenancy(id, forced, reason)
    local row = H.Rows[id]
    local old = row.tenant_cid
    H.RevokeDoc(row.lease_serial, reason, nil)
    row.tenant_cid, row.tenant_name, row.tenant_rent, row.rent_paid_until, row.tenant_ends_at, row.lease_serial = '', '', 0, 0, 0, ''
    if row.status == 'leased' then row.status = 'free' row.acquired_at = 0 end
    H.ResidentChanged(id, old, forced, reason)
    H.Save(id)
    H.Log(id, forced and 'evicted' or 'moved_out', old, '', 0, reason)
    local s = H.SrcOf(old)
    if s and forced then RM.Notify(s, ('Euer Mietverhaeltnis fuer "%s" ist beendet (%s).'):format(H.Label(id), reason), 'warning', 10000) end
    return old
end
H.EndTenancy = endTenancy

H.Callback('moveOut', function(src, id)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    local role = H.Role(src, id)
    if role ~= 'tenant' and role ~= 'lessee' then return false, 'not_tenant' end
    return RM.WithLock('house:' .. id, function()
        if H.Role(src, id) ~= role then return false, 'not_tenant' end
        if not H.StashEmpty(id) then return false, 'storage_not_empty' end
        local row = H.Rows[id]
        local landlord = row.status == 'owned' and row.owner_cid or nil
        endTenancy(id, false, 'Auszug')
        if landlord then
            local s = H.SrcOf(landlord)
            if s then RM.Notify(s, ('Euer Mieter ist aus "%s" ausgezogen.'):format(H.Label(id)), 'info', 8000) end
        end
        H.Audit(src, 'moved_out', { property = id })
        return true, H.View(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Eigentuemer: Rueckgabe an die Stadt, Verkauf an Spieler, Untervermietung
---------------------------------------------------------------------------
H.Callback('sellCity', function(src, id)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    local office, why = requireOffice(src, id)
    if not office then return false, why end
    if H.Role(src, id) ~= 'owner' then return false, H.Role(src, id) == 'landlord' and 'has_tenant' or 'owner_only' end
    local p = C.Properties[id]
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if H.Role(src, id) ~= 'owner' then return false, 'owner_only' end
        if not H.StashEmpty(id) then return false, 'storage_not_empty' end
        local amount = L.Percent(row.purchase_price, C.Sale.SellBackPercent)
        if not H.TreasuryTake(p.city, amount, 'sellback:' .. id) then return false, 'city_cannot_pay' end
        local cid = row.owner_cid
        H.RevokeDoc(row.deed_serial, 'Rueckgabe an die Stadt', src)
        row.status, row.owner_cid, row.owner_name, row.deed_serial = 'free', '', '', ''
        row.purchase_price, row.acquired_at, row.tax_next_at = 0, 0, 0
        H.ResidentChanged(id, cid, false, 'Rueckgabe')
        if not H.Save(id) then RM.Log('ERROR', 'rm_housing: Rueckgabe %s nicht gespeichert', id) end
        H.Payout(cid, amount, ('Rueckgabe %s'):format(p.label))
        H.Log(id, 'sell_city', cid, '', amount, '')
        H.Audit(src, 'sell_city', { property = id, amount = amount }, 1)
        RM.Notify(src, ('"%s" an die Stadt zurueckgegeben: %s'):format(p.label, H.Money(amount)), 'success', 8000)
        return true, H.View(src)
    end)
end, { rate = 3, window = 10000 })

H.Callback('sellPlayer', function(src, id, target, price)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    local office, why = requireOffice(src, id)
    if not office then return false, why end
    price = L.ValidPrice(price, C.Sale.MinPrice, C.Sale.MaxPrice)
    if not price then return false, 'invalid_price' end
    local t, tWhy = nearTarget(src, target)
    if not t then return false, tWhy end
    local role = H.Role(src, id)
    if role ~= 'owner' and role ~= 'landlord' then return false, 'owner_only' end
    if role == 'owner' and not H.StashEmpty(id) then return false, 'storage_not_empty' end
    local okA, whyA = canAcquire(H.Cid(t), 'buy')
    if not okA then return false, 'buyer_' .. whyA end
    if not RM.Cooldown(src, 'house_sell', 10000) then return false, 'cooldown' end
    local p = C.Properties[id]
    local net, tax = L.SaleSplit(price, C.Sale.TransferTaxBp)
    local tenantNote = role == 'landlord' and ' Das Haus ist vermietet; der Mieter bleibt.' or ''
    if not H.Ask(t, 'Kaufvertrag', ('%s verkauft Euch "%s" fuer %s.%s'):format(H.Name(src), p.label, H.Money(price), tenantNote), 'Kaufen', 'Ablehnen') then
        return false, 'declined'
    end
    if not RM.ArePlayersNear(src, t, 5.0) then return false, 'target_too_far' end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if H.Role(src, id) ~= role then return false, 'state_changed' end
        local buyerCid = H.Cid(t)
        local okB, whyB = canAcquire(buyerCid, 'buy')
        if not okB then return false, 'buyer_' .. whyB end
        if role == 'owner' and not H.StashEmpty(id) then return false, 'storage_not_empty' end
        local okP, via = H.Pay(t, price, 'house_buy_player')
        if not okP then return false, 'buyer_' .. (via or 'insufficient_funds') end
        local sellerCid = row.owner_cid
        row.owner_cid, row.owner_name = buyerCid, H.Name(t)
        row.purchase_price, row.acquired_at = price, now()
        row.tax_next_at = now() + C.Rent.PeriodDays * 86400
        if role == 'owner' then H.ResidentChanged(id, sellerCid, false, 'Verkauf') end
        if not H.Save(id) then
            H.Refund(t, price, via, 'house_buy_refund')
            H.Load()
            return false, 'db_error'
        end
        H.Payout(sellerCid, net, ('Verkauf %s'):format(p.label))
        H.Treasury(p.city, tax, 'transfer_tax')
        H.IssueDeed(t, id)
        H.Save(id)
        H.Log(id, 'sell_player', sellerCid, buyerCid, price, ('Abgabe %d'):format(tax))
        H.Audit(src, 'sell_player', { property = id, buyer = t, price = price, tax = tax }, 1)
        RM.Notify(t, ('Ihr seid nun Eigentuemer von "%s".'):format(p.label), 'success', 9000)
        RM.Notify(src, ('"%s" verkauft: %s (Abgabe %s)'):format(p.label, H.Money(net), H.Money(tax)), 'success', 9000)
        if row.tenant_cid ~= '' then
            local ts = H.SrcOf(row.tenant_cid)
            if ts then RM.Notify(ts, ('"%s" hat einen neuen Eigentuemer. Die Miete geht kuenftig an %s.'):format(p.label, row.owner_name), 'info', 9000) end
        end
        return true, H.View(src)
    end)
end, { rate = 3, window = 15000 })

H.Callback('sublet', function(src, id, target, rent, periods)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    rent = L.ValidPrice(rent, C.Rent.MinOwnerRent, C.Rent.MaxOwnerRent)
    periods = RM.V.Int(periods, 1, C.Rent.MaxPrepayPeriods)
    if not rent or not periods then return false, 'invalid_input' end
    local here = H.EntranceAt(src) == id
    local office = H.OfficeAt(src)
    if not here and not (office and office.city == C.Properties[id].city) then return false, 'not_at_house_or_office' end
    if H.Role(src, id) ~= 'owner' then return false, 'owner_only' end
    local t, tWhy = nearTarget(src, target)
    if not t then return false, tWhy end
    local okA, whyA = canAcquire(H.Cid(t), 'lease')
    if not okA then return false, 'tenant_' .. whyA end
    if not H.StashEmpty(id) then return false, 'storage_not_empty' end
    if not RM.Cooldown(src, 'house_sublet', 10000) then return false, 'cooldown' end
    local p = C.Properties[id]
    local amount = rent * periods
    if not H.Ask(t, 'Mietvertrag', ('%s vermietet Euch "%s": %s je Woche, %d Wochen im Voraus (%s).'):format(H.Name(src), p.label,
        H.Money(rent), periods, H.Money(amount)), 'Mieten', 'Ablehnen') then return false, 'declined' end
    if not RM.ArePlayersNear(src, t, 5.0) then return false, 'target_too_far' end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if H.Role(src, id) ~= 'owner' then return false, 'state_changed' end
        if not H.StashEmpty(id) then return false, 'storage_not_empty' end
        local tenantCid = H.Cid(t)
        local okB, whyB = canAcquire(tenantCid, 'lease')
        if not okB then return false, 'tenant_' .. whyB end
        local okP, via = H.Pay(t, amount, 'house_sublet')
        if not okP then return false, 'tenant_' .. (via or 'insufficient_funds') end
        row.tenant_cid, row.tenant_name, row.tenant_rent = tenantCid, H.Name(t), rent
        row.rent_paid_until, row.tenant_ends_at = now() + periods * C.Rent.PeriodDays * 86400, 0
        H.ResidentChanged(id, row.owner_cid, false, 'Untervermietung')
        if not H.Save(id) then
            H.Refund(t, amount, via, 'house_sublet_refund')
            H.Load()
            return false, 'db_error'
        end
        H.Payout(row.owner_cid, amount, ('Miete %s'):format(p.label))
        H.IssueLease(t, id)
        H.Save(id)
        H.Log(id, 'sublet', row.owner_cid, tenantCid, amount, ('%d je Woche'):format(rent))
        H.Audit(src, 'sublet', { property = id, tenant = t, rent = rent, periods = periods }, 1)
        RM.Notify(t, ('Ihr wohnt nun in "%s". Bezahlt bis in %d Wochen.'):format(p.label, periods), 'success', 9000)
        return true, H.View(src)
    end)
end, { rate = 3, window = 15000 })

--- Eigentuemer kuendigt die Untermiete: endet mit Ablauf der bezahlten Zeit (mind. 1 Tag)
H.Callback('endSublet', function(src, id)
    id = RM.V.Key(id, 48)
    if not H.Prop(id) then return false, 'unknown_property' end
    if H.Role(src, id) ~= 'landlord' then return false, 'not_landlord' end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if H.Role(src, id) ~= 'landlord' then return false, 'not_landlord' end
        if row.tenant_ends_at > 0 then return false, 'already_ending' end
        row.tenant_ends_at = math.max(row.rent_paid_until, now() + 86400)
        H.Save(id)
        local s = H.SrcOf(row.tenant_cid)
        if s then RM.Notify(s, ('Euer Mietverhaeltnis fuer "%s" wurde gekuendigt und endet am Ende der bezahlten Zeit.'):format(H.Label(id)), 'warning', 10000) end
        H.Log(id, 'notice', row.owner_cid, row.tenant_cid, 0, '')
        H.Audit(src, 'sublet_notice', { property = id, ends = row.tenant_ends_at })
        return true, H.View(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Raeumungsgut abholen
---------------------------------------------------------------------------
H.Callback('claimOpen', function(src, claimId)
    claimId = RM.V.Int(claimId, 1)
    local cl = claimId and H.Claims[claimId]
    if not cl or cl.cid ~= H.Cid(src) then return false, 'unknown_claim' end
    local office = H.OfficeAt(src)
    if not office or office.city ~= cl.city then return false, 'wrong_office' end
    H.RegisterClaim(cl)
    local ok, why = RM.SafeExport('rm_core_bridge', 'OpenStash', false, src, cl.stash, { managed = true })
    if not ok then return false, why or 'open_failed' end
    return true
end, { rate = 4, window = 10000 })

local function closeClaim(cl, status)
    MySQL.update.await('UPDATE rm_property_claims SET status = ? WHERE id = ? AND status = ?', { status, cl.id, 'open' })
    H.Claims[cl.id] = nil
end

H.Callback('claimDone', function(src, claimId)
    claimId = RM.V.Int(claimId, 1)
    local cl = claimId and H.Claims[claimId]
    if not cl or cl.cid ~= H.Cid(src) then return false, 'unknown_claim' end
    local items = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, H.StashInv(cl.stash))
    if type(items) ~= 'table' then return false, 'inventory_unavailable' end
    if next(items) ~= nil then return false, 'claim_not_empty' end
    closeClaim(cl, 'closed')
    return true, H.View(src)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Amt: Raeumung, Zwangsversteigerung (mit Gegenzeichnung laut Preset)
---------------------------------------------------------------------------
H.Signoffs = {}

local function requestSignoff(src, cap, kind, data, summary)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    local ok, idOr = RM.Jobs.RequestSignoff(src, cap, { summary = summary, kind = kind }, 'rm_housing:signoff', {})
    if not ok then return false, idOr end
    H.Signoffs[idOr] = { kind = kind, cap = cap, requesterCid = H.Cid(src), data = data, created = now() }
    H.Audit(src, 'signoff_requested', { kind = kind, id = idOr, data = data }, 1)
    return true, idOr
end

--- Raeumung: Mieter/Paechter im Rueckstand
local function doEvict(src, id, token)
    local row = H.Rows[id]
    if row.tenant_cid == '' then return false, 'no_tenant' end
    if L.RentState(row.rent_paid_until, now(), C.Rent.GraceDays) == 'paid' then return false, 'rent_paid' end
    local office = H.OfficeAt(src)
    if not office or office.city ~= C.Properties[id].city then return false, 'wrong_office' end
    local ok, why = H.Use(src, C.Caps.Evict, { signoffToken = token })
    if not ok then return false, why end
    return RM.WithLock('house:' .. id, function()
        if H.Rows[id].tenant_cid == '' then return false, 'no_tenant' end
        local old = endTenancy(id, true, 'Raeumung durch das Grundbuchamt')
        H.Audit(src, 'evict', { property = id, tenant = old }, 2)
        return true
    end)
end

--- Zwangsversteigerung: Eigentuemer mit ueberfaelliger Steuerschuld; Erstattung eines Teils des Kaufpreises
local function doForeclose(src, id, token)
    local row = H.Rows[id]
    if row.status ~= 'owned' then return false, 'not_owned' end
    local overdue = tonumber(RM.SafeExport('rm_government', 'GetOpenTaxDebt', 0, row.owner_cid, true)) or 0
    if overdue < C.Tax.ForecloseOverdue then return false, 'no_overdue_tax' end
    local office = H.OfficeAt(src)
    if not office or office.city ~= C.Properties[id].city then return false, 'wrong_office' end
    local ok, why = H.Use(src, C.Caps.Foreclose, { signoffToken = token })
    if not ok then return false, why end
    local p = C.Properties[id]
    return RM.WithLock('house:' .. id, function()
        row = H.Rows[id]
        if row.status ~= 'owned' then return false, 'not_owned' end
        if row.tenant_cid ~= '' then endTenancy(id, true, 'Zwangsversteigerung') end
        local owner = row.owner_cid
        local refund = L.Percent(row.purchase_price, C.Tax.ForecloseRefundPercent)
        H.RevokeDoc(row.deed_serial, 'Zwangsversteigerung', src)
        row.status, row.owner_cid, row.owner_name, row.deed_serial = 'free', '', '', ''
        row.purchase_price, row.acquired_at, row.tax_next_at = 0, 0, 0
        H.ResidentChanged(id, owner, true, 'Zwangsversteigerung')
        H.Save(id)
        if refund > 0 and H.TreasuryTake(p.city, refund, 'foreclose_refund:' .. id) then
            H.Payout(owner, refund, ('Erloes Zwangsversteigerung %s'):format(p.label))
        else
            refund = 0
        end
        H.Log(id, 'foreclosed', owner, H.Cid(src), refund, ('Steuerschuld %d'):format(overdue))
        H.Audit(src, 'foreclose', { property = id, owner = owner, overdue = overdue, refund = refund }, 3)
        RM.SafeExport('rm_government', 'PostGazette', false, p.city, 'notice', 'Zwangsversteigerung',
            ('Die Immobilie "%s" wurde wegen rueckstaendiger Grundsteuer eingezogen und steht wieder zum Verkauf.'):format(p.label))
        local s = H.SrcOf(owner)
        if s then RM.Notify(s, ('"%s" wurde wegen Steuerschuld eingezogen. Erstattung: %s'):format(p.label, H.Money(refund)), 'error', 12000) end
        return true
    end)
end

local OFFICIAL = {
    evict = { cap = C.Caps.Evict, fn = doEvict, summary = 'Raeumung %s' },
    foreclose = { cap = C.Caps.Foreclose, fn = doForeclose, summary = 'Zwangsversteigerung %s' },
}

H.Callback('official', function(src, action, id)
    local a = OFFICIAL[action]
    id = RM.V.Key(id, 48)
    if not a or not H.Prop(id) then return false, 'invalid_input' end
    local office, why = requireOffice(src, id)
    if not office then return false, why end
    local ok, hWhy = H.Has(src, a.cap, {})
    if not ok and (hWhy == 'signoff_required' or hWhy == 'signoff_invalid') then
        -- Vorbedingungen vorab pruefen, damit keine sinnlose Gegenzeichnung angefragt wird
        local row = H.Rows[id]
        if action == 'evict' and (row.tenant_cid == '' or L.RentState(row.rent_paid_until, now(), C.Rent.GraceDays) == 'paid') then return false, 'rent_paid' end
        if action == 'foreclose' and (row.status ~= 'owned' or (tonumber(RM.SafeExport('rm_government', 'GetOpenTaxDebt', 0, row.owner_cid, true)) or 0) < C.Tax.ForecloseOverdue) then
            return false, 'no_overdue_tax'
        end
        local okS, res = requestSignoff(src, a.cap, action, { property = id }, a.summary:format(H.Label(id)))
        if not okS then return false, res end
        return false, 'signoff_requested'
    end
    if not ok then return false, hWhy or 'no_capability' end
    local okD, dWhy = a.fn(src, id, nil)
    if not okD then return false, dWhy end
    return true, H.View(src)
end, { rate = 3, window = 10000 })

-- Nur serverseitig (AddEventHandler) -> nicht vom Client ausloesbar
AddEventHandler('rm_housing:signoff', function(sid, rsrc, _, token, status)
    local s = H.Signoffs[sid]
    if not s then return end
    H.Signoffs[sid] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung wurde abgelehnt.', 'warning') end
        return
    end
    if not rsrc or H.Cid(rsrc) ~= s.requesterCid then return end
    local a = OFFICIAL[s.kind]
    if not a then return end
    CreateThread(function()
        local ok, res, why = pcall(a.fn, rsrc, s.data.property, token)
        if not ok then RM.Log('ERROR', 'rm_housing Freigabe %s: %s', s.kind, tostring(res)) return end
        RM.Notify(rsrc, res and 'Freigegeben und ausgefuehrt.' or ('Nicht ausgefuehrt: %s'):format(tostring(why)), res and 'success' or 'error')
    end)
end)

---------------------------------------------------------------------------
-- Laufende Pruefung: Mieten, Kuendigungen, Grundsteuer, Raeumungsgut
---------------------------------------------------------------------------
local warned = {}

local function rentTick(t)
    for id, row in pairs(H.Rows) do
        if row.tenant_cid ~= '' then
            if row.tenant_ends_at > 0 and t >= row.tenant_ends_at then
                RM.WithLock('house:' .. id, function()
                    if H.Rows[id].tenant_ends_at > 0 and t >= H.Rows[id].tenant_ends_at then endTenancy(id, true, 'Kuendigung') end
                    return true
                end)
            else
                local state = L.RentState(row.rent_paid_until, t, C.Rent.GraceDays)
                if state == 'evict' and C.Rent.AutoEvict then
                    RM.WithLock('house:' .. id, function()
                        local r = H.Rows[id]
                        if r.tenant_cid ~= '' and L.RentState(r.rent_paid_until, os.time(), C.Rent.GraceDays) == 'evict' then
                            endTenancy(id, true, 'Mietrueckstand')
                            H.Audit(nil, 'auto_evict', { property = id }, 1)
                        end
                        return true
                    end)
                elseif state == 'arrears' then
                    local day = os.date('!%Y%m%d', t)
                    if warned[id] ~= day then
                        local s = H.SrcOf(row.tenant_cid)
                        if s then
                            warned[id] = day
                            RM.Notify(s, ('Mietrueckstand fuer "%s"! Zahlt binnen %d Tagen nach Faelligkeit, sonst wird geraeumt.'):format(H.Label(id), C.Rent.GraceDays), 'error', 12000)
                        end
                    end
                end
            end
        end
    end
end

local function taxTick(t)
    if not C.Tax.Enabled or not RM.IsStarted('rm_government') then return end
    for id, row in pairs(H.Rows) do
        if row.status == 'owned' and row.owner_cid ~= '' and row.purchase_price > 0 then
            local n, nextAt = L.TaxPeriodsDue(row.tax_next_at, t, C.Rent.PeriodDays, 4)
            if n > 0 then
                local p = C.Properties[id]
                local per = math.max(0, math.floor(tonumber(RM.SafeExport('rm_government', 'CalcTax', 0, p.city, C.Tax.Kind, row.purchase_price)) or 0))
                row.tax_next_at = nextAt
                MySQL.update.await('UPDATE rm_properties SET tax_next_at = ? WHERE id = ?', { nextAt, id })
                if per > 0 then
                    RM.SafeExport('rm_government', 'AddTaxDebt', nil, row.owner_cid, p.city, C.Tax.Kind, per * n,
                        ('Grundsteuer %s (%d Wo.)'):format(p.label, n), C.Tax.DueDays)
                    H.Log(id, 'tax', row.owner_cid, '', per * n, ('%d Wochen'):format(n))
                end
            end
        end
    end
end

local function claimTick(t)
    for _, cl in pairs(H.Claims) do
        if cl.expires_at <= t then
            RM.SafeExport('rm_core_bridge', 'ClearInventory', false, H.StashInv(cl.stash), nil, 'housing_claim_expired')
            closeClaim(cl, 'expired')
        end
    end
end

CreateThread(function()
    while not H.Ready do Wait(1000) end
    while true do
        local t = now()
        local ok, err = pcall(rentTick, t)
        if not ok then RM.Log('ERROR', 'rm_housing Mietlauf: %s', tostring(err)) end
        ok, err = pcall(taxTick, t)
        if not ok then RM.Log('ERROR', 'rm_housing Steuerlauf: %s', tostring(err)) end
        ok, err = pcall(claimTick, t)
        if not ok then RM.Log('ERROR', 'rm_housing Raeumungsgut: %s', tostring(err)) end
        Wait(300000)
    end
end)
