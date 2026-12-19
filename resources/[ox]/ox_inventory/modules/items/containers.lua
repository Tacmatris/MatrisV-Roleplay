local containers = {}

local function arrayToSet(tbl)
	local size = #tbl
	local set = table.create(0, size)

	for i = 1, size do
		set[tbl[i]] = true
	end

	return set
end

---Registers items with itemName as containers (i.e. backpacks, wallets).
---@param itemName string
---@param properties ItemContainerProperties
---@todo Rework containers for flexibility, improved data structure; then export this method.
local function setContainerProperties(itemName, properties)
	local blacklist, whitelist = properties.blacklist, properties.whitelist

	if blacklist then
		local tableType = table.type(blacklist)

		if tableType == 'array' then
			blacklist = arrayToSet(blacklist)
		elseif tableType ~= 'hash' then
			TypeError('blacklist', 'table', type(blacklist))
		end
	end

	if whitelist then
		local tableType = table.type(whitelist)

		if tableType == 'array' then
			whitelist = arrayToSet(whitelist)
		elseif tableType ~= 'hash' then
			TypeError('whitelist', 'table', type(whitelist))
		end
	end

	containers[itemName] = {
		size = { properties.slots, properties.maxWeight },
		blacklist = blacklist,
		whitelist = whitelist,
	}
end

exports('setContainerProperties', setContainerProperties)

-----------------------------------------------------------------------------------------------
-- RDR containers. Whitelists are built from the item categories in data/items.lua,
-- so new items of a category fit into the matching container automatically.
-----------------------------------------------------------------------------------------------

local ItemList = require 'modules.items.shared'

---@param categories string[]
---@param extra? string[]
local function itemsOfCategory(categories, extra)
	local set = {}
	local lookup = {}

	for i = 1, #categories do lookup[categories[i]] = true end

	for name, item in pairs(ItemList) do
		local category = item.category or (item.ammo and 'ammo') or (item.weapon and 'weapon')

		if category and lookup[category] then
			set[name] = true
		end
	end

	if extra then
		for i = 1, #extra do set[extra[i]] = true end
	end

	return set
end

local function noContainers()
	local set = {}

	for name, item in pairs(ItemList) do
		if item.category == 'container' then set[name] = true end
	end

	return set
end

setContainerProperties('container_satchel', {
	slots = 10,
	maxWeight = 10000,
	blacklist = noContainers()
})

setContainerProperties('container_sack', {
	slots = 8,
	maxWeight = 20000,
	blacklist = noContainers()
})

setContainerProperties('container_lockbox', {
	slots = 6,
	maxWeight = 5000,
	whitelist = itemsOfCategory({ 'currency', 'valuable', 'document', 'collectible' })
})

setContainerProperties('container_wallet', {
	slots = 5,
	maxWeight = 500,
	whitelist = itemsOfCategory({ 'currency', 'document' }, { 'collectible_cigarette_card', 'collectible_photograph' })
})

setContainerProperties('container_jewelry_box', {
	slots = 10,
	maxWeight = 2000,
	whitelist = itemsOfCategory({ 'valuable' })
})

setContainerProperties('container_ammo_box', {
	slots = 10,
	maxWeight = 15000,
	whitelist = itemsOfCategory({ 'ammo' })
})

setContainerProperties('container_fishing_creel', {
	slots = 8,
	maxWeight = 20000,
	whitelist = itemsOfCategory({ 'fish', 'bait' })
})

setContainerProperties('container_herb_pouch', {
	slots = 10,
	maxWeight = 1500,
	whitelist = itemsOfCategory({ 'herb' }, { 'provision_herbal_mix' })
})

setContainerProperties('container_tobacco_tin', {
	slots = 4,
	maxWeight = 500,
	whitelist = itemsOfCategory({ 'tobacco' }, { 'provision_tobacco_leaf', 'provision_cigarette_papers', 'provision_matches' })
})

setContainerProperties('container_doctor_bag', {
	slots = 12,
	maxWeight = 8000,
	whitelist = itemsOfCategory({ 'medicine' }, { 'kit_stethoscope', 'kit_scalpel', 'kit_sewing', 'provision_bottle_alcohol', 'provision_herbal_mix', 'document_medical_note' })
})

setContainerProperties('container_document_case', {
	slots = 10,
	maxWeight = 1000,
	whitelist = itemsOfCategory({ 'document' }, { 'provision_paper', 'provision_ink', 'kit_quill' })
})

return containers
