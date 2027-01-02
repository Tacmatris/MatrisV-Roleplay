-- Merkt sich Modell, Gesicht, Kleidung und Waffen und stellt sie beim Aussteigen wieder her.
local FREEMODE = { [joaat('mp_m_freemode_01')] = true, [joaat('mp_f_freemode_01')] = true }
local UNARMED = joaat('WEAPON_UNARMED')

local WEAPONS = {}
for name in ([[
DAGGER BAT BOTTLE CROWBAR FLASHLIGHT GOLFCLUB HAMMER HATCHET KNUCKLE KNIFE MACHETE SWITCHBLADE NIGHTSTICK WRENCH
BATTLEAXE POOLCUE STONE_HATCHET PISTOL PISTOL_MK2 COMBATPISTOL APPISTOL STUNGUN PISTOL50 SNSPISTOL SNSPISTOL_MK2
HEAVYPISTOL VINTAGEPISTOL FLAREGUN MARKSMANPISTOL REVOLVER REVOLVER_MK2 DOUBLEACTION CERAMICPISTOL NAVYREVOLVER
MICROSMG SMG SMG_MK2 ASSAULTSMG COMBATPDW MACHINEPISTOL MINISMG PUMPSHOTGUN PUMPSHOTGUN_MK2 SAWNOFFSHOTGUN
ASSAULTSHOTGUN BULLPUPSHOTGUN MUSKET HEAVYSHOTGUN DBSHOTGUN AUTOSHOTGUN COMBATSHOTGUN ASSAULTRIFLE ASSAULTRIFLE_MK2
CARBINERIFLE CARBINERIFLE_MK2 ADVANCEDRIFLE SPECIALCARBINE SPECIALCARBINE_MK2 BULLPUPRIFLE BULLPUPRIFLE_MK2
COMPACTRIFLE MILITARYRIFLE HEAVYRIFLE TACTICALRIFLE MG COMBATMG COMBATMG_MK2 GUSENBERG SNIPERRIFLE HEAVYSNIPER
HEAVYSNIPER_MK2 MARKSMANRIFLE MARKSMANRIFLE_MK2 GRENADE BZGAS SMOKEGRENADE FLARE MOLOTOV STICKYBOMB PROXMINE PIPEBOMB
SNOWBALL BALL PETROLCAN FIREEXTINGUISHER
]]):gmatch('%S+') do WEAPONS[#WEAPONS + 1] = joaat('WEAPON_' .. name) end

local saved

local function headBlend(ped)
    local i, f = Citizen.PointerValueIntInitialized, Citizen.PointerValueFloatInitialized
    return { Citizen.InvokeNative(0x2746BD9D88C5C5D0, ped, i(0), i(0), i(0), i(0), i(0), i(0), f(0.0), f(0.0), f(0.0)) }
end

function saveSkin()
    local ped = PlayerPedId()
    -- ox_inventory verwaltet die gezogene Waffe selbst
    local ox = GetResourceState('ox_inventory') == 'started'
    if ox then TriggerEvent('ox_inventory:disarm', true) end

    local s = {
        model = GetEntityModel(ped), health = GetEntityHealth(ped), maxHealth = GetEntityMaxHealth(ped),
        armour = GetPedArmour(ped), comps = {}, props = {}, weapons = {},
    }
    for i = 0, 11 do
        s.comps[i] = { GetPedDrawableVariation(ped, i), GetPedTextureVariation(ped, i), GetPedPaletteVariation(ped, i) }
    end
    for _, i in ipairs({ 0, 1, 2, 6, 7 }) do s.props[i] = { GetPedPropIndex(ped, i), GetPedPropTextureIndex(ped, i) } end

    if FREEMODE[s.model] then
        s.blend, s.features, s.overlays = headBlend(ped), {}, {}
        for i = 0, 19 do s.features[i] = GetPedFaceFeature(ped, i) end
        for i = 0, 12 do
            local ok, value, colorType, first, second, opacity = GetPedHeadOverlayData(ped, i)
            if ok then s.overlays[i] = { value, opacity, colorType, first, second } end
        end
        s.hair, s.highlight, s.eyes = GetPedHairColor(ped), GetPedHairHighlightColor(ped), GetPedEyeColor(ped)
    end
    if not ox then
        for _, w in ipairs(WEAPONS) do
            if HasPedGotWeapon(ped, w, false) then s.weapons[#s.weapons + 1] = { w, GetAmmoInPedWeapon(ped, w) } end
        end
    end
    saved = s
    -- Modell geladen halten, damit das Zurückwechseln auch beim Stoppen der Resource sofort klappt
    RequestModel(s.model)
end

local function finishPed(ped, s)
    SetEntityMaxHealth(ped, s.maxHealth)
    SetEntityHealth(ped, s.health)
    SetPedArmour(ped, s.armour)
    SetCurrentPedWeapon(ped, UNARMED, true)
end

function wearSuit(hash)
    SetPlayerModel(PlayerId(), hash)
    local ped = PlayerPedId()
    SetPedDefaultComponentVariation(ped)
    finishPed(ped, saved)
    return ped
end

-- force: das Ped wurde von außen ersetzt (Respawn), dann nichts überschreiben
function restoreSkin(force)
    local s = saved
    saved = nil
    if not s or force then return end
    local dead = IsEntityDead(PlayerPedId())
    s.health = dead and 0 or GetEntityHealth(PlayerPedId())
    SetPlayerModel(PlayerId(), s.model)
    local ped = PlayerPedId()
    SetPedDefaultComponentVariation(ped)
    if s.blend then
        local b = s.blend
        SetPedHeadBlendData(ped, b[1], b[2], b[3], b[4], b[5], b[6], b[7] + 0.0, b[8] + 0.0, b[9] + 0.0, false)
        for i, v in pairs(s.features) do SetPedFaceFeature(ped, i, v + 0.0) end
        for i, o in pairs(s.overlays) do
            SetPedHeadOverlay(ped, i, o[1], o[2] + 0.0)
            SetPedHeadOverlayColor(ped, i, o[3], o[4], o[5])
        end
        SetPedHairColor(ped, s.hair, s.highlight)
        SetPedEyeColor(ped, s.eyes)
    end
    for i, c in pairs(s.comps) do SetPedComponentVariation(ped, i, c[1], c[2], c[3]) end
    for i, p in pairs(s.props) do
        if p[1] < 0 then ClearPedProp(ped, i) else SetPedPropIndex(ped, i, p[1], p[2], true) end
    end
    for _, w in ipairs(s.weapons) do GiveWeaponToPed(ped, w[1], w[2], false, false) end
    finishPed(ped, s)
    SetModelAsNoLongerNeeded(s.model)
    Config.AfterRestore()
end
