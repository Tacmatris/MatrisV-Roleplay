-- Rechnungen aus esx_billing (Tabelle billing), dazu ein eigener Verlauf der bezahlten
local cfg = Lib.config('Billing', { max = 100000, exclude = { 'unemployed' } })
Bills = {}

local function senderName(b)
    if b.target_type == 'society' then
        local job = tostring(b.target):gsub('^society_', '')
        return MySQL.scalar.await('SELECT label FROM jobs WHERE name = ?', { job }) or job
    end
    local name = Lib.name(b.target)
    return name ~= 'Unbekannt' and name or 'Privatperson'
end

Router.provide('bills', function(owner)
    local out, names = {}, {}
    for _, b in ipairs(MySQL.query.await('SELECT * FROM billing WHERE identifier = ? ORDER BY id DESC', { owner }) or {}) do
        names[b.target] = names[b.target] or senderName(b)
        out[#out + 1] = { id = b.id, from = names[b.target], reason = b.label, amount = b.amount }
    end
    for _, b in ipairs(MySQL.query.await('SELECT * FROM matrisv_tablet_bills_paid WHERE owner = ? ORDER BY paid_at DESC LIMIT 50', { owner }) or {}) do
        out[#out + 1] = { id = 'p' .. b.id, from = b.sender, reason = b.label, amount = b.amount, paid = b.paid_at }
    end
    return out
end)

local function pay(ctx, id)
    local x = ctx.xPlayer
    local b = MySQL.single.await('SELECT * FROM billing WHERE id = ? AND identifier = ?', { id, ctx.owner })
    if not b then return Util.fail('Diese Rechnung gibt es nicht mehr.') end
    if b.amount <= 0 then return Util.fail('Diese Rechnung ist ungültig.') end
    if x.getAccount('bank').money < b.amount then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end

    -- Empfänger prüfen, bevor Geld bewegt wird
    local credit
    if b.target_type == 'society' then
        local account = Lib.society((tostring(b.target):gsub('^society_', '')))
        if not account then return Util.fail('Der Empfänger hat kein Konto. Melde dich beim Support.') end
        credit = function() account.addMoney(b.amount) end
    else
        if not MySQL.scalar.await('SELECT 1 FROM users WHERE identifier = ?', { b.target }) then return Util.fail('Den Empfänger gibt es nicht mehr.') end
        credit = function() Lib.give(b.target, b.amount, 'Rechnung bezahlt') end
    end
    local sender = senderName(b)

    -- Erst löschen: Nur wer die Zeile wirklich entfernt, bezahlt. So wird nichts doppelt abgebucht.
    if MySQL.update.await('DELETE FROM billing WHERE id = ? AND identifier = ?', { id, ctx.owner }) ~= 1 then
        return Util.fail('Diese Rechnung wurde gerade schon bezahlt.')
    end
    x.removeAccountMoney('bank', b.amount, 'Rechnung')
    credit()
    MySQL.insert.await('INSERT INTO matrisv_tablet_bills_paid (owner, sender, label, amount, paid_at) VALUES (?, ?, ?, ?, ?)', { ctx.owner, sender, b.label, b.amount, Util.now() })
    return { bank = x.getAccount('bank').money }
end

Router.register('bills:pay', { ownerOnly = true }, function(ctx, p)
    local id = math.tointeger(tonumber(p.id))
    if not id then return Util.fail('Diese Rechnung gibt es nicht.') end
    return Lib.once(ctx.owner, pay, ctx, id)
end)

-- Neue Rechnung. job = Firma, deren Kasse das Geld bekommt, sonst geht es an from (Identifier).
function Bills.create(owner, from, job, label, amount)
    MySQL.insert.await('INSERT INTO billing (identifier, sender, target_type, target, label, amount) VALUES (?, ?, ?, ?, ?, ?)',
        { owner, from, job and 'society' or 'player', job and 'society_' .. job or from, Util.text(label, 200), amount })
    Lib.pushOwner(owner, 'bills')
    Lib.notifyOwner(owner, { app = 'billing', icon = 'receipt', color = '#1d6b40', title = ('Neue Rechnung: %d $'):format(amount), text = label })
end

-- Wer darf für seine Firma abrechnen? Jeder Job mit Firmenkasse.
function Bills.company(x)
    local job = x.getJob()
    return not Lib.has(cfg.exclude, job.name) and Lib.society(job.name) and job or nil
end

Router.provide('invoicing', function(_, ctx)
    if ctx.owner ~= ctx.xPlayer.identifier then return nil end
    local job = Bills.company(ctx.xPlayer)
    return { company = job and job.label or nil, max = cfg.max }
end)

Router.register('bills:write', { ownerOnly = true }, function(ctx, p)
    local label, amount = Lib.line(p.label, 120), Lib.int(p.amount, 1, cfg.max)
    if label == '' then return Util.fail('Der Grund fehlt.') end
    if not amount then return Util.fail(('Möglich sind 1 bis %d $.'):format(cfg.max)) end
    local x, err = Lib.nearby(ctx, p.target)
    if not x then return Util.fail(err) end
    if Util.limited(ctx.source, 'bill', 5, 60) then return Util.fail('Zu viele Rechnungen in kurzer Zeit. Warte einen Moment.') end
    local job = p.company and Bills.company(ctx.xPlayer)
    if p.company and not job then return Util.fail('Deine Fraktion hat keine Firmenkasse.') end
    Bills.create(x.identifier, ctx.owner, job and job.name, label, amount)
end)
