--[[
    rm_ballistics :: server/registry.lua
    Waffenregister (Eintragung durch ballistics.register mit Zustimmung und Gebuehr des Halters, Diebstahlmeldung, Abfrage)
    und Labor (Analyse gesicherter Beweise, Vergleich, Testschuss) mit ballistics.analyze.
]]

local B = Ballistics
local C = Config
local BL = BallisticsLogic

local EVIDENCE = { C.Collect.CasingItem, C.Collect.BulletItem }
local STATUS = { registered = 'eingetragen', stolen = 'als gestohlen gemeldet', seized = 'beschlagnahmt', destroyed = 'vernichtet' }

local function history(serial, action, owner, by, note)
    MySQL.insert('INSERT INTO rm_ballistics_history (serial, action, owner_cid, by_cid, note) VALUES (?, ?, ?, ?, ?)',
        { serial, action, owner or '', by or '', (note or ''):sub(1, 160) })
end

local function regRow(serial)
    return MySQL.single.await('SELECT * FROM rm_ballistics_weapons WHERE serial = ?', { serial })
end

local function weaponView(it, rows)
    local serial = it.metadata.serial
    local filed = it.metadata.rm_filed == true or serial == C.File.RemovedSerial
    local r = (not filed and type(serial) == 'string') and rows[serial] or nil
    return {
        slot = it.slot, name = it.name, label = it.label or B.ItemLabel(it.name), serial = filed and C.File.RemovedSerial or (serial or ''),
        filed = filed, registered = r ~= nil, status = r and r.status or nil, statusLabel = r and STATUS[r.status] or nil,
        owner = r and r.owner_name or nil,
    }
end

