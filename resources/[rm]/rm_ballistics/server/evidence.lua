--[[
    rm_ballistics :: server/evidence.lua
    Tatortspuren (Huelsen) aus Schuessen, Projektile im Koerper (Treffer), Anzeigen, Sichern, Verwischen, Bergen, Feilen.

    Schusserkennung: ox_inventory meldet nach jedem Feuern 'ox_inventory:updateWeapon' ('ammo'). Wir nehmen das nur als Ausloeser;
    Waffe, Seriennummer und Ort liest der Server selbst. Ein Client kann so hoechstens Spuren seiner EIGENEN Waffe erzeugen.
]]

local B = Ballistics
local C = Config
local BL = BallisticsLogic

local function now() return os.time() end
local function u32(n) return (tonumber(n) or 0) & 0xFFFFFFFF end

---------------------------------------------------------------------------
-- Laden / Aufraeumen
---------------------------------------------------------------------------
local dirty = {}

local function sceneRow(r)
    return {
        fp = r.fp, weapon = r.weapon, x = tonumber(r.x) or 0.0, y = tonumber(r.y) or 0.0, z = tonumber(r.z) or 0.0, city = r.city,
        shots = BL.Int(r.shots), status = r.status, createdAt = BL.Int(r.created_at), lastAt = BL.Int(r.last_at), shooterCid = r.shooter_cid,
    }
end

B.On('ready', function()
    local t = now()
    MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'expired' WHERE status = 'scene' AND created_at < ?", { t - C.Scene.ExpireMinutes * 60 })
    MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'expired' WHERE status = 'body' AND created_at < ?", { t - C.Bullet.ExpireMinutes * 60 })
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_ballistics_evidence WHERE status = 'scene' ORDER BY id DESC LIMIT ?", { C.Scene.MaxActive }) or {}) do
        B.Scenes[BL.Int(r.id)] = sceneRow(r)
    end
    for _, r in ipairs(MySQL.query.await("SELECT id, fp, weapon, victim_cid, created_at FROM rm_ballistics_evidence WHERE status = 'body' ORDER BY id ASC") or {}) do
        B.Bodies[r.victim_cid] = BL.PushBullet(B.Bodies[r.victim_cid], { id = BL.Int(r.id), fp = r.fp, weapon = r.weapon, at = BL.Int(r.created_at) },
            t, C.Bullet.ExpireMinutes * 60, C.Bullet.MaxPerVictim)
    end
end)

local function flushDirty()
    for id in pairs(dirty) do
        local s = B.Scenes[id]
        if s then MySQL.update('UPDATE rm_ballistics_evidence SET shots = ?, last_at = ? WHERE id = ? AND status = ?', { s.shots, s.lastAt, id, 'scene' }) end
    end
    dirty = {}
end

