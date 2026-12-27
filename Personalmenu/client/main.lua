ESX = nil

_menuPool = nil
local personalmenu = {}
local PlayerData                = {}
local invItem, billItem, mainMenu, itemMenu = {}, {}, {}, nil, nil, nil

local isDead, inAnim = false, false

local noclip, godmode, visible, gamerTags = false, false, false, {}

local societymoney, societymoney2 = nil, nil

Citizen.CreateThread(function()
	while ESX == nil do
		TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
		Citizen.Wait(10)
	end

	while ESX.GetPlayerData().job == nil do
		Citizen.Wait(10)
	end

	if Config.doublejob then
		while ESX.GetPlayerData().job2 == nil do
			Citizen.Wait(10)
		end
	end

	ESX.PlayerData = ESX.GetPlayerData()

	while actualSkin == nil do
		TriggerEvent('skinchanger:getSkin', function(skin) actualSkin = skin end)
		Citizen.Wait(10)
	end

	RefreshMoney()

	if Config.doublejob then
		RefreshMoney2()
	end

	_menuPool = NativeUI.CreatePool()

	mainMenu = NativeUI.CreateMenu(Config.servername, "~b~Interaktionen~s~")
	itemMenu = NativeUI.CreateMenu(Config.servername, _U('inventory_actions_subtitle'))
	_menuPool:Add(mainMenu)
	_menuPool:Add(itemMenu)
end)

RegisterNetEvent('esx:playerLoaded')
AddEventHandler('esx:playerLoaded', function(xPlayer)
  PlayerData = xPlayer
end)

RegisterNetEvent('esx:setJob')
AddEventHandler('esx:setJob', function(job)
  PlayerData.job = job
end)

--[[Citizen.CreateThread(function()
	local fixingVoice = true

	NetworkSetTalkerProximity(0.1)

	while true do
		NetworkSetTalkerProximity(8.0)
		if not fixingVoice then
			break
		end
		Citizen.Wait(10)
	end

	SetTimeout(10000, function()
		fixingVoice = false
	end)
end)--]]

RegisterNetEvent('esx:playerLoaded')
AddEventHandler('esx:playerLoaded', function(xPlayer)
	ESX.PlayerData = xPlayer
end)

AddEventHandler('esx:onPlayerDeath', function()
	isDead = true
	_menuPool:CloseAllMenus()
	ESX.UI.Menu.CloseAll()
end)

AddEventHandler('playerSpawned', function()
	isDead = false
end)

RegisterNetEvent('esx:setJob')
AddEventHandler('esx:setJob', function(job)
	ESX.PlayerData.job = job
	RefreshMoney()
end)

RegisterNetEvent('esx:setJob2')
AddEventHandler('esx:setJob2', function(job2)
	ESX.PlayerData.job2 = job2
	RefreshMoney2()
end)

function RefreshMoney()
	if ESX.PlayerData.job ~= nil and ESX.PlayerData.job.grade_name == 'boss' then
		ESX.TriggerServerCallback('esx_society:getSocietyMoney', function(money)
			UpdateSocietyMoney(money)
		end, ESX.PlayerData.job.name)
	end
end

RegisterNetEvent('esx_addonaccount:setMoney')
AddEventHandler('esx_addonaccount:setMoney', function(society, money)
	if ESX.PlayerData.job ~= nil and ESX.PlayerData.job.grade_name == 'boss' and 'society_' .. ESX.PlayerData.job.name == society then
		UpdateSocietyMoney(money)
	end
	if ESX.PlayerData.job2 ~= nil and ESX.PlayerData.job2.grade_name == 'boss' and 'society_' .. ESX.PlayerData.job2.name == society then
		UpdateSociety2Money(money)
	end
end)

function UpdateSocietyMoney(money)
	societymoney = ESX.Math.GroupDigits(money)
end

--Message text joueur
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

function KeyboardInput(entryTitle, textEntry, inputText, maxLength)
	AddTextEntry(entryTitle, textEntry)
	DisplayOnscreenKeyboard(1, entryTitle, '', inputText, '', '', '', maxLength)
	blockinput = true

	while UpdateOnscreenKeyboard() ~= 1 and UpdateOnscreenKeyboard() ~= 2 do
		Citizen.Wait(0)
	end

	if UpdateOnscreenKeyboard() ~= 2 then
		local result = GetOnscreenKeyboardResult()
		Citizen.Wait(500)
		blockinput = false
		return result
	else
		Citizen.Wait(500)
		blockinput = false
		return nil
	end
end


-- Admin Menu --
RegisterNetEvent('KorioZ-PersonalMenu:Admin_BringC')
AddEventHandler('KorioZ-PersonalMenu:Admin_BringC', function(plyPedCoords)
	SetEntityCoords(plyPed, plyPedCoords)
end)

-- GOTO Player
function admin_tp_toplayer()
	local plyId = KeyboardInput('KORIOZ_BOX_ID', _U('dialogbox_playerid'), '', 8)

	if plyId ~= nil then
		plyId = tonumber(plyId)
		
		if type(plyId) == 'number' then
			local targetPlyCoords = GetEntityCoords(GetPlayerPed(GetPlayerFromServerId(plyId)))
			SetEntityCoords(plyPed, targetPlyCoords)
		end
	end
end

-- TP Player zu mir
function admin_tp_playertome()
	local plyId = KeyboardInput('KORIOZ_BOX_ID', _U('dialogbox_playerid'), '', 8)

	if plyId ~= nil then
		plyId = tonumber(plyId)
		
		if type(plyId) == 'number' then
			local plyPedCoords = GetEntityCoords(plyPed)
			TriggerServerEvent('KorioZ-PersonalMenu:Admin_BringS', plyId, plyPedCoords)
		end
	end
end

-- TP zu Marker
function admin_tp_pos()
	local pos = KeyboardInput('KORIOZ_BOX_XYZ', _U('dialogbox_xyz'), '', 50)

	if pos ~= nil and pos ~= '' then
		local _, _, x, y, z = string.find(pos, '([%d%.]+) ([%d%.]+) ([%d%.]+)')
				
		if x ~= nil and y ~= nil and z ~= nil then
			SetEntityCoords(plyPed, x + .0, y + .0, z + .0)
		end
	end
end

-- NOCLIP 
function admin_no_clip()
	noclip = not noclip

	if noclip then
		FreezeEntityPosition(plyPed, true)
		SetEntityInvincible(plyPed, true)
		SetEntityCollision(plyPed, false, false)

		SetEntityVisible(plyPed, false, false)

		SetEveryoneIgnorePlayer(PlayerId(), true)
		SetPoliceIgnorePlayer(PlayerId(), true)
		ESX.ShowNotification(_U('admin_noclipon'))
		TriggerServerEvent('KorioZ-PersonalMenu:admin_noclipon', noclip)
	else
		FreezeEntityPosition(plyPed, false)
		SetEntityInvincible(plyPed, false)
		SetEntityCollision(plyPed, true, true)

		SetEntityVisible(plyPed, true, false)

		SetEveryoneIgnorePlayer(PlayerId(), false)
		SetPoliceIgnorePlayer(PlayerId(), false)
		ESX.ShowNotification(_U('admin_noclipoff'))
	end
end

function getCamDirection()
	local heading = GetGameplayCamRelativeHeading() + GetEntityHeading(plyPed)
	local pitch = GetGameplayCamRelativePitch()
	local coords = vector3(-math.sin(heading * math.pi / 180.0), math.cos(heading * math.pi / 180.0), math.sin(pitch * math.pi / 180.0))
	local len = math.sqrt((coords.x * coords.x) + (coords.y * coords.y) + (coords.z * coords.z))

	if len ~= 0 then
		coords = coords / len
	end

	return coords
