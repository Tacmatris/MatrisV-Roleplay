if not lib then return end

local Weapon = {}
local Items = require 'modules.items.client'
local Utils = require 'modules.utils.client'

-- RDR3 add/remove reasons
local ADD_REASON_DEFAULT = `ADD_REASON_DEFAULT`
local REMOVE_REASON_DEFAULT = `REMOVE_REASON_DEFAULT`

-- RDR3 weapon attach points
local ATTACH_HAND_PRIMARY = 0

---Ammo type hash used for the current ammo item of a weapon.
---@param item table
---@param ammoName? string
---@return number?
local function getAmmoTypeHash(ammoName)
    local ammo = ammoName and Items[ammoName]

    if ammo and ammo.ammotype then
        return joaat(ammo.ammotype)
    end
end

Weapon.GetAmmoTypeHash = getAmmoTypeHash

---Gives the weapon to the player ped using the RDR3 signature.
---@param ped number
---@param hash number
---@param ammo number
local function giveWeapon(ped, hash, ammo)
    -- GiveWeaponToPed(ped, weaponHash, ammoCount, bForceInHand, bForceInHolster, attachPoint, bAllowMultipleCopies, p7, p8, addReason, bIgnoreUnlocks, permanentDegradation, p12)
    GiveWeaponToPed(ped, hash, ammo or 0, true, true, ATTACH_HAND_PRIMARY, false, 0.5, 1.0, ADD_REASON_DEFAULT, true, 0.0, false)
end

Weapon.GiveToPed = giveWeapon

function Weapon.Equip(item, data, noWeaponAnim)
    local playerPed = cache.ped
    local sleep

    if client.weaponanims and not noWeaponAnim and data.anim then
        local coords = GetEntityCoords(playerPed, true)
        sleep = data.anim[3] or 800
        Utils.PlayAnimAdvanced(sleep, data.anim[1], data.anim[2], coords.x, coords.y, coords.z, 0, 0, GetEntityHeading(playerPed), 8.0, 3.0, sleep * 2, 50, 0.1)
    end

    item.hash = data.hash
    item.ammo = data.ammoname
    item.melee = Utils.IsMeleeWeapon(data.hash) and 0 or nil
    item.timer = 0
    item.throwable = data.throwable
    item.group = GetWeapontypeGroup(item.hash)

    local ammo = item.metadata.ammo or item.throwable and 1 or 0

    giveWeapon(playerPed, data.hash, 0)

    if item.metadata.components then
        for i = 1, #item.metadata.components do
            local componentItem = Items[item.metadata.components[i]]
            local components = componentItem and componentItem.client?.component

            if components then
                for v = 1, #components do
                    local component = type(components[v]) == 'string' and joaat(components[v]) or components[v]

                    if not HasPedGotWeaponComponent(playerPed, component, data.hash) then
                        GiveWeaponComponentToPed(playerPed, component, data.hash, true)
                    end
                end
            end
        end
    end

    -- Gunsmith components handed out by VORP resources (createWeapon comps), stored as names or hashes
    if type(item.metadata.vorpComps) == 'table' then
        for _, value in pairs(item.metadata.vorpComps) do
            local list = type(value) == 'table' and value or { value }

            for i = 1, #list do
                local component = type(list[i]) == 'string' and joaat(list[i]) or list[i]

                if type(component) == 'number' and component ~= 0 then
                    GiveWeaponComponentToPed(playerPed, component, data.hash, true)
                end
            end
        end
    end

    -- Select the special ammo type (e.g. express / high velocity) before adding ammo
    local ammoTypeHash = getAmmoTypeHash(item.metadata.specialAmmo or (type(data.ammoname) == 'table' and data.ammoname[1] or data.ammoname))

    if ammoTypeHash then
        Citizen.InvokeNative(0xCC9C4393523833E2, playerPed, data.hash, ammoTypeHash) -- _SET_AMMO_TYPE_FOR_PED_WEAPON
    end

    SetCurrentPedWeapon(playerPed, data.hash, true, ATTACH_HAND_PRIMARY, false, false)

    if ammoTypeHash then
        Citizen.InvokeNative(0x5FD1E1F011E76D7E, playerPed, ammoTypeHash, ammo) -- SET_PED_AMMO_BY_TYPE
    end

    SetPedAmmo(playerPed, data.hash, ammo)

    if not item.throwable and ammo > 0 then
        local clipSize = GetMaxAmmoInClip(playerPed, data.hash, true)
        SetAmmoInClip(playerPed, data.hash, math.min(ammo, clipSize))
    end

    TriggerEvent('ox_inventory:currentWeapon', item)

    if client.weaponnotify then
        Utils.ItemNotify({ item, 'ui_equipped' })
    end

    return item, sleep
end

function Weapon.Disarm(currentWeapon, noAnim)
    local ped = cache.ped

    if currentWeapon?.timer then
        currentWeapon.timer = nil

        TriggerServerEvent('ox_inventory:updateWeapon')
        SetPedAmmo(ped, currentWeapon.hash, 0)

        local ammoTypeHash = getAmmoTypeHash(currentWeapon.metadata.specialAmmo or (type(currentWeapon.ammo) == 'table' and currentWeapon.ammo[1] or currentWeapon.ammo))

        if ammoTypeHash then
            Citizen.InvokeNative(0x5FD1E1F011E76D7E, ped, ammoTypeHash, 0) -- SET_PED_AMMO_BY_TYPE
        end

        if client.weaponanims and not noAnim then
            local item = Items[currentWeapon.name]

            if item?.anim then
                local coords = GetEntityCoords(ped, true)
                local sleep = item.anim[6] or 800
                Utils.PlayAnimAdvanced(sleep, item.anim[4], item.anim[5], coords.x, coords.y, coords.z, 0, 0, GetEntityHeading(ped), 8.0, 3.0, sleep, 50, 0)
            end
        end

        if client.weaponnotify then
            Utils.ItemNotify({ currentWeapon, 'ui_holstered' })
        end

        TriggerEvent('ox_inventory:currentWeapon')
    end

    Utils.WeaponWheel()

    -- Holster first so the ped does not keep a weapon model in hand
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true, ATTACH_HAND_PRIMARY, false, false)
    RemoveAllPedWeapons(ped, true, true)
end

function Weapon.ClearAll(currentWeapon)
    Weapon.Disarm(currentWeapon)
end

---@param weaponHash number
function Weapon.Remove(weaponHash)
    RemoveWeaponFromPed(cache.ped, weaponHash, true, REMOVE_REASON_DEFAULT)
end

Utils.Disarm = Weapon.Disarm
Utils.ClearWeapons = Weapon.ClearAll

return Weapon
