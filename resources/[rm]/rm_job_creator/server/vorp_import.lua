--[[
    rm_job_creator :: server/vorp_import.lua
    Uebernahme bestehender VORP-Jobs (Tabelle characters: job, jobgrade) in den Job-Creator.

    Warum: Der Job-Creator spiegelt seinen Job nach VORP (Config.MirrorFrameworkJob). Wer im Job-Creator
    keinen Beruf hat, steht nach dem naechsten Login auch in VORP auf "unemployed". Alte VORP-Jobs
    gehoeren deshalb VOR dem ersten Start mit dem Paket uebernommen.

    Nur Serverkonsole:
      rmvorpjobs          Vorschau: welche VORP-Jobs es gibt, wohin sie gehen, wie viele Charaktere
      rmvorpjobs import   uebernimmt die Vorschau

    Regeln:
      - Uebernommen werden nur Charaktere OHNE Beruf im Job-Creator (Hauptberuf und Rechte bleiben unberuehrt).
      - Ziel: Config.VorpJobMap[vorpJob], sonst ein gleichnamiger Beruf. false = auslassen.
      - Rang: fester Rang aus der Zuordnung, sonst derselbe Rang, sonst der naechstniedrigere, sonst der niedrigste.
      - Wiederholbar: Ein zweiter Lauf findet die Uebernommenen als Mitglieder und ueberspringt sie.
]]

