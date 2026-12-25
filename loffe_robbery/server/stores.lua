-- Verwaltung und dauerhafte Speicherung der Läden (stores.json im Resource-Ordner)
Stores = {}

local FILE = 'stores.json'
local resource = GetCurrentResourceName()
local nextId = 1

local METHODS = { lockpick = true, dial = true, choice = true }
local LOOT_TYPES = { money = true, black_money = true, item = true, weapon = true }
local MAX_AMOUNT = 100000000

local function writeFile()
    local list = {}
    for _, store in pairs(Stores) do list[#list + 1] = store end
    table.sort(list, function(a, b) return a.id < b.id end)

    local data = json.encode({ nextId = nextId, stores = list }, { indent = true })
    return SaveResourceFile(resource, FILE, data, -1)
end

function LoadStores()
    local raw = LoadResourceFile(resource, FILE)
    if raw and raw ~= '' then
        local data = json.decode(raw)
        if type(data) ~= 'table' or type(data.stores) ~= 'table' then
            -- Bewusst abbrechen, damit eine kaputte Datei nicht mit Startdaten überschrieben wird
            error(('%s ist beschädigt. Bitte reparieren oder löschen.'):format(FILE))
        end
        for _, store in ipairs(data.stores) do
            Stores[store.id] = store
            nextId = math.max(nextId, store.id + 1)
        end
        nextId = math.max(nextId, data.nextId or 1)
        return
    end

    for _, shop in ipairs(Config.Shops) do
        Stores[nextId] = {
            id = nextId,
            name = shop.name,
            blip = shop.blip,
            cops = shop.cops,
            cooldown = shop.cooldown,
            money = { min = shop.money[1], max = shop.money[2] },
            ped = { x = shop.coords.x, y = shop.coords.y, z = shop.coords.z, h = shop.heading }
        }
        nextId = nextId + 1
    end
    writeFile()
end

local function number(value, min, max)
    value = tonumber(value)
    if not value or value ~= value or value < min or value > max then return nil end
    return value
end

local function integer(value, min, max)
    value = number(value, min, max)
    return value and math.floor(value)
end

local function position(data)
    if type(data) ~= 'table' then return nil end
    local x, y, z = number(data.x, -20000, 20000), number(data.y, -20000, 20000), number(data.z, -1000, 5000)
    if not (x and y and z) then return nil end
    return { x = x, y = y, z = z, h = number(data.h, -360, 360) or 0.0 }
end

local function distance(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

local function sanitizeLoot(list, itemExists)
    local loot = {}
    if type(list) ~= 'table' then return loot end
    if #list > 30 then return nil, 'Der Tresor kann höchstens 30 Einträge enthalten.' end

    for i, entry in ipairs(list) do
        if type(entry) ~= 'table' or not LOOT_TYPES[entry.type] then
            return nil, ('Beute %d: Art fehlt.'):format(i)
        end

        local isWeapon = entry.type == 'weapon'
        local min, max = integer(entry.min, isWeapon and 0 or 1, MAX_AMOUNT), integer(entry.max, isWeapon and 0 or 1, MAX_AMOUNT)
        if not min or not max or min > max then
            return nil, ('Beute %d: Die Menge "von" muss kleiner oder gleich "bis" sein.'):format(i)
        end

        local chance = integer(entry.chance, 1, 100)
        if not chance then return nil, ('Beute %d: Die Chance muss zwischen 1 und 100 liegen.'):format(i) end

        local name
        if entry.type == 'item' or isWeapon then
            name = type(entry.name) == 'string' and entry.name:match('^%s*(.-)%s*$') or ''
            if isWeapon then name = name:upper() end
            if name == '' or #name > 60 or not name:match('^[%w_%-]+$') then
                return nil, ('Beute %d: Der Name fehlt oder ist ungültig.'):format(i)
            end
            if not itemExists(entry.type, name) then
                return nil, ('Beute %d: "%s" gibt es auf diesem Server nicht.'):format(i, name)
            end
        end

        loot[i] = { type = entry.type, name = name, min = min, max = max, chance = chance }
    end
    return loot
end

-- Übernimmt nur bekannte und geprüfte Felder. Rückgabe: store oder nil, Fehlermeldung
local function sanitize(data, itemExists)
    if type(data) ~= 'table' then return nil, 'Ungültige Daten.' end

    local name = type(data.name) == 'string' and data.name:gsub('[%c~<>]', ''):match('^%s*(.-)%s*$') or ''
    if name == '' or #name > 50 then return nil, 'Gib dem Laden einen Namen (höchstens 50 Zeichen).' end

    local ped = position(data.ped)
    if not ped then return nil, 'Platziere zuerst den Verkäufer.' end

    local register = position(data.register)
    if register then
        register.h = nil
        register.model = integer(data.register.model, -4294967296, 4294967296)
        if not register.model then return nil, 'Wähle die Kasse noch einmal aus.' end
        if distance(ped, register) > 5.0 then
            return nil, 'Die Kasse ist mehr als 5 Meter vom Verkäufer entfernt.'
        end
    elseif not data.id then
        return nil, 'Wähle aus, welche Kasse ausgeraubt wird.'
    end

    local money = type(data.money) == 'table' and data.money or {}
    local min, max = integer(money.min, 0, MAX_AMOUNT), integer(money.max, 0, MAX_AMOUNT)
    if not min or not max or min > max then
        return nil, 'Geld in der Kasse: "von" muss kleiner oder gleich "bis" sein.'
    end

    local cops = integer(data.cops, 0, 100)
    if not cops then return nil, 'Gib an, wie viele Polizisten im Dienst sein müssen (0 bis 100).' end

    local cooldown = integer(data.cooldown, 1, 1440)
    if not cooldown then return nil, 'Die Abklingzeit muss zwischen 1 und 1440 Minuten liegen.' end

    local safe
    if type(data.safe) == 'table' then
        safe = position(data.safe)
        if not safe then return nil, 'Platziere den Tresor oder schalte ihn aus.' end
        if distance(ped, safe) > 50.0 then return nil, 'Der Tresor ist mehr als 50 Meter vom Verkäufer entfernt.' end

        for _, option in ipairs(Config.Safe.models) do
            if option.model == data.safe.model then safe.model = option.model end
        end
        if not safe.model then return nil, 'Wähle ein Tresormodell.' end
        if not METHODS[data.safe.method] then return nil, 'Wähle, wie der Tresor geknackt wird.' end
        if type(data.safe.difficulty) ~= 'string' or not Config.Safe.difficulty[data.safe.difficulty] then
            return nil, 'Wähle eine Schwierigkeit.'
        end
        safe.method = data.safe.method
        safe.difficulty = data.safe.difficulty

        local loot, err = sanitizeLoot(data.safe.loot, itemExists)
        if not loot then return nil, err end
        if #loot == 0 then return nil, 'Lege mindestens eine Beute in den Tresor.' end
        safe.loot = loot
    end

    return {
        name = name,
        blip = data.blip == true,
        cops = cops,
        cooldown = cooldown,
        money = { min = min, max = max },
        ped = ped,
        register = register,
        safe = safe
    }
end

function SaveStore(data, itemExists)
    local store, err = sanitize(data, itemExists)
    if not store then return nil, err end

    local previous
    if data.id then
        store.id = integer(data.id, 1, 1000000)
        previous = store.id and Stores[store.id]
        if not previous then return nil, 'Dieser Laden wurde inzwischen gelöscht.' end
    else
        store.id = nextId
        nextId = nextId + 1
    end

    Stores[store.id] = store
    if not writeFile() then
        Stores[store.id] = previous
        return nil, 'stores.json konnte nicht geschrieben werden. Prüfe die Dateirechte auf dem Server.'
    end
    return store
end

function DeleteStore(id)
    local previous = Stores[id]
    if not previous then return false end
    Stores[id] = nil
    if not writeFile() then
        Stores[id] = previous
        return false
    end
    return true
end
