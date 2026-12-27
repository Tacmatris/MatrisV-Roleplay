-- Farbige Dauerflamme. Der GTA Nitro-Effekt ist fest blau und laesst sich nicht umfaerben, deshalb wird
-- die Flamme fuer alle anderen Farben hier als eigener Partikelstrahl aus weichen Flammenwolken gezeichnet.

local TXD = 't_antilag_flame'
local LIFE = 0.22           -- Sekunden, die eine Wolke vom Rohr bis zur Flammenspitze braucht
local MAX_PUFFS = 18        -- Wolken pro Rohr
local CORE_GLOWS = 5        -- Lichtpunkte fuer den gluehenden Kern pro Rohr
local MAX_PUFFS_TOTAL = 56  -- Wolken pro Fahrzeug, wird auf die Rohre verteilt

local drawPoly = DrawTexturedPoly or DrawSpritePoly -- alter Name auf aelteren Clients

local txd = CreateRuntimeTxd(TXD)
CreateRuntimeTextureFromImage(txd, 'flame', 'textures/flame.png')
CreateRuntimeTextureFromImage(txd, 'glow', 'textures/glow.png')

-- Fester "Zufall" pro Wolke, damit sie waehrend ihrer Lebenszeit gleich aussieht
local function hash(a, b)
    local n = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
    return n - math.floor(n)
end

local function int(v) return math.floor(v + 0.5) end

local cam = {} -- Kameraachsen, einmal pro Aufruf berechnet

local function readCamera()
    local pos, rot = GetFinalRenderedCamCoord(), GetFinalRenderedCamRot(2)
    local rx, ry, rz = math.rad(rot.x), math.rad(rot.y), math.rad(rot.z)
    local sx, cx, sy, cy, sz, cz = math.sin(rx), math.cos(rx), math.sin(ry), math.cos(ry), math.sin(rz), math.cos(rz)
    cam.x, cam.y, cam.z = pos.x, pos.y, pos.z
    cam.rx, cam.ry, cam.rz = cz * cy - sz * sx * sy, sz * cy + cz * sx * sy, -cx * sy
    cam.ux, cam.uy, cam.uz = cz * sy + sz * sx * cy, sz * sy - cz * sx * cy, cx * cy
end

-- Zur Kamera gedrehtes Quadrat mit Radius size, u/v = linke obere Ecke in der Textur
local function sprite(texture, x, y, z, size, angle, r, g, b, a, u, v, span)
    if a < 1 then return end
    local c, s = math.cos(angle) * size, math.sin(angle) * size
    local ax, ay, az = cam.rx * c + cam.ux * s, cam.ry * c + cam.uy * s, cam.rz * c + cam.uz * s
    local bx, by, bz = cam.ux * c - cam.rx * s, cam.uy * c - cam.ry * s, cam.uz * c - cam.rz * s

    local x1, y1, z1 = x - ax + bx, y - ay + by, z - az + bz
    local x2, y2, z2 = x + ax + bx, y + ay + by, z + az + bz
    local x3, y3, z3 = x + ax - bx, y + ay - by, z + az - bz
    local x4, y4, z4 = x - ax - bx, y - ay - by, z - az - bz

    drawPoly(x1, y1, z1, x3, y3, z3, x2, y2, z2, r, g, b, a, TXD, texture, u, v, 1.0, u + span, v + span, 1.0, u + span, v, 1.0)
    drawPoly(x1, y1, z1, x4, y4, z4, x3, y3, z3, r, g, b, a, TXD, texture, u, v, 1.0, u, v + span, 1.0, u + span, v + span, 1.0)
end

