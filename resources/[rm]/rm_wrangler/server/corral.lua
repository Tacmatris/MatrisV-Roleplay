--[[
    rm_wrangler :: server/corral.lua
    Koppel-Uebersicht, Zureiten, Verkauf (Haendler / Stall-Betrieb), Uebernahme durch ein Mitglied, Freilassen.

    Geldfluss erst nach dem bedingten UPDATE (broken -> sold/kept); schlaegt danach etwas fehl, wird zurueckgebucht
    und der Status zurueckgesetzt. Preise rechnet der Server aus dem Wert in rm_stables (EstimateValue).
      * Haendler: Betrag in die Betriebskasse, gedeckelt je Betrieb und Verkaeufer (24 h, aus den Verkaufszeilen).
        Liegt ein Preis ueber der kleineren Kappe (sehr seltene Pferde), lehnt er immer ab ('too_valuable'): Stall oder Uebernahme.
      * Stall-Betrieb: fester Satz aus dessen Kasse (Reserve bleibt), Pferd landet im Stall-Bestand (rm_stables).
      * Uebernahme: Mitglied zahlt den festen Satz in die Betriebskasse, Pferd + Papiere auf seinen Namen.
]]

local V, C, L = Wrangler, Config, WranglerLogic
local B, SALE = C.Break, C.Sale
local DAY = 86400

local function now() return os.time() end

local function stableLabel(id)
    for _, s in ipairs(RM.SafeExport('rm_stables', 'GetStables', {}) or {}) do
        if s.id == id then return s.label end
    end
    return id
end

local function npcUsed(field, who)
    return L.Int(MySQL.scalar.await(('SELECT COALESCE(SUM(price), 0) FROM rm_wrangler_horses WHERE sold_to = ? AND %s = ? AND closed_at >= ?'):format(field),
        { 'npc', who, now() - DAY }))
end

local function horseOut(r)
    local value = V.Value(r.model, r.stats)
    local prices = L.Prices(value, SALE)
    local ready, left = L.SessionReady(r.last_session, now(), B.CooldownSec)
    return {
        id = r.id, model = r.model, breedLabel = V.BreedLabel(r.model), tier = r.tier, tierLabel = (C.Tiers[r.tier] or {}).label or r.tier,
        gender = r.gender, stats = r.stats, status = r.status, progress = r.progress, sessions = r.sessions,
        rest = ready and 0 or left, captorName = r.captor_name, capturedAt = L.Int(r.captured_at), value = value, prices = prices,
    }
end

