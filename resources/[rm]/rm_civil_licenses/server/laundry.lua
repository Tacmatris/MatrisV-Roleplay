--[[
    rm_civil_licenses :: server/laundry.lua
    Waescherei & Schneiderei: Kleidung eines Mitspielers reinigen, flicken oder umfaerben.
    Ablauf: Angebot (Preis im erlaubten Rahmen) -> Zustimmung des Kunden -> Kunde zahlt in Treuhand -> Arbeit (Server misst Zeit
    und Abstand) -> Lohn an den Waescher, Effekt beim Kunden. Bei Abbruch erhaelt der Kunde sein Geld zurueck.
]]

local V, C = Civil, Config
local W = C.Laundry

local pairCd = {}    -- [waescherCid|kundeCid] = gesperrt bis

V.Callback('laundryOpen', function(src, spotId)
    local spot = V.FindById(W.Spots, spotId)
    if not spot then return false, 'invalid_input' end
    if not V.Near(src, spot.coords, 2.5) then return false, 'too_far' end
    local services = {}
    for key, s in pairs(W.Services) do services[#services + 1] = { key = key, label = s.label, min = s.min, max = s.max, seconds = s.seconds } end
    table.sort(services, function(a, b) return a.min < b.min end)
    return true, { spot = { id = spot.id, label = spot.label }, services = services, colors = W.Colors }
end, { rate = 5, window = 10000 })

V.Callback('laundryOffer', function(src, spotId, targetArg, serviceKey, priceArg, color)
    local spot = V.FindById(W.Spots, spotId)
    if not spot then return false, 'invalid_input' end
    if not V.Near(src, spot.coords, 2.5) then return false, 'too_far' end
    local service = type(serviceKey) == 'string' and W.Services[serviceKey]
    if not service then return false, 'invalid_input' end
    local price = RM.V.Int(priceArg, service.min, service.max)
    if not price then return false, 'invalid_price' end
    if serviceKey == 'dye' and not RM.V.Enum(color, W.Colors) then return false, 'invalid_color' end
    local target, why = V.Target(src, targetArg, W.CustomerRadius)
    if not target then return false, why end
    local cid, tcid = V.Cid(src), V.Cid(target)
    local key = cid .. '|' .. tcid
    local now = os.time()
    if (pairCd[key] or 0) > now then return false, 'cooldown', { seconds = pairCd[key] - now } end
    if V.License(src) and V.License(src) == V.License(target) then return false, 'self' end
    if not RM.Cooldown(src, 'civil_laundry_offer', 5000) then return false, 'rate_limited' end
    local text = ('%s bietet an: %s fuer %s%s.'):format(V.Name(src), service.label, V.Money(price), serviceKey == 'dye' and (' (Farbe: %s)'):format(color) or '')
    if not V.Ask(target, 'Waescherei', text, 'Bezahlen', 'Ablehnen') then return false, 'declined' end
    if not V.Target(src, target, W.CustomerRadius + 1.0) then return false, 'too_far' end
    local okPay, via = V.Pay(target, price, ('Waescherei: %s'):format(service.label))
    if not okPay then
        RM.Notify(target, 'Du kannst den Preis nicht bezahlen.', 'error')
        return false, 'customer_cannot_pay'
    end
    pairCd[key] = now + W.PairCooldownMinutes * 60
    local ok, whyT = V.Timed(src, { seconds = service.seconds, label = service.label, anim = 'scrub', anchor = spot.coords, radius = 2.5,
        target = target, targetRadius = W.CustomerRadius })
    if not ok then
        V.Refund(tcid, price, 'Waescherei abgebrochen', via)
        pairCd[key] = nil
        return false, whyT
    end
    if not V.GiveCash(src, price, 'civil_laundry') then
        V.Refund(tcid, price, 'Waescherei: Auszahlung fehlgeschlagen', via)
        return false, 'payout_failed'
    end
    TriggerClientEvent('rm_civil_licenses:laundryDone', target, { service = serviceKey, color = serviceKey == 'dye' and color or nil })
    if serviceKey == 'dye' then TriggerEvent('rm_civil_licenses:clothingDyed', target, color, src) end
    V.Audit(src, 'laundry', { target = target, service = serviceKey, price = price })
    RM.Notify(src, ('%s erledigt: %s verdient.'):format(service.label, V.Money(price)), 'success')
    RM.Notify(target, ('%s erledigt.'):format(service.label), 'success')
    return true
end, { rate = 3, window = 10000 })

V.On('tick', function(now)
    if not V.Due('laundry_gc', 900, now) then return end
    for k, t in pairs(pairCd) do if t < now then pairCd[k] = nil end end
end)
