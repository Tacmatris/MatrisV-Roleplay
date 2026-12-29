-- Aktiver Heckfluegel: Automatik ab Schwelle, Airbrake, Override, Reset
if Config.Aero.backend == 'native' then
    -- GTA bewegt die Bones spoiler/struts selbst.
    function Avaron.setAeroOverride() end
    function Avaron.getAero() return 'auto', 'rest', 0.0 end
    return
end

local C = Config.Aero
local BRAKE, ACCEL = 72, 71 -- INPUT_VEH_BRAKE, INPUT_VEH_ACCELERATE
local propHash = joaat(C.propModel)

local override = 'auto'     -- auto | high | flat
local state = 'rest'
local brakeUntil = 0
local sentState, sentAt = nil, 0

function Avaron.getAero()
    local data = Avaron.veh and Avaron.tracked[Avaron.veh]
    return override, state, data and data.angle or 0.0
end

-- ---------------------------------------------------------------- Darstellung
local function wingMounted(veh, data)
    return not data.wingBroken and C.activeSpoilerMods[GetVehicleMod(veh, 0)] == true
end

local function attach(veh, data)
    -- Drehung um X: negativ = Hinterkante hoch, Vorderkante runter
    AttachEntityToEntity(data.wing, veh, data.bone, data.offset.x, data.offset.y, data.offset.z,
        -data.angle, 0.0, 0.0, false, false, false, false, 2, true)
end

local function removeProp(data)
    if data.wing and DoesEntityExist(data.wing) then DeleteEntity(data.wing) end
    data.wing = nil
end

local warned = false
local function ensureProp(veh, data)
    if data.wing and DoesEntityExist(data.wing) then
        SetEntityVisible(data.wing, IsEntityVisible(veh), false)
        return
    end
    if not IsModelInCdimage(propHash) then
        if not warned then
            warned = true
            print(('^3[avarongt] Modell %s fehlt in stream/ - Fluegel wird nicht angezeigt.^7'):format(C.propModel))
        end
        return
    end
    if not HasModelLoaded(propHash) then RequestModel(propHash) return end -- naechster slowTick

    data.bone, data.offset = -1, vector3(0.0, 0.0, 0.0)
    for _, name in ipairs(C.bones) do
        data.bone = GetEntityBoneIndexByName(veh, name)
        if data.bone ~= -1 then break end
    end
    if data.bone == -1 then data.bone, data.offset = 0, C.fallback end

    local pos = GetEntityCoords(veh)
    data.wing = CreateObjectNoOffset(propHash, pos.x, pos.y, pos.z, false, false, false)
    SetEntityCollision(data.wing, false, false)
    attach(veh, data)
end

local function showExtra(veh, wanted)
    SetVehicleAutoRepairDisabled(veh, true) -- Extras wuerden das Auto sonst reparieren
    for _, id in pairs(C.extras) do
        local on = id == wanted
        if DoesExtraExist(veh, id) and (IsVehicleExtraTurnedOn(veh, id) ~= false) ~= on then
            SetVehicleExtra(veh, id, not on)
        end
    end
end

local function setTarget(veh, data, newState)
    if not C.states[newState] then newState = 'rest' end
    data.fast = newState == 'brake' or data.state == 'brake'
    data.state = newState
    data.target = math.max(C.minAngle, math.min(C.maxAngle, C.states[newState].angle))
    if C.backend == 'extra' and NetworkHasControlOfEntity(veh) then showExtra(veh, C.extras[newState]) end
end

Avaron.on('track', function(veh, data)
    local bag = Entity(veh).state
    data.wingBroken = bag.avarongt_wingBroken == true
    data.angle = C.states.rest.angle
    setTarget(veh, data, bag.avarongt_wing or 'rest')
    data.angle = data.target
end)

Avaron.on('untrack', function(_, data) removeProp(data) end)

Avaron.on('slowTick', function(veh, data)
    if C.backend ~= 'prop' then return end
    if wingMounted(veh, data) then ensureProp(veh, data) else removeProp(data) end
end)

Avaron.on('state', function(veh, data, key, value)
    if key == 'wing' and not (Avaron.isDriver and veh == Avaron.veh) then setTarget(veh, data, value) end
end)

