Suit = { on = false, energy = 100.0, weapon = 1, fly = 0, beam = false }

local presses, allowed, busy, vision = {}, false, false, 0
local UNARMED = joaat('WEAPON_UNARMED')

-- Angriff, Zielen, Waffenrad, Nahkampf, Deckung, Einsteigen, Mausrad, Zahlentasten
local BLOCKED = { 24, 25, 37, 44, 23, 140, 141, 142, 257, 263, 264, 14, 15, 16, 17, 74, 157, 158, 160, 164, 165 }

local function protect(ped, on)
    -- Kugeln, Feuer, Explosion, Aufprall, Nahkampf, Dampf, ungenutzt, Ertrinken
    SetEntityProofs(ped, on, on, on, on, on, on, on, on)
    SetEntityInvincible(ped, on and Config.Invincible)
    SetPedCanRagdoll(ped, not on)
    SetPedSuffersCriticalHits(ped, not on)
    SetPedDiesInWater(ped, not on)
    if on and IsEntityOnFire(ped) then StopEntityFire(ped) end
end

local function setVision(mode)
    vision = mode
    SetNightvision(mode == 1)
    SetSeethrough(mode == 2)
end

-- replaced: das Ped wurde von außen ersetzt, der Anzug ist schon weg
local function takeOff(keep, replaced)
    if not Suit.on then return end
    Suit.on = false
    local ped = PlayerPedId()
    weaponReset()
    stopFlight(ped)
    setVision(0)
    protect(ped, false)
    SetRunSprintMultiplierForPlayer(PlayerId(), 1.0)
    ui('hud', { show = false })
    TriggerServerEvent('vanguard:exit', GetEntityHeading(ped), keep)
    restoreSkin(replaced)
    ped = PlayerPedId()
    protect(ped, false)
    if keep then
        -- einen Schritt aus dem Anzug heraus
        local p = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.3, 0.0)
        SetEntityCoordsNoOffset(ped, p.x, p.y, p.z, false, false, false)
    end
end

local function exitSuit()
    local ped = PlayerPedId()
    if Suit.fly > 0 or IsEntityInAir(ped) or IsEntityInWater(ped) then
        return ui('note', { text = 'Zum Aussteigen erst landen' })
    end
    busy = true
    ui('shutter', { closed = true })
    Wait(550)
    takeOff(true)
    Wait(250)
    ui('shutter', { closed = false })
    busy = false
end

local function callSuit()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return end
    if GetInteriorFromEntity(ped) ~= 0 then return ui('note', { text = 'Der Anzug kann nur draußen landen' }) end
    -- die ersten F-Tastendrücke können schon ein Einsteigen ausgelöst haben
    ClearPedTasks(ped)
    local p = GetOffsetFromEntityInWorldCoords(ped, 0.0, 3.0, 0.0)
    local found, z = GetGroundZFor_3dCoord(p.x, p.y, p.z + 1.0, false)
    if not found or math.abs(z - p.z) > 6.0 then z = p.z - 1.0 end
    TriggerServerEvent('vanguard:call', { p.x, p.y, z }, (GetEntityHeading(ped) + 180.0) % 360.0)
end

