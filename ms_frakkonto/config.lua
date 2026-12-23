Config = {}

--[[
    KASSEN
    name  = Überschrift der GTA-Nachricht
    label = Text am Target / im Creator (optional, sonst wird name genommen)
    image = Bild der GTA-Nachricht. Entweder eine PNG aus dem Ordner images/
            oder ein GTA-Bild wie "CHAR_BANK_MAZE". (optional, sonst images/<job>.png)

    depositPoint / withdrawPoint werden nur beim ALLERERSTEN Start in die Datenbank
    übernommen. Danach werden alle Punkte ingame über den Creator verwaltet.
]]

-- Fraktionskassen (Schlüssel = Jobname)
Config.Factions = {
    bnr = {
        name = "Black9er",
        depositPoint = vector3(-1880.6244, 2054.6978, 140.9845),
        withdrawPoint = vector3(-1877.4612, 2063.0117, 145.5737),
        requiredWithdrawGrade = 10
    },

    mts = {
        name = "Matris Family",
        depositPoint = vector3(-4258.4863, 1800.0399, 28.3766),
        withdrawPoint = vector3(-4273.4561, 1785.1575, 28.3765),
        requiredWithdrawGrade = 13
    },

    fire = {
        name = "LSFD",
        label = "LSFD Spendenbox",
        depositPoint = vector3(-1695.1024, 36.0691, 67.5476),
        withdrawPoint = vector3(-329.6188, -156.7253, 39.0152),
        requiredWithdrawGrade = 10
    },

    vagos = {
        name = "Vagos",
        depositPoint = vector3(352.3455, -2027.6307, 22.4127),
        withdrawPoint = vector3(354.5617, -2035.1720, 25.5947),
        requiredWithdrawGrade = 12
    },

    mip = {
        name = "O`Connor Performance",
        depositPoint = vector3(-344.3542, -128.5214, 39.0097),
        withdrawPoint = vector3(-350.8711, -131.9568, 42.0368),
        requiredWithdrawGrade = 8
    }
}

-- Globale Sammelkassen. ACHTUNG: Die Reihenfolge ist die ID in der Datenbank,
-- neue Kassen deshalb immer unten anhängen.
Config.GlobalVaults = {
    {
        name = "HLS",
        label = "Globaler Sammelpunkt HLS",
        job = "hls",
        requiredGrade = 9,
        depositPoint = vector3(680.9101, 562.3253, 129.0463),
        withdrawPoint = vector3(677.7933, 589.3273, 130.4613)
    },
    {
        name = "Matris Family",
        label = "Globaler Sammelpunkt MTS",
        job = "mts",
        requiredGrade = 14,
        depositPoint = vector3(-3022.7000, 89.0827, 11.6083),
        withdrawPoint = vector3(-3051.5005, 104.0112, 12.8210)
    }
}

-- GTA-Nachricht. Farben: ~g~ grün, ~r~ rot, ~s~ zurück auf Standard.
-- Platzhalter: {name} {amount} {kasse}
Config.Messages = {
    deposit = {
        subtitle = "Einzahlung",
        text = "{name} hat ~g~{amount}~s~ in die {kasse} eingezahlt"
    },
    withdraw = {
        subtitle = "Auszahlung",
        text = "{name} hat ~r~{amount}~s~ aus der {kasse} genommen"
    }
}
Config.FactionVaultWord = "Fraktionskasse"      -- {kasse} bei Config.Factions
Config.GlobalVaultWord = "Sammelkasse"          -- {kasse} bei Config.GlobalVaults
Config.FallbackImage = "CHAR_BANK_MAZE"         -- falls ein Bild fehlt

-- Target
Config.TargetDistance = 2.0     -- Reichweite von ox_target
Config.ZoneRadius = 1.0         -- Größe von Punkten ohne Prop
Config.ServerDistance = 10.0    -- maximale Entfernung, die der Server akzeptiert (nur mit OneSync)
Config.PropSpawnDistance = 80.0 -- ab dieser Entfernung werden platzierte Props geladen

-- Ingame-Creator
Config.CreatorCommand = "kassencreator"
-- Diese Discord-IDs dürfen den Creator nutzen (als Text in Anführungszeichen)
Config.CreatorDiscordIds = {
    "1175405940430868504"
}
-- Diese ESX-Gruppen dürfen den Creator nutzen
Config.CreatorGroups = { "admin" }
-- Auch die group.admin aus der server.cfg (add_ace group.admin command allow) zulassen
Config.CreatorAllowAce = true

-- Vorschläge beim Platzieren (jedes andere Prop kann per Name eingegeben werden)
Config.CreatorProps = {
    { model = "prop_ld_int_safe_01", label = "Tresor klein" },
    { model = "p_v_43_safe_s", label = "Tresor" },
    { model = "v_ilev_gangsafe", label = "Gang-Tresor" },
    { model = "bkr_prop_biker_safebody_01a", label = "Biker-Tresor" },
    { model = "prop_till_01", label = "Registrierkasse" },
    { model = "prop_cash_case_01", label = "Geldkoffer" },
    { model = "prop_ld_suitcase_01", label = "Koffer" },
    { model = "prop_money_bag_01", label = "Geldsack" },
    { model = "prop_cs_cardbox_01", label = "Karton" },
    { model = "prop_toolchest_01", label = "Werkzeugschrank" },
    { model = "prop_atm_01", label = "Geldautomat 1" },
    { model = "prop_atm_02", label = "Geldautomat 2" },
    { model = "prop_fleeca_atm", label = "Fleeca-Geldautomat" }
}

-- Datenbank-Einstellungen
Config.DBTable = "faction_vault"
Config.GlobalTable = "global_vault"
Config.PointsTable = "faction_vault_points"

-- Notification Event für Fehlermeldungen
Config.NotificationEvent = "esx:showNotification"
