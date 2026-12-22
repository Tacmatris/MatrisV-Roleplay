--[[
    rm_law :: server/custody.lua
    Haft (Zelle, Restzeit nur online, Fluchtschutz, Inventar-Verwahrung), Dienst-Ausruestung mit Seriennummern,
    Dienstlager (Waffenkammer/Asservaten) und Absicherung des ox_inventory-Ladens "SheriffArmory".
]]

local L = Law
local C = Config

local function now() return os.time() end

---------------------------------------------------------------------------
-- Haft
---------------------------------------------------------------------------
local function cellOf(j)
    local st = C.Stations[j.station]
    if not st then return nil end
    return st.cells[j.cell] or st.cells[1]
end

function L.JailOf(src)
    local cid = L.Cid(src)
    return cid and L.Jail[cid] or nil
end

local function saveJail(cid, j)
    j.lastSave = now()
    MySQL.update('UPDATE rm_law_jail SET remaining_sec = ? WHERE cid = ?', { j.remaining, cid })
end

local function sendToCell(src, j)
    local c = cellOf(j)
    if not c or not GetPlayerName(src) then return end
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then SetEntityCoords(ped, c.x, c.y, c.z, false, false, false, false) end
    L.SetState(src, 'rm_jailed', true)
    TriggerClientEvent('rm_law:jailed', src, {
        coords = { x = c.x, y = c.y, z = c.z }, seconds = j.remaining, reason = j.reason,
        station = (C.Stations[j.station] or {}).label or j.station, radius = C.Jail.EscapeRadius,
    })
end

--- Entlassen. Offline: Restzeit 0 -> Rueckgabe des Inventars beim naechsten Login.
function L.Release(cid, bySrc, why)
    local j = L.Jail[cid]
    local src = (j and j.src) or L.SrcOf(cid)
    if not src or not GetPlayerName(src) then
        L.Jail[cid] = nil
        MySQL.update.await('UPDATE rm_law_jail SET remaining_sec = 0 WHERE cid = ?', { cid })
        return true
    end
    if not j then
        local row = MySQL.single.await('SELECT station, confiscated FROM rm_law_jail WHERE cid = ?', { cid })
        if not row then return false, 'not_jailed' end
        j = { station = row.station, confiscated = tonumber(row.confiscated) == 1 }
    end
    L.Jail[cid] = nil
    MySQL.update.await('DELETE FROM rm_law_jail WHERE cid = ?', { cid })
    if j.confiscated then RM.SafeExport('rm_core_bridge', 'ReturnInventory', false, src) end
    local st = C.Stations[j.station]
    if st and st.release then
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then SetEntityCoords(ped, st.release.x, st.release.y, st.release.z, false, false, false, false) end
    end
    L.SetState(src, 'rm_jailed', false)
    TriggerClientEvent('rm_law:released', src)
    RM.Notify(src, why == 'served' and 'Du hast deine Strafe verbuesst und bist frei.' or 'Du wurdest aus der Haft entlassen.', 'success', 8000)
    L.AddRecord(cid, 'release', why == 'served' and 'Haft verbuesst' or 'Vorzeitig entlassen', {}, bySrc, nil)
    L.Audit(bySrc or src, 'jail_release', { cid = cid, why = why }, why == 'served' and 0 or 1)
    return true
end

local function freeCell(stationId)
    local st = C.Stations[stationId]
    local used = {}
    for _, j in pairs(L.Jail) do
        if j.station == stationId then used[j.cell] = (used[j.cell] or 0) + 1 end
    end
    local best, bestN = 1, math.huge
    for i = 1, #st.cells do
        if (used[i] or 0) < bestN then best, bestN = i, used[i] or 0 end
    end
    return best
end

