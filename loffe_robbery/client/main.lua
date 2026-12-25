ESX = nil
Stores = {}   -- [id] = Ladendaten vom Server
States = {}   -- [id] = { robbed, dead, safe }
CreatorOpen = false

local SPAWN_DISTANCE = 60.0
local DESPAWN_DISTANCE = 80.0

local peds = {}      -- [id] = Verkäufer (nur lokal vorhanden)
local safes = {}     -- [id] = Tresor-Prop
local blips = {}
local bags = {}      -- [id] = Geldtasche
local swaps = {}     -- [id] = ausgetauschtes Kassenmodell
local shows = {}     -- [id] = Nummer des laufenden Ablaufs, damit alte Abläufe abbrechen
local threatening = false
local quietUntil = 0 -- unterdrückt den Spruch "schon ausgeraubt" direkt nach dem eigenen Überfall

---------------------------------------------------------------------------
-- Hilfsfunktionen (auch von safe.lua und creator.lua benutzt)
---------------------------------------------------------------------------

function LoadModel(model)
    local hash = type(model) == 'string' and joaat(model) or model
    if not IsModelInCdimage(hash) then
        print(('[loffe_robbery] Modell %s gibt es nicht'):format(model))
        return nil
    end
    local timeout = GetGameTimer() + 10000
    RequestModel(hash)
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return nil end
        Wait(0)
    end
    return hash
end

function LoadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    local timeout = GetGameTimer() + 10000
    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    return true
end

function DrawText3D(coords, text)
    local onScreen, x, y = GetScreenCoordFromWorldCoord(coords.x, coords.y, coords.z)
    if not onScreen then return end
    SetTextScale(0.4, 0.4)
    SetTextFont(4)
    SetTextProportional(true)
    SetTextCentre(true)
    SetTextColour(255, 255, 255, 255)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

function ShowHelp(text)
    AddTextEntry('loffe_robbery_help', text)
    DisplayHelpTextThisFrame('loffe_robbery_help', false)
end

function Notify(text)
    ESX.ShowNotification(text)
end

-- JSON macht aus 90.0 eine 90. Natives brauchen aber echte Kommazahlen.
function ToVector(pos)
    return vector3(pos.x + 0.0, pos.y + 0.0, pos.z + 0.0)
end

local function showTextFor(ms, text)
    local stop = GetGameTimer() + ms
    while GetGameTimer() < stop do
        DrawText3D(GetOffsetFromEntityInWorldCoords(PlayerPedId(), 0.0, 1.5, 0.4), text)
        Wait(0)
    end
end

local function isAlive(id)
    local ped = peds[id]
    return ped and DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true)
end

---------------------------------------------------------------------------
-- Verkäufer, Tresor, Kasse und Blip
---------------------------------------------------------------------------

local function deleteEntity(entity)
    if entity and DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end

local function spawnPed(store)
    local hash = LoadModel(Config.Shopkeeper)
    if not hash or Stores[store.id] ~= store then return end

    local ped = CreatePed(4, hash, store.ped.x + 0.0, store.ped.y + 0.0, store.ped.z + 0.0, store.ped.h + 0.0, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityHeading(ped, store.ped.h + 0.0)
    SetPedHearingRange(ped, 0.0)
    SetPedSeeingRange(ped, 0.0)
    SetPedAlertness(ped, 0)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true) -- bis der Boden geladen ist
    peds[store.id] = ped
end

local function spawnSafe(store)
    local hash = LoadModel(store.safe.model)
    if not hash or Stores[store.id] ~= store then return end

    local coords = ToVector(store.safe)
    local object = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetEntityAsMissionEntity(object, true, true)
    SetEntityHeading(object, store.safe.h + 0.0)
    FreezeEntityPosition(object, true)
    safes[store.id] = object
end

local function repairRegister(id)
    local swap = swaps[id]
    if not swap then return end
    swaps[id] = nil
    CreateModelSwap(swap.coords.x, swap.coords.y, swap.coords.z, 0.5, swap.broken, swap.model, false)
end

