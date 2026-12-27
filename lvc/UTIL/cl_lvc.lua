--[[
---------------------------------------------------
LUXART VEHICLE CONTROL V3 (FOR FIVEM)
---------------------------------------------------
Coded by Lt.Caine
ELS Clicks by Faction
Additional Modification by TrevorBarns
---------------------------------------------------
FILE: cl_lvc.lua
PURPOSE: Core Functionality and User Input
---------------------------------------------------
This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program.  If not, see <https://www.gnu.org/licenses/>.
---------------------------------------------------
]]

--GLOBAL VARIABLES used in cl_ragemenu, UTILs, and plug-ins.
--	GENERAL VARIABLES
key_lock = false
playerped = nil
last_veh = nil
local last_veh_model = nil
veh = nil
trailer = nil
player_is_emerg_driver = false
debug_mode = false

--	MAIN SIREN SETTINGS
tone_main_reset_standby 	= reset_to_standby_default
tone_airhorn_intrp 			= airhorn_interrupt_default
park_kill 					= park_kill_default
horn_on_cycle				= horn_on_cycle_default or false
airhorn_behavior			= airhorn_behavior_default or 4
--LOCAL VARIABLES
local radio_wheel_active = false

--	All timers below are in milliseconds, so behavior does not depend on the players frame rate.
local bcast_pending = false
local last_bcast_time = 0
local delay_bcast_active = 3000		-- resync while lights, sirens or indicators are in use
local delay_bcast_idle = 10000		-- resync while an emergency vehicle is idle

local last_sndclean_time = 0
local delay_sndclean = 2000

local hazard_press_time = nil
local hazard_handled = false

local last_driven_veh = nil

--	No vehicle has more than 9 sirens (+ airhorn at position 1), so only keys 1-9 are registered.
local MAX_SIREN_KEYS = 9

local actv_ind_timer = false
local last_ind_time = 0
local delay_ind_timer = 3000

actv_lxsrnmute_temp = false
local srntone_temp = 0
local dsrn_mute = true
local state_lights = false

state_indic = {}
state_lxsiren = {}
state_pwrcall = {}
state_airmanu = {}

actv_manu = nil
actv_horn = nil

local ind_state_o = 0
local ind_state_l = 1
local ind_state_r = 2
local ind_state_h = 3

local snd_lxsiren = {}
local snd_pwrcall = {}
local snd_airmanu = {}

----------------THREADED FUNCTIONS----------------
-- Set check variable `player_is_emerg_driver` if player is driver of emergency vehicle.
-- Disables controls faster than previous thread.
Citizen.CreateThread(function()
	if GetResourceState('lux_vehcontrol') ~= 'started' and GetResourceState('lux_vehcontrol') ~= 'starting' then
		if GetCurrentResourceName() == 'lvc' then
			if community_id ~= nil and community_id ~= '' then
				while true do
					playerped = GetPlayerPed(-1)
					--IS IN VEHICLE
					player_is_emerg_driver = false
					if IsPedInAnyVehicle(playerped, false) then
						veh = GetVehiclePedIsUsing(playerped)
						_, trailer = GetVehicleTrailerVehicle(veh)
						--IS DRIVER
						if GetPedInVehicleSeat(veh, -1) == playerped then
							--IS EMERGENCY VEHICLE
							if UTIL:IsEmergencyVehicle(veh) then
								player_is_emerg_driver = true
								DisableControlAction(0, 80, true) -- INPUT_VEH_CIN_CAM
								DisableControlAction(0, 86, true) -- INPUT_VEH_HORN
								DisableControlAction(0, 172, true) -- INPUT_CELLPHONE_UP
							end
						end
					end
					if player_is_emerg_driver then
						Citizen.Wait(0)
					else
						Citizen.Wait(200)
					end
				end
			else
				Citizen.Wait(1000)
				HUD:ShowNotification('~b~~h~LVC~h~ ~r~~h~CONFIG ERROR~h~~s~: COMMUNITY ID MISSING. SEE LOGS. CONTACT SERVER DEVELOPER.', true)
				UTIL:Print('^1CONFIG ERROR: COMMUNITY ID NOT SET, THIS IS REQUIRED TO PREVENT CONFLICTS FOR PLAYERS WHO PLAY ON MULTIPLE SERVERS WITH LVC. PLEASE SET THIS IN SETTINGS.LUA.', true)
			end
		else
			Citizen.Wait(1000)
			HUD:ShowNotification('~b~~h~LVC~h~ ~r~~h~CONFIG ERROR~h~~s~: INVALID RESOURCE NAME. SEE LOGS. CONTRACT SERVER DEVELOPER.', true)
			UTIL:Print('^1CONFIG ERROR: INVALID RESOURCE NAME. PLEASE VERIFY RESOURCE FOLDER NAME READS "^3lvc^1" (CASE-SENSITIVE). THIS IS REQUIRED FOR PROPER SAVE / LOAD FUNCTIONALITY. PLEASE RENAME, REFRESH, AND ENSURE.', true)
		end
	else
		Citizen.Wait(1000)
		HUD:ShowNotification('~b~~h~LVC~h~ ~r~~h~CONFLICT ERROR~h~~s~: RESOURCE CONFLICT. SEE CONSOLE.', true)
		UTIL:Print('^1LVC ERROR: DETECTED "lux_vehcontrol" RUNNING, THIS CONFLICTS WITH LVC. PLEASE STOP "lux_vehcontrol" AND RESTART LVC.', true)
	end
end)


