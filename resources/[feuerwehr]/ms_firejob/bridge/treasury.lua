-- Fraktionskasse. Nur diese Datei kennt die Kassen-Scripts.
Treasury = {}

local function running(name) return GetResourceState(name) == 'started' end

local function society(job)
    local account
    TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, function(found) account = found end)
    return account
end

-- balance gibt nil zurück, wenn der Job dort keine Kasse hat
local vaults = {
    ms_frakkonto = {
        resource = 'ms_frakkonto',
        balance = function(job) return exports.ms_frakkonto:GetBalance(job) end,
        take = function(job, amount) return exports.ms_frakkonto:RemoveMoney(job, amount) end,
        add = function(job, amount) return exports.ms_frakkonto:AddMoney(job, amount) end,
    },
    esx = {
        resource = 'esx_addonaccount',
        balance = function(job) local a = society(job) return a and a.money end,
        take = function(job, amount) society(job).removeMoney(amount) return true end,
        add = function(job, amount) society(job).addMoney(amount) return true end,
    },
    renewed = {
        resource = 'Renewed-Banking',
        balance = function(job) return exports['Renewed-Banking']:getAccountMoney(job) end,
        take = function(job, amount) return exports['Renewed-Banking']:removeAccountMoney(job, amount) end,
        add = function(job, amount) return exports['Renewed-Banking']:addAccountMoney(job, amount) end,
    },
    qb = {
        resource = 'qb-banking',
        balance = function(job) return exports['qb-banking']:GetAccountBalance(job) end,
        take = function(job, amount) return exports['qb-banking']:RemoveMoney(job, amount, 'Fuhrpark') end,
        add = function(job, amount) return exports['qb-banking']:AddMoney(job, amount, 'Fuhrpark') end,
    },
}
local ORDER = { 'ms_frakkonto', 'esx', 'renewed', 'qb' }

local function find(job)
    local wanted = Config.Fleet.treasury
    for _, name in ipairs(wanted == 'auto' and ORDER or { wanted }) do
        local vault = vaults[name]
        if vault and running(vault.resource) then
            local ok, balance = pcall(vault.balance, job)
            balance = ok and tonumber(balance) or nil
            if balance then return vault, balance end
        end
    end
end

-- Kontostand oder nil, wenn der Job keine Kasse hat
function Treasury.balance(job)
    local _, balance = find(job)
    return balance
end

function Treasury.take(job, amount)
    if amount <= 0 then return true end
    local vault, balance = find(job)
    if not vault then return false, 'Dein Job hat keine Fraktionskasse.' end
    if balance < amount then return false, 'In der Fraktionskasse ist nicht genug Geld.' end
    local ok, done = pcall(vault.take, job, amount)
    if ok and done == true then return true end
    return false, 'Die Fraktionskasse hat abgelehnt.'
end

function Treasury.add(job, amount)
    if amount <= 0 then return true end
    local vault = find(job)
    if not vault then return false end
    local ok, done = pcall(vault.add, job, amount)
    return ok and done == true
end
