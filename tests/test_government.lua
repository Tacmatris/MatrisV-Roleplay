-- Tests: rm_government/shared/logic.lua (Steuern, Aenderungsregeln, Preisdeckel, Schulden, Gewerbe) + Konfiguration
SetTestResource('rm_government')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_government/config.lua')
dofile('resources/[rm]/rm_government/shared/logic.lua')
local GL = GovLogic
local T = Config.Taxes

-- Steuerbetrag
Check('Steuer: 5 % von $10', GL.TaxOf(1000, 500) == 50)
Check('Steuer: abgerundet', GL.TaxOf(999, 500) == 49)
Check('Steuer: negativ = 0', GL.TaxOf(-100, 500) == 0)
Check('Steuer: Bruchteil = 0', GL.TaxOf(10.5, 500) == 0)
Check('Steuer: Landessteuer -> Staatskasse', GL.TaxCity(T.income, 'valentine') == 'state')
Check('Steuer: Stadtsteuer -> Stadt', GL.TaxCity(T.sales, 'valentine') == 'valentine')

-- Aenderungsregeln (Wahl-/Steuer-Manipulation begrenzen)
local ok, pts = GL.CheckRateChange(T.sales, 500, 700)
Check('Satz: erlaubte Aenderung', ok == true and pts == 2)
Check('Satz: Schritt zu gross', select(2, GL.CheckRateChange(T.sales, 500, 500 + T.sales.maxStep + 1)) == 'step_too_large')
Check('Satz: ueber Maximum', select(2, GL.CheckRateChange(T.sales, T.sales.max, T.sales.max + 1)) == 'rate_out_of_range')
Check('Satz: negativ', select(2, GL.CheckRateChange(T.sales, 0, -1)) == 'rate_out_of_range')
Check('Satz: keine Aenderung', select(2, GL.CheckRateChange(T.sales, 500, 500)) == 'no_change')
Check('Satz: Unsinn', select(2, GL.CheckRateChange(T.sales, 500, '7%')) == 'invalid_rate')
Check('Satz: Bruchteil-bp', select(2, GL.CheckRateChange(T.sales, 500, 600.5)) == 'invalid_rate')
Check('Sperrzeit: laeuft', GL.CooldownLeft(1000, 1000 + 3600, 24) == 23 * 3600)
Check('Sperrzeit: frei', GL.CooldownLeft(1000, 1000 + 25 * 3600, 24) == 0)

-- Preisdeckel
local PC = Config.PriceCaps
local okC, below = GL.CheckCap(100, 80, PC)
Check('Deckel: 20 % unter Referenz', okC == true and below == 20)
Check('Deckel: ueber Referenz = 0 %', select(2, GL.CheckCap(100, 150, PC)) == 0)
Check('Deckel: zu niedrig', select(2, GL.CheckCap(100, 100 - PC.MaxBelowPercent - 1, PC)) == 'cap_too_low')
Check('Deckel: zu hoch', select(2, GL.CheckCap(100, 100 + PC.MaxAbovePercent + 1, PC)) == 'cap_too_high')
Check('Deckel: keine Referenz', select(2, GL.CheckCap(nil, 50, PC)) == 'item_not_cappable')
Check('Deckel: Preis 0', select(2, GL.CheckCap(100, 0, PC)) == 'invalid_price')

-- Schulden
Check('Schuld: Rest', GL.DebtRest(1000, 50, 300) == 750)
Check('Schuld: ueberzahlt = 0', GL.DebtRest(1000, 0, 1200) == 0)
Check('Zuschlag: 5 %', GL.LateFee(1000, 500) == 50)
Check('Zuschlag: mind. 1 Cent', GL.LateFee(1, 500) == 1)
Check('Zuschlag: nichts offen', GL.LateFee(0, 500) == 0)

-- Gewerbe
Check('Gewerbe: abgelaufen', GL.LicenseState('active', 100, 200) == 'expired')
Check('Gewerbe: gueltig', GL.LicenseState('active', 300, 200) == 'active')
Check('Gewerbe: entzogen bleibt entzogen', GL.LicenseState('revoked', 300, 200) == 'revoked')
Check('Name: normal', GL.CleanName("  Malloy's   Gemischtwaren ", 40) == "Malloy's Gemischtwaren")
Check('Name: zu kurz', GL.CleanName('ab', 40) == nil)
Check('Name: HTML', GL.CleanName('<b>Saloon</b>', 40) == nil)
Check('Name: zu lang', GL.CleanName(string.rep('a', 41), 40) == nil)

-- Konfiguration
local taxOk, stateCount = true, 0
for _, t in pairs(T) do
    if not (t.label and t.min >= 0 and t.max >= t.min and t.default >= t.min and t.default <= t.max and t.maxStep > 0 and t.cooldownHours >= 1) then taxOk = false end
    if t.max > 5000 then taxOk = false end -- rm_shops akzeptiert hoechstens 50 %
end
Check('Konfig: Steuerrahmen schluessig', taxOk)
local cities = {}
for _, o in pairs(Config.Offices) do
    for _, c in ipairs(o.cities) do
        if c == 'state' then stateCount = stateCount + 1 end
        cities[c] = (cities[c] or 0) + 1
    end
end
local dup = false
for _, n in pairs(cities) do if n > 1 then dup = true end end
Check('Konfig: genau eine Amtsstube fuer die Staatskasse', stateCount == 1)
Check('Konfig: jede Kasse nur einer Amtsstube zugeordnet', not dup)
local bridgeCfg = io.open('resources/[rm]/rm_core_bridge/config.lua', 'r')
local bc = bridgeCfg and bridgeCfg:read('a') or ''
if bridgeCfg then bridgeCfg:close() end
local known = true
for c in pairs(cities) do if not bc:find('%f[%w_]' .. c .. '%s*=') then known = false end end
Check('Konfig: Kassen existieren in der Bridge', known)
local licOk = true
for _, l in pairs(Config.Licenses.Types) do if not (l.label and l.fee >= 0 and l.weekly >= 0) then licOk = false end end
Check('Konfig: Gewerbearten schluessig', licOk)
local capsRefOk = true
for _, ref in pairs(PC.Items) do if math.type(ref) ~= 'integer' or ref <= 0 then capsRefOk = false end end
Check('Konfig: Richtpreise ganzzahlig', capsRefOk)

dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local capsOk = true
for _, c in ipairs({ 'economy.set_tax', 'economy.price_cap', 'economy.subsidy', 'economy.collect_tax', 'gov.issue_license', 'gov.revoke_license',
    'gov.treasury_withdraw', 'gov.treasury_view', 'gov.tax_debt', 'gov.mayor' }) do
    if not Capabilities[c] then capsOk = false end
end
Check('Konfig: Verwaltungs-Capabilities im Katalog', capsOk)
Check('Konfig: Preisdeckel/Steuer sind Prozent-Capabilities', Capabilities['economy.set_tax'].params.max_percent ~= nil and Capabilities['economy.price_cap'].params.max_percent ~= nil)
