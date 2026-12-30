-- Fahrzeuge, Hydranten, Schläuche und Strahlrohr
Water = {}
local cfg, items = Config.Water, Config.Items
local trucks, lines = {}, {}       -- was der Server gerade freigibt
local held                         -- { id, kind, length, slow, from }

local truckModels = {}
for model, data in pairs(Config.Vehicles) do truckModels[joaat(model) & 0xFFFFFFFF] = data end
-- Nur echte Fahrzeuge. Was der /stationcreator als Deko hinstellt, gibt es nur bei diesem Client.
function Water.config(entity) return NetworkGetEntityIsNetworked(entity) and truckModels[GetEntityModel(entity) & 0xFFFFFFFF] or nil end
function Water.model(model) return truckModels[joaat(model) & 0xFFFFFFFF] end
function Water.held() return held end

local function atPoint(entity, name)
    local data = Water.config(entity)
    if not data then return false end
    local o = data[name]
    return #(GetOffsetFromEntityInWorldCoords(entity, o.x, o.y, o.z) - GetEntityCoords(cache.ped)) < 3.2
end

Stream.on('truck', {
    enter = function(id, d) trucks[id] = d end,
    update = function(id, d) trucks[id] = d end,
    leave = function(id) trucks[id] = nil end,
})

-- ---------------------------------------------------------------------------
-- Pumpenbedienstand
-- ---------------------------------------------------------------------------
local SUPPLY = { hydrant = 'Hydrant', truck = 'anderes Fahrzeug', open = 'offenes Gewässer' }

local function indexOf(list, value)
    for i, v in ipairs(list) do if v == value then return i end end
    return 1
end

local function pumpMenu(entity)
    local net = NetworkGetNetworkIdFromEntity(entity)
    local d = lib.callback.await('ms_firejob:water', false, 'status', net)
    if not d then return FW.notify('error', 'Die Pumpe reagiert nicht.') end
    local bars, mixes = {}, {}
    for i, v in ipairs(cfg.pumpStages) do bars[i] = ('%d bar'):format(v) end
    for i, v in ipairs(cfg.foamStages) do mixes[i] = v == 0 and 'aus' or ('%d %%'):format(v) end

    -- Beim Durchschalten zählt nur der letzte Wert, sonst bremst der Server
    local pending
    local function send(change)
        if pending then
            for key, value in pairs(change) do pending[key] = value end
            return
        end
        pending = change
        SetTimeout(350, function()
            local data = pending
            pending = nil
            if not FW.request('water', 'pump', net, data) then lib.hideMenu(true) end
        end)
    end
    lib.registerMenu({
        id = 'ms_firejob_pump', title = ('Pumpe %s'):format(d.label), position = 'top-right',
        onSideScroll = function(selected, index)
            if selected == 2 then send({ bar = cfg.pumpStages[index] }) elseif selected == 3 then send({ mix = cfg.foamStages[index] }) end
        end,
        onCheck = function(selected, checked) if selected == 1 then send({ on = checked }) end end,
        onClose = function() FW.hint('pump', nil) end,
        options = {
            { label = 'Pumpe läuft', icon = 'power-off', checked = d.on },
            { label = 'Ausgangsdruck', icon = 'gauge-high', values = bars, defaultIndex = indexOf(cfg.pumpStages, d.bar), description = 'Mit den Pfeiltasten verstellen' },
            { label = 'Schaumzumischung', icon = 'soap', values = mixes, defaultIndex = indexOf(cfg.foamStages, d.mix), description = 'Gegen Fett-, Kraftstoff- und Chemikalienbrände' },
        },
    }, function() end)
    lib.showMenu('ms_firejob_pump')

    -- Anzeigen neben dem Menü, solange es offen ist
    CreateThread(function()
        while lib.getOpenMenu() == 'ms_firejob_pump' do
            local s = trucks[net] or d
            FW.hint('pump', ('**%s**  \nAusgang: %.1f bar%s  \nWasser: %d / %d l  \nSchaummittel: %d / %d l  \nVersorgung: %s'):format(s.label, s.eff,
                s.on and s.eff < s.bar - 0.8 and ' (fällt ab!)' or '', s.water, s.maxWater, s.foam, s.maxFoam, SUPPLY[s.supply] or 'nur Tank'))
            if not DoesEntityExist(entity) or not atPoint(entity, 'panel') then lib.hideMenu(true) break end
            Wait(500)
        end
        FW.hint('pump', nil)
    end)
