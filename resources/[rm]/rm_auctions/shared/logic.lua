--[[
    rm_auctions :: shared/logic.lua
    Reine Logik: Einlieferung pruefen, Gebuehren, Mindestgebot, Sniping-Schutz (Verlaengerung), Ergebnis (Mindestpreis),
    Abrechnung (Provision), Saal-Aufrufe, zulaessige Gegenstaende, Reiseplan und Angebot der Haendler (deterministisch).
    Getestet in tests/test_teil9.lua.
]]

AuctionLogic = {}
local L = AuctionLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end

local function int(v, mn, mx)
    local n = math.tointeger(tonumber(v))
    if not n or n < mn or n > mx then return nil end
    return n
end

--- input = { kind = 'timed'|'live', start, reserve, hours }. Rueckgabe: Tabelle | nil, Grund
function L.ValidConsign(input, cfg, liveEnabled)
    if type(input) ~= 'table' then return nil, 'invalid_input' end
    local kind = input.kind == 'live' and 'live' or (input.kind == 'timed' and 'timed' or nil)
    if not kind then return nil, 'invalid_kind' end
    if kind == 'live' and not liveEnabled then return nil, 'live_disabled' end
    local start = int(input.start, cfg.StartMin, cfg.StartMax)
    if not start then return nil, 'invalid_price' end
    local reserve = int(input.reserve or 0, 0, cfg.ReserveMax)
    if not reserve then return nil, 'invalid_reserve' end
    if reserve > 0 and reserve < start then return nil, 'reserve_below_start' end
    local hours = int(input.hours or cfg.DefaultHours, 1, 24 * 14)
    local okH = false
    for _, h in ipairs(cfg.Hours) do if h == hours then okH = true end end
    if not okH then return nil, 'invalid_duration' end
    return { kind = kind, start = start, reserve = reserve, hours = hours }
end

function L.Fee(start, cfg)
    local fee = L.Int(start) * cfg.FeeBp // 10000
    if fee < cfg.FeeMin then fee = cfg.FeeMin end
    if fee > cfg.FeeMax then fee = cfg.FeeMax end
    return fee
end

--- Naechstes gueltiges Gebot: Startpreis, danach Hoechstgebot + max(StepMin, StepBp)
function L.MinNext(highBid, startPrice, cfg)
    highBid, startPrice = L.Int(highBid), L.Int(startPrice)
    if highBid <= 0 then return startPrice end
    local step = (highBid * cfg.StepBp + 9999) // 10000
    if step < cfg.StepMin then step = cfg.StepMin end
    return highBid + step
end

--- Sniping-Schutz: Gebot kurz vor Schluss verlaengert die Restzeit. Rueckgabe: neues Ende, Verlaengerungen
function L.Extend(endsAt, now, extensions, cfg)
    endsAt, now, extensions = L.Int(endsAt), L.Int(now), L.Int(extensions)
    if endsAt - now <= cfg.SnipeWindow and extensions < cfg.MaxExtensions then
        local target = now + cfg.SnipeExtend
        if target > endsAt then return target, extensions + 1 end
    end
    return endsAt, extensions
end

--- 'sold' nur mit Gebot und erreichtem Mindestpreis
function L.Outcome(highBid, reserve)
    highBid, reserve = L.Int(highBid), L.Int(reserve)
    if highBid > 0 and highBid >= reserve then return 'sold' end
    return 'unsold'
end

--- Provision des Hauses (abgerundet); die Abgabe an die Stadt berechnet rm_government
function L.Commission(price, bp)
    price = L.Int(price)
    if price <= 0 then return 0 end
    return price * L.Int(bp) // 10000
end

--- Auszahlung an die Einliefernden. Nie negativ.
function L.Net(price, commission, tax)
    local net = L.Int(price) - L.Int(commission) - L.Int(tax)
    return net > 0 and net or 0
end

--- Saal: Aufruf ("Zum Ersten/Zweiten") oder Zuschlag erst nach Ruhe seit letztem Gebot/Aufruf.
--- live = { calls, lastAt, bids }. Rueckgabe: true | false, Grund
function L.CanCall(live, now, cfg)
    if type(live) ~= 'table' then return false, 'no_lot' end
    if L.Int(live.bids) <= 0 then return false, 'no_bids' end
    if L.Int(live.calls) >= 2 then return false, 'already_called' end
    if L.Int(now) - L.Int(live.lastAt) < cfg.CallSeconds then return false, 'too_soon' end
    return true
