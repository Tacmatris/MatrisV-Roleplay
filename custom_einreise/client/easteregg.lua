--[[
    custom_einreise – Easter Egg: Mechaniker Benno
    Wer die illegale Einreise in Pablos Auto beendet, kann damit zu Benno fahren. Benno meldet das Auto
    gegen Config.Benno.Price (Bankkonto) auf den Spieler an und stellt es in seine Garage – danach geht die
    Fahrt einfach weiter. Benno erscheint nur für Spieler, die so ein Auto haben.
]]

EasterEgg = { netId = nil, done = false, busy = false, point = nil, ped = nil, blip = nil, prompt = false, expiresAt = 0, expired = false }

local function showPrompt(state)
    if EasterEgg.prompt == state then return end
    EasterEgg.prompt = state
    local cfg = Config.Benno
    if state then
        lib.showTextUI(('[%s] %s'):format(cfg.KeyLabel, cfg.Lines.Prompt:format(cfg.Price)), { icon = 'wrench' })
    else
        lib.hideTextUI()
    end
end

-- Pablos Auto des Spielers (nil, wenn es nicht mehr existiert)
local function eggVehicle()
    local netId = EasterEgg.netId
    if not netId or not NetworkDoesNetworkIdExist(netId) then return nil end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return nil end
    return vehicle
end

local function isEggVehicle(vehicle)
    return vehicle and vehicle ~= 0 and vehicle == eggVehicle()
end

local function registerVehicle(vehicle)
    local cfg = Config.Benno
    if EasterEgg.busy or EasterEgg.done or not isEggVehicle(vehicle) then return end
    EasterEgg.busy = true
    showPrompt(false)

    local answer = lib.alertDialog({
        header = 'Benno – Fahrzeug anmelden',
        content = cfg.Lines.Confirm:format(cfg.Price),
        centered = true,
        cancel = true,
        labels = { confirm = ('Für %s$ anmelden'):format(cfg.Price), cancel = 'Abbrechen' },
    })
    if answer ~= 'confirm' or not DoesEntityExist(vehicle) then
        EasterEgg.busy = false
        return
    end

    local props = lib.getVehicleProperties(vehicle)
    local response = lib.callback.await('custom_einreise:server:bennoRegister', false, EasterEgg.netId, props)
    if response and response.ok then
        EasterEgg.done = true
        if response.plate and DoesEntityExist(vehicle) then
            SetVehicleNumberPlateText(vehicle, response.plate)
            pcall(Config.GiveVehicleKeys, vehicle, response.plate, 'owned')
        end
        if EasterEgg.ped and DoesEntityExist(EasterEgg.ped) then
            PlayPedAmbientSpeechNative(EasterEgg.ped, 'GENERIC_THANKS', 'SPEECH_PARAMS_FORCE')
        end
        Utils.Subtitle(cfg.Lines.Done:format(response.plate or ''), 8000)
        if response.test then
            Utils.Notify('Testlauf: Anmeldung nur simuliert (kein Geld abgebucht, nichts gespeichert).', 'inform')
        end
    elseif response and response.reason == 'money' then
        Utils.Subtitle(cfg.Lines.NoMoney:format(cfg.Price), 6000)
    elseif response and response.reason == 'already' then
        EasterEgg.done = true
    elseif response and response.reason == 'expired' then
        EasterEgg.expired = true
        Utils.Subtitle(cfg.Lines.Expired, 5000)
    else
        Utils.Subtitle(cfg.Lines.Failed, 6000)
    end
    EasterEgg.busy = false
end

local function removeBenno()
    showPrompt(false)
    if EasterEgg.ped then
        if DoesEntityExist(EasterEgg.ped) then
            exports.ox_target:removeLocalEntity(EasterEgg.ped, 'custom_einreise_benno')
            Utils.DeleteEntity(EasterEgg.ped)
        end
        EasterEgg.ped = nil
    end
end

