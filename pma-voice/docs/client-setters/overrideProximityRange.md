## overrideProximityRange | clearProximityOverride

## Description

Overrides how far the local player can be heard. The range is in meters in every audio mode and is shown in the bottom
right corner. A range of `0` mutes the player.

## Parameters

* **range**: range in meters
* **disableCycle**: (optional) `true` disables the F11 cycle of pma-voice until `clearProximityOverride` is called
* **label**: (optional) name that is shown in front of the meters
* **baseRange**: (optional) the range selected by the player, if `range` is only raised temporarily

```lua
exports['pma-voice']:overrideProximityRange(5.0, true, 'Normal')             -- "Normal · 5 m"
exports['pma-voice']:overrideProximityRange(12.0, true, 'Flüstern', 2.0)     -- "Flüstern · 2 m (Raum 12 m)"
exports['pma-voice']:overrideProximityRange(0.0, true)                       -- "Stumm"
exports['pma-voice']:clearProximityOverride()
```
