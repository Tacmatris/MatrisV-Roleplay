--[[
    rm_justice_crime :: server/robbery.lua
    Laden- und Bankueberfaelle. Alles serverseitig:
      * Recht crime.rob_store / crime.rob_bank (Job-Creator, Tagesquote), Feuerwaffe in der Hand (ox_inventory, Laden).
      * Rivalitaetsquote: CheckActivityRule('store_robbery'|'bank_robbery', Beteiligte) – Beteiligte = Mitglieder desselben Berufs im Umkreis.
      * Sperre je Ziel per bedingtem UPDATE (kein Doppelstart, auch nicht parallel), Bank zusaetzlich serverweit.
      * Ladenbeute = neues Schwarzgeld, gedeckelt je Bande und Charakter und Tag; Bankbeute kommt aus der Bankreserve (kein Geld aus dem Nichts).
      * Alarm an das Gesetz sofort beim Start; Ruchlosigkeit ueber rm_aliases (maskiert) bzw. Fahndung (unmaskiert).
]]

local J = Justice
local C = Config
local JL = JusticeLogic
local R = C.Robbery
local BR = C.BankRobbery

local function now() return os.time() end
local FIREARMS = { 'WEAPON_REVOLVER_', 'WEAPON_PISTOL_', 'WEAPON_REPEATER_', 'WEAPON_RIFLE_', 'WEAPON_SNIPERRIFLE_', 'WEAPON_SHOTGUN_' }

-- Laufende Bankueberfaelle: [bankId] = { stage = 'fuse'|'open', job, cid, src, blowAt, openUntil, rounds, robberyId }
J.Heists = {}