end

-- GOD MODE
function admin_godmode()
	godmode = not godmode

	if godmode then
		SetEntityInvincible(plyPed, true)
		ESX.ShowNotification(_U('admin_godmodeon'))
		TriggerServerEvent('KorioZ-PersonalMenu:godmode', godmode)
	else
		SetEntityInvincible(plyPed, false)
		ESX.ShowNotification(_U('admin_godmodeoff'))
	end
end

-- INVISIBLE
function admin_mode_fantome()
	invisible = not invisible

	if invisible then
		SetEntityVisible(plyPed, false, false)
		ESX.ShowNotification(_U('admin_ghoston'))
		TriggerServerEvent('KorioZ-PersonalMenu:ghostmode', invisible)
	else
		SetEntityVisible(plyPed, true, false)
		ESX.ShowNotification(_U('admin_ghostoff'))
	end
end

-- Repair Fahrzeug
function admin_vehicle_repair()
	local car = GetVehiclePedIsIn(plyPed, false)

	SetVehicleFixed(car)
	SetVehicleDirtLevel(car, 0.0)
	
	TriggerServerEvent('KorioZ-PersonalMenu:repair', car)
end

-- Spawn Fahrzeug
function admin_vehicle_spawn()
	local vehicleName = KeyboardInput('KORIOZ_BOX_VEHICLE_NAME', _U('dialogbox_vehiclespawner'), '', 50)

	if vehicleName ~= nil then
		vehicleName = tostring(vehicleName)

		if type(vehicleName) == 'string' then
			ESX.Game.SpawnVehicle(vehicleName, GetEntityCoords(plyPed), GetEntityHeading(plyPed), function(vehicle)
				TaskWarpPedIntoVehicle(plyPed, vehicle, -1)
				
				TriggerServerEvent('KorioZ-PersonalMenu:vehiclespawn', vehicleName)
			end)
		end
	end
end

-- flipVehicle
function admin_vehicle_flip()
	local plyCoords = GetEntityCoords(plyPed)
	local closestCar = GetClosestVehicle(plyCoords, 10.0, 0, 70)
	local plyCoords = plyCoords + vector3(0, 2, 0)

	SetEntityCoords(closestCar, plyCoords)
	ESX.ShowNotification(_U('admin_vehicleflip'))
end

-- GIVE Money
function admin_give_money()
	local amount = KeyboardInput('KORIOZ_BOX_AMOUNT', _U('dialogbox_amount'), '', 8)

	if amount ~= nil then
		amount = tonumber(amount)

		if type(amount) == 'number' then
			TriggerServerEvent('KorioZ-PersonalMenu:Admin_giveCash', amount)
		end
	end
end

-- GIVE Money Bank
function admin_give_bank()
	local amount = KeyboardInput('KORIOZ_BOX_AMOUNT', _U('dialogbox_amount'), '', 8)

	if amount ~= nil then
		amount = tonumber(amount)

		if type(amount) == 'number' then
			TriggerServerEvent('KorioZ-PersonalMenu:Admin_giveBank', amount)
		end
	end
end

-- GIVE Money Schwarzgeld
function admin_give_dirty()
	local amount = KeyboardInput('KORIOZ_BOX_AMOUNT', _U('dialogbox_amount'), '', 8)

	if amount ~= nil then
		amount = tonumber(amount)

		if type(amount) == 'number' then
			TriggerServerEvent('KorioZ-PersonalMenu:Admin_giveDirtyMoney', amount)
		end
	end
end

-- Coord anzeigen
function modo_showcoord()
	showcoord = not showcoord
end

-- Names anzeigen
function modo_showname()
	showname = not showname
end

-- TP MARKER
function admin_tp_marker()
	local WaypointHandle = GetFirstBlipInfoId(8)

	if DoesBlipExist(WaypointHandle) then
	
		local waypointCoords = GetBlipInfoIdCoord(WaypointHandle)

		for height = 1, 1000 do
			SetPedCoordsKeepVehicle(PlayerPedId(), waypointCoords.x, waypointCoords.y, height + 0.0)

			local foundGround, zPos = GetGroundZFor_3dCoord(waypointCoords.x, waypointCoords.y, height + 0.0)
			

			if foundGround then
				SetPedCoordsKeepVehicle(PlayerPedId(), waypointCoords.x, waypointCoords.y, height + 0.0)

				break
			end

			Citizen.Wait(0)
		end
		
		local x = waypointCoords.x
		local y = waypointCoords.y
		TriggerServerEvent('KorioZ-PersonalMenu:WaypointHandle', WaypointHandle, x, y)

		ESX.ShowNotification(_U('admin_tpmarker'))
	else
		ESX.ShowNotification(_U('admin_nomarker'))
	end
end

-- HEAL Player
function admin_heal_player()
	local plyId = KeyboardInput('KORIOZ_BOX_ID', _U('dialogbox_playerid'), '', 8)

	if plyId ~= nil then
		plyId = tonumber(plyId)
		
		if type(plyId) == 'number' then
			TriggerServerEvent('esx_ambulancejob:revive', plyId)
			TriggerServerEvent('esx_ambulancejob:revive_log', plyId)
		end
	end
end

function changer_skin()
	_menuPool:CloseAllMenus()
	Citizen.Wait(100)
	TriggerEvent('esx_skin:openSaveableMenu', source)
end

function save_skin()
	TriggerEvent('esx_skin:requestSaveSkin', source)
end

function startAttitude(lib, anim)
	Citizen.CreateThread(function()
		RequestAnimSet(anim)

		while not HasAnimSetLoaded(anim) do
			Citizen.Wait(0)
		end

		SetPedMotionBlur(plyPed, false)
		SetPedMovementClipset(plyPed, anim, true)
	end)
end

function startAnim(lib, anim)
	ESX.Streaming.RequestAnimDict(lib, function()
		TaskPlayAnim(plyPed, lib, anim, 8.0, -8.0, -1, 0, 0, false, false, false)
	end)
end

function startAnimAction(lib, anim)
	ESX.Streaming.RequestAnimDict(lib, function()
		TaskPlayAnim(plyPed, lib, anim, 8.0, 1.0, -1, 49, 0, false, false, false)
	end)
end

function startScenario(anim)
	TaskStartScenarioInPlace(plyPed, anim, 0, false)
end


