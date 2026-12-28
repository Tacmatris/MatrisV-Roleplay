--[[ Umlauf: Straßenrennen, Rangliste und Verträge. Freigeschaltet durch den Code aus der Config.
     Startgelder und Belohnungen kommen immer von Spielern, es entsteht kein neues Geld. ]]
local cfg = Lib.config('Underground', { code = 'NACHTSCHICHT', blocked = { 'police' }, minDrivers = 2, maxStake = 50000, maxPayout = 500000, shares = { 0.6, 0.3, 0.1 }, account = 'money', raceMinutes = 20 })
local races, raceId = {}, 0
local AREAS = { 'races', 'ranks', 'heists', 'racer' }

local function access(owner, x)
    if not cfg.enabled or x and Lib.has(cfg.blocked, Lib.kind(x.getJob().name)) then return false end
    return MySQL.scalar.await('SELECT 1 FROM matrisv_tablet_codes WHERE owner = ? AND app = ?', { owner, 'underground' }) ~= nil
end
local function register(name, fn)
    Router.register(name, { ownerOnly = true }, function(ctx, p)
        if not access(ctx.owner, ctx.xPlayer) then return Util.fail('Kein Zugriff.') end
        return fn(ctx, p)
    end)
end
local function pushAll(keys) Lib.pushAll(keys, function(x) return access(x.identifier, x) end) end

Router.register('store:redeem', { ownerOnly = true }, function(ctx, p)
    if Util.limited(ctx.source, 'code', 5, 60) then return Util.fail('Zu viele Versuche. Warte einen Moment.') end
    if not cfg.enabled or Util.trim(Util.text(p.code, 40)):upper() ~= tostring(cfg.code):upper() then return Util.fail('Dieser Code ist ungültig.') end
    if Lib.has(cfg.blocked, Lib.kind(ctx.xPlayer.getJob().name)) then return Util.fail('Dieser Code ist ungültig.') end
    MySQL.update.await('INSERT IGNORE INTO matrisv_tablet_codes (owner, app) VALUES (?, ?)', { ctx.owner, 'underground' })
    local want = {}
    for _, k in ipairs(AREAS) do want[k] = true end
    return { app = 'underground', data = Router.collect(ctx, want) }
end)

-- Fahrername statt Charaktername
local function racer(owner)
    local r = MySQL.single.await('SELECT * FROM matrisv_tablet_racers WHERE owner = ?', { owner })
    if r then return r end
    MySQL.update.await('INSERT IGNORE INTO matrisv_tablet_racers (owner, alias) VALUES (?, ?)', { owner, 'Fahrer ' .. Lib.token(4):upper() })
    return MySQL.single.await('SELECT * FROM matrisv_tablet_racers WHERE owner = ?', { owner }) or { alias = 'Unbekannt', wins = 0, points = 0 }
end

Router.provide('racer', function(owner, ctx) return access(owner, ctx.xPlayer) and { alias = racer(owner).alias } or nil end)

register('race:alias', function(ctx, p)
    local alias = Lib.line(p.alias, 24)
    if #alias < 3 then return Util.fail('Der Name braucht mindestens drei Zeichen.') end
    racer(ctx.owner)
    MySQL.update.await('UPDATE IGNORE matrisv_tablet_racers SET alias = ? WHERE owner = ?', { alias, ctx.owner })
    if racer(ctx.owner).alias ~= alias then return Util.fail('Diesen Namen fährt schon jemand anderes.') end
    return { data = Router.collect(ctx, { racer = true, ranks = true }) }
end)

Router.provide('ranks', function(owner, ctx)
    if not access(owner, ctx.xPlayer) then return nil end
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_racers WHERE points > 0 ORDER BY points DESC LIMIT 30') or {}) do out[#out + 1] = { r.alias, r.wins, r.points, r.owner == owner } end
    return out
end)

-- Rennen ---------------------------------------------------------------------
local function count(r) local n = 0 for _ in pairs(r.drivers) do n = n + 1 end return n end

