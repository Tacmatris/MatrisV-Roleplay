--[[
    rm_postal_stagecoach :: server/main.lua
    Kern: Hilfen, Postfaecher, Briefe, Telegramme, Pakete, Lesen, Postfach leeren, Umzug, Ansicht.

    Post-Status (rm_post_mail.status, jeder Wechsel ist ein bedingtes UPDATE):
      Telegramm: queued -> ready (Telegrafist oder Amt nach NpcAfterSeconds)
      Brief/Paket: waiting (am Absendeamt) -> ready (NPC-Kutsche nach Laufzeit)  |  waiting -> bagged (Postkutscher) -> ready
      ready -> delivered (Eilbote, Brieftraeger, Postfach leeren)  |  ready -> out (Zustelltasche) -> delivered
    Gegenstaende verlassen das Inventar beim Aufgeben (RM.Cargo.Take). Ausgegeben wird erst nach dem Statuswechsel.
    Briefe und Telegramme tragen nur Nummer und Schluessel in den Metadaten; Text und Absender stehen in der Datenbank.
    Ein nachgemachter Brief hat keinen passenden Schluessel und zeigt keinen Poststempel.
]]

Post = { Ready = false, Boxes = {}, Codes = {}, OfficeById = {}, Graph = nil, InCourier = {}, Intercepts = {}, Signoffs = {} }
local P = Post
local C = Config
local L = PostLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function P.Audit(src, action, data, sev) RM.Audit(src, 'postal', action, data, sev or 0) end
function P.Cid(src) return src and RM.GetCid(src) or nil end
function P.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function P.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function P.Count(src, item) return L.Int(RM.Bridge.GetItemCount(src, item)) end
function P.Money(c) return RM.FormatMoney(c) end
function P.Office(id) return P.OfficeById[id] end
function P.OfficeLabel(id) local o = P.OfficeById[id] return o and o.label or tostring(id) end

function P.Has(src, cap, ctx)
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx) == true
end
function P.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    ctx = ctx or {}
    ctx.coords = ctx.coords or RM.GetCoords(src)
    return RM.Jobs.UseCapability(src, cap, ctx)
end
function P.JobExists(job)
    return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, job) ~= nil
end

--- Amt, an dessen Schalter (kind = 'counter') oder Haltestelle (kind = 'coach') der Spieler steht
function P.OfficeAt(src, kind)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    kind = kind or 'counter'
    local radius = kind == 'coach' and C.Travel.BoardRadius or (C.Radius + 1.5)
    for _, o in ipairs(C.Offices) do
        local p = o[kind]
        if p and #(pos - vector3(p.x, p.y, p.z)) <= radius then return o end
    end
    return nil
end

function P.Minutes(a, b)
    if a == b then return 0 end
    local r = RM.Routes.Find(P.Graph, a, b)
    return r and r.minutes or nil
end

--- Einnahmen: Stadtanteil an die Stadt des Amts, Rest an die Kasse des Jobs (ohne Job komplett an die Stadt)
function P.Revenue(officeId, amount, job, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    local o = P.Office(officeId)
    local city = o and o.city or 'state'
    local cityPart, rest = L.Split(amount, C.Revenue.CityShare)
    if rest > 0 and P.JobExists(job) and RM.Jobs.AddJobFunds(job, rest, reason) then rest = 0 end
    if cityPart + rest > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, cityPart + rest, reason) end
end

