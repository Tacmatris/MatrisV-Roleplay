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
    last[source] = nil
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
