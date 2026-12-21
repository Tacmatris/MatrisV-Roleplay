--[[
    rm_companions :: shared/logic.lua
    Reine Logik ohne Natives (Unit-Tests: tests/test_companions.lua).
]]

CompanionLogic = {}
local CL = CompanionLogic

CL.HOUR = 3600
CL.DAY = 86400
CL.GENDERS = { male = 'Ruede', female = 'Huendin' }

function CL.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
CL.Clamp = clamp

---------------------------------------------------------------------------
-- Pflege
---------------------------------------------------------------------------
function CL.Decay(value, lastTs, now, perHour)
    local hours = math.max(0, (CL.Int(now) - CL.Int(lastTs)) / CL.HOUR)
    return clamp(math.floor((tonumber(value) or 0) - hours * perHour + 0.5), 0, 100)
end

--- Aktueller Pflegezustand. out = Hund draussen (sonst kein Verbrauch)
function CL.CareNow(care, d, now, out)
    if not out then return CL.Int(d.hunger), CL.Int(d.clean) end
    return CL.Decay(d.hunger, d.care_at, now, care.HungerPerHourOut), CL.Decay(d.clean, d.care_at, now, care.CleanPerHourOut)
end

function CL.AddCapped(v, add, max) return clamp(CL.Int(v) + CL.Int(add), 0, max or 100) end

---------------------------------------------------------------------------
-- Alter, Name, Geschlecht, Leiden
---------------------------------------------------------------------------
function CL.AgeDays(birth, now) return math.max(0, (CL.Int(now) - CL.Int(birth)) / CL.DAY) end
function CL.AgeStage(age, birth, now) return CL.AgeDays(birth, now) < age.PuppyDays and 'puppy' or 'adult' end

function CL.ValidName(name, min, max)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('^%s+', ''):gsub('%s+$', ''):gsub('%s+', ' ')
    if #name < (min or 2) or #name > (max or 20) then return nil end
    if not name:match("^[%w %-%.'\128-\255]+$") then return nil end
    return name
end

function CL.ValidGender(g) return (g == 'male' or g == 'female') and g or nil end

--- Leiden normalisieren: nur bekannte, ohne Doppelte, sortiert
function CL.NormAilments(list, known)
    local seen, out = {}, {}
    for _, a in ipairs(type(list) == 'table' and list or {}) do
        if type(a) == 'string' and known[a] and not seen[a] then seen[a] = true out[#out + 1] = a end
    end
    table.sort(out)
    return out
end

function CL.HasAilment(list, a)
    for _, x in ipairs(list or {}) do if x == a then return true end end
    return false
end

---------------------------------------------------------------------------
-- Wert und Handel
---------------------------------------------------------------------------
--- Wert in Cent: Rassenpreis * Alter * Ausbildung (bis 1,5x) * Gesundheit, mindestens 100
function CL.Value(cfg, d, now)
    local b = cfg.Breeds[d.breed]
    local base = b and b.price or 1000
    local af = CL.AgeStage(cfg.Age, d.birth_at, now) == 'puppy' and 0.6 or 1.0
    local tf = 1 + clamp(CL.Int(d.obedience), 0, 100) / 200
    local hf = math.max(0.5, 1 - 0.1 * #(d.ailments or {}))
    return math.max(100, math.floor(base * af * tf * hf))
end

function CL.Buyback(cfg, value) return math.max(0, math.floor((tonumber(value) or 0) * cfg.Trade.BuybackFactor)) end

---------------------------------------------------------------------------
-- Ausbildung
---------------------------------------------------------------------------
--- Zuwachs einer Einheit: rnd(a,b) * learn, +1 ab Bindung 50; Ergebnis gedeckelt auf 100
function CL.TrainStep(obedience, bond, learn, roll)
    local g = math.floor((tonumber(roll) or 0) * (tonumber(learn) or 1) + 0.5)
    if CL.Int(bond) >= 50 then g = g + 1 end
    g = math.max(1, g)
    return math.min(100, clamp(CL.Int(obedience), 0, 100) + g), g
end

function CL.TrainReady(lastTrain, now, minutes)
    local left = CL.Int(lastTrain) + CL.Int(minutes) * 60 - CL.Int(now)
    if left > 0 then return false, left end
    return true, 0
end

--- Freigeschaltete Befehle
function CL.Unlocked(unlock, obedience)
    local out = {}
    for cmd, need in pairs(unlock) do out[cmd] = CL.Int(obedience) >= CL.Int(need) end
    return out
end

---------------------------------------------------------------------------
-- Faehrte (K9): Spurpunkte je Spieler { t, x, y, z }, aelteste zuerst
---------------------------------------------------------------------------
function CL.PushCrumb(list, crumb, now, keep)
    list[#list + 1] = crumb
    local cut = 0
    for i = 1, #list do
        if now - list[i].t > keep then cut = i else break end
    end
    if cut > 0 then table.move(list, cut + 1, #list + cut, 1) end
    return list
end

local function dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Spur am Ort pos aufnehmen: juengster passender Punkt (Alter MinAge..Keep, Abstand <= PickRadius) eines anderen
--- Spielers; danach dessen folgende Punkte (ebenfalls aelter als MinAge), hoechstens MaxPoints.
--- crumbs = { [key] = { {t,x,y,z}, ... } }. Rueckgabe: { points = {...}, age = Sekunden seit Spurbeginn } | nil
function CL.Trail(crumbs, pos, now, cfg, excludeKey)
    local bestKey, bestIdx, bestT
    for key, list in pairs(crumbs) do
        if key ~= excludeKey then
            for i = #list, 1, -1 do
                local c = list[i]
                local age = now - c.t
                if age >= cfg.MinAgeSeconds and age <= cfg.KeepSeconds and dist(c, pos) <= cfg.PickRadius then
                    if not bestT or c.t > bestT then bestKey, bestIdx, bestT = key, i, c.t end
                    break
                end
            end
        end
    end
    if not bestKey then return nil end
    local list = crumbs[bestKey]
    local points = {}
    for i = bestIdx, #list do
        local c = list[i]
        if now - c.t < cfg.MinAgeSeconds or #points >= cfg.MaxPoints then break end
        points[#points + 1] = { x = c.x, y = c.y, z = c.z }
    end
    return { points = points, age = now - bestT }
end

return CL
