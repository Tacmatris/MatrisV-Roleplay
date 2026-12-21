--[[
    rm_civil_licenses :: server/guides.lua
    Stadtfuehrungen & Geistertouren mit offiziellem Guide-Schein.
      * Start nur am Startpunkt, mit echtem eigenem Guide-Schein, Geistertouren nur nachts.
      * Gaeste stimmen zu; Erzaehlpunkte zaehlen nur, wenn der Guide dort steht und genug Gaeste dabei sind.
      * Trinkgeld zahlen die Gaeste selbst (einmal je Tour, gedeckelt).
      * Stadtbonus aus der Stadtkasse nur fuer verschiedene Gaeste (andere Lizenz als der Guide, je Guide und Tag einmal),
        hoechstens BonusMaxTourists je Tour und BonusDailyMax je Tag.
]]

local V, C, L = Civil, Config, CivilLogic
local G = C.Guides
local DAY = 86400

V.Tours = {}          -- [guideSrc] = Tour
local touristOf = {}  -- [touristSrc] = guideSrc
local tipWindow = {}  -- [touristSrc] = { guide, guideCid, untilT, tour }
local seenToday = {}  -- [guideCid] = { day, cids = { [touristCid] = true } }

local function dayKey() return os.date('%Y%m%d') end

local function checkpointsOut(tour)
    local out = {}
    for i, cp in ipairs(tour.checkpoints) do out[i] = { x = cp.coords.x, y = cp.coords.y, z = cp.coords.z, title = cp.title } end
    return out
end

local function broadcast(t, event, payload, includeGuide)
    if includeGuide and GetPlayerName(t.guide) then TriggerClientEvent(event, t.guide, payload) end
    for s in pairs(t.tourists) do
        if GetPlayerName(s) then TriggerClientEvent(event, s, payload) end
    end
end

local function endTour(guide, reason)
    local t = V.Tours[guide]
    if not t then return end
    V.Tours[guide] = nil
    for s in pairs(t.tourists) do touristOf[s] = nil end
    broadcast(t, 'rm_civil_licenses:tourEnd', { reason = reason, label = t.cfg.label, guide = t.guideName }, true)
end

V.Callback('tourList', function(src)
    local list = {}
    local hour = V.Hour()
    for key, t in pairs(G.Tours) do
        list[#list + 1] = { key = key, label = t.label, city = t.city, cityLabel = V.CityLabel(t.city), night = t.night == true,
            nightOk = not t.night or L.IsNight(hour, G.NightFrom, G.NightTo), stops = #t.checkpoints,
            here = V.Near(src, t.start, 4.0) }
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    local has, why = V.HasLicenseItem(src, 'guide')
    return true, { tours = list, licensed = has == true, licenseReason = why, active = V.Tours[src] ~= nil, nightFrom = G.NightFrom, nightTo = G.NightTo }
end, { rate = 5, window = 10000 })

