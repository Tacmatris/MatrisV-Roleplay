-- Wachen: Blips, Spinde, Alarm-Terminals und Fahrzeughalle. Nach jeder Änderung im /stationcreator wird alles neu aufgebaut.
Stations = {}
local stations, blips, zones, points = {}, {}, {}, {}

function Stations.list() return stations end

-- ---------------------------------------------------------------------------
-- Spind
-- ---------------------------------------------------------------------------
local function itemLabel(name)
    local ok, item = pcall(function() return exports.ox_inventory:Items(name) end)
    return ok and type(item) == 'table' and item.label or name
end

local function lockerItems(id, index)
    local options = {}
    for _, entry in ipairs(Config.Locker) do
        local have = Inv.count(entry.item)
        options[#options + 1] = {
            title = itemLabel(entry.item), description = ('%d von %d dabei'):format(have, entry.max), disabled = have >= entry.max,
            icon = ('nui://ox_inventory/web/images/%s.png'):format(entry.item),
            onSelect = function()
                FW.request('locker', 'take', id, index, entry.item)
                Wait(200)
                lockerItems(id, index)
            end,
        }
    end
    lib.registerContext({ id = 'ms_firejob_locker_items', title = 'Ausrüstung', menu = 'ms_firejob_locker', options = options })
    lib.showContext('ms_firejob_locker_items')
end

local function locker(id, index)
    local suit = Gear.suit()
    lib.registerContext({
        id = 'ms_firejob_locker', title = 'Spind',
        options = {
            suit == 'turnout' and { title = 'Privatkleidung anziehen', icon = 'shirt', onSelect = function() FW.request('locker', 'suit', id, index, false) end }
                or { title = 'Einsatzkleidung anziehen', icon = 'user-shield', description = 'Schützt vor Hitze', onSelect = function() FW.request('locker', 'suit', id, index, true) end },
            { title = 'Ausrüstung nehmen', icon = 'toolbox', arrow = true, onSelect = function() lockerItems(id, index) end },
            { title = 'PA-Flaschen tauschen', icon = 'lungs', description = ('Füllt alle Flaschen auf %d bar'):format(Config.PA.fullBar), onSelect = function() FW.request('locker', 'refill', id, index) end },
            { title = 'Alles zurücklegen', icon = 'box-archive', onSelect = function() FW.request('locker', 'store', id, index) end },
        },
    })
    lib.showContext('ms_firejob_locker')
end

