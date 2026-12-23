local ESX = LoadESX()

local balances = {}     -- [vaultKey] = Kontostand
local points = {}       -- [id] = Punkt
local lastAction = {}   -- [playerId] = Zeitpunkt der letzten Transaktion
local ready = false

local POINT_TYPES = { zone = true, mark = true, prop = true }

local function notify(src, msg)
    TriggerClientEvent(Config.NotificationEvent, src, msg)
end

---------------------------------------------------------------------
-- Datenbank
---------------------------------------------------------------------

local function insertPoint(p)
    return MySQL.Sync.insert('INSERT INTO ' .. Config.PointsTable ..
        ' (vault, action, type, model, x, y, z, heading) VALUES (@vault, @action, @type, @model, @x, @y, @z, @heading)', {
        ['@vault'] = p.vault,
        ['@action'] = p.action,
        ['@type'] = p.type,
        ['@model'] = p.model or '',
        ['@x'] = p.x,
        ['@y'] = p.y,
        ['@z'] = p.z,
        ['@heading'] = p.heading or 0.0
    })
end

local function loadBalance(vault)
    local tbl, col, id = Config.DBTable, 'faction', vault.key
    if vault.globalId then
        tbl, col, id = Config.GlobalTable, 'id', vault.globalId
    end

    local amount = MySQL.Sync.fetchScalar(('SELECT amount FROM %s WHERE %s = @id'):format(tbl, col), { ['@id'] = id })
    if amount == nil then
        MySQL.Sync.execute(('INSERT INTO %s (%s, amount) VALUES (@id, 0)'):format(tbl, col), { ['@id'] = id })
        amount = 0
    end
    balances[vault.key] = math.floor(tonumber(amount))
end

-- Relativ speichern, damit die Reihenfolge der Abfragen egal ist
local function changeBalance(vault, delta)
    balances[vault.key] = balances[vault.key] + delta

    local tbl, col, id = Config.DBTable, 'faction', vault.key
    if vault.globalId then
        tbl, col, id = Config.GlobalTable, 'id', vault.globalId
    end
    MySQL.Async.execute(('UPDATE %s SET amount = amount + @delta WHERE %s = @id'):format(tbl, col), {
        ['@delta'] = delta,
        ['@id'] = id
    })
end

local function loadPoints()
    local exists = MySQL.Sync.fetchScalar(
        'SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = @t',
        { ['@t'] = Config.PointsTable })

    if tonumber(exists) == 0 then
        MySQL.Sync.execute('CREATE TABLE IF NOT EXISTS ' .. Config.PointsTable .. [[ (
            id INT AUTO_INCREMENT PRIMARY KEY,
            vault VARCHAR(50) NOT NULL,
            action VARCHAR(10) NOT NULL,
            type VARCHAR(10) NOT NULL,
            model VARCHAR(80) NOT NULL DEFAULT '',
            x DOUBLE NOT NULL,
            y DOUBLE NOT NULL,
            z DOUBLE NOT NULL,
            heading DOUBLE NOT NULL DEFAULT 0
        )]], {})

        -- Erster Start: Punkte aus der config.lua übernehmen
        for key, vault in pairs(Vaults) do
            for action, c in pairs({ deposit = vault.depositPoint, withdraw = vault.withdrawPoint }) do
                insertPoint({ vault = key, action = action, type = 'zone', x = c.x, y = c.y, z = c.z })
            end
        end
    end

    for _, row in ipairs(MySQL.Sync.fetchAll('SELECT * FROM ' .. Config.PointsTable, {})) do
        if Vaults[row.vault] then
            points[row.id] = {
                id = row.id,
                vault = row.vault,
                action = row.action,
                type = row.type,
                model = row.model,
                x = row.x + 0.0,
                y = row.y + 0.0,
                z = row.z + 0.0,
                heading = row.heading + 0.0
            }
        else
            print(('^3[ms_frakkonto] Punkt %s ignoriert: Kasse "%s" fehlt in der config.lua^0'):format(row.id, row.vault))
        end
    end
end

MySQL.ready(function()
    MySQL.Sync.execute('CREATE TABLE IF NOT EXISTS ' .. Config.DBTable .. [[ (
        faction VARCHAR(50) PRIMARY KEY,
        amount BIGINT NOT NULL DEFAULT 0
    )]], {})
    MySQL.Sync.execute('CREATE TABLE IF NOT EXISTS ' .. Config.GlobalTable .. [[ (
        id INT PRIMARY KEY,
        amount BIGINT NOT NULL DEFAULT 0
    )]], {})

    for _, vault in pairs(Vaults) do loadBalance(vault) end
    loadPoints()
    ready = true
end)

---------------------------------------------------------------------
-- Ein- und Auszahlen
---------------------------------------------------------------------

local function isNear(src, point)
    if GetConvar('onesync', 'off') == 'off' then return true end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vector3(point.x, point.y, point.z)) <= Config.ServerDistance
end

local function canWithdraw(xPlayer, vault)
    return xPlayer.job.name == vault.job and xPlayer.job.grade >= vault.grade
end

-- Nur ganze, positive Beträge. Fängt auch NaN und unendlich ab.
local function parseAmount(value)
    local amount = tonumber(value)
    if not amount or amount ~= amount or amount < 1 or amount > 2 ^ 53 or amount % 1 ~= 0 then return nil end
    return math.floor(amount)
end

local function getCharacterName(xPlayer)
    local first, last = xPlayer.get('firstName'), xPlayer.get('lastName')
    local name = first and last and (first .. ' ' .. last) or xPlayer.getName()
    -- Steuerzeichen entfernen, sonst könnten Namen die Nachricht umfärben
    return (tostring(name):gsub('[~<>]', ''))
