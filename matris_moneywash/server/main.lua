--[[
    ================================================================
      matris_moneywash – Server
    ================================================================
    Grundprinzip (Anti-Exploit):
      * Der Client darf nur ANFRAGEN ("ich möchte Aktion X an Punkt Y starten").
      * Der Server prüft Distanz, Berechtigung, Items, Maschinenzustand und
        Cooldowns, legt eine Sitzung an und gibt dem Client nur die Darstellung
        (Skillcheck-Stufen, Progressbar, Animation) zurück.
      * Beim Abschluss prüft der Server erneut alles (inkl. Mindestdauer) und
        führt ALLE Berechnungen, Item-Vergaben, Metadata und Ruf-Änderungen selbst aus.
      * Beträge, Chancen und Timer stammen ausschließlich aus der Server-Logik.
      * Benötigt OneSync (serverseitige Ped-Koordinaten).
]]

local RESOURCE = GetCurrentResourceName()

-- ================================================================
--  Hilfsfunktionen
-- ================================================================
local function IsStarted(res) return GetResourceState(res) == 'started' end

local function DebugPrint(...)
    if Config.Debug then print('[matris_moneywash]', ...) end
end

local function Round(n) return math.floor((tonumber(n) or 0) + 0.5) end

local function Clamp(n, lo, hi)
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

local FormatMoney = Logs.FormatMoney

--- Sekunden -> "MM:SS Min." bzw. "HH:MM:SS Std."
local function FormatDuration(seconds)
    seconds = math.max(0, math.floor(seconds))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then return ('%02d:%02d:%02d Std.'):format(h, m, s) end
    return ('%02d:%02d Min.'):format(m, s)
end

local function Notify(src, msg, typ, duration)
    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Geldwäsche',
        description = msg,
        type = typ or 'inform',
        duration = duration or 6000,
    })
end

local function Roll(chancePct)
    return math.random() * 100 < (chancePct or 0)
end

-- ================================================================
--  Framework-Erkennung
-- ================================================================
local FW = Config.Framework
if FW == 'auto' then
    if IsStarted('qbx_core') then FW = 'qbox'
    elseif IsStarted('es_extended') then FW = 'esx'
    elseif IsStarted('qb-core') then FW = 'qb'
    else
        error('[matris_moneywash] Kein unterstütztes Framework gefunden (es_extended / qb-core / qbx_core). Startreihenfolge prüfen!')
    end
end

local ESX, QBCore
if FW == 'esx' then
    ESX = exports['es_extended']:getSharedObject()
elseif FW == 'qb' then
    QBCore = exports['qb-core']:GetCoreObject()
end

-- Inventar-Erkennung
local INV = Config.Inventory
local INV_RES = 'ox_inventory'
if INV == 'auto' then
    if IsStarted('ox_inventory') then INV = 'ox'
    elseif IsStarted('qb-inventory') then INV = 'qb'; INV_RES = 'qb-inventory'
    elseif IsStarted('ps-inventory') then INV = 'qb'; INV_RES = 'ps-inventory'
    elseif IsStarted('lj-inventory') then INV = 'qb'; INV_RES = 'lj-inventory'
    elseif FW == 'esx' then INV = 'esx'
    else INV = 'qb'; INV_RES = 'qb-inventory' end
elseif INV == 'qb' then
    INV_RES = IsStarted('ps-inventory') and 'ps-inventory' or (IsStarted('lj-inventory') and 'lj-inventory' or 'qb-inventory')
end

print(('[matris_moneywash] Framework: %s | Inventar: %s | Persistenz: %s'):format(FW, INV, Config.Persistence.mode))

-- ================================================================
--  Bridge: Spieler, Jobs, Geld
-- ================================================================
local Bridge = {}

function Bridge.GetPlayer(src)
    if not src or src <= 0 then return nil end
    if FW == 'esx' then return ESX.GetPlayerFromId(src) end
    if FW == 'qb' then return QBCore.Functions.GetPlayer(src) end
    return exports.qbx_core:GetPlayer(src)
end

function Bridge.GetIdentifier(src)
    local p = Bridge.GetPlayer(src)
    if not p then return nil end
    if FW == 'esx' then return p.identifier end
    return p.PlayerData.citizenid
end

function Bridge.GetCharName(src)
    local p = Bridge.GetPlayer(src)
    if not p then return GetPlayerName(src) or 'Unbekannt' end
    if FW == 'esx' then return p.getName() end
    local ci = p.PlayerData.charinfo or {}
    return ('%s %s'):format(ci.firstname or '?', ci.lastname or '?')
end

---@return table|nil { name, grade, onduty }
function Bridge.GetJob(src)
    local p = Bridge.GetPlayer(src)
    if not p then return nil end
    if FW == 'esx' then
        local j = p.job or {}
        -- ESX hat standardmäßig kein Duty-System -> onDuty fehlt = im Dienst
        return { name = j.name, grade = tonumber(j.grade) or 0, onduty = j.onDuty ~= false }
    end
    local j = p.PlayerData.job or {}
    return { name = j.name, grade = (j.grade and tonumber(j.grade.level)) or 0, onduty = j.onduty == true }
end

function Bridge.GetGang(src)
    if FW == 'esx' then return nil end
    local p = Bridge.GetPlayer(src)
    if not p or not p.PlayerData.gang then return nil end
    local g = p.PlayerData.gang
    return { name = g.name, grade = (g.grade and tonumber(g.grade.level)) or 0 }
end

function Bridge.GetCash(src)
    local p = Bridge.GetPlayer(src)
    if not p then return 0 end
    if FW == 'esx' then return p.getAccount(Config.CleanMoneyAccount.esx).money or 0 end
    return p.PlayerData.money[Config.CleanMoneyAccount.qb] or 0
end

function Bridge.RemoveCash(src, amount, reason)
    local p = Bridge.GetPlayer(src)
    if not p or amount <= 0 then return false end
    if FW == 'esx' then
        if (p.getAccount(Config.CleanMoneyAccount.esx).money or 0) < amount then return false end
        p.removeAccountMoney(Config.CleanMoneyAccount.esx, amount, reason)
        return true
    end
    return p.Functions.RemoveMoney(Config.CleanMoneyAccount.qb, amount, reason) and true or false
end

function Bridge.AddCash(src, amount, reason)
    local p = Bridge.GetPlayer(src)
    if not p or amount <= 0 then return false end
    if FW == 'esx' then
        p.addAccountMoney(Config.CleanMoneyAccount.esx, amount, reason)
        return true
    end
    return p.Functions.AddMoney(Config.CleanMoneyAccount.qb, amount, reason) and true or false
end

--- Zahlt sauberes Geld auf ein Firmenkonto ein
function Bridge.AddSocietyMoney(job, amount)
    if FW == 'esx' then
        local ok = false
        TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, function(account)
            if account then
                account.addMoney(amount)
                ok = true
            end
        end)
        return ok
    end
    if IsStarted('Renewed-Banking') then
        local ok = pcall(function() exports['Renewed-Banking']:addAccountMoney(job, amount) end)
        if ok then return true end
    end
    if IsStarted('qb-banking') then
        local ok, res = pcall(function() return exports['qb-banking']:AddMoney(job, amount, 'Firmeneinnahmen') end)
        if ok and res ~= false then return true end
    end
    if IsStarted('qb-management') then
        local ok = pcall(function() exports['qb-management']:AddMoney(job, amount) end)
        if ok then return true end
    end
    return false
end

local PoliceLookup = {}
for _, job in ipairs(Config.PoliceJobs) do PoliceLookup[job] = true end

function Bridge.IsPolice(src)
    local job = Bridge.GetJob(src)
    if not job or not PoliceLookup[job.name] then return false end
    if Config.PoliceRequireDuty and not job.onduty then return false end
    return true
end

function Bridge.GetPoliceSources()
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s and Bridge.IsPolice(s) then list[#list + 1] = s end
    end
    return list
end

function Bridge.CountPolice()
    return #Bridge.GetPoliceSources()
end

function Bridge.GetSourceByIdentifier(identifier)
    if not identifier then return nil end
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s and Bridge.GetIdentifier(s) == identifier then return s end
    end
    return nil
end

function Bridge.RegisterUsable(item, cb)
    if FW == 'esx' then
        ESX.RegisterUsableItem(item, function(src) cb(src) end)
    elseif FW == 'qb' then
        QBCore.Functions.CreateUseableItem(item, function(src) cb(src) end)
    else
        exports.qbx_core:CreateUseableItem(item, function(src) cb(src) end)
    end
end

-- Log-Resolver bereitstellen (Charaktername / Identifier im Discord-Log)
Logs.CharNameResolver = Bridge.GetCharName
Logs.IdentifierResolver = Bridge.GetIdentifier

-- ================================================================
--  Bridge: Inventar
-- ================================================================
local Inv = {}
Inv.supportsMeta = INV ~= 'esx'

local function QBItems(src, item)
    local ok, res = pcall(function() return exports[INV_RES]:GetItemsByName(src, item) end)
    if ok and type(res) == 'table' then return res end
    local p = Bridge.GetPlayer(src)
    if p and p.Functions.GetItemsByName then return p.Functions.GetItemsByName(item) or {} end
    return {}
end

function Inv.Count(src, item)
    if INV == 'ox' then
        return exports.ox_inventory:GetItemCount(src, item) or 0
    elseif INV == 'qb' then
        local total = 0
        for _, it in pairs(QBItems(src, item)) do total = total + (it.amount or it.count or 0) end
        return total
    end
    local p = Bridge.GetPlayer(src)
    local it = p and p.getInventoryItem(item)
    return it and it.count or 0
end

function Inv.CanCarry(src, item, count, meta)
    if INV == 'ox' then
        return exports.ox_inventory:CanCarryItem(src, item, count, meta) and true or false
    elseif INV == 'qb' then
        local ok, res = pcall(function() return exports[INV_RES]:CanAddItem(src, item, count) end)
        if ok then return res ~= false end
        return true
    end
    local p = Bridge.GetPlayer(src)
    return p and p.canCarryItem(item, count) or false
end

function Inv.Add(src, item, count, meta)
    if count <= 0 then return false end
    if INV == 'ox' then
        local ok = exports.ox_inventory:AddItem(src, item, count, meta)
        return ok and true or false
    elseif INV == 'qb' then
        local ok, res = pcall(function() return exports[INV_RES]:AddItem(src, item, count, false, meta, 'matris_moneywash') end)
        if not ok then
            local p = Bridge.GetPlayer(src)
            res = p and p.Functions.AddItem(item, count, false, meta) or false
        end
        if res and FW == 'qb' and QBCore.Shared.Items[item] then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add', count)
        end
        return res and true or false
    end
    local p = Bridge.GetPlayer(src)
    if not p or not p.canCarryItem(item, count) then return false end
    p.addInventoryItem(item, count)
    return true
end

function Inv.Remove(src, item, count, slot)
    if count <= 0 then return false end
    if INV == 'ox' then
        return exports.ox_inventory:RemoveItem(src, item, count, nil, slot) and true or false
    elseif INV == 'qb' then
        local ok, res = pcall(function() return exports[INV_RES]:RemoveItem(src, item, count, slot, 'matris_moneywash') end)
        if not ok then
            local p = Bridge.GetPlayer(src)
            res = p and p.Functions.RemoveItem(item, count, slot) or false
        end
        if res and FW == 'qb' and QBCore.Shared.Items[item] then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'remove', count)
        end
        return res and true or false
    end
    local p = Bridge.GetPlayer(src)
    if not p or Inv.Count(src, item) < count then return false end
    p.removeInventoryItem(item, count)
    return true
end

