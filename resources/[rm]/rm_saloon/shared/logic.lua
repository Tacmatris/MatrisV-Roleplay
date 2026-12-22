--[[
    rm_saloon :: shared/logic.lua
    Reine Logik ohne Natives: Preise, Karten, Blackjack-Werte und -Abrechnung, Poker-Bewertung (Five Card Draw),
    Topfteilung, Rake und Mindest-Stack. Getestet in tests/test_teil8.lua.
    Karten als Text: Rang (23456789TJQKA) + Farbe (s, h, d, c), z. B. 'As', 'Td'.
]]

SaloonLogic = {}
local L = SaloonLogic

function L.Int(v) return math.tointeger(tonumber(v) or 0) or math.floor(tonumber(v) or 0) end

---------------------------------------------------------------------------
-- Preise
---------------------------------------------------------------------------
--- Preis in den erlaubten Rahmen um den Richtpreis klemmen
function L.ClampPrice(base, price, minPct, maxPct)
    base = L.Int(base)
    price = L.Int(price)
    local lo = math.max(1, base * minPct // 100)
    local hi = math.max(lo, base * maxPct // 100)
    if price < lo then return lo end
    if price > hi then return hi end
    return price
end

function L.NpcPrice(price, markupPct) return math.max(1, (L.Int(price) * L.Int(markupPct) + 99) // 100) end

---------------------------------------------------------------------------
-- Karten
---------------------------------------------------------------------------
L.Ranks = '23456789TJQKA'
L.Suits = 'shdc'

function L.NewDeck(decks)
    local d = {}
    for _ = 1, math.max(1, decks or 1) do
        for s = 1, 4 do
            for r = 1, 13 do d[#d + 1] = L.Ranks:sub(r, r) .. L.Suits:sub(s, s) end
        end
    end
    return d
end

--- Fisher-Yates; rnd(n) liefert 1..n (Standard math.random)
function L.Shuffle(deck, rnd)
    rnd = rnd or math.random
    for i = #deck, 2, -1 do
        local j = rnd(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return deck
end

function L.ValidCard(c)
    return type(c) == 'string' and #c == 2 and L.Ranks:find(c:sub(1, 1), 1, true) ~= nil and L.Suits:find(c:sub(2, 2), 1, true) ~= nil
end

--- Rangwert 2..14 (Ass = 14)
function L.RankValue(c) return (L.Ranks:find(c:sub(1, 1), 1, true) or 0) + 1 end

---------------------------------------------------------------------------
-- Blackjack
---------------------------------------------------------------------------
--- Wert einer Hand: total, soft (ein Ass zaehlt 11)
function L.BJValue(cards)
    local total, aces = 0, 0
    for _, c in ipairs(cards or {}) do
        local r = c:sub(1, 1)
        if r == 'A' then total, aces = total + 11, aces + 1
        elseif r == 'T' or r == 'J' or r == 'Q' or r == 'K' then total = total + 10
        else total = total + (tonumber(r) or 0) end
    end
    while total > 21 and aces > 0 do total, aces = total - 10, aces - 1 end
    return total, aces > 0
end

function L.IsBlackjack(cards) return #cards == 2 and (L.BJValue(cards)) == 21 end

function L.DealerHits(cards, hitSoft17)
    local v, soft = L.BJValue(cards)
    if v < 17 then return true end
    return v == 17 and soft and hitSoft17 == true
end

--- Abrechnung einer Hand. stake = gesamter Einsatz (bei Verdoppeln bereits doppelt).
--- Rueckgabe: result ('blackjack'|'win'|'push'|'lose'|'bust'), back (an den Spieler inkl. Einsatz)
function L.BJSettle(player, dealer, stake, bjPays)
    bjPays = bjPays or { 3, 2 }
    local pv = L.BJValue(player)
    local dv = L.BJValue(dealer)
    local pbj, dbj = L.IsBlackjack(player), L.IsBlackjack(dealer)
    if pv > 21 then return 'bust', 0 end
    if pbj and not dbj then return 'blackjack', stake + stake * bjPays[1] // bjPays[2] end
    if dbj and not pbj then return 'lose', 0 end
    if pbj and dbj then return 'push', stake end
    if dv > 21 or pv > dv then return 'win', stake * 2 end
    if pv == dv then return 'push', stake end
    return 'lose', 0
end

---------------------------------------------------------------------------
-- Poker (5 Karten)
---------------------------------------------------------------------------
L.HandNames = { [0] = 'Hohe Karte', 'Ein Paar', 'Zwei Paare', 'Drilling', 'Strasse', 'Flush', 'Full House', 'Vierling', 'Straight Flush' }

--- Bewertung: { cat = 0..8, tb = { Tiebreak absteigend } }
function L.Evaluate(cards)
    if type(cards) ~= 'table' or #cards ~= 5 then return nil end
    local counts, vals, suits = {}, {}, {}
    for _, c in ipairs(cards) do
        if not L.ValidCard(c) then return nil end
        local v = L.RankValue(c)
        counts[v] = (counts[v] or 0) + 1
        vals[#vals + 1] = v
        suits[c:sub(2, 2)] = true
    end
    table.sort(vals, function(a, b) return a > b end)
    local nSuits = 0
    for _ in pairs(suits) do nSuits = nSuits + 1 end
    local flush = nSuits == 1
    local groups = {}
    for v, n in pairs(counts) do groups[#groups + 1] = { v = v, n = n } end
    table.sort(groups, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.v > b.v end)
    local straightHigh = nil
    if #groups == 5 then
        if vals[1] - vals[5] == 4 then straightHigh = vals[1]
        elseif vals[1] == 14 and vals[2] == 5 and vals[5] == 2 then straightHigh = 5 end -- A-2-3-4-5
    end
    local tb = {}
    for _, g in ipairs(groups) do tb[#tb + 1] = g.v end
    if straightHigh and flush then return { cat = 8, tb = { straightHigh } } end
    if groups[1].n == 4 then return { cat = 7, tb = tb } end
    if groups[1].n == 3 and groups[2].n == 2 then return { cat = 6, tb = tb } end
    if flush then return { cat = 5, tb = vals } end
    if straightHigh then return { cat = 4, tb = { straightHigh } } end
    if groups[1].n == 3 then return { cat = 3, tb = tb } end
    if groups[1].n == 2 and groups[2].n == 2 then return { cat = 2, tb = tb } end
    if groups[1].n == 2 then return { cat = 1, tb = tb } end
    return { cat = 0, tb = vals }
end

--- 1 = a besser, -1 = b besser, 0 = gleich
function L.Compare(a, b)
    if a.cat ~= b.cat then return a.cat > b.cat and 1 or -1 end
    for i = 1, math.max(#a.tb, #b.tb) do
        local x, y = a.tb[i] or 0, b.tb[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

--- hands = { [key] = { cards } } -> Liste der Gewinner-Schluessel (sortiert), beste Bewertung
function L.Winners(hands)
    local best, list = nil, {}
    for key, cards in pairs(hands) do
        local ev = L.Evaluate(cards)
        if ev then
            local c = best and L.Compare(ev, best) or 1
            if c > 0 then best, list = ev, { key }
            elseif c == 0 then list[#list + 1] = key end
        end
    end
    table.sort(list, function(a, b) return tostring(a) < tostring(b) end)
    return list, best
end

function L.HandLabel(ev) return ev and L.HandNames[ev.cat] or '?' end

--- Topf auf n Gewinner teilen. Rueckgabe: Anteil je Gewinner, Rest (geht an den ersten Gewinner)
function L.SplitPot(pot, n)
    pot, n = L.Int(pot), math.max(1, L.Int(n))
    return pot // n, pot % n
end

--- Rake nur, wenn mehr als die Antes im Topf liegt (keine Abgabe auf reine Ante-Toepfe)
function L.Rake(pot, antes, bp, cap)
    pot = L.Int(pot)
    if pot <= L.Int(antes) then return 0 end
    return math.min(L.Int(cap), pot * L.Int(bp) // 10000)
end

--- Hoechstverlust einer Hand bei festen Limits: Ante + (MaxRaises + 1) Wetten je Runde.
--- Wer mindestens so viel vor sich hat, kann nie "all-in" sein: es gibt keine Nebentoepfe.
function L.MinStack(ante, small, big, maxRaises)
    local n = L.Int(maxRaises) + 1
    return L.Int(ante) + n * L.Int(small) + n * L.Int(big)
end

--- Gueltige Aktionen einer Setzrunde. toCall = fehlender Betrag, raises = bisherige Erhoehungen
function L.Actions(toCall, raises, maxRaises)
    local a = { fold = true }
    if toCall <= 0 then a.check = true else a.call = true end
    if raises < maxRaises + 1 then
        if toCall <= 0 and raises == 0 then a.bet = true else a.raise = true end
    end
    if toCall <= 0 then a.fold = nil end -- ohne Einsatz kein Aufgeben noetig
    return a
end

--- Abwurf pruefen: Liste eindeutiger Indizes 1..5, hoechstens max
function L.ValidDiscard(idx, max)
    if type(idx) ~= 'table' then return nil end
    if #idx > max then return nil end
    local seen, out = {}, {}
    for _, i in ipairs(idx) do
        i = math.tointeger(tonumber(i))
        if not i or i < 1 or i > 5 or seen[i] then return nil end
        seen[i] = true
        out[#out + 1] = i
    end
    table.sort(out)
    return out
end
