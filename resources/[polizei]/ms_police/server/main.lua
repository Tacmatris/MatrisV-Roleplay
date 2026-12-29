ESX = exports.es_extended:getSharedObject()
Police = {}

local ready = false

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `ms_police_evidence` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `type` VARCHAR(16) NOT NULL,
            `data` LONGTEXT NOT NULL,
            `officer` VARCHAR(80) NOT NULL,
            `result` TEXT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `ms_police_persons` (
            `identifier` VARCHAR(80) NOT NULL,
            `name` VARCHAR(100) NOT NULL,
            `officer` VARCHAR(80) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `ms_police_weapon_prints` (
            `trace` VARCHAR(24) NOT NULL,
            `identifier` VARCHAR(80) NOT NULL,
            `held_at` INT UNSIGNED NOT NULL,
            PRIMARY KEY (`trace`, `identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await('DELETE FROM `ms_police_weapon_prints` WHERE `held_at` < ?', { os.time() - Config.Prints.weaponDays * 86400 })
    ready = true
end)

function Police.waitReady()
    while not ready do Wait(50) end
end

function Police.notify(source, kind, text, title)
    TriggerClientEvent('ox_lib:notify', source, { type = kind, title = title, description = text, duration = 6000 })
end

local function onDuty(job)
    return not Config.RequireDuty or job.onDuty ~= false
end

-- Polizist im Dienst? Mit jobs = { [Jobname] = Rang } nur diese Jobs. Gibt den xPlayer zurück, sonst nil.
function Police.officer(source, jobs)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not xPlayer.job or not onDuty(xPlayer.job) then return nil end
    return Util.jobAllowed(jobs or Config.Jobs, xPlayer.job) and xPlayer or nil
end

function Police.coords(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped), ped
end

function Police.near(source, coords, distance)
    local own = Police.coords(source)
    return own ~= nil and #(own - vec3(coords.x, coords.y, coords.z)) <= distance
end

-- Nächster anderer Spieler in diesem Umkreis
function Police.nearest(source, distance)
    local coords = Police.coords(source)
    local bucket, best = GetPlayerRoutingBucket(source), nil
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local other = id ~= source and GetPlayerRoutingBucket(id) == bucket and Police.coords(id)
        local gap = coords and other and #(coords - other)
        if gap and gap <= distance then best, distance = id, gap end
    end
    return best
end

function Police.hasItem(source, item)
    local slots = exports.ox_inventory:Search(source, 'slots', item)
    return slots ~= nil and slots ~= false and next(slots) ~= nil
end

-- Gerät, das man an einer Person benutzt: als Item an der nächsten Person oder mit ox_target an einer bestimmten.
-- start(source, id) legt los, sobald alles geprüft ist.
local personItems = {}
function Police.personItem(cfg, start)
    personItems[cfg.item] = function(source, id)
        if not Police.officer(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
        id = id or Police.nearest(source, cfg.distance)
        local coords = id and id ~= source and Police.coords(id)
        if not coords or GetPlayerRoutingBucket(id) ~= GetPlayerRoutingBucket(source) or not Police.near(source, coords, cfg.distance + 1.0) then
            return Police.notify(source, 'error', 'Es steht niemand nah genug bei dir.')
        end
        start(source, id)
    end
    ESX.RegisterUsableItem(cfg.item, function(source) personItems[cfg.item](source) end)
end

RegisterNetEvent('ms_police:person', function(item, id)
    local source = source
    id = math.tointeger(tonumber(id))
    if not id or type(item) ~= 'string' or not personItems[item] or not Police.throttle(source, 'person', 500) then return end
    if not Police.hasItem(source, item) then return Police.notify(source, 'error', 'Das hast du nicht dabei.') end
    personItems[item](source, id)
end)

-- Handlung mit Fortschrittsanzeige. Der Client zeigt sie nur an, Dauer und Ergebnis bestimmt der Server.
-- action = { label, time, anim, prop, item, finish = function() return ok, Text oder Zeilen, Titel end }
-- item verschwindet sofort aus dem Inventar. Wird abgebrochen oder klappt es nicht, kommt es zurück.
local actions, actionId = {}, 0
local function refund(source, action)
    if action.item then exports.ox_inventory:AddItem(source, action.item, 1) end
end

function Police.action(source, action)
    local running, now = actions[source], GetGameTimer()
    if running and now - running.start < running.time + 5000 then
        return Police.notify(source, 'error', 'Du bist noch beschäftigt.')
    end
    if running then -- hat sich nie zurückgemeldet
        actions[source] = nil
        refund(source, running)
    end
    if action.item and not exports.ox_inventory:RemoveItem(source, action.item, 1) then
        return Police.notify(source, 'error', 'Das hast du nicht mehr dabei.')
    end
    actionId = actionId + 1
    actions[source] = { id = actionId, start = now, time = action.time, item = action.item, finish = action.finish }
    TriggerClientEvent('ms_police:action', source, actionId, action.label, action.time, action.anim, action.prop)
end

RegisterNetEvent('ms_police:action:cancel', function(id)
    local source = source
    local action = actions[source]
    if not action or action.id ~= id then return end
    actions[source] = nil
    refund(source, action)
end)

lib.callback.register('ms_police:action:finish', function(source, id)
    local action = actions[source]
    if not action or action.id ~= id then return false, 'Abgebrochen.' end
    actions[source] = nil
    if GetGameTimer() - action.start < action.time - 500 then
        refund(source, action)
        return false, 'Abgebrochen.'
    end
    local result = table.pack(action.finish())
    if not result[1] then refund(source, action) end
    return table.unpack(result, 1, result.n)
end)

-- Einfache Bremse je Spieler und Vorgang
local last = {}
function Police.throttle(source, key, ms)
    local now = GetGameTimer()
    last[source] = last[source] or {}
    if last[source][key] and now - last[source][key] < ms then return false end
    last[source][key] = now
    return true
end

AddEventHandler('playerDropped', function()
    last[source], actions[source] = nil, nil
end)

-- Codes für DNA, Fingerabdruck und Ballistik. Der geheime Schlüssel entsteht beim ersten Start,
-- damit niemand aus einem Code auf die Person schließen kann.
local salt = GetResourceKvpString('salt')
if not salt or salt == '' then
    salt = ('%d:%d:%d'):format(os.time(), math.random(1, 2147483647), math.random(1, 2147483647))
    SetResourceKvp('salt', salt)
end

function Police.code(prefix, value)
    return ('%s-%s'):format(prefix, Util.code(joaat(('%s|%s|%s'):format(salt, prefix, value))))
end

lib.addCommand('polpos', {
    help = 'Eigene Position für die ms_police-Config in die Zwischenablage kopieren',
    restricted = 'group.admin',
}, function(source)
    if source == 0 then return end
    local coords, ped = Police.coords(source)
    if not coords then return end
    local vehicle = GetVehiclePedIsIn(ped, false)
    local entity = vehicle ~= 0 and vehicle or ped
    local c = GetEntityCoords(entity)
    TriggerClientEvent('ms_police:clipboard', source, ('vec4(%.2f, %.2f, %.2f, %.1f)'):format(c.x, c.y, c.z, GetEntityHeading(entity)))
end)
