-- Blitzer: aufstellen, anzeigen und am Steuer die Durchfahrt melden
local cfg = Config.SpeedCamera
local cams = {}   -- [id] = { coords, ahead, remove, inside }

local function pickup(id)
    if not Police.progress('Blitzer abbauen', cfg.pickupTime, { dict = 'pickup_object', clip = 'pickup_low', flag = 1 }) then return end
    local ok, message = lib.callback.await('ms_police:speed:pickup', false, id)
    if not ok then Police.notify('error', message, 'Blitzer') end
end

local function add(data)
    if cams[data.id] then return end
    local rad = math.rad(data.heading)
    local function officer() return Police.isOfficer(cfg.jobs) end
    local options = {
        {
            name = 'ms_police_speed_hits', icon = 'fa-solid fa-camera', label = 'Messungen ansehen', distance = 2.0, canInteract = officer,
            onSelect = function()
                local lines = lib.callback.await('ms_police:speed:hits', false, data.id)
                if lines then Police.result('Blitzer', lines) end
            end,
        },
    }
    if not data.fixed then
        options[2] = {
            name = 'ms_police_speed_pickup', icon = 'fa-solid fa-box', label = 'Blitzer abbauen', distance = 2.0, canInteract = officer,
            onSelect = function() pickup(data.id) end,
        }
    end
    cams[data.id] = {
        coords = data.coords,
        ahead = vec2(-math.sin(rad), math.cos(rad)),
        remove = Police.stand(cfg.model, data.coords, data.heading + cfg.turn, options),
    }
end

RegisterNetEvent('ms_police:speed:add', add)
RegisterNetEvent('ms_police:speed:remove', function(id)
    if cams[id] then cams[id].remove() end
    cams[id] = nil
end)

RegisterNetEvent('ms_police:speed:deploy', function()
    if cache.vehicle or lib.progressActive() or IsPedSwimming(cache.ped) or IsPedFalling(cache.ped) then return end
    exports.ox_inventory:closeInventory()
    local input = lib.inputDialog('Blitzer aufstellen', {
        { type = 'number', label = 'Erlaubtes Tempo in km/h', default = cfg.limit, min = cfg.minLimit, max = cfg.maxLimit, required = true },
    })
    if not input or not input[1] then return end
    if not Police.progress('Blitzer aufstellen', cfg.placeTime, { dict = 'amb@medic@standing@kneel@base', clip = 'base', flag = 1 }) then return end
    local c = GetEntityCoords(cache.ped)
    local street = GetStreetNameFromHashKey((GetStreetNameAtCoord(c.x, c.y, c.z)))
    local ok, message = lib.callback.await('ms_police:speed:place', false, input[1], street)
    Police.notify(ok and 'success' or 'error', message, 'Blitzer')
end)

-- Steht das Fahrzeug vor dem Gerät? Die Höhe zählt mit, sonst blitzt es unter Brücken.
local function inFront(cam, pos)
    local d = pos.xy - cam.coords.xy
    local distance = #d
    return distance <= cfg.range and math.abs(pos.z - cam.coords.z) < 6.0
        and d.x * cam.ahead.x + d.y * cam.ahead.y > distance * 0.5, distance
end

CreateThread(function()
    for _, data in ipairs(lib.callback.await('ms_police:speed:list', false) or {}) do add(data) end
    while true do
        local wait, vehicle = 1000, cache.vehicle
        if vehicle and cache.seat == -1 then
            local pos = GetEntityCoords(vehicle)
            for id, cam in pairs(cams) do
                local inside, distance = inFront(cam, pos)
                if inside and not cam.inside then
                    TriggerServerEvent('ms_police:speed:pass', id, GetEntitySpeed(vehicle) * 3.6)
                end
                cam.inside = inside
                -- Bei 300 km/h sind es 83 Meter in der Sekunde: nah am Blitzer öfter nachsehen
                wait = math.min(wait, distance < 150.0 and 50 or distance < 400.0 and 300 or 1000)
            end
        else
            for _, cam in pairs(cams) do cam.inside = false end
        end
        Wait(wait)
    end
end)

local photoTaken
AddEventHandler('ms_cad:speedPhotoTaken', function() photoTaken = true end)

-- photo: ms_cad knipst gerade. Der weiße Blitz kommt erst danach, sonst wäre er auf dem Bild.
RegisterNetEvent('ms_police:speed:flash', function(id, own, photo)
    local cam = cams[id]
    if own and photo then
        photoTaken = false
        local latest = GetGameTimer() + 700
        while not photoTaken and GetGameTimer() < latest do Wait(0) end
    end
    if own then PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true) end
    local till = GetGameTimer() + 200
    while GetGameTimer() < till do
        if cam then DrawLightWithRange(cam.coords.x, cam.coords.y, cam.coords.z + 0.6, 255, 60, 40, 18.0, 30.0) end
        if own then DrawRect(0.5, 0.5, 1.0, 1.0, 255, 235, 225, math.floor((till - GetGameTimer()) / 200 * 170)) end
        Wait(0)
    end
end)
