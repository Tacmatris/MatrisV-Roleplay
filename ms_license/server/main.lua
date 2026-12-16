local ox = exports.ox_inventory
MS = {}

-- Mindestversionen (Item-Buttons, Hooks, lib.points, lib.callback)
lib.checkDependency('ox_lib', '3.0.0', true)
lib.checkDependency('ox_inventory', '2.20.0', true)
-- Großschreibung inkl. Umlaute (string.upper kennt nur ASCII)
local UPPER_MAP = { ['ä'] = 'Ä', ['ö'] = 'Ö', ['ü'] = 'Ü', ['é'] = 'É', ['è'] = 'È', ['á'] = 'Á', ['à'] = 'À',
    ['í'] = 'Í', ['ó'] = 'Ó', ['ú'] = 'Ú', ['ñ'] = 'Ñ', ['ç'] = 'Ç', ['ğ'] = 'Ğ', ['ş'] = 'Ş', ['ı'] = 'I',
    ['ć'] = 'Ć', ['č'] = 'Č', ['š'] = 'Š', ['ž'] = 'Ž', ['đ'] = 'Đ', ['ł'] = 'Ł', ['ę'] = 'Ę', ['ą'] = 'Ą' }
local function upper(s)
    s = tostring(s or ''):upper()
    return (s:gsub('[\xC3-\xC5][\x80-\xBF]', function(c) return UPPER_MAP[c] or c end))
end
MS.upper = upper

local MONTHS = { 'JAN', 'FEB', 'MÄR', 'APR', 'MAI', 'JUN', 'JUL', 'AUG', 'SEP', 'OKT', 'NOV', 'DEZ' }

local function fmtDate(d, m, y)
    d, m, y = tonumber(d), tonumber(m), tonumber(y)
    if not (d and m and y and MONTHS[m]) then return nil end
    return ('%02d. %s %d'):format(d, MONTHS[m], y)
end

-- Akzeptiert YYYY-MM-DD, DD.MM.YYYY, DD/MM/YYYY und Timestamps
local function formatDob(v)
    if v == nil or v == '' then return '' end
    if type(v) == 'number' then
        local t = os.date('*t', v > 1e11 and math.floor(v / 1000) or v)
        return fmtDate(t.day, t.month, t.year)
    end
    v = tostring(v)
    local y, m, d = v:match('^(%d%d%d%d)[-/.](%d%d?)[-/.](%d%d?)')
    if not y then d, m, y = v:match('^(%d%d?)[-/.](%d%d?)[-/.](%d%d%d%d)') end
    return (y and fmtDate(d, m, y)) or v:upper()
end

local function expiryDate(years)
    local t = os.date('*t')
    return fmtDate(t.day, t.month, t.year + (years or 5))
end

local function resolveItem(nameOrType)
    if not nameOrType then return nil end
    nameOrType = nameOrType:lower()
    if Config.Licenses[nameOrType] then return nameOrType end
    for item, cfg in pairs(Config.Licenses) do
        if cfg.type == nameOrType then return item end
    end
end

