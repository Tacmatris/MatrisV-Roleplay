-- Punkteberechnung Darts & Roulette (deterministisch, serverseitig maßgeblich)
Scoring = {}

---------------------------------------------------------------------
-- Darts (Maße in Metern, Standard-Turnierscheibe)
---------------------------------------------------------------------
local SECTORS = { 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5 }
Scoring.DartRings = {
    bull = 0.00635, outerBull = 0.0159,
    tripleIn = 0.099, tripleOut = 0.107,
    doubleIn = 0.162, doubleOut = 0.170,
}

--- x = rechts, y = oben (Meter, Scheibenmitte = 0/0)
--- @return number points, number multiplier, string label
function Scoring.dart(x, y)
    local R = Scoring.DartRings
    local d = math.sqrt(x * x + y * y)
    if d <= R.bull then return 50, 2, 'Bullseye' end
    if d <= R.outerBull then return 25, 1, 'Bull' end
    if d > R.doubleOut then return 0, 0, 'Daneben' end
    local angle = (math.deg(math.atan(x, y)) + 360.0) % 360.0 -- 0° = oben, im Uhrzeigersinn
    local sector = SECTORS[math.floor(((angle + 9.0) % 360.0) / 18.0) + 1]
    if d >= R.doubleIn then return sector * 2, 2, ('D%d'):format(sector) end
    if d >= R.tripleIn and d <= R.tripleOut then return sector * 3, 3, ('T%d'):format(sector) end
    return sector, 1, tostring(sector)
end

---------------------------------------------------------------------
-- Roulette (europäisch, einfache Null)
---------------------------------------------------------------------
Scoring.RouletteOrder = { 0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26 }
Scoring.RouletteRed = {}
for _, n in ipairs({ 1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36 }) do Scoring.RouletteRed[n] = true end

-- Wett-Typen: key -> { payout, test(n, value) }
Scoring.RouletteBets = {
    straight = { pays = 35, test = function(n, v) return n == v end },
    red      = { pays = 1,  test = function(n) return Scoring.RouletteRed[n] == true end },
    black    = { pays = 1,  test = function(n) return n ~= 0 and not Scoring.RouletteRed[n] end },
    even     = { pays = 1,  test = function(n) return n ~= 0 and n % 2 == 0 end },
    odd      = { pays = 1,  test = function(n) return n % 2 == 1 end },
    low      = { pays = 1,  test = function(n) return n >= 1 and n <= 18 end },
    high     = { pays = 1,  test = function(n) return n >= 19 end },
    dozen    = { pays = 2,  test = function(n, v) return n ~= 0 and math.ceil(n / 12) == v end },
    column   = { pays = 2,  test = function(n, v) return n ~= 0 and ((n - 1) % 3) + 1 == v end },
}

function Scoring.validRouletteBet(kind, value)
    local def = Scoring.RouletteBets[kind]
    if not def then return false end
    if kind == 'straight' then return math.type(value) == 'integer' and value >= 0 and value <= 36 end
    if kind == 'dozen' or kind == 'column' then return math.type(value) == 'integer' and value >= 1 and value <= 3 end
    return true
end

---------------------------------------------------------------------
-- Würfel
---------------------------------------------------------------------
function Scoring.diceWinner(total, a, b)
    local da, db = math.abs(total - a), math.abs(total - b)
    if da == db then return 0 end
    return da < db and 1 or 2
end
