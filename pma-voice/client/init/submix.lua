AddStateBagChangeHandler("submix", "", function(bagName, _, value)
	local tgtId = tonumber(bagName:gsub('player:', ''), 10)
	if not tgtId then return end
	-- We got an invalid submix, discard we don't care about it
	if value and not submixIndicies[value] then
		return logger.warn("Player %s applied submix %s but it isn't valid",
			tgtId, value)
	end

	logger.info("%s had their submix set to %s", tgtId, value)
	-- the new value is only readable after the handler finished
	SetTimeout(0, function() updatePlayerAudio(tgtId) end)
end)
