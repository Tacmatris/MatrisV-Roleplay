--[[
    rm_wrangler :: server/capture.lua
    Einfangen (Halfter anlegen), Fuehren zur Koppel, Abliefern, Ausreissen.

    Schutz:
      * Nur registrierte Wildpferde (Server-Register, nicht der Client-State) und nur einmal gleichzeitig (claim).
      * Pruefungen vor dem Test: Faehigkeit, Distanz, Lasso, Halfter, kein anderes Tier am Halfter, Sperre nach Fehlversuch.
      * Die Quote (max_uses) zaehlt erst nach gelungenem Test; danach werden Distanz und Tier erneut geprueft.
      * Abliefern: Spieler UND Tier an der Koppel (Server-Koordinaten), Platz frei, bedingtes UPDATE leading -> corral.
]]

local V, C, L = Wrangler, Config, WranglerLogic
local CAP, LEAD = C.Capture, C.Lead
local RES = GetCurrentResourceName()

function V.LeadingOf(src)
    for netId, l in pairs(V.Leading) do
        if l.src == src then return netId, l end
    end
    return nil
end

local function endLead(netId, l, status, why)
    V.Leading[netId] = nil
    if status then
        MySQL.update.await("UPDATE rm_wrangler_horses SET status = ?, closed_at = ? WHERE id = ? AND status = 'leading'", { status, os.time(), l.id })
    end
    if GetPlayerName(l.src) then TriggerClientEvent(RES .. ':leadEnd', l.src, netId, why) end
end

