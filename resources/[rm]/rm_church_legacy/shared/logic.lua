--[[
    rm_church_legacy :: shared/logic.lua
    Reine Logik (ohne Natives/Datenbank): Erben und Anteile, Aufteilung, Zeugen, Fristen, Ehe, Blumen. Getestet in tests/test_teil9.lua.
]]

LegacyLogic = {}
local L = LegacyLogic

function L.Int(v)
    local n = math.tointeger(tonumber(v) or 0)
    if not n then n = math.floor(tonumber(v) or 0) end
    return n
end

function L.Clean(v, max)
    if type(v) ~= 'string' or not utf8.len(v) then return nil end
    local s = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

function L.CleanText(v, max)
    if type(v) ~= 'string' or not utf8.len(v) then return nil end
    local s = v:gsub('\r', ''):gsub('[\0-\9\11-\31<>]', ' '):gsub('\n\n\n+', '\n\n'):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

--- Erbenliste pruefen. list = { { cid, name, share } }. Rueckgabe: Liste | nil, Grund
function L.ValidHeirs(list, testatorCid, maxHeirs)
    if type(list) ~= 'table' or #list == 0 then return nil, 'no_heirs' end
    if #list > maxHeirs then return nil, 'too_many_heirs' end
    local out, seen, total = {}, {}, 0
    for _, h in ipairs(list) do
        if type(h) ~= 'table' or type(h.cid) ~= 'string' or h.cid == '' then return nil, 'invalid_heir' end
        if h.cid == testatorCid then return nil, 'self_heir' end
        if seen[h.cid] then return nil, 'duplicate_heir' end
        local share = math.tointeger(tonumber(h.share))
        if not share or share < 1 or share > 100 then return nil, 'invalid_share' end
        seen[h.cid] = true
        total = total + share
        out[#out + 1] = { cid = h.cid, name = L.Clean(h.name, 64) or 'Erbe', share = share }
    end
    if total ~= 100 then return nil, 'shares_not_100' end
    return out
end

--- Betrag nach Anteilen aufteilen (relativ zur Summe der Anteile, falls Erben weggefallen sind);
--- Rest (Rundung) an den Erben mit dem groessten Anteil. Summe == amount.
function L.Split(amount, heirs)
    amount = L.Int(amount)
    local parts, sum, best, totalShare = {}, 0, 1, 0
    for _, h in ipairs(heirs) do totalShare = totalShare + math.max(0, L.Int(h.share)) end
    if totalShare <= 0 then totalShare = 1 end
    for i, h in ipairs(heirs) do
        local p = amount * math.max(0, L.Int(h.share)) // totalShare
        parts[i] = p
        sum = sum + p
        if L.Int(h.share) > L.Int(heirs[best].share) then best = i end
    end
    if #heirs > 0 then parts[best] = parts[best] + (amount - sum) end
    return parts
end

--- Zeugen pruefen. witnesses = { { cid, clergy = bool } }. Rueckgabe: true | false, Grund
function L.WitnessesOk(testatorCid, heirs, witnesses, need)
    if type(witnesses) ~= 'table' or #witnesses ~= need then return false, 'need_witnesses' end
    local heirSet = {}
    for _, h in ipairs(heirs or {}) do heirSet[h.cid] = true end
    local seen, clergy = {}, false
    for _, w in ipairs(witnesses) do
        if type(w.cid) ~= 'string' or w.cid == '' then return false, 'invalid_witness' end
        if w.cid == testatorCid then return false, 'self_witness' end
        if heirSet[w.cid] then return false, 'heir_as_witness' end
        if seen[w.cid] then return false, 'duplicate_witness' end
        seen[w.cid] = true
        if w.clergy then clergy = true end
    end
    if not clergy then return false, 'need_clergy' end
    return true
end

--- Fristen des Nachlasses. Rueckgabe: { manualAt, autoAt, intestate }
function L.EstateTimes(declaredAt, hasHeirs, cfg)
    declaredAt = L.Int(declaredAt)
    if hasHeirs then
        return { manualAt = declaredAt + cfg.WaitHours * 3600, autoAt = declaredAt + cfg.AutoExecuteHours * 3600, intestate = false }
    end
    local t = declaredAt + cfg.IntestateDays * 86400
    return { manualAt = t, autoAt = t, intestate = true }
end

--- Ehe moeglich? a/b = { cid, married, deceased, license }. Rueckgabe: true | false, Grund
function L.CanMarry(a, b)
    if not a or not b or not a.cid or not b.cid then return false, 'invalid_partner' end
    if a.cid == b.cid then return false, 'same_person' end
    if a.license and b.license and a.license == b.license then return false, 'same_player' end
    if a.deceased or b.deceased then return false, 'deceased' end
    if a.married or b.married then return false, 'already_married' end
    return true
end

function L.DivorceFee(unilateral, cfg)
    return unilateral and cfg.DivorceFee * 2 or cfg.DivorceFee
end

--- Blumen niederlegen: hoechstens einmal je Abklingzeit und Grab
function L.FlowerOk(lastAt, now, hours)
    return L.Int(lastAt) == 0 or now - L.Int(lastAt) >= hours * 3600
end

--- Beguenstigte bestimmen. testament = { heirs, box_heir, house_heir } | nil; spouse = { cid, name } | nil;
--- isDead(cid) -> bool. Rueckgabe: { heirs = {...}, box = cid|nil, houses = { cid, ... } (Reihenfolge), intestate = bool }
function L.Beneficiaries(testament, spouse, isDead)
    local out = { heirs = {}, houses = {}, intestate = false }
    if testament and type(testament.heirs) == 'table' then
        for _, h in ipairs(testament.heirs) do
            if not isDead(h.cid) then out.heirs[#out.heirs + 1] = { cid = h.cid, name = h.name, share = L.Int(h.share) } end
        end
    end
    if #out.heirs == 0 and spouse and spouse.cid and not isDead(spouse.cid) then
        out.heirs = { { cid = spouse.cid, name = spouse.name, share = 100 } }
    end
    if #out.heirs == 0 then out.intestate = true return out end
    local alive = {}
    for _, h in ipairs(out.heirs) do alive[h.cid] = true end
    local function pick(preferred)
        if preferred and alive[preferred] then return preferred end
        local best
        for _, h in ipairs(out.heirs) do if not best or h.share > best.share then best = h end end
        return best.cid
    end
    out.box = pick(testament and testament.box_heir)
    local first = pick(testament and testament.house_heir)
    out.houses[1] = first
    local rest = {}
    for _, h in ipairs(out.heirs) do if h.cid ~= first then rest[#rest + 1] = h end end
    table.sort(rest, function(a, b) return a.share > b.share end)
    for _, h in ipairs(rest) do out.houses[#out.houses + 1] = h.cid end
    return out
end
