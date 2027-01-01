if not lib then return end

---Geldtaschen: Menue, anbieten und annehmen.
local MoneyBags = require 'modules.moneybags.shared'
local Utils = require 'modules.utils.client'

local cfg = MoneyBags.cfg

---@type number? Zeitpunkt, bis zu dem das aktuelle Angebot gilt
local offerUntil

local function notify(kind, text)
	lib.notify({ id = 'moneybag', type = kind, description = text })
end

---@param name string
function MoneyBags.is(name)
	return MoneyBags.get(name) ~= nil
end

---@param slot number
---@param out boolean
local function pack(slot, out)
	local slotData = PlayerData.inventory[slot]
	local bag = MoneyBags.get(slotData?.name)

	if not bag then return end

	local inside = slotData.metadata.money or 0
	local cash = 0

	for _, entry in pairs(PlayerData.inventory) do
		if entry.name == 'money' then cash += entry.count end
	end

	local limit = out and inside or math.min(cash, bag.max - inside)

	if limit < 1 then
		return notify('error', out and 'Da ist kein Geld drin.' or cash < 1 and 'Du hast kein Bargeld dabei.' or 'Da passt nichts mehr hinein.')
	end

	local input = lib.inputDialog(out and 'Geld herausnehmen' or 'Geld einpacken', {
		{
			type = 'number', label = 'Betrag', icon = 'dollar-sign', min = 1, max = limit, default = limit, required = true,
			description = not out and bag.min > 1 and ('Ab %s sieht man die Tasche in deiner Hand.'):format(MoneyBags.format(bag.min)) or nil,
		},
	})

	if not input then return end

	if not lib.progressBar({
		duration = 2500,
		label = out and 'Geld wird herausgenommen' or 'Geld wird eingepackt',
		canCancel = true,
		disable = { combat = true, car = true, sprint = true },
		anim = { dict = 'mp_arresting', clip = 'a_uncuff', flag = 49 },
	}) then return end

	local success, response = lib.callback.await('ox_inventory:packMoney', false, slot, math.floor(input[1]), out)

	if success then
		notify('success', ('In der Tasche: %s'):format(MoneyBags.format(response)))
	else
		notify('error', response or 'Das hat nicht geklappt.')
	end
end

---@param slot number
function MoneyBags.menu(slot)
	local slotData = PlayerData.inventory[slot]
	local bag = MoneyBags.get(slotData?.name)

	if not bag then return end

	local inside = slotData.metadata.money or 0

	lib.registerContext({
		id = 'ox_inventory_moneybag',
		title = slotData.metadata.label or slotData.label,
		options = {
			{ title = 'Geld einpacken', description = ('Drin: %s, Platz bis %s'):format(MoneyBags.format(inside), MoneyBags.format(bag.max)), icon = 'money-bill-wave', onSelect = function() pack(slot, false) end },
			{ title = 'Geld herausnehmen', icon = 'hand-holding-dollar', disabled = inside < 1, onSelect = function() pack(slot, true) end },
			{ title = 'Öffnen', icon = 'box-open', onSelect = function() client.openInventory('container', slot) end },
			{ title = 'Auf den Boden legen', description = 'Jeder kann sie dort durchsuchen oder mitnehmen.', icon = 'arrow-down', onSelect = function() require('modules.drops.client').drop(slot, 1) end },
		},
	})

	lib.showContext('ox_inventory_moneybag')
end

-- ---------------------------------------------------------------------------
-- Anbieten
-- ---------------------------------------------------------------------------
---@return table[]
local function ownBags()
	local list = {}

	for slot, slotData in pairs(PlayerData.inventory or {}) do
		if MoneyBags.get(slotData.name) then list[#list + 1] = slotData end
	end

	table.sort(list, function(a, b) return a.slot < b.slot end)

	return list
end

---@param target number
---@param slot number
local function offer(target, slot)
	local success, message = lib.callback.await('ox_inventory:offerBag', false, target, slot)

	if not success then return notify('error', message or 'Das geht gerade nicht.') end

	notify('inform', 'Du bietest die Tasche an.')
	Utils.PlayAnim(0, 'mp_common', 'givetake1_a', 4.0, 4.0, 1500, 50, 0.0, false, false, false)
end

if shared.target then
	exports.ox_target:addGlobalPlayer({
		{
			name = 'ox_inventory_offer_bag',
			icon = 'fas fa-sack-dollar',
			label = 'Geldtasche anbieten',
			distance = cfg.offerDistance,
			canInteract = function()
				return PlayerData.loaded and not PlayerData.dead and not cache.vehicle and ownBags()[1] ~= nil
			end,
			onSelect = function(data)
				local target = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
				local list = ownBags()

				if target <= 0 or #list == 0 then return end
				if #list == 1 then return offer(target, list[1].slot) end

				local options = {}

				for i = 1, #list do
					local entry = list[i]

					options[i] = {
						title = entry.metadata.label or entry.label,
						description = MoneyBags.format(entry.metadata.money or 0),
						icon = ('%s/%s.png'):format(client.imagepath, entry.name),
						onSelect = function() offer(target, entry.slot) end,
					}
				end

				lib.registerContext({ id = 'ox_inventory_offer', title = 'Was anbieten?', options = options })
				lib.showContext('ox_inventory_offer')
			end,
		},
	})
end

---@param accepted boolean
local function answer(accepted)
	if not offerUntil then return end

	offerUntil = nil
	SendNUIMessage({ action = 'oxsOffer' })
	TriggerServerEvent('ox_inventory:answerBagOffer', accepted)
end

lib.addKeybind({
	name = 'ox_inventory_offer_yes',
	description = 'Angebotene Geldtasche annehmen',
	defaultKey = 'Y',
	onPressed = function() answer(true) end,
})

lib.addKeybind({
	name = 'ox_inventory_offer_no',
	description = 'Angebotene Geldtasche ablehnen',
	defaultKey = 'X',
	onPressed = function() answer(false) end,
})

RegisterNetEvent('ox_inventory:bagOffer', function(data)
	if source == '' then return end

	offerUntil = GetGameTimer() + data.seconds * 1000
	data.image = ('%s/%s.png'):format(client.imagepath, data.image)
	SendNUIMessage({ action = 'oxsOffer', data = data })
end)

RegisterNetEvent('ox_inventory:bagOfferEnd', function()
	offerUntil = nil
	SendNUIMessage({ action = 'oxsOffer' })
end)

---Beide drehen sich zueinander und geben sich die Tasche.
RegisterNetEvent('ox_inventory:bagHandover', function(other)
	if source == '' then return end

	local player = GetPlayerFromServerId(other)

	if player ~= -1 then TaskTurnPedToFaceEntity(cache.ped, GetPlayerPed(player), 600) end

	Wait(300)
	Utils.PlayAnim(0, 'mp_common', 'givetake1_a', 6.0, 4.0, 1800, 50, 0.0, false, false, false)
end)

return MoneyBags
