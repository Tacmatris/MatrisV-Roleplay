--[[ Lokale Tageszeit, Wetter und Timecycle mit weichem Übergang,
     dazu Sichtbarkeit, Mimik, Fahrzeuglicht und Kennzeichen. ]]

local World = {}
PM.World = World

local hour, hourFrom, hourTo, hourT
local clock           -- Uhrzeit beim Einfrieren
local weather, queued, original
local tc, tcOriginal
local expressionPed
local vehicles = {}   -- [vehicle] = ursprünglicher Lichtzustand
local availableTc

---------------------------------------------------------------------------
-- Tageszeit
---------------------------------------------------------------------------

local function setHour(value)
    PM.s.hour = value % 24.0
    if not PM.s.timeOn then return end
    hourFrom = hour or (GetClockHours() + GetClockMinutes() / 60)
    -- kürzester Weg über Mitternacht
    local diff = (PM.s.hour - hourFrom) % 24.0
    if diff > 12.0 then diff = diff - 24.0 end
    hourTo, hourT = hourFrom + diff, 0.0
end

--- Gibt die Uhr zurück. Hatte ein anderes Script sie gestellt, gilt dessen Zeit weiter.
local function releaseClock()
    if not clock or not clock.pinned then return end
    clock.pinned = false
    if clock.foreign then
        NetworkOverrideClockTime(clock.h, clock.m, clock.s)
    else
        NetworkClearClockTimeOverride()
    end
end

local function updateHour(dt)
    if not hourTo then
        -- Die Spieluhr läuft auch bei Zeitstopp weiter und würde Sonne und Schatten verschieben.
        if PM.s.freeze ~= 'full' then return releaseClock() end
        clock.pinned = true
        return NetworkOverrideClockTime(clock.h, clock.m, clock.s)
    end
    clock.pinned = true
    if hourT < 1.0 then
        hourT = math.min(hourT + dt / Config.World.LerpSeconds, 1.0)
        local u = hourT * hourT * (3 - 2 * hourT)
        hour = PM.lerp(hourFrom, hourTo, u) % 24.0
    end
    local h = math.floor(hour)
    local m = (hour - h) * 60
    NetworkOverrideClockTime(h, math.floor(m), math.floor((m % 1) * 60))
end

---------------------------------------------------------------------------
-- Wetter: Überblendung von Hand, weil die Engine-Variante Spielzeit braucht
---------------------------------------------------------------------------

local function setWeather(id)
    if id == '' then
        if weather then queued = original.to end
        PM.s.weather = ''
        return
    end
    for _, entry in ipairs(Config.World.Weather) do
        if entry.id == id then
            PM.s.weather, queued = id, GetHashKey(id)
            return
        end
    end
end

local function updateWeather(dt)
    if queued and (not weather or weather.t >= 1.0) then
        local from = weather and weather.to or original.to
        if from ~= queued then
            ClearOverrideWeather()
            ClearWeatherTypePersist()
            weather = { from = from, to = queued, t = 0.0 }
        end
        queued = nil
    end
    if not weather then return end
    -- Wartet bereits das nächste Wetter, läuft der aktuelle Übergang schneller zu Ende.
    weather.t = math.min(weather.t + dt / Config.World.LerpSeconds * (queued and 4.0 or 1.0), 1.0)
    SetWeatherTypeTransition(weather.from, weather.to, weather.t)
end

---------------------------------------------------------------------------
-- Timecycle: ausblenden, wechseln, einblenden
---------------------------------------------------------------------------

