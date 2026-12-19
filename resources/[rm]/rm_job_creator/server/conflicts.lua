--[[
    rm_job_creator :: server/conflicts.lua
    Live-Konflikt-Checker fuer Job-Definitionen (Admin-UI prueft jeden Entwurf, Fehler blockieren das Speichern).
    Ergebnis: Liste { level = 'error'|'warning'|'info', code, message, path }
]]

local function add(list, level, code, message, path)
    list[#list + 1] = { level = level, code = code, message = message, path = path }
end

local function gradeExists(def, g)
    for _, gr in ipairs(def.grades) do if gr.grade == g then return true end end
    return false
end

local function zoneOk(key, extraZones)
    if extraZones and extraZones[key] then return true end
    return JC.ZoneExists(key)
end

--- Effektive Caps je Rang fuer einen Entwurf (Vererbung beachten)
local function effective(def)
    return JC.BuildEffectiveCaps(def)
end

--- Kann irgendjemand eine Freigabe fuer diese Capability erteilen?
local function approverPossible(def, capName, params, draftJobs)
    local approverJobKey = params.signoff_job or def.key
    local approverDef = approverJobKey == def.key and def or (draftJobs and draftJobs[approverJobKey]) or JC.Jobs[approverJobKey]
    if not approverDef then return false, 'missing_job' end
    local eff = effective(approverDef)
    local minGrade = params.signoff_min_grade or 0
    for _, g in ipairs(approverDef.grades) do
        if g.grade >= minGrade then
            local caps = eff[g.grade] or {}
            if caps['job.signoff_approve'] or caps[capName] then return true end
        end
    end
    return false, 'no_approver'
end

--- def: normalisierte Definition. opts.draftJobs / opts.extraZones fuer Bundle-Importe.
function JC.CheckConflicts(def, opts)
    opts = opts or {}
    local out = {}
    if not def.grades or #def.grades == 0 then
        add(out, 'error', 'no_grades', 'Der Job hat keine Raenge.', 'grades')
        return out
    end

    -- Grunddaten ------------------------------------------------------------
    if def.department and not JC.Departments[def.department] and not (opts.extraDepartments and opts.extraDepartments[def.department]) then
        add(out, 'error', 'unknown_department', ('Department "%s" existiert nicht.'):format(def.department), 'department')
    end
    if not gradeExists(def, def.defaultGrade) then
        add(out, 'error', 'default_grade_missing', ('Standard-Rang %d existiert nicht.'):format(def.defaultGrade), 'defaultGrade')
    end
    local expected = 0
    for _, g in ipairs(def.grades) do
        if g.grade ~= expected then
            add(out, 'warning', 'grade_gap', ('Luecke in den Raengen vor Rang %d.'):format(g.grade), 'grades')
            break
        end
        expected = expected + 1
    end
    local hasBoss = false
    local prevSalary
    for _, g in ipairs(def.grades) do
        if g.boss then hasBoss = true end
        if prevSalary and g.salary < prevSalary then
            add(out, 'warning', 'salary_inversion', ('Rang %d (%s) verdient weniger als der Rang darunter.'):format(g.grade, g.label), 'grades.' .. g.grade)
        end
        prevSalary = g.salary
    end
    if not hasBoss then add(out, 'warning', 'no_boss', 'Kein Rang ist als Leitung markiert.', 'grades') end

    -- Capabilities je Rang -------------------------------------------------------
    local eff = effective(def)
    local maxEsc = 0
    for _, lv in ipairs(def.settings.escalation.levels or {}) do maxEsc = math.max(maxEsc, lv.level) end
    local anyUndercoverCap, anyHireCap = false, false

    for idx, g in ipairs(def.grades) do
        local path = 'grades.' .. g.grade
        for capName, p in pairs(g.caps) do
            local meta = JC.CapRegistry[capName]
            local cpath = path .. '.caps.' .. capName
            if not meta then
                add(out, 'warning', 'unknown_capability', ('Unbekannte Capability "%s" (Modul nicht geladen?).'):format(capName), cpath)
            else
                if meta.risk == 'critical' and not p.signoff then
                    add(out, 'warning', 'critical_without_signoff', ('"%s" ist kritisch, aber ohne Zwei-Personen-Freigabe.'):format(meta.label), cpath)
                end
                if meta.economic and not p.max_amount and not p.max_percent and capName ~= 'economy.freeze_account' then
                    add(out, 'warning', 'unlimited_economy', ('Wirtschaftseingriff "%s" ohne Limit (max_amount/max_percent).'):format(meta.label), cpath)
                end
                if def.faction == 'criminal' and (meta.category == 'law' or meta.category == 'justice' or meta.category == 'government') then
                    add(out, 'error', 'faction_escalation', ('Kriminelle Fraktion erhaelt Staatsrecht "%s" (Capability-Eskalation).'):format(meta.label), cpath)
                end
            end
            if p.signoff then
                local okA, why = approverPossible(def, capName, p, opts.draftJobs)
                if not okA then
                    add(out, 'error', 'signoff_impossible', why == 'missing_job'
                        and ('Freigabe-Job "%s" fuer "%s" existiert nicht.'):format(tostring(p.signoff_job), capName)
                        or ('Niemand kann "%s" gegenzeichnen (kein Rang >= %d mit job.signoff_approve).'):format(capName, p.signoff_min_grade or 0), cpath)
                end
            end
            if p.delegable and g.grade == 0 then
                add(out, 'warning', 'delegable_low_grade', ('"%s" ist im Einstiegsrang delegierbar.'):format(capName), cpath)
            end
            if p.min_escalation and p.min_escalation > maxEsc then
                add(out, 'error', 'escalation_undefined', ('"%s" verlangt Eskalation %d, definiert ist max. %d.'):format(capName, p.min_escalation, maxEsc), cpath)
            end
            if type(p.zones) == 'table' then
                for _, z in ipairs(p.zones) do
                    if not zoneOk(z, opts.extraZones) then add(out, 'error', 'unknown_zone', ('Zone "%s" existiert nicht.'):format(z), cpath) end
                end
            end
            if type(p.max_uses) == 'table' and (not p.max_uses.count or p.max_uses.count < 1) then
                add(out, 'error', 'invalid_quota', ('Quote fuer "%s" ungueltig.'):format(capName), cpath)
            end
            if type(p.skill) == 'table' and p.skill.difficulty and not Config.SkillCheck.Difficulty[p.skill.difficulty] then
                add(out, 'error', 'invalid_skill', ('Skill-Schwierigkeit "%s" unbekannt.'):format(tostring(p.skill.difficulty)), cpath)
            end
            if capName == 'job.undercover' then anyUndercoverCap = true end
            if capName == 'job.hire' then anyHireCap = true end
        end
        -- Parameter-Override durch hoeheren Rang mit zusaetzlicher Freigabepflicht
        if def.settings.inheritCaps and idx > 1 then
            local below = eff[def.grades[idx - 1].grade] or {}
            for capName, p in pairs(g.caps) do
                local prev = below[capName]
                if prev and p.signoff and not prev.signoff then
                    add(out, 'warning', 'override_adds_signoff',
                        ('Rang %d ueberschreibt "%s" mit Freigabepflicht - die freie Nutzung aus dem Rang darunter geht verloren.'):format(g.grade, capName),
                        path .. '.caps.' .. capName)
                end
            end
        end
    end
    if not anyHireCap then add(out, 'info', 'no_hire', 'Kein Rang darf einstellen (nur Admins koennen Mitglieder hinzufuegen).', 'grades') end

    -- Einstellungen ---------------------------------------------------------------
    local s = def.settings
    for _, field in ipairs({ 'jurisdiction', 'dutyZones' }) do
        for _, z in ipairs(s[field] or {}) do
            if not zoneOk(z, opts.extraZones) then add(out, 'error', 'unknown_zone', ('Zone "%s" (%s) existiert nicht.'):format(z, field), 'settings.' .. field) end
        end
    end
    for _, z in ipairs(s.undercover.zones or {}) do
        if not zoneOk(z, opts.extraZones) then add(out, 'error', 'unknown_zone', ('Undercover-Zone "%s" existiert nicht.'):format(z), 'settings.undercover') end
    end
    if s.undercover.enabled then
        if not anyUndercoverCap then add(out, 'warning', 'undercover_no_cap', 'Undercover aktiv, aber kein Rang hat "job.undercover".', 'settings.undercover') end
        if not gradeExists(def, s.undercover.minGrade) then add(out, 'warning', 'undercover_grade', 'Undercover-Mindestrang existiert nicht.', 'settings.undercover') end
    end

    local shareSum = 0
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', nil)
    for _, part in ipairs(s.salaryMix) do
        shareSum = shareSum + part.share
        local src = part.source
        if src:sub(1, 9) == 'treasury:' then
            if cities and not cities[src:sub(10)] then
                add(out, 'error', 'unknown_treasury', ('Stadtkasse "%s" existiert nicht.'):format(src:sub(10)), 'settings.salaryMix')
            end
        elseif src ~= 'job_account' and src ~= 'mint' then
            add(out, 'error', 'unknown_salary_source', ('Unbekannte Gehaltsquelle "%s".'):format(src), 'settings.salaryMix')
        elseif src == 'mint' and not Config.Payroll.MintSourceAllowed then
            add(out, 'error', 'mint_disabled', 'Quelle "mint" ist in der Config deaktiviert.', 'settings.salaryMix')
        end
    end
    local paysSalary = false
    for _, g in ipairs(def.grades) do if g.salary > 0 then paysSalary = true end end
    if #s.salaryMix > 0 and shareSum ~= 100 then
        add(out, 'error', 'salary_mix_sum', ('Gehalts-Mixer ergibt %d%% statt 100%%.'):format(shareSum), 'settings.salaryMix')
    elseif #s.salaryMix == 0 and paysSalary then
        add(out, 'info', 'salary_mix_default', 'Kein Gehalts-Mixer: Lohn kommt zu 100% aus der Job-Kasse.', 'settings.salaryMix')
    end

    if s.mentor.required then
        local mentorPossible = false
        for _, g in ipairs(def.grades) do if g.grade >= s.mentor.minGrade then mentorPossible = true end end
        if not mentorPossible then add(out, 'error', 'mentor_impossible', 'Mentoren-Pflicht, aber kein Rang erreicht den Mentor-Mindestrang.', 'settings.mentor') end
        if def.probationDays == 0 then add(out, 'warning', 'mentor_without_probation', 'Mentoren-Pflicht ohne Probezeit hat keine Wirkung.', 'settings.mentor') end
    end

    for i, step in ipairs(s.careerPath) do
        if not gradeExists(def, step.from) or not gradeExists(def, step.to) then
            add(out, 'error', 'career_grade_missing', ('Karriereschritt %d verweist auf fehlenden Rang.'):format(i), 'settings.careerPath')
        elseif step.to <= step.from then
            add(out, 'warning', 'career_backwards', ('Karriereschritt %d fuehrt nicht nach oben.'):format(i), 'settings.careerPath')
        end
        if step.mentorApproval and not s.mentor.required then
            add(out, 'info', 'career_mentor_optional', ('Karriereschritt %d verlangt Mentor-Freigabe, Mentoren sind aber optional.'):format(i), 'settings.careerPath')
        end
    end

    if #s.immunity > 0 then
        if def.faction == 'criminal' then
            add(out, 'error', 'criminal_immunity', 'Kriminelle Fraktion mit Immunitaet ist nicht erlaubt.', 'settings.immunity')
        elseif def.faction == 'law' then
            add(out, 'warning', 'law_immunity', 'Gesetzeshueter mit Immunitaet - bewusst so gewollt?', 'settings.immunity')
        end
    end

    if s.dutyQuota.minutesPerWeek > 0 and s.dutyQuota.penalty == 'suspend' and def.probationDays == 0 then
        add(out, 'info', 'quota_suspend', 'Quote mit Suspendierung: Neue Mitglieder werden ggf. in der ersten Woche suspendiert.', 'settings.dutyQuota')
    end

    for _, p in ipairs(def.pools) do
        if not gradeExists(def, p.minGrade) then
            add(out, 'warning', 'pool_grade_missing', ('Pool "%s" verlangt nicht existierenden Rang %d.'):format(p.label, p.minGrade), 'pools')
        end
    end

    -- Doppeljob-Matrix: bestehende Mitglieder mit verbotener Kombination --------------
    if opts.checkMembers and JC.Jobs[def.key] and JC.Jobs[def.key].faction ~= def.faction then
        add(out, 'warning', 'faction_change', 'Fraktionswechsel: bestehende Doppeljobs koennen gegen die Matrix verstossen.', 'faction')
    end
    return out
end

function JC.HasErrors(list)
    for _, c in ipairs(list) do if c.level == 'error' then return true end end
    return false
end

--- Globale Pruefung aller Jobs + Matrix-Widersprueche
function JC.CheckAll()
    local report = {}
    for key, def in pairs(JC.Jobs) do
        local list = JC.CheckConflicts(def)
        if #list > 0 then report[key] = list end
    end
    local matrixIssues = {}
    for pk, rule in pairs(JC.Matrix) do
        local a, b = pk:match('^(.-)|(.-)$')
        if not JC.Jobs[a] or not JC.Jobs[b] then
            matrixIssues[#matrixIssues + 1] = { level = 'warning', code = 'matrix_orphan', message = ('Matrix-Regel %s verweist auf geloeschten Job.'):format(pk) }
        elseif rule ~= 'deny' then
            for _, r in ipairs(Config.FactionMatrix) do
                local fa, fb = JC.Jobs[a].faction, JC.Jobs[b].faction
                if r[3] == 'deny' and ((r[1] == fa and r[2] == fb) or (r[1] == fb and r[2] == fa)) then
                    matrixIssues[#matrixIssues + 1] = { level = 'warning', code = 'matrix_override',
                        message = ('%s + %s erlaubt, obwohl Fraktionen %s/%s verboten sind.'):format(a, b, fa, fb) }
                end
            end
        end
    end
    if #matrixIssues > 0 then report['_matrix'] = matrixIssues end
    return report
end
