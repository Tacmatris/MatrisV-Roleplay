--[[
    rm_core_bridge :: server/main.lua
    Start-Sequenz, Spieler-Lebenszyklus, Charakter-Metadaten, Job-Delegation, Notify, Admin-Befehle.
]]

---------------------------------------------------------------------------
-- Adapter-Auswahl
---------------------------------------------------------------------------
local function selectAdapter()
    local wanted = Config.Framework
    if wanted ~= 'auto' then
        local a = Adapters[wanted]
        if not a then error('Unbekanntes Framework in Config.Framework: ' .. tostring(wanted)) end
        return a
    end
    for _, name in ipairs({ 'vorp', 'rsg' }) do
        if Adapters[name].detect() then return Adapters[name] end
    end
    return Adapters.standalone
end

---------------------------------------------------------------------------
-- Spieler-Lebenszyklus (von Adaptern aufgerufen)
---------------------------------------------------------------------------
local function publicPlayer(src)
    local p = Bridge.Players[src]
    if not p then return nil end
    return {
        source = src,
        cid = p.cid,
        identifier = p.identifier,
        firstname = p.firstname,
        lastname = p.lastname,
        name = p.name,
        cash = Bridge.GetMoney(src, 'cash'),
        gold = Bridge.GetMoney(src, 'gold'),
        job = Bridge.GetJob(src),
        playtime = Bridge.GetPlaytimeMinutes(src),
    }
end
Bridge.PublicPlayer = publicPlayer

local function loadCharMeta(cid)
    local rows = MySQL.query.await('SELECT k, v FROM rm_char_meta WHERE cid = ?', { cid }) or {}
    local meta = {}
    for _, r in ipairs(rows) do meta[r.k] = RM.JsonDecode(r.v, r.v) end
    Bridge.CharMeta[cid] = meta
end

function Bridge.OnCharacterLoaded(src, data)
    local cid = tostring(data.cid)
    local existing = Bridge.CidToSrc[cid]
    if existing and existing ~= src and GetPlayerName(existing) then
        Bridge.Audit(src, 'security', 'duplicate_character_session', { cid = cid, other = existing }, 3)
        DropPlayer(src, 'Dieser Charakter ist bereits online.')
        return
    end
    if Bridge.Players[src] and Bridge.Players[src].cid ~= cid then
        Bridge.OnCharacterUnloaded(src) -- Charakterwechsel
    end
    loadCharMeta(cid)
    Bridge.Players[src] = {
        source = src,
        cid = cid,
        identifier = data.identifier,
        license = Bridge.GetLicense(src),
        firstname = data.firstname or 'Unbekannt',
        lastname = data.lastname or '',
        name = RM.Trim(('%s %s'):format(data.firstname or '', data.lastname or '')),
        loadedAt = os.time(),
        sessionStart = os.time(),
    }
    Bridge.CidToSrc[cid] = src
    Bridge.SetPlayerState(src, 'rm_cid', cid)
    Bridge.SetPlayerState(src, 'rm_name', Bridge.Players[src].name)
    Bridge.Audit(src, 'session', 'character_loaded', { cid = cid })
    local pub = publicPlayer(src)
    TriggerEvent('rm:playerLoaded', src, pub)
    TriggerClientEvent('rm:playerLoaded', src, pub)
    if Bridge.Adapter and Bridge.Adapter.queueOffline then
        CreateThread(function() Bridge.FlushPendingMoney(src, cid) end)
    end
end

function Bridge.OnCharacterUnloaded(src)
    local p = Bridge.Players[src]
    if not p then return end
    Bridge.FlushPlaytime(src)
    TriggerEvent('rm:playerUnloaded', src, p.cid)
    Bridge.CidToSrc[p.cid] = nil
    Bridge.Players[src] = nil
    Bridge.CharMeta[p.cid] = nil
end

function Bridge.UpdateName(src, first, last)
    local p = Bridge.Players[src]
    if not p then return end
    p.firstname, p.lastname = first, last
    p.name = ('%s %s'):format(first, last)
    Bridge.SetPlayerState(src, 'rm_name', p.name)
    TriggerEvent('rm:playerRenamed', src, p.cid, p.name)
