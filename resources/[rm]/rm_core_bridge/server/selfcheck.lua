--[[
    rm_core_bridge :: server/selfcheck.lua
    Installations-Selbsttest fuer das ganze Paket. Liest nur, aendert nichts.

      Konsole:   rmcheck [voll] [bereich ...]
      Im Spiel:  /rmcheck [voll] [bereich ...]    (ACE rm.admin, Ausgabe in der F8-Konsole)

    Bereiche: plattform, ressourcen, datenbank, geheimnisse, items, rechte, abgaben, ace
    Ohne "voll" erscheinen nur Hinweise, Warnungen und Fehler. Beim Start laeuft der Test einmal
    (Config.SelfCheck.RunOnStart) und meldet nur Warnungen und Fehler.

    Paketwissen (Reihenfolge, Abhaengigkeiten, Migrationen, Items, Abgaben) steht in
    server/selfcheck_data.lua und wird mit tools/gen_selfcheck_data.lua erzeugt.
]]

SelfCheck = {}
local SC = SelfCheck
local CFG = Config.SelfCheck or {}

SC.Sections = { 'plattform', 'ressourcen', 'datenbank', 'geheimnisse', 'items', 'rechte', 'abgaben', 'ace' }
SC.Labels = {
    plattform = 'Plattform', ressourcen = 'Ressourcen', datenbank = 'Datenbank', geheimnisse = 'Geheimnisse',
    items = 'Items (ox_inventory)', rechte = 'Rechte (Job-Creator)', abgaben = 'Abgaben (rm_government)', ace = 'ACE-Rechte',
}

local TAG = { ok = '^2[OK]^7', info = '^5[HINWEIS]^7', warn = '^3[WARNUNG]^7', err = '^1[FEHLER]^7' }
local RANK = { ok = 1, info = 2, warn = 3, err = 4 }

---------------------------------------------------------------------------
-- Paketwissen, das nicht aus dem Code ableitbar ist
---------------------------------------------------------------------------
SC.External = {
    { name = 'oxmysql', required = true, what = 'Datenbank-Zugriff' },
    { name = 'ox_lib', required = true, what = 'Grundlage von ox_inventory und ox_target' },
    { name = 'ox_inventory', required = true, what = 'Inventar, Lager und Items' },
    { name = 'ox_target', required = false, what = 'Ziel-Interaktion an Laeden, Lagern und Tieren (inventory:target)' },
}

-- Ressourcen, die nicht neben dem Paket laufen sollen. provider: Name, der den Namen per "provide" stellt.
SC.Conflicts = {
    { name = 'vorp_inventory', provider = 'ox_inventory', what = 'ox_inventory ersetzt vorp_inventory; beide gleichzeitig ergeben doppelte Inventare und Dupes' },
    { name = 'rsg-inventory', what = 'ox_inventory ersetzt das RSG-Inventar; beide gleichzeitig ergeben doppelte Inventare und Dupes' },
}

