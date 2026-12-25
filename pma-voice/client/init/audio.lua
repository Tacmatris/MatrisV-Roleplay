-- Decides how every other player is heard. All sources (mute, radio, call, walls/rooms) are combined in one
-- place, so ending a radio transmission can't undo a mute or make a player behind a wall audible again.
--
-- Priority: muted > radio/call > blocked > muffled/underwater > normal 3D voice

local VOLUME_RESET = -1.0
local SUBMIX_RESET = -1
-- keep the radio effect for a moment, otherwise the last syllable is heard without it
local SUBMIX_RELEASE_MS = 250
-- the engine forgets the volume of a player that reconnects to mumble, so repeat it from time to time
local VOLUME_REFRESH_MS = 2000

local mutedPlayers = {}
local occlusion = {}  -- [serverId] = { state = string, owner = resource }
local applied = {}    -- [serverId] = what we currently told the engine
local directHearing = {} -- [serverId] = true while we're close enough to hear the real voice

local occlusionStates = { muffled = true, underwater = true, blocked = true }

--- Is the radio/call partner standing right next to us? Then we hear the voice and not the speaker.
local function isHeardDirectly(serverId)
	local limit = GetConvarInt('voice_directDistance', 3) + 0.0
	if limit <= 0.0 or occlusion[serverId] then return false end

	local ply = GetPlayerFromServerId(serverId)
	if ply == -1 then return false end
	local ped = GetPlayerPed(ply)
	if ped == 0 then return false end

	-- somebody who whispers into the radio isn't heard directly at the full distance
	local state = Player(serverId).state.proximity
	local range = type(state) == "table" and tonumber(state.distance) or 0.0
	limit = math.min(limit, range * 0.6)
	-- small tolerance so we don't switch back and forth at the border
	if directHearing[serverId] then limit = limit * 1.25 end

	return #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(ped)) < limit
end

--- returns the wanted volume, submix and the link (radio/call) of a player
local function getWantedAudio(serverId, radioOn)
	if mutedPlayers[serverId] then return 0.0, SUBMIX_RESET end

	local link = (radioOn and radioData[serverId] and 'radio') or (callData[serverId] and 'call') or nil
	directHearing[serverId] = link and isHeardDirectly(serverId) or nil

	local useSubmix = GetConvarInt('voice_enableSubmix', 1) == 1
	if link and not directHearing[serverId] then
		return getVolume(link), useSubmix and submixIndicies[link] or SUBMIX_RESET, link
	end

	local state = occlusion[serverId] and occlusion[serverId].state
	if state == 'blocked' then return 0.0, SUBMIX_RESET end

	local submix = (useSubmix and submixIndicies[state]) or submixIndicies[Player(serverId).state.submix]
	return VOLUME_RESET, submix or SUBMIX_RESET
end

--- Applies the wanted audio of a single player, only talks to the engine if something changed.
function updatePlayerAudio(serverId, radioOn)
	if serverId == playerServerId then return end
	if radioOn == nil then radioOn = isRadioEnabled() end

	local volume, submix, link = getWantedAudio(serverId, radioOn)
	local current = applied[serverId]
	if not current then
		if volume == VOLUME_RESET and submix == SUBMIX_RESET then return end
		current = { volume = VOLUME_RESET, submix = SUBMIX_RESET, volumeAt = 0 }
		applied[serverId] = current
	end

	local now = GetGameTimer()
	if current.volume ~= volume or (volume ~= VOLUME_RESET and now - current.volumeAt > VOLUME_REFRESH_MS) then
		logger.verbose('[audio] %s volume %s submix %s', serverId, volume, submix)
		MumbleSetVolumeOverrideByServerId(serverId, volume)
		current.volume, current.volumeAt = volume, now
	end

	if link then
		current.releaseAt = nil
	elseif current.link then
		current.releaseAt = now + SUBMIX_RELEASE_MS
		SetTimeout(SUBMIX_RELEASE_MS + 10, function() updatePlayerAudio(serverId) end)
	end
	current.link = link

	if current.releaseAt then
		if now < current.releaseAt then return end
		current.releaseAt = nil
	end

	if current.submix ~= submix then
		MumbleSetSubmixForServerId(serverId, submix)
		current.submix = submix
	end

	if volume == VOLUME_RESET and submix == SUBMIX_RESET then
		applied[serverId] = nil
	end
end

--- Updates everyone whose voice is, or should be, different from the normal 3D voice.
function updateAllPlayerAudio()
	local radioOn = isRadioEnabled()
	local players = {}
	for _, list in ipairs({ applied, radioData, callData, occlusion, mutedPlayers }) do
		for serverId in pairs(list) do players[serverId] = true end
	end
	for serverId in pairs(players) do
		updatePlayerAudio(serverId, radioOn)
	end
end

--- Forgets what the engine was told and sends everything again (after a reconnect to mumble).
function resyncPlayerAudio()
	for _, current in pairs(applied) do current.volumeAt = -VOLUME_REFRESH_MS end
	updateAllPlayerAudio()
end

--- check if player is muted
exports('isPlayerMuted', function(source)
	return mutedPlayers[source]
end)

--- getter for mutedPlayers
exports('getMutedPlayers', function()
	return mutedPlayers
end)

--- toggles the targeted player muted
---@param source number the player to mute
function toggleMutePlayer(source)
	mutedPlayers[source] = not mutedPlayers[source] or nil
	updatePlayerAudio(source)
end

exports('toggleMutePlayer', toggleMutePlayer)

--- Tells pma-voice what is between us and another player.
---@param serverId number server id of the player
---@param state string|nil "muffled" (wall, closed vehicle), "underwater", "blocked" (inaudible) or nil for a clear voice
exports('setPlayerOcclusion', function(serverId, state)
	type_check({ serverId, "number" })
	if state and not occlusionStates[state] then
		error(("'state' expected 'muffled', 'underwater', 'blocked' or nil, got: %s"):format(tostring(state)))
	end
	occlusion[serverId] = state and { state = state, owner = GetInvokingResource() } or nil
	updatePlayerAudio(serverId)
end)

AddEventHandler('onClientResourceStop', function(resource)
	if resource == GetCurrentResourceName() then
		-- overrides stay in the engine if we don't remove them
		for serverId in pairs(applied) do
			MumbleSetVolumeOverrideByServerId(serverId, VOLUME_RESET)
			MumbleSetSubmixForServerId(serverId, SUBMIX_RESET)
		end
		return
	end

	for serverId, data in pairs(occlusion) do
		if data.owner == resource then occlusion[serverId] = nil end
	end
	updateAllPlayerAudio()
end)

RegisterNetEvent('onPlayerDropped', function(serverId)
	-- with OneSync infinity this is also sent if the player only left our scope, radio & calls have to keep working
	occlusion[serverId] = nil
	updatePlayerAudio(serverId)
end)
