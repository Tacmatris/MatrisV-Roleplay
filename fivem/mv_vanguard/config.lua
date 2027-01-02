Config = {}

-- Aussehen: jedes Ped-Modell, das auf dem Server vorhanden ist (GTA-Modell oder Add-on).
Config.Model = 'u_m_y_rsranger_01'

-- Rufen: F dreimal innerhalb dieser Zeit (Millisekunden)
Config.CallKey = 'F'
Config.CallPresses = 3
Config.CallWindow = 900
Config.EnterDistance = 2.2
Config.RecallDistance = 15.0     -- weiter weg: Anzug kommt neu, näher dran: er fliegt weg

-- Schutz
Config.Invincible = true         -- zusätzlich zu Kugel-, Feuer-, Explosions- und Fallschutz
Config.RepairPerSecond = 3       -- Lebenspunkte pro Sekunde im Anzug

-- Energie (0 bis 100)
Config.EnergyRegen = 7.0         -- pro Sekunde
Config.EnergyBoost = 4.0         -- pro Sekunde im Schub (wird gegen die Aufladung gerechnet)

-- Flug in Metern pro Sekunde
Config.Flight = {
    Cruise = 28.0,
    Boost = 95.0,
    Vertical = 16.0,
    Accel = 2.6,
    SlamSpeed = 20.0,            -- ab dieser Sinkgeschwindigkeit schlägt die Landung ein
}
Config.SprintMultiplier = 1.49   -- mehr lässt GTA nicht zu
Config.SuperJump = true

-- Waffen. cost = Energie, cooldown in Millisekunden
Config.TargetPlayers = true      -- Zielerfassung der Raketen auch auf Spieler
Config.BulletWeapon = 'WEAPON_HEAVYPISTOL' -- Schadenstyp der Energiewaffen, unsichtbar
Config.Weapons = {
    { id = 'pulse',  label = 'Impuls',   cost = 3,  cooldown = 260,  damage = 65, range = 220.0, force = 14.0 },
    { id = 'beam',   label = 'Kernstrahl', cost = 16, cooldown = 1200, damage = 45, range = 260.0, charge = 800, duration = 2600 },
    { id = 'rocket', label = 'Raketen',  cost = 7,  cooldown = 900,  range = 250.0, max = 6, scale = 0.7 },
    { id = 'blade',  label = 'Klinge',   cost = 2,  cooldown = 480,  damage = 130, range = 3.2 },
    { id = 'shield', label = 'Schild',   cost = 12, cooldown = 1400, range = 9.0, force = 22.0 },
}
Config.Emp = { cost = 35, cooldown = 9000, range = 28.0, duration = 8000 }

-- Farben der Energie (RGB)
Config.Color = { 255, 92, 106 }
Config.ColorCore = { 255, 214, 190 }

-- Wird nach dem Aussteigen aufgerufen, wenn Kleidung und Gesicht wiederhergestellt sind.
-- Tattoos kann GTA nicht auslesen, die muss das Skin-Script neu laden.
Config.AfterRestore = function()
    if GetResourceState('illenium-appearance') == 'started' then
        TriggerEvent('illenium-appearance:client:reloadSkin', true)
    end
end
