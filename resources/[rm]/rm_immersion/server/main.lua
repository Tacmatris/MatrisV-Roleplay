--[[
    rm_immersion :: server/main.lua
    Kern: Profile (Beschreibung, Hygiene, Auskuehlung), Bekanntschaften, Chat-Aktionen, Wuerfel/Muenze, Ansehen,
    Paar-Emotes mit Zustimmung, Exports.

    Namen: Der Server entscheidet, welchen Namen ein Betrachter sieht (eigener Name, gespeicherte Vorstellung,
    "Maskierte Person" bei rm_aliases-Maske, sonst "Fremde Person"). Der Client bekommt nie fremde Charakter-IDs.
]]

Immersion = { Ready = false, Busy = {}, Profiles = {}, Known = {}, Env = {} }
local I = Immersion
local C = Config
local L = ImmersionLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function I.Audit(src, action, data, sev) RM.Audit(src, 'immersion', action, data, sev or 0) end
function I.Cid(src) return src and RM.GetCid(src) or nil end
function I.CharName(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function I.Masked(src) return RM.IsStarted('rm_aliases') and RM.SafeExport('rm_aliases', 'IsMasked', false, src) == true end
function I.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function I.ItemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return type(d) == 'table' and d.label or item
end

function I.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

function I.Timed(src, seconds, label, anim, check)
    if I.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    I.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if check then
            local okC, whyC = check()
            if not okC then ok, why = false, whyC or 'interrupted' break end
        end
    end
    I.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

function I.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not I.Ready then return false, 'not_ready' end
        if not I.Cid(src) then return false, 'not_loaded' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

I.Callback('cancel', function(src)
    local job = I.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Profile (Cache je cid, gespeichert bei Aenderung/Abmeldung und alle 5 Minuten)
---------------------------------------------------------------------------
function I.Profile(cid)
    if not cid then return nil end
    local p = I.Profiles[cid]
    if p then return p end
    local r = MySQL.single.await('SELECT * FROM rm_immersion_profile WHERE cid = ?', { cid })
    p = {
        description = r and r.description or nil, hygiene = r and tonumber(r.hygiene) or C.Hygiene.Start,
        cold = r and tonumber(r.cold) or 0, soapAt = r and L.Int(r.soap_at) or 0, dirty = not r, warnedAt = 0,
    }
    I.Profiles[cid] = p
    return p
end

function I.SaveProfile(cid)
    local p = I.Profiles[cid]
    if not p or not p.dirty then return end
    p.dirty = false
    MySQL.insert([[INSERT INTO rm_immersion_profile (cid, description, hygiene, cold, soap_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE description = VALUES(description), hygiene = VALUES(hygiene), cold = VALUES(cold), soap_at = VALUES(soap_at), updated_at = VALUES(updated_at)]],
        { cid, p.description, math.floor(p.hygiene * 10 + 0.5) / 10, math.floor(p.cold * 10 + 0.5) / 10, p.soapAt, now() })
end

--- Zustand als State-Bag (nur bei Aenderung): Hygiene-Stufe und "friert"
function I.PublishState(src, p)
    local lv = L.HygieneLevel(p.hygiene, C.Hygiene.Levels).key
    local cold = p.cold >= C.Cold.WarnAt
    if p.pubLevel ~= lv then
        p.pubLevel = lv
        RM.SafeExport('rm_core_bridge', 'SetPlayerState', false, src, 'rm_hygiene', lv)
    end
    if p.pubCold ~= cold then
        p.pubCold = cold
        RM.SafeExport('rm_core_bridge', 'SetPlayerState', false, src, 'rm_cold', cold)
    end
end

function I.SetHygiene(src, value, reason)
    local cid = I.Cid(src)
    local p = I.Profile(cid)
    if not p then return false end
    p.hygiene = L.Clamp(value, 0, 100)
    p.dirty = true
    I.PublishState(src, p)
    if reason then I.SaveProfile(cid) end
    return true
end

---------------------------------------------------------------------------
-- Bekanntschaften
---------------------------------------------------------------------------
function I.KnownOf(cid)
    if not cid then return {} end
    local k = I.Known[cid]
    if k then return k end
    k = {}
    for _, r in ipairs(MySQL.query.await('SELECT known_cid, name FROM rm_immersion_known WHERE knower_cid = ?', { cid }) or {}) do k[r.known_cid] = r.name end
    I.Known[cid] = k
    return k
end

--- Name von target aus Sicht von viewer
function I.DisplayName(viewer, target)
    if viewer == target then return I.CharName(target) end
    local vc, tc = I.Cid(viewer), I.Cid(target)
    return L.DisplayName(false, nil, I.Masked(target), vc and tc and I.KnownOf(vc)[tc] or nil, C.Acquaintance)
end

I.Callback('introduce', function(src, target, name)
    target = RM.V.ServerId(target)
    if not target or target == src or not RM.IsPlayerLoaded(target) then return false, 'invalid_target' end
    if not RM.ArePlayersNear(src, target, C.Acquaintance.Radius + 0.5) then return false, 'target_too_far' end
    if I.Masked(src) then return false, 'masked' end
    if not RM.Cooldown(src, 'imm_intro:' .. target, 30000) then return false, 'cooldown' end
    local real = I.CharName(src)
    if type(name) == 'string' and name ~= '' then
        if not C.Acquaintance.AllowAnyName then return false, 'name_not_allowed' end
        name = L.ValidName(name, C.Acquaintance.MaxNameLength)
        if not name then return false, 'invalid_name' end
    else
        name = real
    end
    local kc, sc = I.Cid(target), I.Cid(src)
    local known = I.KnownOf(kc)
    if not known[sc] and RM.TableSize(known) >= C.Acquaintance.MaxKnown then
        MySQL.update.await('DELETE FROM rm_immersion_known WHERE knower_cid = ? ORDER BY updated_at ASC LIMIT 1', { kc })
        I.Known[kc] = nil
        known = I.KnownOf(kc)
    end
    MySQL.insert.await('INSERT INTO rm_immersion_known (knower_cid, known_cid, name, updated_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name), updated_at = VALUES(updated_at)',
        { kc, sc, name, now() })
    known[sc] = name
    I.Audit(src, 'introduce', { to = kc, name = name, real = name == real })
    RM.Notify(target, ('Die Person vor Euch stellt sich vor: %s'):format(name), 'info', 8000)
    TriggerClientEvent(RES .. ':say', target, { from = src, kind = 'intro', text = ('stellt sich vor: %s'):format(name), name = name })
    return true, { name = name }
end, { rate = 4, window = 10000 })

I.Callback('acquaintances', function(src)
    local cid = I.Cid(src)
    local online = {}
    for _, p in ipairs(GetPlayers()) do
        local c = I.Cid(tonumber(p))
        if c then online[c] = true end
    end
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT id, known_cid, name, updated_at FROM rm_immersion_known WHERE knower_cid = ? ORDER BY name LIMIT 500', { cid }) or {}) do
        out[#out + 1] = { id = r.id, name = r.name, online = online[r.known_cid] == true, since = L.Int(r.updated_at) }
    end
    return true, out
end, { rate = 4, window = 10000 })

I.Callback('forget', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = I.Cid(src)
    local n = MySQL.update.await('DELETE FROM rm_immersion_known WHERE id = ? AND knower_cid = ?', { id, cid })
    if n ~= 1 then return false, 'unknown_entry' end
    I.Known[cid] = nil
    return true, {}
end, { rate = 6, window = 10000 })

--- Namen ueber Koepfen (nur auf Abruf): Spieler im Umkreis mit dem Namen aus Sicht des Fragenden
I.Callback('names', function(src)
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(RM.GetCoords(src), C.Acquaintance.NamesRadius, src)) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = I.DisplayName(src, id) } end
    end
    return true, { list = out, seconds = C.Acquaintance.NamesSeconds }
end, { rate = 4, window = 10000 })

I.Callback('nearby', function(src)
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(RM.GetCoords(src), C.PairRadius, src)) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = I.DisplayName(src, id) } end
    end
    return true, out
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Chat-Aktionen: /me /do /wuerfeln /muenze (Server verteilt im Radius und wuerfelt)
---------------------------------------------------------------------------
local function broadcast(src, kind, text, radius)
    local pos = RM.GetCoords(src)
    if not pos then return 0 end
    local list = RM.GetPlayersInRadius(pos, radius, nil)
    for _, r in ipairs(list) do
        TriggerClientEvent(RES .. ':say', r, { from = src, kind = kind, text = text, name = I.DisplayName(r, src) })
    end
    return #list
end

I.Callback('say', function(src, kind, text)
    if kind ~= 'me' and kind ~= 'do' then return false, 'invalid_input' end
    text = L.CleanText(text, C.Chat.MaxLength)
    if not text then return false, 'empty_text' end
    if not RM.Cooldown(src, 'imm_say', C.Chat.CooldownMs) then return false, 'cooldown' end
    broadcast(src, kind, text, C.Chat.Radius[kind])
    I.Audit(src, 'say_' .. kind, { text = text })
    return true
end, { rate = 8, window = 10000 })

I.Callback('dice', function(src, spec)
    local n, sides = L.ParseDice(spec, C.Chat.MaxDice, C.Chat.MaxSides)
    if not n then return false, 'invalid_dice' end
    if not RM.Cooldown(src, 'imm_dice', C.Chat.CooldownMs) then return false, 'cooldown' end
    local list, sum = L.RollDice(n, sides, math.random)
    local text = n == 1 and ('wuerfelt (W%d): %d'):format(sides, sum)
        or ('wuerfelt %dW%d: %s = %d'):format(n, sides, table.concat(list, ' + '), sum)
    broadcast(src, 'dice', text, C.Chat.Radius.dice)
    I.Audit(src, 'dice', { n = n, sides = sides, sum = sum })
    return true, { rolls = list, sum = sum }
end, { rate = 6, window = 10000 })

I.Callback('coin', function(src)
    if not RM.Cooldown(src, 'imm_coin', C.Chat.CooldownMs) then return false, 'cooldown' end
    local side = math.random(1, 2) == 1 and 'Kopf' or 'Zahl'
    broadcast(src, 'coin', ('wirft eine Muenze: %s'):format(side), C.Chat.Radius.coin)
    I.Audit(src, 'coin', { side = side })
    return true, { side = side }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Beschreibung & Ansehen
---------------------------------------------------------------------------
I.Callback('setDescription', function(src, text)
    local cid = I.Cid(src)
    local p = I.Profile(cid)
    if text == false or text == '' then
        p.description = nil
    else
        local t = L.CleanText(text, C.Profile.MaxLength)
        if not t then return false, 'invalid_input' end
        p.description = t
    end
    p.dirty = true
    I.SaveProfile(cid)
    return true, { description = p.description }
end, { rate = 4, window = 10000 })

I.Callback('look', function(src)
    local pos = RM.GetCoords(src)
    if not pos then return false, 'not_loaded' end
    local best, bestD
    for _, id in ipairs(RM.GetPlayersInRadius(pos, C.Profile.LookRadius, src)) do
        local c = RM.GetCoords(id)
        local d = c and #(pos - c)
        if d and RM.IsPlayerLoaded(id) and (not bestD or d < bestD) then best, bestD = id, d end
    end
    if not best then return false, 'nobody_near' end
    local tc = I.Cid(best)
    local p = I.Profile(tc)
    local lv = L.HygieneLevel(p.hygiene, C.Hygiene.Levels)
    local injured = false
    if RM.IsStarted('rm_doctor') then
        local inj = RM.SafeExport('rm_doctor', 'GetInjuries', nil, best)
        injured = type(inj) == 'table' and next(inj) ~= nil
    end
    return true, {
        name = I.DisplayName(src, best), masked = I.Masked(best), description = p.description,
        hygiene = lv.label, hygieneKey = lv.key, cold = p.cold >= C.Cold.WarnAt, injured = injured,
        dead = RM.SafeExport('rm_core_bridge', 'IsDead', false, best) == true,
    }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Paar-Emotes (Server vermittelt die Zustimmung)
---------------------------------------------------------------------------
local PAIR = {}
for _, e in ipairs(C.PairEmotes) do PAIR[e.key] = e end

I.Callback('pair', function(src, target, key)
    local e = type(key) == 'string' and PAIR[key]
    target = RM.V.ServerId(target)
    if not e or not target or target == src or not RM.IsPlayerLoaded(target) then return false, 'invalid_input' end
    if not RM.ArePlayersNear(src, target, C.PairRadius + 0.5) then return false, 'target_too_far' end
    if not RM.Cooldown(src, 'imm_pair', 8000) then return false, 'cooldown' end
    if not I.Ask(target, e.label, ('%s moechte: %s'):format(I.DisplayName(target, src), e.label), 'Gern', 'Lieber nicht') then return false, 'declined' end
    if not RM.ArePlayersNear(src, target, C.PairRadius + 1.0) then return false, 'target_too_far' end
    TriggerClientEvent(RES .. ':pair', src, { partner = target, role = 'a', key = e.key })
    TriggerClientEvent(RES .. ':pair', target, { partner = src, role = 'b', key = e.key })
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function I.View(src)
    local cid = I.Cid(src)
    local p = I.Profile(cid)
    local lv = L.HygieneLevel(p.hygiene, C.Hygiene.Levels)
    return {
        name = I.CharName(src), masked = I.Masked(src), description = p.description, maxDescription = C.Profile.MaxLength,
        hygiene = math.floor(p.hygiene + 0.5), hygieneLabel = lv.label, cold = math.floor(p.cold + 0.5), coldWarn = C.Cold.WarnAt, coldSick = C.Cold.SickAt,
        place = I.PlaceView and I.PlaceView(src) or nil,
    }
end

I.Callback('view', function(src) return true, I.View(src) end, { rate = 8, window = 10000 })

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_immersion: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_immersion.sql' }) then
        RM.Log('ERROR', 'rm_immersion: Migration fehlgeschlagen.')
        return
    end
    I.Ready = true
    RM.Log('INFO', 'rm_immersion bereit.')
end)

AddEventHandler('playerDropped', function()
    local src = source
    local job = I.Busy[src]
    if job then job.cancelled = true end
    I.Env[src] = nil
    local cid = I.Cid(src)
    if cid then
        I.SaveProfile(cid)
        I.Profiles[cid] = nil
        I.Known[cid] = nil
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for cid in pairs(I.Profiles) do I.SaveProfile(cid) end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Name, den viewer fuer target sieht
exports('GetDisplayName', function(viewer, target)
    viewer, target = tonumber(viewer), tonumber(target)
    if not I.Ready or not viewer or not target then return nil end
    return I.DisplayName(viewer, target)
end)
--- Hygiene -> Wert 0..100, Stufe (clean | dusty | dirty | filthy)
exports('GetHygiene', function(src)
    local p = I.Ready and I.Profile(I.Cid(tonumber(src)))
    if not p then return nil end
    return p.hygiene, L.HygieneLevel(p.hygiene, C.Hygiene.Levels).key
end)
--- Schmutz hinzufuegen (z. B. Jagd, Mine, Stall): amount 1..50
exports('AddDirt', function(src, amount)
    src = tonumber(src)
    amount = RM.V.Num(amount, 0.1, 50)
    local p = I.Ready and src and amount and I.Profile(I.Cid(src))
    if not p then return false end
    return I.SetHygiene(src, p.hygiene - amount)
end)
exports('IsReady', function() return I.Ready end)
