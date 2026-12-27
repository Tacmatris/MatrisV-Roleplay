-- Schiebetüren der MLOs. Türblätter sind lokale Objekte, nur der Öffnungszustand wird über den Server abgeglichen.
local open, active, DIST = {}, {}, 70.0

RegisterNetEvent('easthaven:doors', function(t) open = t or {} end)
RegisterNetEvent('easthaven:door', function(id, st) open[id] = st or nil end)
CreateThread(function() TriggerServerEvent('easthaven:requestDoors') end)

local function spawn(d)
    local a = { d = d, o = open[d.id] and 1.0 or 0.0, obj = {} }
    for i, l in ipairs(d.leaves) do
        local m = joaat(l.m)
        RequestModel(m)
        local t = GetGameTimer() + 5000
        while not HasModelLoaded(m) and GetGameTimer() < t do Wait(0) end
        if HasModelLoaded(m) then
            local o = CreateObjectNoOffset(m, l.x, l.y, l.z, false, false, false)
            SetEntityRotation(o, 0.0, 0.0, l.h, 2, true)
            FreezeEntityPosition(o, true)
            SetEntityInvincible(o, true)
            a.obj[i] = o
            SetModelAsNoLongerNeeded(m)
        end
    end
    a.dirty = true
    return a
end
local function remove(a) for _, o in pairs(a.obj) do if DoesEntityExist(o) then DeleteEntity(o) end end end

CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, d in ipairs(EH.doors) do
            local n = #(pos - vector3(d.x, d.y, d.z))
            if n < DIST and not active[d.id] then active[d.id] = spawn(d)
            elseif n > DIST + 15.0 and active[d.id] then remove(active[d.id]) active[d.id] = nil end
        end
        Wait(500)
    end
end)

-- Automatiktüren reagieren auf jede Person in der Nähe
CreateThread(function()
    while true do
        local wait = 500
        if next(active) then
            wait = 150
            local P = {}
            for _, id in ipairs(GetActivePlayers()) do P[#P + 1] = GetEntityCoords(GetPlayerPed(id)) end
            for _, a in pairs(active) do
                if a.d.auto then
                    local c, near = vector3(a.d.x, a.d.y, a.d.z + 1.0), false
                    for _, p in ipairs(P) do if #(p - c) < 3.0 then near = true break end end
                    a.want = near and 1.0 or 0.0
                else
                    a.want = open[a.d.id] and 1.0 or 0.0
                end
            end
        end
        Wait(wait)
    end
end)

CreateThread(function()
    while true do
        local wait, ped = 400, PlayerPedId()
        if next(active) then
            wait = 60
            local pos, best, bd = GetEntityCoords(ped), nil, Config.DoorDistance
            local step = GetFrameTime() * 1.6
            for _, a in pairs(active) do
                local w = a.want or 0.0
                if a.o ~= w or a.dirty then
                    wait = 0
                    a.o = a.o < w and math.min(w, a.o + step) or math.max(w, a.o - step)
                    a.dirty = false
                    local k = a.o * a.o * (3 - 2 * a.o)
                    for i, l in ipairs(a.d.leaves) do
                        if a.obj[i] then SetEntityCoordsNoOffset(a.obj[i], l.x + l.dx * k, l.y + l.dy * k, l.z, false, false, false) end
                    end
                end
                if not a.d.auto then
                    local n = #(pos - vector3(a.d.x, a.d.y, a.d.z + 1.0))
                    if n < bd then best, bd = a, n end
                end
            end
            if best and not IsPedInAnyVehicle(ped, false) then
                wait = 0
                EHHelp(open[best.d.id] and '~INPUT_CONTEXT~ Tür schließen' or '~INPUT_CONTEXT~ Tür öffnen')
                if IsControlJustPressed(0, 38) then TriggerServerEvent('easthaven:toggleDoor', best.d.id) Wait(250) end
            end
        end
        Wait(wait)
    end
end)
RegisterNetEvent('easthaven:denied', function()
    BeginTextCommandThefeedPost('STRING') AddTextComponentSubstringPlayerName('~r~Verschlossen.~s~ Keine Berechtigung.') EndTextCommandThefeedPostTicker(false, false)
end)

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then for _, a in pairs(active) do remove(a) end end end)
