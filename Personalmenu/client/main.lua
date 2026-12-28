ESX = nil

plyPed = PlayerPedId()

local isDead = false
local noclip, godmode, invisible = false, false, false
local showcoord, showname = false, false
local gamerTags = {}

-- Vom Server: group, canManage, societyMoney, und für Admins jobs
local menuData = {}

-- Kommen erst nach dem Öffnen vom Server, nil = wird noch geladen
local bills = nil
local playerInfo = nil

-- Einstellungen unter "Anzeige", gelten bis zum Verlassen des Servers
local display = {hud = false, minimap = false, cinematic = false}
local hudConnected = false
local hudHidden = false
local restoreRadar = false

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

	if UI.isOpen then
		LoadMenuData()
		RefreshPersonalMenu()
	end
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

local SERVER_TIMEOUT = 10000

-- Gibt false zurück, wenn keine Antwort kommt. Sonst würde das Menü für immer warten.
local function callCallback(name, ...)
	local result = promise.new()
	local answered = false

	local function answer(value)
		if answered then return end
		answered = true
		result:resolve(value or false)
	end

	ESX.TriggerServerCallback(name, answer, ...)
	Citizen.SetTimeout(SERVER_TIMEOUT, answer)

	return Citizen.Await(result)
end

local function callServer(name, ...)
	return callCallback('KorioZ-PersonalMenu:' .. name, ...)
end

function LoadMenuData()
	menuData = callServer('getMenuData') or {}
end

local function hasBilling()
	return Config.EnableBilling and GetResourceState('esx_billing') == 'started'
end

local function loadBills()
	bills = callServer('Bill_getBills') or {}
end

-- Lädt nach dem Öffnen im Hintergrund, damit das Menü sofort da ist
local function loadDetails()
	bills, playerInfo = nil, nil

	Citizen.CreateThread(function()
		playerInfo = callServer('getPlayerInfo') or {}
		RefreshPersonalMenu()
	end)

	if hasBilling() then
		Citizen.CreateThread(function()
			loadBills()
			RefreshPersonalMenu()
		end)
	end
end

