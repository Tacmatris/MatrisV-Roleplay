--[[
    rm_laundering :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil5.lua.
]]
LaunderLogic = {}
local L = LaunderLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

--- Firmenname pruefen: Buchstaben (auch Umlaute), Ziffern, Leerzeichen, & . , ' -
--- Rueckgabe: anzeige, schluessel | nil, grund
function L.CleanName(name, min, max)
    if type(name) ~= 'string' then return nil, 'invalid_name' end
    name = name:gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')
    local len = utf8.len(name)
    if not len or len < min or len > max then return nil, 'invalid_name' end
    for _, c in utf8.codes(name) do
        local ok = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 32 or c == 38 or c == 46 or c == 44 or c == 39 or c == 45
            or c == 196 or c == 214 or c == 220 or c == 228 or c == 246 or c == 252 or c == 223
        if not ok then return nil, 'invalid_name' end
    end
    if not name:find('%a') then return nil, 'invalid_name' end
    local key = name:lower():gsub('\195\164', 'ae'):gsub('\195\182', 'oe'):gsub('\195\188', 'ue'):gsub('\195\132', 'ae'):gsub('\195\150', 'oe')
        :gsub('\195\156', 'ue'):gsub('\195\159', 'ss'):gsub('[^%w]', '')
    if #key < 2 then return nil, 'invalid_name' end
    return name, key
end

--- Waschgang berechnen (alles in Cent). taxBp = Steuersatz in Basispunkten
--- Rueckgabe: { gross, fee, tax, payout }
function L.Split(dollars, feePercent, taxBp)
    local gross = L.Int(dollars) * 100
    local fee = math.floor(gross * feePercent / 100)
    local net = gross - fee
    local tax = math.floor(net * L.Int(taxBp) / 10000)
    return { gross = gross, fee = fee, tax = tax, payout = net - tax }
end

--- Hoechster waschbarer Betrag in Dollar (Grenzen: Recht, Firma/Tag, Person/Tag, Bestand)
function L.MaxDollars(capCents, companyLeft, charLeft, have)
    local lim = math.min(L.Int(capCents), L.Int(companyLeft), L.Int(charLeft))
    return math.max(0, math.min(math.floor(lim / 100), L.Int(have)))
end

--- Verdacht nach Zerfall
function L.Decay(heat, hours, perHour)
    return math.max(0, L.Int(heat) - math.floor(hours * perHour))
end

function L.AddHeat(heat, dollars, perDollar, max)
    return math.min(max, L.Int(heat) + math.ceil(L.Int(dollars) * perDollar))
end

--- Trefferwahrscheinlichkeit der Pruefung
function L.AuditChance(heat, cfg)
    return math.min(cfg.MaxChance, cfg.BaseChance + L.Int(heat) * cfg.HeatFactor)
end

--- Verdachtsstufe (fuer Anzeige, nie der genaue Wert)
function L.HeatLabel(heat)
    heat = L.Int(heat)
    if heat >= 600 then return 'hoch' end
    if heat >= 250 then return 'auffaellig' end
    if heat >= 80 then return 'gering' end
    return 'unauffaellig'
end

function L.Fine(washed7d, cfg)
    return math.min(cfg.FineMax, math.floor(L.Int(washed7d) * cfg.FinePercent / 100))
end
