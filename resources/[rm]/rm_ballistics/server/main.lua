--[[
    rm_ballistics :: server/main.lua
    Kern: Zustand, Hilfen (Job-Creator, Geld, Inventar, Riefenbild), zeitgesteuerte Arbeit, Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Das Riefenbild entsteht nur auf dem Server: HMAC(Geheimnis, Seriennummer). Der Client kennt weder Geheimnis noch Zuordnung.
      * Schuesse erkennt der Server am Munitions-Update von ox_inventory; Waffe und Seriennummer liest er aus dem Server-Inventar.
      * Wer welche Spur sehen, sichern, analysieren darf, entscheidet der Job-Creator (Capabilities im Dienst).
      * Jeder Statuswechsel einer Spur ist ein bedingtes UPDATE (scene/body -> collected/wiped); Gegenstaende erst danach.
]]

Ballistics = {
    Ready = false,
    Secret = nil,
    Scenes = {},      -- [id] = { fp, weapon, x, y, z, city, shots, status, createdAt, lastAt, shooterCid }
    Bodies = {},      -- [cid] = { { id, fp, weapon, at } }  Projektile im Koerper
    Busy = {},        -- [src] = { cancelled }
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local B = Ballistics
local C = Config
local BL = BallisticsLogic
local RES = GetCurrentResourceName()

function B.On(event, fn) table.insert(B.Hooks[event], fn) end
function B.RunHooks(event, ...)
    for _, fn in ipairs(B.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_ballistics Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function B.Audit(src, action, data, sev) RM.Audit(src, 'ballistics', action, data, sev or 0) end
function B.Cid(src) return src and RM.GetCid(src) or nil end
function B.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function B.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function B.Money(c) return RM.FormatMoney(c) end
function B.ItemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return type(d) == 'table' and d.label or item
end

-- Job-Creator
function B.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
function B.HasAny(src, caps)
    for _, cap in ipairs(caps) do
        if B.Has(src, cap) then return cap end
    end
    return nil
end
function B.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

-- Geld: Bank bevorzugt (rm_banking), sonst Bargeld
function B.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end
function B.Refund(src, amount, reason)
    if amount <= 0 then return true end
    return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true
end
function B.Treasury(city, amount, reason)
    if amount <= 0 then return true end
    if RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('ballistics:%s'):format(reason):sub(1, 128)) == true then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, 'state', amount, ('ballistics:%s'):format(reason):sub(1, 128)) == true
end

-- Inventar
function B.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function B.Items(src)
    local items = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    return type(items) == 'table' and items or {}
end
function B.IsFirearm(name) return BL.IsFirearm(name, C.Firearms.Prefixes) end

--- Waffe in der Hand (ox_inventory, serverseitig) - nur Feuerwaffen
function B.CurrentWeapon(src)
    local w = RM.SafeExport('ox_inventory', 'GetCurrentWeapon', nil, src)
    if type(w) ~= 'table' or not B.IsFirearm(w.name) then return nil end
    w.metadata = type(w.metadata) == 'table' and w.metadata or {}
    return w
end

