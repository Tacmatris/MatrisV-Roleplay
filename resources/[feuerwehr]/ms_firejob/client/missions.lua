-- Einsatzstellen: baut lokal auf, was der Server beschreibt, und bietet die offenen Aufgaben an.
-- Alle Objekte sind lokal. Was getan wurde und wer wen trägt, weiß nur der Server (server/missions.lua).
Missions = {}
local missions = {}     -- [id] = { data, applied, objects = { [Name] = { entity, zone, seated, carried, fx } } }
local carrying = false

-- ---------------------------------------------------------------------------
-- Punkt auf Fahrbahn, Dach oder Boden legen
-- ---------------------------------------------------------------------------
-- Höchste Fläche an dieser Stelle. Gesucht wird erst, wenn der Spieler nah genug ist, vorher ist die Umgebung nicht geladen.
local function surface(x, y, z, alive)
    local stop = GetGameTimer() + 90000
    while alive() and GetGameTimer() < stop do
        local me = GetEntityCoords(cache.ped)
        if #(me.xy - vec2(x, y)) < 110.0 then
            RequestCollisionAtCoord(x, y, z)
            for up = 60.0, 5.0, -5.0 do
                local found, ground = GetGroundZFor_3dCoord(x, y, z + up, false)
                if found and math.abs(ground - z) <= 85.0 then return ground end
            end
        end
        Wait(700)
    end
end

local function snap(id, m)
    local d, heading = m.data, 0.0
    local x, y, z = d.x, d.y, d.z
    if d.snap == 'road' then
        local found, node, dir = GetClosestVehicleNodeWithHeading(x, y, z, 0, 3.0, 0)
        if found then x, y, z, heading = node.x, node.y, node.z, dir end
        z = surface(x, y, z, function() return missions[id] == m and m.data.snap ~= nil end) or z
    else
        z = surface(x, y, z, function() return missions[id] == m and m.data.snap ~= nil end) or z
    end
    if missions[id] == m and m.data.snap then TriggerServerEvent('ms_firejob:mission:snapped', id, vec3(x, y, z), heading) end
end

-- ---------------------------------------------------------------------------
-- Aufgaben
-- ---------------------------------------------------------------------------
local function done(data, needs)
    for _, id in ipairs(needs or {}) do
        if data.tasks[id] and not data.tasks[id].done then return false end
    end
    return true
end

-- Optionen für ein Objekt. Sitzt jemand im Fahrzeug, trifft man das Fahrzeug, deshalb hängen dessen Aufgaben auch dort.
local function options(id, name)
    local list, data = {}, missions[id].data
    local function current() return missions[id] and missions[id].data end
    for taskId, t in pairs(data.tasks) do
        local o = data.objects[t.obj]
        if t.obj == name or o and o.seat and o.seat[1] == name then
            list[#list + 1] = {
                name = ('ms_firejob:task:%s:%s'):format(id, taskId), label = t.label, icon = 'fa-solid fa-' .. (t.icon or 'hand'), distance = 3.0, items = t.item,
                canInteract = function()
                    local now = current()
                    local task = now and now.tasks and now.tasks[taskId]
                    if not task or task.done or cache.vehicle or carrying or not Bridge.isFire() then return false end
                    return done(now, task.needs)
                end,
                onSelect = function() FW.request('mission', 'task', id, taskId) end,
            }
        end
    end
    if data.objects[name] and data.objects[name].rescue then
        list[#list + 1] = {
            name = ('ms_firejob:carry:%s:%s'):format(id, name), label = 'Person tragen', icon = 'fa-solid fa-person-walking', distance = 2.5,
            canInteract = function()
                local now = current()
                local o = now and now.objects and now.objects[name]
                if not o or carrying or cache.vehicle or Ladder.basket() or not (Bridge.isFire() or Bridge.isMedic()) then return false end
                return not o.seat and not (o.carrier and o.carrier.t == 'player') and done(now, o.needs)
            end,
            onSelect = function() FW.request('mission', 'carry', id, name) end,
        }
    end
    return list
end

-- Person in Reichweite des Korbs: Einsatz und Name
function Missions.near(basket)
    local at = GetEntityCoords(basket)
    for id, m in pairs(missions) do
        for name, o in pairs(m.data.objects or {}) do
            if o.rescue and not o.carrier and not o.seat and not o.delivered and #(vec3(o.x, o.y, o.z) - at) <= Config.Ladder.reach and done(m.data, o.needs) then return id, name end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Objekte
