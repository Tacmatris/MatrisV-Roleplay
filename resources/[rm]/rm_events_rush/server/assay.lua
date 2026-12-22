--[[
    rm_events_rush :: server/assay.lua
    Probieramt: kauft Gold, Silber, Kupfer und Edelsteine. Der Stueckpreis faellt mit der zuletzt verkauften Menge
    (Saettigung je Ware, serverweit) und erholt sich mit einer Halbwertszeit. Tagesgrenze je Charakter (Erloes),
    Handelsabgabe an die Stadt (rm_government), Jahreszeiten-Faktor aus rm_seasons.

    Reihenfolge: Ware entfernen -> Geld gutschreiben (bei Fehler Ware zurueck) -> Saettigung/Tageszaehler/Beleg.
]]

local R = Rush
local C = Config
local A = C.Assay
local L = RushLogic

local OfficeById = {}
for _, o in ipairs(A.Offices) do OfficeById[o.id] = o end

local Market = {}   -- item -> { volume, at }

local function volumeOf(item, now)
    local m = Market[item]
    if not m then return 0 end
    return L.Decay(m.volume, now - m.at, A.HalfLifeHours)
end

local function seasonFactor(item, city)
    if not RM.IsStarted('rm_seasons') then return 1.0 end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetPriceFactor', 1.0, item, city, false)) or 1.0
    if f ~= f then return 1.0 end
    return math.max(0.5, math.min(2.0, f))
end

local function priceTable(src, office)
    local now = R.Now()
    local out = {}
    for item, p in pairs(A.Prices) do
        local f = seasonFactor(item, office.city)
        local base = L.Int(p.base * f)
        out[#out + 1] = { item = item, label = p.label, base = base, unit = L.UnitPrice(base, p.half, volumeOf(item, now), A.FloorBp),
            have = R.Count(src, item), saturation = math.floor(math.min(100, volumeOf(item, now) * 100 / (p.half * 3))) }
    end
    table.sort(out, function(a, b) return a.base > b.base end)
    return out
end

local function view(src, office)
    local _, sold = R.Daily(R.Cid(src))
    return { office = office.id, label = office.label, prices = priceTable(src, office), sold = sold, cap = A.DailyCap, maxPerSale = A.MaxPerSale,
        halfLife = A.HalfLifeHours, floorBp = A.FloorBp }
end

local function atOffice(src, id)
    local o = OfficeById[RM.V.Key(id, 32) or '']
    if not o then return nil, 'invalid_office' end
    if not RM.IsNear(src, o.coords, C.Radius + 1.5) then return nil, 'not_at_office' end
    return o
end

R.Callback('aView', function(src, id)
    local o, err = atOffice(src, id)
    if not o then return false, err end
    return true, view(src, o)
end)

R.Callback('aSell', function(src, id, item, count)
    local o, err = atOffice(src, id)
    if not o then return false, err end
    local p = A.Prices[RM.V.Key(item, 48) or '']
    if not p then return false, 'not_bought_here' end
    count = RM.V.Int(count, 1, A.MaxPerSale)
    if not count then return false, 'invalid_count' end
    local cid = R.Cid(src)
    if not cid then return false, 'not_loaded' end
    if R.Count(src, item) < count then return false, 'not_enough_items' end
    return RM.WithLock('rush:assay', function()
        local now = R.Now()
        local _, sold = R.Daily(cid)
        local free = L.Remaining(sold, A.DailyCap)
        if free <= 0 then return false, 'daily_limit' end
        local base = L.Int(p.base * seasonFactor(item, o.city))
        local vol = volumeOf(item, now)
        local total, newVol = L.SaleTotal(base, p.half, vol, count, A.FloorBp)
        while count > 1 and total > free do
            count = count - 1
            total, newVol = L.SaleTotal(base, p.half, vol, count, A.FloorBp)
        end
        if total > free or total <= 0 then return false, 'daily_limit' end
        if not RM.Bridge.RemoveItem(src, item, count, nil, nil, 'assay_sale') then return false, 'not_enough_items' end
        local tax = 0
        if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, o.city, A.TaxKind, total, 'assay')) end
        if tax < 0 or tax > total then tax = 0 end
        if not RM.Bridge.AddMoney(src, total - tax, 'cash', 'assay_sale') then
            RM.Bridge.AddItem(src, item, count, nil, nil, 'assay_refund')
            if tax > 0 then RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, o.city, tax, 'assay_tax_reversal', nil, true) end
            return false, 'payment_failed'
        end
        Market[item] = { volume = newVol, at = now }
        MySQL.insert.await('INSERT INTO rm_assay_market (item, volume, updated_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE volume = VALUES(volume), updated_at = VALUES(updated_at)',
            { item, newVol, now })
        R.AddDaily(cid, 0, total)
        MySQL.insert.await('INSERT INTO rm_assay_sales (cid, office, item, count, gross, tax, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)', { cid, o.id, item, count, total, tax, now })
        R.Audit(src, 'assay_sale', { office = o.id, item = item, count = count, gross = total, tax = tax })
        return true, { view = view(src, o), result = { label = ('%d x %s verkauft: %s%s'):format(count, p.label, RM.FormatMoney(total - tax),
            tax > 0 and (' (Abgabe ' .. RM.FormatMoney(tax) .. ')') or '') } }
    end)
end)

--- Wird vom Start in server/main.lua vor R.Ready aufgerufen
function R.LoadMarket()
    for _, m in ipairs(MySQL.query.await('SELECT item, volume, updated_at FROM rm_assay_market') or {}) do
        Market[m.item] = { volume = tonumber(m.volume) or 0, at = tonumber(m.updated_at) or R.Now() }
    end
end
