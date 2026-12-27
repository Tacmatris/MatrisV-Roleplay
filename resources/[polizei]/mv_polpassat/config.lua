Config = {}

Config.Model = `polpassat`

-- true  = /polpassat nur mit ACE-Recht "mv.polpassat" (siehe README)
-- false = Befehl komplett aus (Fahrzeug nur ueber Garage / Jobsystem)
Config.SpawnCommand = true

-- Reichweite des Martinhorns in Metern
Config.HornRange = 260.0
Config.HornVolume = 0.35

-- Extras am Modell
Config.Extras = {
    stop   = 2, -- Anhaltesignal "STOP POLIZEI"
    folgen = 3, -- Anhaltesignal "BITTE FOLGEN"
}

-- Standardtasten, jeder Spieler kann sie unter Einstellungen > Tastenbelegung > FiveM aendern
Config.Keys = {
    lights = 'Q',
    horn   = 'R',
    tone   = 'LMENU',
}
