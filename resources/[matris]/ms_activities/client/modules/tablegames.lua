if not Config.EnableTableGames then return end
-- TISCHSPIELE (Client): platzierbare Tische, NUI (Poker/Blackjack/Roulette), Karten-Props, Roulette-Kugel
local cfg = Config.TableGames
local current -- { id, kind, currency, seat }
local cardProps = {} -- [tableId] = { entities }

local KIND_LABEL = { poker = 'tbl_poker', blackjack = 'tbl_blackjack', roulette = 'tbl_roulette' }

local function tableObj(id) return Placeables.objects[id] end

local function openUi()
    if not current then return end
    Utils.nui('table', { kind = current.kind, id = current.id, currency = current.currency, label = _L(KIND_LABEL[current.kind]),
        currencyLabel = Shared.accountLabel(current.currency), mySrc = cache.serverId })
    Utils.focus(true)
end

local function join(obj)
    if current then return openUi() end
    local buyIn
    if obj.kind == 'poker' then
        local input = lib.inputDialog(_L('tbl_poker'), { { type = 'number', label = _L('tbl_buyin', cfg.Poker.MinBuyIn, cfg.Poker.MaxBuyIn), min = cfg.Poker.MinBuyIn, max = cfg.Poker.MaxBuyIn, default = cfg.Poker.MinBuyIn, required = true } })
        if not input then return end
        buyIn = math.floor(input[1])
    end
    local ok, kind, currency, seat = Utils.call('table:join', obj.id, 0, buyIn)
    if not ok then return kind and Utils.notify(kind, 'error') end
    current = { id = obj.id, kind = kind, currency = currency, seat = seat }
    local offsets = cfg.SeatOffsets[kind]
    local off = offsets[((seat - 1) % #offsets) + 1]
    local pos = Shared.offset(obj.coords, obj.heading, off.x, off.y, 0.0)
    SetEntityCoords(cache.ped, pos.x, pos.y, pos.z, false, false, false, false)
    TaskTurnPedToFaceCoord(cache.ped, obj.coords.x, obj.coords.y, obj.coords.z, 1000)
    openUi()
end

local function leave()
    if not current then return end
    Utils.emit('table:leave')
end

Utils.on('client:tableClosed', function(id)
    if current and current.id == id then
        current = nil
        Utils.nui('table', false)
        Utils.focus(false)
    end
end)

---------------------------------------------------------------------
-- NUI-Callbacks
---------------------------------------------------------------------
RegisterNUICallback('tableLeave', function(_, cb) leave() cb('ok') end)
RegisterNUICallback('tableHide', function(_, cb) Utils.focus(false) cb('ok') end)
RegisterNUICallback('pokerAction', function(d, cb) Utils.emit('poker:action', d.action, tonumber(d.amount)) cb('ok') end)
RegisterNUICallback('pokerRebuy', function(d, cb)
    cb('ok')
    local ok, err = Utils.call('poker:rebuy', tonumber(d.amount))
    if not ok and err then Utils.notify(err, 'error') end
end)
RegisterNUICallback('bjBet', function(d, cb) Utils.emit('bj:bet', tonumber(d.amount)) cb('ok') end)
RegisterNUICallback('bjAction', function(d, cb) Utils.emit('bj:action', d.action) cb('ok') end)
RegisterNUICallback('rouletteBet', function(d, cb) Utils.emit('roulette:bet', d.kind, d.value ~= nil and tonumber(d.value) or nil, tonumber(d.amount)) cb('ok') end)
RegisterNUICallback('rouletteClear', function(_, cb) Utils.emit('roulette:clear') cb('ok') end)

---------------------------------------------------------------------
-- Zustände -> NUI (+ Karten-Props)
---------------------------------------------------------------------
local function clearCards(id)
    for _, e in ipairs(cardProps[id] or {}) do Utils.deleteEntity(e) end
    cardProps[id] = {}
end

local function placeCards(id, sets)
    local obj = tableObj(id)
    clearCards(id)
    if not obj or not obj.entity then return end
    for _, set in ipairs(sets) do
        for k, c in ipairs(set.cards) do
            local x, y = set.x + (k - 1) * 0.06, set.y - (k - 1) * 0.01
            local pos = GetOffsetFromEntityInWorldCoords(obj.entity, x, y, 0.95 + k * 0.001)
            local model = c.hidden and `vw_prop_casino_cards_single` or Cards.propModel(c)
            local e = Utils.spawnObject(model, pos, obj.heading + (set.rot or 0.0), { noCollision = true })
            if c.hidden then SetEntityRotation(e, 180.0, 0.0, obj.heading, 2, false) end
            cardProps[id][#cardProps[id] + 1] = e
        end
    end
end

Utils.on('client:pokerState', function(id, st)
    if current and current.id == id then Utils.nui('pokerState', st) end
    local sets = {}
    if #st.community > 0 then sets[1] = { x = -0.15, y = 0.0, cards = st.community } end
    placeCards(id, sets)
end)

Utils.on('client:pokerCards', function(id, cards)
    if current and current.id == id then Utils.nui('pokerCards', cards) end
end)

Utils.on('client:bjState', function(id, st)
    if current and current.id == id then Utils.nui('bjState', st) end
    local offs = cfg.CardOffsets.blackjack
    local sets = {}
    for seat, s in pairs(st.seats) do
        for h, hand in ipairs(s.hands or {}) do
            local o = offs[tonumber(seat)] or offs[1]
            sets[#sets + 1] = { x = o.x + (h - 1) * 0.12, y = o.y, cards = hand.cards }
        end
    end
    if st.dealer and #st.dealer > 0 then
        local o = offs[#offs]
        sets[#sets + 1] = { x = o.x, y = o.y, cards = st.dealer }
    end
    placeCards(id, sets)
end)

Utils.on('client:rouletteState', function(id, st)
    if current and current.id == id then Utils.nui('rouletteState', st) end
end)

Utils.on('client:rouletteMyBets', function(id, bets)
    if current and current.id == id then Utils.nui('rouletteMyBets', bets) end
end)

-- Animierte Kugel: kreist abbremsend und landet im Fach der Gewinnzahl
Utils.on('client:rouletteSpin', function(id, number)
    if current and current.id == id then Utils.nui('rouletteSpin', number) end
    local obj = tableObj(id)
    if not obj or not obj.entity then return end
    local pocket
    for i, n in ipairs(Scoring.RouletteOrder) do if n == number then pocket = i - 1 end end
    local finalAngle = pocket * (360.0 / 37.0)
    local center = GetOffsetFromEntityInWorldCoords(obj.entity, cfg.WheelOffset.x, cfg.WheelOffset.y, cfg.WheelOffset.z)
    local ball = Utils.spawnObject(`vw_prop_roulette_ball`, center, 0.0, { noCollision = true })
    CreateThread(function()
        local duration, start = 8000, GetGameTimer()
        local spins = 6
        while GetGameTimer() - start < duration do
            Wait(0)
            local t = (GetGameTimer() - start) / duration
            local ease = 1.0 - (1.0 - t) ^ 3
            local ang = math.rad(-(spins * 360.0 * (1.0 - ease)) + finalAngle + obj.heading)
            local r = cfg.WheelRadius * (1.0 - 0.25 * ease)
            local bounce = t > 0.75 and math.abs(math.sin(t * 40.0)) * 0.015 * (1.0 - t) * 4 or 0.0
            SetEntityCoordsNoOffset(ball, center.x + math.cos(ang) * r, center.y + math.sin(ang) * r, center.z + bounce, false, false, false)
        end
        Wait(4000)
        Utils.deleteEntity(ball)
    end)
end)

---------------------------------------------------------------------
-- Platzierbare Tisch-Typen
---------------------------------------------------------------------
local function chooseCurrency()
    local opts = {}
    for _, c in ipairs(cfg.AllowCurrencies) do opts[#opts + 1] = { value = c, label = Shared.accountLabel(c) } end
    local input = lib.inputDialog(_L('tbl_setup'), { { type = 'select', label = _L('currency'), options = opts, required = true, default = opts[1].value } })
    if not input then return false end
    return { currency = input[1] }
end

for kind, label in pairs(KIND_LABEL) do
    Placeables.registerKind(kind, {
        model = cfg.Models[kind],
        label = _L(label),
        beforePlace = chooseCurrency,
        options = function(obj)
            return {
                { name = 'fz_tbl_play', label = _L('tbl_play', _L(label), Shared.accountLabel(obj.data.currency)), icon = 'dice', onSelect = function() join(obj) end },
                { name = 'fz_tbl_leave', label = _L('tbl_leave'), icon = 'right-from-bracket', onSelect = leave, canInteract = function() return current and current.id == obj.id end },
            }
        end,
        onDespawn = function(obj) clearCards(obj.id) end,
    })
end

-- Wiederöffnen der Oberfläche
RegisterCommand('tisch', function() if current then openUi() end end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for id in pairs(cardProps) do clearCards(id) end
end)
