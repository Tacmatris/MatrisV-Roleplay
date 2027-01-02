-- =====================================================================
--  Sichtbare Effekte
--
--  Fx.Cast()  spielt einen Effekt sofort lokal ab und schickt ihn über den
--             Server an alle im Umkreis.
--  Fx.Beam()  Dauerstrahl. Der Anwender zeichnet jeden Frame, andere bekommen
--             nur alle TickMs eine Position und blenden flüssig dazwischen.
--  Loops      Schild und Blitzspur kommen aus dem GlobalState des Servers.
-- =====================================================================

Fx = {}

local myServerId = GetPlayerServerId(PlayerId())
local loadedAssets = {}

-- ---------------------------------------------------------------------
--  Partikel
-- ---------------------------------------------------------------------

local function loadAsset(asset)
    if HasNamedPtfxAssetLoaded(asset) then
        loadedAssets[asset] = true
        return true
    end
    RequestNamedPtfxAsset(asset)
    local timeout = GetGameTimer() + 2000
    while not HasNamedPtfxAssetLoaded(asset) do
        if GetGameTimer() > timeout then
            print(('[matris_powers] Partikel-Bibliothek "%s" wurde nicht geladen'):format(asset))
            return false
        end
        Wait(0)
    end
    loadedAssets[asset] = true
    return true
end

-- Einmaliger Partikeleffekt aus Config.Fx
function Fx.Burst(key, pos, scale, rot)
    rot = rot or vector3(0.0, 0.0, 0.0)
    for _, fx in ipairs(Config.Fx[key]) do
        if loadAsset(fx[1]) then
            UseParticleFxAsset(fx[1])
            StartParticleFxNonLoopedAtCoord(fx[2], pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, fx[3] * (scale or 1.0), false, false, false)
        end
    end
end

-- Dauerhafte Partikel an einem Entity, gibt die Handles zurück
function Fx.Attach(key, entity, offset)
    local handles = {}
    for _, fx in ipairs(Config.Fx[key]) do
        if loadAsset(fx[1]) and DoesEntityExist(entity) then
            UseParticleFxAsset(fx[1])
            handles[#handles + 1] = StartParticleFxLoopedOnEntity(fx[2], entity, offset.x, offset.y, offset.z, 0.0, 0.0, 0.0, fx[3], false, false, false)
        end
    end
    return handles
end

function Fx.Detach(handles)
    for _, handle in ipairs(handles) do StopParticleFxLooped(handle, false) end
end

-- ---------------------------------------------------------------------
--  Zeichnen mit Linien (unabhängig von Partikeln immer sichtbar)
-- ---------------------------------------------------------------------

-- Zwei Achsen senkrecht zu einer Richtung
local function perpendicular(dir)
    local up = math.abs(dir.z) > 0.95 and vector3(1.0, 0.0, 0.0) or vector3(0.0, 0.0, 1.0)
    local side = Util.Normalize(vector3(dir.y * up.z - dir.z * up.y, dir.z * up.x - dir.x * up.z, dir.x * up.y - dir.y * up.x))
    local top = vector3(side.y * dir.z - side.z * dir.y, side.z * dir.x - side.x * dir.z, side.x * dir.y - side.y * dir.x)
    return side, top
end

local function line(a, b, color, alpha)
    DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, color[1], color[2], color[3], alpha)
end

local function light(pos, color, range, intensity)
    DrawLightWithRange(pos.x, pos.y, pos.z, color[1], color[2], color[3], range, intensity)
end

local function sphere(pos, radius, color, alpha)
    DrawMarker(28, pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, radius, radius, radius,
        color[1], color[2], color[3], alpha, false, false, 2, false, nil, nil, false)
end

local function ring(center, side, top, radius, color, alpha)
    local segments = 28
    local previous = center + side * radius
    for i = 1, segments do
        local angle = i / segments * math.pi * 2
        local point = center + side * (math.cos(angle) * radius) + top * (math.sin(angle) * radius)
        line(previous, point, color, alpha)
        previous = point
    end
end

-- draw(t) läuft jeden Frame, t geht von 0 bis 1
local function animate(duration, draw)
    CreateThread(function()
        local start = GetGameTimer()
        while true do
            local t = (GetGameTimer() - start) / duration
            if t >= 1.0 then return end
            draw(t)
            Wait(0)
        end
    end)
end

