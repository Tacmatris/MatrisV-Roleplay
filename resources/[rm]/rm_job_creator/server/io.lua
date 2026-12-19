--[[
    rm_job_creator :: server/io.lua
    JSON/YAML-Import/Export, Versionierung (Snapshots + Rollback), Presets instanziieren.
]]

local FORMAT_MARKER, SCHEMA = 'rm_job_creator', 1

local function exportableJob(def)
    local d = RM.DeepCopy(def)
    d.version = nil
    return d
end

local function collectZones(defs)
    local keys, out = {}, {}
    local function addKey(k) if type(k) == 'string' and k:sub(1, 7) ~= 'region:' and JC.Zones[k] then keys[k] = true end end
    for _, def in ipairs(defs) do
        for _, k in ipairs(def.settings.jurisdiction or {}) do addKey(k) end
        for _, k in ipairs(def.settings.dutyZones or {}) do addKey(k) end
        for _, k in ipairs(def.settings.undercover.zones or {}) do addKey(k) end
        for _, g in ipairs(def.grades) do
            for _, p in pairs(g.caps) do
                if type(p.zones) == 'table' then for _, k in ipairs(p.zones) do addKey(k) end end
            end
        end
    end
    for k in pairs(keys) do out[#out + 1] = RM.DeepCopy(JC.Zones[k]) end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

--- keys: Liste von Job-Schluesseln oder 'all'. format: 'json' | 'yaml'
function JC.ExportBundle(keys, format)
    local bundle = { format = FORMAT_MARKER, schema = SCHEMA, exportedAt = os.date('!%Y-%m-%dT%H:%M:%SZ'), jobs = {} }
    local defs = {}
    if keys == 'all' then
        for _, k in ipairs(RM.Keys(JC.Jobs)) do defs[#defs + 1] = JC.Jobs[k] end
        bundle.departments = {}
        for _, k in ipairs(RM.Keys(JC.Departments)) do bundle.departments[#bundle.departments + 1] = RM.DeepCopy(JC.Departments[k]) end
        bundle.matrix = {}
        for _, pk in ipairs(RM.Keys(JC.Matrix)) do
            local a, b = pk:match('^(.-)|(.-)$')
            bundle.matrix[#bundle.matrix + 1] = { a = a, b = b, rule = JC.Matrix[pk] }
        end
        bundle.activityRules = {}
        for _, k in ipairs(RM.Keys(JC.Activity)) do bundle.activityRules[#bundle.activityRules + 1] = RM.DeepCopy(JC.Activity[k]) end
        bundle.zones = {}
        for _, k in ipairs(RM.Keys(JC.Zones)) do bundle.zones[#bundle.zones + 1] = RM.DeepCopy(JC.Zones[k]) end
    else
        for _, k in ipairs(type(keys) == 'table' and keys or { keys }) do
            if JC.Jobs[k] then defs[#defs + 1] = JC.Jobs[k] end
        end
        bundle.zones = collectZones(defs)
    end
    for _, def in ipairs(defs) do bundle.jobs[#bundle.jobs + 1] = exportableJob(def) end
    if format == 'yaml' then
        return YAML.Encode(bundle, 'rm_job_creator Export - Schema ' .. SCHEMA)
    end
    return json.encode(bundle, { indent = true })
end

local function parseBundle(text, format)
    if type(text) ~= 'string' or #text == 0 then return nil, 'Leerer Import' end
    if #text > 1024 * 512 then return nil, 'Import zu gross (max. 512 KB)' end
    local data, err
    if format == 'yaml' then
        data, err = YAML.Decode(text)
    else
        local ok, res = pcall(json.decode, text)
        if ok then data = res else err = 'Ungueltiges JSON' end
    end
    if type(data) ~= 'table' then return nil, err or 'Ungueltiges Format' end
    if data.format ~= FORMAT_MARKER then
        -- Einzelner Job ohne Bundle-Huelle erlaubt
        if data.key and data.grades then data = { format = FORMAT_MARKER, schema = SCHEMA, jobs = { data } }
        else return nil, 'Kein rm_job_creator-Export (Feld "format" fehlt)' end
    end
    if (tonumber(data.schema) or 0) > SCHEMA then return nil, 'Export stammt aus neuerer Schema-Version' end
    return data
end

--- opts: overwrite (bool), dryRun (bool). Rueckgabe: ok, report
function JC.ImportBundle(text, format, opts, actor)
    opts = opts or {}
    local data, err = parseBundle(text, format)
    if not data then return false, { { level = 'error', message = err } } end
    local report = {}
    local extraZones, extraDepartments, draftJobs = {}, {}, {}

    local zones = {}
    for _, z in ipairs(type(data.zones) == 'table' and data.zones or {}) do
        local nz = JC.NormalizeZone(z)
        if nz then zones[#zones + 1] = nz extraZones[nz.key] = true
        else report[#report + 1] = { level = 'warning', message = 'Zone uebersprungen (ungueltig)' } end
    end
    local depts = {}
    for _, d in ipairs(type(data.departments) == 'table' and data.departments or {}) do
        local key = RM.V.Key(d.key, 48)
        if key then
            depts[#depts + 1] = { key = key, label = RM.V.Text(d.label, 80) or key, parent = RM.V.Key(d.parent, 48),
                headJob = RM.V.Key(d.headJob, 48), description = RM.V.Text(d.description, 255) or '' }
            extraDepartments[key] = true
        end
    end
    local jobs = {}
    for _, raw in ipairs(type(data.jobs) == 'table' and data.jobs or {}) do
        local def, nerr = JC.NormalizeJob(raw)
        if def then jobs[#jobs + 1] = def draftJobs[def.key] = def
        else report[#report + 1] = { level = 'error', message = 'Job ungueltig: ' .. tostring(nerr) } end
    end

    local toSave = {}
    for _, def in ipairs(jobs) do
        local conflicts = JC.CheckConflicts(def, { extraZones = extraZones, extraDepartments = extraDepartments, draftJobs = draftJobs })
        if JC.HasErrors(conflicts) then
            report[#report + 1] = { level = 'error', job = def.key, message = 'Konflikte verhindern Import', conflicts = conflicts }
        elseif JC.Jobs[def.key] and not opts.overwrite then
            report[#report + 1] = { level = 'warning', job = def.key, message = 'Existiert bereits (Ueberschreiben nicht aktiviert)' }
        else
            toSave[#toSave + 1] = def
            report[#report + 1] = { level = 'info', job = def.key, message = JC.Jobs[def.key] and 'Wird aktualisiert' or 'Wird angelegt',
                warnings = #conflicts }
        end
    end
    if opts.dryRun then return true, report end

    for _, z in ipairs(zones) do
        if opts.overwrite or not JC.Zones[z.key] then JC.SaveZone(z) end
    end
    for _, d in ipairs(depts) do
        if opts.overwrite or not JC.Departments[d.key] then JC.SaveDepartment(d) end
    end
    for _, def in ipairs(toSave) do
        local ok, res = JC.SaveJob(def, actor, 'Import')
        if not ok then report[#report + 1] = { level = 'error', job = def.key, message = 'Speichern fehlgeschlagen: ' .. tostring(res) } end
    end
    for _, m in ipairs(type(data.matrix) == 'table' and data.matrix or {}) do
        local a, b = RM.V.Key(m.a, 48), RM.V.Key(m.b, 48)
        if a and b and a ~= b and RM.Contains(JC.MATRIX_RULES, m.rule) then JC.SaveMatrixRule(a, b, m.rule) end
    end
    for _, r in ipairs(type(data.activityRules) == 'table' and data.activityRules or {}) do
        local key = RM.V.Key(r.key, 48)
        if key then
            JC.SaveActivityRule({ key = key, label = RM.V.Text(r.label, 80) or key,
                requiredType = RM.V.Enum(r.requiredType, { 'faction', 'job' }) or 'faction',
                requiredValue = RM.V.Key(r.requiredValue, 48) or 'law',
                minOnDuty = RM.V.Int(r.minOnDuty, 0, 100) or 0, ratio = RM.V.Num(r.ratio, 0, 100) or 0 })
        end
    end
    RM.Audit(nil, 'admin', 'job_import', { by = actor, jobs = #toSave }, 1)
    return true, report
end

---------------------------------------------------------------------------
-- Versionen
---------------------------------------------------------------------------
function JC.ListVersions(jobKey)
    return MySQL.query.await([[SELECT version, changed_by, comment, UNIX_TIMESTAMP(created_at) AS ts
        FROM rm_job_versions WHERE job_key = ? ORDER BY version DESC LIMIT 50]], { jobKey }) or {}
end

function JC.Rollback(jobKey, version, actor)
    local row = MySQL.single.await('SELECT snapshot FROM rm_job_versions WHERE job_key = ? AND version = ?', { jobKey, version })
    if not row then return false, 'unknown_version' end
    local def, err = JC.NormalizeJob(RM.JsonDecode(row.snapshot, nil))
    if not def then return false, err end
    local conflicts = JC.CheckConflicts(def)
    if JC.HasErrors(conflicts) then return false, 'conflicts', conflicts end
    local ok, newVersion = JC.SaveJob(def, actor, ('Rollback auf v%d'):format(version))
    if ok then JC.Caps.RevalidateDelegations(nil, jobKey, nil) end
    return ok, newVersion
end

function JC.FromPreset(presetKey, newKey, label, actor)
    local preset = Presets[presetKey]
    if not preset then return false, 'unknown_preset' end
    local raw = RM.DeepCopy(preset)
    raw._template, raw._label = nil, nil
    raw.key = newKey or raw.key
    if label then raw.label = label end
    local def, err = JC.NormalizeJob(raw)
    if not def then return false, err end
    if JC.Jobs[def.key] then return false, 'job_exists' end
    local conflicts = JC.CheckConflicts(def)
    if JC.HasErrors(conflicts) then return false, 'conflicts', conflicts end
    return JC.SaveJob(def, actor, 'Aus Preset ' .. presetKey)
end
