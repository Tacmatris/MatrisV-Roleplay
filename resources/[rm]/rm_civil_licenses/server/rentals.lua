--[[
    rm_civil_licenses :: server/rentals.lua
    Geraeteverleih: Angelrute, Spitzhacke, Axt, Kamera (Items mit Mietschein-Metadaten) und Handkarren (Fahrzeug).

    Schutz gegen den "Rental-Exploit":
      * Kaution >= Warenwert und wird treuhaenderisch gehalten (Zeile in rm_civil_rentals).
      * Rueckgabe nur mit DEM gemieteten Stueck (Metadaten rm_rental = Mietnummer), Statuswechsel per bedingtem UPDATE
        (active -> returning -> returned): doppelte Rueckgaben scheitern.
      * Weitergeben, Ablegen, Einlagern des Leihguts blockiert ein ox_inventory-Hook (swapItems).
      * Nach ForfeitAfterHours verfaellt die Kaution an die Stadtkasse und das Leihgut wird eingezogen (auch beim naechsten Login).
      * Handkarren: Server prueft Netz-ID, Modell und Spawnpunkt; Rueckgabe nur, wenn genau dieser Karren am Meldeamt steht.
]]

local V, C, L = Civil, Config, CivilLogic
local R = C.Rentals

local pendingCarts = {}   -- [rentalId] = { src, token, expires, desk }
local reminded = {}       -- [rentalId] = 'soon' | 'late'

local function rentalCfg(kind) return type(kind) == 'string' and R.Items[kind] or nil end

local function rowOut(r)
    local cfg = R.Items[r.kind] or {}
    local now = os.time()
    local due = L.Int(r.due_at)
    local fee = L.LateFee(cfg.deposit and cfg or { deposit = 0, lateFee = 0 }, due, now, R.GraceMinutes)
    return { id = L.Int(r.id), kind = r.kind, label = cfg.label or r.kind, deposit = L.Int(r.deposit), rent = L.Int(r.rent), hours = L.Int(r.hours),
        due = due, status = r.status, lateFee = fee, desk = r.desk, vehicle = cfg.vehicle ~= nil }
end

local function activeRows(cid)
    return MySQL.query.await("SELECT * FROM rm_civil_rentals WHERE cid = ? AND status IN ('pending','active','returning') ORDER BY id", { cid }) or {}
end

local function meta(id, cfg, dueAt)
    return {
        rm_rental = id, label = ('Leih-%s'):format(cfg.label),
        description = ('Mietschein Nr. %d. Rueckgabe bis %s an einem Meldeamt. Nicht uebertragbar.'):format(id, os.date('%d.%m. %H:%M', dueAt)),
    }
end

