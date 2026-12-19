-- VORP bridge (server)
-- Loads the selected VORP character's inventory, keeps jobs in sync as ox "groups"
-- and mirrors VORP money / gold with the `money` / `gold` items (stored in cents).

assert(GetResourceState('vorp_core') ~= 'missing', 'ox_inventory (vorp bridge) requires the vorp_core resource')

local Inventory = require 'modules.inventory.server'
local Items = require 'modules.items.server'
local db = require 'modules.mysql.server'

-- VORP characters are stored in `characters`, keyed by `charidentifier`.
-- ox_inventory keeps its own JSON in a separate column so vorp_core never overwrites it.
db.setup({
	user = { table = 'characters', col = 'charidentifier', inventory = GetConvar('inventory:vorpcolumn', 'ox_inventory') },
})

local Core

local function getCore()
	if not Core then
		Core = exports.vorp_core:GetCore()
	end

	return Core
end

---@param source number
---@return table? character
local function getCharacter(source)
	local user = getCore().getUser(source)
	return user and user.getUsedCharacter
end

server.getCharacter = getCharacter
server.GetCore = getCore

-----------------------------------------------------------------------------------------------
-- Money / gold sync (VORP stores floats; ox items are whole numbers -> cents)
-----------------------------------------------------------------------------------------------

server.accounts.gold = server.accounts.gold or 0

local CURRENCY = { money = 0, gold = 1 }
local function toCents(value) return math.floor((tonumber(value) or 0) * 100 + 0.5) end

---@param inv OxInventory
---@param account string
---@return number
local function getCharacterAccount(character, account)
	if account == 'money' then return toCents(character.money) end
	if account == 'gold' then return toCents(character.gold) end
	return 0
end

---Mirrors VORP money/gold into the inventory (VORP is the source of truth).
---@param inv OxInventory
local function pullAccounts(inv)
	local character = getCharacter(inv.id)
	if not character then return end

	inv.vorpAccounts = inv.vorpAccounts or {}

	for account in pairs(server.accounts) do
		if CURRENCY[account] and Items(account) then
			local value = getCharacterAccount(character, account)
			local current = Inventory.GetItemCount(inv, account)

			if current ~= value then
				inv.vorpSyncing = true
				Inventory.SetItem(inv, account, value)
				inv.vorpSyncing = nil
				current = Inventory.GetItemCount(inv, account)
			end

			-- remember what we mirrored so only real inventory changes are pushed back
			inv.vorpAccounts[account] = current
		end
	end
end

server.pullAccounts = pullAccounts

---@diagnostic disable-next-line: duplicate-set-field
function server.syncInventory(inv)
	if inv.vorpSyncing or not inv.vorpAccounts then return end

	local character = getCharacter(inv.id)
	if not character then return end

	for account, currency in pairs(CURRENCY) do
		local last = inv.vorpAccounts[account]

		if last and server.accounts[account] then
			local current = Inventory.GetItemCount(inv, account)
			local diff = current - last

			if diff ~= 0 then
				inv.vorpAccounts[account] = current

				if diff > 0 then
					character.addCurrency(currency, diff / 100)
				else
					character.removeCurrency(currency, -diff / 100)
				end
			end
		end
	end
end

-- VORP writes money/gold to the "Character" state bag; mirror external changes (jobs, bank, other scripts)
AddStateBagChangeHandler('Character', nil, function(bagName, _, value)
	if type(value) ~= 'table' then return end

	local playerId = GetPlayerFromStateBagName(bagName)
	if not playerId or playerId == 0 then return end

	SetTimeout(0, function()
		local inv = Inventory(playerId)
		if inv and inv.player and inv.vorpAccounts then pullAccounts(inv) end
	end)
end)

-- Fallback in case another resource changes the character table directly
CreateThread(function()
	while true do
		Wait(GetConvarInt('inventory:vorpsyncinterval', 3000))

		for _, playerId in ipairs(GetPlayers()) do
			local inv = Inventory(tonumber(playerId))

			if inv and inv.player and inv.vorpAccounts and not inv.open then
				pullAccounts(inv)
			end
		end
	end
end)

-----------------------------------------------------------------------------------------------
-- Player loading
-----------------------------------------------------------------------------------------------

---@param character table
---@return table<string, number>
local function getGroups(character)
	local groups = {}

	if character.job and character.job ~= '' then
		groups[character.job] = tonumber(character.jobGrade) or 0
	end

	if type(character.multiJobs) == 'table' then
		for job, data in pairs(character.multiJobs) do
			local name = type(job) == 'string' and job or data.name or data.job
			local grade = type(data) == 'table' and (data.grade or data.jobGrade) or data

			if name and not groups[name] then
				groups[name] = tonumber(grade) or 0
			end
		end
	end

	-- admin / staff group (vorp "group" column)
	if character.group and character.group ~= 'user' then
		groups[('group.%s'):format(character.group)] = 0
	end

	return groups
