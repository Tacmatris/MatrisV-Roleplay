--[[
    Fallschirm-Item "Fallschirmrot" für ox_inventory.

    Diese Datei lädt als erstes Client-Skript und hängt nur von config.lua und
    shared/utils.lua ab. Event und Export stehen damit sofort bereit, auch wenn
    ein späteres Client-Skript beim Laden scheitern sollte.

    Empfohlen (unabhängig vom Ordnernamen der Ressource):
        client = { event = 'custom_einreise:useParachute' }
    Weiterhin unterstützt (alte Item-Definition):
        client = { export = 'custom_einreise.useParachute' }
]]

local PARACHUTE <const> = `GADGET_PARACHUTE`
local busy = false

local function notify(message, kind)
    if Utils and Utils.Notify then return Utils.Notify(message, kind) end
    if lib and lib.notify then return lib.notify({ description = message, type = kind }) end
    print(('[custom_einreise] %s'):format(message))
end

local function equipParachute()
    local cfg = Config.Illegal and Config.Illegal.Parachute or {}
    local ped, player = PlayerPedId(), PlayerId()
    GiveWeaponToPed(ped, PARACHUTE, 1, false, false)
    SetPedGadget(ped, PARACHUTE, true)
    if cfg.Tint then
        SetPlayerParachuteTintIndex(player, cfg.Tint)
        SetPlayerReserveParachuteTintIndex(player, cfg.Tint)
    end
    if cfg.PackTint then SetPlayerParachutePackTintIndex(player, cfg.PackTint) end
end

local function useParachute(data)
    if busy then return end
    if type(data) ~= 'table' or not data.name then return end

    local ped = PlayerPedId()
    local state = GetPedParachuteState(ped)
    if IsPedInParachuteFreeFall(ped) or state == 1 or state == 2 then
        notify('Du benutzt gerade einen Fallschirm.', 'error')
        return
    end
    if HasPedGotWeapon(ped, PARACHUTE, false) then
        notify('Du trägst bereits einen Fallschirm.', 'error')
        return
    end

    busy = true
    local ok, err = pcall(function()
        -- ox_inventory prüft serverseitig, ob das Item da ist, und entfernt es (consume = 1)
        exports.ox_inventory:useItem(data, function(result)
            if not result then return end
            equipParachute()
            notify('Roter Fallschirm angelegt.', 'success')
        end)
    end)
    busy = false
    if not ok then
        print(('^1[custom_einreise] Fallschirm konnte nicht benutzt werden: %s^0'):format(err))
    end
end

-- Lokales Client-Event (kein Net-Event): nur ox_inventory auf diesem Client löst es aus
AddEventHandler('custom_einreise:useParachute', useParachute)
exports('useParachute', useParachute)
