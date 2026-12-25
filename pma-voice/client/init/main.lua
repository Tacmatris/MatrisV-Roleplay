-- we can't use GetConvarInt because its not a integer, and theres no way to get a float... so use a hacky way it is!
local volumes = {
	-- people are setting this to 1 instead of 1.0 and expecting it to work.
	['radio'] = GetConvarInt('voice_defaultRadioVolume', 60) / 100,
	['call'] = GetConvarInt('voice_defaultCallVolume', 60) / 100,
	['click_on'] = GetConvarInt('voice_onClickVolume', 10) / 100,
	['click_off'] = GetConvarInt('voice_offClickVolume', 3) / 100,
}

radioEnabled, radioPressed = true, false
mode = math.max(1, math.min(GetConvarInt('voice_defaultVoiceMode', 2), #Cfg.voiceModes))
radioData = {}
callData = {}
submixIndicies = {}
--- function setVolume
--- Toggles the players volume
---@param volume number between 0 and 100
---@param volumeType string the volume type (currently radio & call) to set the volume of (opt)
function setVolume(volume, volumeType)
	type_check({ volume, "number" })
	volume = math.max(0, math.min(volume, 100))

	if volumeType and volumeType ~= 'radio' and volumeType ~= 'call' then
		error(('setVolume got a invalid volume type %s'):format(volumeType))
	end

	-- without a type both the radio and the call are changed, the mic clicks have their own convars
	for _, name in ipairs(volumeType and { volumeType } or { 'radio', 'call' }) do
		LocalPlayer.state:set(name, volume, true)
		volumes[name] = volume / 100
	end
	updateAllPlayerAudio()
end

function getVolume(volumeType)
	return volumes[volumeType]
end

exports('setRadioVolume', function(vol)
	setVolume(vol, 'radio')
end)
exports('getRadioVolume', function()
	return volumes['radio'] * 100
end)
exports("setCallVolume", function(vol)
	setVolume(vol, 'call')
end)
exports('getCallVolume', function()
	return volumes['call'] * 100
end)


-- default submix incase people want to fiddle with it.
-- freq_low = 389.0
-- freq_hi = 3248.0
-- fudge = 0.0
-- rm_mod_freq = 0.0
-- rm_mix = 0.16
-- o_freq_lo = 348.0
-- o_freq_hi = 4900.0

local radioEffectId = CreateAudioSubmix('Radio')
SetAudioSubmixEffectRadioFx(radioEffectId, 0)
-- This is a GetHashKey on purpose, backticks break treesitter in nvim :|
SetAudioSubmixEffectParamInt(radioEffectId, 0, GetHashKey('default'), 1)
SetAudioSubmixOutputVolumes(
	radioEffectId,
	0,
	1.0 --[[ frontLeftVolume ]],
	0.25 --[[ frontRightVolume ]],
	0.0 --[[ rearLeftVolume ]],
	0.0 --[[ rearRightVolume ]],
	1.0 --[[ channel5Volume ]],
	1.0 --[[ channel6Volume ]]
)
AddAudioSubmixOutput(radioEffectId, 0)
submixIndicies['radio'] = radioEffectId

local callEffectId = CreateAudioSubmix('Call')
SetAudioSubmixOutputVolumes(
	callEffectId,
	1,
	0.10 --[[ frontLeftVolume ]],
	0.50 --[[ frontRightVolume ]],
	0.0 --[[ rearLeftVolume ]],
	0.0 --[[ rearRightVolume ]],
	1.0 --[[ channel5Volume ]],
	1.0 --[[ channel6Volume ]]
)
AddAudioSubmixOutput(callEffectId, 1)
submixIndicies['call'] = callEffectId

-- Voices behind walls, in closed vehicles and under water: only the low frequencies get through and it's quieter.
-- All speakers get the same volume, so the direction the voice is coming from stays audible.
local function createMuffledSubmix(submixName, highestFrequency, volume)
	local submixId = CreateAudioSubmix(submixName)
	SetAudioSubmixEffectRadioFx(submixId, 0)
	SetAudioSubmixEffectParamInt(submixId, 0, GetHashKey('default'), 1)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('freq_low'), 50.0)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('freq_hi'), highestFrequency)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('fudge'), 0.0)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('rm_mod_freq'), 0.0)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('rm_mix'), 0.0)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('o_freq_lo'), 50.0)
	SetAudioSubmixEffectParamFloat(submixId, 0, GetHashKey('o_freq_hi'), highestFrequency)
	SetAudioSubmixOutputVolumes(submixId, 0, volume, volume, volume, volume, volume, volume)
	AddAudioSubmixOutput(submixId, 0)
	return submixId
end

submixIndicies['muffled'] = createMuffledSubmix('PmaMuffled', 900.0, 0.8)
submixIndicies['underwater'] = createMuffledSubmix('PmaUnderwater', 450.0, 0.6)

