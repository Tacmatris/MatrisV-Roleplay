Config = {}

-- 'cash' (Bargeld) oder 'bank'
Config.Zahlung = 'cash'

-- Guthaben in beliebiger Menge
Config.Guthaben = {
    aktiv = true,
    preisProCredit = 2,     -- $ pro 1 Guthaben
    maxProKauf = 100000,
}

-- Unendlich-Guthaben: einmal zahlen, gilt dauerhaft fuer genau diese SIM
Config.Unendlich = {
    aktiv = true,
    preis = 25000,
}

-- Nummer der aktiven SIM aendern. Guthaben bleibt erhalten.
Config.Wunschnummer = {
    aktiv = true,
    preis = 5000,
    minStellen = 4,
    maxStellen = 10,
    gesperrt = { '110', '112', '910', '911', '912', '77777' }, -- nie vergeben
}

-- Gleiche Standorte wie SimCard.NPCs in roadphone/addons/simcard/config.lua.
-- Kommt dort ein Haendler dazu, hier die Koordinaten auch eintragen.
Config.Haendler = {
    vector3(128.0209, -1034.9366, 29.4325),
}
Config.Abstand = 2.0
