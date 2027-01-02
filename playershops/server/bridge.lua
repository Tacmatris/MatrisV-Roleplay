---Verbindung zu ESX: Wer ist das, was hat er auf dem Konto?
local Bridge = {}

local cfg = lib.load('config')
local ESX = exports.es_extended:getSharedObject()

---@param source number
---@return string? identifier
function Bridge.identifier(source)
	local player = ESX.GetPlayerFromId(source)

	return player and player.identifier
end

---@param source number
---@return string
function Bridge.name(source)
	local player = ESX.GetPlayerFromId(source)

	return player and player.getName() or GetPlayerName(source) or 'Unbekannt'
end

---@param identifier string
---@return number? source
function Bridge.sourceOf(identifier)
	local player = ESX.GetPlayerFromIdentifier(identifier)

	return player and player.source
end

---@param source number
---@param amount number
---@param reason string
---@return boolean
function Bridge.pay(source, amount, reason)
	if amount <= 0 then return true end

	local player = ESX.GetPlayerFromId(source)
	local account = player and player.getAccount(cfg.account)

	if not account or account.money < amount then return false end

	player.removeAccountMoney(cfg.account, amount, reason)

	return true
end

---@param source number
---@param amount number
---@param reason string
---@return boolean
function Bridge.give(source, amount, reason)
	local player = ESX.GetPlayerFromId(source)

	if not player then return false end
	if amount > 0 then player.addAccountMoney(cfg.account, amount, reason) end

	return true
end

---@param source number
---@param message string
---@param kind string?
function Bridge.notify(source, message, kind)
	TriggerClientEvent('ox_lib:notify', source, { id = 'playershops', type = kind or 'inform', description = message })
end

return Bridge
