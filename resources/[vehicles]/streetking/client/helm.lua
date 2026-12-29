-- Helm auf der Sitzbank (Fahrzeug-Extra 1).
-- Im Spiel:  /helm  schaltet um,  /helm an  und  /helm aus  setzen fest. Taste frei belegbar unter Einstellungen > Tastenbelegung > FiveM.
-- Aus anderen Ressourcen (Client):  exports.streetking:SetHelm(fahrzeug, true|false)   exports.streetking:HasHelm(fahrzeug)
local MODEL = `streetking`
local EXTRA = 1
local AUTO = true            -- Helm beim Aufsteigen ausblenden und nach dem Absteigen wieder hinlegen
local REACH = 4.0            -- Meter, bis zu denen man den Helm im Stehen schalten kann

local hidden = nil           -- Fahrzeug, dessen Helm die Automatik ausgeblendet hat

local function isKing(veh)
    return veh and veh ~= 0 and DoesEntityExist(veh) and GetEntityModel(veh) == MODEL
end

local function hasHelm(veh)
    return isKing(veh) and IsVehicleExtraTurnedOn(veh, EXTRA) and true or false
end

-- Nur wer das Fahrzeug steuert, darf schalten; GTA gleicht das Extra dann mit den anderen Spielern ab.
local function control(veh, ms)
    local till = GetGameTimer() + ms
    while not NetworkHasControlOfEntity(veh) do
        if GetGameTimer() >= till then return false end
        NetworkRequestControlOfEntity(veh)
        Wait(20)
        if not DoesEntityExist(veh) then return false end
    end
    return true
end

local function apply(veh, on, ms)
    if not isKing(veh) then return false, 'Das ist keine StreetKing.' end
    if hasHelm(veh) == on then return true end
    if not control(veh, ms or 1500) then return false, 'Keine Kontrolle ueber das Fahrzeug.' end
    SetVehicleAutoRepairDisabled(veh, true)      -- sonst repariert das Umschalten die Maschine
    SetVehicleExtra(veh, EXTRA, not on)          -- dritter Wert: true = ausblenden
    SetVehicleAutoRepairDisabled(veh, false)
    return true
end

local function setHelm(veh, on)
    if hidden == veh then hidden = nil end       -- von Hand gesetzt: Automatik mischt sich nicht mehr ein
    return apply(veh, on and true or false)
end
exports('SetHelm', setHelm)
exports('HasHelm', hasHelm)

local function say(t)
    TriggerEvent('chat:addMessage', { color = { 200, 60, 50 }, args = { 'StreetKing', t } })
end

local function target()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then return isKing(veh) and veh or nil end
    local pos, best, dist = GetEntityCoords(ped), nil, REACH
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if GetEntityModel(v) == MODEL then
            local d = #(GetEntityCoords(v) - pos)
            if d < dist then best, dist = v, d end
        end
    end
    return best
end

RegisterCommand('helm', function(_, args)
    local veh = target()
    if not veh then return say('Setz dich auf die StreetKing oder stell dich daneben.') end
    local a, on = tostring(args[1] or ''):lower(), nil
    if a == 'an' or a == 'on' then on = true
    elseif a == 'aus' or a == 'off' then on = false
    elseif a == '' then on = not hasHelm(veh)
    else return say('/helm [an|aus]') end
    local ok, err = setHelm(veh, on)
    say(ok and (on and 'Helm liegt auf der Sitzbank.' or 'Helm ist weg.') or err)
end, false)
RegisterKeyMapping('helm', 'StreetKing: Helm auf der Sitzbank an/aus', 'keyboard', '')

-- Fahrersitz: sobald man aufsteigt, waere der Helm im Weg
local function mounting(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then
        return GetPedInVehicleSeat(veh, -1) == ped and veh or nil
    end
    veh = GetVehiclePedIsEntering(ped)
    if veh ~= 0 and GetSeatPedIsTryingToEnter(ped) == -1 then return veh end
end

if AUTO then
    CreateThread(function()
        local was = nil
        while true do
            local veh = mounting(PlayerPedId())
            if veh and not isKing(veh) then veh = nil end
            if veh ~= was then
                if was and hidden == was then
                    if DoesEntityExist(was) then apply(was, true) end
                    hidden = nil
                end
                if veh and hasHelm(veh) then
                    if apply(veh, false) then
                        hidden = veh
                    else
                        veh = nil                -- noch keine Kontrolle: im naechsten Durchlauf erneut versuchen
                    end
                end
                was = veh
            end
            Wait(was and 200 or 300)
        end
    end)

    AddEventHandler('onResourceStop', function(name)
        if name == GetCurrentResourceName() and hidden and isKing(hidden) and NetworkHasControlOfEntity(hidden) then
            SetVehicleExtra(hidden, EXTRA, false)
        end
    end)
end
