--[[
    rm_job_creator :: server/registry.lua
    In-Memory-Registry (Jobs, Raenge, Zonen, Departments, Matrix, Aktivitaetsregeln),
    Normalisierung/Sanitisierung aller Job-Definitionen und DB-Persistenz.
]]

JC = {
    Ready = false,
    Jobs = {},
    EffectiveCaps = {},   -- [jobKey][grade] = { cap = params }
    Departments = {},
    Zones = {},
    Matrix = {},          -- ['a|b'] = rule (sortiertes Paar)
    Activity = {},
    CapRegistry = {},
    Players = {},         -- [src] = PlayerState
    CidToSrc = {},
    Escalation = {},      -- [jobKey] = { level, setAt, setBy }
    Accounts = {},        -- [jobKey] = { balance, seq }
}

JobsAPI = {}

function JC.Export(name, fn)
    JobsAPI[name] = fn
    exports(name, fn)
end

for name, meta in pairs(Capabilities) do JC.CapRegistry[name] = meta end

---------------------------------------------------------------------------
-- Sanitisierung
---------------------------------------------------------------------------
local ALLOWED_POOL_TYPES = { 'vehicle', 'animal', 'boat' }
local MATRIX_RULES = { 'allow', 'allow_offduty', 'deny' }
JC.MATRIX_RULES = MATRIX_RULES