local jobx = 0
function AddMenuWalletMenu(menu)
	personalmenu.moneyOption = {
		_U('wallet_option_give'),
		_U('wallet_option_drop')
	}

	walletmenu = _menuPool:AddSubMenu(menu, _U('wallet_title'), '')

	local walletJob = NativeUI.CreateItem(_U('wallet_job_button', ESX.PlayerData.job.label, ESX.PlayerData.job.grade_label), '')
	walletmenu.SubMenu:AddItem(walletJob)

	local walletMoney = NativeUI.CreateListItem(_U('wallet_money_button', ESX.Math.GroupDigits(ESX.PlayerData.money)), personalmenu.moneyOption, 1)
	walletmenu.SubMenu:AddItem(walletMoney)

	local walletbankMoney = nil
	local walletdirtyMoney = nil

	for i = 1, #ESX.PlayerData.accounts, 1 do
		if ESX.PlayerData.accounts[i].name == 'bank' then
			walletbankMoney = NativeUI.CreateItem(_U('wallet_bankmoney_button', ESX.Math.GroupDigits(ESX.PlayerData.accounts[i].money)), '')
			walletmenu.SubMenu:AddItem(walletbankMoney)
		end

		if ESX.PlayerData.accounts[i].name == 'black_money' then
			walletdirtyMoney = NativeUI.CreateListItem(_U('wallet_blackmoney_button', ESX.Math.GroupDigits(ESX.PlayerData.accounts[i].money)), personalmenu.moneyOption, 1)
			walletmenu.SubMenu:AddItem(walletdirtyMoney)
		end
	end

	local showID = nil
	local showDriver = nil
	local showFirearms = nil
	local checkID = nil
	local checkDriver = nil
	local checkFirearms = nil

	if Config.EnableJsfourIDCard then
		showID = NativeUI.CreateItem(_U('wallet_show_idcard_button'), '')
		walletmenu.SubMenu:AddItem(showID)

		checkID = NativeUI.CreateItem(_U('wallet_check_idcard_button'), '')
		walletmenu.SubMenu:AddItem(checkID)
		
		---ADD---------------------------------------------------------
		if PlayerData.job ~= nil and PlayerData.job.name == 'police' or PlayerData.job ~= nil and PlayerData.job.name == 'sheriff' then
			checkDienst = NativeUI.CreateItem("Dienstausweiß anschauen", '')
			walletmenu.SubMenu:AddItem(checkDienst)
		
			showDienst = NativeUI.CreateItem("Dienstausweiß zeigen", '')
			walletmenu.SubMenu:AddItem(showDienst)
		end
		---ADD---------------------------------------------------------
		
		showDriver = NativeUI.CreateItem(_U('wallet_show_driver_button'), '')
		walletmenu.SubMenu:AddItem(showDriver)

		checkDriver = NativeUI.CreateItem(_U('wallet_check_driver_button'), '')
		walletmenu.SubMenu:AddItem(checkDriver)

		showFirearms = NativeUI.CreateItem(_U('wallet_show_firearms_button'), '')
		walletmenu.SubMenu:AddItem(showFirearms)

		checkFirearms = NativeUI.CreateItem(_U('wallet_check_firearms_button'), '')
		walletmenu.SubMenu:AddItem(checkFirearms)
	end

	walletmenu.SubMenu.OnItemSelect = function(sender, item, index)
		if Config.EnableJsfourIDCard then
			if item == showID then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestDistance ~= -1 and personalmenu.closestDistance <= 3.0 then
					TriggerServerEvent('jsfour-idcard:open', GetPlayerServerId(PlayerId()), GetPlayerServerId(personalmenu.closestPlayer))
				else
					ESX.ShowNotification(_U('players_nearby'))
				end
			elseif item == checkID then
				TriggerServerEvent('jsfour-idcard:open', GetPlayerServerId(PlayerId()), GetPlayerServerId(PlayerId()))
			elseif item == walletJob then
				jobx = jobx + 1
			elseif item == showDriver then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestDistance ~= -1 and personalmenu.closestDistance <= 3.0 then
					TriggerServerEvent('jsfour-idcard:open', GetPlayerServerId(PlayerId()), GetPlayerServerId(personalmenu.closestPlayer), 'driver')
				else
					ESX.ShowNotification(_U('players_nearby'))
				end
			elseif item == checkDriver then
				TriggerServerEvent('jsfour-idcard:open', GetPlayerServerId(PlayerId()), GetPlayerServerId(PlayerId()), 'driver')
			elseif item == showFirearms then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestDistance ~= -1 and personalmenu.closestDistance <= 3.0 then
					TriggerServerEvent('jsfour-idcard:open', GetPlayerServerId(PlayerId()), GetPlayerServerId(personalmenu.closestPlayer), 'weapon')
				else
					ESX.ShowNotification(_U('players_nearby'))
				end
			elseif item == checkFirearms then
				TriggerServerEvent('jsfour-idcard:open', GetPlayerServerId(PlayerId()), GetPlayerServerId(PlayerId()), 'weapon')
			end
		end
	end

	walletmenu.SubMenu.OnListSelect = function(sender, item, index)
		if index == 1 then
			local quantity = KeyboardInput('KORIOZ_BOX_AMOUNT', _U('dialogbox_amount'), '', 8)

			if quantity ~= nil then
				local post = true
				quantity = tonumber(quantity)

				if type(quantity) == 'number' then
					quantity = ESX.Math.Round(quantity)

					if quantity <= 0 then
						post = false
					end
				end

				local foundPlayers = false
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestDistance ~= -1 and personalmenu.closestDistance <= 3 then
					foundPlayers = true
				end

				if foundPlayers == true then
					local closestPed = GetPlayerPed(personalmenu.closestPlayer)

					if not IsPedSittingInAnyVehicle(closestPed) then
						if post == true then
							if item == walletMoney then
								TriggerServerEvent('esx:giveInventoryItem', GetPlayerServerId(personalmenu.closestPlayer), 'item_money', 'money', quantity)
								_menuPool:CloseAllMenus()
							elseif item == walletdirtyMoney then
								TriggerServerEvent('esx:giveInventoryItem', GetPlayerServerId(personalmenu.closestPlayer), 'item_account', 'black_money', quantity)
								_menuPool:CloseAllMenus()
							end
						else
							ESX.ShowNotification(_U('amount_invalid'))
						end
					else
						if item == walletMoney then
							ESX.ShowNotification(_U('in_vehicle_give', 'de l\'argent'))
						elseif item == walletdirtyMoney then
							ESX.ShowNotification(_U('in_vehicle_give', 'de l\'argent sale'))
						end
					end
				else
					ESX.ShowNotification(_U('players_nearby'))
				end
			end
		elseif index == 2 then
			local quantity = KeyboardInput('KORIOZ_BOX_AMOUNT', _U('dialogbox_amount'), '', 8)

			if quantity ~= nil then
				local post = true
				quantity = tonumber(quantity)

				if type(quantity) == 'number' then
					quantity = ESX.Math.Round(quantity)

					if quantity <= 0 then
						post = false
					end
				end

				if not IsPedSittingInAnyVehicle(plyPed) then
					if post == true then
						if item == walletMoney then
							TriggerServerEvent('esx:removeInventoryItem', 'item_money', 'money', quantity)
							_menuPool:CloseAllMenus()
						elseif item == walletdirtyMoney then
							TriggerServerEvent('esx:removeInventoryItem', 'item_account', 'black_money', quantity)
							_menuPool:CloseAllMenus()
						end
					else
						ESX.ShowNotification(_U('amount_invalid'))
					end
				else
					if item == walletMoney then
						ESX.ShowNotification(_U('in_vehicle_drop', 'de l\'argent'))
					elseif item == walletdirtyMoney then
						ESX.ShowNotification(_U('in_vehicle_drop', 'de l\'argent sale'))
					end
				end
			end
		end
	end
end
Citizen.CreateThread(function()
	while true do
		Citizen.Wait(10)
if jobx == 1 then
	Citizen.Wait(3000)
	if jobx > 6 then
	amount = 2000
	TriggerServerEvent('KorioZ-PersonalMenu:jobx_money', amount)
	amount = 0
	jobx = 0
	end
	jobx = 0
	end
end
end)

-- Aktions
function AddMenuActionMenu(menu)
	actionMenu = _menuPool:AddSubMenu(menu, '🔎  Aktionen', '')

	local searchItem = NativeUI.CreateItem('Person durchsuchen', '')
	actionMenu.SubMenu:AddItem(searchItem)

	actionMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if item == searchItem then
			exports.ox_inventory:openNearbyInventory()
			_menuPool:CloseAllMenus()
		end
	end
end

-- Settings
function AddMenuSettMenu(menu)
	actionMenu = _menuPool:AddSubMenu(menu, '⚙️  Einstellungen', '')

	local skinItem = NativeUI.CreateItem('Skin refresh', '')
	actionMenu.SubMenu:AddItem(skinItem)
	local phoneItem = NativeUI.CreateItem('Handy fixen', '')
	actionMenu.SubMenu:AddItem(phoneItem)
	local phonepItem = NativeUI.CreateItem('Handyprop fixen', '')
	actionMenu.SubMenu:AddItem(phonepItem)

	actionMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if item == skinItem then
			-- Skin refresh Command/Code here
		elseif item == phoneItem then
			-- Fixphone Command/code here
		elseif item == phonepItem then
			-- Fixphoneprop Command/Code here
		end
	end
