---Gemeinsame Regeln fuer Laeden: Preise, Packungen, wie viel darf man tragen? (data/stores.lua)
local Stores = {}

local cfg = lib.load('data.stores')
local Magazines = require 'modules.magazines.shared'

Stores.cfg = cfg

-- Magazine mit Preis gibt es automatisch im Waffenladen
cfg.lists.magazine = { label = 'Magazine', items = {} }

for name, magazine in pairs(Magazines.cfg.magazines) do
	if magazine.price then
		cfg.products[name] = cfg.products[name] or magazine.price

		local items = cfg.lists.magazine.items

		items[#items + 1] = name
	end
end

table.sort(cfg.lists.magazine.items, function(a, b)
	local first, second = Magazines.cfg.magazines[a].label, Magazines.cfg.magazines[b].label

	return first == second and a < b or first < second
end)

---Preise, die ein Admin im Ladeneditor festgelegt hat.
---@type table<string, number>
Stores.customPrices = {}

---@param name string?
---@return { price: number, license?: string, metadata?: table, pack: number }?
function Stores.product(name)
	local entry = name and (cfg.products[name] or Stores.customPrices[name])

	if not entry then return end

	local product = type(entry) == 'table' and entry or { price = entry }

	return { price = product.price, license = product.license, metadata = product.metadata, pack = cfg.packs[name] or 1 }
end

-- ---------------------------------------------------------------------------
-- Sortiment
-- ---------------------------------------------------------------------------
---Immer dieselbe Zufallsfolge fuer denselben Text, auf dem Server und auf jedem Client.
---@param text string
---@return fun(max: integer): integer
local function sequence(text)
	local seed = 5381

	for i = 1, #text do seed = (seed * 33 + text:byte(i)) % 2147483647 end

	return function(max)
		seed = seed * 48271 % 2147483647

		return seed % max + 1
	end
end

---Was die Regale in diesem Laden verkaufen: erstes Regal, zweites Regal ...
---@param store { id: string, type: string, sortiment?: string[] }
---@return string[] keys Listen aus data/stores.lua
function Stores.assortment(store)
	if store.sortiment then return store.sortiment end

	local kind = cfg.types[store.type]
	local pool = table.clone(kind.sortiment or {})
	local next = sequence(store.id)

	-- Die ersten Zahlen aehnlicher Namen liegen dicht beieinander
	for _ = 1, 8 do next(2) end

	for i = #pool, 2, -1 do
		local other = next(i)

		pool[i], pool[other] = pool[other], pool[i]
	end

	for i = #pool, (kind.different or #pool) + 1, -1 do pool[i] = nil end

	return pool
end

---Alle Listen, die es in diesem Laden geben kann.
---@param store table
---@return table<string, boolean>
function Stores.listsOf(store)
	local kind = cfg.types[store.type]
	local lists = {}

	for _, key in ipairs(kind.counter) do lists[key] = true end
	for _, key in ipairs(kind.fallback) do lists[key] = true end
	for _, key in ipairs(Stores.assortment(store)) do lists[key] = true end

	for _, key in pairs(cfg.shelves) do
		-- Im Waffenladen gibt es nur Waffen, woanders keine Munition
		if key ~= 'sortiment' and (key == 'munition') == (store.type == 'waffen') then lists[key] = true end
	end

	if store.type ~= 'waffen' then
		for _, rack in pairs(cfg.racks) do lists[rack.list] = true end
	end

	return lists
end

---@param name string
---@return boolean
function Stores.isWeapon(name)
	return name:sub(1, 7):upper() == 'WEAPON_'
end

---So viele Haende voll ist das. Eine Taschenlampe an einer Waffe zaehlt nicht extra.
---@param cart table
---@param extra string? was noch dazukommt
---@return number
function Stores.carried(cart, extra)
	local total, lights, weapons = 0, 0, 0

	local function add(name, count)
		total += count

		if name == cfg.showcase.light then lights += count elseif Stores.isWeapon(name) then weapons += count end
	end

	for i = 1, #cart.items do add(cart.items[i].name, cart.items[i].count) end

	if extra then add(extra, 1) end

	return total - math.min(lights, weapons)
end

---@param cart { basket: boolean, items: { name: string, count: number }[] }
---@return number
function Stores.count(cart)
	local total = 0

	for i = 1, #cart.items do total += cart.items[i].count end

	return total
end

---@param cart table
---@return number
function Stores.total(cart)
	local total = 0

	for i = 1, #cart.items do
		local product = Stores.product(cart.items[i].name)

		total += (product and product.price or 0) * cart.items[i].count
	end

	return total
end

---So viele Teile passen gerade in die Hand oder in den Korb.
---@param cart table
---@param name string? was man nehmen moechte
---@return number
function Stores.limit(cart, name)
	if cart.basket then return cfg.maxBasket end

	local first = cart.items[1]

	name = name or first and first.name

	-- Zehn Rubbellose passen in eine Hand, aber nur, wenn sonst nichts darin ist
	if name and cfg.handLimit[name] and #cart.items <= 1 and (not first or first.name == name) then return cfg.handLimit[name] end

	return cfg.maxHand
end

---@param cart table
---@param name string
---@return boolean allowed, string? message
function Stores.canTake(cart, name)
	if Stores.carried(cart, name) <= Stores.limit(cart, name) then return true end

	if cart.basket then return false, ('Der Korb ist voll (%d Teile).'):format(cfg.maxBasket) end

	return false, 'Du hast die Hand voll. Hol dir einen Einkaufskorb an der Kasse.'
end

---@param cart table
---@param name string
---@param key string? Platz im Regal, an den das Teil zurueckkommt
function Stores.add(cart, name, key)
	for i = 1, #cart.items do
		local entry = cart.items[i]

		if entry.name == name then
			entry.count += 1
			entry.keys[#entry.keys + 1] = key or false
			return
		end
	end

	cart.items[#cart.items + 1] = { name = name, count = 1, keys = { key or false } }
end

---@param cart table
---@param name string
---@return boolean removed, string | false | nil key
function Stores.remove(cart, name)
	for i = 1, #cart.items do
		local entry = cart.items[i]

		if entry.name == name then
			local key = table.remove(entry.keys)

			entry.count -= 1

			if entry.count < 1 then table.remove(cart.items, i) end

			return true, key
		end
	end

	return false
end

---Passt der Korb noch, wenn man ihn wieder abgibt?
---@param cart table
---@return boolean
function Stores.canReturnBasket(cart)
	return #cart.items == 0
end

return Stores
