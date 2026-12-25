local isListenerEnabled = false
local plyCoords = GetEntityCoords(PlayerPedId())
-- range of the local player in meters
proximity = 0.0
-- set by overrideProximityRange: { range = number, label = string|nil, base = number|nil }
proximityOverride = nil

-- Used for a range of 0, the engine treats an exact 0.0 as unlimited.
local MUTED_DISTANCE = 0.02
-- The distance we send with our voice is what limits how far we're heard. Our own hearing must not be limited by it,
-- otherwise somebody who whispers would only hear others that are right next to them.
local HEARING_DISTANCE = 200.0

--- returns the range, label and selected range (only if the range is temporarily raised) of the local player
function getActiveProximity()
	if proximityOverride then
		return proximityOverride.range, proximityOverride.label, proximityOverride.base
	end
	local voiceMode = Cfg.voiceModes[mode]
	return voiceMode[1] + 0.0, voiceMode[3] or voiceMode[2]
end

--- hands the active range to the engine
function applyProximityRange()
	proximity = getActiveProximity()
	local distance = proximity
	if GetConvar('voice_useNativeAudio', 'false') == 'true' then
		-- the volume curve of the game reaches about three times further than the distance we set
		distance = distance * GetConvarInt('voice_nativeRangePercent', 50) / 100
	end
	MumbleSetAudioInputDistance(math.max(distance, MUTED_DISTANCE))
	MumbleSetAudioOutputDistance(HEARING_DISTANCE)
end

--- shares the active range with other players & resources
function syncProximityState()
	local range, label, base = getActiveProximity()
	local name = not proximityOverride and Cfg.voiceModes[mode][2] or label or "Custom"
	local current = LocalPlayer.state.proximity
	if type(current) == "table" and current.index == mode and current.distance == range
		and current.mode == name and current.base == base then
		return
	end
	LocalPlayer.state:set('proximity', {
		index = mode,
		distance = range,
		mode = name,
		base = base,
	}, true)
end

--- shows the exact range in the bottom right corner
function updateProximityUI()
	awaitUI()
	-- read the values after waiting for the ui, so an old range can't overwrite a newer one
	local range, label, base = getActiveProximity()
	sendUIMessage({
		proximity = { range = range, label = label or "", base = base or range }
	})
end

--- has to be called whenever the voice mode or the override changes
function refreshProximity()
	applyProximityRange()
	syncProximityState()
	updateProximityUI()
end

--- Other scripts sometimes change the range directly with MumbleSetTalkerProximity/NetworkSetTalkerProximity. This also
--- changes our hearing distance, which is how we notice it. Take their value over as an override.
local function adoptForeignRange()
	local distance = MumbleGetTalkerProximity()
	if math.abs(distance - HEARING_DISTANCE) < 0.01 then return end
	logger.info('Range was changed to %s by another script', distance)
	proximityOverride = { range = math.max(distance, 0.0) }
	refreshProximity()
end

-- a list of all the players the current client us listening to
-- the value will be set to false if we didn't actually start listening to them (in situations where their channel didn't exist)
-- TODO: PR a native to let us get if we're listening to a certain channel.
local listeners = {}

function orig_addProximityCheck(ply)
	local tgtPed = GetPlayerPed(ply)
	local distance = #(plyCoords - GetEntityCoords(tgtPed))
	return distance <= proximity, distance
end

local addProximityCheck = orig_addProximityCheck

exports("overrideProximityCheck", function(fn)
	addProximityCheck = fn
end)

exports("resetProximityCheck", function()
	addProximityCheck = orig_addProximityCheck
end)

function addNearbyPlayers()
	-- update here so we don't have to update every call of addProximityCheck
	plyCoords = GetEntityCoords(PlayerPedId())
	MumbleClearVoiceTargetChannels(voiceTarget)
	if LocalPlayer.state.disableProximity then return end
	MumbleAddVoiceChannelListen(LocalPlayer.state.assignedChannel)
	MumbleAddVoiceTargetChannel(voiceTarget, LocalPlayer.state.assignedChannel)

	for source, _ in pairs(callData) do
		if source ~= playerServerId then
			local channel = MumbleGetVoiceChannelFromServerId(source)
			if channel ~= -1 then
				MumbleAddVoiceTargetChannel(voiceTarget, channel)
			end
		end
	end

	local localPlayer = PlayerId()
	local players = GetActivePlayers()
	for i = 1, #players do
		local ply = players[i]
		local serverId = GetPlayerServerId(ply)
		if ply ~= localPlayer and proximity > 0.0 and addProximityCheck(ply) then
			local channel = MumbleGetVoiceChannelFromServerId(serverId)
			if channel ~= -1 then
				MumbleAddVoiceTargetChannel(voiceTarget, channel)
			end
		end
	end
end

function addChannelListener(serverId)
	-- not in the documentation, but this will return -1 whenever the client isn't in a channel
	local channel = MumbleGetVoiceChannelFromServerId(serverId)
	if channel ~= -1 then
		MumbleAddVoiceChannelListen(channel)
		logger.verbose("Adding %s to listen table", serverId)
	end
	listeners[serverId] = channel ~= -1
end

function removeChannelListener(serverId)
	if listeners[serverId] then
		local channel = MumbleGetVoiceChannelFromServerId(serverId)
		if channel ~= -1 then
			MumbleRemoveVoiceChannelListen(channel)
		end
		logger.verbose("Removing %s from listen table", serverId)
	end
	-- remove the listener if they exist
	listeners[serverId] = nil
end

