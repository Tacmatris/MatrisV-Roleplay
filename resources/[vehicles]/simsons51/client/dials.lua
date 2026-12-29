-- Bewegt Tacho, Drehzahlmesser und Kilometerzaehler der S51.
-- Eine DUI-Seite zeichnet die Instrumente und ersetzt die Zifferblatt-Textur des Modells.
-- Die Textur gilt je Client fuer alle S51 gemeinsam: Gezeigt werden die Werte der eigenen, sonst der naechsten Maschine.
local MODEL = `simsons51`
local TXD, TXN = 'simsons51', 'simsons51_dials'
local RT_TXD, RT_TXN = 'simsons51_rt', 'dials'
local NEAR = 5.0             -- Meter, bis zu denen fremde Instrumente mitlaufen
local IDLE_RPM, MAX_RPM = 1300.0, 7500.0

local dui, ready = nil, false
local km, kmPlate, savedKm = 0.0, nil, 0.0

local function openDui()
    dui = CreateDui(('nui://%s/html/dials.html'):format(GetCurrentResourceName()), 1024, 512)
    local tries = 0
    while not IsDuiAvailable(dui) and tries < 100 do
        tries = tries + 1
        Wait(50)
    end
    local txd = CreateRuntimeTxd(RT_TXD)
    CreateRuntimeTextureFromDuiHandle(txd, RT_TXN, GetDuiHandle(dui))
    Wait(500)                        -- erstes Bild der Seite abwarten, sonst waere das Zifferblatt kurz schwarz
    ready = true
end

local function apply()
    RemoveReplaceTexture(TXD, TXN)
    AddReplaceTexture(TXD, TXN, RT_TXD, RT_TXN)
end

local function saveKm()
    if kmPlate and km - savedKm > 0.05 then
        SetResourceKvpFloat('km:' .. kmPlate, km)
        savedKm = km
    end
end

local function loadKm(plate)
    saveKm()
    kmPlate = plate
    km = GetResourceKvpFloat('km:' .. plate)
    if km <= 0.0 then
        km = 5000.0 + (GetHashKey(plate) & 0x7fff) % 20000   -- glaubwuerdiger Startwert je Kennzeichen
    end
    savedKm = km
end

local function nearestBike(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then
        return GetEntityModel(veh) == MODEL and veh or nil
    end
    local pos, best, dist = GetEntityCoords(ped), nil, NEAR
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if GetEntityModel(v) == MODEL then
            local d = #(GetEntityCoords(v) - pos)
            if d < dist then
                best, dist = v, d
            end
        end
    end
    return best
end

CreateThread(function()
    local bike, search, resend, lastMsg, lastTick = nil, 0, 0, nil, GetGameTimer()
    while true do
        local now = GetGameTimer()
        if now >= search then
            search = now + 1000
            local found = nearestBike(PlayerPedId())
            if found and not ready then
                openDui()
            end
            if found and found ~= bike then
                apply()
                loadKm(GetVehicleNumberPlateText(found) or 'S51')
                lastMsg, lastTick = nil, GetGameTimer()
            elseif not found and bike then
                saveKm()
            end
            bike = found
        end

        if not bike or not DoesEntityExist(bike) then
            bike = nil
            Wait(1000)
        else
            now = GetGameTimer()
            local driver = GetPedInVehicleSeat(bike, -1) == PlayerPedId()
            local on = GetIsVehicleEngineRunning(bike)
            local ms = driver and math.abs(GetVehicleDashboardSpeed(bike)) or GetEntitySpeed(bike)
            if ms < 0.15 then ms = 0.0 end
            local dt = math.min(now - lastTick, 500) / 1000.0
            lastTick = now
            if driver then
                km = (km + ms * dt / 1000.0) % 100000.0
                if km - savedKm > 0.5 or km < savedKm then
                    SetResourceKvpFloat('km:' .. kmPlate, km)
                    savedKm = km
                end
            end
            local rpm = 0.0
            if on then
                rpm = IDLE_RPM + math.max(0.0, GetVehicleCurrentRpm(bike) - 0.2) / 0.8 * (MAX_RPM - IDLE_RPM)
            end
            local _, low, high = GetVehicleLightsState(bike)
            local lit = on and (low == 1 or low == true or high == 1 or high == true)
            local msg = ('{"speed":%.1f,"rpm":%.0f,"km":%.2f,"on":%d,"light":%d}'):format(ms * 3.6, rpm, km, on and 1 or 0, lit and 1 or 0)
            if msg ~= lastMsg or now >= resend then
                SendDuiMessage(dui, msg)
                lastMsg, resend = msg, now + 2000
            end
            Wait(33)
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    saveKm()
    RemoveReplaceTexture(TXD, TXN)
    if dui then DestroyDui(dui) end
end)