local function spawnBenno()
    local cfg = Config.Benno
    if EasterEgg.ped and DoesEntityExist(EasterEgg.ped) then return end
    local c = cfg.Coords
    RequestCollisionAtCoord(c.x, c.y, c.z)
    local hash = Utils.LoadModel(cfg.Model)
    if not hash then return end
    local ped = CreatePed(4, hash, c.x, c.y, c.z - 1.0, c.w + 0.0, false, true)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return end
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    SetPedCanRagdollFromPlayerImpact(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, cfg.Scenario, 0, true)
    EasterEgg.ped = ped

    -- Zu Fuß: Benno direkt ansprechen, solange Pablos Auto in der Nähe steht
    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'custom_einreise_benno',
            label = ('Pablos Auto anmelden (%s$)'):format(cfg.Price),
            icon = 'fa-solid fa-wrench',
            distance = 2.5,
            canInteract = function()
                if EasterEgg.done or EasterEgg.busy or EasterEgg.expired then return false end
                local vehicle = eggVehicle()
                return vehicle ~= nil and #(GetEntityCoords(vehicle) - vector3(c.x, c.y, c.z)) < cfg.InteractDistance + 12.0
            end,
            onSelect = function()
                local vehicle = eggVehicle()
                if vehicle then CreateThread(function() registerVehicle(vehicle) end) end
            end,
        },
    })
end

-- Nach Ablauf der Wartezeit: Benno geht weg (falls man ihn gerade sieht) und verschwindet für immer
local function retireBenno()
    EasterEgg.expired = true
    showPrompt(false)
    if EasterEgg.point then
        EasterEgg.point:remove()
        EasterEgg.point = nil
    end
    if EasterEgg.blip and DoesBlipExist(EasterEgg.blip) then RemoveBlip(EasterEgg.blip) end
    EasterEgg.blip = nil

    local ped = EasterEgg.ped
    if not ped or not DoesEntityExist(ped) then
        EasterEgg.ped = nil
        return
    end
    exports.ox_target:removeLocalEntity(ped, 'custom_einreise_benno')
    EasterEgg.ped = nil
    CreateThread(function()
        FreezeEntityPosition(ped, false)
        ClearPedTasks(ped)
        TaskWanderStandard(ped, 10.0, 10)
        Wait(12000)
        for alpha = 255, 0, -15 do
            if not DoesEntityExist(ped) then return end
            SetEntityAlpha(ped, alpha, false)
            Wait(50)
        end
        Utils.DeleteEntity(ped)
    end)
end

-- Wird nach dem Abschluss der illegalen Einreise mit dem Netzwerk-ID von Pablos Auto aufgerufen
function EasterEgg.Start(netId)
    local cfg = Config.Benno
    if not cfg.Enabled or type(netId) ~= 'number' then return end
    EasterEgg.netId, EasterEgg.done, EasterEgg.busy, EasterEgg.expired = netId, false, false, false
    EasterEgg.expiresAt = GetGameTimer() + (cfg.AvailableFor or 600000)
    if EasterEgg.point then return end

    -- Benno wartet höchstens AvailableFor (Standard 10 Minuten)
    CreateThread(function()
        while not EasterEgg.expired do
            if GetGameTimer() >= EasterEgg.expiresAt and not EasterEgg.busy then
                retireBenno()
                break
            end
            Wait(1000)
        end
    end)

    local c = cfg.Coords
    if cfg.Blip and cfg.Blip.Enabled then
        local blip = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(blip, cfg.Blip.Sprite)
        SetBlipColour(blip, cfg.Blip.Color)
        SetBlipScale(blip, cfg.Blip.Scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(cfg.Blip.Label)
        EndTextCommandSetBlipName(blip)
        EasterEgg.blip = blip
    end

    EasterEgg.point = lib.points.new({
        coords = vector3(c.x, c.y, c.z),
        distance = cfg.SpawnDistance,
        onEnter = spawnBenno,
        onExit = removeBenno,
        nearby = function(point)
            if EasterEgg.done or EasterEgg.busy or EasterEgg.expired then
                showPrompt(false)
                return
            end
            local ped = PlayerPedId()
            local vehicle = GetVehiclePedIsIn(ped, false)
            local inEggCar = vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == ped and isEggVehicle(vehicle)
            if inEggCar and point.currentDistance <= cfg.InteractDistance then
                showPrompt(true)
                if IsControlJustReleased(0, cfg.Key) then
                    CreateThread(function() registerVehicle(vehicle) end)
                end
            else
                showPrompt(false)
            end
        end,
    })
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeBenno()
    if EasterEgg.blip and DoesBlipExist(EasterEgg.blip) then RemoveBlip(EasterEgg.blip) end
end)
