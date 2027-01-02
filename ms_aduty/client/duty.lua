-- Admin-Dienst auf dem Client: Godmode und Aufräumen am Ende

Duty = { active = false, frozen = {} } -- frozen[Server-ID] = true, nur für die Anzeige im Target

local FLY_THROUGH_WINDSCREEN = 32

local function setGodmode(state)
    local ped, player = PlayerPedId(), PlayerId()
    SetEntityInvincible(ped, state)
    SetPlayerInvincible(player, state)
    SetEntityProofs(ped, state, state, state, state, state, state, state, state) -- auch Sturz und Ertrinken

    -- Ohne Ragdoll landet die Figur aus jeder Höhe auf den Beinen oder rollt sich ab
    SetPedCanRagdoll(ped, not state)
    SetPedCanBeKnockedOffVehicle(ped, state and 1 or 0)
    SetPedConfigFlag(ped, FLY_THROUGH_WINDSCREEN, not state)

    -- Hunger und Durst ziehen Leben ab, ohne dass der Schutz oben greift
    if state and not IsPedDeadOrDying(ped, true) and GetEntityHealth(ped) < GetEntityMaxHealth(ped) then
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
    end
end

local function start()
    if Duty.active then return end
    Duty.active = true

    -- Immer wieder setzen: andere Scripts schalten es aus, und nach einem Skinwechsel ist die Figur neu
    CreateThread(function()
        while Duty.active do
            setGodmode(true)
            Wait(100)
        end
    end)
end

function Duty.Stop()
    if not Duty.active then return end
    Duty.active, Duty.frozen = false, {}
    setGodmode(false)
    Blips.Set(false)
    Names.Set(false)
    UI.Close()
    Outfits.Restore()
end

-- Mitten im Fall oder in voller Fahrt wäre der Admin ohne Godmode sofort tot
function Duty.CanStop()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 then return GetEntitySpeed(vehicle) < 1.0 and GetEntityHeightAboveGround(vehicle) < 3.0 end
    return IsPedSwimming(ped) or not IsPedFalling(ped) and GetEntityHeightAboveGround(ped) < 3.0
end

RegisterNetEvent('ms_aduty:duty', function(state, frozen)
    if not state then
        Duty.Stop()
        return ESX.ShowNotification(Config.Texts.duty_end)
    end
    start()
    for _, id in ipairs(frozen) do Duty.frozen[id] = true end
    ESX.ShowNotification(Config.Texts.duty_start)
end)

RegisterNetEvent('ms_aduty:frozen', function(id, state)
    Duty.frozen[id] = state or nil
end)

-- ---------------------------------------------------------------------------
-- ox_target
-- ---------------------------------------------------------------------------
local function idOf(ped)
    return GetPlayerServerId(NetworkGetPlayerIndexFromPed(ped))
end

local function addTarget()
    if GetResourceState('ox_target') ~= 'started' then return end

    local function option(name, label, icon, freeze)
        return {
            name = 'ms_aduty:' .. name, label = label, icon = icon, distance = 2.5,
            canInteract = function(entity)
                return Duty.active and (Duty.frozen[idOf(entity)] == true) ~= freeze
            end,
            onSelect = function(data)
                TriggerServerEvent('ms_aduty:freeze', idOf(data.entity), freeze)
            end,
        }
    end
    exports.ox_target:addGlobalPlayer({
        option('freeze', Config.Texts.freeze, 'fa-solid fa-lock', true),
        option('unfreeze', Config.Texts.unfreeze, 'fa-solid fa-lock-open', false),
    })
end

addTarget()
AddEventHandler('onClientResourceStart', function(name)
    if name == 'ox_target' then addTarget() end
end)
