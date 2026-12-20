Copyright © 2021-2026 [Linden](https://github.com/thelindat), [Luke](https://github.com/LukeWasTakenn), [Dunak](https://github.com/dunak-debug) and contributors

The original source code is available at: https://github.com/overextended/ox_inventory

---

This project is licensed under the [GPL‑3.0](https://www.gnu.org/licenses/gpl-3.0.en.html) or later. A complete copy of the license is included in the [LICENSE](./LICENSE) file.

When incorporating this work into your own project, you must:

- Clearly credit the original authors and provide a link to the original project.
- Preserve all copyright, license, and attribution notices, including this NOTICE file.
- Document any modifications made to the original work.
- Include the full text of the GPL‑3.0 license with your distribution.
- License modified versions of this project under the GPL‑3.0 or later.

If this project has been useful to you, please [consider sponsoring its continued development](https://ko-fi.com/thelindat).

---

## Frequently asked questions

### Can I redistribute modified versions of this project?
You may fork, modify, and redistribute this project, provided you comply with the license and preserve the same rights and freedoms for downstream recipients.

### Am I allowed to encrypt this project?
Recipients of this project must receive the complete corresponding source code and be able to install, motifiy, build, and run it. Distributing the project in a form — including through encryption, obfuscation, or other technical measures — that prevents recipients from exercising the rights granted by the license is not permitted.

### Can I sell a modified version of this project?
Commercial distribution is permitted, provided you comply with the terms of the license. However, recipients retain the same rights and freedoms under the license and may freely redistribute modified versions.

---

## Modifications (RedM / VORP edition)

This copy is a modified version of ox_inventory, based on upstream commit `770e5b17`.
The modifications were made in 2026 for the MatrisV Roleplay project and are licensed under GPL-3.0 or later, like the original.

Summary of changes:

- **RedM port**
  - `fxmanifest.lua` targets `game 'rdr3'` and provides `vorp_inventory`.
  - GTA-only code paths were removed or replaced with RDR3 natives: weapons and ammo types, blips, attribute cores, mounts and wagons, keys.
  - ox_lib keybinds were replaced with a polled key handler (`modules/utils/client.lua`).
  - `TaskPlayAnim` uses the RDR3 signature (empty string as task filter).
  - The `kit_lockpick` item calls `ox_doorlock.pickClosestDoor` (RedM port of ox_doorlock).
- **VORP bridge** (`modules/bridge/vorp/`): character loading, jobs as groups, and money/gold mirroring with vorp_core. The vorp_inventory public API is re-implemented on top of ox_inventory (`compat.lua`).
- **Wagons and horses:** they use trunk/glovebox inventories, which are persistent through the `invId` state bag (`Inventory.GetEntityInventoryId`, export `SetEntityInventoryId`).
- **Weapons**
  - A weapon can accept several ammo items (`ammoname` list, `metadata.specialAmmo`).
  - Thrown weapons are stackable items.
  - GTA-specific item handling was removed (petrol can, stun gun).
- **Currency:** money and gold are stored in cents (`currency = true`). Shop prices are written in dollars.
- **Data:** new item, weapon, shop, stash, evidence, licence and crafting data for an 1889 western setting, with original German descriptions. Containers are reworked (`modules/items/containers.lua`). VORP's `items` table is auto-imported.
- **Setup:** `setup/convert.lua` gained a `vorp` converter (`convertinventory vorp`).
- **Locales:** `de` and `en` were rewritten. New UI and category keys were added.
- **Web UI**
  - New original 1889-style theme (`web/src/index.scss`).
  - Search and category filter, currency and weight formatting, and an image fallback.
  - Bundled OFL fonts (Rye, IM Fell English; see `web/fonts-licenses/`).
  - The prebuilt `web/build` is committed.
- **Not included:** item images (to be supplied in `web/images/`).

No artwork or text from Red Dead Redemption 2 is included. Item and weapon names are used only as technical identifiers.