function setSpectatorMode(enabled)
	logger.info('Setting spectate mode to %s', enabled)
	isListenerEnabled = enabled
	local players = GetActivePlayers()
	if isListenerEnabled then
		for i = 1, #players do
			local ply = players[i]
			local serverId = GetPlayerServerId(ply)
			if serverId == playerServerId then goto skip_loop end
			addChannelListener(serverId)
			::skip_loop::
		end
	else
		for i = 1, #players do
			local ply = players[i]
			local serverId = GetPlayerServerId(ply)
			if serverId == playerServerId then goto skip_loop end
			removeChannelListener(serverId)
			::skip_loop::
		end

		-- cleanup table if we stop listening
		listeners = {}
	end
end

function tryListeningToFailedListeners()
	for src, isListening in pairs(listeners) do
		-- if we failed to listen before we'll be set to false
		if not isListening then
			addChannelListener(src)
		end
	end
end

RegisterNetEvent('onPlayerJoining', function(serverId)
	if isListenerEnabled then
		addChannelListener(serverId)
	end
end)

RegisterNetEvent('onPlayerDropped', function(serverId)
	if isListenerEnabled then
		removeChannelListener(serverId)
	end
end)

local listenerOverride = false
exports("setListenerOverride", function(enabled)
	type_check({ enabled, "boolean" })
	listenerOverride = enabled
end)

-- cache talking status so we only send a nui message when its not the same as what it was before
local lastTalkingStatus = false
local lastRadioStatus = false
local voiceState = "proximity"
CreateThread(function()
	TriggerEvent('chat:addSuggestion', '/muteply', 'Mutes the player with the specified id', {
		{ name = "player id", help = "the player to toggle mute" },
		{ name = "duration",  help = "(opt) the duration the mute in seconds (default: 900)" }
	})
	while true do
		-- wait for mumble to reconnect
		while not MumbleIsConnected() or not isInitialized do
			Wait(100)
		end
		-- Leave the check here as we don't want to do any of this logic
		if GetConvarInt('voice_enableUi', 1) == 1 then
			local isTalking = MumbleIsPlayerTalking(PlayerId())
			local curTalkingStatus = isTalking == true or isTalking == 1
			if lastRadioStatus ~= radioPressed or lastTalkingStatus ~= curTalkingStatus then
				lastRadioStatus = radioPressed
				lastTalkingStatus = curTalkingStatus
				sendUIMessage({
					usingRadio = lastRadioStatus,
					talking = lastTalkingStatus
				})
			end
		end

		adoptForeignRange()

		if voiceState == "proximity" then
			addNearbyPlayers()
			-- What a name, wowza
			local cam = GetConvarInt("voice_disableAutomaticListenerOnCamera", 0) ~= 1 and GetRenderingCam() or -1
			local isSpectating = NetworkIsInSpectatorMode() or cam ~= -1
			if not isListenerEnabled and (isSpectating or listenerOverride) then
				setSpectatorMode(true)
			elseif isListenerEnabled and not isSpectating and not listenerOverride then
				setSpectatorMode(false)
			end
			tryListeningToFailedListeners()
		end

		-- distances & radio states change without an event, so check regularly how everyone should be heard
		updateAllPlayerAudio()

		Wait(GetConvarInt('voice_refreshRate', 200))
	end
end)

exports("setVoiceState", function(_voiceState, channel)
	if _voiceState ~= "proximity" and _voiceState ~= "channel" then
		logger.error("Didn't get a proper voice state, expected proximity or channel, got %s", _voiceState)
	end
	voiceState = _voiceState
	if voiceState == "channel" then
		type_check({ channel, "number" })
		-- 65535 is the highest a client id can go, so we add that to the base channel so we don't manage to get onto a players channel
		channel = channel + 65535
		MumbleSetVoiceChannel(channel)
		while MumbleGetVoiceChannelFromServerId(playerServerId) ~= channel do
			Wait(250)
		end
		MumbleAddVoiceTargetChannel(voiceTarget, channel)
	elseif voiceState == "proximity" then
		handleInitialState()
	end
end)


AddEventHandler("onClientResourceStop", function(resource)
	if type(addProximityCheck) == "table" then
		local proximityCheckRef = addProximityCheck.__cfx_functionReference
		if proximityCheckRef then
			-- references look like "resource:instance:id"
			if proximityCheckRef:sub(1, #resource + 1) == resource .. ':' then
				addProximityCheck = orig_addProximityCheck
				logger.warn(
					'Reset proximity check to default, the original resource [%s] which provided the function restarted',
					resource)
			end
		end
	end
end)

exports("addVoiceMode", function(distance, name)
	type_check({ distance, "number" }, { name, "string" })
	for i = 1, #Cfg.voiceModes do
		local voiceMode = Cfg.voiceModes[i]
		if voiceMode[2] == name then
			logger.verbose("Already had %s, overwritting instead", name)
			voiceMode[1] = distance
			-- we might be using that mode right now
			if mode == i then refreshProximity() end
			return
		end
	end
	Cfg.voiceModes[#Cfg.voiceModes + 1] = { distance, name }
end)

exports("removeVoiceMode", function(name)
	-- there always has to be one mode left
	if #Cfg.voiceModes <= 1 then return false end
	for i = 1, #Cfg.voiceModes do
		if Cfg.voiceModes[i][2] == name then
			table.remove(Cfg.voiceModes, i)
			if mode == i then
				-- Reset our current range if we had it
				mode = 1
			elseif mode > i then
				-- everything behind the removed mode moved up
				mode = mode - 1
			end
			refreshProximity()
			return true
		end
	end

	return false
end)
