--[[
    Framework-Bridge (Server): ESX / QBCore / Qbox / Standalone
    Liefert die Charakter-ID (für den Einreise-Status in der Datenbank) und Charakterdaten (Ausweis).
]]

Bridge = {}

local function detectFramework()
    local configured = Config.Framework
    if configured and configured ~= 'auto' then return configured end
    if GetResourceState('qbx_core') ~= 'missing' then return 'qbx' end
    if GetResourceState('es_extended') ~= 'missing' then return 'esx' end
    if GetResourceState('qb-core') ~= 'missing' then return 'qb' end
    return 'standalone'
end

Bridge.Name = detectFramework()

local ESX, QBCore

local function getESX()
    if not ESX and GetResourceState('es_extended') == 'started' then
        ESX = exports.es_extended:getSharedObject()
    end
    return ESX
end

local function getQB()
    if not QBCore and GetResourceState('qb-core') == 'started' then
        QBCore = exports['qb-core']:GetCoreObject()
    end
    return QBCore
end

local function getQBPlayer(src)
    if Bridge.Name == 'qbx' then
        return exports.qbx_core:GetPlayer(src)
    end
    local core = getQB()
    return core and core.Functions.GetPlayer(src) or nil
end

-- Eindeutige ID des aktuell geladenen Charakters (nil = noch kein Charakter geladen)
function Bridge.GetCharId(src)
    src = tonumber(src)
    if not src then return nil end
    if Bridge.Name == 'esx' then
        local esx = getESX()
        local xPlayer = esx and esx.GetPlayerFromId(src)
        return xPlayer and xPlayer.identifier or nil
    elseif Bridge.Name == 'qb' or Bridge.Name == 'qbx' then
        local player = getQBPlayer(src)
        return player and player.PlayerData and player.PlayerData.citizenid or nil
    end
    return GetPlayerIdentifierByType(src, 'license')
end

-- Charakterdaten für den Ausweis
function Bridge.GetCharInfo(src)
    if Bridge.Name == 'esx' then
        local esx = getESX()
        local xPlayer = esx and esx.GetPlayerFromId(src)
        if not xPlayer then return nil end
        local function get(key)
            local ok, value = pcall(xPlayer.get, key)
            return ok and value or nil
        end
        return {
            firstname = get('firstName') or get('firstname'),
            lastname = get('lastName') or get('lastname'),
            dateofbirth = get('dateofbirth'),
            sex = get('sex'),
            height = get('height'),
        }
    elseif Bridge.Name == 'qb' or Bridge.Name == 'qbx' then
        local player = getQBPlayer(src)
        local info = player and player.PlayerData and player.PlayerData.charinfo
        if not info then return nil end
        return {
            firstname = info.firstname,
            lastname = info.lastname,
            dateofbirth = info.birthdate,
            sex = info.gender == 1 and 'f' or 'm',
            nationality = info.nationality,
        }
    end
    return { firstname = GetPlayerName(src), lastname = '' }
end

-- Darf ein Client die Einreise für einen nicht als "neu" gemeldeten Charakter starten?
function Bridge.AllowUnflaggedStart()
    local setting = Config.Security.AllowUnflaggedStart
    if setting == 'auto' then
        return Bridge.Name ~= 'esx'
    end
    return setting == true
end

-- Item zusätzlich beim Framework als benutzbar registrieren (Fallback für ox_inventory ohne server.export)
-- cb(source, slot); Rückgabe true = registriert
function Bridge.RegisterUsableItem(name, cb)
    if Bridge.Name == 'esx' then
        local esx = getESX()
        if esx and esx.RegisterUsableItem then
            esx.RegisterUsableItem(name, function(source, _, itemData)
                cb(source, type(itemData) == 'table' and itemData.slot or nil)
            end)
            return true
        end
    elseif Bridge.Name == 'qbx' then
        if GetResourceState('qbx_core') ~= 'started' then return false end
        return pcall(function()
            exports.qbx_core:CreateUseableItem(name, function(source, item)
                cb(source, type(item) == 'table' and item.slot or nil)
            end)
        end)
    elseif Bridge.Name == 'qb' then
        local core = getQB()
        if core and core.Functions and core.Functions.CreateUseableItem then
            core.Functions.CreateUseableItem(name, function(source, item)
                cb(source, type(item) == 'table' and item.slot or nil)
            end)
            return true
        end
    else
        return true -- Standalone: nur der ox_inventory-Export
    end
    return false
end

function Bridge.Notify(src, description, notifyType)
    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Einreise',
        description = description,
        type = notifyType or 'inform',
        duration = 7000,
    })
end

print(('^2[custom_einreise]^7 Framework erkannt: ^5%s^7'):format(Bridge.Name))
