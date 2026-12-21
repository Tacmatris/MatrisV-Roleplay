-- Tests: rm_banking/shared/logic.lua (Kontonummern, Gebuehren, Limits, Kredite, Bonitaet, Zinsen, Schliessfach) + Konfiguration
SetTestResource('rm_banking')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_banking/config.lua')
dofile('resources/[rm]/rm_banking/shared/logic.lua')
local BL = BankLogic
local P = Config.Loans.Products

-- Kontonummern
Check('Nummer: Format', BL.FormatNumber('MV', 1234) == 'MV-00001234')
Check('Nummer: Eingabe normalisiert', BL.ParseNumber('mv 1234 5678', 'MV') == 'MV-12345678')
Check('Nummer: mit Strich', BL.ParseNumber('MV-12345678', 'MV') == 'MV-12345678')
Check('Nummer: zu kurz', BL.ParseNumber('MV-1234567', 'MV') == nil)
Check('Nummer: falsches Praefix', BL.ParseNumber('XX-12345678', 'MV') == nil)
Check('Nummer: SQL-Muell', BL.ParseNumber("MV-1234' OR 1=1", 'MV') == nil)
Check('Nummer: kein String', BL.ParseNumber(12345678, 'MV') == nil)

-- Gebuehren & Limits
local T = { FeeBp = 50, FeeMin = 5, FeeMax = 500 }
Check('Gebuehr: Minimum', BL.TransferFee(100, T) == 5)
Check('Gebuehr: Prozent', BL.TransferFee(20000, T) == 100)
Check('Gebuehr: Maximum', BL.TransferFee(10000000, T) == 500)
Check('Gebuehr: negativ abgelehnt', BL.TransferFee(-100, T) == nil)
Check('Gebuehr: Bruchteil abgelehnt', BL.TransferFee(10.5, T) == nil)
local okD, rest = BL.WithinDaily(400, 1000, 600)
Check('Tageslimit: genau erreicht', okD == true and rest == 600)
Check('Tageslimit: ueberschritten', BL.WithinDaily(400, 1000, 601) == false)
Check('Tageslimit: Unsinn', BL.WithinDaily(0, 1000, 'abc') == false)

-- Kredite
local t = BL.LoanTerms('small', P, 20000, 4)
Check('Kredit: Zinsen', t and t.interest == 20000 * P.small.rateBp * 4 // 10000)
Check('Kredit: Gesamt = Rate*Wochen (aufgerundet)', t and t.installment * t.weeks >= t.total and (t.installment - 1) * t.weeks < t.total)
Check('Kredit: unbekanntes Produkt', select(2, BL.LoanTerms('mega', P, 20000, 4)) == 'unknown_product')
Check('Kredit: Betrag zu klein', select(2, BL.LoanTerms('small', P, P.small.min - 1, 2)) == 'amount_out_of_range')
Check('Kredit: Betrag zu gross', select(2, BL.LoanTerms('small', P, P.small.max + 1, 2)) == 'amount_out_of_range')
Check('Kredit: Laufzeit', select(2, BL.LoanTerms('small', P, 20000, P.small.maxWeeks + 1)) == 'weeks_out_of_range')
Check('Kredit: Bruchteil-Betrag', select(2, BL.LoanTerms('small', P, 20000.5, 2)) == 'amount_out_of_range')
Check('Rate: normal', BL.InstallmentDue(5300, 21200, 0) == 5300)
Check('Rate: letzter Rest', BL.InstallmentDue(5300, 21200, 20000) == 1200)
Check('Rate: getilgt', BL.InstallmentDue(5300, 21200, 21200) == 0)
Check('Verzug: Gebuehr', BL.LateFee(5300, 500) == 265)
Check('Verzug: mindestens 1 Cent', BL.LateFee(1, 500) == 1)
Check('Schalter: Kleinkredit ohne Berater', BL.NpcApproval(P.small, 60, false) == true)
Check('Schalter: Berater da -> Berater', select(2, BL.NpcApproval(P.small, 60, true)) == 'banker_available')
Check('Schalter: Bonitaet zu niedrig', select(2, BL.NpcApproval(P.small, P.small.minScore - 1, false)) == 'score_too_low')
Check('Schalter: grosser Kredit nie automatisch', select(2, BL.NpcApproval(P.large, 100, false)) == 'needs_banker')
Check('Bonitaet: Obergrenze', BL.ApplyScore(95, 10) == 100)
Check('Bonitaet: Untergrenze', BL.ApplyScore(10, -40) == 0)

-- Zinsen & Schliessfach
Check('Zinsen: gedeckelt', BL.Interest(5000000, 10, 1000000) == 1000)
Check('Zinsen: negativ = 0', BL.Interest(-100, 10, 1000000) == 0)
local now = 1700000000
local wk = 7 * 86400
Check('Fach: erste Miete', BL.BoxPrepay(0, now, 2, 8) == now + 2 * wk)
Check('Fach: Verlaengerung ab Ablauf', BL.BoxPrepay(now + wk, now, 1, 8) == now + 2 * wk)
Check('Fach: Vorauszahlungs-Grenze', select(2, BL.BoxPrepay(now + 7 * wk, now, 2, 8)) == 'prepay_limit')
Check('Fach: ungueltige Wochen', select(2, BL.BoxPrepay(0, now, 0, 8)) == 'invalid_weeks')
Check('Fach: aktiv', BL.BoxState(now + 1, now, 3) == 'active')
Check('Fach: Nachfrist', BL.BoxState(now - 86400, now, 3) == 'grace')
Check('Fach: gesperrt', BL.BoxState(now - 4 * 86400, now, 3) == 'locked')

-- Konfiguration
local banksOk = true
for _, b in pairs(Config.Banks) do
    if not (b.label and b.city and b.desk and b.boxes and b.vault) then banksOk = false end
end
Check('Konfig: Filialen vollstaendig', banksOk)
local prodOk = true
for _, p in pairs(P) do
    if not (p.min > 0 and p.max >= p.min and p.minWeeks >= 1 and p.maxWeeks >= p.minWeeks and p.rateBp >= 0 and p.minScore) then prodOk = false end
end
Check('Konfig: Kreditprodukte schluessig', prodOk)
Check('Konfig: Kleinkredit passt in die Reserve', P.small.max <= Config.Reserve.StartBalance)
Check('Konfig: Tageslimit mit Kassierer >= ohne', Config.Cash.DailyWithdrawTeller >= Config.Cash.DailyWithdraw)
Check('Konfig: Gebuehr min <= max', Config.Transfer.FeeMin <= Config.Transfer.FeeMax)
Check('Konfig: Verzug -> Ausfall ab 1', Config.Loans.DefaultAfterMissed >= 1)

dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local capsOk = true
for _, c in ipairs({ 'bank.teller', 'bank.loan_approve', 'bank.vault_open', 'bank.manage', 'economy.freeze_account' }) do
    if not Capabilities[c] then capsOk = false end
end
Check('Konfig: Bank-Capabilities im Katalog', capsOk)

local fh = io.open('resources/[ox]/ox_inventory/data/items.lua', 'r')
local items = fh and fh:read('a') or ''
if fh then fh:close() end
Check('Konfig: Scheck-Item existiert', items:find("%['" .. Config.Cheques.Item .. "'%]") ~= nil)
Check('Konfig: Vertrags-Item existiert', items:find("%['" .. Config.Loans.ContractItem .. "'%]") ~= nil)
