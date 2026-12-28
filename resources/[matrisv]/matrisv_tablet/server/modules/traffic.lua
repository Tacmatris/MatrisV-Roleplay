-- Verkehr: Blitzer mit Bußgeld, Maut (ab Werk aus), Staus und Sperrungen, Kennzeichen-Scans für die Polizei
local cfg = Lib.config('Traffic', { society = 'police', tolerance = 5, exempt = { 'police', 'ambulance' }, cooldown = 45, alertHits = true,
    fines = { { 10, 60 }, { 20, 120 }, { 30, 260 }, { 40, 480 }, { 60, 900 }, { 999, 1800 } },
    cameras = {
        { name = 'Grove Street', x = -524.3, y = -1776.4, z = 21.3, limit = 80 },
        { name = 'Route 68, Harmony', x = 1258.2, y = 789.4, z = 103.2, limit = 100 },
        { name = 'Mirror Park Boulevard', x = 981.0, y = 407.4, z = 92.2, limit = 100 },
        { name = 'Grapeseed Main Street', x = 2506.1, y = 4145.2, z = 38.1, limit = 100 },
        { name = 'Olympic Freeway', x = 1584.9, y = -993.5, z = 59.4, limit = 140 },
        { name = 'Palomino Freeway', x = 2442.2, y = -134.6, z = 88.8, limit = 140 },
        { name = 'Senora Freeway', x = 2871.8, y = 3540.6, z = 53.1, limit = 140 },
    } })
local toll = Lib.config('Tolls', { enabled = false, society = false, gates = {} })
Fines = {}
local anpr, reports, last, reportId = {}, {}, {}, 0

