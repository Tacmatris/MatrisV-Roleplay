-- Umgebung: Akku, Wetter, Uhrzeit, Standort, Personen in der Nähe
World = { battery = 100.0, charging = false }

local WEATHER = {}
for _, w in ipairs({ 'EXTRASUNNY', 'CLEAR', 'CLEARING', 'CLOUDS', 'OVERCAST', 'SMOG', 'FOGGY', 'RAIN', 'THUNDER', 'SNOW', 'SNOWLIGHT', 'BLIZZARD', 'XMAS', 'NEUTRAL', 'HALLOWEEN' }) do
    WEATHER[GetHashKey(w) & 0xFFFFFFFF] = w
end

local function name(hash) return WEATHER[hash & 0xFFFFFFFF] end

local function isCharging()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and GetIsVehicleEngineRunning(veh) then return true end
    local c = GetEntityCoords(ped)
    for _, s in ipairs(Config.Battery.stations) do if #(c - s) <= Config.Battery.stationRange then return true end end
    return false
end

-- Akku läuft immer mit, auch wenn das Tablet in der Tasche steckt
local STEP = 5
CreateThread(function()
    local saved = GetGameTimer()
    while true do
        Wait(STEP * 1000)
        if Tablet.serial then
            local B, before, was = Config.Battery, math.floor(World.battery), World.charging
            World.charging = isCharging()
            local rate = World.charging and B.charge or -(Tablet.open and B.drainOpen or B.drainClosed)
            World.battery = math.max(0.0, math.min(100.0, World.battery + rate * STEP / 60))
            if math.floor(World.battery) ~= before or was ~= World.charging then World.sendBattery() end
            if GetGameTimer() - saved > 300000 then saved = GetGameTimer() World.saveBattery() end
        end
    end
end)
function World.sendBattery() SendNUIMessage({ type = 'battery', pct = math.floor(World.battery), charging = World.charging }) end
function World.saveBattery() TriggerServerEvent('matrisv_tablet:battery', math.floor(World.battery)) end

local function around(ped, pos)
    local list = {}
    for _, id in ipairs(GetActivePlayers()) do
        local other = GetPlayerPed(id)
        if other ~= ped then
            local d = #(pos - GetEntityCoords(other))
            if d <= Config.IdDistance then
                local sid = GetPlayerServerId(id)
                list[#list + 1] = { id = sid, name = ('Person %d'):format(sid), dist = math.floor(d * 2 + 0.5) / 2 }
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function World.start()
    CreateThread(function()
        local lastNear
        while Tablet.open do
            local ped = PlayerPedId()
            if IsEntityDead(ped) then Tablet.close() break end
            local pos = GetEntityCoords(ped)
            SendNUIMessage({ type = 'world', data = {
                weather = name(GetPrevWeatherTypeHashName()), nextWeather = name(GetNextWeatherTypeHashName()), wind = math.floor(GetWindSpeed() * 3.6 + 0.5),
                clock = Config.GameTime and { GetClockHours(), GetClockMinutes() } or nil,
                pos = { math.floor(pos.x + 0.5), math.floor(pos.y + 0.5) },
                inVehicle = IsPedInAnyVehicle(ped, false),
                street = GetStreetNameFromHashKey(GetStreetNameAtCoord(pos.x, pos.y, pos.z)),
            } })
            local near = around(ped, pos)
            local key = json.encode(near)
            if key ~= lastNear then lastNear = key SendNUIMessage({ type = 'data', data = { nearby = near } }) end
            Wait(2000)
        end
    end)
end