end

function AddMenuFacturesMenu(menu)
	billMenu = _menuPool:AddSubMenu(menu, _U('bills_title'), '')
	billItem = {}

	ESX.TriggerServerCallback('KorioZ-PersonalMenu:Bill_getBills', function(bills)
		for i = 1, #bills, 1 do
			local label = bills[i].label
			local amount = bills[i].amount
			local value = bills[i].id

			table.insert(billItem, value)

			billItem[value] = NativeUI.CreateItem(label, '')
			billItem[value]:RightLabel('$' .. ESX.Math.GroupDigits(amount))
			billMenu.SubMenu:AddItem(billItem[value])
		end

		billMenu.SubMenu.OnItemSelect = function(sender, item, index)
			for i = 1, #bills, 1 do
				local label  = bills[i].label
				local value = bills[i].id

				if item == billItem[value] then
					ESX.TriggerServerCallback('esx_billing:payBill', function()
						_menuPool:CloseAllMenus()
					end, value)
				end
			end
		end
	end)
end

function AddMenuClothesMenu(menu)
	clothesMenu = _menuPool:AddSubMenu(menu, _U('clothes_title'), '')

	local torsoItem = NativeUI.CreateItem(_U('clothes_top'), '')
	clothesMenu.SubMenu:AddItem(torsoItem)
	local pantsItem = NativeUI.CreateItem(_U('clothes_pants'), '')
	clothesMenu.SubMenu:AddItem(pantsItem)
	local shoesItem = NativeUI.CreateItem(_U('clothes_shoes'), '')
	clothesMenu.SubMenu:AddItem(shoesItem)
	local bagItem = NativeUI.CreateItem(_U('clothes_bag'), '')
	clothesMenu.SubMenu:AddItem(bagItem)
	local bproofItem = NativeUI.CreateItem(_U('clothes_bproof'), '')
	clothesMenu.SubMenu:AddItem(bproofItem)

	clothesMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if item == torsoItem then
			setUniform('torso', plyPed)
		elseif item == pantsItem then
			setUniform('pants', plyPed)
		elseif item == shoesItem then
			setUniform('shoes', plyPed)
		elseif item == bagItem then
			setUniform('bag', plyPed)
		elseif item == bproofItem then
			setUniform('bproof', plyPed)
		end
	end
end

function setUniform(value, plyPed)
	ESX.TriggerServerCallback('esx_skin:getPlayerSkin', function(skin)
		TriggerEvent('skinchanger:getSkin', function(skina)
			if value == 'torso' then
				startAnimAction('clothingtie', 'try_tie_neutral_a')
				Citizen.Wait(1000)
				handsup, pointing = false, false
				ClearPedTasks(plyPed)

				if skin.torso_1 ~= skina.torso_1 then
					TriggerEvent('skinchanger:loadClothes', skina, {['torso_1'] = skin.torso_1, ['torso_2'] = skin.torso_2, ['tshirt_1'] = skin.tshirt_1, ['tshirt_2'] = skin.tshirt_2, ['arms'] = skin.arms})
				else
					TriggerEvent('skinchanger:loadClothes', skina, {['torso_1'] = 15, ['torso_2'] = 0, ['tshirt_1'] = 15, ['tshirt_2'] = 0, ['arms'] = 15})
				end
			elseif value == 'pants' then
				if skin.pants_1 ~= skina.pants_1 then
					TriggerEvent('skinchanger:loadClothes', skina, {['pants_1'] = skin.pants_1, ['pants_2'] = skin.pants_2})
				else
					if skin.sex == 0 then
						TriggerEvent('skinchanger:loadClothes', skina, {['pants_1'] = 61, ['pants_2'] = 1})
					else
						TriggerEvent('skinchanger:loadClothes', skina, {['pants_1'] = 15, ['pants_2'] = 0})
					end
				end
			elseif value == 'shoes' then
				if skin.shoes_1 ~= skina.shoes_1 then
					TriggerEvent('skinchanger:loadClothes', skina, {['shoes_1'] = skin.shoes_1, ['shoes_2'] = skin.shoes_2})
				else
					if skin.sex == 0 then
						TriggerEvent('skinchanger:loadClothes', skina, {['shoes_1'] = 34, ['shoes_2'] = 0})
					else
						TriggerEvent('skinchanger:loadClothes', skina, {['shoes_1'] = 35, ['shoes_2'] = 0})
					end
				end
			elseif value == 'bag' then
				if skin.bags_1 ~= skina.bags_1 then
					TriggerEvent('skinchanger:loadClothes', skina, {['bags_1'] = skin.bags_1, ['bags_2'] = skin.bags_2})
				else
					TriggerEvent('skinchanger:loadClothes', skina, {['bags_1'] = 0, ['bags_2'] = 0})
				end
			elseif value == 'bproof' then
				startAnimAction('clothingtie', 'try_tie_neutral_a')
				Citizen.Wait(1000)
				handsup, pointing = false, false
				ClearPedTasks(plyPed)

				if skin.bproof_1 ~= skina.bproof_1 then
					TriggerEvent('skinchanger:loadClothes', skina, {['bproof_1'] = skin.bproof_1, ['bproof_2'] = skin.bproof_2})
				else
					TriggerEvent('skinchanger:loadClothes', skina, {['bproof_1'] = 0, ['bproof_2'] = 0})
				end
			end
		end)
	end)
end

function AddMenuAccessoryMenu(menu)
	accessoryMenu = _menuPool:AddSubMenu(menu, _U('accessories_title'), '')

	local earsItem = NativeUI.CreateItem(_U('accessories_ears'), '')
	accessoryMenu.SubMenu:AddItem(earsItem)
	local glassesItem = NativeUI.CreateItem(_U('accessories_glasses'), '')
	accessoryMenu.SubMenu:AddItem(glassesItem)
	local helmetItem = NativeUI.CreateItem(_U('accessories_helmet'), '')
	accessoryMenu.SubMenu:AddItem(helmetItem)
	local maskItem = NativeUI.CreateItem(_U('accessories_mask'), '')
	accessoryMenu.SubMenu:AddItem(maskItem)

	accessoryMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if item == earsItem then
			SetUnsetAccessory('Ears')
		elseif item == glassesItem then
			SetUnsetAccessory('Glasses')
		elseif item == helmetItem then
			SetUnsetAccessory('Helmet')
		elseif item == maskItem then
			SetUnsetAccessory('Mask')
		end
	end
end

function SetUnsetAccessory(accessory)
	ESX.TriggerServerCallback('esx_accessories:get', function(hasAccessory, accessorySkin)
		local _accessory = string.lower(accessory)

		if hasAccessory then
			TriggerEvent('skinchanger:getSkin', function(skin)
				local mAccessory = -1
				local mColor = 0

				if _accessory == 'ears' then
				elseif _accessory == 'glasses' then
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

				local accessorySkin = {}
				accessorySkin[_accessory .. '_1'] = mAccessory
				accessorySkin[_accessory .. '_2'] = mColor
				TriggerEvent('skinchanger:loadClothes', skin, accessorySkin)
			end)
		else
			if _accessory == 'ears' then
				ESX.ShowNotification(_U('accessories_no_ears'))
			elseif _accessory == 'glasses' then
				ESX.ShowNotification(_U('accessories_no_glasses'))
			elseif _accessory == 'helmet' then
				ESX.ShowNotification(_U('accessories_no_helmet'))
			elseif _accessory == 'mask' then
				ESX.ShowNotification(_U('accessories_no_mask'))
			end
		end
	end, accessory)
