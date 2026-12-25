local wasProximityDisabledFromOverride = false
disableProximityCycle = false
RegisterCommand('setvoiceintent', function(source, args)
	if GetConvarInt('voice_allowSetIntent', 1) == 1 then
		local intent = args[1]
		if intent == 'speech' then
			MumbleSetAudioInputIntent(`speech`)
		elseif intent == 'music' then
			MumbleSetAudioInputIntent(`music`)
		end
		LocalPlayer.state:set('voiceIntent', intent, true)
	end
end)
TriggerEvent('chat:addSuggestion', '/setvoiceintent', 'Sets the players voice intent', {
	{
		name = "intent",
		help = "speech is default and enables noise suppression & high pass filter, music disables both of these."
	},
})

-- TODO: Better implementation of this?
RegisterCommand('vol', function(_, args)
	local volume = tonumber(args[1])
	if not volume then return end
	setVolume(volume)
end)
TriggerEvent('chat:addSuggestion', '/vol', 'Sets the radio/phone volume', {
	{ name = "volume", help = "A range between 1-100 on how loud you want them to be" },
})

exports('setAllowProximityCycleState', function(state)
	type_check({ state, "boolean" })
	disableProximityCycle = state
end)

--- Overrides the range of the local player.
---@param range number range in meters, 0 mutes the player
---@param disableCycle boolean|nil true to disable the F11 cycle of pma-voice until the override is cleared
---@param label string|nil name shown in front of the meters (e.g. "Flüstern")
---@param baseRange number|nil range that was selected by the player, if `range` is only raised temporarily (e.g. in rooms)
exports("overrideProximityRange", function(range, disableCycle, label, baseRange)
	type_check({ range, "number" })
	proximityOverride = {
		range = math.max(range + 0.0, 0.0),
		label = type(label) == "string" and label or nil,
		base = type(baseRange) == "number" and baseRange + 0.0 or nil,
	}
	if disableCycle then
		disableProximityCycle = true
		wasProximityDisabledFromOverride = true
	end
	refreshProximity()
end)

exports("clearProximityOverride", function()
	proximityOverride = nil
	if wasProximityDisabledFromOverride then
		disableProximityCycle = false
		wasProximityDisabledFromOverride = false
	end
	refreshProximity()
end)

RegisterCommand('cycleproximity', function()
	-- Proximity is either disabled, or manually overwritten.
	if GetConvarInt('voice_enableProximityCycle', 1) ~= 1 or disableProximityCycle then return end

	-- If we're within the range of our voice modes, allow the increase, otherwise reset to the first state
	mode = mode < #Cfg.voiceModes and mode + 1 or 1
	proximityOverride = nil

	refreshProximity()
	TriggerEvent('pma-voice:setTalkingMode', mode)
end, false)
if gameVersion == 'fivem' then
	RegisterKeyMapping('cycleproximity', 'Cycle Proximity', 'keyboard', GetConvar('voice_defaultCycle', 'F11'))
end
