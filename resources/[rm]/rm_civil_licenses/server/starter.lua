--[[
    rm_civil_licenses :: server/starter.lua
    Einstiegsjobs ohne Schein: Schuhputzer & Zeitungsjunge in den Stadtzentren.
    Neue Spieler (erste HintMinutes Minuten) erhalten Hinweis + Wegpunkt, bis BonusPlaytimeMinutes gibt es einen Lohnbonus.
    Lohn kommt von NPC-Kundschaft und ist je Stunde gedeckelt (Kappe ueberlebt Neustarts).
]]

local V, C, L = Civil, Config, CivilLogic
local S = C.Starter
local HOUR = 3600

local cornerCd = {}    -- [cid|corner] = gesperrt bis

local function edition() return os.date('%Y%m%d') end

local function factor(src) return L.NewcomerFactor(V.Playtime(src), S) end

---------------------------------------------------------------------------
-- Schuhputzer
---------------------------------------------------------------------------
V.Callback('shine', function(src, spotId)
    local spot = V.FindById(S.Shoeshine.Spots, spotId)
    if not spot then return false, 'invalid_input' end
    if not V.Near(src, spot.coords, 2.0) then return false, 'too_far' end
    local cid = V.Cid(src)
    if V.CapRoom(cid, 'shoeshine', HOUR, S.Shoeshine.HourlyCap) <= 0 then return false, 'hourly_cap' end
    if not RM.Cooldown(src, 'civil_shine', S.Shoeshine.CooldownSeconds * 1000) then return false, 'no_customer' end
    local ok, why = V.Timed(src, { seconds = S.Shoeshine.Seconds, label = 'Schuhe putzen', anim = 'shine', anchor = spot.coords, radius = 2.0 })
    if not ok then RM.ResetCooldown(src, 'civil_shine') return false, why end
    local pay = math.floor((S.Shoeshine.Pay[1] + math.random(0, S.Shoeshine.Pay[2] - S.Shoeshine.Pay[1])) * factor(src) + 0.5)
    local take = V.CapTake(cid, 'shoeshine', HOUR, S.Shoeshine.HourlyCap, pay)
    if take > 0 and not V.GiveCash(src, take, 'civil_shoeshine') then V.CapGiveBack(cid, 'shoeshine', take) return false, 'payout_failed' end
    RM.Notify(src, take > 0 and ('Der Kunde gibt dir %s.'):format(V.Money(take)) or 'Fuer diese Stunde ist genug Kundschaft da gewesen.', take > 0 and 'success' or 'info')
    return true, { paid = take }
end, { rate = 3, window = 5000 })

---------------------------------------------------------------------------
-- Zeitungsjunge
---------------------------------------------------------------------------
local function paperCount(src)
    local slots = RM.Bridge.SearchItems(src, 'slots', S.Newspaper.Item, { rm_extra = edition() })
    local n = 0
    if type(slots) == 'table' then for _, s in pairs(slots) do if type(s) == 'table' then n = n + (tonumber(s.count) or 0) end end end
    return n
end

V.Callback('paperTake', function(src, standId)
    local stand = V.FindById(S.Newspaper.Stands, standId)
    if not stand then return false, 'invalid_input' end
    if not V.Near(src, stand.coords, 2.5) then return false, 'too_far' end
    if not RM.Cooldown(src, 'civil_paper_take', 10000) then return false, 'rate_limited' end
    local have = paperCount(src)
    local n = S.Newspaper.Bundle - have
    if n <= 0 then return false, 'enough_papers' end
    local meta = { rm_extra = edition(), label = 'Extrablatt', description = ('Ausgabe vom %s - zum Ausrufen und Verkaufen.'):format(os.date('%d.%m.')) }
    local ok, why = V.GiveItem(src, S.Newspaper.Item, n, meta, 'civil_paper_take')
    if not ok then return false, why end
    RM.Notify(src, ('%d Extrablaetter erhalten. Ruf sie an den Strassenecken aus!'):format(n), 'success')
    return true, { papers = have + n }
end, { rate = 3, window = 10000 })