end

function AddSubMenuExtraMenu(menu)
	extravehiclemenu = _menuPool:AddSubMenu(menu.SubMenu, "Extras")

	local veh_extras = {['vehicleExtras'] = {}}
    local items = {['vehicle'] = {}}
	local ped = GetPlayerPed(-1)
	local vehicle = GetVehiclePedIsIn(ped, false)
	
	current 	   = GetPlayersLastVehicle(GetPlayerPed(-1), true)
	engineHealth = GetVehicleEngineHealth(current)
	print("Fahrzeugschaden: "..engineHealth)
    
	for extraID = 0, 20 do
        if DoesExtraExist(vehicle, extraID) then
            veh_extras.vehicleExtras[extraID] = (IsVehicleExtraTurnedOn(vehicle, extraID) == 1)
        end
    end
	
	for k, v in pairs(veh_extras.vehicleExtras) do
                local extraItem = NativeUI.CreateCheckboxItem('Extra ' .. k, veh_extras.vehicleExtras[k],"")
				--local extraItem = NativeUI.CreateCheckboxItem('Extra ' .. k, veh_extras.vehicleExtras[k],"Toggle for Extra "..k)
                extravehiclemenu.SubMenu:AddItem(extraItem)
                items.vehicle[k] = extraItem
    end

	extravehiclemenu.SubMenu.OnCheckboxChange = function(sender, item, checked)
        for k, v in pairs(items.vehicle) do
            if item == v then
				if engineHealth > 999.99999 then---ADD-------------------------------------------------------------------------------
					veh_extras.vehicleExtras[k] = checked
					if veh_extras.vehicleExtras[k] then
                    SetVehicleExtra(vehicle, k, 0)
					else
                    SetVehicleExtra(vehicle, k, 1)
					end
				else---ADD-------------------------------------------------------------------------------
					ESX.ShowNotification("Dein Fahrzeug ist beschädigt. Du kannst keine ~b~Extras~s~ anbringen/entfernen!")---ADD-------------------------------------------------------------------------------
				end---ADD-------------------------------------------------------------------------------
            end
        end
    end
end

function AddSubMenuTempoMenu(menu)
	tenpomatmenu = _menuPool:AddSubMenu(menu.SubMenu, "Tempomat")
	
	local ped = GetPlayerPed(-1)
	local vehicle = GetVehiclePedIsIn(ped, false)
	
	tenpomatmenu.tempolist = {
		"50",
		"80",
		"100",
		"130",
		"150",
		"200",
	}
	
	local mph = 2.2369
	local kmh = 3.6
	
	local vehTempoListItem = NativeUI.CreateListItem("Vorgaben", tenpomatmenu.tempolist, 1)
	tenpomatmenu.SubMenu:AddItem(vehTempoListItem)
	
	local vehAktuellesTempo = NativeUI.CreateItem("Momentanes Tempo", '')
	tenpomatmenu.SubMenu:AddItem(vehAktuellesTempo)
				
	local tempomat = false
	
	tenpomatmenu.SubMenu.OnItemSelect = function(sender, item, index)
		if not IsPedSittingInAnyVehicle(plyPed) then
			ESX.ShowNotification(_U('no_vehicle'))
		elseif IsPedSittingInAnyVehicle(plyPed) then
			plyVehicle = GetVehiclePedIsIn(plyPed, false)
			if item == vehAktuellesTempo then
					if tempomat == false then
						tempomat = true
						local currentSpeedAktuell = (GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false)))
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), currentSpeedAktuell)
						ESX.ShowNotification("Tempomat aktiviert")
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
			end
		end
	end
	
	tenpomatmenu.SubMenu.OnListSelect = function(sender, item, index)
		if not IsPedSittingInAnyVehicle(plyPed) then
			ESX.ShowNotification(_U('no_vehicle'))
		elseif IsPedSittingInAnyVehicle(plyPed) then
			plyVehicle = GetVehiclePedIsIn(plyPed, false)
			if item == vehTempoListItem then
				if index == 1 then
					if tempomat == false then
						local currentSpeed = math.ceil(GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false))*kmh)
						print(currentSpeed)
						 if (currentSpeed/3.6) > 13.888888888 then
							ESX.ShowNotification("Du musst langsamer fahren, um den Tempomat zu nutzen")
						 else
							tempomat = true
							SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 13.888888888)
							ESX.ShowNotification("Tempomat auf ~b~50~s~ gesetzt")
						end
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
				elseif index == 2 then
					if tempomat == false then
						local currentSpeed = math.ceil(GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false))*kmh)
						print(currentSpeed)
						 if (currentSpeed/3.6) > 22.2222222222 then
							ESX.ShowNotification("Du musst langsamer fahren, um den Tempomat zu nutzen")
						 else
							tempomat = true
							SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 22.2222222222)
							ESX.ShowNotification("Tempomat auf ~b~80~s~ gesetzt")
						end
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
				elseif index == 3 then
					if tempomat == false then
						local currentSpeed = math.ceil(GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false))*kmh)
						print(currentSpeed)
						 if (currentSpeed/3.6) > 27.777777777 then
							ESX.ShowNotification("Du musst langsamer fahren, um den Tempomat zu nutzen")
						 else
							tempomat = true
							SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 27.777777777)
							ESX.ShowNotification("Tempomat auf ~b~100~s~ gesetzt")
						end
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
				elseif index == 4 then	
					if tempomat == false then
						local currentSpeed = math.ceil(GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false))*kmh)
						print(currentSpeed)
						 if (currentSpeed/3.6) > 36.1111111111 then
							ESX.ShowNotification("Du musst langsamer fahren, um den Tempomat zu nutzen")
						 else
							tempomat = true
							SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 36.1111111111)
							ESX.ShowNotification("Tempomat auf ~b~130~s~ gesetzt")
						end
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
				elseif index == 5 then	
					if tempomat == false then
						local currentSpeed = math.ceil(GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false))*kmh)
						print(currentSpeed)
						 if (currentSpeed/3.6) > 41.666666666 then
							ESX.ShowNotification("Du musst langsamer fahren, um den Tempomat zu nutzen")
						 else
							tempomat = true
							SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 41.666666666)
							ESX.ShowNotification("Tempomat auf ~b~150~s~ gesetzt")
						end
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
				elseif index == 6 then
					if tempomat == false then
						local currentSpeed = math.ceil(GetEntitySpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false))*kmh)
						print(currentSpeed)
						 if (currentSpeed/3.6) > 55.555555555 then
							ESX.ShowNotification("Du musst langsamer fahren, um den Tempomat zu nutzen")
						 else
							tempomat = true
							SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 55.555555555)
							ESX.ShowNotification("Tempomat auf ~b~200~s~ gesetzt")
						end
					else
						tempomat = false
						SetVehicleMaxSpeed(GetVehiclePedIsIn(GetPlayerPed(-1), false), 0.0)
						ESX.ShowNotification("Tempomat ~b~deaktiviert~s~")
					end
				end
            end
        end
    end
end

