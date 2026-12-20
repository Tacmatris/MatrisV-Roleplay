--[[
    rm_doctor :: shared/logic.lua
    Reine Entscheidungslogik ohne Natives (getestet in tests/test_doctor.lua).
]]

DoctorLogic = {}

--- Schwere aus Schaden und Schwellen { s1, s2, s3 } -> 0..3
function DoctorLogic.SeverityFor(delta, steps)
    delta = tonumber(delta) or 0
    local s = 0
    for i = 1, #steps do
        if delta >= steps[i] then s = i end
    end
    return s
end

--- Hinweis des Clients -> Liste { kind, severity }. Unbekannte Hinweise zaehlen als 'other'.
function DoctorLogic.InjuriesFromHint(hint, delta, cfg)
    if (tonumber(delta) or 0) < cfg.MinDelta then return {} end
    local rules = cfg.Hints[hint] or cfg.Hints.other
    local out = {}
    for _, r in ipairs(rules) do
        local s = DoctorLogic.SeverityFor(delta, r.steps)
        if s > 0 then out[#out + 1] = { kind = r.kind, severity = math.min(s, cfg.MaxSeverity) } end
    end
    return out
end

--- Neue Verletzung einordnen: gleiche Art + Koerperteil -> Schwere erhoehen (max), sonst neu (wenn Platz).
--- active: Liste { id, kind, bone, severity }. Rueckgabe: { action = 'merge'|'insert'|'skip', id, severity }
function DoctorLogic.MergeInjury(active, new, maxActive, maxSeverity)
    for _, a in ipairs(active) do
        if a.kind == new.kind and a.bone == new.bone then
            local sev = math.min(maxSeverity, math.max(a.severity, new.severity) + (new.severity >= a.severity and 1 or 0))
            if sev == a.severity then return { action = 'skip', id = a.id, severity = sev } end
            return { action = 'merge', id = a.id, severity = sev }
        end
    end
    if #active >= maxActive then return { action = 'skip' } end
    return { action = 'insert', severity = math.min(new.severity, maxSeverity) }
end

--- Behandlungsplan fuer Art + Schwere. Rueckgabe: plan | nil, Grund
function DoctorLogic.Plan(kind, severity, treatments)
    local list = treatments[kind]
    if not list then return nil, 'unknown_injury' end
    for _, p in ipairs(list) do
        if severity <= p.maxSeverity then return p end
    end
    return nil, 'untreatable'
end

--- Fehlende Gegenstaende fuer einen Plan. have(item, count) -> bool. Rueckgabe: Liste fehlender Itemnamen
function DoctorLogic.Missing(plan, have)
    local missing = {}
    for _, t in ipairs(plan.tools or {}) do
        if not have(t, 1) then missing[#missing + 1] = t end
    end
    for _, it in ipairs(plan.items or {}) do
        if not have(it[1], it[2]) then missing[#missing + 1] = it[1] end
    end
    return missing
end

--- Rezept pruefen. Rueckgabe: menge | nil, Grund
function DoctorLogic.PrescriptionQty(item, qty, allowed)
    local max = type(item) == 'string' and allowed[item]
    if not max then return nil, 'not_prescribable' end
    local q = math.tointeger(tonumber(qty))
    if not q or q < 1 then return nil, 'invalid_qty' end
    if q > max then return nil, 'qty_exceeds_limit' end
    return q
end

--- Gebuehr des NPC-Arztes nach Summe der Schweregrade
function DoctorLogic.NpcFee(injuries, cfg)
    local sum = 0
    for _, i in ipairs(injuries) do sum = sum + (math.tointeger(i.severity) or 1) end
    return math.min(cfg.MaxFee, cfg.BaseFee + sum * cfg.PerSeverity)
end

--- Todesursache aus dem Waffennamen
function DoctorLogic.ClassifyCause(weaponName, rules)
    if type(weaponName) ~= 'string' or weaponName == '' then return 'unknown' end
    local w = weaponName:upper()
    for _, r in ipairs(rules) do
        if w:find(r.pattern) then return r.cause end
    end
    return 'unknown'
end

--- Restzeit (online)
function DoctorLogic.Remaining(remaining, elapsed)
    return math.max(0, (math.tointeger(remaining) or 0) - math.max(0, math.tointeger(elapsed) or 0))
end

--- Selbstversorgung: welche aktive Verletzung heilt dieses Mittel? Rueckgabe: id | nil
function DoctorLogic.SelfCareTarget(item, active, selfCare)
    local rule = selfCare[item]
    if not rule then return nil end
    local best
    for _, a in ipairs(active) do
        local maxSev = rule[a.kind]
        if maxSev and a.severity <= maxSev and (not best or a.severity > best.severity) then best = a end
    end
    return best and best.id or nil
end
