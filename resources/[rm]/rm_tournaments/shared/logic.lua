--[[
    rm_tournaments :: shared/logic.lua
    Reine Logik: Turnier-Eingaben, Preisaufteilung (Summe = Topf), Wertung (Rennen, Schiessen), Mehrspieler-Elo,
    Kontrollpunkte, Geschwindigkeits-Plausibilitaet, Schusswertung, Zielplan. Getestet in tests/test_teil8.lua.
]]

TournLogic = {}
local L = TournLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end

local function text(v, max)
    if type(v) ~= 'string' then return nil end
    v = v:gsub('[%c]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if v == '' then return nil end
    return v:sub(1, max)
end

--- input = { title, discipline ('race'|'shooting'), course, minutes, fee, maxEntrants, minEntrants, split, sponsor }
--- courses = { race = { [id] = true }, shooting = { [id] = true } }
function L.ValidTournament(input, cfg, courses)
    if type(input) ~= 'table' then return nil, 'invalid_input' end
    local title = text(input.title, cfg.TitleMax)
    if not title then return nil, 'invalid_title' end
    local disc = input.discipline
    if disc ~= 'race' and disc ~= 'shooting' then return nil, 'invalid_discipline' end
    if type(input.course) ~= 'string' or not (courses[disc] or {})[input.course] then return nil, 'invalid_course' end
    local minutes = math.tointeger(tonumber(input.minutes))
    if not minutes or minutes < cfg.LeadMinutesMin or minutes > cfg.LeadMinutesMax then return nil, 'invalid_time' end
    local fee = math.tointeger(tonumber(input.fee))
    if not fee or fee < cfg.FeeMin or fee > cfg.FeeMax then return nil, 'invalid_fee' end
    local maxE = math.tointeger(tonumber(input.maxEntrants))
    local minE = math.tointeger(tonumber(input.minEntrants)) or cfg.EntrantsMin
    if not maxE or maxE < cfg.EntrantsMin or maxE > cfg.EntrantsMax or minE < cfg.EntrantsMin or minE > maxE then return nil, 'invalid_entrants' end
    if type(input.split) ~= 'string' or not cfg.Splits[input.split] then return nil, 'invalid_split' end
    local sponsor = math.tointeger(tonumber(input.sponsor or 0))
    if not sponsor or sponsor < 0 or sponsor > cfg.SponsorMax then return nil, 'invalid_sponsor' end
    return { title = title, discipline = disc, course = input.course, startIn = minutes * 60, fee = fee, maxEntrants = maxE, minEntrants = minE,
        split = input.split, sponsor = sponsor }
end

--- Preise: Topf, Verbandsanteil, Anteile in Prozent, Anzahl gewerteter Teilnehmer.
--- Rueckgabe: { cut, prizes = { [rang] = betrag } }; Summe(prizes) + cut == pot. Fehlende Plaetze werden umverteilt.
function L.Prizes(pot, cutBp, shares, finishers)
    pot = math.max(0, L.Int(pot))
    local cut = pot * L.Int(cutBp) // 10000
    local net = pot - cut
    local n = math.min(#shares, math.max(0, L.Int(finishers)))
    local prizes = {}
    if n == 0 then return { cut = pot, prizes = prizes } end
    local sum = 0
    for i = 1, n do sum = sum + shares[i] end
    local paid = 0
    for i = 1, n do
        prizes[i] = net * shares[i] // sum
        paid = paid + prizes[i]
    end
    prizes[1] = prizes[1] + (net - paid)
    return { cut = cut, prizes = prizes }
end

--- Wertung. entries = { { id, result, hits, dq, dnf } }. race: result = ms (kleiner besser); shooting: result = Punkte (groesser besser)
--- Rueckgabe: Liste der gewerteten ids in Rangfolge, Liste der nicht gewerteten (dnf/dq)
function L.Rank(entries, discipline)
    local ranked, out = {}, {}
    for _, e in ipairs(entries) do
        if e.dq or e.dnf or e.result == nil then out[#out + 1] = e.id else ranked[#ranked + 1] = e end
    end
    table.sort(ranked, function(a, b)
        if discipline == 'race' then
            if a.result ~= b.result then return a.result < b.result end
        else
            if a.result ~= b.result then return a.result > b.result end
            if (a.hits or 0) ~= (b.hits or 0) then return (a.hits or 0) > (b.hits or 0) end
        end
        return a.id < b.id
    end)
    local ids = {}
    for i, e in ipairs(ranked) do ids[i] = e.id end
    return ids, out
end

--- Mehrspieler-Elo: jeder gegen jeden nach Rangfolge (order[1] schlaegt alle), K geteilt durch (n-1).
--- ratings = { [id] = wert }, order = ids (gewertet, in Rangfolge), last = ids (nicht gewertet, verlieren gegen alle Gewerteten)
function L.EloMulti(ratings, order, last, k)
    local list = {}
    for _, id in ipairs(order) do list[#list + 1] = id end
    for _, id in ipairs(last or {}) do list[#list + 1] = id end
    local n = #list
    local out = {}
    for _, id in ipairs(list) do out[id] = ratings[id] or 1000 end
    if n < 2 then return out end
    local kk = k / (n - 1)
    local delta = {}
    for i = 1, n do
        for j = i + 1, n do
            local a, b = list[i], list[j]
            local ra, rb = ratings[a] or 1000, ratings[b] or 1000
            local score = (i <= #order) and 1 or 0.5 -- zwei Nicht-Gewertete: unentschieden
            local ea = 1 / (1 + 10 ^ ((rb - ra) / 400))
            local d = kk * (score - ea)
            delta[a] = (delta[a] or 0) + d
            delta[b] = (delta[b] or 0) - d
        end
    end
    for id, d in pairs(delta) do out[id] = math.floor((ratings[id] or 1000) + d + 0.5) end
    return out
end

---------------------------------------------------------------------------
-- Rennen
---------------------------------------------------------------------------
--- naechster Kontrollpunkt erreicht? Rueckgabe: neuer Index (unveraendert, wenn nicht)
function L.CheckpointStep(pos, checkpoints, nextIdx)
    local cp = checkpoints[nextIdx]
    if not cp then return nextIdx end
    local dx, dy, dz = pos.x - cp.pos.x, pos.y - cp.pos.y, (pos.z - cp.pos.z) * 0.5
    if dx * dx + dy * dy + dz * dz <= cp.radius * cp.radius then return nextIdx + 1 end
    return nextIdx
end

--- Geschwindigkeit zwischen zwei Proben plausibel? (waagerecht, mit Spielraum fuer Ping und Tick)
function L.SpeedOk(prev, pos, dtMs, maxSpeed)
    if not prev or dtMs <= 0 then return true end
    local dx, dy = pos.x - prev.x, pos.y - prev.y
    local dist = math.sqrt(dx * dx + dy * dy)
    return dist <= maxSpeed * 1.5 * (dtMs / 1000) + 6.0
end

---------------------------------------------------------------------------
-- Schiessen
---------------------------------------------------------------------------
--- Punkte nach Abstand vom Zielmittelpunkt: Mitte 10, Rand 1, daneben 0
function L.ShotPoints(dist, radius)
    if dist > radius then return 0 end
    return math.max(1, 10 - math.floor(dist / radius * 10))
end

--- Zeitfenster des Ziels i (ms ab Beginn des Durchgangs): von, bis
function L.TargetWindow(i, rg)
    local from = (rg.readySeconds + (i - 1) * (rg.targetSeconds + rg.gapSeconds)) * 1000
    return from, from + rg.targetSeconds * 1000
end

--- Laenge eines Durchgangs (ms)
function L.RunLength(rg)
    local _, last = L.TargetWindow(rg.targets, rg)
    return last + 1000
end

--- Zielplaetze waehlen: count Ziele aus nSlots, nie zweimal hintereinander derselbe Platz. rnd(n) -> 1..n
function L.PickSlots(rnd, nSlots, count)
    local out, last = {}, nil
    for i = 1, count do
        local s = rnd(nSlots)
        if nSlots > 1 and s == last then s = s % nSlots + 1 end
        out[i] = s
        last = s
    end
    return out
end

--- Waffen-Hash in der Erlaubnisliste? (Vergleich vorzeichenlos 32 Bit)
function L.WeaponAllowed(hash, allowed)
    local h = (tonumber(hash) or 0) & 0xFFFFFFFF
    for _, a in ipairs(allowed) do if ((tonumber(a) or 0) & 0xFFFFFFFF) == h then return true end end
    return false
end