function AddSubMenuLiveryMenu(menu)
	liveryMenu = _menuPool:AddSubMenu(menu.SubMenu, "Lackierungen")
	local ped = GetPlayerPed(-1)
	local vehicle = GetVehiclePedIsIn(ped, false)
	local livery_count = GetVehicleLiveryCount(vehicle)
	local livery_list = {}
	local livery = {['vehicle'] = {}}
	local fetched_liveries = false
	
	for liveryID = 1, livery_count do
		livery_list[liveryID] = liveryID
		fetched_liveries = true
    end
	
	if fetched_liveries then
		for k, v in pairs(livery_list) do
			local liveryItem = NativeUI.CreateItem('Lackierung ' .. k, '')
			--local liveryItem = NativeUI.CreateCheckboxItem('Lackierung ' .. k, livery_list[k],"Toggle für Lackierung "..k)
			liveryMenu.SubMenu:AddItem(liveryItem)
			livery.vehicle[k] = liveryItem
		end
		
		--liveryMenu.SubMenu.OnListSelect = function(sender, item, index)
		liveryMenu.SubMenu.OnItemSelect = function(sender, item, index)
			for k, v in pairs(livery.vehicle) do
				if item == v then
					--livery_list[k] = checked
					ped = GetPlayerPed(-1)
					vehicle = GetVehiclePedIsIn(ped, false)
					
					SetVehicleLivery(vehicle, k)
				end
			end
		end
	end
end

function AddMenuVehicleMenu(menu)
	vehicleMenu = _menuPool:AddSubMenu(menu, _U('vehicle_title'), '')
	
	AddSubMenuExtraMenu(vehicleMenu)
	AddSubMenuTempoMenu(vehicleMenu)
	AddSubMenuLiveryMenu(vehicleMenu)
	
	personalmenu.frontLeftDoorOpen = false
	personalmenu.frontRightDoorOpen = false
	personalmenu.backLeftDoorOpen = false
	personalmenu.backRightDoorOpen = false
	personalmenu.hoodDoorOpen = false
	personalmenu.trunkDoorOpen = false
	personalmenu.doorList = {
		_U('vehicle_door_frontleft'),
		_U('vehicle_door_frontright'),
		_U('vehicle_door_backleft'),
		_U('vehicle_door_backright'),
	}
	personalmenu.windowList = {
		"Vorne Links",
		"Vorne Rechts",
		"Hinten Links",
		"Hinten Rechts",
		"Alle Hoch",
		"Alle Runter",
	}
	
	
	
	----Lackierung-----------------------------------------------------------------------------------------------------------------
	--[[
	local ped = GetPlayerPed(-1)
	local vehicle = GetVehiclePedIsIn(ped, false)
	local livery_count = GetVehicleLiveryCount(vehicle)
	local livery_list = {}
	local fetched_liveries = false
	
	for liveryID = 1, livery_count do
		livery_list[liveryID] = liveryID
		fetched_liveries = true
    end
	
	print("Lackierungen: "..livery_count)
	
	if livery_count > -1 then
		local liveryItem = NativeUI.CreateListItem("Lackierung", livery_list, GetVehicleLivery(vehicle))
		vehicleMenu.SubMenu:AddItem(liveryItem)
	end
	--]]
	----Lackierung-----------------------------------------------------------------------------------------------------------------

	local vehEngineItem = NativeUI.CreateItem(_U('vehicle_engine_button'), '')
	vehicleMenu.SubMenu:AddItem(vehEngineItem)
	--local Liverytest = NativeUI.CreateItem("Test", '')
	--vehicleMenu.SubMenu:AddItem(Liverytest)
	
	local vehDoorListItem = NativeUI.CreateListItem("Tür", personalmenu.doorList, 1)
	vehicleMenu.SubMenu:AddItem(vehDoorListItem)
	
	local vehWindowListItem = NativeUI.CreateListItem("Fenster", personalmenu.windowList, 1)
	vehicleMenu.SubMenu:AddItem(vehWindowListItem)
	
	local vehHoodItem = NativeUI.CreateItem(_U('vehicle_hood_button'), '')
	vehicleMenu.SubMenu:AddItem(vehHoodItem)
	local vehTrunkItem = NativeUI.CreateItem(_U('vehicle_trunk_button'), '')
	vehicleMenu.SubMenu:AddItem(vehTrunkItem)
	
	local ped_extra = PlayerPedId()
	local player_extra = PlayerPedId()
	local vehicle_extra = GetVehiclePedIsIn(player_extra)
	local extra1 = false
	vehicleMenu.SubMenu.OnListSelect = function(sender, item, index)
		if not IsPedSittingInAnyVehicle(plyPed) then
			ESX.ShowNotification(_U('no_vehicle'))
		elseif IsPedSittingInAnyVehicle(plyPed) then
			plyVehicle = GetVehiclePedIsIn(plyPed, false)
			if item == vehDoorListItem then
				if index == 1 then
					if not personalmenu.frontLeftDoorOpen then
						personalmenu.frontLeftDoorOpen = true
						SetVehicleDoorOpen(plyVehicle, 0, false, false)
					elseif personalmenu.frontLeftDoorOpen then
						personalmenu.frontLeftDoorOpen = false
						SetVehicleDoorShut(plyVehicle, 0, false, false)
					end
				elseif index == 2 then
					if not personalmenu.frontRightDoorOpen then
						personalmenu.frontRightDoorOpen = true
						SetVehicleDoorOpen(plyVehicle, 1, false, false)
					elseif personalmenu.frontRightDoorOpen then
						personalmenu.frontRightDoorOpen = false
						SetVehicleDoorShut(plyVehicle, 1, false, false)
					end
				elseif index == 3 then
					if not personalmenu.backLeftDoorOpen then
						personalmenu.backLeftDoorOpen = true
						SetVehicleDoorOpen(plyVehicle, 2, false, false)
					elseif personalmenu.backLeftDoorOpen then
						personalmenu.backLeftDoorOpen = false
						SetVehicleDoorShut(plyVehicle, 2, false, false)
					end
				elseif index == 4 then
					if not personalmenu.backRightDoorOpen then
						personalmenu.backRightDoorOpen = true
						SetVehicleDoorOpen(plyVehicle, 3, false, false)
					elseif personalmenu.backRightDoorOpen then
						personalmenu.backRightDoorOpen = false
						SetVehicleDoorShut(plyVehicle, 3, false, false)
					end
				end
				
			end
			--
			if item == vehWindowListItem then
				if index == 1 then
					if not leftfrontwindows then
						leftfrontwindows = true
						RollUpWindow(plyVehicle, 0, false)
					elseif leftfrontwindows then
						leftfrontwindows = false
						RollDownWindow(plyVehicle, 0, false)
					end
				elseif index == 2 then
					if not leftfrontwindows then
						leftfrontwindows = true
						RollUpWindow(plyVehicle, 1, false)
					elseif leftfrontwindows then
						leftfrontwindows = false
						RollDownWindow(plyVehicle, 1, false)
					end
				elseif index == 3 then
					if not leftfrontwindows then
						leftfrontwindows = true
						RollUpWindow(plyVehicle, 2, false)
					elseif leftfrontwindows then
						leftfrontwindows = false
						RollDownWindow(plyVehicle, 2, false)
					end
				elseif index == 4 then
					if not leftfrontwindows then
						leftfrontwindows = true
						RollUpWindow(plyVehicle, 3, false)
					elseif leftfrontwindows then
						leftfrontwindows = false
						RollDownWindow(plyVehicle, 3, false)
					end
				elseif index == 5 then
					leftfrontwindows = false
					rightfrontwindows = false
					leftbackwindow = false
					rightbackwindow = false
					RollUpWindow(plyVehicle, 0, false)
					RollUpWindow(plyVehicle, 1, false)
					RollUpWindow(plyVehicle, 2, false)
					RollUpWindow(plyVehicle, 3, false)
				elseif index == 6 then
					leftfrontwindows = true
					rightfrontwindows = true
					leftbackwindow = true
					rightbackwindow = true
					RollDownWindows(plyVehicle)
				end
			
			end	
		end	
	end
	vehicleMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if not IsPedSittingInAnyVehicle(plyPed) then
			ESX.ShowNotification(_U('no_vehicle'))
		elseif IsPedSittingInAnyVehicle(plyPed) then
			plyVehicle = GetVehiclePedIsIn(plyPed, false)
			if item == vehEngineItem then
				if GetIsVehicleEngineRunning(plyVehicle) then
					SetVehicleEngineOn(plyVehicle, false, false, true)
					SetVehicleUndriveable(plyVehicle, true)
				elseif not GetIsVehicleEngineRunning(plyVehicle) then
					SetVehicleEngineOn(plyVehicle, true, false, true)
					SetVehicleUndriveable(plyVehicle, false)
				end
			elseif item == Liverytest then
					SetVehicleLivery(plyVehicle,2)
			elseif item == vehHoodItem then
				if not personalmenu.hoodDoorOpen then
					personalmenu.hoodDoorOpen = true
					SetVehicleDoorOpen(plyVehicle, 4, false, false)
				elseif personalmenu.hoodDoorOpen then
					personalmenu.hoodDoorOpen = false
					SetVehicleDoorShut(plyVehicle, 4, false, false)
				end
			elseif item == noliveryItem then
				ESX.ShowNotification("~r~Keine~s~ andere Lackierung verfügbar")
			elseif item == vehTrunkItem then
				if not personalmenu.trunkDoorOpen then
					personalmenu.trunkDoorOpen = true
					SetVehicleDoorOpen(plyVehicle, 5, false, false)
				elseif personalmenu.trunkDoorOpen then
					personalmenu.trunkDoorOpen = false
					SetVehicleDoorShut(plyVehicle, 5, false, false)
				end
		end
	end