-- Muss jeden Frame aufgerufen werden, solange die Flamme brennt
function DrawColorFlame(veh, pipes, color, scale, farClip)
    readCamera()

    local center = GetEntityCoords(veh)
    local dist = math.sqrt((center.x - cam.x) ^ 2 + (center.y - cam.y) ^ 2 + (center.z - cam.z) ^ 2)
    if dist > farClip then return end

    -- Aus der Ferne reichen weniger Wolken
    local count = math.min(MAX_PUFFS, MAX_PUFFS_TOTAL // #pipes)
    if dist > 60.0 then count = math.max(5, count // 2) end

    -- Gezeichnet wird mit der Position vom Frame-Anfang, bei Tempo wuerde die Flamme sonst hinterherhaengen
    local vel, lead = GetEntityVelocity(veh), GetFrameTime() * Config.FlameLead
    local lx, ly, lz = vel.x * lead, vel.y * lead, vel.z * lead

    local ticks = GetGameTimer() / 1000.0 * count / LIFE
    local newest = math.floor(ticks)
    local age = ticks - newest
    local length = scale * 0.95

    SetBackfaceculling(false)
    for i, p in ipairs(pipes) do
        local pitch, heading = math.rad(p.pitch), math.rad(p.heading)
        local dx, dy, dz = math.sin(heading) * math.cos(pitch), -math.cos(heading) * math.cos(pitch), -math.sin(pitch)
        local from = GetOffsetFromEntityInWorldCoords(veh, p.x, p.y, p.z)
        local to = GetOffsetFromEntityInWorldCoords(veh, p.x + dx * length, p.y + dy * length, p.z + dz * length)
        local ox, oy, oz = from.x + lx, from.y + ly, from.z + lz
        local ax, ay, az = to.x - from.x, to.y - from.y, to.z - from.z

        -- Hinten liegende Wolken zuerst zeichnen
        local towardCam = ax * (cam.x - ox) + ay * (cam.y - oy) + az * (cam.z - oz) > 0
        local first, last, step = 0, count - 1, 1
        if not towardCam then first, last, step = count - 1, 0, -1 end

        -- weicher Farbschein um die Flamme
        for g = 1, 2 do
            local at = g * 0.28
            sprite('glow', ox + ax * at, oy + ay * at, oz + az * at, scale * (0.34 - g * 0.04), 0.0,
                color.r, color.g, color.b, 70, 0.0, 0.0, 1.0)
        end

        for k = first, last, step do
            local id = newest - k
            local f = (k + age) / count                     -- 0 = am Rohr, 1 = Flammenspitze
            local r1, r2, r3 = hash(id, i), hash(id, i + 7), hash(id, i + 13)
            local along = f * (0.85 + 0.3 * r1)
            local spread = f * scale * 0.07
            local x = ox + ax * along + (cam.rx * (r2 - 0.5) + cam.ux * (r3 - 0.5)) * spread
            local y = oy + ay * along + (cam.ry * (r2 - 0.5) + cam.uy * (r3 - 0.5)) * spread
            local z = oz + az * along + (cam.rz * (r2 - 0.5) + cam.uz * (r3 - 0.5)) * spread

            -- Am Rohr weissgluehend, dahinter volle Farbe, zur Spitze hin durchsichtig
            local heat = math.max(0.0, 1.0 - f * 2.6) * 0.8
            local r = int(color.r + (255 - color.r) * heat)
            local g = int(color.g + (255 - color.g) * heat)
            local b = int(color.b + (255 - color.b) * heat)
            -- schmal am Rohr, bauchig bei einem Drittel, zur Spitze hin zulaufend
            local size = scale * (0.05 + 0.13 * math.sin(math.pi * f ^ 0.6)) * (0.85 + 0.3 * r3)
            local variant = id % 4

            sprite('flame', x, y, z, size, (r1 + f * (r2 - 0.5)) * 6.283, r, g, b, int(235 * (1.0 - f) ^ 0.9),
                (variant % 2) * 0.5, (variant // 2) * 0.5, 0.5)
        end

        -- Gluehender Kern zuletzt, damit man ihn auch von hinten sieht
        local flicker = 0.85 + 0.3 * hash(newest, i)
        for c = 0, CORE_GLOWS - 1 do
            local at = c / CORE_GLOWS * 0.55
            local fade = 1.0 - c / CORE_GLOWS
            local white = 0.55 + 0.4 * fade
            sprite('glow', ox + ax * at, oy + ay * at, oz + az * at, scale * (0.05 + 0.07 * fade) * flicker, 0.0,
                int(color.r + (255 - color.r) * white), int(color.g + (255 - color.g) * white), int(color.b + (255 - color.b) * white),
                int(90 + 120 * fade), 0.0, 0.0, 1.0)
        end
    end
    SetBackfaceculling(true)
end
