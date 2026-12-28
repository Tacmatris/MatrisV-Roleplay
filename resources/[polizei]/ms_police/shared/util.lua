-- Reine Hilfsfunktionen ohne Spielaufrufe
Util = {}

-- Schneidet die Strecke (x1,y1)-(x2,y2) das Rechteck? Damit rutscht auch ein schnelles Fahrzeug
-- nicht zwischen zwei Bildern über das Nagelband.
function Util.segmentHitsBox(x1, y1, x2, y2, minX, minY, maxX, maxY)
    local t0, t1 = 0.0, 1.0
    local dx, dy = x2 - x1, y2 - y1

    for _, e in ipairs({ { -dx, x1 - minX }, { dx, maxX - x1 }, { -dy, y1 - minY }, { dy, maxY - y1 } }) do
        local p, q = e[1], e[2]
        if p == 0 then
            if q < 0 then return false end
        else
            local r = q / p
            if p < 0 then
                if r > t1 then return false end
                if r > t0 then t0 = r end
            else
                if r < t0 then return false end
                if r < t1 then t1 = r end
            end
        end
    end

    return true
end

local ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'

-- 32-Bit-Zahl als kurzer Code ohne verwechselbare Zeichen, zum Beispiel "7K2MQ9A"
function Util.code(number)
    local n, out = number & 0xFFFFFFFF, {}
    for i = 7, 1, -1 do
        local index = (n & 31) + 1
        out[i] = ALPHABET:sub(index, index)
        n = n >> 5
    end
    return table.concat(out)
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

-- Neueste zuerst, höchstens max Einträge. list = { { id = ..., time = ... }, ... }
function Util.touch(list, id, time, max)
    for i = #list, 1, -1 do
        if list[i].id == id then table.remove(list, i) end
    end
    table.insert(list, 1, { id = id, time = time })
    while #list > max do table.remove(list) end
    return list
end

-- Darf dieser Job laut { [Jobname] = Mindestrang }?
function Util.jobAllowed(jobs, job)
    local min = job and jobs[job.name]
    return min ~= nil and (tonumber(job.grade) or 0) >= min
end
