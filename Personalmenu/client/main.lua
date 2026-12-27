ESX = nil

plyPed = PlayerPedId()

local isDead = false
local noclip, godmode, invisible = false, false, false
local showcoord, showname = false, false
local gamerTags = {}

local playerGroup = nil
local societymoney = nil

-- Fahrzeug, für das das Menü gerade gebaut ist, und dessen Zustand
local menuVehicle = nil
local vehState = {}
local windowsDown = {}
local cruise = {vehicle = nil, speed = nil}

local DOORS = {
	{index = 0, bone = 'door_dside_f', label = 'vehicle_door_frontleft'},
	{index = 1, bone = 'door_pside_f', label = 'vehicle_door_frontright'},
	{index = 2, bone = 'door_dside_r', label = 'vehicle_door_backleft'},
	{index = 3, bone = 'door_pside_r', label = 'vehicle_door_backright'}
}

local WINDOWS = {
	{index = 0, bone = 'window_lf', label = 'vehicle_door_frontleft'},
	{index = 1, bone = 'window_rf', label = 'vehicle_door_frontright'},
	{index = 2, bone = 'window_lr', label = 'vehicle_door_backleft'},
	{index = 3, bone = 'window_rr', label = 'vehicle_door_backright'}
}

local HOOD, TRUNK = 4, 5

Citizen.CreateThread(function()
	while ESX == nil do
		TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
		Citizen.Wait(10)
	end

	while ESX.GetPlayerData().job == nil do
		Citizen.Wait(10)
	end

	ESX.PlayerData = ESX.GetPlayerData()
	RefreshMoney()
end)

RegisterNetEvent('esx:playerLoaded')
AddEventHandler('esx:playerLoaded', function(xPlayer)
	if ESX == nil then return end
	ESX.PlayerData = xPlayer
end)

RegisterNetEvent('esx:setJob')
AddEventHandler('esx:setJob', function(job)
	if ESX == nil or ESX.PlayerData == nil then return end
	ESX.PlayerData.job = job
	RefreshMoney()
end)

AddEventHandler('esx:onPlayerDeath', function()
	isDead = true
	UI.Close()

	if ESX ~= nil then
		ESX.UI.Menu.CloseAll()
	end
end)

AddEventHandler('playerSpawned', function()
	isDead = false
end)

-- Firmenkonto --
local function isBoss()
	return ESX.PlayerData.job ~= nil and ESX.PlayerData.job.grade_name == 'boss'
end

function RefreshMoney()
	societymoney = nil

	if isBoss() then
		ESX.TriggerServerCallback('esx_society:getSocietyMoney', function(money)
			societymoney = money
		end, ESX.PlayerData.job.name)
	end
end

RegisterNetEvent('esx_addonaccount:setMoney')
AddEventHandler('esx_addonaccount:setMoney', function(society, money)
	if ESX ~= nil and ESX.PlayerData ~= nil and isBoss() and 'society_' .. ESX.PlayerData.job.name == society then
		societymoney = money
	end
end)

-- Hilfsfunktionen --
local function isTrue(value)
	return value == true or value == 1
end

local function formatMoney(amount)
	return '$' .. ESX.Math.GroupDigits(amount or 0)
end

local function getAccountMoney(name)
	for _, account in ipairs(ESX.PlayerData.accounts or {}) do
		if account.name == name then
			return account.money
		end
	end

	return nil
end

local function getCash()
	return ESX.PlayerData.money or getAccountMoney('money') or 0
end

local function getNearbyPlayer()
	local player, distance = ESX.Game.GetClosestPlayer()

	if player == -1 or distance == -1 or distance > 3.0 then
		ESX.ShowNotification(_U('players_nearby'))
		return nil
	end

	return player
end

local function promptAmount()
	local value = UI.Prompt(_U('dialogbox_amount'), {numeric = true, maxLength = 8})
	if value == nil then return nil end

	local amount = tonumber(value)
	amount = amount and ESX.Math.Round(amount)

	if amount == nil or amount <= 0 then
		ESX.ShowNotification(_U('amount_invalid'))
		return nil
	end

	return amount
