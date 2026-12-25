local ESX = GetESX()
if not ESX then error('es_extended wurde nicht gefunden. Starte es vor loffe_robbery.') end

local MIN_THREATEN_TIME = 4500   -- so lange dauert das Einschüchtern mindestens
local BAG_DROP_TIME = 20000      -- ab dann liegt die Geldtasche frühestens auf dem Boden
local ROBBERY_TIME = 30000

local states = {}     -- [storeId] = Laufzeitstatus
local threatening = {} -- [source] = { store = id, startedAt = ms }

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------

local function newState()
    return { robbed = false, dead = false, safe = 'locked' }
end

local function publicState(id)
    local state = states[id]
    return { robbed = state.robbed, dead = state.dead, safe = state.safe }
end

-- Spieler ohne Adminrechte bekommen weder Geldbeträge noch Tresorinhalt zu sehen
local function publicStore(id)
    local store = Stores[id]
    local safe = store.safe
    return {
        id = store.id,
        name = store.name,
        blip = store.blip,
        ped = store.ped,
        register = store.register,
        safe = safe and {
            x = safe.x, y = safe.y, z = safe.z, h = safe.h,
            model = safe.model, method = safe.method, difficulty = safe.difficulty
        } or nil
    }
end

local function broadcastState(id)
    TriggerClientEvent('loffe_robbery:state', -1, id, publicState(id))
end

local function notify(src, text)
    TriggerClientEvent('loffe_robbery:notify', src, text)
end

local function isNear(src, pos, maxDistance)
    local coords
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then
        coords = GetEntityCoords(ped)
    else
        local xPlayer = ESX.GetPlayerFromId(src)
        coords = xPlayer and xPlayer.getCoords and xPlayer.getCoords(true)
    end
    if not coords then return false end
    return math.sqrt((coords.x - pos.x) ^ 2 + (coords.y - pos.y) ^ 2 + (coords.z - pos.z) ^ 2) <= maxDistance
end

