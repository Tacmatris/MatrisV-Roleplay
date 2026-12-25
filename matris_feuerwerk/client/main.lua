local active = {}
local busy = false

---Wartet, bis check() true liefert. Gibt nach timeout Millisekunden false zurück.
local function waitFor(check, timeout)
    local endTime = GetGameTimer() + timeout

    while not check() do
        if GetGameTimer() > endTime then return false end
        Wait(0)
    end

    return true
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end

    RequestModel(hash)
    return waitFor(function() return HasModelLoaded(hash) end, 5000)
end

local function loadPtfx(dict)
    if HasNamedPtfxAssetLoaded(dict) then return true end

    RequestNamedPtfxAsset(dict)
    return waitFor(function() return HasNamedPtfxAssetLoaded(dict) end, 5000)
end

local function loadWeapon(hash)
    if HasWeaponAssetLoaded(hash) then return true end

    RequestWeaponAsset(hash, 31, 0)
    return waitFor(function() return HasWeaponAssetLoaded(hash) end, 5000)
end

local function isInRange(coords)
    return #(GetEntityCoords(PlayerPedId()) - coords) <= Config.EffectDistance
end

local function probe(from, to, flags, ignore)
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore, 4)
    local _, hit, endCoords = GetShapeTestResult(handle)

    return hit == true or hit == 1, endCoords
end

---Sucht vor dem Spieler eine freie Stelle auf dem Boden.
local function getPlaceCoords(ped)
    local pedCoords = GetEntityCoords(ped)
    local target = GetOffsetFromEntityInWorldCoords(ped, 0.0, Config.PlaceDistance, 0.0)

    -- 1 = Map, 2 = Fahrzeuge, 16 = Objekte
    if probe(pedCoords, target, 1 + 2 + 16, ped) then return end

    local hit, ground = probe(target, vector3(target.x, target.y, target.z - 2.0), 1 + 16, ped)

    return hit and ground or nil
end

local function removeBoeller(id)
    local boeller = active[id]
    if not boeller then return end

    active[id] = nil

    if boeller.smoke then StopParticleFxLooped(boeller.smoke, false) end
    if boeller.object and DoesEntityExist(boeller.object) then DeleteEntity(boeller.object) end
end

local function createObject(id, model, coords)
    local hash = joaat(model)

    if not loadModel(hash) then
        return print(('^3[matris_feuerwerk] Prop "%s" konnte nicht geladen werden^0'):format(model))
    end

    -- Kann während des Ladens bereits hochgegangen sein
    if active[id] then
        local min = GetModelDimensions(hash)
        local object = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z - min.z, false, false, false)

        FreezeEntityPosition(object, true)
        SetEntityInvincible(object, true)
        active[id].object = object
    end

    SetModelAsNoLongerNeeded(hash)
end

local function runSmoke(id, scale, coords)
    if not loadPtfx(Config.Smoke.dict) then return end

    while active[id] do
        local smoke = active[id].smoke

        -- Startet den Rauch auch für Spieler, die erst später in die Nähe kommen
        if isInRange(coords) and (not smoke or not DoesParticleFxLoopedExist(smoke)) then
            UseParticleFxAsset(Config.Smoke.dict)

            active[id].smoke = StartParticleFxLoopedAtCoord(Config.Smoke.name, coords.x, coords.y, coords.z + 0.05,
                0.0, 0.0, 0.0, scale, false, false, false, false)
        end

        Wait(250)
    end
end

local function playShot(effect, coords)
    local weapon = joaat(effect.weapon)
    if not isInRange(coords) or not loadWeapon(weapon) then return end

    -- Schuss mit 0 Schaden senkrecht in den Boden
    ShootSingleBulletBetweenCoords(coords.x, coords.y, coords.z + 0.3, coords.x, coords.y, coords.z - 0.2,
        0, true, weapon, 0, true, false, -1.0)
end

local function playOrbital(coords)
    if not isInRange(coords) then return end

    PlaySoundFromCoord(-1, 'DLC_XM_Explosions_Orbital_Cannon', coords.x, coords.y, coords.z, 0, false, 0, false)

    if loadPtfx('scr_xm_orbital') then
        UseParticleFxAsset('scr_xm_orbital')
        StartParticleFxNonLoopedAtCoord('scr_xm_orbital_blast', coords.x, coords.y, coords.z,
            0.0, 0.0, 0.0, 1.0, false, false, false)
        RemoveNamedPtfxAsset('scr_xm_orbital')
    end
end

RegisterNetEvent('matris_feuerwerk:placed', function(id, name, coords)
    local data = Config.Boeller[name]
    if not data then return end

    active[id] = {}

    CreateThread(function() createObject(id, data.prop, coords) end)
    CreateThread(function() runSmoke(id, data.smokeScale, coords) end)
end)

RegisterNetEvent('matris_feuerwerk:removed', removeBoeller)

---isExecutor: Explosionen synchronisiert GTA selbst, deshalb löst sie nur ein einziger Client aus.
RegisterNetEvent('matris_feuerwerk:explode', function(id, name, coords, isExecutor, isOwner)
    removeBoeller(id)

    local data = Config.Boeller[name]
    if not data then return end

    local effect = data.effect

    if effect.type == 'shot' then
        return playShot(effect, coords)
    end

    if isExecutor then
        local z = coords.z + 0.2

        if isOwner then
            AddOwnedExplosion(PlayerPedId(), coords.x, coords.y, z, effect.id, effect.damage, true, false, effect.shake)
        else
            AddExplosion(coords.x, coords.y, z, effect.id, effect.damage, true, false, effect.shake)
        end
    end

    if effect.orbital then playOrbital(coords) end
end)

local function placeBoeller(name)
    local ped = PlayerPedId()

    if IsPedInAnyVehicle(ped, true) then
        return ESX.ShowNotification(Config.Text.in_vehicle, 'error')
    end

    if IsEntityInWater(ped) then
        return ESX.ShowNotification(Config.Text.in_water, 'error')
    end

    local coords = getPlaceCoords(ped)

    if not coords then
        return ESX.ShowNotification(Config.Text.no_space, 'error')
    end

    -- Waffe wegstecken, sonst passt das Emote nicht
    TriggerEvent('ox_inventory:disarm', true)

    local finished = lib.progressBar({
        duration = Config.PlaceTime,
        label = Config.Text.placing,
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { scenario = Config.PlaceScenario }
    })

    if not finished then
        return ESX.ShowNotification(Config.Text.cancelled, 'error')
    end

    if lib.callback.await('matris_feuerwerk:place', false, name, coords) then
        ESX.ShowNotification(Config.Text.placed, 'success')
    else
        ESX.ShowNotification(Config.Text.failed, 'error')
    end
end

---Wird von ox_inventory beim Benutzen aufgerufen (client.export in data/items.lua)
exports('useBoeller', function(item)
    if busy or not Config.Boeller[item.name] then return end

    busy = true
    local ok, err = pcall(placeBoeller, item.name)
    busy = false

    if not ok then print(('^1[matris_feuerwerk] %s^0'):format(err)) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for id in pairs(active) do
        removeBoeller(id)
    end
end)