local function registryRows(serials)
    local out = {}
    if #serials == 0 then return out end
    local rows = MySQL.query.await(('SELECT * FROM rm_ballistics_weapons WHERE serial IN (%s)'):format(('?,'):rep(#serials):sub(1, -2)), serials) or {}
    for _, r in ipairs(rows) do out[r.serial] = r end
    return out
end

local function myWeapons(src)
    local list, serials = B.Firearms(src), {}
    for _, it in ipairs(list) do
        if BL.ValidSerial(it.metadata.serial, C.File.RemovedSerial) then serials[#serials + 1] = it.metadata.serial end
    end
    local rows = registryRows(serials)
    local out = {}
    for _, it in ipairs(list) do out[#out + 1] = weaponView(it, rows) end
    return out
end

local function evidenceItems(src)
    local out, ids = {}, {}
    for _, it in pairs(B.Items(src)) do
        if type(it) == 'table' and (it.name == C.Collect.CasingItem or it.name == C.Collect.BulletItem) then
            local m = type(it.metadata) == 'table' and it.metadata or {}
            local eid = BL.Int(m.eid)
            out[#out + 1] = { slot = it.slot, kind = it.name == C.Collect.CasingItem and 'casing' or 'bullet', eid = eid, found = m.found, city = m.city,
                shots = m.shots, analyzed = m.analyzed == true, result = m.result }
            if eid > 0 then ids[#ids + 1] = eid end
        end
    end
    table.sort(out, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    return out
end

local function evRow(eid)
    if eid <= 0 then return nil end
    return MySQL.single.await("SELECT * FROM rm_ballistics_evidence WHERE id = ? AND status = 'collected'", { eid })
end

---------------------------------------------------------------------------
-- Oeffnen
---------------------------------------------------------------------------
local function openData(src, officeId)
    local o = C.Offices[officeId]
    local cid = B.Cid(src)
    local canReg, canLab = B.Has(src, 'ballistics.register'), B.Has(src, 'ballistics.analyze')
    local mine = MySQL.query.await('SELECT serial, label, status, created_at FROM rm_ballistics_weapons WHERE owner_cid = ? ORDER BY created_at DESC LIMIT 30', { cid }) or {}
    for _, r in ipairs(mine) do r.statusLabel = STATUS[r.status] end
    return {
        office = { id = officeId, label = o.label }, fee = C.Registry.Fee,
        canRegister = canReg, canLab = canLab, canLookup = canReg or canLab,
        registered = mine, weapons = myWeapons(src),
        evidence = canLab and evidenceItems(src) or {},
        seconds = { analyze = C.Lab.AnalyzeSeconds, compare = C.Lab.CompareSeconds, testFire = C.Lab.TestFireSeconds },
    }
end

B.Callback('open', function(src)
    local officeId = B.OfficeAt(src)
    if not officeId then return false, 'not_at_office' end
    return true, openData(src, officeId)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Eintragen (Beamter mit ballistics.register; Halter stimmt zu und zahlt)
---------------------------------------------------------------------------
B.Callback('nearby', function(src)
    if not B.OfficeAt(src) then return false, 'not_at_office' end
    if not B.Has(src, 'ballistics.register') then return false, 'no_capability' end
    local pc = RM.GetCoords(src)
    local out = { { id = src, name = B.Name(src) .. ' (du)' } }
    for _, id in ipairs(RM.GetPlayersInRadius(pc, C.Registry.NearbyRadius, src)) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = B.Name(id) } end
    end
    return true, out
end, { rate = 4, window = 10000 })

B.Callback('targetWeapons', function(src, targetArg)
    local target = RM.V.ServerId(targetArg)
    if not target then return false, 'invalid_target' end
    if not B.OfficeAt(src) then return false, 'not_at_office' end
    if not B.Has(src, 'ballistics.register') then return false, 'no_capability' end
    if target ~= src and not RM.ArePlayersNear(src, target, C.Registry.NearbyRadius + 1.0) then return false, 'target_too_far' end
    return true, { target = target, name = B.Name(target), weapons = myWeapons(target) }
end, { rate = 6, window = 10000 })

B.Callback('register', function(src, targetArg, slotArg)
    local target = RM.V.ServerId(targetArg)
    if not target then return false, 'invalid_target' end
    local officeId, o = B.OfficeAt(src)
    if not officeId then return false, 'not_at_office' end
    if target ~= src and not RM.ArePlayersNear(src, target, C.Registry.NearbyRadius + 1.0) then return false, 'target_too_far' end
    local it = B.ItemInSlot(target, slotArg, (function()
        local names = {}
        for _, w in ipairs(B.Firearms(target)) do names[#names + 1] = w.name end
        return names
    end)())
    if not it then return false, 'no_weapon' end
    local serial = it.metadata.serial
    if it.metadata.rm_filed == true or not BL.ValidSerial(serial, C.File.RemovedSerial) then
        B.Audit(src, 'register_filed_weapon', { target = target, weapon = it.name }, 2)
        return false, 'serial_removed'
    end
    local tcid = B.Cid(target)
    local existing = regRow(serial)
    if existing and existing.owner_cid == tcid and existing.status == 'registered' then return false, 'already_registered' end
    if existing and (existing.status == 'seized' or existing.status == 'destroyed') then return false, 'weapon_blocked' end
    if not B.Has(src, 'ballistics.register', { target = target }) then return false, 'no_capability' end
    local label = it.label or B.ItemLabel(it.name)
    if existing and existing.status == 'stolen' and existing.owner_cid ~= tcid then
        -- gestohlene Waffe taucht auf: nicht umschreiben, sondern melden
        B.Audit(src, 'stolen_weapon_found', { serial = serial, holder = tcid, owner = existing.owner_cid }, 2)
        history(serial, 'found', tcid, B.Cid(src), ('Bei %s vorgelegt'):format(B.Name(target)))
        return false, 'weapon_stolen'
    end
    if target ~= src and not B.Ask(target, 'Waffe eintragen',
        ('%s moechte deine Waffe %s (Nr. %s) ins Register eintragen. Gebuehr %s.'):format(B.Name(src), label, serial, B.Money(C.Registry.Fee)), 'Zustimmen', 'Ablehnen') then
        return false, 'declined'
    end
    return RM.WithLock('bal:reg:' .. serial, function()
        local again = B.ItemInSlot(target, it.slot, { it.name })
        if not again or again.metadata.serial ~= serial then return false, 'no_weapon' end
        local okU, whyU = B.Use(src, 'ballistics.register', { target = target })
        if not okU then return false, whyU end
        local fp = B.Fp(serial)
        if not fp then return false, 'internal_error' end
        local okP, via = B.Pay(target, C.Registry.Fee, 'ballistics:register')
        if not okP then return false, via or 'insufficient_funds' end
        local name = B.Name(target)
        local okDb = MySQL.insert.await([[INSERT INTO rm_ballistics_weapons (serial, fp, weapon, label, owner_cid, owner_name, status, city, registered_by)
            VALUES (?, ?, ?, ?, ?, ?, 'registered', ?, ?)
            ON DUPLICATE KEY UPDATE owner_cid = VALUES(owner_cid), owner_name = VALUES(owner_name), status = 'registered', city = VALUES(city),
                registered_by = VALUES(registered_by), label = VALUES(label)]],
            { serial, fp, it.name, label:sub(1, 64), tcid, name:sub(1, 64), o.city, B.Cid(src) })
        if okDb == nil then
            B.Refund(target, C.Registry.Fee, 'ballistics:register_refund')
            return false, 'db_error'
        end
        B.Treasury(o.city, C.Registry.Fee, 'register')
        history(serial, existing and 'transfer' or 'register', tcid, B.Cid(src), existing and ('vorher ' .. tostring(existing.owner_name)) or '')
        local okD, docSerial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, target, C.Registry.DocumentItem, {
            type = 'weapon_registration', holder_cid = tcid, holder = name, issuer = B.Name(src), issuer_job = 'ballistics',
            data = { serial = serial, weapon = label:sub(1, 48), city = o.city },
        }, { label = 'Waffenbesitzkarte', description = ('%s, Nr. %s, eingetragen auf %s.'):format(label, serial, name) })
        if okD and docSerial then MySQL.update('UPDATE rm_ballistics_weapons SET doc_serial = ? WHERE serial = ?', { docSerial, serial }) end
        RM.Notify(target, ('%s ist auf dich eingetragen (Gebuehr %s).'):format(label, B.Money(C.Registry.Fee)), 'success', 7000)
        B.Audit(src, 'weapon_register', { serial = serial, owner = tcid, transfer = existing ~= nil }, 0)
        return true, openData(src, officeId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Diebstahl melden / wiedergefunden (Halter am Register)
---------------------------------------------------------------------------
B.Callback('stolen', function(src, serialArg, found)
    local serial = RM.V.Str(serialArg, 32, '^[%w%-]+$')
    if not serial then return false, 'invalid_input' end
    local officeId = B.OfficeAt(src)
    if not officeId then return false, 'not_at_office' end
    local okCd = RM.Cooldown(src, 'bal:stolen', C.Registry.StolenCooldownSeconds * 1000)
    if not okCd then return false, 'cooldown' end
    local cid = B.Cid(src)
    local from, to = 'registered', 'stolen'
    if found == true then from, to = 'stolen', 'registered' end
    local aff = MySQL.update.await('UPDATE rm_ballistics_weapons SET status = ? WHERE serial = ? AND owner_cid = ? AND status = ?', { to, serial, cid, from })
    if (aff or 0) ~= 1 then return false, 'not_found' end
    history(serial, to == 'stolen' and 'stolen' or 'recovered', cid, cid, '')
    B.Audit(src, to == 'stolen' and 'weapon_stolen' or 'weapon_recovered', { serial = serial }, 0)
    return true, openData(src, officeId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Abfrage einer Seriennummer
---------------------------------------------------------------------------
B.Callback('lookup', function(src, serialArg)
    local serial = RM.V.Str(serialArg, 32, '^[%w%-]+$')
    if not serial then return false, 'invalid_input' end
    if not B.OfficeAt(src) then return false, 'not_at_office' end
    if not B.Has(src, 'ballistics.register') and not B.Has(src, 'ballistics.analyze') then return false, 'no_capability' end
    local r = regRow(serial)
    if not r then return true, { found = false, serial = serial } end
    local hist = MySQL.query.await('SELECT action, note, created_at FROM rm_ballistics_history WHERE serial = ? ORDER BY id DESC LIMIT 10', { serial }) or {}
    B.Audit(src, 'weapon_lookup', { serial = serial }, 0)
    return true, { found = true, serial = serial, label = r.label, owner = r.owner_name, status = r.status, statusLabel = STATUS[r.status],
        city = r.city, since = r.created_at, history = hist }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Labor
---------------------------------------------------------------------------
local function matchText(reg, others)
    local parts = {}
    if reg then
        parts[#parts + 1] = ('Treffer im Register: %s, Nr. %s, Halter %s (%s).'):format(reg.label, reg.serial, reg.owner_name, STATUS[reg.status] or reg.status)
    else
        parts[#parts + 1] = 'Kein Treffer im Waffenregister.'
    end
    if others > 0 then parts[#parts + 1] = ('Gleiches Riefenbild an %d weiteren Spur(en).'):format(others) end
    return table.concat(parts, ' ')
end

local function logAnalysis(src, kind, eid, fp, result, officeId)
    MySQL.insert('INSERT INTO rm_ballistics_analyses (kind, evidence_id, fp, result, analyst_cid, analyst_name, office) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { kind, eid or 0, fp or '', result:sub(1, 255), B.Cid(src), B.Name(src):sub(1, 64), officeId })
end

B.Callback('analyze', function(src, slotArg)
    local officeId = B.OfficeAt(src)
    if not officeId then return false, 'not_at_office' end
    local it = B.ItemInSlot(src, slotArg, EVIDENCE)
    if not it then return false, 'no_evidence' end
    local eid = BL.Int(it.metadata.eid)
    local ev = evRow(eid)
    if not ev then return false, 'evidence_invalid' end
    local okU, whyU = B.Use(src, 'ballistics.analyze', {})
    if not okU then return false, whyU end
    local okT, whyT = B.Timed(src, { seconds = C.Lab.AnalyzeSeconds, label = 'Riefenbild auswerten', anim = 'lab' })
    if not okT then return false, whyT end
    local again = B.ItemInSlot(src, it.slot, { it.name })
    if not again or BL.Int(again.metadata.eid) ~= eid then return false, 'no_evidence' end
    local reg = MySQL.single.await('SELECT serial, label, owner_name, status FROM rm_ballistics_weapons WHERE fp = ? LIMIT 1', { ev.fp })
    local others = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rm_ballistics_evidence WHERE fp = ? AND id <> ? AND status IN ('collected','scene')", { ev.fp, eid })) or 0
    local text = ('Kennung %s. %s'):format(ev.fp, matchText(reg, others))
    local meta = RM.DeepCopy(again.metadata)
    meta.analyzed = true
    meta.result = text:sub(1, 200)
    RM.Bridge.SetItemMetadata(src, it.slot, meta)
    logAnalysis(src, 'analyze', eid, ev.fp, text, officeId)
    B.Audit(src, 'lab_analyze', { eid = eid, match = reg and reg.serial or false }, 0)
    return true, { result = { kind = 'analyze', text = text, fp = ev.fp, match = reg and { serial = reg.serial, label = reg.label, owner = reg.owner_name,
        status = STATUS[reg.status] } or nil, others = others }, data = openData(src, officeId) }
end, { rate = 3, window = 10000 })

B.Callback('compare', function(src, slotA, slotB)
    local officeId = B.OfficeAt(src)
    if not officeId then return false, 'not_at_office' end
    if not B.Has(src, 'ballistics.analyze') then return false, 'no_capability' end
    local a, b = B.ItemInSlot(src, slotA, EVIDENCE), B.ItemInSlot(src, slotB, EVIDENCE)
    if not a or not b or a.slot == b.slot then return false, 'no_evidence' end
    local ea, eb = evRow(BL.Int(a.metadata.eid)), evRow(BL.Int(b.metadata.eid))
    if not ea or not eb then return false, 'evidence_invalid' end
    local okT, whyT = B.Timed(src, { seconds = C.Lab.CompareSeconds, label = 'Spuren vergleichen', anim = 'lab' })
    if not okT then return false, whyT end
    local same = BL.SameFp(ea.fp, eb.fp)
    local text = same and 'Beide Spuren stammen aus derselben Waffe.' or 'Die Spuren stammen aus verschiedenen Waffen.'
    logAnalysis(src, 'compare', BL.Int(ea.id), ea.fp, text, officeId)
    return true, { result = { kind = 'compare', text = text, same = same } }
end, { rate = 3, window = 10000 })

B.Callback('testFire', function(src, slotArg)
    local officeId = B.OfficeAt(src)
    if not officeId then return false, 'not_at_office' end
    if not B.Has(src, 'ballistics.analyze') then return false, 'no_capability' end
    local names = {}
    for _, w in ipairs(B.Firearms(src)) do names[#names + 1] = w.name end
    local it = B.ItemInSlot(src, slotArg, names)
    if not it then return false, 'no_weapon' end
    local fp = B.WeaponFp(it)
    if not fp then return false, 'no_serial' end
    local okT, whyT = B.Timed(src, { seconds = C.Lab.TestFireSeconds, label = 'Testschuss in den Wassertank', anim = 'lab' })
    if not okT then return false, whyT end
    local rows = MySQL.query.await([[SELECT id, kind, city, created_at, status FROM rm_ballistics_evidence
        WHERE fp = ? AND status IN ('collected','scene') ORDER BY id DESC LIMIT ?]], { fp, C.Lab.MaxMatches }) or {}
    local reg = MySQL.single.await('SELECT serial, label, owner_name, status FROM rm_ballistics_weapons WHERE fp = ? LIMIT 1', { fp })
    local matches = {}
    for _, r in ipairs(rows) do
        matches[#matches + 1] = { id = BL.Int(r.id), kind = r.kind, city = r.city, at = os.date('%d.%m. %H:%M', BL.Int(r.created_at)), secured = r.status == 'collected' }
    end
    local filed = it.metadata.rm_filed == true
    local text = ('Kennung %s.%s %s Uebereinstimmung mit %d Spur(en).'):format(fp, filed and ' Seriennummer weggefeilt!' or '', matchText(reg, 0), #matches)
    logAnalysis(src, 'testfire', 0, fp, text, officeId)
    B.Audit(src, 'lab_testfire', { weapon = it.name, matches = #matches, filed = filed }, filed and 1 or 0)
    return true, { result = { kind = 'testFire', text = text, fp = fp, filed = filed, matches = matches,
        match = reg and { serial = reg.serial, label = reg.label, owner = reg.owner_name, status = STATUS[reg.status] } or nil } }
end, { rate = 3, window = 10000 })