--- Alle Feuerwaffen im Inventar
function B.Firearms(src)
    local out = {}
    for _, it in pairs(B.Items(src)) do
        if type(it) == 'table' and B.IsFirearm(it.name) then
            it.metadata = type(it.metadata) == 'table' and it.metadata or {}
            out[#out + 1] = it
        end
    end
    table.sort(out, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    return out
end

--- Gegenstand eines Spielers in einem bestimmten Fach (frisch vom Server gelesen)
function B.ItemInSlot(src, slot, names)
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return nil end
    for _, it in pairs(B.Items(src)) do
        if type(it) == 'table' and it.slot == slot then
            for _, n in ipairs(names) do
                if it.name == n then
                    it.metadata = type(it.metadata) == 'table' and it.metadata or {}
                    return it
                end
            end
            return nil
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Riefenbild
---------------------------------------------------------------------------
function B.Fp(serial)
    if not B.Secret or not BL.ValidSerial(serial, C.File.RemovedSerial) then return nil end
    return BL.FormatFp(RM.Crypto.Hmac(B.Secret, 'rm_bal:' .. serial))
end

--- Kennung einer Waffe: nach dem Feilen bleibt sie in rm_fp erhalten (die Riefen im Lauf aendern sich nicht)
function B.WeaponFp(item)
    local m = type(item) == 'table' and item.metadata or nil
    if type(m) ~= 'table' then return nil end
    if BL.ValidFp(m.rm_fp) then return m.rm_fp end
    return B.Fp(m.serial)
end

local function initSecret()
    local s = GetConvar(C.SecretConvar, '')
    local good, why = RM.Crypto.CheckSecret(s, 32)
    if good then B.Secret = s B.SecretSource = 'convar' return true end
    if #s > 0 then
        RM.Log('ERROR', 'rm_ballistics: Convar %s wird ignoriert (%s). Eigenen zufaelligen Wert eintragen, nicht den Platzhalter.', C.SecretConvar, why)
    end
    B.SecretSource = 'database'
    local row = MySQL.scalar.await("SELECT v FROM rm_ballistics_kv WHERE k = 'secret'")
    if type(row) == 'string' and #row >= 32 then B.Secret = row return true end
    s = RM.Crypto.Token() .. RM.Crypto.Token()
    MySQL.insert.await("INSERT INTO rm_ballistics_kv (k, v) VALUES ('secret', ?) ON DUPLICATE KEY UPDATE v = v", { s })
    B.Secret = MySQL.scalar.await("SELECT v FROM rm_ballistics_kv WHERE k = 'secret'") or s
    RM.Log('WARN', 'rm_ballistics: neues Geheimnis erzeugt. Empfehlung: set %s "<geheim>" in der server.cfg.', C.SecretConvar)
    return #B.Secret >= 32
end

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------
function B.OfficeAt(src, extra)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, o in pairs(C.Offices) do
        if #(pc - o.coords) <= C.InteractRadius + (extra or 1.0) then return id, o end
    end
    return nil
end
function B.CityAt(coords)
    return RM.SafeExport('rm_core_bridge', 'GetCityAt', 'state', coords) or 'state'
end

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompt beim Gegenueber)
---------------------------------------------------------------------------
function B.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Zustimmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit (Server misst; Bewegung, Tod, Verlassen brechen ab)
---------------------------------------------------------------------------
function B.Timed(src, opts)
    if B.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    B.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = opts.seconds, label = opts.label, anim = opts.anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(opts.seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if opts.check then
            local okC, whyC = opts.check()
            if not okC then ok, why = false, whyC or 'cancelled' break end
        end
    end
    B.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = B.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

function B.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not B.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    local job = B.Busy[src]
    if job then job.cancelled = true end
    B.RunHooks('dropped', src)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_ballistics startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_ballistics startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_ballistics.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    if not initSecret() then
        RM.Log('ERROR', 'rm_ballistics: kein Geheimnis fuer das Riefenbild - Modul startet nicht.')
        return
    end
    for _, item in ipairs({ C.Collect.Bag, C.Collect.CasingItem, C.Collect.BulletItem, C.File.Item, C.Registry.DocumentItem }) do
        if not RM.SafeExport('rm_core_bridge', 'ItemExists', false, item) then
            RM.Log('WARN', 'rm_ballistics: Gegenstand %s fehlt in ox_inventory/data/items.lua.', item)
        end
    end
    B.RunHooks('ready')
    B.Ready = true
    RM.Log('INFO', 'rm_ballistics bereit (%d Spuren geladen, %d Dienststellen).', RM.TableSize(B.Scenes), RM.TableSize(C.Offices))
    while true do
        Wait(60000)
        B.RunHooks('tick', os.time())
    end
end)
