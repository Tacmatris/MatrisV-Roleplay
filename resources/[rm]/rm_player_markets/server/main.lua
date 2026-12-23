--[[
    rm_player_markets :: server/main.lua
    Marktstaende: Aufstellen (Item market_stall_kit), Ware mit Preisen, Verkauf (Selbstbedienungskasse oder NPC-Verkaeufer),
    Marktabgabe an rm_government, Ablauf/Abbau/Raeumung mit Rueckgabe beim Marktmeister, Kontrolle durch die Obrigkeit.

    Anti-Exploit:
      - Aufstellen: Server prueft Sperrzonen, Marktplatz-Kapazitaet, Abstand, Entfernung zur Figur, Schein, Grenzen je Charakter
        und gesamt, Abklingzeit (aus der Datenbank, ueberlebt Reconnects). Alles unter einer globalen Sperre.
      - Kauf: unter Sperre des Standes; bedingtes UPDATE auf Menge UND Preis (der Kunde nennt den erwarteten Preis),
        danach Geld einziehen und Ware geben, bei Fehler alles zurueck.
      - Abbau/Ablauf: Status open -> closed/expired/removed (bedingt), dann in EINER Transaktion: Rueckgabe anlegen
        (eindeutig je Stand), Ware loeschen, Kasse leeren. Abholung pending -> done vor der Ausgabe.
      - Gebundene Gegenstaende (Leihgaben) und Geld/Behaelter koennen nicht eingelagert werden.
]]

Market = { Ready = false, Stalls = {}, Labels = {} }
local M = Market
local C = Config
local L = MarketLogic
local RES = GetCurrentResourceName()

local OfficeById = {}
for _, o in ipairs(C.Offices) do OfficeById[o.id] = o end
local ZoneById = {}
for _, z in ipairs(C.Zones) do ZoneById[z.id] = z end

function M.Now() return os.time() end
function M.Cid(src) return src and RM.GetCid(src) or nil end
function M.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function M.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function M.Audit(src, action, data, sev) RM.Audit(src, 'markets', action, data, sev or 0) end
function M.Money(c) return RM.FormatMoney(c) end

function M.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not M.Ready then return false, 'not_ready' end
        if not M.Cid(src) then return false, 'not_loaded' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function M.ItemLabel(name)
    if not M.Labels[name] then
        local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, name)
        M.Labels[name] = d and d.label or name
    end
    return M.Labels[name]
end

--- Rechte jobuebergreifend (Sheriff, Buergermeister ...): ohne festen Job, mit Ort
function M.Has(src, cap)
    if not RM.IsStarted('rm_job_creator') then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { coords = RM.GetCoords(src) }) == true
end
function M.Use(src, cap)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { coords = RM.GetCoords(src) })
end

--- Kontrolle sieht, wer kontrollieren ODER raeumen darf (Sheriff: beides, Buergermeister: raeumen)
function M.IsLaw(src) return M.Has(src, C.Law.InspectCap) or M.Has(src, C.Law.RemoveCap) end

local function treasury(city, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    if not RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city or 'state', amount, reason) then
        RM.Log('WARN', 'rm_player_markets: Buchung %s an Kasse %s fehlgeschlagen (%s)', M.Money(amount), tostring(city), tostring(reason))
    end
end

local function pay(cid, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if C.Sale.PayoutToBank and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    local ok = RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason)
    if not ok then RM.Log('ERROR', 'rm_player_markets: Auszahlung %s an %s fehlgeschlagen (%s)', M.Money(amount), tostring(cid), tostring(reason)) end
    return ok == true
end

---------------------------------------------------------------------------
-- Staende im Speicher + GlobalState (nur bei Aenderung)
---------------------------------------------------------------------------
local function rowToStall(r)
    return { id = L.Int(r.id), cid = r.cid, owner = r.owner_name, name = r.name, zone = r.zone ~= '' and r.zone or nil, city = r.city,
        x = tonumber(r.x), y = tonumber(r.y), z = tonumber(r.z), h = tonumber(r.heading) or 0.0, mode = r.mode,
        needsLicense = L.Int(r.needs_license) == 1, createdAt = L.Int(r.created_at), endsAt = L.Int(r.ends_at), renamedAt = L.Int(r.renamed_at) }
end

