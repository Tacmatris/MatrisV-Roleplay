--[[
    rm_aliases :: server/bounty.lua
    Kopfgeld-Treuhand (Staatskasse <-> Treuhand je Rufzeichen), Fahndungsbuch, Steckbriefe, Auslieferung durch Kopfgeldjaeger.

    Geldfluss:  Staatskasse --RemoveCityTreasury--> Treuhand (rm_alias_bounties.escrow) --> Jaeger (Payout) | zurueck bei Abbau
    Doppelte Auszahlung verhindert ein bedingtes UPDATE ... WHERE escrow = <alter Wert> (affectedRows == 1).
]]

local A = Aliases
local C = Config
local AL = AliasLogic

local function now() return os.time() end

---------------------------------------------------------------------------
-- Treuhand nachfuehren (Aufrufer haelt den Lock 'alias:<cid>')
---------------------------------------------------------------------------
function A.SyncBounty(cid, notoriety)
    local escrow = AL.Int(MySQL.scalar.await('SELECT escrow FROM rm_alias_bounties WHERE cid = ?', { cid }))
    local protect = AL.Int(MySQL.scalar.await('SELECT protect_until FROM rm_aliases WHERE cid = ?', { cid }))
    -- kurz nach einer Auslieferung kein neues Kopfgeld
    local target = protect > now() and 0 or AL.BountyTarget(notoriety, C.Bounty)
    local delta = AL.BountyDelta(escrow, target, C.Bounty.MinStep)
    if delta == 0 then return escrow end
    if delta > 0 then
        local okT = RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, C.Bounty.City, delta, ('alias_bounty:%s'):format(cid):sub(1, 128))
        if not okT then return escrow end -- Kasse leer: Kopfgeld waechst nicht
        local aff = MySQL.update.await('INSERT INTO rm_alias_bounties (cid, escrow) VALUES (?, ?) ON DUPLICATE KEY UPDATE escrow = IF(escrow = ?, VALUES(escrow), escrow)',
            { cid, escrow + delta, escrow })
        local check = AL.Int(MySQL.scalar.await('SELECT escrow FROM rm_alias_bounties WHERE cid = ?', { cid }))
        if (aff or 0) < 1 or check ~= escrow + delta then
            RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, C.Bounty.City, delta, 'alias_bounty_revert')
            return check
        end
        return escrow + delta
    end
    local back = -delta
    local aff = MySQL.update.await('UPDATE rm_alias_bounties SET escrow = ? WHERE cid = ? AND escrow = ?', { escrow - back, cid, escrow })
    if (aff or 0) ~= 1 then return escrow end
    RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, C.Bounty.City, back, ('alias_bounty_return:%s'):format(cid):sub(1, 128))
    return escrow - back
end

-- Regelmaessig abgleichen (Ablauf des Schutzes nach Auslieferung, leere Kasse spaeter wieder gefuellt)
local lastSync = 0
A.On('tick', function(t)
    if t - lastSync < 600 then return end
    lastSync = t
    local rows = MySQL.query.await([[SELECT a.cid, a.notoriety FROM rm_aliases a LEFT JOIN rm_alias_bounties b ON b.cid = a.cid
        WHERE a.notoriety >= ? OR COALESCE(b.escrow, 0) > 0 LIMIT 500]], { C.Bounty.MinNotoriety }) or {}
    for _, r in ipairs(rows) do
        RM.WithLock('alias:' .. r.cid, function()
            local n = AL.Int(MySQL.scalar.await('SELECT notoriety FROM rm_aliases WHERE cid = ?', { r.cid }))
            A.SyncBounty(r.cid, n)
        end)
    end
end)

