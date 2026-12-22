--[[
    rm_housing :: server/access.lua
    Einbruch (kit_lockpick, Aktivitaetsregel 'burglary'), Durchsuchung durch das Gesetz, Exports fuer andere Module.

    Einbruch:
      * nur bei bewohnten Immobilien, wahlweise nur wenn ein Bewohner im Spiel ist (kein Ausrauben Abwesender)
      * genug Gesetzeshueter im Dienst (CheckActivityRule 'burglary'), Sperre je Einbrecher und je Immobilie
      * Schloss knacken (StartSkillCheck, sonst Zufall), Dietrich kann brechen; Tuer bleibt kurz offen
      * Truhe aufbrechen dauert laenger; erst danach Zugriff aufs Lager (nur fuer den Einbrecher, auf Zeit)
      * Alarm mit Wahrscheinlichkeit -> Gesetz (NotifyLaw) und Bewohner
    Durchsuchung: law.search (Stufe) + Durchsuchungsbeschluss gegen Eigentuemer oder Bewohner, oder law.search_warrantless.
]]
local H = Housing
local C = Config
local L = HousingLogic
local B = C.Burglary

local propCooldown = {}

local function now() return os.time() end

local function residentOnline(row)
    local res = L.Resident(row)
    return res and H.SrcOf(res) ~= nil, res
end

local function alarm(id, src)
    local p = C.Properties[id]
    if RM.IsStarted('rm_law') then
        RM.SafeExport('rm_law', 'NotifyLaw', false, 'Einbruch', ('Einbruch gemeldet: %s (%s)'):format(p.label, H.CityLabel(p.city)), p.entrance)
    end
    local res = L.Resident(H.Rows[id])
    local s = res and H.SrcOf(res)
    if s and s ~= src then RM.Notify(s, ('Jemand bricht in "%s" ein!'):format(p.label), 'error', 12000) end
end

local function skill(src, difficulty)
    if RM.IsStarted('rm_job_creator') then
        return RM.SafeExport('rm_job_creator', 'StartSkillCheck', false, src, difficulty) == true
    end
    return math.random() < B.Chance
end

H.Callback('burgle', function(src)
    if not B.Enabled then return false, 'disabled' end
    local id = H.EntranceAt(src)
    if not id then return false, 'not_at_door' end
    local row = H.Rows[id]
    if not row.locked then return false, 'door_open' end
    if H.DoorAccess(src, id) then return false, 'have_key' end
    local online, resident = residentOnline(row)
    if not resident then return false, 'nobody_lives_here' end
    if B.RequireOccupantOnline and not online then return false, 'occupant_offline' end
    if H.Count(src, C.Items.Lockpick) < 1 then return false, 'need_lockpick' end
    if not RM.Cooldown(src, 'house_burgle', B.CooldownMinutes * 60000) then return false, 'cooldown' end
    local t = now()
    if (propCooldown[id] or 0) > t then
        RM.ResetCooldown(src, 'house_burgle')
        return false, 'target_cooldown'
    end
    local crew = #(RM.GetPlayersInRadius(RM.GetCoords(src), 25.0) or {})
    local okRule, whyRule, info = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, 'burglary', math.max(1, crew))
    if not okRule then
        RM.ResetCooldown(src, 'house_burgle')
        return false, whyRule or 'not_enough_law', info
    end
    propCooldown[id] = t + B.PropertyCooldownMinutes * 60
    local okT, whyT = H.Timed(src, B.Seconds, 'Schloss knacken', 'lockpick')
    if not okT then return false, whyT end
    if math.random() < B.AlarmChance then alarm(id, src) end
    H.Audit(src, 'burglary_attempt', { property = id, resident = resident }, 2)
    if not skill(src, 'medium') then
        if math.random() < B.PickBreakChance then RM.Bridge.RemoveItem(src, C.Items.Lockpick, 1, nil, nil, 'lockpick_broken') end
        return false, 'lockpick_failed'
    end
    H.Grant(id, src, 'burglar', B.OpenMinutes)
    H.OpenFor(id, B.OpenMinutes)
    H.Log(id, 'burglary', H.Cid(src), resident, 0, 'Tuer')
    if RM.IsStarted('rm_aliases') and B.Notoriety > 0 then
        RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, B.Notoriety, 'burglary', C.Properties[id].entrance)
    end
    return true, { label = H.Label(id), minutes = B.OpenMinutes }
end, { rate = 3, window = 10000 })