-- ---------------------------------------------------------------------------
local function clear(o)
    if o.zone then exports.ox_target:removeZone(o.zone) end
    if o.fx and DoesParticleFxLoopedExist(o.fx) then StopParticleFxLooped(o.fx, false) end
    if o.stands then FW.delete(o.stands) end
    if o.entity then
        exports.ox_target:removeLocalEntity(o.entity)
        FW.delete(o.entity)
    end
    o.zone, o.fx, o.entity, o.stands = nil, nil, nil, nil
end

local spawn = {}

function spawn.vehicle(o, d)
    local model = FW.model(d.model)
    if not model then return end
    local vehicle = CreateVehicle(model, d.x, d.y, d.z + 0.5, d.h, false, false)
    SetModelAsNoLongerNeeded(model)
    if vehicle == 0 then return end
    SetEntityAsMissionEntity(vehicle, true, true)
    SetVehicleOnGroundProperly(vehicle)
    SetVehicleDoorsLocked(vehicle, 2)
    SetVehicleUndriveable(vehicle, true)
    SetEntityInvincible(vehicle, true)
    if d.wreck then
        for _, hit in ipairs({ vec3(0.6, 1.9, 0.2), vec3(-0.7, 1.8, 0.1), vec3(-0.9, 0.3, 0.2) }) do
            SetVehicleDamage(vehicle, hit.x, hit.y, hit.z, 900.0 * d.wreck, 250.0 * d.wreck, true)
        end
        SetVehicleEngineHealth(vehicle, 350.0)     -- raucht, brennt aber nicht
        SetVehicleIndicatorLights(vehicle, 0, true)
        SetVehicleIndicatorLights(vehicle, 1, true)
    end
    FreezeEntityPosition(vehicle, true)
    return vehicle
end

function spawn.ped(o, d)
    local model = FW.model(d.model)
    if not model then return end
    local ped = CreatePed(d.animal and 28 or 4, model, d.x, d.y, d.z, d.h, false, false)
    SetModelAsNoLongerNeeded(model)
    if ped == 0 then return end
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    return ped
end

function spawn.prop(o, d)
    return FW.object(d.model, d, d.h, d.ground)
end

local LIFT = { 'nm', 'firemans_carry', 33 }

-- Haltung und Ort einer Person: sitzt, wird getragen, liegt auf der Trage, steht im Korb oder wartet
local function posePerson(m, o, d)
    local ped, key, where = o.entity, nil, nil
    if d.seat then
        local car = m.objects[d.seat[1]]
        if not car or not car.entity then return end
        key = 'seat'
        if o.pose ~= key then SetPedIntoVehicle(ped, car.entity, d.seat[2]) end
        o.pose = key
        return
    end
    if d.carrier then
        if d.carrier.t == 'player' then
            local player = GetPlayerFromServerId(d.carrier.id)
            where = player ~= -1 and GetPlayerPed(player) or 0
        else
            where = FW.netEntity(d.carrier.id) or 0
        end
        SetEntityVisible(ped, where ~= 0, false)
        if where == 0 then return end
        key = ('%s:%s'):format(d.carrier.t, where)
    else
        key = ('%.1f:%.1f:%.1f'):format(d.x, d.y, d.z)
    end
    if o.pose == key and (not where or IsEntityAttachedToEntity(ped, where)) then return end
    o.pose = key

    ClearPedTasksImmediately(ped)
    if IsEntityAttached(ped) then DetachEntity(ped, true, false) end
    SetEntityVisible(ped, true, false)
    if where and d.carrier.t == 'player' then
        AttachEntityToEntity(ped, where, 0, 0.27, 0.15, 0.63, 0.5, 0.5, 180.0, false, false, false, false, 2, false)
        FW.anim(ped, LIFT[1], LIFT[2], LIFT[3])
    elseif where and d.carrier.stretcher then
        local pose = Config.Medical.stretcher.poses[1]
        AttachEntityToEntity(ped, where, 0, pose.offset.x, pose.offset.y, pose.offset.z, 0.0, 0.0, pose.heading, false, false, false, false, 2, true)
        FW.anim(ped, pose.dict, pose.clip, 1)
    elseif where then
        local min = GetModelDimensions(GetEntityModel(where))
        AttachEntityToEntity(ped, where, 0, 0.0, 0.35, min.z + 1.05, 0.0, 0.0, 180.0, false, false, false, false, 2, true)
        TaskCower(ped, -1)
    else
        SetEntityCoords(ped, d.x, d.y, d.z, false, false, false, false)
        SetEntityHeading(ped, d.h or 0.0)
        FreezeEntityPosition(ped, true)
        if d.pose then FW.anim(ped, d.pose.dict, d.pose.clip, 1)
        elseif d.scared then TaskCower(ped, -1)
        elseif d.animal then FW.anim(ped, 'creatures@cat@amb@world_cat_sleeping_ground@base', 'base', 1) end
    end