-- VORP-Ressourcen, die neben dem Paket doppelt arbeiten (Stand: offizielles VORP-txAdmin-Rezept, vorp_core 3.4).
-- rm: Modul, das die Aufgabe uebernimmt; gemeldet wird nur, wenn es laeuft. Ohne rm gilt der Eintrag immer.
-- level warn: doppelte Auszahlung, Rechte oder Register; info: Ueberschneidung, kann bewusst bleiben.
SC.VorpOverlaps = {
    { name = 'vorp_paycheck', level = 'warn', rm = 'rm_job_creator', what = 'zahlt ein zweites Gehalt. Der Job-Creator spiegelt seine Berufe nach VORP; die Vorlage von vorp_paycheck bezahlt z. B. "doctor" im Dienst von vorp_medic' },
    { name = 'vorp_medic', level = 'warn', rm = 'rm_doctor', what = 'gibt dem gespiegelten Beruf "doctor" ein zweites Arztmenue (Wiederbeleben, Heilen) an Rechnungen und Verletzungsakte vorbei' },
    { name = 'vorp_police', level = 'warn', rm = 'rm_law', what = 'zweites Gefaengnis, Fesseln und Alarm; Rechte haengen am VORP-Job statt an den Job-Creator-Rechten' },
    { name = 'vorp_bossmanager', level = 'warn', rm = 'rm_job_creator', what = 'stellt ueber VORP-Jobs ein und entlaesst; die Bridge setzt solche Wechsel zurueck (Config.Vorp.RevertForeignJobChanges)' },
    { name = 'vorp_banking', level = 'warn', rm = 'rm_banking', what = 'zweite Bank mit eigenen Konten, ohne Ledger und ohne Gebuehren an die Stadtkasse' },
    { name = 'vorp_stores', level = 'warn', rm = 'rm_shops', what = 'zweite Laeden ohne Steueranteil, Bestand und Betriebslaeden' },
    { name = 'vorp_stables', level = 'warn', rm = 'rm_stables', what = 'zweites Pferderegister; Tierarzt, Zureiter und Konvois kennen nur rm_stables' },
    { name = 'vorp_wildhorse', level = 'warn', rm = 'rm_wrangler', what = 'zweiter Verkauf von Wildpferden ohne Tagesquote und Betriebskasse' },
    { name = 'vorp_hunting', level = 'warn', rm = 'rm_hunting_tanning', what = 'zweiter Metzger ohne Jagdschein, Schonzeit und Marktsaettigung' },
    { name = 'vorp_housing', level = 'warn', rm = 'rm_housing', what = 'zweite Hausverwaltung und Tuerrechte' },
    { name = 'vorp_mailbox', level = 'warn', rm = 'rm_postal_stagecoach', what = 'zweite Post (Telegramme) neben Postfaechern und Telegrafenamt' },
    { name = 'vorp_postman', level = 'warn', rm = 'rm_postal_stagecoach', what = 'zweiter Postboten-Beruf' },
    { name = 'vorp_billing', level = 'warn', rm = 'rm_law', what = 'Rechnungen am Akten- und Kassensystem vorbei (Arztrechnungen in rm_doctor, Bussgelder in rm_law)' },
    { name = 'vorp_saloons', level = 'warn', rm = 'rm_saloon', what = 'zweiter Saloon-Betrieb' },
    { name = 'vorp_fishing', level = 'info', rm = 'rm_civil_licenses', what = 'Angeln ueberall mit eigenen Koedern, ohne den Angelschein und die Fangkappe von rm_civil_licenses' },
    { name = 'vorp_herbs', level = 'info', rm = 'rm_civil_licenses', what = 'zusaetzliches Kraeutersammeln neben den Sammelstellen (andere Items)' },
    { name = 'vorp_mining', level = 'info', rm = 'rm_economy_jobs', what = 'freier Bergbau neben den Abbaustellen der Minengesellschaft' },
    { name = 'vorp_lumberjack', level = 'info', rm = 'rm_economy_jobs', what = 'freies Holzfaellen neben den Abbaustellen des Saegewerks' },
    { name = 'vorp_crafting', level = 'info', rm = 'rm_blacksmith', what = 'zweites Handwerkssystem; Job-Sperren dort nutzen die Job-Creator-Schluessel' },
    { name = 'vorp_weaponsv2', level = 'info', what = 'Waffenkauf dort laeuft ohne Waffenschein und Steueranteil (der ox-Buechsenmacher hat beides); fuer Waffenanpassung kann es bleiben' },
    { name = 'vorp_utils', level = 'info', what = 'laut eigener Anleitung veraltet ("DO NOT USE"); kein Skript des VORP-Rezepts braucht es' },
}

SC.Core = { rm_core_bridge = true, rm_job_creator = true }

-- Rechte, die bestehende Server im Editor (/jobadmin) nachtragen. Der Spaetstart legt nur neue Berufe an.
SC.ManualCaps = {
    { job = 'sheriff', grade = 2, cap = 'law.tunnel_seal', res = 'rm_smuggler_tunnels', part = 5 },
    { job = 'sheriff', grade = 2, cap = 'law.identify_alias', res = 'rm_aliases', part = 5 },
    { job = 'marshal', grade = 0, cap = 'law.tunnel_seal', res = 'rm_smuggler_tunnels', part = 5 },
    { job = 'marshal', grade = 0, cap = 'law.identify_alias', res = 'rm_aliases', part = 5 },
    { job = 'marshal', grade = 0, cap = 'ballistics.register', res = 'rm_ballistics', part = 5 },
    { job = 'customs', grade = 1, cap = 'law.tunnel_seal', res = 'rm_smuggler_tunnels', part = 5 },
    { job = 'tax_collector', grade = 1, cap = 'economy.audit_company', res = 'rm_laundering', part = 5 },
    { job = 'sheriff', grade = 1, cap = 'hunt.warden', res = 'rm_hunting_tanning', part = 6 },
    { job = 'marshal', grade = 0, cap = 'hunt.warden', res = 'rm_hunting_tanning', part = 6 },
    { job = 'sheriff', grade = 0, cap = 'market.inspect', res = 'rm_player_markets', part = 9 },
    { job = 'mayor_office', grade = 0, cap = 'archive.write_official', res = 'rm_archives', part = 9 },
}

-- Rechte der Bandenvorlage (tpl_gang). Banden, die vor Teil 5 angelegt wurden, haben sie nicht.
SC.GangFaction = 'criminal'
SC.GangCaps = {
    { cap = 'crime.rob_store', res = 'rm_justice_crime' },
    { cap = 'crime.rob_bank', res = 'rm_justice_crime' },
    { cap = 'gang.turf_war', res = 'rm_gangs_turf' },
    { cap = 'smuggle.tunnel_build', res = 'rm_smuggler_tunnels' },
    { cap = 'launder.operate', res = 'rm_laundering' },
}

-- ACE-Objekte, die niemals builtin.everyone gehoeren duerfen
SC.AdminAces = { 'rm.admin', 'rm.jobcreator', 'rm.legacy.admin' }

---------------------------------------------------------------------------
-- Reine Hilfsfunktionen (ohne Natives, getestet in tests/test_teil10.lua)
---------------------------------------------------------------------------