-- Auxiliary Control Handling
--	Handles radio wheel controls and default horn on siren change playback. 
Citizen.CreateThread(function()
	while true do
		if player_is_emerg_driver then
			-- HORN ON CYCLE
			if IsDisabledControlPressed(0, 80) and horn_on_cycle then
				if state_lxsiren[veh] ~= nil and state_lxsiren[veh] ~= 0 and not actv_manu then
					while player_is_emerg_driver and IsDisabledControlPressed(0, 80) and state_lxsiren[veh] ~= nil and state_lxsiren[veh] ~= 0 do
						Citizen.Wait(0)
						if not actv_manu then
							StartVehicleHorn(veh, 1, 0 , false)
						end
					end
				end
			end
			
			-- RADIO WHEEL
			if IsControlPressed(0, 243) and AUDIO.radio_masterswitch then
				while IsControlPressed(0, 243) do
					radio_wheel_active = true
					SetControlNormal(0, 85, 1.0)
					Citizen.Wait(0)
				end
				Citizen.Wait(100)
				radio_wheel_active = false
			else
				DisableControlAction(0, 85, true) -- INPUT_VEH_RADIO_WHEEL
				SetVehicleRadioEnabled(veh, AUDIO.radio_masterswitch)
			end
			Citizen.Wait(0)
		else
			Citizen.Wait(200)
		end
	end
end)

----------------PARK KILL THREADS----------------
--Kill siren on Exit
Citizen.CreateThread(function()
	while park_kill or park_kill_masterswitch do
		while park_kill and player_is_emerg_driver and playerped ~= nil and veh ~= nil do
			if GetIsTaskActive(playerped, 2) then
				if not tone_main_reset_standby and state_lxsiren[veh] ~= nil and state_lxsiren[veh] ~= 0 then
					UTIL:SetToneByID('MAIN_MEM', state_lxsiren[veh])
				end
				SetLxSirenStateForVeh(veh, 0)
				SetPowercallStateForVeh(veh, 0)
				SetAirManuStateForVeh(veh, 0)
				HUD:SetItemState('siren', false)
				HUD:SetItemState('horn', false)
				QueueBroadcast()
				Citizen.Wait(1000)
			end
			Citizen.Wait(0)
		end
		Citizen.Wait(500)
	end
end)


------VEHICLE CHANGE DETECTION AND TRIGGER------
Citizen.CreateThread(function()
	Citizen.Wait(1000)
	while true do
		if player_is_emerg_driver and veh ~= nil then
			--Handles are reused by the game, so a different model with the same handle is a new vehicle as well.
			if last_veh ~= veh or last_veh_model ~= GetEntityModel(veh) then
				TriggerEvent('lvc:onVehicleChange')
			end
		end
		Citizen.Wait(250)
	end
end)

RegisterNetEvent('lvc:onVehicleChange')
AddEventHandler('lvc:onVehicleChange', function()
	last_veh = veh
	last_veh_model = GetEntityModel(veh)
	UTIL:UpdateApprovedTones(veh)
	UTIL:BuildToneOptions()
	STORAGE:ResetSettings()		--rebuilds default tone options, saved ones are applied by LoadSettings afterwards.
	STORAGE:LoadSettings()
	HUD:RefreshHudItemStates()
	QueueBroadcast()
	SetVehRadioStation(veh, 'OFF')
	Citizen.Wait(500)
	SetVehRadioStation(veh, 'OFF')
end)


--------------REGISTERED COMMANDS---------------
--Toggle Debug Mode
RegisterCommand('lvcdebug', function(source, args)
	debug_mode = not debug_mode
	HUD:ShowNotification(('~y~~h~Info:~h~ ~s~debug mode set to %s. See console.'):format(debug_mode), true)
	UTIL:Print(('^3LVC Info: debug mode set to %s temporarily. Debug_mode resets after resource restart unless set in fxmanifest. Make sure to run "refresh" to see fxmanifest changes.'):format(debug_mode), true)
	if debug_mode then
		PrintSirenStatus()
		TriggerEvent('lvc:onVehicleChange')
	end
end)

--Toggle LUX lock command
RegisterCommand('lvclock', function(source, args)
	if player_is_emerg_driver then
		key_lock = not key_lock
		AUDIO:Play('Key_Lock', AUDIO.lock_volume, true)
		HUD:SetItemState('lock', key_lock)
		--if HUD is visible do not show notification
		if not HUD:GetHudState() then
			if key_lock then
				HUD:ShowNotification('Siren Control Box: ~r~Locked', true)
			else
				HUD:ShowNotification('Siren Control Box: ~g~Unlocked', true)
			end
		end
	end
end)

RegisterKeyMapping('lvclock', 'LVC: Lock out controls', 'keyboard', lockout_default_hotkey)

------------------------------------------------
--Registers one key per siren POSITION (1-9), not per tone in the SIRENS table.
--Which tone is played is looked up in the vehicles SIREN_ASSIGNMENTS when the key is pressed.
function RegisterKeyMaps()
	for siren_num = 1, MAX_SIREN_KEYS do
		local command = '_lvc_siren_' .. siren_num
		RegisterCommand(command, function(source, args)
			ToggleSirenByNumber(siren_num)
		end)

		--CHANGE BELOW if you'd like to change which keys are used by default.
		local default_key = main_siren_set_register_keys_set_defaults and tostring(siren_num) or ''
		RegisterKeyMapping(command, 'LVC: Sirene ' .. siren_num, 'keyboard', default_key)
	end
end

