--[[
    rm_smuggler_tunnels :: config.lua
    WICHTIG: Diese Datei ist shared und damit fuer jeden Client lesbar. Deshalb stehen die Tunnel-Eingaenge NICHT hier,
    sondern in server_config.lua (nur Server). Der Server schickt Eingaenge nur an Berechtigte.
    Geldbetraege in Dollar Schwarzgeld (money_dirty) bzw. Cent (sauberes Geld). Koordinaten sind Richtwerte.
]]
Config = {}

Config.Debug = false
Config.ConsentTimeoutMs = 20000
Config.EntranceRadius = 3.0

Config.Commands = {
    Menu = 'tunnel',          -- Tunnelbuch (Halter: Schluessel, Zustand; Gesetz: entdeckte Tunnel)
    Search = 'tunnelsuche',   -- Gesetz: Umgebung nach Tunneln absuchen
}

Config.Travel = { Seconds = 20, Wear = 1, DismountRequired = true }

Config.Access = {
    UseCap = 'smuggle.tunnel_use',
    BuildCap = 'smuggle.tunnel_build',
    SealCap = 'law.tunnel_seal',
    KeyItem = 'tunnel_key',
    KeyCooldownMinutes = 30,
}

Config.Build = {
    Seconds = 60,
    Materials = { { item = 'provision_wood_plank', count = 10, label = 'Holzbrett' }, { item = 'provision_stone', count = 6, label = 'Stein' },
        { item = 'provision_rope', count = 2, label = 'Seil' } },
    SealedBlockHours = 24,    -- nach der Versiegelung erst so spaet wieder instand setzen
}

Config.Search = {
    Seconds = 20,
    Radius = 45.0,            -- Eingang hoechstens so weit entfernt
    BaseChance = 0.25,
    HeatFactor = 0.03,        -- je Durchgang in 24 h
    DistanceFactor = 0.5,     -- naeher = wahrscheinlicher (0..0.5 Bonus)
    MaxChance = 0.9,
    CooldownSeconds = 120,
}
Config.Seal = { Seconds = 30 }

-- Schmuggelfahrten (Haendler/Abnehmer sind oeffentlich bekannte Orte in der Wildnis)
Config.Smuggling = {
    CrateItem = 'contraband_crate',
    DirtyItem = 'money_dirty',
    MaxCrates = 4,
    MinMinutes = 6,           -- eine Fahrt dauert mindestens so lange
    ExpireMinutes = 120,
    ReportChance = 0.35,      -- ohne Tunnel: Zoll erfaehrt davon
    Rule = 'smuggling_run',
    Suppliers = {
        bayou = { label = 'Schmuggler am Bayou Nwa', coords = vector3(2185.40, -620.80, 41.60), priceDirty = 120 },
        hennigan = { label = 'Lagerschuppen am Hennigan\'s Stead', coords = vector3(-2620.20, -1290.60, 145.00), priceDirty = 120 },
    },
    Buyers = {
        annesburg = { label = 'Hehler in Annesburg', coords = vector3(2930.40, 1290.60, 44.70), payoutDirty = 260 },
        tumbleweed = { label = 'Hehler in Tumbleweed', coords = vector3(-5517.80, -2950.10, -1.90), payoutDirty = 280 },
    },
    Radius = 2.5,
}
