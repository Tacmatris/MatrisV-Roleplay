-- Business: Mitarbeiter, Ränge, Firmenkasse und Protokoll. Nur für Ränge aus Config.Base.bossGrades.
local cfg = Lib.config('Business', { fireJob = 'unemployed', fireGrade = 0, hireDistance = 10.0, keepDays = 60 })
Business = { income = {} } -- income: Einnahmen je Firma seit der letzten Abfrage, treibt die Börse

function Business.log(job, who, what, amount)
    MySQL.insert.await('INSERT INTO matrisv_tablet_company_log (job, who, what, amount, date) VALUES (?, ?, ?, ?, ?)', { job, who, Util.text(what, 160), amount or 0, Util.now() })
end

-- Firmenkassen beobachten: Geld, das andere Scripts einzahlen oder abheben, landet so im Protokoll
local known, own = {}, {}
local function balances()
    local ok, rows = pcall(MySQL.query.await, "SELECT account_name AS name, money FROM addon_account_data WHERE owner IS NULL AND account_name LIKE 'society%'")
    return ok and rows or {}
end

local function booked(job, amount) own[job] = (own[job] or 0) + amount end

local function watch()
    for _, r in ipairs(balances()) do
        local job = r.name:gsub('^society_', '')
        local before = known[job]
        known[job] = r.money
        local delta = before and r.money - before - (own[job] or 0) or 0
        own[job] = nil
        if delta ~= 0 then
            if delta > 0 then Business.income[job] = (Business.income[job] or 0) + delta end
            -- Gleiche Richtung innerhalb einer Stunde zählt als ein Eintrag
            local what = delta > 0 and 'Einnahmen' or 'Ausgaben'
            local last = MySQL.single.await("SELECT id FROM matrisv_tablet_company_log WHERE job = ? AND who = 'System' AND what = ? AND date > ? ORDER BY id DESC LIMIT 1", { job, what, Util.now() - 3600000 })
            if last then MySQL.update.await('UPDATE matrisv_tablet_company_log SET amount = amount + ?, date = ? WHERE id = ?', { delta, Util.now(), last.id })
            else Business.log(job, 'System', what, delta) end
        end
    end
end

