if not Config.EnableCamping then return end
-- CAMPING (Client): Zelt, Klappstuhl, Lagerfeuer (Partikel), Stress-Abbau in der Nähe, Marshmallow, Gitarre
local cfg = Config.Camping
local playingGuitar, guitarProp = false, nil
local listeners = {} -- [serverId] = true (spielende Gitarristen)
local soundLoop = false

---------------------------------------------------------------------
-- Zelt & Stuhl
---------------------------------------------------------------------
local function useAt(obj, scenario, zOff, headingOff)
    local p = obj.coords
    TaskStartScenarioAtPosition(cache.ped, scenario, p.x, p.y, p.z + (zOff or 0.5), (obj.heading + (headingOff or 180.0)) % 360.0, 0, true, true)
end

Placeables.registerKind('tent', {
    model = cfg.Models.tent, label = _L('camp_tent'),
    options = function(obj)
        return {
            { name = 'fz_tent_rest', label = _L('camp_rest'), icon = 'bed', onSelect = function() useAt(obj, 'WORLD_HUMAN_SUNBATHE_BACK', 0.3, 0.0) end },
            { name = 'fz_tent_up', label = _L('stand_up'), icon = 'person-walking', onSelect = function() ClearPedTasks(cache.ped) end },
        }
    end,
})

Placeables.registerKind('chair', {
    model = cfg.Models.chair, label = _L('camp_chair'),
    options = function(obj)
        return {
            { name = 'fz_chair_sit', label = _L('camp_sit'), icon = 'chair', onSelect = function() useAt(obj, 'PROP_HUMAN_SEAT_CHAIR_MP_PLAYER', 0.5, 180.0) end },
            { name = 'fz_chair_up', label = _L('stand_up'), icon = 'person-walking', onSelect = function() ClearPedTasks(cache.ped) end },
        }
    end,
})

---------------------------------------------------------------------
-- Lagerfeuer
---------------------------------------------------------------------
local function startFire(obj)
    if obj.fx or not obj.data.lit then return end
    lib.requestNamedPtfxAsset('core')
    UseParticleFxAsset('core')
    obj.fx = StartParticleFxLoopedAtCoord('ent_amb_beach_campfire', obj.coords.x, obj.coords.y, obj.coords.z + 0.1, 0.0, 0.0, 0.0, 1.0, false, false, false, false)
    -- Stress-Abbau nur, solange man sich am Feuer aufhält
    obj.stressPoint = lib.points.new({
        coords = obj.coords, distance = cfg.FireRadius,
        onEnter = function(self)
            self.active = true
            CreateThread(function()
                while self.active do
                    Wait(cfg.StressTick * 1000)
                    if self.active then Utils.emit('camp:stress') end
                end
            end)
        end,
        onExit = function(self) self.active = false end,
    })
end

local function stopFire(obj)
    if obj.fx then StopParticleFxLooped(obj.fx, false) obj.fx = nil end
    if obj.stressPoint then obj.stressPoint.active = false obj.stressPoint:remove() obj.stressPoint = nil end
end

Placeables.registerKind('campfire', {
    model = cfg.Models.campfire, label = _L('camp_fire'),
    options = function(obj)
        return {
            { name = 'fz_fire_light', label = _L('camp_light'), icon = 'fire', canInteract = function() return not obj.data.lit end, onSelect = function()
                if lib.progressBar({ duration = 4000, label = _L('camp_lighting'), canCancel = true, disable = { move = true, combat = true },
                    anim = { dict = 'amb@medic@standing@kneel@base', clip = 'base' } }) then
                    Utils.call('camp:light', obj.id)
                end
            end },
        }
    end,
    onSpawn = startFire,
    onDespawn = stopFire,
    onUpdate = function(obj) if obj.data.lit then startFire(obj) else stopFire(obj) end end,
})

---------------------------------------------------------------------
-- Marshmallow rösten
---------------------------------------------------------------------
Utils.on('client:roast', function(token)
    CBridge.disarm()
    local stick = Utils.attachProp(cache.ped, cfg.Models.stick, 57005, vec3(0.13, 0.05, -0.02), vec3(-60.0, 0.0, 0.0))
    Utils.playAnim(cache.ped, 'amb@world_human_drinking@coffee@male@idle_a', 'idle_c', 49)
    Utils.notify(_L('camp_roasting'), 'inform')
    Wait(2500)
    local first = lib.skillCheck({ 'easy' })
    local second = first and lib.skillCheck({ 'medium' })
    Wait(1000)
    ClearPedTasks(cache.ped)
    Utils.deleteEntity(stick)
    local quality = (first and second) and 'perfect' or (first and 'ok' or 'burnt')
    Utils.call('camp:roasted', token, quality)
    Utils.notify(_L('camp_marshmallow_' .. quality), quality == 'burnt' and 'error' or 'success')
    if quality ~= 'burnt' then
        lib.progressBar({ duration = 2500, label = _L('camp_eating'), disable = { combat = true },
            anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger', flag = 49 } })
    end
end)

---------------------------------------------------------------------
-- Gitarre (Emote + Sound mit Distanz-Lautstärke)
---------------------------------------------------------------------
local function updateSounds()
    if soundLoop then return end
    soundLoop = true
    CreateThread(function()
        while next(listeners) do
            local myPos = GetEntityCoords(cache.ped)
            for src in pairs(listeners) do
                local player = GetPlayerFromServerId(src)
                local vol = 0.0
                if player ~= -1 then
                    local d = #(GetEntityCoords(GetPlayerPed(player)) - myPos)
                    vol = d < cfg.GuitarRange and (1.0 - d / cfg.GuitarRange) * 0.7 or 0.0
                end
                Utils.nui('sound', { id = 'guitar_' .. src, url = cfg.GuitarSound, volume = vol, loop = true })
            end
            Wait(400)
        end
        soundLoop = false
    end)
end

Utils.on('client:guitar', function(src, state)
    if state then
        listeners[src] = true
        updateSounds()
    else
        listeners[src] = nil
        Utils.nui('sound', { id = 'guitar_' .. src, stop = true })
    end
    if src == cache.serverId then
        playingGuitar = state
        if state then
            CBridge.disarm()
            guitarProp = Utils.attachProp(cache.ped, `prop_acc_guitar_01`, 24818, vec3(-0.1, 0.31, 0.1), vec3(0.0, 20.0, 150.0))
            Utils.playAnim(cache.ped, 'amb@world_human_musician@guitar@male@base', 'base', 49)
            Utils.notify(_L('camp_guitar_help'), 'inform')
            CreateThread(function()
                while playingGuitar do
                    Wait(250)
                    if IsControlPressed(0, 177) or IsPedRagdoll(cache.ped) or cache.vehicle then
                        Utils.emit('camp:guitarStop')
                        break
                    end
                end
            end)
        else
            Utils.deleteEntity(guitarProp)
            guitarProp = nil
            ClearPedTasks(cache.ped)
        end
    end
end)
