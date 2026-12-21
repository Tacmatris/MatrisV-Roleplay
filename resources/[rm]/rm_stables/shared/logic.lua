--[[
    rm_stables :: shared/logic.lua
    Reine Rechenlogik ohne Seiteneffekte (Server nutzt sie, Unit-Tests pruefen sie).
]]

StablesLogic = {}
local SL = StablesLogic

SL.STATS = { 'health', 'stamina', 'speed', 'accel' }
SL.GENDERS = { mare = 'Stute', stallion = 'Hengst', gelding = 'Wallach' }
SL.DAY, SL.HOUR = 86400, 3600

function SL.Int(v) return math.tointeger(tonumber(v)) or 0 end

local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end
SL.Clamp = clamp

---------------------------------------------------------------------------
-- Katalog & Rassen
---------------------------------------------------------------------------
function SL.CatalogEntry(cfg, model)
    if type(model) ~= 'string' then return nil end
    model = model:lower()
    for i, e in ipairs(cfg.Catalog) do
        if e.model == model then return e, i end
    end
    return nil
end

--- Rasse eines Modells (Katalog oder Zusatzmodelle). Rueckgabe: breedKey | nil
function SL.ModelBreed(cfg, model)
    if type(model) ~= 'string' then return nil end
    model = model:lower()
    local e = SL.CatalogEntry(cfg, model)
    if e then return e.breed end
    return cfg.ExtraModels and cfg.ExtraModels[model] or nil
end

--- Rassenwert in Cent: guenstigster Katalogpreis der Rasse, sonst Fallback
function SL.BreedValue(cfg, breed)
    local best
    for _, e in ipairs(cfg.Catalog) do
        if e.breed == breed and (not best or e.price < best) then best = e.price end
    end
    return best or (cfg.BreedValueFallback and cfg.BreedValueFallback[breed]) or 5000
end

--- Werte normalisieren: genau die vier Schluessel, ganzzahlig 0..100
function SL.NormStats(stats, base)
    local out = {}
    stats = type(stats) == 'table' and stats or {}
    base = type(base) == 'table' and base or {}
    for _, k in ipairs(SL.STATS) do
        local v = tonumber(stats[k]) or tonumber(base[k]) or 50
        if v ~= v then v = 50 end
        out[k] = clamp(math.floor(v + 0.5), 0, 100)
    end
    return out
end

function SL.StatAvg(stats)
    local s = 0
    for _, k in ipairs(SL.STATS) do s = s + (tonumber(stats and stats[k]) or 0) end
    return s / #SL.STATS
end

--- Wertfaktor eines Tiers gegenueber den Rassen-Grundwerten (0,6 .. 1,6)
function SL.StatFactor(stats, baseStats)
    local b = SL.StatAvg(baseStats)
    if b <= 0 then return 1.0 end
    return clamp(SL.StatAvg(stats) / b, 0.6, 1.6)
end

--- Anzeige-Rang 0..10 aus Wert 0..100 (fuer Attribut-Natives)
function SL.Rank(v) return clamp(math.floor((tonumber(v) or 0) / 10 + 0.5), 0, 10) end

---------------------------------------------------------------------------
-- Alter
---------------------------------------------------------------------------
function SL.AgeDays(birthAt, now)
    return math.max(0, (SL.Int(now) - SL.Int(birthAt)) / SL.DAY)
end

function SL.AgeStage(ageCfg, birthAt, now)
    local d = SL.AgeDays(birthAt, now)
    if d < ageCfg.FoalDays then return 'foal' end
    if d < ageCfg.YearlingDays then return 'yearling' end
    return 'adult'
end

function SL.CanRide(ageCfg, birthAt, now) return SL.AgeStage(ageCfg, birthAt, now) == 'adult' end

