-- Fahrmodi: Live-Handling = Basis (handling.meta) x Modus x Fluegelstellung
local CLASS = 'CHandlingData'
local base            -- Serienwerte, einmal vom unveraenderten Fahrzeug gelesen
local fields = {}     -- alle Felder, die irgendein Modus oder Fluegelzustand anfasst
local mode = Config.DefaultMode
local wing = 'rest'

for _, m in pairs(Config.Modes) do for f in pairs(m.handling) do fields[f] = true end end
for _, s in pairs(Config.Aero.states) do for f in pairs(s.handling) do fields[f] = true end end

local function apply(veh, modeMul, wingMul)
    if not DoesEntityExist(veh) then return end
    for f in pairs(fields) do
        SetVehicleHandlingFloat(veh, CLASS, f, base[f] * (modeMul[f] or 1.0) * (wingMul[f] or 1.0))
    end
end

-- Der Antriebsstrang uebernimmt neue Werte erst nach einem Refresh.
-- Ein bereits gesetzter Tuning-Wert (Chip-Tuning o.ae.) bleibt dabei erhalten.
local function refreshDrivetrain(veh)
    local current = GetVehicleTopSpeedModifier(veh)
    ModifyVehicleTopSpeed(veh, current > 0.0 and current or 0.0)
end

local function applyCurrent(veh)
    apply(veh, Config.Modes[mode].handling, Config.Aero.states[wing].handling)
end

function Avaron.getMode() return mode end

local function activate(veh, newMode)
    mode = newMode
    applyCurrent(veh)
    refreshDrivetrain(veh)
    EnableVehicleExhaustPops(veh, Config.Modes[mode].exhaustPops)
end

function Avaron.setMode(newMode)
    if not Avaron.isDriver then return Avaron.notify(Config.Text.notHere, 'error') end
    if not Config.Modes[newMode] then return end
    activate(Avaron.veh, newMode)
    Avaron.setState('mode', newMode)
    Avaron.notify(Config.Text.mode:format(Config.Modes[newMode].label))
end

-- wird von aero.lua bei jedem Zustandswechsel gerufen
function Avaron.setWingHandling(state)
    wing = state
    if Avaron.isDriver and base then applyCurrent(Avaron.veh) end
end

Avaron.on('driverStart', function(veh)
    if not base then
        base = {}
        for f in pairs(fields) do base[f] = GetVehicleHandlingFloat(veh, CLASS, f) end
    end
    local saved = Entity(veh).state.avarongt_mode
    activate(veh, Config.Modes[saved] and saved or Config.DefaultMode)
end)

-- Beim Verlassen des Fahrersitzes: zurueck auf Serie
Avaron.on('driverStop', function(veh)
    wing = 'rest'
    if base and DoesEntityExist(veh) then
        apply(veh, {}, {})
        refreshDrivetrain(veh)
    end
end)

local function cycle()
    if not Avaron.isDriver then return end
    for i, name in ipairs(Config.ModeOrder) do
        if name == mode then return Avaron.setMode(Config.ModeOrder[i % #Config.ModeOrder + 1]) end
    end
end

RegisterCommand('avaron_mode', function(_, args)
    if args[1] then Avaron.setMode(args[1]:lower()) else cycle() end
end, false)
RegisterKeyMapping('avaron_mode', Config.Text.keyMode, 'keyboard', Config.Keys.mode)

-- Menue ueber esx_context
RegisterCommand('avaronmenu', function()
    if not Avaron.isDriver then return Avaron.notify(Config.Text.notHere, 'error') end
    local esx = exports['es_extended']:getSharedObject()
    local elements = { { unselectable = true, icon = 'fas fa-car', title = Config.Text.menu } }
    for _, name in ipairs(Config.ModeOrder) do
        elements[#elements + 1] = { icon = 'fas fa-gauge-high', title = Config.Modes[name].label, kind = 'mode', value = name }
    end
    for _, o in ipairs({ { 'auto', Config.Text.aeroAuto }, { 'high', Config.Text.aeroHigh }, { 'flat', Config.Text.aeroFlat } }) do
        elements[#elements + 1] = { icon = 'fas fa-wind', title = o[2], kind = 'aero', value = o[1] }
    end
    esx.OpenContext('right', elements, function(_, element)
        if element.kind == 'mode' then Avaron.setMode(element.value) end
        if element.kind == 'aero' then Avaron.setAeroOverride(element.value) end
        esx.CloseContext()
    end)
end, false)

exports('getMode', Avaron.getMode)
exports('setMode', function(m) Avaron.setMode(m) end)
