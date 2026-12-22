--[[
    rm_banking :: server/main.lua
    Kern: Zustand, Hilfen, atomare Buchungen, Konten, Bankreserve, Gegenzeichnung, Lebenszyklus, Exports.

    Grundsaetze:
      * Jede Buchung ist ein bedingtes UPDATE (Saldo >= Betrag) unter einer Sperre je Konto; Umbuchungen zwischen
        zwei Konten sind EIN SQL-Befehl (beide Zeilen oder keine). CHECK (balance >= 0) als letzte Sicherung.
      * Bargeld <-> Konto: erst die eine Seite, dann die andere, mit Rueckbuchung bei Fehlern.
      * Rechte nur ueber Capabilities des Job-Creators (bank.*, economy.freeze_account), nie ueber Jobnamen.
      * Der Client sendet nur Absichten: Kontonummern und Betraege werden serverseitig geprueft.
]]

Bank = {
    Ready = false,
    Signoffs = {},       -- [signoffId] = { kind, cap, requesterCid, data }
    SignoffHandlers = {},
    Hooks = { loaded = {}, ready = {}, tick = {} },
}
local B = Bank
local C = Config
local BL = BankLogic

function B.On(event, fn) table.insert(B.Hooks[event], fn) end

--- Fuer Takt-Aufgaben: true, wenn seit dem letzten Lauf mindestens interval Sekunden vergangen sind
local lastRun = {}
function B.Due(key, interval, now)
    now = now or os.time()
    if (lastRun[key] or 0) + interval <= now then
        lastRun[key] = now
        return true
    end
    return false
end
local function runHooks(event, ...)
    for _, fn in ipairs(B.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_banking Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Allgemeine Hilfen
---------------------------------------------------------------------------
function B.Audit(src, action, data, sev) RM.Audit(src, 'bank', action, data, sev or 0) end
function B.Cid(src) return src and RM.GetCid(src) or nil end
function B.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function B.SrcOf(cid)
    if type(cid) ~= 'string' then return nil end
    return RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid)
end
function B.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) end
function B.ValidCid(cid) return RM.V.Str(cid, 64, '^[%w_%-:%.]+$') end
function B.Money(c) return RM.FormatMoney(c) end
function B.Int(v) return math.tointeger(tonumber(v)) or 0 end

function B.Has(src, cap, ctx)
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
end
--- true, wenn die Capability direkt oder per Gegenzeichnung nutzbar ist (nur fuer die Anzeige)
function B.CanOrSignoff(src, cap, ctx)
    local ok, why = B.Has(src, cap, ctx)
    return ok == true or why == 'signoff_required'
end
function B.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

--- Ziel pruefen: geladen, nicht man selbst, in Reichweite
function B.Target(src, target, maxDist)
    target = RM.V.ServerId(target)
    if not target then return nil, 'invalid_target' end
    if target == src then return nil, 'self' end
    if not RM.IsPlayerLoaded(target) then return nil, 'target_not_loaded' end
    if not RM.ArePlayersNear(src, target, maxDist or 3.0) then return nil, 'too_far' end
    return target
end

--- An welchem Punkt einer Filiale steht der Spieler? kind: desk | boxes | vault
function B.BankAt(src, kind, radius)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, b in pairs(C.Banks) do
        local p = b[kind or 'desk']
        if p and #(pc - p) <= (radius or C.DeskRadius) + 0.5 then return id, b end
    end
    return nil
end

--- Ist ein Kassierer (bank.teller) im Dienst in dieser Filiale?
function B.TellerPresent(bankId, exclude)
    local b = C.Banks[bankId]
    if not b then return false end
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s ~= exclude and RM.IsNear(s, b.desk, 15.0) and B.Has(s, 'bank.teller', { coords = b.desk }) then return true end
    end
    return false
end