end

function L.CanHammer(live, now, cfg)
    if type(live) ~= 'table' then return false, 'no_lot' end
    if L.Int(live.bids) <= 0 then return true end           -- ohne Gebot: Los geht zurueck
    if L.Int(live.calls) < 2 then return false, 'not_called' end
    if L.Int(now) - L.Int(live.lastAt) < cfg.CallSeconds then return false, 'too_soon' end
    return true
end

--- Darf ein Gegenstand eingeliefert werden?
function L.ItemAllowed(name, cfg)
    if type(name) ~= 'string' or name == '' then return false end
    if cfg.AllowItems and cfg.AllowItems[name] then return true end
    if cfg.DenyItems and cfg.DenyItems[name] then return false end
    for _, p in ipairs(cfg.DenyPrefix or {}) do
        if name:sub(1, #p) == p then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Fahrende Haendler: Reiseplan und Angebot aus der Zeit (gleicher Stand nach jedem Neustart)
---------------------------------------------------------------------------
function L.StayIndex(now, epoch, hours)
    local len = math.max(1, L.Int(hours)) * 3600
    local d = L.Int(now) - L.Int(epoch)
    if d < 0 then d = 0 end
    return d // len, L.Int(epoch) + (d // len + 1) * len
end

function L.SiteOf(def, stay)
    local n = #def.route
    if n == 0 then return nil end
    return def.route[(L.Int(stay) % n) + 1]
end

--- Einfacher Hash fuer Zeichenketten (31er-Polynom, 32 Bit)
function L.Hash(s)
    local h = 7
    s = tostring(s)
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end
    return h
end

--- Pseudozufall (LCG, 32 Bit). Rueckgabe: Funktion(n) -> 1..n
function L.Rng(seed)
    local x = L.Int(seed) % 4294967296
    return function(n)
        x = (1664525 * x + 1013904223) % 4294967296
        return (x % math.max(1, n)) + 1
    end
end

local function pickWeighted(list, rnd, used)
    local total = 0
    for i, e in ipairs(list) do if not used[i] then total = total + math.max(1, L.Int(e.w)) end end
    if total <= 0 then return nil end
    local r = rnd(total)
    for i, e in ipairs(list) do
        if not used[i] then
            r = r - math.max(1, L.Int(e.w))
            if r <= 0 then return i end
        end
    end
    return nil
end

--- Angebot fuer einen Aufenthalt: { { item, price, qty } } (ohne Doppelte)
function L.Stock(def, stay)
    local rnd = L.Rng(L.Hash(def.id) + L.Int(stay) * 7919)
    local out, used = {}, {}
    for _ = 1, math.min(def.slots or 4, #def.pool) do
        local i = pickWeighted(def.pool, rnd, used)
        if not i then break end
        used[i] = true
        local e = def.pool[i]
        local lo, hi = math.max(1, L.Int(e.min)), math.max(1, L.Int(e.max))
        if hi < lo then hi = lo end
        out[#out + 1] = { item = e.item, price = L.Int(e.price), qty = lo + rnd(hi - lo + 1) - 1 }
    end
    return out
end

--- Raritaet fuer das Auktionshaus des Standorts (oder nil)
function L.Rare(def, stay)
    if type(def.rare) ~= 'table' or #def.rare == 0 then return nil end
    local rnd = L.Rng(L.Hash(def.id .. ':rare') + L.Int(stay) * 104729)
    local i = pickWeighted(def.rare, rnd, {})
    return i and def.rare[i] or nil
end

--- Freier Text (Steuer- und Spitzklammerzeichen raus, UTF-8-sicher gekuerzt). nil bei leer oder kaputtem UTF-8
function L.Clean(v, max)
    if type(v) ~= 'string' then return nil end
    max = math.max(1, math.floor(tonumber(max) or 256))
    v = v:gsub('[%z\1-\31\127<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if v == '' or not utf8.len(v) then return nil end
    if utf8.len(v) > max then v = v:sub(1, utf8.offset(v, max + 1) - 1) end
    return v
end
