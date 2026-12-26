-- Gemeinsame Helfer der Module: Vorgaben, Namen, Jobs, Geld, Mitteilungen
Lib = {}

-- Vorgaben eines Moduls, damit eine ältere config.lua weiter funktioniert. Config.X = false schaltet ab.
function Lib.config(name, defaults)
    local own = Config[name]
    if defaults.enabled == nil then defaults.enabled = true end
    if own == false then defaults.enabled = false end
    for k, v in pairs(type(own) == 'table' and own or {}) do defaults[k] = v end
    Config[name] = defaults
    return defaults
end

local base = Lib.config('Base', { admins = { 'admin', 'superadmin' }, bossGrades = { 'boss' }, kinds = {
    police = 'police', sheriff = 'police', lspd = 'police', bcso = 'police', sahp = 'police', fib = 'police',
    ambulance = 'ambulance', ems = 'ambulance', fire = 'ambulance',
    mechanic = 'mechanic', bennys = 'mechanic', lscustoms = 'mechanic', tuner = 'mechanic', tow = 'mechanic',
    reporter = 'reporter', weazelnews = 'reporter', weazel = 'reporter', news = 'reporter',
} })

function Lib.has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

function Lib.yes(v) return v == true or v == 1 end

-- Ganze Zahl im erlaubten Bereich, sonst nil
function Lib.int(v, min, max)
    v = tonumber(v)
    if not v or v ~= v or v < min or v > max then return nil end
    return math.floor(v)
end

function Lib.line(v, max) return Util.trim((Util.text(v, max):gsub('%s+', ' '))) end
function Lib.id(p) return Lib.int(p.id, 1, 4294967295) end

function Lib.token(n)
    local hex, s = '0123456789abcdef', {}
    for i = 1, n or 24 do local k = math.random(1, 16) s[i] = hex:sub(k, k) end
    return table.concat(s)
end

-- Personen -------------------------------------------------------------------
local names = {}
function Lib.name(identifier)
    if names[identifier] then return names[identifier] end
    local u = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { identifier })
    local n = u and Util.trim(('%s %s'):format(u.firstname or '', u.lastname or '')) or ''
    if n == '' then return 'Unbekannt' end
    names[identifier] = n
    return n
end
AddEventHandler('esx:playerLoaded', function(_, xPlayer) if xPlayer then names[xPlayer.identifier] = nil end end)

function Lib.online(identifier) return ESX.GetPlayerFromIdentifier(identifier) end
function Lib.isAdmin(x) return Lib.has(base.admins, x.getGroup()) end
function Lib.players() return ESX.GetExtendedPlayers() end

-- Abstand zweier Spieler in Metern
function Lib.gap(a, b)
    local pa, pb = GetPlayerPed(a), GetPlayerPed(b)
    if not pa or not pb or pa == 0 or pb == 0 then return math.huge end
    return #(GetEntityCoords(pa) - GetEntityCoords(pb))
end

function Lib.pos(source)
    local c = GetEntityCoords(GetPlayerPed(source))
    return math.floor(c.x + 0.5), math.floor(c.y + 0.5), c
end

-- Eine Person in der Nähe, die ein Spieler in der Oberfläche ausgewählt hat
function Lib.nearby(ctx, target, max)
    target = Lib.int(target, 1, 65535)
    local x = target and target ~= ctx.source and ESX.GetPlayerFromId(target)
    if not x then return nil, 'Diese Person ist nicht mehr da.' end
    if Lib.gap(ctx.source, target) > (max or Config.IdDistance) + 1.0 then return nil, 'Diese Person ist zu weit weg.' end
    return x
end

-- Jobs -----------------------------------------------------------------------
function Lib.kind(job) return base.kinds[job] end
function Lib.isBoss(job) return Lib.has(base.bossGrades, job.grade_name) end
-- ESX ab 1.11 kennt den Dienststatus. Ohne ihn gilt jeder, der online ist, als im Dienst.
function Lib.onDuty(job) return job.onDuty ~= false end

function Lib.society(job)
    local account
    TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, function(a) account = a end)
    return account
end

-- Der Besitzer hält sein Tablet selbst: nur dann gibt es Daten des Jobs
function Lib.worker(ctx) return ctx.owner == ctx.xPlayer.identifier and ctx.xPlayer.getJob() or nil end

-- Geld -----------------------------------------------------------------------
local busy = {}
-- Führt fn für einen Charakter nur einmal gleichzeitig aus, Doppelklicks bewegen kein Geld doppelt
function Lib.once(owner, fn, ...)
    if busy[owner] then return Util.fail('Es läuft noch ein Vorgang. Warte einen Moment.') end
    busy[owner] = true
    local r = table.pack(pcall(fn, ...))
    busy[owner] = nil
    if not r[1] then error(r[2], 0) end
    return table.unpack(r, 2, r.n)
end

function Lib.take(x, amount, reason, account)
    account = account or 'bank'
    local a = x.getAccount(account)
    if not a or amount < 0 or a.money < amount then return false end
    if amount > 0 then x.removeAccountMoney(account, amount, reason) end
    return true
end

-- Gutschrift, auch wenn der Charakter offline ist
function Lib.give(identifier, amount, reason, account)
    account = account or 'bank'
    if amount <= 0 then return true end
    local x = Lib.online(identifier)
    if x then x.addAccountMoney(account, amount, reason) return true end
    local path = '$.' .. account
    local n = MySQL.update.await('UPDATE users SET accounts = JSON_SET(accounts, ?, CAST(COALESCE(JSON_EXTRACT(accounts, ?), 0) AS SIGNED) + ?) WHERE identifier = ? AND JSON_VALID(accounts)', { path, path, amount, identifier })
    if n ~= 1 then return false end
    if account == 'bank' and Bank then Bank.log(identifier, reason, amount) end
    return true
end

-- Oberfläche -----------------------------------------------------------------
-- Bereiche an ein offenes, entsperrtes Tablet schicken. keys = 'mails' oder { 'mails', 'files' }
function Lib.push(source, keys)
    local ses, xPlayer = Device.sessions[source], ESX.GetPlayerFromId(source)
    if not ses or not ses.active or not ses.unlocked or not xPlayer then return end
    local want = {}
    for _, k in ipairs(type(keys) == 'table' and keys or { keys }) do want[k] = true end
    local data = Router.collect({ source = source, xPlayer = xPlayer, owner = ses.owner, session = ses }, keys ~= nil and want or nil)
    if next(data) then TriggerClientEvent('matrisv_tablet:data', source, data) end
end

function Lib.pushOwner(identifier, keys)
    for source, ses in pairs(Device.sessions) do if ses.owner == identifier then Lib.push(source, keys) end end
end

-- test(xPlayer) entscheidet, wer die Daten neu bekommt
function Lib.pushAll(keys, test)
    for source, ses in pairs(Device.sessions) do
        local x = ses.active and ses.unlocked and ESX.GetPlayerFromId(source)
        if x and (not test or test(x)) then Lib.push(source, keys) end
    end
end

-- Mitteilungen kommen nur an, wenn der Spieler sein Tablet dabeihat
function Lib.notify(source, n)
    if Device.carried(source) then TriggerClientEvent('matrisv_tablet:notify', source, n) end
end
function Lib.notifyOwner(identifier, n)
    local x = Lib.online(identifier)
    if x then Lib.notify(x.source, n) end
end
function Lib.eachKind(kind, fn)
    for _, x in pairs(Lib.players()) do if Lib.kind(x.getJob().name) == kind then fn(x) end end
end