local function breakRegister(id)
    local store = Stores[id]
    local coords, model

    if store.register then
        coords, model = ToVector(store.register), store.register.model
    else -- alte Läden ohne ausgewählte Kasse: nächste Kasse beim Verkäufer
        local pedCoords = ToVector(store.ped)
        local object = GetClosestObjectOfType(pedCoords.x, pedCoords.y, pedCoords.z, 5.0, joaat('prop_till_01'), false, false, false)
        if object == 0 then return end
        coords, model = GetEntityCoords(object), joaat('prop_till_01')
    end

    for intact, broken in pairs(Config.Registers) do
        if broken and joaat(intact) == model and IsModelInCdimage(joaat(broken)) then
            CreateModelSwap(coords.x, coords.y, coords.z, 0.5, model, joaat(broken), false)
            swaps[id] = { coords = coords, model = model, broken = joaat(broken) }
        end
    end
end

local function removeBag(id)
    deleteEntity(bags[id])
    bags[id] = nil
end

local function despawn(id)
    shows[id] = (shows[id] or 0) + 1
    deleteEntity(peds[id])
    deleteEntity(safes[id])
    peds[id], safes[id] = nil, nil
    removeBag(id)
end

local function createBlip(store)
    if not store.blip then return end
    local blip = AddBlipForCoord(store.ped.x + 0.0, store.ped.y + 0.0, store.ped.z + 0.0)
    SetBlipSprite(blip, 156)
    SetBlipColour(blip, 40)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(store.name)
    EndTextCommandSetBlipName(blip)
    blips[store.id] = blip
end

local function setStore(id, store, state)
    despawn(id)
    repairRegister(id)
    if blips[id] then
        RemoveBlip(blips[id])
        blips[id] = nil
    end
    if CancelMinigame then CancelMinigame(id) end

    Stores[id] = store or nil
    States[id] = state or nil
    if store then createBlip(store) end
end

RegisterNetEvent('loffe_robbery:storeChanged', function(id, store, state)
    if ESX then setStore(id, store, state) end
end)

RegisterNetEvent('loffe_robbery:state', function(id, state)
    if not Stores[id] then return end
    States[id] = state
    if state.dead and isAlive(id) then
        FreezeEntityPosition(peds[id], false)
        SetEntityHealth(peds[id], 0)
    end
end)

RegisterNetEvent('loffe_robbery:reset', function(id, state)
    if not Stores[id] then return end
    CancelMinigame(id)
    despawn(id)
    repairRegister(id)
    States[id] = state
end)

RegisterNetEvent('loffe_robbery:notify', function(text)
    if ESX then Notify(text) end
end)

---------------------------------------------------------------------------
-- Ablauf des Überfalls
---------------------------------------------------------------------------

local function dropBag(id, bag)
    DetachEntity(bag, true, false)
    Wait(75)
    if not DoesEntityExist(bag) then return end
    SetEntityHeading(bag, Stores[id].ped.h + 0.0)
    ApplyForceToEntity(bag, 3, 0.0, 50.0, 0.0, 0.0, 0.0, 0.0, 0, true, true, false, false, true)

    CreateThread(function()
        local played = false
        while bags[id] == bag and DoesEntityExist(bag) do
            local wait = 100
            if #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(bag)) <= 1.5 then
                if not played then
                    PlaySoundFrontend(-1, 'ROBBERY_MONEY_TOTAL', 'HUD_FRONTEND_CUSTOM_SOUNDSET', true)
                    played = true
                end
                TriggerServerEvent('loffe_robbery:pickUp', id)
                wait = 1000 -- der Server löscht die Tasche, sobald er das Geld ausgezahlt hat
            end
            Wait(wait)
        end
    end)
end

