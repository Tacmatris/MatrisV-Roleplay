local blips = {}
local cleanup = {}   -- Funktionen, die Garagen wieder abbauen
local storing = false

local function spawn(garage, index)
    local vehicle = garage.vehicles[index]
    local result, err = lib.callback.await('ms_police:garage:spawn', false, garage.id, index, vehicle.model)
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

    local tries = 0
    while not NetworkHasControlOfEntity(entity) and tries < 30 do
        NetworkRequestControlOfEntity(entity)
        tries = tries + 1
        Wait(50)
    end

    SetVehicleOnGroundProperly(entity)
    SetVehicleNumberPlateText(entity, result.plate)
    SetVehicleDirtLevel(entity, 0.0)
    if vehicle.livery then SetVehicleLivery(entity, vehicle.livery) end
    if vehicle.colours then SetVehicleColours(entity, vehicle.colours[1], vehicle.colours[2]) end
    for extra, on in pairs(vehicle.extras or {}) do
        SetVehicleExtra(entity, extra, not on)
    end

    local ok, message = pcall(Config.OnVehicleSpawned, entity, result.plate)
    if not ok then print(('[ms_police] Config.OnVehicleSpawned: %s'):format(message)) end
    Police.notify('success', ('%s, Kennzeichen %s'):format(vehicle.label, result.plate), garage.label)
end

local function openGarage(garage)
    if not Police.isOfficer(garage.jobs) then return end
    if garage.jg then return TriggerEvent('jg-advancedgarages:client:open-garage', garage.jg.id, garage.jg.type or 'car') end
    local options = {}

    for _, unit in ipairs(lib.callback.await('ms_police:garage:out', false, garage.id) or {}) do
        options[#options + 1] = {
            title = ('Im Einsatz: %s'):format(unit.label),
            description = ('%s · auf der Karte markieren'):format(unit.plate),
            icon = 'location-dot',
            onSelect = function() SetNewWaypoint(unit.x, unit.y) end,
        }
        options[#options + 1] = {
            title = 'Als verloren melden',
            description = ('%s abschreiben, damit du ein neues Fahrzeug bekommst'):format(unit.plate),
            icon = 'triangle-exclamation',
            onSelect = function()
                local ok, err = lib.callback.await('ms_police:garage:lost', false, garage.id, unit.plate)
                Police.notify(ok and 'success' or 'error', ok and ('%s ist abgemeldet.'):format(unit.plate) or err, garage.label)
            end,
        }
    end

    local categories = {}
    for index, vehicle in ipairs(garage.vehicles) do
        if IsModelInCdimage(joaat(vehicle.model)) then
            local locked = Police.grade() < (vehicle.grade or 0)
            local group = options
            if vehicle.category then
                group = categories[vehicle.category]
                if not group then
                    group = {}
                    categories[vehicle.category] = group
                    local id = ('ms_police_garage_%d'):format(#options)
                    lib.registerContext({ id = id, title = vehicle.category, menu = 'ms_police_garage', options = group })
                    options[#options + 1] = { title = vehicle.category, icon = 'layer-group', menu = id, arrow = true }
                end
            end
            group[#group + 1] = {
                title = vehicle.label,
                description = locked and ('Ab Rang %d'):format(vehicle.grade) or nil,
                icon = vehicle.type == 'heli' and 'helicopter' or vehicle.type == 'bike' and 'motorcycle'
                    or vehicle.type == 'boat' and 'ship' or 'car-side',
                disabled = locked,
                onSelect = function() spawn(garage, index) end,
            }
        end
    end

    lib.registerContext({ id = 'ms_police_garage', title = garage.label, options = options })
    lib.showContext('ms_police_garage')
end

local function store(garage, force)
    if garage.jg then return TriggerEvent('jg-advancedgarages:client:store-vehicle', garage.jg.id, garage.jg.type or 'car') end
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
