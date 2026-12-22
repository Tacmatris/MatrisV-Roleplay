--[[
    rm_church_legacy :: server/rites.lua
    Trauung (church.marry, beide anwesend und einverstanden, Urkunden fuer beide), Scheidung (beidseitig oder einseitig mit
    doppelter Gebuehr), Beerdigung (church.funeral am Grab, Sarg wird verbraucht, je Charakter ein Grab), Blumen am Grab,
    Grabsteine als GlobalState (nur bei Aenderung).
]]

local G = Legacy
local C = Config
local L = LegacyLogic

local PlotById, CemeteryById = {}, {}
for _, cem in ipairs(C.Cemeteries) do
    CemeteryById[cem.id] = cem
    for _, p in ipairs(cem.plots) do PlotById[p.id] = { plot = p, cemetery = cem } end
end

---------------------------------------------------------------------------
-- Trauung, Scheidung
---------------------------------------------------------------------------
local function partnerInfo(src, cid)
    return { cid = cid, married = G.ActiveMarriage(cid) ~= nil, deceased = G.IsDeceased(cid), license = RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) }
end

G.Callback('mMarry', function(src, id, refA, refB)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local ok, why = G.Has(src, C.Marriage.Cap)
    if not ok then return false, why or 'no_capability' end
    local aSrc, aCid, aName = G.Nearby(src, refA)
    local bSrc, bCid, bName = G.Nearby(src, refB)
    if not aSrc or not bSrc then return false, 'partner_not_present' end
    local key = aCid < bCid and (aCid .. ':' .. bCid) or (bCid .. ':' .. aCid)
    return RM.WithLock('legacy:marry:' .. key, function()
        local okM, whyM = L.CanMarry(partnerInfo(aSrc, aCid), partnerInfo(bSrc, bCid))
        if not okM then return false, whyM end
        if not G.Ask(aSrc, 'Trauung', ('Wollt Ihr %s zum Ehepartner nehmen?'):format(bName)) then return false, 'declined' end
        if not G.Ask(bSrc, 'Trauung', ('Wollt Ihr %s zum Ehepartner nehmen?'):format(aName)) then return false, 'declined' end
        if not G.Charge(aSrc, C.Marriage.Fee, 'marriage_fee') then return false, 'partner_no_money' end
        local okU, whyU = G.Use(src, C.Marriage.Cap)
        if not okU then
            G.PayOffline(aCid, C.Marriage.Fee, 'marriage_fee_refund')
            return false, whyU or 'no_capability'
        end
        local now = G.Now()
        local mid = MySQL.insert.await([[INSERT INTO rm_legacy_marriages (a_cid, a_name, b_cid, b_name, status, married_at, officiant, desk)
            VALUES (?, ?, ?, ?, 'married', ?, ?, ?)]], { aCid, aName:sub(1, 64), bCid, bName:sub(1, 64), now, G.Name(src):sub(1, 64), d.id })
        if not mid then
            G.PayOffline(aCid, C.Marriage.Fee, 'marriage_fee_refund')
            return false, 'db_error'
        end
        G.ChurchIncome(d.city, C.Marriage.Fee, 'marriage_fee')
        local serials = {}
        for i, who in ipairs({ { aSrc, aCid, aName, bName }, { bSrc, bCid, bName, aName } }) do
            local okDoc, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, who[1], C.Marriage.CertificateItem, {
                type = 'marriage', holder_cid = who[2], holder = who[3], issuer_cid = G.Cid(src), issuer = G.Name(src), issuer_job = C.Job,
                data = { marriage = mid, partner = who[4], desk = d.id },
            }, { label = ('Heiratsurkunde: %s & %s'):format(who[3], who[4]), description = ('Getraut am %s in %s von %s.'):format(os.date('%d.%m.%Y', now), d.label, G.Name(src)) })
            serials[i] = okDoc and serial or ''
        end
        MySQL.update.await('UPDATE rm_legacy_marriages SET serial_a = ?, serial_b = ? WHERE id = ?', { serials[1], serials[2], mid })
        G.Gazette(d.city, ('Vermaehlung: %s und %s'):format(aName, bName), ('%s und %s haben sich in %s das Jawort gegeben.'):format(aName, bName, d.label))
        G.Archive(d.city, ('Trauung: %s und %s'):format(aName, bName), ('Getraut am %s in %s durch %s.'):format(os.date('%d.%m.%Y', now), d.label, G.Name(src)), 'marriage:' .. mid)
        G.Audit(src, 'marry', { id = mid, a = aCid, b = bCid }, 1)
        RM.Notify(aSrc, 'Ihr seid nun verheiratet. Herzlichen Glueckwunsch!', 'success')
        RM.Notify(bSrc, 'Ihr seid nun verheiratet. Herzlichen Glueckwunsch!', 'success')
        return G.OkView(src, d, ('%s und %s sind getraut.'):format(aName, bName))
    end)
