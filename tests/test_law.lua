-- Tests: rm_law/shared/logic.lua (Rechtsgrundlage Durchsuchung, Bussgeld-Split, Kopfgeld, Aufgebot, Haftzeit)
SetTestResource('rm_law')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_law/config.lua')
dofile('resources/[rm]/rm_law/shared/logic.lua')
local LL = LawLogic

-- Bussgeld-Split: Summe exakt, keine Cent-Verluste
local t, j = LL.SplitFine(1001, { Treasury = 80, Job = 20 })
Check('Split: Summe exakt', t + j == 1001, t .. '+' .. j)
Check('Split: Job 20 % abgerundet', j == 200)
Check('Split: 0 -> 0', select(1, LL.SplitFine(0, Config.Fines.Split)) == 0)
Check('Split: negativ -> 0', select(1, LL.SplitFine(-500, Config.Fines.Split)) == 0)
local t2, j2 = LL.SplitFine(999, { Job = 150 })
Check('Split: Prozent geklemmt', t2 == 0 and j2 == 999)

-- Rechtsgrundlage Durchsuchung (Job-Bypass / Consent)
local function basis(s) return LL.SearchBasis(s) end
Check('Suche: ohne Recht', select(2, basis({ level = 1, maxLevel = 0 })) == 'no_capability')
Check('Suche: Stufe zu hoch', select(2, basis({ level = 2, maxLevel = 1, warrant = true })) == 'level_exceeds_limit')
Check('Suche: ungueltige Stufe', select(2, basis({ level = 3, maxLevel = 4 })) == 'invalid_level')
Check('Suche: Beschluss', basis({ level = 2, maxLevel = 2, warrant = true }) == 'warrant')
Check('Suche: gefesselt', basis({ level = 2, maxLevel = 2, cuffed = true }) == 'restrained')
Check('Suche: tot', basis({ level = 1, maxLevel = 1, dead = true }) == 'restrained')
Check('Suche: sonst Zustimmung fragen', select(2, basis({ level = 1, maxLevel = 3 })) == 'ask_consent')
Check('Suche: Zustimmung erteilt', basis({ level = 2, maxLevel = 3, consent = true }) == 'consent')
Check('Suche: Zustimmung verweigert', select(2, basis({ level = 2, maxLevel = 3, consent = false })) == 'consent_denied')
Check('Suche: ohne Beschluss ohne Recht', select(2, basis({ level = 2, maxLevel = 3, warrantless = true })) == 'no_capability')
Check('Suche: ohne Beschluss mit Recht', basis({ level = 2, maxLevel = 4, warrantless = true }) == 'warrantless')
Check('Suche: Beschluss schlaegt warrantless (keine unnoetige Freigabe)', basis({ level = 2, maxLevel = 4, warrantless = true, warrant = true }) == 'warrant')
Check('Suche: Stufe 4 erlaubt Stufe 2', basis({ level = 2, maxLevel = 4, consent = true }) == 'consent')

-- Ausruestungs-Namen (Eskalationsstufen -> ox_inventory)
Check('Ausruestung: Alias lasso', LL.EquipmentItem('lasso', Config.Equipment.Aliases) == 'WEAPON_LASSO')
Check('Ausruestung: Waffe gross', LL.EquipmentItem('weapon_repeater_carbine', {}) == 'WEAPON_REPEATER_CARBINE')
Check('Ausruestung: Item klein', LL.EquipmentItem('Kit_Handcuffs', {}) == 'kit_handcuffs')
Check('Ausruestung: leer', LL.EquipmentItem('', {}) == nil and LL.EquipmentItem(nil, {}) == nil)

-- Haftzeit
Check('Haft: Restzeit', LL.JailRemaining(600, 45) == 555)
Check('Haft: nie negativ', LL.JailRemaining(10, 60) == 0)
Check('Haft: Rueckwaerts-Zeit ignoriert', LL.JailRemaining(100, -50) == 100)
Check('Haft: Minuten gueltig', LL.JailMinutes('30', 240) == 30)
Check('Haft: Minuten 0', LL.JailMinutes(0, 240) == nil)
Check('Haft: Minuten zu viel', LL.JailMinutes(241, 240) == nil)
Check('Haft: Minuten Komma', LL.JailMinutes(1.5, 240) == nil)

-- Kopfgeld
Check('Kopfgeld: lebend voll', LL.BountyPayout(5000, true, Config.Bounty) == 5000)
Check('Kopfgeld: tot verboten', select(2, LL.BountyPayout(5000, false, { AllowDead = false, DeadFactor = 50 })) == 'alive_required')
Check('Kopfgeld: tot 50 %', LL.BountyPayout(5001, false, { AllowDead = true, DeadFactor = 50 }) == 2500)
Check('Kopfgeld: ungueltig', LL.BountyPayout(0, true, Config.Bounty) == nil)

-- Aufgebot
local P = { expires = 1000, leaderOnDuty = true, distance = 10 }
Check('Aufgebot: Fesseln erlaubt', LL.PosseMayAct(P, 'cuff', 500, Config.Posse) == true)
Check('Aufgebot: Durchsuchen verboten', select(2, LL.PosseMayAct(P, 'search', 500, Config.Posse)) == 'no_capability')
Check('Aufgebot: abgelaufen', select(2, LL.PosseMayAct(P, 'cuff', 1000, Config.Posse)) == 'posse_expired')
Check('Aufgebot: Anfuehrer ausser Dienst', select(2, LL.PosseMayAct({ expires = 1000, leaderOnDuty = false, distance = 1 }, 'cuff', 1, Config.Posse)) == 'posse_leader_off_duty')
Check('Aufgebot: Anfuehrer zu weit', select(2, LL.PosseMayAct({ expires = 1000, leaderOnDuty = true, distance = 500 }, 'cuff', 1, Config.Posse)) == 'posse_leader_too_far')
Check('Aufgebot: Anfuehrer offline', select(2, LL.PosseMayAct({ expires = 1000, leaderOnDuty = true }, 'cuff', 1, Config.Posse)) == 'posse_leader_too_far')
Check('Aufgebot: keins', select(2, LL.PosseMayAct(nil, 'cuff', 1, Config.Posse)) == 'no_capability')

-- Bussgeld-Faelligkeit
Check('Faellig: ueberfaellig', LL.IsOverdue(100, 101) == true)
Check('Faellig: noch nicht', LL.IsOverdue(100, 100) == false)

-- Konfiguration
local stationsOk = true
for id, st in pairs(Config.Stations) do
    if not (st.desk and st.armory and st.evidence and st.release and st.handover and #st.cells >= 1 and st.label) then stationsOk = false end
end
Check('Konfig: Dienststellen vollstaendig', stationsOk)
Check('Konfig: Split = 100 %', Config.Fines.Split.Treasury + Config.Fines.Split.Job == 100)
Check('Konfig: Dokumentliste <= 32 (ox Search)', #Config.DocumentItems <= 32)
Check('Konfig: Freigabe kuerzer als Token', Config.ApprovalSeconds < 90)
local paidSubset = true
for _, c in ipairs(Config.Bounty.PaidCaps) do if not RM.Contains(Config.Bounty.HunterCaps, c) then paidSubset = false end end
Check('Konfig: PaidCaps Teilmenge HunterCaps', paidSubset)