end

function Text(text)
	SetTextColour(186, 186, 186, 255)
	SetTextFont(0)
	SetTextScale(0.378, 0.378)
	SetTextWrap(0.0, 1.0)
	SetTextCentre(false)
	SetTextDropshadow(0, 0, 0, 0, 255)
	SetTextEdge(1, 0, 0, 0, 205)
	SetTextEntry('STRING')
	AddTextComponentString(text)
	DrawText(0.2999, 0.857)
end

function startAnimAction(lib, anim)
	ESX.Streaming.RequestAnimDict(lib, function()
		TaskPlayAnim(plyPed, lib, anim, 8.0, 1.0, -1, 49, 0, false, false, false)
	end)
end

-- Administration --
RegisterNetEvent('KorioZ-PersonalMenu:Admin_BringC')
AddEventHandler('KorioZ-PersonalMenu:Admin_BringC', function(plyPedCoords)
	SetEntityCoords(plyPed, plyPedCoords)
end)

local function admin_tp_toplayer()
	local plyId = UI.PromptNumber(_U('dialogbox_playerid'))
	if plyId == nil then return end

	local target = GetPlayerFromServerId(plyId)

	if target == -1 then
		ESX.ShowNotification(_U('player_not_found'))
		return
	end

	SetEntityCoords(plyPed, GetEntityCoords(GetPlayerPed(target)))
	UI.Close()
end

local function admin_tp_playertome()
	local plyId = UI.PromptNumber(_U('dialogbox_playerid'))
	if plyId == nil then return end

	TriggerServerEvent('KorioZ-PersonalMenu:Admin_BringS', plyId, GetEntityCoords(plyPed))
	UI.Close()
end

local function admin_tp_pos()
	local pos = UI.Prompt(_U('dialogbox_xyz'), {placeholder = '215.8 -810.1 30.7'})
	if pos == nil then return end

	local x, y, z = string.match(pos, '(%-?[%d%.]+)[%s,]+(%-?[%d%.]+)[%s,]+(%-?[%d%.]+)')
	x, y, z = tonumber(x), tonumber(y), tonumber(z)

	if x == nil or y == nil or z == nil then
		ESX.ShowNotification(_U('coords_invalid'))
		return
	end

	SetEntityCoords(plyPed, x + 0.0, y + 0.0, z + 0.0)
	UI.Close()
end

local function admin_no_clip()
	noclip = not noclip

	FreezeEntityPosition(plyPed, noclip)
	SetEntityCollision(plyPed, not noclip, not noclip)
	SetEntityInvincible(plyPed, noclip or godmode)
	SetEntityVisible(plyPed, not (noclip or invisible), false)
	SetEveryoneIgnorePlayer(PlayerId(), noclip)
	SetPoliceIgnorePlayer(PlayerId(), noclip)

	if noclip then
		ESX.ShowNotification(_U('admin_noclipon'))
		TriggerServerEvent('KorioZ-PersonalMenu:admin_noclipon', noclip)
	else
		ESX.ShowNotification(_U('admin_noclipoff'))
	end

	UI.Close()
end

local function getCamDirection()
	local heading = GetGameplayCamRelativeHeading() + GetEntityHeading(plyPed)
	local pitch = GetGameplayCamRelativePitch()
	local coords = vector3(-math.sin(heading * math.pi / 180.0), math.cos(heading * math.pi / 180.0), math.sin(pitch * math.pi / 180.0))
	local len = math.sqrt((coords.x * coords.x) + (coords.y * coords.y) + (coords.z * coords.z))

	if len ~= 0 then
		coords = coords / len
	end

	return coords
end

