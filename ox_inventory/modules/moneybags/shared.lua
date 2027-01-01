---Regeln fuer Geldtaschen (data/moneybags.lua). Reine Logik, ohne Natives.
local MoneyBags = {}

local cfg = lib.load('data.moneybags')

MoneyBags.cfg = cfg

local isMoney = {}

for i = 1, #cfg.money do isMoney[cfg.money[i]] = true end

---@param name string?
function MoneyBags.get(name)
	return name and cfg.bags[name]
end

---@param name string
function MoneyBags.isMoney(name)
	return isMoney[name] or false
end

---@param amount number
---@return string
function MoneyBags.format(amount)
	local text = tostring(math.floor(amount))
	local formatted = text:reverse():gsub('(%d%d%d)', '%1.'):reverse():gsub('^%.', '')

	return formatted .. ' $'
end

---Bargeld in einem Inventar.
---@param items table<number, { name: string, count: number }>
---@return number
function MoneyBags.count(items)
	local total = 0

	for _, slotData in pairs(items) do
		if isMoney[slotData.name] then total += slotData.count end
	end

	return total
end

---Passt nach diesem Verschieben noch alles in die Tasche?
---@param containerItem table? die Tasche
---@param toInventory table
---@param fromData table Item, das verschoben wird
---@param toData table? Item, das im Ziel-Slot liegt
---@param count number
---@return boolean fits, string? message
function MoneyBags.checkSwap(containerItem, toInventory, fromData, toData, count)
	local bag = containerItem and cfg.bags[containerItem.name]

	if not bag then return true end

	local into = toInventory.type == 'container'
	-- Beim Tauschen geht das andere Item in die Gegenrichtung
	local swap = toData and toData.name ~= fromData.name
	local added = into and isMoney[fromData.name] and (swap and fromData.count or count) or 0
	local container = toInventory

	if not into then
		if not (swap and isMoney[toData.name]) then return true end

		-- Geld kommt per Tausch in die Tasche: Den Inhalt merkt sich die Tasche selbst
		added = toData.count - (isMoney[fromData.name] and fromData.count or 0)

		return (containerItem.metadata.money or 0) + added <= bag.max, ('Da passen höchstens %s hinein.'):format(MoneyBags.format(bag.max))
	end

	if added == 0 then return true end

	local total = MoneyBags.count(container.items) + added - (swap and isMoney[toData.name] and toData.count or 0)

	if total <= bag.max then return true end

	return false, ('Da passen höchstens %s hinein.'):format(MoneyBags.format(bag.max))
end

---Merkt sich in den Metadaten der Tasche, wie viel Geld darin ist und ob sie leer ist.
---@param containerItem table
---@param container table
---@return boolean changed
function MoneyBags.update(containerItem, container)
	if not cfg.bags[containerItem.name] then return false end

	local metadata = containerItem.metadata
	local money = MoneyBags.count(container.items)
	local filled = next(container.items) ~= nil

	if (metadata.money or 0) == money and (metadata.filled or false) == filled then return false end

	metadata.money = money > 0 and money or nil
	metadata.filled = filled or nil

	return true
end

---Soll die Tasche in der Hand zu sehen sein?
---@param name string
---@param metadata table
---@return boolean
function MoneyBags.isShown(name, metadata)
	local bag = cfg.bags[name]

	if not bag then return false end

	return (metadata.money or 0) >= bag.min or bag.showFilled and metadata.filled or false
end

---Die Tasche, die der Spieler in der Hand hat.
---@param items table<number, table>
---@return string? name, number? slot
function MoneyBags.carried(items)
	local found = {}

	for slot, slotData in pairs(items) do
		if cfg.bags[slotData.name] and MoneyBags.isShown(slotData.name, slotData.metadata) and (not found[slotData.name] or slot < found[slotData.name]) then
			found[slotData.name] = slot
		end
	end

	for i = 1, #cfg.order do
		if found[cfg.order[i]] then return cfg.order[i], found[cfg.order[i]] end
	end
end

return MoneyBags
