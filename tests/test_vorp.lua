-- Tests: VORP-Adapter der Bridge gegen das Verhalten von vorp_core 3.4 und die Warteschlange fuer Offline-Gutschriften.
-- Das VORP-Modell unten bildet drei Eigenheiten nach (vorp_core/server/class/user.lua, character.lua, loadusers.lua):
--  1. Beim Betreten des Servers werden ALLE Charaktere eines Spielers in den Speicher geladen; gespeichert wird
--     spaeter der gewaehlte Charakter aus diesem Speicher (ein direktes UPDATE dazwischen geht verloren).
--  2. Vor der Charakterwahl liefert getUsedCharacter eine LEERE Tabelle statt nil.
--  3. vorp:playerJobChange / vorp:playerJobGradeChange kommen VOR dem Setzen des neuen Werts.
SetTestResource('rm_core_bridge')
local B = 'resources/[rm]/rm_core_bridge/'

local saved = {
    AddEventHandler = AddEventHandler, TriggerEvent = TriggerEvent, SetTimeout = SetTimeout, CreateThread = CreateThread,
    GetPlayers = GetPlayers, GetInvokingResource = GetInvokingResource, TriggerClientEvent = TriggerClientEvent,
    RegisterCommand = RegisterCommand, AddStateBagChangeHandler = AddStateBagChangeHandler, GlobalState = GlobalState,
    Player = Player, exports = exports, MySQL = MySQL, GetConvar = GetConvar,
    GetPlayerIdentifiers = GetPlayerIdentifiers, GetPlayerIdentifierByType = GetPlayerIdentifierByType,
    GetResourceState = GetResourceState,
}

