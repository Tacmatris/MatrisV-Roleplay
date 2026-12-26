--[[ Börse: Der Server bestimmt die Kurse, der Client zeigt sie nur.
     Kurse laufen zufällig ohne festen Trend, dazu eine Gebühr je Handel. So ist die Börse keine Geldmaschine.
     Ein Wert mit job reagiert auf die Einnahmen der Firmenkasse dieses Jobs.
         exports.matrisv_tablet:MarketMove('RON', -15)      Kurs um -15 % bewegen, zum Beispiel für ein Event ]]
local cfg = Lib.config('Market', { fee = 1.0, maxValue = 250000, assets = {
    { id = 'RON', name = 'RON Oil', kind = 'Aktie', price = 84, vol = 0.012, factor = 'Ölpreis' },
    { id = 'LSC', name = 'Los Santos Customs', kind = 'Aktie', price = 212, vol = 0.009, factor = 'Umsatz der Werkstätten', job = 'mechanic' },
    { id = 'WZL', name = 'Weazel Media', kind = 'Aktie', price = 46, vol = 0.014, factor = 'Nachrichtenlage' },
    { id = 'MAZ', name = 'Maze Bank', kind = 'Aktie', price = 318, vol = 0.006, factor = 'Zinsen' },
    { id = 'PHX', name = 'Pharmacore', kind = 'Aktie', price = 129, vol = 0.011, factor = 'Umsatz des Krankenhauses', job = 'ambulance' },
    { id = 'BIT', name = 'Bitcrawl', kind = 'Coin', price = 2840, vol = 0.026, factor = 'Zufallskurve' },
    { id = 'DGN', name = 'Dogengold', kind = 'Coin', price = 3.4, vol = 0.04, factor = 'Zufallskurve' },
} })
local STEP, TICK, KEEP = 600000, 30, 180 -- Abstand der Kurspunkte in ms, Takt in Sekunden, Zahl der Punkte
local M, ready = {}, false

local function gauss() return (math.random() + math.random() + math.random() + math.random() - 2) * 1.2 end
local function round(v) return math.floor(v * 100 + 0.5) / 100 end
local function bound(a, p) return math.max(a.base * 0.1, 0.01, math.min(a.base * 10, p)) end

Schema.onReady(function()
    for i, d in ipairs(cfg.assets) do
        local a = { id = d.id, name = d.name, kind = d.kind, vol = d.vol, factor = d.factor, job = d.job, base = d.price, order = i }
        local r = MySQL.single.await('SELECT * FROM matrisv_tablet_market WHERE id = ?', { d.id })
        a.price, a.pts = r and r.price or d.price, r and Util.decode(r.points)
        if not a.pts or #a.pts == 0 then
            -- Vorgeschichte für den ersten Start, rückwärts vom heutigen Kurs
            a.pts = {}
            local p = a.price
            for k = KEEP, 1, -1 do a.pts[k] = round(p) p = bound(a, p / (1 + gauss() * a.vol)) end
        end
        a.last = Util.now()
        M[d.id] = a
    end
    ready = true
end)

