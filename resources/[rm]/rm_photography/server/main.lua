--[[
    rm_photography :: server/main.lua
    Kamera im Feld, Dunkelkammer (Entwicklung, Abzuege), Studio-Portraits, Presseausweise. Zeitung: server/paper.lua.

    Anti-Exploit:
      - Motive, Ort, Region, Wetter und Zeit bestimmt der Server (Positionen, Heading); der Client liefert nur eine Bildunterschrift.
      - Belichtete Platte traegt nur eine Aufnahme-ID; Entwicklung ist ein bedingtes UPDATE (exposed -> developed), also genau einmal.
      - Fotografien, Ausweise und Zeitungen sind signierte Dokumente (rm_core_bridge) - Faelschungen fallen bei der Pruefung auf.
      - Sperrbereiche: Capability press.photograph_restricted UND gueltiger, eigener Presseausweis.
      - Portrait: Zustimmung und Zahlung der Kundschaft, Rueckzahlung bei jedem Fehler danach.
]]

Photo = { Ready = false, Busy = {}, Cooldown = {} }
local P = Photo
local C = Config
local I = Config.Items
local L = PhotoLogic
local RES = GetCurrentResourceName()

local StudioById = {}
for _, s in ipairs(C.Studios) do StudioById[s.id] = s end
P.StudioById = StudioById

function P.Now() return os.time() end
function P.Cid(src) return src and RM.GetCid(src) or nil end
function P.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function P.Audit(src, action, data, sev) RM.Audit(src, 'photography', action, data, sev or 0) end
function P.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function P.DateText(t) return os.date('%d.%m.1899, %H:%M Uhr', t) end

function P.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not P.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

---------------------------------------------------------------------------
-- Job-Creator
---------------------------------------------------------------------------
function P.HasJob() return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) ~= nil end
function P.Has(src, cap)
    if not P.HasJob() then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) }) == true
end
function P.Use(src, cap)
    if not P.HasJob() then return false, 'no_job' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) })
end
function P.IsMember(src) return P.HasJob() and RM.SafeExport('rm_job_creator', 'IsMember', false, src, C.Job) == true end
function P.Role(src)
    for _, m in ipairs(RM.SafeExport('rm_job_creator', 'GetMemberships', {}, src) or {}) do
        if m.name == C.Job then return m.gradeLabel or 'Mitarbeiter' end
    end
    return 'Mitarbeiter'
end

--- Einnahmen: Abgabe an die Stadt, Rest in die Redaktionskasse (ohne Job: Stadtkasse)
function P.Income(city, gross, kind, reason)
    gross = L.Int(gross)
    if gross <= 0 then return 0 end
    local tax = 0
    if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, city, kind, gross, reason)) end
    if tax < 0 or tax > gross then tax = 0 end
    local net = gross - tax
    if not (P.HasJob() and RM.Jobs.AddJobFunds(C.Job, net, reason)) then
        RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, net, reason)
    end
    return tax
end

---------------------------------------------------------------------------
-- Presseausweis-Pruefung (eigener, gueltiger Ausweis im Inventar)
---------------------------------------------------------------------------
function P.HasPass(src)
    local cid = P.Cid(src)
    for _, d in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, I.Pass, { type = 'press_pass' }) or {}) do
        if d.status == 'valid' and d.doc and d.doc.holder_cid == cid then return true, d.doc end
    end
    return false
end

---------------------------------------------------------------------------
-- Zeitaufwand (serverseitig)
---------------------------------------------------------------------------
function P.Timed(src, seconds, label, anim)
    if P.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    P.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 1.5 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
    end
    P.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

P.Callback('pCancel', function(src)
    if P.Busy[src] then P.Busy[src].cancelled = true end
    return true
end, { rate = 10, window = 10000 })

AddEventHandler('playerDropped', function()
    local src = source
    if P.Busy[src] then P.Busy[src].cancelled = true end
end)

