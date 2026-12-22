--[[
    rm_smuggler_tunnels :: server_config.lua (NUR SERVER)
    Tunnel: zwei Eingaenge a/b, Region (Anzeige). Koordinaten sind Richtwerte.
]]
ServerConfig = {}

ServerConfig.Tunnels = {
    rhodes_cellar = { label = 'Weinkeller unter Rhodes', region = 'Lemoyne',
        a = vector3(1301.20, -1352.40, 77.50), b = vector3(1452.80, -1578.10, 71.50) },
    saint_denis_sewer = { label = 'Alter Abwasserkanal', region = 'Saint Denis',
        a = vector3(2593.60, -1475.30, 41.90), b = vector3(2810.40, -1360.20, 42.10) },
    valentine_mine = { label = 'Verlassener Stollen', region = 'New Hanover',
        a = vector3(-468.20, 630.40, 111.20), b = vector3(-151.80, 410.90, 110.40) },
    blackwater_culvert = { label = 'Ueberlauf am Flatneck', region = 'West Elizabeth',
        a = vector3(-842.60, -1365.70, 43.20), b = vector3(-1102.40, -1592.30, 66.20) },
}