-- Callback is expected to return data in an array, this is for compatibility sake with js, index 0 should be the name and index 1 should be the submixId
-- the callback is sent the effectSlot it can register to, not sure if this is needed, but its here for safety
exports("registerCustomSubmix", function(callback)
	local submixTable = callback()
	type_check({ submixTable, "table" })
	local submixName, submixId = submixTable[1], submixTable[2]
	type_check({ submixName, "string" }, { submixId, "number" })
	logger.info("Creating submix %s with submixId %s", submixName, submixId)
	submixIndicies[submixName] = submixId
end)
TriggerEvent("pma-voice:registerCustomSubmixes")

--- export setEffectSubmix
--- Sets a user defined audio submix for radio and phonecall effects
---@param type string either "call" or "radio"
---@param effectId number submix id returned from CREATE_AUDIO_SUBMIX
exports("setEffectSubmix", function(type, effectId)
	type_check({ type, "string" }, { effectId, "number" })
	if submixIndicies[type] then
		submixIndicies[type] = effectId
	end
end)

---Adds players voices to the local players listen channels allowing them to
---communicate at long range, ignoring proximity range.
---
---@diagnostic disable-next-line: undefined-doc-param
---@param targets table expects multiple tables to be sent over
function addVoiceTargets(...)
	local targets = { ... }
	local addedPlayers = {
		[playerServerId] = true
	}

	for i = 1, #targets do
		for id, _ in pairs(targets[i]) do
			-- we don't want to log ourself, or listen to ourself
			if addedPlayers[id] and id ~= playerServerId then
				logger.verbose('[main] %s is already target don\'t re-add', id)
				goto skip_loop
			end
			if not addedPlayers[id] then
				logger.verbose('[main] Adding %s as a voice target', id)
				addedPlayers[id] = true
				MumbleAddVoiceTargetPlayerByServerId(voiceTarget, id)
			end
			::skip_loop::
		end
	end
end

--- Rebuilds the list of players that hear us independent of the distance (radio while talking & calls).
function refreshVoiceTargets()
	MumbleClearVoiceTargetPlayers(voiceTarget)
	addVoiceTargets((radioPressed and isRadioEnabled()) and radioData or {}, callData)
end

--- function playMicClicks
---plays the mic click if the player has them enabled.
---@param clickType boolean whether to play the 'on' or 'off' click.
function playMicClicks(clickType)
	if micClicks ~= true then return logger.verbose("Not playing mic clicks because client has them disabled") end
	-- TODO: Add customizable radio click volumes
	sendUIMessage({
		sound = (clickType and "audio_on" or "audio_off"),
		volume = (clickType and volumes['click_on'] or volumes['click_off'])
	})
end

--- function setVoiceProperty
--- sets the specified voice property
---@param type string what voice property you want to change (only takes 'radioEnabled' and 'micClicks')
---@param value any the value to set the type to.
function setVoiceProperty(type, value)
	if type == "radioEnabled" then
		value = value == true or value == "true"
		local wasEnabled = radioEnabled
		radioEnabled = value
		if wasEnabled ~= value then
			handleRadioEnabledChanged(value)
		end
		sendUIMessage({
			radioEnabled = value
		})
	elseif type == "micClicks" then
		micClicks = value == true or value == "true"
		SetResourceKvp('pma-voice_enableMicClicks', tostring(micClicks))
	end
end

exports('setVoiceProperty', setVoiceProperty)
-- compatibility
exports('SetMumbleProperty', setVoiceProperty)
exports('SetTokoProperty', setVoiceProperty)


-- cache their external servers so if it changes in runtime we can reconnect the client.
local externalAddress = ''
local externalPort = 0
CreateThread(function()
	while true do
		Wait(500)
		-- only change if what we have doesn't match the cache
		if GetConvar('voice_externalAddress', '') ~= externalAddress or GetConvarInt('voice_externalPort', 0) ~= externalPort then
			externalAddress = GetConvar('voice_externalAddress', '')
			externalPort = GetConvarInt('voice_externalPort', 0)
			MumbleSetServerAddress(GetConvar('voice_externalAddress', ''), GetConvarInt('voice_externalPort', 0))
		end
	end
end)


if gameVersion == 'redm' then
	function on_key_up() end

	local KEY_F11 = 0x7A

	RegisterRawKeymap("pma-voice_proximityCycle", on_key_up, function()
		ExecuteCommand('cycleproximity')
	end, KEY_F11, true)

	local KEY_LEFT_ALT = 0xA4

	RegisterRawKeymap("pma-voice_radioTalk", function()
			ExecuteCommand('+radiotalk')
	end, function()
			ExecuteCommand('-radiotalk')
	end, KEY_LEFT_ALT, true)
end
