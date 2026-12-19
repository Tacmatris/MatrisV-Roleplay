--[[
    rm_core_bridge :: Adapter "vorp" (vorp_core)
    VORP speichert Geld als Dollar-Float -> Umrechnung in Cent.
    Jobs bleiben Single-Source-of-Truth in rm_job_creator; optional Spiegelung in VORP (Config in rm_job_creator).
]]

local Core

local function getChar(src)
    if not Core then return nil end
    local user = Core.getUser(src)
    if not user then return nil end
    local char = user.getUsedCharacter
    if type(char) == 'function' then char = char() end
    return char
end

local currencyIndex = { cash = 0, gold = 1 }

local function toCents(v)
    return math.floor((tonumber(v) or 0) * 100 + 0.5)
end

local function onSelected(src, character)
    character = character or getChar(src)
    if not character then return end
    Bridge.OnCharacterLoaded(src, {
        cid = tostring(character.charIdentifier),
        identifier = character.identifier or Bridge.GetLicense(src),
        firstname = character.firstname or 'Unbekannt',
        lastname = character.lastname or '',
    })
end

Adapters.vorp = {
    name = 'vorp',
    detect = function() return GetResourceState('vorp_core') == 'started' end,

    init = function()
        Core = exports.vorp_core:GetCore()
        AddEventHandler('vorp:SelectedCharacter', function(src, character)
            onSelected(src, character)
        end)
    end,

    getMoney = function(src, currency)
        local c = getChar(src)
        if not c then return 0 end
        if currency == 'gold' then return toCents(c.gold) end
        return toCents(c.money)
    end,

    addMoney = function(src, cents, currency)
        local c = getChar(src)
        local idx = currencyIndex[currency]
        if not c or not idx then return false end
        c.addCurrency(idx, cents / 100)
        return true, Adapters.vorp.getMoney(src, currency)
    end,

    removeMoney = function(src, cents, currency)
        local c = getChar(src)
        local idx = currencyIndex[currency]
        if not c or not idx then return false end
        if Adapters.vorp.getMoney(src, currency) < cents then return false end
        c.removeCurrency(idx, cents / 100)
        return true, Adapters.vorp.getMoney(src, currency)
    end,

    addMoneyOffline = function(cid, cents, currency)
        local col = currency == 'gold' and 'gold' or 'money'
        local affected = MySQL.update.await(('UPDATE characters SET %s = %s + ? WHERE charidentifier = ?'):format(col, col),
            { cents / 100, tonumber(cid) })
        return (affected or 0) > 0
    end,

    setFrameworkJob = function(src, job, grade, label)
        local c = getChar(src)
        if not c then return end
        pcall(function()
            c.setJob(job)
            if c.setJobGrade then c.setJobGrade(grade) end
            if c.setJobLabel and label then c.setJobLabel(label) end
        end)
    end,

    notify = function(src, msg, _, duration)
        if Core and Core.NotifyRightTip then
            Core.NotifyRightTip(src, msg, duration or 4000)
            return true
        end
        return false
    end,

    onDrop = function() end,

    loadAll = function()
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            if not Bridge.Players[src] and getChar(src) then
                CreateThread(function() onSelected(src) end)
            end
        end
    end,
}