function World.timecycles()
    if availableTc then return availableTc end
    local known = {}
    local ok = pcall(function()
        for i = 0, GetTimecycleModifierCount() - 1 do
            local name = GetTimecycleModifierNameByIndex(i)
            if name then known[name:lower()] = true end
        end
    end)
    if not ok or not next(known) then return Config.World.Timecycles end
    availableTc = {}
    for _, entry in ipairs(Config.World.Timecycles) do
        if known[entry.id:lower()] then availableTc[#availableTc + 1] = entry end
    end
    return availableTc
end

local function setTimecycle(id)
    if id ~= '' then
        local found = false
        for _, entry in ipairs(World.timecycles()) do found = found or entry.id == id end
        if not found then return end
    end
    PM.s.timecycle = id
    tc.wanted = id
    tc.touched = true
end

local function updateTimecycle(dt)
    if not tc.touched then return end
    local step = dt / 0.35
    if tc.wanted ~= tc.current then
        tc.level = math.max(tc.level - step, 0.0)
        if tc.level <= 0.0 then
            tc.current = tc.wanted
            if tc.current == '' then ClearTimecycleModifier() else SetTimecycleModifier(tc.current) end
        end
    else
        tc.level = math.min(tc.level + step, 1.0)
    end
    if tc.current ~= '' then SetTimecycleModifierStrength(tc.level * PM.s.tcStrength) end
end

---------------------------------------------------------------------------
-- Charakter und Fahrzeug
---------------------------------------------------------------------------

local function ownVehicle()
    local ped = PlayerPedId()
    if PM.truthy(IsPedInAnyVehicle(ped, false)) then return GetVehiclePedIsIn(ped, false) end
end

local function workVehicle()
    local vehicle = ownVehicle()
    if vehicle then return vehicle end
    -- Sonst das nächste Fahrzeug, das dieser Client kontrolliert
    local best, bestDist = nil, 12.0
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local d = #(GetEntityCoords(v) - PM.anchor())
        if d < bestDist and NetworkHasControlOfEntity(v) then best, bestDist = v, d end
    end
    return best
end

local function remember(vehicle)
    if vehicles[vehicle] then return end
    local _, on, high = GetVehicleLightsState(vehicle)
    local neon = {}
    for i = 0, 3 do neon[i] = PM.truthy(IsVehicleNeonLightEnabled(vehicle, i)) end
    vehicles[vehicle] = { on = PM.truthy(on), high = PM.truthy(high), neon = neon }
end

local function setExpression(id)
    local ped = PlayerPedId()
    if id == '' then
        ClearFacialIdleAnimOverride(ped)
    else
        local known = false
        for _, entry in ipairs(Config.Expressions) do known = known or entry.id == id end
        if not known then return end
        SetFacialIdleAnimOverride(ped, id, 0)
        expressionPed = ped
    end
    PM.s.expression = id
    ForcePedAiAndAnimationUpdate(ped, false, false)
    -- Mimik blendet in Spielzeit ein, deshalb braucht sie einen kurzen Moment.
    PM.Freeze.step(250, true)
end

local function toggleVehicle(key, value, fn)
    local vehicle = workVehicle()
    if not vehicle or not NetworkHasControlOfEntity(vehicle) then
        PM.notify(Config.Text.noControl)
        PM.nui({ action = 'values', values = { [key] = PM.s[key] } })
        return
    end
    remember(vehicle)
    PM.s[key] = value
    fn(vehicle)
end

--- Sichtbare Kennzeichen als Bildbereiche. Verpixelt wird im Shader, das Kennzeichen bleibt unverändert.
function World.plates(camPos, project)
    local out = {}
    if not PM.s.plateBlur then return out end
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local center = GetEntityCoords(vehicle)
        if #out < 8 and #(center - camPos) < 45.0 and PM.truthy(IsEntityOnScreen(vehicle)) then
            local min, max = GetModelDimensions(GetEntityModel(vehicle))
            local spots = {
                { x = 0.0, y = min.y, z = min.z + (max.z - min.z) * 0.38 },
                { x = 0.0, y = max.y, z = min.z + (max.z - min.z) * 0.28 },
            }
            local bone = GetEntityBoneIndexByName(vehicle, 'numberplate')
            if bone ~= -1 then
                local p = GetWorldPositionOfEntityBone(vehicle, bone)
                local o = GetOffsetFromEntityGivenWorldCoords(vehicle, p.x, p.y, p.z)
                spots[o.y < 0 and 1 or 2] = { x = o.x, y = o.y, z = o.z }
            end
            local viewer = GetOffsetFromEntityGivenWorldCoords(vehicle, camPos.x, camPos.y, camPos.z)
            for _, s in ipairs(spots) do
                -- nur die der Kamera zugewandte Seite
                if #out < 8 and (s.y < 0 and viewer.y < s.y or s.y >= 0 and viewer.y > s.y) then
                    local x0, y0, x1, y1
                    for _, c in ipairs({ { -0.32, -0.17 }, { 0.32, -0.17 }, { -0.32, 0.17 }, { 0.32, 0.17 } }) do
                        local w = GetOffsetFromEntityInWorldCoords(vehicle, s.x + c[1], s.y, s.z + c[2])
                        local x, y = project(w)
                        if x then
                            x0, y0 = math.min(x0 or x, x), math.min(y0 or y, y)
                            x1, y1 = math.max(x1 or x, x), math.max(y1 or y, y)
                        end
                    end
                    if x0 and x1 > x0 and y1 > y0 then
                        out[#out + 1] = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
                    end
                end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------

function World.start()
    hour, hourFrom, hourTo, hourT = nil, nil, nil, nil
    clock = {
        h = GetClockHours(), m = GetClockMinutes(), s = GetClockSeconds(),
        foreign = PM.truthy(NetworkIsClockTimeOverridden()), pinned = false,
    }
    weather, queued, expressionPed, vehicles = nil, nil, nil, {}
    local from, to, percent = GetWeatherTypeTransition()
    original = { from = from, to = to, percent = percent or 0.0 }
    local index = GetTimecycleModifierIndex()
    tcOriginal = index ~= -1 and index or nil
    tc = { current = '', wanted = '', level = 0.0, touched = false }
end

function World.update(dt)
    updateHour(dt)
    updateWeather(dt)
    updateTimecycle(dt)
    if PM.s.hideSelf then SetEntityLocallyInvisible(PlayerPedId()) end
    if PM.s.hideVehicle then
        local vehicle = ownVehicle()
        if vehicle then SetEntityLocallyInvisible(vehicle) end
    end
end

function World.reset()
    releaseClock()
    if weather then
        ClearOverrideWeather()
        ClearWeatherTypePersist()
        SetWeatherTypeTransition(original.from, original.to, original.percent)
    end
    if tc and tc.touched then
        ClearTimecycleModifier()
        local ok, name = pcall(GetTimecycleModifierNameByIndex, tcOriginal or -1)
        if tcOriginal and ok and name then SetTimecycleModifier(name) end
    end
    if expressionPed and DoesEntityExist(expressionPed) then ClearFacialIdleAnimOverride(expressionPed) end
    for vehicle, state in pairs(vehicles) do
        if DoesEntityExist(vehicle) then
            SetVehicleLights(vehicle, 0)
            SetVehicleFullbeam(vehicle, state.high)
            for i = 0, 3 do SetVehicleNeonLightEnabled(vehicle, i, state.neon[i]) end
        end
    end
    hourTo, weather, queued, expressionPed, vehicles = nil, nil, nil, nil, {}
    if tc then tc.touched = false end
end

---------------------------------------------------------------------------
-- Einstellungen
---------------------------------------------------------------------------

PM.settings.hour = function(v) setHour(v + 0.0) end
PM.settings.timeOn = function(on)
    PM.s.timeOn = on
    if on then
        setHour(PM.s.hour)
    elseif hourTo then
        hour, hourTo = nil, nil -- zurück zur Uhrzeit beim Einfrieren
    end
end
PM.settings.weather = setWeather
PM.settings.timecycle = setTimecycle
PM.settings.expression = setExpression
PM.settings.headlights = function(on)
    toggleVehicle('headlights', on, function(vehicle)
        SetVehicleLights(vehicle, on and 2 or 1)
        SetVehicleFullbeam(vehicle, on)
    end)
end
PM.settings.neon = function(on)
    toggleVehicle('neon', on, function(vehicle)
        for i = 0, 3 do SetVehicleNeonLightEnabled(vehicle, i, on) end
    end)
end