V.Callback('paperSell', function(src, cornerId)
    local corner = V.FindById(S.Newspaper.Corners, cornerId)
    if not corner then return false, 'invalid_input' end
    if not V.Near(src, corner.coords, 3.0) then return false, 'too_far' end
    local cid = V.Cid(src)
    local now = os.time()
    local key = cid .. '|' .. corner.id
    if (cornerCd[key] or 0) > now then return false, 'corner_cooldown', { seconds = cornerCd[key] - now } end
    if V.CapRoom(cid, 'newspaper', HOUR, S.Newspaper.HourlyCap) <= 0 then return false, 'hourly_cap' end
    if paperCount(src) < 1 then return false, 'no_papers' end
    local ok, why = V.Timed(src, { seconds = S.Newspaper.Seconds, label = 'Extrablatt! Extrablatt!', anim = 'shout', anchor = corner.coords, radius = 3.0 })
    if not ok then return false, why end
    return RM.WithLock('civil:paper:' .. cid, function()
        local have = paperCount(src)
        if have < 1 then return false, 'no_papers' end
        local n = math.min(have, math.random(S.Newspaper.SellPerCall[1], S.Newspaper.SellPerCall[2]))
        if not RM.Bridge.RemoveItem(src, S.Newspaper.Item, n, { rm_extra = edition() }, nil, 'civil_paper_sell') then return false, 'no_papers' end
        cornerCd[key] = now + S.Newspaper.CornerCooldownMinutes * 60
        local pay = math.floor(n * S.Newspaper.Price * factor(src) + 0.5)
        local take = V.CapTake(cid, 'newspaper', HOUR, S.Newspaper.HourlyCap, pay)
        if take > 0 and not V.GiveCash(src, take, 'civil_newspaper') then V.CapGiveBack(cid, 'newspaper', take) return false, 'payout_failed' end
        RM.Notify(src, ('%d Zeitung(en) verkauft: %s.'):format(n, V.Money(take)), 'success')
        return true, { sold = n, paid = take, left = have - n }
    end)
end, { rate = 3, window = 5000 })

V.Callback('paperReturn', function(src, standId)
    local stand = V.FindById(S.Newspaper.Stands, standId)
    if not stand then return false, 'invalid_input' end
    if not V.Near(src, stand.coords, 2.5) then return false, 'too_far' end
    local slots = RM.Bridge.SearchItems(src, 'slots', S.Newspaper.Item)
    local n = 0
    if type(slots) == 'table' then
        for _, s in pairs(slots) do
            if type(s) == 'table' and type(s.metadata) == 'table' and s.metadata.rm_extra then
                if RM.Bridge.RemoveItem(src, S.Newspaper.Item, s.count or 1, nil, s.slot, 'civil_paper_return') then n = n + (s.count or 1) end
            end
        end
    end
    return true, { returned = n }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Hinweis fuer Neulinge
---------------------------------------------------------------------------
V.On('loaded', function(src, pub)
    local playtime = tonumber(pub.playtime) or V.Playtime(src)
    if playtime >= S.HintMinutes then return end
    SetTimeout(15000, function()
        if not GetPlayerName(src) then return end
        local spots = {}
        for _, s in ipairs(S.Shoeshine.Spots) do spots[#spots + 1] = { kind = 'shine', label = s.label, x = s.coords.x, y = s.coords.y, z = s.coords.z } end
        for _, s in ipairs(S.Newspaper.Stands) do spots[#spots + 1] = { kind = 'paper', label = s.label, x = s.coords.x, y = s.coords.y, z = s.coords.z } end
        TriggerClientEvent('rm_civil_licenses:starterHint', src, { spots = spots, bonus = S.BonusFactor, minutes = S.BonusPlaytimeMinutes })
    end)
end)

V.On('tick', function(now)
    if not V.Due('starter_gc', 900, now) then return end
    for k, t in pairs(cornerCd) do if t < now then cornerCd[k] = nil end end
end)
