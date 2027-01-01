if not lib then return end

---Magazine fuellen und in die Waffe stecken. Die Regeln stehen in modules/magazines/shared.lua.
local Magazines = require 'modules.magazines.shared'
local Drops = require 'modules.drops.client'

local cfg = Magazines.cfg

---@type { getWeapon: fun(): table?, canUse: fun(weapon: boolean): boolean, setUsing: fun(state: boolean) }
local hooks

---@param callbacks table
function Magazines.init(callbacks)
	hooks = callbacks
end

local function notify(kind, text)
	lib.notify({ id = 'magazine', type = kind, description = text })
end

---Kommt diese Munition in ein Magazin? Raketenwerfer, Muskete usw. laden sie weiter direkt.
---@param ammo string
---@param weapon table?
---@return boolean
function Magazines.usesMagazine(ammo, weapon)
	if not Magazines.forAmmo(ammo) then return false end

	return not (weapon and weapon.ammo == ammo and not Magazines.forWeapon(weapon.name))
end

---Lose Patronen im Inventar.
---@param ammo string
---@return number
local function looseAmmo(ammo)
	local total = 0

	for _, slotData in pairs(PlayerData.inventory) do
		if slotData.name == ammo and not slotData.metadata?.type then total += slotData.count end
	end

	return total
end