--- Begrenzte, typsichere Kopie freier Parameter-Tabellen (verhindert Riesen-/Rekursions-Payloads)
function JC.SanitizeValue(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == 'boolean' then return v end
    if t == 'number' then
        if v ~= v or v == math.huge or v == -math.huge then return nil end
        return math.tointeger(v) or v
    end
    if t == 'string' then return v:gsub('[%c<>]', ''):sub(1, 96) end
    if t == 'table' and depth < 4 then
        local out, count = {}, 0
        for k, val in pairs(v) do
            count = count + 1
            if count > 48 then break end
            local key = (math.type(k) == 'integer' and k >= 1 and k <= 48) and k
                or (type(k) == 'string' and k:match('^[%w_%.%-:]+$') and #k <= 48 and k) or nil
            if key ~= nil then out[key] = JC.SanitizeValue(val, depth + 1) end
        end
        return out
    end
    return nil
end

local function strList(v, maxItems)
    local out = {}
    if type(v) ~= 'table' then return out end
    for _, s in pairs(v) do
        local k = RM.V.Key(s, 64)
        if k and not RM.Contains(out, k) then out[#out + 1] = k end
        if #out >= (maxItems or 32) then break end
    end
    table.sort(out)
    return out
end
JC.StrList = strList

local function sanitizeCaps(caps)
    local out = {}
    if type(caps) ~= 'table' then return out end
    local n = 0
    for name, params in pairs(caps) do
        local cap = RM.V.Key(name, 64)
        if cap then
            n = n + 1
            if n > 128 then break end
            local p = type(params) == 'table' and JC.SanitizeValue(params) or {}
            -- Delegierte Rechte duerfen nie weiter delegiert werden -> nur Flag, kein Rekursions-Feld
            out[cap] = p
        end
    end
    return out
end

local function sanitizeSettings(s)
    s = type(s) == 'table' and s or {}
    local out = {}
    out.inheritCaps = s.inheritCaps ~= false
    out.jurisdiction = strList(s.jurisdiction)
    out.dutyZones = strList(s.dutyZones)
    out.dutyWeather = { forbid = {} }
    if type(s.dutyWeather) == 'table' and type(s.dutyWeather.forbid) == 'table' then
        for _, w in pairs(s.dutyWeather.forbid) do
            if type(w) == 'string' and w:match('^[A-Z_]+$') then out.dutyWeather.forbid[#out.dutyWeather.forbid + 1] = w end
        end
    end
    local uc = type(s.undercover) == 'table' and s.undercover or {}
    out.undercover = {
        enabled = uc.enabled == true,
        minGrade = RM.V.Int(uc.minGrade, 0, 50) or 0,
        coverLabel = RM.V.Text(uc.coverLabel, 48) or 'Zivilist',
        zones = strList(uc.zones),
    }
    local esc = type(s.escalation) == 'table' and s.escalation or {}
    out.escalation = { decayMinutes = RM.V.Int(esc.decayMinutes, 0, 1440) or Config.Escalation.DefaultDecayMinutes, levels = {} }
    if type(esc.levels) == 'table' then
        for _, lv in pairs(esc.levels) do
            if type(lv) == 'table' then
                local level = RM.V.Int(lv.level, 0, 5)
                if level then
                    out.escalation.levels[#out.escalation.levels + 1] = {
                        level = level,
                        label = RM.V.Text(lv.label, 48) or ('Stufe ' .. level),
                        equipment = strList(lv.equipment, 24),
                    }
                end
            end
        end
        table.sort(out.escalation.levels, function(a, b) return a.level < b.level end)
    end
    out.immunity = {}
    if type(s.immunity) == 'table' then
        for _, im in pairs(s.immunity) do
            if ImmunityTypes[im] and not RM.Contains(out.immunity, im) then out.immunity[#out.immunity + 1] = im end
        end
        table.sort(out.immunity)
    end
    out.salaryMix = {}
    if type(s.salaryMix) == 'table' then
        for _, part in pairs(s.salaryMix) do
            if type(part) == 'table' then
                local src = RM.V.Key(part.source, 64)
                local share = RM.V.Int(part.share, 0, 100)
                if src and share then out.salaryMix[#out.salaryMix + 1] = { source = src, share = share } end
            end
        end
    end
    out.probationSalaryFactor = RM.V.Num(s.probationSalaryFactor, 0, 1) or 1.0
    local dq = type(s.dutyQuota) == 'table' and s.dutyQuota or {}
    out.dutyQuota = {
        minutesPerWeek = RM.V.Int(dq.minutesPerWeek, 0, 10080) or 0,
        penalty = RM.V.Enum(dq.penalty, { 'flag', 'warn', 'suspend' }) or 'flag',
    }
    local m = type(s.mentor) == 'table' and s.mentor or {}
    out.mentor = { required = m.required == true, minGrade = RM.V.Int(m.minGrade, 0, 50) or 1, radius = RM.V.Num(m.radius, 1, 1000) or 50.0 }
    out.careerPath = {}
    if type(s.careerPath) == 'table' then
        for _, step in pairs(s.careerPath) do
            if type(step) == 'table' then
                local from, to = RM.V.Int(step.from, 0, 50), RM.V.Int(step.to, 0, 50)
                if from and to then
                    out.careerPath[#out.careerPath + 1] = {
                        from = from, to = to,
                        minDays = RM.V.Int(step.minDays, 0, 365) or 0,
                        minDutyHours = RM.V.Int(step.minDutyHours, 0, 2000) or 0,
                        license = RM.V.Key(step.license, 48),
                        mentorApproval = step.mentorApproval == true,
                    }
                end
            end
        end
        table.sort(out.careerPath, function(a, b) return a.from < b.from end)
    end
    out.multiDuty = s.multiDuty == true
    return out
end

--- Normalisiert eine Job-Definition (aus NUI, Import, Preset oder DB). Gibt def oder nil, fehler.
function JC.NormalizeJob(raw)
    if type(raw) ~= 'table' then return nil, 'Definition ist keine Tabelle' end
    local key = RM.V.Key(raw.key, 48)
    if not key or key:find('[:%.]') then return nil, 'Ungueltiger Job-Schluessel (a-z, 0-9, _, -)' end
    if key == 'unemployed' then return nil, '"unemployed" ist reserviert' end
    local def = {
        key = key,
        label = RM.V.Text(raw.label, 80) or key,
        faction = Factions[raw.faction] and raw.faction or 'civil',
        department = RM.V.Key(raw.department, 48),
        description = RM.V.Text(raw.description, 500) or '',
        whitelisted = raw.whitelisted ~= false,
        maxMembers = RM.V.Int(raw.maxMembers, 0, 500) or 0,
        probationDays = RM.V.Int(raw.probationDays, 0, 90) or 0,
        noticeDays = RM.V.Int(raw.noticeDays, 0, 60) or 0,
        defaultGrade = RM.V.Int(raw.defaultGrade, 0, 50) or 0,
        active = raw.active ~= false,
        version = RM.V.Int(raw.version, 1) or 1,
        grades = {},
        pools = {},
        settings = sanitizeSettings(raw.settings),
    }
    local seen = {}
    if type(raw.grades) == 'table' then
        for _, g in pairs(raw.grades) do
            if type(g) == 'table' then
                local gn = RM.V.Int(g.grade, 0, 50)
                if gn and not seen[gn] then
                    seen[gn] = true
                    def.grades[#def.grades + 1] = {
                        grade = gn,
                        label = RM.V.Text(g.label, 80) or ('Rang ' .. gn),
                        salary = RM.V.Int(g.salary, 0, 10000000) or 0,
                        boss = g.boss == true,
                        caps = sanitizeCaps(g.caps),
                    }
                end
            end
        end
    end
    table.sort(def.grades, function(a, b) return a.grade < b.grade end)
    if type(raw.pools) == 'table' then
        for _, p in pairs(raw.pools) do
            if type(p) == 'table' and #def.pools < 64 then
                local ptype = RM.V.Enum(p.type, ALLOWED_POOL_TYPES)
                local model = RM.V.Str(p.model, 64, '^[%w_]+$')
                if ptype and model then
                    def.pools[#def.pools + 1] = {
                        type = ptype, model = model,
                        label = RM.V.Text(p.label, 80) or model,
                        minGrade = RM.V.Int(p.minGrade, 0, 50) or 0,
                        maxOut = RM.V.Int(p.maxOut, 0, 20) or 1,
                    }
                end
            end
        end
    end
    return def
end

---------------------------------------------------------------------------
-- Abgeleitete Daten
---------------------------------------------------------------------------
function JC.GetGrade(jobKey, grade)
    local job = JC.Jobs[jobKey]
    if not job then return nil end
    for _, g in ipairs(job.grades) do
        if g.grade == grade then return g end
    end
    return nil
end

function JC.MaxGrade(jobKey)
    local job = JC.Jobs[jobKey]
    if not job or #job.grades == 0 then return 0 end
    return job.grades[#job.grades].grade
end

function JC.BuildEffectiveCaps(def)
    local result, acc = {}, {}
    for _, g in ipairs(def.grades) do
        if not def.settings.inheritCaps then acc = {} end
        for cap, params in pairs(g.caps) do acc[cap] = params end
        local snapshot = {}
        for cap, params in pairs(acc) do snapshot[cap] = params end
        result[g.grade] = snapshot
    end
    return result
end

function JC.GetGradeCaps(jobKey, grade)
    local e = JC.EffectiveCaps[jobKey]
    return e and e[grade] or {}
end

function JC.SetJobInMemory(def)
    JC.Jobs[def.key] = def
    JC.EffectiveCaps[def.key] = JC.BuildEffectiveCaps(def)
    if not JC.Accounts[def.key] then JC.Accounts[def.key] = { balance = 0, seq = 0 } end
end

---------------------------------------------------------------------------
-- Zonen
---------------------------------------------------------------------------
function JC.NormalizeZone(raw)
    if type(raw) ~= 'table' then return nil, 'Zone ungueltig' end
    local key = RM.V.Key(raw.key, 48)
    if not key or key:sub(1, 7) == 'region:' then return nil, 'Ungueltiger Zonen-Schluessel' end
    local z = { key = key, label = RM.V.Text(raw.label, 80) or key, type = RM.V.Enum(raw.type, { 'circle', 'poly' }) or 'circle' }
    if z.type == 'circle' then
        local c = type(raw.center) == 'table' and raw.center or {}
        z.center = { x = RM.V.Num(c.x) or 0.0, y = RM.V.Num(c.y) or 0.0, z = RM.V.Num(c.z) or 0.0 }
        z.radius = RM.V.Num(raw.radius, 1, 5000) or 50.0
    else
        z.points = {}
        if type(raw.points) == 'table' then
            for _, p in pairs(raw.points) do
                if type(p) == 'table' and #z.points < 64 then
                    local x, y = RM.V.Num(p.x or p[1]), RM.V.Num(p.y or p[2])
                    if x and y then z.points[#z.points + 1] = { x = x, y = y } end
                end
            end
        end
        if #z.points < 3 then return nil, 'Polygon braucht mindestens 3 Punkte' end
        z.minZ = RM.V.Num(raw.minZ) or -500.0
        z.maxZ = RM.V.Num(raw.maxZ) or 2000.0
    end
    return z
end

function JC.ZoneExists(key)
    if type(key) ~= 'string' then return false end
    if key:sub(1, 7) == 'region:' then
        local region = key:sub(8)
        local regions = RM.SafeExport('rm_core_bridge', 'GetRegions', nil)
        if not regions then return true end -- Bridge nicht erreichbar: nicht blockieren
        for _, r in ipairs(regions) do if r.key == region then return true end end
        return false
    end
    return JC.Zones[key] ~= nil
end

function JC.ZoneContains(key, coords)
    if not coords then return false end
    if key:sub(1, 7) == 'region:' then
        local region = RM.SafeExport('rm_core_bridge', 'GetRegionAt', nil, coords)
        return region == key:sub(8)
    end
    local z = JC.Zones[key]
    if not z then return false end
    if z.type == 'circle' then
        local dx, dy = coords.x - z.center.x, coords.y - z.center.y
        return (dx * dx + dy * dy) <= (z.radius * z.radius)
    end
    if coords.z < z.minZ or coords.z > z.maxZ then return false end
    return RM.PointInPoly(coords.x, coords.y, z.points)
end

function JC.InAnyZone(list, coords)
    if not list or #list == 0 then return true end
    for _, key in ipairs(list) do
        if JC.ZoneContains(key, coords) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Doppeljob-Matrix
---------------------------------------------------------------------------
local function pairKey(a, b)
    if a > b then a, b = b, a end
    return a .. '|' .. b
end
JC.PairKey = pairKey

--- Effektive Regel fuer zwei Jobs: Job-Paar > Fraktions-Paar > Default
function JC.MatrixRule(jobA, jobB)
    if jobA == jobB then return 'deny' end
    local explicit = JC.Matrix[pairKey(jobA, jobB)]
    if explicit then return explicit, 'job' end
    local a, b = JC.Jobs[jobA], JC.Jobs[jobB]
    if a and b then
        for _, r in ipairs(Config.FactionMatrix) do
            if (r[1] == a.faction and r[2] == b.faction) or (r[1] == b.faction and r[2] == a.faction) then
                return r[3], 'faction'
            end
        end
    end
    return Config.DefaultMatrixRule, 'default'
end

---------------------------------------------------------------------------
-- Persistenz
---------------------------------------------------------------------------
local function nz(v) if v == nil then return '' end return v end
JC.NZ = nz

function JC.LoadAll()
    JC.Jobs, JC.EffectiveCaps, JC.Departments, JC.Zones, JC.Matrix, JC.Activity = {}, {}, {}, {}, {}, {}

    for _, d in ipairs(MySQL.query.await('SELECT * FROM rm_job_departments') or {}) do
        JC.Departments[d.dept_key] = { key = d.dept_key, label = d.label, parent = d.parent_key, headJob = d.head_job, description = d.description }
    end
    for _, z in ipairs(MySQL.query.await('SELECT * FROM rm_job_zones') or {}) do
        local data = RM.JsonDecode(z.data, {})
        data.key, data.label, data.type = z.zone_key, z.label, z.ztype
        local norm = JC.NormalizeZone(data)
        if norm then JC.Zones[norm.key] = norm end
    end
    for _, m in ipairs(MySQL.query.await('SELECT * FROM rm_job_matrix') or {}) do
        if RM.Contains(MATRIX_RULES, m.rule) then JC.Matrix[pairKey(m.job_a, m.job_b)] = m.rule end
    end
    for _, a in ipairs(MySQL.query.await('SELECT * FROM rm_job_activity_rules WHERE active = 1') or {}) do
        JC.Activity[a.activity_key] = { key = a.activity_key, label = a.label, requiredType = a.required_type,
            requiredValue = a.required_value, minOnDuty = tonumber(a.min_on_duty) or 0, ratio = tonumber(a.ratio) or 0 }
    end

    local gradesByJob, poolsByJob = {}, {}
    for _, g in ipairs(MySQL.query.await('SELECT * FROM rm_job_grades ORDER BY job_key, grade') or {}) do
        gradesByJob[g.job_key] = gradesByJob[g.job_key] or {}
        table.insert(gradesByJob[g.job_key], { grade = g.grade, label = g.label, salary = g.salary, boss = tonumber(g.is_boss) == 1, caps = RM.JsonDecode(g.caps, {}) })
    end
    for _, p in ipairs(MySQL.query.await('SELECT * FROM rm_job_pools') or {}) do
        poolsByJob[p.job_key] = poolsByJob[p.job_key] or {}
        table.insert(poolsByJob[p.job_key], { type = p.pool_type, model = p.model, label = p.label, minGrade = p.min_grade, maxOut = p.max_out })
    end
    for _, j in ipairs(MySQL.query.await('SELECT * FROM rm_jobs') or {}) do
        local def = JC.NormalizeJob({
            key = j.job_key, label = j.label, faction = j.faction, department = j.department, description = j.description,
            whitelisted = tonumber(j.whitelisted) == 1, maxMembers = j.max_members, probationDays = j.probation_days,
            noticeDays = j.notice_days, defaultGrade = j.default_grade, active = tonumber(j.active) == 1, version = j.version,
            grades = gradesByJob[j.job_key] or {}, pools = poolsByJob[j.job_key] or {}, settings = RM.JsonDecode(j.settings, {}),
        })
        if def then JC.SetJobInMemory(def) else RM.Log('WARN', 'Job %s konnte nicht geladen werden', tostring(j.job_key)) end
    end

    for _, a in ipairs(MySQL.query.await('SELECT job_key, balance, seq FROM rm_job_accounts') or {}) do
        JC.Accounts[a.job_key] = { balance = math.tointeger(a.balance) or 0, seq = math.tointeger(a.seq) or 0 }
    end
    local esc = MySQL.single.await("SELECT v FROM rm_job_kv WHERE k = 'escalation'")
    JC.Escalation = esc and RM.JsonDecode(esc.v, {}) or {}
end

--- Speichert eine (bereits normalisierte) Job-Definition transaktional inkl. Versions-Snapshot.
function JC.SaveJob(def, changedBy, comment)
    local existing = JC.Jobs[def.key]
    def.version = existing and (existing.version + 1) or (def.version or 1)
    local snapshot = RM.JsonEncode(def)
    local q = {
        { query = [[INSERT INTO rm_jobs (job_key, label, faction, department, description, whitelisted, max_members, probation_days,
                notice_days, default_grade, active, version, settings, updated_by)
                VALUES (?, ?, ?, NULLIF(?, ''), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON DUPLICATE KEY UPDATE label = VALUES(label), faction = VALUES(faction), department = VALUES(department),
                description = VALUES(description), whitelisted = VALUES(whitelisted), max_members = VALUES(max_members),
                probation_days = VALUES(probation_days), notice_days = VALUES(notice_days), default_grade = VALUES(default_grade),
                active = VALUES(active), version = VALUES(version), settings = VALUES(settings), updated_by = VALUES(updated_by)]],
          values = { def.key, def.label, def.faction, nz(def.department), def.description, def.whitelisted and 1 or 0, def.maxMembers,
            def.probationDays, def.noticeDays, def.defaultGrade, def.active and 1 or 0, def.version, RM.JsonEncode(def.settings), nz(changedBy) } },
        { query = 'DELETE FROM rm_job_grades WHERE job_key = ?', values = { def.key } },
        { query = 'DELETE FROM rm_job_pools WHERE job_key = ?', values = { def.key } },
    }
    for _, g in ipairs(def.grades) do
        q[#q + 1] = { query = 'INSERT INTO rm_job_grades (job_key, grade, label, salary, is_boss, caps) VALUES (?, ?, ?, ?, ?, ?)',
            values = { def.key, g.grade, g.label, g.salary, g.boss and 1 or 0, RM.JsonEncode(g.caps) } }
    end
    for _, p in ipairs(def.pools) do
        q[#q + 1] = { query = 'INSERT INTO rm_job_pools (job_key, pool_type, model, label, min_grade, max_out) VALUES (?, ?, ?, ?, ?, ?)',
            values = { def.key, p.type, p.model, p.label, p.minGrade, p.maxOut } }
    end
    q[#q + 1] = { query = 'INSERT INTO rm_job_versions (job_key, version, snapshot, changed_by, comment) VALUES (?, ?, ?, ?, ?)',
        values = { def.key, def.version, snapshot, nz(changedBy), (comment or ''):sub(1, 255) } }
    q[#q + 1] = { query = 'INSERT IGNORE INTO rm_job_accounts (job_key, balance, seq) VALUES (?, 0, 0)', values = { def.key } }

    local ok = MySQL.transaction.await(q)
    if not ok then return false, 'db_transaction_failed' end
    JC.SetJobInMemory(def)
    TriggerEvent('rm_job_creator:jobUpdated', def.key, def.version)
    return true, def.version
end

function JC.DeleteJob(jobKey)
    local ok = MySQL.transaction.await({
        { query = 'DELETE FROM rm_job_members WHERE job_key = ?', values = { jobKey } },
        { query = 'DELETE FROM rm_jobs WHERE job_key = ?', values = { jobKey } },
        { query = 'DELETE FROM rm_job_matrix WHERE job_a = ? OR job_b = ?', values = { jobKey, jobKey } },
    })
    if not ok then return false end
    JC.Jobs[jobKey] = nil
    JC.EffectiveCaps[jobKey] = nil
    for k in pairs(JC.Matrix) do
        local a, b = k:match('^(.-)|(.-)$')
        if a == jobKey or b == jobKey then JC.Matrix[k] = nil end
    end
    TriggerEvent('rm_job_creator:jobDeleted', jobKey)
    return true
end

function JC.SaveZone(z)
    local data = { center = z.center, radius = z.radius, points = z.points, minZ = z.minZ, maxZ = z.maxZ }
    MySQL.insert.await('INSERT INTO rm_job_zones (zone_key, label, ztype, data) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE label = VALUES(label), ztype = VALUES(ztype), data = VALUES(data)',
        { z.key, z.label, z.type, RM.JsonEncode(data) })
    JC.Zones[z.key] = z
end

function JC.SaveDepartment(d)
    MySQL.insert.await([[INSERT INTO rm_job_departments (dept_key, label, parent_key, head_job, description) VALUES (?, ?, NULLIF(?, ''), NULLIF(?, ''), ?)
        ON DUPLICATE KEY UPDATE label = VALUES(label), parent_key = VALUES(parent_key), head_job = VALUES(head_job), description = VALUES(description)]],
        { d.key, d.label, nz(d.parent), nz(d.headJob), d.description or '' })
    JC.Departments[d.key] = d
end

function JC.SaveMatrixRule(a, b, rule)
    if a > b then a, b = b, a end
    if rule == nil or rule == 'default' then
        MySQL.update.await('DELETE FROM rm_job_matrix WHERE job_a = ? AND job_b = ?', { a, b })
        JC.Matrix[pairKey(a, b)] = nil
    else
        MySQL.insert.await('INSERT INTO rm_job_matrix (job_a, job_b, rule) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE rule = VALUES(rule)', { a, b, rule })
        JC.Matrix[pairKey(a, b)] = rule
    end
end

function JC.SaveActivityRule(r)
    MySQL.insert.await([[INSERT INTO rm_job_activity_rules (activity_key, label, required_type, required_value, min_on_duty, ratio, active)
        VALUES (?, ?, ?, ?, ?, ?, 1) ON DUPLICATE KEY UPDATE label = VALUES(label), required_type = VALUES(required_type),
        required_value = VALUES(required_value), min_on_duty = VALUES(min_on_duty), ratio = VALUES(ratio), active = 1]],
        { r.key, r.label, r.requiredType, r.requiredValue, r.minOnDuty, r.ratio })
    JC.Activity[r.key] = r
end

function JC.SaveKV(k, v)
    MySQL.insert('INSERT INTO rm_job_kv (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { k, RM.JsonEncode(v) })
end

--- Presets spaeterer Etappen (PresetLateSeed) auf bestehenden Servern genau einmal nachtragen.
--- Ein Job, den ein Admin danach loescht, wird nicht erneut angelegt (Merker in rm_job_kv 'seeded_presets').
function JC.SeedLatePresets()
    if not Config.SeedLatePresets or type(PresetLateSeed) ~= 'table' then return end
    local row = MySQL.single.await("SELECT v FROM rm_job_kv WHERE k = 'seeded_presets'")
    local seeded = row and RM.JsonDecode(row.v, nil)
    if type(seeded) ~= 'table' then seeded = {} end
    local done, added = {}, {}
    for _, k in ipairs(seeded) do done[k] = true end
    for _, key in ipairs(PresetLateSeed) do
        if not done[key] then
            if not JC.Jobs[key] and Presets[key] then
                local def = JC.NormalizeJob(Presets[key])
                if def then
                    JC.SaveJob(def, 'system', 'Preset-Nachtrag')
                    added[#added + 1] = key
                end
            end
            done[key] = true
            seeded[#seeded + 1] = key
        end
    end
    JC.SaveKV('seeded_presets', seeded)
    if #added > 0 then RM.Log('INFO', 'Neue Berufe aus Presets angelegt: %s', table.concat(added, ', ')) end

    -- Aktivitaetsregeln spaeterer Etappen (PresetLateRules) ebenso genau einmal nachtragen
    if type(PresetLateRules) ~= 'table' then return end
    local rowR = MySQL.single.await("SELECT v FROM rm_job_kv WHERE k = 'seeded_rules'")
    local seededR = rowR and RM.JsonDecode(rowR.v, nil)
    if type(seededR) ~= 'table' then seededR = {} end
    local doneR, addedR = {}, {}
    for _, k in ipairs(seededR) do doneR[k] = true end
    for _, key in ipairs(PresetLateRules) do
        if not doneR[key] then
            if not JC.Activity[key] then
                for _, r in ipairs(PresetActivityRules) do
                    if r.key == key then
                        JC.SaveActivityRule(RM.DeepCopy(r))
                        addedR[#addedR + 1] = key
                        break
                    end
                end
            end
            doneR[key] = true
            seededR[#seededR + 1] = key
        end
    end
    JC.SaveKV('seeded_rules', seededR)
    if #addedR > 0 then RM.Log('INFO', 'Neue Aktivitaetsregeln angelegt: %s', table.concat(addedR, ', ')) end
end

--- Erstanlage aus Presets (nur bei leerer Job-Tabelle)
function JC.SeedIfEmpty()
    if not Config.SeedPresetsOnFirstStart then return end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM rm_jobs') or 0
    if tonumber(count) > 0 then return end
    RM.Log('INFO', 'Leere Job-Datenbank: lege Presets, Departments, Zonen und Regeln an ...')
    for _, d in ipairs(PresetDepartments) do JC.SaveDepartment({ key = d.key, label = d.label, description = d.description }) end
    for _, z in ipairs(Config.DefaultZones) do
        local norm = JC.NormalizeZone(z)
        if norm then JC.SaveZone(norm) end
    end
    for _, key in ipairs(PresetSeedOrder) do
        local def = JC.NormalizeJob(Presets[key])
        if def then JC.SaveJob(def, 'system', 'Preset-Erstanlage') end
    end
    for _, r in ipairs(PresetActivityRules) do JC.SaveActivityRule(RM.DeepCopy(r)) end
    for _, m in ipairs(PresetMatrix) do JC.SaveMatrixRule(m[1], m[2], m[3]) end
end
