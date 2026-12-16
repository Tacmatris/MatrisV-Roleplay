-- Liest die Charakterdaten aus ESX, QBCore oder Qbox.
Bridge = {}

local ESX, QBCore

local function started(res) return GetResourceState(res) == 'started' end

CreateThread(function()
    if started('es_extended') then
        ESX = exports.es_extended:getSharedObject()
    elseif started('qb-core') and not started('qbx_core') then
        QBCore = exports['qb-core']:GetCoreObject()
    end
end)

local function normalizeSex(v)
    if v == nil then return '' end
    v = tostring(v):lower()
    if v == 'm' or v == '0' or v == 'male' or v == 'mann' then return 'M' end
    if v == 'f' or v == 'w' or v == '1' or v == 'female' or v == 'frau' then return 'W' end
    return v:upper()
end

---@return table|nil { identifier, firstname, lastname, dob, sex, nationality }
function Bridge.GetCharacter(src)
    if started('qbx_core') then
        local p = exports.qbx_core:GetPlayer(src)
        if not p then return nil end
        local c = p.PlayerData.charinfo or {}
        return {
            identifier  = p.PlayerData.citizenid,
            firstname   = c.firstname,
            lastname    = c.lastname,
            dob         = c.birthdate,
            sex         = normalizeSex(c.gender),
            nationality = c.nationality,
        }
    end

    if QBCore then
        local p = QBCore.Functions.GetPlayer(src)
        if not p then return nil end
        local c = p.PlayerData.charinfo or {}
        return {
            identifier  = p.PlayerData.citizenid,
            firstname   = c.firstname,
            lastname    = c.lastname,
            dob         = c.birthdate,
            sex         = normalizeSex(c.gender),
            nationality = c.nationality,
        }
    end

    if ESX then
        local x = ESX.GetPlayerFromId(src)
        if not x then return nil end
        local first, last = x.get('firstName'), x.get('lastName')
        if not first or first == '' then
            local name = x.getName and x.getName() or GetPlayerName(src)
            first, last = name:match('^(%S+)%s*(.*)$')
        end
        return {
            identifier  = x.identifier,
            firstname   = first,
            lastname    = last,
            dob         = x.get('dateofbirth'),
            sex         = normalizeSex(x.get('sex')),
            -- aus users.nationality (siehe server/nationality.lua)
            nationality = Nationality and Nationality.Get(x.identifier) or x.get('nationality'),
        }
    end

    -- Kein Framework: FiveM-Name verwenden
    local name = GetPlayerName(src)
    if not name then return nil end
    local first, last = name:match('^(%S+)%s*(.*)$')
    return {
        identifier = GetPlayerIdentifierByType(src, 'license'),
        firstname  = first,
        lastname   = last,
    }
end

-- ===================== Job =====================
---@return { name: string, grade: number, onduty: boolean }|nil
function Bridge.GetJob(src)
    if started('qbx_core') then
        local p = exports.qbx_core:GetPlayer(src)
        local j = p and p.PlayerData.job
        return j and { name = j.name, grade = j.grade and j.grade.level or 0, onduty = j.onduty ~= false } or nil
    end
    if QBCore then
        local p = QBCore.Functions.GetPlayer(src)
        local j = p and p.PlayerData.job
        return j and { name = j.name, grade = j.grade and j.grade.level or 0, onduty = j.onduty ~= false } or nil
    end
    if ESX then
        local x = ESX.GetPlayerFromId(src)
        return x and { name = x.job.name, grade = tonumber(x.job.grade) or 0, onduty = true } or nil
    end
    return nil
end

-- ===================== Geld =====================
-- account: 'cash' oder 'bank'
local function esxAccount(account) return account == 'cash' and 'money' or account end
local function qbAccount(account) return account == 'money' and 'cash' or account end

function Bridge.GetMoney(src, account)
    if started('qbx_core') or QBCore then
        local p = started('qbx_core') and exports.qbx_core:GetPlayer(src) or QBCore.Functions.GetPlayer(src)
        return p and p.PlayerData.money[qbAccount(account)] or 0
    end
    if ESX then
        local x = ESX.GetPlayerFromId(src)
        local acc = x and x.getAccount(esxAccount(account))
        return acc and acc.money or 0
    end
    return exports.ox_inventory:GetItemCount(src, 'money') or 0
end

function Bridge.RemoveMoney(src, account, amount)
    if amount <= 0 then return true end
    if Bridge.GetMoney(src, account) < amount then return false end
    if started('qbx_core') then
        return exports.qbx_core:RemoveMoney(src, qbAccount(account), amount, 'ms_license') ~= false
    end
    if QBCore then
        local p = QBCore.Functions.GetPlayer(src)
        return p and p.Functions.RemoveMoney(qbAccount(account), amount, 'ms_license') ~= false
    end
    if ESX then
        ESX.GetPlayerFromId(src).removeAccountMoney(esxAccount(account), amount)
        return true
    end
    return exports.ox_inventory:RemoveItem(src, 'money', amount) and true or false
end

function Bridge.AddMoney(src, account, amount)
    if amount <= 0 then return end
    if started('qbx_core') then
        return exports.qbx_core:AddMoney(src, qbAccount(account), amount, 'ms_license')
    end
    if QBCore then
        local p = QBCore.Functions.GetPlayer(src)
        return p and p.Functions.AddMoney(qbAccount(account), amount, 'ms_license')
    end
    if ESX then
        local x = ESX.GetPlayerFromId(src)
        return x and x.addAccountMoney(esxAccount(account), amount)
    end
    return exports.ox_inventory:AddItem(src, 'money', amount)
end

function Bridge.IsESX() return ESX ~= nil end
function Bridge.GetESXPlayer(src) return ESX and ESX.GetPlayerFromId(src) end