local function admin_godmode()
	godmode = not godmode
	SetEntityInvincible(plyPed, godmode or noclip)

	if godmode then
		ESX.ShowNotification(_U('admin_godmodeon'))
		TriggerServerEvent('KorioZ-PersonalMenu:godmode', godmode)
	else
		ESX.ShowNotification(_U('admin_godmodeoff'))
	end
end

local function admin_mode_fantome()
	invisible = not invisible
	SetEntityVisible(plyPed, not (invisible or noclip), false)

	if invisible then
		ESX.ShowNotification(_U('admin_ghoston'))
		TriggerServerEvent('KorioZ-PersonalMenu:ghostmode', invisible)
	else
		ESX.ShowNotification(_U('admin_ghostoff'))
	end
end

local function admin_vehicle_repair()
	local car = GetVehiclePedIsIn(plyPed, false)

	if car == 0 then
		ESX.ShowNotification(_U('no_vehicle'))
		return
	end

	SetVehicleFixed(car)
	SetVehicleDirtLevel(car, 0.0)
	TriggerServerEvent('KorioZ-PersonalMenu:repair', car)
end

local function modo_showname()
	showname = not showname

	if not showname then
		for player, tag in pairs(gamerTags) do
			RemoveMpGamerTag(tag)
			gamerTags[player] = nil
		end
	end
end

function admin_tp_marker()
	local WaypointHandle = GetFirstBlipInfoId(8)

	if not isTrue(DoesBlipExist(WaypointHandle)) then
		ESX.ShowNotification(_U('admin_nomarker'))
		return
	end

	local waypointCoords = GetBlipInfoIdCoord(WaypointHandle)

	for height = 1, 1000 do
		SetPedCoordsKeepVehicle(PlayerPedId(), waypointCoords.x, waypointCoords.y, height + 0.0)

		if isTrue((GetGroundZFor_3dCoord(waypointCoords.x, waypointCoords.y, height + 0.0))) then
			break
		end

		Citizen.Wait(0)
	end

	TriggerServerEvent('KorioZ-PersonalMenu:WaypointHandle', WaypointHandle, waypointCoords.x, waypointCoords.y)
	ESX.ShowNotification(_U('admin_tpmarker'))
end

local function changer_skin()
	UI.Close()
	Citizen.Wait(100)
	TriggerEvent('esx_skin:openSaveableMenu')
end

local function save_skin()
	TriggerEvent('esx_skin:requestSaveSkin')
end

-- Zubehör --
local function SetUnsetAccessory(accessory)
	ESX.TriggerServerCallback('esx_accessories:get', function(hasAccessory, accessorySkin)
		local _accessory = string.lower(accessory)

		if not hasAccessory then
			ESX.ShowNotification(_U('accessories_no_' .. _accessory))
			return
		end

		TriggerEvent('skinchanger:getSkin', function(skin)
			local mAccessory = -1
			local mColor = 0

			if _accessory == 'glasses' then
				mAccessory = 0
				startAnimAction('clothingspecs', 'try_glasses_positive_a')
				Citizen.Wait(1000)
				handsup, pointing = false, false
				ClearPedTasks(plyPed)
			elseif _accessory == 'helmet' then
				startAnimAction('missfbi4', 'takeoff_mask')
				Citizen.Wait(1000)
				handsup, pointing = false, false
				ClearPedTasks(plyPed)
			elseif _accessory == 'mask' then
				mAccessory = 0
				startAnimAction('missfbi4', 'takeoff_mask')
				Citizen.Wait(850)
				handsup, pointing = false, false
				ClearPedTasks(plyPed)
			end

			if skin[_accessory .. '_1'] == mAccessory then
				mAccessory = accessorySkin[_accessory .. '_1']
				mColor = accessorySkin[_accessory .. '_2']
			end

			TriggerEvent('skinchanger:loadClothes', skin, {
				[_accessory .. '_1'] = mAccessory,
				[_accessory .. '_2'] = mColor
			})
		end)
	end, accessory)
end

