--[[
    rm_core_bridge :: server/vorp_migrate.lua
    Guthaben aus vorp_banking (Tabelle bank_users) beim Umstieg auf rm_banking auszahlen.

    Warum: Nach dem Entfernen von vorp_banking liegt das Bankgeld der Spieler unerreichbar in bank_users.
    Dieser Befehl bucht es als Bargeld gut (Dollar und Gold), ueber Bridge.AddMoneyOffline: online sofort,
    sonst vorgemerkt bis zur Charakterwahl (rm_money_pending), immer mit Ledger-Eintrag "vorp_bank:<Bank>".
    Die Spieler zahlen es danach selbst bei rm_banking ein. Gegenstaende aus den Bankfaechern (Spalte items)
    uebernimmt der Befehl nicht; die Vorschau nennt, wie viele Faecher etwas enthalten.

    Nur Serverkonsole, vorp_banking muss gestoppt sein:
      rmvorpbank          Vorschau
      rmvorpbank import   auszahlen; jede Zeile wird vorher auf 0 gesetzt (ein zweiter Lauf zahlt nichts doppelt)
]]

local function toCents(v)
    v = tonumber(v) or 0
    if v <= 0 then return 0 end
    return math.floor(v * 100 + 0.5)
end

local function hasItems(raw)
    if type(raw) ~= 'string' then return false end
    local s = raw:gsub('%s', '')
    return s ~= '' and s ~= '[]' and s ~= '{}' and s ~= 'null'
end

--- Reine Planung: rows aus bank_users. Liefert Zeilen mit Cent-Betraegen und Summen.
function Bridge.PlanVorpBankMigration(rows)
    local plan = { list = {}, cash = 0, gold = 0, chars = 0, itemBoxes = 0 }
    local seen = {}
    for _, r in ipairs(rows or {}) do
        local cid = r.charidentifier ~= nil and tostring(r.charidentifier) or ''
        local cash, gold = toCents(r.money), toCents(r.gold)
        if hasItems(r.items) then plan.itemBoxes = plan.itemBoxes + 1 end
        if cid ~= '' and (cash > 0 or gold > 0) then
            plan.list[#plan.list + 1] = { id = r.id, cid = cid, bank = tostring(r.name or '?'):sub(1, 32), cash = cash, gold = gold }
            plan.cash, plan.gold = plan.cash + cash, plan.gold + gold
            if not seen[cid] then seen[cid] = true plan.chars = plan.chars + 1 end
        end
    end
    return plan
end

--- Bucht einen Betrag in Stuecken bis Config.Money.MaxTransaction. Liefert den nicht gebuchten Rest.
local function creditChunks(cid, cents, currency, reason)
    local max = Config.Money.MaxTransaction
    while cents > 0 do
        local part = math.min(cents, max)
        local ok, why = Bridge.AddMoneyOffline(cid, part, currency, reason)
        if not ok then return cents, why end
        cents = cents - part
    end
    return 0
end

local function centsToDb(c) return ('%d.%02d'):format(c // 100, c % 100) end

local running = false
RegisterCommand('rmvorpbank', function(src, args)
    if src ~= 0 then return end
    if not Bridge.Ready or Bridge.AdapterName ~= 'vorp' then return print('^1[rm_core_bridge]^7 rmvorpbank braucht den VORP-Adapter.') end
    if GetResourceState('vorp_banking') == 'started' then
        return print('^1[rm_core_bridge]^7 Erst vorp_banking stoppen (stop vorp_banking und aus der server.cfg nehmen), sonst bucht es weiter.')
    end
    if running then return print('^3[rm_core_bridge]^7 rmvorpbank laeuft bereits.') end
    running = true
    CreateThread(function()
        local ok, err = pcall(function()
            local rows = MySQL.query.await('SELECT id, name, charidentifier, money, gold, items FROM bank_users')
            if type(rows) ~= 'table' then return print('^1[rm_core_bridge]^7 Tabelle bank_users nicht lesbar (vorp_banking nie installiert?).') end
            local plan = Bridge.PlanVorpBankMigration(rows)
            print(('^3[rm_core_bridge]^7 vorp_banking: %d Konten mit Guthaben, %d Charaktere, zusammen %s und %s Gold. Bankfaecher mit Gegenstaenden: %d (werden nicht uebernommen).')
                :format(#plan.list, plan.chars, RM.FormatMoney(plan.cash), centsToDb(plan.gold), plan.itemBoxes))
            if args[1] ~= 'import' then
                if #plan.list > 0 then print('  Auszahlen mit: rmvorpbank import') end
                return
            end
            local done, failed = 0, {}
            for i, e in ipairs(plan.list) do
                local claimed = MySQL.update.await('UPDATE bank_users SET money = 0, gold = 0 WHERE id = ? AND (money > 0 OR gold > 0)', { e.id })
                if (claimed or 0) == 1 then
                    local reason = 'vorp_bank:' .. e.bank
                    local restCash, why = creditChunks(e.cid, e.cash, 'cash', reason)
                    local restGold, whyG = 0, nil
                    if restCash == 0 then restGold, whyG = creditChunks(e.cid, e.gold, 'gold', reason) else restGold = e.gold end
                    if restCash > 0 or restGold > 0 then
                        MySQL.update.await('UPDATE bank_users SET money = ?, gold = ? WHERE id = ?', { centsToDb(restCash), centsToDb(restGold), e.id })
                        failed[#failed + 1] = ('Charakter %s, %s: %s'):format(e.cid, e.bank, tostring(why or whyG))
                    else
                        done = done + 1
                    end
                end
                if i % 25 == 0 then Wait(0) end
            end
            Bridge.Audit(nil, 'admin', 'vorp_bank_migration', { done = done, failed = #failed, cash = plan.cash, gold = plan.gold }, 2)
            print(('^2[rm_core_bridge]^7 Ausgezahlt: %d Konten, fehlgeschlagen: %d (Restbetrag steht wieder in bank_users).'):format(done, #failed))
            for i = 1, math.min(#failed, 20) do print('  ' .. failed[i]) end
        end)
        running = false
        if not ok then print('^1[rm_core_bridge]^7 rmvorpbank fehlgeschlagen: ' .. tostring(err)) end
    end)
end, true)
