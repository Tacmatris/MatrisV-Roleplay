-- Zeigt Brände an und prüft Hitze und Rauch, aber nur für Brände, die der Server für diesen Spieler freigegeben hat
Fires = {}
local cfg, lod = Config.Fire, Config.LOD
local fires = {}        -- [id] = { type, origin, nodes = { [n] = { pos, hp, fx, scale } }, smoke, smokeFx, out }
local lights = {}       -- die nächsten Flammen, für das Licht

local function startFx(fx, x, y, z, scale)
    if not pcall(lib.requestNamedPtfxAsset, fx[1], 5000) then return nil end
    UseParticleFxAsset(fx[1])
    local handle = StartParticleFxLoopedAtCoord(fx[2], x, y, z, 0.0, 0.0, 0.0, scale, false, false, false, false)
    return handle ~= 0 and handle or nil
end

local function stopFx(handle)
    if handle and DoesParticleFxLoopedExist(handle) then StopParticleFxLooped(handle, false) end
end

local function setNode(fire, n)
    -- schon aus dem ersten Stand bekannt: nur die Stärke übernehmen, sonst ginge das Partikel-Handle verloren
    if fire.nodes[n[1]] then
        fire.nodes[n[1]].hp = n[5]
        return
    end
    fire.nodes[n[1]] = { pos = vec3(n[2], n[3], n[4]), hp = n[5] }
end

local function dropNode(fire, id)
    local n = fire.nodes[id]
    if not n then return end
    stopFx(n.fx)
    fire.nodes[id] = nil
end

Stream.on('fire', {
    enter = function(id, d)
        local fire = { id = id, type = d.type, origin = vec3(d.x, d.y, d.z), nodes = {}, smoke = d.smoke, out = d.out }
        for _, n in ipairs(d.nodes) do setNode(fire, n) end
        fires[id] = fire
    end,
    update = function(id, d)
        local fire = fires[id]
        if not fire then return end
        for _, n in ipairs(d.new or {}) do setNode(fire, n) end
        for _, n in ipairs(d.hp or {}) do if fire.nodes[n[1]] then fire.nodes[n[1]].hp = n[2] end end
        for _, n in ipairs(d.gone or {}) do dropNode(fire, n) end
        if d.smoke then fire.smoke = d.smoke end
        if d.out then
            for n in pairs(fire.nodes) do dropNode(fire, n) end
            fire.out = true
            fire.smoke = 0.3
            if d.linger == 0 then stopFx(fire.smokeFx) fire.smokeFx = nil fire.smoke = 0 end
        end
    end,
    leave = function(id)
        local fire = fires[id]
        if not fire then return end
        fires[id] = nil
        for n in pairs(fire.nodes) do dropNode(fire, n) end
        stopFx(fire.smokeFx)
    end,
})

-- Nächste Flamme: Abstand, Flamme, Brand
function Fires.nearest(coords)
    local best, node, owner = math.huge, nil, nil
    for _, fire in pairs(fires) do
        for _, n in pairs(fire.nodes) do
            local d = #(n.pos - coords)
            if d < best then best, node, owner = d, n, fire end
        end
    end
    return best, node, owner
end

-- Zielt man durch eine Flamme hindurch auf die Wand dahinter, zählt die Flamme
function Fires.aim(range)
    local hit, solid, from, dir = FW.aim(range + 4.0)
    local reach, best = #(hit - from), nil
    for _, fire in pairs(fires) do
        for _, n in pairs(fire.nodes) do
            local to = n.pos + vec3(0.0, 0.0, 0.4) - from
            local along = to.x * dir.x + to.y * dir.y + to.z * dir.z
            if along > 0.5 and along < reach + 0.5 and #(to - dir * along) < 1.0 then
                reach, best = along, n.pos
            end
        end
    end
    return best or hit, best ~= nil or solid
end