local function validTypes()
    local list = {}
    for _, cfg in pairs(Config.Licenses) do list[#list + 1] = cfg.type end
    table.sort(list)
    return table.concat(list, ', ')
end

--- Erstellt die festen Kartendaten aus dem Charakter von `src`.
local function buildMetadata(src, itemName, base, classes)
    local cfg = Config.Licenses[itemName]
    local char = Bridge.GetCharacter(src)
    if not cfg or not char or not char.firstname then return nil end

    local meta = {}
    if base then for k, v in pairs(base) do meta[k] = v end end
    local first = tostring(char.firstname or '')
    local last  = tostring(char.lastname or '')

    meta.owner       = char.identifier or ('src:' .. src)
    meta.firstname   = upper(first)
    meta.lastname    = upper(last)
    meta.signature   = (first .. ' ' .. last):gsub('^%s+', ''):gsub('%s+$', '')
    meta.dob         = formatDob(char.dob)
    meta.sex         = char.sex or ''
    meta.nationality = (char.nationality and char.nationality ~= '' and tostring(char.nationality) or Config.Nationality)
    meta.nationality = upper(meta.nationality)
    meta.number      = meta.number or ('%06d'):format(math.random(1, 999999))
    meta.expiry      = meta.expiry or expiryDate(cfg.validYears)
    if cfg.type == 'driver' then
        if Driver.Enabled() then
            -- nur bestandene Klassen aus esx_license
            meta.classes = Driver.GetCachedClasses(src) or meta.classes or {}
        else
            meta.classes = classes or meta.classes or cfg.classes
        end
    end
    if Photo.Enabled() and not meta.photo then
        meta.photo = Photo.NewId() -- Foto selbst wird vom Aufrufer gemacht (Photo.Capture)
    end
    meta.description = ('Inhaber: %s %s  \nNr.: %s%s  \nGültig bis: %s'):format(first, last, cfg.prefix or '', meta.number, meta.expiry)
    if meta.issuedBy then
        meta.description = meta.description .. ('  \nAusgestellt von: %s'):format(meta.issuedBy)
    end
    return meta
end

local function cardData(meta)
    return {
        firstname = meta.firstname, lastname = meta.lastname, dob = meta.dob, sex = meta.sex,
        nationality = meta.nationality, expiry = meta.expiry, number = meta.number,
        signature = meta.signature, classes = meta.classes,
        photo = Photo.Get(meta.photo),
    }
end

local function notify(src, type, msg)
    TriggerClientEvent('ms_license:client:notify', src, { type = type, description = msg })
end

-- Leere Karten beim Erstellen direkt mit den Daten des Empfängers versehen
if Config.AutoStamp then
    local filter = {}
    for item in pairs(Config.Licenses) do filter[item] = true end

    ox:registerHook('createItem', function(payload)
        local inv = payload.inventoryId
        if type(inv) ~= 'number' then return end
        local meta = payload.metadata or {}
        if meta.owner then return end
        if Config.Licenses[payload.item.name].dojOnly then return end -- Waffenscheine nur über das DOJ
        local stamped = buildMetadata(inv, payload.item.name, meta)
        -- Neuer Charakter (z.B. Starter-Item aus um-multicharacter): Foto erst nach der
        -- Nationalitäts-Auswahl machen, damit der Charakter fertig gestylt ist.
        if stamped and not Nationality.IsPending(inv) then Photo.CaptureAsync(inv, stamped.photo) end
        return stamped
    end, { itemFilter = filter })
end

-- Spam-Schutz
local lastUse = {}

RegisterNetEvent('ms_license:server:use', function(slotId, target)
    local src = source
    local now = GetGameTimer()
    if lastUse[src] and now - lastUse[src] < 750 then return end
    lastUse[src] = now

    if type(slotId) ~= 'number' then return end
    local item = ox:GetSlot(src, slotId)
    local cfg = item and Config.Licenses[item.name]
    if not cfg then return end

    local meta = item.metadata or {}
    if not meta.owner then
        if cfg.dojOnly then return notify(src, 'error', Config.Locale.not_issued) end
        if not Config.AutoStamp then return end
        local stamped = buildMetadata(src, item.name, meta)
        if not stamped then return notify(src, 'error', Config.Locale.not_loaded) end
        ox:SetMetadata(src, slotId, stamped)
        meta = stamped
    end

    local char = Bridge.GetCharacter(src)
    local isOwner = char and meta.owner == char.identifier

    -- Eigene Karte ohne Foto (alte Karte / Foto fehlgeschlagen): jetzt Foto machen
    if isOwner and Photo.Enabled() and not Photo.Get(meta.photo) then
        if not meta.photo then
            meta.photo = Photo.NewId()
            ox:SetMetadata(src, slotId, meta)
        end
        Photo.Capture(src, meta.photo)
    end

    -- Eigener Führerschein: Klassen mit esx_license abgleichen
    if cfg.type == 'driver' and Driver.Enabled() and Config.DriverSync.UpdateCards then
        if isOwner then
            local classes = Driver.FetchClasses(src)
            if not Driver.SameClasses(meta.classes, classes) then
                meta.classes = classes
                ox:SetMetadata(src, slotId, meta)
            end
        end
    end

    local data = cardData(meta)

    if target then
        target = tonumber(target)
        local srcPed = GetPlayerPed(src)
        local tgtPed = target and GetPlayerPed(target)
        if not target or target == src or not tgtPed or tgtPed == 0 then
            target = nil
        elseif #(GetEntityCoords(srcPed) - GetEntityCoords(tgtPed)) > Config.ShowDistance + 2.0 then
            target = nil
        end
    end

    if target then
        -- Latent: das Foto kann einige KB groß sein
        TriggerLatentClientEvent('ms_license:client:show', target, 500000, cfg.type, data, cfg.label, true)
        notify(src, 'success', Config.Locale.shown:format('der Person', cfg.label))
    else
        TriggerLatentClientEvent('ms_license:client:show', src, 500000, cfg.type, data, cfg.label, false)
    end
end)

AddEventHandler('playerDropped', function() lastUse[source] = nil end)

--- Gibt einem Spieler eine Karte mit seinen eigenen Charakterdaten.
---@param src number
---@param nameOrType string Item-Name (ms_id_card) oder Typ (id, driver, vip, weapon, weapon_ext, weapon_public)
---@param opts? { classes?: string[], metadata?: table, issuedBy?: string }
local function GiveLicense(src, nameOrType, opts)
    opts = opts or {}
    local itemName = resolveItem(nameOrType)
    if not itemName then return false, 'unknown_type' end

    if Config.Licenses[itemName].type == 'driver' and Driver.Enabled() then
        local classes = Driver.FetchClasses(src) -- füllt auch den Cache für buildMetadata
        if Config.DriverSync.RequireClass and #classes == 0 then return false, 'no_classes' end
    end

    local base = opts.metadata or {}
    if opts.issuedBy then base.issuedBy = opts.issuedBy end
    local meta = buildMetadata(src, itemName, base, opts.classes)
    if not meta then return false, 'not_loaded' end

    if not ox:CanCarryItem(src, itemName, 1, meta) then return false, 'inv_full' end
    local ok = ox:AddItem(src, itemName, 1, meta)
    if ok then Photo.CaptureAsync(src, meta.photo) end
    if ok then notify(src, 'success', Config.Locale.received:format(Config.Licenses[itemName].label)) end
    return ok and true or false, ok and nil or 'inv_full'
end
exports('GiveLicense', GiveLicense)

MS.GiveLicense = GiveLicense
MS.notify = notify
MS.resolveItem = resolveItem

--- Alle Karten eines Typs im Inventar, die AUF den Spieler ausgestellt sind.
function MS.GetOwnCards(src, itemName)
    local char = Bridge.GetCharacter(src)
    local list = {}
    if not char then return list end
    for _, item in pairs(ox:Search(src, 'slots', itemName) or {}) do
        if item.metadata and item.metadata.owner == char.identifier then list[#list + 1] = item end
    end
    return list
end

--- Prüft, ob ein Spieler eine Karte besitzt, die auch AUF IHN ausgestellt ist
--- (eine geklaute Karte zählt hier nicht).
exports('HasOwnLicense', function(src, nameOrType)
    local itemName = resolveItem(nameOrType)
    return itemName and #MS.GetOwnCards(src, itemName) > 0 or false
end)

lib.addCommand('givelicense', {
    help = 'Lizenz/Ausweis an einen Spieler ausgeben',
    params = {
        { name = 'target', type = 'playerId', help = 'Spieler-ID' },
        { name = 'typ', type = 'string', help = 'id, driver, vip, weapon, weapon_ext, weapon_public' },
        { name = 'klassen', type = 'string', help = 'Nur Führerschein ohne esx_license-Sync, z.B. M,B,C', optional = true },
    },
    restricted = Config.AdminGroup,
}, function(source, args)
    local classes
    if args.klassen then
        classes = {}
        for c in args.klassen:gmatch('[^,%s]+') do classes[#classes + 1] = c:upper() end
    end

    local ok, err = GiveLicense(args.target, args.typ, { classes = classes })
    local msg
    if ok then
        msg = Config.Locale.given:format(Config.Licenses[resolveItem(args.typ)].label, GetPlayerName(args.target))
    elseif err == 'unknown_type' then
        msg = Config.Locale.unknown_type:format(validTypes())
    else
        msg = Config.Locale[err] or err
    end

    if source > 0 then
        notify(source, ok and 'success' or 'error', msg)
    else
        print(('[ms_license] %s'):format(msg))
    end
end)