RegisterNetEvent('esx_addonaccount:setMoney')
AddEventHandler('esx_addonaccount:setMoney', function(society, money)
	if menuData.canManage and 'society_' .. ESX.PlayerData.job.name == society then
		menuData.societyMoney = money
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

-- Anzeige --
-- Geld, Waffe, Straßenname und so weiter. HideHudAndRadarThisFrame wäre kürzer, sperrt aber das Waffenrad.
local HUD_COMPONENTS = {1, 2, 3, 4, 6, 7, 8, 9, 13}
local RETICLE = 14

-- Fragt den Stand direkt bei ms_hud ab. So zeigt das Menü auch an, was jemand mit /hudtoggle, /minimap
-- oder /cinematic umgeschaltet hat. Ohne ms_hud schaltet das Menü selbst.
local function syncDisplay()
	hudConnected = false
	if GetResourceState('ms_hud') ~= 'started' then return end

	local ok, state = pcall(function() return exports['ms_hud']:getDisplayState() end)
	if ok and state then
		display = {hud = state.hud, minimap = state.minimap, cinematic = state.cinematic}
		hudConnected = true
	end
end

local function setHudHidden(hidden)
	if hudHidden == hidden then return end

	hudHidden = hidden
	Config.SetHudVisible(not hidden)
end

local function toggleDisplay(name)
	syncDisplay()

	if hudConnected then
		exports['ms_hud']:setDisplayState(name, not display[name])
		syncDisplay()
		return
	end

	display[name] = not display[name]

	-- Kinobalken blenden HUD und Minimap immer mit aus
	setHudHidden(display.hud or display.cinematic)

	if restoreRadar and not (display.minimap or display.cinematic) then
		restoreRadar = false
		DisplayRadar(true)
	end
end

for _, event in ipairs({'visibilityChanged', 'minimapChanged', 'cinematicChanged'}) do
	AddEventHandler('ms_hud:' .. event, function()
		syncDisplay()
		RefreshPersonalMenu()
	end)
end

-- Läuft in jedem Frame
local function drawDisplay()
	-- Die Kinobalken zeichnet ms_hud selbst, wenn es verbunden ist
	local ownCinema = display.cinematic and not hudConnected

	if display.minimap or ownCinema then
		-- Andere Scripts schalten die Karte wieder ein, z.B. beim Einsteigen. Das merken und später zurückgeben.
		if not isTrue(IsRadarHidden()) then
			restoreRadar = not hudConnected
			DisplayRadar(false)
		end
	end

	if display.hud or ownCinema then
		for i = 1, #HUD_COMPONENTS do
			HideHudComponentThisFrame(HUD_COMPONENTS[i])
		end
	end

	if ownCinema then
		local height = Config.CinemaBarHeight
		HideHudComponentThisFrame(RETICLE)
		DrawRect(0.5, height / 2, 1.0, height, 0, 0, 0, 255)
		DrawRect(0.5, 1.0 - height / 2, 1.0, height, 0, 0, 0, 255)
	end
end

Citizen.CreateThread(syncDisplay)

-- ESX schaltet sein HUD nach dem Pausemenü selbst wieder ein. Kurz danach noch einmal ausblenden.
Citizen.CreateThread(function()
	local wasPaused = false

	while true do
		Citizen.Wait(500)
		local isPaused = isTrue(IsPauseMenuActive())

		if wasPaused and not isPaused and hudHidden then
			Citizen.Wait(500)
			if hudHidden then Config.SetHudVisible(false) end
		end

		wasPaused = isPaused
	end
end)

AddEventHandler('onResourceStop', function(resource)
	-- ms_hud startet immer mit sichtbarem HUD, also hier auch zurücksetzen
	if resource == 'ms_hud' and hudConnected then
		display = {hud = false, minimap = false, cinematic = false}
		hudConnected = false
		DisplayRadar(true)
		RefreshPersonalMenu()
	end

	if resource ~= GetCurrentResourceName() then return end

	if restoreRadar then DisplayRadar(true) end
	if ESX ~= nil then setHudHidden(false) end
end)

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

-- Führt einen Befehl aus config.lua aus, als hätte ihn der Spieler im Chat getippt
local function runCommand(command)
	if command == nil or command == '' then
		ESX.ShowNotification(_U('settings_not_configured'))
		return
	end

	UI.Close()
	ExecuteCommand(command)
end

-- Handy und andere Gegenstände, die am Körper hängen geblieben sind. Kleidung, Hut und Brille gehören nicht dazu.
local function removeAttachedProps()
	-- Der offene Fallschirm ist auch so ein Gegenstand
	if GetPedParachuteState(plyPed) > 0 then
		ESX.ShowNotification(_U('settings_phoneprop_parachute'))
		return
	end

	local weapon = GetCurrentPedWeaponEntityIndex(plyPed)

	for _, object in ipairs(GetGamePool('CObject')) do
		if object ~= weapon and isTrue(IsEntityAttachedToEntity(object, plyPed)) then
			-- Löschen darf nur, wem das Objekt im Netzwerk gehört. Kurz darum bitten, höchstens eine halbe Sekunde.
			if isTrue(NetworkGetEntityIsNetworked(object)) then
				local timeout = GetGameTimer() + 500

				while not isTrue(NetworkHasControlOfEntity(object)) and GetGameTimer() < timeout do
					NetworkRequestControlOfEntity(object)
					Citizen.Wait(0)
				end
			end

			if isTrue(DoesEntityExist(object)) then
				DetachEntity(object, true, true)
				SetEntityAsMissionEntity(object, true, true)
				DeleteEntity(object)
			end
		end
	end

	ESX.ShowNotification(_U('settings_phoneprop_done'))
end

-- Zubehör --
-- Ändert nur, was die Figur gerade trägt, und speichert nie etwas. Das gespeicherte Aussehen gehört allein
-- illenium-appearance: "Skin neu laden" oder ein neuer Login holt es unverändert zurück.
local ACCESSORIES = {
	{name = 'ears', prop = 2},
	{name = 'glasses', prop = 1, dict = 'clothingspecs', anim = 'try_glasses_positive_a', wait = 1000},
	{name = 'helmet', prop = 0, dict = 'missfbi4', anim = 'takeoff_mask', wait = 1000},
	{name = 'mask', component = 1, dict = 'missfbi4', anim = 'takeoff_mask', wait = 850}
}

-- Abgesetzte Teile, damit sie wieder aufgesetzt werden können: takenOff[name] = {drawable, texture, model}
local takenOff = {}

-- Ein anderer Charakter hat andere Sachen
RegisterNetEvent('esx:playerLoaded')
AddEventHandler('esx:playerLoaded', function()
	takenOff = {}
end)

-- Gibt nil zurück, wenn an der Stelle nichts getragen wird
local function getAccessory(accessory)
	if accessory.prop ~= nil then
		local drawable = GetPedPropIndex(plyPed, accessory.prop)
		if drawable < 0 then return nil end
		return {drawable = drawable, texture = GetPedPropTextureIndex(plyPed, accessory.prop), model = GetEntityModel(plyPed)}
	end

	local drawable = GetPedDrawableVariation(plyPed, accessory.component)
	if drawable <= 0 then return nil end
	return {drawable = drawable, texture = GetPedTextureVariation(plyPed, accessory.component), model = GetEntityModel(plyPed)}
end

local function setAccessory(accessory, item)
	if accessory.component ~= nil then
		SetPedComponentVariation(plyPed, accessory.component, item and item.drawable or 0, item and item.texture or 0, 0)
	elseif item ~= nil then
		SetPedPropIndex(plyPed, accessory.prop, item.drawable, item.texture, true)
	else
		ClearPedProp(plyPed, accessory.prop)
	end
end

local function toggleAccessory(accessory)
	local stored = takenOff[accessory.name]

	if getAccessory(accessory) == nil and (stored == nil or stored.model ~= GetEntityModel(plyPed)) then
		ESX.ShowNotification(_U('accessories_no_' .. accessory.name))
		return
	end

	if accessory.dict ~= nil then
		startAnimAction(accessory.dict, accessory.anim)
		Citizen.Wait(accessory.wait)
		handsup, pointing = false, false
		ClearPedTasks(plyPed)
	end

	-- Erst jetzt lesen: während der Animation kann sich das Aussehen geändert haben
	local worn = getAccessory(accessory)

	if worn ~= nil then
		takenOff[accessory.name] = worn
		setAccessory(accessory, nil)
	elseif takenOff[accessory.name] ~= nil and takenOff[accessory.name].model == GetEntityModel(plyPed) then
		setAccessory(accessory, takenOff[accessory.name])
		takenOff[accessory.name] = nil
	end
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
-- Zeilenarten: action (Knopf), list (‹ Auswahl ›), menu (Untermenü), info (nur Anzeige).
-- "handlers" enthält zu jeder Zeilen-ID die Funktion, die bei Enter läuft.
local handlers = {}

local function newMenu(title)
	local rows = {}
	local self = {data = {title = title, rows = rows}}

	local function add(row)
		rows[#rows + 1] = row
		return row
	end

	function self.info(id, label, value, desc)
		add({type = 'info', id = id, label = label, value = value, desc = desc})
	end

	function self.action(id, label, desc, handler, value)
		add({type = 'action', id = id, label = label, desc = desc, value = value})
		handlers[id] = handler
	end

	function self.toggle(id, label, desc, on, handler, onText, offText)
		add({type = 'action', id = id, label = label, desc = desc, on = on,
			value = on and (onText or _U('ui_on')) or (offText or _U('ui_off'))})
		handlers[id] = handler
	end

	-- index: Option, die beim Öffnen angezeigt wird, ab 1
	function self.list(id, label, desc, options, handler, index, amount)
		add({type = 'list', id = id, label = label, desc = desc, options = options, index = (index or 1) - 1, amount = amount})
		handlers[id] = handler
	end

	function self.submenu(id, label, desc, icon, value)
		local child = newMenu(label)
		add({type = 'menu', id = id, label = label, desc = desc, icon = icon, value = value, menu = child.data})
		return child
	end

	return self
end

local function addBills(wallet)
	if not hasBilling() then return end

	local value = bills == nil and '…' or #bills > 0 and _U('bills_open', #bills) or nil
	local menu = wallet.submenu('bills', _U('bills_title'), _U('bills_desc'), nil, value)

	if bills == nil or #bills == 0 then
		menu.info('bills_none', _U(bills == nil and 'ui_loading' or 'bills_none'))
		return
	end

	for _, bill in ipairs(bills) do
		menu.action('bill_' .. bill.id, bill.label, _U('bills_pay_desc', bill.label), function()
			-- Bezahlt wird über esx_billing: das bucht das Geld und meldet auch, wenn zu wenig da ist
			callCallback('esx_billing:payBill', bill.id)
			loadBills()
		end, formatMoney(bill.amount))
	end
end

local function addInfo(root)
	local id = GetPlayerServerId(PlayerId())
	local info = root.submenu('info', _U('info_title'), _U('info_desc'), 'info', _U('info_id_short', id))
	local playtime, phone = '…', '…'

	if playerInfo ~= nil then
		local minutes = playerInfo.playtime and math.floor(playerInfo.playtime / 60)
		playtime = minutes and _U('info_playtime_value', math.floor(minutes / 60), minutes % 60) or _U('info_unknown')
		phone = playerInfo.phone or _U('info_no_phone')
	end

	info.info('info_id', _U('info_id'), tostring(id), _U('info_id_desc'))
	info.info('info_phone', _U('info_phone'), phone)
	info.info('info_playtime', _U('info_playtime'), playtime)
end

local function addDisplay(settings)
	syncDisplay()
	local menu = settings.submenu('display', _U('display_title'), _U('display_desc'))

	menu.toggle('display_hud', _U('display_hud'), _U('display_hud_desc'), display.hud, function() toggleDisplay('hud') end)
	menu.toggle('display_map', _U('display_map'), nil, display.minimap, function() toggleDisplay('minimap') end)
	menu.toggle('display_cinema', _U('display_cinema'), _U('display_cinema_desc'), display.cinematic, function() toggleDisplay('cinematic') end)
end

local function addWallet(root)
	local cash = formatMoney(getCash())
	local wallet = root.submenu('wallet', _U('wallet_title'), _U('wallet_desc'), 'wallet', cash)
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

	local job = ESX.PlayerData.job
	wallet.info('wallet_job', _U('wallet_job'), ('%s, %s'):format(job.label, job.grade_label))
	wallet.list('cash', _U('wallet_money'), _U('wallet_money_desc'), moneyOptions, moneyHandler('item_money', 'money'), 1, cash)

	local bankMoney = getAccountMoney('bank')
	if bankMoney ~= nil then
		wallet.info('bank', _U('wallet_bankmoney'), formatMoney(bankMoney))
	end

	local blackMoney = getAccountMoney('black_money')
	if blackMoney ~= nil then
		wallet.list('black_money', _U('wallet_blackmoney'), _U('wallet_money_desc'), moneyOptions, moneyHandler('item_account', 'black_money'), 1, formatMoney(blackMoney))
	end

	addBills(wallet)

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

		wallet.list('card_id', _U('wallet_card_id'), _U('wallet_card_desc'), cardOptions, cardHandler(nil))
		wallet.list('card_driver', _U('wallet_card_driver'), _U('wallet_card_desc'), cardOptions, cardHandler('driver'))
		wallet.list('card_weapon', _U('wallet_card_weapon'), _U('wallet_card_desc'), cardOptions, cardHandler('weapon'))
	end
end

local function addVehicle(root)
	local vehicle = getDrivenVehicle()

	if vehicle ~= menuVehicle then
		menuVehicle = vehicle
		if vehicle ~= nil then readVehicleState(vehicle) end
	end

	if vehicle == nil then return end

	local veh = root.submenu('vehicle', _U('vehicle_title'), _U('vehicle_desc'), 'vehicle')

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

	local open, closed = _U('vehicle_open'), _U('vehicle_closed')
	local openAlone, closedAlone = open:gsub('^%l', string.upper), closed:gsub('^%l', string.upper)

	veh.toggle('engine', _U('vehicle_engine'), nil, vehState.engine, inVehicle(toggleEngine))

	local doorOptions = {}
	for _, door in ipairs(DOORS) do
		if hasBone(vehicle, door.bone) then
			local isOpen = vehState.doors[door.index]
			doorOptions[#doorOptions + 1] = {value = door.index, label = _U(door.label), on = isOpen, state = isOpen and open or closed}
		end
	end

	if #doorOptions > 0 then
		veh.list('door', _U('vehicle_doors'), _U('vehicle_doors_desc'), doorOptions, inVehicle(toggleDoor))
	end

	local windowOptions = {}
	for _, window in ipairs(WINDOWS) do
		if hasBone(vehicle, window.bone) then
			local isDown = windowsDown[window.index] == true
			windowOptions[#windowOptions + 1] = {value = window.index, label = _U(window.label), on = isDown, state = isDown and open or closed}
		end
	end

	if #windowOptions > 0 then
		windowOptions[#windowOptions + 1] = {value = 'up', label = _U('vehicle_windows_up')}
		windowOptions[#windowOptions + 1] = {value = 'down', label = _U('vehicle_windows_down')}

		veh.list('window', _U('vehicle_windows'), _U('vehicle_windows_desc'), windowOptions, inVehicle(function(option)
			if option == 'down' or option == 'up' then
				for _, window in ipairs(WINDOWS) do
					setWindow(window.index, option == 'down')
				end
			else
				setWindow(option, not windowsDown[option])
			end
		end))
	end

	if hasBone(vehicle, 'bonnet') then
		veh.toggle('hood', _U('vehicle_hood'), nil, vehState.doors[HOOD], inVehicle(function() toggleDoor(HOOD) end), openAlone, closedAlone)
	end

	if hasBone(vehicle, 'boot') then
		veh.toggle('trunk', _U('vehicle_trunk'), nil, vehState.doors[TRUNK], inVehicle(function() toggleDoor(TRUNK) end), openAlone, closedAlone)
	end

	local active = _U('vehicle_active')
	local cruiseOptions, cruiseIndex = {}, 1
	local function addCruise(value, label)
		local isOn = cruise.speed == value
		cruiseOptions[#cruiseOptions + 1] = {value = value, label = label, on = isOn, state = isOn and active or nil}
		if isOn then cruiseIndex = #cruiseOptions end
	end

	addCruise('current', _U('vehicle_cruise_current'))
	for _, speed in ipairs(Config.CruiseSpeeds) do
		addCruise(speed, speed .. ' km/h')
	end
	veh.list('cruise', _U('vehicle_cruise'), _U('vehicle_cruise_desc'), cruiseOptions, inVehicle(setCruise), cruiseIndex)

	-- Lackierungen zählen im Spiel ab 0
	local liveryCount = GetVehicleLiveryCount(vehicle)
	if liveryCount > 0 then
		local currentLivery = GetVehicleLivery(vehicle)
		local liveryOptions = {}

		for livery = 0, liveryCount - 1 do
			local isOn = currentLivery == livery
			liveryOptions[#liveryOptions + 1] = {value = livery, label = _U('vehicle_livery_number', livery + 1, liveryCount), on = isOn, state = isOn and active or nil}
		end

		veh.list('livery', _U('vehicle_liveries'), _U('vehicle_liveries_desc'), liveryOptions, inVehicle(function(livery)
			SetVehicleLivery(vehicle, livery)
		end), math.max(currentLivery, 0) + 1)
	end

	local extras = nil
	for extra = 0, 20 do
		if isTrue(DoesExtraExist(vehicle, extra)) then
			extras = extras or veh.submenu('extras', _U('vehicle_extras'))
			extras.toggle('extra_' .. extra, _U('vehicle_extra', extra), nil, isTrue(IsVehicleExtraTurnedOn(vehicle, extra)), inVehicle(function()
				toggleExtra(extra)
			end))
		end
	end
end

local function addBoss(root)
	if not menuData.canManage then return end

	local boss = root.submenu('boss', _U('bossmanagement_title'), _U('bossmanagement_desc'), 'boss')

	if menuData.societyMoney ~= nil then
		boss.info('society', _U('bossmanagement_chest'), formatMoney(menuData.societyMoney))
	end

	-- Ob das erlaubt ist, entscheidet der Server
	local function bossHandler(event)
		return function()
			local target = getNearbyPlayer()
			if target == nil then return end

			TriggerServerEvent('KorioZ-PersonalMenu:' .. event, GetPlayerServerId(target))
		end
	end

	boss.action('boss_announce', _U('bossmanagement_announce'), _U('bossmanagement_announce_desc'), function()
		local text = UI.Prompt(_U('bossmanagement_announce'), {maxLength = 150})
		if text == nil then return end

		TriggerServerEvent('KorioZ-PersonalMenu:Boss_announce', text)
	end)

	boss.action('boss_hire', _U('bossmanagement_hire_button'), _U('bossmanagement_nearest'), bossHandler('Boss_recruterplayer'))
	boss.action('boss_promote', _U('bossmanagement_promote_button'), _U('bossmanagement_nearest'), bossHandler('Boss_promouvoirplayer'))
	boss.action('boss_demote', _U('bossmanagement_demote_button'), _U('bossmanagement_nearest'), bossHandler('Boss_destituerplayer'))
	boss.action('boss_fire', _U('bossmanagement_fire_button'), _U('bossmanagement_nearest'), bossHandler('Boss_virerplayer'))
end

local function addBossJobs(admin)
	if not menuData.jobs then return end

	local bossJobs = admin.submenu('bossjobs', _U('bossjobs_title'), _U('bossjobs_desc'))
	local addJob = bossJobs.submenu('bossjobs_add', _U('bossjobs_add'), _U('bossjobs_add_desc'))
	local available = 0

	for _, job in ipairs(menuData.jobs) do
		local options, index, current = {}, #job.grades, nil

		for i, grade in ipairs(job.grades) do
			options[i] = {value = grade.grade, label = _U('bossjobs_from', grade.label)}

			if grade.grade == job.minGrade then
				index, current = i, options[i].label
				options[i].on = true
			end
		end

		local function save(grade)
			callServer('Admin_setBossJob', job.name, grade)
			LoadMenuData()
		end

		if job.minGrade ~= nil then
			local entry = bossJobs.submenu('bossjob_' .. job.name, job.label, nil, nil, current)

			if #options > 0 then
				entry.list('bossjob_grade_' .. job.name, _U('bossjobs_grade'), _U('bossjobs_grade_desc'), options, save, index)
			end

			entry.action('bossjob_remove_' .. job.name, _U('bossjobs_remove'), _U('bossjobs_remove_desc'), function()
				callServer('Admin_removeBossJob', job.name)
				LoadMenuData()
			end)
		elseif #options > 0 then
			available = available + 1
			addJob.list('bossjob_add_' .. job.name, job.label, _U('bossjobs_grade_desc'), options, save, index)
		end
	end

	if available == 0 then
		addJob.info('bossjobs_none', _U('bossjobs_none'))
	end
end

local function addAdmin(root)
	if menuData.group ~= 'admin' then return end

	local admin = root.submenu('admin', _U('admin_title'), _U('admin_desc'), 'admin')

	admin.toggle('admin_noclip', _U('admin_noclip_button'), nil, noclip, admin_no_clip)
	admin.toggle('admin_godmode', _U('admin_godmode_button'), nil, godmode, admin_godmode)
	admin.toggle('admin_ghost', _U('admin_ghostmode_button'), nil, invisible, admin_mode_fantome)

	local teleport = admin.submenu('admin_teleport', _U('admin_teleport'))
	teleport.action('admin_goto', _U('admin_goto_button'), _U('admin_id_desc'), admin_tp_toplayer)
	teleport.action('admin_bring', _U('admin_bring_button'), _U('admin_id_desc'), admin_tp_playertome)
	teleport.action('admin_xyz', _U('admin_tpxyz_button'), nil, admin_tp_pos)
	teleport.action('admin_marker', _U('admin_tpmarker_button'), nil, admin_tp_marker)

	addBossJobs(admin)

	admin.action('admin_repair', _U('admin_repairveh_button'), nil, admin_vehicle_repair)
	admin.toggle('admin_coords', _U('admin_showxyz_button'), nil, showcoord, function() showcoord = not showcoord end)
	admin.toggle('admin_names', _U('admin_showname_button'), nil, showname, modo_showname)
	-- Nie esx_skin:openSaveableMenu benutzen: illenium-appearance startet damit die Charaktererstellung, setzt die
	-- Figur auf den Standard zurück und speichert über den vorhandenen Charakter.
	admin.action('admin_skin', _U('admin_changeskin_button'), _U('admin_changeskin_desc'), function()
		runCommand(Config.AdminSkinCommand)
	end)
end

local function BuildMenu()
	handlers = {}

	local root = newMenu(_U('mainmenu_title'))

	local actions = root.submenu('actions', _U('actions_title'), _U('actions_desc'), 'actions')
	actions.action('search', _U('actions_search'), _U('actions_search_desc'), function()
		UI.Close()
		exports.ox_inventory:openNearbyInventory()
	end)

	addWallet(root)
	addInfo(root)

	if Config.EnableAccessories then
		local accessories = root.submenu('accessories', _U('accessories_title'), _U('accessories_desc'), 'accessories')

		for _, accessory in ipairs(ACCESSORIES) do
			accessories.action('accessory_' .. accessory.name, _U('accessories_' .. accessory.name), _U('accessories_row_desc'), function()
				toggleAccessory(accessory)
			end)
		end
	end

	addVehicle(root)
	addBoss(root)

	local settings = root.submenu('settings', _U('settings_title'), _U('settings_desc'), 'settings')

	addDisplay(settings)

	local function commandHandler(name)
		return function()
			runCommand(Config.SettingsCommands[name])
		end
	end

	settings.action('settings_skin', _U('settings_skin'), _U('settings_skin_desc'), commandHandler('skin'))
	settings.action('settings_phone', _U('settings_phone'), nil, commandHandler('phone'))
	settings.action('settings_phoneprop', _U('settings_phoneprop'), _U('settings_phoneprop_desc'), removeAttachedProps)
	settings.action('settings_reloadmap', _U('settings_reloadmap'), _U('settings_reloadmap_desc'), commandHandler('reloadMap'))

	addAdmin(root)

	root.data.server = Config.servername
	return root.data, handlers
end

function OpenPersonalMenu()
	Citizen.CreateThread(function()
		LoadMenuData()
		if UI.isOpen or isDead then return end

		ESX.PlayerData = ESX.GetPlayerData()
		menuVehicle = nil

		loadDetails()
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

		drawDisplay()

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
