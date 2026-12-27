-- Moebel und Ausstattung aus GTA V, deren Modell-Ursprung nicht bekannt ist. Das Skript liest die echte Modellgroesse aus dem Spiel
-- und stellt das Prop mit Rueckkante und Unterkante genau auf den vorgesehenen Punkt. Fehlt ein Modell oder passt die Groesse nicht,
-- erscheint stattdessen das eigene Prop (falls vorhanden).
local live, bad = {}, {}

local function loadModel(m)
    RequestModel(m)
    local t = GetGameTimer() + 4000
    while not HasModelLoaded(m) and GetGameTimer() < t do Wait(0) end
    return HasModelLoaded(m)
end

local function usable(m, w, l, h)
    if not IsModelInCdimage(m) or not loadModel(m) then return false end
    local a, b = GetModelDimensions(m)
    return b.x - a.x < w * 1.3 + .15 and b.y - a.y < l * 1.3 + .15 and b.z - a.z < h * 1.3 + .15, a, b
end

local function spawn(e)
    local name, own, x, y, z, hd, w, l, h = table.unpack(e)
    local m = joaat(name)
    local ok, a, b = usable(m, w, l, h)
    local px, py, pz
    if ok then
        local r = math.rad(hd)
        local lx, ly = -(a.x + b.x) / 2, -b.y
        px, py, pz = x + lx * math.cos(r) - ly * math.sin(r), y + lx * math.sin(r) + ly * math.cos(r), z - a.z
    else
        if not bad[name] then bad[name] = true print(('[easthaven] %s fehlt oder hat eine andere Groesse'):format(name)) end
        if not own then return false end
        m = joaat(own)
        if not loadModel(m) then return false end
        local r = math.rad(hd)
        local o = EH.own[own]
        px, py, pz = x - o[1] * math.cos(r) + o[2] * math.sin(r), y - o[1] * math.sin(r) - o[2] * math.cos(r), z
    end
    local o = CreateObjectNoOffset(m, px, py, pz, false, false, false)
    SetEntityRotation(o, 0.0, 0.0, hd, 2, true)
    FreezeEntityPosition(o, true)
    SetModelAsNoLongerNeeded(m)
    return o
end

CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for i, e in ipairs(EH.furn) do
            local inside = e[10]
            local d, far = #(pos - vector3(e[3], e[4], e[5])), inside and 45.0 or 160.0
            if live[i] == nil and d < far then
                local int = inside and GetInteriorAtCoords(e[3], e[4], e[5] + 1.0) or 0
                if not inside or (int ~= 0 and IsInteriorReady(int)) then live[i] = spawn(e) end
            elseif live[i] ~= nil and d > far + 20.0 then
                if live[i] and DoesEntityExist(live[i]) then DeleteEntity(live[i]) end
                live[i] = nil
            end
        end
        Wait(700)
    end
end)

-- Ampeln: Originalmodelle, ohne Pfadknoten schaltet sie das Spiel nicht selbst. Phase aus der Netzwerkzeit = bei allen gleich.
if Config.TrafficLights.enabled then
    CreateThread(function()
        local C, model = Config.TrafficLights, joaat('prop_traffic_01a')
        local obj, shown = {}, {}
        while true do
            local pos = GetEntityCoords(PlayerPedId())
            local half = C.green + C.yellow + C.allRed
            local t = ((GetNetworkTimeAccurate() & 0x7fffffff) / 1000.0) % (2 * half)
            local wait = 1500
            for i, l in ipairs(EH.lights) do
                if #(pos - vector3(l[1], l[2], l[3])) < C.distance then
                    wait = 250
                    if not obj[i] or not DoesEntityExist(obj[i]) then
                        obj[i], shown[i] = GetClosestObjectOfType(l[1], l[2], l[3], 1.0, model, false, false, false), nil
                    end
                    if obj[i] ~= 0 then
                        local q = l[4] and t or (t + half) % (2 * half)
                        local s = q < C.green and C.states.green or q < C.green + C.yellow and C.states.yellow or C.states.red
                        if shown[i] ~= s then SetEntityTrafficlightOverride(obj[i], s) shown[i] = s end
                    end
                elseif obj[i] then obj[i], shown[i] = nil, nil end
            end
            Wait(wait)
        end
    end)
end

-- /easthaven_check: prueft, ob alle verwendeten Original-Props in dieser Spielversion vorhanden sind (Ausgabe in F8)
RegisterCommand('easthaven_check', function()
    local n = 0
    for _, v in ipairs(EH.vanilla) do
        local m = joaat(v)
        if not IsModelInCdimage(m) then n = n + 1 print('[easthaven] fehlt: ' .. v)
        elseif loadModel(m) then
            local a, b = GetModelDimensions(m)
            print(('[easthaven] ok: %-26s %.2f x %.2f x %.2f  Unterkante %.2f'):format(v, b.x - a.x, b.y - a.y, b.z - a.z, a.z))
            SetModelAsNoLongerNeeded(m)
        end
    end
    print(('[easthaven] %d Original-Props geprueft, %d fehlen'):format(#EH.vanilla, n))
end, false)

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() then for _, o in pairs(live) do if o and DoesEntityExist(o) then DeleteEntity(o) end end end
end)