function M.Publish()
    local out = {}
    for _, s in pairs(M.Stalls) do
        out[#out + 1] = { id = s.id, name = s.name, owner = s.owner, x = s.x, y = s.y, z = s.z, h = s.h, mode = s.mode, ends = s.endsAt }
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    GlobalState.rm_markets = out
end

function M.Load()
    M.Stalls = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_market_stalls WHERE status = 'open'") or {}) do
        local s = rowToStall(r)
        M.Stalls[s.id] = s
    end
    M.Publish()
end

local function stallCoords(s) return vector3(s.x, s.y, s.z) end

local function nearStall(src, id, radius)
    id = RM.V.Int(id, 1)
    local s = id and M.Stalls[id]
    if not s then return nil, 'invalid_stall' end
    if not RM.IsNear(src, stallCoords(s), radius or (C.Stall.Radius + 2.0)) then return nil, 'not_at_stall' end
    return s
end

local function countInZone(zoneId)
    local n = 0
    for _, s in pairs(M.Stalls) do if s.zone == zoneId then n = n + 1 end end
    return n
end

local function countOpen()
    local n = 0
    for _ in pairs(M.Stalls) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- Schein
---------------------------------------------------------------------------
--- Rueckgabe: true | false, Grund
function M.LicenseOk(src, cid, city)
    if not RM.IsStarted('rm_civil_licenses') then return false, 'license_service_missing' end
    if RM.SafeExport('rm_civil_licenses', 'HasLicenseItem', false, src, C.Outside.LicenseKey) ~= true then return false, 'no_trade_license' end
    if C.Outside.RequireBusinessLicense then
        if not RM.IsStarted('rm_government') or not RM.SafeExport('rm_government', 'HasBusinessLicense', false, cid, C.Outside.BusinessKind, city) then
            return false, 'no_business_license'
        end
    end
    return true
end

function M.LicenseValid(cid)
    if not RM.IsStarted('rm_civil_licenses') then return true end   -- ohne Dienst keine Raeumung wegen Schein
    return RM.SafeExport('rm_civil_licenses', 'HasValidLicense', false, cid, C.Outside.LicenseKey) == true
end

---------------------------------------------------------------------------
-- Aufstellen
---------------------------------------------------------------------------
local function kitAt(src, slot)
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return nil end
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    for _, it in pairs(type(inv) == 'table' and inv or {}) do
        if type(it) == 'table' and math.tointeger(it.slot) == slot and it.name == C.Item and (tonumber(it.count) or 0) >= 1 then return slot end
    end
    return nil
end

local function lastPlaced(cid)
    return L.Int(MySQL.scalar.await('SELECT MAX(created_at) FROM rm_market_stalls WHERE cid = ?', { cid }))
end

local function openOf(cid)
    local n = 0
    for _, s in pairs(M.Stalls) do if s.cid == cid then n = n + 1 end end
    return n
end

--- Vorschau fuer das Aufstell-Formular (Ort = aktuelle Position der Figur)
M.Callback('pPrepare', function(src, slot)
    if not kitAt(src, slot) then return false, 'item_missing' end
    local cid = M.Cid(src)
    local pos = RM.GetCoords(src)
    local zone = L.ZoneAt(pos, C.Zones)
    local city = zone and zone.city or L.CityAt(pos, C.Cities)
    local needs = not (zone and zone.licenseFree)
    local licOk, licWhy = true, nil
    if needs then licOk, licWhy = M.LicenseOk(src, cid, city) end
    local wait = math.max(0, lastPlaced(cid) + C.Stall.PlaceCooldownMin * 60 - M.Now())
    local modes = {}
    for k, m in pairs(C.Modes) do modes[#modes + 1] = { value = k, label = m.label, note = m.note } end
    table.sort(modes, function(a, b) return a.value > b.value end)
    return true, {
        slot = RM.V.Int(slot, 1, 1000), zone = zone and zone.label or nil, zoneFull = zone and countInZone(zone.id) >= zone.maxStalls or false,
        city = city, needsLicense = needs, licenseOk = licOk, licenseWhy = licWhy, outsideAllowed = C.Outside.Allowed,
        forbidden = L.Forbidden(pos, C.Forbidden), rentPerHour = zone and zone.rentPerHour or C.Outside.RentPerHour, wagePerHour = C.Npc.wagePerHour,
        hours = C.Stall.Hours, defaultHours = C.Stall.DefaultHours, modes = modes, nameMin = C.Stall.NameMin, nameMax = C.Stall.NameMax,
        limitReached = openOf(cid) >= C.Stall.MaxPerCid, cooldown = wait, cash = L.Int(RM.Bridge.GetMoney and RM.Bridge.GetMoney(src, 'cash') or 0),
    }
end)

M.Callback('pPlace', function(src, slot, input, pos)
    local cid = M.Cid(src)
    local v, why = L.ValidSetup(input, C.Stall, C.Modes)
    if not v then return false, why end
    local p = type(pos) == 'table' and RM.V.Vec3(pos) or nil
    local heading = type(pos) == 'table' and RM.V.Num(pos.h, 0, 360) or 0.0
    if not p then return false, 'invalid_position' end
    local me = RM.GetCoords(src)
    if not me or L.Dist2D(me, p) > C.Stall.PlaceMaxDist or math.abs(me.z - p.z) > C.Stall.MaxZDelta then return false, 'too_far' end
    if not RM.Cooldown(src, 'market_place', 3000) then return false, 'rate_limited' end
    if RM.IsStarted('rm_law') and RM.SafeExport('rm_law', 'IsJailed', false, cid) then return false, 'jailed' end
    local forb = L.Forbidden(p, C.Forbidden)
    if forb then return false, 'forbidden_zone', forb end
    local zone = L.ZoneAt(p, C.Zones)
    if not zone and not C.Outside.Allowed then return false, 'outside_not_allowed' end
    local city = zone and zone.city or L.CityAt(p, C.Cities)
    local needs = not (zone and zone.licenseFree)
    if needs then
        local ok, w = M.LicenseOk(src, cid, city)
        if not ok then return false, w end
    end
    return RM.WithLock('market:place', function()
        if openOf(cid) >= C.Stall.MaxPerCid then return false, 'stall_limit' end
        if countOpen() >= C.Stall.MaxTotal then return false, 'market_full' end
        if zone and countInZone(zone.id) >= zone.maxStalls then return false, 'zone_full' end
        if lastPlaced(cid) + C.Stall.PlaceCooldownMin * 60 > M.Now() then return false, 'place_cooldown' end
        if not L.SpacingOk(p, M.Stalls, C.Stall.MinSpacing) then return false, 'too_close' end
        local s = kitAt(src, slot)
        if not s then return false, 'item_missing' end
        local total, rent, wage = L.Cost(v.hours, zone, v.mode, C)
        if total > 0 and not RM.Bridge.RemoveMoney(src, total, 'cash', 'market_rent') then return false, 'not_enough_money' end
        if not RM.Bridge.RemoveItem(src, C.Item, 1, nil, s, 'market_place') then
            if total > 0 then RM.Bridge.AddMoney(src, total, 'cash', 'market_rent_refund') end
            return false, 'item_missing'
        end
        local now = M.Now()
        local id = MySQL.insert.await([[INSERT INTO rm_market_stalls (cid, owner_name, name, zone, city, x, y, z, heading, mode, status, needs_license,
            rent_paid, created_at, ends_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'open', ?, ?, ?, ?)]], {
            cid, M.Name(src):sub(1, 64), v.name, zone and zone.id or '', city, p.x, p.y, p.z, heading or 0.0, v.mode, needs and 1 or 0, total, now, now + v.hours * 3600 })
        if not id then
            RM.Bridge.AddItem(src, C.Item, 1, nil, nil, 'market_place_rollback')
            if total > 0 then RM.Bridge.AddMoney(src, total, 'cash', 'market_rent_refund') end
            return false, 'db_error'
        end
        treasury(city, rent, 'market_rent')     -- der Lohn des Verkaeufers verlaesst die Wirtschaft
        M.Stalls[id] = rowToStall({ id = id, cid = cid, owner_name = M.Name(src), name = v.name, zone = zone and zone.id or '', city = city, x = p.x, y = p.y, z = p.z,
            heading = heading, mode = v.mode, needs_license = needs and 1 or 0, created_at = now, ends_at = now + v.hours * 3600, renamed_at = 0 })
        M.Publish()
        M.Audit(src, 'place', { stall = id, zone = zone and zone.id, city = city, hours = v.hours, mode = v.mode, cost = total, rent = rent, wage = wage,
            x = math.floor(p.x), y = math.floor(p.y) })
        return true, { id = id, label = ('Euer Stand "%s" ist eroeffnet (%d Stunden, %s).'):format(v.name, v.hours, M.Money(total)) }
    end)
end, { rate = 4, window = 15000 })

---------------------------------------------------------------------------
-- Ansichten
---------------------------------------------------------------------------
local function stockOf(id)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_market_stock WHERE stall_id = ? AND count > 0 ORDER BY id ASC', { id }) or {}) do
        out[#out + 1] = { id = L.Int(r.id), item = r.item, label = r.label ~= '' and r.label or M.ItemLabel(r.item), count = L.Int(r.count), price = L.Int(r.price),
            unitWeight = L.Int(r.unit_weight), special = r.metadata ~= nil and r.metadata ~= '' }
    end
    return out
end

function M.InventoryFor(src)
    local out = {}
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    for _, it in pairs(type(inv) == 'table' and inv or {}) do
        if type(it) == 'table' and math.tointeger(it.slot) and type(it.name) == 'string' and (tonumber(it.count) or 0) > 0 then
            local meta = type(it.metadata) == 'table' and it.metadata or nil
            local allowed = L.ItemAllowed(it.name, C.Stock) and RM.Cargo.Allowed(it.name)
            if allowed and meta and RM.IsStarted('rm_civil_licenses') and RM.SafeExport('rm_civil_licenses', 'IsBoundItem', false, meta) then allowed = false end
            out[#out + 1] = { slot = math.tointeger(it.slot), name = it.name, label = (meta and meta.label) or it.label or M.ItemLabel(it.name),
                count = math.tointeger(it.count) or 1, allowed = allowed }
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

function M.StallView(src, s)
    local cid = M.Cid(src)
    local owner = s.cid == cid
    local row = MySQL.single.await('SELECT till, sales_total FROM rm_market_stalls WHERE id = ?', { s.id }) or {}
    local v = { id = s.id, name = s.name, owner = s.owner, mode = s.mode, modeLabel = (C.Modes[s.mode] or {}).label, zone = s.zone and (ZoneById[s.zone] or {}).label or nil,
        city = s.city, endsAt = s.endsAt, createdAt = s.createdAt, now = M.Now(), isOwner = owner, stock = stockOf(s.id),
        cash = L.Int(RM.Bridge.GetMoney and RM.Bridge.GetMoney(src, 'cash') or 0) }
    if owner then
        v.till, v.salesTotal, v.tillMax = L.Int(row.till), L.Int(row.sales_total), C.Till.Max
        v.inventory = M.InventoryFor(src)
        v.limits = { maxSlots = C.Stock.MaxSlots, maxWeight = C.Stock.MaxWeight, priceMin = C.Stock.PriceMin, priceMax = C.Stock.PriceMax,
            hours = C.Stall.Hours, maxTotalHours = C.Stall.MaxTotalHours, rentPerHour = s.zone and ZoneById[s.zone] and ZoneById[s.zone].rentPerHour or C.Outside.RentPerHour,
            wagePerHour = s.mode == 'npc' and C.Npc.wagePerHour or 0, nameMin = C.Stall.NameMin, nameMax = C.Stall.NameMax,
            renameAt = s.renamedAt + C.Stall.RenameCooldownMin * 60 }
        v.sales = {}
        for _, r in ipairs(MySQL.query.await('SELECT label, item, count, gross, tax, created_at FROM rm_market_sales WHERE stall_id = ? ORDER BY id DESC LIMIT 20', { s.id }) or {}) do
            v.sales[#v.sales + 1] = { label = r.label ~= '' and r.label or M.ItemLabel(r.item), count = L.Int(r.count), gross = L.Int(r.gross), tax = L.Int(r.tax), at = L.Int(r.created_at) }
        end
    end
    if M.IsLaw(src) then
        local forb = L.Forbidden(stallCoords(s), C.Forbidden)
        local valid = M.LicenseValid(s.cid)
        local allowed, why = L.RemovalAllowed(s.needsLicense, valid, forb, s.endsAt <= M.Now())
        v.law = { needsLicense = s.needsLicense, licenseValid = valid, forbidden = forb, removable = allowed, removeWhy = why,
            canRemove = M.Has(src, C.Law.RemoveCap), placedAt = s.createdAt }
    end
    return v
end

local function okView(src, s, label) return true, { view = M.StallView(src, s), result = label and { label = label } or nil } end

M.Callback('sView', function(src, id)
    local s, err = nearStall(src, id, C.Stall.InspectRadius)
    if not s then return false, err end
    return true, M.StallView(src, s)
end)

---------------------------------------------------------------------------
-- Betreiber: Ware, Preise, Kasse, Laufzeit, Name
---------------------------------------------------------------------------
local function ownerAt(src, id)
    local s, err = nearStall(src, id)
    if not s then return nil, err end
    if s.cid ~= M.Cid(src) then return nil, 'not_owner' end
    return s
end

M.Callback('sStock', function(src, id, picks)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    if type(picks) ~= 'table' or #picks == 0 or #picks > C.Stock.MaxSlots then return false, 'nothing_selected' end
    local prices, take = {}, {}
    local bySlot = {}
    for _, it in ipairs(M.InventoryFor(src)) do bySlot[it.slot] = it end
    for i, p in ipairs(picks) do
        local slot = type(p) == 'table' and RM.V.Int(p.slot, 1, 1000) or nil
        local price = type(p) == 'table' and L.ValidPrice(p.price, C.Stock) or nil
        if not slot or not bySlot[slot] then return false, 'invalid_slot' end
        if not bySlot[slot].allowed then return false, 'item_not_allowed' end
        if not price then return false, 'invalid_price' end
        prices[i] = price
        take[i] = { slot = slot, count = p.count }
    end
    return RM.WithLock('market:' .. s.id, function()
        if not M.Stalls[s.id] then return false, 'invalid_stall' end
        local rows = MySQL.query.await('SELECT id, item, count, unit_weight, price, metadata FROM rm_market_stock WHERE stall_id = ? AND count > 0', { s.id }) or {}
        local weight = 0
        for _, r in ipairs(rows) do weight = weight + L.Int(r.count) * L.Int(r.unit_weight) end
        local okT, list, w = RM.Cargo.Take(src, take, { maxStacks = C.Stock.MaxSlots, maxWeight = C.Stock.MaxWeight - weight, reason = 'market_stock' })
        if not okT then return false, list end
        local queries, newRows = {}, #rows
        for i, e in ipairs(list) do
            if not L.ItemAllowed(e.name, C.Stock) then
                RM.Cargo.Give(src, list, 'market_stock_rollback')
                return false, 'item_not_allowed'
            end
            local merged = false
            if not e.metadata then
                for _, r in ipairs(rows) do
                    if r.item == e.name and (r.metadata == nil or r.metadata == '') and L.Int(r.price) == prices[i] then
                        queries[#queries + 1] = { query = 'UPDATE rm_market_stock SET count = count + ? WHERE id = ? AND stall_id = ?', values = { e.count, r.id, s.id } }
                        merged = true
                        break
                    end
                end
            end
            if not merged then
                newRows = newRows + 1
                queries[#queries + 1] = { query = [[INSERT INTO rm_market_stock (stall_id, item, label, count, unit_weight, price, metadata) VALUES (?, ?, ?, ?, ?, ?, ?)]],
                    values = { s.id, e.name, (e.label or e.name):sub(1, 64), e.count, e.count > 0 and math.floor((e.weight or 0) / e.count) or 0, prices[i],
                        e.metadata and RM.JsonEncode(e.metadata) or '' } }
            end
        end
        if newRows > C.Stock.MaxSlots then
            RM.Cargo.Give(src, list, 'market_stock_rollback')
            return false, 'stall_full'
        end
        if not MySQL.transaction.await(queries) then
            RM.Cargo.Give(src, list, 'market_stock_rollback')
            return false, 'db_error'
        end
        M.Audit(src, 'stock', { stall = s.id, items = RM.Cargo.Summary(list, 6), weight = w })
        return okView(src, s, 'Ware ausgelegt.')
    end)
end, { rate = 6, window = 10000 })

M.Callback('sUnstock', function(src, id, rowId, count)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    rowId, count = RM.V.Int(rowId, 1), RM.V.Int(count, 1, 100000)
    if not rowId or not count then return false, 'invalid_input' end
    return RM.WithLock('market:' .. s.id, function()
        local r = MySQL.single.await('SELECT * FROM rm_market_stock WHERE id = ? AND stall_id = ?', { rowId, s.id })
        if not r or L.Int(r.count) < count then return false, 'invalid_count' end
        local meta = r.metadata and r.metadata ~= '' and RM.JsonDecode(r.metadata, nil) or nil
        if not RM.Bridge.CanCarryItem(src, r.item, count, meta) then return false, 'inventory_full' end
        local n = MySQL.update.await('UPDATE rm_market_stock SET count = count - ? WHERE id = ? AND stall_id = ? AND count >= ?', { count, rowId, s.id, count })
        if (n or 0) ~= 1 then return false, 'invalid_count' end
        if not RM.Bridge.AddItem(src, r.item, count, meta, nil, 'market_unstock') then
            MySQL.update.await('UPDATE rm_market_stock SET count = count + ? WHERE id = ?', { count, rowId })
            return false, 'inventory_full'
        end
        MySQL.query.await('DELETE FROM rm_market_stock WHERE id = ? AND count = 0', { rowId })
        M.Audit(src, 'unstock', { stall = s.id, item = r.item, count = count })
        return okView(src, s, 'Ware zurueckgenommen.')
    end)
end)

M.Callback('sPrice', function(src, id, rowId, price)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    rowId, price = RM.V.Int(rowId, 1), L.ValidPrice(price, C.Stock)
    if not rowId or not price then return false, 'invalid_price' end
    return RM.WithLock('market:' .. s.id, function()
        local n = MySQL.update.await('UPDATE rm_market_stock SET price = ? WHERE id = ? AND stall_id = ?', { price, rowId, s.id })
        if (n or 0) ~= 1 then return false, 'invalid_input' end
        return okView(src, s, 'Preis geaendert.')
    end)
end, { rate = 10, window = 10000 })

M.Callback('sTill', function(src, id)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    return RM.WithLock('market:' .. s.id, function()
        local till = L.Int(MySQL.scalar.await('SELECT till FROM rm_market_stalls WHERE id = ?', { s.id }))
        if till <= 0 then return false, 'till_empty' end
        local n = MySQL.update.await('UPDATE rm_market_stalls SET till = 0 WHERE id = ? AND till = ?', { s.id, till })
        if (n or 0) ~= 1 then return false, 'till_empty' end
        if not RM.Bridge.AddMoney(src, till, 'cash', 'market_till') then
            MySQL.update.await('UPDATE rm_market_stalls SET till = till + ? WHERE id = ?', { till, s.id })
            return false, 'payment_failed'
        end
        M.Audit(src, 'till', { stall = s.id, amount = till })
        return okView(src, s, ('Kasse geleert: %s'):format(M.Money(till)))
    end)
end)

M.Callback('sExtend', function(src, id, hours)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    hours = math.tointeger(tonumber(hours))
    local okH = false
    for _, h in ipairs(C.Stall.Hours) do if h == hours then okH = true end end
    if not okH then return false, 'invalid_duration' end
    return RM.WithLock('market:' .. s.id, function()
        if not M.Stalls[s.id] then return false, 'invalid_stall' end
        if not L.CanExtend(s.createdAt, s.endsAt, hours, C.Stall.MaxTotalHours) then return false, 'max_duration' end
        local zone = s.zone and ZoneById[s.zone] or nil
        local total, rent = L.Cost(hours, zone, s.mode, C)
        if total > 0 and not RM.Bridge.RemoveMoney(src, total, 'cash', 'market_rent') then return false, 'not_enough_money' end
        local newEnds = s.endsAt + hours * 3600
        local n = MySQL.update.await("UPDATE rm_market_stalls SET ends_at = ?, rent_paid = rent_paid + ? WHERE id = ? AND status = 'open' AND ends_at = ?",
            { newEnds, total, s.id, s.endsAt })
        if (n or 0) ~= 1 then
            if total > 0 then RM.Bridge.AddMoney(src, total, 'cash', 'market_rent_refund') end
            return false, 'invalid_stall'
        end
        treasury(s.city, rent, 'market_rent')
        s.endsAt = newEnds
        M.Publish()
        M.Audit(src, 'extend', { stall = s.id, hours = hours, cost = total })
        return okView(src, s, ('Verlaengert um %d Stunden (%s).'):format(hours, M.Money(total)))
    end)
end)

M.Callback('sRename', function(src, id, name)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    name = L.ValidName(name, C.Stall)
    if not name then return false, 'invalid_name' end
    if s.renamedAt + C.Stall.RenameCooldownMin * 60 > M.Now() then return false, 'rename_cooldown' end
    local now = M.Now()
    local n = MySQL.update.await("UPDATE rm_market_stalls SET name = ?, renamed_at = ? WHERE id = ? AND status = 'open'", { name, now, s.id })
    if (n or 0) ~= 1 then return false, 'invalid_stall' end
    M.Audit(src, 'rename', { stall = s.id, from = s.name, to = name })
    s.name, s.renamedAt = name, now
    M.Publish()
    return okView(src, s, 'Name geaendert.')
end, { rate = 3, window = 30000 })

---------------------------------------------------------------------------
-- Kauf
---------------------------------------------------------------------------
M.Callback('sBuy', function(src, id, rowId, count, expected)
    local s, err = nearStall(src, id)
    if not s then return false, err end
    local cid = M.Cid(src)
    if s.cid == cid then return false, 'own_stall' end
    rowId, count, expected = RM.V.Int(rowId, 1), RM.V.Int(count, 1, C.Sale.MaxPerPurchase), RM.V.Int(expected, 0, C.Stock.PriceMax)
    if not rowId or not count or not expected then return false, 'invalid_input' end
    if s.endsAt <= M.Now() then return false, 'stall_closed' end
    if not RM.Cooldown(src, 'market_buy', C.Sale.CooldownMs) then return false, 'rate_limited' end
    return RM.WithLock('market:' .. s.id, function()
        if not M.Stalls[s.id] then return false, 'stall_closed' end
        local r = MySQL.single.await('SELECT * FROM rm_market_stock WHERE id = ? AND stall_id = ?', { rowId, s.id })
        if not r or L.Int(r.count) < count then return false, 'sold_out' end
        if L.Int(r.price) ~= expected then return false, 'price_changed' end
        local gross = expected * count
        if s.mode == 'self' then
            local till = L.Int(MySQL.scalar.await('SELECT till FROM rm_market_stalls WHERE id = ?', { s.id }))
            if not L.TillRoom(till, gross, C.Till.Max) then return false, 'till_full' end
        end
        local meta = r.metadata and r.metadata ~= '' and RM.JsonDecode(r.metadata, nil) or nil
        if not RM.Bridge.CanCarryItem(src, r.item, count, meta) then return false, 'inventory_full' end
        local n = MySQL.update.await('UPDATE rm_market_stock SET count = count - ? WHERE id = ? AND stall_id = ? AND count >= ? AND price = ?',
            { count, rowId, s.id, count, expected })
        if (n or 0) ~= 1 then return false, 'sold_out' end
        local function restock() MySQL.update.await('UPDATE rm_market_stock SET count = count + ? WHERE id = ?', { count, rowId }) end
        if not RM.Bridge.RemoveMoney(src, gross, 'cash', 'market_buy:' .. s.id) then restock() return false, 'not_enough_money' end
        if not RM.Bridge.AddItem(src, r.item, count, meta, nil, 'market_buy:' .. s.id) then
            RM.Bridge.AddMoney(src, gross, 'cash', 'market_buy_refund')
            restock()
            return false, 'inventory_full'
        end
        local tax = 0
        if RM.IsStarted('rm_government') then tax = L.ClampTax(RM.SafeExport('rm_government', 'ApplyTax', 0, s.city, C.Sale.TaxKind, gross, 'market:' .. s.id), gross) end
        local net = gross - tax
        if s.mode == 'self' then
            MySQL.update.await('UPDATE rm_market_stalls SET till = till + ?, sales_total = sales_total + ? WHERE id = ?', { net, gross, s.id })
        else
            MySQL.update.await('UPDATE rm_market_stalls SET sales_total = sales_total + ? WHERE id = ?', { gross, s.id })
            pay(s.cid, net, 'market_sale:' .. s.id)
        end
        MySQL.insert.await('INSERT INTO rm_market_sales (stall_id, buyer_cid, item, label, count, gross, tax, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            { s.id, cid, r.item, r.label or '', count, gross, tax, M.Now() })
        MySQL.query.await('DELETE FROM rm_market_stock WHERE id = ? AND count = 0', { rowId })
        if C.Economy.ReportSales and RM.IsStarted('rm_economy_jobs') then
            local d = L.EconomyDelta(count, C.Economy.Factor)
            if d > 0 then RM.SafeExport('rm_economy_jobs', 'AdjustStock', false, r.item, d) end
        end
        local o = M.SrcOf(s.cid)
        if o then RM.Notify(o, ('Marktstand "%s": %dx %s verkauft (%s).'):format(s.name, count, r.label ~= '' and r.label or r.item, M.Money(gross)), 'success', 5000) end
        M.Audit(src, 'buy', { stall = s.id, item = r.item, count = count, gross = gross, tax = tax, seller = s.cid })
        return okView(src, s, ('Gekauft: %dx %s fuer %s'):format(count, r.label ~= '' and r.label or M.ItemLabel(r.item), M.Money(gross)))
    end)
end, { rate = 8, window = 10000 })

---------------------------------------------------------------------------
-- Schliessen (Abbau, Ablauf, Raeumung) und Rueckgaben
---------------------------------------------------------------------------
--- Ware, Kasse und Kit eines geschlossenen Standes in eine Rueckgabe ueberfuehren (eine Transaktion, wiederholbar)
function M.Finalize(id)
    local st = MySQL.single.await('SELECT * FROM rm_market_stalls WHERE id = ?', { id })
    if not st or st.status == 'open' or L.Int(st.finalized) == 1 then return false end
    local list = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_market_stock WHERE stall_id = ? AND count > 0', { id }) or {}) do
        local meta = r.metadata and r.metadata ~= '' and RM.JsonDecode(r.metadata, nil) or nil
        list[#list + 1] = { name = r.item, count = L.Int(r.count), metadata = type(meta) == 'table' and meta or nil, label = r.label ~= '' and r.label or r.item,
            weight = L.Int(r.count) * L.Int(r.unit_weight) }
    end
    local kit = C.Stall.ReturnKit and (st.status ~= 'removed' or C.Stall.ReturnKitOnRemoval)
    if kit then list[#list + 1] = { name = C.Item, count = 1, label = M.ItemLabel(C.Item), weight = 0 } end
    local till = L.Int(st.till)
    local queries = {
        { query = 'UPDATE rm_market_stalls SET finalized = 1, till = 0 WHERE id = ? AND finalized = 0', values = { id } },
        { query = 'DELETE FROM rm_market_stock WHERE stall_id = ?', values = { id } },
    }
    if #list > 0 or till > 0 then
        table.insert(queries, 1, { query = [[INSERT INTO rm_market_claims (stall_id, cid, stall_name, items, cash, city, reason, status, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', ?)]], values = { id, st.cid, st.name, RM.Cargo.Encode(list), till, st.city, st.status, M.Now() } })
    end
    local ok = MySQL.transaction.await(queries)
    if not ok then
        RM.Log('ERROR', 'rm_player_markets: Rueckgabe fuer Stand %d fehlgeschlagen - wird erneut versucht', id)
        return false
    end
    return true
end

--- Stand schliessen. status: closed | expired | removed. Rueckgabe: true | false
function M.Close(id, status, by, reason)
    return RM.WithLock('market:' .. id, function()
        local n = MySQL.update.await("UPDATE rm_market_stalls SET status = ?, closed_at = ?, removed_by = ?, removed_reason = ? WHERE id = ? AND status = 'open'",
            { status, M.Now(), tostring(by or ''):sub(1, 64), tostring(reason or ''):sub(1, 160), id })
        if (n or 0) ~= 1 then return false end
        local s = M.Stalls[id]
        M.Stalls[id] = nil
        M.Publish()
        M.Finalize(id)
        if s then
            local o = M.SrcOf(s.cid)
            local txt = ({ expired = 'Die Standzeit von "%s" ist abgelaufen.', removed = 'Euer Stand "%s" wurde von der Obrigkeit geraeumt.' })[status]
            if o and txt then RM.Notify(o, txt:format(s.name) .. ' Ware und Kasse liegen beim Marktmeister.', status == 'removed' and 'error' or 'info', 9000) end
        end
        return true
    end)
end

function M.ClaimsOf(cid)
    local out = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_market_claims WHERE cid = ? AND status = 'pending' ORDER BY id ASC LIMIT 20", { cid }) or {}) do
        local list = RM.Cargo.Decode(r.items) or {}
        out[#out + 1] = { id = L.Int(r.id), stall = r.stall_name, reason = r.reason, cash = L.Int(r.cash), items = RM.Cargo.Summary(list, 6), count = #list,
            createdAt = L.Int(r.created_at), untilAt = L.Int(r.created_at) + C.Claims.Days * 86400 }
    end
    return out
end

--- Rueckgabe ausgeben. Rueckgabe: true, Zusammenfassung | false, Grund
function M.Collect(src, claimId)
    local cid = M.Cid(src)
    return RM.WithLock('market:claim:' .. claimId, function()
        local r = MySQL.single.await('SELECT * FROM rm_market_claims WHERE id = ?', { claimId })
        if not r or r.cid ~= cid or r.status ~= 'pending' then return false, 'nothing_to_collect' end
        local list = RM.Cargo.Decode(r.items)
        if not list then return false, 'db_error' end
        if #list > 0 and not RM.Cargo.CanGive(src, list) then return false, 'inventory_full' end
        local n = MySQL.update.await("UPDATE rm_market_claims SET status = 'done', done_at = ? WHERE id = ? AND status = 'pending' AND cid = ?", { M.Now(), claimId, cid })
        if (n or 0) ~= 1 then return false, 'nothing_to_collect' end
        if #list > 0 and not RM.Cargo.Give(src, list, 'market_claim') then
            MySQL.update.await("UPDATE rm_market_claims SET status = 'pending', done_at = 0 WHERE id = ? AND status = 'done'", { claimId })
            return false, 'inventory_full'
        end
        local cash = L.Int(r.cash)
        if cash > 0 and not RM.Bridge.AddMoney(src, cash, 'cash', 'market_claim') then pay(cid, cash, 'market_claim') end
        M.Audit(src, 'collect', { claim = claimId, stall = L.Int(r.stall_id), cash = cash, items = RM.Cargo.Summary(list, 6) })
        return true, ('%s%s'):format(#list > 0 and RM.Cargo.Summary(list, 4) or '', cash > 0 and ((#list > 0 and ' und ' or '') .. M.Money(cash)) or '')
    end)
end

M.Callback('sClose', function(src, id)
    local s, err = ownerAt(src, id)
    if not s then return false, err end
    local name = s.name
    if not M.Close(s.id, 'closed', M.Cid(src), 'owner') then return false, 'invalid_stall' end
    M.Audit(src, 'close', { stall = s.id })
    local claim = MySQL.scalar.await("SELECT id FROM rm_market_claims WHERE stall_id = ? AND status = 'pending'", { s.id })
    if claim then
        local ok, what = M.Collect(src, L.Int(claim))
        if ok then return true, { closed = true, result = { label = ('Stand "%s" abgebaut. Ihr nehmt mit: %s.'):format(name, what) } } end
        return true, { closed = true, result = { label = ('Stand "%s" abgebaut. Ihr koennt nicht alles tragen - der Rest liegt beim Marktmeister.'):format(name) } }
    end
    return true, { closed = true, result = { label = ('Stand "%s" abgebaut.'):format(name) } }
end)

---------------------------------------------------------------------------
-- Obrigkeit
---------------------------------------------------------------------------
M.Callback('lRemove', function(src, id, reason)
    local s, err = nearStall(src, id, C.Stall.InspectRadius)
    if not s then return false, err end
    reason = L.Clean(reason, 120)
    if not reason then return false, 'invalid_input' end
    if not M.IsLaw(src) then return false, 'no_capability' end
    local forb = L.Forbidden(stallCoords(s), C.Forbidden)
    local allowed, why = L.RemovalAllowed(s.needsLicense, M.LicenseValid(s.cid), forb, s.endsAt <= M.Now())
    if not allowed then return false, 'removal_not_allowed' end
    local okU, whyU = M.Use(src, C.Law.RemoveCap)
    if not okU then return false, whyU or 'no_capability' end
    local name = s.name
    if not M.Close(s.id, 'removed', M.Cid(src), ('%s: %s'):format(why, reason)) then return false, 'invalid_stall' end
    M.Audit(src, 'remove', { stall = s.id, owner = s.cid, why = why, reason = reason }, 1)
    return true, { closed = true, result = { label = ('Stand "%s" geraeumt (%s).'):format(name, why == 'no_license' and 'kein gueltiger Marktschein'
        or (why == 'forbidden_zone' and 'Sperrzone' or 'Standzeit abgelaufen')) } }
end)

---------------------------------------------------------------------------
-- Marktmeister
---------------------------------------------------------------------------
local function atOffice(src, id)
    local o = OfficeById[RM.V.Key(id, 32) or '']
    if not o then return nil, 'invalid_office' end
    if not RM.IsNear(src, o.coords, C.OfficeRadius + 2.0) then return nil, 'not_at_office' end
    return o
end

function M.OfficeView(src, o)
    local cid = M.Cid(src)
    local zones = {}
    for _, z in ipairs(C.Zones) do
        zones[#zones + 1] = { label = z.label, rentPerHour = z.rentPerHour, stalls = countInZone(z.id), maxStalls = z.maxStalls, licenseFree = z.licenseFree }
    end
    local mine = {}
    for _, s in pairs(M.Stalls) do if s.cid == cid then mine[#mine + 1] = { id = s.id, name = s.name, endsAt = s.endsAt, zone = s.zone and (ZoneById[s.zone] or {}).label } end end
    return { office = o.id, label = o.label, now = M.Now(), claims = M.ClaimsOf(cid), zones = zones, mine = mine,
        rules = { outsideRent = C.Outside.RentPerHour, outsideAllowed = C.Outside.Allowed, business = C.Outside.RequireBusinessLicense, maxHours = C.Stall.MaxTotalHours,
            wagePerHour = C.Npc.wagePerHour, claimDays = C.Claims.Days, perCid = C.Stall.MaxPerCid, cooldownMin = C.Stall.PlaceCooldownMin } }
end

M.Callback('oView', function(src, id)
    local o, err = atOffice(src, id)
    if not o then return false, err end
    return true, M.OfficeView(src, o)
end)

M.Callback('oCollect', function(src, id, claimId)
    local o, err = atOffice(src, id)
    if not o then return false, err end
    claimId = RM.V.Int(claimId, 1)
    if not claimId then return false, 'invalid_input' end
    local ok, what = M.Collect(src, claimId)
    if not ok then return false, what end
    return true, { view = M.OfficeView(src, o), result = { label = ('Abgeholt: %s'):format(what) } }
end)

---------------------------------------------------------------------------
-- Wartung, Exports, Start
---------------------------------------------------------------------------
function M.Maintain()
    local now = M.Now()
    local due = {}
    for id, s in pairs(M.Stalls) do
        if s.endsAt <= now then due[#due + 1] = id end
    end
    for _, id in ipairs(due) do M.Close(id, 'expired', '', 'expired') end
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_market_stalls WHERE status <> 'open' AND finalized = 0 LIMIT 20") or {}) do
        RM.WithLock('market:' .. L.Int(r.id), function() M.Finalize(L.Int(r.id)) end)
    end
    for _, r in ipairs(MySQL.query.await("SELECT id, cash, city FROM rm_market_claims WHERE status = 'pending' AND created_at < ? LIMIT 20",
        { now - C.Claims.Days * 86400 }) or {}) do
        RM.WithLock('market:claim:' .. L.Int(r.id), function()
            local n = MySQL.update.await("UPDATE rm_market_claims SET status = 'forfeit', done_at = ? WHERE id = ? AND status = 'pending'", { now, r.id })
            if (n or 0) == 1 then
                treasury(r.city, r.cash, 'market_claim_forfeit')
                M.Audit(nil, 'claim_forfeit', { claim = L.Int(r.id), cash = L.Int(r.cash) })
            end
        end)
    end
end

exports('IsReady', function() return M.Ready end)
exports('GetOpenStalls', function()
    local out = {}
    for _, s in pairs(M.Stalls) do out[#out + 1] = { id = s.id, name = s.name, owner = s.owner, city = s.city, zone = s.zone, mode = s.mode, endsAt = s.endsAt,
        coords = stallCoords(s) } end
    return out
end)
exports('GetStallsOf', function(cid)
    local out = {}
    for _, s in pairs(M.Stalls) do if s.cid == cid then out[#out + 1] = { id = s.id, name = s.name, endsAt = s.endsAt } end end
    return out
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_markets.sql' }) then
        RM.Log('ERROR', 'rm_player_markets: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    M.Load()
    M.Ready = true
    while true do
        local ok, err = pcall(M.Maintain)
        if not ok then RM.Log('ERROR', 'rm_player_markets: Wartung fehlgeschlagen: %s', tostring(err)) end
        Wait(30000)
    end
end)
