isInitialized = false

-- only the newest run is allowed to finish, otherwise a fast reconnect would leave two of them running
local initRun = 0

function handleInitialState()
	initRun = initRun + 1
	local run = initRun

	applyProximityRange()
	MumbleClearVoiceTarget(voiceTarget)
	MumbleSetVoiceTarget(voiceTarget)

	-- the server might not have assigned our channel yet
	while not LocalPlayer.state.assignedChannel do
		Wait(100)
		if run ~= initRun then return end
	end

	local channel = LocalPlayer.state.assignedChannel
	MumbleSetVoiceChannel(channel)
	while MumbleGetVoiceChannelFromServerId(playerServerId) ~= channel do
		Wait(100)
		if run ~= initRun then return end
		channel = LocalPlayer.state.assignedChannel
		MumbleSetVoiceChannel(channel)
	end

	isInitialized = true

	MumbleAddVoiceTargetChannel(voiceTarget, channel)

	addNearbyPlayers()
	-- clearing the voice target also removed the players of our radio & call
	refreshVoiceTargets()
	resyncPlayerAudio()
end

AddEventHandler('mumbleConnected', function(address, isReconnecting)
	logger.info('Connected to mumble server with address of %s, is this a reconnect %s',
		GetConvarInt('voice_hideEndpoints', 1) == 1 and 'HIDDEN' or address, isReconnecting)

	logger.log('Connecting to mumble, setting targets.')
	-- don't try to set channel instantly, we're still getting data.
	-- an active override (e.g. from ms_core) has to survive a reconnect
	syncProximityState()

	handleInitialState()

	logger.log('Finished connection logic')
end)

AddEventHandler('mumbleDisconnected', function(address)
	isInitialized = false
	initRun = initRun + 1
	logger.info('Disconnected from mumble server with address of %s',
		GetConvarInt('voice_hideEndpoints', 1) == 1 and 'HIDDEN' or address)
end)

-- The server hands out new channels when pma-voice gets restarted while players are connected.
AddStateBagChangeHandler('assignedChannel', ('player:%s'):format(playerServerId), function(_, _, value)
	if not value or not isInitialized then return end
	-- the new value is only readable after the handler finished
	SetTimeout(0, handleInitialState)
end)

-- TODO: Convert the last Cfg to a Convar, while still keeping it simple.
AddEventHandler('pma-voice:settingsCallback', function(cb)
	cb(Cfg)
end)
