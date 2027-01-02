BONE = { handR = 57005, handL = 18905, foreR = 28252, foreL = 61163, footR = 52301, footL = 14201, chest = 24818, armR = 40269, armL = 45509 }

function bonePos(ped, bone) return GetPedBoneCoords(ped, bone, 0.0, 0.0, 0.0) end
function unpack3(v) return { v.x, v.y, v.z } end
function pack3(t) return vector3(t[1] + 0.0, t[2] + 0.0, t[3] + 0.0) end

function cross(a, b)
    return vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end

function unit(v)
    local l = #v
    if l < 0.0001 then return vector3(0.0, 0.0, 1.0) end
    return v / l
end

function camDir()
    local r = GetGameplayCamRot(2)
    local x, z = math.rad(r.x), math.rad(r.z)
    local c = math.cos(x)
    return vector3(-math.sin(z) * c, math.cos(z) * c, math.sin(x)), vector3(math.cos(z), math.sin(z), 0.0), r
end

function loadModel(model)
    local hash = type(model) == 'string' and joaat(model) or model
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local stop = GetGameTimer() + 10000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > stop then return nil end
        Wait(0)
    end
    return hash
end

function loadAnim(dict)
    RequestAnimDict(dict)
    local stop = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < stop do Wait(0) end
end

function ui(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end

-- Punkt, auf den die Kamera zeigt. Startet auf Höhe des Peds, damit nichts hinter ihm trifft.
function aimPoint(ped, range)
    local cam, dir = GetGameplayCamCoord(), camDir()
    local from = cam + dir * (#(cam - GetEntityCoords(ped)) + 0.6)
    local to = from + dir * range
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 511, ped, 4)
    local _, hit, coords, _, entity = GetShapeTestResult(ray)
    if hit == 1 or hit == true then return coords, entity end
    return to, 0
end

function pressed(control)
    return IsControlJustPressed(0, control) or IsDisabledControlJustPressed(0, control)
end

function held(control)
    return IsControlPressed(0, control) or IsDisabledControlPressed(0, control)
end