L.Callback('jail', function(src, targetArg, minutesArg, reasonArg)
    local target, why = L.Target(src, targetArg, C.ActionDistance + 1.0)
    if not target then return false, why end
    local minutes = LawLogic.JailMinutes(minutesArg, C.Jail.MaxMinutes)
    if not minutes then return false, 'invalid_minutes' end
    local reason = RM.V.Text(reasonArg, 200)
    if not reason or #reason < 3 then return false, 'invalid_args' end
    local stationId = L.InStation(src, 12.0)
    if not stationId then return false, 'not_at_station' end
    local tcid = L.Cid(target)
    return RM.WithLock('law:t:' .. target, function()
        if L.Jail[tcid] then return false, 'already_jailed' end
        if not L.IsCuffed(target) then return false, 'target_not_restrained' end
        local okA, rA = L.Use(src, 'law.arrest', { target = target })
        if not okA then return false, rA end
        local okJ, rJ, sum = L.Use(src, 'law.jail', { target = target, minutes = minutes })
        if not okJ then return false, rJ end
        local j = {
            src = target, name = L.Name(target), station = stationId, cell = freeCell(stationId), remaining = minutes * 60,
            reason = reason, officerCid = L.Cid(src), confiscated = false, lastTick = now(), lastSave = now(),
        }
        if C.Jail.ConfiscateInventory then
            j.confiscated = RM.SafeExport('rm_core_bridge', 'ConfiscateInventory', false, target, 'jail') == true
        end
        MySQL.insert.await([[INSERT INTO rm_law_jail (cid, name, station, cell, remaining_sec, reason, officer_cid, confiscated)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE name = VALUES(name), station = VALUES(station), cell = VALUES(cell), remaining_sec = VALUES(remaining_sec),
                reason = VALUES(reason), officer_cid = VALUES(officer_cid), confiscated = GREATEST(confiscated, VALUES(confiscated)), jailed_at = CURRENT_TIMESTAMP]],
            { tcid, j.name:sub(1, 64), stationId, j.cell, j.remaining, reason, j.officerCid, j.confiscated and 1 or 0 })
        L.Jail[tcid] = j
        L.SetCuffed(target, false)
        sendToCell(target, j)
        local executed = L.ExecuteWarrants(tcid, src)
        L.ClearWanted(tcid, L.Cid(src))
        L.AddRecord(tcid, 'jail', ('%d Min. Haft: %s'):format(minutes, reason),
            { minutes = minutes, station = stationId, warrants = executed }, src, sum and sum.job)
        RM.Notify(target, ('Du wurdest zu %d Minuten Haft verurteilt: %s'):format(minutes, reason), 'error', 10000)
        L.Audit(src, 'jail', { target = target, minutes = minutes, station = stationId }, 1)
        return true, { minutes = minutes, cell = j.cell }
    end)
end, { rate = 3, window = 10000 })

