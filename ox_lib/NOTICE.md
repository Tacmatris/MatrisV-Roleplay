Copyright © 2021-2026 [Linden](https://github.com/thelindat), [Luke](https://github.com/LukeWasTakenn), and contributors

The original source code is available at: [https://github.com/overextended/ox_lib](https://github.com/overextended/ox_lib)

---

This project is licensed under the [LGPL‑3.0](https://www.gnu.org/licenses/lgpl-3.0.en.html) or later. A complete copy of the license is included in the [LICENSE](./LICENSE) file.

When incorporating this work into your own project, you must:

- Clearly credit the original authors and provide a link to the original project.
- Preserve all copyright, license, and attribution notices, including this NOTICE file.
- Document any modifications made to the original work.
- Include the full text of the LGPL‑3.0 license with your distribution.
- License modified versions of this project under the LGPL‑3.0 or later.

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

This copy is a modified version of ox_lib, taken from the `overextended/ox` repository at commit `7c496276`. The modifications were made in 2026 for the MatrisV Roleplay project, to match its RedM port of ox_inventory. They are licensed under LGPL-3.0 or later, like the original.

- **RedM**
  - `lib.addKeybind` works on RedM by polling game controls, because RedM has no `RegisterKeyMapping` (`imports/addKeybind/client.lua`).
  - The progress bar uses the RDR3 `TaskPlayAnim` signature and a right-hand default bone for props on RedM, and can be cancelled with X.
  - Notification sounds use the RDR3 `PlaySoundFrontend` signature.
  - The radial menu uses RDR3 control hashes and skips `SetCursorLocation`.
  - `lib.marker` and the zone debug sphere use RDR3 `DRAW_MARKER`.
  - `lib.raycast` uses `GET_SHAPE_TEST_RESULT` on RedM, because RDR3 has no `GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL` (the material is always 0 there).
  - The RedM `TaskPlayAnim` call passes an empty string as task filter.
- **Web UI**
  - New original 1889-style theme: leather, paper and brass, built from Mantine palettes and component styles (`web/src/theme/`). It is applied to notifications, progress bars, text UI, context, list and radial menus, dialogs and the skill check.
  - The default primary colour is `brass` (shade 5). Change it with `ox:primaryColor` / `ox:primaryShade`.
  - Bundled OFL fonts: Rye and IM Fell English (`web/fonts-licenses/`).
- **Build**
  - The `nub` runner was replaced with `pnpm` in `package.json` and `scripts/postbuild.ts`.
  - The prebuilt `dist/` and `fxmanifest.lua` are committed.

No artwork or text from Red Dead Redemption 2 is included.
