-- Konto-Speicher: MySQL (oxmysql) oder Resource-KVP.
-- Ein Konto: { identifier, license, discord, fivem, steam, name, coins, last_seen }
-- Alle ID-Felder werden MIT Präfix gespeichert (z. B. "discord:1234").

Storage = { mode = 'kvp' }

local ID_FIELDS = { 'license', 'discord', 'fivem', 'steam' }
Storage.ID_FIELDS = ID_FIELDS

local function clampCoins(value)
    value = math.floor(tonumber(value) or 0)
    if value < 0 then return 0 end
    if value > Config.MaxCoins then return Config.MaxCoins end
    return value
end
Storage.clampCoins = clampCoins

--------------------------------------------------------------------------------
-- MySQL
--------------------------------------------------------------------------------
local Sql = {}
local T = Config.AccountsTable

local function sqlCall(fn, query, params)
    local p = promise.new()
    local done = false
    local ox = exports.oxmysql
    local ok, err = pcall(function()
        ox[fn](ox, query, params or {}, function(result)
            if done then return end
            done = true
            p:resolve(result)
        end)
    end)
    if not ok then
        print(('^1[NX-Coinshop] MySQL-Fehler: %s^0'):format(err))
        return nil
    end
    SetTimeout(10000, function()
        if done then return end
        done = true
        print('^1[NX-Coinshop] MySQL-Abfrage hat nicht geantwortet (Timeout).^0')
        p:resolve(nil)
    end)
    return Citizen.Await(p)
end

local function normalizeRow(row)
    if not row then return nil end
    row.coins = tonumber(row.coins) or 0
    return row
end