---------------------------------------------------------------------------
-- Ort, Wetter, Motive
---------------------------------------------------------------------------
local regionLabels
local function regionLabel(key)
    if not regionLabels then
        regionLabels = {}
        for _, r in ipairs(RM.SafeExport('rm_core_bridge', 'GetRegions', {}) or {}) do regionLabels[r.key] = r.label end
    end
    return regionLabels[key] or key
end

function P.Scene(pos)
    local region = RM.SafeExport('rm_core_bridge', 'GetRegionAt', 'unknown', pos) or 'unknown'
    local place = L.NearestPlace(C.Places, pos, C.Camera.PlaceRadius)
    local w = RM.SafeExport('rm_core_bridge', 'GetWeather', 'SUNNY', region) or 'SUNNY'
    return { region = region, regionLabel = regionLabel(region), place = place and place.label or ('bei ' .. regionLabel(region)),
        weather = C.Weather and C.Weather[w] or C.WeatherLabels[w] or string.lower(tostring(w)) }
end

function P.DisplayName(viewer, target)
    if RM.IsStarted('rm_immersion') then
        local n = RM.SafeExport('rm_immersion', 'GetDisplayName', nil, viewer, target)
        if type(n) == 'string' and n ~= '' then return n end
    end
    return 'eine unbekannte Person'
end

local function heading(src)
    local ok, h = pcall(GetEntityHeading, GetPlayerPed(src))
    return ok and tonumber(h) or 0.0
end

