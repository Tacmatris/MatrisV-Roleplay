--[[
    matris_vip – Konfiguration
    ACHTUNG: Diese Datei wird an alle Clients ausgeliefert.
    Hier gehören KEINE Geheimnisse hinein (Webhooks stehen in server/logs.lua).

    Werte mit "ANNAHME" sind Standardwerte, die noch nicht abgestimmt sind.
]]

Config = {}

Config.Debug = false

-- Sprache der Meldungen
Config.NotifyTitle = 'VIP'

-- ================================================================
--  VIP-Stufen
-- ================================================================
-- order:          höhere Zahl = höhere Stufe. Aktiv ist immer die höchste nicht abgelaufene Stufe.
-- days:           Laufzeit pro Tebex-Kauf (Kauf verlängert die Stufe um diese Tage).
-- slots:          Zusätzliche Charakterslots. NUR zur Anzeige: die Slot-Berechnung macht matris_slots.
-- inventoryBonus: Zusätzliche Traglast im ox_inventory in Gramm (ANNAHME).
-- color:          Farbe der Stufe (Hex), z. B. für Rahmen im Multicharacter-Menü (ANNAHME).
Config.Tiers = {
    silver = {
        order = 1,
        label = 'Silver VIP',
        days = 30,
        slots = 1,
        inventoryBonus = 5000,   -- +5 kg
        color = '#C0C7D1',
    },
    gold = {
        order = 2,
        label = 'Gold VIP',
        days = 30,
        slots = 2,
        inventoryBonus = 10000,  -- +10 kg
        color = '#FFC83D',
    },
    diamond = {
        order = 3,
        label = 'Diamond VIP',
        days = 30,
        slots = 3,
        inventoryBonus = 15000,  -- +15 kg
        color = '#4FD8FF',
    },
}

-- ================================================================
--  Farbschema für das Multicharacter-Menü (ANNAHME)
-- ================================================================
-- um-multicharacter ist verschlüsselt (Escrow). Diese Werte trägst du in
-- dessen config ein (siehe README). Sie stehen hier zentral, damit
-- alle MatrisV-Menüs die gleichen Farben nutzen können.
Config.Theme = {
    background = '#0E1117',  -- Hintergrund
    panel      = '#161B22',  -- Karten / Panels
    primary    = '#7C3AED',  -- Hauptfarbe (Buttons, Auswahl)
    accent     = '#A78BFA',  -- Akzent (Hover, Rahmen)
    text       = '#F5F5F7',  -- Text
    muted      = '#8B949E',  -- Nebentext
    danger     = '#EF4444',  -- Löschen / gesperrt
    locked     = '#3A3F47',  -- gesperrter Slot
}

-- ================================================================
--  Ablauf und Hinweise
-- ================================================================
-- Wie oft (Sekunden) der Server abgelaufene VIPs bei Online-Spielern prüft.
Config.ExpiryCheckInterval = 60

-- Hinweis beim Einloggen, wenn VIP in weniger als X Tagen abläuft (0 = aus).
Config.WarnDaysBeforeExpiry = 3

-- Basis-Traglast des ox_inventory in Gramm. nil = Convar "inventory:weight" (Standard 30000).
Config.BaseInventoryWeight = nil

-- VIP-Slots an matris_slots melden. Läuft matris_slots nicht, wird das
-- still übersprungen; matris_vip funktioniert dann eigenständig.
Config.SyncSlots = true

-- Spielerbefehl zum Anzeigen des eigenen Status ('' = aus)
Config.StatusCommand = 'vip'

-- Gibt der Tier-Schlüssel zurück, sortiert von niedrig nach hoch
function Config.SortedTiers()
    local list = {}
    for key, tier in pairs(Config.Tiers) do list[#list + 1] = { key = key, order = tier.order } end
    table.sort(list, function(a, b) return a.order < b.order end)
    return list
end
