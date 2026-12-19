--[[
    ox_target (RedM) :: config.lua
]]
Config = {}

Config.Debug = false

-- Aktivierung: gedrueckt halten (Standard) oder umschalten
Config.ActivationKey = 0x8AAA0AD4      -- Linke Alt-Taste (INPUT_PC_FREE_LOOK)
Config.ToggleMode = false

-- Auswahl mit der Maus: Linksklick schaltet den Cursor frei
Config.FocusKey = 0x07CE1E61           -- INPUT_ATTACK (Linksklick)

-- Abfrage-Intervall der Aktivierungstaste im Leerlauf (kein Dauer-Wait(0) im Leerlauf)
Config.IdlePollMs = 50
-- Raycast-Intervall waehrend das Zielen aktiv ist (Steuerung wird trotzdem jeden Frame gesperrt)
Config.RayIntervalMs = 60

Config.MaxDistance = 7.0               -- Raycast-Reichweite ab Spieler (m)
Config.DefaultDistance = 3.0           -- Standard-Reichweite einer Option ohne eigenes `distance`
Config.RayFlags = 511                  -- Alle Kollisionstypen (Mover, Fahrzeuge, Peds, Ragdoll, Objekte, ...)
Config.RayIgnore = 4                   -- Shapetest-Ignore: Objekte ohne Kollision ueberspringen
Config.BoneDistance = 1.0              -- Option mit `bones`: max. Abstand Trefferpunkt zu Knochen (m)
Config.MenuCheckMs = 250               -- Pruefintervall bei geoeffnetem Menue (Abstand/Entity)
Config.GroupCacheMs = 1000             -- Gruppen (Berufe) werden hoechstens so oft neu gelesen

-- Waehrend des Zielens gesperrte Steuerung (Schiessen, Zielen, Nahkampf, Freie Sicht).
-- Hashes vor Livebetrieb im Spiel pruefen.
Config.DisableControls = {
    0x07CE1E61, -- INPUT_ATTACK
    0xF84FA74F, -- INPUT_AIM
    0xB2F377E8, -- INPUT_MELEE_ATTACK
    0x8AAA0AD4, -- INPUT_PC_FREE_LOOK (Aktivierungstaste)
}

Config.Text = {
    back = 'Zurück',
    hint = 'Linksklick: Auswahl',
}
