if not lib then return end

---Geld einpacken, Tasche in der Hand zeigen, anderen Spielern anbieten.
local MoneyBags = require 'modules.moneybags.shared'
local Carry = require 'modules.carry.server'
local Items = require 'modules.items.server'
local Inventory = require 'modules.inventory.server'

local cfg = MoneyBags.cfg
local activeSlots = Inventory.ActiveSlots

local function notify(source, kind, text)
	TriggerClientEvent('ox_lib:notify', source, { id = 'moneybag', type = kind, description = text })
end

---@param inventory OxInventory
---@param slot any
---@return table? slotData, table? bag
local function bagInSlot(inventory, slot)
	local slotData = type(slot) == 'number' and inventory.items[slot]
	local bag = slotData and MoneyBags.get(slotData.name)

	if bag and slotData.metadata.container then return slotData, bag end
end

---Gewicht und Geldbetrag der Tasche nach einer Aenderung neu setzen und alle Seiten informieren.
---@param inventory OxInventory
---@param slotData table
---@param container OxInventory
local function refresh(inventory, slotData, container)
	Inventory.ContainerWeight(slotData, container.weight, inventory)
	MoneyBags.update(slotData, container)

	inventory.changed = true
	container.changed = true
	inventory:syncSlotsWithClients({ { item = slotData, inventory = inventory.id } }, true)

	if server.syncInventory then server.syncInventory(inventory) end
end

---Geld zwischen Inventar und Tasche bewegen.
---@param source number
---@param slot number
---@param amount number
---@param out boolean
lib.callback.register('ox_inventory:packMoney', function(source, slot, amount, out)
	local inventory = Inventory(source)

	if not inventory?.player or type(amount) ~= 'number' or amount < 1 or amount % 1 ~= 0 then return false end

	local slotData, bag = bagInSlot(inventory, slot)

	if not slotData then return false, 'Die Tasche ist nicht mehr da.' end
	if activeSlots[('%s:%s'):format(inventory.id, slot)] then return false end

	local container = Inventory.GetContainerFromSlot(inventory, slot)

	if not container or next(container.openedBy) then return false end

	local from, to = inventory, container

	if out then from, to = container, inventory end

	if Inventory.GetItemCount(from, 'money') < amount then return false, 'So viel Geld ist nicht da.' end

	if not out and MoneyBags.count(container.items) + amount > bag.max then
		return false, ('Da passen höchstens %s hinein.'):format(MoneyBags.format(bag.max))
	end

	if not Inventory.CanCarryItem(to, 'money', amount) then return false, 'Kein Platz dafür.' end
	if not Inventory.RemoveItem(from, 'money', amount) then return false end

	if not Inventory.AddItem(to, 'money', amount) then
		Inventory.AddItem(from, 'money', amount)
		return false, 'Kein Platz dafür.'
	end

	-- RemoveItem kann den Slot neu angelegt haben
	slotData = inventory.items[slot]

	if slotData then refresh(inventory, slotData, container) end

	return true, MoneyBags.count(container.items)
end)

