local function help(txt)
    BeginTextCommandDisplayHelp('STRING') AddTextComponentSubstringPlayerName(txt) EndTextCommandDisplayHelp(0, false, true, -1)
end
EHHelp = help

-- Inselgrenzen freigeben: sonst greift außerhalb der Standardkarte die Weltgrenze (Motorausfall / Tod)
CreateThread(function()
    local o = EH.origin
    while true do
        ExtendWorldBoundaryForPlayer(o[1] - 1600.0, o[2] - 1600.0, -60.0)
        ExtendWorldBoundaryForPlayer(o[1] + 1600.0, o[2] + 1600.0, 1200.0)
        Wait(1000)
    end
end)

if Config.Blips then
    CreateThread(function()
        local style = { hq = { 60, 29 }, precinct = { 60, 29 }, hospital = { 61, 1 }, brigid = { 61, 1 }, court = { 419, 5 }, airport = { 90, 0 }, docks = { 410, 3 }, park = { 273, 2 } }
        for _, p in ipairs(EH.places) do
            local st = style[p.id] or (p.id:find('metro_') and { 513, 47 })
            if st then
                local b = AddBlipForCoord(p.x, p.y, p.z)
                SetBlipSprite(b, st[1]) SetBlipColour(b, st[2]) SetBlipScale(b, 0.75) SetBlipAsShortRange(b, p.id ~= 'airport') -- Flughafen immer am Kartenrand sichtbar: Wegweiser für den Flug
                BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(p.label) EndTextCommandSetBlipName(b)
            end
        end
    end)
end

local busy = false
local function teleport(x, y, z, h)
    if busy then return end
    busy = true
    DoScreenFadeOut(500) while not IsScreenFadedOut() do Wait(10) end
    local ped = PlayerPedId()
    local ent = (GetVehiclePedIsIn(ped, false) ~= 0 and GetPedInVehicleSeat(GetVehiclePedIsIn(ped, false), -1) == ped) and GetVehiclePedIsIn(ped, false) or ped
    FreezeEntityPosition(ent, true)
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(ent, x, y, z + 1.0, false, false, false)
    SetEntityHeading(ent, h + 0.0)
    NewLoadSceneStartSphere(x, y, z, 120.0, 0)
    local t = GetGameTimer() + 10000
    while GetGameTimer() < t and not (HasCollisionLoadedAroundEntity(ent) and IsNewLoadSceneLoaded()) do RequestCollisionAtCoord(x, y, z) Wait(50) end
    NewLoadSceneStop()
    SetGameplayCamRelativeHeading(0.0)
    FreezeEntityPosition(ent, false)
    DoScreenFadeIn(700)
    busy = false
end

RegisterNetEvent('easthaven:teleport', function(id)
    for _, p in ipairs(EH.places) do if p.id == id then return teleport(p.x, p.y, p.z, p.h) end end
end)

if Config.Travel.enabled then
    CreateThread(function()
        local m, a = Config.Travel.mainland, nil
        for _, p in ipairs(EH.places) do if p.id == 'airport' then a = p end end
        local A = { { from = m, to = a, txt = '~INPUT_CONTEXT~ Flug nach ~b~Easthaven~s~' }, { from = a, to = m, txt = '~INPUT_CONTEXT~ Flug nach ~y~Los Santos~s~' } }
        while true do
            local wait, pos = 1000, GetEntityCoords(PlayerPedId())
            for _, r in ipairs(A) do
                local d = #(pos - vector3(r.from.x, r.from.y, r.from.z))
                if d < 30.0 then
                    wait = 0
                    DrawMarker(1, r.from.x, r.from.y, r.from.z - 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.6, 1.6, 0.6, 60, 150, 240, 120, false, false, 2, false, nil, nil, false)
                    if d < 2.0 and not busy and not IsPedInAnyVehicle(PlayerPedId(), false) then
                        help(r.txt)
                        if IsControlJustPressed(0, 38) then TriggerServerEvent('easthaven:travel') teleport(r.to.x, r.to.y, r.to.z, r.to.h) end
                    end
                end
            end
            Wait(wait)
        end
    end)
end
