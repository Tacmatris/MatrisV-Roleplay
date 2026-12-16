-- Client-Bridge: Outfits, Waffen, Inventar-Sperre
CBridge = {}

local function started(r) return GetResourceState(r) == 'started' end
CBridge.oxInventory = Config.Inventory == 'ox_inventory' or (Config.Inventory == 'auto' and started('ox_inventory'))

function CBridge.isMale(ped)
    return GetEntityModel(ped or cache.ped) == `mp_m_freemode_01`
end

---------------------------------------------------------------------
-- Outfits (Komponenten sichern / setzen / wiederherstellen)
---------------------------------------------------------------------
function CBridge.saveOutfit(ped)
    ped = ped or cache.ped
    local saved = { comps = {}, props = {} }
    for i = 0, 11 do
        saved.comps[i] = { GetPedDrawableVariation(ped, i), GetPedTextureVariation(ped, i), GetPedPaletteVariation(ped, i) }
    end
    for _, p in ipairs({ 0, 1, 2, 6, 7 }) do
        saved.props[p] = { GetPedPropIndex(ped, p), GetPedPropTextureIndex(ped, p) }
    end
    return saved
end

function CBridge.restoreOutfit(saved, ped)
    if not saved then return end
    ped = ped or cache.ped
    for i, c in pairs(saved.comps) do SetPedComponentVariation(ped, i, c[1], c[2], c[3]) end
    for p, v in pairs(saved.props) do
        if v[1] == -1 then ClearPedProp(ped, p) else SetPedPropIndex(ped, p, v[1], v[2], true) end
    end
end

--- outfit = { male = {{comp, drawable, texture}, ...}, female = {...} } oder direkt Liste
function CBridge.applyOutfit(outfit, ped)
    ped = ped or cache.ped
    local list = outfit.male and (CBridge.isMale(ped) and outfit.male or outfit.female) or outfit
    for _, c in ipairs(list or {}) do SetPedComponentVariation(ped, c[1], c[2], c[3] or 0, 0) end
    return list
end

--- true, wenn alle Komponenten noch dem Outfit entsprechen
function CBridge.outfitMatches(list, ped)
    ped = ped or cache.ped
    for _, c in ipairs(list or {}) do
        if GetPedDrawableVariation(ped, c[1]) ~= c[2] or GetPedTextureVariation(ped, c[1]) ~= (c[3] or 0) then return false end
    end
    return true
end

---------------------------------------------------------------------
-- Waffen / Inventar
---------------------------------------------------------------------
function CBridge.disarm()
    if CBridge.oxInventory then TriggerEvent('ox_inventory:disarm', true) end
    SetCurrentPedWeapon(cache.ped, `WEAPON_UNARMED`, true)
end

--- Temporär ausgegebene Waffe (Metadaten freizeit = true) ausrüsten
function CBridge.equipTempWeapon(weapon)
    weapon = weapon:upper()
    if CBridge.oxInventory then
        local timeout = GetGameTimer() + 3000
        while GetGameTimer() < timeout do
            for _, s in pairs(exports.ox_inventory:Search('slots', weapon) or {}) do
                if s.metadata and s.metadata.freizeit then
                    exports.ox_inventory:useSlot(s.slot)
                    return true
                end
            end
            Wait(200)
        end
        return false
    end
    local hash = joaat(weapon)
    if not HasPedGotWeapon(cache.ped, hash, false) then GiveWeaponToPed(cache.ped, hash, 250, false, true) end
    SetCurrentPedWeapon(cache.ped, hash, true)
    return true
end

--- Inventar blockieren (ox_inventory: invBusy; andere über Statebag abfragbar)
function CBridge.lockInventory(state)
    LocalPlayer.state:set('invBusy', state, false)
    LocalPlayer.state:set('freizeitInvLock', state, true)
end

--- Outfit-Sperre (für Kleidungs-/Emote-Scripts: exports.matris_freizeit:IsOutfitLocked())
local outfitLocked = false
function CBridge.lockOutfit(state)
    outfitLocked = state
    LocalPlayer.state:set('freizeitOutfitLock', state, true)
end
exports('IsOutfitLocked', function() return outfitLocked end)

-- Kleidungs-Menüs gängiger Scripts blockieren, solange die Sperre aktiv ist
for _, ev in ipairs({
    'illenium-appearance:client:openClothingShopMenu', 'illenium-appearance:client:openOutfitMenu',
    'fivem-appearance:clothingShop', 'qb-clothing:client:openMenu', 'qb-clothing:client:openOutfitMenu',
    'esx_skin:openSaveableMenu', 'esx_skin:openMenu', 'rpemotes:client:ChangeClothing',
}) do
    AddEventHandler(ev, function()
        if outfitLocked then lib.notify({ description = _L('outfit_locked'), type = 'error' }) end
    end)
end