-- Schockwelle: mehrere Ringe, die sich ausdehnen und verblassen
local function shockwave(pos, axis, radius, duration, color, lightColor)
    local side, top = perpendicular(axis)
    animate(duration, function(t)
        local eased = 1.0 - (1.0 - t) * (1.0 - t)
        local alpha = math.floor(230 * (1.0 - t))
        for i = 0, 3 do
            ring(pos, side, top, radius * eased * (1.0 - i * 0.05), color, alpha)
        end
        light(pos, lightColor or color, radius * 1.5, 6.0 * (1.0 - t))
    end)
end

-- Kamera-Wackeln, schwächer mit der Entfernung
local function shakeNear(pos, range, strength, name)
    local distance = #(GetEntityCoords(cache.ped) - pos)
    if distance < range then
        ShakeGameplayCam(name or 'SMALL_EXPLOSION_SHAKE', strength * (1.0 - distance / range))
    end
end

local WHITE = { 235, 240, 255 }
local DUST = { 210, 190, 160 }
local BOLT = { 170, 200, 255 }
local UP = vector3(0.0, 0.0, 1.0)

-- ---------------------------------------------------------------------
--  Spieler und Knochen
-- ---------------------------------------------------------------------

local BONE_EYE_L, BONE_EYE_R, BONE_HEAD, BONE_HAND_R = 25260, 27474, 31086, 57005
Fx.BONE_HAND_R = BONE_HAND_R

local function pedOf(serverId)
    if serverId == myServerId then return cache.ped end
    local player = GetPlayerFromServerId(serverId)
    if player == -1 then return nil end
    local ped = GetPlayerPed(player)
    return ped ~= 0 and DoesEntityExist(ped) and ped or nil
end

local function eyePositions(ped)
    if GetPedBoneIndex(ped, BONE_EYE_L) ~= -1 and GetPedBoneIndex(ped, BONE_EYE_R) ~= -1 then
        return GetPedBoneCoords(ped, BONE_EYE_L, 0.0, 0.0, 0.0), GetPedBoneCoords(ped, BONE_EYE_R, 0.0, 0.0, 0.0)
    end
    -- Modelle ohne Gesichtsknochen: links und rechts neben der Kopfmitte
    local head = GetPedBoneCoords(ped, BONE_HEAD, 0.07, 0.09, 0.0)
    local _, right = GetEntityMatrix(ped)
    return head - right * 0.035, head + right * 0.035
end

-- ---------------------------------------------------------------------
--  Dauerstrahlen
-- ---------------------------------------------------------------------

local beams = {}        -- [Server-ID] = { kind, target, shown, expires }
local beamThread = false

local function drawLaser(ped, target)
    local color, thickness = Config.Laser.Color, Config.Laser.Thickness
    local left, right = eyePositions(ped)
    for _, eye in ipairs({ left, right }) do
        -- DrawLine ist nur 1 Pixel dünn: ein Bündel Linien ergibt einen dicken Strahl
        local side, top = perpendicular(Util.Normalize(target - eye))
        for i = 0, 7 do
            local angle = i * math.pi / 4
            local offset = (side * math.cos(angle) + top * math.sin(angle)) * thickness
            line(eye + offset * 0.5, target + offset, color, 170)
        end
        line(eye, target, { 255, 190, 170 }, 255) -- heller Kern
        sphere(eye, 0.025, color, 220)
    end
    light(left, color, 1.5, 4.0)
    light(target, color, 5.0, 8.0)
end

local function drawIce(ped, target)
    local color = Config.Freeze.Color
    local mouth = GetPedBoneCoords(ped, BONE_HEAD, 0.02, 0.14, 0.0)
    local side, top = perpendicular(Util.Normalize(target - mouth))
    local time = GetGameTimer() / 60
    for i = 0, 11 do -- zum Ziel hin breiter werdender, flimmernder Kegel
        local angle = i * math.pi / 6 + time * 0.15
        local width = 0.35 + 0.15 * math.sin(time + i)
        line(mouth, target + (side * math.cos(angle) + top * math.sin(angle)) * width, color, 70)
    end
    light(mouth, color, 3.0, 2.0)
    light(target, color, 4.0, 3.0)
end