end

-- Nächste Wasserfläche um das Fahrzeug
local function findWater(entity)
    local base = GetEntityCoords(entity)
    for radius = 4.0, cfg.openWaterDistance, 2.5 do
        for angle = 0, 330, 30 do
            local x, y = base.x + math.cos(math.rad(angle)) * radius, base.y + math.sin(math.rad(angle)) * radius
            local hit, z = TestVerticalProbeAgainstAllWater(x, y, base.z + 3.0, 0)
            if (hit == true or hit == 1) and type(z) == 'number' and math.abs(z - base.z) < 9.0 then return vec3(x, y, z) end
            local found, height = GetWaterHeight(x, y, base.z + 3.0)
            if found and math.abs(height - base.z) < 9.0 then return vec3(x, y, height) end
        end
    end
end

-- ---------------------------------------------------------------------------
-- ox_target
-- ---------------------------------------------------------------------------
local function net(entity) return NetworkGetNetworkIdFromEntity(entity) end

local function truckOption(name, label, icon, point, item, check, run)
    return {
        name = 'ms_firejob:' .. name, label = label, icon = 'fa-solid fa-' .. icon, distance = 4.0, items = item,
        canInteract = function(entity) return Bridge.isFire() and not cache.vehicle and atPoint(entity, point) and (not check or check(entity)) end,
        onSelect = function(data) run(data.entity) end,
    }
end

local function free() return held == nil end
local function supplied(entity) local t = trucks[net(entity)] return t and t.supply end

local truckOptions = {
    truckOption('pump', 'Pumpe bedienen', 'gauge-high', 'panel', nil, nil, pumpMenu),
    truckOption('hoseB', 'B-Leitung abnehmen', 'faucet', 'outlet', items.hoseB, free, function(e) FW.request('water', 'takeTruck', net(e), 'B') end),
    truckOption('connect', 'Wasserversorgung anschließen', 'plug', 'outlet', nil, function(e)
        return held and held.kind == 'B' and held.from.t ~= 'dist' and not (held.from.t == 'truck' and held.from.id == net(e))
    end, function(e) FW.request('water', 'connectTruck', net(e)) end),
    truckOption('suction', 'Saugschlauch ins Wasser legen', 'water', 'outlet', items.suction, function(e) return free() and not supplied(e) end, function(e)
        local at = findWater(e)
        if not at then return FW.notify('error', ('Im Umkreis von %d m ist kein Gewässer.'):format(cfg.openWaterDistance)) end
        FW.request('water', 'suction', net(e), at)
    end),
    truckOption('detach', 'Leitungen abbauen', 'rotate-left', 'outlet', nil, free, function(e) FW.request('water', 'detach', 'truck', net(e)) end),
}
if cfg.directC then
    table.insert(truckOptions, 3, truckOption('hoseC', 'C-Leitung abnehmen (Schnellangriff)', 'faucet-drip', 'outlet', items.hoseC, free,
        function(e) FW.request('water', 'takeTruck', net(e), 'C') end))
end

