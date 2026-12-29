local blips = {}
local cleanup = {}   -- Funktionen, die Garagen wieder abbauen
local storing = false

local spawning = false

-- Gespeichertes Tuning ans Fahrzeug. Erst danach nimmt der Server neues Tuning an, sonst würde das Serienfahrzeug gespeichert.
local function dress(entity, netId, props)
    lib.setVehicleProperties(entity, props, true)
    lib.callback.await('ms_police:fleet:ready', false, netId)
end

local function takeControl(entity)
    local tries = 0
    while not NetworkHasControlOfEntity(entity) and tries < 30 do
        NetworkRequestControlOfEntity(entity)
        tries = tries + 1
        Wait(50)
    end
    return NetworkHasControlOfEntity(entity)
end

local function spawnUnit(garage, id)
    local result, err = lib.callback.await('ms_police:garage:spawn', false, garage.id, id)
    if not result then return Police.notify('error', err or 'Das hat nicht geklappt.', garage.label) end

    local found, entity = pcall(lib.waitFor, function()
        if NetworkDoesEntityExistWithNetworkId(result.netId) then
            local vehicleEntity = NetworkGetEntityFromNetworkId(result.netId)
            if vehicleEntity ~= 0 and DoesEntityExist(vehicleEntity) then return vehicleEntity end
        end
    end, 'Dienstfahrzeug nicht gefunden', 8000)
    if not found then
        return Police.notify('error', 'Dein Fahrzeug steht bereit, konnte aber nicht geladen werden.', garage.label)
    end

    if Config.Garage.warpIntoVehicle then
        DoScreenFadeOut(300)
        Wait(350)
        TaskWarpPedIntoVehicle(cache.ped, entity, -1)
        Wait(250)
        DoScreenFadeIn(300)
    end

    if takeControl(entity) then dress(entity, result.netId, result.props) end -- sonst beim nächsten Einsteigen
    SetVehicleOnGroundProperly(entity)
    SetVehicleNumberPlateText(entity, result.plate)
    SetVehicleDirtLevel(entity, 0.0)

    local ok, message = pcall(Config.OnVehicleSpawned, entity, result.plate)
    if not ok then print(('[ms_police] Config.OnVehicleSpawned: %s'):format(message)) end
    Police.notify('success', ('%s, Kennzeichen %s'):format(result.label, result.plate), garage.label)
end

local function spawn(garage, id)
    if spawning then return end
    spawning = true
    local ok, err = pcall(spawnUnit, garage, id)
    spawning = false
    if not ok then print(('[ms_police] Ausparken: %s'):format(err)) end
end

