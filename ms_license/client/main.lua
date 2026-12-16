local isOpen = false
local closeAt = 0

local function closeCard()
    if not isOpen then return end
    isOpen = false
    SendNUIMessage({ action = 'hide' })
end

local function openCard(cardType, meta)
    SendNUIMessage({ action = 'show', type = cardType, meta = meta })
    closeAt = Config.AutoClose > 0 and (GetGameTimer() + Config.AutoClose * 1000) or 0

    if isOpen then return end
    isOpen = true

    -- Wie jsfour-idcard: kein NUI-Fokus, Spieler kann sich frei bewegen.
    CreateThread(function()
        while isOpen do
            for i = 1, #Config.CloseKeys do
                local key = Config.CloseKeys[i]
                if IsControlJustReleased(0, key) or IsDisabledControlJustReleased(0, key) then
                    closeCard()
                    break
                end
            end
            if closeAt > 0 and GetGameTimer() >= closeAt then
                closeCard()
            end
            Wait(0)
        end
    end)
end

CreateThread(function()
    Wait(500)
    SendNUIMessage({ action = 'setup', config = Config.Display })
end)

RegisterNetEvent('ms_license:client:show', function(cardType, meta, label, fromOther)
    openCard(cardType, meta)
    if fromOther then
        lib.notify({ type = 'inform', description = Config.Locale.shown_to_you:format(label) })
    end
end)

RegisterNetEvent('ms_license:client:notify', function(data)
    lib.notify(data)
end)

-- Sucht einen Spieler im Umkreis; Spieler vor einem werden bevorzugt.
local function getTargetPlayer()
    local ped = cache.ped
    local coords = GetEntityCoords(ped)
    local nearby = lib.getNearbyPlayers(coords, Config.ShowDistance, false)
    if #nearby == 0 then return nil end

    local forward = GetEntityForwardVector(ped)
    local best, bestScore

    for i = 1, #nearby do
        local p = nearby[i]
        if p.id ~= cache.playerId and IsEntityVisible(p.ped) then
            local dir = p.coords - coords
            local dist = #dir
            local score = dist
            if Config.PreferFacing > 0 and dist > 0.01 then
                local dot = (forward.x * dir.x + forward.y * dir.y) / math.max(#vector2(dir.x, dir.y), 0.01)
                local angle = math.deg(math.acos(math.max(-1.0, math.min(1.0, dot))))
                if angle > Config.PreferFacing then score = score + 100.0 end
            end
            if not bestScore or score < bestScore then
                best, bestScore = p, score
            end
        end
    end

    return best and GetPlayerServerId(best.id) or nil
end

-- ox_inventory: Linksklick / "Benutzen"
-- data = Item-Definition, slot = { name, slot, metadata }
exports('useLicense', function(data, slot)
    if not slot or not slot.slot then return end
    TriggerServerEvent('ms_license:server:use', slot.slot, getTargetPlayer())
end)

-- ox_inventory: Rechtsklick -> "Selbst ansehen"
exports('viewLicense', function(slotId)
    if not slotId then return end
    exports.ox_inventory:closeInventory()
    TriggerServerEvent('ms_license:server:use', slotId, false)
end)

exports('closeLicense', closeCard)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then closeCard() end
end)