end

AddEventHandler('playerDropped', function(reason)
    local src = source
    if Bridge.Players[src] then
        Bridge.Audit(src, 'session', 'dropped', { reason = tostring(reason):sub(1, 120) })
    end
    Bridge.OnCharacterUnloaded(src)
    if Bridge.Adapter and Bridge.Adapter.onDrop then Bridge.Adapter.onDrop(src) end
    Bridge.StateShadow[src] = nil
end)

---------------------------------------------------------------------------
-- Charakter-Metadaten (frameworkunabhaengig, rm_char_meta)
---------------------------------------------------------------------------
function Bridge.GetCharMeta(cidOrSrc, key)
    local cid = type(cidOrSrc) == 'number' and Bridge.Players[cidOrSrc] and Bridge.Players[cidOrSrc].cid or tostring(cidOrSrc)
    local meta = Bridge.CharMeta[cid]
    if not meta then return nil end
    if key then return RM.DeepCopy(meta[key]) end
    return RM.DeepCopy(meta)
end

function Bridge.SetCharMeta(cidOrSrc, key, value)
    local cid = type(cidOrSrc) == 'number' and Bridge.Players[cidOrSrc] and Bridge.Players[cidOrSrc].cid or tostring(cidOrSrc)
    if type(key) ~= 'string' or #key > 64 then return false end
    local meta = Bridge.CharMeta[cid]
    if meta then meta[key] = value end
    if value == nil then
        MySQL.update('DELETE FROM rm_char_meta WHERE cid = ? AND k = ?', { cid, key })
    else
        MySQL.insert('INSERT INTO rm_char_meta (cid, k, v) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)',
            { cid, key, RM.JsonEncode(value) })
    end
    return true
end

---------------------------------------------------------------------------
-- Spielzeit
---------------------------------------------------------------------------
function Bridge.GetPlaytimeMinutes(src)
    local p = Bridge.Players[src]
    if not p then return 0 end
    local stored = tonumber((Bridge.CharMeta[p.cid] or {}).playtime) or 0
    return stored + (os.time() - p.sessionStart) // 60
end

function Bridge.FlushPlaytime(src)
    local p = Bridge.Players[src]
    if not p then return end
    local total = Bridge.GetPlaytimeMinutes(src)
    p.sessionStart = os.time()
    Bridge.SetCharMeta(p.cid, 'playtime', total)
end

CreateThread(function()
    while true do
        Wait(300000)
        for src in pairs(Bridge.Players) do Bridge.FlushPlaytime(src) end
    end
end)

---------------------------------------------------------------------------
-- Jobs: Delegation an rm_job_creator (Single Source of Truth)
---------------------------------------------------------------------------
local UNEMPLOYED = { name = 'unemployed', label = 'Arbeitslos', grade = 0, gradeLabel = '-', onDuty = false, faction = 'civil' }

function Bridge.GetJob(src)
    if RM.IsStarted('rm_job_creator') then
        local job = RM.SafeExport('rm_job_creator', 'GetActiveJob', nil, src)
        if job then return job end
    end
    return RM.DeepCopy(UNEMPLOYED)
end

function Bridge.SetJob(target, jobKey, grade)
    if not RM.IsStarted('rm_job_creator') then return false, 'job_creator_not_running' end
    return RM.SafeExport('rm_job_creator', 'AdminSetJob', false, target, jobKey, grade, Bridge.InvokingResource())
end

function Bridge.HasJobCapability(src, capability, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'job_creator_not_running' end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, capability, ctx)
end

--- Vom Job-Creator aufgerufen, um optional den Framework-Job zu spiegeln
function Bridge.MirrorFrameworkJob(src, jobKey, grade, label)
    if Bridge.Adapter and Bridge.Adapter.setFrameworkJob then
        Bridge.Adapter.setFrameworkJob(src, jobKey, grade, label)
    end