RegisterNetEvent('loffe_robbery:rob', function(id)
    if not isAlive(id) then return end -- Laden ist bei diesem Spieler nicht geladen

    shows[id] = (shows[id] or 0) + 1
    local show, ped, store = shows[id], peds[id], Stores[id]
    -- Wartet und meldet, ob der Ablauf noch gültig ist
    local function waitFor(ms)
        local stop = GetGameTimer() + ms
        while GetGameTimer() < stop do
            if shows[id] ~= show or not isAlive(id) then return false end
            Wait(0)
        end
        return shows[id] == show
    end

    FreezeEntityPosition(ped, false)
    SetEntityCoords(ped, store.ped.x + 0.0, store.ped.y + 0.0, store.ped.z + 0.0, false, false, false, false)
    SetEntityHeading(ped, store.ped.h + 0.0)
    if not LoadDict('mp_am_hold_up') then return end
    TaskPlayAnim(ped, 'mp_am_hold_up', 'holdup_victim_20s', 8.0, -8.0, -1, 2, 0.0, false, false, false)

    if not waitFor(10800) then return end
    breakRegister(id)
    if not waitFor(200) then return end

    local hash = LoadModel('prop_poly_bag_01')
    if hash and shows[id] == show and isAlive(id) then
        local coords = GetEntityCoords(ped)
        local bag = CreateObject(hash, coords.x, coords.y, coords.z, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        AttachEntityToEntity(bag, ped, GetPedBoneIndex(ped, 60309), 0.1, -0.11, 0.08, 0.0, -75.0, -75.0, true, true, false, false, 2, true)
        bags[id] = bag

        if not waitFor(10000) then
            if bags[id] == bag then removeBag(id) end
            return
        end
        dropBag(id, bag)
    end

    if not isAlive(id) or shows[id] ~= show then return end
    TaskPlayAnim(ped, 'mp_am_hold_up', 'cower_intro', 8.0, -8.0, -1, 0, 0.0, false, false, false)
    if not waitFor(2500) then return end
    TaskPlayAnim(ped, 'mp_am_hold_up', 'cower_loop', 8.0, -8.0, -1, 1, 0.0, false, false, false)
    if waitFor(120000) then ClearPedTasks(ped) end
end)

RegisterNetEvent('loffe_robbery:removePickup', function(id)
    removeBag(id)
end)

RegisterNetEvent('loffe_robbery:msgPolice', function(id, robber)
    local store = Stores[id]
    if not store then return end

    -- Nur wenn der Täter in Reichweite geladen ist, gibt es ein echtes Foto
    local player = GetPlayerFromServerId(robber)
    local mugshot, texture
    if player ~= -1 and DoesEntityExist(GetPlayerPed(player)) then
        mugshot, texture = ESX.Game.GetPedMugshot(GetPlayerPed(player))
    end
    ESX.ShowAdvancedNotification(store.name, T('robbery'), T('cop_msg'), texture or 'CHAR_CALL911', 4)
    if mugshot then UnregisterPedheadshot(mugshot) end

    local stop = GetGameTimer() + 15000
    while GetGameTimer() < stop do
        ShowHelp(('~INPUT_CONTEXT~ %s~n~~INPUT_FRONTEND_RRIGHT~ %s'):format(T('set_waypoint'), T('hide_box')))
        if IsControlJustPressed(0, 38) then
            SetNewWaypoint(store.ped.x + 0.0, store.ped.y + 0.0)
            return
        elseif IsControlJustPressed(0, 194) then
            return
        end
        Wait(0)
    end
end)

-- Einschüchtern: Der Balken füllt sich schneller, wenn man zielt oder schießt
local function threaten(id)
    local ped = peds[id]
    local dict, anim = 'missheist_agency2ahands_up', 'handsup_anxious'
    if LoadDict(dict) then
        TaskPlayAnim(ped, dict, anim, 8.0, -8.0, -1, 1, 0.0, false, false, false)
    end

    local scared = 0
    while scared < 100 do
        local me = PlayerPedId()
        if not isAlive(id) or peds[id] ~= ped or States[id].robbed or IsPedDeadOrDying(me, true) then return end
        if #(GetEntityCoords(me) - GetEntityCoords(ped)) > 7.5 then
            ClearPedTasks(ped)
            showTextFor(5000, T('walked_too_far'))
            return
        end

        local step, speed = 600, 1.0
        if IsPlayerFreeAiming(PlayerId()) then step, speed = 250, 1.3 end
        local _, ammo = GetAmmoInClip(me, GetSelectedPedWeapon(me))
        if IsPedArmed(me, 4) and ammo > 0 and IsControlPressed(0, 24) then step, speed = 50, 1.7 end
        SetEntityAnimSpeed(ped, dict, anim, speed)

        local stop = GetGameTimer() + step
        while GetGameTimer() < stop do
            DrawRect(0.5, 0.5, 0.2, 0.03, 75, 75, 75, 200)
            DrawRect(0.5, 0.5, scared / 500, 0.03, 0, 221, 255, 200)
            Wait(0)
        end
        scared = scared + 1
    end

    if isAlive(id) then
        quietUntil = GetGameTimer() + 30000
        TriggerServerEvent('loffe_robbery:rob', id)
    end
end

local function aimAt(id)
    local result
    ESX.TriggerServerCallback('loffe_robbery:canRob', function(answer) result = answer end, id)
    local timeout = GetGameTimer() + 5000
    while result == nil and GetGameTimer() < timeout do Wait(0) end

    if result == 'ok' then
        threaten(id)
    elseif result == 'no_cops' then
        showTextFor(5000, T('no_cops'))
    elseif result == 'robbed' and GetGameTimer() > quietUntil then
        local stop = GetGameTimer() + 5000
        while GetGameTimer() < stop and isAlive(id) do
            local coords = GetEntityCoords(peds[id])
            DrawText3D(vector3(coords.x, coords.y, coords.z + 1.0), ('~g~*%s* ~w~%s'):format(T('shopkeeper'), T('robbed')))
            Wait(0)
        end
    else
        Wait(2000)
    end
end

---------------------------------------------------------------------------
-- Schleifen
---------------------------------------------------------------------------

CreateThread(function()
    while not ESX do
        ESX = GetESX()
        Wait(100)
    end
    while not (ESX.GetPlayerData() or {}).job do Wait(100) end

    local loaded = false
    ESX.TriggerServerCallback('loffe_robbery:getStores', function(list)
        for _, entry in ipairs(list) do setStore(entry.store.id, entry.store, entry.state) end
        loaded = true
    end)
    while not loaded do Wait(100) end

    -- Läden in der Nähe laden, entfernte entladen, tote Verkäufer melden
    CreateThread(function()
        while true do
            local coords = GetEntityCoords(PlayerPedId())
            local ids = {}
            for id in pairs(Stores) do ids[#ids + 1] = id end

            for _, id in ipairs(ids) do
                local store = Stores[id]
                local distance = store and #(coords - ToVector(store.ped))
                if store and distance < SPAWN_DISTANCE then
                    if not peds[id] and not States[id].dead then spawnPed(store) end
                    if store.safe and not safes[id] and Stores[id] == store then spawnSafe(store) end

                    local ped = peds[id]
                    if ped and distance < 25.0 and HasCollisionLoadedAroundEntity(ped) then
                        FreezeEntityPosition(ped, false)
                    end
                    if ped and States[id] and not States[id].dead and DoesEntityExist(ped) and IsPedDeadOrDying(ped, true) then
                        TriggerServerEvent('loffe_robbery:pedDead', id)
                    end
                elseif store and distance > DESPAWN_DISTANCE and (peds[id] or safes[id]) then
                    despawn(id)
                end
            end
            Wait(1000)
        end
    end)

    while true do
        local wait = 250
        local me = PlayerPedId()
        if not threatening and not CreatorOpen and IsPedArmed(me, 7) then
            local coords = GetEntityCoords(me)
            for id, ped in pairs(peds) do
                if isAlive(id) and #(coords - GetEntityCoords(ped)) <= 5.0 then
                    wait = 0
                    if IsPlayerFreeAiming(PlayerId()) and HasEntityClearLosToEntityInFront(me, ped) then
                        threatening = true
                        aimAt(id)
                        threatening = false
                        break
                    end
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for id in pairs(Stores) do
        despawn(id)
        repairRegister(id)
    end
end)
