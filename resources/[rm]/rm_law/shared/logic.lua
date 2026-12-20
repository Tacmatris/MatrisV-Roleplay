--[[
    rm_law :: shared/logic.lua
    Reine Entscheidungslogik ohne Natives (getestet in tests/test_law.lua).
]]

LawLogic = {}

--- Bussgeld aufteilen (Integer-Cent, Summe exakt). Rueckgabe: treasury, job
function LawLogic.SplitFine(amount, split)
    amount = math.tointeger(amount) or 0
    if amount <= 0 then return 0, 0 end
    local jobPct = math.max(0, math.min(100, math.tointeger(split.Job) or 0))
    local job = (amount * jobPct) // 100
    return amount - job, job
end

--- Rechtsgrundlage einer Personendurchsuchung.
--- s: { level (1 Abtasten | 2 Inventar), maxLevel (aus GetSearchLevel, 4 = darf ohne Beschluss),
---      warrant, cuffed, dead, warrantless (Beamter beruft sich auf Stufe 4), consent (nil = noch nicht gefragt) }
--- Rueckgabe: basis ('warrant'|'restrained'|'warrantless'|'consent') | nil, Grund
function LawLogic.SearchBasis(s)
    local level = math.tointeger(s.level) or 0
    local maxLevel = math.tointeger(s.maxLevel) or 0
    if level < 1 or level > 2 then return nil, 'invalid_level' end
    if maxLevel < 1 then return nil, 'no_capability' end
    if level > math.min(maxLevel, 3) then return nil, 'level_exceeds_limit' end
    if s.warrant then return 'warrant' end
    if s.cuffed or s.dead then return 'restrained' end
    if s.warrantless then
        if maxLevel < 4 then return nil, 'no_capability' end
        return 'warrantless'
    end
    if s.consent == true then return 'consent' end
    if s.consent == false then return nil, 'consent_denied' end
    return nil, 'ask_consent'
end

--- ox_inventory-Itemname fuer Ausruestung (Eskalationsstufen nutzen Kleinbuchstaben/Aliasse)
function LawLogic.EquipmentItem(name, aliases)
    if type(name) ~= 'string' or name == '' then return nil end
    local lower = name:lower()
    if aliases and aliases[lower] then return aliases[lower] end
    if lower:sub(1, 7) == 'weapon_' then return lower:upper() end
    return lower
end

--- Restliche Haftzeit nach `elapsed` Sekunden
function LawLogic.JailRemaining(remaining, elapsed)
    return math.max(0, (math.tointeger(remaining) or 0) - math.max(0, math.tointeger(elapsed) or 0))
end

--- Kopfgeld-Auszahlung. Rueckgabe: Betrag | nil, Grund
function LawLogic.BountyPayout(amount, alive, cfg)
    amount = math.tointeger(amount) or 0
    if amount <= 0 then return nil, 'invalid_amount' end
    if alive then return amount end
    if not cfg.AllowDead then return nil, 'alive_required' end
    return (amount * math.max(0, math.min(100, cfg.DeadFactor))) // 100
end

--- Darf ein Hilfssheriff (Aufgebot) diese Handlung ausfuehren?
--- p: { leader, expires, leaderOnDuty, distance }, action, cfg
function LawLogic.PosseMayAct(p, action, now, cfg)
    if not p then return false, 'no_capability' end
    if now >= p.expires then return false, 'posse_expired' end
    if not cfg.AllowedActions[action] then return false, 'no_capability' end
    if not p.leaderOnDuty then return false, 'posse_leader_off_duty' end
    if not p.distance or p.distance > cfg.Radius then return false, 'posse_leader_too_far' end
    return true
end

--- Faelligkeit eines Bussgelds
function LawLogic.IsOverdue(dueAt, now)
    return (math.tointeger(dueAt) or 0) > 0 and now > dueAt
end

--- Haftdauer pruefen (1..max). Rueckgabe: Minuten | nil
function LawLogic.JailMinutes(minutes, max)
    local m = math.tointeger(tonumber(minutes))
    if not m or m < 1 or m > max then return nil end
    return m
end