-- Partikel: nur die nächsten Flammen, weiter weg bleibt die Rauchsäule
CreateThread(function()
    while true do
        if not next(fires) then
            lights = {}
            Wait(1500)
        else
            local me, near = GetEntityCoords(cache.ped), {}
            for _, fire in pairs(fires) do
                for _, n in pairs(fire.nodes) do near[#near + 1] = { d = #(n.pos - me), n = n, fire = fire } end
            end
            table.sort(near, function(a, b) return a.d < b.d end)

            local lit = {}
            for i, e in ipairs(near) do
                local fx = Config.FireTypes[e.fire.type].flame
                if i <= lod.maxFlames and e.d <= lod.flames then
                    local scale = fx[3] * (0.35 + 0.65 * e.n.hp / 100)
                    if not e.n.fx then
                        e.n.fx = startFx(fx, e.n.pos.x, e.n.pos.y, e.n.pos.z + fx[4], scale)
                        -- beim Laden kann die Flamme schon gelöscht worden sein
                        if not fires[e.fire.id] or not next(e.fire.nodes) then stopFx(e.n.fx) e.n.fx = nil end
                    elseif math.abs(scale - (e.n.scale or 0)) > 0.1 then
                        SetParticleFxLoopedScale(e.n.fx, scale)
                    end
                    e.n.scale = scale
                    if #lit < lod.maxLights and e.d <= lod.lights then lit[#lit + 1] = { pos = e.n.pos + vec3(0.0, 0.0, 0.8), power = e.n.hp / 100 } end
                elseif e.n.fx then
                    stopFx(e.n.fx)
                    e.n.fx = nil
                end
            end
            lights = lit

            for id, fire in pairs(fires) do
                local fx = Config.FireTypes[fire.type].smoke
                local scale = fx[3] * fire.smoke * Util.clamp(0.6 + Util.count(fire.nodes) / 15, 0.6, 2.2)
                if fire.smoke > 0 and not fire.smokeFx then
                    fire.smokeFx = startFx(fx, fire.origin.x, fire.origin.y, fire.origin.z + fx[4], scale)
                    if not fires[id] then stopFx(fire.smokeFx) end
                elseif fire.smokeFx then
                    SetParticleFxLoopedScale(fire.smokeFx, scale)
                end
            end
            Wait(500)
        end
    end
end)

CreateThread(function()
    while true do
        if #lights == 0 then
            Wait(600)
        else
            Wait(0)
            local flicker = 0.75 + 0.25 * math.sin(GetGameTimer() / 90)
            for _, l in ipairs(lights) do DrawLightWithRange(l.pos.x, l.pos.y, l.pos.z, 255, 120, 35, 7.0, 3.0 * l.power * flicker) end
        end
    end
end)

-- Hitze und Rauch
CreateThread(function()
    local warned = 0
    while true do
        Wait(1000)
        if next(fires) and not IsEntityDead(cache.ped) then
            local me = GetEntityCoords(cache.ped)
            local distance, node, fire = Fires.nearest(me)
            local damage = 0
            if node then
                local vehicle = cache.vehicle and 0.3 or 1.0
                if distance <= cfg.heatRadius then
                    local suit = Config.Protection[Gear.suit()]
                    damage = damage + cfg.heatDamage * (0.4 + 0.6 * node.hp / 100) * (suit and suit.heat or 1.0) * vehicle
                end
                local indoors = GetInteriorFromEntity(cache.ped) ~= 0
                local reach = cfg.smokeRadius * (indoors and cfg.smokeInteriorFactor or 1.0) * fire.smoke
                if distance <= reach and not Gear.hasAir() then
                    damage = damage + cfg.smokeDamage * vehicle * (Config.FireTypes[fire.type].toxic and 2.0 or 1.0)
                    if GetGameTimer() - warned > 12000 then
                        warned = GetGameTimer()
                        Hud.sound('cough')
                        FW.notify('warning', 'Du atmest Rauch ein. Atemschutz anlegen oder raus hier!')
                    end
                end
            end
            if damage >= 0.5 then ApplyDamageToPed(cache.ped, math.floor(damage + 0.5), false) end
        end
    end
end)

RegisterNetEvent('ms_firejob:shock', function()
    if IsEntityDead(cache.ped) then return end
    FW.notify('error', 'Stromschlag! Mehr Abstand, Sprühstrahl oder Löscher nehmen.')
    SetPedToRagdoll(cache.ped, 2500, 2500, 0, false, false, false)
    ApplyDamageToPed(cache.ped, 12, false)
end)

-- Der Server will wissen, wie hoch der Boden neben einer Flamme ist
RegisterNetEvent('ms_firejob:fire:probe', function(token, px, py, pz, x, y)
    local result = false
    local handle = StartExpensiveSynchronousShapeTestLosProbe(px, py, pz + 0.7, x, y, pz + 0.7, 1, cache.ped, 4)
    local _, hit = GetShapeTestResult(handle)
    if hit ~= true and hit ~= 1 then
        local found, z = GetGroundZFor_3dCoord(x, y, pz + 1.3, false)
        local water = TestVerticalProbeAgainstAllWater(x, y, z + 1.0, 0)
        if found and math.abs(z - pz) <= 1.8 and water ~= true and water ~= 1 then result = z end
    end
    TriggerServerEvent('ms_firejob:fire:probed', token, result)
end)

-- Feuerlöscher
local EXTINGUISHER = joaat('WEAPON_FIREEXTINGUISHER')
local function extinguisher(weapon)
    if weapon ~= EXTINGUISHER then return end
    CreateThread(function()
        while cache.weapon == EXTINGUISHER do
            Wait(400)
            if IsPedShooting(cache.ped) or IsControlPressed(0, 24) and IsPlayerFreeAiming(PlayerId()) then
                local coords, hit = Fires.aim(6.0)
                if hit then TriggerServerEvent('ms_firejob:extinguish', coords) end
            end
        end
    end)
end
lib.onCache('weapon', function(weapon)
    SetTimeout(0, function() extinguisher(weapon) end)   -- cache.weapon ist erst danach gesetzt
end)
