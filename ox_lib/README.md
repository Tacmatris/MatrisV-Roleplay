<!-- RedM / 1889 -->
> ## RedM-/1889-Fassung (MatrisV Roleplay)
>
> Diese Kopie ist an RedM und an das 1889-Inventar (`../ox_inventory`) angepasst. Die Oberfläche (Benachrichtigungen, Fortschrittsbalken, Menüs, Dialoge, Radialmenü) ist in Leder, Papier und Messing gestaltet. Die Lua-Teile nutzen RDR3-Natives, und `lib.addKeybind` funktioniert auch auf RedM.
>
> **Installation:** Lege die Ordner `require` und `ox_lib` nach `resources/`. In der `server.cfg`:
>
> ```cfg
> ensure oxmysql
> ensure require
> ensure ox_lib
> ensure vorp_core
> ensure ox_inventory
>
> setr ox:locale de           # deutsche Texte (Abbrechen, Bestätigen …)
> setr ox:primaryColor brass  # Standard; Messing-Akzente
> ```
>
> - Der fertige Build (`dist/`, `fxmanifest.lua`) liegt bei. Neu bauen musst du nur nach Änderungen: `pnpm install` (im Hauptordner, in `package/` und in `web/`), danach `pnpm build`.
> - Das Benutzer- und Bann-System von Ox bleibt mit VORP **aus**, weil VORP nicht als Framework erkannt wird. Es lässt sich mit `set ox_enableUserSystem true` einschalten, ist für VORP aber nicht angepasst.
> - Benötigt einen aktuellen RedM-Server (Artefakt mit `fx_dependencies` und Node 22).
> - Auf RedM sind Tasten Namen wie `"E"` oder `"F6"` oder RDR3-Control-Hashes. Eigene Tastenbelegung über das Spielmenü gibt es auf RedM nicht.
> - Nicht im Spiel getestet. Geprüft sind Lua-Syntax, TypeScript-Build und die Oberfläche im Browser.
>
> Änderungen gegenüber dem Original stehen in [NOTICE.md](./NOTICE.md). Lizenz: LGPL-3.0 (Original). Schriften: SIL OFL 1.1 (`web/fonts-licenses/`).

<div align="center">

# Ox Framework

A development framework for FiveM, providing Lua and TypeScript developers with a modular runtime, reusable APIs, and UI components.

Unlike traditional FiveM frameworks, Ox is designed to work alongside your existing resources and frameworks, including ESX and QBCore, rather than replace or conflict with them. Build secure, maintainable resources with less boilerplate, without locking your code into a particular framework.

[![](https://img.shields.io/github/downloads/overextended/ox_lib/total?style=for-the-badge&logo=github)](https://github.com/overextended/ox_lib/releases/latest/download/ox_lib.zip)
[![](https://img.shields.io/github/downloads/overextended/ox_lib/latest/total?style=for-the-badge&logo=github)](https://github.com/overextended/ox_lib/releases/latest/download/ox_lib.zip)
[![](https://img.shields.io/github/v/release/overextended/ox_lib?style=for-the-badge&logo=github)](https://github.com/overextended/ox_lib/releases/latest/)\
[![](https://badges.5metrics.dev/ox_lib/serverRank.svg?style=for-the-badge)](https://5metrics.dev/resource/ox_lib)
[![](https://badges.5metrics.dev/ox_lib/servers.svg?style=for-the-badge)](https://5metrics.dev/resource/ox_lib)
[![](https://badges.5metrics.dev/ox_lib/players.svg?style=for-the-badge)](https://5metrics.dev/resource/ox_lib)

</div>

For guidelines to contributing to the project, and to see our Contributor License Agreement, see [CONTRIBUTING.md](./CONTRIBUTING.md).
For additional legal notices, refer to [NOTICE.md](./NOTICE.md).

## Dependencies

- [cfxlua-require](https://github.com/overextended/cfxlua-require) (included in release)

## 📚 Documentation

https://overextended.dev/ox_lib

## 💾 Download

https://github.com/overextended/ox_lib/releases/latest/download/ox_lib.zip

## 📦 npm package

https://www.npmjs.com/package/@overextended/ox_lib

## 🖥️ Lua Language Server

- Install [Lua Language Server](https://luals.github.io/#install) to ease development with annotations, type checking, diagnostics, and more.
- Download [fivem-lls-addon](https://github.com/overextended/fivem-lls-addon) to add support for native declarations and other platform-specific functionality.
