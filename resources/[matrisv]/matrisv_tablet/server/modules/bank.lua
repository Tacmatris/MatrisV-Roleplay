-- Bank und Finanzen: Kontoauszug, Überweisungen, Budgets, dazu Steuern und Kredite (beides ab Werk aus)
local cfg = Lib.config('Bank', { max = 1000000, keepDays = 200 })
local tax = Lib.config('Tax', { rate = 0, society = 'police' })
local loan = Lib.config('Loans', { enabled = false, max = 50000, interest = 8, instalments = 10, everyHours = 24 })
Bank = {}

-- ESX meldet jede Kontobewegung mit einem Grund. Daraus werden Bezeichnung und Budget.
local LABELS = { Paycheck = 'Gehalt', paycheck = 'Gehalt', Unknown = 'Kontobewegung', unknown = 'Kontobewegung', ['Bought item'] = 'Einkauf', ['Vehicle Purchase'] = 'Fahrzeugkauf' }
local CATS = {
    { 'Gehalt', 'gehalt', 'paycheck', 'salary', 'lohn' },
    { 'Fahrzeuge', 'vehicle', 'fahrzeug', 'garage', 'fuel', 'tank', 'repair', 'werkstatt', 'impound', 'blitzer', 'maut', 'car' },
    { 'Wohnen', 'rent', 'miete', 'property', 'house', 'apartment', 'wohn' },
    { 'Steuern', 'steuer', 'tax' },
    { 'Rechnungen', 'bill', 'rechnung', 'invoice', 'fine', 'strafzettel', 'kredit' },
    { 'Einkauf', 'shop', 'buy', 'bought', 'purchase', 'item', 'einkauf', 'laden' },
}
local BUDGET = { 'Fahrzeuge', 'Wohnen', 'Rechnungen', 'Einkauf', 'Sonstiges' }

local function category(reason)
    local r = reason:lower()
    for _, c in ipairs(CATS) do for i = 2, #c do if r:find(c[i], 1, true) then return c[1] end end end
    return 'Sonstiges'
end

local queue = {}
local function flush()
    local list = queue
    queue = {}
    for _, t in ipairs(list) do MySQL.insert.await('INSERT INTO matrisv_tablet_tx (owner, label, cat, amount, date) VALUES (?, ?, ?, ?, ?)', t) end
end

