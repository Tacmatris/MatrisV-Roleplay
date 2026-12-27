--[[
---------------------------------------------------
LUXART VEHICLE CONTROL V3 (FOR FIVEM)
---------------------------------------------------
Coded by Lt.Caine
ELS Clicks by Faction
Additional Modification by TrevorBarns
---------------------------------------------------
FILE: cl_utils.lua
PURPOSE: Utilities for siren assignments and tables
		 and other common functions.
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
UTIL = { }

local approved_tones = { }
local tone_options = { }
local tone_table_names_ids = { }
local profile = nil
local tone_main_mem_id = nil
local tone_PMANU_id = nil
local tone_SMANU_id = nil
local tone_AUX_id = nil
local tone_ARHRN_id = nil

---------------------------------------------------------------------
--[[Index of SIREN_ASSIGNMENTS by vehicle model (spawn name) and by lowercase name. Built directly on load, before names are shortened.
	The spawn name is unique, <gameName> is often written differently or copied from another vehicle.]]
local sirens_by_model = { }
local sirens_by_name = { }
local function ModelHash(hash)
	return hash % 4294967296		--natives return signed and unsigned hashes
end
for name, _ in pairs(SIREN_ASSIGNMENTS or { }) do
	if name ~= 'DEFAULT' then
		sirens_by_model[ModelHash(GetHashKey(name))] = name
		sirens_by_name[name:lower()] = name
		if #name > 11 and sirens_by_name[name:sub(1, 11):lower()] == nil then
			sirens_by_name[name:sub(1, 11):lower()] = name
		end
	end
end

--[[Returns name of the vehicles entry in SIREN_ASSIGNMENTS: 1. spawn name, 2. exact <gameName>, 3. <gameName> ignoring case.]]
local function FindSirenProfile(veh, veh_name)
	local name = sirens_by_model[ModelHash(GetEntityModel(veh))]
	if name == nil and SIREN_ASSIGNMENTS[veh_name] == nil then
		name = sirens_by_name[veh_name:lower()]
	end
	if name ~= nil and SIREN_ASSIGNMENTS[name] == nil then
		name = name:sub(1, 11)			--shortened by FixOversizeKeys
	end
	return name or veh_name
end

--[[True for class 18 (emergency) and for every vehicle listed in SIREN_ASSIGNMENTS by its spawn name.]]
function UTIL:IsEmergencyVehicle(veh)
	return GetVehicleClass(veh) == 18 or sirens_by_model[ModelHash(GetEntityModel(veh))] ~= nil
end

---------------------------------------------------------------------
--[[Return sub-table for sirens or plugin settings tables, given veh, and name of whatever setting.]]
function UTIL:GetProfileFromTable(print_name, tbl, veh)
	local veh_name = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
	local lead_and_trail_wildcard = veh_name:gsub('%d+', '#')
	local lead = veh_name:match('%d*%a+') or ''
	local trail = veh_name:sub(#lead + 1):gsub('%d+', '#')
	local trail_only_wildcard = string.format('%s%s', lead, trail)
	
	local profile_table, profile
	if tbl ~= nil then
		if tbl == SIREN_ASSIGNMENTS then
			veh_name = FindSirenProfile(veh, veh_name)
		end
		if tbl[veh_name] ~= nil then							--Does profile exist as outlined in vehicle.meta
			profile_table = tbl[veh_name]
			profile = veh_name
			UTIL:Print(('^4LVC(%s) ^5%s: ^7profile %s found for %s.'):format(STORAGE:GetCurrentVersion(), print_name, profile, veh_name))
		elseif tbl[trail_only_wildcard] ~= nil then				--Does profile exist using # as wildcard for any trailing digits.
			profile_table = tbl[trail_only_wildcard]
			profile = trail_only_wildcard
			UTIL:Print(('^4LVC(%s) ^5%s: ^7profile %s found for %s.'):format(STORAGE:GetCurrentVersion(), print_name, profile, veh_name))
		elseif tbl[lead_and_trail_wildcard] ~= nil then			--Does profile exist using # as wildcard for any digits.
			profile_table = tbl[lead_and_trail_wildcard]
			profile = lead_and_trail_wildcard
			UTIL:Print(('^4LVC(%s) ^5%s: ^7profile %s found for %s.'):format(STORAGE:GetCurrentVersion(), print_name, profile, veh_name))			
		else
			if tbl['DEFAULT'] ~= nil then
				profile_table = tbl['DEFAULT']
				profile = 'DEFAULT'
				UTIL:Print(('^4LVC(%s) ^5%s: ^7using default profile for %s.'):format(STORAGE:GetCurrentVersion(), print_name, veh_name))
				if print_name == 'SIRENS' then
					HUD:ShowNotification(('~b~LVC~s~: Using ~b~DEFAULT~s~ profile for \'~o~ %s ~s~\'.'):format(veh_name))
				end
 			else
				profile_table = { }
				profile = false
				UTIL:Print(('^3LVC(%s) WARNING: "DEFAULT" table missing from %s table. Using empty table for %s.'):format(STORAGE:GetCurrentVersion(), print_name, veh_name), true)
			end
		end
	else
		profile_table = { }
		profile = false
		HUD:ShowNotification(('~b~~h~LVC~h~ ~r~ERROR: %s attempted to get profile from nil table. See console.'):format(print_name), true)
		UTIL:Print(('^1LVC(%s) ERROR: %s attempted to get profile from nil table. This is typically caused by an invalid character or missing { } brace in SIRENS.lua. (https://git.io/JDVhK)'):format(STORAGE:GetCurrentVersion(), print_name), true)
	end
		
	return profile_table, profile
end

---------------------------------------------------------------------
--[[Shorten oversized <gameName> strings in SIREN_ASSIGNMENTS (SIRENS.LUA).
    GTA only allows 11 characters. So to reduce confusion we'll shorten it if the user does not.]]
function UTIL:FixOversizeKeys(TABLE)
	--Collect first, adding keys to a table while iterating over it is undefined behavior in Lua.
	local oversized = { }
	for name, _ in pairs(TABLE) do
		if string.len(name) > 11 then
			table.insert(oversized, name)
		end
	end
	table.sort(oversized)

	for _, name in ipairs(oversized) do
		local shortened_gameName = string.sub(name, 1, 11)
		if TABLE[shortened_gameName] == nil then
			TABLE[shortened_gameName] = TABLE[name]
			TABLE[name] = nil
		end
	end
end

---------------------------------------------------------------------
--[[Verifies SIREN_ASSIGNMENTS once on start, removes tones that do not exist and cuts off everything above max_tones.]]
function UTIL:CheckSirenAssignments(max_tones)
	for name, tones in pairs(SIREN_ASSIGNMENTS) do
		for i = #tones, 1, -1 do
			if SIRENS[tones[i]] == nil then
				UTIL:Print(('^3LVC Warning: SIRENS.lua: "%s" uses tone %s which does not exist.'):format(name, tostring(tones[i])), true)
				table.remove(tones, i)
			end
		end
		if #tones > max_tones then
			UTIL:Print(('^3LVC Warning: SIRENS.lua: "%s" has %d tones, only airhorn + %d sirens are supported.'):format(name, #tones, max_tones - 1), true)
			for i = #tones, max_tones + 1, -1 do
				table.remove(tones, i)
			end
		end
	end
end

---------------------------------------------------------------------
--[[Sets profile name and approved_tones table a copy of SIREN_ASSIGNMENTS for this vehicle]]
function UTIL:UpdateApprovedTones(veh)
	approved_tones, profile = UTIL:GetProfileFromTable('SIRENS', SIREN_ASSIGNMENTS, veh)
	if profile then
		if not UTIL:IsApprovedTone('MAIN_MEM') then
			UTIL:SetToneByPos('MAIN_MEM', 2)
		end
		if not UTIL:IsApprovedTone('PMANU') then
			UTIL:SetToneByPos('PMANU', 2)
		end
		if not UTIL:IsApprovedTone('SMANU') then
			UTIL:SetToneByPos('SMANU', 3)
		end
		if not UTIL:IsApprovedTone('AUX') then
			UTIL:SetToneByPos('AUX', 2)
		end
		if not UTIL:IsApprovedTone('ARHRN') then
			UTIL:SetToneByPos('ARHRN', 1)
		end
	end
end

--[[Getter for approved_tones table, used in RageUI]]
function UTIL:GetApprovedTonesTable()
	if #approved_tones == 0 and veh ~= nil then
		UTIL:UpdateApprovedTones(veh)
	end
	return approved_tones
end
---------------------------------------------------------------------
--[[Builds a table that we store tone_options in (disabled, button & cycle, cycle only, button only).
    Users can set default option of siren by using optional index .Option in SIREN_ASSIGNMENTS table in SIRENS.LUA]]
function UTIL:BuildToneOptions()
	local temp_array = { }
	local option
	for i, id in pairs(approved_tones) do
		if SIRENS[id] ~= nil then
			option = SIRENS[id].Option or 1
			temp_array[id] = option
		else
			HUD:ShowNotification('~b~LVC ~r~Error 204:~s~ tone does not exist. See console.', false)
			UTIL:Print(('^1LVC(%s) Error: approved tone "%d" does not exist. Verify all approved tones exist in SIRENS table.'):format(STORAGE:GetCurrentVersion(), id))
		end
	end
	tone_options = temp_array
end

--Setter for single tone_option
function UTIL:SetToneOption(tone_id, option)
	tone_options[tone_id] = option
end

--Getter for single tone_option
function UTIL:GetToneOption(tone_id)
	return tone_options[tone_id]
end

--Getter for tone_options table (used for saving)
function UTIL:GetToneOptionsTable()
	return tone_options
end
---------------------------------------------------------------------
--[[RageUI requires a specific table layout, this builds it according to SIREN_ASSIGNMENTS > approved_tones.]]
function UTIL:GetApprovedTonesTableNameAndID()
	local temp_array = { }
	for i, tone_id in pairs(approved_tones) do
		if i ~= 1 then
			table.insert(temp_array, { Name = SIRENS[tone_id].Name, Value = tone_id } )
		end
	end
	return temp_array
end

---------------------------------------------------------------------
--[[Getter for tone id by passing string abbreviation (MAIN_MEM, PMANU, etc.)]]
function UTIL:GetToneID(tone_string)
	if tone_string == 'MAIN_MEM' then
		return tone_main_mem_id
	elseif tone_string == 'PMANU' then
		return tone_PMANU_id
	elseif tone_string == 'SMANU' then
		return tone_SMANU_id
	elseif tone_string == 'AUX' then
		return tone_AUX_id
	elseif tone_string == 'ARHRN' then
		return tone_ARHRN_id
	end
end

--[[Setter for ToneID by passing string abbreviation of tone (MAIN_MEM, PMANU, etc.) and position of desired tone in approved_tones.]]
function UTIL:SetToneByPos(tone_string, pos)
	if profile then
		if approved_tones[pos] ~= nil then
			if tone_string == 'MAIN_MEM' then
				tone_main_mem_id = approved_tones[pos]
			elseif tone_string == 'PMANU' then
				tone_PMANU_id = approved_tones[pos]
			elseif tone_string == 'SMANU' then
				tone_SMANU_id = approved_tones[pos]
			elseif tone_string == 'AUX' then
				tone_AUX_id = approved_tones[pos]
			elseif tone_string == 'ARHRN' then
				tone_ARHRN_id = approved_tones[pos]
			end
		else
			HUD:ShowNotification('~b~LVC ~y~Warning 403:~s~ too little sirens assigned.', false)
			UTIL:Print(('^3LVC(%s) Warning 403: too little sirens assigned. Minimum 3 tones required. (UTIL:SetToneByPos(%s, %s)'):format(STORAGE:GetCurrentVersion(), tone_string, pos), true)
		end
	else
		HUD:ShowNotification('~b~LVC ~y~Warning 404:~s~ attempted to set tone but, was unable to locate approved_tones. See console.', false)
		UTIL:Print(('^3LVC(%s) Warning 404: attempted to set tone "%s" but, was unable to locate approved_tones table. (UTIL:SetToneByPos(%s, %s). Try factory resetting as this may occur after siren tone assignments change.'):format(STORAGE:GetCurrentVersion(), tone_string, tone_string, pos), true)
	end
end

--[[Getter for position of passed tone string. Used in RageUI for P/S MANU and AUX Siren.]]
function UTIL:GetTonePos(tone_string)
	local current_id = UTIL:GetToneID(tone_string)
	for i, tone_id in pairs(approved_tones) do
		if tone_id == current_id then
			return i
		end
	end
	return -1
end

--[[Getter for Tone ID at index/pos in approved_tones]]
function UTIL:GetToneAtPos(pos)
	if approved_tones[pos] ~= nil then
		return approved_tones[pos]
	end
	return nil
end


--[[Setter for ToneID by passing string abbreviation of tone (MAIN_MEM, PMANU, etc.) and specific ID.]]
function UTIL:SetToneByID(tone, tone_id)
	if UTIL:IsApprovedTone(tone_id) then
		if tone == 'MAIN_MEM' then
			tone_main_mem_id = tone_id
		elseif tone == 'PMANU' then
			tone_PMANU_id = tone_id
		elseif tone == 'SMANU' then
			tone_SMANU_id = tone_id
		elseif tone == 'AUX' then
			tone_AUX_id = tone_id
		elseif tone == 'ARHRN' then
			tone_ARHRN_id = tone_id
		end
	else
		HUD:ShowNotification(('~b~LVC(%s) ~y~Warning 504:~s~ attempted to set tone but, was unable to locate in approved_tones. See console.'):format(STORAGE:GetCurrentVersion()), false)
		UTIL:Print(('^3LVC(%s) Warning 504: attempted to set tone %s but, was unable to located pos: %s in approved_tones. (UTIL:SetToneByPos(%s, %s). Try factory resetting as this may occur after siren tone assignments change.'):format(STORAGE:GetCurrentVersion(), tone, tone_id, tone, tone_id), true)
	end
end

---------------------------------------------------------------------
--[[Gets next tone based off vehicle profile and current tone.]]
function UTIL:GetNextSirenTone(current_tone, veh, main_tone)
	local count = #approved_tones
	local pos = 1
	for i, tone_id in ipairs(approved_tones) do
		if tone_id == current_tone then
			pos = i
			break
		end
	end

	--Position 1 is the airhorn and is skipped. Every siren is checked once at most.
	for _ = 2, count do
		pos = pos + 1
		if pos > count then
			pos = 2
		end
		--Skip tones which are set to 'disabled' or 'button-only'
		if not main_tone or (tone_options[approved_tones[pos]] or 1) < 3 then
			return approved_tones[pos]
		end
	end

	return current_tone
end

---------------------------------------------------------------------
--[[Get count of approved tones used when mapping RegisteredKeys]]
function UTIL:GetToneCount()
	return #approved_tones
end

---------------------------------------------------------------------
--[[Ensure not all sirens are disabled / button only]]
function UTIL:IsOkayToDisable()
	local count = 0
	for i, tone_id in ipairs(approved_tones) do
		if i ~= 1 and (tone_options[tone_id] or 1) < 3 then		--position 1 is the airhorn
			count = count + 1
		end
	end
	if count > 1 then
		return true
	end
	return false
end

------------------------------------------------
--[[Handle changing of tone_table custom names]]
function UTIL:ChangeToneString(tone_id, new_name)
	STORAGE:SetCustomToneStrings(true)
	SIRENS[tone_id].Name = new_name
end

------------------------------------------------
--[[Used to verify tone is allowed before playing.]]
function UTIL:IsApprovedTone(tone)
	for i, approved_tone in ipairs(approved_tones) do
		if approved_tone == tone then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------
--[[Returns String <gameName> used for saving, loading, and debugging]]
function UTIL:GetVehicleProfileName()
	return profile
end

---------------------------------------------------------------------
--[[Prints to FiveM console, prints more when debug flag is enabled or overridden for important information]]
function UTIL:Print(string, override)
	override = override or false
	if debug_mode or override then
		print(string)
	end
end

---------------------------------------------------------------------
--[[Finds index of element in table given table and element.]]
function UTIL:IndexOf(tbl, tgt)
	for i, v in pairs(tbl) do
		if v == tgt then
			return i
		end
	end
	return nil
end

---------------------------------------------------------------------
--[[This function looks like #!*& for user convenience (and my lack of skill or abundance of laziness),
	it is called when needing to change an extra, it allows users to do things like ['<model>'] = { Brake = 1 } while
	also allowing advanced users to write configs like this ['<model>'] = { Brake = { add = { 3, 4 }, remove = { 5, 6 }, repair = true } }
	which can add and remove multiple different extras at once and adds flag to repair the vehicle
	for extras that are too large and require the vehicle to be reloaded. Once it figures out the
	users config layout it calls itself again (recursive) with the id we actually need toggled right now.]]
function UTIL:TogVehicleExtras(veh, extra_id, state, repair)
	local repair = repair or false
	if type(extra_id) == 'table' then
		-- Toggle Same Extras Mode
		if extra_id.toggle ~= nil then
			-- Toggle Multiple Extras
			if type(extra_id.toggle) == 'table' then
				for i, singe_extra_id in ipairs(extra_id.toggle) do
					UTIL:TogVehicleExtras(veh, singe_extra_id, state, extra_id.repair)
				end
			-- Toggle a Single Extra (no table)
			else
				UTIL:TogVehicleExtras(veh, extra_id.toggle, state, extra_id.repair)
			end
		-- Toggle Different Extras Mode
		elseif extra_id.add ~= nil and extra_id.remove ~= nil then
			if type(extra_id.add) == 'table' then
				for i, singe_extra_id in ipairs(extra_id.add) do
					UTIL:TogVehicleExtras(veh, singe_extra_id, state, extra_id.repair)
				end
			else
				UTIL:TogVehicleExtras(veh, extra_id.add, state, extra_id.repair)
			end
			if type(extra_id.remove) == 'table' then
				for i, singe_extra_id in ipairs(extra_id.remove) do
					UTIL:TogVehicleExtras(veh, singe_extra_id, not state, extra_id.repair)
				end
			else
				UTIL:TogVehicleExtras(veh, extra_id.remove, not state, extra_id.repair)
			end
		end
	else
		if state then
			if not IsVehicleExtraTurnedOn(veh, extra_id) then
				local doors =  { }
				if repair then
					for i = 0,6 do
						doors[i] = GetVehicleDoorAngleRatio(veh, i)
					end
				end
				SetVehicleAutoRepairDisabled(veh, not repair)
				SetVehicleExtra(veh, extra_id, false)
				UTIL:Print(('^4LVC: ^7Toggling %s on'):format(extra_id), false)
				SetVehicleAutoRepairDisabled(veh, false)
				if repair then
					for i = 0,6 do
						if doors[i] > 0.0 then
							SetVehicleDoorOpen(veh, i, true, false)
						end
					end
				end
			end
		else
			if IsVehicleExtraTurnedOn(veh, extra_id) then
				SetVehicleExtra(veh, extra_id, true)
				UTIL:Print(('^4LVC: ^7Toggling extra %s off'):format(extra_id), false)
			end
		end
	end
	SetVehicleAutoRepairDisabled(veh, false)
end