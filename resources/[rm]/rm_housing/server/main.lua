--[[
    rm_housing :: server/main.lua
    Kern: Zustand der Immobilien, Rollen und Zugang, Schluessel, Tuerschloesser, Lager, Ausbau, Uebersicht.

    Rollen (aus der Datenbank, nie vom Client):
      owner    = Eigentuemer, wohnt selbst              -> Tuer, Lager, Schluessel, Ausbau, Verkauf, Untervermietung
      landlord = Eigentuemer mit Untermieter            -> nur Verwaltung (Miete, Kuendigung, Verkauf); kein Zutritt
      tenant   = Untermieter eines Eigentuemers         -> Tuer, Lager, Schluessel, Miete zahlen, Auszug
      lessee   = Paechter einer staedtischen Immobilie  -> wie tenant
      key      = gueltiger Hausschluessel (Generation)  -> Tuer und Lager
      Gewaehrungen auf Zeit: law (Durchsuchung), burglar (Tuer aufgebrochen), burglar_stash (Truhe aufgebrochen)

    Lager: managed Stash 'house_<id>_<gen>'. Wechselt der Bewohner unfreiwillig (Raeumung, Zwangsversteigerung, Kuendigungsende),
    bleibt das alte Lager als "Raeumungsgut" am Grundbuchamt der Stadt abholbar; freiwillige Wechsel verlangen ein leeres Lager.
]]

Housing = { Ready = false, Rows = {}, Grants = {}, Busy = {}, Relock = {}, Claims = {} }
local H = Housing
local C = Config
local L = HousingLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function H.Audit(src, action, data, sev) RM.Audit(src, 'housing', action, data, sev or 0) end
function H.Cid(src) return src and RM.GetCid(src) or nil end
function H.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function H.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function H.Money(c) return RM.FormatMoney(c) end
function H.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function H.Prop(id) return type(id) == 'string' and C.Properties[id] or nil end
function H.Label(id) return (C.Properties[id] or {}).label or tostring(id) end

function H.Has(src, cap, ctx)
    local ok, why, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    return ok == true, why, type(sum) == 'table' and sum.job or nil
end
function H.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

-- Geld (Bank zuerst, sonst Bargeld)
function H.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end
--- Auszahlung an einen Charakter (Bank, sonst Bargeld online, sonst Bargeld offline). via = 'cash' erzwingt Bargeld.
function H.Payout(cid, amount, reason, via)
    if amount <= 0 then return true end
    local src = H.SrcOf(cid)
    if via ~= 'cash' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end
--- Rueckerstattung einer Zahlung auf demselben Weg
function H.Refund(src, amount, via, reason)
    if amount <= 0 then return true end
    return H.Payout(H.Cid(src), amount, reason, via == 'cash' and 'cash' or nil)
end
function H.Treasury(city, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('housing:%s'):format(reason):sub(1, 128)) == true
end
function H.TreasuryTake(city, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, city, amount, ('housing:%s'):format(reason):sub(1, 128)) == true
end
function H.CityLabel(city)
    for _, c in ipairs(RM.SafeExport('rm_core_bridge', 'GetCities', {}, nil) or {}) do
        if type(c) == 'table' and c.id == city then return c.label end
    end
    return city
end