function Bank.log(owner, reason, amount)
    reason = Lib.line(tostring(reason or ''), 120)
    if reason == '' then reason = 'Kontobewegung' end
    queue[#queue + 1] = { owner, LABELS[reason] or reason, category(reason), math.floor(amount), Util.now() }
    if #queue >= 100 then CreateThread(flush) end
end

local function movement(sign)
    return function(source, account, amount, reason)
        amount = tonumber(amount)
        if account ~= 'bank' or not amount or amount <= 0 then return end
        local x = ESX.GetPlayerFromId(source)
        if not x then return end
        Bank.log(x.identifier, reason, sign * amount)
        if sign > 0 and tax.enabled and tax.rate > 0 and category(tostring(reason or '')) == 'Gehalt' then
            local due = math.floor(amount * tax.rate / 100)
            if Lib.take(x, due, 'Einkommensteuer') and tax.society then
                local s = Lib.society(tax.society)
                if s then s.addMoney(due) end
            end
        end
    end
end
AddEventHandler('esx:addAccountMoney', movement(1))
AddEventHandler('esx:removeAccountMoney', movement(-1))

Schema.onReady(function()
    MySQL.update.await('DELETE FROM matrisv_tablet_tx WHERE date < ?', { Util.now() - cfg.keepDays * 86400000 })
    while true do Wait(15000) flush() end
end)
AddEventHandler('onResourceStop', function(name) if name == GetCurrentResourceName() then flush() end end)

-- Finanzübersicht ------------------------------------------------------------
local MONTHS = { 'Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez' }

local function loansOf(owner)
    local out = {}
    if not loan.enabled then return out end
    for _, l in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_loans WHERE owner = ? AND `open` > 0', { owner }) or {}) do
        out[#out + 1] = { id = tostring(l.id), name = 'Bankkredit', total = l.total, rest = l.open, rate = l.instalment, left = math.ceil(l.open / l.instalment), due = l.due }
    end
    return out
end

Router.provide('finance', function(owner)
    flush()
    local months, index, d = {}, {}, os.date('*t')
    for i = 5, 0, -1 do
        local m, y = d.month - i, d.year
        if m < 1 then m, y = m + 12, y - 1 end
        months[#months + 1] = { MONTHS[m], 0, 0 }
        index[y * 100 + m] = months[#months]
    end
    local first = os.time({ year = d.year, month = d.month - 5, day = 1, hour = 0 }) * 1000
    for _, r in ipairs(MySQL.query.await([[SELECT YEAR(FROM_UNIXTIME(date / 1000)) * 100 + MONTH(FROM_UNIXTIME(date / 1000)) AS ym,
        CAST(SUM(GREATEST(amount, 0)) AS SIGNED) AS plus, CAST(SUM(GREATEST(-amount, 0)) AS SIGNED) AS minus
        FROM matrisv_tablet_tx WHERE owner = ? AND date >= ? GROUP BY ym]], { owner, first }) or {}) do
        local m = index[tonumber(r.ym)]
        if m then m[2], m[3] = tonumber(r.plus) or 0, tonumber(r.minus) or 0 end
    end

    local spent, limits, budget = {}, {}, {}
    local start = os.time({ year = d.year, month = d.month, day = 1, hour = 0 }) * 1000
    for _, r in ipairs(MySQL.query.await('SELECT cat, CAST(-SUM(amount) AS SIGNED) AS n FROM matrisv_tablet_tx WHERE owner = ? AND amount < 0 AND date >= ? GROUP BY cat', { owner, start }) or {}) do spent[r.cat] = tonumber(r.n) end
    for _, r in ipairs(MySQL.query.await('SELECT cat, amount FROM matrisv_tablet_budgets WHERE owner = ?', { owner }) or {}) do limits[r.cat] = r.amount end
    for _, c in ipairs(BUDGET) do budget[#budget + 1] = { c, spent[c] or 0, limits[c] or 0 } end

    local tx = {}
    for _, t in ipairs(MySQL.query.await('SELECT label, amount, date FROM matrisv_tablet_tx WHERE owner = ? ORDER BY id DESC LIMIT 60', { owner }) or {}) do tx[#tx + 1] = { who = t.label, amount = t.amount, date = t.date } end
    return {
        months = months, budget = budget, tx = tx, loans = loansOf(owner),
        tax = tax.enabled and tax.rate > 0 and { rate = tax.rate, paid = spent['Steuern'] or 0 } or nil,
        credit = loan.enabled and { max = loan.max, interest = loan.interest, instalments = loan.instalments, hours = loan.everyHours } or nil,
    }
end)

Router.register('finance:budget', {}, function(ctx, p)
    local amount = Lib.int(p.amount, 0, 100000000)
    if not Lib.has(BUDGET, p.cat) or not amount then return Util.fail('Dieses Budget lässt sich nicht speichern.') end
    MySQL.query.await('INSERT INTO matrisv_tablet_budgets (owner, cat, amount) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE amount = VALUES(amount)', { ctx.owner, p.cat, amount })
end)

-- Überweisungen --------------------------------------------------------------
-- Die Kontonummer ist die Seriennummer des Tablets, MV-7F3A-21 wird zu LS7F3A21
function Bank.account(owner) return 'LS' .. Device.forOwner(owner).serial:sub(4):gsub('%-', '') end

local function ownerOf(account)
    local a, b = Util.trim(Util.text(account, 20)):upper():gsub('[%s%-]', ''):match('^LS(%x%x%x%x)(%x%x)$')
    return a and MySQL.scalar.await('SELECT owner FROM matrisv_tablets WHERE serial = ?', { ('MV-%s-%s'):format(a, b) })
end

Router.provide('bank', function(owner)
    local recent = {}
    for _, r in ipairs(MySQL.query.await('SELECT receiver, MAX(date) AS d FROM matrisv_tablet_transfers WHERE sender = ? GROUP BY receiver ORDER BY d DESC LIMIT 8', { owner }) or {}) do
        recent[#recent + 1] = { name = Lib.name(r.receiver), account = Bank.account(r.receiver) }
    end
    return { account = Bank.account(owner), recent = recent, max = cfg.max }
end)

Router.register('bank:lookup', { ownerOnly = true }, function(ctx, p)
    if Util.limited(ctx.source, 'lookup', 10, 60) then return Util.fail('Zu viele Abfragen. Warte einen Moment.') end
    local owner = ownerOf(p.account)
    if not owner then return Util.fail('Dieses Konto gibt es nicht.') end
    if owner == ctx.owner then return Util.fail('Das ist dein eigenes Konto.') end
    return { name = Lib.name(owner) }
end)

local function transfer(ctx, receiver, amount, reason)
    local me, them = Lib.name(ctx.owner), Lib.name(receiver)
    if not Lib.take(ctx.xPlayer, amount, ('Überweisung an %s'):format(them)) then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end
    if not Lib.give(receiver, amount, ('Überweisung von %s'):format(me)) then
        ctx.xPlayer.addAccountMoney('bank', amount, 'Überweisung zurück')
        return Util.fail('Das Konto des Empfängers ist gerade nicht erreichbar.')
    end
    MySQL.insert.await('INSERT INTO matrisv_tablet_transfers (sender, receiver, amount, reason, date) VALUES (?, ?, ?, ?, ?)', { ctx.owner, receiver, amount, reason, Util.now() })
    Lib.notifyOwner(receiver, { app = 'bank', icon = 'bank', color = '#13803f', title = ('%s $ von %s'):format(amount, me), text = reason ~= '' and reason or 'Überweisung' })
    Lib.pushOwner(receiver, { 'profile', 'finance' })
    return { bank = ctx.xPlayer.getAccount('bank').money, name = them }
end

Router.register('bank:transfer', { ownerOnly = true }, function(ctx, p)
    local amount = Lib.int(p.amount, 1, cfg.max)
    if not amount then return Util.fail(('Möglich sind 1 bis %d $.'):format(cfg.max)) end
    local receiver
    if p.target then
        local x, err = Lib.nearby(ctx, p.target)
        if not x then return Util.fail(err) end
        receiver = x.identifier
    else
        receiver = ownerOf(p.account)
        if not receiver then return Util.fail('Dieses Konto gibt es nicht.') end
    end
    if receiver == ctx.owner then return Util.fail('Das ist dein eigenes Konto.') end
    local r = Lib.once(ctx.owner, transfer, ctx, receiver, amount, Lib.line(p.why, 80))
    if r.ok ~= false then r.data = Router.collect(ctx, { bank = true, finance = true }) end
    return r
end)

-- Kredite --------------------------------------------------------------------
Router.register('loan:take', { ownerOnly = true }, function(ctx, p)
    if not loan.enabled then return Util.fail('Die Bank vergibt gerade keine Kredite.') end
    local amount = Lib.int(p.amount, 1000, loan.max)
    if not amount then return Util.fail(('Möglich sind 1.000 bis %d $.'):format(loan.max)) end
    return Lib.once(ctx.owner, function()
        if #loansOf(ctx.owner) > 0 then return Util.fail('Zahl zuerst deinen laufenden Kredit ab.') end
        local total = math.floor(amount * (1 + loan.interest / 100))
        MySQL.insert.await('INSERT INTO matrisv_tablet_loans (owner, total, `open`, instalment, due) VALUES (?, ?, ?, ?, ?)',
            { ctx.owner, total, total, math.ceil(total / loan.instalments), Util.now() + loan.everyHours * 3600000 })
        ctx.xPlayer.addAccountMoney('bank', amount, 'Kredit ausgezahlt')
        return { data = Router.collect(ctx, { finance = true, profile = true }) }
    end)
end)

local function repay(x, l, amount, reason)
    amount = math.min(amount, l.open)
    if not Lib.take(x, amount, reason) then return false end
    MySQL.update.await('UPDATE matrisv_tablet_loans SET `open` = `open` - ?, due = ? WHERE id = ?', { amount, math.max(l.due, Util.now()) + loan.everyHours * 3600000, l.id })
    return true
end

Router.register('loan:repay', { ownerOnly = true }, function(ctx, p)
    return Lib.once(ctx.owner, function()
        local l = MySQL.single.await('SELECT * FROM matrisv_tablet_loans WHERE id = ? AND owner = ? AND `open` > 0', { Lib.id(p) or 0, ctx.owner })
        if not l then return Util.fail('Diesen Kredit gibt es nicht mehr.') end
        if not repay(ctx.xPlayer, l, l.open, 'Kredit abgelöst') then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end
        return { data = Router.collect(ctx, { finance = true, profile = true }) }
    end)
end)

-- Fällige Raten bucht die Bank ab, sobald der Charakter online ist
if loan.enabled then
    Schema.onReady(function()
        while true do
            Wait(300000)
            for _, l in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_loans WHERE `open` > 0 AND due < ?', { Util.now() }) or {}) do
                local x = Lib.online(l.owner)
                if x and not repay(x, l, l.instalment, 'Kreditrate') then
                    Lib.notify(x.source, { app = 'finance', icon = 'bank', color = '#c62832', title = 'Kreditrate offen', text = ('Es fehlen %d $ auf deinem Konto.'):format(l.instalment) })
                end
            end
        end
    end)
end
