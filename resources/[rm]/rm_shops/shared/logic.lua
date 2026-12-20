--[[
    rm_shops :: shared/logic.lua
    Reine Rechenlogik (ohne Spiel-Natives) fuer Preise, Steuern, Warenkorb und Ankauf.
    Wird serverseitig autoritativ genutzt und ist in tests/test_shops.lua abgedeckt.
    Alle Betraege sind Integer-Cent; Prozentwerte werden auf Basispunkte (1/100 %) gerundet.
]]

ShopLogic = {}

--- Anteil in Cent: floor(amount * pct / 100), pct auf 0,01 % gerundet. Nur nicht-negative Betraege.
function ShopLogic.Percent(amount, pct)
    amount = math.tointeger(amount) or 0
    local bp = math.floor((tonumber(pct) or 0) * 100 + 0.5)
    if amount <= 0 or bp <= 0 then return 0 end
    return (amount * bp) // 10000
end

--- Steuer abspalten. Rueckgabe: tax, net (tax + net == total)
function ShopLogic.SplitTax(total, pct)
    total = math.tointeger(total) or 0
    if total <= 0 then return 0, 0 end
    local tax = ShopLogic.Percent(total, pct)
    if tax > total then tax = total end
    return tax, total - tax
end

--- Erlaubte Preisspanne relativ zum Grundpreis
function ShopLogic.PriceBounds(base, bounds)
    base = math.tointeger(base) or 0
    local minP = base - ShopLogic.Percent(base, bounds.MaxDiscount)
    local maxP = base + ShopLogic.Percent(base, bounds.MaxMarkup)
    if minP < 1 then minP = 1 end
    if maxP < minP then maxP = minP end
    return minP, maxP
end

--- Prozentuale Abweichung vom Grundpreis (fuer ctx.percent der Capability shop.set_price)
function ShopLogic.PercentChange(base, price)
    if not base or base <= 0 then return 0 end
    return (price - base) * 100 / base
end

--- Stueckpreis inkl. Selbstbedienungs-Aufschlag und optionalem Preisdeckel
function ShopLogic.UnitPrice(entry, opts)
    local p = entry.price
    if opts then
        if opts.markup and opts.markup > 0 then p = p + ShopLogic.Percent(p, opts.markup) end
        if opts.cap and opts.cap > 0 and p > opts.cap then p = opts.cap end
    end
    if p < 1 then p = 1 end
    return p
end

--- Warenkorb pruefen und berechnen.
--- cart: Liste { item = 'name', count = n }; catalog: [name] = { price, stock (nil = unbegrenzt), enabled, prescription }
--- opts: maxLines, maxCount, maxTotal, markup, caps ([name] = Hoechstpreis)
--- Rueckgabe: lines, total | nil, Grund, Item
function ShopLogic.BuildCart(cart, catalog, opts)
    if type(cart) ~= 'table' then return nil, 'invalid_cart' end
    local merged, order, n = {}, {}, 0
    for i = 1, #cart do
        local line = cart[i]
        n = n + 1
        if n > opts.maxLines then return nil, 'cart_too_large' end
        if type(line) ~= 'table' or type(line.item) ~= 'string' or #line.item > 64 then return nil, 'invalid_cart' end
        local count = RM.V.Int(line.count, 1, opts.maxCount)
        if not count then return nil, 'invalid_count', line.item end
        local e = catalog[line.item]
        if not e or not e.enabled then return nil, 'item_unavailable', line.item end
        if not merged[line.item] then
            merged[line.item] = 0
            order[#order + 1] = line.item
        end
        merged[line.item] = merged[line.item] + count
        if merged[line.item] > opts.maxCount then return nil, 'invalid_count', line.item end
    end
    if #order == 0 then return nil, 'empty_cart' end
    local lines, total = {}, 0
    for _, name in ipairs(order) do
        local e = catalog[name]
        local count = merged[name]
        if e.stock ~= nil and e.stock < count then return nil, 'out_of_stock', name end
        local unit = ShopLogic.UnitPrice(e, { markup = opts.markup, cap = opts.caps and opts.caps[name] })
        local sum = unit * count
        total = total + sum
        if total > opts.maxTotal then return nil, 'amount_too_high' end
        lines[#lines + 1] = { item = name, count = count, unit = unit, sum = sum, prescription = e.prescription == true }
    end
    return lines, total
end

--- Hoechster zulaessiger Ankaufpreis fuer eine Ware
function ShopLogic.MaxBuyPrice(entry, factor)
    return math.floor(entry.price * factor)
end

--- Ankauf gegen Tageslimit pruefen. Rueckgabe: ok, Rest
function ShopLogic.BuybackAllowed(alreadyToday, amount, dailyLimit)
    local rest = dailyLimit - alreadyToday
    if amount > rest then return false, math.max(0, rest) end
    return true, rest - amount
end

--- Automatischer Nachschub (NPC-Laeden): neuer Bestand
function ShopLogic.Restock(stock, max, amount)
    if stock >= max then return stock end
    return math.min(max, stock + amount)
end
