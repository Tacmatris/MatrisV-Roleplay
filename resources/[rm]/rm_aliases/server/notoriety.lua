--[[
    rm_aliases :: server/notoriety.lua
    Rufzeichen waehlen, Maske auf/ab, Taten verbuchen (Export AddNotoriety), Abbau, Demaskieren durch das Gesetz.
]]

local A = Aliases
local C = Config
local AL = AliasLogic

local function now() return os.time() end

---------------------------------------------------------------------------
-- Eigene Ansicht
---------------------------------------------------------------------------
function A.SelfData(src)
    local cid = A.Cid(src)
    local r = A.Row(cid)
    local t = now()
    local data = {
        hasAlias = r ~= nil, masked = A.Masked[src] ~= nil, hasMask = A.Count(src, C.Mask.Item) > 0, maskItem = C.Mask.Item,
        minLen = C.Alias.MinLength, maxLen = C.Alias.MaxLength, max = C.Notoriety.Max,
    }
    if r then
        local lv = AL.Level(r.notoriety, C.Notoriety.Levels)
        local regions = {}
        for k, v in pairs(r.regions) do regions[#regions + 1] = { key = k, label = A.RegionLabel(k), points = AL.Int(v) } end
        table.sort(regions, function(a, b) if a.points == b.points then return a.key < b.key end return a.points > b.points end)
        local wait = r.changed_at + C.Alias.ChangeCooldownDays * 86400 - t
        data.alias = r.alias
        data.notoriety = r.notoriety
        data.level = lv.label
        data.regions = regions
        data.bounty = r.escrow
        data.revealed = r.revealed
        data.canChange = r.notoriety == 0 and r.escrow == 0 and wait <= 0
        data.changeWaitDays = wait > 0 and math.ceil(wait / 86400) or 0
    else
        data.canChange = true
    end
    return data
end

A.Callback('open', function(src)
    return true, A.SelfData(src)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Rufzeichen waehlen / wechseln
---------------------------------------------------------------------------
A.Callback('setAlias', function(src, nameArg)
    local name, key = AL.CleanAlias(nameArg, C.Alias, C.Alias.Reserved)
    if not name then return false, key end
    if A.Masked[src] then return false, 'unmask_first' end
    local cid = A.Cid(src)
    return RM.WithLock('alias:' .. cid, function()
        local r = A.Row(cid)
        local t = now()
        if r then
            if r.alias_key == key then return false, 'same_alias' end
            if r.notoriety > 0 or r.escrow > 0 then return false, 'alias_hot' end
            if r.changed_at + C.Alias.ChangeCooldownDays * 86400 > t then return false, 'alias_cooldown' end
        end
        local taken = MySQL.scalar.await('SELECT cid FROM rm_aliases WHERE alias_key = ?', { key })
        if taken and taken ~= cid then return false, 'alias_taken' end
        local ok = pcall(MySQL.insert.await, [[INSERT INTO rm_aliases (cid, alias, alias_key, changed_at) VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE alias = VALUES(alias), alias_key = VALUES(alias_key), changed_at = VALUES(changed_at),
                revealed = 0, revealed_by = '', revealed_how = '', regions = '{}', last_region = '']], { cid, name, key, t })
        local now_ = A.Row(cid)
        if not ok or not now_ or now_.alias_key ~= key then return false, 'alias_taken' end
        A.Audit(src, 'alias_set', { alias = name, previous = r and r.alias or nil }, 0)
        return true, A.SelfData(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Maske
---------------------------------------------------------------------------
local function unmask(src, cid, reason)
    local m = A.Masked[src]
    if not m then return end
    A.SetMasked(src, nil)
    if reason ~= 'self' then return end
    -- vor Zeugen kurz nach einer Tat demaskiert -> enttarnt
    local r = A.Row(cid)
    if r and not r.revealed and r.last_crime_at > 0 and now() - r.last_crime_at <= C.Mask.WitnessMinutes * 60 then
        local pos = RM.GetCoords(src)
        local witness = pos and A.LawNear(pos, C.Mask.WitnessRadius)
        if witness then
            A.Reveal(cid, witness, 'witnessed')
            RM.Notify(witness, ('Du hast gesehen, wie %s die Maske abnahm: Das ist "%s"!'):format(A.Name(src), r.alias), 'warning', 10000)
            RM.Notify(src, 'Ein Gesetzeshueter hat dein Gesicht gesehen. Dein Rufzeichen ist enttarnt.', 'error', 10000)
        end
    end
end

A.Callback('mask', function(src, on)
    local cid = A.Cid(src)
    if on == true then
        if A.Masked[src] then return true, A.SelfData(src) end
        if A.IsCuffed(src) then return false, 'cuffed' end
        local r = A.Row(cid)
        if not r then return false, 'no_alias' end
        if A.Count(src, C.Mask.Item) < 1 then return false, 'no_mask' end
        A.SetMasked(src, { cid = cid, alias = r.alias, since = now() })
        A.Audit(src, 'mask_on', { alias = r.alias }, 0)
    else
        if not A.Masked[src] then return true, A.SelfData(src) end
        if A.IsCuffed(src) then return false, 'cuffed' end
        unmask(src, cid, 'self')
        A.Audit(src, 'mask_off', {}, 0)
    end
    return true, A.SelfData(src)
end, { rate = 4, window = 10000 })

-- Maske faellt, wenn das Halstuch weg ist (Durchsuchung, Ablegen)
CreateThread(function()
    while true do
        Wait(C.Mask.CheckSeconds * 1000)
        if A.Ready then
            for src, m in pairs(A.Masked) do
                if not GetPlayerName(src) then
                    A.Masked[src] = nil
                elseif A.Count(src, C.Mask.Item) < 1 then
                    A.SetMasked(src, nil)
                    RM.Notify(src, 'Ohne Halstuch bist du nicht mehr maskiert.', 'info')
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Taten verbuchen
---------------------------------------------------------------------------
--- who: Server-ID (bevorzugt) oder cid. Rueckgabe: { masked, alias, notoriety, points }
function A.AddNotoriety(who, points, kind, coords, sourceRes)
    local src = tonumber(who)
    local cid
    if src and GetPlayerName(src) then cid = A.Cid(src) else src = nil cid = type(who) == 'string' and who or nil end
    if not cid then return nil end
    if not src then src = A.SrcOf(cid) end
    kind = RM.V.Key(kind, 24) or 'other'
    local pts, label = AL.Points(kind, points, C.Notoriety.Kinds, C.Notoriety.MaxPerEvent)
    local pos = (coords and RM.V.Vec3(coords)) or (src and RM.GetCoords(src)) or nil
    local region = A.Region(pos)
    local m = src and A.Masked[src]
    local t = now()
    if not m then
        -- ohne Maske: Fahndung auf die Person
        local lvl = AL.WantedLevel(pts, C.Notoriety.WantedPerLevel, 5)
        RM.SafeExport('rm_law', 'AddWanted', false, cid, lvl, label, '')
        MySQL.insert('INSERT INTO rm_alias_events (cid, kind, points, region, masked, source) VALUES (?, ?, ?, ?, 0, ?)',
            { cid, kind, pts, region, sourceRes or '' })
        return { masked = false, points = pts }
    end
    return RM.WithLock('alias:' .. cid, function()
        local r = A.Row(cid)
        if not r then return { masked = false, points = pts } end
        local nv = AL.Add(r.notoriety, pts, C.Notoriety.Max)
        local regions = AL.AddRegion(r.regions, region, pts)
        MySQL.update.await([[UPDATE rm_aliases SET notoriety = ?, regions = ?, last_region = ?, last_seen_at = ?, last_crime_at = ?, last_decay_at = ?
            WHERE cid = ?]], { nv, RM.JsonEncode(regions), region, t, t, t, cid })
        MySQL.insert('INSERT INTO rm_alias_events (cid, alias, kind, points, region, masked, source) VALUES (?, ?, ?, ?, ?, 1, ?)',
            { cid, r.alias, kind, pts, region, sourceRes or '' })
        A.SyncBounty(cid, nv)
        if src then RM.Notify(src, ('"%s": %s (+%d Ruchlosigkeit).'):format(r.alias, label, pts), 'info', 5000) end
        return { masked = true, alias = r.alias, notoriety = nv, points = pts }
    end)
end

---------------------------------------------------------------------------
-- Abbau (nach Ruhephase), Treuhand nachfuehren
---------------------------------------------------------------------------
local lastDecay = 0
A.On('tick', function(t)
    if t - lastDecay < 600 then return end
    lastDecay = t
    local quiet = C.Notoriety.DecayQuietMinutes * 60
    local rows = MySQL.query.await('SELECT cid, notoriety, last_crime_at, last_decay_at FROM rm_aliases WHERE notoriety > 0 AND last_crime_at < ?',
        { t - quiet }) or {}
    for _, r in ipairs(rows) do
        local elapsed = t - math.max(AL.Int(r.last_decay_at), AL.Int(r.last_crime_at) + quiet)
        local nv = AL.Decay(r.notoriety, t - AL.Int(r.last_crime_at), elapsed, C.Notoriety.DecayPerHour, quiet)
        if nv ~= AL.Int(r.notoriety) then
            RM.WithLock('alias:' .. r.cid, function()
                local aff = MySQL.update.await('UPDATE rm_aliases SET notoriety = ?, last_decay_at = ? WHERE cid = ? AND notoriety = ?', { nv, t, r.cid, r.notoriety })
                if (aff or 0) == 1 then A.SyncBounty(r.cid, nv) end
            end)
        end
    end
end)

---------------------------------------------------------------------------
-- Demaskieren (Gesetz, gefesselte Person)
---------------------------------------------------------------------------
A.Callback('unmask', function(src, targetArg)
    local target = RM.V.ServerId(targetArg)
    if not target or target == src then return false, 'invalid_target' end
    if not A.Has(src, 'law.identify_alias', { target = target }) then return false, 'no_capability' end
    if not RM.ArePlayersNear(src, target, C.Unmask.Radius + 1.0) then return false, 'target_too_far' end
    local m = A.Masked[target]
    if not m then return false, 'not_masked' end
    if not A.IsCuffed(target) then return false, 'target_not_restrained' end
    local okT, whyT = A.Timed(src, { seconds = C.Unmask.Seconds, label = 'Maske abnehmen',
        check = function() return A.Masked[target] ~= nil and RM.ArePlayersNear(src, target, C.Unmask.Radius + 2.0), 'target_too_far' end })
    if not okT then return false, whyT end
    local okU, whyU = A.Use(src, 'law.identify_alias', { target = target })
    if not okU then return false, whyU end
    A.SetMasked(target, nil)
    local first = A.Reveal(m.cid, src, 'unmasked')
    RM.Notify(target, 'Man hat dir die Maske abgenommen. Dein Rufzeichen ist enttarnt.', 'error', 8000)
    A.Audit(src, 'unmask', { target = target, alias = m.alias }, 1)
    return true, { alias = m.alias, name = A.Name(target), first = first }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
exports('AddNotoriety', function(who, points, kind, coords) return A.Ready and A.AddNotoriety(who, points, kind, coords, GetInvokingResource()) or nil end)
exports('IsMasked', function(src) return A.Masked[tonumber(src) or -1] ~= nil end)
exports('PublicName', function(src) return A.PublicName(src) end)
exports('GetAlias', function(cid)
    local r = A.Ready and A.Row(cid)
    if not r then return nil end
    return { alias = r.alias, notoriety = r.notoriety, revealed = r.revealed, bounty = r.escrow, level = AL.Level(r.notoriety, C.Notoriety.Levels).label }
end)
exports('RevealAlias', function(cid, how) return A.Ready and A.Reveal(cid, nil, RM.V.Key(how, 24) or 'evidence') or false end)