Router.provide('traffic', function(owner, ctx)
    local fines, tolls, jams = {}, {}, {}
    for _, f in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_fines WHERE owner = ? ORDER BY id DESC LIMIT 40', { owner }) or {}) do
        fines[#fines + 1] = { id = tostring(f.id), plate = f.plate, speed = f.speed, limit = f.allowed, place = f.place, amount = f.amount, date = f.date, paid = f.state == 'paid', dropped = f.state == 'dropped', objected = f.objection ~= nil, scene = 'street', t = f.id * 7 % 60 }
    end
    if toll.enabled then
        for _, t in ipairs(MySQL.query.await('SELECT road, amount, date FROM matrisv_tablet_tolls WHERE owner = ? AND date > ? ORDER BY id DESC LIMIT 60', { owner, Util.now() - 7 * 86400000 }) or {}) do tolls[#tolls + 1] = t end
    end
    for i = #reports, 1, -1 do if reports[i].till < Util.now() then table.remove(reports, i) end end
    local job = Lib.worker(ctx)
    local cop = job and Lib.kind(job.name) == 'police'
    for _, r in ipairs(reports) do jams[#jams + 1] = { id = r.id, road = r.road, state = r.state, x = r.x, y = r.y, r = r.r, by = r.by, date = r.date, mine = cop or r.owner == owner } end
    return { fines = fines, tolls = tolls, jams = jams, toll = toll.enabled, anpr = cop and anpr or nil, police = cop or nil }
end)

-- Blitzer und Scanner --------------------------------------------------------
local function fineFor(over)
    for _, f in ipairs(cfg.fines) do if over <= f[1] then return f[2] end end
    return cfg.fines[#cfg.fines][2]
end

local function scan(plate, model, place)
    local bare, hit = plate:gsub('%s', ''):upper(), 'ok'
    for _, w in ipairs(MDT.wanted()) do
        if w.name:gsub('%s', ''):upper():find(bare, 1, true) then
            hit = 'gesucht'
            MySQL.update.await('UPDATE matrisv_tablet_wanted SET seen = ? WHERE id = ?', { Util.text(place .. ', ' .. os.date('%d.%m. %H:%M'), 120), tonumber(w.id) })
        end
    end
    if hit == 'ok' and not MySQL.scalar.await("SELECT 1 FROM owned_vehicles WHERE REPLACE(plate, ' ', '') = ?", { bare }) then hit = 'nicht registriert' end
    table.insert(anpr, 1, { plate = plate, model = model, place = place, hit = hit, date = Util.now() })
    anpr[61] = nil
    if hit == 'gesucht' and cfg.alertHits then
        Lib.eachKind('police', function(x) Lib.notify(x.source, { app = 'traffic', icon = 'warning', color = '#c62832', title = 'Kennzeichen-Treffer: ' .. plate, text = place, critical = true, param = { tab = 'anpr' } }) end)
    end
    Lib.pushAll('traffic', function(x) return Lib.kind(x.getJob().name) == 'police' end)
end

-- Der Client meldet jede Durchfahrt mit seinem Tempo. Ort, Fahrersitz und Kennzeichen prüft der Server selbst.
RegisterNetEvent('matrisv_tablet:camera', function(index, speed, model)
    local src = source
    local cam, x = cfg.cameras[Lib.int(index, 1, 500) or 0], ESX.GetPlayerFromId(src)
    speed = Lib.int(speed, 0, 700)
    if not cfg.enabled or not cam or not x or not speed then return end
    local key, now = src .. ':' .. index, os.time()
    if last[key] and now - last[key] < cfg.cooldown then return end
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped or #(GetEntityCoords(veh) - vector3(cam.x, cam.y, cam.z)) > 150.0 then return end
    last[key] = now
    local plate = Util.trim(GetVehicleNumberPlateText(veh))
    scan(plate, Lib.line(model, 40), cam.name)

    local over = speed - cam.limit - cfg.tolerance
    if over <= 0 or Lib.has(cfg.exempt, Lib.kind(x.getJob().name)) then return end
    local owner = MySQL.scalar.await('SELECT owner FROM owned_vehicles WHERE TRIM(plate) = ?', { plate }) or x.identifier
    local amount = fineFor(over)
    MySQL.insert.await('INSERT INTO matrisv_tablet_fines (owner, plate, speed, allowed, place, amount, date) VALUES (?, ?, ?, ?, ?, ?, ?)', { owner, plate, speed, cam.limit, cam.name, amount, Util.now() })
    TriggerClientEvent('matrisv_tablet:flash', src)
    Lib.pushOwner(owner, 'traffic')
    Lib.notifyOwner(owner, { app = 'traffic', icon = 'camera', color = '#c62832', title = ('Geblitzt: %d statt %d km/h'):format(speed, cam.limit), text = ('%s, %d $'):format(cam.name, amount), param = { tab = 'fines' } })
end)

-- Der Client kennt nur die Orte, Preise und Kasse bleiben auf dem Server
RegisterNetEvent('matrisv_tablet:hello', function()
    TriggerClientEvent('matrisv_tablet:street', source, cfg.enabled and cfg.cameras or {}, toll.enabled and toll.gates or {})
end)

RegisterNetEvent('matrisv_tablet:toll', function(index)
    local src = source
    local gate, x = toll.gates[Lib.int(index, 1, 200) or 0], ESX.GetPlayerFromId(src)
    if not toll.enabled or not gate or not x or Lib.has(cfg.exempt, Lib.kind(x.getJob().name)) then return end
    local key, now = src .. ':t' .. index, os.time()
    if last[key] and now - last[key] < 60 or #(GetEntityCoords(GetPlayerPed(src)) - vector3(gate.x, gate.y, gate.z)) > 150.0 then return end
    last[key] = now
    if not Lib.take(x, gate.price, 'Maut ' .. gate.name) then return end
    MySQL.insert.await('INSERT INTO matrisv_tablet_tolls (owner, road, amount, date) VALUES (?, ?, ?, ?)', { x.identifier, gate.name, gate.price, Util.now() })
    local s = toll.society and Lib.society(toll.society)
    if s then s.addMoney(gate.price) end
    Lib.pushOwner(x.identifier, 'traffic')
end)

AddEventHandler('playerDropped', function()
    for k in pairs(last) do if k:match('^' .. source .. ':') then last[k] = nil end end
end)

-- Bußgelder ------------------------------------------------------------------
Router.register('fines:pay', { ownerOnly = true }, function(ctx, p)
    return Lib.once(ctx.owner, function()
        local f = MySQL.single.await("SELECT * FROM matrisv_tablet_fines WHERE id = ? AND owner = ? AND state = 'open'", { Lib.id(p) or 0, ctx.owner })
        if not f then return Util.fail('Dieses Bußgeld ist nicht mehr offen.') end
        if ctx.xPlayer.getAccount('bank').money < f.amount then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end
        if MySQL.update.await("UPDATE matrisv_tablet_fines SET state = 'paid' WHERE id = ? AND state = 'open'", { f.id }) ~= 1 then return Util.fail('Dieses Bußgeld ist nicht mehr offen.') end
        Lib.take(ctx.xPlayer, f.amount, 'Blitzer ' .. f.place)
        local s = cfg.society and Lib.society(cfg.society)
        if s then s.addMoney(f.amount) end
        return { bank = ctx.xPlayer.getAccount('bank').money }
    end)
end)

Router.register('fines:object', { ownerOnly = true }, function(ctx, p)
    local text = Util.trim(Util.text(p.text, 500))
    if text == '' then return Util.fail('Die Begründung fehlt.') end
    if MySQL.update.await("UPDATE matrisv_tablet_fines SET objection = ? WHERE id = ? AND owner = ? AND state = 'open' AND objection IS NULL", { text, Lib.id(p) or 0, ctx.owner }) ~= 1 then return Util.fail('Gegen dieses Bußgeld ist kein Einspruch mehr möglich.') end
    Lib.pushAll('mdt', function(x) return Lib.kind(x.getJob().name) == 'police' end)
end)

function Fines.objections()
    local out = {}
    for _, f in ipairs(MySQL.query.await("SELECT * FROM matrisv_tablet_fines WHERE state = 'open' AND objection IS NOT NULL AND objection NOT LIKE '#%' ORDER BY id LIMIT 30") or {}) do
        out[#out + 1] = { id = tostring(f.id), who = Lib.name(f.owner), plate = f.plate, text = f.objection, place = f.place, speed = f.speed, limit = f.allowed, amount = f.amount, date = f.date }
    end
    return out
end

-- Einspruch entscheiden: # vor dem Text heißt erledigt
Router.register('mdt:objection', { ownerOnly = true }, function(ctx, p)
    local job = Lib.worker(ctx)
    if not job or Lib.kind(job.name) ~= 'police' then return Util.fail('Dafür hast du keine Berechtigung.') end
    local f = MySQL.single.await("SELECT * FROM matrisv_tablet_fines WHERE id = ? AND state = 'open' AND objection IS NOT NULL", { Lib.id(p) or 0 })
    if not f or f.objection:sub(1, 1) == '#' then return Util.fail('Dieser Einspruch ist schon entschieden.') end
    if f.owner == ctx.owner then return Util.fail('Über deinen eigenen Einspruch entscheidet jemand anderes.') end
    MySQL.update.await("UPDATE matrisv_tablet_fines SET state = ?, objection = CONCAT('#', LEFT(objection, 499)) WHERE id = ?", { p.yes and 'dropped' or 'open', f.id })
    Mail.deliver(f.owner, { from = job.label, addr = job.name .. '@' .. Config.Mail.domain, subject = 'Dein Einspruch gegen das Bußgeld',
        body = p.yes and ('Guten Tag,\n\ndein Einspruch hat Erfolg. Das Bußgeld über %d $ (%s) ist erlassen.\n\n%s'):format(f.amount, f.place, job.label) or ('Guten Tag,\n\ndein Einspruch wurde abgelehnt. Das Bußgeld über %d $ (%s) bleibt offen.\n\n%s'):format(f.amount, f.place, job.label) })
    Lib.pushOwner(f.owner, 'traffic')
    return { data = Router.collect(ctx, { mdt = true }) }
end)

-- Staus meldet jeder, Sperrungen nur die Polizei ------------------------------
Router.register('traffic:report', { ownerOnly = true }, function(ctx, p)
    local job = Lib.worker(ctx)
    local cop = Lib.kind(job.name) == 'police'
    local state = p.state == 'Gesperrt' and cop and 'Gesperrt' or p.state == 'Unfall' and 'Unfall' or 'Stau'
    local road = Lib.line(p.road, 60)
    if road == '' then return Util.fail('Der Ort fehlt.') end
    if not cop and Util.limited(ctx.source, 'jam', 2, 300) then return Util.fail('Du hast gerade erst etwas gemeldet. Warte ein paar Minuten.') end
    local x, y = Lib.pos(ctx.source)
    reportId = reportId + 1
    table.insert(reports, 1, { id = tostring(reportId), road = road, state = state, x = x, y = y, r = state == 'Gesperrt' and (Lib.int(p.radius, 50, 600) or 150) or nil, by = cop and job.label or 'Verkehrsteilnehmer', owner = ctx.owner, date = Util.now(), till = Util.now() + (cop and 180 or 25) * 60000 })
    reports[31] = nil
    if state == 'Gesperrt' then
        for _, xp in pairs(Lib.players()) do if xp.source ~= ctx.source then Lib.notify(xp.source, { app = 'traffic', icon = 'x-circle', color = '#c62832', title = 'Sperrzone: ' .. road, text = job.label, param = { tab = 'live' } }) end end
    end
    Lib.pushAll('traffic')
end)

Router.register('traffic:clear', { ownerOnly = true }, function(ctx, p)
    local cop = Lib.kind(ctx.xPlayer.getJob().name) == 'police'
    for i, r in ipairs(reports) do if r.id == p.id and (cop or r.owner == ctx.owner) then table.remove(reports, i) Lib.pushAll('traffic') return end end
    return Util.fail('Diese Meldung gibt es nicht mehr.')
end)
