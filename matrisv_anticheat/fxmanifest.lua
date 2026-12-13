--[[
    ███╗   ███╗███████╗ █████╗  ██████╗
    ████╗ ████║██╔════╝██╔══██╗██╔════╝
    ██╔████╔██║███████╗███████║██║
    ██║╚██╔╝██║╚════██║██╔══██║██║
    ██║ ╚═╝ ██║███████║██║  ██║╚██████╗
    ╚═╝     ╚═╝╚══════╝╚═╝  ╚═╝ ╚═════╝
    MatrisV Security - Anti-Cheat (ESX + ox_inventory)

    WICHTIGE HINWEISE ZUR LADE-REIHENFOLGE / SICHERHEIT
    ---------------------------------------------------
    * config.lua ist bewusst NUR als server_script eingebunden. Sie enthält
      Webhooks, API-Keys, Discord-IDs und alle Grenzwerte. Shared/Client-Scripts
      werden an jeden Client ausgeliefert (und sind dumpbar) – daher bekommt der
      Client seine Grenzwerte erst NACH erfolgreichem Token-Handshake über einen
      zufällig benannten Event-Kanal (siehe server/sv_obfuscation.lua).
    * Die sensiblen Client-Detection-Module liegen unter server/payload/client/.
      Sie stehen NICHT in client_scripts/files und werden daher nie in den
      Client-Cache geladen. Der Server liest sie per LoadResourceFile und liefert
      sie nach dem Handshake verschlüsselt/gestückelt aus (Anti-Lua-Dump).
    * Im server.cfg muss die Resource NACH es_extended, ox_lib, oxmysql,
      ox_inventory und screenshot-basic gestartet werden.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'matrisv_anticheat'
author 'Department of MatrisV Security'
description 'Zero-Trust Anti-Cheat für ESX + ox_inventory (OneSync)'
version '1.0.0'

dependencies {
    '/server:7290',      -- Mindest-Artefakt (Player-Tokens, StateBag-Handler, entityCreating)
    '/onesync',          -- OneSync ist zwingend (entityCreating, explosionEvent, ...)
    'es_extended',
    'ox_lib',
    'oxmysql',
    'ox_inventory',
    'screenshot-basic',
}

-- ---------------------------------------------------------------------------
-- Shared (Client + Server) – NUR unkritische Konstanten/Helfer, keine Grenzwerte
-- ---------------------------------------------------------------------------
shared_scripts {
    '@ox_lib/init.lua',
    'shared/sh_constants.lua',   -- Detection-Codes, Severity-Enums, Modul-Keys
    'shared/sh_utils.lua',       -- Normalisierung (Discord-ID), Tabellen-Helfer, Zeit
    'shared/sh_crypto.lua',      -- leichtgewichtige Hash-/Rolling-Token-Funktionen
    'locales/de.lua',
}

-- ---------------------------------------------------------------------------
-- Server (Reihenfolge ist relevant!)
-- ---------------------------------------------------------------------------
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@es_extended/imports.lua',
    'config.lua',                   -- server-only!

    -- Kern
    'server/core/sv_main.lua',          -- Bootstrap, globaler AC-State, Modul-Registry
    'server/core/sv_database.lua',      -- oxmysql + JSON-Fallback + Backup-Export
    'server/core/sv_permissions.lua',   -- ESX-Gruppen, ACE, Panel-Discord-IDs (Live-Sync)
    'server/core/sv_obfuscation.lua',   -- Zufällige Event-Namen + Handshake
    'server/core/sv_heartbeat.lua',     -- Rotierende Tokens, Desync-Trap
    'server/core/sv_payload.lua',       -- Dynamisches Nachladen der Client-Module
    'server/core/sv_bypass.lua',        -- Server-Exports für temporäre Bypasses
    'server/core/sv_ban.lua',           -- Bann-Pipeline (Lock, Drop, DB, Webhook)
    'server/core/sv_discord.lua',       -- Webhook-Embeds, Screenshot-Anhang
    'server/core/sv_lockdown.lua',      -- Notfall-Lockdown

    -- Join / Identität
    'server/join/sv_identity.lua',      -- Token-/Identifier-Sammlung, Matching, Scores
    'server/join/sv_vpn.lua',           -- VPN-Provider, Cache, Strike-Zustand
    'server/join/sv_connect.lua',       -- playerConnecting-Deferrals, Ban-Evader-Check

    -- Detection-Module (Server)
    'server/modules/sv_ratelimit.lua',
    'server/modules/sv_honeypots.lua',
    'server/modules/sv_entities.lua',
    'server/modules/sv_explosions.lua',
    'server/modules/sv_statebags.lua',
    'server/modules/sv_weapons.lua',
    'server/modules/sv_inventory.lua',
    'server/modules/sv_money.lua',
    'server/modules/sv_combat.lua',
    'server/modules/sv_screenshot.lua',

    -- Admin / Schnittstellen
    'server/admin/sv_panel.lua',        -- /msacp + NUI-Callbacks + Audit-Log
    'server/admin/sv_botapi.lua',       -- HTTP-Handler für Discord-Bot
    'server/admin/sv_stats.lua',        -- Live-/Tagesstatistiken
}

-- ---------------------------------------------------------------------------
-- Client – nur Bootstrap/UI. Detection-Logik kommt dynamisch vom Server.
-- ---------------------------------------------------------------------------
client_scripts {
    '@es_extended/imports.lua',
    'client/cl_bootstrap.lua',      -- Handshake, Payload-Loader, Integritäts-Anker
    'client/cl_heartbeat.lua',      -- Rotierender Heartbeat
    'client/cl_fingerprint.lua',    -- Persistenter KVP-Fingerprint
    'client/cl_bypass.lua',         -- Client-Exports für Bypasses
    'client/cl_vpn_screen.lua',     -- Roter VPN-Warnscreen (NUI-Steuerung)
    'client/cl_panel.lua',          -- /msacp NUI-Bridge
}

-- ---------------------------------------------------------------------------
-- NUI
-- ---------------------------------------------------------------------------
ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/base.css',
    'html/css/panel.css',
    'html/css/vpn.css',
    'html/js/app.js',
    'html/js/panel.js',
    'html/js/vpn.js',
    'html/js/guard.js',
    'html/assets/logo.png',
}