L.Callback('jailRelease', function(src, cidArg)
    local cid = L.ValidCid(cidArg)
    if not cid then return false, 'invalid_args' end
    local okHas, r = L.Has(src, 'law.jail')
    if not okHas then return false, r or 'no_capability' end
    local exists = L.Jail[cid] or MySQL.scalar.await('SELECT 1 FROM rm_law_jail WHERE cid = ?', { cid })
    if not exists then return false, 'not_jailed' end
    return RM.WithLock('law:jail:' .. cid, function()
        return L.Release(cid, src, 'early')
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Haft durch Urteil (rm_justice_crime) und andere Module
---------------------------------------------------------------------------
local function defaultStation()
    local keys = {}
    for k in pairs(C.Stations) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys[1]
end

--- Haft verhaengen oder verlaengern. Online: sofort in die Zelle; offline: Eintrag, die Zelle folgt beim naechsten Login.
--- Rueckgabe: true, { minutes, online } | false, Grund
function L.Imprison(cid, minutes, reason, byCid, stationId)
    if not L.ValidCid(cid) then return false, 'invalid_args' end
    minutes = RM.V.Int(minutes, 1, C.Jail.MaxMinutes)
    reason = RM.V.Text(reason, 200)
    if not minutes or not reason or #reason < 3 then return false, 'invalid_args' end
    if not stationId or not C.Stations[stationId] then stationId = defaultStation() end
    local src = L.SrcOf(cid)
    local j = L.Jail[cid]
    if j then
        -- bereits in Haft: Restzeit verlaengern (gedeckelt)
        j.remaining = math.min(C.Jail.MaxMinutes * 60, j.remaining + minutes * 60)
        saveJail(cid, j)
        if j.src and GetPlayerName(j.src) then
            RM.Notify(j.src, ('Deine Haft wurde um %d Minuten verlaengert: %s'):format(minutes, reason), 'error', 10000)
            sendToCell(j.src, j)
        end
    else
        local row = MySQL.single.await('SELECT remaining_sec FROM rm_law_jail WHERE cid = ?', { cid })
        local remaining = math.min(C.Jail.MaxMinutes * 60, (row and math.tointeger(tonumber(row.remaining_sec)) or 0) + minutes * 60)
        local name = (src and L.Name(src)) or L.PersonName(cid) or ''
        local confiscated = false
        if src and C.Jail.ConfiscateInventory then
            confiscated = RM.SafeExport('rm_core_bridge', 'ConfiscateInventory', false, src, 'jail') == true
        end
        local cell = freeCell(stationId)
        MySQL.insert.await([[INSERT INTO rm_law_jail (cid, name, station, cell, remaining_sec, reason, officer_cid, confiscated)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE name = VALUES(name), station = VALUES(station), cell = VALUES(cell), remaining_sec = VALUES(remaining_sec),
                reason = VALUES(reason), officer_cid = VALUES(officer_cid), confiscated = GREATEST(confiscated, VALUES(confiscated)), jailed_at = CURRENT_TIMESTAMP]],
            { cid, tostring(name):sub(1, 64), stationId, cell, remaining, reason, tostring(byCid or 'court'):sub(1, 64), confiscated and 1 or 0 })
        if src and GetPlayerName(src) then
            j = { src = src, name = name, station = stationId, cell = cell, remaining = remaining, reason = reason, officerCid = byCid or 'court',
                confiscated = confiscated, lastTick = now(), lastSave = now() }
            L.Jail[cid] = j
            if L.IsCuffed(src) then L.SetCuffed(src, false) end
            L.StopEscort(src)
            sendToCell(src, j)
            RM.Notify(src, ('Du wurdest zu %d Minuten Haft verurteilt: %s'):format(minutes, reason), 'error', 10000)
        end
    end
    L.AddRecord(cid, 'jail', ('%d Min. Haft (Urteil): %s'):format(minutes, reason), { minutes = minutes, station = stationId, by = byCid }, nil, '')
    L.Audit(src, 'jail_sentence', { cid = cid, minutes = minutes, station = stationId, by = byCid }, 1)
    return true, { minutes = minutes, online = src ~= nil }
end

function L.IsJailed(cid)
    if L.Jail[cid] then return true end
    local r = MySQL.scalar.await('SELECT remaining_sec FROM rm_law_jail WHERE cid = ?', { cid })
    return (tonumber(r) or 0) > 0
end

local lastJailCheck = 0
L.On('tick', function(t)
    if next(L.Jail) == nil then return end
    local ms = GetGameTimer()
    if ms - lastJailCheck < C.Jail.CheckIntervalMs then return end
    lastJailCheck = ms
    for cid, j in pairs(L.Jail) do
        if j.src and GetPlayerName(j.src) then
            j.remaining = LawLogic.JailRemaining(j.remaining, t - j.lastTick)
            j.lastTick = t
            if j.remaining <= 0 then
                RM.WithLock('law:jail:' .. cid, L.Release, cid, nil, 'served')
            else
                local c, pc = cellOf(j), RM.GetCoords(j.src)
                if c and pc and #(pc - c) > C.Jail.EscapeRadius then
                    j.escapes = (j.escapes or 0) + 1
                    sendToCell(j.src, j)
                    if j.escapes % 5 == 1 then
                        L.AddRecord(cid, 'escape', 'Fluchtversuch aus der Haft', { count = j.escapes }, nil, '')
                        L.Audit(j.src, 'jail_escape_attempt', { count = j.escapes }, 1)
                    end
                end
                if t - j.lastSave >= 60 then saveJail(cid, j) end
            end
        end
    end
end)

-- Login: Haft fortsetzen bzw. nach Offline-Entlassung Inventar zurueckgeben
L.On('loaded', function(src, cid)
    if not cid then return end
    local row = MySQL.single.await('SELECT station, cell, remaining_sec, reason, officer_cid, confiscated, name FROM rm_law_jail WHERE cid = ?', { cid })
    if not row then return end
    if not C.Stations[row.station] then row.station = next(C.Stations) end
    local j = {
        src = src, name = row.name, station = row.station, cell = tonumber(row.cell) or 1,
        remaining = math.tointeger(tonumber(row.remaining_sec)) or 0, reason = row.reason, officerCid = row.officer_cid,
        confiscated = tonumber(row.confiscated) == 1, lastTick = now(), lastSave = now(),
    }
    L.Jail[cid] = j
    -- Framework setzt die Spawn-Position nach dem Laden: verzoegert in die Zelle
    SetTimeout(6000, function()
        if L.Jail[cid] ~= j or not GetPlayerName(src) then return end
        j.lastTick = now()
        if j.remaining <= 0 then
            RM.WithLock('law:jail:' .. cid, L.Release, cid, nil, 'served')
        else
            sendToCell(src, j)
        end
    end)
end)

L.On('dropped', function(src, cid)
    for jcid, j in pairs(L.Jail) do
        if j.src == src or jcid == cid then
            j.remaining = LawLogic.JailRemaining(j.remaining, now() - j.lastTick)
            saveJail(jcid, j)
            L.Jail[jcid] = nil
        end
    end
end)

---------------------------------------------------------------------------
-- Dienst-Ausruestung (Grundausstattung + Eskalationsstufe des Jobs, je Item eine Seriennummer)
---------------------------------------------------------------------------
local function equipmentFor(job)
    local list, seen = {}, {}
    local function add(name)
        local item = LawLogic.EquipmentItem(name, C.Equipment.Aliases)
        if item and not seen[item] and RM.SafeExport('rm_core_bridge', 'ItemExists', false, item) then
            seen[item] = true
            list[#list + 1] = item
        end
    end
    for _, n in ipairs(C.Equipment.Base) do add(n) end
    for _, n in ipairs(RM.SafeExport('rm_job_creator', 'GetEscalationEquipment', {}, job) or {}) do add(n) end
    return list
end

local function itemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return d and d.label or item
end

--- Nimmt ausgegebene Ausruestung aus dem Inventar zurueck. filterJob optional. Rueckgabe: zurueck, fehlend
local function reclaim(src, cid, filterJob, status)
    local rows = MySQL.query.await("SELECT id, item, serial, job FROM rm_law_equipment WHERE cid = ? AND status = 'issued'", { cid }) or {}
    local back, missing = {}, {}
    for _, r in ipairs(rows) do
        if not filterJob or r.job == filterJob then
            local slots = RM.Bridge.SearchItems(src, 'slots', r.item, { rm_issued = r.serial })
            local slot = type(slots) == 'table' and slots[1] and slots[1].slot
            if slot and RM.Bridge.RemoveItem(src, r.item, 1, nil, slot, 'law_equipment_return') then
                MySQL.update.await("UPDATE rm_law_equipment SET status = ?, closed_at = ? WHERE id = ? AND status = 'issued'",
                    { status or 'returned', now(), r.id })
                back[#back + 1] = itemLabel(r.item)
            else
                missing[#missing + 1] = { id = r.id, item = r.item, label = itemLabel(r.item), serial = r.serial }
            end
        end
    end
    return back, missing
end

L.Callback('equipmentIssue', function(src)
    if not L.StationNear(src, 'armory') then return false, 'not_at_armory' end
    local ok, r, sum = L.Use(src, 'law.armory', {})
    if not ok then return false, r end
    local job = sum and sum.job
    if not job then return false, 'no_job' end
    local cid = L.Cid(src)
    return RM.WithLock('law:eq:' .. cid, function()
        local open, blocked = {}, {}
        for _, row in ipairs(MySQL.query.await("SELECT item FROM rm_law_equipment WHERE cid = ? AND status = 'issued'", { cid }) or {}) do
            open[row.item] = true
        end
        for _, row in ipairs(MySQL.query.await("SELECT item FROM rm_law_equipment WHERE cid = ? AND status = 'lost' AND closed_at > ?",
            { cid, now() - C.Equipment.LostCooldownMinutes * 60 }) or {}) do
            blocked[row.item] = true
        end
        local issued, skipped = {}, {}
        local name = L.Name(src)
        for _, item in ipairs(equipmentFor(job)) do
            local label = itemLabel(item)
            if open[item] then
                skipped[#skipped + 1] = { label = label, why = 'bereits ausgegeben' }
            elseif blocked[item] then
                skipped[#skipped + 1] = { label = label, why = 'gesperrt (als verloren gemeldet)' }
            elseif not RM.Bridge.CanCarryItem(src, item, 1) then
                skipped[#skipped + 1] = { label = label, why = 'kein Platz' }
            else
                local serial = 'EQ-' .. RM.Crypto.Token():sub(1, 12):upper()
                local id = MySQL.insert.await('INSERT INTO rm_law_equipment (cid, job, item, serial) VALUES (?, ?, ?, ?)', { cid, job, item, serial })
                local okAdd = id and RM.Bridge.AddItem(src, item, 1, {
                    rm_issued = serial, label = label .. ' (Dienst)',
                    description = ('Dienst-Ausruestung, ausgegeben an %s. Seriennummer %s.'):format(name, serial),
                }, nil, 'law_equipment_issue')
                if okAdd then
                    issued[#issued + 1] = label
                else
                    if id then MySQL.update.await('DELETE FROM rm_law_equipment WHERE id = ?', { id }) end
                    skipped[#skipped + 1] = { label = label, why = 'Ausgabe fehlgeschlagen' }
                end
            end
        end
        if #issued > 0 then L.Audit(src, 'equipment_issue', { job = job, items = issued }, 1) end
        return true, { issued = issued, skipped = skipped }
    end)
end, { rate = 3, window = 10000 })

L.Callback('equipmentReturn', function(src)
    if not L.StationNear(src, 'armory') then return false, 'not_at_armory' end
    local cid = L.Cid(src)
    return RM.WithLock('law:eq:' .. cid, function()
        local back, missing = reclaim(src, cid, nil, 'returned')
        if #back > 0 then L.Audit(src, 'equipment_return', { items = back }, 0) end
        return true, { returned = back, missing = missing }
    end)
end, { rate = 3, window = 10000 })

L.Callback('equipmentLost', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_args' end
    local cid = L.Cid(src)
    return RM.WithLock('law:eq:' .. cid, function()
        local row = MySQL.single.await("SELECT id, job, item FROM rm_law_equipment WHERE id = ? AND cid = ? AND status = 'issued'", { id, cid })
        if not row then return false, 'not_found' end
        MySQL.update.await("UPDATE rm_law_equipment SET status = 'lost', closed_at = ? WHERE id = ?", { now(), id })
        RM.SafeExport('rm_job_creator', 'AddAuditFlag', nil, cid, row.job, 'equipment_lost', { item = row.item, id = id }, 1)
        L.Audit(src, 'equipment_lost', { id = id, item = row.item }, 1)
        return true
    end)
end, { rate = 4, window = 10000 })

L.Callback('equipmentList', function(src)
    local cid = L.Cid(src)
    local rows = MySQL.query.await("SELECT id, item, serial, job, UNIX_TIMESTAMP(issued_at) AS issued FROM rm_law_equipment WHERE cid = ? AND status = 'issued' ORDER BY id", { cid }) or {}
    for _, r in ipairs(rows) do r.label = itemLabel(r.item) end
    return true, rows
end, { rate = 6, window = 10000 })

-- Aus dem Job entfernt: Dienst-Ausruestung dieses Jobs einziehen (online sofort, sonst beim Login)
AddEventHandler('rm_job_creator:memberRemoved', function(cid, jobKey)
    local src = L.SrcOf(cid)
    if not src then return end
    local back = reclaim(src, cid, jobKey, 'returned')
    if #back > 0 then RM.Notify(src, 'Deine Dienst-Ausruestung wurde eingezogen.', 'info') end
end)

L.On('loaded', function(src, cid)
    if not cid then return end
    local jobs = MySQL.query.await("SELECT DISTINCT job FROM rm_law_equipment WHERE cid = ? AND status = 'issued'", { cid }) or {}
    for _, r in ipairs(jobs) do
        if not RM.SafeExport('rm_job_creator', 'IsMember', false, src, r.job) then reclaim(src, cid, r.job, 'returned') end
    end
end)

---------------------------------------------------------------------------
-- Dienstlager je Dienststelle
---------------------------------------------------------------------------
L.On('ready', function()
    for id, st in pairs(C.Stations) do
        if st.armory then
            RM.Bridge.RegisterStash('law_armory_' .. id, { label = st.label .. ' - Waffenkammer', slots = 80, maxWeight = 500000,
                coords = st.armory, radius = 2.5, cap = 'law.armory' })
        end
        if st.evidence then
            RM.Bridge.RegisterStash('law_evidence_' .. id, { label = st.label .. ' - Asservaten', slots = 120, maxWeight = 800000,
                coords = st.evidence, radius = 2.5, cap = 'law.seize' })
        end
    end
end)

---------------------------------------------------------------------------
-- ox_inventory: Laden "SheriffArmory" (verteilt Waffen kostenlos an Gruppen) absichern
---------------------------------------------------------------------------
local function registerArmoryGuard()
    local mode = C.OxArmory and C.OxArmory.Mode
    if not mode or GetResourceState('ox_inventory') ~= 'started' then return end
    exports.ox_inventory:registerHook('buyItem', function(payload)
        if mode == 'cap' and L.Has(payload.source, 'law.armory') then return end
        RM.Notify(payload.source, 'Dienstwaffen gibt es nur ueber die Dienstausgabe (Waffenkammer).', 'info')
        return false
    end, { typeFilter = { [C.OxArmory.ShopType] = true } })
end

L.On('ready', registerArmoryGuard)
AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and L.Ready then SetTimeout(1000, registerArmoryGuard) end
end)
