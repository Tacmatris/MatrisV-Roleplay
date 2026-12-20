-- Tests: rm_doctor/shared/logic.lua (Verletzungen, Behandlungsplan, Rezepte, Gebuehr, Todesursache) + Konfiguration
SetTestResource('rm_doctor')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_doctor/config.lua')
dofile('resources/[rm]/rm_doctor/shared/logic.lua')
local DL = DoctorLogic
local I = Config.Injury

-- Schwere aus Schaden
Check('Schwere: unter Schwelle', DL.SeverityFor(10, { 20, 45, 80 }) == 0)
Check('Schwere: Stufe 2', DL.SeverityFor(50, { 20, 45, 80 }) == 2)
Check('Schwere: Stufe 3', DL.SeverityFor(500, { 20, 45, 80 }) == 3)
Check('Schwere: Unsinn', DL.SeverityFor('abc', { 20 }) == 0)

-- Hinweise -> Verletzungen
Check('Hinweis: unter MinDelta nichts', #DL.InjuriesFromHint('gun', I.MinDelta - 1, I) == 0)
local g = DL.InjuriesFromHint('gun', 50, I)
Check('Hinweis: Schuss -> Schusswunde + Blutung', #g == 2 and g[1].kind == 'gunshot' and g[1].severity == 2 and g[2].kind == 'bleeding' and g[2].severity == 1)
local u = DL.InjuriesFromHint('teleport', 45, I)
Check('Hinweis: unbekannt -> other', #u == 1 and u[1].kind == 'bleeding')
local f = DL.InjuriesFromHint('fall', 1000, I)
Check('Hinweis: Schwere begrenzt', f[1].kind == 'fracture' and f[1].severity == I.MaxSeverity)

-- Zusammenfassen (keine Verletzungsflut, Obergrenze)
local active = { { id = 1, kind = 'bleeding', bone = 'arm', severity = 1 } }
local m1 = DL.MergeInjury(active, { kind = 'bleeding', bone = 'arm', severity = 1 }, 8, 3)
Check('Merge: gleich -> verschlimmern', m1.action == 'merge' and m1.id == 1 and m1.severity == 2)
local m2 = DL.MergeInjury({ { id = 1, kind = 'bleeding', bone = 'arm', severity = 3 } }, { kind = 'bleeding', bone = 'arm', severity = 3 }, 8, 3)
Check('Merge: Maximum -> ueberspringen', m2.action == 'skip')
local m3 = DL.MergeInjury({ { id = 1, kind = 'bleeding', bone = 'arm', severity = 2 } }, { kind = 'bleeding', bone = 'arm', severity = 1 }, 8, 3)
Check('Merge: leichter Treffer auf schwere Wunde -> nichts', m3.action == 'skip')
Check('Merge: anderes Koerperteil -> neu', DL.MergeInjury(active, { kind = 'bleeding', bone = 'leg', severity = 1 }, 8, 3).action == 'insert')
local full = {}
for i = 1, 8 do full[i] = { id = i, kind = 'burn', bone = 'b' .. i, severity = 1 } end
Check('Merge: Obergrenze', DL.MergeInjury(full, { kind = 'gunshot', bone = 'head', severity = 1 }, 8, 3).action == 'skip')

-- Behandlungsplan (Server bestimmt Capability, Material, Praxis)
local T = Config.Treatments
Check('Plan: Blutung leicht -> Behandeln', DL.Plan('bleeding', 1, T).cap == 'medical.treat')
Check('Plan: Blutung schwer -> Operation in Praxis', DL.Plan('bleeding', 3, T).cap == 'medical.surgery' and DL.Plan('bleeding', 3, T).clinic == true)
Check('Plan: Streifschuss im Feld', DL.Plan('gunshot', 1, T).cap == 'medical.treat')
Check('Plan: Schusswunde -> Operation', DL.Plan('gunshot', 2, T).cap == 'medical.surgery')
Check('Plan: unbekannt', select(2, DL.Plan('lycanthropy', 1, T)) == 'unknown_injury')
Check('Plan: zu schwer', select(2, DL.Plan('bleeding', 9, T)) == 'untreatable')

local plan = DL.Plan('gunshot', 3, T)
local inv = { kit_medical_bag = 1, kit_scalpel = 1, consumable_bandage = 1 }
local miss = DL.Missing(plan, function(item, n) return (inv[item] or 0) >= n end)
Check('Material: fehlendes Nahtset erkannt', #miss == 1 and miss[1] == 'kit_sewing')
inv.kit_sewing = 1
Check('Material: vollstaendig', #DL.Missing(plan, function(item, n) return (inv[item] or 0) >= n end) == 0)

-- Rezepte (Forged-/Overdose-Schutz: nur erlaubte Mittel, Hoechstmenge)
local RX = Config.Prescription.Items
Check('Rezept: erlaubt', DL.PrescriptionQty('tonic_laudanum', 2, RX) == 2)
Check('Rezept: Zahl als Text', DL.PrescriptionQty('tonic_morphine', '1', RX) == 1)
Check('Rezept: nicht rezeptpflichtig', select(2, DL.PrescriptionQty('consumable_bandage', 1, RX)) == 'not_prescribable')
Check('Rezept: Menge 0', select(2, DL.PrescriptionQty('tonic_laudanum', 0, RX)) == 'invalid_qty')
Check('Rezept: Komma', select(2, DL.PrescriptionQty('tonic_laudanum', 1.5, RX)) == 'invalid_qty')
Check('Rezept: zu viel', select(2, DL.PrescriptionQty('tonic_morphine', 99, RX)) == 'qty_exceeds_limit')
Check('Rezept: kein String', select(2, DL.PrescriptionQty({}, 1, RX)) == 'not_prescribable')

-- Gebuehr NPC-Arzt
local N = { BaseFee = 500, PerSeverity = 300, MaxFee = 2000 }
Check('Gebuehr: Grundbetrag', DL.NpcFee({}, N) == 500)
Check('Gebuehr: je Schwere', DL.NpcFee({ { severity = 2 }, { severity = 1 } }, N) == 1400)
Check('Gebuehr: gedeckelt', DL.NpcFee({ { severity = 3 }, { severity = 3 }, { severity = 3 } }, N) == 2000)

-- Todesursache
local R = Config.CauseRules
Check('Ursache: Revolver', DL.ClassifyCause('WEAPON_REVOLVER_CATTLEMAN', R) == 'gunshot')
Check('Ursache: Bogen klein', DL.ClassifyCause('weapon_bow', R) == 'arrow')
Check('Ursache: Sturz', DL.ClassifyCause('WEAPON_FALL', R) == 'fall')
Check('Ursache: Baer', DL.ClassifyCause('WEAPON_BEAR', R) == 'animal')
Check('Ursache: unbekannt', DL.ClassifyCause(nil, R) == 'unknown' and DL.ClassifyCause('', R) == 'unknown')

-- Restzeit / Selbstversorgung
Check('Quarantaene: Restzeit', DL.Remaining(300, 45) == 255 and DL.Remaining(10, 60) == 0 and DL.Remaining(100, -5) == 100)
local act = { { id = 1, kind = 'bleeding', severity = 2 }, { id = 2, kind = 'bleeding', severity = 1 }, { id = 3, kind = 'burn', severity = 1 } }
Check('Selbst: Verband nur leichte Blutung', DL.SelfCareTarget('consumable_bandage', act, Config.SelfCare) == 2)
Check('Selbst: Salbe -> Verbrennung', DL.SelfCareTarget('consumable_ointment', act, Config.SelfCare) == 3)
Check('Selbst: schwere Blutung nicht selbst', DL.SelfCareTarget('consumable_bandage', { { id = 9, kind = 'bleeding', severity = 3 } }, Config.SelfCare) == nil)
Check('Selbst: fremdes Item', DL.SelfCareTarget('tonic_laudanum', act, Config.SelfCare) == nil)

-- Konfiguration
local function oxItems()
    local fh = io.open('resources/[ox]/ox_inventory/data/items.lua', 'r')
    if not fh then return nil end
    local s = fh:read('a')
    fh:close()
    return s
end
local items = oxItems()
local function hasOx(name) return items == nil or items:find("%['" .. name:gsub('%p', '%%%0') .. "'%]") ~= nil end

local allItems, allKinds = true, true
for kind, list in pairs(Config.Treatments) do
    if not I.Labels[kind] then allKinds = false end
    for _, p in ipairs(list) do
        for _, it in ipairs(p.items or {}) do if not hasOx(it[1]) then allItems = false print('  fehlt: ' .. it[1]) end end
        for _, t in ipairs(p.tools or {}) do if not hasOx(t) then allItems = false print('  fehlt: ' .. t) end end
    end
end
for item in pairs(Config.SelfCare) do if not hasOx(item) then allItems = false print('  fehlt: ' .. item) end end
for item in pairs(Config.Prescription.Items) do if not hasOx(item) then allItems = false end end
for _, it in ipairs({ Config.Revive.Item, Config.Revive.Tool, Config.Prescription.Item, Config.Bills.ReceiptItem }) do
    if not hasOx(it) then allItems = false print('  fehlt: ' .. it) end
end
Check('Konfig: alle Items existieren in ox_inventory', allItems)
Check('Konfig: jede Behandlung hat ein Label', allKinds)
local labelsTreatable = true
for kind in pairs(I.Labels) do if not Config.Treatments[kind] then labelsTreatable = false end end
Check('Konfig: jede Verletzung behandelbar', labelsTreatable)
local hintsOk = true
for _, rules in pairs(I.Hints) do for _, r in ipairs(rules) do if not I.Labels[r.kind] or #r.steps ~= I.MaxSeverity then hintsOk = false end end end
Check('Konfig: Hinweise gueltig', hintsOk)
local maxOk = true
for _, list in pairs(Config.Treatments) do if list[#list].maxSeverity < I.MaxSeverity then maxOk = false end end
Check('Konfig: hoechste Stufe stets behandelbar', maxOk)

-- Capabilities muessen im Katalog des Job-Creators stehen (kein Tippfehler = kein Bypass)
dofile('resources/[rm]/rm_job_creator/shared/capabilities.lua')
local capsOk = true
for _, list in pairs(Config.Treatments) do for _, p in ipairs(list) do if not Capabilities[p.cap] then capsOk = false end end end
for _, c in ipairs({ 'medical.revive', 'medical.prescribe', 'medical.inspect', 'medical.death_certificate', 'medical.autopsy', 'medical.quarantine' }) do
    if not Capabilities[c] then capsOk = false end
end
Check('Konfig: Capabilities im Katalog', capsOk)

-- Rezeptpflicht in rm_shops passt zu den Rezepten des Arztes
local fh = io.open('resources/[rm]/rm_shops/config.lua', 'r')
local shops = fh and fh:read('a') or ''
if fh then fh:close() end
local rxShop = true
for item in pairs(Config.Prescription.Items) do
    if not shops:find("item%('" .. item .. "'[^\n]*prescription = true") then rxShop = false end
end
Check('Konfig: Rezeptmittel sind im Laden rezeptpflichtig', rxShop)
Check('Konfig: Rezept-Typ passt zu rm_shops', shops:find("Type = '" .. Config.Prescription.Type .. "'") ~= nil)

local clinicsOk = true
for _, cl in pairs(Config.Clinics) do
    if not (cl.label and cl.job and cl.desk and cl.quarantine and cl.release and cl.beds and #cl.beds >= 1) then clinicsOk = false end
end
Check('Konfig: Praxen vollstaendig', clinicsOk)
Check('Konfig: Respawn-Abstand > Behandlungsabstand', Config.RespawnDistance > Config.ClinicRadius)
