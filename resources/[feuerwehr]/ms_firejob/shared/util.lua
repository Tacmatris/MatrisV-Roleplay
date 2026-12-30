-- Reine Hilfsfunktionen ohne Spielaufrufe
Util = {}

function Util.clamp(value, min, max)
    return value < min and min or value > max and max or value
end

function Util.round(value, digits)
    local f = 10 ^ (digits or 0)
    return math.floor(value * f + 0.5) / f
end

function Util.trim(text)
    return (tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

function Util.has(list, value)
    for _, v in ipairs(list or {}) do
        if v == value then return true end
    end
    return false
end

function Util.count(map)
    local n = 0
    for _ in pairs(map) do n = n + 1 end
    return n
end

-- Zufällige Zahl mit Komma
function Util.random(min, max)
    return min + math.random() * (max - min)
end

-- { [Schlüssel] = Gewicht } -> Schlüssel, nil wenn alles 0 ist
function Util.weighted(weights)
    local sum, keys = 0, {}
    for key, weight in pairs(weights) do
        if weight > 0 then keys[#keys + 1], sum = key, sum + weight end
    end
    if sum == 0 then return nil end
    table.sort(keys)
    local roll = math.random() * sum
    for _, key in ipairs(keys) do
        roll = roll - weights[key]
        if roll <= 0 then return key end
    end
    return keys[#keys]
end

-- Gültige Zahl aus einer Client-Eingabe, sonst nil (auch bei NaN und unendlich)
function Util.number(value, min, max)
    value = tonumber(value)
    if not value or value ~= value or value < (min or -1e6) or value > (max or 1e6) then return nil end
    return value + 0.0
end

-- Position aus einer Client-Eingabe (Tabelle oder Vektor)
function Util.vec3(value)
    local kind = type(value)
    if kind ~= 'table' and kind ~= 'vector3' and kind ~= 'vector4' then return nil end
    local x, y, z = Util.number(value.x, -20000, 20000), Util.number(value.y, -20000, 20000), Util.number(value.z, -500, 3000)
    if not x or not y or not z then return nil end
    return vec3(x, y, z)
end

-- Kurzer Text aus einer Client-Eingabe, ohne Steuerzeichen und Farbcodes
function Util.text(value, max)
    if type(value) ~= 'string' then return nil end
    value = Util.trim(value:gsub('%c', ' '):gsub('[<>~^]', '')):sub(1, max or 60)
    -- nicht mitten in einem Umlaut abschneiden
    while #value > 0 and not utf8.len(value) do value = value:sub(1, -2) end
    return value ~= '' and value or nil
end

-- Erfüllt job = { name, grade } die Liste { [Jobname] = Mindestrang }?
function Util.jobAllowed(jobs, job)
    local min = job and jobs[job.name]
    return min ~= nil and (tonumber(job.grade) or 0) >= min
end

-- Druck, der am Strahlrohr ankommt
function Util.nozzleBar(pumpBar, length, height)
    return math.max(0.0, pumpBar - length * Config.Water.lossPerMeter - math.max(0.0, height) * Config.Water.lossPerHeight)
end

-- Wurfweite des Strahls in Metern
function Util.sprayRange(bar, mode, kind)
    local range = math.min(kind == 'M' and 55.0 or 32.0, 5.0 + bar * (kind == 'M' and 4.5 or 3.0))
    return mode == 'spray' and range * 0.55 or range
end

-- Löschfahrzeug aus dem /stationcreator: { model, label, water, foam, y = Heck }. Steht das Modell auch in Config.Vehicles, bleiben von dort
-- Abgänge, Drehleiter und Werfer, sonst sitzen Pumpe und Abgänge am Heck.
function Util.truck(t)
    local out = {}
    for key, value in pairs(Config.Vehicles[t.model] or {}) do out[key] = value end
    out.model, out.label, out.water, out.foam = t.model, t.label or out.label, t.water, t.foam
    out.outlets = out.outlets or 4
    out.outlet = out.outlet or vec3(0.0, t.y, 0.0)
    out.panel = out.panel or vec3(0.0, t.y - 0.2, 0.0)
    return out
end
