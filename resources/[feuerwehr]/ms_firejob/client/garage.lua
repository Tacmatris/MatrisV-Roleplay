-- Fahrzeughalle: Menüs für Ausparken, Kauf und Verwaltung, dazu das Speichern von Tuning (Server: garage.lua und fleet.lua)
Garage = {}
local spawning = false

-- ---------------------------------------------------------------------------
-- Tuning
-- ---------------------------------------------------------------------------
-- Gespeichertes Tuning ans Fahrzeug. Erst danach nimmt der Server neues an, sonst würde das Serienfahrzeug gespeichert.
local function dress(vehicle, netId, props)
    lib.setVehicleProperties(vehicle, props, true)
    lib.callback.await('ms_firejob:fleet', false, 'ready', netId)
end

-- Kurzfassung des Tunings. lib.getVehicleProperties kurbelt die Fenster hoch und läuft deshalb nur, wenn sich hier etwas ändert.
local function fingerprint(vehicle)
    local parts = {}
    local function add(...)
        local values = table.pack(...)
        for i = 1, values.n do parts[#parts + 1] = tostring(values[i]) end
    end
    add(GetVehicleLivery(vehicle), GetVehicleRoofLivery(vehicle), GetVehicleWindowTint(vehicle), GetVehicleWheelType(vehicle), GetVehicleNumberPlateTextIndex(vehicle))
    add(GetVehicleXenonLightsColor(vehicle), GetVehicleInteriorColor(vehicle), GetVehicleDashboardColour(vehicle))
    add(IsToggleModOn(vehicle, 18), IsToggleModOn(vehicle, 20), IsToggleModOn(vehicle, 22))
    add(GetVehicleColours(vehicle))
    add(GetVehicleExtraColours(vehicle))
    add(GetVehicleCustomPrimaryColour(vehicle))
    add(GetVehicleCustomSecondaryColour(vehicle))
    add(GetVehicleNeonLightsColour(vehicle))
    add(GetVehicleTyreSmokeColor(vehicle))
    for i = 0, 3 do add(IsVehicleNeonLightEnabled(vehicle, i)) end
    for i = 0, 49 do add(GetVehicleMod(vehicle, i)) end
    if not IsVehicleSirenOn(vehicle) then
        for i = 1, 15 do if DoesExtraExist(vehicle, i) then add(IsVehicleExtraTurnedOn(vehicle, i)) end end
    end
    return table.concat(parts, ',')
end

local function saveTuning(vehicle, netId)
    if not DoesEntityExist(vehicle) then return end
    local props = lib.getVehicleProperties(vehicle)
    if not props then return end
    if IsVehicleSirenOn(vehicle) then props.extras = nil end      -- blinken bei manchen Modellen mit dem Blaulicht
    lib.callback.await('ms_firejob:fleet', false, 'tuning', netId, props)
end

local driving      -- Fahrzeug, um das sich gerade ein Thread kümmert

local function drive(vehicle)
    if driving == vehicle then return end
    driving = vehicle
    while spawning do Wait(100) end
    local netId = DoesEntityExist(vehicle) and NetworkGetEntityIsNetworked(vehicle) and NetworkGetNetworkIdFromEntity(vehicle)
    local known, props
    for _ = 1, netId and 5 or 0 do      -- der Server sieht den neuen Fahrer etwas später
        known, props = lib.callback.await('ms_firejob:fleet', false, 'enter', netId)
        if known or cache.vehicle ~= vehicle then break end
        Wait(500)
    end
    if known and props and FW.control(vehicle) then dress(vehicle, netId, props) end

    local saved, last = known and fingerprint(vehicle), nil
    while known and cache.vehicle == vehicle and cache.seat == -1 do
        Wait(4000)
        if not DoesEntityExist(vehicle) then break end
        local now = fingerprint(vehicle)
        -- Zweimal gleich: die Vorschau in der Werkstatt soll nicht gespeichert werden, solange man noch blättert
        if now ~= saved and now == last then
            saveTuning(vehicle, netId)
            saved = now
        end
        last = now
    end
    if driving == vehicle then driving = nil end
    if known and DoesEntityExist(vehicle) and fingerprint(vehicle) ~= saved then saveTuning(vehicle, netId) end
end

CreateThread(function()
    while true do
        Wait(1500)
        local vehicle = cache.vehicle
        if vehicle and cache.seat == -1 and driving ~= vehicle and Entity(vehicle).state.ms_firejob_plate then CreateThread(function() drive(vehicle) end) end
    end
end)

-- ---------------------------------------------------------------------------
-- Ausparken
-- ---------------------------------------------------------------------------
local function setup(data)
    local vehicle = FW.netEntity(data.netId, 6000)
    if not vehicle or not FW.control(vehicle) then return end
    SetVehicleOnGroundProperly(vehicle)
    if data.props then
        dress(vehicle, data.netId, data.props)
        SetVehicleNumberPlateText(vehicle, data.plate)
    else
        SetVehicleModKit(vehicle, 0)
        if data.livery then SetVehicleLivery(vehicle, data.livery) end
        for extra, on in pairs(data.extras or {}) do SetVehicleExtra(vehicle, tonumber(extra), not on) end
    end
    SetVehicleDirtLevel(vehicle, 0.0)
    local ok, err = pcall(Config.OnVehicleSpawned, vehicle, data.plate)
    if not ok then print(('^3[ms_firejob] Config.OnVehicleSpawned: %s^0'):format(err)) end
    if Config.Garage.warpIntoVehicle then TaskWarpPedIntoVehicle(cache.ped, vehicle, -1) end
end

local function spawn(id, index, unit)
    if spawning then return end
    spawning = true
    local ok, err = pcall(function()
        local done, data = FW.request('garage', 'spawn', id, index, unit)
        if done and type(data) == 'table' then setup(data) end
    end)
    spawning = false
    if not ok then print(('^1[ms_firejob] Ausparken: %s^0'):format(err)) end
end

-- ---------------------------------------------------------------------------
-- Menüs
-- ---------------------------------------------------------------------------
local function icon(kind) return kind == 'heli' and 'helicopter' or kind == 'boat' and 'ship' or kind == 'bike' and 'motorcycle' or 'truck' end

local function money(amount)
    local text = ('%d'):format(amount):reverse():gsub('(%d%d%d)', '%1.'):reverse()
    return (text:gsub('^%.', '')) .. ' $'
end

local function ask(header, content, label)
    return lib.alertDialog({ header = header, content = content, centered = true, cancel = true, labels = { confirm = label, cancel = 'Abbrechen' } }) == 'confirm'
end

local function shop(id, index, data)
    local options = { { title = data.balance and ('Fraktionskasse: %s'):format(money(data.balance)) or 'Dein Job hat keine Fraktionskasse', icon = 'sack-dollar', readOnly = true } }
    for choice, v in ipairs(Config.Garage.vehicles) do
        if IsModelInCdimage(joaat(v.model)) then
            local price = v.price or 0
            local cost = price > 0 and money(price) or 'kostenlos'
            options[#options + 1] = {
                title = v.label, icon = icon(v.type), arrow = true, disabled = price > (data.balance or 0), description = ('%s, fahren ab Rang %d'):format(cost, v.grade or 0),
                onSelect = function()
                    if ask(v.label, price > 0 and ('Für %s aus der Fraktionskasse kaufen?'):format(cost) or 'Kostenlos anschaffen?', 'Kaufen') then
                        FW.request('garage', 'buy', id, index, choice, v.model, price)
                    end
                    Garage.open(id, index)
                end,
            }
        end
    end
    lib.registerContext({ id = 'ms_firejob_shop', title = 'Fahrzeug kaufen', menu = 'ms_firejob_garage', options = options })
end

local function manage(id, index, data)
    local options = {}
    for i, unit in ipairs(data.units) do
        local page = 'ms_firejob_unit_' .. unit.id
        options[i] = {
            title = ('%s, %s'):format(unit.label, unit.plate), icon = icon(unit.type), arrow = true, menu = page,
            description = ('Ab Rang %d%s'):format(unit.grade, unit.out and (', unterwegs mit %s'):format(unit.out.name) or ''),
        }
        lib.registerContext({
            id = page, title = ('%s, %s'):format(unit.label, unit.plate), menu = 'ms_firejob_manage',
            options = {
                {
                    title = 'Name und Rang', icon = 'pen',
                    onSelect = function()
                        local input = lib.inputDialog(unit.plate, {
                            { type = 'input', label = 'Bezeichnung', default = unit.label, required = true, max = 60 },
                            { type = 'number', label = 'Fahren ab Rang', default = unit.grade, min = 0, required = true },
                        })
                        if input then FW.request('garage', 'edit', id, index, unit.id, input[1], input[2]) end
                        Garage.open(id, index)
                    end,
                },
                {
                    title = 'Verkaufen', icon = 'hand-holding-dollar', iconColor = '#e03131', disabled = unit.out ~= nil,
                    description = unit.out and 'Erst einparken' or ('%s gehen in die Fraktionskasse'):format(money(unit.sell)),
                    onSelect = function()
                        if ask(unit.label, ('%s mit allem Tuning für %s verkaufen?'):format(unit.plate, money(unit.sell)), 'Verkaufen') then FW.request('garage', 'sell', id, index, unit.id) end
                        Garage.open(id, index)
                    end,
                },
            },
        })
    end
    lib.registerContext({ id = 'ms_firejob_manage', title = 'Fuhrpark verwalten', menu = 'ms_firejob_garage', options = options })
end

function Garage.open(id, index)
    local ok, data = lib.callback.await('ms_firejob:garage', false, 'open', id, index)
    if not ok then return data and FW.notify('error', data) end
    local options, grade = {}, Bridge.grade()

    for _, unit in ipairs(data.units) do
        if unit.out and unit.out.own then
            options[#options + 1] = {
                title = ('Im Einsatz: %s'):format(unit.label), description = ('%s auf der Karte markieren'):format(unit.plate), icon = 'location-dot',
                onSelect = function() SetNewWaypoint(unit.out.x, unit.out.y) end,
            }
        end
        if unit.out and (unit.out.own or data.buyer) then
            options[#options + 1] = {
                title = ('%s zurückholen lassen'):format(unit.plate), icon = 'truck-pickup',
                description = unit.out.own and 'Verloren oder zerstört? Es steht danach wieder hier.' or ('%s, unterwegs mit %s'):format(unit.label, unit.out.name),
                onSelect = function() FW.request('garage', 'recall', id, index, unit.plate) end,
            }
        end
    end

    for _, unit in ipairs(data.units) do
        if IsModelInCdimage(joaat(unit.model)) then
            local truck, locked = Config.Vehicles[unit.model], grade < unit.grade
            local facts = {}
            if unit.plate then facts[1] = unit.plate end
            if unit.out then facts[#facts + 1] = ('unterwegs mit %s'):format(unit.out.name)
            elseif locked then facts[#facts + 1] = ('ab Rang %d'):format(unit.grade)
            elseif truck then facts[#facts + 1] = ('%d l Wasser, %d l Schaummittel%s'):format(truck.water, truck.foam, truck.ladder and ', Drehleiter' or '') end
            options[#options + 1] = {
                title = unit.label, icon = icon(unit.type), disabled = locked or unit.out ~= nil, description = #facts > 0 and table.concat(facts, ', ') or nil,
                onSelect = function() spawn(id, index, unit.id) end,
            }
        end
    end

    if #data.units == 0 then
        options[1] = { title = 'Noch keine Fahrzeuge', icon = 'circle-info', readOnly = true, description = data.buyer and 'Kauf das erste aus der Fraktionskasse.' or 'Die Leitung kann hier welche kaufen.' }
    end
    if data.buyer then
        shop(id, index, data)
        options[#options + 1] = { title = 'Fahrzeug kaufen', icon = 'cart-shopping', menu = 'ms_firejob_shop', arrow = true }
        if #data.units > 0 then
            manage(id, index, data)
            options[#options + 1] = { title = 'Fuhrpark verwalten', icon = 'list-check', menu = 'ms_firejob_manage', arrow = true }
        end
    end
    lib.registerContext({ id = 'ms_firejob_garage', title = 'Fahrzeughalle', options = options })
    lib.showContext('ms_firejob_garage')
end

function Garage.store(id, index) FW.request('garage', 'store', id, index) end
