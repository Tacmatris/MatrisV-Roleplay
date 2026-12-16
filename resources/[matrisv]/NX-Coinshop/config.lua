Config = {}

-- Cfx.re/FiveM-Account-IDs der Shop-Admins (NICHT die temporäre Server-ID).
-- Nur Ziffern oder die komplette 'fivem:'-Kennung sind erlaubt. Alle Einträge werden geprüft.
-- Zusätzlich ist jeder Admin, der die ACE 'nx_coinshop.admin' hat:
--   add_ace group.admin nx_coinshop.admin allow
Config.AdminFiveMIds = {
    'fivem:15524945'
}
Config.AdminAce = 'nx_coinshop.admin'

-- Tebex-Verbindung.
-- WICHTIG: Secrets NICHT hier eintragen (das Repository ist öffentlich), sondern in der server.cfg:
--   set nx_tebex_secret "DEIN_TEBEX_SERVER_SECRET"          (Tebex > Integrations > Game Servers > Secret Key)
--   set nx_tebex_webhook_secret "DEIN_WEBHOOK_SECRET"       (Tebex > Developers > Webhooks, optional)
-- Ohne Webhook funktioniert alles über das Einlösen der Transaktions-ID (tbx-...) im Shop bzw. in der Charakterauswahl.
Config.Tebex = {
    Enabled = true,
    Secret = GetConvar('nx_tebex_secret', ''),
    WebhookSecret = GetConvar('nx_tebex_webhook_secret', ''),
    WebhookPath = '/nx-coinshop/tebex-webhook',
    StoreUrl = 'https://matrisv-roleplay.tebex.io', -- ohne abschließenden Slash
    Currency = '€',
    SyncIntervalMinutes = 30, -- 0 = nur manuell im Adminpanel synchronisieren
    BaseUrl = 'https://plugin.tebex.io',
    -- true: Die Transaktion darf nur von dem FiveM-Account eingelöst werden, der bei Tebex bezahlt hat.
    -- false: Wer die tbx-ID kennt, kann sie einlösen (z. B. für Geschenke). Jede ID ist nur EINMAL einlösbar.
    RequireBuyerMatch = false,
    -- Schutz gegen das Durchprobieren von Codes
    RedeemMaxFailures = 5,      -- Fehlversuche ...
    RedeemWindowSeconds = 600   -- ... pro Zeitfenster und Lizenz
}

-- Charakter-Slots (wird von um-multicharacter über den Export GetCharacterSlots abgefragt)
Config.CharacterSlots = {
    BaseSlots = 2,      -- Jeder Spieler hat diese Slots kostenlos
    MaxExtraSlots = 3,  -- Maximal so viele Slots können gekauft / per VIP freigeschaltet werden (2 + 3 = 5)
    -- Bestandsschutz: Spieler, die vor der Umstellung schon Charaktere hatten, behalten ihre Slots automatisch.
    UsersTable = 'users',
    IdentifierColumn = 'identifier',
    Prefix = 'char' -- muss zu Config.Prefix in um-multicharacter passen (char1:xxxx)
}

-- VIP-Stufen (Reihenfolge = Rang, die letzte ist die höchste).
--   slots           = wie viele der Extra-Charakter-Slots die Stufe kostenlos freischaltet
--   discount        = Rabatt in % auf Coin-Käufe im Shop
--   paycheckBonus   = zusätzliches Gehalt in % vom Job-Gehalt (ESX), alle PaycheckIntervalMinutes
--   dailyCoins      = Coins einmal pro 24 Stunden beim Einloggen
--   inventoryWeight = zusätzliches Inventargewicht in Gramm (ox_inventory)
--   discordRole     = Discord-Rollen-ID, die automatisch vergeben/entfernt wird ('' = keine)
--   ace             = wer diese ACE hat, bekommt die Stufe ebenfalls (z. B. für Teammitglieder)
-- VIP kann über Tebex/Coins (Lieferart "VIP"), per Admin-Panel, /setvip oder über die ACE vergeben werden.
-- Für Clientskripte: LocalPlayer.state.nxVip ('bronze'|'silver'|'gold'|false) und LocalPlayer.state.nxVipLevel (0-3)
Config.Vip = {
    Tiers = {
        { id = 'bronze', label = 'VIP Bronze', slots = 1, discount = 5,  paycheckBonus = 10, dailyCoins = 25,  inventoryWeight = 5000,  discordRole = '', ace = 'nx.vip.bronze' },
        { id = 'silver', label = 'VIP Silber', slots = 2, discount = 10, paycheckBonus = 20, dailyCoins = 50,  inventoryWeight = 10000, discordRole = '', ace = 'nx.vip.silver' },
        { id = 'gold',   label = 'VIP Gold',   slots = 3, discount = 15, paycheckBonus = 30, dailyCoins = 100, inventoryWeight = 20000, discordRole = '', ace = 'nx.vip.gold' }
    },
    PaycheckIntervalMinutes = 7, -- wie ESX Config.PaycheckInterval; 0 = kein Gehaltsbonus
    BaseInventoryWeight = GetConvarInt('inventory:weight', 30000), -- normales Maximalgewicht aus ox_inventory
    -- Discord-Rollen automatisch vergeben (Bot braucht "Rollen verwalten" und muss über den VIP-Rollen stehen):
    --   set nx_discord_guild_id "123456789012345678"
    --   set nx_discord_bot_token "BOT_TOKEN"
    Discord = {
        GuildId = GetConvar('nx_discord_guild_id', ''),
        BotToken = GetConvar('nx_discord_bot_token', '')
    }
}

-- Optionaler Discord-Webhook für Käufe/Einlösungen (in der server.cfg setzen):
--   set nx_coinshop_discord_webhook "https://discord.com/api/webhooks/..."
Config.DiscordWebhook = GetConvar('nx_coinshop_discord_webhook', '')

Config.DefaultTheme = {
    name = 'Midnight Violet',
    primary = '#5400b4',
    secondary = '#d946ef',
    accent = '#ffc400',
    bannerStart = '#492078',
    bannerMiddle = '#7b2f80',
    bannerEnd = '#d05a3b',
    background = '#08090d',
    surface = '#11131a',
    text = '#f8fafc',
    muted = '#9aa3b2',
    font = 'Pricedown',
    scale = 105
}

Config.TableName = 'nx_coinshop'
Config.PurchaseTableName = 'nx_coinshop_purchases'
Config.ServerName = 'MatrisV'
Config.ServerTagline = 'Roleplay'

-- Fahrzeuge werden direkt in owned_vehicles / owned_vehicle eingetragen (Besitzer = aktiver Charakter).
Config.Garage = {
    DefaultGarage = 'Los Santos',
    DefaultParking = 'Los Santos'
}

Config.MaxBalance = 2147483647
