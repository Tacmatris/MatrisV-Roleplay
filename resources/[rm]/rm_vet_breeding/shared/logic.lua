--[[
    rm_vet_breeding :: shared/logic.lua
    Reine Rechenlogik ohne Seiteneffekte: Vererbung, Zucht-Voraussetzungen, Behandlungen.
]]

VetLogic = {}
local VL = VetLogic

VL.STATS = { 'health', 'stamina', 'speed', 'accel' }

function VL.Int(v) return math.tointeger(tonumber(v)) or 0 end
local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end
VL.Clamp = clamp

--- Vererbung: Mittelwert der Eltern +/- Mutation, gedeckelt auf Rassen-Grundwert + maxAbove (und 0..100).
--- rnd(): Zufall in [0,1). base: Grundwerte der Fohlen-Rasse.
function VL.Inherit(sire, dam, base, rnd, mutation, maxAbove)
    local out = {}
    for _, k in ipairs(VL.STATS) do
        local s, d = tonumber(sire and sire[k]) or 50, tonumber(dam and dam[k]) or 50
        local m = (rnd() * 2 - 1) * (mutation or 0)
        local v = math.floor((s + d) / 2 + m + 0.5)
        local cap = math.min(100, (tonumber(base and base[k]) or 50) + (maxAbove or 100))
        out[k] = clamp(v, 0, cap)
    end
    return out
end

--- Fohlen-Modell: zufaellig das der Mutter oder des Vaters
function VL.FoalModel(sireModel, damModel, rnd) return rnd() < 0.5 and damModel or sireModel end
function VL.FoalGender(rnd) return rnd() < 0.5 and 'mare' or 'stallion' end
function VL.Generation(a, b) return math.min(255, math.max(VL.Int(a), VL.Int(b)) + 1) end

--- Zucht-Voraussetzungen. m/s: oeffentliche Pferde aus rm_stables; last*: letzte Zeitpunkte.
--- Rueckgabe: true | false, Grund
function VL.CanBreed(cfg, m, s, now, lastFoalingAt, lastCoverAt, pregnant)
    if not m or not s then return false, 'invalid_input' end
    if m.id == s.id then return false, 'invalid_input' end
    if m.gender ~= 'mare' then return false, 'not_a_mare' end
    if s.gender ~= 'stallion' then return false, 'not_a_stallion' end
    if m.stage ~= 'adult' or s.stage ~= 'adult' then return false, 'too_young' end
    if #(m.ailments or {}) > 0 or #(s.ailments or {}) > 0 then return false, 'not_healthy' end
    if pregnant then return false, 'already_pregnant' end
    if cfg.SameBreedOnly and m.breed ~= s.breed then return false, 'breed_mismatch' end
    if (lastFoalingAt or 0) > 0 and now - lastFoalingAt < cfg.MareCooldownDays * 86400 then return false, 'mare_cooldown' end
    if (lastCoverAt or 0) > 0 and now - lastCoverAt < cfg.StallionCooldownHours * 3600 then return false, 'stallion_cooldown' end
    return true
end

--- Kein Selbst-Beurkunden: Tierarzt darf weder Stute noch Hengst besitzen (gleiche cid oder gleiche Lizenz)
function VL.SelfApproval(vetCid, vetLicense, mareOwner, stallionOwner, mareLicense, stallionLicense)
    if vetCid == mareOwner or vetCid == stallionOwner then return true end
    if vetLicense and vetLicense ~= '' and (vetLicense == mareLicense or vetLicense == stallionLicense) then return true end
    return false
end

--- Behandlung fuer Tierart/Leiden. Rueckgabe: Eintrag | nil
function VL.Treatment(cfg, species, ailment)
    local t = cfg[species]
    return t and t[ailment] or nil
end

--- NPC-Gebuehr fuer eine Leidensliste
function VL.NpcFee(feePer, ailments)
    return feePer * #(ailments or {})
end

function VL.FoalName(damName)
    local n = ('Fohlen von %s'):format(tostring(damName or 'Unbekannt'))
    if #n > 24 then n = n:sub(1, 24):gsub('[\128-\255]+$', '') end
    return n
end