---------------------------------------------------------------------------
-- Einfangen
---------------------------------------------------------------------------
V.Callback('capture', function(src, netId)
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    if not netId then return false, 'invalid_input' end
    local w = V.Wild[netId]
    local ent = V.Entity(netId)
    if not w or not ent or GetEntityHealth(ent) <= 0 then return false, 'not_wild' end
    local pc = RM.GetCoords(src)
    if not pc or #(GetEntityCoords(ent) - pc) > CAP.Radius then return false, 'too_far' end
    if not V.Has(src, CAP.Cap, { job = C.Job, coords = pc }) then return false, 'no_capability' end
    local now = os.time()
    if (V.FailUntil[src] or 0) > now then return false, 'capture_cooldown' end
    if V.LeadingOf(src) then return false, 'already_leading' end
    if not V.HasLasso(src) then return false, 'no_lasso' end
    if V.Count(src, CAP.Halter) < 1 then return false, 'no_halter' end
    if w.claim then return false, 'busy' end
    if w.spookUntil > now then return false, 'spooked' end
    if V.Busy[src] then return false, 'busy' end

    w.claim = src
    local tier = C.Tiers[w.tier] or C.Tiers.common
    local okSkill = V.SkillCheck(src, tier.capture)
    -- Nach dem Test alles neu pruefen (das Register kann sich geaendert haben)
    w = V.Wild[netId]
    ent = V.Entity(netId)
    if not w or w.claim ~= src or not ent then
        if w then w.claim = nil end
        return false, 'not_wild'
    end
    if not okSkill then
        w.claim = nil
        w.spookUntil = os.time() + CAP.SpookSeconds
        V.FailUntil[src] = os.time() + CAP.FailCooldownSec
        TriggerClientEvent(RES .. ':spooked', src, netId)
        return false, 'skill_failed'
    end
    pc = RM.GetCoords(src)
    if not pc or #(GetEntityCoords(ent) - pc) > CAP.Radius + 2.0 then w.claim = nil return false, 'too_far' end
    local okCap, capWhy = V.Use(src, CAP.Cap, { job = C.Job, coords = pc })
    if not okCap then w.claim = nil return false, capWhy or 'no_capability' end
    if not RM.Bridge.RemoveItem(src, CAP.Halter, 1, nil, nil, 'wrangler_capture') then w.claim = nil return false, 'no_halter' end

    local cid = V.Cid(src)
    local id = MySQL.insert.await([[INSERT INTO rm_wrangler_horses (job, captor_cid, captor_name, model, tier, gender, stats, zone, status, captured_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'leading', ?)]], { C.Job, cid, V.Name(src):sub(1, 64), w.model, w.tier, w.gender, json.encode(w.stats), w.zone, os.time() })
    if not id then
        RM.Bridge.AddItem(src, CAP.Halter, 1, nil, nil, 'wrangler_capture_refund')
        w.claim = nil
        return false, 'db_error'
    end
    V.ForgetWild(netId, false)
    local label = V.BreedLabel(w.model)
    V.Leading[netId] = { id = id, src = src, cid = cid, expires = os.time() + LEAD.Minutes * 60, label = label }
    Entity(ent).state:set('rm_caught', id, true)
    V.Audit(src, 'capture', { id = id, model = w.model, tier = w.tier, zone = w.zone })
    local corrals = {}
    for cId, c in pairs(C.Corrals) do corrals[#corrals + 1] = { id = cId, label = c.label, x = c.coords.x, y = c.coords.y, z = c.coords.z } end
    TriggerClientEvent(RES .. ':lead', src, { netId = netId, id = id, seconds = LEAD.Minutes * 60, label = label, corrals = corrals })
    return true, { id = id, label = label, tier = (C.Tiers[w.tier] or {}).label, minutes = LEAD.Minutes }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Abliefern an der Koppel
---------------------------------------------------------------------------
V.Callback('deliver', function(src)
    local netId, l = V.LeadingOf(src)
    if not netId then return false, 'not_leading' end
    local corralId, corral = V.CorralAt(src)
    if not corralId then return false, 'not_at_corral' end
    local ent = V.Entity(netId)
    if not ent then
        endLead(netId, l, 'escaped', 'gone')
        return false, 'horse_gone'
    end
    if #(GetEntityCoords(ent) - corral.coords) > LEAD.DeliverRadius then return false, 'horse_too_far' end
    return RM.WithLock('wrangler:corral:' .. corralId, function()
        local n = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_wrangler_horses WHERE corral = ? AND status IN ('corral','broken')", { corralId }))
        if n >= C.CorralMax then return false, 'corral_full' end
        local upd = MySQL.update.await("UPDATE rm_wrangler_horses SET status = 'corral', corral = ? WHERE id = ? AND status = 'leading'", { corralId, l.id })
        if (upd or 0) ~= 1 then
            endLead(netId, l, nil, 'gone')
            return false, 'not_leading'
        end
        V.Leading[netId] = nil
        DeleteEntity(ent)
        if GetPlayerName(src) then TriggerClientEvent(RES .. ':leadEnd', src, netId, 'delivered') end
        V.Audit(src, 'deliver', { id = l.id, corral = corralId })
        return true, { id = l.id, corral = corral.label }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Loslassen (Tier laeuft davon)
---------------------------------------------------------------------------
V.Callback('letGo', function(src)
    local netId, l = V.LeadingOf(src)
    if not netId then return false, 'not_leading' end
    endLead(netId, l, 'released', 'let_go')
    V.DeleteNet(netId)
    V.Audit(src, 'let_go', { id = l.id })
    return true
end, { rate = 2, window = 5000 })

---------------------------------------------------------------------------
-- Takt: Zeitlimit, verschwundene Tiere, Haltende Spieler
---------------------------------------------------------------------------
V.On('tick', function(now)
    for netId, l in pairs(V.Leading) do
        local ent = V.Entity(netId)
        if not GetPlayerName(l.src) then
            endLead(netId, l, 'escaped', 'left')
            if ent then DeleteEntity(ent) end
        elseif not ent or GetEntityHealth(ent) <= 0 then
            endLead(netId, l, 'escaped', 'gone')
            RM.Notify(l.src, 'Das eingefangene Pferd ist dir verloren gegangen.', 'error')
        elseif l.expires < now then
            endLead(netId, l, 'escaped', 'timeout')
            DeleteEntity(ent)
            RM.Notify(l.src, 'Das Pferd hat sich losgerissen - du warst zu lange unterwegs.', 'error')
        else
            local pc = RM.GetCoords(l.src)
            if pc and #(GetEntityCoords(ent) - pc) > 80.0 then
                endLead(netId, l, 'escaped', 'too_far')
                DeleteEntity(ent)
                RM.Notify(l.src, 'Das Pferd hat sich losgerissen.', 'error')
            end
        end
    end
end)

V.On('ready', function()
    -- Nach einem Neustart gibt es keine gefuehrten Tiere mehr
    MySQL.update.await("UPDATE rm_wrangler_horses SET status = 'escaped', closed_at = ? WHERE status = 'leading'", { os.time() })
end)

V.On('dropped', function(src)
    local netId, l = V.LeadingOf(src)
    if netId then
        endLead(netId, l, 'escaped', 'left')
        V.DeleteNet(netId)
    end
end)