V.Callback('tourStart', function(src, key)
    local cfg = type(key) == 'string' and G.Tours[key]
    if not cfg then return false, 'invalid_input' end
    if V.Tours[src] or touristOf[src] then return false, 'already_on_tour' end
    if not V.Near(src, cfg.start, 4.0) then return false, 'not_at_start' end
    local has, why = V.HasLicenseItem(src, 'guide')
    if not has then return false, why == 'no_license' and 'guide_license_required' or why end
    if cfg.night and not L.IsNight(V.Hour(), G.NightFrom, G.NightTo) then return false, 'night_only' end
    if not RM.Cooldown(src, 'civil_tour_start', 30000) then return false, 'cooldown' end
    local candidates = {}
    for _, s in ipairs(RM.GetPlayersInRadius(cfg.start, G.JoinRadius, src)) do
        if RM.IsPlayerLoaded(s) and not touristOf[s] and not V.Tours[s] and #candidates < G.MaxTourists then candidates[#candidates + 1] = s end
    end
    if #candidates == 0 then return false, 'no_tourists' end
    local guideName = V.Name(src)
    local accepted = {}
    local pending = #candidates
    local p = promise.new()
    for _, s in ipairs(candidates) do
        CreateThread(function()
            local yes = V.Ask(s, cfg.label, ('%s fuehrt "%s" (%d Stationen). Mitkommen?'):format(guideName, cfg.label, #cfg.checkpoints), 'Mitkommen', 'Nein danke')
            if yes and GetPlayerName(s) then accepted[#accepted + 1] = s end
            pending = pending - 1
            if pending == 0 then p:resolve(true) end
        end)
    end
    Citizen.Await(p)
    if #accepted == 0 then return false, 'no_tourists' end
    if V.Tours[src] then return false, 'already_on_tour' end
    local t = { key = key, cfg = cfg, guide = src, guideCid = V.Cid(src), guideLicense = V.License(src), guideName = guideName, city = cfg.city,
        tourists = {}, present = {}, step = 1, started = os.time(), lastStep = 0, checkpoints = cfg.checkpoints }
    for _, s in ipairs(accepted) do
        if not touristOf[s] then
            t.tourists[s] = { cid = V.Cid(s), license = V.License(s), name = V.Name(s), stops = 0 }
            touristOf[s] = src
        end
    end
    V.Tours[src] = t
    V.Audit(src, 'tour_start', { tour = key, tourists = RM.TableSize(t.tourists) })
    local payload = { key = key, label = cfg.label, guide = guideName, total = #cfg.checkpoints, step = 1, checkpoints = checkpointsOut(cfg) }
    TriggerClientEvent('rm_civil_licenses:tourBegin', src, payload, 'guide')
    for s in pairs(t.tourists) do TriggerClientEvent('rm_civil_licenses:tourBegin', s, payload, 'tourist') end
    return true, { tourists = RM.TableSize(t.tourists) }
end, { rate = 2, window = 10000 })

local function finish(t)
    local eligible = {}
    local need = math.max(1, math.ceil(#t.checkpoints / 2))
    local today = dayKey()
    local seen = seenToday[t.guideCid]
    if not seen or seen.day ~= today then seen = { day = today, cids = {} } seenToday[t.guideCid] = seen end
    for s, info in pairs(t.tourists) do
        if info.stops >= need and info.cid and info.cid ~= t.guideCid and (not info.license or info.license ~= t.guideLicense) and not seen.cids[info.cid] then
            eligible[#eligible + 1] = info.cid
        end
        if GetPlayerName(s) and info.stops >= 1 then
            tipWindow[s] = { guide = t.guide, guideCid = t.guideCid, untilT = os.time() + G.TipWindowMinutes * 60, tour = t.cfg.label }
            TriggerClientEvent('rm_civil_licenses:tipOffer', s, { guide = t.guideName, max = G.TipMax, label = t.cfg.label })
        end
    end
    local n = math.min(#eligible, G.BonusMaxTourists)
    local bonus = V.CapTake(t.guideCid, 'guide_bonus', DAY, G.BonusDailyMax, n * G.CityBonusPerTourist)
    if bonus > 0 then
        local ok, why = V.PayFromTreasury(t.guide, t.city, bonus, 'guide_bonus')
        if ok then
            for i = 1, n do seen.cids[eligible[i]] = true end
            RM.Notify(t.guide, ('Stadtbonus fuer %d Gaeste: %s.'):format(n, V.Money(bonus)), 'success')
        else
            V.CapGiveBack(t.guideCid, 'guide_bonus', bonus)
            RM.Notify(t.guide, why == 'treasury_empty' and 'Die Stadtkasse kann keinen Bonus zahlen.' or 'Bonus nicht ausgezahlt.', 'warning')
            bonus = 0
        end
    end
    V.LogJob(t.guideCid, 'tour', t.key, t.city, bonus, 'done')
    V.Audit(t.guide, 'tour_done', { tour = t.key, tourists = RM.TableSize(t.tourists), eligible = #eligible, bonus = bonus })
    endTour(t.guide, 'done')
end

V.Callback('tourNext', function(src)
    local t = V.Tours[src]
    if not t then return false, 'no_tour' end
    local cp = t.checkpoints[t.step]
    if not cp then return false, 'no_tour' end
    if not V.Near(src, cp.coords, G.CheckpointRadius) then return false, 'not_at_checkpoint' end
    if GetGameTimer() - t.lastStep < 20000 then return false, 'too_fast' end
    local present, total = {}, 0
    for s in pairs(t.tourists) do
        total = total + 1
        if GetPlayerName(s) and RM.IsNear(s, cp.coords, G.GroupRadius) then present[#present + 1] = s end
    end
    if not L.GroupPresent(#present, total, G.PresentShare) then return false, 'group_not_present', { present = #present, total = total } end
    t.lastStep = GetGameTimer()
    local payload = { title = cp.title, text = cp.text, step = t.step, total = #t.checkpoints, label = t.cfg.label }
    TriggerClientEvent('rm_civil_licenses:tourText', src, payload)
    for _, s in ipairs(present) do
        t.tourists[s].stops = t.tourists[s].stops + 1
        TriggerClientEvent('rm_civil_licenses:tourText', s, payload)
    end
    t.step = t.step + 1
    if t.step > #t.checkpoints then
        finish(t)
        return true, { done = true }
    end
    TriggerClientEvent('rm_civil_licenses:tourStep', src, t.step)
    for s in pairs(t.tourists) do TriggerClientEvent('rm_civil_licenses:tourStep', s, t.step) end
    return true, { step = t.step, total = #t.checkpoints }
end, { rate = 4, window = 10000 })

V.Callback('tourStop', function(src)
    if V.Tours[src] then
        V.Audit(src, 'tour_cancel', { tour = V.Tours[src].key })
        endTour(src, 'cancelled')
        return true
    end
    local g = touristOf[src]
    if g and V.Tours[g] then
        V.Tours[g].tourists[src] = nil
        touristOf[src] = nil
        RM.Notify(g, ('%s hat die Fuehrung verlassen.'):format(V.Name(src)), 'info')
        TriggerClientEvent('rm_civil_licenses:tourEnd', src, { reason = 'left' })
        return true
    end
    return false, 'no_tour'
end, { rate = 4, window = 10000 })

V.Callback('tourTip', function(src, amountArg)
    local w = tipWindow[src]
    if not w or os.time() > w.untilT then tipWindow[src] = nil return false, 'no_tip_window' end
    if not L.TipValid(amountArg, G.TipMax) then return false, 'invalid_amount' end
    local amount = math.tointeger(amountArg)
    local guide = V.SrcOf(w.guideCid)
    if not guide then return false, 'guide_offline' end
    tipWindow[src] = nil
    local okPay, via = V.Pay(src, amount, 'Trinkgeld Stadtfuehrung')
    if not okPay then tipWindow[src] = w return false, via or 'insufficient_funds' end
    if not V.GiveCash(guide, amount, 'civil_tour_tip') then
        V.Refund(V.Cid(src), amount, 'Trinkgeld zurueck', via)
        return false, 'payout_failed'
    end
    V.Audit(src, 'tour_tip', { guide = guide, amount = amount })
    RM.Notify(guide, ('%s gibt dir %s Trinkgeld.'):format(V.Name(src), V.Money(amount)), 'success')
    return true
end, { rate = 3, window = 10000 })

V.On('dropped', function(src)
    if V.Tours[src] then endTour(src, 'guide_left') end
    local g = touristOf[src]
    if g and V.Tours[g] then V.Tours[g].tourists[src] = nil end
    touristOf[src] = nil
    tipWindow[src] = nil
end)

V.On('tick', function(now)
    for guide, t in pairs(V.Tours) do
        if now - t.started > G.MaxMinutes * 60 then
            RM.Notify(guide, 'Die Fuehrung hat zu lange gedauert und wurde beendet.', 'warning')
            endTour(guide, 'timeout')
        end
    end
    for s, w in pairs(tipWindow) do if now > w.untilT then tipWindow[s] = nil end end
end)
