-- Führerschein-Klassen aus esx_license (wird von esx_dmvschool befüllt).
-- Auf der Karte steht nur, was der Spieler wirklich bestanden hat.
Driver = {}

local ox = exports.ox_inventory
local cache = {}        -- [src] = { 'M', 'B', ... }
local classByLicense = {}
for _, e in ipairs(Config.DriverSync.Classes) do classByLicense[e.license] = e.class end

function Driver.Enabled()
    return Config.DriverSync.Enabled and GetResourceState('es_extended') == 'started'
end

local function query(sql, params)
    local p = promise.new()
    exports.oxmysql:query(sql, params, function(rows) p:resolve(rows or {}) end)
    return Citizen.Await(p)
end

local function identifierOf(src)
    local char = Bridge.GetCharacter(src)
    return char and char.identifier
end

local function hasLicense(identifier, licType)
    local rows = query('SELECT 1 FROM user_licenses WHERE owner = ? AND type = ? LIMIT 1', { identifier, licType })
    return rows[1] ~= nil
end

function Driver.SameClasses(a, b)
    a, b = a or {}, b or {}
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

--- Liest die bestandenen Klassen aus der Datenbank (und aktualisiert den Cache).
function Driver.FetchClasses(src)
    local identifier = identifierOf(src)
    if not identifier then return cache[src] or {} end

    local have = {}
    for _, row in ipairs(query('SELECT type FROM user_licenses WHERE owner = ?', { identifier })) do
        have[row.type] = true
    end

    local classes = {}
    for _, e in ipairs(Config.DriverSync.Classes) do
        if have[e.license] then classes[#classes + 1] = e.class end
    end

    cache[src] = classes
    return classes
end

function Driver.GetCachedClasses(src)
    return cache[src]
end

--- Aktualisiert alle EIGENEN Führerscheine im Inventar des Spielers.
--- Geklaute Karten (anderer Inhaber) bleiben unverändert.
---@return number ownCards, table classes
function Driver.UpdateCards(src)
    local itemName = MS.resolveItem('driver')
    local identifier = identifierOf(src)
    local classes = Driver.FetchClasses(src)
    if not itemName or not identifier then return 0, classes end

    local own = 0
    for _, item in pairs(ox:Search(src, 'slots', itemName) or {}) do
        local meta = item.metadata or {}
        if meta.owner == identifier then
            own = own + 1
            if #classes == 0 and Config.DriverSync.RemoveWhenEmpty then
                ox:RemoveItem(src, itemName, 1, nil, item.slot)
                MS.notify(src, 'error', Config.Locale.dl_revoked)
            elseif not Driver.SameClasses(meta.classes, classes) then
                meta.classes = classes
                ox:SetMetadata(src, item.slot, meta)
                MS.notify(src, 'inform', Config.Locale.dl_updated:format(table.concat(classes, ', ')))
            end
        end
    end
    return own, classes
end

-- esx_license schreibt asynchron in die DB -> kurz warten, bis die Änderung da ist
local function waitForDb(src, licType, shouldExist)
    local identifier = identifierOf(src)
    if not identifier then return end
    for _ = 1, 10 do
        if hasLicense(identifier, licType) == shouldExist then return end
        Wait(300)
    end
end

local function onLicenseChanged(target, licType, added)
    if not Driver.Enabled() or not classByLicense[licType] then return end
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end

    CreateThread(function()
        waitForDb(target, licType, added)

        local own, classes = 0, nil
        if Config.DriverSync.UpdateCards then
            own, classes = Driver.UpdateCards(target)
        else
            classes = Driver.FetchClasses(target)
        end

        -- Fahrprüfung bestanden und noch kein eigener Führerschein -> ausstellen
        if added and own == 0 and Config.DriverSync.AutoGive and #classes > 0 then
            MS.GiveLicense(target, 'driver')
        end
    end)
end

-- esx_dmvschool ruft beim Bestehen 'esx_license:addLicense' auf
AddEventHandler('esx_license:addLicense', function(target, licType)
    onLicenseChanged(target, licType, true)
end)

-- z.B. Polizei entzieht den Führerschein
AddEventHandler('esx_license:removeLicense', function(target, licType)
    onLicenseChanged(target, licType, false)
end)

-- Cache beim Einloggen / Resource-Start füllen
AddEventHandler('esx:playerLoaded', function(playerId)
    if not Driver.Enabled() then return end
    CreateThread(function() Driver.FetchClasses(playerId) end)
end)

CreateThread(function()
    Wait(1000)
    if not Driver.Enabled() then return end
    for _, id in ipairs(GetPlayers()) do
        Driver.FetchClasses(tonumber(id))
    end
end)

AddEventHandler('playerDropped', function()
    cache[source] = nil
end)
