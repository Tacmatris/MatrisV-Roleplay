--[[
    rm_theater_boxing :: shared/logic.lua
    Reine Logik: Eingaben einer Vorstellung, Phasen nach Uhrzeit, Platznummern, Runden-Wertung (10-Punkte-System),
    Punktentscheidung und Elo-Rangliste. Getestet in tests/test_teil8.lua.
]]

StageLogic = {}
local L = StageLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end

local function text(v, max)
    if type(v) ~= 'string' then return nil end
    v = v:gsub('[%c]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if v == '' then return nil end
    return v:sub(1, max)
end

--- Vorstellung pruefen. input = { title, text, minutes (bis Beginn), duration, price, capacity }
--- Rueckgabe: { title, text, startIn (Sek.), duration (Sek.), price, capacity } | nil, Grund
function L.ValidShow(input, cfg, maxSeats)
    if type(input) ~= 'table' then return nil, 'invalid_input' end
    local title = text(input.title, cfg.TitleMax)
    if not title then return nil, 'invalid_title' end
    local minutes = math.tointeger(tonumber(input.minutes))
    if not minutes or minutes < cfg.LeadMinutesMin or minutes > cfg.LeadMinutesMax then return nil, 'invalid_time' end
    local duration = math.tointeger(tonumber(input.duration))
    if not duration or duration < cfg.DurationMin or duration > cfg.DurationMax then return nil, 'invalid_duration' end
    local price = math.tointeger(tonumber(input.price))
    if not price or price < cfg.PriceMin or price > cfg.PriceMax then return nil, 'invalid_price' end
    local cap = math.tointeger(tonumber(input.capacity)) or maxSeats
    if cap < 1 or cap > maxSeats then return nil, 'invalid_capacity' end
    return { title = title, text = text(input.text, cfg.TextMax) or '', startIn = minutes * 60, duration = duration * 60, price = price, capacity = cap }
end

--- Phase einer Vorstellung zum Zeitpunkt now. status: 'planned' | 'running' | 'ended' | 'cancelled'
--- Rueckgabe: 'planned' (Vorverkauf) | 'doors' (Einlass) | 'running' | 'ended' | 'cancelled'
function L.Phase(show, now, cfg)
    if show.status == 'cancelled' then return 'cancelled' end
    if show.status == 'ended' then return 'ended' end
    if show.status == 'running' then
        if now >= show.starts_at + show.duration + cfg.AutoEndGraceMinutes * 60 then return 'ended' end
        return 'running'
    end
    if now >= show.starts_at + show.duration + cfg.AutoEndGraceMinutes * 60 then return 'ended' end
    if now >= show.starts_at - cfg.DoorsMinutes * 60 then return 'doors' end
    return 'planned'
end

--- Platznummern fuer qty Karten nach bisher sold verkauften
function L.Seats(sold, qty)
    local out = {}
    for i = 1, qty do out[i] = sold + i end
    return out
end

---------------------------------------------------------------------------
-- Boxen
---------------------------------------------------------------------------
--- Rundenwertung im 10-Punkte-System: einer bekommt 10, der andere 7..10
function L.ValidScore(a, b)
    a, b = math.tointeger(tonumber(a)), math.tointeger(tonumber(b))
    if not a or not b then return nil end
    if a ~= 10 and b ~= 10 then return nil end
    if a < 7 or b < 7 or a > 10 or b > 10 then return nil end
    return a, b
end

--- Punktentscheidung. scores = { {a,b}, ... } -> 'a' | 'b' | 'draw', Summe a, Summe b
function L.Decision(scores)
    local sa, sb = 0, 0
    for _, s in ipairs(scores or {}) do
        sa = sa + L.Int(s[1] or s.a)
        sb = sb + L.Int(s[2] or s.b)
    end
    if sa > sb then return 'a', sa, sb end
    if sb > sa then return 'b', sa, sb end
    return 'draw', sa, sb
end

--- Elo: scoreA = 1 (A gewinnt), 0.5 (unentschieden), 0 (B gewinnt). Rueckgabe: neue Werte (ganzzahlig)
function L.Elo(ra, rb, scoreA, k)
    ra, rb, k = tonumber(ra) or 1000, tonumber(rb) or 1000, tonumber(k) or 32
    local ea = 1 / (1 + 10 ^ ((rb - ra) / 400))
    local da = k * (scoreA - ea)
    local na = math.floor(ra + da + 0.5)
    local nb = math.floor(rb - da + 0.5)
    return na, nb
end

--- Methode -> Anzeigetext
L.Methods = { ko = 'K.o.', tko = 'Technischer K.o.', points = 'nach Punkten', dq = 'Disqualifikation', nc = 'ohne Wertung', draw = 'Unentschieden' }
function L.MethodLabel(m) return L.Methods[m] or tostring(m) end
