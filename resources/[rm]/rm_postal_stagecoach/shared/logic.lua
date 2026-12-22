--[[
    rm_postal_stagecoach :: shared/logic.lua
    Reine Logik (testbar ohne Spiel): Postfachnummern, Portogebuehren, Telegramm-Woerter und -Preis, Laufzeiten, Texte saeubern.
    Getestet in tests/test_teil7.lua.
]]

PostLogic = {}
local L = PostLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

function L.Clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end

--- Postfachnummer 'VAL-104'
function L.BoxCode(code, n) return ('%s-%03d'):format(tostring(code), L.Int(n)) end

--- Eingabe einer Postfachnummer normalisieren ('val 104', 'VAL-104' -> 'VAL-104'). Rueckgabe: Code | nil
function L.ParseBox(s)
    if type(s) ~= 'string' then return nil end
    local a, n = s:upper():match('^%s*([A-Z][A-Z][A-Z])[%s%-]*(%d%d%d%d?)%s*$')
    if not a then return nil end
    return ('%s-%s'):format(a, n)
end

--- Text fuer Briefe: Steuerzeichen und spitze Klammern raus, Zeilenumbrueche (hoechstens 2 in Folge) bleiben
function L.CleanText(s, max)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('\r', ''):gsub('[<>]', ''):gsub('[%z\1-\9\11-\31\127]', '')
    s = s:gsub('\n\n\n+', '\n\n')
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    if max and #s > max then s = s:sub(1, max) end
    return s
end

--- Einzeiliger Text (Betreff, Telegramm)
function L.CleanLine(s, max)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('[%c<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if max and #s > max then s = s:sub(1, max) end
    return s
end

function L.Words(s)
    local n = 0
    for _ in tostring(s or ''):gmatch('%S+') do n = n + 1 end
    return n
end

function L.TelegramPrice(text, cfg)
    return math.max(L.Int(cfg.Minimum), L.Words(text) * L.Int(cfg.PerWord))
end

function L.ParcelFee(weightGrams, minutes, cfg)
    local kg = math.ceil(math.max(0, L.Int(weightGrams)) / 1000)
    return L.Int(cfg.BaseFee) + kg * L.Int(cfg.PerKg) + L.Int(minutes) * L.Int(cfg.PerMinute)
end

--- Laufzeit der Post: am selben Amt sofort, sonst Fahrminuten * Faktor (Echtzeit-Minuten)
function L.MailEta(now, minutes, factor)
    minutes = L.Int(minutes)
    if minutes <= 0 then return L.Int(now) end
    return L.Int(now) + math.max(60, math.floor(minutes * (tonumber(factor) or 1) * 60))
end

function L.Fare(minutes, cfg)
    return math.max(L.Int(cfg.Minimum), math.floor(L.Int(minutes) * L.Int(cfg.PerMinute) + 0.5))
end

function L.TravelSeconds(minutes, cfg)
    return L.Clamp(math.floor(L.Int(minutes) * (cfg.SecondsPerMinute or 2) + 0.5), cfg.MinSeconds or 10, cfg.MaxSeconds or 120)
end

function L.Split(amount, cityShare)
    amount = math.max(0, L.Int(amount))
    local city = math.floor(amount * L.Clamp(tonumber(cityShare) or 0, 0, 1))
    return city, amount - city
end

--- Kurzer Zufallsschluessel (Briefe tragen ihn in den Metadaten; ohne passenden Schluessel kein Poststempel)
function L.Key(rand)
    local chars = 'abcdefghijkmnpqrstuvwxyz23456789'
    local out = {}
    for i = 1, 10 do
        local r = rand(1, #chars)
        out[i] = chars:sub(r, r)
    end
    return table.concat(out)
end

L.STATUS = {
    queued = 'wartet auf den Telegrafen', waiting = 'am Absendeamt', bagged = 'in der Postkutsche', ready = 'im Postfach',
    out = 'beim Brieftraeger', delivered = 'zugestellt', collected = 'abgeholt',
}
L.KIND = { letter = 'Brief', parcel = 'Paket', telegram = 'Telegramm' }