local function drawGrip(ped, target)
    local color = Config.Telekinesis.Color
    local hand = GetPedBoneCoords(ped, BONE_HAND_R, 0.0, 0.0, 0.0)
    local side, top = perpendicular(Util.Normalize(target - hand))
    local time = GetGameTimer() / 90
    for strand = 0, 2 do -- drei verdrehte Energiefäden von der Hand zum Ziel
        local previous = hand
        for i = 1, 12 do
            local t = i / 12
            local swing = math.sin(t * math.pi) * 0.25
            local angle = time + t * 6.0 + strand * 2.1
            local point = Util.Lerp(hand, target, t) + side * (math.cos(angle) * swing) + top * (math.sin(angle) * swing)
            line(previous, point, color, 190)
            previous = point
        end
    end
    light(target, color, 6.0, 5.0)
    light(hand, color, 2.0, 3.0)
end

local BEAM_DRAW = { laser = drawLaser, freeze = drawIce, telekinesis = drawGrip }
local BEAM_SOUND = { laser = 'laser', freeze = 'ice', telekinesis = 'grip' }

local function startBeamThread()
    if beamThread then return end
    beamThread = true
    CreateThread(function()
        local nextSound = 0
        while next(beams) do
            local now = GetGameTimer()
            local updateSound = now >= nextSound
            if updateSound then nextSound = now + 200 end

            for serverId, beam in pairs(beams) do
                local ped = pedOf(serverId)
                if now > beam.expires or not ped then
                    beams[serverId] = nil
                    Sound.Stop('beam' .. serverId)
                else
                    if serverId == myServerId then
                        beam.shown = beam.target
                    else
                        beam.shown = Util.Lerp(beam.shown, beam.target, math.min(1.0, GetFrameTime() * 12.0))
                    end
                    BEAM_DRAW[beam.kind](ped, beam.shown)
                    if updateSound then
                        Sound.Loop('beam' .. serverId, BEAM_SOUND[beam.kind], GetEntityCoords(ped))
                    end
                end
            end
            Wait(0)
        end
        beamThread = false
    end)
end

local function setBeam(serverId, kind, target)
    if not target then
        if beams[serverId] then
            beams[serverId] = nil
            Sound.Stop('beam' .. serverId)
        end
        return
    end
    local beam = beams[serverId]
    if not beam or beam.kind ~= kind then
        if beam then Sound.Stop('beam' .. serverId) end
        beam = { kind = kind, shown = target }
        beams[serverId] = beam
    end
    beam.target = target
    beam.expires = GetGameTimer() + 1200 -- falls das Stopp-Event verloren geht
    startBeamThread()
end

-- Partikel eines Strahls, läuft nur im Tick und nie pro Frame
local function beamTick(serverId, kind, target, hit)
    if kind == 'laser' and hit then
        Fx.Burst('LaserHit', target)
    elseif kind == 'freeze' then
        local ped = pedOf(serverId)
        if not ped then return end
        local mouth = GetPedBoneCoords(ped, BONE_HEAD, 0.02, 0.14, 0.0)
        for i = 1, 4 do
            Fx.Burst('Ice', Util.Lerp(mouth, target, i / 4), 0.4 + i * 0.25)
        end
    end
end

-- Jeden Frame vom Anwender aufgerufen. sync = true alle TickMs,
-- hit = der Strahl trifft etwas (dann sprühen Funken).
function Fx.Beam(kind, target, sync, hit)
    setBeam(myServerId, kind, target)
    if sync then
        beamTick(myServerId, kind, target, hit)
        TriggerServerEvent(EVENT .. 'server:beam', kind, target, hit == true)
    end
end

function Fx.StopBeam(kind)
    setBeam(myServerId, kind, nil)
    TriggerServerEvent(EVENT .. 'server:beam', kind, false)
end

RegisterNetEvent(EVENT .. 'client:beam', function(serverId, kind, target, hit)
    if GetInvokingResource() then return end
    setBeam(serverId, kind, target)
    if target then beamTick(serverId, kind, target, hit) end
end)

-- ---------------------------------------------------------------------
--  Einmalige Effekte: play[name](a, b, serverId)
-- ---------------------------------------------------------------------

local play = {}

function play.punch(pos, dir)
    Sound.Play('punch', pos, 70.0)
    shockwave(pos, dir, 2.6, 320, WHITE)
    shockwave(pos + dir * 1.5, dir, 3.8, 450, WHITE)
    shakeNear(pos, 15.0, 0.25)
    Fx.Burst('Punch', pos)
end