-- Fahrzeug --
local function getDrivenVehicle()
	local vehicle = GetVehiclePedIsIn(plyPed, false)

	if vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == plyPed then
		return vehicle
	end

	return nil
end

local function hasBone(vehicle, bone)
	return GetEntityBoneIndexByName(vehicle, bone) ~= -1
end

-- Zustand einmal beim Öffnen lesen. Danach wird er mitgeführt, weil Türen und Motor
-- erst nach ihrer Animation den neuen Zustand melden.
local function readVehicleState(vehicle)
	if windowsDown.vehicle ~= vehicle then
		windowsDown = {vehicle = vehicle}
	end

	if cruise.vehicle ~= vehicle then
		cruise = {vehicle = vehicle, speed = nil}
	end

	vehState = {engine = isTrue(GetIsVehicleEngineRunning(vehicle)), doors = {}}

	for door = 0, TRUNK do
		vehState.doors[door] = GetVehicleDoorAngleRatio(vehicle, door) > 0.1
	end
end

local function toggleEngine()
	vehState.engine = not vehState.engine
	SetVehicleEngineOn(menuVehicle, vehState.engine, false, true)
	SetVehicleUndriveable(menuVehicle, not vehState.engine)
end

local function toggleDoor(door)
	vehState.doors[door] = not vehState.doors[door]

	if vehState.doors[door] then
		SetVehicleDoorOpen(menuVehicle, door, false, false)
	else
		SetVehicleDoorShut(menuVehicle, door, false)
	end
end

local function setWindow(window, down)
	windowsDown[window] = down

	if down then
		RollDownWindow(menuVehicle, window)
	else
		RollUpWindow(menuVehicle, window)
	end
end

local function setCruise(speed)
	if cruise.speed == speed then
		cruise.speed = nil
		SetVehicleMaxSpeed(menuVehicle, 0.0)
		ESX.ShowNotification(_U('vehicle_cruise_off'))
		return
	end

	local current = GetEntitySpeed(menuVehicle)
	local limit = speed == 'current' and current or speed / 3.6

	if speed == 'current' and current < 1.0 then
		ESX.ShowNotification(_U('vehicle_cruise_standing'))
		return
	end

	if speed ~= 'current' and current > limit + 0.3 then
		ESX.ShowNotification(_U('vehicle_cruise_too_fast'))
		return
	end

	cruise.speed = speed
	SetVehicleMaxSpeed(menuVehicle, limit)
	ESX.ShowNotification(_U('vehicle_cruise_on', math.floor(limit * 3.6 + 0.5)))
end

local function toggleExtra(extra)
	if GetVehicleEngineHealth(menuVehicle) <= 999.99999 then
		ESX.ShowNotification(_U('vehicle_extra_damaged'))
		return
	end

	-- Der dritte Wert heißt "deaktivieren": 1 = Extra aus, 0 = Extra an
	SetVehicleExtra(menuVehicle, extra, isTrue(IsVehicleExtraTurnedOn(menuVehicle, extra)) and 1 or 0)
end