local function armed(src)
    if not R.RequireWeapon then return true end
    local w = RM.SafeExport('ox_inventory', 'GetCurrentWeapon', nil, src)
    local name = type(w) == 'table' and type(w.name) == 'string' and w.name:upper() or nil
    if not name then return false end
    for _, p in ipairs(FIREARMS) do if name:sub(1, #p) == p then return true end end
    return false
end

local function crew(src, job, coords)
    local n = 0
    for _, p in ipairs(RM.GetPlayersInRadius(coords, R.CrewRadius) or {}) do
        if p == src or RM.SafeExport('rm_job_creator', 'IsMember', false, p, job) then n = n + 1 end
    end
    return math.max(1, n)
end

--- Ziel sperren (atomar). true = Sperre gesetzt.
local function claimTarget(id, seconds)
    local t = now()
    MySQL.insert.await('INSERT IGNORE INTO rm_crime_targets (id, last_at) VALUES (?, 0)', { id })
    local aff = MySQL.update.await('UPDATE rm_crime_targets SET last_at = ? WHERE id = ? AND last_at <= ?', { t, id, t - seconds })
    return (aff or 0) == 1
end
local function releaseTarget(id, at)
    MySQL.update.await('UPDATE rm_crime_targets SET last_at = 0 WHERE id = ? AND last_at = ?', { id, at })
end
local function targetLeft(id, seconds)
    local last = JL.Int(MySQL.scalar.await('SELECT last_at FROM rm_crime_targets WHERE id = ?', { id }))
    return math.max(0, last + seconds - now())
end

local function dayStart()
    local d = os.date('*t')
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

local function alarm(label, coords, text)
    J.NotifyLaw('Ueberfall: ' .. label, text, coords)
    RM.SafeExport('rm_core_bridge', 'Dispatch', false, 'law', {
        title = 'Ueberfall', message = ('%s - %s'):format(label, text), coords = coords, sprite = R.AlarmSprite, seconds = 300,
    })
end

local function nearest(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    local r = C.InteractRadius + 1.0
    for id, s in pairs(C.Stores) do if #(pc - s.coords) <= r then return 'store', id, s end end
    for id, b in pairs(C.Banks) do if #(pc - b.vault) <= r + 1.0 then return 'bank', id, b end end
    return nil
end

local function giveDirty(src, dollars, why)
    if dollars <= 0 then return true end
    local ok = RM.Bridge.AddItem(src, R.DirtyItem, dollars, nil, nil, why)
    return ok == true or (type(ok) == 'table')
end

---------------------------------------------------------------------------
-- Laden
---------------------------------------------------------------------------
local function robStore(src, id, s)
    local okHas, whyHas, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, 'crime.rob_store', {})
    if not okHas then return false, whyHas or 'no_capability' end
    if not armed(src) then return false, 'need_weapon' end
    if J.Count(src, C.StoreTools.Lockpick) < 1 then return false, 'need_lockpick' end
    local cd = s.cooldownMinutes * 60
    local left = targetLeft('store:' .. id, cd)
    if left > 0 then return false, 'target_cooldown', { left = left } end
    local cid = J.Cid(src)
    local job = (type(sum) == 'table' and sum.job) or J.CriminalJob(src) or ''
    local participants = crew(src, job, s.coords)
    local okRule, whyRule, info = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, 'store_robbery', participants)
    if not okRule then return false, whyRule, info end
    -- Tagesdeckel
    local t0 = dayStart()
    local gangUsed = job ~= '' and JL.Int(MySQL.scalar.await("SELECT COALESCE(SUM(payout),0) FROM rm_crime_robberies WHERE kind = 'store' AND job = ? AND created_at >= ?", { job, t0 })) or 0
    local charUsed = JL.Int(MySQL.scalar.await("SELECT COALESCE(SUM(payout),0) FROM rm_crime_robberies WHERE kind = 'store' AND cid = ? AND created_at >= ?", { cid, t0 }))
    local gangLeft, charLeft = R.GangDailyCap - gangUsed, R.CharDailyCap - charUsed
    if gangLeft <= 0 or charLeft <= 0 then return false, 'daily_cap' end
    -- Ziel atomar sperren (parallel nur einer), dann Quote verbrauchen
    if not claimTarget('store:' .. id, cd) then return false, 'target_cooldown' end
    local claimedAt = now()
    local okU, whyU = J.Use(src, 'crime.rob_store', {})
    if not okU then
        releaseTarget('store:' .. id, claimedAt)
        return false, whyU
    end
    -- Schloss knacken
    local passed = RM.SafeExport('rm_job_creator', 'StartSkillCheck', false, src, C.StoreTools.Skill)
    if not passed then
        if math.random() < C.StoreTools.BreakChance then RM.Bridge.RemoveItem(src, C.StoreTools.Lockpick, 1, nil, nil, 'lockpick_broken') end
        releaseTarget('store:' .. id, claimedAt)
        return false, 'lockpick_failed'
    end
    local rid = MySQL.insert.await("INSERT INTO rm_crime_robberies (kind, target, cid, job, status, created_at) VALUES ('store', ?, ?, ?, 'started', ?)",
        { id, cid, job, now() })
    alarm(s.label, s.coords, 'Die Kasse wird ausgeraubt!')
    J.Notoriety(src, 'store_robbery', s.coords)
    local okT, whyT = J.Timed(src, { seconds = s.seconds, label = 'Kasse ausraeumen', anim = C.Scenarios.loot,
        check = function() return RM.IsNear(src, s.coords, C.InteractRadius + 2.0), 'moved' end })
    if not okT then
        MySQL.update.await("UPDATE rm_crime_robberies SET status = 'aborted' WHERE id = ?", { rid })
        J.Audit(src, 'store_robbery_aborted', { store = id, why = whyT }, 1)
        return false, whyT
    end
    local loot = JL.StoreLoot(math.random(), s.payout, gangLeft, charLeft)
    if not giveDirty(src, loot, 'store_robbery:' .. id) then
        MySQL.update.await("UPDATE rm_crime_robberies SET status = 'no_space' WHERE id = ?", { rid })
        return false, 'cannot_carry'
    end
    MySQL.update.await("UPDATE rm_crime_robberies SET status = 'done', payout = ? WHERE id = ?", { loot, rid })
    J.Audit(src, 'store_robbery', { store = id, loot = loot, job = job, participants = participants }, 2)
    return true, { kind = 'store', loot = loot, label = s.label }
end