-- Animation: laeuft nur dann pro Frame, wenn sich wirklich ein Fluegel bewegt
CreateThread(function()
    while true do
        local moving = false
        local dt = GetFrameTime()
        for veh, data in pairs(Avaron.tracked) do
            local diff = (data.target or 0.0) - (data.angle or 0.0)
            if diff ~= 0.0 then
                if math.abs(diff) < 0.05 then
                    data.angle = data.target
                else
                    local maxStep = (data.fast and C.rateBrake or C.rateDeploy) * dt
                    local step = diff * math.min(1.0, C.smoothing * dt)
                    data.angle = data.angle + math.max(-maxStep, math.min(maxStep, step))
                    moving = true
                end
                if data.wing and DoesEntityExist(data.wing) and DoesEntityExist(veh) then attach(veh, data) end
            end
        end
        Wait(moving and 0 or 100)
    end
end)

-- ---------------------------------------------------------------- Fahrerlogik
local function decide(veh, data)
    if data.wingBroken then return 'rest' end
    local m = Config.Modes[Avaron.getMode()]
    local forward = GetEntitySpeedVector(veh, true).y * 3.6
    local now = GetGameTimer()

    local braking = GetControlNormal(0, BRAKE) >= C.brakeInput and GetControlNormal(0, ACCEL) < 0.2
    local threshold = state == 'brake' and C.brakeReleaseKmh or m.airbrakeKmh
    if braking and forward > threshold then
        if state ~= 'brake' then brakeUntil = now + C.brakeHoldMs end
        return 'brake'
    end
    if state == 'brake' and now < brakeUntil then return 'brake' end

    if override ~= 'auto' then return override end
    local limit = m.wingKmh - (state == 'aero' and C.hysteresisKmh or 0.0)
    return forward >= limit and 'aero' or 'rest'
end

-- Server hoechstens alle 200 ms benachrichtigen, der letzte Stand geht aber nie verloren.
local function sync(now)
    if state ~= sentState and now - sentAt > 200 then
        sentState, sentAt = state, now
        Avaron.setState('wing', state)
    end
end

Avaron.on('driverStart', function(veh)
    override, state, sentState = 'auto', 'rest', nil
    setTarget(veh, Avaron.tracked[veh], state)
    Avaron.setWingHandling(state)
    CreateThread(function()
        while Avaron.isDriver and Avaron.veh == veh and DoesEntityExist(veh) do
            local data = Avaron.tracked[veh]
            if data then
                local new = decide(veh, data)
                if new ~= state then
                    state = new
                    setTarget(veh, data, state)
                    Avaron.setWingHandling(data.wingBroken and 'rest' or state)
                end
                sync(GetGameTimer())
            end
            Wait(50)
        end
    end)
end)

-- Reset: beim Aussteigen zurueck in die Ruhelage
Avaron.on('driverStop', function(veh)
    override, state = 'auto', 'rest' -- Handling setzt modes.lua zurueck
    if Avaron.tracked[veh] then setTarget(veh, Avaron.tracked[veh], 'rest') end
    if DoesEntityExist(veh) and NetworkGetEntityIsNetworked(veh) then
        TriggerServerEvent('avarongt:server:resetWing', NetworkGetNetworkIdFromEntity(veh))
    end
end)

local labels = { auto = Config.Text.aeroAuto, high = Config.Text.aeroHigh, flat = Config.Text.aeroFlat }

function Avaron.setAeroOverride(value)
    if not Avaron.isDriver then return Avaron.notify(Config.Text.notHere, 'error') end
    if not labels[value] then return end
    override = value
    Avaron.notify(labels[value])
end

RegisterCommand('avaron_aero', function(_, args)
    if args[1] then return Avaron.setAeroOverride(args[1]:lower()) end
    if not Avaron.isDriver then return end
    local nextOverride = { auto = 'high', high = 'flat', flat = 'auto' }
    Avaron.setAeroOverride(nextOverride[override])
end, false)
RegisterKeyMapping('avaron_aero', Config.Text.keyAero, 'keyboard', Config.Keys.aero)
