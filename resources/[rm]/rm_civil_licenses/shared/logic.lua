--[[
    rm_civil_licenses :: shared/logic.lua
    Reine Rechenlogik ohne Seiteneffekte (Server nutzt sie, Unit-Tests pruefen sie).
]]

CivilLogic = {}
local CL = CivilLogic

function CL.Int(v)
    return math.tointeger(tonumber(v)) or 0
end

local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end
CL.Clamp = clamp

---------------------------------------------------------------------------
-- Scheine
---------------------------------------------------------------------------
--- Zustand eines Registereintrags. row: { status, valid_until }
function CL.LicenseState(row, now)
    if type(row) ~= 'table' then return 'none' end
    if row.status ~= 'active' then return row.status or 'none' end
    local vu = tonumber(row.valid_until) or 0
    if vu > 0 and now >= vu then return 'expired' end
    return 'valid'
end

--- Verlaengerung nur in den letzten renewDays Tagen (oder wenn abgelaufen)
function CL.CanRenew(validUntil, now, renewDays)
    validUntil = tonumber(validUntil) or 0
    if validUntil <= now then return true end
    return validUntil - now <= (renewDays or 7) * 86400
end

--- Neue Gueltigkeit bei Verlaengerung: ab Ablauf (wenn noch gueltig) bzw. ab jetzt
function CL.RenewedUntil(validUntil, now, days)
    validUntil = tonumber(validUntil) or 0
    local base = validUntil > now and validUntil or now
    return base + days * 86400
end

--- Vorbedingungen. has(key) -> bool. Rueckgabe: true | false, fehlender Schluessel
function CL.RequirementsMet(cfg, has)
    for _, key in ipairs(cfg.requires or {}) do
        if not has(key) then return false, key end
    end
    return true
end

function CL.RenewFee(fee, factor)
    return math.max(0, math.floor((fee or 0) * (factor or 0.5) + 0.5))
end

