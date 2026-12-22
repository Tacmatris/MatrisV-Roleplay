--[[
    rm_housing :: shared/logic.lua
    Reine Hilfsfunktionen (ohne Natives/DB) - unit-getestet in tests/test_teil6.lua.
]]
HousingLogic = {}
local L = HousingLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

--- Abstand zweier Punkte (Tabellen oder Vektoren mit x/y/z)
function L.Dist(a, b)
    if not a or not b then return math.huge end
    local dx, dy, dz = (a.x or 0) - (b.x or 0), (a.y or 0) - (b.y or 0), (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Lager-ID je Immobilie und Generation (eine neue Generation = neuer, leerer Lagerraum)
function L.StashId(propId, gen)
    return ('house_%s_%d'):format(tostring(propId), L.Int(gen))
end

--- Miete im Voraus: neues "bezahlt bis". Rueckgabe: until | nil, Grund
---   current = bisher bezahlt bis (0 = nie), periods = Anzahl Perioden, maxPeriods = Hoechstvorauszahlung ab jetzt
function L.Prepay(current, now, periods, periodDays, maxPeriods)
    periods, periodDays, maxPeriods = L.Int(periods), L.Int(periodDays), L.Int(maxPeriods)
    if periods < 1 or periodDays < 1 then return nil, 'invalid_periods' end
    -- Rueckstand wird nachgezahlt: ab dem alten Stand rechnen, nicht ab jetzt (sonst waere die Schonfrist gratis)
    local base = L.Int(current) > 0 and L.Int(current) or L.Int(now)
    local untilTs = base + periods * periodDays * 86400
    if untilTs > L.Int(now) + maxPeriods * periodDays * 86400 then return nil, 'prepay_limit' end
    return untilTs
end

--- Wie viele Perioden duerfen jetzt noch vorausbezahlt werden?
function L.PrepayRoom(current, now, periodDays, maxPeriods)
    local base = L.Int(current) > 0 and L.Int(current) or L.Int(now)
    local room = (L.Int(now) + L.Int(maxPeriods) * L.Int(periodDays) * 86400 - base) / (math.max(1, L.Int(periodDays)) * 86400)
    return math.max(0, math.floor(room + 1e-9))
end

--- Mietzustand: 'paid' | 'arrears' (Rueckstand, Schonfrist) | 'evict' (Schonfrist abgelaufen)
function L.RentState(paidUntil, now, graceDays)
    paidUntil, now = L.Int(paidUntil), L.Int(now)
    if now < paidUntil then return 'paid' end
    if now < paidUntil + L.Int(graceDays) * 86400 then return 'arrears' end
    return 'evict'
end

--- Schluessel gueltig? meta = Item-Metadaten {property, gen}
function L.KeyValid(meta, propId, keyGen)
    return type(meta) == 'table' and meta.property == propId and L.Int(meta.gen) == L.Int(keyGen) and L.Int(keyGen) > 0
end

--- Anteil in Prozent (ganzzahlig abgerundet)
function L.Percent(amount, pct)
    amount, pct = L.Int(amount), tonumber(pct) or 0
    if amount <= 0 or pct <= 0 then return 0 end
    return math.floor(amount * math.min(pct, 100) / 100)
end

--- Abgabe in Basispunkten (1 bp = 0,01 %)
function L.Bp(amount, bp)
    amount, bp = L.Int(amount), L.Int(bp)
    if amount <= 0 or bp <= 0 then return 0 end
    return math.floor(amount * math.min(bp, 10000) / 10000)
end

--- Aufteilung bei Verkauf an Spieler: Kaeufer zahlt price, Verkaeufer bekommt price - tax, Stadt bekommt tax
function L.SaleSplit(price, transferBp)
    price = L.Int(price)
    local tax = L.Bp(price, transferBp)
    return price - tax, tax
end

--- Ausbauten: Liste -> Menge
function L.UpgradeSet(list)
    local set = {}
    if type(list) == 'table' then
        for _, k in ipairs(list) do if type(k) == 'string' then set[k] = true end end
    end
    return set
end

--- Darf der Ausbau gebaut werden? Rueckgabe: true | false, Grund
function L.CanUpgrade(prop, have, key, upgrades)
    local u = upgrades and upgrades[key]
    if not u then return false, 'unknown_upgrade' end
    local allowed = false
    for _, k in ipairs(prop.upgrades or {}) do if k == key then allowed = true break end end
    if not allowed then return false, 'upgrade_not_possible_here' end
    if have[key] then return false, 'already_built' end
    if u.requires and not have[u.requires] then return false, 'requires_' .. u.requires end
    return true
end

--- Lagergroesse aus Stufe und Ausbauten (groesster Ausbau gewinnt)
function L.StorageSize(prop, have, tiers, upgrades)
    local t = tiers[L.Int(prop.tier)] or tiers[1] or { slots = 10, weight = 100000 }
    local slots, weight = t.slots, t.weight
    for key in pairs(have or {}) do
        local u = upgrades[key]
        if u and u.slots and u.slots > slots then slots = u.slots end
        if u and u.weight and u.weight > weight then weight = u.weight end
    end
    return slots, weight
end

--- Features (Herd, Wanne) eines Hauses
function L.HasFeature(have, upgrades, feature)
    for key in pairs(have or {}) do
        local u = upgrades[key]
        if u and u.feature == feature then return true end
    end
    return false
end

--- Wer wohnt dort (wem gehoert das Lager)? Mieter vor Eigentuemer.
function L.Resident(row)
    if not row then return nil end
    if (row.tenant_cid or '') ~= '' then return row.tenant_cid end
    if row.status == 'owned' and (row.owner_cid or '') ~= '' then return row.owner_cid end
    return nil
end

--- Rolle eines Charakters: 'owner' | 'landlord' | 'tenant' | 'lessee' | nil
function L.RoleOf(row, cid)
    if not row or not cid or cid == '' then return nil end
    if row.status == 'owned' and row.owner_cid == cid then
        return (row.tenant_cid or '') ~= '' and 'landlord' or 'owner'
    end
    if (row.tenant_cid or '') == cid then
        return row.status == 'leased' and 'lessee' or 'tenant'
    end
    return nil
end

--- Faellige Grundsteuer-Perioden seit dem letzten Bescheid (gedeckelt, kein Aufholen ueber Wochen)
function L.TaxPeriodsDue(nextAt, now, periodDays, cap)
    nextAt, now = L.Int(nextAt), L.Int(now)
    if nextAt <= 0 or now < nextAt then return 0, nextAt end
    local per = math.max(1, L.Int(periodDays)) * 86400
    local n = 1 + math.floor((now - nextAt) / per)
    n = math.min(n, math.max(1, L.Int(cap)))
    return n, nextAt + (1 + math.floor((now - nextAt) / per)) * per
end

--- Naechster Punkt aus einer Liste innerhalb eines Radius. list = { id = coords }
function L.Nearest(pos, list, radius)
    local best, bestD = nil, radius or math.huge
    for id, c in pairs(list) do
        local d = L.Dist(pos, c)
        if d <= bestD then best, bestD = id, d end
    end
    return best, bestD
end

--- Preis gueltig?
function L.ValidPrice(v, min, max)
    v = tonumber(v)
    if not v or v ~= v or v % 1 ~= 0 then return nil end
    if v < (min or 1) or v > (max or 1e12) then return nil end
    return v
end
