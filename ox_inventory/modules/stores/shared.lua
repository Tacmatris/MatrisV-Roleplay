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

---@type table<string, string>
Stores.licenses = {}

---@param license string
---@return string
function Stores.licenseLabel(license)
	return Stores.licenses[license] or cfg.licenses[license] or license
end

---@param name string?
---@param store table? In diesem Laden koennen Preis und Lizenz anders sein (/shopscreator)
---@return { price: number, license?: string, metadata?: table, pack: number }?
function Stores.product(name, store)
	if not name then return end

	local entry = cfg.products[name] or Stores.customPrices[name]
	local own = store and store.own and store.own[name]

	if not entry and not own then return end

	-- Ein Spielerladen verkauft nur, was sein Besitzer eingelagert hat
	if store and store.managed and not own then return end

	local product = type(entry) == 'table' and entry or { price = entry }
	local pack = cfg.packs[name] or 1

	if not own then return { price = product.price, license = product.license, metadata = product.metadata, pack = pack } end

	local license = own.license

	-- false = hier ausdruecklich ohne Lizenz
	if license == nil then license = product.license end

	return {
		price = own.price,
		license = license or nil,
		metadata = product.metadata or Stores.isWeapon(name) and { registered = true } or nil,
		pack = own.pack or pack,
	}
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
	local keys = table.clone(store.ownLists or {})

	for _, key in ipairs(store.sortiment or Stores.drawn(store)) do keys[#keys + 1] = key end

	return keys
end

---Die Auswahl, die ein Laden ohne eigene Vorgabe bekommt.
---@param store table
---@return string[]
function Stores.drawn(store)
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

	-- Eigener Laden: Es gibt nur, was eingetragen ist
	if kind.only then return lists end

	for _, key in pairs(cfg.shelves) do
		-- Im Waffenladen gibt es nur Waffen, woanders keine Munition
		if key ~= 'sortiment' and (key == 'munition') == (store.type == 'waffen') then lists[key] = true end
	end

	if store.type ~= 'waffen' then
		for _, rack in pairs(cfg.racks) do lists[rack.list] = true end
	end

	return lists
end

---Liste aus data/stores.lua oder eigene Abteilung des Ladens.
---@param store table?
---@param key string
---@return { label: string, items: string[] }?
function Stores.list(store, key)
	return store and store.lists and store.lists[key] or cfg.lists[key]
end

---@param store table?
---@param key string
---@param name any
---@return boolean
function Stores.inList(store, key, name)
	local list = Stores.list(store, key)

	for i = 1, #(list and list.items or {}) do
		if list.items[i] == name then return true end
	end

	return false
end

---Steht dieses Item in einer Liste, die es in diesem Laden gibt?
---@param store table
---@param name string
---@return boolean
function Stores.sells(store, name)
	for key in pairs(Stores.listsOf(store)) do
		if Stores.inList(store, key, name) then return true end
	end

	return false
end

---Gibt es hier Waffen zum Ansehen?
---@param store table
---@return boolean
function Stores.sellsWeapons(store)
	if store.type == 'waffen' or Stores.listsOf(store)[cfg.showcase.list] then return true end

	for name in pairs(store.own or {}) do
		if Stores.isWeapon(name) then return true end
	end

	return false
end

---Macht aus der eigenen Ware eines Ladens (goods) Preise und Abteilungen.
---@param store table
---@return table store
function Stores.prepare(store)
	store.own, store.lists, store.ownLists = nil, nil, nil

	if not store.goods or #store.goods == 0 then return store end

	local kind = cfg.types[store.type]
	local sold = {}

	local function mark(key)
		for _, name in ipairs(cfg.lists[key] and cfg.lists[key].items or {}) do sold[name] = true end
	end

	for _, key in ipairs(kind.counter) do mark(key) end
	for _, key in ipairs(Stores.assortment(store)) do mark(key) end

	if not kind.only and store.type ~= 'waffen' then
		for _, rack in pairs(cfg.racks) do mark(rack.list) end
	end

	local own, lists, order, keyOf = {}, {}, {}, {}

	for i = 1, #store.goods do
		local entry = store.goods[i]

		own[entry.item] = { price = entry.price, license = entry.license, pack = entry.pack }

		-- Gibt es die Ware hier sowieso, aendert der Eintrag nur Preis und Lizenz
		if entry.group or not sold[entry.item] then
			local label = entry.group or 'Sortiment'
			local key = keyOf[label]

			if not key then
				key = ('own%d'):format(#order + 1)
				keyOf[label] = key
				order[#order + 1] = key
				lists[key] = { label = label, items = {} }
			end

			local items = lists[key].items

			items[#items + 1] = entry.item
		end
	end

	store.own, store.lists, store.ownLists = own, lists, order

	return store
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
---@return { name: string, count: number }[]
function Stores.summary(cart)
	local list = {}

	for i = 1, #cart.items do list[i] = { name = cart.items[i].name, count = cart.items[i].count } end

	return list
end

---@param cart table
---@param store table? Laden, in dem der Korb gefuellt wurde
---@return number
function Stores.total(cart, store)
	local total = 0

	for i = 1, #cart.items do
		local product = Stores.product(cart.items[i].name, store)

		total += (product and product.price or 0) * cart.items[i].count
	end

	return total
end

---So viel davon hat ein Spielerladen noch. Andere Laeden haben immer genug.
---@param store table?
---@param name string
---@return number
function Stores.stock(store, name)
	if not store or not store.managed then return math.huge end

	return store.stock and store.stock[name] or 0
end

---Gibt es in diesem Laden einen Einkaufskorb?
---@param store table
---@return boolean
function Stores.hasBasket(store)
	if store.basket ~= nil then return store.basket end

	return cfg.types[store.type].basket ~= false
end

---So viele Teile passen gerade in die Hand oder in den Korb.
---@param cart table
---@param name string? was man nehmen moechte
---@param store table?
---@return number
function Stores.limit(cart, name, store)
	if cart.basket then return cfg.maxBasket end
	if store and not Stores.hasBasket(store) then return cfg.handsWithoutBasket end

	local first = cart.items[1]

	name = name or first and first.name

	-- Zehn Rubbellose passen in eine Hand, aber nur, wenn sonst nichts darin ist
	if name and cfg.handLimit[name] and #cart.items <= 1 and (not first or first.name == name) then return cfg.handLimit[name] end

	return cfg.maxHand
end

---@param cart table
---@param name string
---@param store table?
---@return boolean allowed, string? message
function Stores.canTake(cart, name, store)
	if Stores.carried(cart, name) <= Stores.limit(cart, name, store) then return true end

	if cart.basket then return false, ('Der Korb ist voll (%d Teile).'):format(cfg.maxBasket) end

	if store and not Stores.hasBasket(store) then return false, ('Mehr als %d Teile gehen hier nicht auf einmal. Bezahl erst.'):format(cfg.handsWithoutBasket) end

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