--- Ist irgendwo ein Kreditberater (bank.loan_approve) im Dienst?
function B.BankerOnDuty(exclude)
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s ~= exclude and B.Has(s, 'bank.loan_approve', {}) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Konten
---------------------------------------------------------------------------
local COLS = 'id, number, kind, owner_cid, personal_owner, label, balance, frozen, frozen_reason, home_bank, salary_to_bank, closed'

local function normRow(r)
    if not r then return nil end
    r.id = math.tointeger(r.id) or r.id
    r.balance = B.Int(r.balance)
    r.frozen = r.frozen == 1 or r.frozen == true
    r.closed = r.closed == 1 or r.closed == true
    r.salary_to_bank = r.salary_to_bank == 1 or r.salary_to_bank == true
    return r
end

function B.GetAccountById(id)
    id = math.tointeger(tonumber(id))
    if not id then return nil end
    return normRow(MySQL.single.await('SELECT ' .. COLS .. ' FROM rm_bank_accounts WHERE id = ?', { id }))
end

function B.GetAccountByNumber(number)
    number = BL.ParseNumber(number, C.Accounts.NumberPrefix)
    if not number then return nil end
    return normRow(MySQL.single.await('SELECT ' .. COLS .. ' FROM rm_bank_accounts WHERE number = ? AND closed = 0', { number }))
end

function B.GetPersonal(cid)
    if not B.ValidCid(cid) then return nil end
    return normRow(MySQL.single.await('SELECT ' .. COLS .. ' FROM rm_bank_accounts WHERE personal_owner = ?', { cid }))
end

function B.NewNumber()
    for _ = 1, 12 do
        local n = BL.FormatNumber(C.Accounts.NumberPrefix, math.random(10000000, 99999999))
        if not MySQL.scalar.await('SELECT 1 FROM rm_bank_accounts WHERE number = ?', { n }) then return n end
    end
    return nil
end

--- Girokonto anlegen, falls es fehlt (idempotent ueber UNIQUE personal_owner)
function B.EnsurePersonal(cid, name, homeBank)
    local acc = B.GetPersonal(cid)
    if acc then return acc end
    return RM.WithLock('bank:personal:' .. cid, function()
        local again = B.GetPersonal(cid)
        if again then return again end
        local number = B.NewNumber()
        if not number then return nil end
        local label = ('Girokonto %s'):format(RM.V.Text(name, 30) or cid):sub(1, 48)
        local id = MySQL.insert.await([[INSERT IGNORE INTO rm_bank_accounts
            (number, kind, owner_cid, personal_owner, label, home_bank, salary_to_bank) VALUES (?, 'personal', ?, ?, ?, ?, ?)]],
            { number, cid, cid, label, homeBank or '', C.Accounts.SalaryToBank and 1 or 0 })
        local row = B.GetPersonal(cid)
        if row then
            MySQL.insert.await("INSERT IGNORE INTO rm_bank_members (account_id, cid, role, can_withdraw) VALUES (?, ?, 'owner', 1)", { row.id, cid })
            if id and id > 0 then B.Audit(B.SrcOf(cid), 'account_opened', { number = row.number, kind = 'personal' }) end
        end
        return row
    end)
end

--- Girokonto fuer einen (evtl. offline) Charakter sicherstellen
function B.EnsureFor(cid)
    local src = B.SrcOf(cid)
    return B.EnsurePersonal(cid, src and B.Name(src) or nil, '')
end

--- Mitgliedschaft: Rueckgabe { role, can_withdraw } oder nil
function B.Membership(acc, cid)
    if not acc or not cid then return nil end
    if acc.personal_owner == cid then return { role = 'owner', can_withdraw = true } end
    local m = MySQL.single.await('SELECT role, can_withdraw FROM rm_bank_members WHERE account_id = ? AND cid = ?', { acc.id, cid })
    if not m then return nil end
    return { role = m.role, can_withdraw = m.can_withdraw == 1 or m.can_withdraw == true or m.role == 'owner' }
end