-- ---------------------------------------------------------------------------
-- Alarm-Terminal
-- ---------------------------------------------------------------------------
local function terminal(id, index)
    local groups, presets = { { value = 'all', label = 'Vollalarm' } }, {}
    for key, label in pairs(Config.Alarm.groups) do groups[#groups + 1] = { value = key, label = label } end
    table.sort(groups, function(a, b) return a.label < b.label end)
    for _, text in ipairs(Config.Alarm.presets) do presets[#presets + 1] = { value = text, label = text } end
    local input = lib.inputDialog('Alarmierung', {
        { type = 'select', label = 'Alarmieren', options = groups, required = true, default = Config.Alarm.defaultGroup },
        { type = 'select', label = 'Stichwort', options = presets, required = true, default = Config.Alarm.presets[1] },
        { type = 'input', label = 'Meldung', max = 200 },
        { type = 'select', label = 'Priorität', required = true, default = '2', options = { { value = '1', label = '1, Menschenleben in Gefahr' }, { value = '2', label = '2, dringend' }, { value = '3', label = '3, normal' } } },
        { type = 'checkbox', label = 'Wegpunkt auf der Karte als Einsatzort nehmen', checked = IsWaypointActive() },
    })
    if not input then return end
    local coords
    if input[5] then
        local blip = GetFirstBlipInfoId(8)
        if not DoesBlipExist(blip) then return FW.notify('error', 'Setz erst einen Wegpunkt auf der Karte.') end
        local at = GetBlipInfoIdCoord(blip)
        coords = vec3(at.x, at.y, at.z)
    end
    FW.request('alarm', 'trigger', id, index, { group = input[1], title = input[2], text = input[3], prio = tonumber(input[4]), coords = coords })
end

-- ---------------------------------------------------------------------------
-- Fahrzeughalle
-- ---------------------------------------------------------------------------
local function setup(data)
    local vehicle = FW.netEntity(data.netId, 6000)
    if not vehicle or not FW.control(vehicle) then return end
    SetVehicleOnGroundProperly(vehicle)
    SetVehicleModKit(vehicle, 0)
    if data.livery then SetVehicleLivery(vehicle, data.livery) end
    for extra, on in pairs(data.extras or {}) do SetVehicleExtra(vehicle, tonumber(extra), not on) end
    SetVehicleDirtLevel(vehicle, 0.0)
    local ok, err = pcall(Config.OnVehicleSpawned, vehicle, data.plate)
    if not ok then print(('^3[ms_firejob] Config.OnVehicleSpawned: %s^0'):format(err)) end
    if Config.Garage.warpIntoVehicle then TaskWarpPedIntoVehicle(cache.ped, vehicle, -1) end
end

local function garage(id, index)
    local options, grade = {}, Bridge.grade()
    for choice, v in ipairs(Config.Garage.vehicles) do
        local truck = Config.Vehicles[v.model]
        options[#options + 1] = {
            title = v.label, icon = v.type == 'heli' and 'helicopter' or v.type == 'boat' and 'ship' or 'truck', disabled = grade < v.grade,
            description = grade < v.grade and ('Ab Rang %d'):format(v.grade) or truck and ('%d l Wasser, %d l Schaummittel%s'):format(truck.water, truck.foam, truck.ladder and ', Drehleiter' or '') or nil,
            onSelect = function()
                local ok, data = FW.request('garage', 'spawn', id, index, choice)
                if ok and type(data) == 'table' then setup(data) end
            end,
        }
    end
    lib.registerContext({ id = 'ms_firejob_garage', title = 'Fahrzeughalle', options = options })
    lib.showContext('ms_firejob_garage')
end

-- ---------------------------------------------------------------------------
-- Aufbau
-- ---------------------------------------------------------------------------
local function clear()
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    for _, zone in ipairs(zones) do exports.ox_target:removeZone(zone) end
    blips, zones, points = {}, {}, {}
end

local COLOURS = { garages = { 40, 120, 220 }, lockers = { 60, 180, 90 }, alarms = { 220, 60, 50 } }

local function build()
    clear()
    local function add(kind, station, index, p, list)
        local options = {}
        for i, o in ipairs(list) do
            options[i] = {
                name = ('ms_firejob:%s:%s:%d:%d'):format(kind, station.id, index, i), label = o[1], icon = 'fa-solid fa-' .. o[2], distance = 2.5,
                canInteract = function() return Bridge.isFire() and not cache.vehicle end,
                onSelect = function() o[3](station.id, index) end,
            }
        end
        zones[#zones + 1] = exports.ox_target:addSphereZone({ coords = vec3(p.x, p.y, p.z), radius = Config.Station.interactRadius, options = options })
        points[#points + 1] = { coords = vec3(p.x, p.y, p.z), colour = COLOURS[kind] }
    end

    for _, s in ipairs(stations) do
        local cfg = Config.Station.blip
        local blip = AddBlipForCoord(s.x, s.y, s.z)
        SetBlipSprite(blip, cfg.sprite)
        SetBlipColour(blip, cfg.colour)
        SetBlipScale(blip, cfg.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(s.label)
        EndTextCommandSetBlipName(blip)
        blips[#blips + 1] = blip

        for i, p in ipairs(s.lockers) do add('lockers', s, i, p, { { 'Spind öffnen', 'shirt', locker } }) end
        for i, p in ipairs(s.alarms) do
            add('alarms', s, i, p, { { 'Alarm auslösen', 'bell', terminal }, { 'Einsatzliste', 'list', function() Alarm.menu() end } })
        end
        for i, p in ipairs(s.garages) do
            add('garages', s, i, p, { { 'Fahrzeug ausparken', 'truck', garage }, { 'Fahrzeug einparken', 'square-parking', function(id, index) FW.request('garage', 'store', id, index) end } })
        end
    end
end

RegisterNetEvent('ms_firejob:stations', function(list)
    stations = list
    build()
end)

-- Punkte sieht nur, wer sie benutzen darf
CreateThread(function()
    while true do
        local near = {}
        if #points > 0 and Bridge.isFire() then
            local me = GetEntityCoords(cache.ped)
            for _, p in ipairs(points) do if #(p.coords - me) < 15.0 then near[#near + 1] = p end end
        end
        local stop = GetGameTimer() + 700
        while #near > 0 and GetGameTimer() < stop do
            for _, p in ipairs(near) do
                DrawMarker(1, p.coords.x, p.coords.y, p.coords.z - 0.98, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.8, 0.8, 0.15, p.colour[1], p.colour[2], p.colour[3], 120, false, false, 2, false, nil, nil, false)
            end
            Wait(0)
        end
        if #near == 0 then Wait(1000) end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE then clear() end
end)
