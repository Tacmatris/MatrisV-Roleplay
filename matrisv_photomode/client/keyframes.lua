--[[ Kamerafahrt über Keyframes (Catmull-Rom) mit Easing und Aufnahme-Countdown. ]]

local Keys = { busy = false }
PM.Keys = Keys

local list = {}
local run            -- laufende Wiedergabe
local options = { duration = 6.0, easing = 'inOut', recorder = 'shadowplay' }
local MAX = 12

local EASING = {
    linear = function(t) return t end,
    ['in'] = function(t) return t * t end,
    out    = function(t) return 1 - (1 - t) * (1 - t) end,
    inOut  = function(t) return t * t * (3 - 2 * t) end,
    cubic  = function(t) return t < 0.5 and 4 * t * t * t or 1 - (-2 * t + 2) ^ 3 / 2 end,
}

local function sync()
    local out = {}
    for i, k in ipairs(list) do out[i] = { index = i, fov = math.floor(k.fov + 0.5) } end
    PM.nui({ action = 'keyframes', list = out })
end

local function catmull(p0, p1, p2, p3, t)
    local t2, t3 = t * t, t * t * t
    return (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (p1 * 3 - p0 - p2 * 3 + p3) * t3) * 0.5
end

--- Kamerazustand an Stelle u (0..1) der gesamten Fahrt.
local function sample(u)
    local segments = #list - 1
    local x = PM.clamp(u, 0.0, 1.0) * segments
    local i = math.min(math.floor(x) + 1, segments)
    local t = x - (i - 1)
    local a, b = list[math.max(i - 1, 1)], list[i]
    local c, d = list[i + 1], list[math.min(i + 2, #list)]
    local function mix(field) return catmull(a[field], b[field], c[field], d[field], t) end
    return {
        pos = mix('pos'), pitch = PM.clamp(mix('pitch'), -89.0, 89.0), yaw = mix('yaw'), roll = mix('roll'),
        fov = PM.clamp(mix('fov'), Config.Camera.MinFov, Config.Camera.MaxFov),
        focus = math.max(mix('focus'), 0.1),
        moving = true,
    }
end

--- Gleicht einen Winkel so an, dass die Fahrt den kürzesten Weg dreht.
local function unwrap(angle, reference)
    return reference + ((angle - reference + 180.0) % 360.0 - 180.0)
end

function Keys.add()
    if Keys.busy or #list >= MAX then return end
    local v = PM.Cam.view()
    local prev = list[#list]
    if prev then
        v.yaw = unwrap(v.yaw, prev.yaw)
        v.roll = unwrap(v.roll, prev.roll)
    end
    list[#list + 1] = v
    sync()
end

local function pathBlocked()
    local steps = (#list - 1) * 16
    local last = sample(0.0).pos
    for i = 1, steps do
        local p = sample(i / steps).pos
        if PM.Cam.blocked(last, p) then return true end
        last = p
    end
    return false
end

function Keys.play(withClip)
    if Keys.busy or PM.capturing then return end
    if #list < 2 then return PM.notify(Config.Text.pathShort) end
    if pathBlocked() then return PM.notify(Config.Text.pathBlocked) end

    local id = {}
    run, Keys.busy = id, true
    local wasHidden, back = PM.hidden, PM.Cam.view()
    PM.Cam.override = sample(0.0)
    PM.setHidden(true)

    CreateThread(function()
        if withClip then
            PM.nui({ action = 'clip', phase = 'countdown', seconds = Config.Clip.Countdown, recorder = options.recorder })
            PM.sleep(Config.Clip.Countdown * 1000 + 250)
        end
        if run ~= id then return end
        PM.nui({ action = 'clip', phase = 'run' })
        run = { id = id, t = 0.0 }
        local mine = run
        while run == mine and mine.t < 1.0 do Wait(0) end
        if run ~= mine then return end
        PM.sleep(withClip and 400 or 100) -- Schlussbild kurz halten
        if run == mine then
            Keys.stop()
            PM.Cam.setView(back)
            PM.setHidden(wasHidden)
            if withClip then PM.nui({ action = 'clip', phase = 'stop', recorder = options.recorder }) end
        end
    end)
end

function Keys.update(dt)
    if not run or not run.t then return end
    run.t = math.min(run.t + dt / options.duration, 1.0)
    PM.Cam.override = sample((EASING[options.easing] or EASING.inOut)(run.t))
end

function Keys.stop()
    if not Keys.busy then return end
    run, Keys.busy, PM.Cam.override = nil, false, nil
    PM.nui({ action = 'clip', phase = 'off' })
    if PM.active then PM.setHidden(false) end
end

function Keys.start()
    list, run, Keys.busy = {}, nil, false
end

function Keys.reset()
    run, Keys.busy, PM.Cam.override, list = nil, false, nil, {}
end

PM.actions.keyAdd = function() Keys.add() end
PM.actions.keyRemove = function(a)
    local i = tonumber(a.index)
    if Keys.busy or not i or not list[i] then return end
    table.remove(list, i)
    sync()
end
PM.actions.keyGoto = function(a)
    local k = list[tonumber(a.index) or 0]
    if k and not Keys.busy then PM.Cam.setView(k) end
end
PM.actions.keyClear = function() if not Keys.busy then list = {} sync() end end
PM.actions.keyPlay = function(a) Keys.play(a.clip == true) end
PM.actions.keyOptions = function(a)
    if a.duration then options.duration = PM.clamp((tonumber(a.duration) or 6.0) + 0.0, 1.0, 60.0) end
    if a.easing and EASING[a.easing] then options.easing = a.easing end
    if a.recorder then options.recorder = tostring(a.recorder) end
end
