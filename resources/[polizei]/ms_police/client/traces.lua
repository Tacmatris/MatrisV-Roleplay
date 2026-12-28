-- Meldet dem Server, dass eine Spur entsteht. Wer, wo und womit stellt der Server selbst fest.
local bare = { male = {}, female = {} }
for sex, list in pairs(Config.BareHands) do
    for _, drawable in ipairs(list) do bare[sex][drawable] = true end
end

local function wearsGloves()
    local model = GetEntityModel(cache.ped)
    local sex = model == joaat('mp_m_freemode_01') and 'male' or model == joaat('mp_f_freemode_01') and 'female'
    return sex ~= false and not bare[sex][GetPedDrawableVariation(cache.ped, 3)]
end

local function mark()   -- ab jetzt eine Weile Schuhabdrücke auch auf hartem Boden (client/tracks.lua)
    Police.marksUntil = GetGameTimer() + Config.Tracks.afterShot * 1000
end

local gloves = false
local function updateGloves()
    local now = wearsGloves()
    if now ~= gloves then
        gloves = now
        TriggerServerEvent('ms_police:gloves', now)
    end
end

-- ---------------------------------------------------------------------------
-- Waffen: Abdrücke, Hülsen und Einschüsse
-- ---------------------------------------------------------------------------
local armed = false -- Schusswaffe in der Hand
local held          -- Kennung der Waffe in der Hand, damit Munitions-Updates nicht jedes Mal zählen
local shooting = false

-- Was hat die Kugel an dieser Stelle getroffen? Nur Wände, Gegenstände und Fahrzeuge zählen, keine Personen.
local function impactAt(coords)
    local direction = coords - GetEntityCoords(cache.ped)
    local length = #direction
    if length < 0.3 then return nil end
    direction = direction / length
    local from, to = coords - direction * math.min(0.4, length * 0.9), coords + direction * 0.4
    -- 31 = Welt, Fahrzeuge, Personen und Gegenstände
    local test = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 31, cache.ped, 4)
    local _, hit, _, _, entity = GetShapeTestResult(test)
    if hit ~= true and hit ~= 1 then return nil end

    local kind = entity ~= 0 and GetEntityType(entity) or 0
    if kind == 1 then return nil end
    if kind == 2 then
        if not NetworkGetEntityIsNetworked(entity) then return nil end
        return {
            net = NetworkGetNetworkIdFromEntity(entity),
            pos = GetOffsetFromEntityGivenWorldCoords(entity, coords.x, coords.y, coords.z),
        }
    end
    return { pos = coords }
end

