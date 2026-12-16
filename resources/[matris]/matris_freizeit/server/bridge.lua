-- Framework-/Inventar-Bridge (Server)
-- Unterstützt: ESX (es_extended), QBCore (qb-core), Qbox (qbx_core), ox_core
-- Inventar: ox_inventory bevorzugt, sonst Framework-Inventar.
Bridge = {}

local FW, INV
local ESX, QBCore

local function started(r) return GetResourceState(r) == 'started' end

local function detect()
    FW = Config.Framework
    if FW == 'auto' then
        if started('qbx_core') then FW = 'qbx'
        elseif started('qb-core') then FW = 'qb'
        elseif started('es_extended') then FW = 'esx'
        elseif started('ox_core') then FW = 'ox'
        else FW = 'standalone' end
    end
    INV = Config.Inventory
    if INV == 'auto' then INV = started('ox_inventory') and 'ox_inventory' or 'framework' end

    if FW == 'esx' then ESX = exports.es_extended:getSharedObject()
    elseif FW == 'qb' then QBCore = exports['qb-core']:GetCoreObject() end
    print(('^2[%s]^7 Framework: ^3%s^7 | Inventar: ^3%s^7'):format(RES, FW, INV))
end
detect()

Bridge.framework = FW
Bridge.inventory = INV
local OX_INV = INV == 'ox_inventory'

---------------------------------------------------------------------
-- Spieler
---------------------------------------------------------------------
local function getPlayer(src)
    if FW == 'esx' then return ESX.GetPlayerFromId(src)
    elseif FW == 'qb' then return QBCore.Functions.GetPlayer(src)
    elseif FW == 'qbx' then return exports.qbx_core:GetPlayer(src)
    elseif FW == 'ox' then return exports.ox_core:GetPlayer(src) end
end
Bridge.getPlayer = getPlayer

function Bridge.getIdentifier(src)
    local p = getPlayer(src)
    if not p then return GetPlayerIdentifierByType(src, 'license') end
    if FW == 'esx' then return p.identifier
    elseif FW == 'qb' or FW == 'qbx' then return p.PlayerData.citizenid
    elseif FW == 'ox' then return tostring(p.charId or p.stateId) end
    return GetPlayerIdentifierByType(src, 'license')
end

function Bridge.getName(src)
    local p = getPlayer(src)
    if p then
        if FW == 'esx' then return p.getName()
        elseif FW == 'qb' or FW == 'qbx' then
            local ci = p.PlayerData.charinfo
            return ('%s %s'):format(ci.firstname, ci.lastname)
        elseif FW == 'ox' then
            return ('%s %s'):format(p.firstName or p.get and p.get('firstName') or '', p.lastName or p.get and p.get('lastName') or '')
        end
    end
    return GetPlayerName(src)
end

---------------------------------------------------------------------
-- Inventar
---------------------------------------------------------------------
function Bridge.getItemCount(src, item, metadata)
    if OX_INV then return exports.ox_inventory:GetItemCount(src, item, metadata) or 0 end
    local p = getPlayer(src)
    if not p then return 0 end
    if FW == 'esx' then
        local it = p.getInventoryItem(item)
        return it and it.count or 0
    elseif FW == 'qb' or FW == 'qbx' then
        local total = 0
        for _, it in pairs(p.PlayerData.items or {}) do
            if it and it.name == item then total = total + (it.amount or it.count or 0) end
        end
        return total
    end
    return 0
end

function Bridge.hasItem(src, item, amount)
    return Bridge.getItemCount(src, item) >= (amount or 1)
end

function Bridge.canCarry(src, item, amount)
    if OX_INV then return exports.ox_inventory:CanCarryItem(src, item, amount or 1) end
    local p = getPlayer(src)
    if FW == 'esx' and p and p.canCarryItem then return p.canCarryItem(item, amount or 1) end
    return true
end

function Bridge.addItem(src, item, amount, metadata)
    amount = amount or 1
    if OX_INV then
        local ok = exports.ox_inventory:AddItem(src, item, amount, metadata)
        return ok and true or false
    end
    local p = getPlayer(src)
    if not p then return false end
    if FW == 'esx' then
        if p.canCarryItem and not p.canCarryItem(item, amount) then return false end
        p.addInventoryItem(item, amount)
        return true
    elseif FW == 'qb' or FW == 'qbx' then
        local ok = p.Functions.AddItem(item, amount, nil, metadata)
        if ok and QBCore then TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add', amount) end
        return ok
    end
    return false
end

function Bridge.removeItem(src, item, amount, metadata, slot)
    amount = amount or 1
    if Bridge.getItemCount(src, item, metadata) < amount then return false end
    if OX_INV then return exports.ox_inventory:RemoveItem(src, item, amount, metadata, slot) and true or false end
    local p = getPlayer(src)
    if not p then return false end
    if FW == 'esx' then p.removeInventoryItem(item, amount) return true
    elseif FW == 'qb' or FW == 'qbx' then
        local ok = p.Functions.RemoveItem(item, amount, slot)
        if ok and QBCore then TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'remove', amount) end
        return ok
    end
    return false