--Toggles the vehicles nth siren. Position 1 in SIREN_ASSIGNMENTS is the airhorn, so siren n is at position n+1.
function ToggleSirenByNumber(siren_num)
	if not player_is_emerg_driver or key_lock or veh == nil or last_veh ~= veh or state_lxsiren[veh] == nil then
		return
	end
	if not IsVehicleSirenOn(veh) or IsPauseMenuActive() or UpdateOnscreenKeyboard() == 0 then
		return
	end

	local tone = UTIL:GetToneAtPos(siren_num + 1)
	if tone == nil or SIRENS[tone] == nil then		--vehicle has fewer sirens
		return
	end

	local tone_option = UTIL:GetToneOption(tone) or 1
	if tone_option ~= 1 and tone_option ~= 3 then
		return
	end

	--While the airhorn interrupts the main siren, change the tone that is resumed afterwards.
	local current_tone = state_lxsiren[veh]
	if actv_lxsrnmute_temp then
		current_tone = srntone_temp
	end

	local new_tone = tone
	if current_tone == tone then
		new_tone = 0
	end

	if new_tone ~= 0 then
		HUD:SetItemState('siren', true)
		AUDIO:Play('Upgrade', AUDIO.upgrade_volume)
	else
		if state_pwrcall[veh] == nil or state_pwrcall[veh] == 0 then
			HUD:SetItemState('siren', false)
		end
		AUDIO:Play('Downgrade', AUDIO.downgrade_volume)
	end

	if actv_lxsrnmute_temp then
		srntone_temp = new_tone
	else
		SetLxSirenStateForVeh(veh, new_tone)
	end
	AUDIO:ResetActivityTimer()
	QueueBroadcast()
end

--[[Adds the sound bank of every siren used in SIREN_ASSIGNMENTS, so selecting a siren there is sufficient.
	The bank has the same name as the soundset (Ref) of the siren.]]
local function GetToneAudioBank(tone)
	local ref = SIRENS[tone] and SIRENS[tone].Ref
	local name = type(ref) == 'string' and ref:upper():match('^(OISS_SSA_.+)_SOUNDSET$')
	return name and 'DLC_SERVERSIDEAUDIO\\' .. name or nil		--nil: sound of the base game
end

local function AddAssignedAudioBanks()
	SIREN_AUDIO_BANKS = SIREN_AUDIO_BANKS or { }
	local known = { }
	for _, bank in ipairs(SIREN_AUDIO_BANKS) do
		known[bank:upper()] = true
	end
	for _, tones in pairs(SIREN_ASSIGNMENTS) do
		for _, tone in ipairs(tones) do
			local bank = GetToneAudioBank(tone)
			if bank and not known[bank] then
				known[bank] = true
				table.insert(SIREN_AUDIO_BANKS, bank)
			end
		end
	end
end
AddAssignedAudioBanks()

--[[Plays tone on vehicle. The bank is requested every time, another resource may have released it.
	If it was not available the tone is started again as soon as it is, unless the siren was changed in the meantime.]]
local function PlayTone(veh, tone, sounds)
	local sound_id = GetSoundId()
	sounds[veh] = sound_id
	local bank = GetToneAudioBank(tone)
	local function IsLoaded()
		local loaded = bank == nil or RequestScriptAudioBank(bank, false)
		return loaded == true or loaded == 1
	end
	local function Play()
		PlaySoundFromEntity(sound_id, SIRENS[tone].String, veh, SIRENS[tone].Ref, 0, 0)
	end

	local loaded = IsLoaded()
	Play()
	if loaded then
		return
	end
	Citizen.CreateThread(function()
		local give_up_time = GetGameTimer() + 10000
		while GetGameTimer() < give_up_time do
			Citizen.Wait(100)
			if sounds[veh] ~= sound_id or not DoesEntityExist(veh) then
				return
			end
			if IsLoaded() then
				StopSound(sound_id)
				Play()
				return
			end
		end
	end)
end

--[[Requests all sound banks from SIRENS.lua which are not loaded yet, returns the names of the missing ones.]]
local loaded_banks = { }
function RequestAudioBanks()
	local missing = { }
	for _, bank in ipairs(SIREN_AUDIO_BANKS or { }) do
		if not loaded_banks[bank] then
			local loaded = RequestScriptAudioBank(bank, false)
			if loaded == true or loaded == 1 then
				loaded_banks[bank] = true
			else
				table.insert(missing, bank)
			end
		end
	end
	return missing
end