---------------------------------------------------------------------------
-- Fahndungsbuch (Gesetz, Kopfgeldjaeger, Staatsanwaltschaft)
---------------------------------------------------------------------------
local function boardData(src)
    local t = now()
    local rows = MySQL.query.await([[SELECT a.cid, a.alias, a.notoriety, a.regions, a.revealed, a.last_region, a.last_seen_at, a.protect_until,
            COALESCE(b.escrow, 0) AS escrow
        FROM rm_aliases a LEFT JOIN rm_alias_bounties b ON b.cid = a.cid
        WHERE a.notoriety >= ? OR COALESCE(b.escrow, 0) > 0 ORDER BY a.notoriety DESC LIMIT ?]], { C.Notoriety.BoardMin, C.Board.Limit }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        local revealed = tonumber(r.revealed) == 1
        local regions = RM.JsonDecode(r.regions, {})
        list[#list + 1] = {
            ref = r.cid, alias = r.alias, notoriety = AL.Int(r.notoriety), level = AL.Level(AL.Int(r.notoriety), C.Notoriety.Levels).label,
            region = A.RegionLabel(AL.TopRegion(type(regions) == 'table' and regions or {}) or ''), lastRegion = A.RegionLabel(r.last_region),
            seen = AL.SeenLabel(t - AL.Int(r.last_seen_at)), bounty = AL.Int(r.escrow), revealed = revealed,
            name = revealed and A.NameOfCid(r.cid) or nil,
            protected = AL.Int(r.protect_until) > t,
        }
    end
    return {
        list = list, canPoster = A.HasAny(src, C.Posters.Caps) ~= nil, canClaim = A.HasAny(src, C.Bounty.HunterCaps) ~= nil,
        canUnmask = A.Has(src, 'law.identify_alias'), max = C.Notoriety.Max,
    }
end

function A.NameOfCid(cid)
    local s = A.SrcOf(cid)
    if s then return A.Name(s) end
    return MySQL.scalar.await('SELECT name FROM rm_law_people WHERE cid = ?', { cid }) or '?'
end

A.Callback('board', function(src)
    if not A.HasAny(src, C.Board.Caps) then return false, 'no_capability' end
    A.Audit(src, 'board_view', {}, 0)
    return true, boardData(src)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Steckbrief drucken
---------------------------------------------------------------------------
A.Callback('poster', function(src, refArg)
    local ref = RM.V.Str(refArg, 64, '^[%w_%-:%.]+$')
    if not ref then return false, 'invalid_input' end
    if not A.HasAny(src, C.Posters.Caps) then return false, 'no_capability' end
    local okCd = RM.Cooldown(src, 'alias:poster', C.Posters.CooldownSeconds * 1000)
    if not okCd then return false, 'cooldown' end
    local r = A.Row(ref)
    if not r or (r.notoriety < C.Notoriety.BoardMin and r.escrow <= 0) then return false, 'not_found' end
    local name = r.revealed and A.NameOfCid(ref) or nil
    local region = A.RegionLabel(AL.TopRegion(r.regions) or r.last_region)
    local okD = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Posters.Item, {
        type = 'wanted_poster', holder_cid = '', holder = r.alias, issuer = A.Name(src), issuer_job = 'law',
        data = { alias = r.alias:sub(1, 48), bounty = r.escrow, region = region:sub(1, 32), name = name and name:sub(1, 48) or '' },
    }, { label = ('Steckbrief: %s'):format(r.alias), description = ('GESUCHT: "%s"%s. Kopfgeld %s. Zuletzt in %s.'):format(r.alias,
        name and (' alias ' .. name) or '', A.Money(r.escrow), region) })
    if not okD then
        RM.ResetCooldown(src, 'alias:poster')
        return false, 'cannot_carry'
    end
    A.Audit(src, 'poster_print', { alias = r.alias }, 0)
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ausliefern (Kopfgeldjaeger; gefesselte Person in einer Dienststelle)
---------------------------------------------------------------------------
A.Callback('claim', function(src, targetArg)
    local target = RM.V.ServerId(targetArg)
    if not target or target == src then return false, 'invalid_target' end
    local cap = A.HasAny(src, C.Bounty.HunterCaps)
    if not cap then return false, 'no_capability' end
    if not RM.SafeExport('rm_law', 'InStation', nil, src, C.Bounty.StationRadius) then return false, 'not_at_station' end
    if not RM.ArePlayersNear(src, target, C.Bounty.HandoverRadius + 1.0) then return false, 'target_too_far' end
    if not A.IsCuffed(target) then return false, 'target_not_restrained' end
    local la, lb = A.License(src), A.License(target)
    if not la or la == lb then
        A.Audit(src, 'claim_self', { target = target }, 3)
        return false, 'self_claim'
    end
    local tcid = A.Cid(target)
    local station = RM.SafeExport('rm_law', 'InStation', nil, src, C.Bounty.StationRadius)
    return RM.WithLock('alias:' .. tcid, function()
        local r = A.Row(tcid)
        if not r then return false, 'no_bounty' end
        local masked = A.Masked[target] ~= nil
        if not masked and not r.revealed then return false, 'not_identified' end
        if r.protect_until > now() then return false, 'recently_claimed' end
        if r.escrow <= 0 then return false, 'no_bounty' end
        local okU, whyU = A.Use(src, cap, { target = target, amount = r.escrow })
        if not okU then return false, whyU end
        local aff = MySQL.update.await('UPDATE rm_alias_bounties SET escrow = 0, paid_total = paid_total + ? WHERE cid = ? AND escrow = ?', { r.escrow, tcid, r.escrow })
        if (aff or 0) ~= 1 then return false, 'no_bounty' end
        local hcid = A.Cid(src)
        if not A.Payout(hcid, r.escrow, ('alias_bounty:%s'):format(r.alias):sub(1, 96)) then
            MySQL.update.await('UPDATE rm_alias_bounties SET escrow = ?, paid_total = paid_total - ? WHERE cid = ? AND escrow = 0', { r.escrow, r.escrow, tcid })
            return false, 'payout_failed'
        end
        local t = now()
        local nv = AL.AfterClaim(r.notoriety, C.Bounty.ClaimKeepPercent)
        MySQL.update.await('UPDATE rm_aliases SET notoriety = ?, protect_until = ?, last_decay_at = ? WHERE cid = ?',
            { nv, t + C.Bounty.ClaimProtectMinutes * 60, t, tcid })
        MySQL.insert('INSERT INTO rm_alias_claims (cid, alias, hunter_cid, hunter_name, amount, station) VALUES (?, ?, ?, ?, ?, ?)',
            { tcid, r.alias, hcid, A.Name(src):sub(1, 64), r.escrow, tostring(station or '') })
        if masked then A.SetMasked(target, nil) end
        A.Reveal(tcid, src, 'claimed')
        A.SyncBounty(tcid, nv)
        RM.SafeExport('rm_law', 'AddRecord', false, tcid, 'bounty', ('Als "%s" ausgeliefert, Kopfgeld %s'):format(r.alias, A.Money(r.escrow)),
            { hunter = hcid, amount = r.escrow }, '')
        RM.Notify(target, ('Du wurdest als "%s" ausgeliefert.'):format(r.alias), 'error', 8000)
        A.Audit(src, 'bounty_claim', { target = tcid, alias = r.alias, amount = r.escrow }, 1)
        return true, { alias = r.alias, amount = r.escrow }
    end)
end, { rate = 3, window = 10000 })
