--[[
    rm_banking :: server/accounts.lua
    Schalter: Uebersicht, Ein-/Auszahlung, Ueberweisung, Kontoauszug, Gemeinschaftskonten, Schecks.
    Alle Handlungen nur am Schalter einer Filiale (Abstand serverseitig).
]]

local B = Bank
local C = Config
local BL = BankLogic

B.OverviewParts = B.OverviewParts or {}

---------------------------------------------------------------------------
-- Tageswerte
---------------------------------------------------------------------------
local function usedToday(cid, kind)
    return B.Int(MySQL.scalar.await([[SELECT COALESCE(-SUM(delta), 0) FROM rm_bank_tx
        WHERE actor_cid = ? AND kind = ? AND created_at >= CURDATE()]], { cid, kind }))
end

local function countToday(cid, kind)
    return B.Int(MySQL.scalar.await([[SELECT COUNT(*) FROM rm_bank_tx
        WHERE actor_cid = ? AND kind = ? AND created_at >= CURDATE()]], { cid, kind }))
end

local function dailyLimit(bankId, src)
    return B.TellerPresent(bankId, src) and C.Cash.DailyWithdrawTeller or C.Cash.DailyWithdraw
end

---------------------------------------------------------------------------
-- Uebersicht
---------------------------------------------------------------------------
local function membersOf(accId)
    local rows = MySQL.query.await('SELECT cid, role, can_withdraw FROM rm_bank_members WHERE account_id = ? ORDER BY role DESC, added_at', { accId }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local s = B.SrcOf(r.cid)
        out[#out + 1] = { cid = r.cid, role = r.role, canWithdraw = r.can_withdraw == 1 or r.can_withdraw == true,
            name = s and B.Name(s) or nil, online = s ~= nil }
    end
    return out
end

local function chequeItems(src, cid)
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Cheques.Item, { type = C.Cheques.Type }) or {}) do
        local d = e.doc or {}
        local data = type(d.data) == 'table' and d.data or {}
        out[#out + 1] = {
            slot = e.slot, serial = d.serial, status = e.status, amount = B.Int(data.amount), from = data.from,
            payee = (d.holder ~= '' and d.holder) or 'Ueberbringer', issuer = d.issuer, mine = d.issuer_cid == cid,
            validUntil = B.Int(d.valid_until),
        }
    end
    return out
end

function B.Overview(src, bankId)
    local cid = B.Cid(src)
    B.EnsurePersonal(cid, B.Name(src), bankId)
    local accounts = {}
    for _, a in ipairs(B.AccountsOf(cid)) do
        accounts[#accounts + 1] = {
            number = a.number, kind = a.kind, label = a.label, balance = a.balance, frozen = a.frozen,
            frozenReason = a.frozen_reason, role = a.role, canWithdraw = a.can_withdraw,
            salaryToBank = a.kind == 'personal' and a.salary_to_bank or nil,
            members = (a.kind == 'shared' and a.role == 'owner') and membersOf(a.id) or nil,
        }
    end
    local bank = C.Banks[bankId]
    local data = {
        bank = { id = bankId, label = bank.label },
        me = { cid = cid, name = B.Name(src) },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'),
        accounts = accounts,
        limits = {
            withdrawDaily = dailyLimit(bankId, src), withdrawUsed = usedToday(cid, 'cash_out'), maxDeposit = C.Cash.MaxDeposit,
            transferFeeBp = C.Transfer.FeeBp, transferFeeMin = C.Transfer.FeeMin, transferFeeMax = C.Transfer.FeeMax,
            transferMax = C.Transfer.MaxAmount, transfersLeft = math.max(0, C.Transfer.DailyCount - countToday(cid, 'transfer_out')),
            chequeMin = C.Cheques.MinAmount, chequeMax = C.Cheques.MaxAmount, chequeFee = C.Cheques.Fee,
            maxShared = C.Accounts.MaxSharedPerChar,
        },
        cheques = chequeItems(src, cid),
        flags = {
            teller = B.Has(src, 'bank.teller', { coords = bank.desk }) == true,
            loanApprove = B.Has(src, 'bank.loan_approve', {}) == true,
            manage = B.Has(src, 'bank.manage', {}) == true,
            vault = B.CanOrSignoff(src, 'bank.vault_open', { coords = bank.vault }),
            freeze = B.CanOrSignoff(src, 'economy.freeze_account', {}),
        },
        tellerPresent = B.TellerPresent(bankId, src),
    }
    for key, fn in pairs(B.OverviewParts) do
        local ok, part = pcall(fn, src, cid, bankId)
        if ok then data[key] = part else RM.Log('ERROR', 'rm_banking Uebersicht %s: %s', key, tostring(part)) end
    end
    return data
