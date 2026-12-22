--[[
    rm_cartography :: shared/logic.lua
    Reine Logik (testbar ohne Spiel): Rasterzellen, Bitfeld (Hex-Kodierung), Abdeckung je Region, Meilensteine, Landmarken-Listen.
    Bitfeld: Zelle i (0-basiert) liegt in Byte floor(i/8), Bit (i % 8). Kodierung: 2 Hex-Zeichen je Byte.
    Getestet in tests/test_teil7.lua.
]]

CartoLogic = {}
local L = CartoLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

function L.Dims(g)
    local cols = math.ceil((g.MaxX - g.MinX) / g.Cell)
    local rows = math.ceil((g.MaxY - g.MinY) / g.Cell)
    return cols, rows, cols * rows
end

--- Zellindex (0-basiert) fuer Koordinaten, nil ausserhalb des Rasters
function L.CellIndex(x, y, g)
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x < g.MinX or x >= g.MaxX or y < g.MinY or y >= g.MaxY then return nil end
    local cols = math.ceil((g.MaxX - g.MinX) / g.Cell)
    local cx = math.floor((x - g.MinX) / g.Cell)
    local cy = math.floor((y - g.MinY) / g.Cell)
    return cy * cols + cx
end

--- Mittelpunkt einer Zelle
function L.CellCenter(i, g)
    local cols = math.ceil((g.MaxX - g.MinX) / g.Cell)
    local cx, cy = i % cols, i // cols
    return g.MinX + (cx + 0.5) * g.Cell, g.MinY + (cy + 0.5) * g.Cell
end

--- Nachbarzellen (oben, unten, links, rechts) innerhalb des Rasters
function L.Neighbours(i, g)
    local cols, rows = L.Dims(g)
    local cx, cy = i % cols, i // cols
    local out = {}
    if cx > 0 then out[#out + 1] = i - 1 end
    if cx < cols - 1 then out[#out + 1] = i + 1 end
    if cy > 0 then out[#out + 1] = i - cols end
    if cy < rows - 1 then out[#out + 1] = i + cols end
    return out
end

--- Bitfeld als Byte-Tabelle (1-basiert, Werte 0-255)
function L.NewBits(total)
    local b = {}
    for i = 1, math.ceil(total / 8) do b[i] = 0 end
    return b
end

function L.Get(bits, i)
    local byte = bits[i // 8 + 1]
    if not byte then return false end
    return (byte >> (i % 8)) & 1 == 1
end

--- Setzt Bit i. Rueckgabe: true, wenn es vorher nicht gesetzt war
function L.Set(bits, i)
    local k = i // 8 + 1
    local byte = bits[k]
    if byte == nil then return false end
    local mask = 1 << (i % 8)
    if byte & mask ~= 0 then return false end
    bits[k] = byte | mask
    return true
end

function L.Encode(bits)
    local out = {}
    for i = 1, #bits do out[i] = ('%02x'):format(bits[i] & 0xFF) end
    return table.concat(out)
end

--- Hex -> Bytes; falsche Laenge oder Zeichen ergeben ein leeres Feld der richtigen Groesse
function L.Decode(hex, total)
    local bits = L.NewBits(total)
    if type(hex) ~= 'string' or #hex ~= #bits * 2 or hex:find('[^0-9a-fA-F]') then return bits end
    for i = 1, #bits do bits[i] = tonumber(hex:sub(i * 2 - 1, i * 2), 16) end
    return bits
end

function L.Count(bits, list)
    local n = 0
    if list then
        for _, i in ipairs(list) do if L.Get(bits, i) then n = n + 1 end end
        return n
    end
    for i = 1, #bits do
        local b = bits[i]
        while b > 0 do
            n = n + (b & 1)
            b = b >> 1
        end
    end
    return n
end

--- Zellen je Region: regionOf(x, y) -> key. Rueckgabe: { [key] = { indices } }
function L.RegionCells(g, regionOf)
    local _, _, total = L.Dims(g)
    local out = {}
    for i = 0, total - 1 do
        local x, y = L.CellCenter(i, g)
        local key = regionOf(x, y)
        if key and key ~= 'unknown' then
            out[key] = out[key] or {}
            out[key][#out[key] + 1] = i
        end
    end
    return out
end

function L.Percent(part, whole)
    whole = L.Int(whole)
    if whole <= 0 then return 0 end
    return math.floor(L.Int(part) * 100 / whole)
end

--- Neu erreichte Meilensteine: milestones { {pct, reward} }, have = Set erreichter pct
function L.NewMilestones(pct, milestones, have)
    local out = {}
    for _, m in ipairs(milestones or {}) do
        if pct >= L.Int(m.pct) and not (have and have[L.Int(m.pct)]) then out[#out + 1] = m end
    end
    return out
end

--- Landmarken-IDs als Komma-Liste, hoechstens max Eintraege und 250 Zeichen (Dokumentfelder sind begrenzt)
function L.PackIds(ids, max)
    local out, len = {}, 0
    for _, id in ipairs(ids or {}) do
        if #out >= (max or 24) then break end
        id = tostring(id)
        if id:match('^[%w_]+$') then
            if len + #id + 1 > 250 then break end
            out[#out + 1] = id
            len = len + #id + 1
        end
    end
    return table.concat(out, ',')
end

function L.UnpackIds(s)
    local out = {}
    if type(s) ~= 'string' then return out end
    for id in s:gmatch('[^,]+') do
        if id:match('^[%w_]+$') then out[#out + 1] = id end
    end
    return out
end
