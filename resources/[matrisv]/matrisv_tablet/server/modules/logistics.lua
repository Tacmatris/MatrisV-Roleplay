--[[ Lager je Fraktion: Bestand, Bestellungen aus der Firmenkasse, Entnahme und Einlagern echter Items.
     Welche Jobs ein Lager haben und welche Items hineingehören, steht in Config.Logistics.jobs.
     Items, die es auf dem Server nicht gibt, blendet das Tablet aus. ]]
local cfg = Lib.config('Logistics', { minutes = 15, driver = 'Post OP', orderGrades = { 'boss' }, jobs = {
    police = { { 'bandage', 60, 10, 60 }, { 'medikit', 30, 5, 180 }, { 'radio', 40, 5, 250 } },
    ambulance = { { 'bandage', 200, 40, 60 }, { 'medikit', 100, 20, 180 } },
    mechanic = { { 'fixkit', 60, 15, 350 }, { 'carokit', 60, 15, 350 }, { 'blowpipe', 40, 10, 250 }, { 'fixtool', 60, 15, 90 }, { 'carotool', 60, 15, 90 }, { 'gazbottle', 40, 10, 120 } },
} })
local MIN = 60000

local function label(name)
    local ok, l = pcall(ESX.GetItemLabel, name)
    return ok and l or nil
end

local function depot(ctx)
    local job = Lib.worker(ctx)
    local list = job and (cfg.jobs[job.name] or cfg.jobs[Lib.kind(job.name) or ''])
    if not cfg.enabled or not list then return nil end
    return job, list
end
local function article(list, name)
    for _, a in ipairs(list) do if a[1] == name and label(name) then return { name = a[1], label = label(name), max = a[2], min = a[3], price = a[4] } end end
end
local function qty(job, item) return MySQL.scalar.await('SELECT qty FROM matrisv_tablet_stock WHERE job = ? AND item = ?', { job, item }) or 0 end
local function change(job, item, n)
    if n < 0 then return MySQL.update.await('UPDATE matrisv_tablet_stock SET qty = qty + ? WHERE job = ? AND item = ? AND qty >= ?', { n, job, item, -n }) == 1 end
    MySQL.query.await('INSERT INTO matrisv_tablet_stock (job, item, qty) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE qty = qty + VALUES(qty)', { job, item, n })
    return true
end
local function push(job) Lib.pushAll('logistics', function(x) return x.getJob().name == job end) end

Router.provide('logistics', function(_, ctx)
    local job, list = depot(ctx)
    if not job then return nil end
    local have, coming, stock, orders = {}, {}, {}, {}
    for _, r in ipairs(MySQL.query.await('SELECT item, qty FROM matrisv_tablet_stock WHERE job = ?', { job.name }) or {}) do have[r.item] = r.qty end
    for _, o in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_orders WHERE job = ? ORDER BY id DESC LIMIT 25', { job.name }) or {}) do
        local open, left = not Lib.yes(o.done), o.due - Util.now()
        local part = (Util.now() - o.date) / math.max(1, o.due - o.date)
        if open then coming[o.item] = (coming[o.item] or 0) + o.qty end
        orders[#orders + 1] = { id = 'B-' .. (1000 + o.id), item = label(o.item) or o.item, qty = o.qty, state = not open and 3 or part < 0.2 and 0 or part < 0.4 and 1 or 2, driver = (not open or part >= 0.4) and cfg.driver or nil, eta = math.max(1, math.ceil(left / MIN)) }
    end
    for _, a in ipairs(list) do
        local e = article(list, a[1])
        if e then stock[#stock + 1] = { id = e.name, name = e.label, qty = have[e.name] or 0, max = e.max, min = e.min, price = e.price, coming = coming[e.name] or 0 } end
    end
    return { stock = stock, orders = orders, canOrder = Lib.has(cfg.orderGrades, job.grade_name) or Lib.isBoss(job) }
end)

Router.register('logistics:order', { ownerOnly = true }, function(ctx, p)
    local job, list = depot(ctx)
    if not job then return Util.fail('Deine Fraktion hat kein Lager.') end
    if not (Lib.has(cfg.orderGrades, job.grade_name) or Lib.isBoss(job)) then return Util.fail('Bestellen darf nur die Leitung.') end
    local a, n = article(list, p.item), Lib.int(p.qty, 1, 10000)
    if not a or not n then return Util.fail('Diese Bestellung ist nicht möglich.') end
    return Lib.once('society_' .. job.name, function()
        local coming = tonumber(MySQL.scalar.await('SELECT SUM(qty) FROM matrisv_tablet_orders WHERE job = ? AND item = ? AND done = 0', { job.name, a.name })) or 0
        if qty(job.name, a.name) + coming + n > a.max then return Util.fail('So viel passt nicht mehr ins Lager.') end
        if not Business.charge(job.name, Lib.name(ctx.owner), ('Bestellung: %d × %s'):format(n, a.label), n * a.price) then return Util.fail(('In der Firmenkasse fehlen %d $.'):format(n * a.price)) end
        MySQL.insert.await('INSERT INTO matrisv_tablet_orders (job, item, qty, date, due) VALUES (?, ?, ?, ?, ?)', { job.name, a.name, n, Util.now(), Util.now() + cfg.minutes * MIN })
        push(job.name)
        return { data = Router.collect(ctx, { logistics = true }) }
    end)
end)

Router.register('logistics:move', { ownerOnly = true }, function(ctx, p)
    local job, list = depot(ctx)
    if not job then return Util.fail('Deine Fraktion hat kein Lager.') end
    local a, n, x = article(list, p.item), Lib.int(p.qty, 1, 1000), ctx.xPlayer
    if not a or not n then return Util.fail('Diese Menge ist nicht möglich.') end
    return Lib.once(ctx.owner, function()
        if p.out then
            if x.canCarryItem and not x.canCarryItem(a.name, n) then return Util.fail('So viel kannst du nicht tragen.') end
            if not change(job.name, a.name, -n) then return Util.fail('So viel ist nicht im Lager.') end
            x.addInventoryItem(a.name, n)
        else
            local item = x.getInventoryItem(a.name)
            if not item or (item.count or 0) < n then return Util.fail('So viel hast du nicht dabei.') end
            if qty(job.name, a.name) + n > a.max then return Util.fail('So viel passt nicht mehr ins Lager.') end
            x.removeInventoryItem(a.name, n)
            change(job.name, a.name, n)
        end
        Business.log(job.name, Lib.name(ctx.owner), ('Lager: %d × %s %s'):format(n, a.label, p.out and 'entnommen' or 'eingelagert'), 0)
        push(job.name)
        return { data = Router.collect(ctx, { logistics = true }) }
    end)
end)

local function deliver()
    for _, o in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_orders WHERE done = 0 AND due <= ?', { Util.now() }) or {}) do
        if MySQL.update.await('UPDATE matrisv_tablet_orders SET done = 1 WHERE id = ? AND done = 0', { o.id }) == 1 then
            change(o.job, o.item, o.qty)
            for _, x in pairs(ESX.GetExtendedPlayers('job', o.job)) do Lib.notify(x.source, { app = 'logistics', icon = 'package', color = '#7a4a19', title = 'Lieferung ist da', text = ('%d × %s'):format(o.qty, label(o.item) or o.item) }) end
            push(o.job)
        end
    end
end
if cfg.enabled then Schema.onReady(function() while true do Wait(30000) deliver() end end) end
Logistics = { deliver = deliver }