local function getPolice()
    local police = {}
    for _, playerId in ipairs(GetPlayers()) do
        local xPlayer = ESX.GetPlayerFromId(tonumber(playerId))
        if xPlayer and xPlayer.job and IsPoliceJob(xPlayer.job.name) then
            police[#police + 1] = xPlayer.source
        end
    end
    return police
end

local function isPolice(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    return not xPlayer or not xPlayer.job or IsPoliceJob(xPlayer.job.name)
end

local function isAdmin(src)
    if src == 0 then return false end
    if IsPlayerAceAllowed(src, Config.AdminAce) then return true end

    local xPlayer = ESX.GetPlayerFromId(src)
    local group = xPlayer and xPlayer.getGroup and xPlayer.getGroup()
    for _, allowed in ipairs(Config.AdminGroups) do
        if group == allowed then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Überfall auf die Kasse
---------------------------------------------------------------------------

local function resetStore(id)
    if not Stores[id] then return end
    states[id] = newState()
    TriggerClientEvent('loffe_robbery:reset', -1, id, publicState(id))
end

-- Setzt den Laden nach der Abklingzeit zurück, außer er wurde zwischendurch schon neu gestartet
local function scheduleReset(id, extra)
    local state = states[id]
    SetTimeout(Stores[id].cooldown * 60000 + extra, function()
        if states[id] == state then resetStore(id) end
    end)
end

local function checkRob(src, id)
    local store, state = Stores[id], states[id]
    if not store or isPolice(src) or not isNear(src, store.ped, 12.0) then return 'denied' end
    if state.robbed or state.dead then return 'robbed' end
    if #getPolice() < store.cops then return 'no_cops' end
    return 'ok'
end

ESX.RegisterServerCallback('loffe_robbery:canRob', function(src, cb, id)
    local result = checkRob(src, id)
    if result == 'ok' then
        threatening[src] = { store = id, startedAt = GetGameTimer() }
    end
    cb(result)
end)

RegisterNetEvent('loffe_robbery:rob', function(id)
    local src = source
    local threat = threatening[src]
    threatening[src] = nil
    if not threat or threat.store ~= id or GetGameTimer() - threat.startedAt < MIN_THREATEN_TIME then return end
    if checkRob(src, id) ~= 'ok' then return end

    local state = states[id]
    state.robbed = true
    state.robbedAt = GetGameTimer()
    broadcastState(id)

    for _, officer in ipairs(getPolice()) do
        TriggerClientEvent('loffe_robbery:msgPolice', officer, id, src)
    end
    TriggerClientEvent('loffe_robbery:rob', -1, id)
    scheduleReset(id, ROBBERY_TIME)
end)

RegisterNetEvent('loffe_robbery:pedDead', function(id)
    local store, state = Stores[id], states[id]
    if not store or state.dead or not isNear(source, store.ped, 80.0) then return end

    state.dead = true
    state.deadAt = GetGameTimer()
    broadcastState(id)
    if not state.robbed then scheduleReset(id, 0) end
end)

RegisterNetEvent('loffe_robbery:pickUp', function(id)
    local src = source
    local store, state = Stores[id], states[id]
    if not store or not state.robbed or state.bagTaken then return end
    if GetGameTimer() - state.robbedAt < BAG_DROP_TIME then return end
    if state.deadAt and state.deadAt - state.robbedAt < BAG_DROP_TIME then return end
    if isPolice(src) or not isNear(src, store.ped, 15.0) then return end

    state.bagTaken = true
    local amount = math.random(store.money.min, store.money.max)
    ESX.GetPlayerFromId(src).addMoney(amount)
    notify(src, ('%s ~g~%s %s'):format(T('cashrecieved'), amount, T('currency')))
    TriggerClientEvent('loffe_robbery:removePickup', -1, id)
end)

---------------------------------------------------------------------------
-- Tresor
---------------------------------------------------------------------------

local function itemCount(xPlayer, name)
    local item = xPlayer.getInventoryItem(name)
    return item and (item.count or item.amount) or 0
end

local function rollLoot(entries)
    local loot = {}
    for _, entry in ipairs(entries) do
        if math.random(100) <= entry.chance then
            loot[#loot + 1] = { type = entry.type, name = entry.name, amount = math.random(entry.min, entry.max) }
        end
    end
    return loot
end

-- Größte Menge, die noch ins Inventar passt
local function carryable(xPlayer, name, amount)
    if not xPlayer.canCarryItem or xPlayer.canCarryItem(name, amount) then return amount end
    local low, high = 0, amount - 1
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if xPlayer.canCarryItem(name, middle) then low = middle else high = middle - 1 end
    end
    return low
end

-- Gibt einen Beuteeintrag aus. Rückgabe: Text für die Anzeige (oder nil), übrig gebliebene Menge
local function giveEntry(xPlayer, entry)
    if entry.type == 'money' then
        xPlayer.addMoney(entry.amount)
        return ('%s %s'):format(entry.amount, T('currency')), 0
    elseif entry.type == 'black_money' then
        xPlayer.addAccountMoney('black_money', entry.amount)
        return ('%s %s %s'):format(entry.amount, T('currency'), T('black_money')), 0
    elseif entry.type == 'weapon' and GetResourceState('ox_inventory') ~= 'started' then
        if xPlayer.hasWeapon and xPlayer.hasWeapon(entry.name) then
            xPlayer.addWeaponAmmo(entry.name, entry.amount)
        else
            xPlayer.addWeapon(entry.name, entry.amount)
        end
        return ESX.GetWeaponLabel(entry.name) or entry.name, 0
    end

    -- Items, sowie Waffen unter ox_inventory (dort sind Waffen Items)
    local wanted = entry.type == 'weapon' and 1 or entry.amount
    local amount = carryable(xPlayer, entry.name, wanted)
    if amount < 1 then return nil, entry.amount end
    xPlayer.addInventoryItem(entry.name, amount)
    return ('%sx %s'):format(amount, ESX.GetItemLabel(entry.name) or entry.name), wanted - amount
end

local function giveLoot(src, id)
    local state = states[id]
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer or state.looting then return end
    state.looting = true

    local pending, received = state.loot, {}
    state.loot = {}
    for _, entry in ipairs(pending) do
        local ok, text, left = pcall(giveEntry, xPlayer, entry)
        if not ok then
            print(('^1[loffe_robbery] Beute "%s" konnte nicht ausgegeben werden: %s^7'):format(entry.name or entry.type, text))
        else
            received[#received + 1] = text
            if left > 0 then
                entry.amount = left
                state.loot[#state.loot + 1] = entry
            end
        end
    end
    state.looting = false

    if #received > 0 then
        notify(src, ('%s ~g~%s'):format(T('cashrecieved'), table.concat(received, ', ')))
    end
    if #state.loot > 0 then
        notify(src, T('safe_full'))
    else
        state.safe = 'empty'
        if #received == 0 then notify(src, T('safe_empty')) end
        broadcastState(id)
    end
end

ESX.RegisterServerCallback('loffe_robbery:safeStart', function(src, cb, id, method)
    local store, state = Stores[id], states[id]
    if not store or not store.safe or isPolice(src) or not isNear(src, store.safe, 4.0) then return cb(false) end

    local safe = store.safe
    if method ~= 'lockpick' and method ~= 'dial' then return cb(false) end
    if safe.method ~= 'choice' and safe.method ~= method then return cb(false) end
    if not state.robbed then return cb(false, T('safe_secured')) end
    if state.safe ~= 'locked' then return cb(false) end
    if state.cracking and state.cracking.src ~= src then return cb(false, T('safe_busy')) end

    local now = GetGameTimer()
    if now - state.robbedAt > Config.Safe.window * 60000 then return cb(false, T('safe_expired')) end
    if state.retryAt and now < state.retryAt then
        return cb(false, T('safe_blocked', math.ceil((state.retryAt - now) / 1000)))
    end

    local settings = Config.Safe.difficulty[safe.difficulty] or Config.Safe.difficulty.medium
    local rules = {}
    for key, value in pairs(settings[method]) do rules[key] = value end

    if method == 'lockpick' and Config.Safe.lockpickItem then
        local count = itemCount(ESX.GetPlayerFromId(src), Config.Safe.lockpickItem)
        if count < 1 then return cb(false, T('safe_no_item')) end
        rules.picks = math.min(rules.picks, count)
    end

    state.cracking = {
        src = src,
        method = method,
        startedAt = now,
        minTime = 500 * (rules.stages or rules.numbers),
        picks = rules.picks or 0
    }
    cb(true, rules)
end)

-- mistakes: abgebrochene Dietriche bzw. falsche Zahlen
RegisterNetEvent('loffe_robbery:safeFinish', function(id, success, mistakes)
    local src = source
    local store, state = Stores[id], states[id]
    local session = state and state.cracking
    if not store or not session or session.src ~= src then return end
    state.cracking = nil

    mistakes = math.max(0, math.floor(tonumber(mistakes) or 0))
    if session.method == 'lockpick' and Config.Safe.lockpickItem then
        local xPlayer = ESX.GetPlayerFromId(src)
        local broken = math.min(mistakes, session.picks, itemCount(xPlayer, Config.Safe.lockpickItem))
        if broken > 0 then xPlayer.removeInventoryItem(Config.Safe.lockpickItem, broken) end
    end

    if success == true then
        if GetGameTimer() - session.startedAt < session.minTime or not isNear(src, store.safe, 5.0) then return end
        state.safe = 'open'
        state.loot = rollLoot(store.safe.loot)
        broadcastState(id)
        giveLoot(src, id)
    elseif mistakes > 0 then
        state.retryAt = GetGameTimer() + Config.Safe.retryDelay * 1000
        notify(src, T('safe_failed'))
    end
end)

RegisterNetEvent('loffe_robbery:safeTake', function(id)
    local src = source
    local store, state = Stores[id], states[id]
    if not store or not store.safe or state.safe ~= 'open' or isPolice(src) then return end
    if isNear(src, store.safe, 4.0) then giveLoot(src, id) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    threatening[src] = nil
    for _, state in pairs(states) do
        if state.cracking and state.cracking.src == src then state.cracking = nil end
    end
end)

---------------------------------------------------------------------------
-- Creator (nur Admins, jede Aktion wird hier geprüft)
---------------------------------------------------------------------------

local function collectNames(source, fallbackKey)
    local list = {}
    for key, entry in pairs(source or {}) do
        if type(entry) == 'table' then
            local name = entry.name or (type(key) == 'string' and key) or entry[fallbackKey]
            if name then list[#list + 1] = { name = name, label = entry.label or name } end
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

local function getItems()
    local items, weapons = {}, {}
    local ox = GetResourceState('ox_inventory') == 'started'

    local ok, all = pcall(function()
        if ox then return exports.ox_inventory:Items() end
        local current = GetESX()
        return current.GetItems and current.GetItems() or current.Items
    end)
    for _, item in ipairs(collectNames(ok and all or {})) do
        local list = item.name:upper():sub(1, 7) == 'WEAPON_' and weapons or items
        list[#list + 1] = item
    end

    if not ox then
        local found, list = pcall(function() return ESX.GetWeaponList() end)
        weapons = collectNames(found and list or {})
    end
    return items, weapons
end

-- Ohne auslesbare Liste (sehr altes ESX, fremdes Inventar) kann nicht geprüft werden, dann wird der Name akzeptiert
local function buildItemCheck()
    local items, weapons = getItems()
    local known = { item = {}, weapon = {} }
    for _, item in ipairs(items) do known.item[item.name] = true end
    for _, weapon in ipairs(weapons) do known.weapon[weapon.name:upper()] = true end
    return function(kind, name)
        return next(known[kind]) == nil or known[kind][name] == true
    end
end

local function creatorStores()
    local list = {}
    for _, store in pairs(Stores) do list[#list + 1] = store end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

RegisterCommand('storerobcreator', function(src)
    if src == 0 then
        print('[loffe_robbery] /storerobcreator kann nur im Spiel benutzt werden.')
        return
    end
    if not isAdmin(src) then
        notify(src, '~r~Dafür fehlen dir die Rechte.')
        return
    end

    local items, weapons = getItems()
    TriggerClientEvent('loffe_robbery:openCreator', src, {
        stores = creatorStores(),
        items = items,
        weapons = weapons,
        models = Config.Safe.models
    })
end, false)

ESX.RegisterServerCallback('loffe_robbery:saveStore', function(src, cb, data)
    if not isAdmin(src) then return cb({ error = 'Dafür fehlen dir die Rechte.' }) end

    local store, err = SaveStore(data, buildItemCheck())
    if not store then return cb({ error = err }) end

    states[store.id] = newState()
    print(('[loffe_robbery] %s (%s) hat Laden #%d "%s" gespeichert'):format(GetPlayerName(src), src, store.id, store.name))
    TriggerClientEvent('loffe_robbery:storeChanged', -1, store.id, publicStore(store.id), publicState(store.id))
    cb({ id = store.id, stores = creatorStores() })
end)

ESX.RegisterServerCallback('loffe_robbery:deleteStore', function(src, cb, id)
    if not isAdmin(src) then return cb({ error = 'Dafür fehlen dir die Rechte.' }) end
    if not DeleteStore(id) then return cb({ error = 'Der Laden konnte nicht gelöscht werden.' }) end

    states[id] = nil
    print(('[loffe_robbery] %s (%s) hat Laden #%d gelöscht'):format(GetPlayerName(src), src, id))
    TriggerClientEvent('loffe_robbery:storeChanged', -1, id, false, false)
    cb({ stores = creatorStores() })
end)

ESX.RegisterServerCallback('loffe_robbery:getStores', function(_, cb)
    local list = {}
    for id in pairs(Stores) do
        list[#list + 1] = { store = publicStore(id), state = publicState(id) }
    end
    cb(list)
end)

LoadStores()
for id in pairs(Stores) do states[id] = newState() end
