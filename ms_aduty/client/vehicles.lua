Vehicles = {}

local LOAD_TIMEOUT = 10000

-- Hupe, Ein/Aus-Teile, Felgen und Folierung nicht einfach auf die höchste Nummer setzen
local SKIPPED_MODS = { [14] = true, [17] = true, [18] = true, [19] = true, [20] = true, [21] = true, [22] = true, [23] = true, [24] = true, [48] = true }
local TURBO, XENON, LIVERY = 18, 22, 48

local function tune(vehicle)
    SetVehicleModKit(vehicle, 0)
    for modType = 0, 49 do
        local count = SKIPPED_MODS[modType] and 0 or GetNumVehicleMods(vehicle, modType)
        if count > 0 then SetVehicleMod(vehicle, modType, count - 1, false) end
    end
    ToggleVehicleMod(vehicle, TURBO, true)
    ToggleVehicleMod(vehicle, XENON, true)
    SetVehicleWindowTint(vehicle, Config.WindowTint)
    SetVehicleTyresCanBurst(vehicle, not Config.BulletproofTires)
end

local function paint(vehicle, colors)
    local primary, secondary = colors.primary or 0, colors.secondary or colors.primary or 0
    local base = colors.matte and 12 or 0 -- bestimmt bei eigenen Farben, ob sie matt oder glänzend sind

    ClearVehicleCustomPrimaryColour(vehicle)
    ClearVehicleCustomSecondaryColour(vehicle)
    SetVehicleColours(vehicle, type(primary) == 'table' and base or primary, type(secondary) == 'table' and base or secondary)
    if type(primary) == 'table' then SetVehicleCustomPrimaryColour(vehicle, primary[1], primary[2], primary[3]) end
    if type(secondary) == 'table' then SetVehicleCustomSecondaryColour(vehicle, secondary[1], secondary[2], secondary[3]) end
    SetVehicleExtraColours(vehicle, colors.pearl or 0, colors.wheels or 0)

    if colors.livery then
        -- Je nach Fahrzeug ist die Folierung eine Livery oder ein Tuningteil
        if GetVehicleLiveryCount(vehicle) > 0 then
            SetVehicleLivery(vehicle, colors.livery - 1)
        else
            SetVehicleMod(vehicle, LIVERY, colors.livery - 1, false)
        end
    end
end

function Vehicles.Paints(index)
    return Config.Vehicles[index].paints or Config.Paints
end

function Vehicles.Exists(index)
    local model = joaat(Config.Vehicles[index].model)
    return IsModelInCdimage(model) and IsModelAVehicle(model)
end

-- Wartet auf das Fahrzeug vom Server, setzt den Spieler hinein und macht es fertig. false, wenn es nicht kommt.
function Vehicles.Enter(netId, colors, plate)
    local deadline = GetGameTimer() + LOAD_TIMEOUT
    while not NetworkDoesNetworkIdExist(netId) or not NetworkDoesEntityExistWithNetworkId(netId) do
        if GetGameTimer() > deadline then return false end
        Wait(50)
    end

    local vehicle = NetToVeh(netId)
    SetPedIntoVehicle(PlayerPedId(), vehicle, -1)

    -- Tuning und Lack sehen die anderen nur, wenn dieser Client das Fahrzeug besitzt
    while not NetworkHasControlOfEntity(vehicle) do
        if GetGameTimer() > deadline or not DoesEntityExist(vehicle) then return false end
        NetworkRequestControlOfEntity(vehicle)
        Wait(50)
    end

    tune(vehicle)
    paint(vehicle, colors)
    SetVehicleDirtLevel(vehicle, 0.0)
    SetVehicleEngineOn(vehicle, true, true, false)

    local ok, err = pcall(Config.OnVehicleSpawned, vehicle, plate)
    if not ok then print(('[ms_aduty] Config.OnVehicleSpawned: %s'):format(err)) end
    return true
end