--First request directly on script load, banks load asynchronously so the request is repeated until all are available.
RequestAudioBanks()
Citizen.CreateThread(function()
	local warn_time = GetGameTimer() + 60000
	local warned = false
	while true do
		local missing = RequestAudioBanks()
		if #missing == 0 then
			warned = false
			warn_time = GetGameTimer() + 60000
			Citizen.Wait(1000)
		elseif GetGameTimer() < warn_time then
			Citizen.Wait(250)
		else
			if not warned then
				warned = true
				UTIL:Print(('^1LVC: %d sound banks are not available, sirens are silent. Is "Server-Sided-Sounds-and-Sirens" started? Missing: %s'):format(#missing, table.concat(missing, ', ')), true)
			end
			Citizen.Wait(5000)
		end
	end
end)

--Sound resource may have been (re)started after LVC, load the banks again.
AddEventHandler('onClientResourceStart', function(resource)
	if resource ~= GetCurrentResourceName() then
		loaded_banks = { }
	end
end)

--[[Prints everything required for a siren to be audible, used by /lvcdebug.]]
function PrintSirenStatus()
	local missing = RequestAudioBanks()
	UTIL:Print(('^3LVC Status: sound banks loaded: %d of %d %s'):format(#(SIREN_AUDIO_BANKS or { }) - #missing, #(SIREN_AUDIO_BANKS or { }), table.concat(missing, ', ')), true)
	if veh == nil or not DoesEntityExist(veh) then
		UTIL:Print('^3LVC Status: no vehicle', true)
		return
	end
	local _, profile_name = UTIL:GetProfileFromTable('SIRENS', SIREN_ASSIGNMENTS, veh)
	UTIL:Print(('^3LVC Status: entry in SIRENS.lua: "%s"'):format(tostring(profile_name)), true)
	UTIL:Print(('^3LVC Status: vehicle "%s" (spawn name "%s"), class %s, driver of emergency vehicle: %s, lights on: %s, locked: %s'):format(
		GetDisplayNameFromVehicleModel(GetEntityModel(veh)), tostring(GetEntityArchetypeName(veh)), tostring(GetVehicleClass(veh)), tostring(player_is_emerg_driver), tostring(IsVehicleSirenOn(veh)), tostring(key_lock)), true)
	for i = 2, UTIL:GetToneCount() do
		local tone = UTIL:GetToneAtPos(i)
		UTIL:Print(('^3LVC Status: key %d = %s (tone %d, option %s)'):format(i - 1, SIRENS[tone].Name, tone, tostring(UTIL:GetToneOption(tone))), true)
	end
end

--On resource start/restart
Citizen.CreateThread(function()
	Citizen.Wait(500)
	debug_mode = GetResourceMetadata(GetCurrentResourceName(), 'debug_mode', 0) == 'true'
	TriggerEvent('chat:addSuggestion', '/lvclock', 'Toggle Luxart Vehicle Control Keybinding Lockout.')
	SetNuiFocus( false )
	
	if SIREN_ASSIGNMENTS ~= nil then
		UTIL:FixOversizeKeys(SIREN_ASSIGNMENTS)
		UTIL:CheckSirenAssignments(MAX_SIREN_KEYS + 1)
		RegisterKeyMaps()
		STORAGE:SetBackupTable()
	end
	
	local resourceName = string.lower( GetCurrentResourceName() )
	SendNUIMessage( { _type = 'setResourceName', name = resourceName } )
end)

--On resource stop, stop all sounds otherwise they would play until the player reconnects.
AddEventHandler('onResourceStop', function(resource)
	if resource ~= GetCurrentResourceName() then
		return
	end
	for _, sounds in ipairs({ snd_lxsiren, snd_pwrcall, snd_airmanu }) do
		for _, sound_id in pairs(sounds) do
			StopSound(sound_id)
			ReleaseSoundId(sound_id)
		end
	end
	SetNuiFocus(false, false)
end)

------------------------------------------------
-------------------FUNCTIONS--------------------
------------------------------------------------
---------------------------------------------------------------------
function CleanupSounds()
	local now = GetGameTimer()
	if now - last_sndclean_time > delay_sndclean then
		last_sndclean_time = now
		for k, v in pairs(state_lxsiren) do
			if v > 0 then
				if not DoesEntityExist(k) or IsEntityDead(k) or IsAbandonedWithoutLights(k) then
					if snd_lxsiren[k] ~= nil then
						StopSound(snd_lxsiren[k])
						ReleaseSoundId(snd_lxsiren[k])
						snd_lxsiren[k] = nil
						state_lxsiren[k] = nil
					end
				end
			end
		end
		for k, v in pairs(state_pwrcall) do
			if v > 0 then
				if not DoesEntityExist(k) or IsEntityDead(k) or IsAbandonedWithoutLights(k) then
					if snd_pwrcall[k] ~= nil then
						StopSound(snd_pwrcall[k])
						ReleaseSoundId(snd_pwrcall[k])
						snd_pwrcall[k] = nil
						state_pwrcall[k] = nil
					end
				end
			end
		end
		for k, v in pairs(state_airmanu) do
			if v > 0 then
				if not DoesEntityExist(k) or IsEntityDead(k) or IsVehicleSeatFree(k, -1) then
					if snd_airmanu[k] ~= nil then
						StopSound(snd_airmanu[k])
						ReleaseSoundId(snd_airmanu[k])
						snd_airmanu[k] = nil
						state_airmanu[k] = nil
					end
				end
			end
		end
	end
end

--Sirens only run while the lights are on. True if nobody is driving and the lights were turned off.
function IsAbandonedWithoutLights(veh)
	return IsVehicleSeatFree(veh, -1) and not IsVehicleSirenOn(veh)
end

---------------------------------------------------------------------
--[[Vehicle states are sent to other players on the next frame.]]
function QueueBroadcast()
	bcast_pending = true
end

--[[Stops airhorn / manual tone and resumes the main siren if it was interrupted by the airhorn.]]
function ReleaseHornAndManu(veh)
	if actv_horn or actv_manu then
		actv_horn = false
		actv_manu = false
		HUD:SetItemState('horn', false)
		HUD:SetItemState('siren', state_lxsiren[veh] ~= nil and state_lxsiren[veh] > 0 or actv_lxsrnmute_temp)
	end
	if state_airmanu[veh] ~= nil and state_airmanu[veh] ~= 0 then
		SetAirManuStateForVeh(veh, 0)
		if state_airmanu[veh] == 0 then		--unchanged if vehicle is destroyed, handled by CleanupSounds
			QueueBroadcast()
		end
	end
	if actv_lxsrnmute_temp then
		actv_lxsrnmute_temp = false
		if srntone_temp > 0 and IsVehicleSirenOn(veh) then
			SetLxSirenStateForVeh(veh, srntone_temp)
			QueueBroadcast()
		end
	end
end
---------------------------------------------------------------------
function TogIndicStateForVeh(veh, newstate)
	if DoesEntityExist(veh) and not IsEntityDead(veh) then
		if newstate == ind_state_o then
			SetVehicleIndicatorLights(veh, 0, false) -- R
			SetVehicleIndicatorLights(veh, 1, false) -- L
		elseif newstate == ind_state_l then
			SetVehicleIndicatorLights(veh, 0, false) -- R
			SetVehicleIndicatorLights(veh, 1, true) -- L
		elseif newstate == ind_state_r then
			SetVehicleIndicatorLights(veh, 0, true) -- R
			SetVehicleIndicatorLights(veh, 1, false) -- L
		elseif newstate == ind_state_h then
			SetVehicleIndicatorLights(veh, 0, true) -- R
			SetVehicleIndicatorLights(veh, 1, true) -- L
		end
		state_indic[veh] = newstate
	end
end

---------------------------------------------------------------------
function TogMuteDfltSrnForVeh(veh, toggle)
	if DoesEntityExist(veh) and not IsEntityDead(veh) then
		DisableVehicleImpactExplosionActivation(veh, toggle)
	end
end

---------------------------------------------------------------------
--Verifies a state is either 0 (off) or an existing tone, states of other players are received via network.
function IsValidTone(tone)
	return tone == 0 or (tone ~= nil and SIRENS[tone] ~= nil)
end

---------------------------------------------------------------------
function SetLxSirenStateForVeh(veh, newstate)
	if DoesEntityExist(veh) and not IsEntityDead(veh) then
		if newstate ~= state_lxsiren[veh] and IsValidTone(newstate) then

			if snd_lxsiren[veh] ~= nil then
				StopSound(snd_lxsiren[veh])
				ReleaseSoundId(snd_lxsiren[veh])
				snd_lxsiren[veh] = nil
			end
			if newstate ~= 0 then
				PlayTone(veh, newstate, snd_lxsiren)
				TogMuteDfltSrnForVeh(veh, true)
			end
			state_lxsiren[veh] = newstate
		end
	end
end

---------------------------------------------------------------------
function SetPowercallStateForVeh(veh, newstate)
	if DoesEntityExist(veh) and not IsEntityDead(veh) then
		if newstate ~= state_pwrcall[veh] and IsValidTone(newstate) then
			if snd_pwrcall[veh] ~= nil then
				StopSound(snd_pwrcall[veh])
				ReleaseSoundId(snd_pwrcall[veh])
				snd_pwrcall[veh] = nil
			end
			if newstate ~= 0 then
				PlayTone(veh, newstate, snd_pwrcall)
			end
			state_pwrcall[veh] = newstate
		end
	end
end

---------------------------------------------------------------------
function SetAirManuStateForVeh(veh, newstate)
	if DoesEntityExist(veh) and not IsEntityDead(veh) then
		if newstate ~= state_airmanu[veh] and IsValidTone(newstate) then
			if snd_airmanu[veh] ~= nil then
				StopSound(snd_airmanu[veh])
				ReleaseSoundId(snd_airmanu[veh])
				snd_airmanu[veh] = nil
			end
			if newstate ~= 0 then
				PlayTone(veh, newstate, snd_airmanu)
			end
			state_airmanu[veh] = newstate
		end
	end
end

------------------------------------------------
----------------EVENT HANDLERS------------------
------------------------------------------------
RegisterNetEvent('lvc:TogIndicState_c')
AddEventHandler('lvc:TogIndicState_c', function(sender, newstate)
	local player_s = GetPlayerFromServerId(sender)
	local ped_s = GetPlayerPed(player_s)
	if DoesEntityExist(ped_s) and not IsEntityDead(ped_s) then
		if ped_s ~= GetPlayerPed(-1) then
			if IsPedInAnyVehicle(ped_s, false) then
				local veh = GetVehiclePedIsUsing(ped_s)
				TogIndicStateForVeh(veh, newstate)
			end
		end
	end
end)

---------------------------------------------------------------------
RegisterNetEvent('lvc:TogDfltSrnMuted_c')
AddEventHandler('lvc:TogDfltSrnMuted_c', function(sender, toggle)
	local player_s = GetPlayerFromServerId(sender)
	local ped_s = GetPlayerPed(player_s)
	if DoesEntityExist(ped_s) and not IsEntityDead(ped_s) then
		if ped_s ~= GetPlayerPed(-1) then
			if IsPedInAnyVehicle(ped_s, false) then
				local veh = GetVehiclePedIsUsing(ped_s)
				TogMuteDfltSrnForVeh(veh, toggle)
			end
		end
	end
end)

---------------------------------------------------------------------
RegisterNetEvent('lvc:SetLxSirenState_c')
AddEventHandler('lvc:SetLxSirenState_c', function(sender, newstate)
	local player_s = GetPlayerFromServerId(sender)
	local ped_s = GetPlayerPed(player_s)
	if DoesEntityExist(ped_s) and not IsEntityDead(ped_s) then
		if ped_s ~= GetPlayerPed(-1) then
			if IsPedInAnyVehicle(ped_s, false) then
				local veh = GetVehiclePedIsUsing(ped_s)
				SetLxSirenStateForVeh(veh, newstate)
			end
		end
	end
end)

---------------------------------------------------------------------
RegisterNetEvent('lvc:SetPwrcallState_c')
AddEventHandler('lvc:SetPwrcallState_c', function(sender, newstate)
	local player_s = GetPlayerFromServerId(sender)
	local ped_s = GetPlayerPed(player_s)
	if DoesEntityExist(ped_s) and not IsEntityDead(ped_s) then
		if ped_s ~= GetPlayerPed(-1) then
			if IsPedInAnyVehicle(ped_s, false) then
				local veh = GetVehiclePedIsUsing(ped_s)
				SetPowercallStateForVeh(veh, newstate)
			end
		end
	end
end)

---------------------------------------------------------------------
RegisterNetEvent('lvc:SetAirManuState_c')
AddEventHandler('lvc:SetAirManuState_c', function(sender, newstate)
	local player_s = GetPlayerFromServerId(sender)
	local ped_s = GetPlayerPed(player_s)
	if DoesEntityExist(ped_s) and not IsEntityDead(ped_s) then
		if ped_s ~= GetPlayerPed(-1) then
			if IsPedInAnyVehicle(ped_s, false) then
				local veh = GetVehiclePedIsUsing(ped_s)
				SetAirManuStateForVeh(veh, newstate)
			end
		end
	end
end)


---------------------------------------------------------------------
Citizen.CreateThread(function()
	while true do
		CleanupSounds()
		DistantCopCarSirens(false)

		local is_driver = veh ~= nil and playerped ~= nil and GetPedInVehicleSeat(veh, -1) == playerped
		--	LEFT / CHANGED VEHICLE: do not leave airhorn or manual tone stuck
		if last_driven_veh ~= nil and (not is_driver or last_driven_veh ~= veh) then
			ReleaseHornAndManu(last_driven_veh)
			hazard_press_time = nil
			last_driven_veh = nil
		end

		----- IS IN VEHICLE -----
		if is_driver then
			last_driven_veh = veh
			if state_indic[veh] == nil then
				state_indic[veh] = ind_state_o
			end

			-- INDIC AUTO CONTROL
			if actv_ind_timer == true then
				if state_indic[veh] == ind_state_l or state_indic[veh] == ind_state_r then
					if GetEntitySpeed(veh) < 6 then
						last_ind_time = GetGameTimer()
					else
						if GetGameTimer() - last_ind_time > delay_ind_timer then
							actv_ind_timer = false
							state_indic[veh] = ind_state_o
							TogIndicStateForVeh(veh, state_indic[veh])
							QueueBroadcast()
						end
					end
				end
			end


			--- IS EMERG VEHICLE ---
			if UTIL:IsEmergencyVehicle(veh) then
				state_lights = IsVehicleSirenOn(veh)

				--- SET INIT TABLE VALUES ---
				if state_lxsiren[veh] == nil then
					state_lxsiren[veh] = 0
				end
				if state_pwrcall[veh] == nil then
					state_pwrcall[veh] = 0
				end
				if state_airmanu[veh] == nil then
					state_airmanu[veh] = 0
				end
				TogMuteDfltSrnForVeh(veh, true)
				dsrn_mute = true

				--	TONES ARE ASSIGNED IN lvc:onVehicleChange, CONTROLS ARE NOT AVAILABLE BEFORE THAT
				local tones_ready = last_veh == veh and UTIL:GetToneCount() > 0
				if not tones_ready or UpdateOnscreenKeyboard() == 0 or IsEntityDead(veh) then
					ReleaseHornAndManu(veh)
				else
					--- IF LIGHTS ARE OFF TURN OFF SIREN ---
					if not state_lights and state_lxsiren[veh] > 0 then
						--	SAVE TONE BEFORE TURNING OFF
						if not tone_main_reset_standby then
							UTIL:SetToneByID('MAIN_MEM', state_lxsiren[veh])
						end
						SetLxSirenStateForVeh(veh, 0)
						QueueBroadcast()
					end
					if not state_lights and state_pwrcall[veh] > 0 then
						SetPowercallStateForVeh(veh, 0)
						QueueBroadcast()
					end

					----- CONTROLS -----
					if not IsPauseMenuActive() then
						if not key_lock and not radio_wheel_active then
							------ TOG DFLT SRN LIGHTS ------
							if IsDisabledControlJustReleased(0, 85) then
								if state_lights then
									AUDIO:Play('Off', AUDIO.off_volume)
									--	SET NUI IMAGES
									HUD:SetItemState('switch', false)
									HUD:SetItemState('siren', false)
									--	TURN OFF SIRENS (R* LIGHTS)
									SetVehicleSiren(veh, false)
									if trailer ~= nil and trailer ~= 0 then
										SetVehicleSiren(trailer, false)
									end

								else
									AUDIO:Play('On', AUDIO.on_volume) -- On
									--	SET NUI IMAGES
									HUD:SetItemState('switch', true)
									--	TURN OFF SIRENS (R* LIGHTS)
									SetVehicleSiren(veh, true)
									if trailer ~= nil and trailer ~= 0 then
										SetVehicleSiren(trailer, true)
									end
								end
								AUDIO:ResetActivityTimer()
								QueueBroadcast()
							------ TOG LX SIREN ------
							elseif IsDisabledControlJustReleased(0, 19) then
								if actv_lxsrnmute_temp and srntone_temp > 0 then
									--	SIREN IS ON BUT INTERRUPTED BY AIRHORN, DO NOT RESUME
									AUDIO:Play('Downgrade', AUDIO.downgrade_volume)
									if state_pwrcall[veh] == 0 then
										HUD:SetItemState('siren', false)
									end
									if not tone_main_reset_standby then
										UTIL:SetToneByID('MAIN_MEM', srntone_temp)
									end
									srntone_temp = 0
								elseif state_lxsiren[veh] == 0 and not actv_lxsrnmute_temp then
									if state_lights then
										local new_tone = nil
										AUDIO:Play('Upgrade', AUDIO.upgrade_volume)
										HUD:SetItemState('siren', true)
										if not tone_main_reset_standby then
											--	GET THE SAVED TONE VERIFY IT IS APPROVED, AND NOT DISABLED / BUTTON ONLY
											local tone_mem_id = UTIL:GetToneID('MAIN_MEM')
											local option = UTIL:GetToneOption(tone_mem_id)
											if UTIL:IsApprovedTone(tone_mem_id) and option ~= 3 and option ~= 4 then
												SetLxSirenStateForVeh(veh, tone_mem_id)
											else
												new_tone = UTIL:GetNextSirenTone(tone_mem_id, veh, true)
												UTIL:SetToneByID('MAIN_MEM', new_tone)
												SetLxSirenStateForVeh(veh, new_tone)
											end

										else
											local cur_tone = UTIL:GetToneAtPos(2)
											local option = UTIL:GetToneOption(cur_tone)
											if option == 3 or option == 4 then
												new_tone = UTIL:GetNextSirenTone(cur_tone, veh, true)
											else
												new_tone = UTIL:GetToneAtPos(2)
											end
											SetLxSirenStateForVeh(veh, new_tone)
										end
									end
								elseif state_lxsiren[veh] > 0 then
									AUDIO:Play('Downgrade', AUDIO.downgrade_volume)
									-- ONLY CHANGE NUI STATE IF PWRCALL IS OFF AS WELL
									if state_pwrcall[veh] == 0 then
										HUD:SetItemState('siren', false)
									end
									if not tone_main_reset_standby then
										UTIL:SetToneByID('MAIN_MEM', state_lxsiren[veh])
									end
									SetLxSirenStateForVeh(veh, 0)
								end
								AUDIO:ResetActivityTimer()
								QueueBroadcast()
							-- POWERCALL
							elseif IsDisabledControlJustReleased(0, 172) and not IsMenuOpen() then
								if state_pwrcall[veh] == 0 then
									if state_lights then
										AUDIO:Play('Upgrade', AUDIO.upgrade_volume)
										HUD:SetItemState('siren', true)
										SetPowercallStateForVeh(veh, UTIL:GetToneID('AUX'))
										QueueBroadcast()
									end
								else
									AUDIO:Play('Downgrade', AUDIO.downgrade_volume)
									if state_lxsiren[veh] == 0 then
										HUD:SetItemState('siren', false)
									end
									SetPowercallStateForVeh(veh, 0)
								end
								AUDIO:ResetActivityTimer()
								QueueBroadcast()
							end
							-- CYCLE LX SRN TONES
							if state_lxsiren[veh] > 0 then
								if IsDisabledControlJustReleased(0, 80) then
									if not horn_on_cycle then
										AUDIO:Play('Upgrade', AUDIO.upgrade_volume)
									end
									HUD:SetItemState('horn', false)
									SetLxSirenStateForVeh(veh, UTIL:GetNextSirenTone(state_lxsiren[veh], veh, true))
									QueueBroadcast()
								elseif IsDisabledControlPressed(0, 80) then
									HUD:SetItemState('horn', true)
								end
							end

							-- MANU
							if state_lxsiren[veh] < 1 then
								if IsDisabledControlPressed(0, 80) then
									AUDIO:ResetActivityTimer()
									actv_manu = true
									HUD:SetItemState('siren', true)
								else
									if actv_manu then
										HUD:SetItemState('siren', false)
									end
									actv_manu = false
								end
							else
								if actv_manu then
									HUD:SetItemState('siren', false)
								end
								actv_manu = false
							end

							-- HORN
							if IsDisabledControlPressed(0, 86) then
								if actv_manu or airhorn_behavior == 4 or (airhorn_behavior == 2 and state_lights) or (airhorn_behavior == 3 and (state_lxsiren[veh] > 0 or state_pwrcall[veh] > 0)) then
									actv_horn = true
								elseif not actv_horn and not actv_manu then
									StartVehicleHorn(veh, 1, 0 , false)
								end
								AUDIO:ResetActivityTimer()
								HUD:SetItemState('horn', true)
							else
								if actv_horn then
									HUD:SetItemState('horn', false)
								end
								actv_horn = false
							end


							--AIRHORN AND MANU BUTTON SFX
							if AUDIO.airhorn_button_SFX and (airhorn_behavior == 4 or (airhorn_behavior == 2 and state_lights) or (airhorn_behavior == 3 and (state_lxsiren[veh] > 0 or state_pwrcall[veh] > 0))) then
								if IsDisabledControlJustPressed(0, 86) then
									AUDIO:Play('Press', AUDIO.upgrade_volume)
								end
								if IsDisabledControlJustReleased(0, 86) then
									AUDIO:Play('Release', AUDIO.upgrade_volume)
								end
							end
							if AUDIO.manu_button_SFX and state_lxsiren[veh] == 0 then
								if IsDisabledControlJustPressed(0, 80) then
									AUDIO:Play('Press', AUDIO.upgrade_volume)
								end
								if IsDisabledControlJustReleased(0, 80) then
									AUDIO:Play('Release', AUDIO.upgrade_volume)
								end
							end
						elseif not radio_wheel_active then
							if (IsDisabledControlJustReleased(0, 86) or
								IsDisabledControlJustReleased(0, 172) or
								IsDisabledControlJustReleased(0, 19) or
								IsDisabledControlJustReleased(0, 85)) then
									if locked_press_count % reminder_rate == 0 then
										AUDIO:Play('Locked_Press', AUDIO.lock_reminder_volume, true) -- lock reminder
										HUD:ShowNotification('~y~~h~Reminder:~h~ ~s~Your siren control box is ~r~locked~s~.', true)
									end
									locked_press_count = locked_press_count + 1
							end
						end
					end

					--	KEY RELEASE IS NOT DETECTED IN THESE CASES, OTHERWISE THE HORN WOULD GET STUCK
					if IsPauseMenuActive() or key_lock or radio_wheel_active or GetIsTaskActive(playerped, 2) then
						ReleaseHornAndManu(veh)
					end

					---- ADJUST HORN / MANU STATE ----
					local hmanu_state_new = 0
					if actv_horn == true and actv_manu == false then
						hmanu_state_new = UTIL:GetToneID('ARHRN')
					elseif actv_horn == false and actv_manu == true then
						hmanu_state_new = UTIL:GetToneID('PMANU')
					elseif actv_horn == true and actv_manu == true then
						hmanu_state_new = UTIL:GetToneID('SMANU')
					end
					if tone_airhorn_intrp then
						if hmanu_state_new == UTIL:GetToneID('ARHRN') then
							if state_lxsiren[veh] > 0 and actv_lxsrnmute_temp == false then
								srntone_temp = state_lxsiren[veh]
								SetLxSirenStateForVeh(veh, 0)
								actv_lxsrnmute_temp = true
							end
						else
							if actv_lxsrnmute_temp == true then
								if state_lights then
									SetLxSirenStateForVeh(veh, srntone_temp)
								end
								actv_lxsrnmute_temp = false
							end
						end
					end

					if state_airmanu[veh] ~= hmanu_state_new then
						SetAirManuStateForVeh(veh, hmanu_state_new)
						QueueBroadcast()
					end
				end
			else
				-- DISABLE SIREN AUDIO FOR ALL VEHICLES NOT VC_EMERGENCY (VEHICLES.META)
				TogMuteDfltSrnForVeh(veh, true)
			end

			--- IS ANY LAND VEHICLE ---
			if GetVehicleClass(veh) ~= 14 and GetVehicleClass(veh) ~= 15 and GetVehicleClass(veh) ~= 16 and GetVehicleClass(veh) ~= 21 then
				----- CONTROLS -----
				if not IsPauseMenuActive() then
					-- IND L
					if IsDisabledControlJustReleased(0, left_signal_key) then -- INPUT_VEH_PREV_RADIO_TRACK
						local cstate = state_indic[veh]
						if cstate == ind_state_l then
							state_indic[veh] = ind_state_o
							actv_ind_timer = false
						else
							state_indic[veh] = ind_state_l
							actv_ind_timer = true
						end
						TogIndicStateForVeh(veh, state_indic[veh])
						last_ind_time = GetGameTimer()
						QueueBroadcast()
					-- IND R
					elseif IsDisabledControlJustReleased(0, right_signal_key) then -- INPUT_VEH_NEXT_RADIO_TRACK
						local cstate = state_indic[veh]
						if cstate == ind_state_r then
							state_indic[veh] = ind_state_o
							actv_ind_timer = false
						else
							state_indic[veh] = ind_state_r
							actv_ind_timer = true
						end
						TogIndicStateForVeh(veh, state_indic[veh])
						last_ind_time = GetGameTimer()
						QueueBroadcast()
					end

					-- IND H (hold to toggle, must not block this thread as siren controls are handled here as well)
					if IsControlPressed(0, hazard_key) and GetLastInputMethod(0) then -- INPUT_FRONTEND_CANCEL / Backspace, last input was with kb
						if hazard_press_time == nil then
							hazard_press_time = GetGameTimer()
							hazard_handled = false
						elseif not hazard_handled and GetGameTimer() - hazard_press_time >= hazard_hold_duration then
							hazard_handled = true
							if state_indic[veh] == ind_state_h then
								state_indic[veh] = ind_state_o
								AUDIO:Play('Hazards_Off', AUDIO.hazards_volume, true) -- Hazards Off
							else
								state_indic[veh] = ind_state_h
								AUDIO:Play('Hazards_On', AUDIO.hazards_volume, true) -- Hazards On
							end
							TogIndicStateForVeh(veh, state_indic[veh])
							actv_ind_timer = false
							QueueBroadcast()
						end
					else
						hazard_press_time = nil
					end
				else
					hazard_press_time = nil
				end


				----- AUTO BROADCAST VEH STATES -----
				local is_emerg = UTIL:IsEmergencyVehicle(veh)
				local is_active = state_indic[veh] ~= ind_state_o or (is_emerg and (state_lights or state_lxsiren[veh] > 0 or state_pwrcall[veh] > 0 or state_airmanu[veh] > 0))
				local since_bcast = GetGameTimer() - last_bcast_time
				if bcast_pending or (is_active and since_bcast > delay_bcast_active) or (is_emerg and since_bcast > delay_bcast_idle) then
					bcast_pending = false
					last_bcast_time = GetGameTimer()
					--- IS EMERG VEHICLE ---
					if is_emerg then
						TriggerServerEvent('lvc:TogDfltSrnMuted_s', dsrn_mute)
						TriggerServerEvent('lvc:SetLxSirenState_s', state_lxsiren[veh])
						TriggerServerEvent('lvc:SetPwrcallState_s', state_pwrcall[veh])
						TriggerServerEvent('lvc:SetAirManuState_s', state_airmanu[veh])
					end
					--- IS ANY OTHER VEHICLE ---
					TriggerServerEvent('lvc:TogIndicState_s', state_indic[veh])
				end
			end
			Citizen.Wait(0)
		else
			Citizen.Wait(200)
		end
	end
end)
