-- Alle Brände. Der Server entscheidet über Ausbreitung, Stärke und Löschen, die Clients zeigen nur an.
Fires = { list = {} }

local cfg = Config.Fire
local nextId = 0
local probes, probeId = {}, 0   -- offene Fragen nach der Bodenhöhe

-- Kopie der Liste: Während einer Schleife können andere Scripts über die Events neue Brände legen
local function all()
    local list = {}
    for _, fire in pairs(Fires.list) do list[#list + 1] = fire end
    return list
end

local function summary(fire)
    return {
        id = fire.id, coords = fire.origin, type = fire.type, label = fire.label, cause = fire.cause, nodes = fire.count, damage = math.floor(fire.damage),
        started = fire.started, source = fire.source, metadata = fire.metadata, helpers = fire.helpers,
    }
end

local function snapshot(fire)
    local nodes = {}
    for id, n in pairs(fire.nodes) do nodes[#nodes + 1] = { id, n.x, n.y, n.z, math.floor(n.hp) } end
    return { type = fire.type, x = fire.origin.x, y = fire.origin.y, z = fire.origin.z, nodes = nodes, smoke = Util.round(fire.smoke, 2) }
end

local function addNode(fire, x, y, z, hp)
    fire.nodeId = fire.nodeId + 1
    fire.nodes[fire.nodeId] = { x = x, y = y, z = z, hp = hp, sent = hp }
    fire.count = fire.count + 1
    fire.fresh[#fire.fresh + 1] = { fire.nodeId, x, y, z, math.floor(hp) }
end

local function removeNode(fire, id)
    if not fire.nodes[id] then return end
    fire.nodes[id] = nil
    fire.count = fire.count - 1
    fire.wanted = math.max(0, fire.wanted - 1)
    fire.gone[#fire.gone + 1] = id
end

-- options = { coords, type, size, max, label, cause = { kind, accelerant, label, identifier, print }, alarm, medical, bucket, metadata, bma }
-- Gibt die ID zurück, nil wenn es nicht geht.
function Fires.start(options, source)
    local coords = Util.vec3(options.coords)
    if not coords or Util.count(Fires.list) >= cfg.max then return nil end
    local kind = Config.FireTypes[options.type] and options.type or 'normal'
    nextId = nextId + 1
    local id = nextId
    local max = math.floor(Util.clamp(tonumber(options.max) or 20, 1, cfg.maxNodes))
    local fire = {
        id = id, type = kind, origin = coords, label = options.label or Config.FireTypes[kind].label, bucket = tonumber(options.bucket) or 0,
        nodes = {}, nodeId = 0, count = 0, wanted = math.floor(Util.clamp(tonumber(options.size) or 5, 1, max)), max = max,
        cause = options.cause or { kind = 'unknown' }, source = source, metadata = options.metadata,
        started = os.time(), damage = 0, smoke = 1.0, helpers = {}, fresh = {}, gone = {}, vent = 0,
    }
    addNode(fire, coords.x, coords.y, coords.z, 60.0)
    fire.fresh = {}
    Fires.list[id] = fire
    Scope.add('fire', id, coords, Config.LOD.fire, function() return snapshot(fire) end, fire.bucket)
    TriggerEvent('ms_firejob:onFireStarted', id, summary(fire))
    TriggerEvent('ms_firejob:fireStarted', fire, options.alarm == nil and Config.Alarm.autoDispatch or options.alarm == true, options)
    return id
end

-- reason: 'extinguished' | 'burnedOut' | 'stopped'
function Fires.stop(id, reason)
    local fire = Fires.list[id]
    if not fire then return false end
    Fires.list[id] = nil
    fire.ended, fire.smoke = os.time(), reason == 'stopped' and 0.0 or 0.3
    Scope.push('fire', id, { out = true, linger = reason ~= 'stopped' and cfg.lingerSmoke or 0 })
    SetTimeout(reason == 'stopped' and 1000 or cfg.lingerSmoke * 1000, function() Scope.remove('fire', id) end)
    TriggerEvent('ms_firejob:onFireExtinguished', id, summary(fire), reason)
    TriggerEvent('ms_firejob:fireEnded', fire, reason)
    return true
end

-- Kühlt alle Flammen im Umkreis. power = Lebenspunkte bei Wirkung 1, medium = 'water' | 'foam' | 'extinguisher'
function Fires.cool(coords, radius, power, medium, source)
    local hit, flared, shock = 0, false, false
    for _, fire in ipairs(all()) do
        if #(fire.origin - coords) < cfg.spreadRadius + 12.0 then
            local kind = Config.FireTypes[fire.type]
            local factor, before = kind.factors[medium] or 1.0, hit
            for id, n in pairs(fire.nodes) do
                local dx, dy = n.x - coords.x, n.y - coords.y
                local flat = math.sqrt(dx * dx + dy * dy)
                if flat <= radius and math.abs(n.z - coords.z) <= 2.2 then
                    local amount = power * factor * (1.0 - 0.5 * flat / radius)
                    n.hp = math.min(100.0, n.hp - amount)
                    n.cooled = GetGameTimer()
                    hit = hit + 1
                    if factor < 0 then
                        flared = true
                        if fire.wanted < fire.max and math.random() < 0.15 then fire.wanted = fire.wanted + 1 end
                    elseif source then
                        if not fire.helpers[source] then Alarm.join('fire', fire.id, source) end
                        fire.helpers[source] = (fire.helpers[source] or 0) + amount
                    end
                    if n.hp <= 0 then removeNode(fire, id) end
                end
            end
            if hit > before and kind.shock and medium == 'water' then shock = true end
            if fire.count == 0 then Fires.stop(fire.id, 'extinguished') end
        end
    end
    return hit, flared, shock
end

-- Neue Flamme: Position würfelt der Server, die Bodenhöhe misst ein Client in der Nähe
local function probe(fire)
    local parents = {}
    for _, n in pairs(fire.nodes) do parents[#parents + 1] = n end
    local parent = parents[math.random(#parents)]
    if not parent then return end
    for _ = 1, 6 do
        local angle, step = math.random() * 2 * math.pi, Util.random(cfg.spreadStep[1], cfg.spreadStep[2])
        local x, y = parent.x + math.cos(angle) * step, parent.y + math.sin(angle) * step
        local free = #(vec3(x, y, 0.0) - vec3(fire.origin.x, fire.origin.y, 0.0)) <= cfg.spreadRadius
        for _, n in ipairs(parents) do
            if (n.x - x) ^ 2 + (n.y - y) ^ 2 < 1.2 then free = false break end
        end
        if free then
            local subs = Scope.subs('fire', fire.id)
            if #subs == 0 then return end
            probeId = probeId + 1
            probes[probeId] = { fire = fire.id, x = x, y = y, z = parent.z, px = parent.x, py = parent.y, source = subs[math.random(#subs)], expires = GetGameTimer() + 3000 }
            TriggerClientEvent('ms_firejob:fire:probe', probes[probeId].source, probeId, parent.x, parent.y, parent.z, x, y)
            return
        end
    end
end

-- z = false: dort ist eine Wand oder kein Boden
RegisterNetEvent('ms_firejob:fire:probed', function(id, z)
    local p = probes[id]
    if not p or p.source ~= source then return end
    probes[id] = nil
    local fire = Fires.list[p.fire]
    z = Util.number(z)
    if not fire or not z or math.abs(z - p.z) > 2.0 or fire.count >= fire.max then return end
    addNode(fire, p.x, p.y, z, 25.0)
    TriggerEvent('ms_firejob:onFireSpread', fire.id, summary(fire))
end)

local function tick(fire)
    local kind = Config.FireTypes[fire.type]
    local now, changed, heat = GetGameTimer(), {}, 0
    for id, n in pairs(fire.nodes) do
        if not n.cooled or now - n.cooled > 1500 then n.hp = math.min(100.0, n.hp + cfg.growthPerSecond) end
        heat = heat + n.hp / 100
        if math.abs(n.hp - n.sent) >= 6 then
            n.sent = n.hp
            changed[#changed + 1] = { id, math.floor(n.hp) }
        end
    end
    fire.damage = fire.damage + heat * cfg.damagePerSecond
    if fire.count > 0 and heat / fire.count > 0.6 and fire.wanted < fire.max and math.random() < kind.spread then fire.wanted = fire.wanted + 1 end

    -- Lüfter drücken den Rauch heraus, sonst zieht er wieder zu
    local vented = Place and Place.near('fan', fire.origin, nil) or false
    local smoke = Util.clamp(fire.smoke + (vented and -0.05 or 0.02), 0.15, 1.0)
    local smokeChanged = math.floor(smoke * 10) ~= math.floor(fire.smoke * 10)
    fire.smoke = smoke

    if Scope.watched('fire', fire.id) then
        for _ = 1, math.min(2, fire.wanted - fire.count) do probe(fire) end
    end

    if #changed > 0 or #fire.fresh > 0 or #fire.gone > 0 or smokeChanged then
        Scope.push('fire', fire.id, { hp = changed, new = fire.fresh, gone = fire.gone, smoke = Util.round(smoke, 2) })
        fire.fresh, fire.gone = {}, {}
    end
    if os.time() - fire.started > cfg.maxMinutes * 60 then Fires.stop(fire.id, 'burnedOut') end
end

CreateThread(function()
    while true do
        Wait(1000)
        local now = GetGameTimer()
        for id, p in pairs(probes) do if p.expires < now then probes[id] = nil end end
        for _, fire in ipairs(all()) do
            local ok, err = pcall(tick, fire)
            if not ok then print(('^1[ms_firejob] Brand %d: %s^0'):format(fire.id, err)) end
        end
    end
end)

-- Feuerlöscher aus ox_inventory
RegisterNetEvent('ms_firejob:extinguish', function(coords)
    local source = source
    coords = Util.vec3(coords)
    if not coords or not FW.throttle(source, 'extinguish', 350) or not FW.near(source, coords, 9.0) then return end
    if Inv.weapon(source) ~= 'WEAPON_FIREEXTINGUISHER' then return end
    local _, flared = Fires.cool(coords, 1.8, Config.Water.extinguisherCooling * 0.4, 'extinguisher', source)
    if flared then FW.notify(source, 'error', 'Der Löscher facht den Brand an!') end
end)

function Fires.stopAll()
    for _, fire in ipairs(all()) do Fires.stop(fire.id, 'stopped') end
end

function Fires.nearest(coords, radius)
    local best, gap
    for id, fire in pairs(Fires.list) do
        local d = #(fire.origin - coords)
        if d <= radius and (not gap or d < gap) then best, gap = id, d end
    end
    return best, gap
end

-- ---------------------------------------------------------------------------
-- Exports für Housing-, Business-, Versicherungs- und Inventar-Scripts
--   exports.ms_firejob:StartFire({ coords = vec3(...), type = 'normal', size = 5, max = 20, label = 'Bar', metadata = { house = 12 } })
-- Events (nur Server): ms_firejob:onFireStarted(id, brand), :onFireSpread(id, brand), :onFireExtinguished(id, brand, grund)
-- ---------------------------------------------------------------------------
exports('StartFire', function(options, kind)
    if type(options) ~= 'table' or options.x then options = { coords = options, type = kind } end -- auch StartFire(coords, 'oil')
    options.cause = options.cause or { kind = 'technical' }
    return Fires.start(options, options.source)
end)
exports('StopFire', function(id) return Fires.stop(id, 'stopped') end)
exports('StopAllFires', Fires.stopAll)
exports('GetFire', function(id) return Fires.list[id] and summary(Fires.list[id]) or nil end)
exports('GetFires', function()
    local list = {}
    for _, fire in pairs(Fires.list) do list[#list + 1] = summary(fire) end
    return list
end)
exports('IsFireNear', function(coords, radius)
    coords = Util.vec3(coords)
    return coords and Fires.nearest(coords, radius or 20.0) or nil
end)
