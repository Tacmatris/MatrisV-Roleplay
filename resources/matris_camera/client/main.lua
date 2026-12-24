local U, Rig, S = MCam.util, MCam.rig, MCam.settings
local Foot, Eyes, Drive = MCam.foot, MCam.eyes, MCam.drive

local NEXT_CAMERA, LOOK_BEHIND, VEH_LOOK_BEHIND, VEH_CIN_CAM = 0, 26, 79, 80
local FP = 4

local suspended = {}   -- [Resource:Schlüssel] = true
local forced = {}      -- [Resource:Schlüssel] = Ansicht
local aimUntil = 0
local ctx = {}

-- Mausbewegung bzw. Stick in Grad
function ctx.look(dt)
    local x, y = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)
    local v, scale = S.values, nil
    if IsUsingKeyboard(0) then
        scale = 7.0 * v.sensitivity
        if v.invertY then y = -y end
    else
        scale = 150.0 * dt * v.sensitivity
        if IsLookInverted() then y = -y end
    end
    return -x * scale, -y * scale
end

-- Situationen, in denen die Kamera grundsätzlich GTA oder anderen Skripten gehört
local function blocked(ped)
    return not S.values.enabled or next(suspended) ~= nil or Rig.foreign()
        or IsEntityDead(ped) or IsPlayerSwitchInProgress() or IsCutsceneActive()
        or NetworkIsInSpectatorMode() or IsScreenFadedOut()
end

local function anyPressed(...)
    for _, control in ipairs({ ... }) do
        if IsControlPressed(0, control) or IsDisabledControlPressed(0, control) then return true end
    end
    return false
end

local function readContext(ped)
    local now, player = GetGameTimer(), PlayerId()
    ctx.ped, ctx.pos = ped, GetEntityCoords(ped)
    ctx.busyInput = IsNuiFocused() or IsPauseMenuActive()
    ctx.armed = IsPedArmed(ped, 6)
    ctx.interior = GetInteriorFromEntity(ped) ~= 0

    local veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or 0
    if veh ~= ctx.vehicle then
        ctx.vehicle = veh
        ctx.class = veh ~= 0 and GetVehicleClass(veh) or nil
        ctx.weaponised = veh ~= 0 and DoesVehicleHaveWeapons(veh)
    end

    local aiming
    if veh ~= 0 then
        aiming = IsPlayerFreeAiming(player) or IsPedDoingDriveby(ped)
            or (ctx.armed and not ctx.busyInput and anyPressed(68, 69, 70, 91, 92))
        ctx.entering = false
        ctx.lookBehind = not ctx.busyInput and anyPressed(VEH_LOOK_BEHIND)
        ctx.cinematic = not ctx.busyInput and anyPressed(VEH_CIN_CAM)
    else
        aiming = IsPlayerFreeAiming(player) or (ctx.armed and not ctx.busyInput and IsControlPressed(0, 24))
        ctx.entering = IsPedGettingIntoAVehicle(ped)
    end
    if aiming then aimUntil = now + (veh ~= 0 and 500 or 150) end
    ctx.aiming = now < aimUntil
end

local function forcedView()
    local _, view = next(forced)
    if view then return view end
    if ctx.vehicle == 0 then
        if Config.ForceFirstPerson.indoors and ctx.interior then return FP end
        if Config.ForceFirstPerson.aiming and ctx.aiming then return FP end
    end
end

-- Wechselt die Ansicht selbst, damit V auch bei aktiver Skriptkamera zuverlässig reagiert
local function handleViewKey(kind)
    DisableControlAction(0, NEXT_CAMERA, true)
    if not ctx.busyInput and IsDisabledControlJustPressed(0, NEXT_CAMERA) and not forcedView() then
        S.views[kind] = S.views[kind] % 4 + 1
        S.save()
    end
end

local function setNativeView(view)
    local context, mode = GetCamActiveViewModeContext(), view == FP and 4 or view - 1
    if GetCamViewModeForContext(context) ~= mode then SetCamViewModeForContext(context, mode) end
end