---------------------------------------------------------------------------
-- Bank: Sprengen
---------------------------------------------------------------------------
local function blast(bankId)
    local h = J.Heists[bankId]
    local b = C.Banks[bankId]
    if not h or h.stage ~= 'fuse' or not b then return end
    h.stage = 'open'
    h.openUntil = now() + BR.OpenMinutes * 60
    -- Explosion als Effekt: der Sprengende (oder wer am naechsten steht) erzeugt sie, damit sie nur einmal entsteht
    local by = (h.src and GetPlayerName(h.src)) and h.src or nil
    if not by then
        local near = RM.GetPlayersInRadius(b.vault, 60.0) or {}
        by = near[1]
    end
    if by then TriggerClientEvent(GetCurrentResourceName() .. ':blast', by, b.vault, BR.BlastRadius) end
    J.NotifyLaw('Explosion: ' .. b.label, 'Der Tresor wurde gesprengt!', b.vault)
    for _, p in ipairs(RM.GetPlayersInRadius(b.vault, 40.0) or {}) do RM.Notify(p, 'Der Tresor ist offen!', 'warning', 6000) end
end

local function plantSetup(src, id, b)
    if not RM.IsStarted('rm_banking') then return false, 'bank_unavailable' end
    local okHas, whyHas, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, 'crime.rob_bank', {})
    if not okHas then return false, whyHas or 'no_capability' end
    if J.Count(src, BR.Charge) < 1 or J.Count(src, BR.Detonator) < 1 then return false, 'need_dynamite' end
    if next(J.Heists) then return false, 'heist_running' end
    local cdBank, cdGlobal = BR.CooldownHours * 3600, BR.GlobalCooldownMinutes * 60
    local leftB = targetLeft('bank:' .. id, cdBank)
    if leftB > 0 then return false, 'target_cooldown', { left = leftB } end
    local leftG = targetLeft('bank:global', cdGlobal)
    if leftG > 0 then return false, 'global_cooldown', { left = leftG } end
    local reserve = JL.Int(RM.SafeExport('rm_banking', 'GetReserve', 0))
    if JL.BankLoot(reserve, BR.LootPercent, BR.LootCap) <= 0 then return false, 'vault_empty' end
    local job = (type(sum) == 'table' and sum.job) or J.CriminalJob(src) or ''
    local participants = crew(src, job, b.vault)
    local okRule, whyRule, info = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, 'bank_robbery', participants)
    if not okRule then return false, whyRule, info end
    if not claimTarget('bank:global', cdGlobal) then return false, 'global_cooldown' end
    local gAt = now()
    if not claimTarget('bank:' .. id, cdBank) then
        releaseTarget('bank:global', gAt)
        return false, 'target_cooldown'
    end
    local bAt = now()
    local okU, whyU = J.Use(src, 'crime.rob_bank', {})
    if not okU then
        releaseTarget('bank:' .. id, bAt)
        releaseTarget('bank:global', gAt)
        return false, whyU
    end
    J.Heists[id] = { stage = 'planting', job = job, cid = J.Cid(src), src = src }
    return true, { gAt = gAt, bAt = bAt, job = job, participants = participants }
end

local function plantBank(src, id, b)
    local ok, st, info = RM.WithLock('crime:bank', plantSetup, src, id, b)
    if not ok then return false, st, info end
    alarm(b.label, b.vault, 'Ueberfall auf die Bank!')
    J.Notoriety(src, 'bank_robbery', b.vault)
    local okT, whyT = J.Timed(src, { seconds = BR.PlantSeconds, label = 'Dynamit anbringen', anim = C.Scenarios.plant })
    if okT and not RM.Bridge.RemoveItem(src, BR.Charge, 1, nil, nil, 'bank_robbery:' .. id) then okT, whyT = false, 'need_dynamite' end
    if not okT then
        J.Heists[id] = nil
        -- Sperren bleiben bestehen (der Alarm ist ausgeloest), ausser der Sprengsatz fehlte
        if whyT == 'need_dynamite' then releaseTarget('bank:' .. id, st.bAt) releaseTarget('bank:global', st.gAt) end
        return false, whyT
    end
    local rid = MySQL.insert.await("INSERT INTO rm_crime_robberies (kind, target, cid, job, status, created_at) VALUES ('bank', ?, ?, ?, 'started', ?)",
        { id, J.Cid(src), st.job, now() })
    local h = J.Heists[id]
    h.stage, h.blowAt, h.rounds, h.robberyId, h.paid = 'fuse', now() + BR.FuseSeconds, BR.LootRounds, rid, 0
    TriggerClientEvent(GetCurrentResourceName() .. ':fuse', -1, id, b.vault, BR.FuseSeconds)
    J.Audit(src, 'bank_plant', { bank = id, job = st.job, participants = st.participants }, 2)
    return true, { kind = 'bank_fuse', seconds = BR.FuseSeconds, label = b.label }