end

local function apply(id, m)
    local data = m.data
    -- Fahrzeuge zuerst, weil Personen darin sitzen können
    local names = {}
    for name in pairs(data.objects) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        local va, vb = data.objects[a].kind == 'vehicle', data.objects[b].kind == 'vehicle'
        if va ~= vb then return va end
        return a < b
    end)
    for _, name in ipairs(names) do
        local d = data.objects[name]
        local o = m.objects[name] or {}
        m.objects[name] = o
        if d.hidden then
            clear(o)
        elseif d.kind == 'puddle' then
            if not o.zone then
                local found, z = GetGroundZFor_3dCoord(d.x, d.y, d.z + 2.0, false)
                o.coords = vec3(d.x, d.y, found and z or d.z)
                o.zone = exports.ox_target:addSphereZone({ coords = o.coords + vec3(0.0, 0.0, 0.2), radius = 1.2, options = options(id, name) })
            end
        else
            if not o.entity then
                o.pose = nil
                o.entity = spawn[d.kind](o, d)
                if missions[id] ~= m then return clear(o) end
                if o.entity then exports.ox_target:addLocalEntity(o.entity, options(id, name)) end
            end
            if o.entity and d.kind == 'vehicle' then
                for _, door in ipairs(d.doors or {}) do
                    if not IsVehicleDoorDamaged(o.entity, door) then SetVehicleDoorBroken(o.entity, door, false) end
                end
                if d.stable and not o.stands then
                    o.stands = FW.object({ 'prop_stabilisers', 'prop_box_wood01a' }, GetOffsetFromEntityInWorldCoords(o.entity, 1.3, 0.0, 0.0), d.h, true)
                end
            elseif o.entity and d.kind == 'prop' then
                if d.leak and not o.fx and pcall(lib.requestNamedPtfxAsset, 'core', 5000) then
                    UseParticleFxAsset('core')
                    local at = GetEntityCoords(o.entity)
                    local handle = StartParticleFxLoopedAtCoord('ent_amb_smoke_general', at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.6, false, false, false, false)
                    o.fx = handle ~= 0 and handle or nil
                    if o.fx then SetParticleFxLoopedColour(o.fx, 0.75, 0.85, 0.3, false) end
                elseif not d.leak and o.fx then
                    StopParticleFxLooped(o.fx, false)
                    o.fx = nil
                end
            elseif o.entity and d.kind == 'ped' then
                if d.snap and not o.asked then
                    -- Höhe des Dachs unter der Person ermitteln
                    o.asked = true
                    CreateThread(function()
                        local z = surface(d.x, d.y, d.z, function() return missions[id] == m end)
                        if z and missions[id] == m then TriggerServerEvent('ms_firejob:mission:height', id, name, z) end
                    end)
                end
                posePerson(m, o, d)
            end
        end
    end
end

local function dissolve(m)
    for _, o in pairs(m.objects) do clear(o) end
end

Stream.on('mission', {
    enter = function(id, d)
        local m = { data = d, objects = {} }
        missions[id] = m
        CreateThread(function()
            if d.snap then snap(id, m) end
            -- läuft nach jeder Änderung und nebenbei alle halbe Sekunde, falls Träger oder Trage erst später erscheinen
            while missions[id] == m do
                if m.data.objects then
                    local ok, err = pcall(apply, id, m)
                    if not ok then print(('^1[ms_firejob] Einsatzstelle %s: %s^0'):format(id, err)) end
                end
                if missions[id] == m then Wait(400) end
            end
            dissolve(m)
        end)
    end,
    update = function(id, d)
        if missions[id] then missions[id].data = d end
    end,
    leave = function(id)
        local m = missions[id]
        missions[id] = nil
        if m then dissolve(m) end
    end,
})