function P.SubjectsFor(src, pos)
    local list = {}
    for _, id in ipairs(RM.GetPlayersInRadius(pos, C.Camera.ViewDistance, src) or {}) do
        local c = RM.GetCoords(id)
        if c then list[#list + 1] = { id = id, x = c.x, y = c.y, z = c.z } end
    end
    local out = {}
    for _, s in ipairs(L.Subjects(pos, heading(src), list, C.Camera.ViewDistance, C.Camera.ConeDegrees, C.Camera.MaxSubjects)) do
        out[#out + 1] = P.DisplayName(src, s.id)
    end
    return out
end

--- Belichtete Platte ins Inventar (Aufnahme-Zeile zuerst; bei Fehler zurueck)
function P.Expose(src, rec)
    local id = MySQL.insert.await([[INSERT INTO rm_photo_exposures (cid, name, kind, place, region, weather, subjects, caption, restricted, x, y, z, taken_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { rec.cid, rec.name, rec.kind, rec.place, rec.region, rec.weather, RM.JsonEncode(rec.subjects),
        rec.caption or '', rec.restricted, rec.pos.x, rec.pos.y, rec.pos.z, rec.taken })
    if not id then return false, 'db_error' end
    local meta = { label = ('Belichtete Platte (%s)'):format(rec.place), description = ('Aufgenommen %s. Noch nicht entwickelt.'):format(P.DateText(rec.taken)), rm_photo = id }
    if not RM.Bridge.AddItem(src, I.Exposed, 1, meta, nil, 'photo_expose') then
        MySQL.update.await('DELETE FROM rm_photo_exposures WHERE id = ?', { id })
        return false, 'inventory_full'
    end
    return true, id
end

---------------------------------------------------------------------------
-- Kamera im Feld (jede Person mit Kamera und Platte)
---------------------------------------------------------------------------
P.Callback('pShoot', function(src, caption)
    local cid = P.Cid(src)
    if not cid then return false, 'not_loaded' end
    if P.Count(src, I.Camera) < 1 then return false, 'no_camera' end
    if P.Count(src, I.Plate) < 1 then return false, 'no_plate' end
    local now = P.Now()
    if (P.Cooldown[cid] or 0) > now then return false, 'camera_cooldown' end
    caption = caption ~= nil and L.Clean(tostring(caption), C.Camera.CaptionMax) or ''
    if caption == nil then return false, 'invalid_caption' end
    local pos = RM.GetCoords(src)
    if not pos then return false, 'not_loaded' end
    local zone = L.Restricted(C.Restricted, pos)
    if zone then
        if not P.Has(src, 'press.photograph_restricted') then return false, 'restricted_area' end
        if not P.HasPass(src) then return false, 'no_press_pass' end
    end
    local okT, whyT = P.Timed(src, C.Camera.SetupSeconds, 'Belichten - stillhalten', 'camera')
    if not okT then return false, whyT end
    P.Cooldown[cid] = P.Now() + C.Camera.CooldownSeconds
    pos = RM.GetCoords(src)
    local scene = P.Scene(pos)
    local subjects = P.SubjectsFor(src, pos)
    if not RM.Bridge.RemoveItem(src, I.Plate, 1, nil, nil, 'photo_expose') then return false, 'no_plate' end
    local ok, id = P.Expose(src, { cid = cid, name = P.Name(src), kind = 'field', place = scene.place, region = scene.region, weather = scene.weather,
        subjects = subjects, caption = caption, restricted = zone and zone.id or nil, pos = pos, taken = P.Now() })
    if not ok then
        RM.Bridge.AddItem(src, I.Plate, 1, nil, nil, 'photo_expose_refund')
        return false, id
    end
    P.Audit(src, 'shoot', { exposure = id, subjects = #subjects, restricted = zone and zone.id or nil })
    return true, { id = id, place = scene.place, subjects = #subjects }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Studio
---------------------------------------------------------------------------
local function atStudio(src, id, spot)
    local s = StudioById[RM.V.Key(id, 32) or '']
    if not s then return nil, 'invalid_studio' end
    if not RM.IsNear(src, s[spot or 'counter'], C.Radius + 2.0) then return nil, 'not_at_studio' end
    return s
end
P.AtStudio = atStudio

local function exposedPlates(src)
    local out = {}
    local slots = RM.Bridge.SearchItems(src, 'slots', I.Exposed)
    if type(slots) ~= 'table' then return out end
    for _, s in pairs(slots) do
        if type(s) == 'table' and type(s.metadata) == 'table' and tonumber(s.metadata.rm_photo) then
            out[#out + 1] = { slot = s.slot, id = tonumber(s.metadata.rm_photo), label = s.metadata.label }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function P.MyPhotos(src)
    local out = {}
    for _, d in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, I.Photo, { type = 'photograph' }) or {}) do
        local data = d.doc and d.doc.data or {}
        out[#out + 1] = { serial = d.doc.serial, status = d.status, statusLabel = d.statusLabel, photo = tonumber(data.photo), place = data.place,
            region = data.region, weather = data.weather, taken = tonumber(data.taken), subjects = data.subjects, caption = data.caption, by = data.by,
            kind = data.kind, copy = data.copy == 'yes', holder = d.doc.holder }
    end
    return out
end

local function nearbyCustomers(src, s)
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(s.portrait, C.Portrait.CustomerRadius, src) or {}) do
        out[#out + 1] = { id = id, name = P.DisplayName(src, id) }
    end
    return out
end

local function nearbyMembers(src, s)
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(s.counter, 6.0, nil) or {}) do
        if P.IsMember(id) then out[#out + 1] = { id = id, name = P.Name(id), role = P.Role(id), self = id == src } end
    end
    return out
end

function P.StudioView(src, s)
    local can = { photograph = P.Has(src, 'press.photograph'), publish = P.Has(src, 'press.publish'), pass = P.Has(src, 'press.issue_pass') }
    local v = {
        studio = s.id, label = s.label, can = can, member = P.IsMember(src), plates = P.Count(src, I.Plate), chemicals = P.Count(src, I.Chemicals),
        camera = P.Count(src, I.Camera) > 0, exposed = exposedPlates(src), photos = P.MyPhotos(src), now = P.Now(),
        limits = { priceMin = C.Portrait.PriceMin, priceMax = C.Portrait.PriceMax, reprintFee = C.Darkroom.ReprintFee, paper = {
            headlineMax = C.Paper.HeadlineMax, sublineMax = C.Paper.SublineMax, articles = C.Paper.Articles, titleMax = C.Paper.ArticleTitleMax,
            bodyMax = C.Paper.ArticleBodyMax, photos = C.Paper.Photos, priceMin = C.Paper.PriceMin, priceMax = C.Paper.PriceMax, defaultPrice = C.Paper.DefaultPrice } },
    }
    if can.photograph then v.customers = nearbyCustomers(src, s) end
    if can.pass then
        v.members = nearbyMembers(src, s)
        v.passes = {}
        for i, r in ipairs(MySQL.query.await("SELECT serial, holder_name, role, issued_at, valid_until, status FROM rm_photo_passes ORDER BY issued_at DESC LIMIT 20") or {}) do
            v.passes[i] = { serial = r.serial, holder = r.holder_name, role = r.role, issued = tonumber(r.issued_at), validUntil = tonumber(r.valid_until),
                status = (r.status == 'valid' and tonumber(r.valid_until) < P.Now()) and 'expired' or r.status }
        end
    end
    if Paper and Paper.Recent then v.editions = Paper.Recent(6) end
    return v
end

local function ok(src, s, label) return true, { view = P.StudioView(src, s), result = label and { label = label } or nil } end

P.Callback('pStudio', function(src, id)
    local s, err = atStudio(src, id)
    if not s then return false, err end
    return true, P.StudioView(src, s)
end)

---------------------------------------------------------------------------
-- Dunkelkammer (press.photograph)
---------------------------------------------------------------------------
P.Callback('pDevelop', function(src, id, slot)
    local s, err = atStudio(src, id, 'darkroom')
    if not s then return false, err end
    if not P.Has(src, 'press.photograph') then return false, 'no_capability' end
    slot = RM.V.Int(slot, 1, 1000)
    local plate
    for _, p in ipairs(exposedPlates(src)) do if p.slot == slot then plate = p end end
    if not plate then return false, 'no_exposed_plate' end
    if P.Count(src, I.Chemicals) < C.Darkroom.ChemicalsPerPlate then return false, 'no_chemicals' end
    local row = MySQL.single.await("SELECT * FROM rm_photo_exposures WHERE id = ? AND status = 'exposed'", { plate.id })
    if not row then return false, 'plate_spoiled' end
    local okT, whyT = P.Timed(src, C.Darkroom.DevelopSeconds, 'Platte entwickeln', 'darkroom')
    if not okT then return false, whyT end
    return RM.WithLock('photo:dev:' .. plate.id, function()
        local n = MySQL.update.await("UPDATE rm_photo_exposures SET status = 'developed', developed_by = ?, developed_at = ? WHERE id = ? AND status = 'exposed'",
            { P.Cid(src), P.Now(), plate.id })
        if (n or 0) ~= 1 then return false, 'plate_spoiled' end
        local function revert() MySQL.update.await("UPDATE rm_photo_exposures SET status = 'exposed', developed_by = NULL, developed_at = NULL WHERE id = ?", { plate.id }) end
        if not RM.Bridge.RemoveItem(src, I.Exposed, 1, nil, slot, 'photo_develop') then revert() return false, 'no_exposed_plate' end
        if not RM.Bridge.RemoveItem(src, I.Chemicals, C.Darkroom.ChemicalsPerPlate, nil, nil, 'photo_develop') then
            RM.Bridge.AddItem(src, I.Exposed, 1, { label = plate.label, rm_photo = plate.id }, nil, 'photo_develop_refund')
            revert()
            return false, 'no_chemicals'
        end
        local subjects = RM.JsonDecode(row.subjects, {}) or {}
        local okD, serial = P.IssuePhoto(src, row, subjects, P.Cid(src), P.Name(src), false)
        if not okD then
            RM.Bridge.AddItem(src, I.Exposed, 1, { label = plate.label, rm_photo = plate.id }, nil, 'photo_develop_refund')
            RM.Bridge.AddItem(src, I.Chemicals, C.Darkroom.ChemicalsPerPlate, nil, nil, 'photo_develop_refund')
            revert()
            return false, serial
        end
        MySQL.update.await('UPDATE rm_photo_exposures SET photo_serial = ? WHERE id = ?', { serial, plate.id })
        P.Audit(src, 'develop', { exposure = plate.id, serial = serial })
        return ok(src, s, 'Die Fotografie ist entwickelt.')
    end)
end)

--- Signierte Fotografie fuer holderSrc ausstellen. row = rm_photo_exposures-Zeile
function P.IssuePhoto(holderSrc, row, subjects, holderCid, holderName, copy)
    local taken = tonumber(row.taken_at) or P.Now()
    local desc = L.Describe(subjects, row.place, row.weather, P.DateText(taken))
    local subjText = L.Clean(table.concat(subjects, ', '), 250) or ''
    return RM.SafeExport('rm_core_bridge', 'IssueDocument', false, holderSrc, I.Photo, {
        type = 'photograph', holder_cid = holderCid, holder = holderName, issuer_job = C.Job,
        data = { photo = tonumber(row.id), kind = row.kind, place = row.place, region = row.region, weather = row.weather, taken = taken,
            subjects = subjText, caption = row.caption or '', by = row.name, copy = copy and 'yes' or 'no' },
    }, { label = ((row.kind == 'portrait') and 'Portrait: ' or 'Fotografie: ') .. tostring(row.place):sub(1, 48) .. (copy and ' (Abzug)' or ''),
        description = (row.caption ~= nil and row.caption ~= '' and (row.caption .. ' - ') or '') .. desc })
end

P.Callback('pReprint', function(src, id, serial)
    local s, err = atStudio(src, id, 'darkroom')
    if not s then return false, err end
    if not P.Has(src, 'press.photograph') then return false, 'no_capability' end
    serial = type(serial) == 'string' and serial:match('^[%w%-]+$') and serial or nil
    if not serial then return false, 'invalid_photo' end
    local orig
    for _, p in ipairs(P.MyPhotos(src)) do if p.serial == serial and p.status == 'valid' then orig = p end end
    if not orig or not orig.photo then return false, 'invalid_photo' end
    if P.Count(src, I.Chemicals) < C.Darkroom.ReprintChemicals then return false, 'no_chemicals' end
    local row = MySQL.single.await("SELECT * FROM rm_photo_exposures WHERE id = ? AND status = 'developed'", { orig.photo })
    if not row then return false, 'invalid_photo' end
    local okT, whyT = P.Timed(src, C.Darkroom.ReprintSeconds, 'Abzug anfertigen', 'darkroom')
    if not okT then return false, whyT end
    if C.Darkroom.ReprintFee > 0 and not RM.Bridge.RemoveMoney(src, C.Darkroom.ReprintFee, 'cash', 'photo_reprint') then return false, 'not_enough_money' end
    if not RM.Bridge.RemoveItem(src, I.Chemicals, C.Darkroom.ReprintChemicals, nil, nil, 'photo_reprint') then
        if C.Darkroom.ReprintFee > 0 then RM.Bridge.AddMoney(src, C.Darkroom.ReprintFee, 'cash', 'photo_reprint_refund') end
        return false, 'no_chemicals'
    end
    local subjects = {}
    for n in tostring(orig.subjects or ''):gmatch('[^,]+') do subjects[#subjects + 1] = n:gsub('^%s+', '') end
    local okD, why = P.IssuePhoto(src, row, subjects, P.Cid(src), P.Name(src), true)
    if not okD then
        RM.Bridge.AddItem(src, I.Chemicals, C.Darkroom.ReprintChemicals, nil, nil, 'photo_reprint_refund')
        if C.Darkroom.ReprintFee > 0 then RM.Bridge.AddMoney(src, C.Darkroom.ReprintFee, 'cash', 'photo_reprint_refund') end
        return false, why
    end
    if C.Darkroom.ReprintFee > 0 then P.Income(s.city, C.Darkroom.ReprintFee, C.Portrait.TaxKind, 'photo_reprint') end
    P.Audit(src, 'reprint', { exposure = row.id, serial = why })
    return ok(src, s, 'Abzug angefertigt.')
end)

---------------------------------------------------------------------------
-- Studio-Portrait (press.photograph): Zustimmung + Zahlung der Kundschaft
---------------------------------------------------------------------------
P.Callback('pPortrait', function(src, id, target, price)
    local s, err = atStudio(src, id, 'portrait')
    if not s then return false, err end
    if not P.Has(src, 'press.photograph') then return false, 'no_capability' end
    target = RM.V.ServerId(target)
    if not target or target == src then return false, 'invalid_target' end
    price = RM.V.Int(price, C.Portrait.PriceMin, C.Portrait.PriceMax)
    if not price then return false, 'invalid_price' end
    if not RM.IsNear(target, s.portrait, C.Portrait.CustomerRadius) then return false, 'customer_not_here' end
    if P.Count(src, I.Camera) < 1 then return false, 'no_camera' end
    if P.Count(src, I.Plate) < 1 then return false, 'no_plate' end
    if P.Count(src, I.Chemicals) < C.Darkroom.ChemicalsPerPlate then return false, 'no_chemicals' end
    local tcid = P.Cid(target)
    if not tcid then return false, 'invalid_target' end
    if P.Busy[target] or P.Busy[src] then return false, 'busy' end
    local yes = RM.AskClient(target, RES .. ':ask', C.Portrait.AskTimeout, {
        title = s.label, text = ('Portrait fuer %s anfertigen lassen?'):format(RM.FormatMoney(price)) })
    if yes ~= true then return false, 'customer_declined' end
    if not RM.Bridge.RemoveMoney(target, price, 'cash', 'photo_portrait') then return false, 'customer_no_money' end
    local function refund(why)
        RM.Bridge.AddMoney(target, price, 'cash', 'photo_portrait_refund')
        RM.Notify(target, 'Das Portrait ist misslungen - Ihr bekommt Euer Geld zurueck.', 'info')
        return false, why
    end
    TriggerClientEvent(RES .. ':pose', target, { seconds = C.Portrait.Seconds })
    local okT, whyT = P.Timed(src, C.Portrait.Seconds, 'Portrait belichten', 'camera')
    if not okT then return refund(whyT) end
    if not RM.IsNear(target, s.portrait, C.Portrait.CustomerRadius) then return refund('customer_not_here') end
    if not RM.Bridge.RemoveItem(src, I.Plate, 1, nil, nil, 'photo_portrait') then return refund('no_plate') end
    if not RM.Bridge.RemoveItem(src, I.Chemicals, C.Darkroom.ChemicalsPerPlate, nil, nil, 'photo_portrait') then
        RM.Bridge.AddItem(src, I.Plate, 1, nil, nil, 'photo_portrait_refund')
        return refund('no_chemicals')
    end
    local scene = P.Scene(s.portrait)
    local name = P.DisplayName(src, target)
    local now = P.Now()
    local exId = MySQL.insert.await([[INSERT INTO rm_photo_exposures (cid, name, kind, place, region, weather, subjects, caption, x, y, z, taken_at, status, developed_by, developed_at)
        VALUES (?, ?, 'portrait', ?, ?, ?, ?, ?, ?, ?, ?, ?, 'developed', ?, ?)]], { P.Cid(src), P.Name(src), s.label, scene.region, 'Studio', RM.JsonEncode({ name }),
        'Studio-Portrait', s.portrait.x, s.portrait.y, s.portrait.z, now, P.Cid(src), now })
    local row = { id = exId, kind = 'portrait', place = s.label, region = scene.region, weather = 'Studio', caption = 'Studio-Portrait', name = P.Name(src), taken_at = now }
    local okD, serial = false, 'db_error'
    if exId then okD, serial = P.IssuePhoto(target, row, { name }, tcid, P.Name(target), false) end
    if not okD then
        RM.Bridge.AddItem(src, I.Plate, 1, nil, nil, 'photo_portrait_refund')
        RM.Bridge.AddItem(src, I.Chemicals, C.Darkroom.ChemicalsPerPlate, nil, nil, 'photo_portrait_refund')
        if exId then MySQL.update.await('DELETE FROM rm_photo_exposures WHERE id = ?', { exId }) end
        return refund(serial)
    end
    MySQL.update.await('UPDATE rm_photo_exposures SET photo_serial = ? WHERE id = ?', { serial, exId })
    local tax = P.Income(s.city, price, C.Portrait.TaxKind, 'photo_portrait')
    RM.Notify(target, 'Euer Portrait ist fertig.', 'success')
    P.Audit(src, 'portrait', { customer = tcid, price = price, tax = tax, serial = serial })
    return ok(src, s, ('Portrait verkauft (%s).'):format(RM.FormatMoney(price)))
end, { rate = 3, window = 20000 })

---------------------------------------------------------------------------
-- Presseausweise (press.issue_pass)
---------------------------------------------------------------------------
P.Callback('pIssuePass', function(src, id, target)
    local s, err = atStudio(src, id)
    if not s then return false, err end
    if not P.Has(src, 'press.issue_pass') then return false, 'no_capability' end
    target = RM.V.ServerId(target)
    if not target or not RM.IsNear(target, s.counter, 6.0) then return false, 'invalid_target' end
    if not P.IsMember(target) then return false, 'not_a_member' end
    local tcid = P.Cid(target)
    local has = P.HasPass(target)
    if has then return false, 'already_has_pass' end
    local role = P.Role(target)
    local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, target, I.Pass, {
        type = 'press_pass', holder_cid = tcid, holder = P.Name(target), issuer_job = C.Job, valid_days = C.Pass.ValidDays,
        data = { outlet = C.Outlet, role = role },
    }, { label = 'Presseausweis ' .. C.Outlet, description = ('%s - %s. Gueltig %d Tage.'):format(P.Name(target), role, C.Pass.ValidDays) })
    if not okD then return false, serial end
    local now = P.Now()
    MySQL.insert.await('INSERT INTO rm_photo_passes (serial, holder_cid, holder_name, role, issued_by, issued_at, valid_until) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { serial, tcid, P.Name(target), role, P.Cid(src), now, now + C.Pass.ValidDays * 86400 })
    if target ~= src then RM.Notify(target, 'Ihr habt einen Presseausweis erhalten.', 'success') end
    P.Audit(src, 'issue_pass', { holder = tcid, serial = serial }, 1)
    return ok(src, s, 'Presseausweis ausgestellt.')
end)

P.Callback('pRevokePass', function(src, id, serial)
    local s, err = atStudio(src, id)
    if not s then return false, err end
    if not P.Has(src, 'press.issue_pass') then return false, 'no_capability' end
    serial = type(serial) == 'string' and serial:match('^[%w%-]+$') and serial or nil
    if not serial then return false, 'invalid_pass' end
    local n = MySQL.update.await("UPDATE rm_photo_passes SET status = 'revoked' WHERE serial = ? AND status = 'valid'", { serial })
    if (n or 0) ~= 1 then return false, 'invalid_pass' end
    RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, serial, 'press_pass_revoked', src)
    P.Audit(src, 'revoke_pass', { serial = serial }, 1)
    return ok(src, s, 'Presseausweis widerrufen.')
end)

---------------------------------------------------------------------------
-- Album (/fotos)
---------------------------------------------------------------------------
P.Callback('pPhotos', function(src)
    return true, { photos = P.MyPhotos(src), now = P.Now() }
end)

---------------------------------------------------------------------------
-- Exporte und Start
---------------------------------------------------------------------------
exports('IsReady', function() return P.Ready end)
exports('HasPressPass', function(src) return (P.HasPass(tonumber(src))) end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_photography.sql' }) then
        RM.Log('ERROR', 'rm_photography: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    P.Ready = true
    if not P.HasJob() then RM.Log('WARN', 'rm_photography: Job %s fehlt im Job-Creator - Studio, Dunkelkammer und Zeitung sind gesperrt.', C.Job) end
end)
