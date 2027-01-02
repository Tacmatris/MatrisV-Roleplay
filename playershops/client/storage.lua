---Lager: Kartons abgeben, Regale auffuellen, eigene Ware bringen.
local Storage = {}

local cfg = lib.load('config')
local State = require 'client.state'

---@param kind string
---@param text string
local function notify(kind, text)
	lib.notify({ id = 'playershops', type = kind, description = text })
end

---@param name string
---@return string
local function imageOf(name)
	return ('%s/%s.png'):format(GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images'), name)
end

---@param id number
local function storeCrate(id)
	local carried = State.carrying

	if not carried then return end
	if carried.shop ~= id then return notify('error', 'Der Karton gehört zu einem anderen Laden.') end

	if not lib.progressBar({ duration = cfg.carry.storeTime, label = 'Einlagern', useWhileDead = false, canCancel = true, disable = { move = true, car = true, combat = true } }) then return end

	local success, message = lib.callback.await('playershops:storeCrate', false, id)

	notify(success and 'success' or 'error', success and ('%d× %s eingelagert.'):format(carried.count, carried.label) or message or 'Das hat nicht geklappt.')
end

---@param id number
local function refill(id)
	if not lib.progressBar({
		duration = cfg.carry.refillTime, label = 'Regale auffüllen', useWhileDead = false, canCancel = true, disable = { move = true, car = true, combat = true },
		anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer', flag = 1 },
	}) then return end

	local success, result = lib.callback.await('playershops:refill', false, id)

	if not success then return notify('error', result or 'Das hat nicht geklappt.') end

	notify('success', result > 0 and 'Die Regale sind aufgefüllt, soweit Ware da ist.' or 'Es gab nichts aufzufüllen.')
end

---@param title string
---@param list table[]
---@param onPick fun(entry: table)
local function choose(title, list, onPick)
	local options = {}

	for i, entry in ipairs(list) do
		options[i] = {
			title = entry.label, icon = imageOf(entry.item),
			description = entry.pack > 1 and ('%d Packungen zu %d Stück'):format(entry.count, entry.pack) or ('%d Stück'):format(entry.count),
			onSelect = function() onPick(entry) end,
		}
	end

	if not options[1] then options[1] = { title = 'Nichts Passendes da.', readOnly = true } end

	lib.registerContext({ id = 'playershops_goods', title = title, options = options })
	lib.showContext('playershops_goods')
end

---@param id number
local function bringOwn(id)
	local list, message = lib.callback.await('playershops:ownGoods', false, id)

	if not list then return notify('error', message or 'Das geht gerade nicht.') end

	choose('Eigene Ware einlagern', list, function(entry)
		local rows = { { type = 'number', label = entry.pack > 1 and ('Packungen zu %d Stück'):format(entry.pack) or 'Anzahl', default = entry.count, min = 1, max = entry.count, required = true } }

		if not entry.known then rows[2] = { type = 'number', label = 'Verkaufspreis in $', default = entry.price or 10, min = 1, max = entry.max, required = true } end

		local input = lib.inputDialog(entry.label, rows)

		if not input then return end

		local success, reason = lib.callback.await('playershops:storeOwn', false, id, entry.item, input[1], input[2])

		notify(success and 'success' or 'error', success and ('%s ist im Lager.'):format(entry.label) or reason or 'Das hat nicht geklappt.')
	end)
end

---@param id number
local function takeOut(id)
	local list, message = lib.callback.await('playershops:stockList', false, id)

	if not list then return notify('error', message or 'Das geht gerade nicht.') end

	choose('Ware mitnehmen', list, function(entry)
		local input = lib.inputDialog(entry.label, { { type = 'number', label = entry.pack > 1 and ('Packungen zu %d Stück'):format(entry.pack) or 'Anzahl', default = 1, min = 1, max = entry.count, required = true } })

		if not input then return end

		local success, reason = lib.callback.await('playershops:takeOut', false, id, entry.item, input[1])

		notify(success and 'success' or 'error', success and 'Mitgenommen.' or reason or 'Das hat nicht geklappt.')
	end)
end

---@param id number
function Storage.arrange(id)
	local success, message = lib.callback.await('playershops:arrange', false, id)

	if not success then notify('error', message or 'Das geht gerade nicht.') end
end

---@param id number
---@return table[]
function Storage.options(id)
	local function free() return State.role(id) ~= nil and not State.carrying end
	local function option(name, label, icon, allowed, action)
		return { name = ('playershops_%s_%d'):format(name, id), label = label, icon = ('fas fa-%s'):format(icon), distance = 2.2, canInteract = allowed, onSelect = function() CreateThread(function() action(id) end) end }
	end

	local options = {
		option('store', 'Karton ins Lager stellen', 'box', function() return State.role(id) ~= nil and State.carrying ~= nil end, storeCrate),
		option('refill', 'Regale auffüllen', 'boxes-stacked', free, refill),
		option('arrange', 'Laden einräumen', 'up-down-left-right', free, Storage.arrange),
	}

	if cfg.ownGoods.enabled then options[#options + 1] = option('own', 'Eigene Ware einlagern', 'hand-holding', free, bringOwn) end
	if cfg.stock.takeOut then options[#options + 1] = option('takeout', 'Ware mitnehmen', 'box-open', function() return State.role(id) == 'owner' and not State.carrying end, takeOut) end

	return options
end

return Storage
