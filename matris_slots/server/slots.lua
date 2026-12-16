Slots = {}

local IDENT_PREFIX = Config.IdentifierType .. ':'

--- Macht aus "license:abc", "char2:abc" oder "abc" immer "abc".
function Slots.normalize(identifier)
    if type(identifier) ~= 'string' or identifier == '' then return nil end
    local _, base = DB.parseCharIdentifier(identifier)
    if base then return base end
    if identifier:sub(1, #IDENT_PREFIX) == IDENT_PREFIX then
        return identifier:sub(#IDENT_PREFIX + 1)
    end
    if identifier:find(':', 1, true) then return nil end -- anderer Identifier-Typ
    return identifier
end

--- license-Hash eines verbundenen Spielers, direkt von FiveM (nie vom Client uebergeben).
function Slots.baseFromSource(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    local id = GetPlayerIdentifierByType(src, Config.IdentifierType)
    return id and Slots.normalize(id) or nil
end

local function vipActive(row)
    if not row or not row.vip_tier or not row.vip_expires then return false end
    return (Config.VipSlots[row.vip_tier] or 0) > 0 and row.vip_expires > os.time()
end

--- Berechnet alle Slot-Daten eines Spielers (license-Hash).
function Slots.getInfo(base)
    base = Slots.normalize(base)
    if not base then return nil end
    DB.awaitReady()

    local row = MySQL.single.await('SELECT * FROM `matris_slots_players` WHERE `identifier` = ?', { base }) or {}
    local purchased     = math.min(tonumber(row.purchased) or 0, Config.PurchasableMax)
    local grandfathered = tonumber(row.grandfathered) or 0
    local active        = vipActive(row)
    local vip           = active and Config.VipSlots[row.vip_tier] or 0

    local unlocked = math.min(Config.MaxSlots, math.max(Config.FreeSlots + purchased + vip, grandfathered, Config.FreeSlots))

    return {
        identifier    = base,
        max           = Config.MaxSlots,
        free          = Config.FreeSlots,
        purchased     = purchased,
        purchasableLeft = Config.PurchasableMax - purchased,
        grandfathered = grandfathered,
        vipTier       = active and row.vip_tier or nil,
        vipExpires    = active and row.vip_expires or nil,
        vipSlots      = vip,
        unlocked      = unlocked,
    }
end

function Slots.getUnlocked(base)
    local info = Slots.getInfo(base)
    return info and info.unlocked or Config.FreeSlots
end

function Slots.isSlotUnlocked(base, slot)
    slot = tonumber(slot)
    if not slot or slot < 1 or slot > Config.MaxSlots then return false end
    return slot <= Slots.getUnlocked(base)
end

--- Wird von matris_vip aufgerufen. tier = 'silver'|'gold'|'diamond'|nil, expiresAt = Unix-Zeit.
function Slots.setVipTier(identifier, tier, expiresAt)
    local base = Slots.normalize(identifier)
    if not base then return false end
    if tier ~= nil and not Config.VipSlots[tier] then return false end
    expiresAt = tonumber(expiresAt)
    if tier and not expiresAt then return false end
    DB.awaitReady()

    MySQL.insert.await([[INSERT INTO `matris_slots_players` (`identifier`, `vip_tier`, `vip_expires`) VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE `vip_tier` = VALUES(`vip_tier`), `vip_expires` = VALUES(`vip_expires`)]],
        { base, tier, tier and math.floor(expiresAt) or nil })
    return true
end

-- Exports ---------------------------------------------------------------------
-- Alle Exports sind nur serverseitig vorhanden.
exports('GetSlotInfo', function(identifierOrSource)
    local base = type(identifierOrSource) == 'number' and Slots.baseFromSource(identifierOrSource) or Slots.normalize(identifierOrSource)
    return base and Slots.getInfo(base) or nil
end)

--- Anzahl spielbarer Slots fuer einen verbundenen Spieler (fuer um-multicharacter).
exports('GetAllowedSlots', function(src)
    local base = Slots.baseFromSource(src)
    return base and Slots.getUnlocked(base) or Config.FreeSlots
end)

exports('IsSlotUnlocked', function(src, slot)
    local base = Slots.baseFromSource(src)
    return base and Slots.isSlotUnlocked(base, slot) or false
end)

exports('SetVipTier', function(identifier, tier, expiresAt)
    return Slots.setVipTier(identifier, tier, expiresAt)
end)

-- VIP-Abgleich beim Verbinden (Rueckfall, falls matris_vip einen Aufruf verpasst hat,
-- z. B. weil matris_slots spaeter gestartet wurde).
AddEventHandler('playerJoining', function()
    local src = source
    if GetResourceState('matris_vip') ~= 'started' then return end
    local base = Slots.baseFromSource(src)
    if not base then return end
    local ok, vip = pcall(function() return exports.matris_vip:GetVip(src) end)
    if not ok then return end
    if type(vip) == 'table' and vip.tier and vip.expiresAt then
        Slots.setVipTier(base, vip.tier, vip.expiresAt)
    end
    -- Kein Loeschen bei nil: Ablauf regelt vip_expires, Entzug meldet matris_vip selbst.
end)
