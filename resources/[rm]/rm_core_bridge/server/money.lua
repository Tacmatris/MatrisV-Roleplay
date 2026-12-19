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

local function ledger(cid, currency, delta, balance, reason)
    if Ledger then
        Ledger.Push({ cid, currency, delta, balance or 0, cleanReason(reason), Bridge.InvokingResource() })
    end
end

function Bridge.GetMoney(src, currency)
    currency = validCurrency(currency)
    if not currency or not Bridge.Players[src] then return 0 end
    return Bridge.Adapter.getMoney(src, currency)
end

function Bridge.AddMoney(src, amount, currency, reason)
    local p = Bridge.Players[src]
    if not p then return false, 'not_loaded' end
    currency = validCurrency(currency)
    if not currency then return false, 'invalid_currency' end
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not amount then
        Bridge.Audit(src, 'security', 'money_invalid_amount', { op = 'add', resource = Bridge.InvokingResource() }, 2)
        return false, 'invalid_amount'
    end
    local ok, balance = Bridge.Adapter.addMoney(src, amount, currency, reason)
    if not ok then return false, 'adapter_failed' end
    ledger(p.cid, currency, amount, balance, reason)
    TriggerClientEvent('rm:moneyChanged', src, currency, balance)
    return true, balance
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
function Bridge.AddMoneyOffline(cid, amount, currency, reason)
    cid = tostring(cid or '')
    if cid == '' then return false, 'invalid_cid' end
    currency = validCurrency(currency)
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not currency or not amount then return false, 'invalid_amount' end
    local online = Bridge.CidToSrc[cid]
    if online then return Bridge.AddMoney(online, amount, currency, reason) end
    local ok = Bridge.Adapter.addMoneyOffline(cid, amount, currency)
    if ok then ledger(cid, currency, amount, -1, 'offline:' .. tostring(reason)) end
    return ok == true, ok and nil or 'adapter_failed'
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
