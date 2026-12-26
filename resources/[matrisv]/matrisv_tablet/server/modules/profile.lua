-- Ausweis, Geld, Job und Lizenzen aus users, jobs, job_grades, user_licenses
local ICONS = { drive = 'car', drive_bike = 'motorcycle', drive_truck = 'truck', dmv = 'identification-card', weapon = 'crosshair', boat = 'boat', aircraft = 'airplane-tilt' }

local function licenses(owner)
    local ok, rows = pcall(MySQL.query.await, 'SELECT ul.type, l.label FROM user_licenses ul LEFT JOIN licenses l ON l.type = ul.type WHERE ul.owner = ?', { owner })
    local out = {}
    for _, r in ipairs(ok and rows or {}) do
        out[#out + 1] = { type = r.type, label = r.label or r.type, icon = ICONS[r.type] or 'seal-check', valid = true }
    end
    return out
end

Router.provide('profile', function(owner)
    local u = MySQL.single.await('SELECT * FROM users WHERE identifier = ?', { owner })
    if not u then error('Charakter nicht gefunden') end
    local serial = Device.forOwner(owner).serial
    local x = ESX.GetPlayerFromIdentifier(owner)
    local acc, job = Util.decode(u.accounts) or {}, nil
    if x then
        for _, a in pairs(x.getAccounts()) do acc[a.name] = a.money end
        local j = x.getJob()
        job = { name = j.name, label = j.label, grade = j.grade, gradeLabel = j.grade_label, boss = j.grade_name == 'boss' }
    else
        local j = MySQL.single.await('SELECT j.label, g.label AS grade_label, g.name AS grade_name FROM jobs j LEFT JOIN job_grades g ON g.job_name = j.name AND g.grade = ? WHERE j.name = ?', { u.job_grade, u.job }) or {}
        job = { name = u.job, label = j.label or u.job, grade = u.job_grade, gradeLabel = j.grade_label or '', boss = j.grade_name == 'boss' }
    end
    local first, last = u.firstname or '', u.lastname or ''
    local sex = tostring(u.sex or ''):lower()
    return {
        name = Util.trim(first .. ' ' .. last), firstname = first, lastname = last,
        dob = Util.date(u.dateofbirth), height = tonumber(u.height) or 0,
        sex = (sex == 'f' or sex == '1') and 'weiblich' or (sex == 'm' or sex == '0') and 'männlich' or 'divers',
        nationality = Config.Nationality, id = u.ssn and tostring(u.ssn) or 'SA-' .. serial:sub(4):gsub('%-', ''),
        phone = u.phone_number and tostring(u.phone_number) or 'Nicht hinterlegt', mail = 'Nicht eingerichtet',
        job = job, accounts = { bank = acc.bank or 0, money = acc.money or 0, black = acc.black_money or 0 },
        licenses = licenses(owner),
    }
end)

Router.register('id:show', { ownerOnly = true }, function(ctx, p)
    local target = math.tointeger(tonumber(p.target))
    local xTarget = target and ESX.GetPlayerFromId(target)
    if not xTarget or target == ctx.source then return Util.fail('Diese Person ist nicht mehr da.') end
    local a, b = GetEntityCoords(GetPlayerPed(ctx.source)), GetEntityCoords(GetPlayerPed(target))
    if #(a - b) > Config.IdDistance then return Util.fail('Diese Person ist zu weit weg.') end

    local me = Router.providers.profile(ctx.owner)
    local text
    if p.doc == 'Ausweis' then
        text = ('Geboren %s, %d cm, %s. Nummer %s'):format(me.dob, me.height, me.sex, me.id)
    else
        for _, l in ipairs(me.licenses) do if l.label == p.doc then text = ('Gültig. Nummer %s'):format(me.id) end end
        if not text then return Util.fail('Dieses Dokument hast du nicht.') end
    end
    local title = ('%s: %s'):format(p.doc, me.name)
    TriggerClientEvent('matrisv_tablet:notify', target, { app = 'profile', icon = 'identification-card', color = '#1f5078', title = title, text = text })
    xTarget.showNotification(('%s. %s'):format(title, text))
end)