H.Callback('burgleStash', function(src)
    if not B.Enabled then return false, 'disabled' end
    local id = H.StorageAt(src)
    if not id then return false, 'not_at_storage' end
    local g = H.GrantOf(id, src)
    if g ~= 'burglar' and g ~= 'burglar_stash' then return false, 'break_in_first' end
    if g == 'burglar_stash' then return false, 'already_open' end
    if H.Count(src, C.Items.Lockpick) < 1 then return false, 'need_lockpick' end
    local okT, whyT = H.Timed(src, B.StashSeconds, 'Truhe aufbrechen', 'lockpick')
    if not okT then return false, whyT end
    if H.GrantOf(id, src) ~= 'burglar' then return false, 'too_late' end
    if not skill(src, 'hard') and math.random() >= B.StashChance then
        if math.random() < B.PickBreakChance then RM.Bridge.RemoveItem(src, C.Items.Lockpick, 1, nil, nil, 'lockpick_broken') end
        if math.random() < B.AlarmChance then alarm(id, src) end
        return false, 'lockpick_failed'
    end
    H.Grant(id, src, 'burglar_stash', 3)
    H.Log(id, 'burglary', H.Cid(src), L.Resident(H.Rows[id]), 0, 'Truhe')
    H.Audit(src, 'burglary_stash', { property = id }, 2)
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Durchsuchung
---------------------------------------------------------------------------
local function lawSearch(src, id, token)
    local row = H.Rows[id]
    if not RM.IsNear(src, C.Properties[id].entrance, C.Radius.Entrance + 1.0) then return false, 'not_at_door' end
    local targets = {}
    if row.owner_cid ~= '' then targets[#targets + 1] = row.owner_cid end
    if row.tenant_cid ~= '' then targets[#targets + 1] = row.tenant_cid end
    if #targets == 0 then return false, 'nobody_lives_here' end
    local warrant = false
    if RM.IsStarted('rm_law') then
        for _, cid in ipairs(targets) do
            if RM.SafeExport('rm_law', 'HasActiveWarrant', false, cid, 'search') == true then warrant = true break end
        end
    end
    local basis = 'warrant'
    if not warrant then
        local okW, whyW = H.Use(src, C.Caps.LawWarrantless, { signoffToken = token })
        if not okW then return false, whyW end
        basis = 'warrantless'
    end
    local okS, whyS = H.Use(src, C.Caps.LawSearch, { level = C.Search.MinLevel })
    if not okS then return false, whyS end
    H.Grant(id, src, 'law', C.Search.OpenMinutes)
    H.OpenFor(id, C.Search.OpenMinutes)
    H.Log(id, 'law_search', H.Cid(src), L.Resident(row) or '', 0, basis)
    H.Audit(src, 'law_search', { property = id, basis = basis }, 2)
    local res = L.Resident(row)
    local s = res and H.SrcOf(res)
    if s then RM.Notify(s, ('Das Gesetz durchsucht "%s" (%s).'):format(H.Label(id), basis == 'warrant' and 'mit Beschluss' or 'ohne Beschluss, gegengezeichnet'), 'warning', 10000) end
    return true, basis
end

H.Callback('lawSearch', function(src)
    local id = H.EntranceAt(src)
    if not id then return false, 'not_at_door' end
    local row = H.Rows[id]
    local okL, whyL = H.Has(src, C.Caps.LawSearch, { level = C.Search.MinLevel })
    if not okL then return false, whyL or 'no_capability' end
    local hasWarrant = false
    for _, cid in ipairs({ row.owner_cid, row.tenant_cid }) do
        if cid ~= '' and RM.IsStarted('rm_law') and RM.SafeExport('rm_law', 'HasActiveWarrant', false, cid, 'search') == true then hasWarrant = true end
    end
    if not hasWarrant then
        local okW, whyW = H.Has(src, C.Caps.LawWarrantless, {})
        if not okW and (whyW == 'signoff_required' or whyW == 'signoff_invalid') then
            local okR, idOr = RM.Jobs.RequestSignoff(src, C.Caps.LawWarrantless, { summary = ('Hausdurchsuchung ohne Beschluss: %s'):format(H.Label(id)), kind = 'house_search' },
                'rm_housing:searchSignoff', {})
            if not okR then return false, idOr end
            H.Signoffs[idOr] = { kind = 'search', requesterCid = H.Cid(src), data = { property = id }, created = now() }
            return false, 'signoff_requested'
        end
        if not okW then return false, 'no_warrant' end
    end
    local ok, res = lawSearch(src, id, nil)
    if not ok then return false, res end
    return true, { label = H.Label(id), minutes = C.Search.OpenMinutes, basis = res }
end, { rate = 3, window = 10000 })

-- Nur serverseitig (AddEventHandler) -> nicht vom Client ausloesbar
AddEventHandler('rm_housing:searchSignoff', function(sid, rsrc, _, token, status)
    local s = H.Signoffs[sid]
    if not s or s.kind ~= 'search' then return end
    H.Signoffs[sid] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung wurde abgelehnt.', 'warning') end
        return
    end
    if not rsrc or H.Cid(rsrc) ~= s.requesterCid then return end
    CreateThread(function()
        local ok, res, why = pcall(lawSearch, rsrc, s.data.property, token)
        if not ok then RM.Log('ERROR', 'rm_housing Durchsuchung: %s', tostring(res)) return end
        RM.Notify(rsrc, res and ('Durchsuchung freigegeben: "%s" ist offen.'):format(H.Label(s.data.property)) or ('Nicht ausgefuehrt: %s'):format(tostring(why)),
            res and 'success' or 'error')
    end)
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Immobilie an einer Position (Eingang, Lager oder Ausbau-Stelle) -> id, label | nil
exports('GetPropertyAt', function(where, radius)
    local pos = type(where) == 'number' and RM.GetCoords(where) or RM.V.Vec3(where)
    if not pos then return nil end
    pos = vector3(pos.x, pos.y, pos.z)
    radius = tonumber(radius) or 15.0
    local best, bestD = nil, radius
    for id, p in pairs(C.Properties) do
        for _, f in ipairs({ 'entrance', 'storage', 'stove', 'tub' }) do
            if p[f] then
                local d = #(pos - p[f])
                if d <= bestD then best, bestD = id, d end
            end
        end
    end
    return best, best and C.Properties[best].label or nil
end)

--- Darf src die Immobilie betreten (Bewohner, Schluessel, Durchsuchung)?
exports('HasAccess', function(src, id)
    if not H.Ready or not H.Rows[id] then return false end
    return H.DoorAccess(tonumber(src), id) ~= nil
end)

--- Steht src an einer gebauten Ausstattung ('stove' | 'tub') einer Immobilie, die er nutzen darf? -> true, id | false
exports('HasFeature', function(src, feature, radius)
    if not H.Ready then return false end
    src = tonumber(src)
    local pos = RM.GetCoords(src)
    if not pos or (feature ~= 'stove' and feature ~= 'tub') then return false end
    radius = tonumber(radius) or C.Radius.Feature
    for id, p in pairs(C.Properties) do
        local c = p[feature]
        if c and #(pos - c) <= radius + 0.5 and L.HasFeature(H.Rows[id].have, C.Upgrades, feature) and H.DoorAccess(src, id) then
            return true, id
        end
    end
    return false
end)

--- Immobilien eines Charakters -> { { id, label, city, role } }
exports('GetProperties', function(cid)
    local out = {}
    if not H.Ready or type(cid) ~= 'string' then return out end
    for id, row in pairs(H.Rows) do
        local role = L.RoleOf(row, cid)
        if role then out[#out + 1] = { id = id, label = C.Properties[id].label, city = C.Properties[id].city, role = role } end
    end
    return out
end)

--- Wohnt src dort (Eigentuemer ohne Mieter, Mieter, Paechter)?
exports('LivesThere', function(src, id)
    if not H.Ready or not H.Rows[id] then return false end
    return H.LivesThere(tonumber(src), id)
end)

--- Erbfolge (rm_church_legacy): Eigentum ohne Kaufpreis uebertragen. Das Lager gehoert zum Erbe und bleibt,
--- alte Schluessel werden ungueltig. Rueckgabe: true | false, Grund (not_owned, owner_changed, owned_limit, db_error)
exports('TransferOwner', function(id, fromCid, toCid, toName, reason)
    if not H.Ready or type(id) ~= 'string' or not H.Rows[id] then return false, 'unknown_property' end
    if type(fromCid) ~= 'string' or type(toCid) ~= 'string' or toCid == '' or fromCid == toCid then return false, 'invalid_args' end
    return RM.WithLock('house:' .. id, function()
        local row = H.Rows[id]
        if row.status ~= 'owned' then return false, 'not_owned' end
        if row.owner_cid ~= fromCid then return false, 'owner_changed' end
        local owned = 0
        for _, r in pairs(H.Rows) do if r.status == 'owned' and r.owner_cid == toCid then owned = owned + 1 end end
        if owned >= C.MaxPerCharacter.Owned then return false, 'owned_limit' end
        local before = { owner_cid = row.owner_cid, owner_name = row.owner_name, acquired_at = row.acquired_at, key_gen = row.key_gen,
            keys_issued = row.keys_issued, locked = row.locked }
        row.owner_cid, row.owner_name = toCid, RM.V.Text(toName, 64) or toCid
        row.acquired_at = os.time()
        row.key_gen = row.key_gen + 1
        row.keys_issued = 0
        row.locked = true
        if not H.Save(id) then
            for k, v in pairs(before) do row[k] = v end
            return false, 'db_error'
        end
        H.Grants[id] = nil
        H.Relock[id] = nil
        H.PublishDoor(id)
        H.RevokeDoc(row.deed_serial, 'Erbfolge', nil)
        row.deed_serial = ''
        local heir = H.SrcOf(toCid)
        if heir then H.IssueDeed(heir, id) end
        H.Save(id)
        H.Log(id, 'inherit', fromCid, toCid, 0, tostring(reason or ''):sub(1, 120))
        H.Audit(nil, 'inherit', { property = id, from = fromCid, to = toCid, by = GetInvokingResource() }, 1)
        return true
    end)
end)

exports('IsReady', function() return H.Ready end)