function play.kick(pos, dir)
    Sound.Play('punch', pos, 90.0)
    shockwave(pos, UP, 6.0, 450, WHITE)
    shockwave(pos + dir, dir, 3.5, 400, WHITE)
    shakeNear(pos, 18.0, 0.35)
    Fx.Burst('Punch', pos, 1.5)
    Fx.Burst('Shockwave', pos, 0.6)
end

function play.landing(pos)
    Sound.Play('slam', pos, 140.0)
    for i = 1, 3 do shockwave(pos + UP * (0.1 * i), UP, Config.Landing.Radius * i / 3, 450 + i * 150, DUST) end
    shakeNear(pos, 45.0, 0.9, 'LARGE_EXPLOSION_SHAKE')
    Fx.Burst('Ground', pos, 1.6)
    Fx.Burst('Shockwave', pos)
end

function play.slam(origin, dir)
    Sound.Play('slam', origin, 120.0)
    shakeNear(origin, 30.0, 0.5)
    Fx.EachSlamStep(origin, dir, function(pos, step)
        shockwave(pos + UP * 0.15, UP, Config.Slam.StepRadius, 380, DUST)
        shakeNear(pos, 20.0, 0.35)
        Fx.Burst('Ground', pos)
        if step % 2 == 0 then Sound.Play('rock', pos, 80.0) end
    end)
end

function play.boost(pos, dir)
    Sound.Play('boom', pos, 200.0)
    shockwave(pos, dir, 7.0, 550, WHITE)
    Fx.Burst('Boost', pos)
end

function play.grip(pos)
    Sound.Play('grip', pos, 50.0)
    Fx.Burst('Grip', pos)
end

function play.shieldhit(pos)
    Sound.Play('shield', pos, 40.0)
    animate(220, function(t) sphere(pos, 0.25 + t * 0.5, Config.Shield.Color, math.floor(160 * (1.0 - t))) end)
    Fx.Burst('ShieldHit', pos)
end

function play.blink(from, to)
    Sound.Play('blink', from, 60.0)
    Sound.Play('blink', to, 60.0)
    Fx.Burst('BlinkOut', from)
    Fx.Burst('BlinkIn', to)
end

