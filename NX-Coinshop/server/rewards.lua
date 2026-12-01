-- Gibt gekaufte Artikel aus. Gibt (true) oder (false, Fehlermeldung) zurück.

Rewards = {}

local ESX, QBCore
local frameworkChecked = false

local function detectFramework()
    if frameworkChecked then return end
    frameworkChecked = true
    local fw = Config.Framework
    if (fw == 'auto' or fw == 'esx') and GetResourceState('es_extended') == 'started' then
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok then ESX = obj end
    end
    if not ESX and (fw == 'auto' or fw == 'qb') and GetResourceState('qb-core') == 'started' then
        local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if ok then QBCore = obj end
    end
end

function Rewards.frameworkName()
    detectFramework()
    if ESX then return 'ESX' end
    if QBCore then return 'QBCore' end
    return 'Standalone'
end

local function giveItem(src, name, amount)
    if GetResourceState('ox_inventory') == 'started' then
        local inv = exports.ox_inventory
        if not inv:CanCarryItem(src, name, amount) then
            return false, 'Dein Inventar ist zu voll.'
        end
        local ok = inv:AddItem(src, name, amount)
        if ok then return true end
        return false, 'Item konnte nicht hinzugefügt werden.'
    end
    detectFramework()
    if ESX then
        local xPlayer = ESX.GetPlayerFromId(src)
        if not xPlayer then return false, 'Spielerdaten nicht geladen.' end
        if xPlayer.canCarryItem and not xPlayer.canCarryItem(name, amount) then
            return false, 'Dein Inventar ist zu voll.'
        end
        xPlayer.addInventoryItem(name, amount)
        return true
    end
    if QBCore then
        local player = QBCore.Functions.GetPlayer(src)
        if not player then return false, 'Spielerdaten nicht geladen.' end
        if player.Functions.AddItem(name, amount) then return true end
        return false, 'Dein Inventar ist zu voll.'
    end
    return false, 'Kein Inventarsystem gefunden.'
end

local function giveMoney(src, amount)
    detectFramework()
    if ESX then
        local xPlayer = ESX.GetPlayerFromId(src)
        if not xPlayer then return false, 'Spielerdaten nicht geladen.' end
        xPlayer.addAccountMoney(Config.MoneyAccount, amount)
        return true
    end
    if QBCore then
        local player = QBCore.Functions.GetPlayer(src)
        if not player then return false, 'Spielerdaten nicht geladen.' end
        player.Functions.AddMoney(Config.MoneyAccount, amount, 'coinshop')
        return true
    end
    return false, 'Kein Framework für Geld gefunden.'
end

-- Nur sichere Zeichen in Konsolenbefehle einsetzen
local function safe(value)
    return (tostring(value or ''):gsub('[^%w:_%-]', ''))
end

local function runCommand(src, ids, template)
    local cmd = template
        :gsub('{id}', safe(src))
        :gsub('{identifier}', safe(ids.identifier))
        :gsub('{license}', safe(ids.license))
        :gsub('{discord}', safe(ids.discord and ids.discord:gsub('^discord:', '')))
        :gsub('{fivem}', safe(ids.fivem and ids.fivem:gsub('^fivem:', '')))
    ExecuteCommand(cmd)
    return true
end

function Rewards.give(src, ids, item)
    local r = item.reward or { type = 'none' }
    local t = r.type or 'none'
    if t == 'none' then
        return true
    elseif t == 'item' then
        local amount = math.max(1, math.floor(tonumber(r.amount) or 1))
        if type(r.name) ~= 'string' or r.name == '' then return false, 'Artikel ist falsch konfiguriert.' end
        return giveItem(src, r.name, amount)
    elseif t == 'money' then
        local amount = math.max(1, math.floor(tonumber(r.amount) or 0))
        return giveMoney(src, amount)
    elseif t == 'command' then
        if type(r.command) ~= 'string' or r.command == '' then return false, 'Artikel ist falsch konfiguriert.' end
        return runCommand(src, ids, r.command)
    elseif t == 'event' then
        if type(r.event) ~= 'string' or r.event == '' then return false, 'Artikel ist falsch konfiguriert.' end
        TriggerEvent(r.event, src, item.id, r)
        return true
    end
    return false, 'Unbekannter Belohnungstyp.'
end