-- ---------------------------------------------------------------------------
-- Tuning speichern: wenn sich am Steuer etwas ändert, beim Aussteigen und beim Einparken
-- ---------------------------------------------------------------------------
-- Kurzfassung des Tunings. lib.getVehicleProperties kurbelt die Fenster hoch und läuft deshalb nur, wenn sich hier etwas ändert.
local function fingerprint(vehicle)
    local parts = {
        GetVehicleLivery(vehicle), GetVehicleRoofLivery(vehicle), GetVehicleWindowTint(vehicle), GetVehicleWheelType(vehicle),
        GetVehicleNumberPlateTextIndex(vehicle), GetVehicleXenonLightsColor(vehicle), GetVehicleInteriorColor(vehicle), GetVehicleDashboardColour(vehicle),
        tostring(IsToggleModOn(vehicle, 18)), tostring(IsToggleModOn(vehicle, 20)), tostring(IsToggleModOn(vehicle, 22)),
    }
    local function add(...)
        for _, value in ipairs({ ... }) do parts[#parts + 1] = tostring(value) end
    end
    add(GetVehicleColours(vehicle))
    add(GetVehicleExtraColours(vehicle))
    add(GetVehicleCustomPrimaryColour(vehicle))
    add(GetVehicleCustomSecondaryColour(vehicle))
    add(GetVehicleNeonLightsColour(vehicle))
    add(GetVehicleTyreSmokeColor(vehicle))
    for i = 0, 3 do add(IsVehicleNeonLightEnabled(vehicle, i)) end
    for i = 0, 49 do add(GetVehicleMod(vehicle, i)) end
    if not IsVehicleSirenOn(vehicle) then
        for i = 1, 15 do
            if DoesExtraExist(vehicle, i) then add(IsVehicleExtraTurnedOn(vehicle, i)) end
        end
    end
    return table.concat(parts, ',')
end

local function saveTuning(vehicle, netId)
    if not DoesEntityExist(vehicle) then return end
    local props = lib.getVehicleProperties(vehicle)
    if not props then return end
    if IsVehicleSirenOn(vehicle) then props.extras = nil end -- blinken bei manchen Modellen mit dem Blaulicht
    return lib.callback.await('ms_police:fleet:tuning', false, netId, props)
end

local driving -- Fahrzeug, um das sich gerade ein Thread kümmert

local function drive(vehicle)
    if driving == vehicle then return end
    driving = vehicle
    while spawning do Wait(100) end
    if not DoesEntityExist(vehicle) or not NetworkGetEntityIsNetworked(vehicle) then
        driving = nil
        return
    end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    local known, props
    for _ = 1, 5 do -- der Server sieht den neuen Fahrer etwas später
        known, props = lib.callback.await('ms_police:fleet:enter', false, netId)
        if known or cache.vehicle ~= vehicle then break end
        Wait(500)
    end
    if known and props and takeControl(vehicle) then dress(vehicle, netId, props) end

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
    if known and not storing then saveTuning(vehicle, netId) end
end

local function checkSeat()
    local vehicle = cache.vehicle
    if vehicle and cache.seat == -1 and Entity(vehicle).state.ms_police_plate then drive(vehicle) end
end

-- ox_lib setzt cache.seat erst nach dem Aufruf, daher kurz warten
lib.onCache('seat', function(seat)
    if seat == -1 then SetTimeout(500, checkSeat) end
end)
CreateThread(function()
    Wait(2000)
    checkSeat() -- Script wurde neu gestartet, während man am Steuer sitzt
end)

-- ---------------------------------------------------------------------------
-- Menü
-- ---------------------------------------------------------------------------
local ICONS = { heli = 'helicopter', plane = 'plane', bike = 'motorcycle', boat = 'ship', submarine = 'ship', trailer = 'trailer' }

local function icon(kind) return ICONS[kind] or 'car-side' end

local function money(amount)
    local text = ('%d'):format(amount):reverse():gsub('(%d%d%d)', '%1.'):reverse()
    return (text:gsub('^%.', '')) .. ' $'
end

-- Einträge mit Kategorie bekommen eine eigene Seite. Gibt eine Funktion zurück, die einen Eintrag einsortiert.
local function pages(id, options)
    local groups, count = {}, 0
    return function(category, option)
        if not category then
            options[#options + 1] = option
            return
        end
        local group = groups[category]
        if not group then
            group = {}
            groups[category] = group
            count = count + 1
            local page = ('%s_%d'):format(id, count)
            options[#options + 1] = { title = category, icon = 'layer-group', menu = page, arrow = true }
            groups[#groups + 1] = { id = page, title = category, menu = id, options = group }
        end
        group[#group + 1] = option
    end, function()
        for _, page in ipairs(groups) do lib.registerContext(page) end
    end
end

local openGarage

local function ask(garage, content, label)
    return lib.alertDialog({ header = garage.label, content = content, centered = true, cancel = true, labels = { confirm = label, cancel = 'Abbrechen' } }) == 'confirm'
end

local function shopMenu(garage, balance)
    local options = {}
    local add, register = pages('ms_police_shop', options)
    options[1] = { title = balance and ('Fraktionskasse: %s'):format(money(balance)) or 'Dein Job hat keine Fraktionskasse', icon = 'sack-dollar', readOnly = true }
    for index, vehicle in ipairs(garage.vehicles) do
        if IsModelInCdimage(joaat(vehicle.model)) then
            local price = vehicle.price or 0
            add(vehicle.category, {
                title = vehicle.label, icon = icon(vehicle.type), arrow = true,
                description = ('%s · fahren ab Rang %d'):format(price > 0 and money(price) or 'kostenlos', vehicle.grade or 0),
                disabled = price > (balance or 0),
                onSelect = function()
                    if ask(garage, price > 0 and ('%s für %s aus der Fraktionskasse kaufen?'):format(vehicle.label, money(price)) or ('%s kostenlos anschaffen?'):format(vehicle.label), 'Kaufen') then
                        local ok, message = lib.callback.await('ms_police:fleet:buy', false, garage.id, index, vehicle.model, price)
                        Police.notify(ok and 'success' or 'error', ok and ('%s gekauft, Kennzeichen %s'):format(vehicle.label, message) or message, garage.label)
                    end
                    openGarage(garage)
                end,
            })
        end
    end
    register()
    lib.registerContext({ id = 'ms_police_shop', title = 'Fahrzeug kaufen', menu = 'ms_police_garage', options = options })
end

local function manageMenu(garage, units)
    local options = {}
    for _, unit in ipairs(units) do
        options[#options + 1] = {
            title = ('%s · %s'):format(unit.label, unit.plate), icon = icon(unit.type), arrow = true,
            description = ('Ab Rang %d%s'):format(unit.grade, unit.out and (', unterwegs mit %s'):format(unit.out.name) or ''),
            menu = 'ms_police_unit_' .. unit.id,
        }
        lib.registerContext({
            id = 'ms_police_unit_' .. unit.id, title = ('%s · %s'):format(unit.label, unit.plate), menu = 'ms_police_manage',
            options = {
                {
                    title = 'Name und Rang', icon = 'pen',
                    onSelect = function()
                        local input = lib.inputDialog(unit.plate, {
                            { type = 'input', label = 'Bezeichnung', default = unit.label, required = true, max = 60 },
                            { type = 'number', label = 'Fahren ab Rang', default = unit.grade, min = 0, required = true },
                        })
                        if input then
                            local ok, err = lib.callback.await('ms_police:fleet:edit', false, garage.id, unit.id, input[1], input[2])
                            Police.notify(ok and 'success' or 'error', ok and 'Gespeichert.' or err, garage.label)
                        end
                        openGarage(garage)
                    end,
                },
                {
                    title = 'Verkaufen', icon = 'hand-holding-dollar', iconColor = '#e03131', disabled = unit.out ~= nil,
                    description = unit.out and 'Erst einparken' or ('%s gehen in die Fraktionskasse'):format(money(unit.sell)),
                    onSelect = function()
                        if ask(garage, ('%s (%s) mit allem Tuning für %s verkaufen?'):format(unit.label, unit.plate, money(unit.sell)), 'Verkaufen') then
                            local ok, result = lib.callback.await('ms_police:fleet:sell', false, garage.id, unit.id)
                            Police.notify(ok and 'success' or 'error', ok and ('Verkauft für %s.'):format(money(result)) or result, garage.label)
                        end
                        openGarage(garage)
                    end,
                },
            },
        })
    end
    lib.registerContext({ id = 'ms_police_manage', title = 'Fuhrpark verwalten', menu = 'ms_police_garage', options = options })
end

function openGarage(garage)
    if not Police.isOfficer(garage.jobs) then return end
    if garage.jg then return TriggerEvent('jg-advancedgarages:client:open-garage', garage.jg.id, garage.jg.type or 'car') end
    local data = lib.callback.await('ms_police:garage:open', false, garage.id)
    if not data then return Police.notify('error', 'Dafür hast du keine Berechtigung.', garage.label) end
    local options = {}

    for _, unit in ipairs(data.units) do
        if unit.out and unit.out.own then
            options[#options + 1] = {
                title = ('Im Einsatz: %s'):format(unit.label),
                description = ('%s · auf der Karte markieren'):format(unit.plate),
                icon = 'location-dot',
                onSelect = function() SetNewWaypoint(unit.out.x, unit.out.y) end,
            }
        end
        if unit.out and (unit.out.own or data.buyer) then
            options[#options + 1] = {
                title = unit.out.own and 'Zurückholen lassen' or ('%s zurückholen lassen'):format(unit.plate),
                description = unit.out.own and ('%s verloren oder zerstört? Es steht danach wieder hier.'):format(unit.plate)
                    or ('%s, unterwegs mit %s'):format(unit.label, unit.out.name),
                icon = 'truck-pickup',
                onSelect = function()
                    local ok, err = lib.callback.await('ms_police:garage:lost', false, garage.id, unit.plate)
                    Police.notify(ok and 'success' or 'error', ok and ('%s steht wieder in der Garage.'):format(unit.plate) or err, garage.label)
                end,
            }
        end
    end

    local add, register = pages('ms_police_garage', options)
    for _, unit in ipairs(data.units) do
        if IsModelInCdimage(joaat(unit.model)) then
            local locked = Police.grade() < unit.grade
            add(unit.category, {
                title = unit.label,
                description = unit.out and ('%s · unterwegs mit %s'):format(unit.plate, unit.out.name)
                    or locked and ('%s · ab Rang %d'):format(unit.plate, unit.grade) or unit.plate,
                icon = icon(unit.type),
                disabled = locked or unit.out ~= nil,
                onSelect = function() spawn(garage, unit.id) end,
            })
        end
    end
    register()

    if #data.units == 0 then
        options[#options + 1] = {
            title = 'Noch keine Fahrzeuge', icon = 'circle-info', readOnly = true,
            description = data.buyer and 'Kauf das erste aus der Fraktionskasse.' or 'Die Leitung deines Jobs kann hier welche kaufen.',
        }
    end
    if data.buyer then
        options[#options + 1] = { title = 'Fahrzeug kaufen', icon = 'cart-shopping', menu = 'ms_police_shop', arrow = true }
        shopMenu(garage, data.balance)
        if #data.units > 0 then
            options[#options + 1] = { title = 'Fuhrpark verwalten', icon = 'list-check', menu = 'ms_police_manage', arrow = true }
            manageMenu(garage, data.units)
        end
    end

    lib.registerContext({ id = 'ms_police_garage', title = garage.label, options = options })
    lib.showContext('ms_police_garage')
end

local function store(garage, force)
    local vehicle = cache.vehicle
    if garage.jg then return TriggerEvent('jg-advancedgarages:client:store-vehicle', garage.jg.id, garage.jg.type or 'car') end
    if vehicle and not force then saveTuning(vehicle, NetworkGetNetworkIdFromEntity(vehicle)) end
    local ok, reason = lib.callback.await('ms_police:garage:store', false, garage.id, force)
    if ok then return Police.notify('success', 'Fahrzeug eingeparkt.', garage.label) end
    if reason ~= 'items' then return Police.notify('error', reason or 'Das hat nicht geklappt.', garage.label) end

    local answer = lib.alertDialog({
        header = 'Fahrzeug nicht leer',
        content = 'Im Kofferraum oder Handschuhfach liegen noch Gegenstände. Beim Einparken gehen sie verloren.',
        centered = true,
        cancel = true,
        labels = { confirm = 'Trotzdem einparken', cancel = 'Abbrechen' },
    })
    if answer == 'confirm' then store(garage, true) end
end

local function targetOption(garage)
    return {
        {
            name = 'ms_police_garage_' .. garage.id,
            icon = 'fa-solid fa-warehouse',
            label = garage.label,
            distance = 2.5,
            canInteract = function() return Police.isOfficer(garage.jobs) end,
            onSelect = function() openGarage(garage) end,
        },
    }
end

local function setupPed(garage)
    local c = garage.ped.coords
    if not garage.ped.model then
        local zone = exports.ox_target:addSphereZone({ coords = vec3(c.x, c.y, c.z), radius = 1.2, options = targetOption(garage) })
        cleanup[#cleanup + 1] = function() exports.ox_target:removeZone(zone, true) end
        return
    end

    local point = lib.points.new({ coords = vec3(c.x, c.y, c.z), distance = 60.0 })

    local inside, ped = false, nil
    local function create()
        local model = Police.model(garage.ped.model)
        if not model or not inside or ped then return end
        ped = CreatePed(4, model, c.x, c.y, c.z - 1.0, c.w, false, false)
        SetModelAsNoLongerNeeded(model)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        FreezeEntityPosition(ped, true)
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
        exports.ox_target:addLocalEntity(ped, targetOption(garage))
    end

    -- Eigener Thread: Ein Fehler oder langes Laden würde sonst alle Punkte des Scripts anhalten
    function point:onEnter()
        inside = true
        CreateThread(create)
    end

    function point:onExit()
        inside = false
        if not ped then return end
        exports.ox_target:removeLocalEntity(ped, 'ms_police_garage_' .. garage.id)
        DeleteEntity(ped)
        ped = nil
    end

    cleanup[#cleanup + 1] = function()
        point:remove()
        point:onExit()
    end
end

local function setupReturn(garage, coords)
    local radius = Config.Garage.returnRadius
    local point = lib.points.new({ coords = coords, distance = 25.0 })
    local shown = false

    local function hide()
        if shown then
            shown = false
            Police.hint(nil)
        end
    end

    function point:nearby()
        local vehicle = cache.vehicle
        if storing or not vehicle or cache.seat ~= -1 or not (garage.jg or Entity(vehicle).state.ms_police_plate)
            or not Police.isOfficer(garage.jobs) then
            return hide()
        end

        DrawMarker(1, coords.x, coords.y, coords.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            radius * 1.5, radius * 1.5, 0.4, 40, 110, 220, 90, false, false, 2, false, nil, nil, false)

        if self.currentDistance > radius then return hide() end
        shown = true
        Police.hint('[E] Einparken')

        if IsControlJustPressed(0, 38) then
            storing = true
            hide()
            CreateThread(function()
                store(garage)
                storing = false
            end)
        end
    end

    point.onExit = hide
    cleanup[#cleanup + 1] = function()
        point:remove()
        hide()
    end
end

local function clearBlips()
    for id, blip in pairs(blips) do
        RemoveBlip(blip)
        blips[id] = nil
    end
end

local function refreshBlips()
    for _, garage in ipairs(Config.Garages) do
        local show = garage.blip and Police.isOfficer(garage.jobs)
        if show and not blips[garage.id] then
            local c = garage.ped.coords
            local blip = AddBlipForCoord(c.x, c.y, c.z)
            SetBlipSprite(blip, garage.blip.sprite)
            SetBlipColour(blip, garage.blip.colour)
            SetBlipScale(blip, garage.blip.scale)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(garage.label)
            EndTextCommandSetBlipName(blip)
            blips[garage.id] = blip
        elseif not show and blips[garage.id] then
            RemoveBlip(blips[garage.id])
            blips[garage.id] = nil
        end
    end
end

local function clear()
    for _, remove in ipairs(cleanup) do remove() end
    cleanup = {}
    clearBlips()
end

AddEventHandler('ms_police:setupChanged', function(part)
    if part ~= 'garages' then return end
    clear()
    for _, garage in ipairs(Config.Garages) do
        setupPed(garage)
        for _, coords in ipairs(garage.returns) do setupReturn(garage, coords) end
    end
    refreshBlips()
end)

AddEventHandler('ms_police:jobChanged', refreshBlips)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    clear()
end)
