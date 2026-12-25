-- Berechnet, wann und wo Raketen explodieren.
--
-- Die Map ist in Zellen und die Zeit in Takte aufgeteilt. Aus Zelle + Takt entsteht ein
-- fester Zufallswert, und die Netzwerkzeit ist bei allen Spielern gleich. Darum sehen alle
-- dieselben Raketen, ohne dass der Server auch nur ein Event pro Rakete senden muss.

Plan = {}
Plan.TAKT = 1000  -- ms
Plan.ZELLE = 75.0 -- m

local gesamtgewicht = 0
for _, effekt in ipairs(Config.Effekte) do
    gesamtgewicht = gesamtgewicht + effekt.gewicht
end

-- splitmix64: liefert eine Funktion, die Zufallszahlen von 0.0 bis < 1.0 zurückgibt.
local function zufall(zelleX, zelleY, takt)
    local s = zelleX * 0x1F123BB5159A55E5 ~ zelleY * 0x5851F42D4C957F2D ~ takt * 0x2545F4914F6CDD1D
    return function()
        s = s + 0x9E3779B97F4A7C15
        local z = s
        z = (z ~ (z >> 30)) * 0xBF58476D1CE4E5B9
        z = (z ~ (z >> 27)) * 0x94D049BB133111EB
        z = z ~ (z >> 31)
        return (z >> 11) / 9007199254740992.0
    end
end

local function waehleEffekt(wert)
    local rest = wert * gesamtgewicht
    for index, effekt in ipairs(Config.Effekte) do
        rest = rest - effekt.gewicht
        if rest < 0 then return index end
    end
    return #Config.Effekte
end

local function zwischen(min, max, wert)
    return min + (max - min) * wert
end

-- Alle Raketen eines Takts im Umkreis der Kamera.
function Plan.Raketen(takt, kameraX, kameraY, proSekunde)
    local raketen = {}
    local radius, zelle = Config.Radius, Plan.ZELLE
    local zellenImUmkreis = math.pi * radius * radius / (zelle * zelle)
    local chance = proSekunde * (Plan.TAKT / 1000) / zellenImUmkreis

    for zx = math.floor((kameraX - radius) / zelle), math.floor((kameraX + radius) / zelle) do
        for zy = math.floor((kameraY - radius) / zelle), math.floor((kameraY + radius) / zelle) do
            local z = zufall(zx, zy, takt)
            if z() < chance then
                local x, y = (zx + z()) * zelle, (zy + z()) * zelle
                local rakete = {
                    x = x,
                    y = y,
                    start = takt * Plan.TAKT + math.floor(z() * Plan.TAKT),
                    hoehe = zwischen(Config.HoeheMin, Config.HoeheMax, z()),
                    groesse = zwischen(Config.GroesseMin, Config.GroesseMax, z()),
                    effekt = waehleEffekt(z()),
                    farbe = 1 + math.floor(z() * #Config.Farben),
                    driftX = zwischen(-12.0, 12.0, z()),
                    driftY = zwischen(-12.0, 12.0, z()),
                }
                if (x - kameraX) ^ 2 + (y - kameraY) ^ 2 <= radius * radius then
                    raketen[#raketen + 1] = rakete
                end
            end
        end
    end

    return raketen
end
