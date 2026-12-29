-- Wer bekommt was? Jedes Ding in der Welt (Brand, Schlauch, Gerät, Einsatzstelle) meldet sich hier mit Position und Radius an.
-- Nur Spieler in diesem Umkreis erfahren davon und bekommen Änderungen. Wer weggeht, bekommt "leave" und räumt auf.
Scope = {}

local objects = {}     -- [Schlüssel] = { kind, id, coords, radius, data, bucket, subs = { [source] = true } }
local ready = {}       -- Clients, die geladen haben
local positions = {}   -- [source] = { coords, bucket }

local function key(kind, id) return kind .. ':' .. id end

-- coords: Vektor oder Funktion, data: Funktion, die den ganzen Stand für einen neuen Zuschauer liefert
function Scope.add(kind, id, coords, radius, data, bucket)
    objects[key(kind, id)] = { kind = kind, id = id, coords = coords, radius = radius, data = data, bucket = bucket or 0, subs = {} }
end

function Scope.remove(kind, id)
    local o = objects[key(kind, id)]
    if not o then return end
    objects[key(kind, id)] = nil
    for source in pairs(o.subs) do TriggerClientEvent('ms_firejob:scope', source, { { 'leave', kind, id } }) end
end

-- Änderung an alle, die es gerade sehen
function Scope.push(kind, id, data)
    local o = objects[key(kind, id)]
    if not o then return end
    for source in pairs(o.subs) do TriggerClientEvent('ms_firejob:scope', source, { { 'update', kind, id, data } }) end
end

function Scope.subs(kind, id)
    local o, list = objects[key(kind, id)], {}
    if o then for source in pairs(o.subs) do list[#list + 1] = source end end
    return list
end

function Scope.watched(kind, id)
    local o = objects[key(kind, id)]
    return o ~= nil and next(o.subs) ~= nil
end

function Scope.positions() return positions end

local function tick()
    for source in pairs(ready) do
        local coords = FW.coords(source)
        positions[source] = coords and { coords = coords, bucket = GetPlayerRoutingBucket(source) } or nil
    end

    local batches = {}
    local function send(source, message)
        batches[source] = batches[source] or {}
        table.insert(batches[source], message)
    end

    for _, o in pairs(objects) do
        local at = o.coords
        if type(at) == 'function' then at = at() end      -- nil, wenn es das Ding gerade nicht mehr gibt
        if at then
            for source, p in pairs(positions) do
                local gap = p.bucket == o.bucket and #(p.coords - at) or math.huge
                if o.subs[source] then
                    -- etwas Spiel, damit es an der Grenze nicht flackert
                    if gap > o.radius * 1.15 then
                        o.subs[source] = nil
                        send(source, { 'leave', o.kind, o.id })
                    end
                elseif gap <= o.radius then
                    o.subs[source] = true
                    send(source, { 'enter', o.kind, o.id, o.data() })
                end
            end
        end
    end
    for source, batch in pairs(batches) do TriggerClientEvent('ms_firejob:scope', source, batch) end
end

CreateThread(function()
    while true do
        Wait(1000)
        local ok, err = pcall(tick)
        if not ok then print(('^1[ms_firejob] Scope: %s^0'):format(err)) end
    end
end)

RegisterNetEvent('ms_firejob:ready', function()
    local source = source
    if ready[source] then return end
    ready[source] = true
    Bridge.refresh(source)
    TriggerEvent('ms_firejob:playerReady', source)
end)

function Scope.ready() return ready end

AddEventHandler('playerDropped', function()
    local source = source
    ready[source], positions[source] = nil, nil
    for _, o in pairs(objects) do o.subs[source] = nil end
end)