local models, hydrants, hydrantNames = {}, {}, {}
for model in pairs(Config.Vehicles) do models[#models + 1] = model end
for model in pairs(cfg.hydrants) do
    hydrants[#hydrants + 1] = model
    hydrantNames[joaat(model) & 0xFFFFFFFF] = model
end
exports.ox_target:addModel(models, truckOptions)

-- Löschfahrzeuge aus dem /stationcreator. Einmal angemeldete Modelle bleiben bei ox_target, ohne Eintrag zeigen sie nichts mehr an.
local known = {}
for _, model in ipairs(models) do known[model] = true end
RegisterNetEvent('ms_firejob:trucks', function(list)
    truckModels = {}
    for model, data in pairs(Config.Vehicles) do truckModels[joaat(model) & 0xFFFFFFFF] = data end
    local new = {}
    for _, t in ipairs(list) do
        truckModels[joaat(t.model) & 0xFFFFFFFF] = Util.truck(t)
        if not known[t.model] then known[t.model], new[#new + 1] = true, t.model end
    end
    if #new == 0 then return end
    exports.ox_target:addModel(new, truckOptions)
    Monitor.addModels(new)
end)

exports.ox_target:addModel(hydrants, {
    {
        name = 'ms_firejob:hydrant', label = 'Standrohr setzen und B-Leitung anschließen', icon = 'fa-solid fa-fire-hydrant', distance = 2.0, items = items.hoseB,
        canInteract = function() return Bridge.isFire() and free() and not cache.vehicle end,
        onSelect = function(data)
            FW.request('water', 'takeHydrant', hydrantNames[GetEntityModel(data.entity) & 0xFFFFFFFF], GetEntityCoords(data.entity))
        end,
    },
})

-- ---------------------------------------------------------------------------
-- Schläuche als Seile zwischen zwei unsichtbaren Ankern
-- ---------------------------------------------------------------------------
local function anchor()
    local at = GetEntityCoords(cache.ped)
    local model = FW.model({ 'prop_golf_ball' })
    if not model then return nil end
    local entity = CreateObjectNoOffset(model, at.x, at.y, at.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityVisible(entity, false, false)
    SetEntityCollision(entity, false, false)
    FreezeEntityPosition(entity, true)
    return entity
end

local function pedOf(source)
    local player = GetPlayerFromServerId(source)
    local ped = player ~= -1 and GetPlayerPed(player) or 0
    return ped ~= 0 and ped or nil
end

-- Bringt einen Anker ans Ende der Leitung. Gibt false zurück, solange das Ziel nicht geladen ist.
local function placeAnchor(entity, e)
    if e.t == 'truck' then
        local truck = FW.netEntity(e.id)
        local data = truck and Water.config(truck)
        if not data then return false end
        if GetEntityAttachedTo(entity) ~= truck then
            AttachEntityToEntity(entity, truck, 0, data.outlet.x, data.outlet.y, data.outlet.z, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
        end
    elseif e.t == 'player' then
        local ped = pedOf(e.id)
        if not ped then return false end
        if GetEntityAttachedTo(entity) ~= ped then
            AttachEntityToEntity(entity, ped, GetPedBoneIndex(ped, 57005), 0.1, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
        end
    else
        local x, y, z = e.x, e.y, e.z
        if e.t == 'dist' then
            local o = Place.coords(e.id)
            if not o then return false end
            x, y, z = o.x, o.y, o.z + 0.3
        end
        if IsEntityAttached(entity) then DetachEntity(entity, true, false) FreezeEntityPosition(entity, true) end
        SetEntityCoordsNoOffset(entity, x, y, z, false, false, false)
    end
    return true
end

local function dropRope(line)
    if line.rope then DeleteRope(line.rope) line.rope = nil end
    FW.delete(line.a)
    FW.delete(line.b)
    line.a, line.b = nil, nil
end

local function updateRope(id, line)
    if line.kind == 'M' then return end
    line.a, line.b = line.a or anchor(), line.b or anchor()
    if not line.a or not line.b or lines[id] ~= line then return dropRope(line) end
    if not placeAnchor(line.a, line.from) or not placeAnchor(line.b, line.to) then
        if line.rope then DeleteRope(line.rope) line.rope = nil end
        return
    end
    local a, b = GetEntityCoords(line.a), GetEntityCoords(line.b)
    local length = #(a - b) * 1.04 + 0.6
    if not line.rope then
        RopeLoadTextures()
        local stop = GetGameTimer() + 2000
        while not RopeAreTexturesLoaded() and GetGameTimer() < stop do Wait(20) end
        if lines[id] ~= line then return dropRope(line) end
        line.rope = AddRope(a.x, a.y, a.z, 0.0, 0.0, 0.0, cfg.hoses[line.kind].length + 10.0, 4, length, 0.5, 1.0, false, true, true, 1.0, false, 0)
        AttachEntitiesToRope(line.rope, line.a, line.b, a.x, a.y, a.z, b.x, b.y, b.z, length, false, false, '', '')
        line.length = length
    elseif math.abs(length - (line.length or 0)) > 0.4 then
        RopeForceLength(line.rope, length)
        line.length = length
    end
end

-- ---------------------------------------------------------------------------
-- Wasserstrahl, für jeden sichtbar
-- ---------------------------------------------------------------------------
local function stopJet(line)
    if line.fx and DoesParticleFxLoopedExist(line.fx) then StopParticleFxLooped(line.fx, false) end
    line.fx = nil
end

local function updateJet(line)
    local ped = line.to.t == 'player' and pedOf(line.to.id)
    local wanted = line.on and line.bar >= cfg.minBar and ped
    local style = line.medium == 'foam' and 'foam' or line.mode
    if line.fx and (not wanted or line.style ~= style) then stopJet(line) end
    if not wanted then return end
    local pitch = line.to.id == cache.serverId and Water.pitch or line.pitch
    local o, r = cfg.jetOffset, cfg.jetRotation
    if not line.fx then
        local fx = cfg[style]
        if not pcall(lib.requestNamedPtfxAsset, fx[1], 5000) then return end
        UseParticleFxAsset(fx[1])
        line.fx = StartParticleFxLoopedOnEntity(fx[2], ped, o.x, o.y, o.z, r.x + pitch, r.y, r.z, fx[3], false, false, false)
        line.style = style
        if style == 'foam' then SetParticleFxLoopedColour(line.fx, 1.0, 1.0, 1.0, false) end
    else
        SetParticleFxLoopedOffsets(line.fx, o.x, o.y, o.z, r.x + pitch, r.y, r.z)
    end
    SetParticleFxLoopedScale(line.fx, cfg[style][3] * Util.clamp(line.bar / 5, 0.5, 1.5) * (line.kind == 'M' and 1.6 or 1.0))
end

Water.pitch = 0.0
Stream.on('line', {
    enter = function(id, d) lines[id] = d end,
    update = function(id, d)
        local line = lines[id]
        if not line then return end
        for key, value in pairs(d) do line[key] = value end
        updateJet(line)
    end,
    leave = function(id)
        local line = lines[id]
        lines[id] = nil
        if line then stopJet(line) dropRope(line) end
    end,
})

CreateThread(function()
    while true do
        local jets = false
        for id, line in pairs(lines) do
            updateRope(id, line)
            if lines[id] == line then updateJet(line) end
            jets = jets or line.on
        end
        Wait(next(lines) and (jets and 150 or 400) or 1200)
    end
end)

-- ---------------------------------------------------------------------------
-- Leitung in der Hand
-- ---------------------------------------------------------------------------
local ANIM = { 'weapons@heavy@minigun', 'idle_2_aim_right_med' }

local function sourceCoords(from)
    if from.t == 'truck' then
        local truck = FW.netEntity(from.id)
        return truck and GetEntityCoords(truck)
    elseif from.t == 'dist' then
        return Place.coords(from.id)
    end
    return vec3(from.x, from.y, from.z)
end

local function carry(mine)
    local monitor = mine.kind == 'M'
    local spraying, mode, lastHit, lastCheck, tooFar = false, 'jet', 0, 0, false
    local label = cfg.hoses[mine.kind].label
    if not monitor then lib.requestAnimDict(ANIM[1]) end

    while held == mine do
        Wait(0)
        for _, control in ipairs({ 24, 25, 37, 47, 140, 141, 142, 257, 263 }) do DisableControlAction(0, control, true) end
        if IsEntityDead(cache.ped) or IsPedRagdoll(cache.ped) or (cache.vehicle and not monitor) then
            FW.request('water', 'release')
            break
        end
        if not monitor then
            SetPedMoveRateOverride(cache.ped, mine.slow)
            if mine.kind == 'B' then DisableControlAction(0, 21, true) end
            if IsDisabledControlJustPressed(0, 73) then FW.request('water', 'release') Wait(300) end
        end
        if IsDisabledControlJustPressed(0, 47) then
            mode = mode == 'jet' and 'spray' or 'jet'
            TriggerServerEvent('ms_firejob:spray:state', spraying, mode)
        end

        local want = IsDisabledControlPressed(0, 24) and not IsPedSwimming(cache.ped)
        if want ~= spraying then
            spraying = want
            TriggerServerEvent('ms_firejob:spray:state', spraying, mode)
            if spraying and not monitor then
                TaskPlayAnim(cache.ped, ANIM[1], ANIM[2], 4.0, 4.0, -1, 49, 0.0, false, false, false)
            elseif not monitor then
                StopAnimTask(cache.ped, ANIM[1], ANIM[2], 2.0)
            end
        end
        if spraying then
            local _, rot = FW.camDirection()
            Water.pitch = rot.x
            if not IsEntityAttached(cache.ped) then SetEntityHeading(cache.ped, rot.z) end
            if GetGameTimer() - lastHit > 400 then
                lastHit = GetGameTimer()
                local line = lines[mine.id]
                local bar = line and line.bar or 0
                Hud.loop('water', bar >= cfg.minBar and 0.5 or 0.0)
                local coords = Fires.aim(Util.sprayRange(bar, mode, mine.kind))
                TriggerServerEvent('ms_firejob:spray:hit', coords, rot.x, rot.z % 360.0)
            end
        else
            Hud.loop('water', 0.0)
        end

        if GetGameTimer() - lastCheck > 500 then
            lastCheck = GetGameTimer()
            local from = not monitor and sourceCoords(mine.from)
            local gap = from and #(from - GetEntityCoords(cache.ped)) or 0
            tooFar = gap > mine.length - 3.0
            FW.hint('hose', ('**%s**%s  \n[Linke Maus] Wasser marsch  \n[G] %s%s'):format(label, monitor and '' or (' %d / %d m'):format(math.floor(gap), mine.length),
                mode == 'jet' and 'Vollstrahl' or 'Sprühstrahl', monitor and '' or tooFar and '  \n**Der Schlauch ist gleich zu Ende!**' or '  \n[X] Aufrollen'))
        end
    end
    Hud.loop('water', 0.0)
    Hud.hose(nil)
    FW.hint('hose', nil)
    if not monitor then StopAnimTask(cache.ped, ANIM[1], ANIM[2], 2.0) end
end

RegisterNetEvent('ms_firejob:water:held', function(data)
    held = data
    if data then CreateThread(function() carry(data) end) end
end)

RegisterNetEvent('ms_firejob:water:hud', function(data)
    if held then Hud.hose(data) end
end)

-- ---------------------------------------------------------------------------
-- Eingebauter Wasserwerfer, zum Beispiel am firetruk aus GTA
-- ---------------------------------------------------------------------------
local function cannon(vehicle)
    local data = vehicle and Water.config(vehicle)
    if not data or not data.cannon then return end
    CreateThread(function()
        while cache.vehicle == vehicle do
            Wait(400)
            if cache.seat == -1 and Bridge.isFire() and (IsControlPressed(0, 69) or IsControlPressed(0, 24)) then
                local coords, hit = Fires.aim(38.0)
                if hit then TriggerServerEvent('ms_firejob:cannon', net(vehicle), coords) end
            end
        end
    end)
end
lib.onCache('vehicle', function(vehicle) SetTimeout(0, function() cannon(vehicle) end) end)