function H.Log(id, kind, cid, other, amount, note)
    MySQL.insert('INSERT INTO rm_property_log (property, kind, cid, other_cid, amount, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { id, kind, cid or '', other or '', math.floor(amount or 0), tostring(note or ''):sub(1, 160), now() })
end

--- Zustimmung (RedM-Prompt beim Gefragten)
function H.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

--- Zeitgesteuerte Handlung (Server misst; Spieler muss stehen bleiben)
function H.Timed(src, seconds, label, anim)
    if H.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    H.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
    end
    H.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

function H.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not H.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

H.Callback('cancel', function(src)
    local job = H.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Zustand
---------------------------------------------------------------------------
local FIELDS = { 'status', 'owner_cid', 'owner_name', 'tenant_cid', 'tenant_name', 'tenant_rent', 'rent_paid_until', 'tenant_ends_at',
    'key_gen', 'keys_issued', 'stash_gen', 'locked', 'upgrades', 'purchase_price', 'acquired_at', 'tax_next_at', 'deed_serial', 'lease_serial' }
local INTS = { tenant_rent = true, rent_paid_until = true, tenant_ends_at = true, key_gen = true, keys_issued = true, stash_gen = true,
    purchase_price = true, acquired_at = true, tax_next_at = true }

local function normRow(r)
    for k in pairs(INTS) do r[k] = L.Int(r[k]) end
    r.locked = (r.locked == true or tonumber(r.locked) == 1)
    local up = RM.JsonDecode(r.upgrades or '[]', {})
    r.upgradeList = type(up) == 'table' and up or {}
    r.have = L.UpgradeSet(r.upgradeList)
    for _, k in ipairs({ 'owner_cid', 'owner_name', 'tenant_cid', 'tenant_name', 'deed_serial', 'lease_serial' }) do r[k] = r[k] or '' end
    return r
end

function H.Save(id)
    local r = H.Rows[id]
    if not r then return false end
    r.upgrades = RM.JsonEncode(r.upgradeList or {})
    r.updated_at = now()
    local vals = {}
    for _, f in ipairs(FIELDS) do
        local v = r[f]
        if f == 'locked' then v = r.locked and 1 or 0 end
        vals[#vals + 1] = v
    end
    vals[#vals + 1] = r.updated_at
    vals[#vals + 1] = id
    local sets = {}
    for _, f in ipairs(FIELDS) do sets[#sets + 1] = f .. ' = ?' end
    return MySQL.update.await(('UPDATE rm_properties SET %s, updated_at = ? WHERE id = ?'):format(table.concat(sets, ', ')), vals) ~= nil
end

function H.Load()
    for id in pairs(C.Properties) do
        MySQL.insert.await('INSERT IGNORE INTO rm_properties (id, status, updated_at) VALUES (?, ?, ?)', { id, 'free', now() })
    end
    H.Rows = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_properties') or {}) do
        if C.Properties[r.id] then H.Rows[r.id] = normRow(r) end
    end
end

--- Grundbuchamt der Stadt einer Immobilie
function H.OfficeOfCity(city)
    for _, o in ipairs(C.Offices) do if o.city == city then return o end end
    return nil
end
function H.OfficeAt(src)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, o in ipairs(C.Offices) do
        if #(pos - o.coords) <= C.Radius.Office + 0.5 then return o end
    end
    return nil
end
function H.PropAt(src, field, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    local best, bestD = nil, radius + 0.5
    for id, p in pairs(C.Properties) do
        local c = p[field]
        if c then
            local d = #(pos - c)
            if d <= bestD then best, bestD = id, d end
        end
    end
    return best
end
function H.EntranceAt(src) return H.PropAt(src, 'entrance', C.Radius.Entrance) end
function H.StorageAt(src) return H.PropAt(src, 'storage', C.Radius.Storage) end

---------------------------------------------------------------------------
-- Rollen, Schluessel, Gewaehrungen
---------------------------------------------------------------------------
function H.Role(src, id)
    return L.RoleOf(H.Rows[id], H.Cid(src))
end

function H.HasKey(src, id)
    local row = H.Rows[id]
    if not row then return false end
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and it.name == C.Items.Key and L.KeyValid(it.metadata, id, row.key_gen) then return true end
    end
    return false
end

function H.Grant(id, src, kind, minutes)
    H.Grants[id] = H.Grants[id] or {}
    H.Grants[id][src] = { kind = kind, ['until'] = now() + math.floor(minutes * 60) }
end
function H.GrantOf(id, src)
    local g = H.Grants[id] and H.Grants[id][src]
    if g and g['until'] > now() then return g.kind end
    if g then H.Grants[id][src] = nil end
    return nil
end

--- Zutritt (Tuer): Bewohner, Schluessel, Durchsuchung, aufgebrochene Tuer. Rueckgabe: Art | nil
function H.DoorAccess(src, id)
    local role = H.Role(src, id)
    if role == 'owner' or role == 'tenant' or role == 'lessee' then return role end
    local g = H.GrantOf(id, src)
    if g == 'law' then return 'law' end
    if H.HasKey(src, id) then return 'key' end
    return nil
end
--- Zugriff aufs Lager (wie Tuer, aber Einbrecher erst nach aufgebrochener Truhe)
function H.StorageAccess(src, id)
    local a = H.DoorAccess(src, id)
    if a then return a end
    if H.GrantOf(id, src) == 'burglar_stash' then return 'burglar' end
    return nil
end

--- Wohnt der Charakter dort (fuer andere Module: Herd, Badezuber, Schlafen)?
function H.LivesThere(src, id)
    local role = H.Role(src, id)
    return role == 'owner' or role == 'tenant' or role == 'lessee'
end

---------------------------------------------------------------------------
-- Tueren (GlobalState nur bei Aenderung)
---------------------------------------------------------------------------
function H.PublishDoors()
    local t = {}
    for id, r in pairs(H.Rows) do
        if C.Properties[id].doors and #C.Properties[id].doors > 0 then t[id] = r.locked end
    end
    GlobalState.rm_house_doors = t
end

--- Einzelnen Tuerzustand veroeffentlichen (nach direkter Aenderung von row.locked)
function H.PublishDoor(id)
    local row = H.Rows[id]
    if not row or not (C.Properties[id].doors and #C.Properties[id].doors > 0) then return end
    local doors = GlobalState.rm_house_doors or {}
    if doors[id] ~= row.locked then
        doors[id] = row.locked
        GlobalState.rm_house_doors = doors
    end
end

function H.SetLocked(id, locked, reason)
    local row = H.Rows[id]
    if not row or row.locked == locked then return false end
    row.locked = locked
    MySQL.update('UPDATE rm_properties SET locked = ?, updated_at = ? WHERE id = ?', { locked and 1 or 0, now(), id })
    local doors = GlobalState.rm_house_doors or {}
    doors[id] = locked
    GlobalState.rm_house_doors = doors
    if reason then H.Relock[id] = nil end
    return true
end

--- Tuer fuer eine Weile oeffnen, danach von selbst wieder abschliessen (Durchsuchung, Einbruch)
function H.OpenFor(id, minutes)
    H.SetLocked(id, false)
    local token = {}
    H.Relock[id] = token
    SetTimeout(math.floor(minutes * 60000), function()
        if H.Relock[id] == token then
            H.Relock[id] = nil
            H.SetLocked(id, true)
        end
    end)
end

---------------------------------------------------------------------------
-- Lager
---------------------------------------------------------------------------
function H.StashName(id, gen)
    local row = H.Rows[id]
    return L.StashId(id, gen or (row and row.stash_gen or 1))
end

function H.RegisterStash(id)
    local p, row = C.Properties[id], H.Rows[id]
    if not p or not row or not p.storage then return false end
    local slots, weight = L.StorageSize(p, row.have, C.Tiers, C.Upgrades)
    local coords = { p.storage }
    local office = H.OfficeOfCity(p.city)
    if office then coords[2] = office.coords end -- Raeumungsgut spaeter am Amt abholbar (oeffnen nur durch dieses Modul)
    return RM.SafeExport('rm_core_bridge', 'RegisterStash', false, H.StashName(id), {
        label = ('Lager: %s'):format(p.label):sub(1, 48), slots = slots, maxWeight = weight,
        coords = coords, radius = math.max(C.Radius.Storage, C.Radius.Office), managed = true,
    })
end

function H.StashInv(name) return 'rm_' .. name end

--- Ist das aktuelle Lager leer? (im Zweifel: nein)
function H.StashEmpty(id)
    H.RegisterStash(id)
    local items = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, H.StashInv(H.StashName(id)))
    if type(items) ~= 'table' then return false end
    return next(items) == nil
end

--- Neues, leeres Lager (neue Generation). Das alte wird zum Raeumungsgut fuer forCid, wenn angegeben.
function H.NewStash(id, forCid, reason)
    local p, row = C.Properties[id], H.Rows[id]
    local oldName = H.StashName(id)
    if forCid and forCid ~= '' then
        local exp = now() + C.Claims.Days * 86400
        local cid = MySQL.insert.await([[INSERT INTO rm_property_claims (property, cid, stash, city, reason, status, created_at, expires_at)
            VALUES (?, ?, ?, ?, ?, 'open', ?, ?)]], { id, forCid, oldName, p.city, reason or 'eviction', now(), exp })
        if cid then
            H.Claims[cid] = { id = cid, property = id, cid = forCid, stash = oldName, city = p.city, expires_at = exp }
            H.RegisterClaim(H.Claims[cid])
            local s = H.SrcOf(forCid)
            if s then RM.Notify(s, ('Euer Hab aus "%s" liegt %d Tage zur Abholung am Grundbuchamt bereit.'):format(p.label, C.Claims.Days), 'warning', 10000) end
        end
    end
    row.stash_gen = row.stash_gen + 1
    H.RegisterStash(id)
end

function H.RegisterClaim(cl)
    local office = H.OfficeOfCity(cl.city)
    if not office then return false end
    return RM.SafeExport('rm_core_bridge', 'RegisterStash', false, cl.stash, {
        label = ('Raeumungsgut: %s'):format(H.Label(cl.property)):sub(1, 48),
        coords = office.coords, radius = C.Radius.Office, managed = true,
    })
end

function H.LoadClaims()
    H.Claims = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_property_claims WHERE status = 'open'") or {}) do
        local cl = { id = r.id, property = r.property, cid = r.cid, stash = r.stash, city = r.city, expires_at = L.Int(r.expires_at), reason = r.reason }
        H.Claims[r.id] = cl
        H.RegisterClaim(cl)
    end
end

---------------------------------------------------------------------------
-- Bewohnerwechsel
---------------------------------------------------------------------------
--- Raeumt den bisherigen Bewohner (Schloss getauscht, neues Lager, altes als Raeumungsgut wenn forced)
function H.ResidentChanged(id, oldCid, forced, reason)
    local row = H.Rows[id]
    row.key_gen = row.key_gen + 1
    row.keys_issued = 0
    H.Grants[id] = nil
    H.NewStash(id, forced and oldCid or nil, reason)
    H.Relock[id] = nil
    row.locked = true
    H.PublishDoor(id)
end

function H.RevokeDoc(serial, note, src)
    if serial and serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, serial, note, src) end
end

function H.IssueDeed(src, id)
    local p, row = C.Properties[id], H.Rows[id]
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Deed, {
        type = 'property_deed', holder_cid = row.owner_cid, holder = row.owner_name, issuer = 'Grundbuchamt', issuer_job = C.Job,
        data = { property = id, label = p.label, city = p.city, price = row.purchase_price, acquired = row.acquired_at },
    }, { label = ('Grundbuchauszug: %s'):format(p.label):sub(1, 60), description = ('Eingetragen auf %s'):format(row.owner_name) })
    if ok and serial then
        H.RevokeDoc(row.deed_serial, 'Ersetzt durch ' .. serial, src)
        row.deed_serial = serial
    end
    return ok
end

function H.IssueLease(src, id)
    local p, row = C.Properties[id], H.Rows[id]
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Lease, {
        type = 'lease', holder_cid = row.tenant_cid, holder = row.tenant_name, issuer = row.status == 'leased' and 'Grundbuchamt' or row.owner_name,
        issuer_job = row.status == 'leased' and C.Job or '',
        data = { property = id, label = p.label, city = p.city, rent = row.status == 'leased' and p.rent or row.tenant_rent, period_days = C.Rent.PeriodDays },
    }, { label = ('Pachtvertrag: %s'):format(p.label):sub(1, 60), description = ('Paechter: %s'):format(row.tenant_name) })
    if ok and serial then
        H.RevokeDoc(row.lease_serial, 'Ersetzt durch ' .. serial, src)
        row.lease_serial = serial
    end
    return ok
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local ROLE_LABEL = { owner = 'Eigentum', landlord = 'Eigentum (vermietet)', tenant = 'Untermiete', lessee = 'Stadtpacht' }
local KIND_LABEL = { house = 'Haus', cabin = 'Huette', townhouse = 'Stadthaus', room = 'Zimmer', shop = 'Ladenlokal' }
H.KindLabel = KIND_LABEL

function H.RentOf(id)
    local row = H.Rows[id]
    if row.status == 'leased' then return C.Properties[id].rent end
    return row.tenant_rent
end

function H.UpgradeView(id)
    local p, row = C.Properties[id], H.Rows[id]
    local out = {}
    for _, key in ipairs(p.upgrades or {}) do
        local u = C.Upgrades[key]
        if u then
            local ok, why = L.CanUpgrade(p, row.have, key, C.Upgrades)
            out[#out + 1] = { key = key, label = u.label, price = u.price, materials = u.materials, built = row.have[key] == true,
                possible = ok, why = not ok and why or nil, slots = u.slots, weight = u.weight }
        end
    end
    return out
end

function H.PropView(src, id, role)
    local p, row = C.Properties[id], H.Rows[id]
    local t = now()
    local slots, weight = L.StorageSize(p, row.have, C.Tiers, C.Upgrades)
    local v = {
        id = id, label = p.label, city = p.city, cityLabel = H.CityLabel(p.city), kind = KIND_LABEL[p.kind] or p.kind, role = role, roleLabel = ROLE_LABEL[role],
        status = row.status, price = p.price, rent = p.rent, locked = row.locked, slots = slots, weight = weight,
        keys = row.keys_issued, maxKeys = C.Keys.MaxIssued, upgrades = H.UpgradeView(id),
        stove = L.HasFeature(row.have, C.Upgrades, 'stove'), tub = L.HasFeature(row.have, C.Upgrades, 'tub'),
        purchasePrice = row.purchase_price, sellBack = L.Percent(row.purchase_price, C.Sale.SellBackPercent),
    }
    if row.tenant_cid ~= '' then
        local rent = H.RentOf(id)
        v.tenancy = {
            rent = rent, paidUntil = row.rent_paid_until, state = L.RentState(row.rent_paid_until, t, C.Rent.GraceDays),
            room = row.tenant_ends_at > 0 and 0 or L.PrepayRoom(row.rent_paid_until, t, C.Rent.PeriodDays, C.Rent.MaxPrepayPeriods),
            endsAt = row.tenant_ends_at > 0 and row.tenant_ends_at or nil, tenant = (role == 'landlord') and row.tenant_name or nil,
            landlord = (role == 'tenant') and row.owner_name or nil, graceDays = C.Rent.GraceDays, periodDays = C.Rent.PeriodDays,
        }
    end
    if role == 'owner' or role == 'landlord' then
        local bp = RM.IsStarted('rm_government') and tonumber(RM.SafeExport('rm_government', 'GetTaxRateBp', nil, p.city, C.Tax.Kind)) or nil
        v.tax = { enabled = C.Tax.Enabled, weekly = bp and L.Bp(row.purchase_price, bp) or nil, nextAt = row.tax_next_at }
    end
    return v
end

function H.MyClaims(cid)
    local out = {}
    for _, cl in pairs(H.Claims) do
        if cl.cid == cid then
            out[#out + 1] = { id = cl.id, property = H.Label(cl.property), city = cl.city, cityLabel = H.CityLabel(cl.city), expiresAt = cl.expires_at }
        end
    end
    table.sort(out, function(a, b) return a.expiresAt < b.expiresAt end)
    return out
end

--- Gesamtansicht fuer die NUI. Ort (Amt/Eingang) bestimmt der Server.
function H.View(src)
    local cid = H.Cid(src)
    local office = H.OfficeAt(src)
    local here = H.EntranceAt(src)
    local mine = {}
    for id, row in pairs(H.Rows) do
        local role = L.RoleOf(row, cid)
        if role then mine[#mine + 1] = H.PropView(src, id, role) end
    end
    table.sort(mine, function(a, b) return a.label < b.label end)
    local v = {
        mine = mine, claims = H.MyClaims(cid), periodDays = C.Rent.PeriodDays, maxPrepay = C.Rent.MaxPrepayPeriods,
        at = { office = office and office.id or nil, officeLabel = office and office.label or nil, property = here,
            propertyLabel = here and H.Label(here) or nil, keyFee = C.Keys.Fee, lockFee = C.Keys.LockFee },
    }
    if here then
        local row = H.Rows[here]
        v.at.access = H.DoorAccess(src, here) ~= nil
        v.at.role = H.Role(src, here)
        v.at.locked = row.locked
        v.at.inhabited = L.Resident(row) ~= nil
        v.at.law = H.Has(src, C.Caps.LawSearch, { level = C.Search.MinLevel })
        v.at.burglary = C.Burglary.Enabled
    end
    if office then v.office = H.OfficeView(src, office) end
    return v
end

---------------------------------------------------------------------------
-- Tuer, Klopfen, Lager (am Haus)
---------------------------------------------------------------------------
H.Callback('door', function(src)
    local id = H.EntranceAt(src)
    if not id then return false, 'not_at_door' end
    local row = H.Rows[id]
    if not H.DoorAccess(src, id) then return false, 'no_key' end
    if not RM.Cooldown(src, 'house_door', 1500) then return false, 'cooldown' end
    H.SetLocked(id, not row.locked, 'manual')
    return true, { locked = row.locked, label = H.Label(id) }
end, { rate = 6, window = 6000 })

H.Callback('knock', function(src)
    local id = H.EntranceAt(src)
    if not id then return false, 'not_at_door' end
    if not RM.Cooldown(src, 'house_knock', 15000) then return false, 'cooldown' end
    local resident = L.Resident(H.Rows[id])
    local s = resident and H.SrcOf(resident)
    local entrance = C.Properties[id].entrance
    if s and s ~= src then
        local pos = RM.GetCoords(s)
        if pos and #(pos - entrance) <= 60.0 then RM.Notify(s, ('Es klopft an der Tuer: %s'):format(H.Label(id)), 'info', 7000) end
    end
    return true
end, { rate = 3, window = 10000 })

H.Callback('storage', function(src)
    local id = H.StorageAt(src)
    if not id then return false, 'not_at_storage' end
    local access = H.StorageAccess(src, id)
    if not access then return false, 'no_access', { canBreak = H.GrantOf(id, src) == 'burglar' } end
    H.RegisterStash(id)
    local ok, why = RM.SafeExport('rm_core_bridge', 'OpenStash', false, src, H.StashName(id), { managed = true })
    if not ok then return false, why or 'open_failed' end
    if access == 'law' or access == 'burglar' then
        H.Audit(src, 'storage_open_' .. access, { property = id }, 2)
        H.Log(id, 'storage_' .. access, H.Cid(src), L.Resident(H.Rows[id]), 0, '')
    end
    return true
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Verwaltung: Schluessel, Schloss, Ausbau
---------------------------------------------------------------------------
local function residentAt(src, id, allowOffice)
    local row = H.Rows[id]
    if not row then return false, 'unknown_property' end
    local role = H.Role(src, id)
    if role ~= 'owner' and role ~= 'tenant' and role ~= 'lessee' then return false, 'not_resident' end
    local here = H.EntranceAt(src) == id
    local office = allowOffice and H.OfficeAt(src)
    if not here and not (office and office.city == C.Properties[id].city) then return false, allowOffice and 'not_at_house_or_office' or 'not_at_house' end
    return true, role
end

H.Callback('issueKey', function(src, id)
    id = RM.V.Key(id, 48)
    local ok, why = residentAt(src, id, true)
    if not ok then return false, why end
    if not RM.Cooldown(src, 'house_key', 5000) then return false, 'cooldown' end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if row.keys_issued >= C.Keys.MaxIssued then return false, 'key_limit' end
        if not RM.Bridge.CanCarryItem(src, C.Items.Key, 1) then return false, 'cannot_carry' end
        local okP, via = H.Pay(src, C.Keys.Fee, 'house_key')
        if not okP then return false, via or 'insufficient_funds' end
        local p = C.Properties[id]
        local okA, whyA = RM.Bridge.AddItem(src, C.Items.Key, 1, {
            property = id, gen = row.key_gen, label = ('Schluessel: %s'):format(p.label):sub(1, 48),
            description = ('Hausschluessel fuer %s (%s).'):format(p.label, H.CityLabel(p.city)),
        }, nil, 'house_key')
        if not okA then
            H.Refund(src, C.Keys.Fee, via, 'house_key_refund')
            return false, whyA or 'add_failed'
        end
        H.Treasury(p.city, C.Keys.Fee, 'key_fee')
        row.keys_issued = row.keys_issued + 1
        H.Save(id)
        H.Log(id, 'key_issued', H.Cid(src), '', C.Keys.Fee, ('gen %d'):format(row.key_gen))
        H.Audit(src, 'key_issued', { property = id, gen = row.key_gen, n = row.keys_issued })
        return true, H.View(src)
    end)
end)

H.Callback('changeLocks', function(src, id)
    id = RM.V.Key(id, 48)
    local ok, why = residentAt(src, id, false)
    if not ok then return false, why end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        local okP, via = H.Pay(src, C.Keys.LockFee, 'house_locks')
        if not okP then return false, via or 'insufficient_funds' end
        H.Treasury(C.Properties[id].city, C.Keys.LockFee, 'lock_fee')
        row.key_gen = row.key_gen + 1
        row.keys_issued = 0
        H.Save(id)
        H.Log(id, 'locks_changed', H.Cid(src), '', C.Keys.LockFee, ('gen %d'):format(row.key_gen))
        H.Audit(src, 'locks_changed', { property = id, gen = row.key_gen }, 1)
        return true, H.View(src)
    end)
end)

H.Callback('upgrade', function(src, id, key)
    id, key = RM.V.Key(id, 48), RM.V.Key(key, 24)
    if not id or not key then return false, 'invalid_input' end
    local ok, why = residentAt(src, id, false)
    if not ok then return false, why end
    if why ~= 'owner' then return false, 'owner_only' end
    local p = C.Properties[id]
    local u = C.Upgrades[key]
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if H.Role(src, id) ~= 'owner' then return false, 'owner_only' end
        local okU, whyU = L.CanUpgrade(p, row.have, key, C.Upgrades)
        if not okU then return false, whyU end
        for _, m in ipairs(u.materials or {}) do
            if H.Count(src, m.item) < m.count then return false, 'missing_materials' end
        end
        local okP, via = H.Pay(src, u.price, 'house_upgrade')
        if not okP then return false, via or 'insufficient_funds' end
        local taken = {}
        for _, m in ipairs(u.materials or {}) do
            local okR = RM.Bridge.RemoveItem(src, m.item, m.count, nil, nil, 'house_upgrade')
            if not okR then
                for _, t in ipairs(taken) do RM.Bridge.AddItem(src, t.item, t.count, nil, nil, 'house_upgrade_rollback') end
                H.Refund(src, u.price, via, 'house_upgrade_refund')
                return false, 'missing_materials'
            end
            taken[#taken + 1] = m
        end
        H.Treasury(p.city, u.price, 'upgrade')
        row.upgradeList[#row.upgradeList + 1] = key
        row.have[key] = true
        H.Save(id)
        if u.slots or u.weight then
            local slots, weight = L.StorageSize(p, row.have, C.Tiers, C.Upgrades)
            H.RegisterStash(id)
            RM.SafeExport('rm_core_bridge', 'ResizeStash', false, H.StashName(id), slots, weight)
        end
        H.Log(id, 'upgrade', H.Cid(src), '', u.price, key)
        H.Audit(src, 'upgrade', { property = id, upgrade = key, price = u.price })
        return true, H.View(src)
    end)
end)

H.Callback('view', function(src) return true, H.View(src) end, { rate = 8, window = 10000 })

--- Personen in der Naehe (Kaeufer, Mieter, Kunde) - nur am Amt oder am eigenen Haus
H.Callback('nearby', function(src)
    if not H.OfficeAt(src) and not H.EntranceAt(src) then return false, 'not_at_office' end
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(RM.GetCoords(src), 4.0, src)) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = H.Name(id) } end
    end
    return true, out
end, { rate = 4, window = 10000 })

--- Eigene Immobilien fuer Karten-Blips (nur id/label/Eingang)
H.Callback('mine', function(src)
    local cid, out = H.Cid(src), {}
    for id, row in pairs(H.Rows) do
        if L.RoleOf(row, cid) then out[#out + 1] = { id = id, label = C.Properties[id].label, coords = C.Properties[id].entrance } end
    end
    return true, out
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_housing: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_housing.sql' }) then
        RM.Log('ERROR', 'rm_housing: Migration fehlgeschlagen.')
        return
    end
    H.Load()
    for id in pairs(H.Rows) do H.RegisterStash(id) end
    H.LoadClaims()
    H.PublishDoors()
    H.Ready = true
    GlobalState.rm_housing_ready = true
    RM.Log('INFO', 'rm_housing bereit: %d Immobilien, %d offene Raeumungsgueter.', RM.TableSize(H.Rows), RM.TableSize(H.Claims))
end)

-- Lager nach ox-Neustart: die Bridge meldet sie selbst neu an. Nach Bridge-Neustart hier erneut anmelden.
AddEventHandler('onResourceStart', function(res)
    if res ~= 'rm_core_bridge' or not H.Ready then return end
    SetTimeout(3000, function()
        for id in pairs(H.Rows) do H.RegisterStash(id) end
        for _, cl in pairs(H.Claims) do H.RegisterClaim(cl) end
    end)
end)

AddEventHandler('playerDropped', function()
    local src = source
    H.Busy[src] = nil
    for _, g in pairs(H.Grants) do g[src] = nil end
end)
