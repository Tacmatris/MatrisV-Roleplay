--[[
    rm_banking :: shared/logic.lua
    Reine Rechenlogik (ohne Datenbank/Natives) - testbar mit Standard-Lua (tests/test_banking.lua).
    Alle Betraege Integer-Cent, Zinsen/Gebuehren in Basispunkten (1 bp = 0,01 %).
]]

BankLogic = {}
local L = BankLogic

local function int(v, mn, mx)
    if type(v) == 'string' then v = tonumber(v) end
    if type(v) ~= 'number' or v ~= v or v == math.huge or v == -math.huge then return nil end
    local i = math.tointeger(v)
    if not i then return nil end
    if mn and i < mn then return nil end
    if mx and i > mx then return nil end
    return i
end
L.Int = int

--- Kontonummer aus Praefix und Zufallszahl (8 Stellen)
function L.FormatNumber(prefix, n)
    return ('%s-%08d'):format(prefix, n % 100000000)
end

--- Normalisiert eine eingegebene Kontonummer ("mv 1234 5678" -> "MV-12345678"); nil wenn ungueltig
function L.ParseNumber(s, prefix)
    if type(s) ~= 'string' or #s > 24 then return nil end
    local up = s:upper():gsub('[%s%-]', '')
    local p = prefix:upper()
    if up:sub(1, #p) ~= p then return nil end
    local digits = up:sub(#p + 1)
    if not digits:match('^%d%d%d%d%d%d%d%d$') then return nil end
    return p .. '-' .. digits
end

--- Ueberweisungsgebuehr
function L.TransferFee(amount, cfg)
    amount = int(amount, 1)
    if not amount then return nil end
    local fee = amount * cfg.FeeBp // 10000
    if fee < cfg.FeeMin then fee = cfg.FeeMin end
    if fee > cfg.FeeMax then fee = cfg.FeeMax end
    return fee
end

--- Tageslimit: ok, Rest
function L.WithinDaily(used, limit, amount)
    used = int(used, 0) or 0
    amount = int(amount, 1)
    if not amount then return false, 0 end
    local rest = limit - used
    if rest < 0 then rest = 0 end
    return amount <= rest, rest
end

---------------------------------------------------------------------------
-- Kredite
---------------------------------------------------------------------------
--- Konditionen. Rueckgabe: terms | nil, Grund
--- terms = { product, principal, weeks, rateBp, interest, total, installment }
function L.LoanTerms(productKey, products, amount, weeks)
    local p = type(products) == 'table' and products[productKey]
    if not p then return nil, 'unknown_product' end
    amount = int(amount)
    weeks = int(weeks)
    if not amount or amount < p.min or amount > p.max then return nil, 'amount_out_of_range' end
    if not weeks or weeks < p.minWeeks or weeks > p.maxWeeks then return nil, 'weeks_out_of_range' end
    local interest = amount * p.rateBp * weeks // 10000
    local total = amount + interest
    local installment = (total + weeks - 1) // weeks
    return {
        product = productKey, label = p.label, principal = amount, weeks = weeks, rateBp = p.rateBp,
        interest = interest, total = total, installment = installment,
    }
end

--- Faellige Rate einer laufenden Schuld (letzte Rate ist der Rest)
function L.InstallmentDue(installment, totalDue, paid)
    local rest = (totalDue or 0) - (paid or 0)
    if rest <= 0 then return 0 end
    if installment > rest then return rest end
    return installment
end

--- Verspaetungsgebuehr fuer eine verpasste Rate
function L.LateFee(installment, bp)
    return math.max(1, installment * bp // 10000)
end

--- Darf der Schalter (ohne Kreditberater) selbst genehmigen?
function L.NpcApproval(product, score, bankerOnDuty)
    if not product or not product.npcApproval then return false, 'needs_banker' end
    if bankerOnDuty then return false, 'banker_available' end
    if (score or 0) < (product.minScore or 0) then return false, 'score_too_low' end
    return true
end

function L.ApplyScore(score, delta)
    local s = (int(score) or 50) + (int(delta) or 0)
    if s < 0 then s = 0 end
    if s > 100 then s = 100 end
    return s
end

---------------------------------------------------------------------------
-- Zinsen / Schliessfaecher
---------------------------------------------------------------------------
function L.Interest(balance, rateBp, maxBalance)
    balance = int(balance, 0) or 0
    if balance > maxBalance then balance = maxBalance end
    return balance * rateBp // 10000
end

--- Neues "bezahlt bis" bei Vorauszahlung; nil wenn ueber dem Maximum
function L.BoxPrepay(paidUntil, now, weeks, maxWeeks)
    weeks = int(weeks, 1, maxWeeks)
    if not weeks then return nil, 'invalid_weeks' end
    local base = (paidUntil and paidUntil > now) and paidUntil or now
    local newUntil = base + weeks * 7 * 86400
    if newUntil - now > maxWeeks * 7 * 86400 then return nil, 'prepay_limit' end
    return newUntil
end

--- 'active' (bezahlt) | 'grace' (ueberfaellig, noch nutzbar) | 'locked'
function L.BoxState(paidUntil, now, graceDays)
    paidUntil = paidUntil or 0
    if now <= paidUntil then return 'active' end
    if now <= paidUntil + graceDays * 86400 then return 'grace' end
    return 'locked'
end

return BankLogic
