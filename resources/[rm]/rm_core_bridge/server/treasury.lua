--[[
    rm_core_bridge :: server/treasury.lua
    Stadtkassen. Im Speicher autoritativ, Persistenz mit Sequenznummer.
]]

Bridge.Treasury = {} -- [city] = { label, balance, seq }

local TLedger

function Bridge.LoadTreasury()
    TLedger = RM.CreateBatchWriter('rm_treasury_ledger',
        { 'city', 'delta', 'balance_after', 'reason', 'resource', 'actor_cid' }, 5000, 250)
    for key, label in pairs(Config.Treasury.Cities) do
        MySQL.insert.await('INSERT IGNORE INTO rm_city_treasury (city, label, balance, seq) VALUES (?, ?, ?, 0)',
            { key, label, Config.Treasury.StartBalance })
    end
    local rows = MySQL.query.await('SELECT city, label, balance, seq FROM rm_city_treasury') or {}
    for _, r in ipairs(rows) do
        Bridge.Treasury[r.city] = { label = r.label, balance = math.tointeger(r.balance) or 0, seq = math.tointeger(r.seq) or 0 }
    end
end

local function persist(city, t)
    t.seq = t.seq + 1
    MySQL.update('UPDATE rm_city_treasury SET balance = ?, seq = ? WHERE city = ? AND seq < ?', { t.balance, t.seq, city, t.seq })
end

local function actorCid(actorSrc)
    local p = actorSrc and Bridge.Players[actorSrc]
    return p and p.cid or ''
end

function Bridge.AddCityTreasury(city, amount, reason, actorSrc)
    local t = Bridge.Treasury[city]
    if not t then return false, 'unknown_city' end
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not amount then return false, 'invalid_amount' end
    t.balance = t.balance + amount
    persist(city, t)
    TLedger.Push({ city, amount, t.balance, tostring(reason or ''):sub(1, 128), Bridge.InvokingResource(), actorCid(actorSrc) })
    return true, t.balance
end

function Bridge.RemoveCityTreasury(city, amount, reason, actorSrc, allowNegative)
    local t = Bridge.Treasury[city]
    if not t then return false, 'unknown_city' end
    amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)
    if not amount then return false, 'invalid_amount' end
    if not allowNegative and t.balance < amount then return false, 'insufficient_funds' end
    t.balance = t.balance - amount
    persist(city, t)
    TLedger.Push({ city, -amount, t.balance, tostring(reason or ''):sub(1, 128), Bridge.InvokingResource(), actorCid(actorSrc) })
    return true, t.balance
end

function Bridge.GetCityTreasury(city)
    local t = Bridge.Treasury[city]
    return t and t.balance or nil
end

Bridge.Export('AddCityTreasury', Bridge.AddCityTreasury)
Bridge.Export('RemoveCityTreasury', Bridge.RemoveCityTreasury)
Bridge.Export('GetCityTreasury', Bridge.GetCityTreasury)
Bridge.Export('GetCities', function()
    local out = {}
    for k, t in pairs(Bridge.Treasury) do out[k] = { label = t.label, balance = t.balance } end
    return out
end)
