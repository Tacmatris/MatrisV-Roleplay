--[[ Einsätze für Polizei, Rettungsdienst und Werkstatt, dazu Notruf und Pannenhilfe der Spieler.
     Andere Scripts melden Einsätze so:
         exports.matrisv_tablet:Dispatch({ job = 'police', code = '10-31', title = 'Überfall', x = 1.0, y = 2.0, prio = 1, place = 'Strawberry' })
     job ist police, ambulance oder mechanic (oder ein Jobname, der in Config.Base.kinds steht). ]]
local cfg = Lib.config('Dispatch', { keepMinutes = 45, max = 40, callCooldown = 60 })
Dispatch = { list = {}, help = {} } -- help: laufende Pannenhilfe je Charakter
local number = 100

local COLORS, NAMES = { 'c62832', 'a9730f', '2867a8' }, { police = 'Polizei', ambulance = 'Rettungsdienst', mechanic = 'Werkstatt' }
local function find(id)
    for i, d in ipairs(Dispatch.list) do if d.id == id then return d, i end end
end

local function kindOf(source_or_x)
    return Lib.kind(source_or_x.getJob().name)
end
local function pushKind(kind) Lib.pushAll('dispatch', function(x) return kindOf(x) == kind end) end

local function clean()
    local old = Util.now() - cfg.keepMinutes * 60000
    for i = #Dispatch.list, 1, -1 do
        local d = Dispatch.list[i]
        if d.date < old and next(d.units) == nil or i > cfg.max then table.remove(Dispatch.list, i) end
    end
end

function Dispatch.add(d)
    local kind = Lib.kind(d.job) or d.job
    if not NAMES[kind] then return false end
    number = number + 1
    local e = {
        id = 'DP-' .. number, job = kind, prio = Lib.int(d.prio, 1, 3) or 2, code = Lib.line(tostring(d.code or 'Einsatz'), 12), title = Lib.line(tostring(d.title or 'Einsatz'), 80),
        text = Util.text(d.text, 400), place = Lib.line(d.place, 60), x = math.floor(d.x or 0), y = math.floor(d.y or 0), date = Util.now(), units = {}, customer = d.customer,
    }
    table.insert(Dispatch.list, 1, e)
    clean()
    Lib.eachKind(kind, function(x)
        if not Lib.onDuty(x.getJob()) then return end
        Lib.notify(x.source, {
            app = 'mdt', icon = 'siren', color = '#' .. COLORS[e.prio], title = e.title, text = ('%s%s'):format(e.code, e.place ~= '' and ', ' .. e.place or ''), critical = e.prio == 1,
            param = { tab = 'dispatch', sel = e.id }, actions = { { label = 'Ansehen', app = 'mdt', param = { tab = 'dispatch', sel = e.id } }, { label = 'Route setzen', waypoint = { e.x, e.y, e.title }, pri = true } },
        })
    end)
    pushKind(kind)
    return e.id
end