end, { rate = 3, window = 20000 })

G.Callback('mDivorce', function(src, id, refA, refB)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local allowed, cap = false, nil
    for _, c in ipairs(C.Marriage.DivorceCaps) do if not allowed and G.Has(src, c) then allowed, cap = true, c end end
    if not allowed then return false, 'no_capability' end
    local aSrc, aCid, aName = G.Nearby(src, refA)
    if not aSrc then return false, 'partner_not_present' end
    local m = G.ActiveMarriage(aCid)
    if not m then return false, 'not_married' end
    local otherCid = m.a_cid == aCid and m.b_cid or m.a_cid
    local otherName = m.a_cid == aCid and m.b_name or m.a_name
    local bSrc = nil
    if refB then
        bSrc = G.Nearby(src, refB)
        if not bSrc then return false, 'partner_not_present' end
        if G.Cid(bSrc) ~= otherCid then return false, 'wrong_partner' end
    end
    local unilateral = bSrc == nil
    if unilateral and not C.Marriage.UnilateralDivorce then return false, 'partner_not_present' end
    return RM.WithLock('legacy:divorce:' .. m.id, function()
        if not G.Ask(aSrc, 'Scheidung', ('Die Ehe mit %s scheiden lassen?'):format(otherName)) then return false, 'declined' end
        if bSrc and not G.Ask(bSrc, 'Scheidung', ('Der Scheidung von %s zustimmen?'):format(aName)) then return false, 'declined' end
        local fee = L.DivorceFee(unilateral, C.Marriage)
        if not G.Charge(aSrc, fee, 'divorce_fee') then return false, 'partner_no_money' end
        local okU, whyU = G.Use(src, cap)
        if not okU then
            G.PayOffline(aCid, fee, 'divorce_fee_refund')
            return false, whyU or 'no_capability'
        end
        local n = MySQL.update.await("UPDATE rm_legacy_marriages SET status = 'divorced', ended_at = ? WHERE id = ? AND status = 'married'", { G.Now(), m.id })
        if (n or 0) ~= 1 then
            G.PayOffline(aCid, fee, 'divorce_fee_refund')
            return false, 'not_married'
        end
        G.ChurchIncome(d.city, fee, 'divorce_fee', cap == 'church.marry' and C.Job or C.Testament.NotaryJob)
        for _, s in ipairs({ m.serial_a, m.serial_b }) do
            if s and s ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, s, 'Ehe geschieden', src) end
        end
        G.Archive(d.city, ('Scheidung: %s und %s'):format(m.a_name, m.b_name), ('Geschieden am %s (%s).'):format(os.date('%d.%m.%Y', G.Now()), unilateral and 'einseitig' or 'einvernehmlich'), 'divorce:' .. m.id)
        local other = G.SrcOf(otherCid)
        if other then RM.Notify(other, ('Eure Ehe mit %s wurde geschieden.'):format(aName), 'info', 10000) end
        G.Audit(src, 'divorce', { id = m.id, unilateral = unilateral, fee = fee }, 1)
        return G.OkView(src, d, 'Die Ehe ist geschieden.')
    end)
end, { rate = 3, window = 20000 })