local function sortedGrades(jobKey)
    local job = JC.Jobs[jobKey]
    local list = {}
    for _, g in ipairs(job and job.grades or {}) do list[#list + 1] = g.grade end
    table.sort(list)
    return list
end

--- Rang im Ziel-Beruf fuer einen VORP-Rang (siehe Regeln oben)
function JC.VorpImportGrade(jobKey, vorpGrade, fixed)
    local grades = sortedGrades(jobKey)
    if #grades == 0 then return nil end
    if fixed ~= nil then
        fixed = math.tointeger(tonumber(fixed))
        if fixed and JC.GetGrade(jobKey, fixed) then return fixed end
        return nil
    end
    vorpGrade = math.tointeger(tonumber(vorpGrade)) or 0
    local best = grades[1]
    for _, g in ipairs(grades) do
        if g <= vorpGrade then best = g end
    end
    return best
end

--- Ziel-Beruf fuer einen VORP-Jobnamen. Liefert key, fixedGrade oder nil, Grund.
function JC.VorpImportTarget(vorpJob, map)
    if type(vorpJob) ~= 'string' or vorpJob == '' or vorpJob == 'unemployed' then return nil, 'none' end
    local m = (map or {})[vorpJob]
    if m == false then return nil, 'excluded' end
    local key, fixed = vorpJob, nil
    if type(m) == 'string' then key = m
    elseif type(m) == 'table' then key, fixed = m.job, m.grade end
    if type(key) ~= 'string' or not JC.Jobs[key] then return nil, 'no_match' end
    return key, fixed
end

--- Reine Planung (ohne Datenbank): rows = { { cid, job, jobgrade } }, members = { [cid] = true }
function JC.PlanVorpJobImport(rows, members, map)
    local plan = { byJob = {}, order = {}, todo = {}, members = 0, unmapped = 0, excluded = 0, badGrade = 0 }
    for _, r in ipairs(rows or {}) do
        local cid = tostring(r.cid or '')
        local vorpJob = r.job
        if cid ~= '' and type(vorpJob) == 'string' and vorpJob ~= '' and vorpJob ~= 'unemployed' then
            local e = plan.byJob[vorpJob]
            if not e then
                e = { vorp = vorpJob, count = 0, import = 0, member = 0, grades = {} }
                plan.byJob[vorpJob] = e
                plan.order[#plan.order + 1] = vorpJob
            end
            e.count = e.count + 1
            local key, fixedOrWhy = JC.VorpImportTarget(vorpJob, map)
            e.key, e.why = key, (not key) and fixedOrWhy or nil
            if not key then
                if fixedOrWhy == 'excluded' then plan.excluded = plan.excluded + 1 else plan.unmapped = plan.unmapped + 1 end
            elseif members[cid] then
                e.member = e.member + 1
                plan.members = plan.members + 1
            else
                local grade = JC.VorpImportGrade(key, r.jobgrade, fixedOrWhy)
                if grade == nil then
                    plan.badGrade = plan.badGrade + 1
                    e.why = 'bad_grade'
                else
                    local vg = math.tointeger(tonumber(r.jobgrade)) or 0
                    e.grades[vg] = grade
                    e.import = e.import + 1
                    plan.todo[#plan.todo + 1] = { cid = cid, key = key, grade = grade, vorp = vorpJob, vorpGrade = vg }
                    members[cid] = true -- ein Charakter, ein Import (VORP kennt nur einen Job je Charakter)
                end
            end
        end
    end
    table.sort(plan.order)
    return plan
end

local WHY = { excluded = 'ausgelassen (Config.VorpJobMap = false)', no_match = 'kein passender Beruf, in Config.VorpJobMap eintragen', bad_grade = 'fester Rang existiert nicht' }

local function printPlan(plan)
    print('^3[rm_job_creator]^7 VORP-Jobs in der Tabelle characters:')
    for _, name in ipairs(plan.order) do
        local e = plan.byJob[name]
        if e.key then
            local g = {}
            for vg, rg in pairs(e.grades) do g[#g + 1] = ('%d->%d'):format(vg, rg) end
            table.sort(g)
            print(('  %-22s %4d Charaktere -> %-18s uebernehmen %d, schon Mitglied %d%s'):format(e.vorp, e.count, e.key, e.import, e.member,
                #g > 0 and ('  Raenge ' .. table.concat(g, ' ')) or ''))
        else
            print(('  %-22s %4d Charaktere -> %s'):format(e.vorp, e.count, WHY[e.why] or tostring(e.why)))
        end
    end
    print(('  Zu uebernehmen: %d | schon im Job-Creator: %d | ohne Ziel: %d | ausgelassen: %d'):format(#plan.todo, plan.members, plan.unmapped, plan.excluded))
end

local function loadPlan()
    local rows = MySQL.query.await("SELECT charidentifier AS cid, job, jobgrade FROM characters WHERE job IS NOT NULL AND job <> '' AND job <> 'unemployed'") or {}
    local members = {}
    for _, m in ipairs(MySQL.query.await('SELECT DISTINCT cid FROM rm_job_members') or {}) do members[tostring(m.cid)] = true end
    return JC.PlanVorpJobImport(rows, members, Config.VorpJobMap)
end

local running = false
RegisterCommand('rmvorpjobs', function(src, args)
    if src ~= 0 then return end -- nur Serverkonsole: der Import vergibt Raenge und damit Rechte
    if not JC.Ready then return print('^1[rm_job_creator]^7 Job-Creator ist noch nicht bereit.') end
    if GetResourceState('vorp_core') ~= 'started' then return print('^1[rm_job_creator]^7 rmvorpjobs ist nur mit VORP sinnvoll (vorp_core laeuft nicht).') end
    if running then return print('^3[rm_job_creator]^7 Ein Import laeuft bereits.') end
    running = true
    CreateThread(function()
        local ok, err = pcall(function()
            local plan = loadPlan()
            printPlan(plan)
            if args[1] ~= 'import' then
                if #plan.todo > 0 then print('  Uebernehmen mit: rmvorpjobs import') end
                return
            end
            local done, failed = 0, {}
            for i, t in ipairs(plan.todo) do
                local okSet, why = JC.AdminSetJob(t.cid, t.key, t.grade, 'vorp_import')
                if okSet then done = done + 1 else failed[#failed + 1] = ('%s (%s): %s'):format(t.cid, t.vorp, tostring(why)) end
                if i % 25 == 0 then Wait(0) end
            end
            RM.Audit(nil, 'admin', 'vorp_job_import', { imported = done, failed = #failed }, 1)
            print(('^2[rm_job_creator]^7 Uebernommen: %d, fehlgeschlagen: %d'):format(done, #failed))
            for i = 1, math.min(#failed, 20) do print('  ' .. failed[i]) end
        end)
        running = false
        if not ok then print('^1[rm_job_creator]^7 rmvorpjobs fehlgeschlagen: ' .. tostring(err)) end
    end)
end, true)