RegisterCommand('vanguard_call', function()
    if not allowed or busy or IsPauseMenuActive() then return end
    local now = GetGameTimer()
    presses[#presses + 1] = now
    while presses[1] and now - presses[1] > Config.CallWindow do table.remove(presses, 1) end
    if #presses < Config.CallPresses then return end
    presses = {}
    if Suit.on then exitSuit() else callSuit() end
end, false)

RegisterNetEvent('vanguard:allowed', function()
    if allowed then return end
    allowed = true
    RegisterKeyMapping('vanguard_call', 'Vanguard: Anzug rufen (3x schnell)', 'keyboard', Config.CallKey)
end)

local function hudLoop()
    while Suit.on do
        local ped = PlayerPedId()
        local target = Config.Weapons[Suit.weapon].id == 'rocket' and targetCount() or 0
        ui('hud', {
            show = not IsPauseMenuActive(), energy = Suit.energy, weapon = Suit.weapon, fly = Suit.fly,
            speed = math.floor(GetEntitySpeed(ped) * 3.6), altitude = math.floor(GetEntityCoords(ped).z),
            heading = (360.0 - GetGameplayCamRot(2).z) % 360.0, targets = target, vision = vision,
            health = math.floor(math.max(0, GetEntityHealth(ped) - 100) / math.max(1, GetEntityMaxHealth(ped) - 100) * 100),
        })
        Wait(100)
    end
end

-- Schutz regelmäßig neu setzen, falls ein anderes Script ihn abschaltet, und Zustand übertragen
local function guardLoop(hash)
    local sent, tick = '1:0:false', 0
    while Suit.on do
        local ped = PlayerPedId()
        if GetEntityModel(ped) ~= hash then return takeOff(false, true) end
        if IsEntityDead(ped) then return takeOff(false) end
        protect(ped, true)
        if GetSelectedPedWeapon(ped) ~= UNARMED then SetCurrentPedWeapon(ped, UNARMED, true) end
        SetRunSprintMultiplierForPlayer(PlayerId(), Config.SprintMultiplier)
        RestorePlayerStamina(PlayerId(), 1.0)
        tick = tick + 1
        if tick % 5 == 0 and GetEntityHealth(ped) < GetEntityMaxHealth(ped) then
            SetEntityHealth(ped, math.min(GetEntityMaxHealth(ped), GetEntityHealth(ped) + Config.RepairPerSecond))
        end
        local state = ('%s:%s:%s'):format(Suit.weapon, Suit.fly, Suit.beam)
        if state ~= sent then
            sent = state
            TriggerServerEvent('vanguard:mode', Suit.weapon, Suit.fly, Suit.beam)
        end
        Wait(200)
    end
end

local function controlLoop()
    while Suit.on do
        local ped, dt = PlayerPedId(), GetFrameTime()
        for _, c in ipairs(BLOCKED) do DisableControlAction(0, c, true) end
        Suit.energy = math.min(100.0, Suit.energy + Config.EnergyRegen * dt)
        if not busy and not IsPauseMenuActive() and not IsNuiFocused() and not IsEntityDead(ped) then
            flightTick(ped, dt)
            weaponTick(ped)
            if pressed(74) then
                setVision((vision + 1) % 3)
                ui('sound', { name = 'switch', volume = 0.5 })
            end
        end
        Wait(0)
    end
end

RegisterNetEvent('vanguard:entered', function(s, ms)
    busy = true
    local start = GetGameTimer()
    local ped = PlayerPedId()
    TaskGoStraightToCoord(ped, s.x, s.y, s.z + 1.0, 1.0, 900, s.h, 0.1)
    Wait(800)
    ui('shutter', { closed = true })
    local hash = loadModel(Config.Model)
    Wait(math.max(0, ms - (GetGameTimer() - start)))
    if not hash then
        busy = false
        TriggerServerEvent('vanguard:exit', s.h, true)
        return ui('shutter', { closed = false })
    end
    saveSkin()
    ped = wearSuit(hash)
    SetEntityCoordsNoOffset(ped, s.x, s.y, s.z + 1.0, false, false, false)
    SetEntityHeading(ped, s.h)
    SetGameplayCamRelativeHeading(0.0)
    RequestWeaponAsset(joaat(Config.BulletWeapon), 31, 0)

    Suit.on, Suit.energy, Suit.weapon, Suit.fly, Suit.beam = true, 100.0, 1, 0, false
    protect(ped, true)
    local labels = {}
    for i, w in ipairs(Config.Weapons) do labels[i] = w.label end
    ui('boot', { weapons = labels })
    CreateThread(hudLoop)
    CreateThread(function() guardLoop(hash) end)
    CreateThread(controlLoop)
    Wait(250)
    ui('shutter', { closed = false })
    busy = false
end)

-- Einsteigen am stehenden Anzug
CreateThread(function()
    Wait(1500)
    TriggerServerEvent('vanguard:hello')
    while true do
        local wait = 400
        local s = allowed and not Suit.on and not busy and LocalPlayer.state.vgSuit
        if s and s.phase == 'stand' then
            local ped = PlayerPedId()
            if #(GetEntityCoords(ped) - vector3(s.x, s.y, s.z + 1.0)) < Config.EnterDistance and not IsPedInAnyVehicle(ped, false) then
                wait = 0
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName('~INPUT_PICKUP~ In den Anzug steigen')
                EndTextCommandDisplayHelp(0, false, false, -1)
                if IsControlJustPressed(0, 38) then
                    TriggerServerEvent('vanguard:enter')
                    wait = 500
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then takeOff(false) end
end)