-- Blitz: gezackte Linie vom Himmel, für alle mit Donner und Himmelsleuchten
function play.lightning(target)
    ForceLightningFlash()
    local sky = target + vector3(math.random(-25, 25) + 0.0, math.random(-25, 25) + 0.0, 140.0)

    local function buildBolt(from, to, parts, spread)
        local points = { from }
        for i = 1, parts - 1 do
            points[#points + 1] = Util.Lerp(from, to, i / parts)
                + vector3((math.random() - 0.5) * spread, (math.random() - 0.5) * spread, 0.0)
        end
        points[#points + 1] = to
        return points
    end

    local bolts, nextShape = {}, 0
    animate(420, function(t)
        local now = GetGameTimer()
        if now >= nextShape then -- alle 70 ms eine neue Form, dadurch zuckt der Blitz
            nextShape = now + 70
            bolts = { buildBolt(sky, target, 18, 9.0) }
            for _ = 1, 3 do -- Seitenarme
                local start = bolts[1][math.random(4, 14)]
                bolts[#bolts + 1] = buildBolt(start, start + vector3((math.random() - 0.5) * 40.0, (math.random() - 0.5) * 40.0, -25.0), 6, 4.0)
            end
        end
        local alpha = math.floor(255 * (1.0 - t * t))
        for index, points in ipairs(bolts) do
            local width = index == 1 and 0.14 or 0.05
            for i = 1, #points - 1 do
                for offset = -2, 2 do
                    local shift = vector3(offset * width * 0.5, offset * width * 0.5, 0.0)
                    line(points[i] + shift, points[i + 1] + shift, offset == 0 and WHITE or BOLT, alpha)
                end
            end
        end
        light(target + UP, BOLT, 45.0, 25.0 * (1.0 - t))
    end)

    Sound.Play('thunder', target, 350.0)
    shakeNear(target, 60.0, 0.8, 'MEDIUM_EXPLOSION_SHAKE')
    shockwave(target + UP * 0.2, UP, Config.Lightning.Radius, 400, BOLT)
    Fx.Burst('Lightning', target)
end

-- Schall-Schrei: Ringe wandern den Kegel entlang
function play.scream(origin, dir)
    local range = Config.Scream.Range
    local side, top = perpendicular(dir)
    Sound.Play('scream', origin, 110.0)
    animate(900, function(t)
        for i = 0, 6 do
            local progress = t * 1.5 - i * 0.08
            if progress > 0.0 and progress < 1.0 then
                ring(origin + dir * (progress * range), side, top, 0.3 + progress * range * 0.45, WHITE, math.floor(200 * (1.0 - progress)))
            end
        end
    end)

    -- Wer im Kegel steht, dem wackelt das Bild
    local coords = GetEntityCoords(cache.ped)
    if #(coords - origin) <= range and Impact.Cone(origin, dir, Config.Scream.ConeDot)(coords) then
        ShakeGameplayCam('LARGE_EXPLOSION_SHAKE', Config.Scream.Shake)
    end
end

-- EMP: Welle, flackernde Scheinwerfer und Straßenlaternen
function play.emp(pos)
    local cfg = Config.Emp
    Sound.Play('emp', pos, 160.0)
    for i = 1, 4 do shockwave(pos + UP * (i * 0.4), UP, cfg.Radius, 700 + i * 120, Config.Shield.Color) end
    shakeNear(pos, cfg.Radius, 0.4)

    CreateThread(function()
        local vehicles = {}
        for _, vehicle in ipairs(GetGamePool('CVehicle')) do
            if #(GetEntityCoords(vehicle) - pos) <= cfg.Radius then vehicles[#vehicles + 1] = vehicle end
        end

        local cityLights = cfg.CityLights and #(GetEntityCoords(cache.ped) - pos) <= cfg.Radius * 3
        local finish = GetGameTimer() + cfg.FlickerMs
        local on = false
        while GetGameTimer() < finish do
            on = not on
            for _, vehicle in ipairs(vehicles) do
                if DoesEntityExist(vehicle) then SetVehicleLights(vehicle, on and 2 or 1) end
            end
            if cityLights then SetArtificialLightsState(not on) end
            Wait(math.random(50, 170))
        end
        if cityLights then SetArtificialLightsState(false) end

        local function setAll(state)
            for _, vehicle in ipairs(vehicles) do
                if DoesEntityExist(vehicle) then SetVehicleLights(vehicle, state) end
            end
        end
        setAll(1) -- aus
        Wait(math.max(0, cfg.Duration - cfg.FlickerMs))
        setAll(0) -- wieder normal
    end)

    Fx.Burst('Emp', pos)
end

-- Feuerball: fliegt bei jedem Client lokal nach derselben Formel.
-- onHit bekommt nur der Werfer, er löst die (vom Spiel synchronisierte) Explosion aus.
local function flyFireball(origin, dir, onHit)
    local cfg = Config.Fireball
    local color = { 255, 120, 20 }
    Sound.Play('fire', origin, 70.0)

    CreateThread(function()
        Fx.Burst('FireballHand', origin)

        -- Unsichtbarer kleiner Träger für die Flammen, nur lokal
        local model = GetHashKey('prop_tennis_ball')
        local carrier, flames = nil, {}
        if pcall(lib.requestModel, model, 1500) then
            carrier = CreateObject(model, origin.x, origin.y, origin.z, false, false, false)
            SetEntityAlpha(carrier, 0, false)
            SetEntityCollision(carrier, false, false)
            FreezeEntityPosition(carrier, true)
            SetModelAsNoLongerNeeded(model)
            flames = Fx.Attach('FireballLoop', carrier, vector3(0.0, 0.0, 0.0))
        end

        local pos, travelled, nextTrail = origin, 0.0, 0
        local hit = false
        while travelled < cfg.Range and not hit do
            local step = cfg.Speed * GetFrameTime()
            local goal = pos + dir * step
            local wasHit, coords = Util.Raycast(pos, goal)
            hit, pos, travelled = wasHit, coords, travelled + step

            if carrier then SetEntityCoordsNoOffset(carrier, pos.x, pos.y, pos.z, false, false, false) end
            sphere(pos, 0.16, { 255, 210, 90 }, 230)
            sphere(pos, 0.26, color, 110)
            light(pos, color, 9.0, 10.0)

            local now = GetGameTimer()
            if now >= nextTrail then
                nextTrail = now + 60
                Fx.Burst('FireballTrail', pos)
            end
            Wait(0)
        end

        Fx.Detach(flames)
        if carrier then DeleteEntity(carrier) end
        if onHit then onHit(pos) end
    end)
end

function play.fireball(origin, dir)
    flyFireball(origin, dir)
end

-- Bodenriss: ruft für jeden Einschlag callback(pos, step) auf. Wird vom Effekt
-- und von der Wirkung benutzt, damit beides exakt zusammenpasst.
function Fx.EachSlamStep(origin, dir, callback)
    CreateThread(function()
        local cfg = Config.Slam
        local height = origin.z
        for step = 1, cfg.Steps do
            local pos = vector3(origin.x + dir.x * step * cfg.StepDistance, origin.y + dir.y * step * cfg.StepDistance, height)
            pos = Util.GroundAt(pos, 4.0, 8.0) -- folgt Hügeln und Treppen
            height = pos.z
            callback(pos, step)
            Wait(cfg.StepMs)
        end
    end)
end

-- Effekt lokal abspielen und an alle im Umkreis schicken
function Fx.Cast(name, a, b, onHit)
    if name == 'fireball' then
        flyFireball(a, b, onHit)
    else
        CreateThread(function() play[name](a, b) end)
    end
    TriggerServerEvent(EVENT .. 'server:fx', name, a, b)
end

RegisterNetEvent(EVENT .. 'client:fx', function(_, name, a, b)
    if GetInvokingResource() or not play[name] then return end
    play[name](a, b)
end)

-- ---------------------------------------------------------------------
--  Schild und Blitzspur aller Spieler (aus dem GlobalState)
-- ---------------------------------------------------------------------

local loops = {}        -- [Server-ID] = { shield = true, speed = true }
local trails = {}       -- [Server-ID] = Partikel-Handles
local loopThread = false

local function drawShield(ped)
    local cfg = Config.Shield
    local pos = GetEntityCoords(ped)
    local time = GetGameTimer() / 1000
    local pulse = 0.5 + 0.5 * math.sin(time * 3.0)
    sphere(pos, cfg.Radius, cfg.Color, math.floor(22 + 18 * pulse))
    for i = 0, 2 do -- drei kreisende Ringe, dadurch schimmert die Kugel
        local angle = time * 1.4 + i * math.pi / 3
        local side = vector3(math.cos(angle), math.sin(angle), 0.0)
        ring(pos, side, UP, cfg.Radius, cfg.Color, math.floor(60 + 60 * pulse))
    end
    light(pos, cfg.Color, cfg.Radius * 2.5, 1.5 + pulse)
end

local function stopTrail(serverId)
    if trails[serverId] then
        Fx.Detach(trails[serverId])
        trails[serverId] = nil
    end
end

local function startLoopThread()
    if loopThread then return end
    loopThread = true
    CreateThread(function()
        local visible, nextScan = {}, 0
        while next(loops) do
            -- Wer in der Nähe ist, wird nur alle 300 ms geprüft
            local now = GetGameTimer()
            if now >= nextScan then
                nextScan = now + 300
                visible = {}
                local me = GetEntityCoords(cache.ped)
                for serverId, powers in pairs(loops) do
                    local ped = pedOf(serverId)
                    local near = ped and #(GetEntityCoords(ped) - me) < 120.0
                    if near and powers.shield then visible[#visible + 1] = serverId end

                    local running = near and powers.speed and not IsPedInAnyVehicle(ped, false) and GetEntitySpeed(ped) > 12.0
                    if running and not trails[serverId] then
                        trails[serverId] = Fx.Attach('SpeedTrail', ped, vector3(0.0, -0.3, 0.1))
                    elseif not running then
                        stopTrail(serverId)
                    end
                end
                for serverId in pairs(trails) do
                    if not loops[serverId] then stopTrail(serverId) end
                end
            end

            for _, serverId in ipairs(visible) do
                local ped = loops[serverId] and pedOf(serverId)
                if ped then drawShield(ped) end
            end
            -- Ohne sichtbares Schild schläft der Thread
            Wait(#visible > 0 and 0 or 300)
        end
        for serverId in pairs(trails) do stopTrail(serverId) end
        loopThread = false
    end)
end

local function applyLoops(value)
    loops = {}
    for key, powers in pairs(value or {}) do loops[tonumber(key)] = powers end
    if next(loops) then startLoopThread() end
end

AddStateBagChangeHandler('matris_powers_loops', 'global', function(_, _, value)
    applyLoops(value)
end)
CreateThread(function() applyLoops(GlobalState.matris_powers_loops) end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for serverId in pairs(trails) do stopTrail(serverId) end
    for asset in pairs(loadedAssets) do RemoveNamedPtfxAsset(asset) end
end)
