-- Nationalität für ESX (z.B. mit um-multicharacter).
-- um-multicharacter speichert keine Nationalität. Deshalb wählt der Spieler sie
-- direkt nach der Charaktererstellung einmalig aus; sie wird in users.<Column> gespeichert.
Nationality = {}

local C = Config.NationalitySelect
local cache = {}     -- [identifier] = 'DEUTSCHLAND' | false (noch nicht gewählt)
local allowed = {}
for _, v in ipairs(C.Options) do allowed[v:upper()] = v end

local function enabled()
    return C.Enabled and Bridge.IsESX()
end
Nationality.Enabled = enabled

local function identifierOf(src)
    local x = Bridge.GetESXPlayer and Bridge.GetESXPlayer(src)
    return x and x.identifier
end

local function column()
    -- nur einfache Spaltennamen zulassen (wird in SQL eingesetzt)
    return (C.Column or 'nationality'):gsub('[^%w_]', '')
end

local function query(sql, params)
    local p = promise.new()
    exports.oxmysql:query(sql, params, function(rows) p:resolve(rows or {}) end)
    return Citizen.Await(p)
end

--- Lädt die Nationalität aus der DB in den Cache.
function Nationality.Load(identifier)
    if not identifier then return nil end
    local rows = query(('SELECT `%s` AS nat FROM users WHERE identifier = ? LIMIT 1'):format(column()), { identifier })
    local nat = rows[1] and rows[1].nat
    cache[identifier] = (nat and nat ~= '') and tostring(nat) or false
    return cache[identifier]
end

--- Synchron (aus dem Cache) – wird von Bridge.GetCharacter benutzt.
function Nationality.Get(identifier)
    local v = identifier and cache[identifier]
    return v or nil
end

--- true, wenn der Spieler seine Nationalität noch wählen muss.
function Nationality.IsPending(src)
    if not enabled() then return false end
    local id = identifierOf(src)
    -- nil = noch nicht geladen (z.B. Starter-Items direkt nach der Erstellung) -> lieber warten
    return id ~= nil and not cache[id]
end

-- Spalte automatisch anlegen
CreateThread(function()
    Wait(500)
    if not enabled() or not C.AutoCreateColumn then return end
    local rows = query([[SELECT COUNT(*) AS c FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'users' AND COLUMN_NAME = ?]], { column() })
    if rows[1] and tonumber(rows[1].c) == 0 then
        query(('ALTER TABLE users ADD COLUMN `%s` VARCHAR(50) NULL DEFAULT NULL'):format(column()), {})
        print(('[ms_license] Spalte users.%s angelegt.'):format(column()))
    end
    for _, id in ipairs(GetPlayers()) do
        Nationality.Load(identifierOf(tonumber(id)))
    end
end)

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer)
    if not enabled() then return end
    CreateThread(function() Nationality.Load(xPlayer and xPlayer.identifier or identifierOf(playerId)) end)
end)

-- Client fragt nach dem Spawn: Muss ich noch wählen?
lib.callback.register('ms_license:nat:needs', function(src)
    if not enabled() then return false end
    local id = identifierOf(src)
    if not id then return false end
    if cache[id] == nil then Nationality.Load(id) end
    if cache[id] ~= false then return false end
    return { options = C.Options, allowCustom = C.AllowCustom }
end)

--- Eigene Karten im Inventar auf die neue Nationalität setzen und fehlende Fotos nachholen.
local function refreshOwnCards(src, nat)
    local ox = exports.ox_inventory
    for item in pairs(Config.Licenses) do
        for _, card in ipairs(MS.GetOwnCards(src, item)) do
            local meta = card.metadata
            meta.nationality = MS.upper(nat)
            if Photo.Enabled() and not meta.photo then meta.photo = Photo.NewId() end
            ox:SetMetadata(src, card.slot, meta)
            if Photo.Enabled() and not Photo.Get(meta.photo) then Photo.Capture(src, meta.photo) end
        end
    end
end

local function setNationality(src, value, force)
    local id = identifierOf(src)
    if not id then return false end
    if type(value) ~= 'string' then return false end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    if #value < 2 or #value > 40 or value:find('[%c<>{}]') then return false end

    local known = allowed[value:upper()]
    if not known and not C.AllowCustom and not force then return false end
    value = known or value

    if not force and cache[id] ~= false then return false end -- nur einmal wählbar

    query(('UPDATE users SET `%s` = ? WHERE identifier = ?'):format(column()), { value, id })
    cache[id] = value
    refreshOwnCards(src, value)
    return true
end

lib.callback.register('ms_license:nat:set', function(src, value)
    if not enabled() then return false end
    return setNationality(src, value, false)
end)

-- Admin: Nationalität ändern
lib.addCommand('setnationality', {
    help = 'Nationalität eines Charakters setzen',
    params = {
        { name = 'target', type = 'playerId', help = 'Spieler-ID' },
        { name = 'land', type = 'longString', help = 'z.B. Deutschland' },
    },
    restricted = Config.AdminGroup,
}, function(source, args)
    local ok = enabled() and setNationality(args.target, args.land, true)
    local msg = ok and ('Nationalität von %s: %s'):format(GetPlayerName(args.target), args.land) or 'Nationalität konnte nicht gesetzt werden.'
    if source > 0 then MS.notify(source, ok and 'success' or 'error', msg) else print('[ms_license] ' .. msg) end
end)