end

--- Alle Slots eines Items inkl. Metadaten { slot, count, metadata }
function Bridge.getItemSlots(src, item)
    local out = {}
    if OX_INV then
        for _, s in pairs(exports.ox_inventory:Search(src, 'slots', item) or {}) do
            out[#out + 1] = { slot = s.slot, count = s.count, metadata = s.metadata or {} }
        end
        return out
    end
    local p = getPlayer(src)
    if FW == 'qb' or FW == 'qbx' then
        for slot, it in pairs(p and p.PlayerData.items or {}) do
            if it and it.name == item then out[#out + 1] = { slot = it.slot or slot, count = it.amount, metadata = it.info or {} } end
        end
    else
        local c = Bridge.getItemCount(src, item)
        if c > 0 then out[1] = { slot = nil, count = c, metadata = {} } end
    end
    return out
end

function Bridge.setMetadata(src, slot, metadata)
    if OX_INV then return exports.ox_inventory:SetMetadata(src, slot, metadata) end
    local p = getPlayer(src)
    if (FW == 'qb' or FW == 'qbx') and p and slot then
        local items = p.PlayerData.items
        if items[slot] then
            items[slot].info = metadata
            p.Functions.SetInventory(items, true)
        end
    end
end

function Bridge.getItemLabel(item)
    if OX_INV then
        local it = exports.ox_inventory:Items(item)
        return it and it.label or item
    end
    if QBCore and QBCore.Shared.Items[item] then return QBCore.Shared.Items[item].label end
    if FW == 'qbx' then
        local ok, items = pcall(function() return exports.qbx_core:GetItems() end)
        if ok and items and items[item] then return items[item].label end
    end
    if FW == 'esx' and ESX.GetItemLabel then return ESX.GetItemLabel(item) or item end
    return item
end

--- Item-Nutzung registrieren
local usable = {}
function Bridge.registerUsable(item, cb)
    usable[item] = cb
    if OX_INV then return end -- ox_inventory nutzt den Export 'useItem' (siehe install/)
    if FW == 'esx' then
        ESX.RegisterUsableItem(item, function(src) cb(src, { name = item }) end)
    elseif FW == 'qb' then
        QBCore.Functions.CreateUseableItem(item, function(src, data) cb(src, data or { name = item }) end)
    elseif FW == 'qbx' then
        exports.qbx_core:CreateUseableItem(item, function(src, data) cb(src, data or { name = item }) end)
    end
end

-- ox_inventory: items.lua -> server = { export = 'matris_freizeit.useItem' }
exports('useItem', function(event, item, inventory, slot)
    if event ~= 'usingItem' then return end
    local cb = usable[item.name]
    local src = inventory.id
    if cb and type(src) == 'number' then
        CreateThread(function() cb(src, { name = item.name, slot = slot, metadata = item.metadata }) end)
    end
    return false -- Verbrauch erfolgt kontrolliert durch das Modul
end)

---------------------------------------------------------------------
-- Geld (cash | bank | chips)
---------------------------------------------------------------------
local function oxAccount(src)
    local p = getPlayer(src)
    if not p then return end
    local ok, acc = pcall(function() return exports.ox_core:GetCharacterAccount(p.charId) end)
    return ok and acc or nil
end

function Bridge.getMoney(src, account)
    if account == 'chips' then return Bridge.getItemCount(src, Config.Items.chips) end
    local p = getPlayer(src)
    if not p then return 0 end
    if FW == 'esx' then
        local a = p.getAccount(account == 'cash' and 'money' or 'bank')
        return a and a.money or 0
    elseif FW == 'qb' or FW == 'qbx' then
        return p.PlayerData.money[account] or 0
    elseif FW == 'ox' then
        if account == 'cash' then return Bridge.getItemCount(src, 'money') end
        local acc = oxAccount(src)
        return acc and (acc.balance or (acc.get and acc.get('balance'))) or 0
    end
    return 0
end

function Bridge.removeMoney(src, account, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return amount == 0 end
    if not Shared.isAccount(account) then return false end
    if Bridge.getMoney(src, account) < amount then return false end
    if account == 'chips' then return Bridge.removeItem(src, Config.Items.chips, amount) end
    local p = getPlayer(src)
    if FW == 'esx' then
        p.removeAccountMoney(account == 'cash' and 'money' or 'bank', amount, reason)
        return true
    elseif FW == 'qb' or FW == 'qbx' then
        return p.Functions.RemoveMoney(account, amount, reason or 'freizeit')
    elseif FW == 'ox' then
        if account == 'cash' then return Bridge.removeItem(src, 'money', amount) end
        local acc = oxAccount(src)
        if not acc then return false end
        local res = acc.removeBalance({ amount = amount, message = reason or 'Freizeit' })
        return res == true or (type(res) == 'table' and res.success ~= false)
    end
    return false
end

function Bridge.addMoney(src, account, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return amount == 0 end
    if account == 'chips' then return Bridge.addItem(src, Config.Items.chips, amount) end
    local p = getPlayer(src)
    if not p then return false end
    if FW == 'esx' then
        p.addAccountMoney(account == 'cash' and 'money' or 'bank', amount, reason)
        return true
    elseif FW == 'qb' or FW == 'qbx' then
        return p.Functions.AddMoney(account, amount, reason or 'freizeit')
    elseif FW == 'ox' then
        if account == 'cash' then return Bridge.addItem(src, 'money', amount) end
        local acc = oxAccount(src)
        if not acc then return false end
        acc.addBalance({ amount = amount, message = reason or 'Freizeit' })
        return true
    end
    return false
end

---------------------------------------------------------------------
-- Status (Hunger/Durst/Stress)
---------------------------------------------------------------------
function Bridge.addNeeds(src, hunger, thirst)
    local p = getPlayer(src)
    if not p then return end
    if FW == 'esx' then
        if hunger ~= 0 then TriggerClientEvent(hunger > 0 and 'esx_status:add' or 'esx_status:remove', src, 'hunger', math.abs(hunger) * 10000) end
        if thirst ~= 0 then TriggerClientEvent(thirst > 0 and 'esx_status:add' or 'esx_status:remove', src, 'thirst', math.abs(thirst) * 10000) end
    elseif FW == 'qb' or FW == 'qbx' then
        local md = p.PlayerData.metadata
        local h = Shared.clamp((md.hunger or 100) + hunger, 0, 100)
        local t = Shared.clamp((md.thirst or 100) + thirst, 0, 100)
        p.Functions.SetMetaData('hunger', h)
        p.Functions.SetMetaData('thirst', t)
        TriggerClientEvent('hud:client:UpdateNeeds', src, h, t)
    elseif FW == 'ox' then
        pcall(function()
            if hunger ~= 0 then p.removeStatus('hunger', hunger) end
            if thirst ~= 0 then p.removeStatus('thirst', thirst) end
        end)
    end
end

function Bridge.relieveStress(src, amount)
    local p = getPlayer(src)
    if not p then return end
    if FW == 'esx' then
        TriggerClientEvent('esx_status:remove', src, 'stress', amount * 10000)
    elseif FW == 'qb' or FW == 'qbx' then
        local s = Shared.clamp((p.PlayerData.metadata.stress or 0) - amount, 0, 100)
        p.Functions.SetMetaData('stress', s)
        TriggerClientEvent('hud:client:UpdateStress', src, s)
    elseif FW == 'ox' then
        pcall(function() p.removeStatus('stress', amount) end)
    end
end

---------------------------------------------------------------------
-- Temporäre Waffen (Schießstand, Paintball)
---------------------------------------------------------------------
local tempWeapons = {} -- [src] = { [weapon] = true }

function Bridge.giveTempWeapon(src, weapon)
    weapon = weapon:upper()
    tempWeapons[src] = tempWeapons[src] or {}
    if OX_INV then
        local ok = exports.ox_inventory:AddItem(src, weapon, 1, { freizeit = true, serial = 'FREIZEIT', durability = 100, ammo = 0 })
        if not ok then return false end
    elseif FW == 'esx' then
        getPlayer(src).addWeapon(weapon, 0)
    elseif FW == 'qb' or FW == 'qbx' then
        if not getPlayer(src).Functions.AddItem(weapon:lower(), 1, nil, { freizeit = true, serie = 'FREIZEIT', ammo = 0 }) then return false end
    end
    tempWeapons[src][weapon] = true
    return true
end

function Bridge.removeTempWeapons(src)
    local list = tempWeapons[src]
    if not list then return end
    for weapon in pairs(list) do
        if OX_INV then
            for _, s in pairs(exports.ox_inventory:Search(src, 'slots', weapon) or {}) do
                if s.metadata and s.metadata.freizeit then exports.ox_inventory:RemoveItem(src, weapon, 1, nil, s.slot) end
            end
        elseif FW == 'esx' then
            local p = getPlayer(src)
            if p then p.removeWeapon(weapon) end
        elseif FW == 'qb' or FW == 'qbx' then
            local p = getPlayer(src)
            if p then
                for slot, it in pairs(p.PlayerData.items or {}) do
                    if it and it.name == weapon:lower() and it.info and it.info.freizeit then p.Functions.RemoveItem(it.name, 1, it.slot or slot) end
                end
            end
        end
    end
    tempWeapons[src] = nil
    TriggerClientEvent(Shared.ev('client:disarm'), src)
end

AddEventHandler('playerDropped', function() Bridge.removeTempWeapons(source) end)
