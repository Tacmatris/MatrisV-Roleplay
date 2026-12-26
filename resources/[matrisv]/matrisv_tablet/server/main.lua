-- Öffnen über Item, Befehl oder Taste, dazu die Exports für andere Ressourcen
local ITEM = Config.Item

ESX.RegisterServerCallback('matrisv_tablet:request', function(source, cb, action, payload)
    cb(Router.handle(source, action, payload))
end)

-- Mit ox_inventory merkt sich jedes Tablet-Item seine Seriennummer.
-- Ein abgenommenes Tablet öffnet dadurch das Gerät des Besitzers und verlangt dessen PIN.
local function hasOx() return GetResourceState('ox_inventory') == 'started' end

local function serialOf(source, xPlayer, slot)
    local meta = slot.metadata or {}
    if meta.serial then return meta.serial end
    local d = Device.forOwner(xPlayer.identifier)
    if not d then return nil end
    meta.serial, meta.description = d.serial, d.serial
    exports.ox_inventory:SetMetadata(source, slot.slot, meta)
    return d.serial
end

local function pickSlot(source, xPlayer)
    local slots = exports.ox_inventory:GetSlotsWithItem(source, ITEM) or {}
    local own = Device.forOwner(xPlayer.identifier)
    local free, other
    for _, s in pairs(slots) do
        local serial = s.metadata and s.metadata.serial
        if own and serial == own.serial then return s end
        if serial then other = other or s else free = free or s end
    end
    return free or other
end

local function tryOpen(source, slot)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return end
    if not ITEM then return Device.open(source) end
    if hasOx() then
        slot = slot or pickSlot(source, xPlayer)
        if not slot then return xPlayer.showNotification('Du hast kein Tablet dabei.') end
        return Device.open(source, serialOf(source, xPlayer, slot))
    end
    local item = xPlayer.getInventoryItem(ITEM)
    if not item or (item.count or 0) < 1 then return xPlayer.showNotification('Du hast kein Tablet dabei.') end
    Device.open(source)
end

RegisterNetEvent('matrisv_tablet:requestOpen', function()
    local src = source
    if Util.limited(src, 'open', 5, 5) then return end
    tryOpen(src)
end)

if ITEM then
    ESX.RegisterUsableItem(ITEM, function(source, _, slot)
        tryOpen(source, type(slot) == 'table' and slot.slot and slot or nil)
    end)
end

-- Geänderte Bereiche an ein offenes, entsperrtes Tablet des Besitzers schicken
local function push(source, key)
    local ses, xPlayer = Device.sessions[source], ESX.GetPlayerFromId(source)
    if not ses or not ses.unlocked or not xPlayer or ses.owner ~= xPlayer.identifier then return end
    TriggerClientEvent('matrisv_tablet:data', source, Router.collect({ source = source, xPlayer = xPlayer, owner = ses.owner, session = ses }, { [key] = true }))
end
AddEventHandler('esx:setAccountMoney', function(player) push(player, 'profile') end)
AddEventHandler('esx:addAccountMoney', function(player) push(player, 'profile') end)
AddEventHandler('esx:removeAccountMoney', function(player) push(player, 'profile') end)
AddEventHandler('esx:setJob', function(player) push(player, 'profile') push(player, 'links') end)

AddEventHandler('playerDropped', function()
    Device.sessions[source] = nil
    Util.forget(source)
end)
AddEventHandler('esx:playerLogout', function(player) Device.sessions[player] = nil end)

-- Exports -------------------------------------------------------------------
-- exports.matrisv_tablet:openDevice(source, serial)   fremdes Tablet öffnen, ohne serial das eigene
exports('openDevice', function(source, serial) return Device.open(source, serial) end)
-- exports.matrisv_tablet:Notify(source, { app, title, text, icon, color, critical, actions })
exports('Notify', function(source, data) TriggerClientEvent('matrisv_tablet:notify', source, data) end)
-- exports.matrisv_tablet:NotifyJob('police', { ... })
exports('NotifyJob', function(job, data)
    for _, xPlayer in pairs(ESX.GetExtendedPlayers('job', job)) do TriggerClientEvent('matrisv_tablet:notify', xPlayer.source, data) end
end)
-- exports.matrisv_tablet:Refresh(source, 'cars')      Bereich neu laden, zum Beispiel nach einem Autokauf
exports('Refresh', push)