local function prune(t)
    local drop = BL.Prune(B.Scenes, t, C.Scene.ExpireMinutes * 60, C.Scene.MaxActive)
    for _, id in ipairs(drop) do
        B.Scenes[id] = nil
        dirty[id] = nil
        MySQL.update("UPDATE rm_ballistics_evidence SET status = 'expired' WHERE id = ? AND status = 'scene'", { id })
    end
    for cid, list in pairs(B.Bodies) do
        local keep = {}
        for _, b in ipairs(list) do
            if t - b.at <= C.Bullet.ExpireMinutes * 60 then keep[#keep + 1] = b
            else MySQL.update("UPDATE rm_ballistics_evidence SET status = 'expired' WHERE id = ? AND status = 'body'", { b.id }) end
        end
        B.Bodies[cid] = #keep > 0 and keep or nil
    end
end

B.On('tick', function(t)
    flushDirty()
    prune(t)
end)

CreateThread(function()
    while true do
        Wait(15000)
        if B.Ready and next(dirty) then flushDirty() end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then flushDirty() end
end)

---------------------------------------------------------------------------
-- Schuesse -> Huelsen am Tatort
---------------------------------------------------------------------------
local function onShot(src)
    local w = B.CurrentWeapon(src)
    if not w then return end
    local fp = B.WeaponFp(w)
    if not fp then return end
    local pos = RM.GetCoords(src)
    if not pos then return end
    local t = now()
    RM.WithLock('bal:shot:' .. src, function()
        local id = BL.FindMerge(B.Scenes, fp, pos, t, C.Scene.MergeRadius, C.Scene.MergeSeconds)
        if id then
            local s = B.Scenes[id]
            s.shots = math.min(C.Scene.MaxCount, s.shots + 1)
            s.lastAt = t
            dirty[id] = true
            return
        end
        local city = B.CityAt(pos)
        local newId = MySQL.insert.await([[INSERT INTO rm_ballistics_evidence (kind, fp, weapon, shooter_cid, city, x, y, z, shots, status, created_at, last_at)
            VALUES ('casing', ?, ?, ?, ?, ?, ?, ?, 1, 'scene', ?, ?)]], { fp, w.name, B.Cid(src) or '', city, pos.x, pos.y, pos.z, t, t })
        if not newId then return end
        B.Scenes[newId] = { fp = fp, weapon = w.name, x = pos.x, y = pos.y, z = pos.z, city = city, shots = 1, status = 'scene',
            createdAt = t, lastAt = t, shooterCid = B.Cid(src) or '' }
        if RM.TableSize(B.Scenes) > C.Scene.MaxActive then prune(t) end
    end)
end

RegisterNetEvent('ox_inventory:updateWeapon', function(action)
    local src = source
    if action ~= 'ammo' or not B.Ready or not src or src <= 0 then return end
    if not RM.RateLimit(src, 'bal:shot', C.Scene.ShotRate.limit, C.Scene.ShotRate.window) then return end
    onShot(src)
end)

---------------------------------------------------------------------------
-- Treffer -> Projektil im Koerper (Ereignis im Spiel pruefen; ohne Ereignis gibt es nur Huelsen)
---------------------------------------------------------------------------
local function playerOfEntity(ent)
    if not ent or ent == 0 then return nil end
    for _, id in ipairs(GetPlayers()) do
        local sid = tonumber(id)
        if GetPlayerPed(sid) == ent then return sid end
    end
    return nil
end

AddEventHandler('weaponDamageEvent', function(sender, data)
    sender = tonumber(sender)
    if not B.Ready or not sender or type(data) ~= 'table' then return end
    if not RM.RateLimit(sender, 'bal:hit', 20, 10000) then return end
    local w = B.CurrentWeapon(sender)
    if not w then return end
    if data.weaponType and u32(data.weaponType) ~= u32(joaat(w.name)) then return end
    local fp = B.WeaponFp(w)
    if not fp then return end
    local ids = type(data.hitGlobalIds) == 'table' and data.hitGlobalIds or { data.hitGlobalId }
    for i = 1, math.min(#ids, 3) do
        local netId = tonumber(ids[i])
        local ent = netId and netId > 0 and NetworkGetEntityFromNetworkId(netId) or nil
        local victim = playerOfEntity(ent)
        local vcid = victim and victim ~= sender and B.Cid(victim)
        if vcid then
            local t = now()
            local pos = RM.GetCoords(victim) or vector3(0.0, 0.0, 0.0)
            local id = MySQL.insert.await([[INSERT INTO rm_ballistics_evidence (kind, fp, weapon, shooter_cid, victim_cid, city, x, y, z, status, created_at, last_at)
                VALUES ('bullet', ?, ?, ?, ?, ?, ?, ?, ?, 'body', ?, ?)]], { fp, w.name, B.Cid(sender) or '', vcid, B.CityAt(pos), pos.x, pos.y, pos.z, t, t })
            if id then
                local before = B.Bodies[vcid] or {}
                local after = BL.PushBullet(before, { id = id, fp = fp, weapon = w.name, at = t }, t, C.Bullet.ExpireMinutes * 60, C.Bullet.MaxPerVictim)
                -- herausgefallene Eintraege als verfallen markieren
                local kept = {}
                for _, b in ipairs(after) do kept[b.id] = true end
                for _, b in ipairs(before) do
                    if not kept[b.id] then MySQL.update("UPDATE rm_ballistics_evidence SET status = 'expired' WHERE id = ? AND status = 'body'", { b.id }) end
                end
                B.Bodies[vcid] = after
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Spuren anzeigen (nur Gesetz im Dienst)
---------------------------------------------------------------------------
local function evidenceMeta(kind, id, s, src)
    local ago = os.date('%d.%m. %H:%M', s.createdAt or s.at or now())
    local label = B.ItemLabel(s.weapon)
    if kind == 'casing' then
        return {
            eid = id, kind = 'casing', city = s.city, found = ago, shots = s.shots, collected_by = B.Name(src):sub(1, 48),
            description = ('%d Huelse(n), Kaliber passend zu %s. Gesichert am %s von %s.'):format(s.shots or 1, label, ago, B.Name(src)),
        }
    end
    return {
        eid = id, kind = 'bullet', found = ago, collected_by = B.Name(src):sub(1, 48),
        description = ('Projektil, Kaliber passend zu %s. Geborgen am %s von %s.'):format(label, os.date('%d.%m. %H:%M', now()), B.Name(src)),
    }
end

B.Callback('traces', function(src)
    if not B.HasAny(src, C.Traces.Caps) then return false, 'no_capability' end
    local okCd = RM.Cooldown(src, 'bal:traces', C.Traces.CooldownSeconds * 1000)
    if not okCd then return false, 'cooldown' end
    local pos = RM.GetCoords(src)
    if not pos then return false, 'too_far' end
    local t = now()
    local out = {}
    for _, n in ipairs(BL.Nearby(B.Scenes, pos, C.Traces.Radius, 40)) do
        local s = B.Scenes[n.id]
        out[#out + 1] = { id = n.id, x = s.x, y = s.y, z = s.z, shots = s.shots, age = BL.AgeLabel(t - s.createdAt), weapon = B.ItemLabel(s.weapon) }
    end
    B.Audit(src, 'traces_view', { count = #out }, 0)
    return true, { traces = out, seconds = C.Traces.ShowSeconds }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Huelse sichern (Gesetz, Beweisbeutel)
---------------------------------------------------------------------------
B.Callback('collect', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_input' end
    if not B.HasAny(src, C.Traces.Caps) then return false, 'no_capability' end
    local s = B.Scenes[id]
    if not s or s.status ~= 'scene' then return false, 'trace_gone' end
    if not RM.IsNear(src, s, C.Collect.Radius + 1.0) then return false, 'too_far' end
    if B.Count(src, C.Collect.Bag) < 1 then return false, 'no_bag' end
    local okT, whyT = B.Timed(src, { seconds = C.Collect.Seconds, label = 'Huelsen sichern', anim = 'collect',
        check = function() return B.Scenes[id] ~= nil and B.Scenes[id].status == 'scene', 'trace_gone' end })
    if not okT then return false, whyT end
    return RM.WithLock('bal:ev:' .. id, function()
        s = B.Scenes[id]
        if not s or s.status ~= 'scene' then return false, 'trace_gone' end
        local aff = MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'collected', collected_by = ?, shots = ? WHERE id = ? AND status = 'scene'",
            { B.Cid(src), s.shots, id })
        if (aff or 0) ~= 1 then B.Scenes[id] = nil return false, 'trace_gone' end
        local okR = RM.Bridge.RemoveItem(src, C.Collect.Bag, 1, nil, nil, 'ballistics:collect')
        if not okR then
            MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'scene', collected_by = '' WHERE id = ?", { id })
            return false, 'no_bag'
        end
        local okA, whyA = RM.Bridge.AddItem(src, C.Collect.CasingItem, 1, evidenceMeta('casing', id, s, src), nil, 'ballistics:collect')
        if not okA then
            RM.Bridge.AddItem(src, C.Collect.Bag, 1, nil, nil, 'ballistics:collect_refund')
            MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'scene', collected_by = '' WHERE id = ?", { id })
            return false, whyA or 'cannot_carry'
        end
        B.Scenes[id] = nil
        dirty[id] = nil
        B.Audit(src, 'evidence_collect', { id = id, city = s.city }, 0)
        return true, { id = id }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Spuren verwischen (jeder; an der eigenen Position)
---------------------------------------------------------------------------
B.Callback('wipe', function(src)
    local pos = RM.GetCoords(src)
    if not pos then return false, 'too_far' end
    if #BL.Nearby(B.Scenes, pos, C.Wipe.Radius, 1) == 0 then return false, 'nothing_here' end
    local okCd = RM.Cooldown(src, 'bal:wipe', C.Wipe.CooldownSeconds * 1000)
    if not okCd then return false, 'cooldown' end
    local okT, whyT = B.Timed(src, { seconds = C.Wipe.Seconds, label = 'Spuren beseitigen', anim = 'collect' })
    if not okT then
        RM.ResetCooldown(src, 'bal:wipe')
        return false, whyT
    end
    pos = RM.GetCoords(src) or pos
    local n = 0
    for _, e in ipairs(BL.Nearby(B.Scenes, pos, C.Wipe.Radius, 20)) do
        local aff = MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'wiped', collected_by = ? WHERE id = ? AND status = 'scene'", { B.Cid(src), e.id })
        if (aff or 0) == 1 then n = n + 1 end
        B.Scenes[e.id] = nil
        dirty[e.id] = nil
    end
    B.Audit(src, 'evidence_wipe', { count = n }, 1)
    return true, { count = n }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Projektil bergen (Arzt oder Gesetz; Verletzter bewusstlos oder einverstanden)
---------------------------------------------------------------------------
B.Callback('bullet', function(src, targetArg)
    local target = RM.V.ServerId(targetArg)
    if not target or target == src then return false, 'invalid_target' end
    if not B.HasAny(src, C.Bullet.Caps) then return false, 'no_capability' end
    if not RM.ArePlayersNear(src, target, C.Bullet.Radius + 1.0) then return false, 'target_too_far' end
    local tcid = B.Cid(target)
    local list = tcid and B.Bodies[tcid]
    if not list or #list == 0 then return false, 'no_bullet' end
    if B.Count(src, C.Collect.Bag) < 1 then return false, 'no_bag' end
    if not RM.SafeExport('rm_core_bridge', 'IsDead', false, target) then
        if not B.Ask(target, 'Projektil bergen', ('%s moechte ein Geschoss aus deiner Wunde entfernen.'):format(B.Name(src)), 'Zulassen', 'Ablehnen') then
            return false, 'declined'
        end
    end
    local okT, whyT = B.Timed(src, { seconds = C.Bullet.Seconds, label = 'Projektil bergen', anim = 'collect',
        check = function() return RM.ArePlayersNear(src, target, C.Bullet.Radius + 2.0), 'target_too_far' end })
    if not okT then return false, whyT end
    return RM.WithLock('bal:body:' .. tcid, function()
        list = B.Bodies[tcid]
        local b = list and list[1]
        if not b then return false, 'no_bullet' end
        local aff = MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'collected', collected_by = ? WHERE id = ? AND status = 'body'", { B.Cid(src), b.id })
        table.remove(list, 1)
        if #list == 0 then B.Bodies[tcid] = nil end
        if (aff or 0) ~= 1 then return false, 'no_bullet' end
        local okR = RM.Bridge.RemoveItem(src, C.Collect.Bag, 1, nil, nil, 'ballistics:bullet')
        if not okR then
            MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'body', collected_by = '' WHERE id = ?", { b.id })
            B.Bodies[tcid] = BL.PushBullet(B.Bodies[tcid], b, now(), C.Bullet.ExpireMinutes * 60, C.Bullet.MaxPerVictim)
            return false, 'no_bag'
        end
        local okA, whyA = RM.Bridge.AddItem(src, C.Collect.BulletItem, 1, evidenceMeta('bullet', b.id, b, src), nil, 'ballistics:bullet')
        if not okA then
            RM.Bridge.AddItem(src, C.Collect.Bag, 1, nil, nil, 'ballistics:bullet_refund')
            MySQL.update.await("UPDATE rm_ballistics_evidence SET status = 'body', collected_by = '' WHERE id = ?", { b.id })
            B.Bodies[tcid] = BL.PushBullet(B.Bodies[tcid], b, now(), C.Bullet.ExpireMinutes * 60, C.Bullet.MaxPerVictim)
            return false, whyA or 'cannot_carry'
        end
        B.Audit(src, 'evidence_bullet', { id = b.id, victim = tcid }, 0)
        return true, { id = b.id, left = B.Bodies[tcid] and #B.Bodies[tcid] or 0 }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Seriennummer wegfeilen (eigene Waffe in der Hand)
---------------------------------------------------------------------------
B.Callback('file', function(src)
    local w = B.CurrentWeapon(src)
    if not w then return false, 'no_weapon' end
    local serial = w.metadata.serial
    if not BL.ValidSerial(serial, C.File.RemovedSerial) then return false, 'serial_removed' end
    if B.Count(src, C.File.Item) < 1 then return false, 'no_file' end
    local slot, name = w.slot, w.name
    local okT, whyT = B.Timed(src, { seconds = C.File.Seconds, label = 'Nummer wegfeilen', anim = 'file' })
    if not okT then return false, whyT end
    return RM.WithLock('bal:file:' .. src, function()
        local it = B.ItemInSlot(src, slot, { name })
        if not it or it.metadata.serial ~= serial then return false, 'no_weapon' end
        local fp = B.WeaponFp(it)
        if not fp then return false, 'no_weapon' end
        local okR = RM.Bridge.RemoveItem(src, C.File.Item, 1, nil, nil, 'ballistics:file')
        if not okR then return false, 'no_file' end
        local meta = RM.DeepCopy(it.metadata)
        meta.serial = C.File.RemovedSerial
        meta.rm_fp = fp
        meta.rm_filed = true
        local okM, whyM = RM.Bridge.SetItemMetadata(src, slot, meta)
        if not okM then
            RM.Bridge.AddItem(src, C.File.Item, 1, nil, nil, 'ballistics:file_refund')
            return false, whyM or 'internal_error'
        end
        B.Audit(src, 'serial_filed', { serial = serial, weapon = name }, 2)
        return true, { weapon = B.ItemLabel(name) }
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Riefenbild-Kennung einer Seriennummer (fuer andere Module, z. B. Beschlagnahme-Protokolle)
exports('GetFingerprint', function(serial) return B.Ready and B.Fp(serial) or nil end)
--- Anzahl offener Spuren in Reichweite (z. B. fuer Ermittlungs-Hinweise)
exports('CountTracesNear', function(coords, radius)
    local c = RM.V.Vec3(coords)
    if not B.Ready or not c then return 0 end
    return #BL.Nearby(B.Scenes, c, math.max(1.0, math.min(100.0, tonumber(radius) or 20.0)), 100)
end)
