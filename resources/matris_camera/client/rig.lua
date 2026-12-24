-- Besitzt die Skriptkamera: Übergänge, Anheften an die Spielfigur und Rückgabe an GTA
local U = MCam.util
local Rig = { active = false, cam = nil, mode = nil }
MCam.rig = Rig

local last                  -- zuletzt gezeigte Pose
local blend                 -- Restabweichung, die im Übergang auf 0 läuft
local cleanupAt

local function destroy()
    if Rig.cam then
        SetCamActive(Rig.cam, false)
        DestroyCam(Rig.cam, false)
        Rig.cam = nil
    end
    cleanupAt = nil
end

-- Zeigt gerade ein anderes Skript seine Kamera (Kleidung, Handy, Garage ...)?
function Rig.foreign()
    local cam = GetRenderingCam()
    return cam ~= -1 and cam ~= 0 and cam ~= Rig.cam
end

function Rig.update()
    if cleanupAt and not Rig.active and GetGameTimer() >= cleanupAt then destroy() end
end

function Rig.lastYaw() return last and last.yaw end

function Rig.show(pose, mode, blendTime, dt)
    if not Rig.active then
        local rot = GetFinalRenderedCamRot(2)
        last = { pos = GetFinalRenderedCamCoord(), pitch = rot.x, roll = rot.y, yaw = rot.z, fov = GetFinalRenderedCamFov() }
        destroy()
        Rig.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        Rig.active, Rig.mode = true, nil
        RenderScriptCams(true, false, 0, true, false)
    elseif GetRenderingCam() == -1 then
        RenderScriptCams(true, false, 0, true, false)
    end

    if Rig.mode ~= mode then
        Rig.mode = mode
        local offset = last.pos - pose.pos
        -- Nach Teleports nicht quer über die Karte gleiten
        blend = #offset < 15.0 and {
            t = 0.0, time = blendTime, pos = offset,
            pitch = last.pitch - pose.pitch, roll = U.wrap(last.roll - pose.roll),
            yaw = U.wrap(last.yaw - pose.yaw), fov = last.fov - pose.fov,
        } or nil
    end

    local pos, pitch, roll, yaw, fov = pose.pos, pose.pitch, pose.roll, pose.yaw, pose.fov
    if blend then
        blend.t = blend.t + dt
        local w = 1.0 - U.smoothstep(blend.t / blend.time)
        pos = pos + blend.pos * w
        pitch, roll, yaw = pitch + blend.pitch * w, roll + blend.roll * w, yaw + blend.yaw * w
        fov = fov + blend.fov * w
        if blend.t >= blend.time then blend = nil end
    end

    -- Angeheftet statt frei gesetzt: sonst zittert das Bild bei hohem Tempo um einen Frame
    local rel = GetOffsetFromEntityGivenWorldCoords(pose.entity, pos.x, pos.y, pos.z)
    AttachCamToEntity(Rig.cam, pose.entity, rel.x, rel.y, rel.z, true)
    SetCamRot(Rig.cam, pitch, roll, yaw, 2)
    SetCamFov(Rig.cam, U.clamp(fov, 20.0, 100.0))
    SetCamNearClip(Rig.cam, pose.near or 0.15)

    last = { pos = pos, pitch = pitch, roll = roll, yaw = yaw, fov = fov }
end

-- Zurück zur normalen GTA-Kamera
function Rig.release(ms)
    if not Rig.active then return end
    Rig.active, Rig.mode, blend = false, nil, nil
    RenderScriptCams(false, ms > 0, ms, true, false)
    if ms > 0 then cleanupAt = GetGameTimer() + ms + 50 else destroy() end
end

-- Ein anderes Skript hat übernommen: eigene Kamera entfernen, seine nicht anfassen
function Rig.yield()
    if not Rig.active and not Rig.cam then return end
    Rig.active, Rig.mode, blend = false, nil, nil
    destroy()
end
