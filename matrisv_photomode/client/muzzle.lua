--[[ Mündungsfeuer der eigenen Waffe. Der Effekt des Spiels braucht laufende Zeit und dauert nur
     einen Moment, deshalb zeichnet das Script die Flamme bei angehaltener Zeit selbst. ]]

local Muzzle = {}
PM.Muzzle = Muzzle

local TXD = 'matrisv_photomode_flash'
local loaded

local function loadTextures()
    if loaded then return end
    loaded = true
    local txd = CreateRuntimeTxd(TXD)
    for _, name in ipairs({ 'side', 'front', 'glow' }) do
        CreateRuntimeTextureFromImage(txd, name, ('img/flash_%s.png'):format(name))
    end
end

local function cross(a, b)
    return vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end

local function unit(v)
    local len = #v
    return len > 0.0001 and v / len or nil
end

--- Mündung und Schussrichtung der Waffe in der Hand, nil ohne Schusswaffe.
local function barrel()
    local weapon = GetCurrentPedWeaponEntityIndex(PlayerPedId())
    if not weapon or weapon == 0 or not DoesEntityExist(weapon) then return nil end
    local bone = GetEntityBoneIndexByName(weapon, 'gun_muzzle')
    if bone == -1 then return nil end

    local muzzle, origin = GetWorldPositionOfEntityBone(weapon, bone), GetEntityCoords(weapon)
    local along = muzzle - origin
    -- Der Griff liegt tiefer als der Lauf, deshalb zählt die Modellachse, die am besten passt.
    local best, bestDot = nil, -math.huge
    for _, axis in ipairs({ { 1.0, 0.0 }, { -1.0, 0.0 }, { 0.0, 1.0 }, { 0.0, -1.0 } }) do
        local dir = unit(GetOffsetFromEntityInWorldCoords(weapon, axis[1], axis[2], 0.0) - origin)
        if dir then
            local dot = dir.x * along.x + dir.y * along.y + dir.z * along.z
            if dot > bestDot + 0.001 then best, bestDot = dir, dot end
        end
    end
    if best then return muzzle, best end
end

--- Bildfläche von a (links) nach b (rechts) mit halber Höhe h, von beiden Seiten sichtbar.
local function quad(texture, a, b, h, alpha)
    local p = { a + h, b + h, b - h, a - h }
    local uv = { { 0.0, 0.0 }, { 1.0, 0.0 }, { 1.0, 1.0 }, { 0.0, 1.0 } }
    for _, t in ipairs({ { 1, 2, 3 }, { 1, 3, 4 }, { 3, 2, 1 }, { 4, 3, 1 } }) do
        local i, j, k = t[1], t[2], t[3]
        DrawSpritePoly(p[i].x, p[i].y, p[i].z, p[j].x, p[j].y, p[j].z, p[k].x, p[k].y, p[k].z,
            255, 255, 255, alpha, TXD, texture,
            uv[i][1], uv[i][2], 1.0, uv[j][1], uv[j][2], 1.0, uv[k][1], uv[k][2], 1.0)
    end
end

function Muzzle.draw()
    if PM.s.muzzle == 'game' then return end
    local pos, dir = barrel()
    if not pos then return end
    RemoveParticleFxInRange(pos.x, pos.y, pos.z, 0.6) -- eingefrorenes Mündungsfeuer des Spiels
    if PM.s.muzzle ~= 'on' or PM.s.hideSelf then return end

    local size = PM.s.muzzleSize
    pos = pos + dir * PM.s.muzzlePos

    -- Flamme: gekreuzte Flächen entlang des Laufs, davor der Stern quer dazu
    local right = unit(cross(dir, vector3(0.0, 0.0, 1.0))) or vector3(1.0, 0.0, 0.0)
    local up = cross(right, dir)
    local glow = pos + dir * (0.12 * size)
    local view = unit(PM.Cam.eyePos() - glow)
    local side = view and unit(cross(view, vector3(0.0, 0.0, 1.0)))
    if side then
        quad('glow', glow - side * (0.45 * size), glow + side * (0.45 * size), cross(side, view) * (0.45 * size), 150)
    end
    for _, angle in ipairs({ 20.0, 80.0, 140.0 }) do
        local a = math.rad(angle)
        quad('side', pos - dir * (0.01 * size), pos + dir * (0.5 * size),
            (right * math.cos(a) + up * math.sin(a)) * (0.13 * size), 255)
    end
    local star = pos + dir * (0.05 * size)
    quad('front', star - right * (0.2 * size), star + right * (0.2 * size), up * (0.2 * size), 255)

    DrawLightWithRange(glow.x, glow.y, glow.z, 255, 176, 92, 2.5 + 2.0 * size, 5.0 * size)
end

---------------------------------------------------------------------------
-- Einstellungen
---------------------------------------------------------------------------

PM.settings.muzzle = function(value)
    if value ~= 'game' and value ~= 'on' and value ~= 'off' then return end
    if value == 'on' and not barrel() then
        PM.notify(Config.Text.noGun)
        return PM.nui({ action = 'values', values = { muzzle = PM.s.muzzle } })
    end
    if value == 'on' then loadTextures() end
    PM.s.muzzle = value
end
PM.settings.muzzleSize = function(v) PM.s.muzzleSize = PM.clamp(v, 0.3, 2.5) end
PM.settings.muzzlePos = function(v) PM.s.muzzlePos = PM.clamp(v, -0.1, 0.5) end