---------------------------------------------------------------------------
-- Wert & Handel
---------------------------------------------------------------------------
--- Leiden als Liste (Strings, ohne Doppelte)
function SL.NormAilments(list, known)
    local out, seen = {}, {}
    if type(list) ~= 'table' then return out end
    for _, a in ipairs(list) do
        if type(a) == 'string' and not seen[a] and (not known or known[a]) then
            seen[a] = true
            out[#out + 1] = a
        end
    end
    table.sort(out)
    return out
end

function SL.HasAilment(list, a)
    for _, x in ipairs(list or {}) do if x == a then return true end end
    return false
end

--- Marktwert eines Pferds in Cent
--- h: { breed, stats, birth_at, ailments }
function SL.HorseValue(cfg, h, now)
    local breed = cfg.Breeds[h.breed]
    local base = SL.BreedValue(cfg, h.breed)
    local f = SL.StatFactor(SL.NormStats(h.stats, breed and breed.stats), breed and breed.stats or {})
    local stage = SL.AgeStage(cfg.Age, h.birth_at, now)
    local af = cfg.Age.ValueFactor[stage] or 1.0
    local ail = #(h.ailments or {})
    local hf = math.max(0.5, 1 - 0.1 * ail)
    return math.max(100, math.floor(base * f * af * hf))
end

--- NPC-Ankaufspreis (immer unter dem Kaufpreis eines gleichwertigen Katalogtiers)
function SL.Buyback(cfg, value, origin)
    local f = origin == 'bred' and cfg.Trade.BuybackFactorBred or cfg.Trade.BuybackFactor
    return math.max(0, math.floor((tonumber(value) or 0) * f))
end

--- Hoechster Ankaufspreis durch den Stall-Job
function SL.JobBuyMax(cfg, value) return math.floor((tonumber(value) or 0) * cfg.Trade.JobBuyMaxFactor) end

--- Preisband fuer den Stall-Bestand
function SL.StockBand(cfg, value)
    local b = cfg.Trade.StockPriceBand
    return math.ceil(value * b[1]), math.floor(value * b[2])
end

--- Kaufpreis eines Katalogtiers mit konkreten Werten (Grundwerte = Katalogpreis)
function SL.CatalogPrice(cfg, entry) return entry.price end

--- Leiden schwaechen Werte (beim Ausgeben angewendet)
SL.AILMENT_EFFECTS = {
    lame = { speed = 0.6, accel = 0.7 }, colic = { stamina = 0.6 }, worms = { health = 0.8, stamina = 0.8 }, infection = { health = 0.7 },
}
function SL.EffectiveStats(stats, ailments)
    local out = SL.NormStats(stats)
    for _, a in ipairs(ailments or {}) do
        for k, f in pairs(SL.AILMENT_EFFECTS[a] or {}) do out[k] = math.floor(out[k] * f) end
    end
    return out
end

---------------------------------------------------------------------------
-- Pflege
---------------------------------------------------------------------------
--- Verbrauch ueber die Zeit (nur draussen): value - perHour * Stunden, min 0
function SL.Decay(value, lastTs, now, perHour)
    local hours = math.max(0, (SL.Int(now) - SL.Int(lastTs)) / SL.HOUR)
    return clamp(math.floor((tonumber(value) or 0) - hours * perHour + 0.5), 0, 100)
end

--- Aktueller Pflegezustand. out = Pferd draussen (sonst kein Verbrauch)
function SL.CareNow(care, h, now, out)
    if not out then return SL.Int(h.hunger), SL.Int(h.clean) end
    return SL.Decay(h.hunger, h.care_at, now, care.HungerPerHourOut), SL.Decay(h.clean, h.care_at, now, care.CleanPerHourOut)
end

function SL.AddCapped(v, add, max) return clamp(SL.Int(v) + SL.Int(add), 0, max or 100) end

---------------------------------------------------------------------------
-- Umstellen
---------------------------------------------------------------------------
function SL.TransferFee(tcfg, meters)
    local km = math.max(0, (tonumber(meters) or 0) / 1000)
    return math.min(tcfg.MaxFee, tcfg.Fee + math.floor(km * tcfg.PerKm))
end

---------------------------------------------------------------------------
-- Eingaben
---------------------------------------------------------------------------
--- Name: 2..24 Zeichen, Buchstaben (auch Umlaute), Ziffern, Leerzeichen, - . '
function SL.ValidName(name, min, max)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('^%s+', ''):gsub('%s+$', ''):gsub('%s+', ' ')
    if #name < (min or 2) or #name > (max or 24) then return nil end
    if not name:match("^[%w %-%.'\128-\255]+$") then return nil end
    if not name:match('%a') and not name:match('[\128-\255]') then return nil end
    return name
end

function SL.ValidGender(g, allowGelding)
    if g == 'mare' or g == 'stallion' then return g end
    if allowGelding and g == 'gelding' then return g end
    return nil
end

function SL.WagonEntry(cfg, model)
    if type(model) ~= 'string' then return nil end
    for i, w in ipairs(cfg.Wagons) do if w.model == model then return w, i end end
    return nil
end

--- Pool-Eintrag ist ein Pferd (Hunde gehoeren zu rm_companions)
function SL.IsHorseModel(prefix, model)
    return type(model) == 'string' and model:lower():sub(1, #prefix) == prefix
end