Router.provide('races', function(owner, ctx)
    if not access(owner, ctx.xPlayer) then return nil end
    local out = {}
    for _, r in pairs(races) do
        out[#out + 1] = { id = r.id, name = r.name, by = r.by, at = r.at, stake = r.stake, drivers = count(r), max = r.max, laps = r.laps, pts = r.pts, joined = r.drivers[owner] ~= nil, mine = r.owner == owner, running = r.running }
    end
    table.sort(out, function(a, b) return a.at < b.at end)
    return out
end)

local function fee(x, r) return Lib.take(x, r.stake, 'Startgeld ' .. r.name, cfg.account) end
local function refund(r)
    for id in pairs(r.drivers) do Lib.give(id, r.stake, 'Startgeld zurück', cfg.account) end
    r.drivers = {}
end

local function join(ctx, r)
    if r.drivers[ctx.owner] then return true end
    if r.running or count(r) >= r.max then return false, 'Dieses Rennen ist voll oder schon gestartet.' end
    r.drivers[ctx.owner] = { alias = '', cp = 0 } -- Platz belegen, bevor die Datenbank antwortet
    if not fee(ctx.xPlayer, r) then r.drivers[ctx.owner] = nil return false, 'Dir fehlt Bargeld für das Startgeld.' end
    r.drivers[ctx.owner].alias = racer(ctx.owner).alias
    return true
end

register('race:create', function(ctx, p)
    local name, stake, laps, minutes = Lib.line(p.name, 40), Lib.int(p.stake, 0, cfg.maxStake), Lib.int(p.laps, 1, 10), Lib.int(p.minutes, 2, 180)
    if name == '' or not laps or not minutes then return Util.fail('Die Angaben sind unvollständig.') end
    if not stake then return Util.fail(('Das Startgeld liegt zwischen 0 und %d $.'):format(cfg.maxStake)) end
    local pts = {}
    for i, q in ipairs(type(p.pts) == 'table' and p.pts or {}) do
        local x, y = Lib.int(type(q) == 'table' and q[1], -10000, 10000), Lib.int(type(q) == 'table' and q[2], -10000, 10000)
        if not x or not y or i > 40 then return Util.fail('Die Strecke ist ungültig oder hat mehr als 40 Punkte.') end
        pts[i] = { x, y }
    end
    if #pts < 2 then return Util.fail('Eine Strecke braucht mindestens zwei Punkte.') end
    for _, r in pairs(races) do if r.owner == ctx.owner then return Util.fail('Du hast schon ein Rennen offen.') end end
    raceId = raceId + 1
    local r = { id = 'r' .. raceId, owner = ctx.owner, name = name, by = racer(ctx.owner).alias, at = Util.now() + minutes * 60000, stake = stake, laps = laps, max = Lib.int(p.max, 2, 16) or 8, pts = pts, drivers = {} }
    local ok, err = join(ctx, r)
    if not ok then return Util.fail(err) end
    races[r.id] = r
    pushAll('races')
    return { id = r.id }
end)

register('race:join', function(ctx, p)
    local r = races[p.id]
    if not r or r.running then return Util.fail('Dieses Rennen ist schon gestartet oder abgesagt.') end
    if p.on then
        local ok, err = join(ctx, r)
        if not ok then return Util.fail(err) end
    elseif r.drivers[ctx.owner] then
        r.drivers[ctx.owner] = nil
        Lib.give(ctx.owner, r.stake, 'Startgeld zurück', cfg.account)
    end
    pushAll('races')
end)

register('race:cancel', function(ctx, p)
    local r = races[p.id]
    if not r or r.owner ~= ctx.owner or r.running then return Util.fail('Dieses Rennen kannst du nicht absagen.') end
    races[r.id] = nil
    refund(r)
    pushAll('races')
end)

local function far(source, pt)
    local c = GetEntityCoords(GetPlayerPed(source))
    return math.sqrt((c.x - pt[1]) ^ 2 + (c.y - pt[2]) ^ 2)
end

local function finish(r)
    races[r.id] = nil
    local n = r.starters
    for id, d in pairs(r.drivers) do
        local x = Lib.online(id)
        if x and not d.place then TriggerClientEvent('matrisv_tablet:raceStop', x.source) end
    end
    if #r.order == 0 then return refund(r) end
    local pot, paid = r.stake * n, 0
    local places = math.min(#r.order, n >= 3 and #cfg.shares or 1)
    local sum = 0
    for i = 1, places do sum = sum + cfg.shares[i] end
    for i, id in ipairs(r.order) do
        local win = i <= places and math.floor(pot * cfg.shares[i] / sum) or 0
        if i == 1 and places == 1 then win = pot end
        paid = paid + win
        if win > 0 then Lib.give(id, win, 'Rennen ' .. r.name, cfg.account) end
        MySQL.update.await('UPDATE matrisv_tablet_racers SET wins = wins + ?, points = points + ? WHERE owner = ?', { i == 1 and 1 or 0, ({ 25, 15, 10 })[i] or 5, id })
        Lib.notifyOwner(id, { app = 'underground', icon = 'flag-checkered', color = '#7a1f75', title = ('%s: Platz %d'):format(r.name, i), text = win > 0 and ('Du bekommst %d $'):format(win) or 'Im Ziel' })
    end
    pushAll({ 'races', 'ranks' })
end

local function start(r)
    for id in pairs(r.drivers) do
        local x = Lib.online(id)
        local ready = x and far(x.source, r.pts[1]) < 80.0 and GetVehiclePedIsIn(GetPlayerPed(x.source), false) ~= 0
        if not ready then
            r.drivers[id] = nil
            Lib.give(id, r.stake, 'Startgeld zurück', cfg.account)
            Lib.notifyOwner(id, { app = 'underground', icon = 'flag-checkered', color = '#59636e', title = r.name .. ' verpasst', text = 'Du warst nicht mit einem Fahrzeug am Start.' })
        end
    end
    r.starters = count(r)
    if r.starters < cfg.minDrivers then
        for id in pairs(r.drivers) do Lib.notifyOwner(id, { app = 'underground', icon = 'flag-checkered', color = '#59636e', title = r.name .. ' fällt aus', text = 'Zu wenige Fahrer am Start. Das Startgeld ist zurück.' }) end
        races[r.id] = nil
        refund(r)
        return pushAll('races')
    end
    r.running, r.order, r.began, r.total = true, {}, Util.now(), #r.pts * r.laps - 1
    for id in pairs(r.drivers) do
        local x = Lib.online(id)
        TriggerClientEvent('matrisv_tablet:race', x.source, { id = r.id, name = r.name, pts = r.pts, laps = r.laps, total = r.total })
    end
    pushAll('races')
end

local function check()
    for _, r in pairs(races) do
        if not r.running and Util.now() >= r.at then start(r)
        elseif r.running then
            local left = false
            for id, d in pairs(r.drivers) do if not d.place and Lib.online(id) then left = true end end
            if not left or Util.now() - r.began > cfg.raceMinutes * 60000 then finish(r) end
        end
    end
end
CreateThread(function() while true do Wait(1000) check() end end)

-- Der Client meldet jeden Kontrollpunkt, der Server prüft Reihenfolge, Ort und Mindestzeit
RegisterNetEvent('matrisv_tablet:raceCheck', function(id, n)
    local src = source
    local x, r = ESX.GetPlayerFromId(src), races[id]
    local d = x and r and r.running and r.drivers[x.identifier]
    if not d or d.place or n ~= d.cp + 1 then return end
    local pt = r.pts[n % #r.pts + 1]
    if far(src, pt) > 60.0 then return end
    d.cp = n
    if n < r.total then return end
    local length = 0
    for i = 1, r.total do local a, b = r.pts[(i - 1) % #r.pts + 1], r.pts[i % #r.pts + 1] length = length + math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
    if (Util.now() - r.began) / 1000 < length / 140 then r.drivers[x.identifier] = nil return end -- schneller als 500 km/h
    r.order[#r.order + 1] = x.identifier
    d.place = #r.order
    TriggerClientEvent('matrisv_tablet:raceStop', src, d.place, r.starters)
end)

RegisterNetEvent('matrisv_tablet:raceQuit', function(id)
    local x, r = ESX.GetPlayerFromId(source), races[id]
    if x and r and r.running and r.drivers[x.identifier] and not r.drivers[x.identifier].place then r.drivers[x.identifier] = nil end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then for _, r in pairs(races) do refund(r) end end
end)

-- Verträge: Ein Spieler hinterlegt die Belohnung, ein anderer nimmt an, der Auftraggeber zahlt aus -----------
local WAIT = 24 * 3600000
Router.provide('heists', function(owner, ctx)
    if not access(owner, ctx.xPlayer) then return nil end
    local out = {}
    for _, h in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_contracts WHERE taker IS NULL OR taker = ? OR owner = ? ORDER BY id DESC LIMIT 60', { owner, owner }) or {}) do
        out[#out + 1] = { id = tostring(h.id), title = h.title, text = h.body, payout = h.payout, risk = h.risk, crew = h.crew, by = racer(h.owner).alias, taken = h.taker == owner, mine = h.owner == owner, busy = h.taker ~= nil, open = h.owner == owner or h.taker == owner or nil }
    end
    return out
end)

register('heist:create', function(ctx, p)
    local title, body, payout = Lib.line(p.title, 60), Util.trim(Util.text(p.text, 600)), Lib.int(p.payout, 100, cfg.maxPayout)
    if title == '' or body == '' then return Util.fail('Titel und Auftrag dürfen nicht leer sein.') end
    if not payout then return Util.fail(('Die Belohnung liegt zwischen 100 und %d $.'):format(cfg.maxPayout)) end
    return Lib.once(ctx.owner, function()
        if (MySQL.scalar.await('SELECT COUNT(*) FROM matrisv_tablet_contracts WHERE owner = ?', { ctx.owner }) or 0) >= 3 then return Util.fail('Mehr als drei Verträge gleichzeitig gehen nicht.') end
        if not Lib.take(ctx.xPlayer, payout, 'Vertrag', cfg.account) then return Util.fail('Dir fehlt Bargeld für die Belohnung.') end
        MySQL.insert.await('INSERT INTO matrisv_tablet_contracts (owner, title, body, payout, risk, crew, date) VALUES (?, ?, ?, ?, ?, ?, ?)', { ctx.owner, title, body, payout, p.risk == 'hoch' and 'hoch' or 'mittel', Lib.line(p.crew, 20), Util.now() })
        pushAll('heists')
    end)
end)

register('heist:take', function(ctx, p)
    if MySQL.update.await('UPDATE matrisv_tablet_contracts SET taker = ?, taken = ? WHERE id = ? AND taker IS NULL AND owner <> ?', { ctx.owner, Util.now(), Lib.id(p) or 0, ctx.owner }) ~= 1 then return Util.fail('Dieser Vertrag ist schon vergeben.') end
    local h = MySQL.single.await('SELECT owner, title FROM matrisv_tablet_contracts WHERE id = ?', { Lib.id(p) })
    Lib.notifyOwner(h.owner, { app = 'underground', icon = 'handshake', color = '#7a1f75', title = 'Vertrag angenommen', text = h.title, param = { tab = 'jobs' } })
    pushAll('heists')
end)

-- Auszahlen beendet den Vertrag. Zurückziehen geht, solange niemand angenommen hat, danach erst nach 24 Stunden.
register('heist:close', function(ctx, p)
    return Lib.once(ctx.owner, function()
        local h = MySQL.single.await('SELECT * FROM matrisv_tablet_contracts WHERE id = ? AND owner = ?', { Lib.id(p) or 0, ctx.owner })
        if not h then return Util.fail('Diesen Vertrag gibt es nicht mehr.') end
        if p.pay and not h.taker then return Util.fail('Noch hat niemand angenommen.') end
        if not p.pay and h.taker and Util.now() - h.taken < WAIT then return Util.fail('Der Vertrag läuft. Zurückziehen geht erst 24 Stunden nach der Annahme.') end
        if MySQL.update.await('DELETE FROM matrisv_tablet_contracts WHERE id = ?', { h.id }) ~= 1 then return Util.fail('Diesen Vertrag gibt es nicht mehr.') end
        Lib.give(p.pay and h.taker or h.owner, h.payout, 'Vertrag', cfg.account)
        if h.taker then Lib.notifyOwner(h.taker, { app = 'underground', icon = 'handshake', color = p.pay and '#13803f' or '#59636e', title = p.pay and ('%d $ erhalten'):format(h.payout) or 'Vertrag zurückgezogen', text = h.title }) end
        pushAll('heists')
    end)
end)
Underground = { check = check, races = races }
