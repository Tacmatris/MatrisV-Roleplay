Config = {}

--------------------------------------------------------------------------------
-- Öffnen
--------------------------------------------------------------------------------
Config.OpenCommand  = 'coinshop'   -- /coinshop öffnet das Tablet
Config.OpenKey      = 'F11'        -- Standard-Taste (Spieler können sie in den FiveM-Tastenbelegungen ändern)
Config.AdminCommand = 'coinadmin'  -- /coinadmin öffnet direkt das Admin-Panel (nur Admins)

--------------------------------------------------------------------------------
-- Admin-Rechte
-- Ein Spieler ist Admin, wenn er die ACE-Permission hat ODER eine der unten
-- eingetragenen IDs besitzt.
--   server.cfg:  add_ace group.admin coinshop.admin allow
--------------------------------------------------------------------------------
Config.AdminAce = 'coinshop.admin'
Config.Admins = {
    -- 'discord:123456789012345678',
    -- 'fivem:1234567',
    -- 'license:0123456789abcdef0123456789abcdef01234567',
}

--------------------------------------------------------------------------------
-- Speicher
--   'auto'  = MySQL (oxmysql), wenn gestartet, sonst Resource-KVP
--   'mysql' = immer oxmysql
--   'kvp'   = ohne Datenbank (Daten liegen im FiveM-Server-Cache dieser Resource)
--------------------------------------------------------------------------------
Config.Database      = 'auto'
Config.AccountsTable = 'nx_coinshop_accounts'

-- Welche ID das Coin-Konto eines Spielers eindeutig festlegt.
-- 'license' (Rockstar), 'discord', 'fivem' oder 'steam'.
-- Fehlt die ID beim Spieler, wird automatisch die nächste verfügbare genommen.
Config.PrimaryIdentifier = 'license'

Config.MaxCoins         = 100000000  -- Obergrenze pro Konto
Config.PurchaseCooldown = 2          -- Sekunden zwischen zwei Käufen

--------------------------------------------------------------------------------
-- Belohnungen
--   Framework: 'auto' | 'esx' | 'qb' | 'standalone'
--   Inventar wird automatisch erkannt (ox_inventory > ESX > QBCore)
--------------------------------------------------------------------------------
Config.Framework    = 'auto'
Config.MoneyAccount = 'bank'

-- Dürfen Admins im Panel Belohnungen vom Typ "command"/"event" anlegen?
-- Achtung: Das erlaubt Ingame-Admins, Server-Konsolenbefehle auszuführen.
-- Bei false können solche Belohnungen nur hier in der config.lua stehen.
Config.AllowPanelCommands = false

--------------------------------------------------------------------------------
-- Discord-Webhook für Logs (leer = aus)
--------------------------------------------------------------------------------
Config.Webhook = ''

--------------------------------------------------------------------------------
-- Tebex
-- Coins werden über einen Tebex-Paketbefehl gutgeschrieben, z. B.:
--     coinshop_add {sid} 1200
-- (Details in der README.md)
--------------------------------------------------------------------------------
Config.Tebex = {
    Enabled  = false,
    Secret   = '',                              -- Tebex "Game Server Secret" (nur für Paket-Sync)
    StoreUrl = 'https://dein-shop.tebex.io',    -- Link zu deinem Webshop
    BaseUrl  = 'https://plugin.tebex.io'
}

--------------------------------------------------------------------------------
-- Aussehen (wird beim ersten Start übernommen, danach im Admin-Panel änderbar)
--------------------------------------------------------------------------------
Config.CurrencyName = 'Coins'

Config.Branding = {
    logo        = 'M',
    serverName  = 'MATRISV',
    tagline     = 'ROLEPLAY',
    bannerTitle = 'Neu im Shop',
    bannerText  = 'Entdecke exklusive Fahrzeuge, Gegenstände und Vorteile für deinen nächsten Einsatz.'
}

Config.DefaultTheme = {
    name       = 'Midnight Violet',
    primary    = '#7c3aed',
    secondary  = '#d946ef',
    accent     = '#facc15',
    background = '#0a0b10',
    surface    = '#14161f',
    text       = '#f5f6fa',
    muted      = '#9198a8'
}

-- Kategorien (id darf nur a-z, 0-9 und - enthalten)
-- icon: crown, car, box, gun, star, gift, shirt, home
Config.Categories = {
    { id = 'vip',      label = 'VIP',         icon = 'crown' },
    { id = 'vehicles', label = 'Fahrzeuge',   icon = 'car'   },
    { id = 'items',    label = 'Gegenstände', icon = 'box'   },
    { id = 'weapons',  label = 'Waffenskins', icon = 'gun'   },
}

--------------------------------------------------------------------------------
-- Start-Artikel (nur beim allerersten Start; danach im Admin-Panel pflegen)
--
-- reward.type:
--   'none'    -> nur Abbuchen + Log (Admin gibt manuell aus)
--   'item'    -> reward.name, reward.amount  (ox_inventory / ESX / QBCore)
--   'money'   -> reward.amount               (auf Config.MoneyAccount)
--   'command' -> reward.command  Platzhalter: {id} {license} {discord} {fivem} {identifier}
--   'event'   -> reward.event    TriggerEvent(event, source, itemId, reward)
--------------------------------------------------------------------------------
Config.DefaultItems = {
    {
        id = 'vip-bronze', name = 'VIP Bronze', category = 'vip', price = 500, featured = false,
        description = '30 Tage Bronze-Vorteile für deinen Account.',
        image = '', reward = { type = 'none' }
    },
    {
        id = 'vip-gold', name = 'VIP Gold', category = 'vip', price = 2500, featured = true,
        description = '30 Tage alle Gold-Vorteile inkl. Priority-Queue.',
        image = '', reward = { type = 'none' }
    },
    {
        id = 'cash-50k', name = '50.000 $ Startkapital', category = 'items', price = 800, featured = true,
        description = 'Direkt auf dein Bankkonto.',
        image = '', reward = { type = 'money', amount = 50000 }
    },
    {
        id = 'repairkit-5', name = '5x Reparaturkit', category = 'items', price = 150, featured = false,
        description = 'Für unterwegs, wenn es mal kracht.',
        image = '', reward = { type = 'item', name = 'repairkit', amount = 5 }
    },
    {
        id = 'car-sultan', name = 'Sultan RS Classic', category = 'vehicles', price = 4000, featured = true,
        description = 'Getunter Klassiker – landet direkt in deiner Garage.',
        image = '', reward = { type = 'none' }
    },
    {
        id = 'skin-gold', name = 'Gold-Skin Pistole', category = 'weapons', price = 1200, featured = false,
        description = 'Edler Goldlack für deine Pistole.',
        image = '', reward = { type = 'none' }
    },
}

-- Coin-Pakete (Echtgeld über Tebex). url leer = Config.Tebex.StoreUrl
Config.CoinPackages = {
    { id = 'coins-500',   name = 'Starter',  coins = 500,   price = '4,99 €',  bonus = '',      featured = false, url = '' },
    { id = 'coins-1200',  name = 'Beliebt',  coins = 1200,  price = '9,99 €',  bonus = '+20 %', featured = true,  url = '' },
    { id = 'coins-3000',  name = 'Profi',    coins = 3000,  price = '19,99 €', bonus = '+50 %', featured = false, url = '' },
    { id = 'coins-10000', name = 'Legende',  coins = 10000, price = '49,99 €', bonus = '+100 %', featured = false, url = '' },
}