V.OverviewParts.rentals = function(src, cid, deskId, desk)
    local items = {}
    for kind, cfg in pairs(R.Items) do
        if not cfg.vehicle or desk.cartSpawn then
            items[#items + 1] = { kind = kind, label = cfg.label, deposit = cfg.deposit, hourly = cfg.hourly, lateFee = cfg.lateFee, maxHours = cfg.maxHours,
                vehicle = cfg.vehicle ~= nil }
        end
    end
    table.sort(items, function(a, b) return a.label < b.label end)
    local mine = {}
    for _, r in ipairs(activeRows(cid)) do mine[#mine + 1] = rowOut(r) end
    return { items = items, mine = mine, max = R.MaxActive, grace = R.GraceMinutes, forfeitHours = R.ForfeitAfterHours }
end

---------------------------------------------------------------------------
-- Mieten
---------------------------------------------------------------------------
local function cancelPending(id, why)
    local p = pendingCarts[id]
    pendingCarts[id] = nil
    local row = MySQL.single.await("SELECT * FROM rm_civil_rentals WHERE id = ? AND status = 'pending'", { id })
    if not row then return end
    local affected = MySQL.update.await("UPDATE rm_civil_rentals SET status = 'cancelled', closed_at = ? WHERE id = ? AND status = 'pending'", { os.time(), id })
    if (affected or 0) == 1 then
        V.Refund(row.cid, L.Int(row.deposit) + L.Int(row.rent), 'Miete storniert')
        if p and GetPlayerName(p.src) then RM.Notify(p.src, ('Handkarren nicht bereitgestellt (%s) - Betrag erstattet.'):format(tostring(why)), 'warning') end
    end
end

V.Callback('rent', function(src, kind, hours)
    local deskId, desk, why = V.RequireDesk(src)
    if not deskId then return false, why end
    local cfg = rentalCfg(kind)
    if not cfg then return false, 'invalid_input' end
    if cfg.vehicle and not desk.cartSpawn then return false, 'no_cart_here' end
    local rent, deposit, total = L.RentalCost(cfg, hours)
    if not rent then return false, deposit end
    hours = math.tointeger(hours)
    local cid = V.Cid(src)
    if not RM.Cooldown(src, 'civil_rent', 3000) then return false, 'rate_limited' end
    return RM.WithLock('civil:rent:' .. cid, function()
        local rows = activeRows(cid)
        if #rows >= R.MaxActive then return false, 'rental_limit' end
        for _, r in ipairs(rows) do if r.kind == kind then return false, 'already_rented' end end
        if cfg.item and not RM.Bridge.CanCarryItem(src, cfg.item, 1) then return false, 'cannot_carry' end
        local okPay, via = V.Pay(src, total, ('Miete %s'):format(cfg.label))
        if not okPay then return false, via or 'insufficient_funds' end
        local now = os.time()
        local due = now + hours * 3600
        local id = MySQL.insert.await([[INSERT INTO rm_civil_rentals (cid, kind, item, desk, city, deposit, rent, hours, due_at, status, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?)]], { cid, kind, cfg.item or cfg.vehicle, deskId, desk.city, deposit, rent, hours, due, now })
        if not id then
            V.Refund(cid, total, 'Miete storniert', via)
            return false, 'db_error'
        end
        if cfg.vehicle then
            local token = RM.UUID()
            pendingCarts[id] = { src = src, token = token, expires = now + 60, desk = deskId }
            TriggerClientEvent('rm_civil_licenses:spawnCart', src, { id = id, token = token, model = cfg.vehicle, spawn = desk.cartSpawn })
            V.Audit(src, 'rental_cart_pending', { id = id, kind = kind })
            return true, V.Overview(src, deskId)
        end
        local okGive, whyGive = V.GiveItem(src, cfg.item, 1, meta(id, cfg, due), 'civil_rental')
        if not okGive then
            MySQL.update.await("UPDATE rm_civil_rentals SET status = 'cancelled', closed_at = ? WHERE id = ?", { now, id })
            V.Refund(cid, total, 'Miete storniert', via)
            return false, whyGive
        end
        MySQL.update.await("UPDATE rm_civil_rentals SET status = 'active' WHERE id = ? AND status = 'pending'", { id })
        V.TreasuryPut(desk.city, rent, 'rental:' .. kind, src)
        V.Audit(src, 'rental_start', { id = id, kind = kind, hours = hours, deposit = deposit, rent = rent })
        RM.Notify(src, ('%s gemietet bis %s. Kaution %s.'):format(cfg.label, os.date('%H:%M', due), V.Money(deposit)), 'success')
        return true, V.Overview(src, deskId)
    end)
end, { rate = 3, window = 10000 })

--- Client meldet den gespawnten Karren. Server prueft Token, Modell und Standort.
V.Callback('cartSpawned', function(src, id, token, netId)
    id = math.tointeger(id)
    local p = id and pendingCarts[id]
    if not p or p.src ~= src or p.token ~= token then return false, 'invalid_token' end
    if os.time() > p.expires then cancelPending(id, 'timeout') return false, 'timeout' end
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    local ent = netId and NetworkGetEntityFromNetworkId(netId) or 0
    local desk = C.Desks[p.desk]
    local row = MySQL.single.await("SELECT kind, rent, city FROM rm_civil_rentals WHERE id = ? AND status = 'pending'", { id })
    local cfg = row and R.Items[row.kind]
    if not cfg or ent == 0 or not DoesEntityExist(ent) or GetEntityModel(ent) ~= joaat(cfg.vehicle)
        or #(GetEntityCoords(ent) - vector3(desk.cartSpawn.x, desk.cartSpawn.y, desk.cartSpawn.z)) > 12.0 then
        if ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
        cancelPending(id, 'invalid_cart')
        V.Audit(src, 'rental_cart_rejected', { id = id, netId = netId }, 2)
        return false, 'invalid_cart'
    end
    pendingCarts[id] = nil
    local affected = MySQL.update.await("UPDATE rm_civil_rentals SET status = 'active', net_id = ? WHERE id = ? AND status = 'pending'", { netId, id })
    if (affected or 0) ~= 1 then DeleteEntity(ent) return false, 'not_pending' end
    Entity(ent).state:set('rm_rental', id, true)
    V.TreasuryPut(row.city, L.Int(row.rent), 'rental:' .. row.kind, src)
    V.Audit(src, 'rental_start', { id = id, kind = row.kind, netId = netId })
    RM.Notify(src, 'Handkarren bereitgestellt. Rueckgabe am Meldeamt.', 'success')
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Rueckgabe
---------------------------------------------------------------------------
local function cartEntity(netId)
    netId = L.Int(netId)
    if netId <= 0 then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then return ent end
    return nil
end

V.Callback('rentalReturn', function(src, idArg)
    local deskId, desk, why = V.RequireDesk(src)
    if not deskId then return false, why end
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('civil:rental:' .. id, function()
        local row = MySQL.single.await("SELECT * FROM rm_civil_rentals WHERE id = ? AND cid = ? AND status = 'active'", { id, cid })
        if not row then return false, 'not_active' end
        local cfg = R.Items[row.kind]
        if not cfg then return false, 'invalid_input' end
        local affected = MySQL.update.await("UPDATE rm_civil_rentals SET status = 'returning' WHERE id = ? AND status = 'active'", { id })
        if (affected or 0) ~= 1 then return false, 'not_active' end
        local function revert() MySQL.update.await("UPDATE rm_civil_rentals SET status = 'active' WHERE id = ? AND status = 'returning'", { id }) end
        if cfg.vehicle then
            local ent = cartEntity(row.net_id)
            local anchor = desk.cartSpawn and vector3(desk.cartSpawn.x, desk.cartSpawn.y, desk.cartSpawn.z) or desk.coords
            if not ent and L.Int(row.created_at) < (V.StartedAt or 0) then
                -- Karren ist durch einen Serverneustart verschwunden: Rueckgabe ohne Karren zulassen
                V.Audit(src, 'rental_cart_lost_restart', { id = id })
            elseif not ent or GetEntityModel(ent) ~= joaat(cfg.vehicle) or #(GetEntityCoords(ent) - anchor) > (cfg.returnRadius or 15.0) then
                revert()
                return false, 'cart_not_here'
            else
                DeleteEntity(ent)
            end
        else
            local slot = V.FindSlot(src, cfg.item, { rm_rental = id })
            if not slot then revert() return false, 'rental_item_missing' end
            local okRm = RM.Bridge.RemoveItem(src, cfg.item, 1, nil, slot.slot, 'civil_rental_return')
            if not okRm then revert() return false, 'remove_failed' end
        end
        local now = os.time()
        local fee = L.LateFee(cfg, L.Int(row.due_at), now, R.GraceMinutes)
        local deposit = L.Int(row.deposit)
        local refund = deposit - fee
        MySQL.update.await("UPDATE rm_civil_rentals SET status = 'returned', late_fee = ?, refunded = ?, item_removed = 1, closed_at = ? WHERE id = ?",
            { fee, refund, now, id })
        reminded[id] = nil
        if refund > 0 and not V.Refund(cid, refund, ('Kaution %s'):format(cfg.label)) then
            RM.Log('ERROR', 'Kaution %d fuer %s konnte nicht erstattet werden.', refund, cid)
        end
        if fee > 0 then V.TreasuryPut(row.city, fee, 'rental_late:' .. row.kind, src) end
        V.Audit(src, 'rental_return', { id = id, kind = row.kind, fee = fee, refund = refund })
        RM.Notify(src, fee > 0 and ('%s zurueck. Verspaetung: %s, erstattet: %s.'):format(cfg.label, V.Money(fee), V.Money(refund))
            or ('%s zurueck. Kaution %s erstattet.'):format(cfg.label, V.Money(refund)), fee > 0 and 'warning' or 'success')
        return true, V.Overview(src, deskId)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Verfall, Erinnerungen, Einzug beim Login
---------------------------------------------------------------------------
local function removeRentalItem(src, row)
    local cfg = R.Items[row.kind]
    if not cfg then return true end
    if cfg.vehicle then
        local ent = cartEntity(row.net_id)
        if ent then DeleteEntity(ent) end
        return true
    end
    if not src then return false end
    local removed = false
    for _ = 1, 3 do
        local slot = V.FindSlot(src, cfg.item, { rm_rental = L.Int(row.id) })
        if not slot then break end
        if RM.Bridge.RemoveItem(src, cfg.item, 1, nil, slot.slot, 'civil_rental_forfeit') then removed = true else break end
    end
    -- Nicht gefunden = nicht mehr im Inventar (verbraucht/entfernt): gilt als erledigt
    return removed or not V.FindSlot(src, cfg.item, { rm_rental = L.Int(row.id) })
end

local function forfeit(row)
    local id = L.Int(row.id)
    local affected = MySQL.update.await("UPDATE rm_civil_rentals SET status = 'forfeited', late_fee = deposit, closed_at = ? WHERE id = ? AND status = 'active'",
        { os.time(), id })
    if (affected or 0) ~= 1 then return end
    V.TreasuryPut(row.city, L.Int(row.deposit), 'rental_forfeit:' .. row.kind, nil)
    local src = V.SrcOf(row.cid)
    if removeRentalItem(src, row) then MySQL.update('UPDATE rm_civil_rentals SET item_removed = 1 WHERE id = ?', { id }) end
    reminded[id] = nil
    V.Audit(src, 'rental_forfeit', { id = id, cid = row.cid, kind = row.kind, deposit = row.deposit }, 1)
    if src then RM.Notify(src, ('Leihfrist weit ueberzogen: Kaution fuer %s verfallen, das Leihgut wurde eingezogen.'):format((R.Items[row.kind] or {}).label or row.kind), 'error') end
end

V.On('tick', function(now)
    for id, p in pairs(pendingCarts) do
        if now > p.expires then CreateThread(function() cancelPending(id, 'timeout') end) end
    end
    if not V.Due('rental_scan', 300, now) then return end
    local rows = MySQL.query.await("SELECT * FROM rm_civil_rentals WHERE status = 'active' AND due_at < ?", { now + 600 }) or {}
    for _, r in ipairs(rows) do
        local id, due = L.Int(r.id), L.Int(r.due_at)
        if L.RentalForfeited(due, now, R.ForfeitAfterHours) then
            forfeit(r)
        else
            local src = V.SrcOf(r.cid)
            local label = (R.Items[r.kind] or {}).label or r.kind
            if src and due > now and reminded[id] == nil then
                reminded[id] = 'soon'
                RM.Notify(src, ('Leihfrist fuer %s endet um %s.'):format(label, os.date('%H:%M', due)), 'info')
            elseif src and now > due + R.GraceMinutes * 60 and reminded[id] ~= 'late' then
                reminded[id] = 'late'
                RM.Notify(src, ('%s ist ueberfaellig: je angefangene Stunde %s Gebuehr.'):format(label, V.Money((R.Items[r.kind] or {}).lateFee or 0)), 'warning')
            end
        end
    end
end)

-- Verfallenes Leihgut beim Login einziehen
V.On('loaded', function(src, pub)
    local cid = pub.cid or V.Cid(src)
    if not cid then return end
    SetTimeout(5000, function()
        local rows = MySQL.query.await("SELECT * FROM rm_civil_rentals WHERE cid = ? AND status = 'forfeited' AND item_removed = 0", { cid }) or {}
        for _, r in ipairs(rows) do
            if removeRentalItem(src, r) then MySQL.update('UPDATE rm_civil_rentals SET item_removed = 1 WHERE id = ?', { L.Int(r.id) }) end
        end
    end)
end)

---------------------------------------------------------------------------
-- ox_inventory-Hook: gebundene Items (Leihgut, versiegelte Botensendungen) bleiben beim Traeger
---------------------------------------------------------------------------
local function boundMeta(slot)
    return type(slot) == 'table' and type(slot.metadata) == 'table' and (slot.metadata.rm_rental ~= nil or slot.metadata.rm_errand ~= nil)
end

local function registerHooks()
    if GetResourceState('ox_inventory') ~= 'started' then return end
    local filter = {}
    for _, cfg in pairs(R.Items) do if cfg.item then filter[cfg.item] = true end end
    filter[C.Errands.Item] = true
    local ok, err = pcall(function()
        exports.ox_inventory:registerHook('swapItems', function(payload)
            if payload.fromInventory == payload.toInventory then return end
            if boundMeta(payload.fromSlot) or boundMeta(payload.toSlot) then
                RM.Notify(payload.source, 'Leihgut und versiegelte Sendungen sind nicht uebertragbar.', 'error')
                V.Audit(payload.source, 'bound_item_transfer_blocked', { from = tostring(payload.fromInventory), to = tostring(payload.toInventory) }, 1)
                return false
            end
        end, { itemFilter = filter })
    end)
    if not ok then RM.Log('ERROR', 'ox_inventory-Hook (Leihgut) fehlgeschlagen: %s', tostring(err)) end
end

V.On('ready', registerHooks)

-- Wiederanlauf nach Absturz: halbe Rueckgaben zuruecksetzen, nie bereitgestellte Karren erstatten
V.On('ready', function()
    MySQL.update.await("UPDATE rm_civil_rentals SET status = 'active' WHERE status = 'returning'")
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_civil_rentals WHERE status = 'pending'") or {}) do
        cancelPending(L.Int(r.id), 'restart')
    end
end)
AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and V.Ready then SetTimeout(1000, registerHooks) end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
exports('IsBoundItem', function(metadata)
    return type(metadata) == 'table' and (metadata.rm_rental ~= nil or metadata.rm_errand ~= nil)
end)

exports('GetActiveRentals', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return {} end
    local out = {}
    for _, r in ipairs(activeRows(cid)) do out[#out + 1] = rowOut(r) end
    return out
end)