end

local function lootBank(src, id, b, h)
    if h.stage ~= 'open' then return false, h.stage == 'fuse' and 'fuse_burning' or 'heist_running' end
    if h.rounds <= 0 then return false, 'vault_emptied' end
    local cid = J.Cid(src)
    if cid ~= h.cid and not (h.job ~= '' and RM.SafeExport('rm_job_creator', 'IsMember', false, src, h.job)) then return false, 'not_your_heist' end
    if J.Busy[src] then return false, 'busy' end
    h.rounds = h.rounds - 1 -- vor der Arbeit reservieren: parallele Beutezuege koennen das Limit nicht ueberschreiten
    local okT, whyT = J.Timed(src, { seconds = BR.LootSeconds, label = 'Tresor ausraeumen', anim = C.Scenarios.loot,
        check = function() return J.Heists[id] == h and now() <= h.openUntil, 'vault_closed' end })
    if not okT then
        if J.Heists[id] == h then h.rounds = h.rounds + 1 end
        return false, whyT
    end
    local amount = JL.BankLoot(RM.SafeExport('rm_banking', 'GetReserve', 0), BR.LootPercent, BR.LootCap)
    if amount <= 0 then return false, 'vault_empty' end
    local okR, got = RM.SafeExport('rm_banking', 'TakeReserve', false, amount, 'bank_robbery:' .. id)
    if not okR then return false, 'vault_empty' end
    got = JL.Int(got)
    local dollars = math.floor(got / 100)
    if not giveDirty(src, dollars, 'bank_robbery:' .. id) then
        RM.SafeExport('rm_banking', 'AddReserve', false, got, 'bank_robbery_revert:' .. id)
        h.rounds = h.rounds + 1
        return false, 'cannot_carry'
    end
    h.paid = h.paid + dollars
    MySQL.update.await("UPDATE rm_crime_robberies SET status = ?, payout = ? WHERE id = ?", { h.rounds > 0 and 'open' or 'done', h.paid, h.robberyId })
    J.Audit(src, 'bank_loot', { bank = id, dollars = dollars, left = h.rounds }, 2)
    return true, { kind = 'bank_loot', loot = dollars, left = h.rounds, label = b.label }
end

J.On('tick', function(t)
    for id, h in pairs(J.Heists) do
        if h.stage == 'fuse' and h.blowAt and t >= h.blowAt then blast(id)
        elseif h.stage == 'open' and (t > h.openUntil or h.rounds <= 0) then
            J.Heists[id] = nil
            if h.robberyId then MySQL.update.await("UPDATE rm_crime_robberies SET status = 'done' WHERE id = ? AND status <> 'done'", { h.robberyId }) end
            TriggerClientEvent(GetCurrentResourceName() .. ':vaultClosed', -1, id)
        end
    end
end)

J.On('dropped', function(src)
    for _, h in pairs(J.Heists) do if h.src == src then h.src = nil end end
end)

---------------------------------------------------------------------------
-- Ein Befehl fuer alles: /ueberfall am Ziel
---------------------------------------------------------------------------
J.Callback('rob', function(src)
    if RM.SafeExport('rm_law', 'IsCuffed', false, src) then return false, 'cuffed' end
    if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then return false, 'dead' end
    local kind, id, t = nearest(src)
    if not kind then return false, 'no_target' end
    if kind == 'store' then return robStore(src, id, t) end
    local h = J.Heists[id]
    if h and (h.stage == 'open' or h.stage == 'fuse') then return lootBank(src, id, t, h) end
    if h then return false, 'heist_running' end
    return plantBank(src, id, t)
end, { rate = 2, window = 10000 })