Router.provide('dispatch', function(_, ctx)
    local job = Lib.worker(ctx)
    local kind = job and Lib.kind(job.name)
    if not NAMES[kind] then return nil end
    clean()
    local out = {}
    for _, d in ipairs(Dispatch.list) do
        if d.job == kind then
            local units = {}
            for _, name in pairs(d.units) do units[#units + 1] = name end
            table.sort(units)
            out[#out + 1] = { id = d.id, job = d.job, prio = d.prio, code = d.code, title = d.title, text = d.text, place = d.place, x = d.x, y = d.y, date = d.date, units = units, mine = d.units[ctx.owner] ~= nil }
        end
    end
    return out
end)

local function mine(ctx, id)
    local job = Lib.worker(ctx)
    local d, i = find(id)
    if not d then return nil, 'Dieser Einsatz ist schon beendet.' end
    if not job or Lib.kind(job.name) ~= d.job then return nil, 'Dieser Einsatz gehört nicht zu deiner Einheit.' end
    return d, i
end

-- Pannenhilfe: Kunde sieht, wer kommt -----------------------------------------
local TYPES = { tow = { 'mechanic', 'Panne', 'Abschleppen angefragt', 3 }, mechanic = { 'mechanic', 'Panne', 'Mechaniker angefragt', 3 }, medic = { 'ambulance', '10-52', 'Medizinische Hilfe angefragt', 1 }, police = { 'police', '110', 'Notruf', 1 } }

-- Standorte der Helfer nur grob, auf 50 Meter gerundet
local function coarse(n) return math.floor(n / 50 + 0.5) * 50 end

Router.provide('rescue', function(owner)
    local units = {}
    for _, x in pairs(Lib.players()) do
        local job = x.getJob()
        local kind = Lib.kind(job.name)
        if (kind == 'ambulance' or kind == 'mechanic') and Lib.onDuty(job) and x.identifier ~= owner then
            local px, py = Lib.pos(x.source)
            units[#units + 1] = { id = Persons.token(x.identifier), type = kind == 'ambulance' and 'medic' or 'mechanic', name = Lib.name(x.identifier), firm = job.label, x = coarse(px), y = coarse(py) }
        end
    end
    local h, job = Dispatch.help[owner], nil
    if h then job = { id = h.id, type = h.type, unit = h.unit, done = h.done or nil } end
    return { units = units, job = job }
end)

local function call(ctx, kind, code, title, prio, p, customer)
    local x, y = Lib.pos(ctx.source)
    local text = Util.trim(Util.text(p.text, 400))
    local caller = p.anonymous and 'Anonym' or ('%s, %s'):format(Lib.name(ctx.xPlayer.identifier), MySQL.scalar.await('SELECT phone_number FROM users WHERE identifier = ?', { ctx.xPlayer.identifier }) or 'ohne Nummer')
    return Dispatch.add({ job = kind, code = code, title = title, prio = prio, x = x, y = y, place = Lib.line(p.place, 60), text = (text ~= '' and text .. '\n' or '') .. 'Gemeldet von: ' .. caller, customer = customer })
end

local function cooled(ctx) return Util.limited(ctx.source, 'call', 2, cfg.callCooldown) end
local function anyone(kind)
    for _, x in pairs(Lib.players()) do if kindOf(x) == kind and Lib.onDuty(x.getJob()) then return true end end
    return false
end

Router.register('rescue:request', { ownerOnly = true }, function(ctx, p)
    local t = TYPES[p.type]
    if not t then return Util.fail('Wähle aus, wer kommen soll.') end
    if Dispatch.help[ctx.owner] and not Dispatch.help[ctx.owner].done then return Util.fail('Es ist schon Hilfe angefragt.') end
    if not anyone(t[1]) then return Util.fail(('%s: gerade niemand im Dienst.'):format(NAMES[t[1]])) end
    if cooled(ctx) then return Util.fail('Du hast gerade erst angerufen. Warte einen Moment.') end
    -- schon vor dem Anlegen eintragen, damit eine schnelle Annahme den Kunden findet
    Dispatch.help[ctx.owner] = { type = p.type }
    Dispatch.help[ctx.owner].id = call(ctx, t[1], t[2], t[3], t[4], p, ctx.owner)
    return { data = Router.collect(ctx, { rescue = true }) }
end)

Router.register('rescue:end', { ownerOnly = true }, function(ctx)
    local h = Dispatch.help[ctx.owner]
    Dispatch.help[ctx.owner] = nil
    local d, i = find(h and h.id)
    if d then
        table.remove(Dispatch.list, i)
        for owner in pairs(d.units) do Lib.notifyOwner(owner, { app = 'mdt', icon = 'siren', color = '#59636e', title = h.done and 'Auftrag abgeschlossen' or 'Auftrag abgesagt', text = d.title }) end
        pushKind(d.job)
    end
    return { data = Router.collect(ctx, { rescue = true }) }
end)

-- Notruf an Polizei oder Rettungsdienst, auch anonym
Router.register('dispatch:call', {}, function(ctx, p)
    if p.job ~= 'police' and p.job ~= 'ambulance' then return Util.fail('Wähle Polizei oder Rettungsdienst.') end
    if Util.trim(Util.text(p.text, 400)) == '' then return Util.fail('Beschreib kurz, was passiert ist.') end
    if cooled(ctx) then return Util.fail('Du hast gerade erst angerufen. Warte einen Moment.') end
    call(ctx, p.job, p.job == 'police' and '110' or '112', 'Notruf', 1, p)
end)

local function assign(d, owner, on)
    d.units[owner] = on and Lib.name(owner) or nil
    local h = d.customer and Dispatch.help[d.customer]
    if h and on and not h.unit then
        local x = Lib.online(owner)
        h.helper = owner
        h.unit = { name = Lib.name(owner), firm = x.getJob().label, type = h.type, x = 0, y = 0 }
        h.unit.x, h.unit.y = Lib.pos(x.source)
        Lib.notifyOwner(d.customer, { app = 'rescue', icon = 'truck', color = '#13803f', title = ('%s hat angenommen'):format(h.unit.name), text = h.unit.firm })
        Lib.pushOwner(d.customer, 'rescue')
    elseif h and not on and h.helper == owner then
        h.unit, h.helper = nil, nil
        Lib.pushOwner(d.customer, 'rescue')
    end
end

Router.register('mdt:take', { ownerOnly = true }, function(ctx, p)
    local d, err = mine(ctx, p.id)
    if not d then return Util.fail(err) end
    assign(d, ctx.owner, true)
    pushKind(d.job)
end)

Router.register('mdt:leave', { ownerOnly = true }, function(ctx, p)
    local d, err = mine(ctx, p.id)
    if not d then return Util.fail(err) end
    assign(d, ctx.owner, false)
    pushKind(d.job)
end)

Router.register('mdt:finish', { ownerOnly = true }, function(ctx, p)
    local d, i = mine(ctx, p.id)
    if not d then return Util.fail(i) end
    if not d.units[ctx.owner] and not Lib.isBoss(ctx.xPlayer.getJob()) then return Util.fail('Nimm den Einsatz zuerst an.') end
    table.remove(Dispatch.list, i)
    if d.customer and Dispatch.help[d.customer] then
        Dispatch.help[d.customer].done = true
        Lib.pushOwner(d.customer, 'rescue')
    end
    pushKind(d.job)
end)

-- Anfahrt live verfolgen, solange ein Auftrag läuft
CreateThread(function()
    while true do
        Wait(3000)
        for customer, h in pairs(Dispatch.help) do
            local c, u = Lib.online(customer), h.helper and Lib.online(h.helper)
            if not c then Dispatch.help[customer] = nil
            elseif h.unit and not h.done then
                if not u then h.unit, h.helper = nil, nil
                else
                    h.unit.x, h.unit.y = Lib.pos(u.source)
                    if Lib.gap(c.source, u.source) < 25.0 then
                        h.done = true
                        Lib.notify(c.source, { app = 'rescue', icon = 'check-circle', color = '#13803f', title = ('%s ist da'):format(h.unit.name), text = h.unit.firm })
                    end
                end
                Lib.pushOwner(customer, 'rescue')
            end
        end
    end
end)

-- Hilferuf bewusstloser Spieler aus esx_ambulancejob
RegisterNetEvent('esx_ambulancejob:onPlayerDistress', function()
    local src = source
    if Util.limited(src, 'distress', 1, 60) or not ESX.GetPlayerFromId(src) then return end
    local x, y = Lib.pos(src)
    Dispatch.add({ job = 'ambulance', code = '10-52', title = 'Bewusstlose Person', prio = 1, x = x, y = y })
end)

exports('Dispatch', Dispatch.add)