end

---------------------------------------------------------------------------
-- Notify
---------------------------------------------------------------------------
function Bridge.Notify(src, msg, ntype, duration)
    if Config.Notify.UseFrameworkNotify and Bridge.Adapter and Bridge.Adapter.notify then
        if Bridge.Adapter.notify(src, msg, ntype, duration) then return end
    end
    TriggerClientEvent('rm_core_bridge:notify', src, { msg = tostring(msg), type = ntype or 'info', duration = duration or Config.Notify.DefaultDuration })
end

---------------------------------------------------------------------------
-- State-Bag-Schutz: Client-Manipulation an rm_*-Keys wird zurueckgesetzt und geloggt
---------------------------------------------------------------------------
AddStateBagChangeHandler(nil, nil, function(bagName, key, value)
    if type(key) ~= 'string' or key:sub(1, 3) ~= 'rm_' then return end
    local src = tonumber(bagName:match('^player:(%d+)$'))
    if not src then return end
    local shadow = Bridge.StateShadow[src]
    local entry = shadow and shadow[key]
    if not entry then return end
    if RM.CanonicalJSON(value) == entry.enc then return end
    SetTimeout(0, function()
        if GetPlayerName(src) then
            Player(src).state:set(key, entry.value, true)
            Bridge.Audit(src, 'security', 'statebag_tamper', { key = key }, 3)
        end
    end)
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
Bridge.Export('IsReady', function() return Bridge.Ready end)
Bridge.Export('GetFrameworkName', function() return Bridge.AdapterName end)
Bridge.Export('IsPlayerLoaded', function(src) return Bridge.Players[tonumber(src)] ~= nil end)
Bridge.Export('GetPlayer', function(src) return publicPlayer(tonumber(src)) end)
Bridge.Export('GetCid', function(src) local p = Bridge.Players[tonumber(src)] return p and p.cid or nil end)
Bridge.Export('GetIdentifier', function(src) local p = Bridge.Players[tonumber(src)] return p and p.identifier or nil end)
Bridge.Export('GetLicense', function(src) return Bridge.GetLicense(tonumber(src)) end)
Bridge.Export('GetPlayerByCid', function(cid) return Bridge.CidToSrc[tostring(cid)] end)
Bridge.Export('GetCharName', function(src) local p = Bridge.Players[tonumber(src)] return p and p.name or nil end)
Bridge.Export('GetLoadedPlayers', function()
    local out = {}
    for src, p in pairs(Bridge.Players) do out[#out + 1] = { source = src, cid = p.cid, name = p.name } end
    return out
end)
Bridge.Export('GetCharMeta', Bridge.GetCharMeta)
Bridge.Export('SetCharMeta', Bridge.SetCharMeta)
Bridge.Export('GetPlaytimeMinutes', Bridge.GetPlaytimeMinutes)
Bridge.Export('GetJob', Bridge.GetJob)
Bridge.Export('SetJob', Bridge.SetJob)
Bridge.Export('HasJobCapability', Bridge.HasJobCapability)
Bridge.Export('MirrorFrameworkJob', Bridge.MirrorFrameworkJob)
Bridge.Export('Notify', Bridge.Notify)
Bridge.Export('SetPlayerState', Bridge.SetPlayerState)
Bridge.Export('IsAdmin', function(src, perm) return RM.IsAdmin(src, perm) end)

---------------------------------------------------------------------------
-- Admin-Befehle
---------------------------------------------------------------------------
local function adminOnly(src)
    if src == 0 or RM.IsAdmin(src, Config.AdminAce) then return true end
    RM.Notify(src, 'Keine Berechtigung.', 'error')
    return false
end

local function reply(src, msg)
    if src == 0 then print(msg) else RM.Notify(src, msg, 'info', 8000) end
end

RegisterCommand('saison', function(src, args)
    if not adminOnly(src) then return end
    if not args[1] then return reply(src, 'Aktuelle Jahreszeit: ' .. Bridge.World.Season) end
    local ok, err = Bridge.World.SetSeason(args[1], 'admin')
    Bridge.Audit(src, 'admin', 'set_season', { season = args[1], ok = ok })
    reply(src, ok and ('Jahreszeit gesetzt: ' .. args[1]) or ('Fehler: ' .. tostring(err)))
end, false)

RegisterCommand('wetter', function(src, args)
    if not adminOnly(src) then return end
    local region, wtype = args[1], args[2] and args[2]:upper()
    if not region or not wtype then return reply(src, 'Nutzung: /wetter <region> <TYP>') end
    local ok, err = Bridge.World.SetWeather(region, wtype)
    Bridge.Audit(src, 'admin', 'set_weather', { region = region, type = wtype, ok = ok })
    reply(src, ok and ('Wetter %s = %s'):format(region, wtype) or ('Fehler: ' .. tostring(err)))
end, false)

RegisterCommand('kasse', function(src, args)
    if not adminOnly(src) then return end
    local city = args[1]
    if not city then
        local parts = {}
        for k, t in pairs(Bridge.Treasury) do parts[#parts + 1] = ('%s: %s'):format(k, RM.FormatMoney(t.balance)) end
        table.sort(parts)
        return reply(src, table.concat(parts, ' | '))
    end
    local amount = RM.V.Int(args[2], -Config.Money.MaxTransaction, Config.Money.MaxTransaction)
    if not amount or amount == 0 then return reply(src, ('%s: %s'):format(city, RM.FormatMoney(Bridge.GetCityTreasury(city) or 0))) end
    local ok, res
    if amount > 0 then ok, res = Bridge.AddCityTreasury(city, amount, 'admin', src)
    else ok, res = Bridge.RemoveCityTreasury(city, -amount, 'admin', src) end
    Bridge.Audit(src, 'admin', 'treasury_adjust', { city = city, amount = amount, ok = ok }, 1)
    reply(src, ok and ('%s neu: %s'):format(city, RM.FormatMoney(res)) or ('Fehler: ' .. tostring(res)))
end, false)

RegisterCommand('rmgeld', function(src, args)
    if not adminOnly(src) then return end
    local target = RM.V.ServerId(args[1])
    local amount = RM.V.Int(args[2], 1, Config.Money.MaxTransaction)
    local currency = args[3] or 'cash'
    if not target or not amount then return reply(src, 'Nutzung: /rmgeld <id> <cent> [cash|gold]') end
    local ok, res = Bridge.AddMoney(target, amount, currency, 'admin_grant')
    Bridge.Audit(src, 'admin', 'money_grant', { target = target, amount = amount, currency = currency, ok = ok }, 2)
    reply(src, ok and ('Gutgeschrieben: %s'):format(RM.FormatMoney(amount)) or ('Fehler: ' .. tostring(res)))
end, false)

---------------------------------------------------------------------------
-- Start-Sequenz
---------------------------------------------------------------------------
CreateThread(function()
    local okMig = RM.RunMigrations({ 'sql/001_core.sql', 'sql/002_documents.sql', 'sql/003_wagers.sql', 'sql/004_money_pending.sql' })
    if not okMig then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen - Bridge bleibt NICHT bereit. Datenbank pruefen!')
        return
    end
    Wait(250) -- Framework-Ressourcen Zeit geben
    Bridge.Adapter = selectAdapter()
    Bridge.AdapterName = Bridge.Adapter.name
    Bridge.Adapter.init()
    Bridge.LoadTreasury()
    Docs.Init()
    Bridge.World.InitSeason()
    Bridge.World.InitWeather()
    Bridge.Ready = true
    GlobalState.rm_framework = Bridge.AdapterName
    GlobalState.rm_bridge_ready = true
    RM.Log('INFO', 'Bereit. Framework-Adapter: %s', Bridge.AdapterName)
    TriggerEvent('rm:bridgeReady', Bridge.AdapterName)
    Bridge.Adapter.loadAll()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for src in pairs(Bridge.Players) do Bridge.FlushPlaytime(src) end
end)