-- Menü aufbauen --
-- Jeder Bereich hat Zeilen: action (Knopf), toggle (an/aus), chips (mehrere Knöpfe), info (nur Anzeige).
-- "handlers" enthält zu jeder Zeilen-ID die Funktion, die beim Auswählen läuft.
local function BuildMenu()
	local handlers = {}
	local sections = {}

	local function section(id, label)
		local rows = {}
		local self = {id = id, label = label, rows = rows}

		function self.heading(text)
			rows[#rows + 1] = {type = 'heading', label = text}
		end

		function self.info(text, value)
			rows[#rows + 1] = {type = 'info', label = text, value = value}
		end

		function self.action(rowId, text, handler)
			rows[#rows + 1] = {type = 'action', id = rowId, label = text}
			handlers[rowId] = handler
		end

		function self.toggle(rowId, text, on, handler)
			rows[#rows + 1] = {type = 'toggle', id = rowId, label = text, on = on}
			handlers[rowId] = handler
		end

		function self.chips(rowId, text, options, handler, value)
			rows[#rows + 1] = {type = 'chips', id = rowId, label = text, options = options, value = value}
			handlers[rowId] = handler
		end

		sections[#sections + 1] = self
		return self
	end

	-- Aktionen
	local actions = section('actions', _U('actions_title'))
	actions.action('search', _U('actions_search'), function()
		UI.Close()
		exports.ox_inventory:openNearbyInventory()
	end)

	-- Brieftasche
	local wallet = section('wallet', _U('wallet_title'))
	local moneyOptions = {
		{value = 'give', label = _U('wallet_option_give')},
		{value = 'drop', label = _U('wallet_option_drop')}
	}

	local function moneyHandler(itemType, itemName)
		return function(option)
			-- Erst prüfen, ob es überhaupt geht, dann nach dem Betrag fragen
			if option == 'give' and getNearbyPlayer() == nil then return end

			if option == 'drop' and isTrue(IsPedSittingInAnyVehicle(plyPed)) then
				ESX.ShowNotification(_U('in_vehicle_drop'))
				return
			end

			local amount = promptAmount()
			if amount == nil then return end

			if option == 'give' then
				local target = getNearbyPlayer()
				if target == nil then return end

				if isTrue(IsPedSittingInAnyVehicle(GetPlayerPed(target))) then
					ESX.ShowNotification(_U('in_vehicle_give'))
					return
				end

				TriggerServerEvent('esx:giveInventoryItem', GetPlayerServerId(target), itemType, itemName, amount)
			else
				TriggerServerEvent('esx:removeInventoryItem', itemType, itemName, amount)
			end

			UI.Close()
		end
	end

	wallet.chips('cash', _U('wallet_money'), moneyOptions, moneyHandler('item_money', 'money'), formatMoney(getCash()))

	local blackMoney = getAccountMoney('black_money')
	if blackMoney ~= nil then
		wallet.chips('black_money', _U('wallet_blackmoney'), moneyOptions, moneyHandler('item_account', 'black_money'), formatMoney(blackMoney))
	end

	local bankMoney = getAccountMoney('bank')
	if bankMoney ~= nil then
		wallet.info(_U('wallet_bankmoney'), formatMoney(bankMoney))
	end

	local job = ESX.PlayerData.job
	wallet.info(_U('wallet_job'), ('%s, %s'):format(job.label, job.grade_label))

	if Config.EnableJsfourIDCard then
		local cardOptions = {
			{value = 'check', label = _U('wallet_card_check')},
			{value = 'show', label = _U('wallet_card_show')}
		}

		local function cardHandler(cardType)
			return function(option)
				local me = GetPlayerServerId(PlayerId())
				local viewer = me

				if option == 'show' then
					local target = getNearbyPlayer()
					if target == nil then return end
					viewer = GetPlayerServerId(target)
				end

				TriggerServerEvent('jsfour-idcard:open', me, viewer, cardType)
				UI.Close()
			end
		end

		wallet.heading(_U('wallet_cards'))
		wallet.chips('card_id', _U('wallet_card_id'), cardOptions, cardHandler(nil))
		wallet.chips('card_driver', _U('wallet_card_driver'), cardOptions, cardHandler('driver'))
		wallet.chips('card_weapon', _U('wallet_card_weapon'), cardOptions, cardHandler('weapon'))
	end

	-- Zubehör
	if Config.EnableAccessories then
		local accessories = section('accessories', _U('accessories_title'))

		for _, accessory in ipairs({'Ears', 'Glasses', 'Helmet', 'Mask'}) do
			accessories.action('accessory_' .. accessory, _U('accessories_' .. string.lower(accessory)), function()
				SetUnsetAccessory(accessory)
			end)
		end
	end

	-- Fahrzeug, nur für den Fahrer
	local vehicle = getDrivenVehicle()

	if vehicle ~= menuVehicle then
		menuVehicle = vehicle
		if vehicle ~= nil then readVehicleState(vehicle) end
	end

	if vehicle ~= nil then
		local veh = section('vehicle', _U('vehicle_title'))
		veh.car = {engine = vehState.engine, parts = {}}

		-- Wer inzwischen ausgestiegen ist, steuert das alte Fahrzeug nicht mehr
		local function inVehicle(handler)
			return function(value)
				if getDrivenVehicle() ~= vehicle then
					ESX.ShowNotification(_U('no_vehicle'))
					return
				end

				handler(value)
			end
		end

		veh.toggle('engine', _U('vehicle_engine'), vehState.engine, inVehicle(toggleEngine))

		local doorOptions = {}
		for _, door in ipairs(DOORS) do
			if hasBone(vehicle, door.bone) then
				local open = vehState.doors[door.index]
				doorOptions[#doorOptions + 1] = {value = door.index, label = _U(door.label), on = open}
				veh.car.parts['door' .. door.index] = open
			end
		end

		if #doorOptions > 0 then
			veh.chips('door', _U('vehicle_doors'), doorOptions, inVehicle(toggleDoor))
		end

		local windowOptions = {}
		for _, window in ipairs(WINDOWS) do
			if hasBone(vehicle, window.bone) then
				local down = windowsDown[window.index] == true
				windowOptions[#windowOptions + 1] = {value = window.index, label = _U(window.label), on = down}
				veh.car.parts['window' .. window.index] = down
			end
		end

		if #windowOptions > 0 then
			windowOptions[#windowOptions + 1] = {value = 'down', label = _U('vehicle_windows_down')}
			windowOptions[#windowOptions + 1] = {value = 'up', label = _U('vehicle_windows_up')}

			veh.chips('window', _U('vehicle_windows'), windowOptions, inVehicle(function(option)
				if option == 'down' or option == 'up' then
					for _, window in ipairs(WINDOWS) do
						setWindow(window.index, option == 'down')
					end
				else
					setWindow(option, not windowsDown[option])
				end
			end))
		end

		local flapOptions = {}
		if hasBone(vehicle, 'bonnet') then
			flapOptions[#flapOptions + 1] = {value = HOOD, label = _U('vehicle_hood'), on = vehState.doors[HOOD]}
			veh.car.parts.hood = vehState.doors[HOOD]
		end
		if hasBone(vehicle, 'boot') then
			flapOptions[#flapOptions + 1] = {value = TRUNK, label = _U('vehicle_trunk'), on = vehState.doors[TRUNK]}
			veh.car.parts.trunk = vehState.doors[TRUNK]
		end

		if #flapOptions > 0 then
			veh.chips('flap', _U('vehicle_flaps'), flapOptions, inVehicle(toggleDoor))
		end

		local cruiseOptions = {{value = 'current', label = _U('vehicle_cruise_current'), on = cruise.speed == 'current'}}
		for _, speed in ipairs(Config.CruiseSpeeds) do
			cruiseOptions[#cruiseOptions + 1] = {value = speed, label = tostring(speed), on = cruise.speed == speed}
		end
		veh.chips('cruise', _U('vehicle_cruise'), cruiseOptions, inVehicle(setCruise))

		local extraOptions = {}
		for extra = 0, 20 do
			if isTrue(DoesExtraExist(vehicle, extra)) then
				extraOptions[#extraOptions + 1] = {value = extra, label = tostring(extra), on = isTrue(IsVehicleExtraTurnedOn(vehicle, extra))}
			end
		end
		if #extraOptions > 0 then
			veh.chips('extra', _U('vehicle_extras'), extraOptions, inVehicle(toggleExtra))
		end

		-- Lackierungen zählen im Spiel ab 0
		local liveryOptions = {}
		for livery = 0, GetVehicleLiveryCount(vehicle) - 1 do
			liveryOptions[#liveryOptions + 1] = {value = livery, label = tostring(livery + 1), on = GetVehicleLivery(vehicle) == livery}
		end
		if #liveryOptions > 0 then
			veh.chips('livery', _U('vehicle_liveries'), liveryOptions, inVehicle(function(livery)
				SetVehicleLivery(vehicle, livery)
			end))
		end
	end

	-- Geschäftsführung
	if isBoss() then
		local boss = section('boss', _U('bossmanagement_title'))

		if societymoney ~= nil then
			boss.info(_U('bossmanagement_chest'), formatMoney(societymoney))
		end

		local function bossHandler(event, ...)
			local args = {...}

			return function()
				if not isBoss() then
					ESX.ShowNotification(_U('missing_rights'))
					return
				end

				local target = getNearbyPlayer()
				if target == nil then return end

				TriggerServerEvent('KorioZ-PersonalMenu:' .. event, GetPlayerServerId(target), table.unpack(args))
			end
		end

		boss.heading(_U('bossmanagement_nearest'))
		boss.action('boss_hire', _U('bossmanagement_hire_button'), bossHandler('Boss_recruterplayer', job.name, 0))
		boss.action('boss_promote', _U('bossmanagement_promote_button'), bossHandler('Boss_promouvoirplayer'))
		boss.action('boss_demote', _U('bossmanagement_demote_button'), bossHandler('Boss_destituerplayer'))
		boss.action('boss_fire', _U('bossmanagement_fire_button'), bossHandler('Boss_virerplayer'))
	end

	-- Einstellungen
	local settings = section('settings', _U('settings_title'))

	local function commandHandler(name)
		return function()
			local command = Config.SettingsCommands[name]

			if command == nil or command == '' then
				ESX.ShowNotification(_U('settings_not_configured'))
				return
			end

			UI.Close()
			ExecuteCommand(command)
		end
	end

	settings.action('settings_skin', _U('settings_skin'), commandHandler('skin'))
	settings.action('settings_phone', _U('settings_phone'), commandHandler('phone'))
	settings.action('settings_phoneprop', _U('settings_phoneprop'), commandHandler('phoneProp'))

	-- Administration
	if playerGroup == 'admin' then
		local admin = section('admin', _U('admin_title'))

		admin.toggle('admin_noclip', _U('admin_noclip_button'), noclip, admin_no_clip)
		admin.toggle('admin_godmode', _U('admin_godmode_button'), godmode, admin_godmode)
		admin.toggle('admin_ghost', _U('admin_ghostmode_button'), invisible, admin_mode_fantome)
		admin.toggle('admin_coords', _U('admin_showxyz_button'), showcoord, function() showcoord = not showcoord end)
		admin.toggle('admin_names', _U('admin_showname_button'), showname, modo_showname)

		admin.heading(_U('admin_teleport'))
		admin.action('admin_goto', _U('admin_goto_button'), admin_tp_toplayer)
		admin.action('admin_bring', _U('admin_bring_button'), admin_tp_playertome)
		admin.action('admin_xyz', _U('admin_tpxyz_button'), admin_tp_pos)
		admin.action('admin_marker', _U('admin_tpmarker_button'), admin_tp_marker)

		admin.heading(_U('admin_tools'))
		admin.action('admin_repair', _U('admin_repairveh_button'), admin_vehicle_repair)
		admin.action('admin_skin', _U('admin_changeskin_button'), changer_skin)
		admin.action('admin_saveskin', _U('admin_saveskin_button'), save_skin)
	end

	-- Funktionen lassen sich nicht an die Oberfläche schicken, darum nur die Daten weitergeben
	local data = {}
	for i, s in ipairs(sections) do
		data[i] = {id = s.id, label = s.label, rows = s.rows, car = s.car}
	end

	local name = GetPlayerName(PlayerId())
	if ESX.PlayerData.firstName and ESX.PlayerData.lastName then
		name = ESX.PlayerData.firstName .. ' ' .. ESX.PlayerData.lastName
	end

	return {
		server = Config.servername,
		player = {name = name, id = GetPlayerServerId(PlayerId()), job = job.label},
		cash = formatMoney(getCash()),
		bank = bankMoney ~= nil and formatMoney(bankMoney) or nil,
		sections = data,
		text = {
			cash = _U('wallet_money'),
			bank = _U('wallet_bankmoney'),
			id = _U('ui_id'),
			select = _U('ui_select'),
			confirm = _U('ui_confirm'),
			back = _U('ui_back'),
			cancel = _U('ui_cancel'),
			navigate = _U('ui_navigate')
		}
	}, handlers
end

function OpenPersonalMenu()
	ESX.TriggerServerCallback('KorioZ-PersonalMenu:Admin_getUsergroup', function(group)
		if UI.isOpen or isDead then return end

		playerGroup = group
		ESX.PlayerData = ESX.GetPlayerData()
		menuVehicle = nil

		UI.Open(BuildMenu())
	end)
end

function RefreshPersonalMenu()
	if not UI.isOpen then return end

	ESX.PlayerData = ESX.GetPlayerData()
	UI.Update(BuildMenu())
end

Citizen.CreateThread(function()
	while true do
		plyPed = PlayerPedId()

		if ESX ~= nil and ESX.PlayerData ~= nil and ESX.PlayerData.job ~= nil then
			if IsControlJustReleased(0, Config.Menu.clavier) and not isDead then
				if UI.isOpen then
					UI.Close()
				elseif not IsPauseMenuActive() then
					OpenPersonalMenu()
				end
			end

			-- Ein- oder ausgestiegen, während das Menü offen ist
			if UI.isOpen and getDrivenVehicle() ~= menuVehicle then
				RefreshPersonalMenu()
			end

			if IsControlPressed(1, Config.TPMarker.clavier1) and IsControlJustReleased(1, Config.TPMarker.clavier2) and GetLastInputMethod(2) and not isDead then
				ESX.TriggerServerCallback('KorioZ-PersonalMenu:Admin_getUsergroup', function(group)
					if group == 'mod' or group == 'admin' or group == 'superadmin' or group == 'owner' then
						admin_tp_marker()
					end
				end)
			end
		end

		if IsControlJustReleased(0, Config.stopAnim.clavier) and GetLastInputMethod(2) and not isDead then
			handsup, pointing = false, false
			ClearPedTasks(plyPed)
		end

		if showcoord then
			local playerPos = GetEntityCoords(plyPed)
			Text('~r~X: ' .. playerPos.x .. ' ~n~~r~Y:~r~ ' .. playerPos.y .. ' ~n~~r~Z: ' .. playerPos.z .. ' ~n~~r~Angle: ' .. GetEntityHeading(plyPed))
		end

		if noclip then
			local coords = GetEntityCoords(plyPed)
			local camCoords = getCamDirection()

			SetEntityVelocity(plyPed, 0.01, 0.01, 0.01)

			if IsControlPressed(0, 32) then
				coords = coords + (Config.noclip_speed * camCoords)
			end

			if IsControlPressed(0, 269) then
				coords = coords - (Config.noclip_speed * camCoords)
			end

			SetEntityCoordsNoOffset(plyPed, coords, true, true, true)
		end

		if showname then
			for _, player in ipairs(GetActivePlayers()) do
				local otherPed = GetPlayerPed(player)

				if otherPed ~= plyPed then
					local closeEnough = #(GetEntityCoords(plyPed) - GetEntityCoords(otherPed)) < 100.0

					if closeEnough and gamerTags[player] == nil then
						gamerTags[player] = CreateFakeMpGamerTag(otherPed, ('%s [%s]'):format(GetPlayerName(player), GetPlayerServerId(player)), false, false, '', 0)
					elseif not closeEnough and gamerTags[player] ~= nil then
						RemoveMpGamerTag(gamerTags[player])
						gamerTags[player] = nil
					end
				end
			end
		end

		Citizen.Wait(0)
	end
end)
