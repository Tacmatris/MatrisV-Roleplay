function WaitForResource(name)
    local waited = 0
    while GetResourceState(name) ~= 'started' do
        if waited == 10000 then
            print(('^3[ms_frakkonto] Warte auf "%s" (Status: %s)^0'):format(name, GetResourceState(name)))
        end
        Wait(250)
        waited = waited + 250
    end
end

-- Neues ESX (Export) und altes ESX (Event) unterstützen. Nur in einem Thread aufrufen.
function LoadESX()
    WaitForResource('es_extended')

    while true do
        local ok, obj = pcall(function()
            return exports['es_extended']:getSharedObject()
        end)
        if ok and obj then return obj end

        local result
        TriggerEvent('esx:getSharedObject', function(o) result = o end)
        if result then return result end
        Wait(250)
    end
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
