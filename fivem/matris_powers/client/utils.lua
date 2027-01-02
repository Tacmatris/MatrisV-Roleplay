-- =====================================================================
--  Hilfsfunktionen: Zustand, Raycast, Animationen, Kamera, Sound
-- =====================================================================

-- Gemeinsamer Zustand aller Client-Dateien
Core = {
    active = {},        -- [kraft] = true
    any = false,        -- mindestens eine Kraft aktiv
    flying = false,
    gripping = false,   -- Telekinese hält gerade etwas
}

-- Jede Kraft trägt sich hier ein: { enable, disable, press, release }
Abilities = {}

EVENT = 'matris_powers:'

Util = {}

local cooldowns, cooldownCount = {}, 0

-- true, wenn die Kraft bereit ist (und startet dann die Abklingzeit)
function Util.Ready(id, ms)
    local now = GetGameTimer()
    if cooldowns[id] and now < cooldowns[id] then return false end
    if not cooldowns[id] then
        -- Abgelaufene Einträge ab und zu entfernen (es gibt welche pro getroffenem Entity)
        cooldownCount = cooldownCount + 1
        if cooldownCount > 200 then
            cooldownCount = 0
            for key, expires in pairs(cooldowns) do
                if now >= expires then cooldowns[key] = nil end
            end
        end
    end
    cooldowns[id] = now + ms
    return true
end

-- Kann der Spieler gerade eine Kraft einsetzen?
function Util.CanUse()
    local ped = cache.ped
    return not IsEntityDead(ped)
        and not IsPedInAnyVehicle(ped, true)
        and not IsPauseMenuActive()
        and not Impact.selfFrozen
end

function Util.Lerp(a, b, t)
    return a + (b - a) * t
end

function Util.Normalize(v)
    local length = #v
    if length < 0.0001 then return vector3(0.0, 0.0, 0.0) end
    return v / length
end

-- ---------------------------------------------------------------------
--  Raycast
-- ---------------------------------------------------------------------

-- 1 Welt, 2 Fahrzeuge, 4+8 Personen, 16 Objekte, 256 Vegetation
local RAY_ALL = 1 | 2 | 4 | 8 | 16
Util.RAY_WORLD = 1 | 16

function Util.Raycast(from, to, flags, ignore)
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags or RAY_ALL, ignore or cache.ped, 7)
    local _, hit, coords, normal, entity = GetShapeTestResult(handle)
    if hit == 1 or hit == true then
        if entity == 0 or not DoesEntityExist(entity) or GetEntityType(entity) == 0 then entity = nil end
        return true, coords, normal, entity
    end
    return false, to, vector3(0.0, 0.0, 1.0), nil
end

function Util.RotToDir(rot)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    local flat = math.abs(math.cos(pitch))
    return vector3(-math.sin(yaw) * flat, math.cos(yaw) * flat, math.sin(pitch))
end

function Util.CamDir()
    return Util.RotToDir(GetFinalRenderedCamRot(2))
end

-- Waagerechte Blickrichtung
function Util.FlatDir()
    local dir = Util.CamDir()
    return Util.Normalize(vector3(dir.x, dir.y, 0.0))
end

-- Punkt unter dem Fadenkreuz. Der Strahl startet auf Höhe des Spielers,
-- damit nichts getroffen wird, was zwischen Kamera und Spieler steht.
function Util.Aim(range, flags)
    local dir = Util.CamDir()
    local cam = GetFinalRenderedCamCoord()
    local start = cam + dir * #(cam - GetEntityCoords(cache.ped))
    local hit, coords, normal, entity = Util.Raycast(start, start + dir * range, flags)
    return hit, coords, normal, entity, dir
end

-- Bodenhöhe an einer Stelle (auch Dächer und Brücken), sonst der Ausgangswert
function Util.GroundAt(pos, up, down)
    local hit, coords = Util.Raycast(pos + vector3(0.0, 0.0, up or 3.0), pos - vector3(0.0, 0.0, down or 12.0), Util.RAY_WORLD)
    return hit and coords or pos, hit
end

-- ---------------------------------------------------------------------
--  Animationen
-- ---------------------------------------------------------------------

function Util.PlayAnim(anim, ped)
    ped = ped or cache.ped
    local ok = pcall(lib.requestAnimDict, anim.dict, 2000)
    if not ok then return false end
    TaskPlayAnim(ped, anim.dict, anim.name, 6.0, -6.0, anim.duration, anim.flag, 0.0, false, false, false)
    return true
end

-- Spieler zur Kamera drehen und Wurf-/Schlaganimation abspielen (nicht im Flug)
function Util.CastAnim(anim)
    if Core.flying then return end
    SetEntityHeading(cache.ped, GetFinalRenderedCamRot(2).z)
    if anim then Util.PlayAnim(anim) end
end

-- ---------------------------------------------------------------------
--  Kamera: FOV-Boost, Motion Blur und Wackeln
--  Das FOV der normalen Kamera lässt sich nicht ändern. Deshalb folgt eine
--  eigene Kamera exakt der normalen, nur mit größerem Sichtfeld.
-- ---------------------------------------------------------------------

Cam = {}
local camHandle, camOwner, camFov = nil, nil, 0.0

function Cam.Update(owner, fovBoost, blur, shake)
    if GetFollowPedCamViewMode() == 4 then -- Ego-Perspektive bleibt unverändert
        Cam.Clear()
        return
    end

    if not camHandle then
        camHandle = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        camFov = 0.0
        RenderScriptCams(true, false, 0, true, false)
        if shake then ShakeCam(camHandle, 'SKY_DIVING_SHAKE', 0.05) end
    end
    camOwner = owner
    camFov = Util.Lerp(camFov, fovBoost, math.min(1.0, GetFrameTime() * 4.0))

    local pos, rot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    SetCamCoord(camHandle, pos.x, pos.y, pos.z)
    SetCamRot(camHandle, rot.x, rot.y, rot.z, 2)
    SetCamFov(camHandle, math.min(110.0, GetGameplayCamFov() + camFov))
    SetCamMotionBlurStrength(camHandle, blur or 0.0)
    if shake then SetCamShakeAmplitude(camHandle, shake) end

    -- Ausblenden ist fertig: zurück zur normalen Kamera
    if fovBoost == 0.0 and camFov < 0.3 then Cam.Clear() end
end

function Cam.IsActive(owner)
    return camHandle ~= nil and camOwner == owner
end

function Cam.Clear(owner)
    if not camHandle or (owner and owner ~= camOwner) then return end
    RenderScriptCams(false, false, 0, true, false)
    DestroyCam(camHandle, false)
    camHandle, camOwner = nil, nil
end

-- ---------------------------------------------------------------------
--  Sound: wird in html/sounds.js erzeugt, Lautstärke nach Entfernung
-- ---------------------------------------------------------------------

Sound = {}

local function volumeAt(pos, range)
    local distance = #(GetFinalRenderedCamCoord() - pos)
    local falloff = math.max(0.0, 1.0 - distance / range)
    return falloff * falloff * Config.SoundVolume
end

function Sound.Play(name, pos, range)
    local volume = volumeAt(pos, range or 80.0)
    if volume > 0.005 then
        SendNUIMessage({ action = 'play', name = name, volume = volume })
    end
end

-- Dauer-Sound starten oder seine Lautstärke anpassen
function Sound.Loop(id, name, pos, range)
    SendNUIMessage({ action = 'loop', id = id, name = name, volume = volumeAt(pos, range or 60.0) })
end

function Sound.Stop(id)
    SendNUIMessage({ action = 'stop', id = id })
end
