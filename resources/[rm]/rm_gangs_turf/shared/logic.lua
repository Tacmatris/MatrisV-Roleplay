--[[
    rm_gangs_turf :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil5.lua.
]]
TurfLogic = {}
local L = TurfLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

--- Einfluss-Tick einer Zone.
--- inf: { [job] = pts }, present: { [job] = anzahl }, law: anzahl, owner: job|nil, cfg = Config.Influence
--- Rueckgabe: neue Tabelle (Banden mit 0 und ohne Praesenz fallen heraus), geaendert (bool)
function L.Tick(inf, present, law, owner, cfg)
    local out, changed = {}, false
    local jobs = {}
    for j in pairs(inf) do jobs[j] = true end
    for j in pairs(present) do jobs[j] = true end
    for j in pairs(jobs) do
        local cur = L.Int(inf[j])
        local n = math.min(L.Int(present[j]), cfg.MaxMembersCounted)
        local v
        if n > 0 then v = cur + n * cfg.PerMember else v = cur - cfg.Decay end
        v = v - L.Int(law) * cfg.LawPressure
        local floor = (j == owner) and math.min(cur, cfg.OwnerFloor) or 0
        v = clamp(v, floor, cfg.Max)
        if v ~= cur then changed = true end
        if v > 0 or j == owner then out[j] = v end
    end
    return out, changed
end

--- Fuehrende Bande (hoechster Einfluss), bei Gleichstand nil
function L.Leader(inf)
    local best, bestV, tie = nil, -1, false
    for j, v in pairs(inf) do
        v = L.Int(v)
        if v > bestV then best, bestV, tie = j, v, false
        elseif v == bestV then tie = true end
    end
    if tie then return nil, bestV end
    return best, bestV
end

--- Darf job die Zone beanspruchen? Rueckgabe: true | false, grund
function L.CanClaim(inf, owner, job, cfg)
    if owner == job then return false, 'already_owner' end
    local mine = L.Int(inf[job])
    if mine < cfg.ClaimMin then return false, 'not_enough_influence' end
    for j, v in pairs(inf) do
        if j ~= job and L.Int(v) >= mine then return false, 'not_leading' end
    end
    if owner and L.Int(inf[owner]) >= cfg.AbandonBelow then return false, 'war_required' end
    return true
end

--- Kriegswertung
function L.Score(score, side, present, maxCounted)
    score[side] = L.Int(score[side]) + math.min(L.Int(present), maxCounted)
    return score
end

--- Sieger (Verteidiger gewinnt bei Gleichstand)
function L.Winner(score, attacker, defender)
    if L.Int(score.attacker) > L.Int(score.defender) then return attacker end
    return defender
end

--- Liegt ein Punkt in der Zone?
function L.InZone(pos, zone)
    if not pos then return false end
    local dx, dy = pos.x - zone.center.x, pos.y - zone.center.y
    return dx * dx + dy * dy <= zone.radius * zone.radius
end

--- Zone eines Punkts (erste Treffer nach sortiertem Schluessel, damit deterministisch)
function L.ZoneAt(pos, zones)
    if not pos then return nil end
    local keys = {}
    for k in pairs(zones) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        if L.InZone(pos, zones[k]) then return k, zones[k] end
    end
    return nil
end

--- Schutzgeld-Faelligkeit: Anzahl verstrichener Perioden seit periodStart
function L.DuePeriods(periodStart, now, days)
    local len = days * 86400
    if now < periodStart + len then return 0 end
    return math.floor((now - periodStart) / len)
end

--- Zufallsbeute in der Spanne
function L.Roll(rand, range)
    local lo, hi = L.Int(range[1]), L.Int(range[2])
    if hi < lo then lo, hi = hi, lo end
    return lo + math.floor((hi - lo) * clamp(rand, 0, 1) + 0.5)
end