---@param slot number
local function fill(slot)
	local slotData = PlayerData.inventory[slot]
	local magazine = Magazines.get(slotData?.name)

	if not magazine then return end

	local inside = slotData.metadata.ammo or 0
	local free = magazine.size - inside
	local loose = looseAmmo(magazine.ammo)
	local ammoLabel = (require 'modules.items.client')[magazine.ammo]?.label or magazine.ammo

	if free <= 0 then return notify('inform', 'Das Magazin ist schon voll.') end
	if loose <= 0 then return notify('error', ('Dir fehlt Munition: %s'):format(ammoLabel)) end

	local limit = math.min(free, loose)
	local rows = {
		{
			type = 'slider', label = 'Patronen pro Magazin', description = ('%s, %d lose dabei'):format(ammoLabel, loose),
			min = 1, max = math.max(limit, 2), step = 1, default = limit, icon = 'circle-dot', required = true,
		},
	}

	-- Ein Regler von 1 bis 1 laesst sich nicht bedienen
	if limit == 1 then rows = {} end

	if slotData.count > 1 then
		rows[#rows + 1] = { type = 'number', label = 'Wie viele Magazine?', min = 1, max = slotData.count, default = 1, icon = 'layer-group', required = true }
	end

	local bullets, amount = 1, 1

	if #rows > 0 then
		local input = lib.inputDialog(slotData.metadata.label or magazine.label, rows)

		if not input then return end

		if limit > 1 then
			bullets, amount = input[1], input[2] or 1
		else
			amount = input[1]
		end
	end

	bullets, amount = math.floor(tonumber(bullets) or 0), math.floor(tonumber(amount) or 1)

	if bullets < 1 or amount < 1 then return end
	if bullets > free then bullets = free end
	if bullets * amount > loose then return notify('error', 'So viele Patronen hast du nicht.') end

	hooks.setUsing(true)

	local done = lib.progressBar({
		duration = math.min(cfg.maxFillTime, math.max(600, bullets * amount * cfg.fillTime)),
		label = ('Lade %d Patronen'):format(bullets * amount),
		canCancel = true,
		allowFalling = false,
		disable = { combat = true, sprint = true },
		anim = { dict = 'mp_arresting', clip = 'a_uncuff', flag = 49 },
	})

	if done then
		local success, message = lib.callback.await('ox_inventory:fillMagazine', false, slot, bullets, amount)

		if success then
			notify('success', amount > 1 and ('%dx %s'):format(amount, message) or message)
		else
			notify('error', message or 'Das hat nicht geklappt.')
		end
	end

	hooks.setUsing(false)
end

---@param slot number
local function empty(slot)
	local slotData = PlayerData.inventory[slot]

	if not Magazines.get(slotData?.name) then return end

	local amount = 1

	if slotData.count > 1 then
		local input = lib.inputDialog('Patronen herausnehmen', {
			{ type = 'number', label = 'Aus wie vielen Magazinen?', min = 1, max = slotData.count, default = 1, required = true },
		})

		if not input then return end

		amount = math.floor(tonumber(input[1]) or 1)
	end

	local success, message = lib.callback.await('ox_inventory:emptyMagazine', false, slot, amount)

	if not success then notify('error', message or 'Das hat nicht geklappt.') end
end

---Fuellt das Magazin in GTA wieder auf, solange noch Schuss uebrig sind.
---Ohne das wuerde die Waffe z.B. beim 33er-Magazin nach 12 Schuss selbst nachladen.
---@param weapon table
---@param ammo number?
function Magazines.keepFeeding(weapon, ammo)
	if not ammo or not Magazines.forWeapon(weapon.name) then return end

	local _, clip = GetAmmoInClip(cache.ped, weapon.hash)

	if clip and clip < ammo and clip <= 2 then
		SetAmmoInClip(cache.ped, weapon.hash, math.min(ammo, GetMaxAmmoInClip(cache.ped, weapon.hash, true)))
	end
end

---@param slot number? bestimmtes Magazin, sonst das vollste
---@param silent boolean? ohne Meldung, wenn nichts da ist
function Magazines.reload(slot, silent)
	local weapon = hooks.getWeapon()

	if not weapon or not hooks.canUse(true) or IsPedReloading(cache.ped) then return end
	if EnableWeaponWheel or weapon.metadata.durability <= 0 then return end

	hooks.setUsing(true)

	local ped = cache.ped
	local left = GetAmmoInPedWeapon(ped, weapon.hash)
	local old = Magazines.inserted(weapon.name, weapon.metadata)
	local motion = cfg.dropOnReload and old and Drops.ejectMotion(old) or nil
	local ammo, message = lib.callback.await('ox_inventory:reloadMagazine', false, slot, motion, left)
	local current = hooks.getWeapon()

	if ammo and current and current.hash == weapon.hash then
		current.metadata.ammo = ammo
		current.timer = 0

		SetPedAmmo(ped, weapon.hash, ammo)

		if cache.vehicle then
			SetAmmoInClip(ped, weapon.hash, math.min(ammo, GetMaxAmmoInClip(ped, weapon.hash, true)))

			if cache.seat > -1 or IsVehicleStopped(cache.vehicle) then TaskReloadWeapon(ped, true) end
		else
			SetAmmoInClip(ped, weapon.hash, 0)
			MakePedReload(ped)

			local deadline = GetGameTimer() + 4000

			Wait(100)

			while IsPedReloading(ped) and GetGameTimer() < deadline do
				DisableControlAction(0, 22, true)
				Wait(0)
			end

			-- Abgebrochen (z.B. durch Rollen)? Das Magazin steckt trotzdem schon drin.
			local _, clip = GetAmmoInClip(ped, weapon.hash)

			if clip == 0 then RefillAmmoInstantly(ped) end
		end
	elseif not ammo and message and not silent then
		notify('error', message)
	end

	hooks.setUsing(false)
end

---@param slot number Slot mit Munition
local function pickMagazine(slot)
	local slotData = PlayerData.inventory[slot]
	local ammo = slotData.name

	if slotData.metadata?.type then return notify('error', 'Diese Munition passt in kein Magazin.') end

	local options = {}

	for magazineSlot, entry in pairs(PlayerData.inventory) do
		local magazine = Magazines.get(entry.name)

		if magazine and magazine.ammo == ammo and (entry.metadata.ammo or 0) < magazine.size then
			options[#options + 1] = {
				title = entry.metadata.label or entry.label,
				description = entry.count > 1 and ('%d Stück'):format(entry.count) or nil,
				icon = ('%s/%s.png'):format(client.imagepath, entry.name),
				progress = (entry.metadata.ammo or 0) / magazine.size * 100,
				slot = magazineSlot,
				onSelect = function() fill(magazineSlot) end,
			}
		end
	end

	if #options == 0 then
		local names = Magazines.forAmmo(ammo)
		local labels = {}

		for i = 1, math.min(#names, 4) do labels[i] = cfg.magazines[names[i]].label end

		return notify('error', ('Du hast kein Magazin, in das das passt (z.B. %s).'):format(table.concat(labels, ', ')))
	end

	if #options == 1 then return options[1].onSelect() end

	table.sort(options, function(a, b) return a.slot < b.slot end)
	lib.registerContext({ id = 'ox_inventory_magazines', title = 'Welches Magazin füllen?', options = options })
	lib.showContext('ox_inventory_magazines')
end

---Magazin oder Munition benutzt.
---@param slot number
function Magazines.use(slot)
	local slotData = PlayerData.inventory[slot]
	local magazine = Magazines.get(slotData?.name)

	if not slotData then return end
	if not magazine then return pickMagazine(slot) end

	local inside = slotData.metadata.ammo or 0
	local weapon = hooks.getWeapon()
	local options = {}

	if inside > 0 and weapon and Magazines.fits(weapon.name, slotData.name) then
		options[#options + 1] = { title = 'In die Waffe stecken', icon = 'gun', onSelect = function() Magazines.reload(slot) end }
	end

	if inside < magazine.size then
		options[#options + 1] = { title = 'Füllen', description = ('%d von %d Schuss'):format(inside, magazine.size), icon = 'plus', onSelect = function() fill(slot) end }
	end

	if inside > 0 then
		options[#options + 1] = { title = 'Patronen herausnehmen', icon = 'minus', onSelect = function() empty(slot) end }
	end

	if #options == 1 then return options[1].onSelect() end

	lib.registerContext({ id = 'ox_inventory_magazine', title = slotData.metadata.label or magazine.label, options = options })
	lib.showContext('ox_inventory_magazine')
end

return Magazines