-- ---------------------------------------------------------------------------
-- Ölspur, Gefahrenzone und Aufgabenliste
-- ---------------------------------------------------------------------------
local function openTasks(data)
    local lines, count = {}, {}
    for _, t in pairs(data.tasks) do
        if not t.done and not t.optional and done(data, t.needs) then
            if not count[t.label] then lines[#lines + 1] = t.label end
            count[t.label] = (count[t.label] or 0) + 1
        end
    end
    for _, o in pairs(data.objects) do
        if o.rescue and not o.delivered and not o.seat and done(data, o.needs) then lines[#lines + 1] = 'Person zum Rettungsfahrzeug bringen' end
    end
    table.sort(lines)
    for i, label in ipairs(lines) do lines[i] = ('- %s%s'):format(label, (count[label] or 1) > 1 and (' (%dx)'):format(count[label]) or '') end
    return lines
end

local slippery
local function setSlip(vehicle)
    if slippery == vehicle then return end
    if slippery and DoesEntityExist(slippery) then SetVehicleReduceGrip(slippery, false) end
    slippery = vehicle
    if vehicle then SetVehicleReduceGrip(vehicle, true) end
end

CreateThread(function()
    local puddles, rings, refresh = {}, {}, 0
    while true do
        if GetGameTimer() > refresh then
            refresh, puddles, rings = GetGameTimer() + 400, {}, {}
            local me, inside, slip, text = GetEntityCoords(cache.ped), false, false, nil
            for _, m in pairs(missions) do
                local d = m.data
                if d.objects then
                    local at = vec3(d.x, d.y, d.z)
                    local gap = #(at - me)
                    for name, o in pairs(m.objects) do
                        if o.zone and o.coords and #(o.coords - me) < 60.0 then
                            local size = d.objects[name].size or 3.0
                            puddles[#puddles + 1] = { o.coords, size }
                            if cache.vehicle and cache.seat == -1 and #(o.coords - me) < size then slip = true end
                        end
                    end
                    if d.zone then
                        if gap < d.zone.radius then inside = true end
                        if gap < 80.0 then rings[#rings + 1] = { at, d.zone.radius } end
                    end
                    if gap < 45.0 and Bridge.isFire() and not cache.vehicle then
                        local list = openTasks(d)
                        if #list > 0 then text = ('**%s**  \n%s'):format(d.label, table.concat(list, '  \n')) end
                    end
                end
            end
            Gear.setZone(inside)
            setSlip(slip and cache.vehicle or nil)
            FW.hint('a_mission', text)
        end
        for _, p in ipairs(puddles) do
            DrawMarker(1, p[1].x, p[1].y, p[1].z - 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, p[2], p[2], 0.05, 12, 10, 8, 215, false, false, 2, false, nil, nil, false)
        end
        for _, r in ipairs(rings) do
            DrawMarker(1, r[1].x, r[1].y, r[1].z - 0.6, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, r[2] * 2, r[2] * 2, 0.9, 235, 190, 20, 45, false, false, 2, false, nil, nil, false)
        end
        Wait((#puddles > 0 or #rings > 0) and 0 or 400)
    end
end)

-- ---------------------------------------------------------------------------
-- Person tragen
-- ---------------------------------------------------------------------------
RegisterNetEvent('ms_firejob:mission:carrying', function(state)
    if carrying == state then return end
    carrying = state
    if not state then return end
    CreateThread(function()
        local dict, clip = 'missfinale_c2mcs_1', 'fin_c2_mcs_1_camman'
        FW.hint('carry', '**Person tragen**  \n[E] Ablegen, am Rettungsfahrzeug übergeben  \n[G] Auf eine Trage legen')
        while carrying do
            Wait(0)
            for _, control in ipairs({ 21, 22, 23, 24, 25, 37, 38, 47, 75, 140, 141, 142, 257 }) do DisableControlAction(0, control, true) end
            if not IsEntityPlayingAnim(cache.ped, dict, clip, 3) then FW.anim(cache.ped, dict, clip, 49) end
            if IsDisabledControlJustPressed(0, 38) or IsEntityDead(cache.ped) then
                FW.request('mission', 'put')
                Wait(400)
            elseif IsDisabledControlJustPressed(0, 47) then
                FW.request('mission', 'stretcher')
                Wait(400)
            end
        end
        FW.hint('carry', nil)
        StopAnimTask(cache.ped, dict, clip, 2.0)
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE then setSlip(nil) end
end)
