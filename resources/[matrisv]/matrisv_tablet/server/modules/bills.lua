-- Rechnungen aus esx_billing (Tabelle billing), dazu ein eigener Verlauf der bezahlten
local paying = {}

local function senderName(b)
    if b.target_type == 'society' then
        local job = tostring(b.target):gsub('^society_', '')
        return MySQL.scalar.await('SELECT label FROM jobs WHERE name = ?', { job }) or job
    end
    local u = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { b.target })
    return u and Util.trim(('%s %s'):format(u.firstname or '', u.lastname or '')) or 'Privatperson'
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

local function societyAccount(name)
    local account
    TriggerEvent('esx_addonaccount:getSharedAccount', name, function(a) account = a end)
    return account
end

local function pay(ctx, id)
    local x = ctx.xPlayer
    local b = MySQL.single.await('SELECT * FROM billing WHERE id = ? AND identifier = ?', { id, ctx.owner })
    if not b then return Util.fail('Diese Rechnung gibt es nicht mehr.') end
    if b.amount <= 0 then return Util.fail('Diese Rechnung ist ungültig.') end
    if x.getAccount('bank').money < b.amount then return Util.fail('Auf deinem Konto ist nicht genug Geld.') end

    -- Empfänger prüfen, bevor Geld bewegt wird
    local credit
    if b.target_type == 'society' then
        local account = societyAccount(b.target)
        if not account then return Util.fail('Der Empfänger hat kein Konto. Melde dich beim Support.') end
        credit = function() account.addMoney(b.amount) end
    else
        local xTarget = ESX.GetPlayerFromIdentifier(b.target)
        if not xTarget then return Util.fail('Der Empfänger ist gerade nicht erreichbar.') end
        credit = function() xTarget.addAccountMoney('bank', b.amount, 'Rechnung bezahlt') end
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
    if paying[ctx.owner] then return Util.fail('Es läuft noch eine Zahlung. Warte einen Moment.') end
    paying[ctx.owner] = true
    local ok, r = pcall(pay, ctx, id)
    paying[ctx.owner] = nil
    if not ok then error(r, 0) end
    return r
end)