end

B.Callback('open', function(src)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    return true, B.Overview(src, bankId)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Bargeld
---------------------------------------------------------------------------
B.Callback('deposit', function(src, number, amount)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    amount = RM.V.Int(amount, 1, C.Cash.MaxDeposit)
    if not amount then return false, 'invalid_amount' end
    local acc, err = B.AccountFor(src, number, false)
    if not acc then return false, err end
    local cid = B.Cid(src)
    local okC, whyC = RM.Bridge.RemoveMoney(src, amount, 'cash', 'bank_deposit:' .. acc.number)
    if not okC then return false, whyC == 'insufficient_funds' and 'insufficient_cash' or whyC end
    local ok, res = B.Credit(acc.id, amount, 'cash_in', 'Einzahlung ' .. C.Banks[bankId].label, bankId:upper(), cid)
    if not ok then
        RM.Bridge.AddMoney(src, amount, 'cash', 'refund:bank_deposit')
        return false, res
    end
    B.Audit(src, 'deposit', { account = acc.number, amount = amount, bank = bankId }, amount >= 500000 and 1 or 0)
    return true, B.Overview(src, bankId)
end, { rate = 6, window = 10000 })

B.Callback('withdraw', function(src, number, amount)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    amount = RM.V.Int(amount, 1, C.Cash.DailyWithdrawTeller)
    if not amount then return false, 'invalid_amount' end
    local acc, err = B.AccountFor(src, number, true)
    if not acc then return false, err end
    local cid = B.Cid(src)
    return RM.WithLock('bank:cashout:' .. cid, function()
        local ok, rest = BL.WithinDaily(usedToday(cid, 'cash_out'), dailyLimit(bankId, src), amount)
        if not ok then return false, 'daily_limit', rest end
        local okD, res = B.Debit(acc.id, amount, 'cash_out', 'Auszahlung ' .. C.Banks[bankId].label, bankId:upper(), cid)
        if not okD then return false, res end
        local okM = RM.Bridge.AddMoney(src, amount, 'cash', 'bank_withdraw:' .. acc.number)
        if not okM then
            B.Credit(acc.id, amount, 'refund', 'Rueckbuchung Auszahlung', bankId:upper(), cid)
            return false, 'payout_failed'
        end
        B.Audit(src, 'withdraw', { account = acc.number, amount = amount, bank = bankId }, amount >= 500000 and 1 or 0)
        return true, B.Overview(src, bankId)
    end)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Ueberweisung
---------------------------------------------------------------------------
B.Callback('transfer', function(src, fromNumber, toNumber, amount, memo)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    amount = RM.V.Int(amount, 1, C.Transfer.MaxAmount)
    if not amount then return false, 'invalid_amount' end
    memo = RM.V.Text(memo, C.Transfer.MemoMax) or ''
    local from, err = B.AccountFor(src, fromNumber, true)
    if not from then return false, err end
    local to = B.GetAccountByNumber(toNumber)
    if not to then return false, 'target_account_not_found' end
    if to.id == from.id then return false, 'same_account' end
    local cid = B.Cid(src)
    return RM.WithLock('bank:transfer:' .. cid, function()
        if countToday(cid, 'transfer_out') >= C.Transfer.DailyCount then return false, 'daily_limit' end
        local fee = BL.TransferFee(amount, C.Transfer)
        local ok, res = B.Move(from.id, to.id, amount, fee, memo ~= '' and memo or 'Ueberweisung', cid)
        if not ok then return false, res end
        B.Audit(src, 'transfer', { from = from.number, to = to.number, amount = amount, fee = fee }, amount >= 1000000 and 1 or 0)
        for _, m in ipairs(MySQL.query.await('SELECT cid FROM rm_bank_members WHERE account_id = ?', { to.id }) or {}) do
            local s = B.SrcOf(m.cid)
            if s and s ~= src then
                RM.Notify(s, ('Zahlungseingang auf %s: %s%s'):format(to.number, B.Money(amount), memo ~= '' and (' (' .. memo .. ')') or ''), 'success', 7000)
            end
        end
        return true, B.Overview(src, bankId)
    end)
end, { rate = 5, window = 10000 })

---------------------------------------------------------------------------
-- Kontoauszug
---------------------------------------------------------------------------
B.Callback('statement', function(src, number, beforeId)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local acc, err = B.AccountFor(src, number, false)
    if not acc then return false, err end
    beforeId = RM.V.Int(beforeId, 1) or 0
    local rows = MySQL.query.await([[SELECT id, delta, balance_after, kind, memo, counterparty, UNIX_TIMESTAMP(created_at) AS at
        FROM rm_bank_tx WHERE account_id = ? AND (? = 0 OR id < ?) ORDER BY id DESC LIMIT ?]],
        { acc.id, beforeId, beforeId, C.Accounts.StatementPage }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = { id = math.tointeger(r.id) or r.id, delta = B.Int(r.delta), balance = B.Int(r.balance_after), kind = r.kind,
            memo = r.memo, counter = r.counterparty, at = B.Int(r.at) }
    end
    return true, { number = acc.number, label = acc.label, balance = acc.balance, rows = out, more = #out == C.Accounts.StatementPage }
end, { rate = 8, window = 10000 })

B.Callback('setSalary', function(src, enabled)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    enabled = RM.V.Bool(enabled)
    if enabled == nil then return false, 'invalid_input' end
    local acc = B.GetPersonal(B.Cid(src))
    if not acc then return false, 'account_not_found' end
    MySQL.update.await('UPDATE rm_bank_accounts SET salary_to_bank = ? WHERE id = ?', { enabled and 1 or 0, acc.id })
    return true, B.Overview(src, bankId)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Gemeinschaftskonten
---------------------------------------------------------------------------
B.Callback('sharedCreate', function(src, label)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    label = RM.V.Text(label, C.Accounts.LabelMax)
    if not label or #label < 3 then return false, 'invalid_label' end
    local cid = B.Cid(src)
    return RM.WithLock('bank:shared:' .. cid, function()
        local owned = B.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_bank_accounts WHERE owner_cid = ? AND kind = 'shared' AND closed = 0", { cid }))
        if owned >= C.Accounts.MaxSharedPerChar then return false, 'too_many_accounts' end
        local memberships = B.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_bank_members m JOIN rm_bank_accounts a ON a.id = m.account_id WHERE m.cid = ? AND a.closed = 0', { cid }))
        if memberships >= C.Accounts.MaxMemberships then return false, 'too_many_memberships' end
        local number = B.NewNumber()
        if not number then return false, 'db_error' end
        local id = MySQL.insert.await([[INSERT INTO rm_bank_accounts (number, kind, owner_cid, label, home_bank, salary_to_bank)
            VALUES (?, 'shared', ?, ?, ?, 0)]], { number, cid, label, bankId })
        if not id then return false, 'db_error' end
        MySQL.insert.await("INSERT INTO rm_bank_members (account_id, cid, role, can_withdraw) VALUES (?, ?, 'owner', 1)", { id, cid })
        B.Audit(src, 'account_opened', { number = number, kind = 'shared', label = label })
        return true, B.Overview(src, bankId)
    end)
end, { rate = 3, window = 10000 })

B.Callback('sharedAdd', function(src, number, target, canWithdraw)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local acc, m = B.AccountFor(src, number, false)
    if not acc then return false, m end
    if acc.kind ~= 'shared' then return false, 'not_shared' end
    if m.role ~= 'owner' then return false, 'not_owner' end
    local t, terr = B.Target(src, target, 4.0)
    if not t then return false, terr end
    local tcid = B.Cid(t)
    if B.Membership(acc, tcid) then return false, 'already_member' end
    local members = B.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_bank_members WHERE account_id = ?', { acc.id }))
    if members >= C.Accounts.MaxMembers then return false, 'too_many_members' end
    local tm = B.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_bank_members mm JOIN rm_bank_accounts a ON a.id = mm.account_id WHERE mm.cid = ? AND a.closed = 0', { tcid }))
    if tm >= C.Accounts.MaxMemberships then return false, 'target_too_many_memberships' end
    local cw = canWithdraw == true
    local answer = RM.AskClient(t, 'rm_banking:ask', C.ConsentTimeoutMs, {
        title = 'Gemeinschaftskonto', text = ('%s moechte dich zum Konto "%s" (%s) hinzufuegen%s.'):format(
            B.Name(src), acc.label, acc.number, cw and ' - mit Auszahlungsrecht' or ' - nur Einzahlen/Ansehen'),
    })
    if answer ~= true then return false, 'consent_denied' end
    MySQL.insert.await("INSERT IGNORE INTO rm_bank_members (account_id, cid, role, can_withdraw) VALUES (?, ?, 'member', ?)", { acc.id, tcid, cw and 1 or 0 })
    B.Audit(src, 'member_added', { account = acc.number, member = tcid, withdraw = cw }, 1)
    RM.Notify(t, ('Du bist jetzt Mitglied von "%s" (%s).'):format(acc.label, acc.number), 'success')
    return true, B.Overview(src, bankId)
end, { rate = 3, window = 10000 })

B.Callback('sharedRemove', function(src, number, memberCid)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local acc, m = B.AccountFor(src, number, false)
    if not acc then return false, m end
    if acc.kind ~= 'shared' then return false, 'not_shared' end
    memberCid = B.ValidCid(memberCid)
    if not memberCid then return false, 'invalid_input' end
    local cid = B.Cid(src)
    if memberCid == cid then
        if m.role == 'owner' then return false, 'owner_cannot_leave' end
    elseif m.role ~= 'owner' then
        return false, 'not_owner'
    end
    local n = MySQL.update.await("DELETE FROM rm_bank_members WHERE account_id = ? AND cid = ? AND role <> 'owner'", { acc.id, memberCid })
    if (n or 0) < 1 then return false, 'not_member' end
    B.Audit(src, 'member_removed', { account = acc.number, member = memberCid }, 1)
    return true, B.Overview(src, bankId)
end, { rate = 4, window = 10000 })

B.Callback('sharedClose', function(src, number)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local acc, m = B.AccountFor(src, number, false)
    if not acc then return false, m end
    if acc.kind ~= 'shared' then return false, 'not_shared' end
    if m.role ~= 'owner' then return false, 'not_owner' end
    return RM.WithLock('bank:acc:' .. acc.id, function()
        local n = MySQL.update.await('UPDATE rm_bank_accounts SET closed = 1 WHERE id = ? AND balance = 0 AND closed = 0', { acc.id })
        if n ~= 1 then return false, 'balance_not_zero' end
        MySQL.update.await('DELETE FROM rm_bank_members WHERE account_id = ?', { acc.id })
        B.Audit(src, 'account_closed', { number = acc.number }, 1)
        return true, B.Overview(src, bankId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Schecks (Treuhand: Betrag wird beim Ausstellen vom Konto genommen)
---------------------------------------------------------------------------
local CH = C.Cheques

B.Callback('chequeWrite', function(src, number, amount, payee)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    amount = RM.V.Int(amount, CH.MinAmount, CH.MaxAmount)
    if not amount then return false, 'invalid_amount' end
    local acc, err = B.AccountFor(src, number, true)
    if not acc then return false, err end
    local cid = B.Cid(src)
    local payeeCid, payeeName = '', ''
    if payee and payee ~= false then
        local t, terr = B.Target(src, payee, 4.0)
        if not t then return false, terr end
        payeeCid, payeeName = B.Cid(t), B.Name(t)
    end
    if not RM.SafeExport('rm_core_bridge', 'CanCarryItem', false, src, CH.Item, 1) then return false, 'cannot_carry' end
    return RM.WithLock('bank:cheque:' .. cid, function()
        local open = B.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_bank_cheques WHERE issuer_cid = ? AND status = 'open'", { cid }))
        if open >= CH.MaxOpenPerChar then return false, 'too_many_cheques' end
        local okD, res = B.Debit(acc.id, amount + CH.Fee, 'cheque', 'Scheck (Treuhand)', 'SCHECK', cid)
        if not okD then return false, res end
        local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, CH.Item, {
            type = CH.Type, holder_cid = payeeCid, holder = payeeName ~= '' and payeeName or 'Ueberbringer',
            issuer_cid = cid, issuer = B.Name(src), issuer_job = 'bank', valid_days = CH.ValidDays,
            data = { amount = amount, from = acc.number, bank = bankId },
        }, {
            label = ('Scheck ueber %s'):format(B.Money(amount)),
            description = ('Zahlbar an %s. Ausgestellt von %s (%s), %s.'):format(
                payeeName ~= '' and payeeName or 'den Ueberbringer', B.Name(src), acc.number, C.Banks[bankId].label),
        })
        if not ok then
            B.Credit(acc.id, amount + CH.Fee, 'refund', 'Scheck nicht ausgestellt', 'SCHECK', cid)
            return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
        end
        local okIns = MySQL.insert.await([[INSERT INTO rm_bank_cheques (serial, account_id, amount, issuer_cid, payee_cid, payee_name, valid_until)
            VALUES (?, ?, ?, ?, ?, ?, ?)]], { serial, acc.id, amount, cid, payeeCid, payeeName, os.time() + CH.ValidDays * 86400 })
        if not okIns then
            RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, serial, 'cheque_db_error', src)
            B.Credit(acc.id, amount + CH.Fee, 'refund', 'Scheck nicht ausgestellt', 'SCHECK', cid)
            return false, 'db_error'
        end
        B.ReserveAdd(CH.Fee, 'cheque_fee')
        B.Audit(src, 'cheque_written', { serial = serial, amount = amount, account = acc.number, payee = payeeCid }, amount >= 1000000 and 1 or 0)
        return true, B.Overview(src, bankId)
    end)
end, { rate = 4, window = 10000 })

--- Scheck einloesen (Empfaenger/Ueberbringer) oder zuruecknehmen (Aussteller)
B.Callback('chequeRedeem', function(src, slot)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_input' end
    local cid = B.Cid(src)
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, CH.Item, { type = CH.Type }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'cheque_not_found' end
    local d = entry.doc or {}
    if entry.status == 'forged' or entry.status == 'no_seal' then
        B.Audit(src, 'cheque_forged', { slot = slot, serial = d.serial }, 3)
        return false, 'cheque_forged'
    end
    if entry.status ~= 'valid' and entry.status ~= 'expired' then return false, 'cheque_invalid' end
    local row = MySQL.single.await("SELECT * FROM rm_bank_cheques WHERE serial = ? AND status = 'open'", { d.serial })
    if not row then return false, 'cheque_invalid' end
    local amount = B.Int(row.amount)
    local isIssuer = row.issuer_cid == cid
    if entry.status == 'expired' and not isIssuer then return false, 'cheque_expired' end
    if not isIssuer and row.payee_cid ~= '' and row.payee_cid ~= cid then return false, 'not_payee' end

    -- Ziel bestimmen, bevor das Dokument verbraucht wird
    local targetAcc
    if isIssuer then
        targetAcc = B.GetAccountById(row.account_id)
        if not targetAcc or targetAcc.closed then targetAcc = B.GetPersonal(cid) end
    else
        targetAcc = B.EnsurePersonal(cid, B.Name(src), bankId)
    end
    if not targetAcc then return false, 'account_not_found' end

    -- Atomar: Dokument einloesen (Kopie scheitert hier), dann Scheck-Status
    local okR, whyR = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, src, CH.Item, slot, d.serial, isIssuer and 'cheque_cancel' or 'cheque_paid')
    if not okR then
        if whyR == 'document_not_redeemable' then B.Audit(src, 'cheque_double_redeem', { serial = d.serial }, 3) end
        return false, whyR == 'document_not_redeemable' and 'cheque_invalid' or (whyR or 'cheque_invalid')
    end
    local newStatus = isIssuer and 'cancelled' or 'paid'
    local n = MySQL.update.await("UPDATE rm_bank_cheques SET status = ?, paid_to = ?, settled_at = ? WHERE serial = ? AND status = 'open'",
        { newStatus, cid, os.time(), d.serial })
    if n ~= 1 then
        B.Audit(src, 'cheque_state_conflict', { serial = d.serial }, 3)
        return false, 'cheque_invalid'
    end
    local ok, res = B.Credit(targetAcc.id, amount, isIssuer and 'cheque_cancel' or 'cheque_in',
        isIssuer and 'Scheck zurueckgenommen' or ('Scheck von ' .. tostring(d.issuer or '?')), d.serial:sub(1, 32), cid)
    if not ok then
        RM.Log('ERROR', 'Scheck %s: Gutschrift fehlgeschlagen (%s) - manuell pruefen', d.serial, tostring(res))
        B.Audit(src, 'cheque_credit_failed', { serial = d.serial, amount = amount }, 3)
        return false, 'db_error'
    end
    B.Audit(src, isIssuer and 'cheque_cancelled' or 'cheque_redeemed', { serial = d.serial, amount = amount, to = targetAcc.number })
    if not isIssuer then
        local is = B.SrcOf(row.issuer_cid)
        if is then RM.Notify(is, ('Dein Scheck ueber %s wurde eingeloest.'):format(B.Money(amount)), 'info') end
    end
    return true, B.Overview(src, bankId)
end, { rate = 4, window = 10000 })

-- Abgelaufene Schecks nach 7 Tagen Karenz automatisch an den Aussteller zurueckbuchen (Item wird wertlos)
B.On('tick', function(now)
    if not B.Due('cheque_expiry', 3600, now) then return end -- stuendlich
    local rows = MySQL.query.await("SELECT serial, account_id, amount, issuer_cid FROM rm_bank_cheques WHERE status = 'open' AND valid_until > 0 AND valid_until < ? LIMIT 50",
        { now - 7 * 86400 }) or {}
    for _, r in ipairs(rows) do
        local n = MySQL.update.await("UPDATE rm_bank_cheques SET status = 'cancelled', settled_at = ? WHERE serial = ? AND status = 'open'", { now, r.serial })
        if n == 1 then
            RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, r.serial, 'cheque_expired_refund', nil)
            local acc = B.GetAccountById(r.account_id)
            if not acc or acc.closed then acc = B.EnsureFor(r.issuer_cid) end
            if acc then B.Credit(acc.id, B.Int(r.amount), 'cheque_cancel', 'Scheck verfallen', r.serial:sub(1, 32), '') end
        end
    end
end)
