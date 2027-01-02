local RESOURCE <const> = GetCurrentResourceName()
local FILE <const> = 'deleted_props.json'

local props = {}
local nextId = 1
local loaded = false

local function load()
    local raw = LoadResourceFile(RESOURCE, FILE)
    if raw and raw:find('%S') then
        local ok, data = pcall(json.decode, raw)
        if not ok or type(data) ~= 'table' then
            -- Nicht weitermachen, sonst würde die Liste beim nächsten Speichern überschrieben.
            print(('^1[delprop] %s ist beschädigt. Datei reparieren oder löschen, dann Ressource neu starten.^0'):format(FILE))
            return
        end
        props = data
    end
    for _, prop in ipairs(props) do
        nextId = math.max(nextId, prop.id + 1)
    end
    loaded = true
    print(('[delprop] %d gelöschte Props geladen.'):format(#props))
end

local function save()
    if SaveResourceFile(RESOURCE, FILE, json.encode(props, { indent = true }), -1) then return true end
    print(('^1[delprop] %s konnte nicht gespeichert werden. Schreibrechte prüfen.^0'):format(FILE))
    return false
end

local function notify(src, msg)
    if src == 0 then
        print('[delprop] ' .. msg)
    else
        TriggerClientEvent('delprop:notify', src, msg)
    end
end

-- Konsole (src 0) darf immer.
local function allowed(src)
    if src ~= 0 and not IsPlayerAceAllowed(src, Config.Permission) then
        notify(src, 'Dafür hast du keine Rechte.')
        return false
    end
    if not loaded then
        notify(src, FILE .. ' ist beschädigt, siehe Serverkonsole.')
        return false
    end
    return true
end

local function restore(src, id)
    for i, prop in ipairs(props) do
        if prop.id == id then
            table.remove(props, i)
            if not save() then
                table.insert(props, i, prop)
                return notify(src, 'Fehler beim Speichern, siehe Serverkonsole.')
            end
            TriggerClientEvent('delprop:removed', -1, id)
            notify(src, ('Prop #%d (%s) wiederhergestellt.'):format(id, prop.name))
            print(('[delprop] %s hat Prop #%d (%s) wiederhergestellt.'):format(src == 0 and 'Konsole' or GetPlayerName(src), id, prop.name))
            return
        end
    end
    notify(src, ('Kein gelöschter Prop mit der ID %d.'):format(id))
end

RegisterCommand('delprop', function(src)
    if src == 0 then return print('[delprop] /delprop geht nur im Spiel.') end
    if allowed(src) then TriggerClientEvent('delprop:toggle', src) end
end, false)

RegisterCommand('undelprop', function(src, args)
    if not allowed(src) then return end
    if args[1] then
        local id = math.tointeger(tonumber(args[1]))
        if not id then return notify(src, 'Benutzung: /undelprop [ID]') end
        return restore(src, id)
    end
    if src == 0 then return print('[delprop] Benutzung: undelprop <ID>') end
    TriggerClientEvent('delprop:undoNearest', src)
end, false)

local function isCoord(n)
    return type(n) == 'number' and n > -20000 and n < 20000
end

RegisterNetEvent('delprop:add', function(model, name, x, y, z)
    local src = source
    if not allowed(src) then return end
    if math.type(model) ~= 'integer' or not (isCoord(x) and isCoord(y) and isCoord(z)) then return end
    name = type(name) == 'string' and name:match('^[%w_%-%.]+$') and name:sub(1, 64) or tostring(model)

    local coords = vector3(x, y, z)
    for _, prop in ipairs(props) do
        if prop.model == model and #(coords - vector3(prop.x, prop.y, prop.z)) <= Config.Radius then
            return notify(src, ('Ist schon gelöscht (#%d).'):format(prop.id))
        end
    end

    local prop = {
        id = nextId, model = model, name = name,
        x = x + 0.0, y = y + 0.0, z = z + 0.0,
        by = GetPlayerName(src), at = os.date('%Y-%m-%d %H:%M:%S'),
    }
    props[#props + 1] = prop
    if not save() then
        props[#props] = nil
        return notify(src, 'Fehler beim Speichern, siehe Serverkonsole.')
    end
    nextId = nextId + 1

    TriggerClientEvent('delprop:added', -1, prop)
    notify(src, ('Prop #%d (%s) dauerhaft gelöscht.'):format(prop.id, name))
    print(('[delprop] %s hat Prop #%d (%s) bei %.2f, %.2f, %.2f gelöscht.'):format(prop.by, prop.id, name, x, y, z))
end)

RegisterNetEvent('delprop:restore', function(id)
    local src = source
    if allowed(src) and math.type(id) == 'integer' then restore(src, id) end
end)

RegisterNetEvent('delprop:request', function()
    TriggerClientEvent('delprop:sync', source, props)
end)

load()
