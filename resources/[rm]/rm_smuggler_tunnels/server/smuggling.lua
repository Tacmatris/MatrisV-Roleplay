--[[
    rm_smuggler_tunnels :: server/smuggling.lua
    Schmuggelfahrt: beim Haendler Kisten gegen Schwarzgeld kaufen (Recht smuggle.tunnel_use, Rivalitaetsquote 'smuggling_run'),
    beim Abnehmer verkaufen (Mindestdauer, Ablauf). Ohne Tunnel unterwegs: Der Zoll erfaehrt mit Wahrscheinlichkeit davon.
    Wertschoepfung je Kiste = Abnehmerpreis - Haendlerpreis (Schwarzgeld); gedeckelt durch MaxCrates, Mindestdauer und Quote.
]]

local TN = Tunnels
local C = Config
local S = C.Smuggling
local TLg = TunnelLogic

local function now() return os.time() end

local function placeAt(src, list)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for id, p in pairs(list) do if #(pos - p.coords) <= S.Radius then return id, p end end
    return nil
end

local function openRun(cid)
    return MySQL.single.await("SELECT * FROM rm_tunnel_runs WHERE cid = ? AND status = 'open' ORDER BY id DESC LIMIT 1", { cid })
end

local function crew(src, job, coords)
    if not job then return 1 end
    local n = 0
    for _, p in ipairs(RM.GetPlayersInRadius(coords, 25.0) or {}) do
        if p == src or RM.SafeExport('rm_job_creator', 'IsMember', false, p, job) then n = n + 1 end
    end
    return math.max(1, n)
end

TN.Callback('smuggleInfo', function(src)
    local sid, sup = placeAt(src, S.Suppliers)
    local bid, buy = placeAt(src, S.Buyers)
    if not sid and not bid then return false, 'no_dealer' end
    local run = openRun(TN.Cid(src))
    return true, {
        supplier = sup and { id = sid, label = sup.label, price = sup.priceDirty } or nil, buyer = buy and { id = bid, label = buy.label, payout = buy.payoutDirty } or nil,
        run = run and { crates = TLg.Int(run.crates), startedAt = TLg.Int(run.started_at), usedTunnel = tonumber(run.used_tunnel) == 1 } or nil,
        maxCrates = S.MaxCrates, minMinutes = S.MinMinutes, expireMinutes = S.ExpireMinutes, now = now(),
        dirty = TLg.Int(RM.Bridge.GetItemCount(src, S.DirtyItem)), crates = TLg.Int(RM.Bridge.GetItemCount(src, S.CrateItem)),
    }
end, { rate = 4, window = 10000 })

TN.Callback('buy', function(src, nArg)
    local n = RM.V.Int(nArg, 1, S.MaxCrates)
    if not n then return false, 'invalid_amount' end
    local sid, sup = placeAt(src, S.Suppliers)
    if not sid then return false, 'no_dealer' end
    local okC, job = TN.Cap(src, C.Access.UseCap)
    if not okC then return false, job or 'no_capability' end
    local cid = TN.Cid(src)
    return RM.WithLock('smuggle:' .. cid, function()
        if openRun(cid) then return false, 'run_open' end
        local okRule, whyRule, info = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, S.Rule, crew(src, job, sup.coords))
        if not okRule then return false, whyRule, info end
        local price = sup.priceDirty * n
        if TLg.Int(RM.Bridge.GetItemCount(src, S.DirtyItem)) < price then return false, 'not_enough_dirty' end
        if not RM.Bridge.RemoveItem(src, S.DirtyItem, price, nil, nil, 'smuggle_buy:' .. sid) then return false, 'not_enough_dirty' end
        local given = 0
        for _ = 1, n do
            if RM.Bridge.AddItem(src, S.CrateItem, 1, nil, nil, 'smuggle_buy:' .. sid) then given = given + 1 else break end
        end
        if given == 0 then
            RM.Bridge.AddItem(src, S.DirtyItem, price, nil, nil, 'smuggle_refund:' .. sid)
            return false, 'cannot_carry'
        end
        if given < n then RM.Bridge.AddItem(src, S.DirtyItem, sup.priceDirty * (n - given), nil, nil, 'smuggle_refund:' .. sid) end
        MySQL.insert.await("INSERT INTO rm_tunnel_runs (cid, job, supplier, crates, status, started_at) VALUES (?, ?, ?, ?, 'open', ?)", { cid, job or '', sid, given, now() })
        TN.Audit(src, 'smuggle_buy', { supplier = sid, crates = given, price = sup.priceDirty * given }, 1)
        return true, { crates = given }
    end)
end, { rate = 2, window = 10000 })

TN.Callback('sell', function(src)
    local bid, buy = placeAt(src, S.Buyers)
    if not bid then return false, 'no_dealer' end
    local cid = TN.Cid(src)
    return RM.WithLock('smuggle:' .. cid, function()
        local run = openRun(cid)
        local okS, whyS = TLg.CanSell(run, now(), S.MinMinutes, S.ExpireMinutes)
        if not okS then return false, whyS end
        local have = TLg.Int(RM.Bridge.GetItemCount(src, S.CrateItem))
        local n = math.min(have, TLg.Int(run.crates))
        if n <= 0 then return false, 'no_crates' end
        local aff = MySQL.update.await("UPDATE rm_tunnel_runs SET status = 'sold', payout = ? WHERE id = ? AND status = 'open'", { n * buy.payoutDirty, run.id })
        if (aff or 0) ~= 1 then return false, 'no_run' end
        if not RM.Bridge.RemoveItem(src, S.CrateItem, n, nil, nil, 'smuggle_sell:' .. bid) then
            MySQL.update("UPDATE rm_tunnel_runs SET status = 'open', payout = 0 WHERE id = ?", { run.id })
            return false, 'no_crates'
        end
        local dollars = n * buy.payoutDirty
        if not RM.Bridge.AddItem(src, S.DirtyItem, dollars, nil, nil, 'smuggle_sell:' .. bid) then
            RM.Bridge.AddItem(src, S.CrateItem, n, nil, nil, 'smuggle_revert:' .. bid)
            MySQL.update("UPDATE rm_tunnel_runs SET status = 'open', payout = 0 WHERE id = ?", { run.id })
            return false, 'cannot_carry'
        end
        RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, nil, 'smuggling', buy.coords)
        if tonumber(run.used_tunnel) ~= 1 and math.random() < S.ReportChance then
            RM.SafeExport('rm_law', 'NotifyLaw', false, 'Schmuggel', ('Hinweis: Schmuggelware bei %s abgesetzt.'):format(buy.label), buy.coords)
        end
        TN.Audit(src, 'smuggle_sell', { buyer = bid, crates = n, dollars = dollars, tunnel = tonumber(run.used_tunnel) == 1 }, 1)
        return true, { crates = n, dollars = dollars }
    end)
end, { rate = 2, window = 10000 })
