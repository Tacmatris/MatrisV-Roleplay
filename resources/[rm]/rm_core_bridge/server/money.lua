--[[
    rm_core_bridge :: server/money.lua
    Server-autoritative Geld-API (Cent, Integer). Jede Buchung landet im Ledger.
]]

local Ledger

CreateThread(function()
    Ledger = RM.CreateBatchWriter('rm_money_ledger',
        { 'cid', 'currency', 'delta', 'balance_after', 'reason', 'resource' }, 5000, 250)
end)

local function validCurrency(c)
    c = c or 'cash'
    if RM.Contains(Config.Money.Currencies, c) then return c end
    return nil
end

local function cleanReason(r)
    return tostring(r or 'unknown'):gsub('[%c]', ''):sub(1, 128)
end

local function ledger(cid, currency, delta, balance, reason, resource)
    if Ledger then
        Ledger.Push({ cid, currency, delta, balance or 0, cleanReason(reason), resource or Bridge.InvokingResource() })
    end
end

local function formatAmount(cents, currency)
    if currency == 'gold' then return ('%d.%02d Gold'):format(cents // 100, cents % 100) end
    return RM.FormatMoney(cents)
end

function Bridge.GetMoney(src, currency)
    currency = validCurrency(currency)
    if not currency or not Bridge.Players[src] then return 0 end
    return Bridge.Adapter.getMoney(src, currency)
end

local function credit(src, amount, currency, reason, resource)
    local p = Bridge.Players[src]
    if not p then return false, 'not_loaded' end
    currency = validCurrency(currency)
    if not currency then return false, 'invalid_currency' end
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not amount then
        Bridge.Audit(src, 'security', 'money_invalid_amount', { op = 'add', resource = resource or Bridge.InvokingResource() }, 2)
        return false, 'invalid_amount'
    end
    local ok, balance = Bridge.Adapter.addMoney(src, amount, currency, reason)
    if not ok then return false, 'adapter_failed' end
    ledger(p.cid, currency, amount, balance, reason, resource)
    TriggerClientEvent('rm:moneyChanged', src, currency, balance)
    return true, balance
end

function Bridge.AddMoney(src, amount, currency, reason)
    return credit(src, amount, currency, reason)
end

function Bridge.RemoveMoney(src, amount, currency, reason)
    local p = Bridge.Players[src]
    if not p then return false, 'not_loaded' end
    currency = validCurrency(currency)
    if not currency then return false, 'invalid_currency' end
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not amount then
        Bridge.Audit(src, 'security', 'money_invalid_amount', { op = 'remove', resource = Bridge.InvokingResource() }, 2)
        return false, 'invalid_amount'
    end
    local ok, balance = Bridge.Adapter.removeMoney(src, amount, currency, reason)
    if not ok then return false, 'insufficient_funds' end
    ledger(p.cid, currency, -amount, balance, reason)
    TriggerClientEvent('rm:moneyChanged', src, currency, balance)
    return true, balance
end

--- Atomarer Transfer zwischen zwei Online-Spielern (synchron, keine Unterbrechung moeglich).
function Bridge.TransferMoney(fromSrc, toSrc, amount, currency, reason)
    if fromSrc == toSrc then return false, 'same_player' end
    if not Bridge.Players[fromSrc] or not Bridge.Players[toSrc] then return false, 'not_loaded' end
    local ok, err = Bridge.RemoveMoney(fromSrc, amount, currency, reason)
    if not ok then return false, err end
    local ok2, err2 = Bridge.AddMoney(toSrc, amount, currency, reason)
    if not ok2 then
        Bridge.AddMoney(fromSrc, amount, currency, 'refund:' .. tostring(reason))
        return false, err2
    end
    return true
end

--- Gutschrift fuer Offline-Charaktere (z.B. Auktionserloese, Erbschaften). Darf yielden.
--- Adapter mit queueOffline (VORP) schreiben nicht direkt in die Framework-Tabelle: VORP haelt alle
--- Charaktere eines verbundenen Spielers im Speicher und wuerde den Betrag beim Speichern ueberschreiben.
--- Die Gutschrift wird dann in rm_money_pending vorgemerkt und bei der Charakterwahl gebucht.
function Bridge.AddMoneyOffline(cid, amount, currency, reason)
    cid = tostring(cid or '')
    if cid == '' then return false, 'invalid_cid' end
    currency = validCurrency(currency)
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not currency or not amount then return false, 'invalid_amount' end
    local online = Bridge.CidToSrc[cid]
    if online then return Bridge.AddMoney(online, amount, currency, reason) end
    local resource = Bridge.InvokingResource()
    if Bridge.Adapter.queueOffline then
        if not Bridge.Adapter.characterExists(cid) then return false, 'unknown_character' end
        local id = MySQL.insert.await(
            'INSERT INTO rm_money_pending (cid, currency, amount, reason, resource, created_at) VALUES (?, ?, ?, ?, ?, ?)',
            { cid, currency, amount, cleanReason(reason), tostring(resource):sub(1, 64), os.time() })
        if not id or id < 1 then return false, 'adapter_failed' end
        Bridge.Audit(nil, 'economy', 'offline_credit_queued', { cid = cid, amount = amount, currency = currency, reason = cleanReason(reason), resource = resource })
        -- Wurde der Charakter waehrend des Eintrags gewaehlt, sofort buchen statt bis zum naechsten Login zu warten
        local now = Bridge.CidToSrc[cid]
        if now then Bridge.FlushPendingMoney(now, cid) end
        return true
    end
    local ok = Bridge.Adapter.addMoneyOffline(cid, amount, currency)
    if ok then ledger(cid, currency, amount, -1, 'offline:' .. tostring(reason), resource) end
    return ok == true, ok and nil or 'adapter_failed'
end

--- Bucht vorgemerkte Gutschriften auf den gerade gewaehlten Charakter. Darf yielden.
--- Jede Zeile wird erst per DELETE beansprucht (affected == 1) und dann gebucht: zwei gleichzeitige
--- Laeufe koennen dieselbe Zeile so nie doppelt auszahlen. Scheitert die Buchung, kommt die Zeile zurueck.
function Bridge.FlushPendingMoney(src, cid)
    cid = tostring(cid or '')
    local p = Bridge.Players[src]
    if cid == '' or not p or p.cid ~= cid then return 0 end
    local rows = MySQL.query.await(
        'SELECT id, currency, amount, reason, resource, created_at FROM rm_money_pending WHERE cid = ? ORDER BY id LIMIT 200', { cid }) or {}
    local sums, count = {}, 0
    for _, r in ipairs(rows) do
        p = Bridge.Players[src]
        if not p or p.cid ~= cid then break end -- abgemeldet: der Rest bleibt vorgemerkt
        local claimed = MySQL.update.await('DELETE FROM rm_money_pending WHERE id = ?', { r.id })
        if (claimed or 0) == 1 then
            local amount = math.tointeger(tonumber(r.amount)) or 0
            local ok, why = credit(src, amount, r.currency, 'offline:' .. tostring(r.reason), r.resource ~= '' and r.resource or nil)
            if ok then
                sums[r.currency] = (sums[r.currency] or 0) + amount
                count = count + 1
            else
                MySQL.insert.await(
                    'INSERT INTO rm_money_pending (cid, currency, amount, reason, resource, created_at) VALUES (?, ?, ?, ?, ?, ?)',
                    { cid, r.currency, amount, r.reason, r.resource, tonumber(r.created_at) or os.time() })
                Bridge.Audit(src, 'economy', 'offline_credit_retry', { cid = cid, amount = amount, currency = r.currency, why = why }, 2)
                break
            end
        end
    end
    if count > 0 then
        local parts = {}
        for _, c in ipairs(Config.Money.Currencies) do
            if sums[c] then parts[#parts + 1] = formatAmount(sums[c], c) end
        end
        Bridge.Audit(src, 'economy', 'offline_credit_paid', { cid = cid, count = count, sums = sums })
        Bridge.Notify(src, ('Gutschriften waehrend deiner Abwesenheit: %s'):format(table.concat(parts, ', ')), 'success', 8000)
    end
    return count
end

Bridge.Export('GetMoney', Bridge.GetMoney)
Bridge.Export('HasMoney', function(src, amount, currency)
    amount = RM.V.Int(amount, 0)
    return amount ~= nil and Bridge.GetMoney(src, currency) >= amount
end)
Bridge.Export('AddMoney', Bridge.AddMoney)
Bridge.Export('RemoveMoney', Bridge.RemoveMoney)
Bridge.Export('TransferMoney', Bridge.TransferMoney)
Bridge.Export('AddMoneyOffline', Bridge.AddMoneyOffline)