--- Alle offenen Konten eines Charakters (Giro + Gemeinschaft)
function B.AccountsOf(cid)
    local rows = MySQL.query.await([[SELECT a.id, a.number, a.kind, a.owner_cid, a.personal_owner, a.label, a.balance, a.frozen,
            a.frozen_reason, a.home_bank, a.salary_to_bank, a.closed, m.role, m.can_withdraw
        FROM rm_bank_members m JOIN rm_bank_accounts a ON a.id = m.account_id
        WHERE m.cid = ? AND a.closed = 0 ORDER BY (a.kind = 'personal') DESC, a.id]], { cid }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        normRow(r)
        r.can_withdraw = r.can_withdraw == 1 or r.can_withdraw == true or r.role == 'owner'
        out[#out + 1] = r
    end
    return out
end

---------------------------------------------------------------------------
-- Buchungen (alle mit Sperre je Konto; duerfen yielden)
---------------------------------------------------------------------------
local function tx(accId, delta, after, kind, memo, counter, actor)
    MySQL.insert.await([[INSERT INTO rm_bank_tx (account_id, delta, balance_after, kind, memo, counterparty, actor_cid)
        VALUES (?, ?, ?, ?, ?, ?, ?)]], {
        accId, delta, after, tostring(kind):sub(1, 24), (RM.V.Text(memo, 128) or ''), tostring(counter or ''):sub(1, 32), actor or '',
    })
end
B.Tx = tx

local function lockKey(id) return 'bank:acc:' .. tostring(id) end

--- Gutschrift. Rueckgabe: true, Saldo | false, Grund
function B.Credit(accId, amount, kind, memo, counter, actorCid)
    amount = RM.V.Int(amount, 1, 1000000000)
    if not amount then return false, 'invalid_amount' end
    return RM.WithLock(lockKey(accId), function()
        local n = MySQL.update.await('UPDATE rm_bank_accounts SET balance = balance + ? WHERE id = ? AND closed = 0', { amount, accId })
        if n ~= 1 then return false, 'account_not_found' end
        local bal = B.Int(MySQL.scalar.await('SELECT balance FROM rm_bank_accounts WHERE id = ?', { accId }))
        tx(accId, amount, bal, kind, memo, counter, actorCid)
        return true, bal
    end)
end

--- Belastung. opts.allowFrozen fuer Zwangsabbuchungen (Kreditraten, Miete). Rueckgabe: true, Saldo | false, Grund
function B.Debit(accId, amount, kind, memo, counter, actorCid, opts)
    amount = RM.V.Int(amount, 1, 1000000000)
    if not amount then return false, 'invalid_amount' end
    local allowFrozen = type(opts) == 'table' and opts.allowFrozen == true
    return RM.WithLock(lockKey(accId), function()
        local n = MySQL.update.await([[UPDATE rm_bank_accounts SET balance = balance - ?
            WHERE id = ? AND closed = 0 AND balance >= ? AND (frozen = 0 OR ? = 1)]], { amount, accId, amount, allowFrozen and 1 or 0 })
        if n ~= 1 then
            local acc = B.GetAccountById(accId)
            if not acc or acc.closed then return false, 'account_not_found' end
            if acc.frozen and not allowFrozen then return false, 'account_frozen' end
            return false, 'insufficient_funds'
        end
        local bal = B.Int(MySQL.scalar.await('SELECT balance FROM rm_bank_accounts WHERE id = ?', { accId }))
        tx(accId, -amount, bal, kind, memo, counter, actorCid)
        return true, bal
    end)
end

--- Umbuchung zwischen zwei Konten in EINEM SQL-Befehl. fee wird zusaetzlich belastet und der Reserve gutgeschrieben.
--- Rueckgabe: true, Saldo(von) | false, Grund
function B.Move(fromId, toId, amount, fee, memo, actorCid, kinds)
    amount = RM.V.Int(amount, 1, 1000000000)
    fee = RM.V.Int(fee or 0, 0, 1000000) or 0
    if not amount then return false, 'invalid_amount' end
    if fromId == toId then return false, 'same_account' end
    kinds = kinds or {}
    local lo, hi = math.min(fromId, toId), math.max(fromId, toId)
    return RM.WithLock(lockKey(lo), function()
        return RM.WithLock(lockKey(hi), function()
            local a, b = B.GetAccountById(fromId), B.GetAccountById(toId)
            if not a or a.closed or not b or b.closed then return false, 'account_not_found' end
            if a.frozen then return false, 'account_frozen' end
            if a.balance < amount + fee then return false, 'insufficient_funds' end
            local n = MySQL.update.await([[UPDATE rm_bank_accounts
                SET balance = balance + CASE WHEN id = ? THEN -? ELSE ? END WHERE id IN (?, ?)]],
                { fromId, amount + fee, amount, fromId, toId })
            if n ~= 2 then
                RM.Log('ERROR', 'Umbuchung %s -> %s: %s Zeilen betroffen', tostring(fromId), tostring(toId), tostring(n))
                return false, 'db_error'
            end
            local balA = a.balance - amount - fee
            tx(fromId, -amount, balA + fee, kinds.out or 'transfer_out', memo, b.number, actorCid)
            if fee > 0 then tx(fromId, -fee, balA, 'fee', 'Ueberweisungsgebuehr', '', actorCid) end
            tx(toId, amount, b.balance + amount, kinds['in'] or 'transfer_in', memo, a.number, actorCid)
            if fee > 0 then B.ReserveAdd(fee, 'transfer_fee') end
            return true, balA
        end)
    end)
end

---------------------------------------------------------------------------
-- Bankreserve
---------------------------------------------------------------------------
local RLedger

function B.ReserveBalance()
    return B.Int(MySQL.scalar.await("SELECT balance FROM rm_bank_reserve WHERE id = 'main'"))
end

function B.ReserveAdd(amount, reason)
    amount = RM.V.Int(amount, 1, 1000000000)
    if not amount then return false, 'invalid_amount' end
    return RM.WithLock('bank:reserve', function()
        MySQL.update.await("UPDATE rm_bank_reserve SET balance = balance + ? WHERE id = 'main'", { amount })
        local bal = B.ReserveBalance()
        if RLedger then RLedger.Push({ amount, bal, tostring(reason or ''):sub(1, 128), GetInvokingResource() or RM.Resource }) end
        return true, bal
    end)
end

function B.ReserveTake(amount, reason)
    amount = RM.V.Int(amount, 1, 1000000000)
    if not amount then return false, 'invalid_amount' end
    return RM.WithLock('bank:reserve', function()
        local n = MySQL.update.await("UPDATE rm_bank_reserve SET balance = balance - ? WHERE id = 'main' AND balance >= ?", { amount, amount })
        if n ~= 1 then return false, 'reserve_insufficient' end
        local bal = B.ReserveBalance()
        if RLedger then RLedger.Push({ -amount, bal, tostring(reason or ''):sub(1, 128), GetInvokingResource() or RM.Resource }) end
        return true, bal
    end)
end

--- Reserve -> Konto (Kredit, Zinsen); bei Fehler zurueck in die Reserve
function B.PayFromReserve(accId, amount, kind, memo, actorCid)
    local ok, why = B.ReserveTake(amount, kind .. ':' .. tostring(accId))
    if not ok then return false, why end
    local okC, bal = B.Credit(accId, amount, kind, memo, 'BANK', actorCid)
    if not okC then
        B.ReserveAdd(amount, 'refund:' .. kind)
        return false, bal
    end
    return true, bal
end

--- Konto -> Reserve (Tilgung, Gebuehren, Miete)
function B.PayToReserve(accId, amount, kind, memo, actorCid, opts)
    local ok, bal = B.Debit(accId, amount, kind, memo, 'BANK', actorCid, opts)
    if not ok then return false, bal end
    B.ReserveAdd(amount, kind .. ':' .. tostring(accId))
    return true, bal
end

---------------------------------------------------------------------------
-- Bonitaet
---------------------------------------------------------------------------
function B.GetScore(cid)
    local s = MySQL.scalar.await('SELECT score FROM rm_bank_scores WHERE cid = ?', { cid })
    return math.tointeger(tonumber(s)) or C.Score.Start
end

function B.AdjustScore(cid, delta, field)
    local now = B.GetScore(cid)
    local new = BL.ApplyScore(now, delta)
    local extra = ''
    if field == 'repaid' then extra = ', loans_repaid = loans_repaid + 1'
    elseif field == 'default' then extra = ', defaults = defaults + 1' end
    MySQL.insert.await('INSERT INTO rm_bank_scores (cid, score) VALUES (?, ?) ON DUPLICATE KEY UPDATE score = VALUES(score)' .. extra,
        { cid, new })
    return new
end

---------------------------------------------------------------------------
-- Gegenzeichnung (Tresor, grosse Kredite, Kontosperre)
---------------------------------------------------------------------------
function B.RequestSignoff(src, cap, kind, data, summary, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    local ok, idOrReason = RM.Jobs.RequestSignoff(src, cap, { summary = summary, kind = kind }, 'rm_banking:signoff', ctx or {})
    if not ok then return false, idOrReason end
    B.Signoffs[idOrReason] = { kind = kind, cap = cap, requesterCid = B.Cid(src), data = data or {}, created = os.time() }
    B.Audit(src, 'signoff_requested', { kind = kind, cap = cap, id = idOrReason }, 1)
    return true, idOrReason
end

-- Nur serverseitig (AddEventHandler) -> nicht vom Client ausloesbar
AddEventHandler('rm_banking:signoff', function(id, rsrc, _, token, status)
    local s = B.Signoffs[id]
    if not s then return end
    B.Signoffs[id] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung wurde abgelehnt.', 'warning') end
        return
    end
    if not rsrc or B.Cid(rsrc) ~= s.requesterCid then return end
    local handler = B.SignoffHandlers[s.kind]
    if not handler then return end
    CreateThread(function()
        local ok, err = pcall(handler, s, rsrc, token)
        if not ok then RM.Log('ERROR', 'rm_banking Freigabe %s: %s', s.kind, tostring(err)) end
    end)
end)

---------------------------------------------------------------------------
-- Callback-Wrapper
---------------------------------------------------------------------------
function B.Callback(name, handler, opts)
    RM.RegisterCallback('rm_banking:' .. name, function(src, ...)
        if not B.Ready then return false, 'not_ready' end
        return handler(src, ...)
    end, opts)
end

--- Filiale am Schalter oder Fehler
function B.RequireDesk(src)
    local id, bank = B.BankAt(src, 'desk', C.DeskRadius)
    if not id then return nil, nil, 'not_at_bank' end
    return id, bank
end

--- Konto per Nummer + Mitgliedschaft (mit Auszahlungsrecht, falls needWithdraw)
function B.AccountFor(src, number, needWithdraw)
    local cid = B.Cid(src)
    local acc = B.GetAccountByNumber(number)
    if not acc then return nil, 'account_not_found' end
    local m = B.Membership(acc, cid)
    if not m then return nil, 'not_member' end
    if needWithdraw and not m.can_withdraw then return nil, 'no_withdraw_right' end
    return acc, m
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('rm:playerLoaded', function(src)
    if not B.Ready then return end
    local cid = B.Cid(src)
    if not cid then return end
    CreateThread(function()
        B.EnsurePersonal(cid, B.Name(src), B.BankAt(src, 'desk', 200.0) or '')
        runHooks('loaded', src, cid)
    end)
end)

local function initReserve()
    MySQL.insert.await("INSERT IGNORE INTO rm_bank_reserve (id, balance) VALUES ('main', ?)", { C.Reserve.StartBalance })
end

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_banking startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_banking startet nicht (Rechte kommen nur von dort).')
        return
    end
    if not RM.WaitForResource('ox_inventory', 60000) then
        RM.Log('WARN', 'ox_inventory laeuft nicht - Schecks, Schliessfaecher und Tresor nicht verfuegbar.')
    end
    if not RM.RunMigrations({ 'sql/001_banking.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    RLedger = RM.CreateBatchWriter('rm_bank_reserve_tx', { 'delta', 'balance_after', 'reason', 'resource' }, 5000, 200)
    initReserve()
    B.Ready = true
    runHooks('ready')
    for _, p in ipairs(RM.SafeExport('rm_core_bridge', 'GetLoadedPlayers', {}) or {}) do
        if p.cid then
            B.EnsurePersonal(p.cid, p.name, '')
            runHooks('loaded', p.source, p.cid)
        end
    end
    RM.Log('INFO', 'rm_banking bereit (%d Filialen, Reserve %s).', RM.TableSize(C.Banks), B.Money(B.ReserveBalance()))
end)

-- Minutentakt fuer Raten, Mieten, Zinsen (nur Arbeit, wenn etwas faellig ist)
CreateThread(function()
    while true do
        Wait(60000)
        if B.Ready then runHooks('tick', os.time()) end
    end
end)

-- Abgelaufene Freigaben aufraeumen
CreateThread(function()
    while true do
        Wait(120000)
        local now = os.time()
        for id, s in pairs(B.Signoffs) do
            if now - s.created > 300 then B.Signoffs[id] = nil end
        end
    end
end)

---------------------------------------------------------------------------
-- Exports (fuer Job-Creator-Lohn, rm_government, rm_auctions, rm_player_markets, rm_justice_crime ...)
---------------------------------------------------------------------------
local function invoker() return GetInvokingResource() or RM.Resource end

--- Girokonto { number, balance, frozen } eines Charakters (legt es bei Bedarf an)
exports('GetAccount', function(cid)
    cid = B.ValidCid(cid)
    if not cid or not B.Ready then return nil end
    local acc = B.EnsureFor(cid)
    if not acc then return nil end
    return { number = acc.number, balance = acc.balance, frozen = acc.frozen, label = acc.label }
end)

exports('GetBalance', function(cid)
    local acc = B.ValidCid(cid) and B.GetPersonal(cid)
    return acc and acc.balance or 0
end)

--- Gutschrift aufs Girokonto (auch offline). Rueckgabe: true, Saldo | false, Grund
exports('Deposit', function(cid, amount, reason)
    cid = B.ValidCid(cid)
    if not cid or not B.Ready then return false, 'not_ready' end
    local acc = B.EnsureFor(cid)
    if not acc then return false, 'account_not_found' end
    return B.Credit(acc.id, amount, 'deposit_ext', reason or invoker(), invoker():upper():sub(1, 32), '')
end)

--- Belastung des Girokontos. Rueckgabe: true, Saldo | false, Grund (insufficient_funds | account_frozen ...)
exports('Charge', function(cid, amount, reason, allowFrozen)
    cid = B.ValidCid(cid)
    if not cid or not B.Ready then return false, 'not_ready' end
    local acc = B.GetPersonal(cid)
    if not acc then return false, 'account_not_found' end
    return B.Debit(acc.id, amount, 'charge_ext', reason or invoker(), invoker():upper():sub(1, 32), '', { allowFrozen = allowFrozen == true })
end)

--- Zuerst Konto, sonst Bargeld. Rueckgabe: true, 'bank'|'cash' | false, Grund
exports('ChargeOrCash', function(src, amount, reason)
    src = tonumber(src)
    local cid = B.Cid(src)
    if not cid then return false, 'not_loaded' end
    local acc = B.Ready and B.GetPersonal(cid)
    if acc and not acc.frozen and acc.balance >= (RM.V.Int(amount, 1) or math.huge) then
        local ok = B.Debit(acc.id, amount, 'charge_ext', reason or invoker(), invoker():upper():sub(1, 32), cid)
        if ok then return true, 'bank' end
    end
    local okC, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason or invoker())
    if okC then return true, 'cash' end
    return false, why or 'insufficient_funds'
end)

--- Lohn aus dem Job-Creator: true = aufs Konto gebucht, false = bitte bar auszahlen
exports('PaySalary', function(src, amount, reason)
    src = tonumber(src)
    local cid = B.Cid(src)
    if not cid or not B.Ready then return false end
    local acc = B.GetPersonal(cid)
    if not acc or not acc.salary_to_bank then return false end
    local ok = B.Credit(acc.id, amount, 'salary', reason or 'Lohn', 'LOHN', '')
    return ok == true
end)

--- Ueberweisung Girokonto -> beliebiges Konto (ohne Gebuehr; z.B. Auktionserloese, Mieten)
exports('TransferToNumber', function(fromCid, toNumber, amount, memo)
    local from = B.ValidCid(fromCid) and B.GetPersonal(fromCid)
    local to = B.GetAccountByNumber(toNumber)
    if not from or not to then return false, 'account_not_found' end
    return B.Move(from.id, to.id, amount, 0, memo or invoker(), '', nil)
end)

--- Gutschrift auf ein beliebiges Konto per Nummer (Subventionen, Auszahlungen). Rueckgabe: true, Saldo | false, Grund
exports('DepositToNumber', function(number, amount, reason)
    if not B.Ready then return false, 'not_ready' end
    local acc = B.GetAccountByNumber(number)
    if not acc then return false, 'account_not_found' end
    return B.Credit(acc.id, amount, 'deposit_ext', reason or invoker(), invoker():upper():sub(1, 32), '')
end)

--- Oeffentliche Kontodaten ohne Saldo (fuer Pruefungen anderer Module)
exports('GetAccountInfo', function(number)
    local acc = B.Ready and B.GetAccountByNumber(number)
    if not acc then return nil end
    return { number = acc.number, label = acc.label, kind = acc.kind, frozen = acc.frozen }
end)

--- Inhaber eines persoenlichen Girokontos (z. B. Erben per Kontonummer in rm_church_legacy). Firmenkonten: nil
exports('GetPersonalOwner', function(number)
    local acc = B.Ready and B.GetAccountByNumber(number)
    if not acc or acc.kind ~= 'personal' or type(acc.personal_owner) ~= 'string' or acc.personal_owner == '' then return nil end
    return acc.personal_owner
end)

exports('IsFrozen', function(cid)
    local acc = B.ValidCid(cid) and B.GetPersonal(cid)
    return acc ~= nil and acc.frozen
end)

exports('GetCreditScore', function(cid)
    if not B.ValidCid(cid) then return C.Score.Start end
    return B.GetScore(cid)
end)

exports('HasDefaultedLoan', function(cid)
    if not B.ValidCid(cid) then return false end
    return (MySQL.scalar.await("SELECT 1 FROM rm_bank_loans WHERE cid = ? AND status = 'default' LIMIT 1", { cid })) ~= nil
end)

exports('GetReserve', function() return B.Ready and B.ReserveBalance() or 0 end)
exports('AddReserve', function(amount, reason) return B.ReserveAdd(amount, (reason or 'ext') .. '@' .. invoker()) end)
--- Fuer Bankueberfaelle (rm_justice_crime): entnimmt hoechstens den Bestand. Rueckgabe: true, Betrag | false, Grund
exports('TakeReserve', function(amount, reason)
    amount = RM.V.Int(amount, 1, 1000000000)
    if not amount then return false, 'invalid_amount' end
    local ok, why = B.ReserveTake(amount, (reason or 'ext') .. '@' .. invoker())
    if not ok then return false, why end
    return true, amount
end)