-- ---------------------------------------------------------------------------
-- In der Hand zeigen
-- ---------------------------------------------------------------------------
CreateThread(function()
	while true do
		Wait(500)

		for _, playerId in ipairs(GetPlayers()) do
			playerId = tonumber(playerId) --[[@as number]]

			local inventory = Inventory(playerId)
			local name = inventory?.player and MoneyBags.carried(inventory.items) or nil

			if Carry.get(playerId, 'bag') ~= name and not Carry.get(playerId, 'open') then Carry.set(playerId, 'bag', name) end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Anbieten
-- ---------------------------------------------------------------------------
---@type table<number, { from: number, slot: number, container: string, expires: number, name: string }> Empfaenger -> Angebot
local offers = {}

---@param a number
---@param b number
local function near(a, b, distance)
	return #(GetEntityCoords(GetPlayerPed(a)) - GetEntityCoords(GetPlayerPed(b))) <= distance
end

---@param target number
---@param message string?
local function endOffer(target, message)
	local offer = offers[target]

	if not offer then return end

	offers[target] = nil
	Carry.set(offer.from, 'open', nil)
	TriggerClientEvent('ox_inventory:bagOfferEnd', target)

	if message then notify(offer.from, 'inform', message) end
end

---@param source number
---@param target number
---@param slot number
lib.callback.register('ox_inventory:offerBag', function(source, target, slot)
	local inventory, other = Inventory(source), Inventory(target)

	if not inventory?.player or not other?.player or source == target then return false end

	local slotData = bagInSlot(inventory, slot)

	if not slotData then return false, 'Die Tasche ist nicht mehr da.' end
	if not near(source, target, cfg.offerDistance + 1.0) then return false, 'Zu weit weg.' end
	if Player(source).state.instance ~= Player(target).state.instance then return false end
	if offers[target] then return false, 'Dem Spieler wird gerade schon etwas angeboten.' end

	for _, offer in pairs(offers) do
		if offer.from == source then return false, 'Du bietest gerade schon etwas an.' end
	end

	local offer = { from = source, slot = slot, container = slotData.metadata.container, name = slotData.name }

	offers[target] = offer

	-- Beim Anbieten zeigt man die Tasche, beim Geldkoffer klappt der Deckel auf
	Carry.set(source, 'bag', slotData.name)
	Carry.set(source, 'open', true)

	TriggerClientEvent('ox_inventory:bagOffer', target, {
		label = slotData.metadata.label or slotData.label,
		image = slotData.name,
		money = slotData.metadata.money or 0,
		text = MoneyBags.format(slotData.metadata.money or 0),
		seconds = cfg.offerTime,
	})

	SetTimeout(cfg.offerTime * 1000, function()
		if offers[target] == offer then endOffer(target, 'Keine Antwort.') end
	end)

	return true
end)

RegisterNetEvent('ox_inventory:answerBagOffer', function(accepted)
	local target = source
	local offer = offers[target]

	if not offer then return end
	if accepted ~= true then return endOffer(target, 'Das Angebot wurde abgelehnt.') end

	local inventory, other = Inventory(offer.from), Inventory(target)
	local slotData = inventory and inventory.items[offer.slot]

	if not other or not slotData or slotData.metadata.container ~= offer.container then return endOffer(target, 'Die Tasche ist nicht mehr da.') end
	if not near(offer.from, target, cfg.offerDistance + 1.5) then
		notify(target, 'error', 'Zu weit weg.')
		return endOffer(target, 'Zu weit weg.')
	end

	if not Inventory.CanCarryItem(other, Items(slotData.name), 1, slotData.metadata) then
		notify(target, 'error', 'Das kannst du nicht tragen.')
		return endOffer(target, 'Der Spieler kann das nicht tragen.')
	end

	-- Niemand darf waehrenddessen darin wuehlen
	local container = Inventory(offer.container)

	for playerId in pairs(container and container.openedBy or {}) do
		local viewer = Inventory(playerId)

		if viewer then viewer:closeInventory() end
	end

	offers[target] = nil

	TriggerClientEvent('ox_inventory:bagHandover', offer.from, target)
	TriggerClientEvent('ox_inventory:bagHandover', target, offer.from)

	SetTimeout(1100, function()
		Carry.set(offer.from, 'open', nil)

		local current = inventory.items[offer.slot]

		if not current or current.metadata.container ~= offer.container or Inventory(target) ~= other then return end

		local failed = Inventory.GiveItem(offer.from, offer.slot, target, 1)

		if failed then
			notify(offer.from, 'error', 'Die Übergabe hat nicht geklappt.')
			return notify(target, 'error', 'Die Übergabe hat nicht geklappt.')
		end

		notify(offer.from, 'success', 'Übergeben.')
		notify(target, 'success', 'Du hast die Tasche bekommen.')
	end)
end)

AddEventHandler('playerDropped', function()
	local source = source

	endOffer(source, 'Der Spieler ist weg.')

	for target, offer in pairs(offers) do
		if offer.from == source then endOffer(target) end
	end
end)

return MoneyBags
