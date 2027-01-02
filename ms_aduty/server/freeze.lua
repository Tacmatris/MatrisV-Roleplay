-- Spieler einfrieren und freilassen

Freeze = {}

local MAX_DISTANCE = 5.0 -- im Target sind es 2,5 Meter, der Rest ist Spielraum für Verzögerung

local frozen = {} -- [src] = true
local T = Config.Texts

local function tellAdmins(event, ...)
    for admin in pairs(Duty.Players()) do TriggerClientEvent(event, admin, ...) end
end

function Freeze.Has(src)
    return frozen[src] == true
end

function Freeze.List()
    local list = {}
    for src in pairs(frozen) do list[#list + 1] = src end
    return list
end

function Freeze.Set(admin, target)
    if frozen[target] then return end
    frozen[target] = true
    TriggerClientEvent('ms_aduty:freeze', target)
    tellAdmins('ms_aduty:frozen', target, true)
    Notify(admin, T.admin_frozen:format(PlayerLabel(target), Config.UnfreezeCommand, target))
end

function Freeze.Release(target)
    if not frozen[target] then return false end
    frozen[target] = nil
    TriggerClientEvent('ms_aduty:unfreeze', target)
    tellAdmins('ms_aduty:frozen', target, false)
    return true
end

-- Nur Admins im Dienst können freilassen. Geht der letzte, käme sonst niemand mehr los.
Duty.OnEnd(function()
    if next(Duty.Players()) then return end
    for target in pairs(frozen) do Freeze.Release(target) end
end)

RegisterNetEvent('ms_aduty:freeze', function(target, state)
    local src = source
    if not Duty.Allowed(src, 'freeze') then return end

    target = tonumber(target)
    if not target or target == src or not GetPlayerName(target) then return end

    if state ~= true then
        if Freeze.Release(target) then Notify(src, T.admin_unfrozen:format(PlayerLabel(target))) end
        return
    end

    if Duty.Has(target) then return Notify(src, T.freeze_admin) end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(target))) > MAX_DISTANCE then
        return Notify(src, T.freeze_far)
    end
    Pursuit.Forget(target)
    Freeze.Set(src, target)
end)

-- Geht auch in der Server-Konsole
RegisterCommand(Config.UnfreezeCommand, function(src, args)
    local function answer(text)
        if src == 0 then print('[ms_aduty] ' .. text) else Notify(src, text) end
    end
    if src ~= 0 then
        if not Duty.IsAdmin(src) then return answer(T.no_permission) end
        if not Duty.Has(src) then return answer(T.duty_first:format(Config.Command)) end
    end

    local target = tonumber(args[1])
    if not target then return answer(T.unfreeze_usage:format(Config.UnfreezeCommand)) end
    if not Freeze.Release(target) then return answer(T.unfreeze_none) end
    answer(T.admin_unfrozen:format(PlayerLabel(target)))
end, false)

AddEventHandler('playerDropped', function()
    local src = source
    if not frozen[src] then return end
    frozen[src] = nil
    tellAdmins('ms_aduty:frozen', src, false)
    tellAdmins('esx:showNotification', T.admin_left:format(PlayerLabel(src)))
end)
