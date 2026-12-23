-- Tests: rm_job_creator (Normalisierung, Konflikt-Checker, Capability-Engine) mit Stubs
SetTestResource('rm_job_creator')
local JCR = 'resources/[rm]/rm_job_creator/'

-- Datenbank-Stub: jede Abfrage liefert "leer"
local function dbStub()
    return setmetatable({}, { __index = function() return function() return nil end end, __call = function() return nil end })
end
MySQL = setmetatable({}, { __index = function(t, k)
    local v = setmetatable({ await = function() return nil end }, { __call = function() return nil end })
    rawset(t, k, v)
    return v
end })
MySQL.transaction = dbStub()

dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_core_bridge/lib/server.lua')
dofile(JCR .. 'config.lua')
dofile(JCR .. 'shared/capabilities.lua')
dofile(JCR .. 'shared/presets.lua')
dofile(JCR .. 'shared/yaml.lua')
for _, f in ipairs({ 'registry', 'caps', 'members', 'duty', 'signoff', 'obligations', 'conflicts', 'io', 'skillcheck' }) do
    dofile(JCR .. 'server/' .. f .. '.lua')
end
RM.Audit = function() end

local function hasCode(list, code)
    for _, c in ipairs(list) do if c.code == code then return true end end
    return false
end
local function errorsOf(list)
    local out = {}
    for _, c in ipairs(list) do if c.level == 'error' then out[#out + 1] = c.code .. ': ' .. tostring(c.message) end end
    return out
end

---------------------------------------------------------------------------
print('== jobs: Normalisierung / Sanitisierung')
Check('key mit Punkt abgelehnt', JC.NormalizeJob({ key = 'a.b' }) == nil)
Check('key mit Doppelpunkt abgelehnt', JC.NormalizeJob({ key = 'a:b' }) == nil)
Check('key mit Leerzeichen abgelehnt', JC.NormalizeJob({ key = 'Sheriff Office' }) == nil)
Check('unemployed reserviert', JC.NormalizeJob({ key = 'unemployed' }) == nil)
Check('kein Table abgelehnt', JC.NormalizeJob('sheriff') == nil)

local deep = { a = { b = { c = { d = { e = { f = 1 } } } } } }
local n = JC.NormalizeJob({
    key = 'test_job', label = '<b>Boss</b>', faction = 'pirates', maxMembers = 99999, probationDays = -3,
    grades = {
        { grade = 0, label = 'A', salary = -100, caps = { ['law.cuff'] = { offduty = true }, ['Bad Cap!'] = {}, ['law.fine'] = deep } },
        { grade = 0, label = 'Duplikat' },
        { grade = 1.0, label = 'B', salary = 2500.0, boss = 'yes' },
        { grade = 'x', label = 'kaputt' },
    },
    pools = { { type = 'animal', model = 'a_c_horse_morgan_bay' }, { type = 'tank', model = 'x' }, { type = 'boat', model = 'evil;drop' } },
    settings = { immunity = { 'arrest', 'fly' }, salaryMix = { { source = 'mint', share = 150 } }, dutyQuota = { penalty = 'shoot' } },
})
Check('normalisiert', n ~= nil)
Check('label ohne <>', n and not n.label:find('[<>]'), n and n.label)
Check('unbekannte Fraktion -> civil', n and n.faction == 'civil')
Check('maxMembers ungueltig -> 0', n and n.maxMembers == 0)
Check('Probezeit negativ -> 0', n and n.probationDays == 0)
Check('doppelter Rang verworfen', n and #n.grades == 2, n and #n.grades)
Check('negativer Lohn -> 0', n and n.grades[1].salary == 0)
Check('Float-Ganzzahl akzeptiert', n and n.grades[2].grade == 1 and n.grades[2].salary == 2500)
Check('boss nur bei true', n and n.grades[2].boss == false)
Check('ungueltige Cap verworfen', n and n.grades[1].caps['Bad Cap!'] == nil and n.grades[1].caps['law.cuff'] ~= nil)
local depthOk = n and n.grades[1].caps['law.fine'].a.b.c.d == nil
Check('Parametertiefe begrenzt', depthOk)
Check('nur gueltige Pools', n and #n.pools == 1, n and #n.pools)
Check('unbekannte Immunitaet verworfen', n and #n.settings.immunity == 1 and n.settings.immunity[1] == 'arrest')
Check('Gehaltsanteil > 100 verworfen', n and #n.settings.salaryMix == 0)
Check('Quoten-Strafe Enum', n and n.settings.dutyQuota.penalty == 'flag')

---------------------------------------------------------------------------
print('== jobs: Presets ohne Konflikt-Fehler')
for _, d in ipairs(PresetDepartments) do JC.Departments[d.key] = { key = d.key, label = d.label } end
for _, z in ipairs(Config.DefaultZones) do
    local nz = JC.NormalizeZone(z)
    Check('Zone ' .. z.key, nz ~= nil)
    if nz then JC.Zones[nz.key] = nz end
end
local presetDefs = {}
for key, raw in pairs(Presets) do
    local copy = RM.DeepCopy(raw)
    copy._template, copy._label = nil, nil
    local def, err = JC.NormalizeJob(copy)
    Check('Preset normalisiert ' .. key, def ~= nil, err)
    if def then presetDefs[key] = def JC.SetJobInMemory(def) end
end
for key, def in pairs(presetDefs) do
    local errs = errorsOf(JC.CheckConflicts(def))
    Check('Preset fehlerfrei ' .. key, #errs == 0, table.concat(errs, ' | '))
end
Check('Seed-Reihenfolge vollstaendig', (function()
    for _, k in ipairs(PresetSeedOrder) do if not Presets[k] then return false end end
    return true
end)())

---------------------------------------------------------------------------
print('== jobs: Konflikt-Erkennung')
local function conflictsFor(patch)
    local raw = {
        key = 'cx', label = 'CX', faction = 'law', defaultGrade = 0,
        grades = { { grade = 0, label = 'R0', caps = {} }, { grade = 1, label = 'R1', boss = true, caps = { ['job.hire'] = {} } } },
        settings = {},
    }
    for k, v in pairs(patch) do raw[k] = v end
    return JC.CheckConflicts(JC.NormalizeJob(raw))
end
Check('Standard-Rang fehlt', hasCode(conflictsFor({ defaultGrade = 7 }), 'default_grade_missing'))
Check('Unbekannte Abteilung', hasCode(conflictsFor({ department = 'nirgendwo' }), 'unknown_department'))
Check('Unbekannte Zone', hasCode(conflictsFor({ settings = { jurisdiction = { 'atlantis' } } }), 'unknown_zone'))
Check('Gehaltsmix != 100', hasCode(conflictsFor({ settings = { salaryMix = { { source = 'job_account', share = 60 }, { source = 'mint', share = 30 } } } }), 'salary_mix_sum'))
Check('Freigabe unmoeglich', hasCode(conflictsFor({ grades = {
    { grade = 0, label = 'R0', caps = { ['law.arrest'] = { signoff = true, signoff_min_grade = 5 } } },
    { grade = 1, label = 'R1', boss = true, caps = { ['job.hire'] = {}, ['job.signoff_approve'] = {} } },
} }), 'signoff_impossible'))
Check('Kriminelle ohne Immunitaet', hasCode(conflictsFor({ faction = 'criminal', settings = { immunity = { 'arrest' } } }), 'criminal_immunity'))
Check('Keine Raenge', hasCode(JC.CheckConflicts(JC.NormalizeJob({ key = 'leer', grades = {} })), 'no_grades'))
Check('Override fuegt Freigabe hinzu', hasCode(conflictsFor({ grades = {
    { grade = 0, label = 'R0', caps = { ['law.cuff'] = {} } },
    { grade = 1, label = 'R1', boss = true, caps = { ['job.hire'] = {}, ['job.signoff_approve'] = {}, ['law.cuff'] = { signoff = true } } },
} }), 'override_adds_signoff'))
Check('Fehler blockieren', JC.HasErrors(conflictsFor({ defaultGrade = 7 })))
Check('Sauberer Entwurf ohne Fehler', not JC.HasErrors(conflictsFor({})), table.concat(errorsOf(conflictsFor({})), ' | '))

---------------------------------------------------------------------------
print('== jobs: Capability-Engine')
JC.Zones.valentine = JC.NormalizeZone({ key = 'valentine', type = 'circle', center = { x = 0, y = 0, z = 0 }, radius = 100 })
local law = JC.NormalizeJob({
    key = 'testlaw', label = 'Test-Law', faction = 'law',
    grades = {
        { grade = 0, label = 'Rekrut', caps = { ['law.cuff'] = {}, ['law.fine'] = { max_amount = 5000 }, ['law.search'] = { level = 1 } } },
        { grade = 1, label = 'Deputy', caps = { ['law.search'] = { level = 2, max_uses = { count = 2, per = 'day' } },
            ['law.arrest'] = { signoff = true }, ['job.hire'] = {}, ['law.seize'] = { min_escalation = 1 } } },
        { grade = 2, label = 'Sheriff', boss = true, caps = { ['law.jail'] = { max_minutes = 30, offduty = true } } },
    },
    settings = { jurisdiction = { 'valentine' } },
})
JC.SetJobInMemory(law)
local vip = JC.NormalizeJob({ key = 'testvip', label = 'VIP', faction = 'government', grades = { { grade = 0, label = 'Senator' } }, settings = { immunity = { 'detain' } } })
JC.SetJobInMemory(vip)

local function player(src, cid, memberships, duty)
    JC.Players[src] = { src = src, cid = cid, name = cid, license = 'license:' .. cid, memberships = memberships, duty = duty or {}, usage = {} }
    JC.CidToSrc[cid] = src
    return JC.Players[src]
end
local P1 = player(1, 'c1', { testlaw = { grade = 1, status = 'active' } }, { testlaw = { state = 'on' } })
player(2, 'c2', {}, {})
player(3, 'c3', { testvip = { grade = 0, status = 'active' } }, {})
local IN, OUT = { x = 10, y = 10, z = 0 }, { x = 500, y = 500, z = 0 }

local function has(src, cap, ctx, opts) local ok, why = JC.Caps.Has(src, cap, ctx, opts) return ok, why end
Check('geerbtes Recht im Gebiet', has(1, 'law.cuff', { coords = IN }))
Check('ausserhalb Zustaendigkeit', select(2, has(1, 'law.cuff', { coords = OUT })) == 'outside_jurisdiction')
Check('hoeherer Rang fehlt', select(2, has(1, 'law.jail', { coords = IN })) == 'no_capability')
Check('Betrag im Limit', has(1, 'law.fine', { coords = IN, amount = 4000 }))
Check('Betrag ueber Limit', select(2, has(1, 'law.fine', { coords = IN, amount = 6000 })) == 'amount_exceeds_limit')
Check('Stufe ueberschrieben (2 ok)', has(1, 'law.search', { coords = IN, level = 2 }))
Check('Stufe 3 verweigert', select(2, has(1, 'law.search', { coords = IN, level = 3 })) == 'level_exceeds_limit')
P1.usage['law.search'] = { [JC.Caps.WindowKey('day')] = 2 }
Check('Quote erschoepft', select(2, has(1, 'law.search', { coords = IN, level = 1 })) == 'quota_exhausted')
P1.usage = {}
Check('Freigabe noetig', select(2, has(1, 'law.arrest', { coords = IN })) == 'signoff_required')
Check('gefaelschtes Token', select(2, has(1, 'law.arrest', { coords = IN, signoffToken = 'deadbeef' })) == 'signoff_invalid')
JC.Signoff.Tokens['tok1'] = { cid = 'c2', cap = 'law.arrest', expires = os.time() + 60 }
Check('fremdes Token abgelehnt', select(2, has(1, 'law.arrest', { coords = IN, signoffToken = 'tok1' })) == 'signoff_invalid')
JC.Signoff.Tokens['tok2'] = { cid = 'c1', cap = 'law.arrest', expires = os.time() + 60 }
Check('gueltiges Token', has(1, 'law.arrest', { coords = IN, signoffToken = 'tok2' }))
JC.Signoff.Tokens['tok3'] = { cid = 'c1', cap = 'law.arrest', expires = os.time() - 1 }
Check('abgelaufenes Token', select(2, has(1, 'law.arrest', { coords = IN, signoffToken = 'tok3' })) == 'signoff_invalid')
Check('Eskalation zu niedrig', select(2, has(1, 'law.seize', { coords = IN })) == 'escalation_too_low')
JC.Escalation.testlaw = { level = 1 }
Check('Eskalation erreicht', has(1, 'law.seize', { coords = IN }))
JC.Escalation.testlaw = nil
Check('Immunitaet des Ziels', select(2, has(1, 'law.cuff', { coords = IN, target = 3 })) == 'target_immune')
JC.ImmunityOverrides['c1:c3'] = os.time() + 60
Check('Immunitaet aufgehoben (Override)', has(1, 'law.cuff', { coords = IN, target = 3 }))
JC.ImmunityOverrides['c1:c3'] = nil

P1.duty = {}
Check('ausser Dienst', select(2, has(1, 'law.cuff', { coords = IN })) == 'not_on_duty')
Check('Verwaltungsrecht ohne Dienst', has(1, 'job.hire', { coords = IN }))
P1.duty = { testlaw = { state = 'undercover' } }
Check('Undercover gesperrt', select(2, has(1, 'law.cuff', { coords = IN })) == 'undercover_restricted')
P1.duty = { testlaw = { state = 'on' } }
P1.memberships.testlaw.status = 'suspended'
Check('suspendiert', select(2, has(1, 'law.cuff', { coords = IN })) == 'suspended')
P1.memberships.testlaw.status = 'active'
law.active = false
Check('Job deaktiviert', select(2, has(1, 'law.cuff', { coords = IN })) == 'job_inactive')
law.active = true

-- Vererbung aus
local law2 = RM.DeepCopy(law)
law2.settings.inheritCaps = false
JC.SetJobInMemory(law2)
Check('ohne Vererbung kein Rang-0-Recht', select(2, has(1, 'law.cuff', { coords = IN })) == 'no_capability')
JC.SetJobInMemory(law)

-- Delegation
JC.Delegations[99] = { id = 99, jobKey = 'testlaw', fromCid = 'c1', toCid = 'c2', capability = 'job.hire', params = { offduty = true }, expiresAt = os.time() + 60 }
Check('delegiertes Recht', has(2, 'job.hire', { coords = IN }))
JC.Delegations[99].expiresAt = os.time() - 1
Check('abgelaufene Delegation', select(2, has(2, 'job.hire', { coords = IN })) == 'no_capability')
JC.Delegations[99] = nil
Check('kein Spieler', select(2, has(42, 'law.cuff', {})) == 'not_loaded')
Check('Cap-Name kein String', select(2, has(1, { 'x' }, {})) == 'invalid_capability')

---------------------------------------------------------------------------
print('== jobs: Doppeljob-Matrix')
JC.Matrix = {}
local s1 = JC.NormalizeJob({ key = 'sa', faction = 'law', grades = { { grade = 0 } } })
local s2 = JC.NormalizeJob({ key = 'sb', faction = 'criminal', grades = { { grade = 0 } } })
local s3 = JC.NormalizeJob({ key = 'sc', faction = 'craft', grades = { { grade = 0 } } })
JC.SetJobInMemory(s1) JC.SetJobInMemory(s2) JC.SetJobInMemory(s3)
Check('Fraktionsregel law/criminal = deny', JC.MatrixRule('sa', 'sb') == 'deny', JC.MatrixRule('sa', 'sb'))
Check('Standardregel', JC.MatrixRule('sa', 'sc') == Config.DefaultMatrixRule, JC.MatrixRule('sa', 'sc'))
JC.Matrix[JC.PairKey('sa', 'sb')] = 'allow_offduty'
Check('Paarregel hat Vorrang', JC.MatrixRule('sb', 'sa') == 'allow_offduty')
local okJoin, why = JC.CanJoin({ 'sa' }, 'sc')
Check('Beitritt erlaubt', okJoin, why)
local okMax, whyMax = JC.CanJoin({ 'sa', 'sc', 'testvip' }, 'testlaw')
Check('Max. Berufe', okMax == false and whyMax == 'max_jobs_reached', whyMax)
local okDeny, whyDeny = JC.CanJoin({ 'sc' }, 'sb')
Check('Beitritt erlaubt (craft+criminal)', okDeny, whyDeny)
JC.Matrix = {}
local okLaw, whyLaw = JC.CanJoin({ 'sb' }, 'sa')
Check('Beitritt verboten (criminal+law)', okLaw == false and whyLaw ~= nil, whyLaw)

---------------------------------------------------------------------------
-- Uebernahme alter VORP-Jobs (rmvorpjobs)
---------------------------------------------------------------------------
print('== jobs: VORP-Jobs uebernehmen')
for _, def in pairs(presetDefs) do JC.SetJobInMemory(def) end
local cmds = {}
local savedRC, savedCT, savedRS, savedPrint, savedSet, savedQuery = RegisterCommand, CreateThread, GetResourceState, print, JC.AdminSetJob, MySQL.query.await
RegisterCommand = function(name, fn) cmds[name] = fn end
dofile(JCR .. 'server/vorp_import.lua')
RegisterCommand = savedRC

local vrows = {
    { cid = 1, job = 'ValSheriff', jobgrade = 2 }, { cid = 2, job = 'ValSheriff', jobgrade = 9 },
    { cid = 3, job = 'doctor', jobgrade = 1 }, { cid = 4, job = 'headdoctor', jobgrade = 0 },
    { cid = 5, job = 'shaman', jobgrade = 0 }, { cid = 6, job = 'trapper_guild', jobgrade = 0 },
    { cid = 7, job = 'doctor', jobgrade = 0 }, { cid = 8, job = 'unemployed', jobgrade = 0 }, { cid = 9, job = '', jobgrade = 0 },
}
local plan = JC.PlanVorpJobImport(vrows, { ['7'] = true }, Config.VorpJobMap)
local byCid = {}
for _, t in ipairs(plan.todo) do byCid[t.cid] = t end
Check('VORP-Import: vier Charaktere, Ziel und Rang je Regel', #plan.todo == 4
    and byCid['1'] and byCid['1'].key == 'sheriff' and byCid['1'].grade == 2
    and byCid['2'] and byCid['2'].grade == JC.MaxGrade('sheriff')
    and byCid['3'] and byCid['3'].key == 'doctor' and byCid['3'].grade == 1
    and byCid['4'] and byCid['4'].key == 'doctor' and byCid['4'].grade == 3, RM.JsonEncode(plan.todo))
Check('VORP-Import: Mitglieder, ausgelassene und unbekannte Jobs werden nicht uebernommen', plan.members == 1 and plan.excluded == 1
    and plan.unmapped == 1 and plan.byJob.trapper_guild.why == 'no_match' and not byCid['5'] and not byCid['6'] and not byCid['7'])
Check('VORP-Import: unemployed und leere Jobs zaehlen nicht', not plan.byJob.unemployed and not plan.byJob[''] and #plan.order == 5)
local badPlan = JC.PlanVorpJobImport({ { cid = 11, job = 'chief', jobgrade = 0 } }, {}, { chief = { job = 'doctor', grade = 9 } })
Check('VORP-Import: fester Rang, den es nicht gibt, wird nicht vergeben', #badPlan.todo == 0 and badPlan.badGrade == 1)
Check('VORP-Import: negativer VORP-Rang ergibt den niedrigsten Rang', JC.VorpImportGrade('doctor', -1) == 0)
local dupPlan = JC.PlanVorpJobImport({ { cid = 12, job = 'doctor', jobgrade = 1 }, { cid = 12, job = 'ValSheriff', jobgrade = 1 } }, {}, Config.VorpJobMap)
Check('VORP-Import: doppelte Zeile je Charakter ergibt nur einen Import', #dupPlan.todo == 1)

local calls, out = {}, {}
JC.AdminSetJob = function(cid, key, grade, by) calls[#calls + 1] = ('%s:%s:%d:%s'):format(cid, key, grade, by) return true end
CreateThread = function(fn) fn() end
print = function(s) out[#out + 1] = tostring(s) end
MySQL.query.await = function(sql)
    if sql:find('FROM characters') then return vrows end
    if sql:find('FROM rm_job_members') then return { { cid = '7' } } end
    return {}
end
JC.Ready = true
GetResourceState = function(n) return n == 'vorp_core' and 'started' or 'missing' end
cmds.rmvorpjobs(4, { 'import' })
local playerCalls = #calls
cmds.rmvorpjobs(0, {})
local previewCalls = #calls
local previewText = table.concat(out, '\n')
cmds.rmvorpjobs(0, { 'import' })
local importCalls = #calls
GetResourceState = function() return 'missing' end
out = {}
cmds.rmvorpjobs(0, { 'import' })
local noVorpText = table.concat(out, '\n')
print, CreateThread, GetResourceState, JC.AdminSetJob, MySQL.query.await = savedPrint, savedCT, savedRS, savedSet, savedQuery
Check('VORP-Import: Befehl nur in der Serverkonsole', playerCalls == 0)
Check('VORP-Import: ohne "import" nur Vorschau', previewCalls == 0 and previewText:find('Zu uebernehmen: 4', 1, true) ~= nil
    and previewText:find('rmvorpjobs import', 1, true) ~= nil, previewText)
Check('VORP-Import: "import" vergibt genau die Vorschau', importCalls == 4 and calls[1] == '1:sheriff:2:vorp_import', table.concat(calls, ' '))
Check('VORP-Import: ohne vorp_core abgelehnt', importCalls == #calls and noVorpText:find('nur mit VORP', 1, true) ~= nil)