local function list()
    local out = {}
    for _, a in pairs(M) do out[#out + 1] = a end
    table.sort(out, function(a, b) return a.order < b.order end)
    return out
end

local function holdings(owner)
    local out = {}
    for _, p in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_portfolio WHERE owner = ?', { owner }) or {}) do
        if M[p.asset] then out[p.asset] = { qty = tonumber(p.qty), avg = p.avg_price } end
    end
    return out
end

Router.provide('market', function(owner)
    if not cfg.enabled or not ready then return nil end
    local assets, alarms = {}, {}
    for i, a in ipairs(list()) do assets[i] = { id = a.id, name = a.name, kind = a.kind, vol = a.vol, factor = a.factor, price = a.price, pts = a.pts, last = a.last, step = STEP } end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_alarms WHERE owner = ?', { owner }) or {}) do alarms[#alarms + 1] = { id = tostring(r.id), asset = r.asset, dir = r.dir, price = r.price } end
    local own = holdings(owner)
    return { assets = assets, portfolio = next(own) and own or nil, alarms = alarms, fee = cfg.fee }
end)

local function announce()
    local ticks = {}
    for id, a in pairs(M) do ticks[id] = a.price end
    for source, ses in pairs(Device.sessions) do
        if ses.active and ses.unlocked then TriggerClientEvent('matrisv_tablet:data', source, { ticks = ticks }) end
    end
end

local function alarms()
    for _, r in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_alarms') or {}) do
        local a, x = M[r.asset], Lib.online(r.owner)
        if x and a and (r.dir == 'below' and a.price <= r.price or r.dir == 'above' and a.price >= r.price) then
            MySQL.update.await('DELETE FROM matrisv_tablet_alarms WHERE id = ?', { r.id })
            Lib.notify(x.source, { app = 'stocks', icon = r.dir == 'below' and 'trend-down' or 'trend-up', color = r.dir == 'below' and '#c62832' or '#13803f', title = 'Preisalarm ' .. a.name, text = ('Kurs steht bei %.2f $'):format(a.price), param = { sel = a.id } })
            Lib.pushOwner(r.owner, 'market')
        end
    end
end

local function tick()
    for _, a in pairs(M) do
        -- Schwankung je Kurspunkt, auf den kürzeren Takt umgerechnet
        local move = gauss() * a.vol * math.sqrt(TICK * 1000 / STEP)
        if a.job then
            local income = Business.income[a.job] or 0
            Business.income[a.job] = 0
            a.mean = (a.mean or 0) * 0.98 + income * 0.02
            move = move + math.max(-0.002, math.min(0.004, (income - a.mean) / 500000))
        end
        a.price = round(bound(a, a.price * (1 + move)))
        if Util.now() - a.last >= STEP then
            a.pts[#a.pts + 1] = a.price
            if #a.pts > KEEP then table.remove(a.pts, 1) end
            a.last = Util.now()
            MySQL.query.await('INSERT INTO matrisv_tablet_market (id, price, points) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE price = VALUES(price), points = VALUES(points)', { a.id, a.price, json.encode(a.pts) })
        end
    end
    announce()
    alarms()
end

if cfg.enabled then CreateThread(function() while true do Wait(TICK * 1000) if ready then tick() end end end) end

Router.register('market:trade', { ownerOnly = true }, function(ctx, p)
    local a, qty = M[p.id], tonumber(p.qty)
    if not cfg.enabled or not a then return Util.fail('Dieser Wert wird nicht gehandelt.') end
    if not qty or qty ~= qty or qty < 0.1 or qty > 1000000 then return Util.fail('Diese Menge ist nicht möglich.') end
    qty = math.floor(qty * 10 + 0.5) / 10
    return Lib.once(ctx.owner, function()
        local own = holdings(ctx.owner)[a.id]
        local price, sum = a.price, 0
        if p.side == 'buy' then
            sum = math.max(1, math.ceil(qty * price * (1 + cfg.fee / 100)))
            if ((own and own.qty or 0) + qty) * price > cfg.maxValue then return Util.fail(('Mehr als %d $ je Wert nimmt der Broker nicht an.'):format(cfg.maxValue)) end
            if not Lib.take(ctx.xPlayer, sum, ('Kauf %s'):format(a.name)) then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end
            local total = (own and own.qty or 0) + qty
            local avg = ((own and own.qty * own.avg or 0) + sum) / total
            MySQL.query.await('INSERT INTO matrisv_tablet_portfolio (owner, asset, qty, avg_price) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE qty = VALUES(qty), avg_price = VALUES(avg_price)', { ctx.owner, a.id, total, avg })
        else
            if not own or own.qty < qty - 0.001 then return Util.fail('So viele Anteile besitzt du nicht.') end
            local n = MySQL.update.await('UPDATE matrisv_tablet_portfolio SET qty = qty - ? WHERE owner = ? AND asset = ? AND qty >= ?', { qty, ctx.owner, a.id, qty })
            if n ~= 1 then return Util.fail('So viele Anteile besitzt du nicht.') end
            MySQL.update.await('DELETE FROM matrisv_tablet_portfolio WHERE owner = ? AND asset = ? AND qty <= 0', { ctx.owner, a.id })
            sum = math.floor(qty * price * (1 - cfg.fee / 100))
            if sum > 0 then ctx.xPlayer.addAccountMoney('bank', sum, ('Verkauf %s'):format(a.name)) end
        end
        return { sum = sum, data = Router.collect(ctx, { market = true, profile = true }) }
    end)
end)

Router.register('market:alarm', {}, function(ctx, p)
    local price = tonumber(p.price)
    if not M[p.asset] or not price or price ~= price or price <= 0 or price > 1e9 or (p.dir ~= 'below' and p.dir ~= 'above') then return Util.fail('Dieser Alarm ist nicht möglich.') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_alarms WHERE owner = ?', { ctx.owner }) or 0) >= 10 then return Util.fail('Mehr als zehn Alarme gehen nicht.') end
    local id = MySQL.insert.await('INSERT INTO matrisv_tablet_alarms (owner, asset, dir, price) VALUES (?, ?, ?, ?)', { ctx.owner, p.asset, p.dir, price })
    return { id = tostring(id) }
end)

Router.register('market:alarmOff', {}, function(ctx, p)
    MySQL.update.await('DELETE FROM matrisv_tablet_alarms WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
end)

local function moveAsset(id, percent)
    local a = M[id]
    percent = tonumber(percent)
    if not a or not percent then return false end
    a.price = round(bound(a, a.price * (1 + percent / 100)))
    announce()
    for _, x in pairs(Lib.players()) do
        if MySQL.scalar.await('SELECT 1 FROM matrisv_tablet_portfolio WHERE owner = ? AND asset = ?', { x.identifier, id }) then
            Lib.notify(x.source, { app = 'stocks', icon = percent < 0 and 'trend-down' or 'trend-up', color = percent < 0 and '#c62832' or '#13803f', title = ('%s %s um %d %%'):format(a.name, percent < 0 and 'fällt' or 'steigt', math.floor(math.abs(percent))), text = ('Neuer Kurs %.2f $'):format(a.price), param = { sel = id } })
        end
    end
    return true
end
exports('MarketMove', moveAsset)
Market = { tick = tick, get = function(id) return M[id] end, move = moveAsset }