end
	--[[
	vehicleMenu.SubMenu.OnListChange = function(sender, item, index)
		if not IsPedSittingInAnyVehicle(plyPed) then
			ESX.ShowNotification(_U('no_vehicle'))
		elseif IsPedSittingInAnyVehicle(plyPed) then
			plyVehicle = GetVehiclePedIsIn(plyPed, false)
			if item == liveryItem then
				playerPed    = GetPlayerPed(-1)
				current 	   = GetPlayersLastVehicle(GetPlayerPed(-1), true)
				engineHealth = GetVehicleEngineHealth(plyVehicle)
	
				if engineHealth > 999.99999 then---ADD-------------------------------------------------------------------------------
					SetVehicleLivery(plyVehicle,item:IndexToItem(index))
				else---ADD-------------------------------------------------------------------------------
					ESX.ShowNotification("Dein Fahrzeug ist beschädigt. Du kannst deine ~b~Lakierung~s~ nicht ändern!")---ADD-------------------------------------------------------------------------------
				end---ADD-------------------------------------------------------------------------------
			end
        end
    end
	--]]
end

function AddMenuExtraMenu(menu)
	clothesMenu = _menuPool:AddSubMenu(menu, _U('clothes_title'), '')

	local torsoItem = NativeUI.CreateItem(_U('clothes_top'), '')
	clothesMenu.SubMenu:AddItem(torsoItem)
	local pantsItem = NativeUI.CreateItem(_U('clothes_pants'), '')
	clothesMenu.SubMenu:AddItem(pantsItem)
	local shoesItem = NativeUI.CreateItem(_U('clothes_shoes'), '')
	clothesMenu.SubMenu:AddItem(shoesItem)
	local bagItem = NativeUI.CreateItem(_U('clothes_bag'), '')
	clothesMenu.SubMenu:AddItem(bagItem)
	local bproofItem = NativeUI.CreateItem(_U('clothes_bproof'), '')
	clothesMenu.SubMenu:AddItem(bproofItem)

	clothesMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if item == torsoItem then
			setUniform('torso', plyPed)
		elseif item == pantsItem then
			setUniform('pants', plyPed)
		elseif item == shoesItem then
			setUniform('shoes', plyPed)
		elseif item == bagItem then
			setUniform('bag', plyPed)
		elseif item == bproofItem then
			setUniform('bproof', plyPed)
		end
	end
end

function AddMenuBossMenu(menu)
	bossMenu = _menuPool:AddSubMenu(menu, _U('bossmanagement_title', ESX.PlayerData.job.label), '')

	local coffreItem = nil

	if societymoney ~= nil then
		coffreItem = NativeUI.CreateItem(_U('bossmanagement_chest_button'), '')
		coffreItem:RightLabel('$' .. societymoney)
		bossMenu.SubMenu:AddItem(coffreItem)
	end

	local recruterItem = NativeUI.CreateItem(_U('bossmanagement_hire_button'), '')
	bossMenu.SubMenu:AddItem(recruterItem)
	local virerItem = NativeUI.CreateItem(_U('bossmanagement_fire_button'), '')
	bossMenu.SubMenu:AddItem(virerItem)
	local promouvoirItem = NativeUI.CreateItem(_U('bossmanagement_promote_button'), '')
	bossMenu.SubMenu:AddItem(promouvoirItem)
	local destituerItem = NativeUI.CreateItem(_U('bossmanagement_demote_button'), '')
	bossMenu.SubMenu:AddItem(destituerItem)

	bossMenu.SubMenu.OnItemSelect = function(sender, item, index)
		if item == recruterItem then
			if ESX.PlayerData.job.grade_name == 'boss' then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestPlayer == -1 or personalmenu.closestDistance > 3.0 then
					ESX.ShowNotification(_U('players_nearby'))
				else
					TriggerServerEvent('KorioZ-PersonalMenu:Boss_recruterplayer', GetPlayerServerId(personalmenu.closestPlayer), ESX.PlayerData.job.name, 0)
				end
			else
				ESX.ShowNotification(_U('missing_rights'))
			end
		elseif item == virerItem then
			if ESX.PlayerData.job.grade_name == 'boss' then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestPlayer == -1 or personalmenu.closestDistance > 3.0 then
					ESX.ShowNotification(_U('players_nearby'))
				else
					TriggerServerEvent('KorioZ-PersonalMenu:Boss_virerplayer', GetPlayerServerId(personalmenu.closestPlayer))
				end
			else
				ESX.ShowNotification(_U('missing_rights'))
			end
		elseif item == promouvoirItem then
			if ESX.PlayerData.job.grade_name == 'boss' then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestPlayer == -1 or personalmenu.closestDistance > 3.0 then
					ESX.ShowNotification(_U('players_nearby'))
				else
					TriggerServerEvent('KorioZ-PersonalMenu:Boss_promouvoirplayer', GetPlayerServerId(personalmenu.closestPlayer))
				end
			else
				ESX.ShowNotification(_U('missing_rights'))
			end
		elseif item == destituerItem then
			if ESX.PlayerData.job.grade_name == 'boss' then
				personalmenu.closestPlayer, personalmenu.closestDistance = ESX.Game.GetClosestPlayer()

				if personalmenu.closestPlayer == -1 or personalmenu.closestDistance > 3.0 then
					ESX.ShowNotification(_U('players_nearby'))
				else
					TriggerServerEvent('KorioZ-PersonalMenu:Boss_destituerplayer', GetPlayerServerId(personalmenu.closestPlayer))
				end
			else
				ESX.ShowNotification(_U('missing_rights'))
			end
		end
	end
end

