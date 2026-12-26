-- Öffnen über Item, Befehl oder Taste, dazu die Exports für andere Ressourcen
local ITEM = Config.Item

ESX.RegisterServerCallback('matrisv_tablet:request', function(source, cb, action, payload)
    cb(Router.handle(source, action, payload))
end)

-- Mit ox_inventory merkt sich jedes Tablet-Item seine Seriennummer.
-- Ein abgenommenes Tablet öffnet dadurch das Gerät des Besitzers und verlangt dessen PIN.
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
    if Device.ox() then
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

for _, event in ipairs({ 'esx:setAccountMoney', 'esx:addAccountMoney', 'esx:removeAccountMoney' }) do
    AddEventHandler(event, function(player) Lib.push(player, 'profile') end)
end
-- Ein neuer Job ändert, was der Spieler sehen darf: alles neu laden
AddEventHandler('esx:setJob', function(player) Lib.push(player) end)

-- Mit Config.<Name> = false abgeschaltete Module: Daten und Aktionen entfernen, die Oberfläche blendet die App dann aus
for name, parts in pairs({
    Chat = { 'chat' }, Ads = { 'ads' }, Tickets = { 'checkin', 'ticket' }, News = { 'news', 'newsroom' }, Billing = { 'invoicing', 'bills:write' },
    Business = { 'business' }, Dispatch = { 'dispatch', 'rescue' }, MDT = { 'mdt', 'offers' }, Traffic = { 'traffic', 'fines' }, Cameras = { 'cameras' },
    Market = { 'market' }, Logistics = { 'logistics' },
}) do
    if not Config[name].enabled then
        for _, part in ipairs(parts) do
            Router.providers[part] = nil
            for action in pairs(Router.actions) do if action == part or action:match('^[^:]+') == part then Router.actions[action] = nil end end
        end
    end
end

AddEventHandler('playerDropped', function()
    Device.sessions[source] = nil
    Util.forget(source)
end)
AddEventHandler('esx:playerLogout', function(player) Device.sessions[player] = nil end)

-- Exports -------------------------------------------------------------------
-- exports.matrisv_tablet:openDevice(source, serial)   fremdes Tablet öffnen, ohne serial das eigene
exports('openDevice', function(source, serial) return Device.open(source, serial) end)
-- exports.matrisv_tablet:Notify(source, { app, title, text, icon, color, critical, actions })
exports('Notify', Lib.notify)
-- exports.matrisv_tablet:NotifyJob('police', { ... })
exports('NotifyJob', function(job, data)
    for _, xPlayer in pairs(ESX.GetExtendedPlayers('job', job)) do Lib.notify(xPlayer.source, data) end
end)
-- exports.matrisv_tablet:Refresh(source, 'cars')      Bereich neu laden, zum Beispiel nach einem Autokauf
exports('Refresh', Lib.push)
