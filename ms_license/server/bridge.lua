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
            nationality = nil,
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
