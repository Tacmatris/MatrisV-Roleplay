--[[
    rm_banking :: server/vault.lua
    Schliessfaecher (Miete vom Girokonto), Tresor je Filiale (bank.vault_open mit Gegenzeichnung),
    Kontosperre (economy.freeze_account), Kontosuche fuer Kassierer, Sparzinsen.
    Lager sind "managed": Nur rm_banking oeffnet sie nach eigener Pruefung (Bridge prueft zusaetzlich den Abstand).
]]

local B = Bank
local C = Config
local BL = BankLogic
local BX = C.Boxes

local function boxStash(id) return 'bank_box_' .. tostring(id) end
local function vaultStash(bankId) return 'bank_vault_' .. bankId end

local function getBox(bankId, cid)
    local r = MySQL.single.await("SELECT id, bank, cid, paid_until, status FROM rm_bank_boxes WHERE bank = ? AND cid = ?", { bankId, cid })
    if r then
        r.id = math.tointeger(r.id) or r.id
        r.paid_until = B.Int(r.paid_until)
    end
    return r
end

local function boxView(box, now)
    if not box or box.status ~= 'active' then return nil end
    return { id = box.id, paidUntil = box.paid_until, state = BL.BoxState(box.paid_until, now, BX.GraceDays) }
end

B.OverviewParts.boxes = function(_, cid, bankId)
    if not BX.Enabled then return { enabled = false } end
    local now = os.time()
    local rows = MySQL.query.await("SELECT id, bank, cid, paid_until, status FROM rm_bank_boxes WHERE cid = ? AND status = 'active'", { cid }) or {}
    local list, here = {}, nil
    for _, r in ipairs(rows) do
        r.id = math.tointeger(r.id) or r.id
        r.paid_until = B.Int(r.paid_until)
        local v = boxView(r, now)
        v.bank = r.bank
        v.bankLabel = (C.Banks[r.bank] or {}).label or r.bank
        list[#list + 1] = v
        if r.bank == bankId then here = v end
    end
    return { enabled = true, rent = BX.WeeklyRent, maxWeeks = BX.MaxPrepayWeeks, graceDays = BX.GraceDays, list = list, here = here }
end

local function registerBox(box)
    local bank = C.Banks[box.bank]
    return RM.SafeExport('rm_core_bridge', 'RegisterStash', false, boxStash(box.id), {
        label = ('Schliessfach %s'):format(bank.label):sub(1, 48), slots = BX.Slots, maxWeight = BX.MaxWeight,
        -- am Schliessfachraum und am Schalter oeffenbar (die Bridge prueft den Abstand zu einem der Punkte)
        coords = { bank.boxes or bank.desk, bank.desk }, radius = math.max(C.BoxRadius, C.DeskRadius), managed = true,
    })
end

B.Callback('boxRent', function(src, weeks)
    if not BX.Enabled then return false, 'disabled' end
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    weeks = RM.V.Int(weeks, 1, BX.MaxPrepayWeeks)
    if not weeks then return false, 'invalid_weeks' end
    local cid = B.Cid(src)
    return RM.WithLock('bank:box:' .. bankId .. ':' .. cid, function()
        local now = os.time()
        local box = getBox(bankId, cid)
        local current = (box and box.status == 'active') and box.paid_until or 0
        local newUntil, perr = BL.BoxPrepay(current, now, weeks, BX.MaxPrepayWeeks)
        if not newUntil then return false, perr end
        local acc = B.GetPersonal(cid)
        if not acc then return false, 'account_not_found' end
        local cost = BX.WeeklyRent * weeks
        local ok, res = B.PayToReserve(acc.id, cost, 'box_rent', ('Schliessfach %s'):format(C.Banks[bankId].label), cid)
        if not ok then return false, res end
        if box then
            MySQL.update.await("UPDATE rm_bank_boxes SET paid_until = ?, status = 'active' WHERE id = ?", { newUntil, box.id })
        else
            MySQL.insert.await("INSERT INTO rm_bank_boxes (bank, cid, paid_until, status) VALUES (?, ?, ?, 'active')", { bankId, cid, newUntil })
        end
        B.Audit(src, 'box_rent', { bank = bankId, weeks = weeks, cost = cost })
        return true, B.Overview(src, bankId)
    end)
end, { rate = 4, window = 10000 })

B.Callback('boxOpen', function(src)
    if not BX.Enabled then return false, 'disabled' end
    local bankId = B.BankAt(src, 'boxes', C.BoxRadius) or B.BankAt(src, 'desk', C.DeskRadius)
    if not bankId then return false, 'not_at_bank' end
    local box = getBox(bankId, B.Cid(src))
    if not box or box.status ~= 'active' then return false, 'no_box' end
    if BL.BoxState(box.paid_until, os.time(), BX.GraceDays) == 'locked' then return false, 'box_locked' end
    registerBox(box)
    local ok, why = RM.SafeExport('rm_core_bridge', 'OpenStash', false, src, boxStash(box.id), { managed = true })
    if not ok then return false, why == 'too_far' and 'not_at_boxes' or (why or 'open_failed') end
    B.Audit(src, 'box_open', { bank = bankId, box = box.id })
    return true
end, { rate = 4, window = 10000 })

B.Callback('boxClose', function(src)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local cid = B.Cid(src)
    local box = getBox(bankId, cid)
    if not box or box.status ~= 'active' then return false, 'no_box' end
    registerBox(box)
    local items = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, 'rm_' .. boxStash(box.id))
    if type(items) ~= 'table' then return false, 'inventory_unavailable' end -- im Zweifel nicht schliessen
    if next(items) ~= nil then return false, 'box_not_empty' end
    MySQL.update.await("UPDATE rm_bank_boxes SET status = 'closed', paid_until = 0 WHERE id = ?", { box.id })
    B.Audit(src, 'box_closed', { bank = bankId, box = box.id })
    return true, B.Overview(src, bankId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Tresor
---------------------------------------------------------------------------
local function registerVaults()
    for id, b in pairs(C.Banks) do
        RM.SafeExport('rm_core_bridge', 'RegisterStash', false, vaultStash(id), {
            label = ('Tresor %s'):format(b.label):sub(1, 48), slots = C.Vault.Slots, maxWeight = C.Vault.MaxWeight,
            coords = b.vault, radius = C.VaultRadius, managed = true,
        })
    end
end
B.On('ready', registerVaults) -- nach einem ox-Neustart meldet die Bridge die Lager selbst erneut an

local function openVault(src, bankId, token)
    local b = C.Banks[bankId]
    if not RM.IsNear(src, b.vault, C.VaultRadius + 0.5) then return false, 'not_at_vault' end
    local ok, why = B.Use(src, 'bank.vault_open', { coords = b.vault, signoffToken = token })
    if not ok then return false, why end
    local okO, whyO = RM.SafeExport('rm_core_bridge', 'OpenStash', false, src, vaultStash(bankId), { managed = true })
    if not okO then return false, whyO or 'open_failed' end
    B.Audit(src, 'vault_open', { bank = bankId }, 2)
    return true
end

B.SignoffHandlers.vault = function(s, rsrc, token)
    local ok, why = openVault(rsrc, s.data.bank, token)
    if not ok then RM.Notify(rsrc, 'Tresor nicht geoeffnet: ' .. tostring(why), 'error') end
end

B.Callback('vaultOpen', function(src)
    local bankId, b = B.BankAt(src, 'vault', C.VaultRadius)
    if not bankId then return false, 'not_at_vault' end
    local ok, why = B.Has(src, 'bank.vault_open', { coords = b.vault })
    if ok then return openVault(src, bankId, nil) end
    if why == 'signoff_required' then
        local okS, res = B.RequestSignoff(src, 'bank.vault_open', 'vault', { bank = bankId }, ('Tresor %s oeffnen'):format(b.label),
            { coords = b.vault })
        if not okS then return false, res end
        return false, 'signoff_requested'
    end
    return false, why
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Kassierer: Kontosuche, Reserve (bank.manage)
---------------------------------------------------------------------------
B.Callback('lookup', function(src, number)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local teller = B.Has(src, 'bank.teller', { coords = C.Banks[bankId].desk })
    local manage = B.Has(src, 'bank.manage', {})
    local freeze = B.CanOrSignoff(src, 'economy.freeze_account', {})
    if not teller and not manage and not freeze then return false, 'no_capability' end
    local acc = B.GetAccountByNumber(number)
    if not acc then return false, 'account_not_found' end
    local members = B.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_bank_members WHERE account_id = ?', { acc.id }))
    B.Audit(src, 'lookup', { number = acc.number }, 0)
    return true, {
        number = acc.number, label = acc.label, kind = acc.kind, frozen = acc.frozen, frozenReason = acc.frozen_reason,
        members = members, balance = manage and acc.balance or nil, homeBank = acc.home_bank,
    }
end, { rate = 8, window = 10000 })

B.Callback('reserve', function(src)
    if not B.Has(src, 'bank.manage', {}) then return false, 'no_capability' end
    local rows = MySQL.query.await('SELECT delta, balance_after, reason, UNIX_TIMESTAMP(created_at) AS at FROM rm_bank_reserve_tx ORDER BY id DESC LIMIT 40') or {}
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = { delta = B.Int(r.delta), balance = B.Int(r.balance_after), reason = r.reason, at = B.Int(r.at) } end
    local stats = MySQL.single.await([[SELECT COALESCE(SUM(balance),0) AS deposits, COUNT(*) AS accounts FROM rm_bank_accounts WHERE closed = 0]]) or {}
    local loans = MySQL.single.await([[SELECT COALESCE(SUM(total_due - paid),0) AS open, COUNT(*) AS n FROM rm_bank_loans WHERE status IN ('active','default')]]) or {}
    return true, { balance = B.ReserveBalance(), rows = out, deposits = B.Int(stats.deposits), accounts = B.Int(stats.accounts),
        loansOpen = B.Int(loans.open), loans = B.Int(loans.n) }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Kontosperre
---------------------------------------------------------------------------
local function setFrozen(src, acc, frozen, reason, token)
    local ok, why = B.Use(src, 'economy.freeze_account', { signoffToken = token })
    if not ok then return false, why end
    local n = MySQL.update.await('UPDATE rm_bank_accounts SET frozen = ?, frozen_reason = ? WHERE id = ? AND frozen = ?',
        { frozen and 1 or 0, frozen and (reason or '') or '', acc.id, frozen and 0 or 1 })
    if n ~= 1 then return false, frozen and 'already_frozen' or 'not_frozen' end
    B.Audit(src, frozen and 'account_frozen' or 'account_unfrozen', { number = acc.number, reason = reason }, 2)
    for _, m in ipairs(MySQL.query.await('SELECT cid FROM rm_bank_members WHERE account_id = ?', { acc.id }) or {}) do
        local s = B.SrcOf(m.cid)
        if s then
            RM.Notify(s, frozen and ('Konto %s wurde gesperrt: %s'):format(acc.number, reason or '-') or ('Konto %s ist wieder freigegeben.'):format(acc.number),
                frozen and 'error' or 'success', 9000)
        end
    end
    TriggerEvent('rm_banking:accountFrozen', acc.number, acc.owner_cid, frozen, reason)
    return true
end

B.SignoffHandlers.freeze = function(s, rsrc, token)
    local acc = B.GetAccountByNumber(s.data.number)
    if not acc then return end
    local ok, why = setFrozen(rsrc, acc, s.data.frozen, s.data.reason, token)
    RM.Notify(rsrc, ok and (s.data.frozen and 'Konto gesperrt.' or 'Konto freigegeben.') or ('Fehlgeschlagen: ' .. tostring(why)), ok and 'success' or 'error')
end

B.Callback('freeze', function(src, number, frozen, reason)
    frozen = RM.V.Bool(frozen)
    if frozen == nil then return false, 'invalid_input' end
    reason = RM.V.Text(reason, C.Freeze.ReasonMax) or ''
    if frozen and #reason < 4 then return false, 'reason_required' end
    local acc = B.GetAccountByNumber(number)
    if not acc then return false, 'account_not_found' end
    if acc.frozen == frozen then return false, frozen and 'already_frozen' or 'not_frozen' end
    if acc.owner_cid == B.Cid(src) then return false, 'self_approval' end
    local ok, why = B.Has(src, 'economy.freeze_account', {})
    if ok then return setFrozen(src, acc, frozen, reason, nil) end
    if why == 'signoff_required' then
        local okS, res = B.RequestSignoff(src, 'economy.freeze_account', 'freeze', { number = acc.number, frozen = frozen, reason = reason },
            ('Konto %s %s: %s'):format(acc.number, frozen and 'sperren' or 'freigeben', reason ~= '' and reason or '-'))
        if not okS then return false, res end
        return false, 'signoff_requested'
    end
    return false, why
end, { rate = 3, window = 10000 })

exports('FreezeAccount', function(number, frozen, reason)
    local acc = B.GetAccountByNumber(number)
    if not acc then return false, 'account_not_found' end
    MySQL.update.await('UPDATE rm_bank_accounts SET frozen = ?, frozen_reason = ? WHERE id = ?',
        { frozen and 1 or 0, frozen and (RM.V.Text(reason, 120) or '') or '', acc.id })
    B.Audit(nil, frozen and 'account_frozen' or 'account_unfrozen', { number = acc.number, by = GetInvokingResource() }, 2)
    return true
end)

---------------------------------------------------------------------------
-- Sparzinsen (woechentlich, aus der Reserve)
---------------------------------------------------------------------------
local IN = C.Interest

local function payInterest(now)
    local total = B.Int(MySQL.scalar.await([[SELECT COALESCE(SUM(FLOOR(LEAST(balance, ?) * ? / 10000)), 0)
        FROM rm_bank_accounts WHERE closed = 0 AND frozen = 0 AND balance > 0]], { IN.MaxBalance, IN.RateBp }))
    if total <= 0 then return 0 end
    local reserve = B.ReserveBalance()
    local rate = IN.RateBp
    if reserve < total * 2 then
        -- Reserve knapp: Zinsen halbieren bzw. aussetzen (Reserve geht vor)
        if reserve < total then
            RM.Log('WARN', 'Sparzinsen ausgesetzt: Reserve %s reicht nicht (%s).', B.Money(reserve), B.Money(total))
            return 0
        end
        rate = rate // 2
        total = total // 2
        if rate <= 0 or total <= 0 then return 0 end
    end
    local ok = B.ReserveTake(total, 'interest')
    if not ok then return 0 end
    local okT = MySQL.transaction.await({
        { query = [[INSERT INTO rm_bank_tx (account_id, delta, balance_after, kind, memo, counterparty, actor_cid)
            SELECT id, FLOOR(LEAST(balance, ?) * ? / 10000), balance + FLOOR(LEAST(balance, ?) * ? / 10000), 'interest', 'Sparzinsen', 'BANK', ''
            FROM rm_bank_accounts WHERE closed = 0 AND frozen = 0 AND balance > 0 AND FLOOR(LEAST(balance, ?) * ? / 10000) > 0]],
            values = { IN.MaxBalance, rate, IN.MaxBalance, rate, IN.MaxBalance, rate } },
        { query = [[UPDATE rm_bank_accounts SET balance = balance + FLOOR(LEAST(balance, ?) * ? / 10000)
            WHERE closed = 0 AND frozen = 0 AND balance > 0]], values = { IN.MaxBalance, rate } },
    })
    if not okT then
        B.ReserveAdd(total, 'interest_refund')
        return 0
    end
    MySQL.insert.await('INSERT INTO rm_bank_kv (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { 'last_interest', tostring(now) })
    RM.Log('INFO', 'Sparzinsen gezahlt: %s', B.Money(total))
    return total
end

B.On('tick', function(now)
    if not IN.Enabled or not B.Due('interest_check', 3600, now) then return end
    local last = tonumber(MySQL.scalar.await("SELECT v FROM rm_bank_kv WHERE k = 'last_interest'"))
    if not last then
        MySQL.insert.await("INSERT IGNORE INTO rm_bank_kv (k, v) VALUES ('last_interest', ?)", { tostring(now) })
        return
    end
    if now - last < IN.IntervalDays * 86400 then return end
    RM.WithLock('bank:interest', payInterest, now)
end)