---------------------------------------------------------------------------
-- Graeber
---------------------------------------------------------------------------
local lastSig = nil
function G.SyncGraves()
    local now = G.Now()
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT plot, name, died_at, buried_at, epitaph, last_flower_at FROM rm_legacy_graves') or {}) do
        if PlotById[r.plot] then
            out[r.plot] = { name = r.name, died = L.Int(r.died_at), epitaph = r.epitaph ~= '' and r.epitaph or nil,
                flowers = L.Int(r.last_flower_at) > 0 and now - L.Int(r.last_flower_at) < C.Flowers.ShowDays * 86400 or nil }
        end
    end
    local sig = RM.JsonEncode(out)
    if sig ~= lastSig then
        lastSig = sig
        GlobalState.rm_legacy_graves = out
    end
end

local function plotAt(src, plotId)
    local e = PlotById[RM.V.Key(plotId, 48) or '']
    if not e then return nil, 'invalid_plot' end
    if not RM.IsNear(src, e.plot.coords, C.Grave.Radius + 2.0) then return nil, 'not_at_grave' end
    return e
end

local function graveView(src, e)
    local r = MySQL.single.await('SELECT * FROM rm_legacy_graves WHERE plot = ?', { e.plot.id })
    local v = { plot = e.plot.id, cemetery = e.cemetery.label, now = G.Now(), occupied = r ~= nil,
        flowerItem = G.ItemLabel(C.Flowers.Item), hasFlowers = L.Int(RM.Bridge.GetItemCount(src, C.Flowers.Item)) > 0,
        limits = { epitaphMax = C.Funeral.EpitaphMax, flowerHours = C.Flowers.CooldownHours } }
    if r then
        local mine = MySQL.scalar.await('SELECT placed_at FROM rm_legacy_flowers WHERE plot = ? AND cid = ?', { e.plot.id, G.Cid(src) })
        v.grave = { name = r.name, died = L.Int(r.died_at), buried = L.Int(r.buried_at), by = r.buried_by, epitaph = r.epitaph ~= '' and r.epitaph or nil,
            flowers = L.Int(r.flowers), canFlower = L.FlowerOk(mine, G.Now(), C.Flowers.CooldownHours) }
    else
        local can = G.Has(src, C.Funeral.Cap)
        if can then
            v.funeral = { coffin = L.Int(RM.Bridge.GetItemCount(src, C.Funeral.CoffinItem)) > 0, coffinItem = G.ItemLabel(C.Funeral.CoffinItem), unburied = {} }
            for _, x in ipairs(MySQL.query.await("SELECT cid, name, declared_at FROM rm_legacy_deaths WHERE status IN ('declared','executing','executed') AND buried = 0 ORDER BY declared_at DESC LIMIT 30") or {}) do
                v.funeral.unburied[#v.funeral.unburied + 1] = { cid = x.cid, name = x.name, declaredAt = L.Int(x.declared_at) }
            end
        end
    end
    return v
end

G.Callback('gView', function(src, plotId)
    local e, err = plotAt(src, plotId)
    if not e then return false, err end
    return true, graveView(src, e)
end)

G.Callback('gBury', function(src, plotId, cid, epitaph)
    local e, err = plotAt(src, plotId)
    if not e then return false, err end
    local ok, why = G.Has(src, C.Funeral.Cap)
    if not ok then return false, why or 'no_capability' end
    cid = RM.V.Str(cid, 64)
    if not cid then return false, 'invalid_input' end
    epitaph = L.Clean(epitaph, C.Funeral.EpitaphMax) or ''
    return RM.WithLock('legacy:grave:' .. e.plot.id, function()
        local r = MySQL.single.await('SELECT cid, name, declared_at, buried, status FROM rm_legacy_deaths WHERE cid = ?', { cid })
        if not r or r.status == 'revoked' then return false, 'not_deceased' end
        if L.Int(r.buried) == 1 then return false, 'already_buried' end
        if not RM.Bridge.RemoveItem(src, C.Funeral.CoffinItem, 1, nil, nil, 'funeral') then return false, 'no_coffin' end
        local n = MySQL.update.await([[INSERT IGNORE INTO rm_legacy_graves (plot, cemetery, cid, name, died_at, buried_at, buried_by, epitaph) VALUES (?, ?, ?, ?, ?, ?, ?, ?)]],
            { e.plot.id, e.cemetery.id, cid, r.name, L.Int(r.declared_at), G.Now(), G.Name(src):sub(1, 64), epitaph })
        if (n or 0) ~= 1 then
            RM.Bridge.AddItem(src, C.Funeral.CoffinItem, 1, nil, nil, 'funeral_rollback')
            return false, 'plot_taken'
        end
        local okU, whyU = G.Use(src, C.Funeral.Cap)
        if not okU then
            MySQL.query.await('DELETE FROM rm_legacy_graves WHERE plot = ? AND cid = ?', { e.plot.id, cid })
            RM.Bridge.AddItem(src, C.Funeral.CoffinItem, 1, nil, nil, 'funeral_rollback')
            return false, whyU or 'no_capability'
        end
        MySQL.update.await('UPDATE rm_legacy_deaths SET buried = 1 WHERE cid = ?', { cid })
        G.Archive(e.cemetery.city, ('Beerdigung: %s'):format(r.name), ('Beigesetzt am %s auf dem %s (Grab %s) durch %s.'):format(os.date('%d.%m.%Y', G.Now()), e.cemetery.label, e.plot.id, G.Name(src)), 'grave:' .. cid)
        G.Audit(src, 'bury', { cid = cid, plot = e.plot.id }, 1)
        G.SyncGraves()
        TriggerClientEvent(GetCurrentResourceName() .. ':ceremony', -1, e.plot.id, C.Funeral.Seconds)
        return true, { view = graveView(src, e), result = { label = ('%s wurde beigesetzt. Ruhe in Frieden.'):format(r.name) } }
    end)
end, { rate = 3, window = 20000 })

G.Callback('gFlower', function(src, plotId)
    local e, err = plotAt(src, plotId)
    if not e then return false, err end
    local cid = G.Cid(src)
    return RM.WithLock('legacy:flower:' .. e.plot.id .. ':' .. cid, function()
        if not MySQL.scalar.await('SELECT 1 FROM rm_legacy_graves WHERE plot = ?', { e.plot.id }) then return false, 'empty_plot' end
        local last = MySQL.scalar.await('SELECT placed_at FROM rm_legacy_flowers WHERE plot = ? AND cid = ?', { e.plot.id, cid })
        if not L.FlowerOk(last, G.Now(), C.Flowers.CooldownHours) then return false, 'flower_cooldown' end
        if not RM.Bridge.RemoveItem(src, C.Flowers.Item, 1, nil, nil, 'grave_flower') then return false, 'no_flowers' end
        local now = G.Now()
        local okT = MySQL.transaction.await({
            { query = 'INSERT INTO rm_legacy_flowers (plot, cid, placed_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE placed_at = VALUES(placed_at)', values = { e.plot.id, cid, now } },
            { query = 'UPDATE rm_legacy_graves SET flowers = flowers + 1, last_flower_at = ? WHERE plot = ?', values = { now, e.plot.id } },
        })
        if not okT then
            RM.Bridge.AddItem(src, C.Flowers.Item, 1, nil, nil, 'grave_flower_rollback')
            return false, 'db_error'
        end
        G.SyncGraves()
        return true, { view = graveView(src, e), result = { label = 'Ihr habt Blumen niedergelegt.' } }
    end)
end)

---------------------------------------------------------------------------
-- Start, Wartung
---------------------------------------------------------------------------
local lastFull = 0
function G.AfterStart() G.SyncGraves() end
function G.Maintain()
    G.MaintainEstates()
    if G.Now() - lastFull >= 3600 then
        lastFull = G.Now()
        G.SyncGraves()   -- Blumen verwelken nach ShowDays
    end
end

exports('GetGrave', function(cid)
    if not G.Ready or type(cid) ~= 'string' then return nil end
    local r = MySQL.single.await('SELECT plot, cemetery, name, buried_at FROM rm_legacy_graves WHERE cid = ?', { cid })
    return r and { plot = r.plot, cemetery = CemeteryById[r.cemetery] and CemeteryById[r.cemetery].label or r.cemetery, name = r.name, buried = L.Int(r.buried_at) } or nil
end)