---------------------------------------------------------------------------
-- Pruefungen: Server waehlt Fragen + mischt Antworten; Client sieht nur Texte.
-- rand(n) -> 1..n (zum Testen injizierbar)
---------------------------------------------------------------------------
local function shuffle(list, rand)
    for i = #list, 2, -1 do
        local j = rand(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end
CL.Shuffle = shuffle

--- Rueckgabe: session { items = { { q = idx, order = { origIdx... } } } }, public { { q = text, a = { texte } } }
function CL.QuizBuild(quiz, rand)
    local idx = {}
    for i = 1, #quiz.questions do idx[i] = i end
    shuffle(idx, rand)
    local count = math.min(quiz.count or #idx, #idx)
    local session, public = { items = {} }, {}
    for n = 1, count do
        local qi = idx[n]
        local q = quiz.questions[qi]
        local order = {}
        for i = 1, #q.a do order[i] = i end
        shuffle(order, rand)
        session.items[n] = { q = qi, order = order }
        local answers = {}
        for i, orig in ipairs(order) do answers[i] = q.a[orig] end
        public[n] = { q = q.q, a = answers }
    end
    return session, public
end

--- answers: Liste der vom Client gewaehlten Positionen (1-basiert). Rueckgabe: richtige, gesamt
function CL.QuizGrade(quiz, session, answers)
    local correct = 0
    if type(answers) ~= 'table' then return 0, #session.items end
    for n, item in ipairs(session.items) do
        local pick = type(answers[n]) == 'number' and math.tointeger(answers[n]) or nil
        if pick and item.order[pick] and item.order[pick] == quiz.questions[item.q].c then
            correct = correct + 1
        end
    end
    return correct, #session.items
end

---------------------------------------------------------------------------
-- Verleih
---------------------------------------------------------------------------
--- Rueckgabe: rent, deposit, total | nil, Grund
function CL.RentalCost(cfg, hours)
    hours = type(hours) == 'number' and math.tointeger(hours) or nil
    if not hours or hours < 1 or hours > (cfg.maxHours or 1) then return nil, 'invalid_hours' end
    local rent = cfg.hourly * hours
    return rent, cfg.deposit, rent + cfg.deposit
end

--- Verspaetungsgebuehr: je angefangene Stunde nach Ablauf + Kulanz, gedeckelt durch die Kaution.
--- Rueckgabe: fee, overdueHours
function CL.LateFee(cfg, dueAt, now, graceMinutes)
    local over = now - (dueAt + (graceMinutes or 0) * 60)
    if over <= 0 then return 0, 0 end
    local hours = math.ceil(over / 3600)
    return math.min(cfg.deposit, hours * cfg.lateFee), hours
end

function CL.RentalForfeited(dueAt, now, forfeitHours)
    return now >= dueAt + (forfeitHours or 12) * 3600
end

---------------------------------------------------------------------------
-- Imkerei
---------------------------------------------------------------------------
function CL.TempFactor(cfg, temp)
    temp = tonumber(temp) or 15
    for _, step in ipairs(cfg.Temp) do
        if temp < step.max then return step.f end
    end
    return cfg.Temp[#cfg.Temp].f
end

--- Honig je Stunde
function CL.HiveRate(cfg, season, temp, weather, health)
    local s = cfg.Season[season] or 1.0
    local w = cfg.Weather[weather]
    if w == nil then w = 1.0 end
    local h = clamp(tonumber(health) or 0, 0, 100) / 100
    return cfg.BaseRatePerHour * s * CL.TempFactor(cfg, temp) * w * h
end

--- Zustand fortschreiben. st: { stock, health, last }. Rueckgabe: neue Tabelle
function CL.HiveAdvance(cfg, st, now, rate)
    local last = tonumber(st.last) or now
    local dt = math.max(0, now - last)
    local hours = dt / 3600
    local health = clamp((tonumber(st.health) or 0) - cfg.DecayPerDay * (dt / 86400), 0, 100)
    -- rate wird vom Aufrufer mit dem Zustand VOR dem Zeitraum berechnet (Fortschreibung alle 10 min)
    local stock = clamp((tonumber(st.stock) or 0) + (rate or 0) * hours, 0, cfg.MaxStock)
    return { stock = stock, health = health, last = now }
end

--- Ernte: ganze Honigeinheiten + Wachs. Rueckgabe: honey, wax, restStock
function CL.HiveHarvest(cfg, stock)
    local honey = math.floor(tonumber(stock) or 0)
    local wax = math.floor(honey / math.max(1, cfg.WaxPerHoney))
    return honey, wax, (tonumber(stock) or 0) - honey
end

---------------------------------------------------------------------------
-- Kraeuterbeet
---------------------------------------------------------------------------
--- Reifezeitpunkt oder nil, Grund (Jahreszeit ungeeignet)
function CL.PlantReadyAt(plant, season, plantedAt)
    local f = plant.seasons and plant.seasons[season]
    if plant.seasons and not f then return nil, 'wrong_season' end
    f = f or 1.0
    if f <= 0 then return nil, 'wrong_season' end
    return plantedAt + math.floor(plant.growHours * 3600 / f + 0.5)
end

--- row: { plant, ready_at, watered }. Rueckgabe: 'empty' | 'growing' | 'ready' | 'withered'
function CL.PlantState(row, now, witherHours)
    if not row or not row.plant or row.plant == '' then return 'empty' end
    local ready = tonumber(row.ready_at) or 0
    if now < ready then return 'growing' end
    if now >= ready + (witherHours or 24) * 3600 then return 'withered' end
    return 'ready'
end

--- Giessen verkuerzt die Restzeit (einmal je Saat). Rueckgabe: neuer Reifezeitpunkt
function CL.WaterReadyAt(readyAt, now, speedup)
    local left = math.max(0, readyAt - now)
    return now + math.floor(left * (1 - (speedup or 0)) + 0.5)
end

function CL.YieldRoll(range, rand)
    local a, b = range[1], range[2] or range[1]
    if b <= a then return a end
    return a + rand(b - a + 1) - 1
end

---------------------------------------------------------------------------
-- Zufall & Beute
---------------------------------------------------------------------------
--- list: { { item, w } }. roll in [0, 1)
function CL.WeightedPick(list, roll)
    local total = 0
    for _, e in ipairs(list) do total = total + (e.w or 0) end
    if total <= 0 then return nil end
    local x = roll * total
    for _, e in ipairs(list) do
        x = x - (e.w or 0)
        if x < 0 then return e.item end
    end
    return list[#list].item
end

--- Fangchance (0..0.95)
function CL.FishChance(cfg, spotKind, bait, season, night)
    local b = cfg.Baits[bait]
    if not b then return 0 end
    local p = (1 - cfg.MissChance) * (b[spotKind] or 0.5)
    if season == 'winter' then p = p * (cfg.WinterFactor or 1) end
    if night then p = p * (cfg.NightBonus or 1) end
    return clamp(p, 0, 0.95)
end

function CL.RareChance(cfg, bait, spot)
    local b = cfg.Baits[bait] or {}
    return clamp(cfg.Rare.Chance * (b.rare or 1) * ((spot and spot.rareFactor) or 1), 0, 0.25)
end

function CL.IsNight(hour, from, to)
    hour = tonumber(hour) or 12
    if from <= to then return hour >= from and hour < to end
    return hour >= from or hour < to
end

---------------------------------------------------------------------------
-- Verdienst-Kappen
---------------------------------------------------------------------------
--- entry: { start, sum } | nil. Rueckgabe: erlaubter Betrag (0..amount), neuer Eintrag
function CL.CapTake(entry, now, window, cap, amount)
    if not entry or now - (entry.start or 0) >= window then entry = { start = now, sum = 0 } end
    local room = math.max(0, cap - entry.sum)
    local take = math.min(room, math.max(0, amount))
    return take, { start = entry.start, sum = entry.sum + take }
end

function CL.NewcomerFactor(playtime, cfg)
    if (tonumber(playtime) or 0) < (cfg.BonusPlaytimeMinutes or 0) then return cfg.BonusFactor or 1 end
    return 1
end

---------------------------------------------------------------------------
-- Sammler
---------------------------------------------------------------------------
--- counts: { [item] = n }. Rueckgabe: Liste vollstaendiger Sets (sortiert nach Schluessel)
function CL.CompleteSets(sets, counts)
    local keys = {}
    for k in pairs(sets) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do
        local ok = #sets[k].items > 0
        for _, item in ipairs(sets[k].items) do
            if (counts[item] or 0) < 1 then ok = false break end
        end
        if ok then out[#out + 1] = k end
    end
    return out
end

--- Wert eines Sets beim Haendler (Einzelpreise + Bonus)
function CL.SetValue(cfg, setKey)
    local set = cfg.Sets[setKey]
    if not set then return 0 end
    local v = set.bonus or 0
    for _, item in ipairs(set.items) do v = v + (cfg.Prices[item] or 0) end
    return v
end

---------------------------------------------------------------------------
-- Botengaenge
---------------------------------------------------------------------------
--- Rueckgabe: pay, limitSeconds | nil, Grund
function CL.ErrandTerms(cfg, distance)
    if distance < cfg.MinDistance then return nil, 'too_close' end
    local pay = math.min(cfg.MaxPay, cfg.Base + math.floor(distance / 1000 * cfg.PerKm + 0.5))
    local limit = math.max(cfg.MinMinutes * 60, math.floor(distance / cfg.SpeedMps * cfg.TimeFactor + 0.5))
    return pay, limit
end

---------------------------------------------------------------------------
-- Sanitaet
---------------------------------------------------------------------------
--- Neue Fundstellen waehlen: freie Stellen der Stadt bis max. Rueckgabe: Liste der ids
function CL.PickLitter(spots, active, city, max, rand)
    local free, count = {}, 0
    for _, s in ipairs(spots) do
        if s.city == city then
            if active[s.id] then count = count + 1 else free[#free + 1] = s.id end
        end
    end
    local out = {}
    while count < max and #free > 0 do
        local i = rand(#free)
        out[#out + 1] = free[i]
        table.remove(free, i)
        count = count + 1
    end
    return out
end

function CL.CountActive(spots, active, city)
    local n = 0
    for _, s in ipairs(spots) do
        if s.city == city and active[s.id] then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- Stadtfuehrer
---------------------------------------------------------------------------
--- Genuegend Gaeste beim Erzaehlpunkt? present / total >= share (mind. 1)
function CL.GroupPresent(present, total, share)
    if total <= 0 then return false end
    return present >= math.max(1, math.ceil(total * share))
end

function CL.TipValid(amount, max)
    amount = type(amount) == 'number' and math.tointeger(amount) or nil
    return amount ~= nil and amount >= 1 and amount <= max
end

return CL
