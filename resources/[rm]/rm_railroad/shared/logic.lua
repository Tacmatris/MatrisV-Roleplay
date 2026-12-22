--[[
    rm_railroad :: shared/logic.lua
    Reine Logik ohne Spiel-Natives (testbar mit Standard-Lua): Streckennetz, Routensuche, Preise, Reisezeit, Frachtgebuehr,
    Sperren, Aufteilung der Einnahmen. Getestet in tests/test_teil7.lua.
]]

RailLogic = {}
local L = RailLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

function L.Clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end

--- Netz aus Linien (gemeinsame Routensuche der Bridge, auch fuer Post und Dampfer)
function L.BuildGraph(lines) return RM.Routes.Build(lines, 'stations') end
function L.Route(g, from, to) return RM.Routes.Find(g, from, to) end

function L.ClassOf(classes, key)
    for _, c in ipairs(classes or {}) do
        if c.key == key then return c end
    end
    return nil
end

function L.Fare(minutes, factor, cfg)
    local p = math.floor(L.Int(minutes) * (cfg.PerMinute or 0) * (tonumber(factor) or 1) + 0.5)
    return math.max(L.Int(cfg.Minimum), p)
end

function L.TravelSeconds(minutes, cfg)
    return L.Clamp(math.floor(L.Int(minutes) * (cfg.SecondsPerMinute or 2) + 0.5), cfg.MinSeconds or 10, cfg.MaxSeconds or 120)
end

--- Frachtgebuehr: Grundgebuehr + je angefangenem Kilogramm + je Fahrminute; Express teurer
function L.FreightFee(weightGrams, minutes, express, cfg)
    local kg = math.ceil(math.max(0, L.Int(weightGrams)) / 1000)
    local fee = L.Int(cfg.BaseFee) + kg * L.Int(cfg.PerKg) + L.Int(minutes) * L.Int(cfg.PerMinute)
    if express then fee = math.floor(fee * (cfg.ExpressFactor or 1) + 0.5) end
    return fee
end

--- Ankunft im Linienzug (Echtzeit): Fahrminuten * Faktor
function L.NpcEta(now, minutes, cfg)
    return L.Int(now) + math.max(60, math.floor(L.Int(minutes) * (cfg.NpcEtaFactor or 1) * 60))
end

--- Einnahmen aufteilen: Stadtanteil abrunden, Rest an die Bahn
function L.Split(amount, cityShare)
    amount = math.max(0, L.Int(amount))
    local city = math.floor(amount * L.Clamp(tonumber(cityShare) or 0, 0, 1))
    return city, amount - city
end

--- Liegen zwei Bahnhoefe auf derselben Linie? (Zug dieser Linie kann die Sendung direkt fahren)
function L.OnLine(line, a, b)
    if type(line) ~= 'table' or a == b then return false end
    local ia, ib
    for i, s in ipairs(line.stations or {}) do
        if s == a then ia = i end
        if s == b then ib = i end
    end
    return ia ~= nil and ib ~= nil
end

function L.Closed(closures, lineId, now)
    local c = closures and closures[lineId]
    return c ~= nil and L.Int(c['until']) > L.Int(now)
end

--- Ist eine Linie der Route gesperrt? Rueckgabe: gesperrte Linie | nil
function L.RouteClosed(route, closures, now)
    for _, ln in ipairs(route and route.lines or {}) do
        if L.Closed(closures, ln, now) then return ln end
    end
    return nil
end

--- Naechste Fahrstufe (Tempo) nach oben/unten
function L.StepSpeed(steps, current, dir)
    local idx = 1
    for i, s in ipairs(steps) do
        if math.abs(s - (tonumber(current) or 0)) < 0.01 then idx = i end
    end
    return steps[L.Clamp(idx + (dir or 0), 1, #steps)]
end

--- Sendungsstatus -> Anzeige
L.STATUS = {
    pending = 'wartet am Bahnhof', loaded = 'im Zug', transit = 'unterwegs (Linienzug)', arrived = 'abholbereit',
    collected = 'abgeholt', robbed = 'geraubt',
}