--- Liefert alle Slots eines Items mit Metadata
---@return table { {slot, count, metadata}, ... }
function Inv.GetSlots(src, item)
    local out = {}
    if INV == 'ox' then
        local slots = exports.ox_inventory:Search(src, 'slots', item) or {}
        for _, s in pairs(slots) do
            out[#out + 1] = { slot = s.slot, count = s.count or 1, metadata = s.metadata or {} }
        end
    elseif INV == 'qb' then
        for _, it in pairs(QBItems(src, item)) do
            out[#out + 1] = { slot = it.slot, count = it.amount or it.count or 1, metadata = it.info or it.metadata or {} }
        end
    end
    return out
end

-- ================================================================
--  Wert-Items (Items mit Geldwert in der Metadata)
--  Bei Inventaren ohne Metadata (ESX-Standard) entspricht 1 Stück = 1 $
-- ================================================================
local VI = {}

function VI.List(src, item, key)
    key = key or 'value'
    local list = {}
    if not Inv.supportsMeta then
        local c = Inv.Count(src, item)
        if c > 0 then list[1] = { slot = 0, value = c, count = 1, meta = {} } end
        return list
    end
    for _, s in ipairs(Inv.GetSlots(src, item)) do
        local v = math.floor(tonumber(s.metadata[key]) or 0)
        if v > 0 then
            list[#list + 1] = { slot = s.slot, value = v, count = s.count, meta = s.metadata }
        end
    end
    table.sort(list, function(a, b) return a.value > b.value end)
    return list
end

function VI.Total(src, item, key)
    local total = 0
    for _, e in ipairs(VI.List(src, item, key)) do total = total + e.value * e.count end
    return total
end

function VI.Find(src, item, slot, key)
    slot = math.floor(tonumber(slot) or -1)
    for _, e in ipairs(VI.List(src, item, key)) do
        if e.slot == slot then return e end
    end
    return nil
end

function VI.Take(src, item, entry)
    if not Inv.supportsMeta then return Inv.Remove(src, item, entry.value) end
    return Inv.Remove(src, item, 1, entry.slot)
end

function VI.CanGive(src, item, value, meta)
    if not Inv.supportsMeta then return Inv.CanCarry(src, item, value) end
    return Inv.CanCarry(src, item, 1, meta)
end

function VI.Give(src, item, value, meta, key)
    value = math.floor(value)
    if value <= 0 then return true end
    if not Inv.supportsMeta then return Inv.Add(src, item, value) end
    meta = meta or {}
    meta[key or 'value'] = value
    return Inv.Add(src, item, 1, meta)
end

-- ================================================================
--  Schwarzgeld
-- ================================================================
local Dirty = {}
local DIRTY_MODE = Config.DirtyMoney.mode
if DIRTY_MODE == 'auto' then DIRTY_MODE = (FW == 'esx') and 'account' or 'markedbills' end

function Dirty.Get(src)
    if DIRTY_MODE == 'account' then
        local p = Bridge.GetPlayer(src)
        local acc = p and p.getAccount(Config.DirtyMoney.accountName)
        return acc and acc.money or 0
    elseif DIRTY_MODE == 'item' then
        return Inv.Count(src, Config.DirtyMoney.itemName)
    end
    return VI.Total(src, Config.DirtyMoney.markedBillsItem, Config.DirtyMoney.worthKey)
end

function Dirty.Remove(src, amount)
    amount = math.floor(amount)
    if amount <= 0 or Dirty.Get(src) < amount then return false end
    if DIRTY_MODE == 'account' then
        Bridge.GetPlayer(src).removeAccountMoney(Config.DirtyMoney.accountName, amount, 'Geldwäsche')
        return true
    elseif DIRTY_MODE == 'item' then
        return Inv.Remove(src, Config.DirtyMoney.itemName, amount)
    end
    -- markedbills: Bündel entfernen, bis der Betrag gedeckt ist, Wechselgeld zurückgeben
    local item, key = Config.DirtyMoney.markedBillsItem, Config.DirtyMoney.worthKey
    local entries = VI.List(src, item, key)
    table.sort(entries, function(a, b) return a.value < b.value end)
    local removed = 0
    for _, e in ipairs(entries) do
        for _ = 1, e.count do
            if removed >= amount then break end
            if VI.Take(src, item, e) then removed = removed + e.value end
        end
        if removed >= amount then break end
    end
    if removed < amount then
        -- sollte nie passieren – sicherheitshalber zurückgeben
        if removed > 0 then VI.Give(src, item, removed, {}, key) end
        return false
    end
    if removed > amount then VI.Give(src, item, removed - amount, {}, key) end
    return true
end

function Dirty.Add(src, amount)
    amount = math.floor(amount)
    if amount <= 0 then return true end
    if DIRTY_MODE == 'account' then
        Bridge.GetPlayer(src).addAccountMoney(Config.DirtyMoney.accountName, amount, 'Geldwäsche')
        return true
    elseif DIRTY_MODE == 'item' then
        return Inv.Add(src, Config.DirtyMoney.itemName, amount)
    end
    return VI.Give(src, Config.DirtyMoney.markedBillsItem, amount, {}, Config.DirtyMoney.worthKey)
end

-- ================================================================
--  Persistenz (oxmysql oder JSON)
-- ================================================================
local Storage = {
    data = { machines = {}, reputation = {}, business = {}, informants = {}, daily = {} },
    dirty = false,
}
local USE_SQL = Config.Persistence.mode == 'oxmysql'
local SQL_TABLE = 'matris_moneywash'

local function SqlAwait(query, params)
    local p = promise.new()
    exports.oxmysql:query(query, params or {}, function(result) p:resolve(result) end)
    return Citizen.Await(p)
end

local function SqlAsync(query, params)
    exports.oxmysql:query(query, params or {}, function() end)
end

local function WriteJson()
    local ok = SaveResourceFile(RESOURCE, Config.Persistence.jsonFile, json.encode(Storage.data), -1)
    if not ok then print('[matris_moneywash] FEHLER: JSON-Datei konnte nicht gespeichert werden!') end
    Storage.dirty = false
end

local jsonSaveScheduled = false
local function ScheduleJsonSave()
    Storage.dirty = true
    if jsonSaveScheduled then return end
    jsonSaveScheduled = true
    SetTimeout(2000, function()
        jsonSaveScheduled = false
        WriteJson()
    end)
end

function Storage.Set(bucket, id, value)
    Storage.data[bucket] = Storage.data[bucket] or {}
    Storage.data[bucket][id] = value
    if USE_SQL then
        SqlAsync(('INSERT INTO `%s` (`bucket`, `id`, `data`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `data` = VALUES(`data`)'):format(SQL_TABLE),
            { bucket, id, json.encode(value) })
    else
        ScheduleJsonSave()
    end
end

function Storage.Delete(bucket, id)
    if Storage.data[bucket] then Storage.data[bucket][id] = nil end
    if USE_SQL then
        SqlAsync(('DELETE FROM `%s` WHERE `bucket` = ? AND `id` = ?'):format(SQL_TABLE), { bucket, id })
    else
        ScheduleJsonSave()
    end
end

function Storage.Load()
    if USE_SQL then
        if not IsStarted('oxmysql') then
            error('[matris_moneywash] Config.Persistence.mode = "oxmysql", aber oxmysql läuft nicht!')
        end
        SqlAwait(([[
            CREATE TABLE IF NOT EXISTS `%s` (
                `bucket` VARCHAR(32) NOT NULL,
                `id` VARCHAR(128) NOT NULL,
                `data` LONGTEXT NOT NULL,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`bucket`, `id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]]):format(SQL_TABLE))
        local rows = SqlAwait(('SELECT `bucket`, `id`, `data` FROM `%s`'):format(SQL_TABLE)) or {}
        for _, row in ipairs(rows) do
            Storage.data[row.bucket] = Storage.data[row.bucket] or {}
            local ok, decoded = pcall(json.decode, row.data)
            if ok and decoded then Storage.data[row.bucket][row.id] = decoded end
        end
        print(('[matris_moneywash] %d Datensätze aus der Datenbank geladen.'):format(#rows))
    else
        local raw = LoadResourceFile(RESOURCE, Config.Persistence.jsonFile)
        if raw and raw ~= '' then
            local ok, decoded = pcall(json.decode, raw)
            if ok and type(decoded) == 'table' then
                for bucket, entries in pairs(decoded) do Storage.data[bucket] = entries end
                print('[matris_moneywash] Daten aus JSON-Datei geladen.')
            else
                print('[matris_moneywash] WARNUNG: JSON-Datei beschädigt – starte mit leeren Daten.')
            end
        end
    end
    for _, b in ipairs({ 'machines', 'reputation', 'business', 'informants', 'daily' }) do
        Storage.data[b] = Storage.data[b] or {}
    end
end

-- ================================================================
--  Standorte, Punkte & Maschinen
-- ================================================================
local LocById = {}
local BizById = {}
local Points = {}     -- [key] = { type, loc, coords, index }
local Machines = {}   -- [key] = Zustand (nur Waschmaschinen)

for _, loc in ipairs(Config.Locations) do
    LocById[loc.id] = loc
    for i, w in ipairs(loc.washers or {}) do
        Points[('%s:washer:%d'):format(loc.id, i)] = { type = 'washer', loc = loc, coords = w.coords, index = i }
    end
    for i, d in ipairs(loc.dryers or {}) do
        Points[('%s:dryer:%d'):format(loc.id, i)] = { type = 'dryer', loc = loc, coords = d.coords, index = i }
    end
    for i, t in ipairs(loc.tables or {}) do
        Points[('%s:table:%d'):format(loc.id, i)] = { type = 'table', loc = loc, coords = t.coords, index = i }
    end
end
for _, biz in ipairs(Config.Businesses) do BizById[biz.id] = biz end

local function NewMachineState()
    return {
        state = 'idle',
        durability = Config.Maintenance.startDurability,
        detergent = Config.Maintenance.startDetergent,
    }
end

local function OwnerTag(identifier)
    if not identifier then return nil end
    return tostring(GetHashKey(identifier))
end

--- Verteilt den öffentlichen Maschinenstatus an alle Clients (für Target-Optionen)
local function SyncMachine(key)
    local m = Machines[key]
    GlobalState[('mw:%s'):format(key)] = {
        s = m.state,
        o = m.ownerTag,
        dur = m.durability,
        det = m.detergent,
    }
end

local function SaveMachine(key)
    local m = Machines[key]
    Storage.Set('machines', key, {
        state = m.state, durability = m.durability, detergent = m.detergent,
        owner = m.owner, ownerName = m.ownerName, ownerTag = m.ownerTag,
        amount = m.amount, gross = m.gross, startedAt = m.startedAt, finishAt = m.finishAt,
        clothes = m.clothes,
    })
    SyncMachine(key)
end

local function ResetMachine(key)
    local m = Machines[key]
    m.state = 'idle'
    m.owner, m.ownerName, m.ownerTag = nil, nil, nil
    m.amount, m.gross, m.startedAt, m.finishAt, m.clothes = nil, nil, nil, nil, nil
    m.reservedBy, m.reservedUntil = nil, nil
    SaveMachine(key)
end

-- ================================================================
--  Ruf
-- ================================================================
local function GetRepByIdentifier(identifier)
    local r = identifier and Storage.data.reputation[identifier]
    return r and r.rep or 0, r and r.total or 0
end

local function GetRep(src)
    return GetRepByIdentifier(Bridge.GetIdentifier(src))
end

local function AddRepByIdentifier(identifier, delta, washed)
    if not identifier then return end
    local r = Storage.data.reputation[identifier] or { rep = 0, total = 0 }
    r.rep = math.max(0, (r.rep or 0) + delta)
    r.total = (r.total or 0) + (washed or 0)
    Storage.Set('reputation', identifier, r)
end

local function AddRep(src, delta, washed)
    AddRepByIdentifier(Bridge.GetIdentifier(src), delta, washed)
end

-- ================================================================
--  Berechtigungen
-- ================================================================
local function HasJobOrGang(src, list)
    if not list then return true end
    local job = Bridge.GetJob(src)
    if job and list[job.name] and job.grade >= list[job.name] then return true, job end
    local gang = Bridge.GetGang(src)
    if gang and list[gang.name] and gang.grade >= list[gang.name] then return true, gang end
    return false
end

local function CheckLocationAccess(src, loc)
    local req = loc.requirements
    if not req then return true end
    if req.jobs and not HasJobOrGang(src, req.jobs) then
        return false, 'Du hast hier nichts zu suchen.'
    end
    if req.item and Inv.Count(src, req.item) < 1 then
        return false, 'Dir fehlt der Zugang (Schlüssel / Keycard).'
    end
    if req.minReputation and GetRep(src) < req.minReputation then
        return false, ('Man kennt dich hier nicht. Benötigter Ruf: %d.'):format(req.minReputation)
    end
    return true
end

local function CheckPolice(minPolice)
    local need = minPolice or Config.MinPolice
    if need <= 0 then return true end
    if Bridge.CountPolice() < need then
        return false, 'Gerade ist es zu ruhig in der Stadt – komm später wieder.'
    end
    return true
end

-- ================================================================
--  Sicherheit: Cooldowns, Spam-Schutz, Distanz
-- ================================================================
local LastAction, CallLog, BlockedUntil = {}, {}, {}

local function Exploit(src, reason, extra)
    Logs.Send('exploit', 'Exploit-Verdacht: ' .. reason, src, extra, 'exploit')
end

---@return boolean ok, string|nil message
local function Guard(src, skipCooldown)
    local now = GetGameTimer()
    local sec = Config.Security
    if BlockedUntil[src] and now < BlockedUntil[src] then
        return false, 'Bitte warte einen Moment.'
    end
    local cl = CallLog[src]
    if not cl or now - cl.start > sec.spamWindowSeconds * 1000 then
        cl = { start = now, count = 0 }
        CallLog[src] = cl
    end
    cl.count = cl.count + 1
    if cl.count > sec.spamMaxCalls then
        BlockedUntil[src] = now + sec.spamBlockSeconds * 1000
        Exploit(src, 'Event-Spam', { ['Aufrufe'] = cl.count, ['Zeitfenster'] = sec.spamWindowSeconds .. ' s' })
        if sec.kickOnSpam then DropPlayer(src, 'matris_moneywash: Event-Spam erkannt') end
        return false, 'Zu viele Anfragen – du wurdest kurz gesperrt.'
    end
    if not skipCooldown then
        if LastAction[src] and now - LastAction[src] < sec.actionCooldownMs then
            return false, 'Nicht so hastig.'
        end
        LastAction[src] = now
    end
    return true
end

local function PedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function DistanceTo(src, coords)
    local pc = PedCoords(src)
    if not pc then return 99999.0 end
    return #(pc - vector3(coords.x, coords.y, coords.z))
end

-- ================================================================
--  Statuseffekte (Farbpatrone / Waschmittelgeruch)
-- ================================================================
local DyeUntil, SmellUntil = {}, {}

local function SetDye(src, seconds)
    local untilTs = os.time() + seconds
    DyeUntil[src] = untilTs
    Player(src).state:set('mw_dye', true, true)
    SetTimeout(seconds * 1000 + 500, function()
        if DyeUntil[src] and os.time() >= DyeUntil[src] then
            DyeUntil[src] = nil
            if GetPlayerPed(src) ~= 0 then Player(src).state:set('mw_dye', false, true) end
        end
    end)
end

local function SetSmell(src, untilTs)
    if untilTs <= os.time() then return end
    if SmellUntil[src] and SmellUntil[src] >= untilTs then return end
    SmellUntil[src] = untilTs
    Player(src).state:set('mw_smell', true, true)
    SetTimeout((untilTs - os.time()) * 1000 + 500, function()
        if SmellUntil[src] and os.time() >= SmellUntil[src] then
            SmellUntil[src] = nil
            if GetPlayerPed(src) ~= 0 then Player(src).state:set('mw_smell', false, true) end
        end
    end)
end

-- ================================================================
--  Dispatch & Informanten
-- ================================================================
local Alerts, AlertCounter = {}, 0

local function InformantActive(identifier)
    local exp = identifier and Storage.data.informants[identifier]
    return exp and exp > os.time()
end

local function WarnInformants(alertId)
    local alert = Alerts[alertId]
    if not alert or alert.warned then return end
    alert.warned = true
    local warnedCount = 0
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        local ident = s and Bridge.GetIdentifier(s)
        if ident and InformantActive(ident) and not Bridge.IsPolice(s) then
            local involved = true
            if Config.Informant.onlyInvolved then
                involved = false
                for key, m in pairs(Machines) do
                    if m.owner == ident and Points[key].loc.id == alert.locId then involved = true break end
                end
            end
            if involved then
                warnedCount = warnedCount + 1
                Config.SendPhoneMessage(s, Config.Informant.sender,
                    ('Psst... die Cops rücken aus. Einsatz "%s" im Bereich %s wurde gerade angenommen. Mach dich unsichtbar.')
                    :format(alert.title, alert.area))
            end
        end
    end
    if warnedCount > 0 then
        Logs.Send('misc', 'Informanten haben gewarnt', nil, {
            ['Einsatz'] = alert.title, ['Bereich'] = alert.area, ['Gewarnte Spieler'] = warnedCount,
        }, 'warning')
    end
end

---@param vague boolean true = großer Radius (Stromverbrauch), false = Passanten-Meldung
local function SendDispatch(loc, coords, title, message, vague)
    local police = Bridge.GetPoliceSources()
    if #police == 0 then return end
    local radius = vague and Config.Dispatch.vagueRadius or Config.Dispatch.exactRadius
    local angle = math.random() * math.pi * 2
    local dist = math.random() * radius * 0.8
    local blipCoords = vector3(coords.x + math.cos(angle) * dist, coords.y + math.sin(angle) * dist, coords.z)

    AlertCounter = AlertCounter + 1
    local id = AlertCounter
    Alerts[id] = {
        locId = loc.id, area = loc.area or loc.label, title = title,
        coords = blipCoords, expires = os.time() + Config.Dispatch.alertSeconds, accepted = false,
    }

    Logs.Send('police', 'Dispatch ausgelöst', nil, {
        ['Titel'] = title, ['Standort'] = loc.label, ['Bereich'] = loc.area or '-', ['Art'] = vague and 'vage' or 'genau',
    }, 'police')

    if Config.Dispatch.system == 'custom' then
        local ok, err = pcall(Config.CustomDispatch, {
            coords = blipCoords, title = title, message = message, code = '10-90', location = loc.area or loc.label,
        })
        if not ok then print('[matris_moneywash] CustomDispatch-Fehler: ' .. tostring(err)) end
        SetTimeout(Config.Dispatch.customAcceptDelay * 1000, function() WarnInformants(id) end)
        return
    end

    for _, p in ipairs(police) do
        TriggerClientEvent('matris_moneywash:client:policeAlert', p, {
            id = id, coords = blipCoords, radius = radius, title = title, message = message,
            seconds = Config.Dispatch.alertSeconds,
        })
    end
end

RegisterNetEvent('matris_moneywash:server:acceptAlert', function(alertId)
    local src = source
    if not Guard(src, true) then return end
    if not Bridge.IsPolice(src) then
        Exploit(src, 'Dispatch-Annahme ohne Polizeijob')
        return
    end
    local alert = Alerts[tonumber(alertId) or -1]
    if not alert or alert.accepted or alert.expires < os.time() then
        Notify(src, 'Dieser Einsatz ist nicht mehr verfügbar.', 'error')
        return
    end
    alert.accepted = true
    local name = Bridge.GetCharName(src)
    for _, p in ipairs(Bridge.GetPoliceSources()) do
        Notify(p, ('%s hat den Einsatz "%s" übernommen.'):format(name, alert.title), 'inform')
        TriggerClientEvent('matris_moneywash:client:alertAccepted', p, alertId, p == src)
    end
    Logs.Send('police', 'Dispatch angenommen', src, { ['Einsatz'] = alert.title, ['Bereich'] = alert.area }, 'police')
    WarnInformants(alertId)
end)

-- ================================================================
--  Schadens- & Risikoberechnung (ausschließlich serverseitig)
-- ================================================================
local function CalcDamagePct(fails, amount, loc, durability)
    local d = Config.Damage
    local pct = math.random(d.baseMinPct, d.baseMaxPct) + fails * d.perFailPct
    if amount and loc and amount > loc.safeLoad then
        local over = (amount - loc.safeLoad) / math.max(1, loc.maxLoad - loc.safeLoad)
        pct = pct + d.overloadPct * math.min(1, over)
    end
    if durability then
        pct = pct + d.wearPct * (1 - Clamp(durability, 0, 100) / 100)
    end
    return Clamp(pct, 0, d.maxPct)
end

local function CalcDyeChance(fails, amount, loc)
    local c = Config.DyePack
    local chance = fails * c.perFailChance
    if amount > loc.safeLoad then
        local over = (amount - loc.safeLoad) / math.max(1, loc.maxLoad - loc.safeLoad)
        chance = chance + c.baseChance + c.overloadChance * math.min(1, over)
    end
    return Clamp(chance, 0, 95)
end

local function CalcWashSeconds(amount, loc)
    local minM, maxM = loc.washMinutes[1], loc.washMinutes[2]
    local frac = Clamp(amount / math.max(1, loc.maxLoad), 0, 1)
    return math.floor((minM + (maxM - minM) * frac) * 60)
end

local function GiveScraps(src, value, locLabel)
    if value <= 0 then return end
    -- Vorhandene Schnipsel zu einem Stapel zusammenfassen (hält das Inventar übersichtlich)
    if Inv.supportsMeta then
        local existing = VI.List(src, Config.Items.scraps)[1]
        if existing and VI.Take(src, Config.Items.scraps, existing) then value = value + existing.value end
    end
    VI.Give(src, Config.Items.scraps, value, {
        description = ('Zerfetzte, wertlose Geldscheine (ursprünglich %s). Ein Chemiker könnte etwas retten.'):format(FormatMoney(value)),
        location = locLabel,
    })
end

local function FindClothes(src)
    for _, item in ipairs(Config.Clothes.items) do
        if Inv.Count(src, item) >= Config.Clothes.amount then return item end
    end
    return nil
end

-- ================================================================
--  Fake-Quittungen
-- ================================================================
local function GenerateReceipts(src, biz, total)
    local count = Clamp(math.ceil(total / 10000), 1, biz.maxReceipts or 3)
    local employee = Bridge.GetCharName(src)
    local remaining = total
    local given = 0
    for i = 1, count do
        local part
        if i == count then
            part = remaining
        else
            part = math.floor((total / count) * (0.75 + math.random() * 0.5) / 50) * 50
            part = Clamp(part, 50, remaining - 50 * (count - i))
        end
        remaining = remaining - part
        local template = biz.receipts[math.random(#biz.receipts)]
        local invoiceNo = ('%s-%s-%05d'):format(biz.invoicePrefix or 'RE', os.date('%Y'), math.random(0, 99999))
        local date = os.date('%d.%m.%Y %H:%M')
        local meta = {
            label = ('Rechnung: %s'):format(template),
            description = ('%s – %s\nRechnungs-Nr.: %s\nDatum: %s\nAussteller: %s (%s)')
                :format(template, FormatMoney(part), invoiceNo, date, biz.label, employee),
            position = template,
            amount = part,
            date = date,
            issuer = biz.label,
            employee = employee,
            invoice = invoiceNo,
            business = biz.id,
        }
        if Inv.supportsMeta then
            if Inv.Add(src, Config.Items.receipt, 1, meta) then given = given + 1 end
        elseif i == 1 then
            if Inv.Add(src, Config.Items.receipt, 1) then given = given + 1 end
        end
    end
    return given, count
end

-- ================================================================
--  Aktionen (Begin = Prüfung, Finish = Ausführung)
-- ================================================================
local Actions = {}

local function GetWasher(key)
    local point = Points[key]
    if not point or point.type ~= 'washer' then return nil end
    return point, Machines[key]
end

-- 1) Schwarzgeld sortieren --------------------------------------
Actions.sort = {
    step = 'sort',
    begin = function(src, args)
        local loc = LocById[args.loc]
        local point = loc and Points[('%s:table:%s'):format(loc.id, tonumber(args.idx) or 0)]
        if not point then return false, 'Ungültiger Arbeitsplatz.' end
        local ok, msg = CheckLocationAccess(src, loc)
        if not ok then return false, msg end
        ok, msg = CheckPolice(loc.minPolice)
        if not ok then return false, msg end
        local amount = math.floor(tonumber(args.amount) or 0)
        if amount < loc.minLoad or amount > loc.maxLoad then
            return false, ('Betrag muss zwischen %s und %s liegen.'):format(FormatMoney(loc.minLoad), FormatMoney(loc.maxLoad))
        end
        if Dirty.Get(src) < amount then return false, 'Du hast nicht genug Schwarzgeld dabei.' end
        if not VI.CanGive(src, Config.Items.prepared, amount, {}) then return false, 'Du kannst nicht mehr tragen.' end
        return true, { coords = point.coords, loc = loc.id, amount = amount }
    end,
    finish = function(src, ctx, fails)
        local loc = LocById[ctx.loc]
        local amount = ctx.amount
        if not Dirty.Remove(src, amount) then return false, 'Das Schwarzgeld ist plötzlich weg...', 'error' end
        local pct = CalcDamagePct(fails, nil, nil, nil)
        local damage = math.floor(amount * pct / 100)
        local prepared = amount - damage
        local okGive = VI.Give(src, Config.Items.prepared, prepared, {
            description = ('Sortiertes, geglättetes Schwarzgeld: %s'):format(FormatMoney(prepared)),
            sortedBy = Bridge.GetCharName(src),
            location = loc.label,
        })
        if not okGive then
            Dirty.Add(src, amount)
            return false, 'Dein Inventar ist voll.', 'error'
        end
        GiveScraps(src, damage, loc.label)
        Logs.Send('wash', 'Schritt 1: Schwarzgeld sortiert', src, {
            ['Standort'] = loc.label, ['Betrag'] = FormatMoney(amount), ['Ausschuss'] = FormatMoney(damage) .. (' (%d%%)'):format(Round(pct)),
            ['Fehlversuche'] = fails,
        }, 'info')
        if damage > 0 then
            return true, ('%s sortiert. %s sind beim Sortieren zerrissen.'):format(FormatMoney(prepared), FormatMoney(damage)), 'warning'
        end
        return true, ('%s sauber sortiert und vorbereitet.'):format(FormatMoney(prepared)), 'success'
    end,
}

-- 2) Geld in die Waschmaschine einwerfen ------------------------
Actions.load = {
    step = 'load',
    begin = function(src, args)
        local point, m = GetWasher(args.key)
        if not point then return false, 'Ungültige Maschine.' end
        local loc = point.loc
        local ok, msg = CheckLocationAccess(src, loc)
        if not ok then return false, msg end
        ok, msg = CheckPolice(loc.minPolice)
        if not ok then return false, msg end
        if m.state ~= 'idle' then return false, 'Diese Maschine ist belegt.' end
        if m.reservedBy and m.reservedBy ~= src and (m.reservedUntil or 0) > os.time() then
            return false, 'Jemand anderes benutzt gerade diese Maschine.'
        end
        if m.durability < Config.Maintenance.brokenBelow then return false, 'Die Maschine ist defekt und muss repariert werden.' end
        if m.detergent <= 0 then return false, 'Kein Waschmittel mehr in der Maschine.' end
        local entry = VI.Find(src, Config.Items.prepared, args.slot)
        if not entry then return false, 'Du hast kein vorbereitetes Geld ausgewählt.' end
        if entry.value < loc.minLoad then return false, ('Mindestens %s pro Ladung.'):format(FormatMoney(loc.minLoad)) end
        if entry.value > loc.maxLoad then return false, ('Diese Maschine schafft maximal %s pro Ladung.'):format(FormatMoney(loc.maxLoad)) end
        m.reservedBy, m.reservedUntil = src, os.time() + Config.Security.sessionTimeoutSeconds
        return true, { coords = point.coords, key = args.key, slot = entry.slot, value = entry.value }
    end,
    finish = function(src, ctx, fails)
        local point, m = GetWasher(ctx.key)
        local loc = point.loc
        if m.state ~= 'idle' or m.reservedBy ~= src then return false, 'Die Maschine ist inzwischen belegt.', 'error' end
        m.reservedBy, m.reservedUntil = nil, nil
        local entry = VI.Find(src, Config.Items.prepared, ctx.slot)
        if not entry or entry.value ~= ctx.value then
            Exploit(src, 'Wert-Item zwischen Start und Abschluss verändert', { ['Maschine'] = ctx.key })
            return false, 'Das vorbereitete Geld ist nicht mehr da.', 'error'
        end
        if not VI.Take(src, Config.Items.prepared, entry) then return false, 'Fehler beim Entnehmen.', 'error' end

        local identifier = Bridge.GetIdentifier(src)
        local amount = entry.value

        -- Tarnung: Kleidung mitwaschen
        local clothesItem
        if loc.public then
            local item = FindClothes(src)
            if item and Inv.Remove(src, item, Config.Clothes.amount) then clothesItem = item end
        end

        -- Schlüssel verbrauchen?
        if loc.requirements and loc.requirements.item and loc.requirements.removeItem then
            Inv.Remove(src, loc.requirements.item, 1)
        end

        -- Wartung: Waschmittel & Abnutzung
        m.detergent = math.max(0, m.detergent - 1)
        m.durability = math.max(0, m.durability - math.random(Config.Maintenance.wearPerLoad[1], Config.Maintenance.wearPerLoad[2]))

        -- Farbpatrone?
        local dyeChance = CalcDyeChance(fails, amount, loc)
        if Roll(dyeChance) then
            VI.Give(src, Config.Items.dyed, amount, {
                description = ('Mit roter Farbe markierte Geldscheine (%s). Wertlos, solange die Markierung nicht neutralisiert wird.'):format(FormatMoney(amount)),
                location = loc.label,
            })
            if clothesItem then Inv.Add(src, clothesItem, Config.Clothes.amount) end
            SetDye(src, Config.DyePack.debuffSeconds)
            AddRep(src, -Config.Reputation.lossDyePack, 0)
            TriggerClientEvent('matris_moneywash:client:dyeExplosion', -1, point.coords)
            SaveMachine(ctx.key)
            Logs.Send('wash', 'Farbpatrone explodiert!', src, {
                ['Standort'] = loc.label, ['Betrag'] = FormatMoney(amount), ['Chance'] = ('%d%%'):format(Round(dyeChance)), ['Fehlversuche'] = fails,
            }, 'danger')
            if Roll(50) then
                SendDispatch(loc, point.coords, 'Knall & roter Rauch', 'Anwohner melden einen Knall und roten Rauch aus einem Gebäude.', false)
            end
            return true, 'Eine versteckte Farbpatrone ist explodiert! Das Geld ist markiert und du bist voller Farbe.', 'error'
        end

        -- Ausschuss im Waschgang
        local pct = CalcDamagePct(fails, amount, loc, m.durability)
        local damage = math.floor(amount * pct / 100)
        local net = amount - damage
        GiveScraps(src, damage, loc.label)

        local seconds = CalcWashSeconds(amount, loc)
        m.state = 'washing'
        m.owner = identifier
        m.ownerName = Bridge.GetCharName(src)
        m.ownerTag = OwnerTag(identifier)
        m.amount = net
        m.gross = amount
        m.startedAt = os.time()
        m.finishAt = os.time() + seconds
        m.clothes = clothesItem and { item = clothesItem, count = Config.Clothes.amount } or nil
        SaveMachine(ctx.key)

        -- Verdacht durch Passanten (öffentlicher Waschsalon)
        if loc.public and loc.suspicion then
            local chance = loc.suspicion.base + (clothesItem and 0 or loc.suspicion.noClothes)
                + loc.suspicion.perSafeLoad * (amount / math.max(1, loc.safeLoad))
            if Roll(chance) then
                SendDispatch(loc, point.coords, 'Verdächtige Person im Waschsalon',
                    ('Passanten melden eine Person, die Bargeld in eine Waschmaschine stopft (%s).'):format(loc.label), false)
            end
        end

        -- Stromausfall / Hitze-Signatur bei hohen Beträgen
        if Config.PowerSurge.enabled and amount >= Config.PowerSurge.threshold then
            TriggerClientEvent('matris_moneywash:client:powerFlicker', -1, point.coords, Config.PowerSurge.flickerRadius, Config.PowerSurge.flickerSeconds)
            if Roll(Config.PowerSurge.dispatchChance) then
                SendDispatch(loc, point.coords, 'Verdächtiger Stromverbrauch',
                    ('Verdächtiger Stromverbrauch im Bereich %s.'):format(loc.area or 'Los Santos'), true)
            end
        end

        Logs.Send('wash', 'Schritt 2: Waschgang gestartet', src, {
            ['Standort'] = loc.label, ['Maschine'] = ctx.key, ['Betrag'] = FormatMoney(amount),
            ['Ausschuss'] = FormatMoney(damage), ['Dauer'] = FormatDuration(seconds),
            ['Tarnung (Kleidung)'] = clothesItem and 'ja' or 'nein', ['Fehlversuche'] = fails,
        }, 'info')

        local msg = ('Waschgang gestartet (%s). Fertig in %s'):format(FormatMoney(net), FormatDuration(seconds))
        if damage > 0 then msg = msg .. (' – %s wurden dabei zerfetzt.'):format(FormatMoney(damage)) end
        if loc.public and not clothesItem then
            msg = msg .. ' Ohne echte Wäsche wirkst du ziemlich verdächtig...'
            return true, msg, 'warning'
        end
        return true, msg, 'success'
    end,
}

-- 3a) Nasses Geld entnehmen (nur Besitzer) -----------------------
Actions.collect = {
    step = 'collect',
    begin = function(src, args)
        local point, m = GetWasher(args.key)
        if not point then return false, 'Ungültige Maschine.' end
        local ok, msg = CheckLocationAccess(src, point.loc)
        if not ok then return false, msg end
        if m.state ~= 'washing' and m.state ~= 'washed' then return false, 'Die Maschine ist leer.' end
        if m.owner ~= Bridge.GetIdentifier(src) then return false, 'Das ist nicht deine Ladung.' end
        if os.time() < (m.finishAt or 0) then
            return false, ('Läuft noch: %s'):format(FormatDuration(m.finishAt - os.time()))
        end
        if not VI.CanGive(src, Config.Items.wet, m.amount, {}) then return false, 'Du kannst nicht mehr tragen.' end
        return true, { coords = point.coords, key = args.key }
    end,
    finish = function(src, ctx)
        local point, m = GetWasher(ctx.key)
        if (m.state ~= 'washing' and m.state ~= 'washed') or m.owner ~= Bridge.GetIdentifier(src) or os.time() < (m.finishAt or 0) then
            return false, 'Die Maschine ist leer.', 'error'
        end
        local amount = m.amount
        local okGive = VI.Give(src, Config.Items.wet, amount, {
            description = ('Tropfnasse Geldscheine (%s). Ab in den Trockner!'):format(FormatMoney(amount)),
            location = point.loc.label,
            washedAt = os.time(),
        })
        if not okGive then return false, 'Dein Inventar ist voll.', 'error' end
        if m.clothes and Config.Clothes.returnAfterWash then Inv.Add(src, m.clothes.item, m.clothes.count) end
        ResetMachine(ctx.key)
        Logs.Send('wash', 'Schritt 3a: Nasses Geld entnommen', src, {
            ['Standort'] = point.loc.label, ['Maschine'] = ctx.key, ['Betrag'] = FormatMoney(amount),
        }, 'info')
        return true, ('Du hast %s nasses Geld entnommen. Ab in den Trockner!'):format(FormatMoney(amount)), 'success'
    end,
}

-- 3b) Trocknen & bündeln ----------------------------------------
Actions.dry = {
    step = 'dry',
    begin = function(src, args)
        local loc = LocById[args.loc]
        local point = loc and Points[('%s:dryer:%s'):format(loc.id, tonumber(args.idx) or 0)]
        if not point then return false, 'Ungültiger Trockner.' end
        local ok, msg = CheckLocationAccess(src, loc)
        if not ok then return false, msg end
        local entry = VI.Find(src, Config.Items.wet, args.slot)
        if not entry then return false, 'Du hast kein nasses Geld ausgewählt.' end
        if not VI.CanGive(src, Config.Items.crate, entry.value, {}) then return false, 'Die Kiste ist zu schwer für dich.' end
        return true, { coords = point.coords, loc = loc.id, slot = entry.slot, value = entry.value }
    end,
    finish = function(src, ctx, fails)
        local loc = LocById[ctx.loc]
        local entry = VI.Find(src, Config.Items.wet, ctx.slot)
        if not entry or entry.value ~= ctx.value then
            Exploit(src, 'Nasses Geld zwischen Start und Abschluss verändert', { ['Standort'] = loc.label })
            return false, 'Das nasse Geld ist nicht mehr da.', 'error'
        end
        if not VI.Take(src, Config.Items.wet, entry) then return false, 'Fehler beim Entnehmen.', 'error' end
        local pct = CalcDamagePct(fails, nil, nil, nil)
        local damage = math.floor(entry.value * pct / 100)
        local net = entry.value - damage
        local now = os.time()
        local smellUntil = now + Config.FreshMoney.smellMinutes * 60
        local okGive = VI.Give(src, Config.Items.crate, net, {
            description = ('Schwere Kiste voller frisch gewaschener Geldbündel (%s). An einem ruhigen Ort auspacken!'):format(FormatMoney(net)),
            washedAt = now,
            smellUntil = smellUntil,
            location = loc.label,
        })
        if not okGive then
            VI.Give(src, Config.Items.wet, entry.value, entry.meta)
            return false, 'Du kannst die Kiste nicht tragen.', 'error'
        end
        GiveScraps(src, damage, loc.label)
        local repGain = math.min(Config.Reputation.maxPerWash, math.floor(net / Config.Reputation.perAmount))
        AddRep(src, repGain, net)
        Logs.Send('wash', 'Schritt 3b: Geld getrocknet & gebündelt', src, {
            ['Standort'] = loc.label, ['Betrag (sauber)'] = FormatMoney(net), ['Ausschuss'] = FormatMoney(damage),
            ['Ruf'] = ('+%d'):format(repGain), ['Fehlversuche'] = fails,
        }, 'success')
        local msg = ('Geld getrocknet und in eine Kiste gepackt: %s. Ruf +%d.'):format(FormatMoney(net), repGain)
        if damage > 0 then msg = msg .. (' Ausschuss: %s.'):format(FormatMoney(damage)) end
        return true, msg, 'success'
    end,
}

-- Fremde Maschine aufbrechen ------------------------------------
Actions.lockpick = {
    step = 'lockpick',
    begin = function(src, args)
        local point, m = GetWasher(args.key)
        if not point then return false, 'Ungültige Maschine.' end
        if m.state ~= 'washing' and m.state ~= 'washed' then return false, 'Da ist nichts drin.' end
        if m.owner == Bridge.GetIdentifier(src) then return false, 'Das ist deine eigene Maschine.' end
        if Bridge.IsPolice(src) then return false, 'Nutze als Beamter die Beschlagnahmung.' end
        if Inv.Count(src, Config.Items.lockpick) < 1 then return false, 'Du brauchst einen Dietrich.' end
        local ok, msg = CheckPolice(Config.Theft.minPolice)
        if not ok then return false, msg end
        return true, { coords = point.coords, key = args.key, owner = m.owner, startedAt = m.startedAt }
    end,
    finish = function(src, ctx, fails)
        local point, m = GetWasher(ctx.key)
        local loc = point.loc
        if (m.state ~= 'washing' and m.state ~= 'washed') or m.owner ~= ctx.owner or m.startedAt ~= ctx.startedAt then
            return false, 'Zu spät – die Maschine wurde bereits geleert.', 'error'
        end
        local ownerSrc = Bridge.GetSourceByIdentifier(m.owner)
        if fails > 0 then
            local msg = 'Das Schloss hat nicht nachgegeben.'
            if Roll(Config.Theft.breakChance) then
                Inv.Remove(src, Config.Items.lockpick, 1)
                msg = 'Dein Dietrich ist abgebrochen!'
            end
            if ownerSrc and Config.Theft.notifyOwner then
                Notify(ownerSrc, ('Jemand macht sich an deiner Waschmaschine im %s zu schaffen!'):format(loc.label), 'error', 10000)
            end
            return false, msg, 'error'
        end

        local stillWashing = os.time() < (m.finishAt or 0)
        local amount, item, stolenLabel
        if stillWashing then
            amount = math.floor(m.amount * (1 - Config.Theft.earlyLossPct / 100))
            item, stolenLabel = Config.Items.prepared, 'halb gewaschenes Geld'
        else
            amount = m.amount
            item, stolenLabel = Config.Items.wet, 'nasses Geld'
        end
        local meta = {
            description = stillWashing
                and ('Aus einer laufenden Maschine gerissenes Geld (%s). Muss erneut gewaschen werden.'):format(FormatMoney(amount))
                or ('Tropfnasse Geldscheine (%s). Ab in den Trockner!'):format(FormatMoney(amount)),
            location = loc.label,
            stolen = true,
        }
        if not VI.Give(src, item, amount, meta) then return false, 'Du kannst nicht mehr tragen.', 'error' end

        local victimName, victimId = m.ownerName, m.owner
        m.durability = math.max(0, m.durability - Config.Maintenance.wearPerLockpick)
        ResetMachine(ctx.key)
        AddRep(src, Config.Reputation.gainTheft, 0)

        if ownerSrc and Config.Theft.notifyOwner then
            Notify(ownerSrc, ('Deine Waschmaschine im %s wurde aufgebrochen und ausgeräumt!'):format(loc.label), 'error', 12000)
        end
        if Roll(Config.Theft.policeAlertChance) then
            SendDispatch(loc, point.coords, 'Einbruch in Waschmaschine', ('Zeugen melden einen Einbruch an einer Maschine (%s).'):format(loc.label), false)
        end
        Logs.Send('theft', 'Maschine aufgebrochen', src, {
            ['Standort'] = loc.label, ['Maschine'] = ctx.key, ['Beute'] = FormatMoney(amount) .. ' (' .. stolenLabel .. ')',
            ['Opfer'] = ('%s (%s)'):format(victimName or '?', victimId or '?'),
        }, 'danger')
        return true, ('Maschine geknackt! Du hast %s erbeutet (%s).'):format(FormatMoney(amount), stolenLabel), 'success'
    end,
}

-- Polizei-Razzia: Inhalt beschlagnahmen -------------------------
Actions.seize = {
    step = 'seize',
    begin = function(src, args)
        local point, m = GetWasher(args.key)
        if not point then return false, 'Ungültige Maschine.' end
        if not Bridge.IsPolice(src) then
            Exploit(src, 'Beschlagnahmung ohne Polizeijob', { ['Maschine'] = tostring(args.key) })
            return false, 'Keine Berechtigung.'
        end
        if m.state ~= 'washing' and m.state ~= 'washed' then return false, 'Die Maschine ist leer.' end
        return true, { coords = point.coords, key = args.key, startedAt = m.startedAt }
    end,
    finish = function(src, ctx)
        local point, m = GetWasher(ctx.key)
        if (m.state ~= 'washing' and m.state ~= 'washed') or m.startedAt ~= ctx.startedAt then
            return false, 'Die Maschine wurde bereits geleert.', 'error'
        end
        local amount, ownerId, ownerName = m.amount or 0, m.owner, m.ownerName
        if Config.Raid.giveEvidence then
            VI.Give(src, Config.Items.evidence, amount, {
                description = ('Beweismittel: beschlagnahmtes Geld aus %s (%s). Sichergestellt von %s am %s.')
                    :format(point.loc.label, FormatMoney(amount), Bridge.GetCharName(src), os.date('%d.%m.%Y %H:%M')),
                location = point.loc.label,
            })
        end
        if Config.Raid.rewardPct > 0 then
            Bridge.AddCash(src, math.floor(amount * Config.Raid.rewardPct / 100), 'Razzia-Prämie')
        end
        AddRepByIdentifier(ownerId, -Config.Reputation.lossSeized, 0)
        local ownerSrc = Bridge.GetSourceByIdentifier(ownerId)
        if ownerSrc then
            Notify(ownerSrc, ('Die Polizei hat deine Waschmaschine im %s beschlagnahmt!'):format(point.loc.label), 'error', 12000)
        end
        ResetMachine(ctx.key)
        Logs.Send('police', 'Razzia: Maschine beschlagnahmt', src, {
            ['Standort'] = point.loc.label, ['Maschine'] = ctx.key, ['Betrag'] = FormatMoney(amount),
            ['Besitzer'] = ('%s (%s)'):format(ownerName or '?', ownerId or '?'),
        }, 'police')
        return true, ('Inhalt beschlagnahmt: %s als Beweismittel sichergestellt.'):format(FormatMoney(amount)), 'success'
    end,
}

-- Wartung: Waschmittel nachfüllen -------------------------------
Actions.refill = {
    step = 'refill',
    begin = function(src, args)
        local point, m = GetWasher(args.key)
        if not point then return false, 'Ungültige Maschine.' end
        if Inv.Count(src, Config.Items.detergent) < 1 then return false, 'Du hast kein Waschmittel dabei.' end
        if m.detergent >= 50 then return false, 'Die Maschine ist bereits voll mit Waschmittel.' end
        return true, { coords = point.coords, key = args.key }
    end,
    finish = function(src, ctx)
        local point, m = GetWasher(ctx.key)
        if not Inv.Remove(src, Config.Items.detergent, 1) then return false, 'Du hast kein Waschmittel dabei.', 'error' end
        m.detergent = math.min(50, m.detergent + Config.Maintenance.detergentPerItem)
        SaveMachine(ctx.key)
        Logs.Send('misc', 'Waschmittel nachgefüllt', src, { ['Maschine'] = ctx.key, ['Ladungen'] = m.detergent }, 'info')
        return true, ('Waschmittel nachgefüllt. Reicht für %d Ladungen.'):format(m.detergent), 'success'
    end,
}

-- Wartung: Reparatur --------------------------------------------
Actions.repair = {
    step = 'repair',
    begin = function(src, args)
        local point, m = GetWasher(args.key)
        if not point then return false, 'Ungültige Maschine.' end
        if Inv.Count(src, Config.Items.repairkit) < 1 then return false, 'Du brauchst ein Reparaturset.' end
        if m.durability >= 100 then return false, 'Die Maschine ist in einwandfreiem Zustand.' end
        return true, { coords = point.coords, key = args.key }
    end,
    finish = function(src, ctx, fails)
        local _, m = GetWasher(ctx.key)
        if not Inv.Remove(src, Config.Items.repairkit, 1) then return false, 'Du brauchst ein Reparaturset.', 'error' end
        m.durability = Clamp(100 - fails * 20, 20, 100)
        SaveMachine(ctx.key)
        Logs.Send('misc', 'Maschine repariert', src, { ['Maschine'] = ctx.key, ['Zustand'] = m.durability .. '%' }, 'info')
        return true, ('Maschine repariert. Zustand: %d%%'):format(m.durability), fails > 0 and 'warning' or 'success'
    end,
}

-- Geldbündel-Kiste auspacken ------------------------------------
local Vans = {} -- [identifier] = { netId, plate, expires }

local function IsInOwnVan(src)
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then return false, false end
    local van = Vans[Bridge.GetIdentifier(src) or '']
    if van and NetworkGetEntityFromNetworkId(van.netId) == veh then return true, true end
    return true, false
end

local function CheckQuietPlace(src)
    local coords = PedCoords(src)
    if not coords then return false, 'Fehler.' end
    local inVehicle, ownVan = IsInOwnVan(src)
    if inVehicle and not ownVan then return false, 'Im Fahrzeug kannst du die Kiste nicht auspacken (außer im eigenen Geldtransporter).' end
    for _, loc in ipairs(Config.Locations) do
        local ref = (loc.washers and loc.washers[1]) or (loc.tables and loc.tables[1])
        if ref and #(coords - ref.coords) < Config.Unpack.minDistanceFromLaundry then
            return false, 'Zu nah am Waschort – such dir einen ruhigeren Platz.'
        end
    end
    local radius = ownVan and Config.Unpack.vanQuietRadius or Config.Unpack.quietRadius
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s ~= src then
            local pc = PedCoords(s)
            if pc and #(pc - coords) < radius then return false, 'Hier sind zu viele Augen. Such dir einen ruhigen Ort.' end
        end
    end
    return true, nil, coords
end

Actions.unpack = {
    step = 'unpack',
    begin = function(src, args)
        local entry = args.slot and VI.Find(src, Config.Items.crate, args.slot) or VI.List(src, Config.Items.crate)[1]
        if not entry then return false, 'Du hast keine Geldbündel-Kiste.' end
        local ok, msg, coords = CheckQuietPlace(src)
        if not ok then return false, msg end
        return true, { coords = coords, radius = 3.0, slot = entry.slot, value = entry.value }
    end,
    finish = function(src, ctx, fails)
        local ok, msg = CheckQuietPlace(src)
        if not ok then return false, msg, 'error' end
        local entry = VI.Find(src, Config.Items.crate, ctx.slot)
        if not entry or entry.value ~= ctx.value then return false, 'Die Kiste ist nicht mehr da.', 'error' end
        local smellUntil = tonumber(entry.meta.smellUntil) or (os.time() + Config.FreshMoney.smellMinutes * 60)
        local fresh = smellUntil > os.time()
        if not VI.Take(src, Config.Items.crate, entry) then return false, 'Fehler beim Öffnen.', 'error' end

        -- Fehlschlag beim Auspacken: ein paar Scheine reißen
        local damage = fails > 0 and math.floor(entry.value * (Config.Damage.perFailPct * fails) / 100) or 0
        local total = entry.value - damage
        GiveScraps(src, damage, 'Auspacken')

        if not Inv.supportsMeta then
            -- Inventar ohne Metadata: direkt als Bargeld auszahlen, Geruch als Statuseffekt
            Bridge.AddCash(src, total, 'Geldwäsche')
            if fresh then SetSmell(src, smellUntil) end
        else
            local n = math.max(1, Config.Unpack.bundlesPerCrate)
            local per = math.floor(total / n)
            local rest = total - per * n
            for i = 1, n do
                local value = per + (i == 1 and rest or 0)
                if value > 0 then
                    local desc = fresh
                        and ('Gebündeltes Bargeld (%s) – feucht / riecht nach Waschmittel (bis %s Uhr).'):format(FormatMoney(value), os.date('%H:%M', smellUntil))
                        or ('Gebündeltes Bargeld (%s).'):format(FormatMoney(value))
                    local meta = { description = desc, smellUntil = smellUntil, washedAt = entry.meta.washedAt }
                    if not VI.Give(src, Config.Items.bundle, value, meta) then
                        Bridge.AddCash(src, value, 'Geldwäsche')
                        if fresh then SetSmell(src, smellUntil) end
                    end
                end
            end
        end
        Logs.Send('wash', 'Geldbündel-Kiste ausgepackt', src, {
            ['Betrag'] = FormatMoney(total), ['Ausschuss'] = FormatMoney(damage), ['Frisch'] = fresh and 'ja' or 'nein',
        }, 'success')
        return true, ('Kiste ausgepackt: %s in Bündeln.%s'):format(FormatMoney(total),
            fresh and ' Das Geld ist noch feucht und riecht nach Waschmittel.' or ''), 'success'
    end,
}

-- Business-Kasse: Schwarzgeld einzahlen -------------------------
local function GetBizJobName(biz)
    for name in pairs(biz.jobs) do return name end
end

local function DailyKey(biz) return ('%s:%s'):format(biz.id, os.date('%Y-%m-%d')) end

local function CheckBizAccess(src, biz)
    local ok, jobOrGang = HasJobOrGang(src, biz.jobs)
    if not ok then return false, 'Du arbeitest hier nicht.' end
    if biz.requireDuty and FW ~= 'esx' then
        local job = Bridge.GetJob(src)
        if job and job.name == jobOrGang.name and not job.onduty then return false, 'Du bist nicht im Dienst.' end
    end
    return true
end

Actions.deposit = {
    step = 'deposit',
    begin = function(src, args)
        local biz = BizById[args.biz]
        if not biz then return false, 'Ungültige Kasse.' end
        local ok, msg = CheckBizAccess(src, biz)
        if not ok then return false, msg end
        ok, msg = CheckPolice(biz.minPolice)
        if not ok then return false, msg end
        local amount = math.floor(tonumber(args.amount) or 0)
        if amount < biz.minAmount or amount > biz.maxAmount then
            return false, ('Betrag muss zwischen %s und %s liegen.'):format(FormatMoney(biz.minAmount), FormatMoney(biz.maxAmount))
        end
        local used = Storage.data.daily[DailyKey(biz)] or 0
        if used + amount > biz.dailyLimit then
            return false, ('Tageslimit erreicht. Heute noch möglich: %s'):format(FormatMoney(math.max(0, biz.dailyLimit - used)))
        end
        if Dirty.Get(src) < amount then return false, 'Du hast nicht genug Schwarzgeld dabei.' end
        return true, { coords = biz.coords, biz = biz.id, amount = amount }
    end,
    finish = function(src, ctx, fails)
        local biz = BizById[ctx.biz]
        local used = Storage.data.daily[DailyKey(biz)] or 0
        if used + ctx.amount > biz.dailyLimit then return false, 'Tageslimit erreicht.', 'error' end
        if not Dirty.Remove(src, ctx.amount) then return false, 'Das Schwarzgeld ist nicht mehr da.', 'error' end
        Storage.Set('daily', DailyKey(biz), used + ctx.amount)

        local feePct = biz.feePct + fails * 2
        local clean = math.floor(ctx.amount * (1 - feePct / 100))
        local id = ('%s-%d-%04d'):format(biz.id, os.time(), math.random(0, 9999))
        local entry = {
            business = biz.id,
            identifier = Bridge.GetIdentifier(src),
            name = Bridge.GetCharName(src),
            amount = ctx.amount,
            clean = clean,
            createdAt = os.time(),
            readyAt = os.time() + biz.processMinutes * 60,
            mode = biz.payoutMode,
        }
        Storage.Set('business', id, entry)

        local given, planned = GenerateReceipts(src, biz, ctx.amount)
        Logs.Send('business', 'Business-Wäsche eingezahlt', src, {
            ['Business'] = biz.label, ['Schwarzgeld'] = FormatMoney(ctx.amount), ['Sauber'] = FormatMoney(clean),
            ['Gebühr'] = feePct .. '%', ['Auszahlung'] = biz.payoutMode == 'society' and 'Firmenkonto' or 'Bar (Kiste)',
            ['Fertig in'] = FormatDuration(biz.processMinutes * 60), ['Alibi-Belege'] = ('%d/%d'):format(given, planned),
        }, 'info')
        local msg = ('%s in die Bücher geschleust. %s sauber in %s'):format(FormatMoney(ctx.amount), FormatMoney(clean), FormatDuration(biz.processMinutes * 60))
        if given > 0 then msg = msg .. (' – %d Rechnung(en) als Beleg erhalten.'):format(given) end
        if given < planned then msg = msg .. ' (Nicht alle Belege passten ins Inventar.)' end
        return true, msg, 'success'
    end,
}

-- Business-Kasse: fertige Bar-Einnahmen abholen -----------------
local function GetReadyBizEntries(identifier, bizId)
    local list, total = {}, 0
    for id, e in pairs(Storage.data.business) do
        if e.identifier == identifier and e.business == bizId and e.mode == 'cash' and e.readyAt <= os.time() then
            list[#list + 1] = id
            total = total + e.clean
        end
    end
    return list, total
end

Actions.bizcollect = {
    step = 'bizcollect',
    begin = function(src, args)
        local biz = BizById[args.biz]
        if not biz then return false, 'Ungültige Kasse.' end
        local ok, msg = CheckBizAccess(src, biz)
        if not ok then return false, msg end
        local list, total = GetReadyBizEntries(Bridge.GetIdentifier(src), biz.id)
        if #list == 0 then return false, 'Für dich liegt nichts zur Abholung bereit.' end
        if not VI.CanGive(src, Config.Items.crate, total, {}) then return false, 'Die Kiste ist zu schwer für dich.' end
        return true, { coords = biz.coords, biz = biz.id }
    end,
    finish = function(src, ctx)
        local biz = BizById[ctx.biz]
        local list, total = GetReadyBizEntries(Bridge.GetIdentifier(src), biz.id)
        if #list == 0 then return false, 'Für dich liegt nichts zur Abholung bereit.', 'error' end
        local now = os.time()
        local okGive = VI.Give(src, Config.Items.crate, total, {
            description = ('Schwere Kiste mit Firmeneinnahmen von %s (%s). An einem ruhigen Ort auspacken!'):format(biz.label, FormatMoney(total)),
            washedAt = now,
            smellUntil = now, -- Business-Geld riecht nicht nach Waschmittel
            location = biz.label,
        })
        if not okGive then return false, 'Du kannst die Kiste nicht tragen.', 'error' end
        for _, id in ipairs(list) do Storage.Delete('business', id) end
        local repGain = math.min(Config.Reputation.maxPerWash, math.floor(total / Config.Reputation.perAmount))
        AddRep(src, repGain, total)
        Logs.Send('business', 'Business-Einnahmen abgeholt', src, {
            ['Business'] = biz.label, ['Betrag'] = FormatMoney(total), ['Einträge'] = #list,
        }, 'success')
        return true, ('Du hast %s Einnahmen in einer Kiste abgeholt.'):format(FormatMoney(total)), 'success'
    end,
}

-- Chemiker: Geld retten / Lösungsmittel mischen -----------------
local function CheckChemist(src, benchIdx)
    if not Config.Chemist.enabled then return false, 'Deaktiviert.' end
    local bench = Config.Chemist.benches[tonumber(benchIdx) or 0]
    if not bench then return false, 'Ungültiger Arbeitstisch.' end
    if Config.Chemist.jobs and not HasJobOrGang(src, Config.Chemist.jobs) then
        return false, 'Davon verstehst du nichts.'
    end
    return true, bench
end

Actions.chemist = {
    step = 'chemist',
    begin = function(src, args)
        local ok, bench = CheckChemist(src, args.bench)
        if not ok then return false, bench end
        local item = args.mode == 'dyed' and Config.Items.dyed or (args.mode == 'scraps' and Config.Items.scraps or nil)
        if not item then return false, 'Ungültige Auswahl.' end
        if Inv.Count(src, Config.Items.solvent) < 1 then return false, 'Du brauchst Lösungsmittel.' end
        local entry = VI.Find(src, item, args.slot)
        if not entry then return false, 'Ausgewähltes Geld nicht gefunden.' end
        return true, { coords = bench.coords, item = item, mode = args.mode, slot = entry.slot, value = entry.value }
    end,
    finish = function(src, ctx, fails)
        local entry = VI.Find(src, ctx.item, ctx.slot)
        if not entry or entry.value ~= ctx.value then return false, 'Das Geld ist nicht mehr da.', 'error' end
        if not Inv.Remove(src, Config.Items.solvent, 1) then return false, 'Du brauchst Lösungsmittel.', 'error' end
        if not VI.Take(src, ctx.item, entry) then return false, 'Fehler.', 'error' end
        local pct = ctx.mode == 'dyed' and Config.Chemist.dyeRestorePct or Config.Chemist.scrapsRestorePct
        pct = pct * math.max(0, 1 - (fails * Config.Chemist.failLossPct / 100))
        local restored = math.floor(entry.value * pct / 100)
        Dirty.Add(src, restored)
        Logs.Send('misc', 'Chemiker: Geld gerettet', src, {
            ['Art'] = ctx.mode == 'dyed' and 'Farbpatronen-Geld' or 'Papierschnipsel',
            ['Ausgangswert'] = FormatMoney(entry.value), ['Gerettet'] = FormatMoney(restored), ['Fehlversuche'] = fails,
        }, 'info')
        if restored <= 0 then return true, 'Die Behandlung ist misslungen – nichts mehr zu retten.', 'error' end
        return true, ('Du hast %s als Schwarzgeld gerettet.'):format(FormatMoney(restored)), 'success'
    end,
}

Actions.craft = {
    step = 'craft',
    begin = function(src, args)
        local ok, bench = CheckChemist(src, args.bench)
        if not ok then return false, bench end
        for _, ing in ipairs(Config.Chemist.recipe) do
            if Inv.Count(src, ing.item) < ing.amount then return false, 'Dir fehlen Zutaten für das Lösungsmittel.' end
        end
        if not Inv.CanCarry(src, Config.Items.solvent, 1) then return false, 'Du kannst nicht mehr tragen.' end
        return true, { coords = bench.coords }
    end,
    finish = function(src, ctx, fails)
        for _, ing in ipairs(Config.Chemist.recipe) do
            if Inv.Count(src, ing.item) < ing.amount then return false, 'Dir fehlen Zutaten.', 'error' end
        end
        for _, ing in ipairs(Config.Chemist.recipe) do Inv.Remove(src, ing.item, ing.amount) end
        if fails >= 2 then return false, 'Die Mischung ist umgekippt – Zutaten verloren.', 'error' end
        Inv.Add(src, Config.Items.solvent, 1)
        Logs.Send('misc', 'Lösungsmittel hergestellt', src, nil, 'info')
        return true, 'Lösungsmittel hergestellt.', 'success'
    end,
}

-- ================================================================
--  Generische Aktions-Callbacks (Begin / Finish / Cancel)
-- ================================================================
local Sessions = {}

local function ReleaseReservation(src)
    for _, m in pairs(Machines) do
        if m.reservedBy == src then m.reservedBy, m.reservedUntil = nil, nil end
    end
end

lib.callback.register('matris_moneywash:begin', function(src, action, args)
    local ok, msg = Guard(src)
    if not ok then return { ok = false, msg = msg } end
    local def = type(action) == 'string' and Actions[action]
    if not def or type(args) ~= 'table' then
        Exploit(src, 'Unbekannte Aktion', { ['Aktion'] = tostring(action) })
        return { ok = false, msg = 'Ungültige Aktion.' }
    end
    if not Bridge.GetPlayer(src) then return { ok = false, msg = 'Charakter nicht geladen.' } end
    if Sessions[src] then
        ReleaseReservation(src)
        Sessions[src] = nil
    end

    local success, ctx = def.begin(src, args)
    if not success then return { ok = false, msg = ctx } end

    local radius = ctx.radius or Config.Security.interactDistance
    if ctx.coords and DistanceTo(src, ctx.coords) > radius then
        ReleaseReservation(src)
        return { ok = false, msg = 'Du bist zu weit entfernt.' }
    end

    local step = Config.Steps[def.step]
    Sessions[src] = {
        action = action,
        ctx = ctx,
        started = GetGameTimer(),
        minMs = math.floor(step.duration * Config.Security.minTimeFactor),
        skillCount = step.skill and #step.skill or 0,
        radius = radius,
    }
    return {
        ok = true,
        label = step.label,
        duration = step.duration,
        skill = step.skill,
        anim = step.anim,
        coords = ctx.coords,
    }
end)

lib.callback.register('matris_moneywash:finish', function(src, action, result)
    local s = Sessions[src]
    Sessions[src] = nil
    if not s or s.action ~= action then
        Exploit(src, 'Abschluss ohne aktive Sitzung', { ['Aktion'] = tostring(action) })
        return { ok = false, msg = 'Keine aktive Aktion.' }
    end
    local ok, msg = Guard(src, true)
    if not ok then ReleaseReservation(src) return { ok = false, msg = msg } end

    local elapsed = GetGameTimer() - s.started
    if elapsed < s.minMs then
        ReleaseReservation(src)
        Exploit(src, 'Aktion zu schnell abgeschlossen', { ['Aktion'] = action, ['Dauer'] = elapsed .. ' ms', ['Minimum'] = s.minMs .. ' ms' })
        return { ok = false, msg = 'Das ging zu schnell...' }
    end
    if elapsed > Config.Security.sessionTimeoutSeconds * 1000 then
        ReleaseReservation(src)
        return { ok = false, msg = 'Zeit abgelaufen.' }
    end
    if s.ctx.coords and DistanceTo(src, s.ctx.coords) > s.radius + 1.0 then
        ReleaseReservation(src)
        Exploit(src, 'Distanz beim Abschluss überschritten', { ['Aktion'] = action })
        return { ok = false, msg = 'Du hast dich zu weit entfernt.' }
    end

    -- Skillcheck-Fehlversuche: fehlende/ungültige Angaben zählen als komplett fehlgeschlagen
    local fails = s.skillCount
    if type(result) == 'table' and tonumber(result.fails) then
        fails = Clamp(math.floor(tonumber(result.fails)), 0, s.skillCount)
    end

    local okRun, success, resultMsg, typ = pcall(Actions[action].finish, src, s.ctx, fails)
    ReleaseReservation(src)
    if not okRun then
        print(('[matris_moneywash] Fehler in Aktion %s: %s'):format(action, tostring(success)))
        return { ok = false, msg = 'Interner Fehler – bitte einem Admin melden.' }
    end
    return { ok = success, msg = resultMsg, type = typ }
end)

lib.callback.register('matris_moneywash:cancel', function(src)
    Sessions[src] = nil
    ReleaseReservation(src)
    return true
end)

-- ================================================================
--  Info-Callbacks
-- ================================================================
-- Eigenes Besitzer-Tag (für Target-Optionen "Geld entnehmen" / "aufbrechen")
lib.callback.register('matris_moneywash:getTag', function(src)
    local tag = OwnerTag(Bridge.GetIdentifier(src))
    if tag then Player(src).state:set('mw_tag', tag, true) end
    return tag
end)

lib.callback.register('matris_moneywash:machineStatus', function(src, key)
    local ok, msg = Guard(src, true)
    if not ok then return { ok = false, msg = msg } end
    local point, m = GetWasher(key)
    if not point then return { ok = false, msg = 'Ungültige Maschine.' } end
    if DistanceTo(src, point.coords) > Config.Security.interactDistance + 2.0 then
        return { ok = false, msg = 'Du bist zu weit entfernt.' }
    end
    local res = {
        ok = true,
        state = m.state,
        durability = m.durability,
        detergent = m.detergent,
        isOwner = m.owner ~= nil and m.owner == Bridge.GetIdentifier(src),
        location = point.loc.label,
    }
    if m.state == 'washing' or m.state == 'washed' then
        local remaining = (m.finishAt or 0) - os.time()
        res.ready = remaining <= 0
        res.remaining = math.max(0, remaining)
        res.remainingText = remaining > 0 and ('Läuft noch: %s'):format(FormatDuration(remaining)) or 'Bereit zur Entnahme'
        res.progress = Clamp(math.floor(((os.time() - (m.startedAt or os.time())) / math.max(1, (m.finishAt or 1) - (m.startedAt or 0))) * 100), 0, 100)
        if res.isOwner then res.amount = m.amount end
    end
    return res
end)

local ListableItems = { prepared = true, wet = true, crate = true, scraps = true, dyed = true }
lib.callback.register('matris_moneywash:getValueItems', function(src, itemKey)
    local ok = Guard(src, true)
    if not ok or not ListableItems[itemKey] then return {} end
    local out = {}
    for _, e in ipairs(VI.List(src, Config.Items[itemKey])) do
        out[#out + 1] = { slot = e.slot, value = e.value, count = e.count, location = e.meta.location }
    end
    return out
end)

lib.callback.register('matris_moneywash:getDirtyAmount', function(src)
    if not Guard(src, true) then return 0 end
    return Dirty.Get(src)
end)

lib.callback.register('matris_moneywash:bizStatus', function(src, bizId)
    if not Guard(src, true) then return nil end
    local biz = BizById[bizId]
    if not biz or not CheckBizAccess(src, biz) then return nil end
    local identifier = Bridge.GetIdentifier(src)
    local list = {}
    for _, e in pairs(Storage.data.business) do
        if e.business == biz.id and e.identifier == identifier then
            list[#list + 1] = {
                amount = e.amount, clean = e.clean, mode = e.mode,
                remaining = math.max(0, e.readyAt - os.time()),
                remainingText = e.readyAt > os.time() and FormatDuration(e.readyAt - os.time()) or 'fertig',
            }
        end
    end
    table.sort(list, function(a, b) return a.remaining < b.remaining end)
    local used = Storage.data.daily[DailyKey(biz)] or 0
    return { entries = list, dailyLeft = math.max(0, biz.dailyLimit - used), dirty = Dirty.Get(src) }
end)

-- ================================================================
--  Informant
-- ================================================================
lib.callback.register('matris_moneywash:informantStatus', function(src)
    if not Guard(src, true) then return nil end
    local exp = Storage.data.informants[Bridge.GetIdentifier(src) or ''] or 0
    return { active = exp > os.time(), remainingText = exp > os.time() and FormatDuration(exp - os.time()) or nil }
end)

lib.callback.register('matris_moneywash:payInformant', function(src)
    local ok, msg = Guard(src)
    if not ok then return false, msg end
    if not Config.Informant.enabled then return false, 'Deaktiviert.' end
    if DistanceTo(src, Config.Informant.ped.coords) > 4.0 then return false, 'Du bist zu weit entfernt.' end
    if Bridge.IsPolice(src) then return false, '"Verpiss dich, Kollege."' end
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return false, 'Fehler.' end
    if not Bridge.RemoveCash(src, Config.Informant.price, 'Schmiergeld') then
        return false, ('Du brauchst %s in bar.'):format(FormatMoney(Config.Informant.price))
    end
    local base = math.max(os.time(), Storage.data.informants[identifier] or 0)
    local exp = base + Config.Informant.durationHours * 3600
    Storage.Set('informants', identifier, exp)
    Logs.Send('misc', 'Informant bestochen', src, {
        ['Betrag'] = FormatMoney(Config.Informant.price), ['Gültig bis'] = os.date('%d.%m.%Y %H:%M', exp),
    }, 'warning')
    return true, ('"Ich melde mich, wenn es brenzlig wird." Vorwarnung aktiv bis %s Uhr.'):format(os.date('%d.%m. %H:%M', exp))
end)

-- ================================================================
--  Gepanzerter Geldtransporter
-- ================================================================
local VanCooldown = {}

lib.callback.register('matris_moneywash:requestVan', function(src)
    local ok, msg = Guard(src)
    if not ok then return false, msg end
    local cfg = Config.ArmoredVan
    if not cfg.enabled then return false, 'Deaktiviert.' end
    if DistanceTo(src, cfg.dealer.ped.coords) > 4.0 then return false, 'Du bist zu weit entfernt.' end
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return false, 'Fehler.' end
    if GetRep(src) < cfg.minReputation then
        return false, ('Dafür brauchst du mindestens %d Ruf (aktuell: %d).'):format(cfg.minReputation, GetRep(src))
    end
    if cfg.allowed and not HasJobOrGang(src, cfg.allowed) then return false, 'Nur Bosse bekommen einen Transporter.' end
    if Vans[identifier] then return false, 'Du hast bereits einen Transporter.' end
    if VanCooldown[identifier] and VanCooldown[identifier] > os.time() then
        return false, ('Der nächste Transporter ist in %s verfügbar.'):format(FormatDuration(VanCooldown[identifier] - os.time()))
    end
    if not Bridge.RemoveCash(src, cfg.price, 'Geldtransporter') then
        return false, ('Die Miete kostet %s in bar.'):format(FormatMoney(cfg.price))
    end

    local sp = cfg.dealer.spawn
    local veh = CreateVehicleServerSetter(GetHashKey(cfg.model), 'automobile', sp.x, sp.y, sp.z, sp.w)
    local tries = 0
    while not DoesEntityExist(veh) and tries < 100 do Wait(50) tries = tries + 1 end
    if not DoesEntityExist(veh) then
        Bridge.AddCash(src, cfg.price, 'Geldtransporter Rückerstattung')
        return false, 'Der Transporter konnte nicht bereitgestellt werden.'
    end
    local plate = (cfg.platePrefix .. tostring(math.random(100000, 999999))):sub(1, 8)
    SetVehicleNumberPlateText(veh, plate)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    Entity(veh).state:set('mw_van', OwnerTag(identifier), true)
    Vans[identifier] = { netId = netId, plate = plate, expires = os.time() + cfg.despawnMinutes * 60, src = src }
    VanCooldown[identifier] = os.time() + cfg.cooldownMinutes * 60

    if IsStarted('qbx_vehiclekeys') then
        pcall(function() exports.qbx_vehiclekeys:GiveKeys(src, veh) end)
    end
    TriggerClientEvent('matris_moneywash:client:vanSpawned', src, netId, plate)
    Logs.Send('misc', 'Geldtransporter angefordert', src, {
        ['Kennzeichen'] = plate, ['Miete'] = FormatMoney(cfg.price), ['Ruf'] = GetRep(src),
    }, 'info')
    return true, ('Dein gepanzerter Transporter (%s) steht bereit. Er wird in %d Minuten abgeholt.'):format(plate, cfg.despawnMinutes)
end)

-- ================================================================
--  Polizei-Kontrolle & Alibi-Belege
-- ================================================================
lib.callback.register('matris_moneywash:inspect', function(src, target)
    local ok, msg = Guard(src)
    if not ok then return { ok = false, msg = msg } end
    if not Bridge.IsPolice(src) then
        Exploit(src, 'Kontrolle ohne Polizeijob')
        return { ok = false, msg = 'Keine Berechtigung.' }
    end
    target = tonumber(target)
    if not target or target == src or not Bridge.GetPlayer(target) then return { ok = false, msg = 'Ungültige Person.' } end
    local a, b = PedCoords(src), PedCoords(target)
    if not a or not b or #(a - b) > 3.5 then return { ok = false, msg = 'Die Person ist zu weit entfernt.' } end

    local now = os.time()
    local function sumItem(item)
        local total, fresh = 0, 0
        for _, e in ipairs(VI.List(target, item)) do
            total = total + e.value * e.count
            if (tonumber(e.meta.smellUntil) or 0) > now then fresh = fresh + e.value * e.count end
        end
        return total, fresh
    end
    local bundles, freshBundles = sumItem(Config.Items.bundle)
    local crates, freshCrates = sumItem(Config.Items.crate)
    local wet = sumItem(Config.Items.wet)
    local dyed = sumItem(Config.Items.dyed)
    local prepared = sumItem(Config.Items.prepared)

    local receipts = {}
    if Inv.supportsMeta then
        for _, s in ipairs(Inv.GetSlots(target, Config.Items.receipt)) do
            receipts[#receipts + 1] = { label = s.metadata.label or 'Rechnung', description = s.metadata.description or '' }
        end
    else
        local c = Inv.Count(target, Config.Items.receipt)
        if c > 0 then receipts[1] = { label = ('%dx Rechnung'):format(c), description = 'Belege ohne Details' } end
    end

    local report = {
        ok = true,
        name = Bridge.GetCharName(target),
        smell = Player(target).state.mw_smell == true or freshBundles > 0 or freshCrates > 0,
        dye = Player(target).state.mw_dye == true,
        bundles = bundles, freshBundles = freshBundles,
        crates = crates, wet = wet, dyed = dyed, prepared = prepared,
        receipts = receipts,
    }
    Notify(target, 'Ein Beamter kontrolliert dich auf Geldwäsche-Spuren.', 'warning')
    Logs.Send('police', 'Kontrolle auf Geldwäsche', src, {
        ['Kontrollierte Person'] = ('%s (ID %s)'):format(report.name, target),
        ['Geruch'] = report.smell and 'ja' or 'nein', ['Farbspuren'] = report.dye and 'ja' or 'nein',
        ['Bündel'] = FormatMoney(bundles), ['Kisten'] = FormatMoney(crates), ['Belege'] = #receipts,
    }, 'police')
    return report
end)

lib.callback.register('matris_moneywash:getReceipts', function(src)
    if not Guard(src, true) then return {} end
    local out = {}
    for _, s in ipairs(Inv.GetSlots(src, Config.Items.receipt)) do
        out[#out + 1] = { slot = s.slot, label = s.metadata.label or 'Rechnung', description = s.metadata.description or '' }
    end
    return out
end)

RegisterNetEvent('matris_moneywash:server:showReceipt', function(slot)
    local src = source
    if not Guard(src) then return end
    slot = tonumber(slot)
    local receipt
    for _, s in ipairs(Inv.GetSlots(src, Config.Items.receipt)) do
        if s.slot == slot then receipt = s break end
    end
    if not receipt then return end
    local data = {
        label = receipt.metadata.label or 'Rechnung',
        description = receipt.metadata.description or '',
        from = Bridge.GetCharName(src),
    }
    local coords = PedCoords(src)
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        local pc = PedCoords(s)
        if pc and coords and #(pc - coords) <= 3.0 then
            TriggerClientEvent('matris_moneywash:client:viewReceipt', s, data)
        end
    end
    Logs.Send('business', 'Alibi-Beleg vorgezeigt', src, { ['Beleg'] = data.label, ['Details'] = data.description }, 'info')
end)

-- ================================================================
--  Benutzbare Items
-- ================================================================
CreateThread(function()
    -- Geldbündel-Kiste -> Auspacken (Client startet die Aktion "unpack")
    Bridge.RegisterUsable(Config.Items.crate, function(src)
        TriggerClientEvent('matris_moneywash:client:useCrate', src)
    end)

    -- Gebündeltes Bargeld -> Bargeld
    if Inv.supportsMeta then
        Bridge.RegisterUsable(Config.Items.bundle, function(src)
            if not Guard(src) then return end
            local entry = VI.List(src, Config.Items.bundle)[1]
            if not entry then return end
            if not VI.Take(src, Config.Items.bundle, entry) then return end
            Bridge.AddCash(src, entry.value, 'Geldbündel')
            local smellUntil = tonumber(entry.meta.smellUntil) or 0
            if smellUntil > os.time() then SetSmell(src, smellUntil) end
            Notify(src, ('Du hast ein Bündel mit %s in dein Portemonnaie gesteckt.'):format(FormatMoney(entry.value)), 'success')
            Logs.Send('wash', 'Geldbündel eingelöst', src, {
                ['Betrag'] = FormatMoney(entry.value), ['Frisch'] = smellUntil > os.time() and 'ja' or 'nein',
            }, 'info')
        end)
    end

    -- Rechnung -> vorzeigen
    Bridge.RegisterUsable(Config.Items.receipt, function(src)
        TriggerClientEvent('matris_moneywash:client:useReceipt', src)
    end)
end)

-- ================================================================
--  Befehle
-- ================================================================
RegisterCommand(Config.Reputation.command, function(src)
    if src <= 0 then return end
    local rep, total = GetRep(src)
    local msg = ('Dein Ruf in der Unterwelt: %d | Insgesamt gewaschen: %s'):format(rep, FormatMoney(total))
    if Config.ArmoredVan.enabled then
        msg = msg .. (rep >= Config.ArmoredVan.minReputation and ' | Geldtransporter: verfügbar'
            or (' | Geldtransporter ab %d Ruf'):format(Config.ArmoredVan.minReputation))
    end
    Notify(src, msg, 'inform', 9000)
end, false)

-- Admin: Maschine zurücksetzen (ACE: command.mwreset)
RegisterCommand('mwreset', function(src, args)
    local key = args[1]
    if not key or not Machines[key] then
        if src > 0 then Notify(src, 'Unbekannte Maschine. Beispiel: /mwreset spin_clean:washer:1', 'error') else print('Unbekannte Maschine') end
        return
    end
    Machines[key].durability = Config.Maintenance.startDurability
    Machines[key].detergent = Config.Maintenance.startDetergent
    ResetMachine(key)
    Logs.Send('misc', 'Admin: Maschine zurückgesetzt', src > 0 and src or nil, { ['Maschine'] = key }, 'warning')
    if src > 0 then Notify(src, 'Maschine zurückgesetzt.', 'success') else print('Maschine zurückgesetzt: ' .. key) end
end, true)

-- ================================================================
--  Hintergrund-Threads (Timer, Business, Transporter, Aufräumen)
-- ================================================================
local function MachineTick()
    local now = os.time()
    for key, m in pairs(Machines) do
        if m.state == 'washing' and (m.finishAt or 0) <= now then
            m.state = 'washed'
            SaveMachine(key)
            local ownerSrc = Bridge.GetSourceByIdentifier(m.owner)
            if ownerSrc then
                Notify(ownerSrc, ('Deine Waschmaschine im %s ist fertig – Bereit zur Entnahme.'):format(Points[key].loc.label), 'success', 10000)
            end
        end
        if m.reservedUntil and m.reservedUntil < now then m.reservedBy, m.reservedUntil = nil, nil end
    end
end

local function BusinessTick()
    local now = os.time()
    for id, e in pairs(Storage.data.business) do
        if e.mode == 'society' and e.readyAt <= now then
            local biz = BizById[e.business]
            local job = biz and GetBizJobName(biz)
            local depositor = Bridge.GetSourceByIdentifier(e.identifier)
            if job and Bridge.AddSocietyMoney(job, e.clean) then
                Storage.Delete('business', id)
                if depositor then
                    Notify(depositor, ('%s sauber auf dem Firmenkonto von %s verbucht.'):format(FormatMoney(e.clean), biz.label), 'success', 9000)
                end
                Logs.Send('business', 'Firmenkonto gutgeschrieben', nil, {
                    ['Business'] = biz.label, ['Betrag'] = FormatMoney(e.clean), ['Eingezahlt von'] = ('%s (%s)'):format(e.name, e.identifier),
                }, 'success')
            else
                -- Firmenkonto nicht erreichbar -> als Bar-Abholung bereitstellen
                e.mode = 'cash'
                Storage.Set('business', id, e)
                if depositor then
                    Notify(depositor, ('Firmenkonto nicht erreichbar – %s liegt zur Abholung an der Kasse bereit.'):format(FormatMoney(e.clean)), 'warning', 9000)
                end
                print(('[matris_moneywash] WARNUNG: Firmenkonto für %s nicht erreichbar – auf Bar-Abholung umgestellt.'):format(tostring(job)))
            end
        end
    end
    -- alte Tageslimits aufräumen
    local today = os.date('%Y-%m-%d')
    for key in pairs(Storage.data.daily) do
        if not key:find(today, 1, true) then Storage.Delete('daily', key) end
    end
    -- abgelaufene Informanten aufräumen
    for ident, exp in pairs(Storage.data.informants) do
        if exp < now then Storage.Delete('informants', ident) end
    end
end

local function VanTick()
    local now = os.time()
    for identifier, van in pairs(Vans) do
        local veh = NetworkGetEntityFromNetworkId(van.netId)
        if van.expires <= now or not DoesEntityExist(veh) then
            if DoesEntityExist(veh) then DeleteEntity(veh) end
            Vans[identifier] = nil
            local s = Bridge.GetSourceByIdentifier(identifier)
            if s then Notify(s, 'Dein Geldtransporter wurde abgeholt.', 'inform') end
        end
    end
    for id, a in pairs(Alerts) do
        if a.expires + 300 < now then Alerts[id] = nil end
    end
end

-- ================================================================
--  Start / Stop / Spieler verlässt Server
-- ================================================================
CreateThread(function()
    Storage.Load()
    math.randomseed(os.time())

    for key, point in pairs(Points) do
        if point.type == 'washer' then
            local saved = Storage.data.machines[key]
            local m = NewMachineState()
            if saved then
                for k, v in pairs(saved) do m[k] = v end
                if m.state == 'washing' and (m.finishAt or 0) <= os.time() then m.state = 'washed' end
            end
            Machines[key] = m
            SyncMachine(key)
        end
    end
    -- Maschinen, die nicht mehr in der Config stehen, aus dem Speicher entfernen
    for key in pairs(Storage.data.machines) do
        if not Machines[key] then Storage.Delete('machines', key) end
    end
    print(('[matris_moneywash] %d Maschinen geladen.'):format((function() local c = 0 for _ in pairs(Machines) do c = c + 1 end return c end)()))

    local tick = 0
    while true do
        Wait(5000)
        tick = tick + 1
        MachineTick()
        if tick % 6 == 0 then
            BusinessTick()
            VanTick()
        end
        if not USE_SQL and Storage.dirty and tick % math.max(1, math.floor(Config.Persistence.autosaveSeconds / 5)) == 0 then
            WriteJson()
        end
    end
end)

local function SaveAll()
    if USE_SQL then
        for key in pairs(Machines) do SaveMachine(key) end
    else
        WriteJson()
    end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RESOURCE then return end
    SaveAll()
    for _, van in pairs(Vans) do
        local veh = NetworkGetEntityFromNetworkId(van.netId)
        if DoesEntityExist(veh) then DeleteEntity(veh) end
    end
end)

AddEventHandler('txAdmin:events:serverShuttingDown', SaveAll)

AddEventHandler('playerDropped', function()
    local src = source
    Sessions[src] = nil
    ReleaseReservation(src)
    LastAction[src], CallLog[src], BlockedUntil[src] = nil, nil, nil
    DyeUntil[src], SmellUntil[src] = nil, nil
end)
