-- Bürgeramt: Karten beantragen und Passfoto erneuern.
-- Waffenscheine (dojOnly) gibt es hier nie.
local L = Config.Locale
local ox = exports.ox_inventory
local busy = {}

local function nearOffice(src)
    local coords = GetEntityCoords(GetPlayerPed(src))
    for _, loc in ipairs(Config.Office.Locations) do
        if #(coords - loc.coords) < 10.0 then return true end
    end
    return false
end

local function officePrice(itemName)
    local cfg = Config.Licenses[itemName]
    if not cfg or cfg.dojOnly then return nil end
    local price = Config.Office.Licenses[cfg.type]
    return type(price) == 'number' and price or nil
end

-- Sortierte Liste der Karten für das Menü
local order = {}
for item, cfg in pairs(Config.Licenses) do order[#order + 1] = item end
table.sort(order, function(a, b) return Config.Licenses[a].label < Config.Licenses[b].label end)

lib.callback.register('ms_license:office:getOptions', function(src)
    if not nearOffice(src) then return false end
    local list = {}
    for _, item in ipairs(order) do
        local cfg = Config.Licenses[item]
        local price = officePrice(item)
        if cfg.dojOnly then
            list[#list + 1] = { type = cfg.type, label = cfg.label, dojOnly = true }
        elseif price then
            list[#list + 1] = {
                type = cfg.type, label = cfg.label, price = price,
                has = not Config.Office.AllowDuplicate and #MS.GetOwnCards(src, item) > 0,
            }
        end
    end
    return { licenses = list, photoPrice = Config.Office.PhotoPrice }
end)

lib.callback.register('ms_license:office:apply', function(src, licType)
    if busy[src] then return false end
    if not nearOffice(src) then return false, 'too_far' end

    local itemName = MS.resolveItem(licType)
    local price = itemName and officePrice(itemName)
    if not price then return false, 'not_available' end
    if not Config.Office.AllowDuplicate and #MS.GetOwnCards(src, itemName) > 0 then return false, 'already_have' end

    busy[src] = true
    if not Bridge.RemoveMoney(src, Config.Office.Account, price) then
        busy[src] = nil
        return false, 'no_money'
    end

    local ok, err = MS.GiveLicense(src, itemName) -- macht auch das Passfoto
    if not ok then Bridge.AddMoney(src, Config.Office.Account, price) end -- Geld zurück
    busy[src] = nil

    if ok and price > 0 then MS.notify(src, 'inform', L.paid:format(price)) end
    return ok, err
end)

lib.callback.register('ms_license:office:photo', function(src)
    if busy[src] then return false end
    if not nearOffice(src) then return false, 'too_far' end

    local cards = {}
    for item in pairs(Config.Licenses) do
        for _, card in ipairs(MS.GetOwnCards(src, item)) do cards[#cards + 1] = card end
    end
    if #cards == 0 then return false, 'no_cards' end

    local price = Config.Office.PhotoPrice or 0
    busy[src] = true
    if not Bridge.RemoveMoney(src, Config.Office.Account, price) then
        busy[src] = nil
        return false, 'no_money'
    end

    local img = Photo.TakeImage(src)
    if not img then
        Bridge.AddMoney(src, Config.Office.Account, price)
        busy[src] = nil
        return false, 'photo_failed'
    end

    for _, card in ipairs(cards) do
        local meta = card.metadata
        if not meta.photo then
            meta.photo = Photo.NewId()
            ox:SetMetadata(src, card.slot, meta)
        end
        Photo.Store(meta.photo, img)
    end
    busy[src] = nil

    if price > 0 then MS.notify(src, 'inform', L.paid:format(price)) end
    return true, #cards
end)

AddEventHandler('playerDropped', function() busy[source] = nil end)