function Sql.init()
    sqlCall('query', ([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `identifier` VARCHAR(80) NOT NULL,
            `license` VARCHAR(80) NULL,
            `discord` VARCHAR(40) NULL,
            `fivem` VARCHAR(40) NULL,
            `steam` VARCHAR(40) NULL,
            `name` VARCHAR(64) NULL,
            `coins` BIGINT NOT NULL DEFAULT 0,
            `last_seen` INT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`),
            INDEX `idx_license` (`license`),
            INDEX `idx_discord` (`discord`),
            INDEX `idx_fivem` (`fivem`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]]):format(T))
end

function Sql.get(identifier)
    return normalizeRow(sqlCall('single', ('SELECT * FROM `%s` WHERE `identifier` = ?'):format(T), { identifier }))
end

function Sql.create(acc)
    sqlCall('insert', ('INSERT INTO `%s` (`identifier`,`license`,`discord`,`fivem`,`steam`,`name`,`coins`,`last_seen`) VALUES (?,?,?,?,?,?,?,?)'):format(T), {
        acc.identifier, acc.license, acc.discord, acc.fivem, acc.steam, acc.name, clampCoins(acc.coins), acc.last_seen
    })
    return Sql.get(acc.identifier)
end

function Sql.updateIdentity(acc)
    sqlCall('update', ('UPDATE `%s` SET `license`=?,`discord`=?,`fivem`=?,`steam`=?,`name`=?,`last_seen`=? WHERE `identifier`=?'):format(T), {
        acc.license, acc.discord, acc.fivem, acc.steam, acc.name, acc.last_seen, acc.identifier
    })
end

function Sql.delete(identifier)
    sqlCall('update', ('DELETE FROM `%s` WHERE `identifier` = ?'):format(T), { identifier })
end

function Sql.setCoins(identifier, amount)
    sqlCall('update', ('UPDATE `%s` SET `coins` = ? WHERE `identifier` = ?'):format(T), { clampCoins(amount), identifier })
    local acc = Sql.get(identifier)
    return acc and acc.coins or nil
end

function Sql.addCoins(identifier, delta)
    sqlCall('update', ('UPDATE `%s` SET `coins` = LEAST(?, GREATEST(0, `coins` + ?)) WHERE `identifier` = ?'):format(T), {
        Config.MaxCoins, math.floor(delta), identifier
    })
    local acc = Sql.get(identifier)
    return acc and acc.coins or nil
end

function Sql.trySpend(identifier, amount)
    local affected = sqlCall('update', ('UPDATE `%s` SET `coins` = `coins` - ? WHERE `identifier` = ? AND `coins` >= ?'):format(T), {
        amount, identifier, amount
    })
    local acc = Sql.get(identifier)
    return (tonumber(affected) or 0) > 0, acc and acc.coins or 0
end

function Sql.findByIds(ids)
    local where, params = { '`identifier` IN (?,?,?,?)' }, {}
    local list = {}
    for _, f in ipairs(ID_FIELDS) do list[#list + 1] = ids[f] or '' end
    for _, v in ipairs(list) do params[#params + 1] = v end
    for _, f in ipairs(ID_FIELDS) do
        if ids[f] then
            where[#where + 1] = ('`%s` = ?'):format(f)
            params[#params + 1] = ids[f]
        end
    end
    local rows = sqlCall('query', ('SELECT * FROM `%s` WHERE %s'):format(T, table.concat(where, ' OR ')), params) or {}
    for _, r in ipairs(rows) do normalizeRow(r) end
    return rows
end

function Sql.search(field, value, limit)
    limit = limit or 25
    local rows
    if field == 'name' then
        rows = sqlCall('query', ('SELECT * FROM `%s` WHERE `name` LIKE ? ORDER BY `last_seen` DESC LIMIT %d'):format(T, limit), { '%' .. value .. '%' })
    elseif field == 'identifier' then
        rows = sqlCall('query', ('SELECT * FROM `%s` WHERE `identifier` = ? LIMIT %d'):format(T, limit), { value })
    else
        rows = sqlCall('query', ('SELECT * FROM `%s` WHERE `%s` = ? OR `identifier` = ? LIMIT %d'):format(T, field, limit), { value, value })
    end
    rows = rows or {}
    for _, r in ipairs(rows) do normalizeRow(r) end
    return rows
end

function Sql.top(limit)
    local rows = sqlCall('query', ('SELECT * FROM `%s` ORDER BY `coins` DESC LIMIT %d'):format(T, limit or 10)) or {}
    for _, r in ipairs(rows) do normalizeRow(r) end
    return rows
end

--------------------------------------------------------------------------------
-- KVP (ohne Datenbank)
--------------------------------------------------------------------------------
local Kvp = {}
local KVP_PREFIX = 'nxcs:acc:'
local cache = {}

local function kvpSave(acc)
    SetResourceKvp(KVP_PREFIX .. acc.identifier, json.encode(acc))
end

local function copy(acc)
    if not acc then return nil end
    local c = {}
    for k, v in pairs(acc) do c[k] = v end
    return c
end

function Kvp.init()
    local handle = StartFindKvp(KVP_PREFIX)
    if handle == -1 then return end
    repeat
        local key = FindKvp(handle)
        if key then
            local raw = GetResourceKvpString(key)
            local ok, acc = pcall(json.decode, raw or '')
            if ok and type(acc) == 'table' and acc.identifier then
                acc.coins = tonumber(acc.coins) or 0
                cache[acc.identifier] = acc
            end
        end
    until not key
    EndFindKvp(handle)
end

function Kvp.get(identifier) return copy(cache[identifier]) end

function Kvp.create(acc)
    local a = copy(acc)
    a.coins = clampCoins(a.coins)
    a.created_at = os.time()
    cache[a.identifier] = a
    kvpSave(a)
    return copy(a)
end

function Kvp.updateIdentity(acc)
    local a = cache[acc.identifier]
    if not a then return end
    for _, f in ipairs(ID_FIELDS) do a[f] = acc[f] end
    a.name = acc.name
    a.last_seen = acc.last_seen
    kvpSave(a)
end

function Kvp.delete(identifier)
    cache[identifier] = nil
    DeleteResourceKvp(KVP_PREFIX .. identifier)
end

function Kvp.setCoins(identifier, amount)
    local a = cache[identifier]
    if not a then return nil end
    a.coins = clampCoins(amount)
    kvpSave(a)
    return a.coins
end

function Kvp.addCoins(identifier, delta)
    local a = cache[identifier]
    if not a then return nil end
    a.coins = clampCoins(a.coins + delta)
    kvpSave(a)
    return a.coins
end

function Kvp.trySpend(identifier, amount)
    local a = cache[identifier]
    if not a or a.coins < amount then return false, a and a.coins or 0 end
    a.coins = a.coins - amount
    kvpSave(a)
    return true, a.coins
end

function Kvp.findByIds(ids)
    local out = {}
    for _, a in pairs(cache) do
        local hit = false
        for _, f in ipairs(ID_FIELDS) do
            if ids[f] and (a[f] == ids[f] or a.identifier == ids[f]) then hit = true break end
        end
        if hit then out[#out + 1] = copy(a) end
    end
    return out
end

function Kvp.search(field, value, limit)
    limit = limit or 25
    local out = {}
    local needle = value:lower()
    for _, a in pairs(cache) do
        local hit
        if field == 'name' then
            hit = a.name and a.name:lower():find(needle, 1, true)
        elseif field == 'identifier' then
            hit = a.identifier == value
        else
            hit = a[field] == value or a.identifier == value
        end
        if hit then out[#out + 1] = copy(a) end
    end
    table.sort(out, function(x, y) return (x.last_seen or 0) > (y.last_seen or 0) end)
    while #out > limit do table.remove(out) end
    return out
end

function Kvp.top(limit)
    local out = {}
    for _, a in pairs(cache) do out[#out + 1] = copy(a) end
    table.sort(out, function(x, y) return x.coins > y.coins end)
    while #out > (limit or 10) do table.remove(out) end
    return out
end

--------------------------------------------------------------------------------
-- Auswahl
--------------------------------------------------------------------------------
local impl = Kvp

function Storage.init()
    local wanted = Config.Database
    if wanted == 'mysql' or wanted == 'auto' then
        local waited = 0
        while GetResourceState('oxmysql') == 'starting' and waited < 10000 do
            Wait(250)
            waited = waited + 250
        end
        if GetResourceState('oxmysql') == 'started' then
            impl = Sql
            Storage.mode = 'mysql'
        elseif wanted == 'mysql' then
            print('^1[NX-Coinshop] Config.Database = "mysql", aber oxmysql läuft nicht! Nutze KVP als Ersatz.^0')
        end
    end
    impl.init()
    print(('^2[NX-Coinshop] Speicher: %s^0'):format(Storage.mode == 'mysql' and 'MySQL (oxmysql)' or 'Resource-KVP'))
end

for _, fn in ipairs({ 'get', 'create', 'updateIdentity', 'delete', 'setCoins', 'addCoins', 'trySpend', 'findByIds', 'search', 'top' }) do
    Storage[fn] = function(...) return impl[fn](...) end
end