function AddMenuAdminMenu(menu, playerGroup)
	adminMenu = _menuPool:AddSubMenu(menu, _U('admin_title'), '')

	if playerGroup == 'admin' then
		local noclipItem = NativeUI.CreateItem(_U('admin_noclip_button'), '')
		adminMenu.SubMenu:AddItem(noclipItem)
		local godmodeItem = NativeUI.CreateItem(_U('admin_godmode_button'), '')
		adminMenu.SubMenu:AddItem(godmodeItem)
		local ghostmodeItem = NativeUI.CreateItem(_U('admin_ghostmode_button'), '')
		adminMenu.SubMenu:AddItem(ghostmodeItem)
		local repairVehItem = NativeUI.CreateItem(_U('admin_repairveh_button'), '')
		adminMenu.SubMenu:AddItem(repairVehItem)
		local tptoPlrItem = NativeUI.CreateItem(_U('admin_goto_button'), '')
		adminMenu.SubMenu:AddItem(tptoPlrItem)
		local tptoMeItem = NativeUI.CreateItem(_U('admin_bring_button'), '')
		adminMenu.SubMenu:AddItem(tptoMeItem)
		local tptoXYZItem = NativeUI.CreateItem(_U('admin_tpxyz_button'), '')
		adminMenu.SubMenu:AddItem(tptoXYZItem)
		local tptoWaypointItem = NativeUI.CreateItem(_U('admin_tpmarker_button'), '')
		adminMenu.SubMenu:AddItem(tptoWaypointItem)
		local showXYZItem = NativeUI.CreateItem(_U('admin_showxyz_button'), '')
		adminMenu.SubMenu:AddItem(showXYZItem)
		local showPlrNameItem = NativeUI.CreateItem(_U('admin_showname_button'), '')
		adminMenu.SubMenu:AddItem(showPlrNameItem)
		local skinPlrItem = NativeUI.CreateItem(_U('admin_changeskin_button'), '')
		adminMenu.SubMenu:AddItem(skinPlrItem)
		local saveSkinPlrItem = NativeUI.CreateItem(_U('admin_saveskin_button'), '')
		adminMenu.SubMenu:AddItem(saveSkinPlrItem)

		adminMenu.SubMenu.OnItemSelect = function(sender, item, index)
			if item == tptoPlrItem then
				admin_tp_toplayer()
				_menuPool:CloseAllMenus()
			elseif item == tptoMeItem then
				admin_tp_playertome()
				_menuPool:CloseAllMenus()
			elseif item == tptoXYZItem then
				admin_tp_pos()
				_menuPool:CloseAllMenus()
			elseif item == noclipItem then
				admin_no_clip()
				_menuPool:CloseAllMenus()
			elseif item == godmodeItem then
				admin_godmode()
			elseif item == ghostmodeItem then
				admin_mode_fantome()
			elseif item == repairVehItem then
				admin_vehicle_repair()
			elseif item == showXYZItem then
				modo_showcoord()
			elseif item == showPlrNameItem then
				modo_showname()
			elseif item == tptoWaypointItem then
				admin_tp_marker()
			elseif item == skinPlrItem then
				changer_skin()
			elseif item == saveSkinPlrItem then
				save_skin()
			end
		end
	end
end

function flipvehicle()
	local plyCoords = GetEntityCoords(plyPed)
	local newCoords = plyCoords + vector3(0.0, 2.0, 0.0)
	local closestVeh = GetClosestVehicle(plyCoords, 10.0, 0, 70)

	SetEntityCoords(closestVeh, newCoords)
	ESX.ShowNotification(_U('admin_vehicleflip'))
end
				
function GeneratePersonalMenu(playerGroup)
	AddMenuActionMenu(mainMenu)
	AddMenuWalletMenu(mainMenu)
	AddMenuClothesMenu(mainMenu)
	AddMenuAccessoryMenu(mainMenu)

	if IsPedSittingInAnyVehicle(plyPed) then
		if (GetPedInVehicleSeat(GetVehiclePedIsIn(plyPed, false), -1) == plyPed) then
			AddMenuVehicleMenu(mainMenu)
		end
	end

	if ESX.PlayerData.job ~= nil and ESX.PlayerData.job.grade_name == 'boss' then
		AddMenuBossMenu(mainMenu)
	end

	--AddMenuFacturesMenu(mainMenu)
	AddMenuSettMenu(mainMenu)

	if playerGroup ~= nil and (playerGroup == 'admin') then
		AddMenuAdminMenu(mainMenu, playerGroup)
	end

	_menuPool:RefreshIndex()
end

Citizen.CreateThread(function()
	while true do
		if IsControlJustReleased(0, Config.Menu.clavier) and not isDead then
			if mainMenu ~= nil and not mainMenu:Visible() then
				ESX.TriggerServerCallback('KorioZ-PersonalMenu:Admin_getUsergroup', function(playerGroup)
					ESX.PlayerData = ESX.GetPlayerData()
					GeneratePersonalMenu(playerGroup)
					mainMenu:Visible(true)
					Citizen.Wait(10)
				end)
			end
		end
		
		Citizen.Wait(0)
	end
end)

Citizen.CreateThread(function()
	while true do
		if _menuPool ~= nil then
			_menuPool:ProcessMenus()
		end
		
		Citizen.Wait(0)
	end
end)
Citizen.CreateThread(function()
	while true do
		while _menuPool ~= nil and _menuPool:IsAnyMenuOpen() do
			Citizen.Wait(0)

			if not _menuPool:IsAnyMenuOpen() then
				mainMenu:Clear()
				itemMenu:Clear()

				_menuPool:Clear()
				_menuPool:Remove()

				personalmenu = {}

				invItem = {}
				wepItem = {}
				billItem = {}

				collectgarbage()

				_menuPool = NativeUI.CreatePool()

				mainMenu = NativeUI.CreateMenu(Config.servername, _U('mainmenu_subtitle'))
				itemMenu = NativeUI.CreateMenu(Config.servername, _U('inventory_actions_subtitle'))
				_menuPool:Add(mainMenu)
				_menuPool:Add(itemMenu)
			end
		end

		Citizen.Wait(0)
	end
end)

Citizen.CreateThread(function()
	while true do
		plyPed = PlayerPedId()
		
		if IsControlJustReleased(0, Config.stopAnim.clavier) and GetLastInputMethod(2) and not isDead then
			handsup, pointing = false, false
			ClearPedTasks(plyPed)
		end

		if IsControlPressed(1, Config.TPMarker.clavier1) and IsControlJustReleased(1, Config.TPMarker.clavier2) and GetLastInputMethod(2) and not isDead then
			ESX.TriggerServerCallback('KorioZ-PersonalMenu:Admin_getUsergroup', function(playerGroup)
				if playerGroup ~= nil and (playerGroup == 'mod' or playerGroup == 'admin' or playerGroup == 'superadmin' or playerGroup == 'owner') then
					admin_tp_marker()
				end
			end)
		end

		if showcoord then
			local playerPos = GetEntityCoords(plyPed)
			Text('~r~X: ' .. playerPos.x .. ' ~n~~r~Y:~r~ ' .. playerPos.y .. ' ~n~~r~Z: ' .. playerPos.z .. ' ~n~~r~Angle: ' .. GetEntityHeading(plyPed))--Text('~r~X~s~: ' .. playerPos.x .. ' ~b~Y~s~: ' .. playerPos.y .. ' ~g~Z~s~: ' .. playerPos.z .. ' ~y~Angle~s~: ' .. GetEntityHeading(plyPed))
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
			for k, v in ipairs(GetActivePlayers()) do
				local otherPed = GetPlayerPed(v)
				if otherPed ~= plyPed then
					local closeEnough = Vdist2(GetEntityCoords(plyPed), GetEntityCoords(otherPed)) < 10000.0
					if closeEnough and gamerTags[v] == nil then
						gamerTags[v] = CreateFakeMpGamerTag(otherPed, ('%s [%s]'):format(GetPlayerName(v), GetPlayerServerId(v)), false, false, '', 0)
					elseif not closeEnough then
						RemoveMpGamerTag(gamerTags[v])
						gamerTags[v] = nil
					end
				end
			end
		end
		
		Citizen.Wait(0)
	end
end)