--- Argumente der Befehlszeile: voll, hilfe und Bereiche. Rueckgabe: { full, help, sections = set|nil, unknown = {} }
function SC.ParseArgs(args)
    local out = { full = false, help = false, sections = nil, unknown = {} }
    local valid = {}
    for _, s in ipairs(SC.Sections) do valid[s] = true end
    for _, a in ipairs(args or {}) do
        local w = tostring(a):lower()
        if w == 'voll' or w == 'alles' then out.full = true
        elseif w == 'hilfe' or w == 'help' or w == '?' then out.help = true
        elseif valid[w] then
            out.sections = out.sections or {}
            out.sections[w] = true
        else
            out.unknown[#out.unknown + 1] = w
        end
    end
    return out
end

--- Bewertung eines Convar-Geheimnisses. other: anderes Geheimnis zum Vergleich (gleicher Wert = Warnung)
--- Rueckgabe: level, text
function SC.EvalSecret(convar, value, minLen, other, fallbackText)
    value = value or ''
    if value == '' then
        return 'warn', ('%s nicht gesetzt: %s Vor dem Live-Start einen eigenen Wert setzen, ein spaeterer Wechsel macht alle bisherigen Siegel ungueltig.'):format(convar, fallbackText)
    end
    local ok, why = RM.Crypto.CheckSecret(value, minLen)
    if not ok then
        local reason = ({ too_short = ('kuerzer als %d Zeichen'):format(minLen), placeholder = 'Platzhalter aus der Vorlage', low_entropy = 'zu wenige verschiedene Zeichen' })[why] or why
        return 'err', ('%s wird abgelehnt (%s). Das Paket nutzt stattdessen den Wert aus der Datenbank.'):format(convar, reason)
    end
    if other and other ~= '' and RM.Crypto.Equals(value, other) then
        return 'warn', ('%s hat denselben Wert wie ein anderes Siegel-Geheimnis. Fuer jedes Geheimnis einen eigenen Wert setzen.'):format(convar)
    end
    return 'ok', ('%s gesetzt (%d Zeichen).'):format(convar, #value)
end

--- Hinweise zum Datenbank-Zugang (ohne den Wert je auszugeben)
function SC.DbAccessWarnings(conn)
    local out = {}
    if type(conn) ~= 'string' or conn == '' then return out end
    local user = conn:match('^mysql://([^:@/]+)') or conn:match('[Uu]ser%s*=%s*([^;]+)') or conn:match('[Uu]ser[Ii]d%s*=%s*([^;]+)')
    if user and user:lower() == 'root' then
        out[#out + 1] = 'Die Datenbank wird als root angesprochen. Eigenen Benutzer mit Rechten nur auf diese Datenbank anlegen.'
    end
    local noPass = conn:match('^mysql://[^:@/]+@') ~= nil
    local pass = conn:match('[Pp]assword%s*=%s*([^;]*)')
    if noPass or (pass ~= nil and pass == '') then
        out[#out + 1] = 'Der Datenbank-Zugang hat kein Passwort.'
    end
    return out
end

--- "10.11.6-MariaDB-1" / "8.0.36" -> kind, major, minor, patch
function SC.ParseDbVersion(v)
    if type(v) ~= 'string' then return nil end
    local major, minor, patch = v:match('^(%d+)%.(%d+)%.?(%d*)')
    if not major then return nil end
    local kind = v:lower():find('mariadb', 1, true) and 'mariadb' or 'mysql'
    return kind, tonumber(major), tonumber(minor), tonumber(patch) or 0
end

--- Mindestversionen wegen der CHECK-Bedingungen in den Tabellen: MariaDB 10.2, MySQL 8.0.16
function SC.DbVersionOk(kind, major, minor, patch)
    if not kind then return false end
    if kind == 'mariadb' then return major > 10 or (major == 10 and minor >= 2) end
    return major > 8 or (major == 8 and (minor > 0 or (patch or 0) >= 16))
end

--- Hat ein Beruf (Definition aus GetJobDefinition) ein Recht auf irgendeinem Rang? Rueckgabe: grade|nil
function SC.CapGrade(def, cap)
    if type(def) ~= 'table' or type(def.grades) ~= 'table' then return nil end
    local best
    for _, g in ipairs(def.grades) do
        if type(g.caps) == 'table' and g.caps[cap] ~= nil then
            if not best or g.grade < best then best = g.grade end
        end
    end
    return best
end

--- Rechte in einer Berufsdefinition, die das Register nicht kennt
function SC.UnknownCaps(def, registry)
    local out, seen = {}, {}
    if type(def) ~= 'table' or type(def.grades) ~= 'table' or type(registry) ~= 'table' then return out end
    for _, g in ipairs(def.grades) do
        for cap in pairs(g.caps or {}) do
            if registry[cap] == nil and not seen[cap] then
                seen[cap] = true
                out[#out + 1] = cap
            end
        end
    end
    table.sort(out)
    return out
end

local function joinShort(list, max)
    max = max or 8
    if #list <= max then return table.concat(list, ', ') end
    local head = {}
    for i = 1, max do head[i] = list[i] end
    return ('%s und %d weitere'):format(table.concat(head, ', '), #list - max)
end
SC.JoinShort = joinShort

---------------------------------------------------------------------------
-- Bericht
---------------------------------------------------------------------------
local function newReport()
    return { lines = {}, count = { ok = 0, info = 0, warn = 0, err = 0 }, started = GetGameTimer() }
end

local function add(r, section, level, text, ...)
    if select('#', ...) > 0 then text = text:format(...) end
    r.lines[#r.lines + 1] = { section = section, level = level, text = text }
    r.count[level] = r.count[level] + 1
end

local function state(res) return GetResourceState(res) end
local function started(res) return state(res) == 'started' end
local function version(res)
    local v = GetResourceMetadata(res, 'version', 0)
    return (v and v ~= '') and v or '?'
end

local function dataByName()
    local map = {}
    for _, e in ipairs(SelfCheckData and SelfCheckData.Resources or {}) do map[e.name] = e end
    return map
end

---------------------------------------------------------------------------
-- Bereiche
---------------------------------------------------------------------------
local Run = {}

function Run.plattform(r)
    local S = 'plattform'
    local game = GetConvar('gamename', '')
    if game == 'rdr3' then add(r, S, 'ok', 'gamename = rdr3')
    else add(r, S, 'err', 'gamename ist "%s", erwartet wird rdr3 (set gamename rdr3).', game) end

    local onesync = GetConvar('onesync', 'off')
    if onesync == 'off' or onesync == 'false' then
        add(r, S, 'err', 'OneSync ist aus. ox_inventory und die State-Bags des Pakets brauchen "set onesync on".')
    else
        add(r, S, 'ok', 'OneSync: %s', onesync)
    end

    if _VERSION == 'Lua 5.4' then add(r, S, 'ok', 'Lua 5.4 aktiv')
    else add(r, S, 'err', 'Laufzeit meldet %s; alle Manifeste verlangen lua54 \'yes\'.', tostring(_VERSION)) end

    if Bridge.Ready then
        add(r, S, 'ok', 'Bridge bereit, Framework-Adapter: %s (Config.Framework = %s)', tostring(Bridge.AdapterName), tostring(Config.Framework))
    else
        add(r, S, 'err', 'Bridge ist nicht bereit (Migration oder Adapter fehlgeschlagen, siehe Konsole).')
    end
    if Bridge.AdapterName == 'standalone' and (started('vorp_core') or started('rsg-core')) then
        add(r, S, 'err', 'Ein Framework laeuft, die Bridge nutzt aber standalone. Startreihenfolge pruefen (Framework vor rm_core_bridge) oder Config.Framework setzen.')
    elseif started('ox_inventory') and Bridge.Ready and Bridge.AdapterName ~= 'vorp' then
        add(r, S, 'err', 'Der mitgelieferte ox_inventory-Port setzt VORP voraus, die Bridge laeuft aber mit "%s". vorp_core vor rm_core_bridge starten.', tostring(Bridge.AdapterName))
    end

    local invFw = GetConvar('inventory:framework', '')
    if started('ox_inventory') then
        if Bridge.AdapterName == 'vorp' and invFw ~= 'vorp' then
            add(r, S, 'err', 'inventory:framework ist "%s", fuer VORP muss es "vorp" sein (setr inventory:framework "vorp").', invFw)
        elseif invFw ~= '' then
            add(r, S, 'ok', 'inventory:framework = %s', invFw)
        end
        if started('ox_target') and GetConvar('inventory:target', 'false') ~= 'true' then
            add(r, S, 'info', 'ox_target laeuft, inventory:target ist aber nicht true. Laeden und Lager nutzen dann Tasten statt Ziel-Auswahl.')
        end
    end

    if Bridge.AdapterName == 'vorp' then
        add(r, S, 'ok', 'vorp_core %s (Adapter geprueft gegen 3.4)', version('vorp_core'))
        local key = GetConvar('steam_webApiKey', '')
        if key == '' or key == 'none' then
            add(r, S, 'info', 'steam_webApiKey ist nicht gesetzt. VORP laesst nur Spieler mit Steam-Kennung herein und braucht den Schluessel laut eigenem Aenderungsprotokoll (3.4) fuer Steam-Namen: set steam_webApiKey "..." (steamcommunity.com/dev/apikey).')
        end
    end

    if started('weathersync') and (Config.Weather.ApplyToClients or Config.Time.SyncClients) then
        add(r, S, 'warn', 'weathersync laeuft und die Bridge setzt Wetter oder Zeit ebenfalls (Config.Weather.ApplyToClients / Config.Time.SyncClients). Nur eines von beiden nutzen.')
    end
end

function Run.ressourcen(r)
    local S = 'ressourcen'
    for _, e in ipairs(SC.External) do
        if started(e.name) then
            add(r, S, 'ok', '%s %s laeuft', e.name, version(e.name))
        elseif e.required then
            add(r, S, 'err', '%s laeuft nicht (%s): %s', e.name, state(e.name), e.what)
        else
            add(r, S, 'warn', '%s laeuft nicht (%s): %s', e.name, state(e.name), e.what)
        end
    end
    for _, c in ipairs(SC.Conflicts) do
        if started(c.name) then
            -- per "provide" gestellte Namen haben keinen eigenen Ordner oder zeigen auf den Anbieter
            local path = GetResourcePath(c.name)
            local aliased = c.provider and started(c.provider) and (not path or path == '' or path == GetResourcePath(c.provider))
            if not aliased then add(r, S, 'err', '%s laeuft: %s.', c.name, c.what) end
        end
    end
    for _, o in ipairs(SC.VorpOverlaps) do
        if started(o.name) and (not o.rm or started(o.rm)) then
            if o.rm then add(r, S, o.level, '%s laeuft neben %s: %s.', o.name, o.rm, o.what)
            else add(r, S, o.level, '%s laeuft: %s.', o.name, o.what) end
        end
    end

    local data = SelfCheckData and SelfCheckData.Resources or {}
    local byName = dataByName()
    local missingCount = 0
    for _, e in ipairs(data) do
        local st = state(e.name)
        if st == 'started' then
            local missing = {}
            for _, d in ipairs(e.needs) do if not started(d) then missing[#missing + 1] = d end end
            local ready = true
            if e.name == 'rm_core_bridge' then ready = Bridge.Ready == true
            elseif e.ready then ready = RM.SafeExport(e.name, 'IsReady', false) == true end
            if #missing > 0 then
                add(r, S, 'err', '%s laeuft ohne %s.', e.name, table.concat(missing, ', '))
            elseif not ready then
                add(r, S, 'err', '%s %s laeuft, meldet sich aber nicht bereit (Migration oder Startfehler, siehe Konsole).', e.name, version(e.name))
            else
                add(r, S, 'ok', '%s %s bereit', e.name, version(e.name))
            end
            local soft = {}
            for _, d in ipairs(e.soft) do if byName[d] and not started(d) then soft[#soft + 1] = d end end
            if #soft > 0 then
                add(r, S, 'info', '%s: ohne %s entfallen die zugehoerigen Verknuepfungen (z. B. Zahlung, Steuer, Akte).', e.name, joinShort(soft, 6))
            end
        elseif SC.Core[e.name] then
            add(r, S, 'err', '%s laeuft nicht (%s). Ohne Bridge und Job-Creator startet kein Modul.', e.name, st)
        elseif st == 'missing' then
            missingCount = missingCount + 1
            add(r, S, 'info', '%s ist nicht installiert (optional).', e.name)
        else
            local dependents = {}
            for _, o in ipairs(data) do
                for _, d in ipairs(o.needs) do if d == e.name and state(o.name) ~= 'missing' then dependents[#dependents + 1] = o.name end end
            end
            if #dependents > 0 then
                add(r, S, 'err', '%s ist installiert, aber nicht gestartet (%s). Davon haengen ab: %s.', e.name, st, joinShort(dependents, 6))
            else
                add(r, S, 'warn', '%s ist installiert, aber nicht gestartet (%s). ensure in der server.cfg pruefen.', e.name, st)
            end
        end
    end

    -- Unbekannte rm_-Ressourcen (eigene Erweiterungen oder Reste alter Staende)
    local unknown = {}
    for i = 0, GetNumResources() - 1 do
        local name = GetResourceByFindIndex(i)
        if name and name:sub(1, 3) == 'rm_' and not byName[name] then unknown[#unknown + 1] = name end
    end
    table.sort(unknown)
    if #unknown > 0 then
        add(r, S, 'info', 'Weitere rm_-Ressourcen ausserhalb des Pakets: %s', joinShort(unknown, 8))
    end
end

function Run.datenbank(r)
    local S = 'datenbank'
    if not started('oxmysql') or not MySQL then
        add(r, S, 'err', 'oxmysql laeuft nicht, Datenbank-Pruefung uebersprungen.')
        return
    end
    local t0 = GetGameTimer()
    local okV, dbVersion = pcall(MySQL.scalar.await, 'SELECT VERSION()')
    local ms = GetGameTimer() - t0
    if not okV or not dbVersion then
        add(r, S, 'err', 'Keine Antwort der Datenbank (mysql_connection_string pruefen).')
        return
    end
    if SC.DbVersionOk(SC.ParseDbVersion(dbVersion)) then add(r, S, 'ok', 'Datenbank %s', dbVersion)
    else add(r, S, 'err', 'Datenbank %s ist zu alt: CHECK-Bedingungen brauchen MariaDB ab 10.2 oder MySQL ab 8.0.16.', dbVersion) end

    if ms > (CFG.SlowQueryMs or 250) then add(r, S, 'warn', 'Antwortzeit %d ms fuer eine leere Abfrage. Datenbank naeher an den Server legen oder Last pruefen.', ms)
    else add(r, S, 'ok', 'Antwortzeit %d ms', ms) end

    for _, w in ipairs(SC.DbAccessWarnings(GetConvar('mysql_connection_string', ''))) do add(r, S, 'warn', w) end

    local okC, cs = pcall(MySQL.single.await, 'SELECT @@character_set_database AS c, UNIX_TIMESTAMP() AS t')
    if okC and cs then
        if cs.c ~= 'utf8mb4' then
            add(r, S, 'warn', 'Zeichensatz der Datenbank ist %s. Die Tabellen des Pakets setzen utf8mb4 selbst; fuer Fremdtabellen utf8mb4 empfohlen.', tostring(cs.c))
        else
            add(r, S, 'ok', 'Zeichensatz utf8mb4')
        end
        local skew = math.abs((tonumber(cs.t) or os.time()) - os.time())
        if skew > (CFG.ClockSkewSec or 120) then
            add(r, S, 'warn', 'Server-Uhr und Datenbank-Uhr weichen um %d s ab. Fristen (Pacht, Auktionen, Wahlen) rechnen dann falsch; NTP auf beiden Rechnern einrichten.', skew)
        end
    end

    local okT, resT = pcall(MySQL.transaction.await, { 'SELECT 1' })
    if okT and resT then add(r, S, 'ok', 'Transaktionen verfuegbar')
    else add(r, S, 'err', 'Transaktionen schlagen fehl. Das Paket bucht Geld und Items nur in Transaktionen (oxmysql aktualisieren).') end

    local okM, rows = pcall(MySQL.query.await, 'SELECT resource, file, checksum FROM rm_migrations')
    if not okM or type(rows) ~= 'table' then
        add(r, S, 'err', 'Tabelle rm_migrations fehlt oder ist nicht lesbar.')
        return
    end
    local applied = {}
    for _, row in ipairs(rows) do
        applied[row.resource] = applied[row.resource] or {}
        applied[row.resource][row.file] = row.checksum
    end
    local total, changed = 0, 0
    for _, e in ipairs(SelfCheckData and SelfCheckData.Resources or {}) do
        if started(e.name) then
            for _, file in ipairs(e.migrations) do
                local sum = applied[e.name] and applied[e.name][file]
                if not sum then
                    add(r, S, 'err', '%s: Migration %s ist nicht angewendet (Fehler beim Start, siehe Konsole).', e.name, file)
                else
                    total = total + 1
                    local content = LoadResourceFile(e.name, file)
                    if not content then
                        add(r, S, 'warn', '%s: Migrationsdatei %s fehlt im Ressourcenordner.', e.name, file)
                    elseif RM.Crypto.Sha256(content) ~= sum then
                        changed = changed + 1
                        add(r, S, 'warn', '%s: %s wurde nach dem Anwenden veraendert. Aenderungen gehoeren in eine neue Datei (002_*.sql).', e.name, file)
                    end
                end
            end
        end
    end
    if changed == 0 then add(r, S, 'ok', '%d Migrationen angewendet und unveraendert', total) end
end

function Run.geheimnisse(r)
    local S = 'geheimnisse'
    local docCv = Config.Documents.SecretConvar
    local minLen = Config.Documents.MinSecretLength
    local docVal = GetConvar(docCv, '')
    local lvl, text = SC.EvalSecret(docCv, docVal, minLen, nil, 'Das Siegel-Geheimnis liegt nur in der Datenbank (rm_kv); wer einen Datenbank-Auszug hat, kann Dokumente faelschen.')
    add(r, S, lvl, text)
    if Docs and not Docs.secret then
        add(r, S, 'err', 'Kein Siegel-Geheimnis geladen: signierte Dokumente sind abgeschaltet.')
    end
    if started('rm_ballistics') then
        local bCv = 'rm_ballistics_secret'
        local l2, t2 = SC.EvalSecret(bCv, GetConvar(bCv, ''), 32, docVal, 'Das Riefenbild-Geheimnis liegt nur in der Datenbank (rm_ballistics_kv).')
        add(r, S, l2, t2)
    end
end

function Run.items(r)
    local S = 'items'
    if not started('ox_inventory') then
        add(r, S, 'err', 'ox_inventory laeuft nicht, Item-Pruefung uebersprungen.')
        return
    end
    local total, missingTotal = 0, 0
    for _, e in ipairs(SelfCheckData and SelfCheckData.Resources or {}) do
        if started(e.name) and #e.items > 0 then
            local missing, unlinked = {}, {}
            for _, name in ipairs(e.items) do
                total = total + 1
                local ok, d = pcall(function() return exports.ox_inventory:Items(name) end)
                if not ok or type(d) ~= 'table' then
                    missing[#missing + 1] = name
                elseif e.uses[name] and d.cb == nil and not (type(d.server) == 'table' and d.server.export) then
                    unlinked[#unlinked + 1] = ('%s (server.export = \'%s.%s\')'):format(name, e.name, e.uses[name])
                end
            end
            missingTotal = missingTotal + #missing
            if #missing > 0 then
                add(r, S, 'err', '%s: %d Items fehlen in ox_inventory/data/items.lua: %s', e.name, #missing, joinShort(missing, 8))
            end
            if #unlinked > 0 then
                add(r, S, 'err', '%s: Items ohne Verknuepfung, Benutzen bewirkt nichts: %s', e.name, joinShort(unlinked, 4))
            end
        end
    end
    if missingTotal == 0 then add(r, S, 'ok', '%d Item-Bezuege der gestarteten Module vorhanden', total) end
end

function Run.rechte(r)
    local S = 'rechte'
    if not started('rm_job_creator') or RM.SafeExport('rm_job_creator', 'IsReady', false) ~= true then
        add(r, S, 'err', 'rm_job_creator ist nicht bereit, Rechte-Pruefung uebersprungen.')
        return
    end
    local registry = RM.SafeExport('rm_job_creator', 'GetCapabilities', {}) or {}
    local regCount = 0
    for _ in pairs(registry) do regCount = regCount + 1 end
    add(r, S, 'ok', '%d Rechte im Register', regCount)

    local defs = {}
    local function def(job)
        if defs[job] == nil then defs[job] = RM.SafeExport('rm_job_creator', 'GetJobDefinition', false, job) or false end
        return defs[job] or nil
    end

    for _, m in ipairs(SC.ManualCaps) do
        if started(m.res) then
            local d = def(m.job)
            if not d then
                add(r, S, 'info', 'Beruf %s fehlt; %s (%s) wird von niemandem genutzt.', m.job, m.cap, m.res)
            else
                local g = SC.CapGrade(d, m.cap)
                if g then
                    add(r, S, 'ok', '%s hat %s (ab Rang %d)', m.job, m.cap, g)
                else
                    add(r, S, 'warn', '%s fehlt %s (Teil %d, %s). Im Editor (/jobadmin) bei Rang %d nachtragen, sonst lehnt das Modul mit no_capability ab.', m.job, m.cap, m.part, m.res, m.grade)
                end
            end
        end
    end

    local jobs = RM.SafeExport('rm_job_creator', 'GetJobs', {}) or {}
    local keys = {}
    for k in pairs(jobs) do keys[#keys + 1] = k end
    table.sort(keys)
    local unknownTotal = 0
    for _, k in ipairs(keys) do
        local d = def(k)
        if d then
            local unknown = SC.UnknownCaps(d, registry)
            if #unknown > 0 then
                unknownTotal = unknownTotal + #unknown
                add(r, S, 'warn', 'Beruf %s nennt unbekannte Rechte: %s (Tippfehler oder Modul entfernt).', k, joinShort(unknown, 6))
            end
            if jobs[k].faction == SC.GangFaction then
                local missing = {}
                for _, gc in ipairs(SC.GangCaps) do
                    if started(gc.res) and not SC.CapGrade(d, gc.cap) then missing[#missing + 1] = gc.cap end
                end
                if #missing > 0 then
                    add(r, S, 'info', 'Bande %s hat %s nicht. Gewollt? Sonst wie in der Vorlage tpl_gang nachtragen.', k, joinShort(missing, 6))
                end
            end
        end
    end
    if unknownTotal == 0 then add(r, S, 'ok', '%d Berufe ohne unbekannte Rechte', #keys) end
end

function Run.abgaben(r)
    local S = 'abgaben'
    if not started('rm_government') then
        add(r, S, 'info', 'rm_government laeuft nicht: Einnahmen der Module bleiben steuerfrei.')
        return
    end
    local kinds, users = {}, {}
    for _, e in ipairs(SelfCheckData and SelfCheckData.Resources or {}) do
        if started(e.name) then
            for _, k in ipairs(e.taxes) do
                if not kinds[k] then kinds[k] = true users[#users + 1] = k end
            end
        end
    end
    table.sort(users)
    local missing = {}
    for _, k in ipairs(users) do
        local bp = RM.SafeExport('rm_government', 'GetTaxRateBp', nil, 'state', k)
        if bp == nil then missing[#missing + 1] = k end
    end
    if #missing > 0 then
        add(r, S, 'warn', 'Abgabearten fehlen in rm_government Config.Taxes: %s. Diese Einnahmen bleiben steuerfrei.', table.concat(missing, ', '))
    else
        add(r, S, 'ok', 'Abgabearten vorhanden: %s', #users > 0 and table.concat(users, ', ') or '-')
    end
end

function Run.ace(r)
    local S = 'ace'
    for _, ace in ipairs(SC.AdminAces) do
        if IsPrincipalAceAllowed('builtin.everyone', ace) then
            add(r, S, 'err', '%s ist builtin.everyone erlaubt: jeder Spieler ist Admin. Zeile in der server.cfg entfernen.', ace)
        end
    end
    if IsPrincipalAceAllowed('group.admin', Config.AdminAce) then
        add(r, S, 'ok', 'group.admin hat %s', Config.AdminAce)
    else
        add(r, S, 'warn', 'group.admin hat %s nicht. Ohne eigene Gruppe kann nur die Konsole administrieren (add_ace group.admin %s allow).', Config.AdminAce, Config.AdminAce)
    end
    if started('rm_church_legacy') and not IsPrincipalAceAllowed('group.admin', 'rm.legacy.admin') and not IsPrincipalAceAllowed('group.admin', Config.AdminAce) then
        add(r, S, 'info', 'Todeserklaerung per Befehl nur ueber die Konsole (ACE rm.legacy.admin oder rm.admin fehlt).')
    end
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------
SC.Running = false

--- Fuehrt den Test aus. opts.sections = set|nil (nil = alle). Rueckgabe: Bericht
function SC.Run(opts)
    opts = opts or {}
    local r = newReport()
    for _, s in ipairs(SC.Sections) do
        if not opts.sections or opts.sections[s] then
            local ok, err = pcall(Run[s], r)
            if not ok then add(r, s, 'err', 'Pruefung abgebrochen: %s', tostring(err)) end
        end
    end
    r.ms = GetGameTimer() - r.started
    return r
end

function SC.Format(r, minLevel)
    local out, last = {}, nil
    local min = RANK[minLevel or 'info']
    for _, l in ipairs(r.lines) do
        if RANK[l.level] >= min then
            if l.section ~= last then
                out[#out + 1] = ('^6== %s ==^7'):format(SC.Labels[l.section] or l.section)
                last = l.section
            end
            out[#out + 1] = ('%s %s'):format(TAG[l.level], l.text)
        end
    end
    out[#out + 1] = ('^6RM-Selbsttest:^7 %d OK, %d Hinweise, %d Warnungen, %d Fehler (%d ms)'):format(r.count.ok, r.count.info, r.count.warn, r.count.err, r.ms or 0)
    return out
end

local function usage()
    return {
        'Nutzung: rmcheck [voll] [bereich ...]',
        'Bereiche: ' .. table.concat(SC.Sections, ', '),
        'Ohne "voll" erscheinen nur Hinweise, Warnungen und Fehler.',
    }
end

local lastRun = {}

RegisterCommand('rmcheck', function(src, args)
    if src ~= 0 and not RM.IsAdmin(src, Config.AdminAce) then
        RM.Notify(src, 'Keine Berechtigung.', 'error')
        return
    end
    local p = SC.ParseArgs(args)
    if p.help or #p.unknown > 0 then
        local lines = usage()
        if #p.unknown > 0 then table.insert(lines, 1, 'Unbekannt: ' .. table.concat(p.unknown, ', ')) end
        if src == 0 then for _, l in ipairs(lines) do print(l) end
        else TriggerClientEvent('rm_core_bridge:selfcheck', src, { lines = lines }) end
        return
    end
    if SC.Running then
        if src == 0 then print('RM-Selbsttest laeuft bereits.') else RM.Notify(src, 'Der Selbsttest laeuft bereits.', 'error') end
        return
    end
    if src ~= 0 then
        local now = os.time()
        if lastRun[src] and now - lastRun[src] < (CFG.CooldownSec or 15) then
            RM.Notify(src, 'Bitte kurz warten, bevor du den Selbsttest erneut startest.', 'error')
            return
        end
        lastRun[src] = now
    end
    SC.Running = true
    CreateThread(function()
        local ok, r = pcall(SC.Run, { sections = p.sections })
        SC.Running = false
        if not ok then
            if src == 0 then print('RM-Selbsttest abgebrochen: ' .. tostring(r)) else RM.Notify(src, 'Selbsttest abgebrochen (siehe Server-Konsole).', 'error') end
            RM.Log('ERROR', 'Selbsttest abgebrochen: %s', tostring(r))
            return
        end
        local lines = SC.Format(r, p.full and 'ok' or 'info')
        Bridge.Audit(src, 'admin', 'selfcheck', { ok = r.count.ok, warn = r.count.warn, err = r.count.err }, 0)
        if src == 0 then
            for _, l in ipairs(lines) do print(l) end
        else
            local max = CFG.MaxLines or 500
            if #lines > max then
                local cut = {}
                for i = 1, max - 1 do cut[i] = lines[i] end
                cut[max] = lines[#lines]
                lines = cut
            end
            TriggerClientEvent('rm_core_bridge:selfcheck', src, { lines = lines })
            local nType = r.count.err > 0 and 'error' or (r.count.warn > 0 and 'warning' or 'success')
            RM.Notify(src, ('Selbsttest: %d Fehler, %d Warnungen. Einzelheiten in der F8-Konsole.'):format(r.count.err, r.count.warn), nType, 8000)
        end
    end)
end, false)

AddEventHandler('playerDropped', function() lastRun[source] = nil end)

-- Einmal nach dem Start, nur Warnungen und Fehler
AddEventHandler('rm:bridgeReady', function()
    if not CFG.RunOnStart then return end
    CreateThread(function()
        Wait((CFG.StartDelaySec or 90) * 1000)
        if SC.Running then return end
        SC.Running = true
        local ok, r = pcall(SC.Run, {})
        SC.Running = false
        if not ok then return RM.Log('ERROR', 'Selbsttest beim Start abgebrochen: %s', tostring(r)) end
        if r.count.err == 0 and r.count.warn == 0 then
            print(('^6RM-Selbsttest:^7 ^2alles in Ordnung^7 (%d Pruefungen, %d Hinweise). Einzelheiten: rmcheck voll'):format(r.count.ok, r.count.info))
            return
        end
        for _, l in ipairs(SC.Format(r, 'warn')) do print(l) end
        print('Einzelheiten und Hinweise: rmcheck   |   alle Zeilen: rmcheck voll')
    end)
end)

--- Export fuer eigene Werkzeuge (aus einem Thread aufrufen). Rueckgabe: { count = {...}, lines = { {section, level, text} } }
Bridge.Export('RunSelfCheck', function(sections)
    local set
    if type(sections) == 'table' then
        set = {}
        for _, s in ipairs(sections) do set[tostring(s)] = true end
    end
    local r = SC.Run({ sections = set })
    return { count = r.count, lines = r.lines, ms = r.ms }
end)