--- Praemie aus einer Job-Kasse (nur wenn gedeckt; kein neues Geld)
function P.Bonus(job, src, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 or not P.JobExists(job) then return 0 end
    if not RM.Jobs.RemoveJobFunds(job, amount, reason) then return 0 end
    if not RM.Bridge.AddMoney(src, amount, 'cash', reason) then
        RM.Jobs.AddJobFunds(job, amount, reason .. '_refund')
        return 0
    end
    return amount
end

function P.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not P.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

function P.Target(src, target, radius)
    target = RM.V.ServerId(target)
    if not target or target == src or not GetPlayerName(target) or not RM.IsPlayerLoaded(target) then return nil, 'invalid_target' end
    local a, b = RM.GetCoords(src), RM.GetCoords(target)
    if not a or not b or #(a - b) > (radius or 3.0) then return nil, 'target_too_far' end
    return target
end

---------------------------------------------------------------------------
-- Postfaecher
---------------------------------------------------------------------------
function P.Box(cid)
    if not cid then return nil end
    local b = P.Boxes[cid]
    if b == nil then
        local r = MySQL.single.await('SELECT code, office FROM rm_post_boxes WHERE cid = ?', { cid })
        b = r and { code = r.code, office = r.office } or false
        P.Boxes[cid] = b
        if b then P.Codes[b.code] = cid end
    end
    return b or nil
end

function P.CidOfBox(code)
    code = L.ParseBox(code)
    if not code then return nil end
    if P.Codes[code] then return P.Codes[code], code end
    local cid = MySQL.scalar.await('SELECT cid FROM rm_post_boxes WHERE code = ?', { code })
    if cid then P.Codes[code] = cid end
    return cid, code
end

function P.EnsureBox(src, office)
    local cid = P.Cid(src)
    local b = P.Box(cid)
    if b then return b end
    return RM.WithLock('post_box_new:' .. office.id, function()
        for _ = 1, 5 do
            local n = L.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_post_boxes WHERE office = ?', { office.id })) + C.Boxes.Start + math.random(0, 3)
            local code = L.BoxCode(office.code, n)
            local ok = pcall(MySQL.insert.await, 'INSERT INTO rm_post_boxes (cid, code, office, name, created_at) VALUES (?, ?, ?, ?, ?)',
                { cid, code, office.id, P.Name(src), now() })
            if ok and MySQL.scalar.await('SELECT code FROM rm_post_boxes WHERE cid = ?', { cid }) == code then
                P.Boxes[cid] = { code = code, office = office.id }
                P.Codes[code] = cid
                P.Audit(src, 'box_created', { code = code, office = office.id })
                return P.Boxes[cid]
            end
        end
        return nil
    end)
end

---------------------------------------------------------------------------
-- Uebergabe von Post an einen Spieler (alles oder nichts, Statuswechsel zuerst)
---------------------------------------------------------------------------
function P.MailItem(r)
    local item = r.kind == 'telegram' and C.Items.Telegram or C.Items.Letter
    local label = (r.kind == 'telegram' and 'Telegramm von %s' or 'Brief von %s'):format(r.from_name)
    local desc = r.subject ~= '' and ('Betreff: %s'):format(r.subject) or tostring(r.body):sub(1, 120)
    return item, { label = label:sub(1, 64), description = desc:sub(1, 200), rm_mail = { id = L.Int(r.id), key = r.mail_key } }
end

--- Rueckgabe: true | false, Grund
function P.HandOver(src, r, fromStatus, toStatus, reason)
    local where = 'UPDATE rm_post_mail SET status = ?, updated_at = ? WHERE id = ? AND status = ?'
    if r.kind == 'parcel' then
        local list = RM.Cargo.Decode(r.items)
        if not list then return false, 'mail_broken' end
        if not RM.Cargo.CanGive(src, list) then return false, 'cannot_carry' end
        if MySQL.update.await(where, { toStatus, now(), r.id, fromStatus }) ~= 1 then return false, 'mail_changed' end
        if not RM.Cargo.Give(src, list, reason) then
            MySQL.update.await(where, { fromStatus, now(), r.id, toStatus })
            return false, 'cannot_carry'
        end
    else
        local item, meta = P.MailItem(r)
        if not RM.Bridge.CanCarryItem(src, item, 1, meta) then return false, 'cannot_carry' end
        if MySQL.update.await(where, { toStatus, now(), r.id, fromStatus }) ~= 1 then return false, 'mail_changed' end
        if not RM.Bridge.AddItem(src, item, 1, meta, nil, reason) then
            MySQL.update.await(where, { fromStatus, now(), r.id, toStatus })
            return false, 'cannot_carry'
        end
    end
    return true
end

local function insertMail(m)
    return MySQL.insert.await([[INSERT INTO rm_post_mail (kind, mail_key, from_cid, from_name, from_box, to_box, to_cid, from_office, to_office,
        subject, body, items, weight, fee, courier, status, eta, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
        m.kind, L.Key(math.random), m.from_cid, m.from_name, m.from_box, m.to_box, m.to_cid, m.from_office, m.to_office,
        m.subject or '', m.body or '', m.items, m.weight or 0, m.fee or 0, m.courier and 1 or 0, m.status, m.eta or 0, now(), now() })
end

local function hourCount(cid, kind)
    return L.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_post_mail WHERE from_cid = ? AND kind = ? AND created_at > ?', { cid, kind, now() - 3600 }))
end

--- Gemeinsame Pruefungen fuer Absender und Empfaenger. Rueckgabe: office, myBox, toCid, toCode, toBox | nil, Grund
local function prepare(src, toCode)
    local office = P.OfficeAt(src, 'counter')
    if not office then return nil, 'not_at_counter' end
    local mine = P.EnsureBox(src, office)
    if not mine then return nil, 'box_failed' end
    local toCid, code = P.CidOfBox(toCode)
    if not code then return nil, 'invalid_box' end
    if not toCid then return nil, 'unknown_box' end
    local toBox = P.Box(toCid)
    if not toBox or not P.Office(toBox.office) then return nil, 'unknown_box' end
    return office, mine, toCid, code, toBox
end

---------------------------------------------------------------------------
-- Brief
---------------------------------------------------------------------------
P.Callback('sendLetter', function(src, toCode, subject, text, courier)
    local office, mine, toCid, code, toBox = prepare(src, toCode)
    if not office then return false, mine end
    subject = L.CleanLine(subject, C.Letters.MaxSubject)
    text = L.CleanText(text, C.Letters.MaxText)
    if #text < 3 then return false, 'text_too_short' end
    courier = courier == true and C.Courier.Enabled
    local cid = P.Cid(src)
    if hourCount(cid, 'letter') >= C.Letters.PerHour then return false, 'too_many_letters' end
    if C.Letters.NeedPaper and P.Count(src, C.Items.Paper) < 1 then return false, 'need_paper' end
    local minutes = P.Minutes(office.id, toBox.office)
    if not minutes then return false, 'no_route' end
    local fee = C.Letters.Postage + (courier and C.Letters.CourierFee or 0)
    return RM.WithLock('post_send:' .. cid, function()
        if not RM.Bridge.RemoveMoney(src, fee, 'cash', 'post_letter') then return false, 'insufficient_funds' end
        if C.Letters.NeedPaper and not RM.Bridge.RemoveItem(src, C.Items.Paper, 1, nil, nil, 'post_letter_paper') then
            RM.Bridge.AddMoney(src, fee, 'cash', 'post_letter_refund')
            return false, 'need_paper'
        end
        local ready = minutes == 0
        local id = insertMail({ kind = 'letter', from_cid = cid, from_name = P.Name(src), from_box = mine.code, to_box = code, to_cid = toCid,
            from_office = office.id, to_office = toBox.office, subject = subject, body = text, fee = fee, courier = courier,
            status = ready and 'ready' or 'waiting', eta = L.MailEta(now(), minutes, C.Mail.EtaFactor) })
        if not id then
            RM.Bridge.AddMoney(src, fee, 'cash', 'post_letter_refund')
            if C.Letters.NeedPaper then RM.Bridge.AddItem(src, C.Items.Paper, 1, nil, nil, 'post_letter_refund') end
            return false, 'db_error'
        end
        P.Revenue(office.id, fee, C.Job, ('post_letter:%d'):format(id))
        P.Audit(src, 'letter_sent', { id = id, to = code, courier = courier })
        if ready and P.OnReady then P.OnReady(id) end
        return true, { view = P.View(src), result = { label = ('Brief an %s aufgegeben'):format(code), amount = fee } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Telegramm
---------------------------------------------------------------------------
P.Callback('sendTelegram', function(src, toCode, text)
    local office, mine, toCid, code, toBox = prepare(src, toCode)
    if not office then return false, mine end
    text = L.CleanLine(text, C.Telegrams.MaxLength)
    local words = L.Words(text)
    if words < 1 then return false, 'text_too_short' end
    if words > C.Telegrams.MaxWords then return false, 'too_many_words' end
    local cid = P.Cid(src)
    if hourCount(cid, 'telegram') >= C.Telegrams.PerHour then return false, 'too_many_telegrams' end
    local price = L.TelegramPrice(text, C.Telegrams)
    return RM.WithLock('post_send:' .. cid, function()
        if not RM.Bridge.RemoveMoney(src, price, 'cash', 'post_telegram') then return false, 'insufficient_funds' end
        local id = insertMail({ kind = 'telegram', from_cid = cid, from_name = P.Name(src), from_box = mine.code, to_box = code, to_cid = toCid,
            from_office = office.id, to_office = toBox.office, body = text, fee = price, courier = true,
            status = 'queued', eta = now() + C.Telegrams.NpcAfterSeconds })
        if not id then
            RM.Bridge.AddMoney(src, price, 'cash', 'post_telegram_refund')
            return false, 'db_error'
        end
        P.Revenue(office.id, price, C.TelegraphJob, ('post_telegram:%d'):format(id))
        for _, op in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, C.TelegraphJob) or {}) do
            RM.Notify(op.source, ('Neues Telegramm in der Warteschlange (%s -> %s).'):format(office.label, P.OfficeLabel(toBox.office)), 'info')
        end
        P.Audit(src, 'telegram_sent', { id = id, to = code, words = words })
        return true, { view = P.View(src), result = { label = ('Telegramm an %s aufgegeben'):format(code), amount = price } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Paket
---------------------------------------------------------------------------
P.Callback('sendParcel', function(src, toCode, picks)
    local office, mine, toCid, code, toBox = prepare(src, toCode)
    if not office then return false, mine end
    local cid = P.Cid(src)
    local minutes = P.Minutes(office.id, toBox.office)
    if not minutes then return false, 'no_route' end
    return RM.WithLock('post_send:' .. cid, function()
        local open = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_post_mail WHERE from_cid = ? AND kind = 'parcel' AND status IN ('waiting','bagged','ready')", { cid }))
        if open >= C.Parcels.MaxOpen then return false, 'too_many_parcels' end
        local okT, list, weight = RM.Cargo.Take(src, picks, { maxStacks = C.Parcels.MaxStacks, maxWeight = C.Parcels.MaxWeight, deny = C.Parcels.Deny, reason = 'post_parcel' })
        if not okT then return false, list end
        local fee = L.ParcelFee(weight, minutes, C.Parcels)
        if not RM.Bridge.RemoveMoney(src, fee, 'cash', 'post_parcel') then
            RM.Cargo.Give(src, list, 'post_parcel_refund')
            return false, 'insufficient_funds'
        end
        local ready = minutes == 0
        local id = insertMail({ kind = 'parcel', from_cid = cid, from_name = P.Name(src), from_box = mine.code, to_box = code, to_cid = toCid,
            from_office = office.id, to_office = toBox.office, subject = RM.Cargo.Summary(list, 3):sub(1, 80), body = '', items = RM.Cargo.Encode(list),
            weight = weight, fee = fee, status = ready and 'ready' or 'waiting', eta = L.MailEta(now(), minutes, C.Mail.EtaFactor) })
        if not id then
            RM.Bridge.AddMoney(src, fee, 'cash', 'post_parcel_refund')
            RM.Cargo.Give(src, list, 'post_parcel_refund')
            return false, 'db_error'
        end
        P.Revenue(office.id, fee, C.Job, ('post_parcel:%d'):format(id))
        P.Audit(src, 'parcel_sent', { id = id, to = code, weight = weight, fee = fee, items = #list })
        return true, { view = P.View(src), result = { label = ('Paket an %s aufgegeben'):format(code), amount = fee } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Lesen (Briefe und Telegramme aus dem Inventar)
---------------------------------------------------------------------------
local function mailItems(src)
    local out = {}
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and (it.name == C.Items.Letter or it.name == C.Items.Telegram) then
            local m = type(it.metadata) == 'table' and it.metadata or {}
            out[#out + 1] = { slot = it.slot, kind = it.name == C.Items.Telegram and 'telegram' or 'letter', label = m.label or it.label or it.name,
                description = m.description or '', stamped = type(m.rm_mail) == 'table' }
        end
    end
    table.sort(out, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    return out
end

P.Callback('read', function(src, slot)
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    local it
    for _, x in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(x) == 'table' and x.slot == slot then it = x break end
    end
    if not it or (it.name ~= C.Items.Letter and it.name ~= C.Items.Telegram) then return false, 'invalid_slot' end
    local m = type(it.metadata) == 'table' and it.metadata or {}
    local ref = type(m.rm_mail) == 'table' and m.rm_mail or nil
    local r = ref and math.tointeger(tonumber(ref.id)) and MySQL.single.await('SELECT * FROM rm_post_mail WHERE id = ?', { math.tointeger(tonumber(ref.id)) }) or nil
    if not r or type(ref.key) ~= 'string' or r.mail_key ~= ref.key then
        return true, { stamped = false, label = m.label or it.label, text = m.description or '' }
    end
    return true, { stamped = true, kind = r.kind, kindLabel = L.KIND[r.kind], from = r.from_name, fromBox = r.from_box, to = r.to_box,
        subject = r.subject, text = r.body, office = P.OfficeLabel(r.from_office), date = L.Int(r.created_at) }
end, { rate = 10, window = 10000 })

---------------------------------------------------------------------------
-- Postfach leeren, Umzug
---------------------------------------------------------------------------
P.Callback('collect', function(src)
    local office = P.OfficeAt(src, 'counter')
    if not office then return false, 'not_at_counter' end
    local cid = P.Cid(src)
    local box = P.EnsureBox(src, office)
    if not box then return false, 'box_failed' end
    if box.office ~= office.id then return false, 'wrong_office' end
    return RM.WithLock('post_collect:' .. cid, function()
        local rows = MySQL.query.await("SELECT * FROM rm_post_mail WHERE to_cid = ? AND status = 'ready' ORDER BY id LIMIT 30", { cid }) or {}
        if #rows == 0 then return false, 'box_empty' end
        local got, full = 0, false
        for _, r in ipairs(rows) do
            if not P.InCourier[L.Int(r.id)] then
                local ok, why = P.HandOver(src, r, 'ready', r.kind == 'parcel' and 'collected' or 'delivered', 'post_collect')
                if ok then got = got + 1 elseif why == 'cannot_carry' then full = true end
            end
        end
        if got == 0 then return false, full and 'cannot_carry' or 'box_empty' end
        P.Audit(src, 'box_collected', { count = got })
        return true, { view = P.View(src), result = { label = full and ('%d Sendung(en) entnommen, der Rest passt nicht mehr'):format(got) or ('%d Sendung(en) entnommen'):format(got) } }
    end)
end, { rate = 4, window = 10000 })

P.Callback('moveBox', function(src)
    local office = P.OfficeAt(src, 'counter')
    if not office then return false, 'not_at_counter' end
    local cid = P.Cid(src)
    local box = P.EnsureBox(src, office)
    if not box then return false, 'box_failed' end
    if box.office == office.id then return false, 'same_office' end
    if not RM.Bridge.RemoveMoney(src, C.Boxes.MoveFee, 'cash', 'post_box_move') then return false, 'insufficient_funds' end
    MySQL.update.await('UPDATE rm_post_boxes SET office = ?, moved_at = ? WHERE cid = ?', { office.id, now(), cid })
    box.office = office.id
    P.Revenue(office.id, C.Boxes.MoveFee, C.Job, 'post_box_move')
    P.Audit(src, 'box_moved', { code = box.code, office = office.id })
    return true, { view = P.View(src), result = { label = ('Postfach %s jetzt in %s'):format(box.code, office.label), amount = C.Boxes.MoveFee } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function rowOut(r, forSender)
    return { id = L.Int(r.id), kind = r.kind, kindLabel = L.KIND[r.kind], status = r.status, statusLabel = L.STATUS[r.status] or r.status,
        to = r.to_box, from = r.from_name, fromBox = r.from_box, subject = r.subject, fromOffice = P.OfficeLabel(r.from_office),
        toOffice = P.OfficeLabel(r.to_office), eta = L.Int(r.eta), created = L.Int(r.created_at), fee = forSender and L.Int(r.fee) or nil }
end
P.RowOut = rowOut

function P.View(src)
    local office = P.OfficeAt(src, 'counter') or P.OfficeAt(src, 'coach')
    local cid = P.Cid(src)
    local box = office and P.EnsureBox(src, office) or P.Box(cid)
    local inbox, sent = {}, {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_post_mail WHERE to_cid = ? AND status IN ('queued','waiting','bagged','ready','out') ORDER BY id DESC LIMIT 30", { cid }) or {}) do
        inbox[#inbox + 1] = rowOut(r, false)
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_post_mail WHERE from_cid = ? AND created_at > ? ORDER BY id DESC LIMIT 20', { cid, now() - 3 * 86400 }) or {}) do
        sent[#sent + 1] = rowOut(r, true)
    end
    local inv = {}
    if office then
        for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
            if type(it) == 'table' and it.name and L.Int(it.count) > 0 and RM.Cargo.Allowed(it.name, C.Parcels.Deny) then
                inv[#inv + 1] = { slot = it.slot, label = (type(it.metadata) == 'table' and it.metadata.label) or it.label or it.name, count = L.Int(it.count), weight = L.Int(it.weight) }
            end
        end
        table.sort(inv, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    end
    local offices = {}
    for _, o in ipairs(C.Offices) do offices[#offices + 1] = { id = o.id, label = o.label, minutes = office and P.Minutes(office.id, o.id) or nil } end
    local view = {
        office = office and { id = office.id, label = office.label, atCounter = P.OfficeAt(src, 'counter') ~= nil, atCoach = P.OfficeAt(src, 'coach') ~= nil } or nil,
        box = box and { code = box.code, office = box.office, officeLabel = P.OfficeLabel(box.office) } or nil,
        inbox = inbox, sent = sent, letters = mailItems(src), inventory = inv, offices = offices,
        prices = { postage = C.Letters.Postage, courier = C.Letters.CourierFee, perWord = C.Telegrams.PerWord, telegramMin = C.Telegrams.Minimum,
            maxWords = C.Telegrams.MaxWords, parcel = { base = C.Parcels.BaseFee, perKg = C.Parcels.PerKg, perMinute = C.Parcels.PerMinute },
            moveFee = C.Boxes.MoveFee, maxText = C.Letters.MaxText, maxSubject = C.Letters.MaxSubject, maxStacks = C.Parcels.MaxStacks,
            maxWeight = C.Parcels.MaxWeight, needPaper = C.Letters.NeedPaper, courierEnabled = C.Courier.Enabled },
        paper = P.Count(src, C.Items.Paper),
        caps = { deliver = P.Has(src, C.Caps.Deliver), drive = P.Has(src, C.Caps.Drive), operate = P.Has(src, C.Caps.Operate), intercept = P.Has(src, C.Caps.Intercept) },
    }
    if P.ExtendView then P.ExtendView(src, view, office) end
    return view
end

P.Callback('view', function(src) return true, P.View(src) end, { rate = 10, window = 10000 })

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
exports('IsReady', function() return P.Ready == true end)
exports('GetBoxOf', function(cid)
    local b = P.Box(cid)
    return b and { code = b.code, office = b.office } or nil
end)
--- Systembrief an eine Figur (z. B. Bescheide anderer Module). Kostenlos, liegt sofort im Fach des Heimatamts.
exports('SendSystemLetter', function(toCid, fromName, subject, text)
    if not P.Ready then return false, 'not_ready' end
    local box = P.Box(tostring(toCid or ''))
    if not box then return false, 'no_box' end
    text = L.CleanText(text, C.Letters.MaxText)
    if #text < 1 then return false, 'text_too_short' end
    local id = insertMail({ kind = 'letter', from_cid = 'system', from_name = RM.V.Text(fromName, 64) or 'Amt', from_box = '', to_box = box.code,
        to_cid = toCid, from_office = box.office, to_office = box.office, subject = L.CleanLine(subject, C.Letters.MaxSubject), body = text,
        status = 'ready', eta = now() })
    if id and P.OnReady then P.OnReady(id) end
    return id ~= nil, id
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
RegisterCommand(C.Commands.Read, function(src)
    if src <= 0 or not P.Ready then return end
    TriggerClientEvent(RES .. ':openRead', src)
end, false)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_postal_stagecoach: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_postal.sql' }) then
        RM.Log('ERROR', 'rm_postal_stagecoach: Migration fehlgeschlagen.')
        return
    end
    for _, o in ipairs(C.Offices) do P.OfficeById[o.id] = o end
    for _, r in ipairs(C.Routes) do
        for _, o in ipairs(r.offices) do
            if not P.OfficeById[o] then RM.Log('ERROR', 'rm_postal_stagecoach: Strecke %s nennt unbekanntes Amt %s', r.id, o) end
        end
    end
    P.Graph = RM.Routes.Build(C.Routes, 'offices')
    MySQL.update.await("UPDATE rm_post_mail SET status = 'ready', carrier_cid = '' WHERE status = 'out'")
    P.Ready = true
    RM.Log('INFO', 'rm_postal_stagecoach bereit: %d Aemter, %d Strecken.', #C.Offices, #C.Routes)
end)
