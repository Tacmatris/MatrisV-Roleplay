--[[
    rm_law :: server/actions.lua
    Amtshandlungen am Buerger: Fesseln, Abfuehren, Durchsuchen, Dokumentenpruefung, Schein einziehen,
    Aufgebot, Immunitaet aufheben, Buerger-Notruf.
    Jede Handlung: Abstand, Lock je Ziel, Capability (UseCapability), ggf. Zustimmung oder Gegenzeichnung.
]]

local L = Law
local C = Config

local function hasItem(src, item, n)
    return RM.SafeExport('rm_core_bridge', 'HasItem', false, src, item, n or 1) == true
end

local function isDead(src)
    return RM.SafeExport('rm_core_bridge', 'IsDead', false, src) == true
end

--- Zustimmung des Buergers (Dialog am Client). Timeout oder Fehler = Nein.
local function askConsent(target, kind, officerSrc, text)
    local answer = RM.AskClient(target, 'rm_law:ask', C.ConsentTimeoutMs, {
        kind = kind, officer = L.Name(officerSrc), text = text,
    })
    return answer == true
end

--- Rechtsgrundlage ohne Zustimmung? (Beschluss, gefesselt, tot)
local function restrainedOrWarrant(target, tcid)
    if L.IsCuffed(target) then return 'restrained' end
    if isDead(target) then return 'restrained' end
    if L.HasWarrant(tcid, 'search') or L.HasWarrant(tcid, 'arrest') then return 'warrant' end
    return nil
end

--- Einheitliche Zustimmungsabfrage mit Spam-Schutz je Ziel und erneuter Abstandspruefung
local function obtainConsent(src, target, kind, text)
    if not RM.Cooldown(target, 'law_consent', 8000) then return false, 'consent_pending' end
    RM.Notify(src, 'Du bittest um Zustimmung ...', 'info', 4000)
    local yes = askConsent(target, kind, src, text)
    if not RM.ArePlayersNear(src, target, C.ActionDistance + 1.0) then return false, 'too_far' end
    if not yes then
        RM.Notify(src, ('%s verweigert die Zustimmung.'):format(L.Name(target)), 'warning')
        return false, 'consent_denied'
    end
    return true
end

