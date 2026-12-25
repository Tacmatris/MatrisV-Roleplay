## setPlayerOcclusion

## Description

Tells pma-voice what is between the local player and another player. Radio, calls and mutes have priority. The state is
removed automatically if the resource that set it gets stopped.

`muffled` and `underwater` need `voice_useNativeAudio` and `voice_enableSubmix`, without them the voice sounds normal.

## Parameters

* **serverId**: server id of the other player
* **state**: `"muffled"` (wall, closed vehicle), `"underwater"`, `"blocked"` (inaudible) or `nil` for a clear voice

```lua
exports['pma-voice']:setPlayerOcclusion(serverId, 'muffled')
exports['pma-voice']:setPlayerOcclusion(serverId, nil)
```
