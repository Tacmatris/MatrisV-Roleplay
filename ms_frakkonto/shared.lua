-- Neues ESX (Export) und altes ESX (Event) unterstützen
function LoadESX()
    local ok, obj = pcall(function()
        return exports['es_extended']:getSharedObject()
    end)
    if ok and obj then return obj end

    local result
    while not result do
        TriggerEvent('esx:getSharedObject', function(o) result = o end)
        if not result then Wait(50) end
    end
    return result
end

-- Alle Kassen unter einem einheitlichen Schlüssel: "mts" oder "global:1"
Vaults = {}

for job, cfg in pairs(Config.Factions) do
    Vaults[job] = {
        key = job,
        job = job,
        grade = cfg.requiredWithdrawGrade,
        name = cfg.name,
        label = cfg.label or cfg.name,
        image = cfg.image or (job .. '.png'),
        word = Config.FactionVaultWord,
        depositPoint = cfg.depositPoint,
        withdrawPoint = cfg.withdrawPoint
    }
end

for id, cfg in ipairs(Config.GlobalVaults) do
    local key = 'global:' .. id
    Vaults[key] = {
        key = key,
        globalId = id,
        job = cfg.job,
        grade = cfg.requiredGrade,
        name = cfg.name,
        label = cfg.label or cfg.name,
        image = cfg.image or (cfg.job .. '.png'),
        word = Config.GlobalVaultWord,
        depositPoint = cfg.depositPoint,
        withdrawPoint = cfg.withdrawPoint
    }
end

ActionLabels = {
    deposit = 'Einzahlen',
    withdraw = 'Auszahlen',
    both = 'Ein- und Auszahlen'
}

function ActionAllowed(pointAction, action)
    return (action == 'deposit' or action == 'withdraw')
        and (pointAction == 'both' or pointAction == action)
end

-- 1234567 -> 1.234.567$
function FormatMoney(amount)
    local s = ('%d'):format(amount):reverse():gsub('(%d%d%d)', '%1.'):reverse()
    return (s:gsub('^%.', '')) .. '$'
end
