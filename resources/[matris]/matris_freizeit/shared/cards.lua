-- Kartenlogik (Deck, Poker-Auswertung, Blackjack-Werte)
-- Mischen/Ziehen findet ausschließlich serverseitig statt.
Cards = {}

local SUITS = { 'c', 'd', 'h', 's' }
Cards.SuitNames  = { c = 'club', d = 'dia', h = 'hrt', s = 'spd' }
Cards.RankNames  = { [11] = 'jack', [12] = 'queen', [13] = 'king', [14] = 'ace' }
Cards.RankLabels = { [11] = 'B', [12] = 'D', [13] = 'K', [14] = 'A' }

function Cards.newDeck(decks)
    local deck = {}
    for _ = 1, decks or 1 do
        for _, s in ipairs(SUITS) do
            for r = 2, 14 do deck[#deck + 1] = { r = r, s = s } end
        end
    end
    return deck
end

function Cards.shuffle(deck)
    for i = #deck, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return deck
end

function Cards.label(c)
    return (Cards.RankLabels[c.r] or tostring(c.r)) .. ({ c = '♣', d = '♦', h = '♥', s = '♠' })[c.s]
end

function Cards.propModel(c)
    local rank = Cards.RankNames[c.r] or ('%02d'):format(c.r)
    return GetHashKey(Config.TableGames.CardModelPattern:format(Cards.SuitNames[c.s], rank))
end

---------------------------------------------------------------------
-- Poker
---------------------------------------------------------------------
Cards.HandNames = {
    [0] = 'Höchste Karte', 'Ein Paar', 'Zwei Paare', 'Drilling', 'Straße',
    'Flush', 'Full House', 'Vierling', 'Straight Flush',
}

local function score(cat, k)
    local v = cat
    for i = 1, 5 do v = v * 15 + (k[i] or 0) end
    return v
end

function Cards.eval5(h)
    local ranks, counts, flush = {}, {}, true
    for i = 1, 5 do
        ranks[i] = h[i].r
        counts[h[i].r] = (counts[h[i].r] or 0) + 1
        if h[i].s ~= h[1].s then flush = false end
    end
    table.sort(ranks, function(a, b) return a > b end)

    local straightHigh
    local uniq = {}
    for r in pairs(counts) do uniq[#uniq + 1] = r end
    if #uniq == 5 then
        if ranks[1] - ranks[5] == 4 then straightHigh = ranks[1]
        elseif ranks[1] == 14 and ranks[2] == 5 then straightHigh = 5 end
    end

    local groups = {}
    for r, c in pairs(counts) do groups[#groups + 1] = { r = r, c = c } end
    table.sort(groups, function(a, b) if a.c ~= b.c then return a.c > b.c end return a.r > b.r end)
    local k = {}
    for i = 1, #groups do k[i] = groups[i].r end

    if straightHigh and flush then return score(8, { straightHigh }), 8 end
    if groups[1].c == 4 then return score(7, k), 7 end
    if groups[1].c == 3 and groups[2].c == 2 then return score(6, k), 6 end
    if flush then return score(5, ranks), 5 end
    if straightHigh then return score(4, { straightHigh }), 4 end
    if groups[1].c == 3 then return score(3, k), 3 end
    if groups[1].c == 2 and groups[2].c == 2 then return score(2, k), 2 end
    if groups[1].c == 2 then return score(1, k), 1 end
    return score(0, ranks), 0
end

--- Beste 5 aus 5-7 Karten
function Cards.evalBest(cards)
    local best, bestCat = -1, 0
    local n = #cards
    if n <= 5 then return Cards.eval5(cards) end
    for a = 1, n - 4 do for b = a + 1, n - 3 do for c = b + 1, n - 2 do for d = c + 1, n - 1 do for e = d + 1, n do
        local s, cat = Cards.eval5({ cards[a], cards[b], cards[c], cards[d], cards[e] })
        if s > best then best, bestCat = s, cat end
    end end end end end
    return best, bestCat
end

---------------------------------------------------------------------
-- Blackjack
---------------------------------------------------------------------
function Cards.bjValue(hand)
    local total, aces = 0, 0
    for _, c in ipairs(hand) do
        if c.r == 14 then total, aces = total + 11, aces + 1
        elseif c.r >= 10 then total = total + 10
        else total = total + c.r end
    end
    while total > 21 and aces > 0 do total, aces = total - 10, aces - 1 end
    return total, aces > 0
end

function Cards.bjIsBlackjack(hand)
    return #hand == 2 and (Cards.bjValue(hand)) == 21
end

function Cards.bjRankValue(c)
    if c.r == 14 then return 11 elseif c.r >= 10 then return 10 end
    return c.r
end
