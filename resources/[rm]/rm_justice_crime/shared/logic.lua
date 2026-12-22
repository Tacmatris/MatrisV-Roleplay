--[[
    rm_justice_crime :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil5.lua.
]]
JusticeLogic = {}
local L = JusticeLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

--- Anklagepunkte pruefen: Liste bekannter Codes, keine Doppelten, 1..max
function L.CleanCharges(list, penal, max)
    if type(list) ~= 'table' then return nil, 'invalid_charges' end
    local out, seen = {}, {}
    for _, code in ipairs(list) do
        if type(code) ~= 'string' or not penal[code] then return nil, 'invalid_charges' end
        if not seen[code] then
            seen[code] = true
            out[#out + 1] = code
        end
    end
    if #out == 0 or #out > max then return nil, 'invalid_charges' end
    return out
end

--- Urteil pruefen. charges: Codes der Anklage; items: { [code] = { guilty, fine, jail } }
--- Rueckgabe: { lines, fine, jail, guilty } | nil, grund
function L.Verdict(charges, items, penal, maxJail)
    if type(items) ~= 'table' then return nil, 'invalid_verdict' end
    local lines, fine, jail, guiltyN = {}, 0, 0, 0
    for _, code in ipairs(charges) do
        local p = penal[code]
        local it = items[code]
        if type(it) ~= 'table' or type(it.guilty) ~= 'boolean' then return nil, 'invalid_verdict' end
        local f, j = 0, 0
        if it.guilty then
            f, j = L.Int(it.fine), L.Int(it.jail)
            if f < p.fine[1] or f > p.fine[2] or j < p.jail[1] or j > p.jail[2] then return nil, 'out_of_range' end
            guiltyN = guiltyN + 1
        end
        fine, jail = fine + f, jail + j
        lines[#lines + 1] = { code = code, label = p.label, guilty = it.guilty, fine = f, jail = j }
    end
    for code in pairs(items) do
        local known = false
        for _, c in ipairs(charges) do if c == code then known = true break end end
        if not known then return nil, 'invalid_verdict' end
    end
    if jail > maxJail then return nil, 'jail_too_long' end
    return { lines = lines, fine = fine, jail = jail, guilty = guiltyN }
end

--- Termin pruefen (Minuten ab jetzt)
function L.HearingOk(minutes, cfg)
    minutes = L.Int(minutes)
    return minutes >= cfg.MinHearingMinutes and minutes <= cfg.MaxHearingDays * 1440
end

--- Darf die Verhandlung beginnen? Rueckgabe: ok, absentia | false, grund
function L.CanHear(now, hearingAt, present, cfg)
    if hearingAt <= 0 then return false, 'not_scheduled' end
    if present then
        if now >= hearingAt - cfg.EarlyStartMinutes * 60 then return true, false end
        return false, 'too_early'
    end
    if now >= hearingAt + cfg.AbsentiaGraceMinutes * 60 then return true, true end
    return false, 'defendant_absent'
end

--- Rollen-Konflikte im Verfahren (gleicher Charakter oder gleiche Lizenz = gleicher Mensch)
function L.RoleConflict(actor, case, role)
    -- actor = { cid, license }; case = { defendant_cid, defendant_license, prosecutor_cid, defender_cid, judge_cid }
    if actor.cid == case.defendant_cid then return 'self_case' end
    if actor.license and case.defendant_license and actor.license ~= '' and actor.license == case.defendant_license then return 'self_case' end
    if role == 'judge' and (actor.cid == case.prosecutor_cid or actor.cid == case.defender_cid) then return 'role_conflict' end
    if role == 'defender' and (actor.cid == case.prosecutor_cid or actor.cid == case.judge_cid) then return 'role_conflict' end
    if role == 'prosecutor' and (actor.cid == case.defender_cid or actor.cid == case.judge_cid) then return 'role_conflict' end
    return nil
end

--- Aktenzeichen
function L.CaseRef(id, year) return ('AZ %d/%04d'):format(year, L.Int(id)) end

--- Ladenbeute: Zufall in der Spanne, gedeckelt durch Tagesreste (Bande, Charakter)
function L.StoreLoot(rand, range, gangLeft, charLeft)
    local lo, hi = L.Int(range[1]), L.Int(range[2])
    if hi < lo then lo, hi = hi, lo end
    local v = lo + math.floor((hi - lo) * math.max(0, math.min(1, rand)) + 0.5)
    return math.max(0, math.min(v, L.Int(gangLeft), L.Int(charLeft)))
end

--- Bank-Beutezug (Cent): Prozent der Reserve, gedeckelt, auf ganze Dollar abgerundet
function L.BankLoot(reserve, percent, cap)
    local v = math.floor(L.Int(reserve) * percent / 100)
    v = math.min(v, cap)
    return math.max(0, v - (v % 100))
end

--- Cooldown abgelaufen?
function L.CooldownOver(lastAt, now, seconds) return L.Int(lastAt) + seconds <= now end