local function watchShots()
    shooting = true
    CreateThread(function()
        local count, due, impacts = 0, nil, {}
        local lookUntil, lastImpact = 0, nil
        local function report()
            TriggerServerEvent('ms_police:shots', count, impacts)
            count, due, impacts = 0, nil, {}
        end

        while armed do
            local now = GetGameTimer()
            if IsPedShooting(cache.ped) then
                due = due or now + 300
                count = count + 1
                lookUntil = now + 500
                mark()
            end
            if now < lookUntil and #impacts < 5 then
                local hit, coords = GetPedLastWeaponImpactCoord(cache.ped)
                if hit and not (lastImpact and #(coords - lastImpact) < 0.01) then
                    lastImpact = coords
                    impacts[#impacts + 1] = impactAt(coords)
                    due = due or now + 300
                end
            end
            -- Schnell melden: Wer direkt nach dem Schuss wegsteckt, hat auf dem Server keine Waffe mehr in der Hand
            if due and now > due then
                if count > 0 or #impacts > 0 then report() else due = nil end
            end
            Wait(0)
        end
        if count > 0 or #impacts > 0 then report() end
        shooting = false
    end)
end

AddEventHandler('ox_inventory:currentWeapon', function(weapon)
    if not weapon then
        held, armed = nil, false
        return
    end
    local key = ('%s:%s'):format(weapon.slot, weapon.name)
    if key == held then return end
    held, armed = key, weapon.ammo ~= nil
    if armed and not shooting then watchShots() end
    CreateThread(function()
        updateGloves()
        TriggerServerEvent('ms_police:weaponHeld')
    end)
end)

-- ---------------------------------------------------------------------------
-- Blut
-- ---------------------------------------------------------------------------
local blunt = {}
for _, name in ipairs(Config.Blood.bluntWeapons) do blunt[joaat(name) & 0xFFFFFFFF] = true end
local BLEEDING_TYPES = { [2] = true, [3] = true, [5] = true, [11] = true } -- Nahkampf, Kugel, Explosion, Stacheldraht
local health = GetEntityHealth(cache.ped)
local bleedUntil = 0

local function bleed()
    local running = bleedUntil > GetGameTimer()
    bleedUntil = GetGameTimer() + Config.Blood.bleedTime * 1000
    if running then return end

    CreateThread(function()
        local pool = IsEntityDead(cache.ped)
        local lastDrop = GetEntityCoords(cache.ped)
        TriggerServerEvent('ms_police:bleed', pool)
        mark()
        while GetGameTimer() < bleedUntil do
            Wait(800)
            local ped = cache.ped
            local coords, dead = GetEntityCoords(ped), IsEntityDead(ped)
            if not cache.vehicle and (#(coords - lastDrop) >= Config.Blood.dropDistance or dead and not pool) then
                pool = pool or dead
                lastDrop = coords
                TriggerServerEvent('ms_police:bleed', dead)
            end
        end
    end)
end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' or args[1] ~= cache.ped then return end
    local now = GetEntityHealth(cache.ped)
    local lost = health - now
    health = now
    local weapon = args[7] and args[7] & 0xFFFFFFFF
    if lost < Config.Blood.minDamage or not weapon or blunt[weapon] then return end
    if BLEEDING_TYPES[GetWeaponDamageType(weapon)] then bleed() end
end)

-- ---------------------------------------------------------------------------
-- Fahrzeuge und Gegenstände
-- ---------------------------------------------------------------------------
lib.onCache('seat', function(seat)
    if not seat then return end
    CreateThread(function()
        Wait(600) -- der Server kennt den neuen Sitz erst kurz danach
        if cache.vehicle then
            updateGloves()
            TriggerServerEvent('ms_police:vehicleEntered')
        end
    end)
end)

local models = {}
for model in pairs(Config.Prints.models) do models[#models + 1] = joaat(model) end

local function nearestObject()
    local c = GetEntityCoords(cache.ped)
    for _, model in ipairs(models) do
        local object = GetClosestObjectOfType(c.x, c.y, c.z, 1.6, model, false, false, false)
        if object ~= 0 then return object, model end
    end
end

local swimming = 0

CreateThread(function()
    while true do
        Wait(1000)
        health = GetEntityHealth(cache.ped)
        updateGloves()
        swimming = IsPedSwimming(cache.ped) and swimming + 1 or 0
        if swimming == 5 then TriggerServerEvent('ms_police:washed') end

        local object, model
        if not cache.vehicle and not gloves then object, model = nearestObject() end
        if object then
            local untilTime, touched = GetGameTimer() + 1000, false
            while GetGameTimer() < untilTime and not touched do
                Wait(0)
                if IsControlJustPressed(0, 38) or exports.ox_target:isActive() then
                    touched = true
                    local c = GetEntityCoords(object)
                    TriggerServerEvent('ms_police:touch', model, vec3(c.x, c.y, GetEntityCoords(cache.ped).z))
                    Wait(5000)
                end
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Alkohol: ox_inventory und andere Scripts melden jedes Getränk mit diesen Ereignissen, auch ohne esx_status
-- ---------------------------------------------------------------------------
RegisterNetEvent('esx_status:add', function(name, amount)
    if name == 'drunk' then TriggerServerEvent('ms_police:drank', amount) end
end)

RegisterNetEvent('esx_status:remove', function(name, amount)
    if name == 'drunk' and tonumber(amount) then TriggerServerEvent('ms_police:drank', -amount) end
end)