local handlers, queue, clientEvents = {}, {}, {}
AddEventHandler = function(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
TriggerEvent = function(name, ...) for _, fn in ipairs(handlers[name] or {}) do fn(...) end end
SetTimeout = function(_, fn) queue[#queue + 1] = fn end
CreateThread = function(fn) queue[#queue + 1] = fn end
TriggerClientEvent = function(name, src, ...) clientEvents[#clientEvents + 1] = { name = name, src = src, args = { ... } } end
RegisterCommand = function() end
AddStateBagChangeHandler = function() end
GlobalState = {}
Player = function() return { state = setmetatable({}, { __index = function() return function() end end }) } end
GetConvar = function(_, d) return d end
GetResourceState = function(n) return n == 'vorp_core' and 'started' or 'missing' end
GetPlayerIdentifiers = function(src) return { 'license:000000000000000000000000000000000000000' .. tostring(src) } end
GetPlayerIdentifierByType = function(src, kind) if kind == 'license' then return GetPlayerIdentifiers(src)[1] end end
local players = {}
GetPlayers = function() local t = {} for _, s in ipairs(players) do t[#t + 1] = tostring(s) end return t end
local invoking
GetInvokingResource = function() return invoking end
local function runQueued()
    local guard = 0
    while #queue > 0 and guard < 1000 do
        guard = guard + 1
        table.remove(queue, 1)()
    end
end

---------------------------------------------------------------------------
-- Datenbank: characters (VORP) und rm_money_pending
---------------------------------------------------------------------------
local db = { characters = {}, pending = {}, nextId = 1 }
local hooks = {}
local function q(sql) return (sql:gsub('%s+', ' ')) end
MySQL = {
    scalar = { await = function(sql, p)
        if q(sql):find('FROM characters WHERE charidentifier') then return db.characters[p[1]] and 1 or nil end
    end },
    insert = { await = function(sql, p)
        if q(sql):find('INTO rm_money_pending') then
            local id = db.nextId
            db.nextId = id + 1
            db.pending[id] = { id = id, cid = p[1], currency = p[2], amount = p[3], reason = p[4], resource = p[5], created_at = p[6] }
            return id
        end
        return 1
    end },
    update = { await = function(sql, p)
        if q(sql):find('DELETE FROM rm_money_pending WHERE id') then
            local had = db.pending[p[1]] ~= nil
            db.pending[p[1]] = nil
            if hooks.afterDelete then local h = hooks.afterDelete hooks.afterDelete = nil h() end
            return had and 1 or 0
        end
        return 0
    end },
    query = { await = function(sql, p)
        if q(sql):find('FROM rm_money_pending WHERE cid') then
            local out = {}
            for _, r in pairs(db.pending) do
                if r.cid == p[1] then
                    out[#out + 1] = { id = r.id, currency = r.currency, amount = r.amount, reason = r.reason, resource = r.resource, created_at = r.created_at }
                end
            end
            table.sort(out, function(a, b) return a.id < b.id end)
            if hooks.afterSelect then local h = hooks.afterSelect hooks.afterSelect = nil h() end
            return out
        end
        return {}
    end },
    single = { await = function() return nil end },
}
local function pendingFor(cid)
    local n, sum = 0, 0
    for _, r in pairs(db.pending) do if r.cid == cid then n = n + 1 sum = sum + r.amount end end
    return n, sum
end

---------------------------------------------------------------------------
-- VORP-Modell
---------------------------------------------------------------------------
local users = {}
local function vorpJoin(src, identifier, charIds)
    local u = { chars = {}, identifier = identifier }
    for _, id in ipairs(charIds) do
        local row = db.characters[id]
        u.chars[id] = { money = row.money, gold = row.gold, job = row.job, jobgrade = row.jobgrade }
    end
    users[src] = u
    players[#players + 1] = src
end
local function snapshot(src, id)
    local u = users[src]
    local m = u.chars[id]
    local c = { charIdentifier = id, identifier = u.identifier, firstname = 'Ada', lastname = 'Fenwick',
        money = m.money, gold = m.gold, job = m.job, jobGrade = m.jobgrade }
    c.addCurrency = function(idx, v) if idx == 0 then m.money = m.money + v else m.gold = m.gold + v end end
    c.removeCurrency = function(idx, v) if idx == 0 then m.money = m.money - v else m.gold = m.gold - v end end
    c.setJob = function(job, flag)
        if flag ~= false then TriggerEvent('vorp:playerJobChange', src, job, m.job) end
        m.job = job
    end
    c.setJobGrade = function(g, flag)
        if flag ~= false then TriggerEvent('vorp:playerJobGradeChange', src, g, m.jobgrade) end
        m.jobgrade = g
    end
    c.setJobLabel = function(l) m.joblabel = l end
    return c
end
local Core = {
    getUser = function(src)
        local u = users[src]
        if not u then return nil end
        return { getUsedCharacter = u.used and snapshot(src, u.used) or {} }
    end,
    NotifyRightTip = function() end,
}
local function vorpSelect(src, id)
    users[src].used = id
    TriggerEvent('vorp:SelectedCharacter', src, snapshot(src, id))
end
local function vorpSave(src)
    local u = users[src]
    if u.used then
        local m = u.chars[u.used]
        db.characters[u.used].money, db.characters[u.used].gold = m.money, m.gold
    end
end
exports = setmetatable({ vorp_core = { GetCore = function() return Core end } }, { __index = saved.exports, __call = function() end })

---------------------------------------------------------------------------
-- Bridge laden
---------------------------------------------------------------------------
dofile(B .. 'config.lua')
dofile(B .. 'lib/shared.lua')
dofile(B .. 'lib/server.lua')
dofile(B .. 'server/core.lua')
dofile(B .. 'server/audit.lua')
dofile(B .. 'server/adapters/standalone.lua')
dofile(B .. 'server/adapters/vorp.lua')
local ledgerRows = {}
RM.CreateBatchWriter = function() return { Push = function(row) ledgerRows[#ledgerRows + 1] = row end } end
queue = {}
dofile(B .. 'server/money.lua')
runQueued()
dofile(B .. 'server/main.lua')
queue = {} -- Start-Sequenz und Dauerschleifen der Bridge nicht ausfuehren
local audits = {}
Bridge.Audit = function(src, cat, action, data, sev) audits[#audits + 1] = { src = src, cat = cat, action = action, data = data, sev = sev } end
local function auditCount(action) local n = 0 for _, a in ipairs(audits) do if a.action == action then n = n + 1 end end return n end
Bridge.Adapter, Bridge.AdapterName = Adapters.vorp, 'vorp'
Adapters.vorp.init()

print('== vorp')
db.characters[12] = { money = 10.0, gold = 0.0, job = 'unemployed', jobgrade = 0 }
db.characters[13] = { money = 3.0, gold = 1.0, job = 'unemployed', jobgrade = 0 }
vorpJoin(5, 'steam:110000100000005', { 12, 13 })

-- Modell-Probe: genau so ginge ein direktes UPDATE verloren (das alte Verfahren des Adapters)
do
    local probe = { characters = { [1] = { money = 10.0 } } }
    local mem = probe.characters[1].money          -- playerJoining: Charakter in den Speicher
    probe.characters[1].money = probe.characters[1].money + 5.0 -- direktes UPDATE waehrend der Auswahl
    probe.characters[1].money = mem                -- VORP speichert den gewaehlten Charakter aus dem Speicher
    Check('Modell: direktes UPDATE waehrend der Auswahl geht bei VORP verloren', probe.characters[1].money == 10.0)
end
Check('Adapter: keine direkte Schreibung in characters mehr', not (io.open(B .. 'server/adapters/vorp.lua'):read('a')):find('UPDATE characters'))

-- Eigenheit 2: leere Tabelle vor der Wahl
Check('Auswahlbildschirm: getMoney liefert 0 statt Fehler', Adapters.vorp.getMoney(5, 'cash') == 0)
Adapters.vorp.loadAll()
runQueued()
Check('Auswahlbildschirm: loadAll laedt den Spieler NICHT (keine cid "nil")', Bridge.Players[5] == nil and Bridge.CidToSrc['nil'] == nil)
Check('Auswahlbildschirm: addMoney lehnt ab statt zu werfen', Adapters.vorp.addMoney(5, 100, 'cash') == false)

-- Offline-Gutschrift waehrend der Auswahl: vorgemerkt, nicht in characters
invoking = 'rm_auctions'
local ok, why = Bridge.AddMoneyOffline('12', 500, 'cash', 'auction_payout')
invoking = nil
local n12, s12 = pendingFor('12')
Check('Offline: Gutschrift wird vorgemerkt', ok == true and why == nil and n12 == 1 and s12 == 500, tostring(why))
Check('Offline: characters bleibt unberuehrt', db.characters[12].money == 10.0)
Check('Offline: Vormerkung haelt die ausloesende Ressource', (function()
    for _, r in pairs(db.pending) do if r.cid == '12' then return r.resource == 'rm_auctions' and r.reason == 'auction_payout' end end
end)())
Check('Offline: noch kein Ledger-Eintrag (erst bei der Buchung)', #ledgerRows == 0)
Check('Offline: Audit offline_credit_queued', auditCount('offline_credit_queued') == 1)
Check('Offline: Gold wird ebenfalls vorgemerkt', Bridge.AddMoneyOffline('13', 250, 'gold', 'estate') == true and select(1, pendingFor('13')) == 1)
local okU, whyU = Bridge.AddMoneyOffline('99', 100, 'cash', 'x')
Check('Offline: unbekannter Charakter wird abgelehnt', okU == false and whyU == 'unknown_character' and select(1, pendingFor('99')) == 0)
Check('Offline: Betrag 0 abgelehnt', Bridge.AddMoneyOffline('12', 0, 'cash', 'x') == false)
Check('Offline: Betrag ueber MaxTransaction abgelehnt', Bridge.AddMoneyOffline('12', Config.Money.MaxTransaction + 1, 'cash', 'x') == false)
Check('Offline: unbekannte Waehrung abgelehnt', Bridge.AddMoneyOffline('12', 100, 'dollars', 'x') == false)
Check('Offline: leere cid abgelehnt', Bridge.AddMoneyOffline('', 100, 'cash', 'x') == false)

-- Charakterwahl: Bridge laedt, bucht die Vormerkung ueber addCurrency, VORP speichert
clientEvents = {}
vorpSelect(5, 12)
runQueued()
Check('Wahl: Bridge laedt den Charakter', Bridge.Players[5] and Bridge.Players[5].cid == '12' and Bridge.CidToSrc['12'] == 5)
Check('Wahl: Vormerkung gebucht und entfernt', users[5].chars[12].money == 15.0 and select(1, pendingFor('12')) == 0, users[5].chars[12].money)
Check('Wahl: Vormerkung des anderen Charakters bleibt', select(1, pendingFor('13')) == 1 and users[5].chars[13].gold == 1.0)
local lr = ledgerRows[1] or {}
Check('Wahl: Ledger mit echtem Saldo, Grund und Ursprungs-Ressource', #ledgerRows == 1 and lr[1] == '12' and lr[2] == 'cash' and lr[3] == 500
    and lr[4] == 1500 and lr[5] == 'offline:auction_payout' and lr[6] == 'rm_auctions', RM.JsonEncode(lr))
local notified = false
for _, e in ipairs(clientEvents) do
    if e.name == 'rm_core_bridge:notify' and e.src == 5 and tostring(e.args[1].msg):find('$5.00', 1, true) then notified = true end
end
Check('Wahl: Spieler erfaehrt die Summe', notified)
vorpSave(5)
Check('Speichern: Gutschrift ueberlebt das Speichern durch VORP', db.characters[12].money == 15.0, db.characters[12].money)

-- Online: sofort buchen, nichts vormerken
Check('Online: Gutschrift sofort', Bridge.AddMoneyOffline('12', 100, 'cash', 'tip') == true and users[5].chars[12].money == 16.0 and select(1, pendingFor('12')) == 0)

-- Zwei Laeufe gleichzeitig: dieselbe Zeile nur einmal
db.pending[db.nextId] = { id = db.nextId, cid = '12', currency = 'cash', amount = 200, reason = 'race', resource = 'rm_saloon', created_at = 1 }
db.nextId = db.nextId + 1
local innerCount
hooks.afterSelect = function() innerCount = Bridge.FlushPendingMoney(5, '12') end
local outerCount = Bridge.FlushPendingMoney(5, '12')
Check('Doppellauf: genau eine Buchung', innerCount == 1 and outerCount == 0 and users[5].chars[12].money == 18.0, ('%s/%s %.2f'):format(tostring(innerCount), tostring(outerCount), users[5].chars[12].money))

-- Buchung scheitert: Zeile kommt zurueck, spaeter gebucht
db.pending[db.nextId] = { id = db.nextId, cid = '12', currency = 'cash', amount = 300, reason = 'retry', resource = '', created_at = 7 }
db.nextId = db.nextId + 1
local realAdd = Adapters.vorp.addMoney
Adapters.vorp.addMoney = function() return false end
local c0 = Bridge.FlushPendingMoney(5, '12')
Adapters.vorp.addMoney = realAdd
local nR, sR = pendingFor('12')
Check('Fehlschlag: nichts gebucht, Zeile wieder vorgemerkt', c0 == 0 and nR == 1 and sR == 300 and users[5].chars[12].money == 18.0)
Check('Fehlschlag: Audit offline_credit_retry', auditCount('offline_credit_retry') == 1)
Check('Fehlschlag: naechster Lauf bucht', Bridge.FlushPendingMoney(5, '12') == 1 and users[5].chars[12].money == 21.0 and select(1, pendingFor('12')) == 0)

-- Abmeldung waehrend der Buchung: nichts geht verloren
for i = 1, 2 do
    db.pending[db.nextId] = { id = db.nextId, cid = '12', currency = 'cash', amount = 100 * i, reason = 'drop' .. i, resource = '', created_at = 9 }
    db.nextId = db.nextId + 1
end
local keep = Bridge.Players[5]
hooks.afterDelete = function() Bridge.Players[5] = nil end
local cD = Bridge.FlushPendingMoney(5, '12')
Bridge.Players[5] = keep
local nD, sD = pendingFor('12')
Check('Abmeldung: beide Betraege bleiben vorgemerkt', cD == 0 and nD == 2 and sD == 300 and users[5].chars[12].money == 21.0, ('%d %d %d'):format(cD, nD, sD))
Check('Flush: falscher Charakter bucht nichts', Bridge.FlushPendingMoney(5, '13') == 0 and select(1, pendingFor('13')) == 1)
Bridge.FlushPendingMoney(5, '12')
Check('Abmeldung: nach Rueckkehr alles gebucht', users[5].chars[12].money == 24.0 and select(1, pendingFor('12')) == 0)

-- Neustart der Bridge bei gespieltem Charakter (VORP haelt ihn weiter im Speicher)
Bridge.Players, Bridge.CidToSrc = {}, {}
Check('Neustart: Gutschrift wird vorgemerkt statt in characters geschrieben', Bridge.AddMoneyOffline('12', 300, 'cash', 'restart_refund') == true
    and db.characters[12].money == 15.0 and select(1, pendingFor('12')) == 1)
Adapters.vorp.loadAll()
runQueued()
vorpSave(5)
Check('Neustart: loadAll laedt und bucht, VORP speichert', Bridge.Players[5] and users[5].chars[12].money == 27.0 and db.characters[12].money == 27.0
    and select(1, pendingFor('12')) == 0, db.characters[12].money)

-- Jobs: rm_job_creator bleibt die Quelle
local function job() return users[5].chars[12].job, users[5].chars[12].jobgrade end
local before = auditCount('framework_job_overridden')
Adapters.vorp.setFrameworkJob(5, 'sheriff_valentine', 2, 'Deputy')
runQueued()
local j, g = job()
Check('Job: Spiegelung setzt Job und Rang ohne Alarm', j == 'sheriff_valentine' and g == 2 and auditCount('framework_job_overridden') == before)
snapshot(5, 12).setJob('police')
local jMid = job()
runQueued()
j, g = job()
Check('Job: fremder setJob wird im naechsten Tick zurueckgesetzt', jMid == 'police' and j == 'sheriff_valentine' and g == 2, ('%s -> %s'):format(jMid, j))
Check('Job: fremder Wechsel wird protokolliert', auditCount('framework_job_overridden') == before + 1)
snapshot(5, 12).setJobGrade(4)
runQueued()
j, g = job()
Check('Job: fremder Rangwechsel wird zurueckgesetzt', g == 2)
Config.Vorp.RevertForeignJobChanges = false
snapshot(5, 12).setJob('police')
runQueued()
Check('Job: abschaltbar (Config.Vorp.RevertForeignJobChanges)', job() == 'police')
Config.Vorp.RevertForeignJobChanges = true
Adapters.vorp.setFrameworkJob(5, 'sheriff_valentine', 2, 'Deputy')
Adapters.vorp.onDrop(5)
snapshot(5, 12).setJob('police')
runQueued()
Check('Job: nach Abmeldung kein Zuruecksetzen mehr', job() == 'police')

-- Migration und Start
local mainSrc = io.open(B .. 'server/main.lua'):read('a')
local mig = io.open(B .. 'sql/004_money_pending.sql'):read('a')
Check('Migration 004 wird beim Start angewendet', mainSrc:find("'sql/004_money_pending.sql'", 1, true) ~= nil)
Check('Migration 004: CREATE TABLE IF NOT EXISTS, Index auf cid, Betrag > 0', mig:find('CREATE TABLE IF NOT EXISTS rm_money_pending', 1, true)
    and mig:find('KEY idx_pending_cid (cid)', 1, true) and mig:find('CHECK (amount > 0)', 1, true))
Check('Start: Vormerkungen werden nach dem Laden gebucht', mainSrc:find('Bridge.FlushPendingMoney(src, cid)', 1, true) ~= nil)

-- Umstieg von vorp_banking: Guthaben als Bargeld auszahlen (rmvorpbank)
local bank = {
    [1] = { id = 1, name = 'Valentine', charidentifier = 12, money = 40.5, gold = 0.0, items = '[]' },
    [2] = { id = 2, name = 'Blackwater', charidentifier = 13, money = 0.0, gold = 2.25, items = '[{"name":"gold_bar","count":1}]' },
    [3] = { id = 3, name = 'Rhodes', charidentifier = 99, money = 7.0, gold = 0.0, items = '' },
    [4] = { id = 4, name = 'SaintDenis', charidentifier = 12, money = 0.0, gold = 0.0 },
}
local realQuery, realUpdate = MySQL.query.await, MySQL.update.await
MySQL.query.await = function(sql, p)
    if q(sql):find('FROM bank_users') then
        local out = {}
        for id = 1, 10 do local r = bank[id] if r then out[#out + 1] = { id = r.id, name = r.name, charidentifier = r.charidentifier, money = r.money, gold = r.gold, items = r.items } end end
        return out
    end
    return realQuery(sql, p)
end
MySQL.update.await = function(sql, p)
    sql = q(sql)
    if sql:find('UPDATE bank_users SET money = 0, gold = 0 WHERE id') then
        local r = bank[p[1]]
        if r and (r.money > 0 or r.gold > 0) then r.money, r.gold = 0.0, 0.0 return 1 end
        return 0
    end
    if sql:find('UPDATE bank_users SET money = %?, gold = %? WHERE id') then
        local r = bank[p[3]]
        if r then r.money, r.gold = tonumber(p[1]), tonumber(p[2]) return 1 end
        return 0
    end
    return realUpdate(sql, p)
end
local cmds = {}
RegisterCommand = function(name, fn) cmds[name] = fn end
dofile(B .. 'server/vorp_migrate.lua')
Bridge.Ready = true
local bplan = Bridge.PlanVorpBankMigration(MySQL.query.await('SELECT id, name, charidentifier, money, gold, items FROM bank_users'))
Check('Bank-Umstieg: Vorschau zaehlt Konten, Charaktere, Betraege und Faecher', #bplan.list == 3 and bplan.cash == 4750 and bplan.gold == 225
    and bplan.chars == 3 and bplan.itemBoxes == 1, RM.JsonEncode(bplan))
local printed = {}
local realPrint = print
print = function(s) printed[#printed + 1] = tostring(s) end
local function bankRun(src, args) printed = {} cmds.rmvorpbank(src, args) runQueued() return table.concat(printed, '\n') end
local cashBefore = users[5].chars[12].money
local pend13 = select(2, pendingFor('13'))
bankRun(4, { 'import' })
local afterPlayer = users[5].chars[12].money
GetResourceState = function(n) return (n == 'vorp_core' or n == 'vorp_banking') and 'started' or 'missing' end
local refused = bankRun(0, { 'import' })
local b1Refused = bank[1].money
GetResourceState = function(n) return n == 'vorp_core' and 'started' or 'missing' end
local preview = bankRun(0, {})
local afterPreview, b1Preview = users[5].chars[12].money, bank[1].money
local importText = bankRun(0, { 'import' })
local second = bankRun(0, { 'import' })
print = realPrint
Check('Bank-Umstieg: nur Serverkonsole, nicht neben laufendem vorp_banking', afterPlayer == cashBefore and refused:find('Erst vorp_banking stoppen', 1, true) ~= nil and b1Refused == 40.5)
Check('Bank-Umstieg: Vorschau aendert nichts', afterPreview == cashBefore and b1Preview == 40.5 and preview:find('rmvorpbank import', 1, true) ~= nil, preview)
Check('Bank-Umstieg: Online-Charakter erhaelt Bargeld sofort', math.abs(users[5].chars[12].money - (cashBefore + 40.5)) < 1e-9 and bank[1].money == 0)
local p13n, p13s = pendingFor('13')
Check('Bank-Umstieg: Offline-Charakter erhaelt Gold ueber die Vormerkung', p13s - pend13 == 225 and bank[2].gold == 0)
Check('Bank-Umstieg: unbekannter Charakter behaelt sein Guthaben in bank_users', bank[3].money == 7.0 and importText:find('Charakter 99, Rhodes: unknown_character', 1, true) ~= nil, importText)
Check('Bank-Umstieg: zweiter Lauf zahlt nichts doppelt', math.abs(users[5].chars[12].money - (cashBefore + 40.5)) < 1e-9 and select(2, pendingFor('13')) == p13s
    and second:find('Ausgezahlt: 0 Konten', 1, true) ~= nil, second)
bank[5] = { id = 5, name = 'Annesburg', charidentifier = 13, money = 2500000.0, gold = 0.0 }
print = function() end
bankRun(0, { 'import' })
print = realPrint
local _, p13big = pendingFor('13')
local chunks = 0
for _, r in pairs(db.pending) do if r.cid == '13' and r.reason == 'vorp_bank:Annesburg' then chunks = chunks + 1 end end
Check('Bank-Umstieg: Betrag ueber MaxTransaction wird in Stuecken gebucht', p13big - p13s == 250000000 and chunks == 3 and bank[5].money == 0, chunks)
MySQL.query.await, MySQL.update.await = realQuery, realUpdate

-- Globale Stubs fuer die folgenden Suiten zuruecksetzen
for k, v in pairs(saved) do _G[k] = v end