-- Dienstzeit je Woche, gezählt in Minuten. Wochen laufend ab 1970, Beginn am Montag
local function week() return (os.time() // 86400 + 3) // 7 end
local function clock()
    local w = week()
    for _, x in pairs(Lib.players()) do
        local j = x.getJob()
        if j.name ~= cfg.fireJob and Lib.onDuty(j) then
            MySQL.update.await('INSERT INTO matrisv_tablet_duty (owner, job, week, minutes) VALUES (?, ?, ?, 5) ON DUPLICATE KEY UPDATE minutes = minutes + 5', { x.identifier, j.name, w })
        end
    end
end

Schema.onReady(function()
    MySQL.update.await('DELETE FROM matrisv_tablet_company_log WHERE date < ?', { Util.now() - cfg.keepDays * 86400000 })
    MySQL.update.await('DELETE FROM matrisv_tablet_duty WHERE week < ?', { week() - 4 })
    watch()
    local n = 0
    while true do
        Wait(60000)
        n = n + 1
        watch()
        if n % 5 == 0 then clock() end
    end
end)

local DAYS = { 'So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa' }

Router.provide('business', function(_, ctx)
    local job = Lib.worker(ctx)
    if not job or not Lib.isBoss(job) or job.name == cfg.fireJob then return nil end
    local account = Lib.society(job.name)
    local grades = {}
    for _, g in ipairs(MySQL.query.await('SELECT grade, label FROM job_grades WHERE job_name = ? ORDER BY grade', { job.name }) or {}) do grades[#grades + 1] = { g.grade, g.label } end

    local staff, minutes = {}, {}
    for _, d in ipairs(MySQL.query.await('SELECT owner, minutes FROM matrisv_tablet_duty WHERE job = ? AND week = ?', { job.name, week() }) or {}) do minutes[d.owner] = d.minutes end
    for _, u in ipairs(MySQL.query.await('SELECT identifier, firstname, lastname, job_grade FROM users WHERE job = ? ORDER BY job_grade DESC, firstname LIMIT 200', { job.name }) or {}) do
        local x = Lib.online(u.identifier)
        local j = x and x.getJob()
        -- Wer gerade erst den Job gewechselt hat, steht in der Datenbank noch im alten
        if not x or j.name == job.name then
            local name = Util.trim(('%s %s'):format(u.firstname or '', u.lastname or ''))
            staff[#staff + 1] = {
                id = Persons.token(u.identifier), name = name ~= '' and name or 'Unbekannt', grade = j and j.grade or u.job_grade,
                online = x ~= nil, duty = x ~= nil and Lib.onDuty(j), hours = math.floor((minutes[u.identifier] or 0) / 6 + 0.5) / 10, me = u.identifier == ctx.owner,
            }
        end
    end

    local days, sums, now = {}, {}, os.time()
    for _, r in ipairs(MySQL.query.await('SELECT amount, date FROM matrisv_tablet_company_log WHERE job = ? AND amount <> 0 AND date > ?', { job.name, Util.now() - 7 * 86400000 }) or {}) do
        local k = os.date('%Y%m%d', math.floor(r.date / 1000))
        sums[k] = sums[k] or { 0, 0 }
        if r.amount > 0 then sums[k][1] = sums[k][1] + r.amount else sums[k][2] = sums[k][2] - r.amount end
    end
    for i = 6, 0, -1 do
        local t = now - i * 86400
        local s = sums[os.date('%Y%m%d', t)] or { 0, 0 }
        days[#days + 1] = { DAYS[os.date('*t', t).wday], s[1], s[2] }
    end
    local log = MySQL.query.await('SELECT who, what, amount, date FROM matrisv_tablet_company_log WHERE job = ? ORDER BY date DESC, id DESC LIMIT 150', { job.name }) or {}
    return { balance = account and account.money or 0, account = account ~= nil, staff = staff, grades = grades, week = days, log = log }
end)

local function boss(ctx)
    local job = Lib.worker(ctx)
    return job and Lib.isBoss(job) and job.name ~= cfg.fireJob and job or nil
end

local function changed(ctx, job)
    Lib.pushAll('business', function(x) local j = x.getJob() return x.source ~= ctx.source and j.name == job and Lib.isBoss(j) end)
    return { data = Router.collect(ctx, { business = true, profile = true }) }
end

-- Mitarbeiter der eigenen Firma, der nicht über mir steht
local function employee(ctx, job, token)
    local id = Persons.find(token)
    if not id then return nil, 'Diese Person arbeitet nicht mehr hier.' end
    if id == ctx.owner then return nil, 'Das kannst du nicht bei dir selbst ändern.' end
    local x = Lib.online(id)
    local name, grade
    if x then name, grade = x.getJob().name, x.getJob().grade
    else
        local u = MySQL.single.await('SELECT job, job_grade FROM users WHERE identifier = ?', { id }) or {}
        name, grade = u.job, u.job_grade
    end
    if name ~= job.name then return nil, 'Diese Person arbeitet nicht mehr hier.' end
    if grade > job.grade then return nil, 'Diese Person steht im Rang über dir.' end
    return id, x
end

local function setJob(id, x, job, grade)
    if x then x.setJob(job, grade) end
    MySQL.update.await('UPDATE users SET job = ?, job_grade = ? WHERE identifier = ?', { job, grade, id })
end

Router.register('business:setGrade', { ownerOnly = true }, function(ctx, p)
    local job = boss(ctx)
    if not job then return Util.fail('Das darf nur die Leitung.') end
    local id, x = employee(ctx, job, p.id)
    if not id then return Util.fail(x) end
    local grade = Lib.int(p.grade, 0, 1000)
    local g = grade and MySQL.single.await('SELECT label FROM job_grades WHERE job_name = ? AND grade = ?', { job.name, grade })
    if not g then return Util.fail('Diesen Rang gibt es nicht.') end
    if grade > job.grade then return Util.fail('Einen höheren Rang als deinen eigenen kannst du nicht vergeben.') end
    setJob(id, x, job.name, grade)
    Business.log(job.name, Lib.name(ctx.owner), ('%s ist jetzt %s'):format(Lib.name(id), g.label))
    Lib.notifyOwner(id, { app = 'profile', icon = 'briefcase', color = '#1d544f', title = job.label, text = ('Dein neuer Rang: %s'):format(g.label) })
    return changed(ctx, job.name)
end)

Router.register('business:fire', { ownerOnly = true }, function(ctx, p)
    local job = boss(ctx)
    if not job then return Util.fail('Das darf nur die Leitung.') end
    local id, x = employee(ctx, job, p.id)
    if not id then return Util.fail(x) end
    setJob(id, x, cfg.fireJob, cfg.fireGrade)
    Business.log(job.name, Lib.name(ctx.owner), ('%s gekündigt'):format(Lib.name(id)))
    Lib.notifyOwner(id, { app = 'profile', icon = 'briefcase', color = '#c62832', title = job.label, text = 'Dein Arbeitsverhältnis wurde beendet.' })
    return changed(ctx, job.name)
end)

Router.register('business:hire', { ownerOnly = true }, function(ctx, p)
    local job = boss(ctx)
    if not job then return Util.fail('Das darf nur die Leitung.') end
    local x, err = Lib.nearby(ctx, p.target, cfg.hireDistance)
    if not x then return Util.fail(err) end
    if x.getJob().name == job.name then return Util.fail('Diese Person arbeitet schon hier.') end
    local lowest = MySQL.scalar.await('SELECT MIN(grade) FROM job_grades WHERE job_name = ?', { job.name }) or 0
    setJob(x.identifier, x, job.name, lowest)
    Business.log(job.name, Lib.name(ctx.owner), ('%s eingestellt'):format(Lib.name(x.identifier)))
    Lib.notify(x.source, { app = 'profile', icon = 'briefcase', color = '#1d544f', title = job.label, text = 'Willkommen im Team.' })
    return changed(ctx, job.name)
end)

for _, dir in ipairs({ 'deposit', 'withdraw' }) do
    Router.register('business:' .. dir, { ownerOnly = true }, function(ctx, p)
        local job, amount, why = boss(ctx), Lib.int(p.amount, 1, 1000000000), Lib.line(p.why, 100)
        if not job then return Util.fail('Das darf nur die Leitung.') end
        if not amount then return Util.fail('Dieser Betrag ist nicht möglich.') end
        if why == '' then return Util.fail('Der Zweck fehlt.') end
        return Lib.once('society_' .. job.name, function()
            local account = Lib.society(job.name)
            if not account then return Util.fail('Deine Firma hat noch keine Kasse (esx_addonaccount).') end
            if dir == 'deposit' then
                if not Lib.take(ctx.xPlayer, amount, ('Einzahlung %s'):format(job.label)) then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end
                account.addMoney(amount)
            else
                if account.money < amount then return Util.fail('So viel ist nicht in der Firmenkasse.') end
                account.removeMoney(amount)
                ctx.xPlayer.addAccountMoney('bank', amount, ('Auszahlung %s'):format(job.label))
            end
            local signed = dir == 'deposit' and amount or -amount
            booked(job.name, signed)
            Business.log(job.name, Lib.name(ctx.owner), why, signed)
            return changed(ctx, job.name)
        end)
    end)
end

-- Abbuchung durch andere Module, zum Beispiel Bestellungen im Lager
function Business.charge(job, who, what, amount)
    local account = Lib.society(job)
    if not account or account.money < amount then return false end
    account.removeMoney(amount)
    booked(job, -amount)
    Business.log(job, who, what, -amount)
    return true
end
Business.watch = watch
