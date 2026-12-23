-- Tests Teil 10 (Modul 41): Installations-Selbsttest (/rmcheck), Siegel-Geheimnisse, Paketdaten fuer den Selbsttest
-- und Querschnitt ueber das ganze Paket (Manifeste, Startreihenfolge, Migrationen, Doku, Exploit-Testplan).
SetTestResource('rm_core_bridge')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')

local function readAll(path)
    local f = io.open(path, 'r')
    local t = f and f:read('a') or nil
    if f then f:close() end
    return t
end
local function has(text, needle) return (text or ''):find(needle, 1, true) ~= nil end
local function lines(cmd)
    local t = {}
    for l in io.popen(cmd):lines() do t[#t + 1] = l end
    return t
end
local RMDIR = 'resources/[rm]'
local resources = lines(('ls "%s"'):format(RMDIR))

---------------------------------------------------------------------------
-- Siegel-Geheimnisse
---------------------------------------------------------------------------
local placeholder = 'HIER-MINDESTENS-32-ZUFAELLIGE-ZEICHEN-EINTRAGEN'
local token = RM.Crypto.Token() .. RM.Crypto.Token()
Check('Geheimnis: Platzhalter, zu kurz und eintoenig werden abgelehnt, Zufallswert angenommen',
    select(2, RM.Crypto.CheckSecret(placeholder, 32)) == 'placeholder'
    and select(2, RM.Crypto.CheckSecret('abc', 32)) == 'too_short'
    and select(2, RM.Crypto.CheckSecret(('ab'):rep(20), 32)) == 'low_entropy'
    and select(2, RM.Crypto.CheckSecret('MeinServerSecret-' .. token, 32)) == 'placeholder'
    and RM.Crypto.CheckSecret(token, 32) == true)
local cfgExample = readAll('docs/server.cfg.example') or ''
local cfgSecrets = {}
for v in cfgExample:gmatch('set%s+rm_[%w_]+_secret%s+"([^"]*)"') do cfgSecrets[#cfgSecrets + 1] = v end
local allRejected = #cfgSecrets >= 2
for _, v in ipairs(cfgSecrets) do if RM.Crypto.CheckSecret(v, 32) then allRejected = false end end
Check('Geheimnis: Platzhalter der server.cfg-Vorlage waeren nie gueltig', allRejected, #cfgSecrets)
-- Jede set-Zeile fuer ein Siegel in README und Doku muss abgelehnt werden, auch wenn sie unveraendert kopiert wird
local docSecrets, docAccepted = 0, {}
for _, doc in ipairs({ 'README.md', 'docs/INSTALLATION.md', 'docs/ARCHITEKTUR.md', 'docs/TESTPLAN_GESAMT.md', 'docs/server.cfg.example' }) do
    for v in (readAll(doc) or ''):gmatch('set%s+rm_[%w_]+_secret%s+\\?"([^"\\]*)\\?"') do
        docSecrets = docSecrets + 1
        if RM.Crypto.CheckSecret(v, 32) then docAccepted[#docAccepted + 1] = doc .. ': ' .. v end
    end
end
Check('Geheimnis: kein Siegel-Beispiel aus README und Doku waere als Geheimnis gueltig', docSecrets >= 6 and #docAccepted == 0,
    docSecrets .. ' ' .. table.concat(docAccepted, ' | '))
Check('Geheimnis: Vorlagen mit spitzen Klammern oder Hinweiswoertern werden abgelehnt',
    select(2, RM.Crypto.CheckSecret('<Ausgabe von openssl rand -hex 32>', 32)) == 'placeholder'
    and select(2, RM.Crypto.CheckSecret('<' .. token .. '>', 32)) == 'placeholder'
    and select(2, RM.Crypto.CheckSecret('openssl-' .. token, 32)) == 'placeholder')
local docsSrv = readAll(RMDIR .. '/rm_core_bridge/server/documents.lua') or ''
local balSrv = readAll(RMDIR .. '/rm_ballistics/server/main.lua') or ''
Check('Geheimnis: Bridge und Ballistik pruefen das Convar mit CheckSecret',
    has(docsSrv, 'RM.Crypto.CheckSecret(s, CFG.MinSecretLength)') and has(balSrv, 'RM.Crypto.CheckSecret(s, 32)')
    and not has(docsSrv, 'if #s >= CFG.MinSecretLength then') and not has(balSrv, 'if #s >= 32 then B.Secret = s'))

---------------------------------------------------------------------------
-- Selbsttest: laden mit Stubs
---------------------------------------------------------------------------
Config = nil
dofile(RMDIR .. '/rm_core_bridge/config.lua')
local registered = {}
Bridge = { Export = function(name) registered[name] = true end, Ready = true, AdapterName = 'vorp', Audit = function() end }
local commands = {}
RegisterCommand = function(name) commands[name] = true end
Docs = { secret = 'x' }
dofile(RMDIR .. '/rm_core_bridge/server/selfcheck_data.lua')
dofile(RMDIR .. '/rm_core_bridge/server/selfcheck.lua')
local SC = SelfCheck
Check('Selbsttest: Befehl rmcheck und Export RunSelfCheck registriert', commands.rmcheck == true and registered.RunSelfCheck == true)
local man = readAll(RMDIR .. '/rm_core_bridge/fxmanifest.lua') or ''
Check('Selbsttest: im Manifest nach main.lua, Daten vor Logik, Bridge 1.8.0',
    has(man, "'server/main.lua',\n    'server/selfcheck_data.lua',\n    'server/selfcheck.lua',") and has(man, "version '1.8.0'"))
Check('Selbsttest: Konfiguration mit Start-Lauf, Wartezeit, Grenzwerten', Config.SelfCheck.RunOnStart == true and Config.SelfCheck.StartDelaySec >= 30
    and Config.SelfCheck.SlowQueryMs > 0 and Config.SelfCheck.CooldownSec >= 5 and Config.SelfCheck.MaxLines >= 100)

local p = SC.ParseArgs({ 'voll', 'Items', 'rechte', 'xyz' })
Check('Selbsttest: Argumente (voll, Bereiche, Unbekanntes)', p.full and p.sections.items and p.sections.rechte and not p.sections.ace
    and #p.unknown == 1 and p.unknown[1] == 'xyz' and SC.ParseArgs({}).sections == nil and SC.ParseArgs({ 'hilfe' }).help)

local l1 = SC.EvalSecret('rm_document_secret', '', 32, nil, 'x')
local l2 = SC.EvalSecret('rm_document_secret', placeholder, 32, nil, 'x')
local l3 = SC.EvalSecret('rm_ballistics_secret', token, 32, token, 'x')
local l4, t4 = SC.EvalSecret('rm_document_secret', token, 32, nil, 'x')
Check('Selbsttest: Geheimnis-Bewertung (leer, Platzhalter, doppelt, gut) ohne den Wert zu nennen',
    l1 == 'warn' and l2 == 'err' and l3 == 'warn' and l4 == 'ok' and not has(t4, token))

local function nWarn(c) return #SC.DbAccessWarnings(c) end
Check('Selbsttest: Datenbank-Zugang (root, ohne Passwort, sauber)',
    nWarn('mysql://root:pw@localhost/matrisv') == 1 and nWarn('mysql://matris@localhost/matrisv') == 1
    and nWarn('user=matris;password=;host=localhost;database=matrisv') == 1 and nWarn('mysql://matris:Gut-1234@localhost/matrisv') == 0
    and nWarn('') == 0 and nWarn('mysql://root@localhost/x') == 2)
Check('Selbsttest: Datenbank-Versionen (CHECK ab MariaDB 10.2 bzw. MySQL 8.0.16)', SC.DbVersionOk(SC.ParseDbVersion('10.11.6-MariaDB-1'))
    and SC.DbVersionOk(SC.ParseDbVersion('10.2.44-MariaDB')) and not SC.DbVersionOk(SC.ParseDbVersion('10.1.48-MariaDB'))
    and SC.DbVersionOk(SC.ParseDbVersion('8.0.36')) and not SC.DbVersionOk(SC.ParseDbVersion('8.0.15')) and SC.DbVersionOk(SC.ParseDbVersion('8.4.0'))
    and not SC.DbVersionOk(SC.ParseDbVersion('5.7.44')) and not SC.DbVersionOk(SC.ParseDbVersion('kaputt')))
local def = { grades = { { grade = 0, caps = { a = {} } }, { grade = 1, caps = { b = {}, zz = {} } }, { grade = 2, caps = { b = {} } } } }
Check('Selbsttest: Rang eines Rechts und unbekannte Rechte', SC.CapGrade(def, 'b') == 1 and SC.CapGrade(def, 'a') == 0 and SC.CapGrade(def, 'c') == nil
    and table.concat(SC.UnknownCaps(def, { a = {}, b = {} }), ',') == 'zz' and SC.JoinShort({ 'a', 'b', 'c' }, 2) == 'a, b und 1 weitere')

---------------------------------------------------------------------------
-- Selbsttest: simulierter Server (gesund, dann kaputt)
---------------------------------------------------------------------------
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')
local itemsSrc = readAll('resources/[ox]/ox_inventory/data/items.lua') or ''
local function sim(opts)
    opts = opts or {}
    local startedSet = {}
    for _, n in ipairs({ 'oxmysql', 'ox_lib', 'ox_inventory', 'ox_target', 'vorp_core' }) do startedSet[n] = true end
    for _, e in ipairs(SelfCheckData.Resources) do startedSet[e.name] = true end
    for _, n in ipairs(opts.stopped or {}) do startedSet[n] = nil end
    for _, n in ipairs(opts.extra or {}) do startedSet[n] = true end
    local convars = {
        gamename = 'rdr3', onesync = 'on', ['inventory:framework'] = 'vorp', ['inventory:target'] = 'true',
        rm_document_secret = token, rm_ballistics_secret = RM.Crypto.Token() .. RM.Crypto.Token(),
        mysql_connection_string = 'mysql://matris:Gut-1234@localhost/matrisv',
    }
    for k, v in pairs(opts.convars or {}) do convars[k] = v end
    GetConvar = function(k, d) local v = convars[k] if v == nil then return d end return v end
    GetResourceState = function(n) if startedSet[n] then return 'started' end return (opts.installed and opts.installed[n]) and 'stopped' or 'missing' end
    GetResourceMetadata = function() return '1.0.0' end
    GetResourcePath = function(n) return '/srv/' .. n end
    local all = {}
    for n in pairs(startedSet) do all[#all + 1] = n end
    table.sort(all)
    GetNumResources = function() return #all end
    GetResourceByFindIndex = function(i) return all[i + 1] end
    IsPrincipalAceAllowed = function(pr, ace)
        if pr == 'builtin.everyone' then return opts.everyoneAdmin == true and ace == 'rm.admin' end
        return pr == 'group.admin' and ace == 'rm.admin'
    end
    local files = {}
    local migRows = {}
    for _, e in ipairs(SelfCheckData.Resources) do
        for _, f in ipairs(e.migrations) do
            local content = readAll(('%s/%s/%s'):format(RMDIR, e.name, f)) or ''
            files[e.name .. '/' .. f] = content
            if not (opts.unapplied and opts.unapplied[e.name]) then
                migRows[#migRows + 1] = { resource = e.name, file = f, checksum = RM.Crypto.Sha256(content) }
            end
        end
    end
    if opts.changed then files[opts.changed] = (files[opts.changed] or '') .. '\n-- geaendert' end
    LoadResourceFile = function(res, f) return files[res .. '/' .. f] end
    MySQL = {
        scalar = { await = function() return opts.dbVersion or '10.11.6-MariaDB' end },
        single = { await = function() return { c = 'utf8mb4', t = os.time() + (opts.skew or 0) } end },
        query = { await = function() return migRows end },
        transaction = { await = function() return true end },
    }
    exports = { ox_inventory = { Items = function(_, name)
        if opts.missingItem == name then return nil end
        if not itemsSrc:find("%['" .. name .. "'%]") then return nil end
        return { name = name, cb = function() end }
    end } }
    local jobs = {}
    for k, v in pairs(Presets) do
        if type(v) == 'table' and not v._template and v.grades then
            local copy = { key = k, faction = v.faction, grades = {} }
            for _, g in ipairs(v.grades) do
                local caps = {}
                for c, prm in pairs(g.caps) do caps[c] = prm end
                if opts.stripCap and opts.stripCap.job == k then caps[opts.stripCap.cap] = nil end
                copy.grades[#copy.grades + 1] = { grade = g.grade, caps = caps }
            end
            jobs[k] = copy
        end
    end
    local registry = {}
    local capsSrc = readAll('resources/[rm]/rm_job_creator/shared/capabilities.lua') or ''
    for c in capsSrc:gmatch("%['([%w_%.]+)'%]%s*=") do registry[c] = {} end
    local tax = {}
    do
        local saved = Config
        Config = nil
        dofile('resources/[rm]/rm_government/config.lua')
        tax = Config.Taxes
        Config = saved
    end
    RM.SafeExport = function(res, fn, fallback, a1, a2)
        if not startedSet[res] then return fallback end
        if fn == 'IsReady' then return not (opts.notReady == res) end
        if fn == 'GetCapabilities' then return registry end
        if fn == 'GetJobDefinition' then return jobs[a1] end
        if fn == 'GetJobs' then
            local out = {}
            for k, j in pairs(jobs) do out[k] = { key = k, faction = j.faction } end
            return out
        end
        if fn == 'GetTaxRateBp' then return tax[a2] and tax[a2].default or nil end
        return fallback
    end
    Bridge.Ready, Bridge.AdapterName = true, 'vorp'
    Docs = { secret = 'x' }
    return SC.Run({})
end
local function findLine(r, level, needle)
    for _, l in ipairs(r.lines) do
        if l.level == level and has(l.text, needle) then return true end
    end
    return false
end
local function errList(r)
    local t = {}
    for _, l in ipairs(r.lines) do if l.level == 'err' or l.level == 'warn' then t[#t + 1] = l.section .. ': ' .. l.text end end
    return table.concat(t, ' | ')
end

local good = sim()
Check('Selbsttest: gesunder Server ohne Fehler und Warnungen', good.count.err == 0 and good.count.warn == 0 and good.count.ok > 60, errList(good))
local sections = {}
for _, l in ipairs(good.lines) do sections[l.section] = true end
local allSections = true
for _, s in ipairs(SC.Sections) do if not sections[s] then allSections = false end end
Check('Selbsttest: alle acht Bereiche liefern Ergebnisse', allSections)

local bad = sim({
    convars = { onesync = 'off', rm_document_secret = placeholder, ['inventory:framework'] = 'ox' },
    extra = { 'vorp_inventory' }, missingItem = 'market_stall_kit', everyoneAdmin = true,
    stripCap = { job = 'sheriff', cap = 'market.inspect' }, notReady = 'rm_elections',
    unapplied = { rm_archives = true }, changed = 'rm_auctions/sql/001_auctions.sql', skew = 600, dbVersion = '5.7.44',
})
Bridge.AdapterName = 'standalone'
local noVorp = SC.Run({ sections = { plattform = true } })
Check('Selbsttest: Bridge ohne VORP neben dem ox_inventory-Port ist ein Fehler', findLine(noVorp, 'err', 'Ein Framework laeuft, die Bridge nutzt aber standalone'))
Check('Selbsttest: kaputter Server meldet OneSync, Geheimnis, Inventar-Konflikt und Framework',
    findLine(bad, 'err', 'OneSync ist aus') and findLine(bad, 'err', 'rm_document_secret wird abgelehnt')
    and findLine(bad, 'err', 'vorp_inventory laeuft') and findLine(bad, 'err', 'inventory:framework ist "ox"'))
Check('Selbsttest: kaputter Server meldet fehlendes Item, fehlendes Nachtragsrecht und Admin fuer alle',
    findLine(bad, 'err', 'market_stall_kit') and findLine(bad, 'warn', 'sheriff fehlt market.inspect')
    and findLine(bad, 'err', 'builtin.everyone'))
Check('Selbsttest: kaputter Server meldet Bereitschaft, Migrationen, Uhr und alte Datenbank',
    findLine(bad, 'err', 'rm_elections 1.0.0 laeuft, meldet sich aber nicht bereit') and findLine(bad, 'err', 'rm_archives: Migration sql/001_archives.sql ist nicht angewendet')
    and findLine(bad, 'warn', 'rm_auctions: sql/001_auctions.sql wurde nach dem Anwenden veraendert') and findLine(bad, 'warn', 'weichen um 600 s ab')
    and findLine(bad, 'err', 'ist zu alt'))
-- VORP: doppelte Systeme und Steam-Schluessel
local function mentions(r, needle) for _, l in ipairs(r.lines) do if has(l.text, needle) then return l.level end end end
Check('VORP: gesunder Server nennt vorp_core-Version und fehlenden steam_webApiKey als Hinweis',
    findLine(good, 'ok', 'vorp_core 1.0.0 (Adapter geprueft gegen 3.4)') and findLine(good, 'info', 'steam_webApiKey ist nicht gesetzt'))
Check('VORP: gesetzter steam_webApiKey wird nicht gemeldet', not mentions(sim({ convars = { steam_webApiKey = 'A1B2C3D4E5F6' } }), 'steam_webApiKey'))
Check('VORP: steam_webApiKey "none" zaehlt als nicht gesetzt', findLine(sim({ convars = { steam_webApiKey = 'none' } }), 'info', 'steam_webApiKey ist nicht gesetzt'))
local dup = sim({ extra = { 'vorp_paycheck', 'vorp_medic', 'vorp_stables', 'vorp_banking', 'vorp_fishing', 'vorp_utils', 'vorp_menu', 'vorp_metabolism' } })
Check('VORP: zweites Gehalt (vorp_paycheck) ist eine Warnung', findLine(dup, 'warn', 'vorp_paycheck laeuft neben rm_job_creator: zahlt ein zweites Gehalt'))
Check('VORP: vorp_medic, vorp_stables und vorp_banking werden mit Ersatz gemeldet', findLine(dup, 'warn', 'vorp_medic laeuft neben rm_doctor')
    and findLine(dup, 'warn', 'vorp_stables laeuft neben rm_stables') and findLine(dup, 'warn', 'vorp_banking laeuft neben rm_banking'))
Check('VORP: Ueberschneidungen ohne Schaden sind nur Hinweise', mentions(dup, 'vorp_fishing laeuft neben rm_civil_licenses') == 'info'
    and mentions(dup, 'vorp_utils laeuft') == 'info')
Check('VORP: Grundlagen (vorp_menu, vorp_metabolism) werden nicht bemaengelt', not mentions(dup, 'vorp_menu') and not mentions(dup, 'vorp_metabolism'))
local noRm = sim({ extra = { 'vorp_stables' }, stopped = { 'rm_stables', 'rm_vet_breeding', 'rm_wrangler', 'rm_convoys' } })
Check('VORP: ohne das RM-Gegenstueck bleibt das VORP-Skript unbemaengelt', not mentions(noRm, 'vorp_stables'))
local ovBad = {}
local pkg = {}
for _, e in ipairs(SelfCheckData.Resources) do pkg[e.name] = true end
for _, o in ipairs(SC.VorpOverlaps) do
    if not o.name:match('^vorp_') or (o.level ~= 'warn' and o.level ~= 'info') or (o.rm and not pkg[o.rm]) or not o.what or #o.what < 20 then
        ovBad[#ovBad + 1] = o.name
    end
end
Check('VORP: Ueberschneidungsliste vollstaendig beschrieben, Ersatz ist ein Paketmodul', #SC.VorpOverlaps >= 20 and #ovBad == 0, table.concat(ovBad, ','))

local stopped = sim({ stopped = { 'rm_stables' }, installed = { rm_stables = true } })
Check('Selbsttest: gestoppte Abhaengigkeit nennt die betroffenen Module', findLine(stopped, 'err', 'rm_stables ist installiert, aber nicht gestartet')
    and findLine(stopped, 'err', 'rm_convoys laeuft ohne rm_stables'))
local optional = sim({ stopped = { 'rm_archives' } })
Check('Selbsttest: fehlendes optionales Modul ist nur ein Hinweis, weiche Abhaengigkeit wird genannt',
    findLine(optional, 'info', 'rm_archives ist nicht installiert') and findLine(optional, 'info', 'rm_church_legacy: ohne rm_archives')
    and optional.count.err == 0, errList(optional))
local fmt = SC.Format(bad, 'warn')
local onlyWarn = true
for _, l in ipairs(fmt) do if has(l, '[OK]') or has(l, '[HINWEIS]') then onlyWarn = false end end
Check('Selbsttest: Ausgabe filtert nach Stufe und endet mit Zusammenfassung', onlyWarn and has(fmt[#fmt], 'Fehler'))
local scSrc = readAll(RMDIR .. '/rm_core_bridge/server/selfcheck.lua') or ''
Check('Selbsttest: nur Konsole oder rm.admin, Sperre gegen Doppellauf, Abklingzeit, Audit',
    has(scSrc, "if src ~= 0 and not RM.IsAdmin(src, Config.AdminAce) then") and has(scSrc, 'if SC.Running then')
    and has(scSrc, 'CFG.CooldownSec') and has(scSrc, "Bridge.Audit(src, 'admin', 'selfcheck'"))
Check('Selbsttest: schreibt nichts in die Datenbank', not scSrc:find('INSERT') and not scSrc:find('UPDATE ') and not scSrc:find('DELETE')
    and not scSrc:find('MySQL%.insert') and not scSrc:find('MySQL%.update'))
local cl = readAll(RMDIR .. '/rm_core_bridge/client/main.lua') or ''
Check('Selbsttest: Client gibt nur Zeilen in der F8-Konsole aus (begrenzt)', has(cl, "RegisterNetEvent('rm_core_bridge:selfcheck'") and has(cl, 'if i > 600 then break end'))

---------------------------------------------------------------------------
-- Paketdaten fuer den Selbsttest
---------------------------------------------------------------------------
local gen = dofile('tools/selfcheck_data.lua')
Check('Selbsttest-Daten: Datei ist aktuell (sonst lua5.4 tools/gen_selfcheck_data.lua)', gen.render() == readAll(gen.OUTPUT))
local inData = {}
for _, e in ipairs(SelfCheckData.Resources) do inData[e.name] = true end
local missingData = {}
for _, r in ipairs(resources) do if not inData[r] then missingData[#missingData + 1] = r end end
Check('Selbsttest-Daten: jede Paket-Ressource ist erfasst', #missingData == 0 and #SelfCheckData.Resources == #resources, table.concat(missingData, ','))
local migOk, migBad = true, {}
for _, e in ipairs(SelfCheckData.Resources) do
    local onDisk = lines(('ls "%s/%s/sql" 2>/dev/null'):format(RMDIR, e.name))
    local listed = {}
    for _, f in ipairs(e.migrations) do listed[f] = true end
    for _, f in ipairs(onDisk) do if not listed['sql/' .. f] then migOk = false migBad[#migBad + 1] = e.name .. '/' .. f end end
    for f in pairs(listed) do if not readAll(('%s/%s/%s'):format(RMDIR, e.name, f)) then migOk = false migBad[#migBad + 1] = e.name .. ':' .. f end end
end
Check('Selbsttest-Daten: jede SQL-Datei wird migriert, jede Migration existiert', migOk, table.concat(migBad, ','))

local function resCode(res)
    local t = {}
    for _, f in ipairs(lines(('find "%s/%s" -name "*.lua"'):format(RMDIR, res))) do t[#t + 1] = readAll(f) or '' end
    return table.concat(t, '\n')
end
local manualOk, manualBad = true, {}
for _, m in ipairs(SC.ManualCaps) do
    local preset = Presets[m.job]
    local lowest = preset and SC.CapGrade(preset, m.cap)
    if lowest ~= m.grade or not has(resCode(m.res), "'" .. m.cap .. "'") then
        manualOk = false
        manualBad[#manualBad + 1] = ('%s/%s:%s'):format(m.job, m.cap, tostring(lowest))
    end
end
Check('Selbsttest-Daten: Nachtragsrechte stimmen mit den Presets und den nutzenden Modulen ueberein', manualOk, table.concat(manualBad, ','))
local gangOk = true
for _, g in ipairs(SC.GangCaps) do
    if not SC.CapGrade(Presets.tpl_gang, g.cap) or not has(resCode(g.res), "'" .. g.cap .. "'") then gangOk = false end
end
Check('Selbsttest-Daten: Bandenrechte stammen aus tpl_gang und werden genutzt', gangOk and Presets.tpl_gang.faction == SC.GangFaction)
do
    local saved = Config
    Config = nil
    dofile('resources/[rm]/rm_government/config.lua')
    local taxes = Config.Taxes
    Config = saved
    local missingTax = {}
    for _, e in ipairs(SelfCheckData.Resources) do
        for _, k in ipairs(e.taxes) do if not taxes[k] then missingTax[#missingTax + 1] = e.name .. ':' .. k end end
    end
    Check('Selbsttest-Daten: alle Abgabearten der Module gibt es in rm_government', #missingTax == 0, table.concat(missingTax, ','))
end
local usesOk = 0
for _, e in ipairs(SelfCheckData.Resources) do for _ in pairs(e.uses) do usesOk = usesOk + 1 end end
Check('Selbsttest-Daten: benutzbare Items mit server.export erfasst', usesOk >= 3 and SelfCheckData.Resources[1].name == 'rm_core_bridge')

---------------------------------------------------------------------------
-- Querschnitt: Manifeste
---------------------------------------------------------------------------
local manBad = {}
for _, r in ipairs(resources) do
    local m = readAll(('%s/%s/fxmanifest.lua'):format(RMDIR, r)) or ''
    for _, need in ipairs({ "fx_version 'cerulean'", "game 'rdr3'", 'rdr3_warning ', "lua54 'yes'", "name '" .. r .. "'", "author 'MatrisV Roleplay'" }) do
        if not has(m, need) then manBad[#manBad + 1] = r .. ':' .. need end
    end
    if not m:find("version '%d+%.%d+%.%d+'") then manBad[#manBad + 1] = r .. ':version' end
end
Check('Manifeste: cerulean, rdr3, Warnung, lua54, Name, Autor und Version in allen 40 Ressourcen', #manBad == 0 and #resources == 40, table.concat(manBad, ' | '))

local fileBad = {}
for _, r in ipairs(resources) do
    local m = readAll(('%s/%s/fxmanifest.lua'):format(RMDIR, r)) or ''
    local refs = {}
    for block in m:gmatch('_scripts%s*(%b{})') do for f in block:gmatch("'([^']+)'") do refs[#refs + 1] = f end end
    for block in m:gmatch('files%s*(%b{})') do for f in block:gmatch("'([^']+)'") do refs[#refs + 1] = f end end
    local ui = m:match("ui_page%s+'([^']+)'")
    if ui then refs[#refs + 1] = ui end
    for _, f in ipairs(refs) do
        if f:sub(1, 1) == '@' then
            local res = f:match('^@([^/]+)/')
            local path = res and res:sub(1, 3) == 'rm_' and ('%s/%s'):format(RMDIR, f:sub(2)) or nil
            if path and not readAll(path) then fileBad[#fileBad + 1] = r .. ':' .. f end
        elseif f:find('*', 1, true) then
            local dir, pat = f:match('^(.-)/?([^/]*)$')
            local found = lines(('find "%s/%s/%s" -maxdepth 1 -name "%s" 2>/dev/null | head -1'):format(RMDIR, r, dir, pat))
            if #found == 0 then fileBad[#fileBad + 1] = r .. ':' .. f end
        elseif not readAll(('%s/%s/%s'):format(RMDIR, r, f)) then
            fileBad[#fileBad + 1] = r .. ':' .. f
        end
    end
end
Check('Manifeste: jede eingetragene Datei existiert (Skripte, files, ui_page, @-Verweise)', #fileBad == 0, table.concat(fileBad, ' | '))

---------------------------------------------------------------------------
-- Querschnitt: Startreihenfolge in der server.cfg-Vorlage
---------------------------------------------------------------------------
local ensure, pos = {}, {}
for l in cfgExample:gmatch('[^\n]+') do
    local n = l:match('^%s*ensure%s+([%w_%-]+)')
    if n then ensure[#ensure + 1] = n pos[n] = pos[n] or #ensure end
end
local dup, orderBad = {}, {}
local count = {}
for _, n in ipairs(ensure) do count[n] = (count[n] or 0) + 1 if count[n] == 2 then dup[#dup + 1] = n end end
for _, e in ipairs(SelfCheckData.Resources) do
    if not pos[e.name] then orderBad[#orderBad + 1] = e.name .. ' fehlt' end
    for _, d in ipairs(e.needs) do
        if not pos[d] or not pos[e.name] or pos[d] > pos[e.name] then orderBad[#orderBad + 1] = ('%s vor %s'):format(d, e.name) end
    end
end
Check('Startreihenfolge: jede Ressource genau einmal, harte Abhaengigkeiten immer vorher', #dup == 0 and #orderBad == 0,
    table.concat(dup, ',') .. ' ' .. table.concat(orderBad, ','))
Check('Startreihenfolge: oxmysql, ox_lib, Framework, ox_target, ox_inventory, Bridge, Job-Creator',
    pos.oxmysql < pos.ox_lib and pos.ox_lib < pos.vorp_core and pos.vorp_core < pos.ox_target and pos.ox_target < pos.ox_inventory
    and pos.ox_inventory < pos.rm_core_bridge and pos.rm_core_bridge < pos.rm_job_creator and not pos.vorp_inventory)
Check('Startreihenfolge: Vorlage nennt Admin-ACE und keine echten Geheimnisse', has(cfgExample, 'add_ace group.admin rm.admin allow')
    and has(cfgExample, 'add_ace group.admin rm.legacy.admin allow') and not cfgExample:find('\nset rm_[%w_]+_secret'))

---------------------------------------------------------------------------
-- Querschnitt: Migrationen und Start
---------------------------------------------------------------------------
local sqlBad = {}
for _, f in ipairs(lines(('find "%s" -path "*/sql/*.sql" | sort'):format(RMDIR))) do
    local s = readAll(f) or ''
    local creates = select(2, s:gsub('CREATE TABLE', ''))
    local safe = select(2, s:gsub('CREATE TABLE IF NOT EXISTS', ''))
    if creates == 0 or creates ~= safe or s:upper():find('DROP%s') or s:upper():find('TRUNCATE') then sqlBad[#sqlBad + 1] = f end
end
Check('Migrationen: nur CREATE TABLE IF NOT EXISTS, kein DROP oder TRUNCATE', #sqlBad == 0, table.concat(sqlBad, ','))
local uncheckedMig = {}
for _, r in ipairs(resources) do
    for _, f in ipairs(lines(('find "%s/%s/server" -name "*.lua"'):format(RMDIR, r))) do
        local s = readAll(f) or ''
        for line in s:gmatch('[^\n]+') do
            if line:find('RM%.RunMigrations%(') and not line:find('function RM%.RunMigrations')
                and not line:find('if not RM%.RunMigrations%(') and not line:find('local okMig = RM%.RunMigrations%(') then
                uncheckedMig[#uncheckedMig + 1] = f
            end
        end
    end
end
Check('Start: jedes Modul wertet seine Migration aus und bleibt sonst gesperrt', #uncheckedMig == 0, table.concat(uncheckedMig, ','))

---------------------------------------------------------------------------
-- Querschnitt: Doku
---------------------------------------------------------------------------
local readme = readAll('README.md') or ''
local readmeMissing = {}
for _, r in ipairs(resources) do if not has(readme, '`' .. r .. '`') then readmeMissing[#readmeMissing + 1] = r end end
Check('Doku: README nennt alle 40 Ressourcen', #readmeMissing == 0, table.concat(readmeMissing, ','))
local linkBad = {}
for _, doc in ipairs({ 'README.md', 'docs/ARCHITEKTUR.md', 'docs/INSTALLATION.md', 'docs/TESTPLAN_GESAMT.md', 'docs/VORP.md' }) do
    local text = readAll(doc) or ''
    local base = doc:match('^(.*)/') or '.'
    for target in text:gmatch('%]%(([^)#%s]+)[^)]*%)') do
        if not target:find('^https?:') then
            target = target:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)
            local path = (target:sub(1, 2) == './' and base .. target:sub(2)) or (base == '.' and target) or (base .. '/' .. target)
            if not readAll(path) and not lines(('test -d "%s" && echo d'):format(path))[1] then linkBad[#linkBad + 1] = doc .. ' -> ' .. target end
        end
    end
end
Check('Doku: alle relativen Links zeigen auf vorhandene Dateien', #linkBad == 0, table.concat(linkBad, ' | '))

local inst = readAll('docs/INSTALLATION.md') or ''
Check('Installation: Anleitung mit Voraussetzungen, Geheimnissen, Erststart, Selbsttest, Update und Fehlerbehebung',
    has(inst, '## Voraussetzungen') and has(inst, '## Geheimnisse') and has(inst, '## Erster Start') and has(inst, 'rmcheck')
    and has(inst, '## Update') and has(inst, '## Fehlerbehebung') and has(inst, '## Bestehende Server'))
local manBlocks = 0
for block in inst:gmatch('```lua\n(.-)```') do
    if has(block, "fx_version 'cerulean'") then
        manBlocks = manBlocks + 1
        local ok = load(block, 'fx', 't', setmetatable({}, { __index = function() return function() return function() end end end }))
        if not ok then manBlocks = -100 end
    end
end
Check('Installation: mindestens drei fxmanifest-Beispiele, alle syntaktisch gueltig', manBlocks >= 3, manBlocks)
local instOrder = {}
local orderSection = inst:match('## Startreihenfolge(.-)\n## ') or ''
for n in orderSection:gmatch('ensure%s+([%w_%-]+)') do instOrder[#instOrder + 1] = n end
local cfgOrder = {}
for _, n in ipairs(ensure) do cfgOrder[#cfgOrder + 1] = n end
Check('Installation: Startreihenfolge entspricht der server.cfg-Vorlage', #instOrder > 0 and table.concat(instOrder, ',') == table.concat(cfgOrder, ','),
    #instOrder .. '/' .. #cfgOrder)

local tp = readAll('docs/TESTPLAN_GESAMT.md') or ''
local topics = { 'Dupe-Schutz', 'Money-Spoofing', 'Job-Bypass', 'Auction-Sniping', 'Election-Rigging', 'Job-Capability-Escalation',
    'Double-Signoff-Bypass', 'Forged-License-Bypass', 'Laundering-Dupe', 'Market-Blip-Spam', 'Rental-Exploit' }
local topicMissing = {}
for _, t in ipairs(topics) do if not tp:find('\n### [%d%.]* ?' .. t:gsub('%-', '%%-')) then topicMissing[#topicMissing + 1] = t end end
Check('Gesamt-Testplan: alle elf geforderten Exploit-Themen als eigener Abschnitt', #topicMissing == 0, table.concat(topicMissing, ','))
local partLinks = 0
for i = 1, 9 do if has(tp, ('TESTPLAN_TEIL%d.md'):format(i)) then partLinks = partLinks + 1 end end
Check('Gesamt-Testplan: verweist auf alle Teil-Testplaene und den Selbsttest', partLinks == 9 and has(tp, 'rmcheck'))
local codeRefs, codeBad = 0, {}
for path in tp:gmatch('`(resources/%[[^`]-%.lua)[^`]*`') do
    codeRefs = codeRefs + 1
    if not readAll(path) then codeBad[#codeBad + 1] = path end
end
for path, needle in tp:gmatch('`(resources/%[[^`]-%.lua)`: `([^`]+)`') do
    if not has(readAll(path), needle) then codeBad[#codeBad + 1] = path .. ' ohne ' .. needle end
end
Check('Gesamt-Testplan: jede genannte Schutzstelle existiert im Code', codeRefs >= 20 and #codeBad == 0, codeRefs .. ' ' .. table.concat(codeBad, ' | '))

---------------------------------------------------------------------------
-- Querschnitt: Quelltext-Regeln ueber alle Ressourcen
---------------------------------------------------------------------------
local nonAscii, todo = {}, {}
for _, f in ipairs(lines(('find "%s" -name "*.lua" | sort'):format(RMDIR))) do
    local s = readAll(f) or ''
    if s:find('[\128-\255]') then nonAscii[#nonAscii + 1] = f end
    if s:find('TODO') or s:find('FIXME') then todo[#todo + 1] = f end
end
Check('Quelltext: alle Lua-Dateien ASCII, ohne TODO/FIXME', #nonAscii == 0 and #todo == 0, table.concat(nonAscii, ',') .. ' ' .. table.concat(todo, ','))
