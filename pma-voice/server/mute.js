// [server id]: timeout that unmutes the player
const muteTimeouts = {};

const setMuted = (player, muted) => {
	clearTimeout(muteTimeouts[player]);
	delete muteTimeouts[player];
	MumbleSetPlayerMuted(player, muted);
	Player(player).state.muted = muted;
};

// this is implemented in JS due to Lua's lack of a ClearTimeout
// muteply instead of mute because mute conflicts with rp-radio
RegisterCommand('muteply', (source, args) => {
	const mutePly = parseInt(args[0]);
	const duration = parseInt(args[1]) || 900;
	if (!mutePly || !exports[GetCurrentResourceName()].isValidPlayer(mutePly)) return;

	const isMuted = !MumbleIsPlayerMuted(mutePly);
	setMuted(mutePly, isMuted);
	emit('pma-voice:playerMuted', mutePly, source, isMuted, duration);

	if (isMuted) {
		muteTimeouts[mutePly] = setTimeout(() => setMuted(mutePly, false), duration * 1000);
	}
}, true);

on('playerDropped', () => {
	// the id can belong to somebody else once the timeout runs out
	clearTimeout(muteTimeouts[source]);
	delete muteTimeouts[source];
});
