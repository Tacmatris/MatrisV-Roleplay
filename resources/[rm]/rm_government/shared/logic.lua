--[[
    rm_government :: shared/logic.lua
    Reine Rechenlogik (ohne Datenbank/Natives) - testbar mit Standard-Lua (tests/test_government.lua).
]]

GovLogic = {}
local L = GovLogic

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

--- Steuerbetrag (abgerundet) aus Betrag und Satz in bp
function L.TaxOf(amount, bp)
    amount = int(amount, 0) or 0
    bp = int(bp, 0) or 0
    return amount * bp // 10000
end

--- Welche Kasse traegt eine Steuer? scope 'state' -> 'state', sonst die Stadt
function L.TaxCity(kindCfg, city)
    if not kindCfg then return nil end
    if kindCfg.scope == 'state' then return 'state' end
    return city
end

--- Aenderung eines Steuersatzes pruefen. Rueckgabe: true, Prozentpunkte | false, Grund
function L.CheckRateChange(kindCfg, oldBp, newBp)
    newBp = int(newBp)
    if not kindCfg or not newBp then return false, 'invalid_rate' end
    if newBp < kindCfg.min or newBp > kindCfg.max then return false, 'rate_out_of_range' end
    oldBp = int(oldBp) or kindCfg.default
    if newBp == oldBp then return false, 'no_change' end
    local delta = math.abs(newBp - oldBp)
    if delta > kindCfg.maxStep then return false, 'step_too_large' end
    return true, delta / 100
end

--- Restliche Sperrzeit in Sekunden (0 = frei)
function L.CooldownLeft(lastAt, now, hours)
    lastAt = int(lastAt) or 0
    local left = lastAt + (hours or 0) * 3600 - now
    return left > 0 and left or 0
end

--- Preisdeckel pruefen. Rueckgabe: true, Prozent unter Referenz (0, wenn darueber) | false, Grund
function L.CheckCap(ref, cap, cfg)
    ref = int(ref, 1)
    cap = int(cap, 1)
    if not ref then return false, 'item_not_cappable' end
    if not cap then return false, 'invalid_price' end
    local minCap = ref * (100 - cfg.MaxBelowPercent) // 100
    local maxCap = ref * (100 + cfg.MaxAbovePercent) // 100
    if cap < math.max(1, minCap) then return false, 'cap_too_low' end
    if cap > maxCap then return false, 'cap_too_high' end
    if cap >= ref then return true, 0 end
    return true, (ref - cap) * 100 / ref
end

--- Saeumniszuschlag (mindestens 1 Cent)
function L.LateFee(rest, bp)
    rest = int(rest, 0) or 0
    if rest <= 0 then return 0 end
    return math.max(1, rest * bp // 10000)
end

--- Offener Rest einer Schuld
function L.DebtRest(amount, lateFees, paid)
    local r = (int(amount) or 0) + (int(lateFees) or 0) - (int(paid) or 0)
    return r > 0 and r or 0
end

--- Status eines Gewerbescheins
function L.LicenseState(status, validUntil, now)
    if status ~= 'active' then return status end
    if (int(validUntil) or 0) < now then return 'expired' end
    return 'active'
end

--- Gewerbename: Buchstaben, Ziffern, Leerzeichen, einfache Satzzeichen; 3..max Zeichen
function L.CleanName(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')
    if #s < 3 or #s > (max or 40) then return nil end
    if s:find("[^%w %-%.&'\195\164\182\188\132\150\156\159]") then return nil end -- UTF-8-Bytes von ae/oe/ue/Ae/Oe/Ue/ss
    return s
end

return GovLogic
