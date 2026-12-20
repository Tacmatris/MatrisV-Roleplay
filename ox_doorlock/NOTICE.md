Copyright © 2022-2026 [Linden](https://github.com/thelindat), [Luke](https://github.com/LukeWasTakenn) and contributors

The original source code is available at: https://github.com/overextended/ox_doorlock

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

## Modifications (RedM / 1889 edition)

This copy is a modified version of ox_doorlock, taken from `overextended/ox_doorlock` at commit `553e85d9` (v1.23.0). The modifications were made in 2026 for the MatrisV Roleplay project, to match its RedM ports of ox_inventory and ox_lib. They are licensed under GPL-3.0 or later, like the original.

- **RedM** (`client/redm.lua`, `client/main.lua`, `client/utils.lua`)
  - Doors are locked through the RDR3 door system (`ADD_DOOR_TO_SYSTEM_NEW`, `DOOR_SYSTEM_SET_DOOR_STATE`). RDR3 cannot create custom door hashes, so each door stores its RDR3 door id (`doorHash`, per leaf for double doors).
  - The door id is looked up by model and position in an optional, user-supplied `data/doorhashes.lua`, or entered by hand in the editor. Doors without an id are held in place with `FreezeEntityPosition` when locked.
  - The door picker uses RDR3 markers instead of entity outlines and RDR3 control hashes.
  - The interaction key is configurable (`Config.InteractKey`, default G).
  - Lockpicking uses an RDR3 animation and the RDR3 `TaskPlayAnim` signature. The `pickClosestDoor` export also works for double doors and gives feedback when no door is near.
  - Sounds are always played through NUI. The GTA audio bank (`audio/`) and the GTA door data (`sql/default.sql`, `sql/community_mrpd.sql`) were removed.
  - Doors use a coordinate label instead of `GET_NAME_OF_ZONE`.
- **VORP** (`server/framework/vorp_core.lua`)
  - New framework bridge: VORP characters (`charIdentifier`) and jobs with minimum grades.
  - Items are handled through ox_inventory.
  - Character ids are compared as text and as numbers.
- **Server:** `doorHash` is saved with the door data. The version check was removed.
- **Config and locales:** RedM defaults (`kit_lockpick`, TextUI on, sprites off). New keys `door_hash_found`, `door_hash_missing` and `no_door_nearby`. The lock prompts show the configured key.
- **Web UI**
  - New original 1889-style theme: leather, paper and brass (`web/src/theme/`).
  - German texts and a new "RDR3-Tür-ID" field.
  - Bundled OFL fonts: Rye and IM Fell English (`web/fonts-licenses/`).
  - The prebuilt `web/build/` is committed.

No artwork or text from Red Dead Redemption 2 is included. The community door-hash list is not bundled.
