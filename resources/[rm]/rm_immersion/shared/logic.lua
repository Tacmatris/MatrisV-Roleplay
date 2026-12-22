--[[
    rm_immersion :: shared/logic.lua
    Reine Logik ohne Natives (Unit-Tests: tests/test_teil6.lua).
]]
ImmersionLogic = {}
local L = ImmersionLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end
function L.Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

--- UTF-8-sicher kuerzen (keine halben Zeichen)
function L.Utf8Cut(s, maxBytes)
    if #s <= maxBytes then return s end
    local cut = maxBytes
    while cut > 0 do
        local b = s:byte(cut + 1)
        if not b or b < 0x80 or b >= 0xC0 then break end   -- naechstes Byte beginnt ein Zeichen
        cut = cut - 1
    end
    return s:sub(1, cut)
end

--- Freitext: Steuerzeichen und spitze Klammern weg, Leerraum zusammenziehen, kuerzen
function L.CleanText(v, maxBytes)
    if type(v) ~= 'string' then return nil end
    v = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if v == '' then return nil end
    return L.Utf8Cut(v, maxBytes or 160)
end

--- Rollenspiel-Name: Buchstaben (auch Umlaute), Leerzeichen, Bindestrich, Apostroph, Punkt; 2..maxBytes
function L.ValidName(v, maxBytes)
    v = L.CleanText(v, maxBytes or 40)
    if not v or #v < 2 then return nil end
    -- ASCII-Teil pruefen; Bytes >= 0x80 (UTF-8-Buchstaben) sind erlaubt
    if v:find("[^%a%s%-%.'\128-\255]") then return nil end
    if not v:find('%a') and not v:find('[\195-\197]') then return nil end
    return v
end

--- Wuerfel-Angabe: '2d6', '2w6', 'W20', '20' (= 1d20), leer = 1d6
function L.ParseDice(spec, maxDice, maxSides)
    local n, sides
    if spec == nil or spec == '' or spec == false then
        n, sides = 1, 6
    else
        spec = tostring(spec):lower():gsub('%s', '')
        local a, b = spec:match('^(%d*)[dw](%d+)$')
        if b then
            n, sides = tonumber(a ~= '' and a or '1'), tonumber(b)
        elseif spec:match('^%d+$') then
            n, sides = 1, tonumber(spec)
        else
            return nil
        end
    end
    if not n or not sides or n < 1 or n > maxDice or sides < 2 or sides > maxSides then return nil end
    return math.tointeger(n), math.tointeger(sides)
end

--- rng(a, b) wie math.random
function L.RollDice(n, sides, rng)
    local list, sum = {}, 0
    for i = 1, n do
        local r = rng(1, sides)
        list[i] = r
        sum = sum + r
    end
    return list, sum
end

--- Hygiene
function L.HygieneLevel(value, levels)
    for _, lv in ipairs(levels) do
        if value >= lv.min then return lv end
    end
    return levels[#levels]
end

function L.Decay(value, seconds, perHour)
    return L.Clamp((value or 0) - (perHour or 0) * (seconds or 0) / 3600, 0, 100)
end

--- Kaelte: ein Schritt von `minutes` Minuten. Rueckgabe: neue Auskuehlung, Ereignis ('warn' | 'sick' | nil)
function L.ColdStep(exposure, temp, warm, minutes, cfg)
    exposure = tonumber(exposure) or 0
    local before = exposure
    if warm or temp == nil or temp >= cfg.ColdBelow then
        exposure = math.max(0, exposure - cfg.WarmPerMinute * minutes)
    else
        local rate = temp < cfg.FreezeBelow and cfg.FreezePerMinute or cfg.PerMinute
        exposure = math.min(cfg.Max, exposure + rate * minutes)
    end
    if exposure >= cfg.SickAt and before < cfg.SickAt then return cfg.ResetTo, 'sick' end
    if exposure >= cfg.WarnAt and before < cfg.WarnAt then return exposure, 'warn' end
    return exposure, nil
end

--- Kochen: 'meat_x_raw' -> 'cook', 'meat_x_cooked' ; 'meat_x_cooked' -> 'season', 'meat_x_seasoned'
function L.CookKind(item, meats)
    if type(item) ~= 'string' then return nil end
    local kind, base = nil, nil
    base = item:match('^meat_([a-z_]+)_raw$')
    if base then kind = 'cook' else
        base = item:match('^meat_([a-z_]+)_cooked$')
        if base then kind = 'season' end
    end
    if not base then return nil end
    for _, m in ipairs(meats) do
        if m == base then return kind, ('meat_%s_%s'):format(base, kind == 'cook' and 'cooked' or 'seasoned') end
    end
    return nil
end

function L.InZone(p, zones)
    for _, z in ipairs(zones or {}) do
        local dx, dy = p.x - z.coords.x, p.y - z.coords.y
        if dx * dx + dy * dy <= z.radius * z.radius then return true end
    end
    return false
end

function L.Dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Naechstes Feuer in Reichweite -> id, Abstand
function L.NearestFire(fires, p, radius, now)
    local best, bestD
    for id, f in pairs(fires) do
        if not now or (f['until'] or 0) > now then
            local d = L.Dist(p, f)
            if d <= radius and (not bestD or d < bestD) then best, bestD = id, d end
        end
    end
    return best, bestD
end

--- Anzeigename aus Sicht eines Betrachters
--- self = eigener Name; masked; known = gespeicherter Name | nil
function L.DisplayName(isSelf, ownName, masked, known, labels)
    if isSelf then return ownName end
    if masked then return labels.MaskedLabel end
    return known or labels.UnknownLabel
end