-- Liefert Modus und Kameramodul. Ohne Modul zeigt GTA seine eigene Kamera.
local function resolve()
    local v = S.values
    if ctx.vehicle ~= 0 then
        if not v.vehicle or ctx.weaponised or Config.Vehicle.nativeClasses[ctx.class] then return 'native' end
        handleViewKey('vehicle')
        ctx.view = forcedView() or S.views.vehicle
        if ctx.view == FP or ctx.aiming or ctx.cinematic then
            setNativeView(ctx.view)
            return 'native'
        end
        setNativeView(ctx.view)
        return 'vehicle', Drive
    end

    if not v.onFoot or IsPedSwimming(ctx.ped) or GetPedParachuteState(ctx.ped) > 0 or IsPedInCover(ctx.ped, false) then
        return 'native'
    end
    handleViewKey('foot')
    ctx.view = forcedView() or S.views.foot
    if ctx.view == FP then
        if not v.firstPerson or ctx.aiming then
            setNativeView(FP)
            return 'native'
        end
        setNativeView(2)
        DisableControlAction(0, LOOK_BEHIND, true)
        return 'eyes', Eyes
    end
    setNativeView(ctx.view)
    if ctx.aiming then
        local sniper = (GetWeapontypeGroup(GetSelectedPedWeapon(ctx.ped)) & 0xFFFFFFFF) == (`GROUP_SNIPER` & 0xFFFFFFFF)
        if not v.shoulderAim or sniper then return 'native' end
    end
    return 'foot', Foot
end

local blendTimes = { foot = 0.55, eyes = 0.35, vehicle = 0.9 }
local current, module = 'native', nil

local function toNative()
    if current == 'native' then return end
    if current == 'vehicle' and ctx.vehicle ~= 0 and DoesEntityExist(ctx.vehicle) then
        -- GTA-Kamera auf unsere Blickrichtung setzen, sonst springt das Bild
        SetGameplayCamRelativeHeading(U.wrap(Rig.lastYaw() - GetEntityHeading(ctx.vehicle)))
    end
    current = 'native'
    if module then module.reset() end
    module = nil
    if Rig.foreign() then Rig.yield() else Rig.release(ctx.aiming and 180 or 350) end
end

CreateThread(function()
    while true do
        local wait = 0
        local ped = PlayerPedId()
        Rig.update()
        if blocked(ped) then
            toNative()
            wait = Rig.cam and 0 or 100
        else
            readContext(ped)
            local mode, nextModule = resolve()
            if not nextModule then
                toNative()
            else
                if mode ~= current then
                    if module then module.reset() end
                    -- Aussteigen: GTA-Kamera übernimmt die Fahrtrichtung
                    if current == 'vehicle' then
                        SetGameplayCamRelativeHeading(U.wrap(Rig.lastYaw() - GetEntityHeading(ped)))
                    end
                    current, module = mode, nextModule
                end
                local dt = U.clamp(GetFrameTime(), 0.0, 0.05)
                Rig.show(module.update(ctx, dt), mode, blendTimes[mode], dt)
            end
        end
        Wait(wait)
    end
end)

-- Tasten und Befehl
RegisterCommand(Config.Command, S.show, false)
TriggerEvent('chat:addSuggestion', '/' .. Config.Command, L('command'))

RegisterCommand('mcam_shoulder', function()
    if current ~= 'foot' or IsNuiFocused() then return end
    S.side = -S.side
    S.save()
end, false)
RegisterKeyMapping('mcam_shoulder', L('key_shoulder'), 'keyboard', Config.Keys.shoulder)

for _, name in ipairs({ 'freelook', 'leanLeft', 'leanRight' }) do
    RegisterCommand('+mcam_' .. name, function() Eyes[name] = true end, false)
    RegisterCommand('-mcam_' .. name, function() Eyes[name] = false end, false)
    RegisterKeyMapping('+mcam_' .. name, L('key_' .. name), 'keyboard', Config.Keys[name])
end

-- Schnittstelle für andere Resourcen
local function owner(key) return (GetInvokingResource() or GetCurrentResourceName()) .. ':' .. tostring(key or 'default') end

exports('suspend', function(key) suspended[owner(key)] = true end)
exports('resume', function(key) suspended[owner(key)] = nil end)
exports('forceView', function(view, key)
    view = view == 'firstperson' and FP or math.tointeger(view)
    forced[owner(key)] = view and U.clamp(view, 1, FP) or nil
end)
exports('getMode', function() return current end)
exports('openSettings', S.show)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        if Rig.active then Rig.release(0) else Rig.yield() end
        if S.open then SetNuiFocus(false, false) end
        return
    end
    local prefix = resource .. ':'
    for _, list in ipairs({ suspended, forced }) do
        for key in pairs(list) do
            if key:sub(1, #prefix) == prefix then list[key] = nil end
        end
    end
end)
