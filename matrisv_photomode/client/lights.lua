--[[ 3-Punkt-Licht: Key, Fill und Rim. Jede Leuchte steht relativ zum Ziel
     (Winkel, Höhe, Abstand) und lässt sich an die Kameraposition setzen. ]]

local Lights = { list = {}, strobe = false }
PM.Lights = Lights

local center       -- Bezugspunkt, bleibt stehen bis er neu gesetzt wird

local function defaults()
    return {
        { id = 'key',  label = 'Key',  on = false, color = '#ffe2bd', intensity = 6.0, range = 7.0, angle = 0.0, height = 1.2, distance = 2.6, strobe = false },
        { id = 'fill', label = 'Fill', on = false, color = '#bcd4ff', intensity = 2.5, range = 7.0, angle = 0.0, height = 0.6, distance = 3.0, strobe = false },
        { id = 'rim',  label = 'Rim',  on = false, color = '#ffffff', intensity = 8.0, range = 6.0, angle = 0.0, height = 1.6, distance = 2.2, strobe = false },
    }
end

local function rgb(hex)
    local r, g, b = tostring(hex):match('^#(%x%x)(%x%x)(%x%x)$')
    if not r then return 255, 255, 255 end
    return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
end

local function position(light)
    local a = math.rad(light.angle)
    return center + vector3(math.cos(a) * light.distance, math.sin(a) * light.distance, light.height)
end

local function sync() PM.nui({ action = 'lights', lights = Lights.list }) end

local function cameraAngle()
    local d = PM.Cam.view().pos - center
    return math.deg(math.atan(d.y, d.x))
end

function Lights.recenter() center = PM.Cam.ensureTarget() end

--- Klassischer Aufbau relativ zur aktuellen Kamera.
function Lights.autoRig()
    Lights.recenter()
    local base = cameraAngle()
    for i, offset in ipairs({ 40.0, -50.0, 165.0 }) do
        Lights.list[i].on = true
        Lights.list[i].angle = (base + offset) % 360.0
    end
    sync()
end

function Lights.start()
    Lights.list = defaults()
    Lights.strobe = false
    center = GetEntityCoords(PlayerPedId())
    Lights.list[1].angle, Lights.list[2].angle, Lights.list[3].angle = 40.0, 310.0, 200.0
end

function Lights.reset()
    for _, light in ipairs(Lights.list) do light.on = false end
    Lights.strobe = false
end

function Lights.hasStrobe()
    for _, light in ipairs(Lights.list) do if light.strobe then return true end end
    return false
end

function Lights.draw()
    for _, light in ipairs(Lights.list) do
        local flash = light.strobe and Lights.strobe
        if light.on or flash then
            local p = position(light)
            local r, g, b = rgb(light.color)
            DrawLightWithRange(p.x, p.y, p.z, r, g, b, light.range,
                light.intensity * (flash and Config.Capture.StrobeFactor or 1.0))
            if PM.tab == 'light' and not PM.capturing and not PM.hidden and not PM.Keys.busy then
                DrawMarker(28, p.x, p.y, p.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.07, 0.07, 0.07,
                    r, g, b, 220, false, false, 2, false, nil, nil, false)
                DrawLine(p.x, p.y, p.z, center.x, center.y, center.z, r, g, b, 90)
            end
        end
    end
end

local LIMITS = {
    intensity = { 0.0, 30.0 }, range = { 1.0, 20.0 }, angle = { 0.0, 360.0 },
    height = { -2.0, 6.0 }, distance = { 0.3, 12.0 },
}

PM.actions.light = function(a)
    local light = Lights.list[tonumber(a.index) or 0]
    if not light then return end
    local limit = LIMITS[a.field]
    if limit then
        light[a.field] = PM.clamp((tonumber(a.value) or limit[1]) + 0.0, limit[1], limit[2])
    elseif a.field == 'color' then
        light.color = tostring(a.value)
    elseif a.field == 'on' or a.field == 'strobe' then
        light[a.field] = a.value == true
    end
end

PM.actions.lightHere = function(a)
    local light = Lights.list[tonumber(a.index) or 0]
    if not light then return end
    local d = PM.Cam.view().pos - center
    light.on = true
    light.angle = math.deg(math.atan(d.y, d.x)) % 360.0
    light.distance = PM.clamp(math.sqrt(d.x * d.x + d.y * d.y), LIMITS.distance[1], LIMITS.distance[2])
    light.height = PM.clamp(d.z, LIMITS.height[1], LIMITS.height[2])
    sync()
end

PM.actions.lightRig = function() Lights.autoRig() end
PM.actions.lightCenter = function() Lights.recenter() end