end

---@diagnostic disable-next-line: duplicate-set-field
function server.setPlayerData(player)
	return {
		source = player.source,
		name = player.name,
		groups = player.groups or {},
		sex = player.sex,
		dateofbirth = player.dateofbirth,
		charid = player.identifier,
		identifier = player.steam,
	}
end

---@param source number
---@param character table
local function setupPlayer(source, character)
	if not character then return end

	local existing = Inventory(source)

	-- character switch (multicharacter): unload the previous character first
	if existing and existing.player and existing.owner ~= character.charIdentifier then
		TriggerClientEvent('ox_inventory:vorpLogout', source)
		server.playerDropped(source)
	end

	server.setPlayerInventory({
		source = source,
		identifier = character.charIdentifier,
		steam = character.identifier,
		name = ('%s %s'):format(character.firstname or '', character.lastname or ''),
		groups = getGroups(character),
		sex = character.gender,
		dateofbirth = character.age,
	})

	local inv = Inventory(source)

	if inv then
		-- VORP character capacity (`slots` column) overrides the default max weight when configured
		if GetConvarBool('inventory:vorpcapacity', false) and tonumber(character.invCapacity) and character.invCapacity > 0 then
			Inventory.SetMaxWeight(inv, math.floor(character.invCapacity * 1000))
		end

		pullAccounts(inv)
	end
end

AddEventHandler('vorp:SelectedCharacter', function(source, character)
	-- the character passed by the event is a snapshot; fetch the live character object
	CreateThread(function()
		Wait(250)
		setupPlayer(source, getCharacter(source) or character)
	end)
end)

AddEventHandler('vorp:Server:playerLeave', function(source)
	server.playerDropped(source)
end)

local function refreshGroups(source)
	local inv = Inventory(source)
	local character = getCharacter(source)

	if not inv or not inv.player or not character then return end

	inv.player.groups = getGroups(character)
	TriggerClientEvent('ox_inventory:vorpGroups', source, inv.player.groups)
end

AddEventHandler('vorp:playerJobChange', function(source) SetTimeout(0, function() refreshGroups(source) end) end)
AddEventHandler('vorp:playerJobGradeChange', function(source) SetTimeout(0, function() refreshGroups(source) end) end)
AddEventHandler('vorp:playerGroupChange', function(source) SetTimeout(0, function() refreshGroups(source) end) end)

-- resource restart: load everyone who already selected a character
SetTimeout(1000, function()
	for _, playerId in ipairs(GetPlayers()) do
		playerId = tonumber(playerId)
		local character = getCharacter(playerId)

		if character then
			setupPlayer(playerId, character)
		end
	end
end)

-----------------------------------------------------------------------------------------------
-- Usable items (vorp_inventory:registerUsableItem / vorpCore:registerUsableItem)
-----------------------------------------------------------------------------------------------

local VorpCompat = require 'modules.bridge.vorp.compat'

---@diagnostic disable-next-line: duplicate-set-field
function server.UseItem(source, itemName, data)
	return VorpCompat.useItem(source, itemName, data)
end

server.hasUsableCallback = VorpCompat.hasUsableCallback

-----------------------------------------------------------------------------------------------
-- Misc
-----------------------------------------------------------------------------------------------

---@diagnostic disable-next-line: duplicate-set-field
function server.hasLicense(inv, name)
	local result = MySQL.scalar.await('SELECT 1 FROM `ox_licenses` WHERE `type` = ? AND `owner` = ?', { name, inv.owner })
	return result
end

---@diagnostic disable-next-line: duplicate-set-field
function server.buyLicense(inv, license)
	if server.hasLicense(inv, license.name) then
		return false, 'already_have'
	end

	local price = toCents(license.price)

	if Inventory.GetItemCount(inv, 'money') < price then
		return false, 'can_not_afford'
	end

	Inventory.RemoveItem(inv, 'money', price)
	MySQL.insert('INSERT INTO `ox_licenses` (`type`, `owner`) VALUES (?, ?)', { license.name, inv.owner })

	return true, 'have_purchased'
end

---@diagnostic disable-next-line: duplicate-set-field
function server.isPlayerBoss(playerId, group, grade)
	return (tonumber(grade) or 0) >= GetConvarInt('inventory:bossgrade', 3)
end

MySQL.ready(function()
	MySQL.query([[CREATE TABLE IF NOT EXISTS `ox_licenses` (
		`type` varchar(60) NOT NULL,
		`owner` varchar(60) NOT NULL,
		`created` timestamp NULL DEFAULT current_timestamp(),
		PRIMARY KEY (`type`, `owner`)
	)]])
end)
