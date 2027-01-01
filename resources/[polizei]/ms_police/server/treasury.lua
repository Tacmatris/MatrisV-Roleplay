-- Fraktionskasse eines Jobs: ms_frakkonto, wenn der Job dort eine Kasse hat, sonst die Firmenkasse von ESX (society_<job>)
Treasury = {}

local source = Config.Fleet.treasury

local function vaultBalance(job)
    if source == 'esx' or GetResourceState('ms_frakkonto') ~= 'started' then return nil end
    local ok, balance = pcall(function() return exports.ms_frakkonto:GetBalance(job) end)
    return ok and tonumber(balance) or nil
end

local function sharedAccount(job)
    local account
    TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, function(found) account = found end)
    return account
end

local function society(job)
    return source ~= 'ms_frakkonto' and sharedAccount(job) or nil
end

-- Kontostand oder nil, wenn der Job keine Kasse hat
function Treasury.balance(job)
    local balance = vaultBalance(job)
    if balance then return balance end
    local account = society(job)
    return account and tonumber(account.money) or nil
end

function Treasury.take(job, amount)
    if amount == 0 then return true end
    local balance = vaultBalance(job)
    if balance then
        if balance < amount then return false, 'In der Fraktionskasse ist nicht genug Geld.' end
        return exports.ms_frakkonto:RemoveMoney(job, amount) == true, 'Die Fraktionskasse hat abgelehnt.'
    end
    local account = society(job)
    if not account then
        print(('[ms_police] Der Job %s hat keine Kasse: weder in ms_frakkonto noch society_%s (esx_addonaccount).'):format(job, job))
        return false, 'Dein Job hat keine Fraktionskasse.'
    end
    if (tonumber(account.money) or 0) < amount then return false, 'In der Fraktionskasse ist nicht genug Geld.' end
    account.removeMoney(amount)
    return true
end

function Treasury.add(job, amount)
    if amount == 0 then return true end
    if vaultBalance(job) then return exports.ms_frakkonto:AddMoney(job, amount) == true end
    local account = society(job)
    if not account then return false end
    account.addMoney(amount)
    return true
end

-- Bezahlte Rechnungen bucht das Rechnungsscript auf society_<job>. Fehlt diese Kasse, ist das Geld weg.
CreateThread(function()
    Wait(20000)
    if GetResourceState('esx_addonaccount') ~= 'started' then return end
    local rows = {}
    for job in pairs(Config.Jobs) do
        if not sharedAccount(job) then rows[#rows + 1] = ("('society_%s', '%s', 1)"):format(job, job:upper()) end
    end
    if #rows == 0 then return end
    table.sort(rows)
    print('[ms_police] Diesen Jobs fehlt die Firmenkasse, bezahlte Rechnungen kommen dort nicht an. Einmal in der Datenbank ausführen und den Server neu starten:')
    print(('INSERT INTO addon_account (name, label, shared) VALUES %s;'):format(table.concat(rows, ', ')))
end)