end

-- Schickt die GTA-Nachricht an alle Mitglieder und den Spieler selbst
local function announce(src, xPlayer, vault, action, amount)
    local name = getCharacterName(xPlayer)

    for _, playerId in ipairs(ESX.GetPlayers()) do
        local target = ESX.GetPlayerFromId(playerId)
        if target and (tonumber(playerId) == src or target.job.name == vault.job) then
            TriggerClientEvent('ms_frakkonto:announce', playerId, vault.key, action, name, amount)
        end
    end
end

RegisterNetEvent('ms_frakkonto:transaction', function(pointId, action, value)
    local src = source
    local xPlayer = ESX.GetPlayerFromId(src)
    local point = points[pointId]
    if not ready or not xPlayer or not point or not ActionAllowed(point.action, action) then return end

    local now = GetGameTimer()
    if lastAction[src] and now - lastAction[src] < 1000 then
        return notify(src, 'Bitte warte einen Moment.')
    end
    lastAction[src] = now

    if not isNear(src, point) then return notify(src, 'Du bist zu weit entfernt.') end

    local amount = parseAmount(value)
    if not amount then return notify(src, 'Ungültiger Betrag.') end

    local vault = Vaults[point.vault]

    if action == 'deposit' then
        if xPlayer.getMoney() < amount then return notify(src, 'Nicht genug Geld.') end
        xPlayer.removeMoney(amount)
        changeBalance(vault, amount)
    else
        if not canWithdraw(xPlayer, vault) then return notify(src, 'Keine Berechtigung.') end
        if balances[vault.key] < amount then return notify(src, 'Nicht genug in der Kasse.') end
        changeBalance(vault, -amount)
        xPlayer.addMoney(amount)
    end

    announce(src, xPlayer, vault, action, amount)
end)

AddEventHandler('playerDropped', function()
    lastAction[source] = nil
end)

lib.callback.register('ms_frakkonto:getBalance', function(src, pointId)
    local xPlayer = ESX.GetPlayerFromId(src)
    local point = points[pointId]
    if not xPlayer or not point or not canWithdraw(xPlayer, Vaults[point.vault]) then return nil end
    return balances[point.vault]
end)

lib.callback.register('ms_frakkonto:getPoints', function()
    while not ready do Wait(100) end
    local list = {}
    for _, point in pairs(points) do list[#list + 1] = point end
    return list
end)

---------------------------------------------------------------------
-- Creator
---------------------------------------------------------------------

local function isCreator(src)
    if IsPlayerAceAllowed(src, 'ms_frakkonto.creator') then return true end

    local xPlayer = ESX.GetPlayerFromId(src)
    local group = xPlayer and xPlayer.getGroup()
    for _, allowed in ipairs(Config.CreatorGroups) do
        if group == allowed then return true end
    end
    return false
end

local function finite(n)
    return type(n) == 'number' and n == n and math.abs(n) < 100000
end

RegisterCommand(Config.CreatorCommand, function(src)
    if src == 0 then return print('Dieser Befehl geht nur ingame.') end
    if not isCreator(src) then
        local xPlayer = ESX.GetPlayerFromId(src)
        local group = tostring(xPlayer and xPlayer.getGroup())
        print(('^3[ms_frakkonto] Creator für Spieler %s abgelehnt: Gruppe "%s" fehlt in Config.CreatorGroups^0'):format(src, group))
        return notify(src, ('Keine Berechtigung für den Creator. Deine Gruppe: %s'):format(group))
    end
    if not ready then
        return notify(src, 'Die Datenbank ist noch nicht geladen. Bleibt das so, steht der Fehler in der Serverkonsole.')
    end
    TriggerClientEvent('ms_frakkonto:openCreator', src)
end, false)

lib.callback.register('ms_frakkonto:createPoint', function(src, data)
    if not ready or not isCreator(src) or type(data) ~= 'table' then return false end
    if not Vaults[data.vault] or not ActionLabels[data.action] or not POINT_TYPES[data.type] then return false end
    if not finite(data.x) or not finite(data.y) or not finite(data.z) or not finite(data.heading) then return false end

    local model = ''
    if data.type ~= 'zone' then
        model = data.model
        if type(model) ~= 'string' or #model > 80 or not model:match('^%-?[%w_%-%.]+$') then return false end
    end

    local point = {
        vault = data.vault,
        action = data.action,
        type = data.type,
        model = model,
        x = data.x + 0.0,
        y = data.y + 0.0,
        z = data.z + 0.0,
        heading = data.heading + 0.0
    }
    point.id = insertPoint(point)
    if not point.id then return false end

    points[point.id] = point
    TriggerClientEvent('ms_frakkonto:setPoint', -1, point)
    return true
end)

lib.callback.register('ms_frakkonto:editPoint', function(src, id, vault, action)
    local point = points[id]
    if not isCreator(src) or not point or not Vaults[vault] or not ActionLabels[action] then return false end

    point.vault, point.action = vault, action
    MySQL.Sync.execute('UPDATE ' .. Config.PointsTable .. ' SET vault = @vault, action = @action WHERE id = @id', {
        ['@vault'] = vault,
        ['@action'] = action,
        ['@id'] = id
    })
    TriggerClientEvent('ms_frakkonto:setPoint', -1, point)
    return true
end)

lib.callback.register('ms_frakkonto:deletePoint', function(src, id)
    if not isCreator(src) or not points[id] then return false end

    points[id] = nil
    MySQL.Sync.execute('DELETE FROM ' .. Config.PointsTable .. ' WHERE id = @id', { ['@id'] = id })
    TriggerClientEvent('ms_frakkonto:removePoint', -1, id)
    return true
end)
