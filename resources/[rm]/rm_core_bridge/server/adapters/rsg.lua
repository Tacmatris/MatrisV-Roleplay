--[[
    rm_core_bridge :: Adapter "rsg" (rsg-core, QBCore-Ableger)
    Geld: PlayerData.money.cash (Dollar) -> Cent. Gold wird nicht unterstuetzt (-> false).
]]

local RSGCore

local function getPlayer(src)
    return RSGCore and RSGCore.Functions.GetPlayer(src)
end

local function toCents(v)
    return math.floor((tonumber(v) or 0) * 100 + 0.5)
end

local function onLoaded(src)
    local P = getPlayer(src)
    if not P then return end
    local pd = P.PlayerData
    Bridge.OnCharacterLoaded(src, {
        cid = tostring(pd.citizenid),
        identifier = pd.license or Bridge.GetLicense(src),
        firstname = pd.charinfo and pd.charinfo.firstname or 'Unbekannt',
        lastname = pd.charinfo and pd.charinfo.lastname or '',
    })
end

Adapters.rsg = {
    name = 'rsg',
    detect = function() return GetResourceState('rsg-core') == 'started' end,

    init = function()
        RSGCore = exports['rsg-core']:GetCoreObject()
        AddEventHandler('RSGCore:Server:PlayerLoaded', function(Player)
            local src = Player and Player.PlayerData and Player.PlayerData.source
            if src then onLoaded(src) end
        end)
        AddEventHandler('RSGCore:Server:OnPlayerUnload', function(src)
            Bridge.OnCharacterUnloaded(src)
        end)
    end,

    getMoney = function(src, currency)
        if currency ~= 'cash' then return 0 end
        local P = getPlayer(src)
        return P and toCents(P.PlayerData.money.cash) or 0
    end,

    addMoney = function(src, cents, currency, reason)
        if currency ~= 'cash' then return false end
        local P = getPlayer(src)
        if not P then return false end
        P.Functions.AddMoney('cash', cents / 100, reason or 'rm')
        return true, Adapters.rsg.getMoney(src, currency)
    end,

    removeMoney = function(src, cents, currency, reason)
        if currency ~= 'cash' then return false end
        local P = getPlayer(src)
        if not P then return false end
        if Adapters.rsg.getMoney(src, currency) < cents then return false end
        local ok = P.Functions.RemoveMoney('cash', cents / 100, reason or 'rm')
        if ok == false then return false end
        return true, Adapters.rsg.getMoney(src, currency)
    end,

    addMoneyOffline = function(cid, cents, currency)
        if currency ~= 'cash' then return false end
        local affected = MySQL.update.await([[UPDATE players
            SET money = JSON_SET(money, '$.cash', CAST(JSON_EXTRACT(money, '$.cash') AS DECIMAL(14,2)) + ?)
            WHERE citizenid = ?]], { cents / 100, cid })
        return (affected or 0) > 0
    end,

    setFrameworkJob = function(src, job, grade)
        local P = getPlayer(src)
        if not P then return end
        pcall(function() P.Functions.SetJob(job, grade) end)
    end,

    notify = function(src, msg, ntype, duration)
        TriggerClientEvent('ox_lib:notify', src, { description = msg, type = ntype or 'inform', duration = duration or 4000 })
        return true
    end,

    onDrop = function() end,

    loadAll = function()
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            if not Bridge.Players[src] and getPlayer(src) then
                CreateThread(function() onLoaded(src) end)
            end
        end
    end,
}