--- Koppel-Daten fuer die NUI
function V.CorralData(src, corralId)
    local corral = C.Corrals[corralId]
    local cid = V.Cid(src)
    local rows = MySQL.query.await("SELECT * FROM rm_wrangler_horses WHERE corral = ? AND status IN ('corral','broken') ORDER BY id", { corralId }) or {}
    local horses = {}
    for _, r in ipairs(rows) do
        r.id = L.Int(r.id)
        r.stats = RM.JsonDecode(r.stats, {})
        r.progress, r.sessions, r.last_session = L.Int(r.progress), L.Int(r.sessions), L.Int(r.last_session)
        horses[#horses + 1] = horseOut(r)
    end
    local pc = RM.GetCoords(src)
    local data = {
        corral = { id = corralId, label = corral.label, max = C.CorralMax },
        horses = horses,
        onDuty = V.OnDuty(src, C.Job),
        canBreak = V.Has(src, B.Cap, { job = C.Job, coords = pc }),
        canCapture = V.Has(src, C.Capture.Cap, { job = C.Job, coords = pc }),
        npcLeftJob = L.CapLeft(npcUsed('job', C.Job), SALE.NpcDailyCapJob),
        npcLeftChar = L.CapLeft(npcUsed('seller_cid', cid), SALE.NpcDailyCapChar),
        npcMax = math.min(SALE.NpcDailyCapJob, SALE.NpcDailyCapChar),   -- teurere Pferde (sehr selten) nimmt der Haendler nie
        stablesEnabled = SALE.StablesEnabled and RM.IsStarted('rm_stables'),
        canOwnMore = RM.SafeExport('rm_stables', 'CanOwnMore', false, cid) == true,
        cash = tonumber(RM.Bridge.GetMoney(src, 'cash')) or 0,
        breakSeconds = B.Seconds,
    }
    local netId, l = V.LeadingOf(src)
    if netId then data.leading = { id = l.id, label = l.label, left = math.max(0, l.expires - now()) } end
    return data
end

local function requireCorral(src)
    local corralId, corral = V.CorralAt(src)
    if not corralId then return nil, nil, 'not_at_corral' end
    if not V.IsMember(src, C.Job) then return nil, nil, 'not_member' end
    return corralId, corral
end

--- Zeile laden und gegen Koppel/Status pruefen
local function rowFor(id, corralId, action)
    local r = V.GetRow(id)
    if not r or r.job ~= C.Job or r.corral ~= corralId then return nil, 'unknown_horse' end
    if not L.Allowed(action, r.status) then return nil, r.status == 'corral' and 'not_broken' or 'wrong_status' end
    return r
end

local function reopen(src, corralId) return true, V.CorralData(src, corralId) end

V.Callback('open', function(src)
    local corralId, _, why = requireCorral(src)
    if not corralId then return false, why end
    return reopen(src, corralId)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Zureiten
---------------------------------------------------------------------------
V.Callback('breakIn', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local corralId, _, why = requireCorral(src)
    if not corralId then return false, why end
    local okCap, capWhy = V.Use(src, B.Cap, { job = C.Job, coords = RM.GetCoords(src) })
    if not okCap then return false, capWhy or 'no_capability' end
    local r, rWhy = rowFor(id, corralId, 'breakIn')
    if not r then return false, rWhy end
    local ready = L.SessionReady(r.last_session, now(), B.CooldownSec)
    if not ready then return false, 'horse_tired' end
    -- Einheit sofort vormerken (bedingt), damit kein zweiter Zureiter parallel beginnt
    local claimed = MySQL.update.await("UPDATE rm_wrangler_horses SET last_session = ? WHERE id = ? AND status = 'corral' AND last_session = ?",
        { now(), id, r.last_session })
    if (claimed or 0) ~= 1 then return false, 'busy' end
    local label = V.BreedLabel(r.model)
    local okT, tWhy = V.Timed(src, { seconds = B.Seconds, label = ('Zureiten: %s'):format(label), anim = 'breaking' })
    if not okT then
        -- Abbruch kostet die Ruhezeit nicht
        MySQL.update.await("UPDATE rm_wrangler_horses SET last_session = ? WHERE id = ? AND status = 'corral'", { r.last_session, id })
        return false, tWhy
    end
    local tier = C.Tiers[r.tier] or C.Tiers.common
    local success = V.SkillCheck(src, tier.breaking)
    local fresh = V.GetRow(id)
    if not fresh or fresh.status ~= 'corral' then return false, 'wrong_status' end
    local progress, broken = L.BreakStep(fresh.progress, success, math.random(B.Gain[1], B.Gain[2]), B.FailGain)
    local n = MySQL.update.await("UPDATE rm_wrangler_horses SET progress = ?, sessions = sessions + 1, status = ? WHERE id = ? AND status = 'corral' AND progress = ?",
        { progress, broken and 'broken' or 'corral', id, fresh.progress })
    if (n or 0) ~= 1 then return false, 'busy' end
    V.Audit(src, 'break', { id = id, success = success, progress = progress })
    local ok, data = reopen(src, corralId)
    data.result = { success = success, progress = progress, broken = broken, label = label }
    return ok, data
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Verkauf an den Pferdehaendler (Betriebskasse)
---------------------------------------------------------------------------
V.Callback('sellNpc', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local corralId, corral, why = requireCorral(src)
    if not corralId then return false, why end
    local okCap, capWhy = V.Use(src, B.Cap, { job = C.Job, coords = RM.GetCoords(src) })
    if not okCap then return false, capWhy or 'no_capability' end
    local cid = V.Cid(src)
    return RM.WithLock('wrangler:npc:' .. C.Job, function()
        local r, rWhy = rowFor(id, corralId, 'sellNpc')
        if not r then return false, rWhy end
        local price = L.Prices(V.Value(r.model, r.stats), SALE).npc
        if price <= 0 then return false, 'no_value' end
        if price > math.min(SALE.NpcDailyCapJob, SALE.NpcDailyCapChar) then return false, 'too_valuable' end
        if price > L.CapLeft(npcUsed('job', C.Job), SALE.NpcDailyCapJob) or price > L.CapLeft(npcUsed('seller_cid', cid), SALE.NpcDailyCapChar) then
            return false, 'daily_cap'
        end
        local tax = V.TaxOf(corral.city, SALE.TaxKind, price)
        local n = MySQL.update.await([[UPDATE rm_wrangler_horses SET status = 'sold', sold_to = 'npc', seller_cid = ?, price = ?, tax = ?, closed_at = ?
            WHERE id = ? AND status = 'broken']], { cid, price, tax, now(), id })
        if (n or 0) ~= 1 then return false, 'wrong_status' end
        if not V.JobPut(C.Job, price - tax, 'npc_sale:' .. id) then
            MySQL.update.await("UPDATE rm_wrangler_horses SET status = 'broken', sold_to = NULL, seller_cid = NULL, price = 0, tax = 0, closed_at = 0 WHERE id = ? AND status = 'sold'", { id })
            return false, 'jobs_unavailable'
        end
        V.BookTax(corral.city, SALE.TaxKind, tax, 'wrangler_npc:' .. id)
        V.Audit(src, 'sell_npc', { id = id, price = price, tax = tax })
        local ok, data = reopen(src, corralId)
        data.result = { text = ('An den Pferdehaendler verkauft: %s, abzgl. Abgabe %s -> Betriebskasse.'):format(V.Money(price), V.Money(tax)) }
        return ok, data
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Verkauf an den Stall-Betrieb (Bestand in rm_stables)
---------------------------------------------------------------------------
V.Callback('sellStables', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not SALE.StablesEnabled or not RM.IsStarted('rm_stables') then return false, 'not_available' end
    local corralId, corral, why = requireCorral(src)
    if not corralId then return false, why end
    local okCap, capWhy = V.Use(src, B.Cap, { job = C.Job, coords = RM.GetCoords(src) })
    if not okCap then return false, capWhy or 'no_capability' end
    local cid = V.Cid(src)
    return RM.WithLock('wrangler:stables', function()
        local r, rWhy = rowFor(id, corralId, 'sellStables')
        if not r then return false, rWhy end
        local price = L.Prices(V.Value(r.model, r.stats), SALE).stables
        if price <= 0 then return false, 'no_value' end
        if V.JobFunds(SALE.StablesJob) - price < SALE.StablesReserve then return false, 'stables_no_funds' end
        local tax = V.TaxOf(corral.city, SALE.TaxKind, price)
        local n = MySQL.update.await([[UPDATE rm_wrangler_horses SET status = 'sold', sold_to = ?, seller_cid = ?, price = ?, tax = ?, closed_at = ?
            WHERE id = ? AND status = 'broken']], { SALE.StablesOwner, cid, price, tax, now(), id })
        if (n or 0) ~= 1 then return false, 'wrong_status' end
        local function revert()
            MySQL.update.await("UPDATE rm_wrangler_horses SET status = 'broken', sold_to = NULL, seller_cid = NULL, price = 0, tax = 0, closed_at = 0 WHERE id = ? AND status = 'sold'", { id })
        end
        local okTake, takeWhy = V.JobTake(SALE.StablesJob, price, 'wrangler_buy:' .. id)
        if not okTake then revert() return false, takeWhy == 'insufficient_job_funds' and 'stables_no_funds' or (takeWhy or 'stables_no_funds') end
        local horseId, cWhy = RM.SafeExport('rm_stables', 'CreateHorse', false, {
            owner_cid = SALE.StablesOwner, name = L.PickName(C.Names, math.random()), model = r.model, gender = r.gender, stats = r.stats,
            birth_at = now() - SALE.WildAgeDays * DAY, stable = corral.stable, origin = 'wild',
        })
        if not horseId then
            V.JobPut(SALE.StablesJob, price, 'wrangler_buy_refund:' .. id)
            revert()
            return false, cWhy or 'create_failed'
        end
        MySQL.update.await('UPDATE rm_wrangler_horses SET horse_id = ? WHERE id = ?', { horseId, id })
        if not V.JobPut(C.Job, price - tax, 'stables_sale:' .. id) then RM.Log('ERROR', 'rm_wrangler: Gutschrift Verkauf %d an den Stall fehlgeschlagen.', id) end
        V.BookTax(corral.city, SALE.TaxKind, tax, 'wrangler_stables:' .. id)
        V.Audit(src, 'sell_stables', { id = id, horse = horseId, price = price, tax = tax })
        local ok, data = reopen(src, corralId)
        data.result = { text = ('An den Stall verkauft: %s, abzgl. Abgabe %s -> Betriebskasse. Das Pferd steht im %s.'):format(
            V.Money(price), V.Money(tax), stableLabel(corral.stable)) }
        return ok, data
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Uebernahme durch ein Mitglied
---------------------------------------------------------------------------
V.Callback('keep', function(src, id, name)
    id = RM.V.Int(id, 1)
    name = RM.V.Text(name, 24)
    if not id or not name then return false, 'invalid_input' end
    local corralId, corral, why = requireCorral(src)
    if not corralId then return false, why end
    local okCap, capWhy = V.Use(src, B.Cap, { job = C.Job, coords = RM.GetCoords(src) })
    if not okCap then return false, capWhy or 'no_capability' end
    local cid = V.Cid(src)
    if RM.SafeExport('rm_stables', 'CanOwnMore', false, cid) ~= true then return false, 'horse_limit' end
    return RM.WithLock('wrangler:horse:' .. id, function()
        local r, rWhy = rowFor(id, corralId, 'keep')
        if not r then return false, rWhy end
        local price = L.Prices(V.Value(r.model, r.stats), SALE).keep
        if price <= 0 then return false, 'no_value' end
        local tax = V.TaxOf(corral.city, SALE.TaxKind, price)
        local n = MySQL.update.await([[UPDATE rm_wrangler_horses SET status = 'kept', sold_to = ?, seller_cid = ?, price = ?, tax = ?, closed_at = ?
            WHERE id = ? AND status = 'broken']], { cid, cid, price, tax, now(), id })
        if (n or 0) ~= 1 then return false, 'wrong_status' end
        local function revert()
            MySQL.update.await("UPDATE rm_wrangler_horses SET status = 'broken', sold_to = NULL, seller_cid = NULL, price = 0, tax = 0, closed_at = 0 WHERE id = ? AND status = 'kept'", { id })
        end
        local okPay, via = V.Pay(src, price, ('Wildpferd Nr. %d'):format(id))
        if not okPay then revert() return false, via or 'insufficient_funds' end
        local horseId, cWhy = RM.SafeExport('rm_stables', 'CreateHorse', false, {
            owner_cid = cid, name = name, model = r.model, gender = r.gender, stats = r.stats,
            birth_at = now() - SALE.WildAgeDays * DAY, stable = corral.stable, origin = 'wild',
        })
        if not horseId then
            V.Payout(cid, price, 'Wildpferd erstattet', via)
            revert()
            return false, cWhy or 'create_failed'
        end
        MySQL.update.await('UPDATE rm_wrangler_horses SET horse_id = ? WHERE id = ?', { horseId, id })
        if not V.JobPut(C.Job, price - tax, 'keep:' .. id) then RM.Log('ERROR', 'rm_wrangler: Gutschrift Uebernahme %d fehlgeschlagen.', id) end
        V.BookTax(corral.city, SALE.TaxKind, tax, 'wrangler_keep:' .. id)
        RM.SafeExport('rm_stables', 'IssuePapers', nil, horseId, src, SALE.Issuer)
        V.Audit(src, 'keep', { id = id, horse = horseId, price = price })
        local ok, data = reopen(src, corralId)
        data.result = { text = ('%s gehoert jetzt dir (%s). Es steht mit Papieren im %s.'):format(name, V.Money(price), stableLabel(corral.stable)) }
        return ok, data
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Freilassen
---------------------------------------------------------------------------
V.Callback('release', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local corralId, _, why = requireCorral(src)
    if not corralId then return false, why end
    local okCap, capWhy = V.Use(src, B.Cap, { job = C.Job, coords = RM.GetCoords(src) })
    if not okCap then return false, capWhy or 'no_capability' end
    local r, rWhy = rowFor(id, corralId, 'release')
    if not r then return false, rWhy end
    local n = MySQL.update.await("UPDATE rm_wrangler_horses SET status = 'released', closed_at = ? WHERE id = ? AND status IN ('corral','broken')", { now(), id })
    if (n or 0) ~= 1 then return false, 'wrong_status' end
    V.Audit(src, 'release', { id = id })
    local ok, data = reopen(src, corralId)
    data.result = { text = 'Das Pferd ist wieder frei.' }
    return ok, data
end, { rate = 3, window = 10000 })
