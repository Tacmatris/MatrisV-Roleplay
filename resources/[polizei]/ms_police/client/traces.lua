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

local gloves = false
local function updateGloves()
    local now = wearsGloves()
    if now ~= gloves then
        gloves = now
        TriggerServerEvent('ms_police:gloves', now)
    end
end

-- ---------------------------------------------------------------------------
-- Waffen: Abdrücke und Hülsen
-- ---------------------------------------------------------------------------
local held          -- Kennung der Waffe in der Hand, damit Munitions-Updates nicht jedes Mal zählen
local shooting = false

local function watchShots()
    shooting = true
    CreateThread(function()
        local count, due = 0, 0
        while held do
            if IsPedShooting(cache.ped) then
                if count == 0 then due = GetGameTimer() + 300 end
                count = count + 1
            end
            -- Schnell melden: Wer direkt nach dem Schuss wegsteckt, hat auf dem Server keine Waffe mehr in der Hand
            if count > 0 and GetGameTimer() > due then
                TriggerServerEvent('ms_police:shots', count)
                count = 0
            end
            Wait(0)
        end
        if count > 0 then TriggerServerEvent('ms_police:shots', count) end
        shooting = false
    end)
end

AddEventHandler('ox_inventory:currentWeapon', function(weapon)
    if not weapon then
        held = nil
        return
    end
    local key = ('%s:%s'):format(weapon.slot, weapon.name)
    if key == held then return end
    held = key
    if weapon.ammo and not shooting then watchShots() end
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

CreateThread(function()
    while true do
        Wait(1000)
        health = GetEntityHealth(cache.ped)
        updateGloves()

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