---------------------------------------------------------------------------
-- Fesseln / Loesen
---------------------------------------------------------------------------
L.Callback('cuff', function(src, targetArg)
    local target, why = L.Target(src, targetArg)
    if not target then return false, why end
    return RM.WithLock('law:t:' .. target, function()
        if L.Cuffed[target] then
            local c = L.Cuffed[target]
            local mine = c.byCid == L.Cid(src)
            local allowed = mine or L.Has(src, 'law.cuff') or hasItem(src, C.Cuff.KeyItem)
            if not allowed then return false, 'missing_key' end
            L.SetCuffed(target, false)
            RM.Notify(target, 'Deine Fesseln wurden geloest.', 'success')
            L.Audit(src, 'uncuff', { target = target, by_key = not mine }, 0)
            return true, { cuffed = false }
        end
        if L.JailOf and L.JailOf(target) then return false, 'target_in_jail' end
        if not hasItem(src, C.Cuff.Item) then return false, 'missing_cuffs' end
        if not RM.Cooldown(src, 'law_cuff', C.Cuff.Cooldown) then return false, 'cooldown' end
        local ok, reason, sum = L.UseOrPosse(src, 'law.cuff', { target = target }, 'cuff')
        if not ok then return false, reason end
        L.SetCuffed(target, true, src)
        RM.Notify(target, ('Du wurdest von %s gefesselt.'):format(L.Name(src)), 'warning')
        L.Audit(src, 'cuff', { target = target, job = sum and sum.job, source = sum and sum.source }, 1)
        return true, { cuffed = true }
    end)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Abfuehren
---------------------------------------------------------------------------
L.Callback('escort', function(src, targetArg)
    local target, why = L.Target(src, targetArg)
    if not target then return false, why end
    return RM.WithLock('law:t:' .. target, function()
        local current = L.Escort[target]
        if current then
            if current ~= src and not L.Has(src, 'law.escort') then return false, 'no_capability' end
            L.StopEscort(target)
            return true, { escorted = false }
        end
        if not L.Cuffed[target] then return false, 'target_not_restrained' end
        for _, officer in pairs(L.Escort) do
            if officer == src then return false, 'already_escorting' end
        end
        local ok, reason = L.UseOrPosse(src, 'law.escort', { target = target }, 'escort')
        if not ok then return false, reason end
        L.Escort[target] = src
        L.SetState(target, 'rm_escorted_by', src)
        L.Audit(src, 'escort', { target = target }, 0)
        return true, { escorted = true }
    end)
end, { rate = 6, window = 10000 })

-- Abfuehren abbrechen, wenn sich Beamter und Ziel trennen (Teleport, Disconnect, Reiten ...)
L.On('tick', function()
    for target, officer in pairs(L.Escort) do
        if not GetPlayerName(officer) or not GetPlayerName(target) or not RM.ArePlayersNear(officer, target, 12.0) then
            L.StopEscort(target)
        end
    end
end)

---------------------------------------------------------------------------
-- Durchsuchen (Stufe 1 Abtasten = nur ansehen, Stufe 2 Inventar)
---------------------------------------------------------------------------
L.Callback('search', function(src, targetArg, levelArg, warrantlessArg)
    local target, why = L.Target(src, targetArg)
    if not target then return false, why end
    local tcid = L.Cid(target)
    if not tcid then return false, 'target_not_loaded' end
    local level = RM.V.Int(levelArg, 1, 2) or 1
    local maxLevel = RM.SafeExport('rm_job_creator', 'GetSearchLevel', 0, src, { target = target }) or 0
    local s = {
        level = level, maxLevel = maxLevel, warrantless = warrantlessArg == true,
        warrant = L.HasWarrant(tcid, 'search') or L.HasWarrant(tcid, 'arrest'),
        cuffed = L.IsCuffed(target), dead = isDead(target),
    }
    local basis, reason = LawLogic.SearchBasis(s)
    if reason == 'ask_consent' then
        local ok, cWhy = obtainConsent(src, target, 'search', level == 1 and 'Abtasten' or 'Taschen durchsuchen')
        if not ok then return false, cWhy end
        s.consent = true
        basis, reason = LawLogic.SearchBasis(s)
    end
    if not basis then return false, reason end

    local officerCid = L.Cid(src)
    if basis == 'warrantless' then
        local token = L.TakeApproval(officerCid, 'law.search_warrantless:' .. tcid)
        local ok, r = L.Use(src, 'law.search_warrantless', { target = target, signoffToken = token })
        if not ok then
            if r == 'signoff_required' or r == 'signoff_invalid' then
                local okR, idOr = L.RequestSignoff(src, 'law.search_warrantless', 'search', { targetCid = tcid },
                    ('Durchsuchung ohne Beschluss: %s'):format(L.Name(target)), { target = target })
                if not okR then return false, idOr end
                return false, 'signoff_requested'
            end
            return false, r
        end
    end

    local ok, r, sum = L.Use(src, 'law.search', { target = target, level = level })
    if not ok then return false, r end
    local opened, oWhy
    if level == 1 then
        opened, oWhy = RM.Bridge.InspectPlayerInventory(src, target)
    else
        opened, oWhy = RM.Bridge.OpenPlayerInventory(src, target, { policy = 'law', level = level })
    end
    if not opened then return false, oWhy end
    local basisLabel = ({ warrant = 'Beschluss', restrained = 'Festnahme', warrantless = 'ohne Beschluss (gegengezeichnet)', consent = 'Zustimmung' })[basis]
    L.AddRecord(tcid, 'search', ('Durchsuchung Stufe %d - Grundlage: %s'):format(level, basisLabel),
        { level = level, basis = basis }, src, sum and sum.job)
    RM.Notify(target, ('%s durchsucht dich (%s).'):format(L.Name(src), level == 1 and 'Abtasten' or 'Taschen'), 'warning')
    return true, { basis = basis, level = level }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Dokumentenpruefung (Faelschungs-Check ueber das Siegel der Bridge)
---------------------------------------------------------------------------
local inspections = {}   -- ['officer:target'] = gueltig bis (Einziehen nur direkt nach einer Pruefung)

local function collectDocuments(inv)
    local out = {}
    local found = RM.Bridge.SearchItems(inv, 'slots', C.DocumentItems)
    if type(found) ~= 'table' then return out end
    for itemName, list in pairs(found) do
        if type(list) == 'table' then
            for _, s in pairs(list) do
                if type(s) == 'table' and s.slot then
                    local status, d = RM.Bridge.VerifyDocument(s.metadata, s.name or itemName)
                    if status == 'not_document' then status = 'no_seal' end
                    local itemData = RM.Bridge.GetItemData(s.name or itemName) or {}
                    out[#out + 1] = {
                        slot = s.slot, item = s.name or itemName,
                        label = (type(s.metadata) == 'table' and s.metadata.label) or itemData.label or itemName,
                        status = status,
                        statusLabel = RM.Bridge.GetDocumentStatusLabel(status),
                        serial = d and d.serial or nil,
                        type = d and d.type or nil,
                        holder = d and d.holder or nil,
                        holderMatches = d and d.holder_cid ~= '' and d.holder_cid == RM.GetCid(inv) or false,
                        issuer = d and d.issuer or nil,
                        issuedAt = d and d.issued_at or nil,
                        validUntil = d and d.valid_until or nil,
                        data = d and d.data or nil,
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

L.Callback('documents', function(src, targetArg)
    local target, why = L.Target(src, targetArg)
    if not target then return false, why end
    local tcid = L.Cid(target)
    local okHas, reason = L.Has(src, 'law.inspect_documents', { target = target })
    if not okHas then return false, reason or 'no_capability' end
    if not restrainedOrWarrant(target, tcid) then
        local ok, cWhy = obtainConsent(src, target, 'documents', 'Papiere vorzeigen')
        if not ok then return false, cWhy end
    end
    local ok, r, sum = L.Use(src, 'law.inspect_documents', { target = target })
    if not ok then return false, r end
    local docs = collectDocuments(target)
    inspections[src .. ':' .. target] = os.time() + 180
    local forged = 0
    for _, d in ipairs(docs) do if d.status == 'forged' then forged = forged + 1 end end
    if forged > 0 then
        L.AddRecord(tcid, 'forgery', ('%d gefaelschte(s) Dokument(e) bei Kontrolle festgestellt'):format(forged), { count = forged }, src, sum and sum.job)
        L.Audit(src, 'forged_documents_found', { target = target, count = forged }, 2)
    end
    return true, {
        target = target, name = L.Name(target), docs = docs,
        canConfiscate = L.Has(src, 'law.confiscate_license', { target = target }) == true,
    }
end, { rate = 4, window = 10000 })

L.Callback('confiscateDocument', function(src, targetArg, slotArg, itemArg)
    local target, why = L.Target(src, targetArg)
    if not target then return false, why end
    local slot = RM.V.Int(slotArg, 1, 500)
    local item = RM.V.Str(itemArg, 64, '^[%w_]+$')
    if not slot or not item or not RM.Contains(C.DocumentItems, item) then return false, 'invalid_args' end
    return RM.WithLock('law:t:' .. target, function()
        local tcid = L.Cid(target)
        -- Nur im Anschluss an eine Dokumentenpruefung (Zustimmung/Rechtsgrundlage lag dort vor)
        local key = src .. ':' .. target
        if (inspections[key] or 0) < os.time() then return false, 'inspection_required' end
        local doc
        for _, d in ipairs(collectDocuments(target)) do
            if d.slot == slot and d.item == item then doc = d break end
        end
        if not doc then return false, 'document_not_found' end
        local ok, r, sum = L.Use(src, 'law.confiscate_license', { target = target })
        if not ok then return false, r end
        local okRm, rmWhy = RM.Bridge.RemoveItem(target, item, 1, nil, slot, 'law_confiscate')
        if not okRm then return false, rmWhy or 'remove_failed' end
        if doc.serial and doc.status ~= 'forged' then
            RM.Bridge.RevokeDocument(doc.serial, ('Eingezogen durch %s'):format(L.Name(src)), src)
        end
        L.AddRecord(tcid, 'confiscation', ('%s eingezogen (%s)'):format(doc.label, doc.statusLabel),
            { item = item, serial = doc.serial, status = doc.status }, src, sum and sum.job)
        RM.Notify(target, ('%s hat dein Dokument "%s" eingezogen.'):format(L.Name(src), doc.label), 'warning')
        return true, collectDocuments(target)
    end)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Aufgebot (Hilfssheriff auf Zeit, nur Fesseln/Abfuehren in Reichweite des Anfuehrers)
---------------------------------------------------------------------------
L.Callback('posseAdd', function(src, targetArg)
    local target, why = L.Target(src, targetArg, 4.0)
    if not target then return false, why end
    local tcid, leaderCid = L.Cid(target), L.Cid(src)
    if L.Posse[tcid] then return false, 'already_in_posse' end
    if L.PosseOf(src) then return false, 'posse_member_cannot_lead' end
    local members = 0
    for _, p in pairs(L.Posse) do if p.leaderCid == leaderCid then members = members + 1 end end
    if members >= C.Posse.MaxMembers then return false, 'posse_full' end
    local okHas, reason = L.Has(src, 'law.posse', { target = target })
    if not okHas then return false, reason or 'no_capability' end
    local ok, cWhy = obtainConsent(src, target, 'posse', ('Dem Aufgebot von %s beitreten (%d Min.)'):format(L.Name(src), C.Posse.MaxMinutes))
    if not ok then return false, cWhy end
    local okUse, r, sum = L.Use(src, 'law.posse', { target = target })
    if not okUse then return false, r end
    local expires = os.time() + C.Posse.MaxMinutes * 60
    L.Posse[tcid] = { src = target, leaderCid = leaderCid, leaderName = L.Name(src), job = sum and sum.job or '', expires = expires }
    L.SetState(target, 'rm_posse', { leader = L.Name(src), expires = expires })
    RM.Notify(target, ('Du gehoerst jetzt zum Aufgebot von %s (%d Min.).'):format(L.Name(src), C.Posse.MaxMinutes), 'success', 8000)
    L.Audit(src, 'posse_add', { target = target, job = sum and sum.job }, 1)
    return true, { members = members + 1 }
end, { rate = 3, window = 10000 })

L.Callback('posseRemove', function(src, targetArg)
    local selfCid = L.Cid(src)
    if targetArg == nil or targetArg == false then
        if not L.Posse[selfCid] then return false, 'not_in_posse' end
        L.EndPosse(selfCid, 'left')
        return true
    end
    local target = RM.V.ServerId(targetArg)
    local tcid = target and L.Cid(target)
    local p = tcid and L.Posse[tcid]
    if not p or p.leaderCid ~= selfCid then return false, 'not_in_posse' end
    L.EndPosse(tcid, 'removed')
    return true
end, { rate = 6, window = 10000 })

L.On('tick', function(now)
    for cid, p in pairs(L.Posse) do
        if p.expires <= now then L.EndPosse(cid, 'expired') end
    end
end)

---------------------------------------------------------------------------
-- Immunitaet aufheben (z.B. Abgeordneter) - immer mit Gegenzeichnung, 10 Minuten
---------------------------------------------------------------------------
L.SignoffHandlers.override = function(s, rsrc, token)
    local target = L.SrcOf(s.data.targetCid)
    if not rsrc or not target then
        L.Audit(rsrc, 'override_lapsed', { target = s.data.targetCid }, 1)
        return
    end
    local ok, r = L.Use(rsrc, 'law.override_immunity', { target = target, signoffToken = token })
    if ok then
        L.AddRecord(s.data.targetCid, 'immunity', 'Immunitaet fuer 10 Minuten aufgehoben', {}, rsrc, nil)
        RM.Notify(rsrc, ('Immunitaet von %s fuer 10 Minuten aufgehoben.'):format(L.Name(target)), 'success', 8000)
        RM.Notify(target, 'Deine Immunitaet wurde voruebergehend aufgehoben.', 'warning', 8000)
    else
        RM.Notify(rsrc, 'Aufhebung fehlgeschlagen: ' .. tostring(r), 'error')
    end
end

L.Callback('overrideImmunity', function(src, targetArg)
    local target, why = L.Target(src, targetArg, 25.0)
    if not target then return false, why end
    local ok, r = L.Use(src, 'law.override_immunity', { target = target })
    if ok then return true, { done = true } end
    if r ~= 'signoff_required' then return false, r end
    local okR, idOr = L.RequestSignoff(src, 'law.override_immunity', 'override', { targetCid = L.Cid(target) },
        ('Immunitaet aufheben: %s'):format(L.Name(target)), { target = target })
    if not okR then return false, idOr end
    return false, 'signoff_requested'
end, { rate = 2, window = 30000 })

---------------------------------------------------------------------------
-- Buerger-Notruf (/sheriff Text)
---------------------------------------------------------------------------
RegisterCommand(C.Call.Command, function(src, args)
    if src == 0 or not L.Ready or not RM.IsPlayerLoaded(src) then return end
    if not RM.RateLimit(src, 'law_call', 1, 2000) then return end
    local okCd, rest = RM.Cooldown(src, 'law_call', C.Call.Cooldown)
    if not okCd then
        RM.Notify(src, ('Bitte warte noch %d Sekunden.'):format(math.ceil(rest / 1000)), 'error')
        return
    end
    local text = RM.V.Text(table.concat(args or {}, ' '), 160) or 'Hilfe benoetigt'
    local coords = RM.GetCoords(src)
    local n = RM.SafeExport('rm_core_bridge', 'Dispatch', 0, { C.Call.Recipients }, {
        title = 'Notruf an den Sheriff', message = ('%s: %s'):format(L.Name(src), text),
        coords = coords and { x = coords.x, y = coords.y, z = coords.z } or nil, sprite = C.Call.Sprite,
    }) or 0
    if n > 0 then
        RM.Notify(src, 'Dein Notruf wurde an das Gesetz uebermittelt.', 'success')
    else
        RM.ResetCooldown(src, 'law_call')
        RM.Notify(src, 'Derzeit ist kein Gesetzeshueter im Dienst.', 'warning')
    end
    L.Audit(src, 'citizen_call', { text = text, recipients = n }, 0)
end, false)
