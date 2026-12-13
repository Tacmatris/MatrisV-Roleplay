--[[
    =========================================================================
     MatrisV Security - Anti-Cheat  |  config.lua  (SERVER-ONLY!)
    =========================================================================
     Diese Datei wird ausschließlich serverseitig geladen (siehe fxmanifest).
     Der Client erhält nur den Teil, der unter Config.ClientExport freigegeben
     ist, und zwar erst nach erfolgreichem Handshake über einen zufällig
     benannten Event-Kanal.

     AUFBAU
       0. Allgemein & Bann-Nachricht
       1. Berechtigungen (ESX-Gruppen / ACE / Panel-Discord-IDs)
       2. Datenbank, JSON-Fallback & Backups
       3. Discord (Webhooks, Embeds, Bot-API)
       4. Sicherheitskern (Obfuskation, Heartbeat, Payload, Honeypots, Rate-Limits)
       5. Join: HWID / Identität / Spoof / Ban-Evader
       6. Join: VPN-Workflow
       7. Modul-Schalter (Master-Liste)
       8. Server-Module (Waffen, Inventar, Geld, Entities, Explosionen, StateBags)
       9. Client-Module (Player, Movement, Handschellen, Vehicle, Combat, Köder,
          Environment/Executor)
      10. Screenshot / OCR
      11. /msacp Admin-Panel
      12. Notfall-Lockdown
      13. Toleranzen & Strike-System

     ACTION-WERTE (überall gleich verwendet)
       'ban'   -> sofortiger Bann (DropPlayer + DB/JSON + Webhook + Source-Lock)
       'kick'  -> DropPlayer ohne Bann
       'warn'  -> Panel-/Discord-Warnung, Spieler bleibt
       'log'   -> nur Logging (Discord + Datenbank)
       'none'  -> Detection läuft, aber ohne Folge (nur Debug-Ausgabe)

     STRIKES
       Heuristische Detections (Aimbot-Quote, Speed, Noclip, ...) gelten erst
       als "bestätigt", wenn `strikes` Treffer innerhalb von `window` Sekunden
       auftreten. Harte Detections (Honeypot, gespawnte Waffe, Executor-Hook,
       blacklisted Explosion) haben strikes = 1 und bannen sofort.
    =========================================================================
]]

Config = {}

-- =========================================================================
-- 0. ALLGEMEIN & BANN-NACHRICHT
-- =========================================================================
Config.General = {
    ServerName   = 'MatrisV Roleplay',
    Locale       = 'de',

    -- Debug: ausführliche Konsolenausgabe (F8 / Server-Konsole). Per /msacp umschaltbar.
    Debug        = false,

    -- Test-Modus: ALLE Actions werden auf 'log' heruntergestuft. Ideal zum
    -- Kalibrieren neuer Grenzwerte auf dem Live-Server. Per /msacp umschaltbar.
    TestMode     = false,

    -- Ressourcennamen der Abhängigkeiten (falls umbenannt)
    Resources = {
        esx            = 'es_extended',
        oxInventory    = 'ox_inventory',
        oxLib          = 'ox_lib',
        oxmysql        = 'oxmysql',
        screenshot     = 'screenshot-basic',
    },

    -- Präfix für Chat-/Notify-Nachrichten an Admins
    Prefix = '^1[MatrisV Security]^7',
}

Config.Ban = {
    -- EXAKTE Bann-Nachricht (wird beim Drop UND bei jedem Verbindungsversuch
    -- eines gebannten Spielers angezeigt). Optional ergänzt um die Ban-ID.
    Message = 'Herzlichen Glückwunsch sie haben sich für die schnelle Abschiebung entschieden, Department of MatrisV Security bedankt sich bei ihrem Aufenthalt',

    -- Ban-ID an die Nachricht anhängen (z. B. für Entbannungsanträge)?
    -- Format: "<Message>\n\nBan-ID: MSV-7F3K9Q"
    AppendBanId   = true,
    BanIdPrefix   = 'MSV-',
    BanIdLength   = 6,

    -- Standard-Banndauer in Stunden. 0 = permanent.
    DefaultDurationHours = 0,

    -- Nach einer Bann-Entscheidung werden ALLE weiteren Events/Detections
    -- derselben Source sofort verworfen (kein Webhook-Spam, keine Doppel-Banns).
    LockSourceOnBan = true,

    -- Verzögerung (ms) zwischen Bann-Entscheidung und DropPlayer, damit der
    -- Beweis-Screenshot noch gezogen werden kann. Der Spieler ist in dieser
    -- Zeit bereits "gelockt" (Events werden ignoriert, Entities eingefroren).
    -- 0 = sofortiger Drop ohne Screenshot.
    DropDelayMs           = 1500,
    ScreenshotBeforeDrop  = true,

    -- Beweis-Snapshot, der als JSON in der Ban-Zeile gespeichert wird
    Snapshot = {
        Coords         = true,
        LastEvents     = 25,     -- Anzahl der letzten getriggerten Events (Ringpuffer)
        Inventory      = true,   -- ox_inventory Inhalt
        Money          = true,   -- money / bank / black_money
        Job            = true,
        Vehicle        = true,   -- Modell, Kennzeichen, Mods
        DetectionData  = true,   -- Rohdaten der auslösenden Detection
    },

    -- Beim Bann alle vom Spieler erzeugten Entities löschen
    CleanupEntitiesOnBan = true,
}

-- =========================================================================
-- 1. BERECHTIGUNGEN
-- =========================================================================
Config.Permissions = {
    -- ESX-Gruppen, die als Admin gelten (für Bypass-Ausnahmen, NICHT für /msacp)
    AdminGroups = { 'admin', 'superadmin' },

    -- ACE-Permission als Alternative zu ESX-Gruppen
    -- server.cfg:  add_ace group.admin matrisv.ac.admin allow
    AdminAce    = 'matrisv.ac.admin',

    -- Admins sind NICHT generell immun. Nur die hier gelisteten Module werden für
    -- Admins übersprungen (Admin-Menü-Noclip, Spectate, Unsichtbarkeit, ...).
    -- Harte Detections (Executor, Honeypots, Ressourcen-Injektion) gelten IMMER.
    AdminExemptModules = {
        'noclip', 'freecam', 'teleport', 'speed', 'spectate', 'invisible',
        'godmode', 'superjump', 'vehicle_spawn', 'entity_spawn',
    },

    -- Admin-Immunität nur, wenn das Admin-Menü aktiv ist (Client-Bypass-Export
    -- 'SetAdminDuty' bzw. StateBag 'msac:adminDuty'). true = sicherer.
    AdminExemptOnlyOnDuty = true,
}

-- =========================================================================
-- 2. DATENBANK, JSON-FALLBACK & BACKUPS
-- =========================================================================
Config.Database = {
    UseMySQL = true,           -- false = ausschließlich JSON (nicht empfohlen)

    -- Tabellennamen (werden beim Start automatisch angelegt, siehe sql/install.sql)
    Tables = {
        bans          = 'msac_bans',
        hwidTokens    = 'msac_hwid_tokens',   -- 1 Zeile pro Einzel-Token -> schnelles Matching
        identities    = 'msac_identities',    -- alle je gesehenen Identifier/Token-Sets pro Account
        links         = 'msac_account_links', -- Verknüpfungen (gemeinsame Tokens/IP) zwischen Accounts
        vpnState      = 'msac_vpn_state',     -- persistenter VPN-Join-/Strike-Zustand
        vpnCache      = 'msac_vpn_cache',
        panelUsers    = 'msac_panel_users',   -- berechtigte Discord-IDs für /msacp
        moduleState   = 'msac_module_state',  -- persistente Modul-Schalter
        auditLog      = 'msac_audit_log',
        alerts        = 'msac_alerts',        -- Spoof-/Evader-/Duplicate-/Geld-Alarme
        detections    = 'msac_detections',    -- alle Detections (auch unter Strike-Schwelle)
    },

    -- JSON-Fallback: wird IMMER parallel geschrieben und bei DB-Ausfall gelesen
    Json = {
        Enabled = true,
        Path    = 'data/',          -- relativ zur Resource
        Files   = {
            bans        = 'bans.json',
            panelUsers  = 'panel_users.json',
            moduleState = 'module_state.json',
            vpnState    = 'vpn_state.json',
        },
    },

    -- Automatischer Backup-Export (SQL -> JSON-Datei)
    Backup = {
        Enabled        = true,
        IntervalHours  = 6,
        KeepLast       = 14,         -- ältere Backups werden gelöscht
        Path           = 'data/backups/',
        IncludeTables  = { 'bans', 'hwidTokens', 'identities', 'links', 'panelUsers', 'moduleState' },
    },
}

-- =========================================================================
-- 3. DISCORD (WEBHOOKS, EMBEDS, BOT-API)
-- =========================================================================
Config.Discord = {
    Enabled = true,

    -- Webhooks pro Kategorie. Leer = Kategorie wird nicht gesendet.
    Webhooks = {
        bans        = '',   -- Banns (inkl. IP, VPN-Status, Ban-ID, Grund, Identifier, HWID-Tokens, Screenshot)
        unbans      = '',
        detections  = '',   -- Detections unterhalb der Bann-Schwelle / Warnungen
        money       = '',   -- Geld-Anomalien
        joins       = '',   -- Join-Prüfungen: VPN, Spoof, Ban-Evader, Duplicate-HWID
        screenshots = '',   -- manuelle Screenshots / Live-Watch
        panel       = '',   -- Audit-Log aller /msacp-Aktionen
        stats       = '',   -- tägliche Statistiken
    },

    BotName   = 'MatrisV Security',
    AvatarUrl = '',

    Colors = {
        ban     = 15158332,  -- rot
        unban   = 3066993,   -- grün
        warn    = 15105570,  -- orange
        info    = 3447003,   -- blau
        vpn     = 10038562,  -- lila
        money   = 15844367,  -- gold
    },

    -- Felder im Bann-Embed
    BanEmbed = {
        ShowIp          = true,   -- Spieler-IP klar ausgeben (Anforderung)
        ShowVpnStatus   = true,
        ShowIdentifiers = true,   -- license, license2, discord, steam, xbl, live, fivem
        ShowHwidTokens  = true,
        MaxTokensShown  = 10,     -- Discord-Feldlimit 1024 Zeichen; Rest in Anhang (.txt)
        AttachTokenFile = true,   -- vollständige Token-Liste als .txt-Anhang
        AttachScreenshot= true,
        MentionRoleId   = '',     -- optional: Rolle bei Bann pingen
    },

    -- Bot-API: Ein externer Discord-Bot ruft HTTP-Endpunkte dieser Resource auf
    -- (SetHttpHandler -> http://<server-ip>:30120/matrisv_anticheat/api/...).
    -- Unterstützt: ban, unban (per Ban-ID), check (Spieler-/Ban-Info),
    -- whitelist (Panel-Discord-IDs), stats.
    BotApi = {
        Enabled         = false,
        -- Langer zufälliger Schlüssel; der Bot sendet ihn im Header
        -- 'X-MSAC-Key'. NIEMALS committen – besser per Convar setzen:
        -- set msac_bot_api_key "..." (wird bevorzugt, wenn gesetzt)
        ApiKey          = '',
        ApiKeyConvar    = 'msac_bot_api_key',
        AllowedIps      = { },   -- leer = alle; empfohlen: IP des Bot-Hosts
        -- Nur diese Discord-IDs dürfen über den Bot handeln (zusätzlich zu den
        -- Panel-IDs). Der Bot muss die ausführende User-ID mitsenden.
        RequirePanelUser = true,
        RateLimitPerMinute = 30,
    },

    -- Tägliche Statistik (Serverzeit, 24h-Format)
    DailyStats = {
        Enabled = true,
        Time    = '04:00',
    },
}

-- =========================================================================
-- 4. SICHERHEITSKERN
-- =========================================================================
Config.Security = {
    -- Dynamische Event-Namen: Beim Serverstart werden zufällige Namen für alle
    -- internen AC-Events generiert. Der Client erfährt sie erst nach dem
    -- Handshake (Einmal-Token, an Source gebunden, kurze Gültigkeit).
    Obfuscation = {
        Enabled            = true,
        EventNameLength    = 24,
        HandshakeTimeoutMs = 60000,   -- Kein Handshake in dieser Zeit -> Kick (Detection 'handshake_timeout')
        HandshakeAction    = 'kick',
        -- Event-Namen zur Laufzeit rotieren (Minuten, 0 = nie). Alte Namen
        -- bleiben 30s als Honeypot aktiv -> wer sie danach noch triggert, wird gebannt.
        RotateMinutes      = 60,
        StaleNameAction    = 'ban',
    },

    -- Heartbeat mit rotierenden Tokens (Thread-Stop/Pause-Schutz)
    Heartbeat = {
        Enabled          = true,
        IntervalMs       = 10000,   -- Client sendet alle 10s
        JitterMs         = 3000,    -- zufälliger Versatz gegen Timing-Muster
        TimeoutMs        = 45000,   -- kein gültiger Heartbeat -> Strike
        MaxMissed        = 3,       -- aufeinanderfolgende Timeouts bis Action
        MissedAction     = 'kick',  -- 'kick' statt 'ban', da Lags/Ladebildschirme möglich
        InvalidTokenAction = 'ban', -- falscher/wiederverwendeter Token = Manipulation
        -- Desync-Trap: Der Server sendet gelegentlich bewusst einen "Köder-Token",
        -- der NICHT beantwortet werden darf. Wer ihn beantwortet (Replay-Bot,
        -- gefälschter Heartbeat), wird gebannt.
        DesyncTrap       = true,
        DesyncTrapChance = 0.08,
        -- Pausen-Toleranz (Alt-Tab, Pausemenü, Ladebildschirm)
        PauseGraceMs     = 120000,
    },

    -- Dynamisches Nachladen der Client-Detections (Anti-Lua-Dump)
    Payload = {
        Enabled        = true,
        ChunkSize      = 4096,     -- Bytes pro Event-Paket
        XorObfuscate   = true,     -- leichte Verschleierung beim Transport (kein Krypto-Ersatz!)
        DelayAfterSpawnMs = 15000, -- erst nach Spawn nachladen (Lua-Dumper greifen meist beim Join)
        -- Wenn der Client das Laden nicht bestätigt -> Action
        LoadTimeoutMs  = 90000,
        LoadFailAction = 'kick',
    },

    -- Bypass-Exports (temporäre Ausnahmen für Garagen, Housing, Admin-Menü, Jobs)
    Bypass = {
        -- Nur diese Ressourcen dürfen die Bypass-Exports aufrufen. Aufrufe aus
        -- anderen Ressourcen werden geloggt und ignoriert.
        AllowedResources = {
            'esx_garage', 'esx_property', 'esx_policejob', 'esx_ambulancejob',
            'esx_mechanicjob', 'esx_adminmenu', 'ox_inventory',
        },
        MaxDurationMs = 30000,   -- Bypass verfällt automatisch (Sicherheitsnetz)
        -- Bypass-Typen, die gesetzt werden können
        Types = {
            'teleport', 'noclip', 'invisible', 'godmode', 'vehicle_spawn',
            'vehicle_mods', 'freeze', 'speed', 'health', 'armor', 'money',
            'entity_spawn', 'weapon_give', 'all',
        },
    },
}

-- =========================================================================
-- 5. JOIN: HWID / IDENTITÄT / SPOOF / BAN-EVADER
-- =========================================================================
Config.Identity = {
    Enabled = true,

    -- Welche Identifier gesammelt und gegen Banns geprüft werden
    Identifiers = { 'license', 'license2', 'discord', 'steam', 'xbl', 'live', 'fivem', 'ip' },

    -- Alle FiveM-Player-Tokens (GetNumPlayerTokens/GetPlayerToken) sammeln und
    -- einzeln in msac_hwid_tokens speichern.
    CollectPlayerTokens = true,

    -- Zusätzlicher persistenter Client-Fingerprint (Resource-KVP). Wird beim
    -- ersten Join erzeugt, serverseitig signiert und bei jedem Join geprüft.
    -- Fehlt er bei einem bekannten Account plötzlich -> Spoof-Indiz.
    ClientFingerprint = {
        Enabled = true,
        KvpKey  = 'msv_cl_state',    -- unauffälliger Schlüsselname
    },

    -- Erforderliche Identifier (fehlt einer -> Ablehnung beim Join)
    Required = {
        license = true,
        discord = true,    -- Discord muss verbunden sein (für Panel/Ban-Zuordnung)
        steam   = false,
    },

    -- Token-Matching-Score: Jeder Treffer gegen einen gebannten Account addiert
    -- sein Gewicht. Ab AlertScore -> Alarm im Panel/Discord, ab BlockScore ->
    -- Verbindung abgelehnt + automatischer Folge-Bann (verknüpft mit alter Ban-ID).
    Matching = {
        Weights = {
            license       = 100,   -- direkter Treffer = sicher
            license2      = 100,
            discord       = 100,
            steam         = 100,
            xbl           = 80,
            live          = 80,
            fivem         = 100,
            hwid_token    = 35,    -- pro übereinstimmendem Einzel-Token
            fingerprint   = 100,   -- KVP-Fingerprint eines gebannten Accounts
            ip            = 25,    -- IP allein ist schwach (CGNAT, WG, Familie)
            ip_subnet     = 10,    -- gleiches /24 (IPv4) bzw. /64 (IPv6)
        },
        AlertScore = 50,
        BlockScore = 100,
        -- Anzahl gleicher HWID-Tokens, ab der ohne weitere Indizien geblockt wird
        HardTokenMatches = 3,
        -- Teil-Token-Matching: gleicher Token-Typ (Präfix vor ':') + gleicher Hash
        -- zählt; neue Token-Typen werden nicht als "fehlend" gewertet.
        PartialMatching = true,
        -- Treffer auch über verknüpfte Accounts verfolgen (A teilt Token mit B,
        -- B ist gebannt). Tiefe 1 = nur direkte Verknüpfungen.
        LinkDepth = 1,
    },

    -- Spoof-Anomalien
    Spoof = {
        Enabled = true,
        -- Normale Clients liefern i. d. R. 5+ Tokens. Deutlich weniger = verdächtig.
        MinTokenCount       = 3,
        LowTokenAction      = 'warn',    -- 'kick' möglich, aber Gefahr bei Linux/Proton
        -- Bekannter Account (license) mit komplett neuem Token-Set (0 Überschneidung)
        FullTokenRotationAction = 'warn',
        -- Re-Join-Muster: Verbindung innerhalb RejoinWindow nach Bann/Kick mit
        -- frischen Tokens + gleicher IP/Subnet oder verknüpftem Account
        RejoinWindowMinutes = 120,
        RejoinPatternAction = 'block',   -- 'block' = Verbindung ablehnen + Alarm
        -- Fingerprint fehlt bei bekanntem Account
        MissingFingerprintAction = 'warn',
    },

    -- Doppelte Identifier/Tokens gleichzeitig online (Shared-HWID / Multi-Account)
    Duplicates = {
        Enabled      = true,
        CheckOnline  = true,     -- gegen aktuell verbundene Spieler
        CheckHistory = true,     -- gegen msac_identities (andere Accounts mit gleichen Tokens)
        Action       = 'warn',   -- Familien/WG -> nur Alarm, Admin entscheidet
    },
}

-- =========================================================================
-- 6. JOIN: VPN-WORKFLOW
-- =========================================================================
Config.VPN = {
    Enabled = true,

    -- Provider werden der Reihe nach abgefragt; der erste erfolgreiche zählt.
    -- Bei Ausfall aller Provider greift FailOpen.
    Providers = {
        {
            name    = 'proxycheck',
            enabled = true,
            -- https://proxycheck.io – Key per Convar setzen: set msac_proxycheck_key "..."
            keyConvar = 'msac_proxycheck_key',
            url     = 'https://proxycheck.io/v2/%s?key=%s&vpn=3&risk=1',
            timeoutMs = 4000,
        },
        {
            name    = 'iphub',
            enabled = false,
            keyConvar = 'msac_iphub_key',
            url     = 'https://v2.api.iphub.info/ip/%s',
            timeoutMs = 4000,
        },
        {
            name    = 'ipapi',       -- ip-api.com (kostenlos nur HTTP, Felder proxy/hosting)
            enabled = true,
            url     = 'http://ip-api.com/json/%s?fields=status,proxy,hosting,isp,org,as,countryCode',
            timeoutMs = 4000,
        },
    },

    -- Welche Merkmale als "VPN aktiv" gelten
    Flags = {
        vpn        = true,
        proxy      = true,
        hosting    = true,   -- Datacenter/Hosting-ASN
        tor        = true,
        riskScore  = 66,     -- proxycheck risk >= Wert (0 = deaktiviert)
    },

    -- Ergebnis-Cache (DB + Memory)
    CacheMinutes = 360,

    -- Alle Provider ausgefallen: true = Spieler darf rein (geloggt), false = abgelehnt
    FailOpen = true,

    -- Ausnahmen
    Whitelist = {
        Ips          = { '127.0.0.1' },
        Asns         = { },            -- z. B. 'AS3320' falls ein ISP falsch erkannt wird
        Licenses     = { },
        DiscordIds   = { },            -- ohne 'discord:'-Präfix
        SkipPanelUsers = true,         -- Panel-Nutzer werden nicht geprüft
        SkipAdmins     = false,
    },

    -- Persistenter Zustand pro Account (license), NICHT pro Session
    -- (Tabelle msac_vpn_state: first_vpn_join, repeat_count, last_ip, last_check, ...)
    PersistPerAccount = true,

    -- ERSTER Join mit aktivem VPN: Frist, um das VPN auszuschalten
    FirstJoin = {
        GraceMinutes   = 10,
        ShowNotify     = true,   -- dezente ox_lib-Benachrichtigung inkl. Restzeit
        NotifyText     = 'Es wurde ein aktives VPN erkannt. Bitte deaktiviere es innerhalb von %d Minuten.',
        KickMessage    = 'MatrisV Security: Die Frist zum Deaktivieren deines VPN ist abgelaufen. Bitte verbinde dich ohne VPN neu.',
    },

    -- JEDER ERNEUTE Join mit aktivem VPN: roter Warnbildschirm
    RepeatJoin = {
        WarnMinutes    = 5,
        ScreenText     = 'Schalten Sie bitte ihr VPN aus',
        ScreenSubText  = 'Verbleibende Zeit bis zur Trennung:',
        ShowCountdown  = true,
        -- Timer wird SERVERSEITIG geführt; der Client zeigt nur an. Ein Client,
        -- der den Screen schließt/manipuliert, wird trotzdem bei Ablauf gekickt.
        BlockInput     = false,  -- true = Spieler kann während des Screens nicht spielen
        KickMessage    = 'MatrisV Security: Du wurdest gekickt, da dein VPN weiterhin aktiv war. Bitte verbinde dich ohne VPN.',
        -- Ab so vielen Wiederholungen zusätzlich Alarm im Panel/Discord
        AlertAfterRepeats = 3,
    },

    -- Live-Recheck während der Frist. Hinweis: Die Spiel-Verbindung behält
    -- ihren ursprünglichen Endpoint; daher prüft der Client über die NUI
    -- regelmäßig einen HTTP-Endpunkt DIESES Servers (SetHttpHandler). Der
    -- Server liest die Quell-IP dieser HTTP-Anfrage selbst aus (kein
    -- clientseitig gemeldeter Wert -> nicht fälschbar) und prüft sie erneut.
    -- Ist sie sauber, wird der Screen automatisch ausgeblendet.
    LiveRecheck = {
        Enabled       = true,
        IntervalSec   = 30,
        Endpoint      = '/vpncheck',      -- -> http://<server>/matrisv_anticheat/vpncheck
        -- Nur setzen, wenn der Server hinter einem Reverse-Proxy steht und dieser
        -- X-Forwarded-For setzt. Sonst MUSS das false bleiben (sonst fälschbar).
        TrustForwardedFor = false,
    },

    -- IP-Transparenz
    ShowIpInPanel   = true,    -- IP für ALLE Panel-Nutzer sichtbar (Anforderung)
    ShowIpInWebhook = true,
}

-- =========================================================================
-- 7. MODUL-SCHALTER (MASTER-LISTE)
--    Diese Werte sind die Standardwerte. Änderungen über /msacp werden in
--    msac_module_state gespeichert und überschreiben diese Werte persistent
--    (auch über Restart und Lockdown hinweg).
-- =========================================================================
Config.Modules = {
    -- Server
    honeypots         = true,
    ratelimit         = true,
    entities          = true,
    attachments       = true,
    explosions        = true,
    ptfx              = true,
    projectiles       = true,
    statebags         = true,
    weapons           = true,
    inventory         = true,
    money             = true,
    jobs              = true,
    combat_server     = true,   -- weaponDamageEvent: Reichweite, Schaden, Sichtlinie
    screenshot        = true,
    identity          = true,
    vpn               = true,

    -- Client
    godmode           = true,
    healing           = true,
    noclip            = true,
    freecam           = true,
    teleport          = true,
    speed             = true,
    superjump         = true,
    falldamage        = true,
    timedrift         = true,
    handcuff          = true,
    freeze            = true,
    ragdoll           = true,
    ped_modifiers     = true,
    vehicle           = true,
    spectate          = true,
    invisible         = true,
    dead_actions      = true,
    silentaim         = true,
    aimbot            = true,
    norecoil          = true,
    rapidfire         = true,
    weapon_modifiers  = true,
    impossible_states = true,
    bait_entities     = true,
    bait_variables    = true,
    hitbox            = true,
    executor          = true,
    resources         = true,
    nui_guard         = true,
}

-- =========================================================================
-- 8. SERVER-MODULE
-- =========================================================================

-- ---------- 8.1 Waffen & Munition (Abgleich mit ox_inventory) -------------
Config.Weapons = {
    -- giveWeaponEvent/removeWeaponEvent kommen von Clients -> immer canceln.
    -- Legitime Waffen kommen ausschließlich über ox_inventory.
    CancelGiveWeaponEvent   = true,
    GiveWeaponEventAction   = 'ban',
    CancelRemoveWeaponEvent = true,
    RemoveWeaponEventAction = 'log',

    -- Waffe in der Hand (GetSelectedPedWeapon) muss der aktuell ausgerüsteten
    -- ox_inventory-Waffe entsprechen (exports.ox_inventory:GetCurrentWeapon).
    SlotCheck = {
        Enabled      = true,
        IntervalMs   = 3000,
        GraceMs      = 2500,         -- Wechselanimation / Netzwerk-Latenz
        Strikes      = 2,
        Action       = 'ban',
    },

    -- Waffen, die ohne Inventar-Item erlaubt sind
    AllowedWithoutItem = {
        'WEAPON_UNARMED', 'WEAPON_FALL', 'WEAPON_RAMMED_BY_CAR', 'WEAPON_RUN_OVER_BY_CAR',
        'GADGET_PARACHUTE', 'WEAPON_EXPLOSION', 'WEAPON_DROWNING', 'WEAPON_FIRE',
    },

    -- Komplett verbotene Waffen (auch wenn im Inventar)
    Blacklisted = {
        'WEAPON_RAILGUN', 'WEAPON_RAILGUNXM3', 'WEAPON_MINIGUN', 'WEAPON_RPG',
        'WEAPON_HOMINGLAUNCHER', 'WEAPON_GRENADELAUNCHER', 'WEAPON_COMPACTLAUNCHER',
        'WEAPON_STICKYBOMB', 'WEAPON_PIPEBOMB', 'WEAPON_PROXMINE', 'WEAPON_RAYPISTOL',
        'WEAPON_RAYCARBINE', 'WEAPON_RAYMINIGUN', 'WEAPON_EMPLAUNCHER', 'WEAPON_FIREWORK',
        'WEAPON_STUNGUN_MP',
    },
    BlacklistedAction = 'ban',

    -- Munition: Server vergleicht gemeldeten Verbrauch (Schüsse) mit der
    -- Munitions-Metadaten der ox_inventory-Waffe.
    Ammo = {
        Enabled            = true,
        -- Schüsse ohne Munitionsabnahme -> Infinite Ammo
        InfiniteAmmoShots  = 15,
        InfiniteAmmoAction = 'ban',
        -- Gemeldete Munition > Magazin/Inventar-Bestand + Toleranz
        OverflowTolerance  = 2,
        OverflowAction     = 'ban',
        -- Nachladen ohne Munitions-Item im Inventar
        ReloadWithoutAmmoAction = 'ban',
    },
}

-- ---------- 8.2 ox_inventory Hooks & Item-Schutz --------------------------
Config.Inventory = {
    Hooks = {
        swapItems  = true,
        createItem = true,
        buyItem    = true,
        craftItem  = true,
    },

    -- Maximale Distanz (m) zwischen Spieler und Stash/Drop/Kofferraum/Handschuhfach/
    -- anderem Spieler beim Verschieben von Items (Remote-Loot-Schutz)
    MaxDistance = {
        stash     = 8.0,
        drop      = 6.0,
        trunk     = 6.0,
        glovebox  = 4.0,
        player    = 4.0,
        shop      = 10.0,
        crafting  = 6.0,
    },
    RemoteLootAction = 'ban',
    RemoteLootStrikes = 2,          -- ox-Positionsdaten können minimal hinken

    -- Rate-Limit für Item-Verschiebungen
    SwapRateLimit = { max = 12, perSeconds = 1, action = 'kick' },

    -- Parallel-Lock: Ein Stash/Drop darf nicht von derselben Source in mehreren
    -- Inventaren gleichzeitig offen sein (Dupe-Schutz)
    ParallelLock = { enabled = true, action = 'ban' },

    -- Gewicht/Slot-Konsistenz nach jeder Transaktion prüfen
    WeightCheck  = { enabled = true, tolerance = 0, action = 'warn' },

    -- Items, die NIEMALS im Spieler-Inventar auftauchen dürfen
    ForbiddenItems = { 'admin_card', 'dev_tool' },
    ForbiddenItemAction = 'ban',

    -- Nur diese Ressourcen dürfen Items erzeugen (AddItem / createItem-Hook)
    AllowedCreateResources = {
        'ox_inventory', 'es_extended', 'esx_ambulancejob', 'esx_policejob',
        'esx_jobs', 'esx_shops', 'esx_mechanicjob',
    },
    UnknownCreateAction = 'log',     -- erst loggen, bis die Liste vollständig ist!

    -- Kauf: Preis muss > 0 sein und die Menge pro Kauf begrenzt
    BuyItem = { maxCountPerPurchase = 100, minPrice = 0, action = 'kick' },

    -- Dupe-Heuristik: gleiche Item+Metadaten-Serial in zwei Inventaren
    SerialDupeCheck = { enabled = true, action = 'ban' },
}

-- ---------- 8.3 ESX Geld-Anomalie & Job-Frequenz -------------------------
Config.Money = {
    Enabled  = true,
    Accounts = { 'money', 'bank', 'black_money' },

    -- Zeitfenster-Historie (Sekunden) mit Grenzwerten PRO KONTO.
    -- Zuwachs innerhalb des Fensters > Grenzwert -> Warnung.
    Windows = {
        { seconds = 10, limits = { money = 50000,  bank = 150000,  black_money = 25000  } },
        { seconds = 30, limits = { money = 100000, bank = 300000,  black_money = 50000  } },
        { seconds = 60, limits = { money = 200000, bank = 500000,  black_money = 100000 } },
    },

    -- Einzelner Sprung, der unabhängig vom Fenster sofort auffällt
    SingleJumpLimit = { money = 75000, bank = 250000, black_money = 50000 },

    -- Kontext-Check: Geldänderungen, die aus diesen Ressourcen stammen, gelten als
    -- autorisiert (GetInvokingResource beim xPlayer.addAccountMoney-Wrapper).
    -- Unbekannte Quelle + Grenzwert überschritten = "Beobachtung empfohlen".
    AuthorizedResources = {
        'es_extended', 'esx_society', 'esx_billing', 'esx_jobs', 'esx_banking',
        'ox_inventory', 'esx_shops', 'esx_vehicleshop', 'esx_property',
    },

    -- Action bei Überschreitung (Geld ist fehleranfällig -> standardmäßig nur Warnung)
    Action                = 'warn',
    -- Extrem-Fall (z. B. > 10 Mio in 10s aus unautorisierter Quelle)
    ExtremeLimit          = 10000000,
    ExtremeAction         = 'ban',
    MarkObservation       = true,    -- "Beobachtung empfohlen"-Markierung im Panel

    -- Ingame-/Panel-Warnung an alle verbundenen Admins, deren Discord-ID im
    -- /msacp-Panel eingetragen ist
    NotifyPanelAdmins = {
        Enabled   = true,
        Ingame    = true,    -- ox_lib notify (kompakt: ID, Name, Betrag, Konto, Fenster)
        Panel     = true,    -- Echtzeit-Eintrag im Panel inkl. Schnell-Aktionen
        Discord   = true,    -- zusätzlich Webhook 'money'
        Sound     = true,
        CooldownSec = 20,    -- pro Spieler/Konto, gegen Spam
    },
}

Config.Jobs = {
    Enabled = true,
    -- Maximal erlaubte Job-Wechsel pro Zeitraum
    MaxChanges      = 4,
    PerMinutes      = 10,
    -- Gehaltsänderung (Grade-Wechsel) Mindestabstand
    MinGradeChangeIntervalSec = 20,
    -- Ressourcen, die setJob legitim aufrufen dürfen
    AuthorizedResources = { 'es_extended', 'esx_joblisting', 'esx_society', 'esx_adminmenu' },
    Action = 'warn',
}

-- ---------- 8.4 Entities, Attachments, Fahrzeuge -------------------------
Config.Entities = {
    -- entityCreating: Nur client-erzeugte Script-Entities (popType 7) prüfen.
    -- Server-Entities (CreateVehicleServerSetter etc.) sind nicht betroffen.
    BlockClientCreatedVehicles = false,  -- true = Fahrzeuge NUR serverseitig (empfohlen, wenn alle Scripts das unterstützen)

    BlacklistedVehicles = {
        'rhino', 'khanjali', 'hydra', 'lazer', 'oppressor', 'oppressor2', 'deluxo',
        'scramjet', 'vigilante', 'apc', 'thruster', 'chernobog', 'avenger', 'volatol',
        'bombushka', 'strikeforce', 'akula', 'hunter', 'savage', 'annihilator2',
        'jet', 'cargoplane', 'blimp', 'blimp2', 'blimp3', 'kosatka', 'tug',
    },
    BlacklistedPeds = {
        's_m_y_swat_01', 'u_m_y_zombie_01', 'a_c_chimp', 'u_m_y_juggernaut_01',
        's_m_m_movalien_01', 'u_m_m_jesus_01', 'a_c_killerwhale',
    },
    BlacklistedObjects = {
        -- Crash-/Spam-Props
        'prop_beach_fire', 'prop_windmill_01', 'p_spinning_anus_s', 'stt_prop_ramp_adj_flip_m',
        'prop_fnclink_05crnr1', 'xs_prop_hamburgher_wl', 'prop_cs_dildo_01',
        'apa_mp_apa_crashed_usaf_01a', 'prop_container_01a', 'prop_gold_cont_01',
        'p_cablecar_s', 'stt_prop_stunt_track_start', 'prop_med_jet_01',
        'des_tankercrash_01', 'prop_jetski_ramp_01', 'prop_ld_ferris_wheel',
        'dt1_tc_dufo_core', 'prop_air_bigradar',
    },
    BlacklistAction = 'ban',

    -- Rate-Limits pro Spieler (Erstellungen pro Sekunde)
    RateLimit = {
        vehicles = { max = 3,  perSeconds = 5 },
        peds     = { max = 5,  perSeconds = 5 },
        objects  = { max = 20, perSeconds = 5 },
        action   = 'ban',
        strikes  = 2,
    },

    -- Obergrenze gleichzeitig existierender Entities pro Spieler (Owner)
    PopulationCap = { vehicles = 8, peds = 15, objects = 60, action = 'warn' },

    -- Kennzeichen-Blacklist (Mod-Menü-Signaturen)
    BlacklistedPlates = { 'ESX', 'MENU', 'EULEN', 'REDENGIN', 'LYNX', 'SKID', 'HAMMAFIA', 'BRUTAN' },
    BlacklistedPlateAction = 'ban',

    -- Fahrzeug-Spawn-Ownership-Kette: Fahrzeug muss von einer autorisierten
    -- Ressource (Server-Export) angekündigt worden sein, bevor der Client es
    -- erzeugt. Nicht angekündigte Spawns -> Löschen + Action.
    OwnershipChain = {
        Enabled = true,
        AnnounceTtlMs = 10000,
        AuthorizedResources = { 'esx_vehicleshop', 'esx_garage', 'esx_policejob', 'esx_ambulancejob', 'esx_mechanicjob', 'esx_jobs', 'esx_adminmenu' },
        Action = 'log',      -- erst auf 'ban' stellen, wenn alle Spawner angepasst sind!
    },

    -- Fahrzeuge mit Waffen/Turrets (Vehicle-Weapon-Check)
    VehicleWeapons = {
        Enabled = true,
        AllowedModels = { 'police', 'police2', 'fbi' },  -- falls z. B. Spikes-Systeme
        Action = 'ban',
    },

    -- Admin-Entity-Cleanup (/msacp): Radius & Filter
    Cleanup = {
        DefaultRadius      = 0,         -- 0 = gesamte Map
        DeleteOrphanedOnly = true,      -- nur Entities ohne gültigen Spieler-Owner / von gebannten Spielern
        IncludeBlacklisted = true,
    },
}

Config.Attachments = {
    Enabled = true,
    -- Max. an den eigenen Ped angehängte Objekte (Kleidungs-Props zählen nicht)
    MaxAttachedToSelf    = 6,
    -- Anhängen von Entities an FREMDE Spieler -> immer verboten
    AttachToOtherPlayerAction = 'ban',
    -- Objekte, die legit angehängt werden (Handy, Kisten, Rucksack, Trage, ...)
    Whitelist = { 'prop_npc_phone_02', 'prop_cs_box_clothes', 'hei_prop_heist_box', 'prop_ld_flow_bottle', 'v_med_emptybed' },
    SpamAction = 'ban',
}

-- ---------- 8.5 Explosionen, PTFX, Projektile -----------------------------
Config.Explosions = {
    Enabled = true,
    -- Explosionstypen (eExplosionTag), die NIE von Spielern kommen dürfen
    BlacklistedTypes = {
        [0]  = true,  -- GRENADE
        [1]  = true,  -- GRENADELAUNCHER
        [2]  = true,  -- STICKYBOMB
        [4]  = true,  -- ROCKET
        [5]  = true,  -- TANKSHELL
        [18] = true,  -- BULLET (explosive ammo)
        [19] = true,  -- SMOKEGRENADELAUNCHER
        [25] = true,  -- PLANE_ROCKET
        [32] = true,  -- VEHICLE_BULLET
        [36] = true,  -- RAILGUN
        [37] = true,  -- BLIMP2
        [38] = true,  -- FIREWORK
        [59] = true,  -- ORBITAL_CANNON
        [70] = true,  -- RAYGUN
    },
    BlacklistedTypeAction = 'ban',

    -- Unsichtbar (isInvisible) oder lautlos (isAudible=false) -> klar Cheat
    InvisibleAction = 'ban',
    SilentAction    = 'ban',

    -- Schadens-Skalierung > Wert
    MaxDamageScale = 1.0,

    -- Spam: Explosionen pro Spieler
    RateLimit = { max = 3, perSeconds = 10, action = 'ban' },

    -- Fahrzeug-Explosionsketten (viele Fahrzeugexplosionen in kurzer Zeit)
    VehicleChain = { max = 4, perSeconds = 5, action = 'ban' },

    -- Fake-Owner: ownerNetId passt nicht zum Absender
    FakeOwnerAction = 'ban',

    -- Max. Distanz Explosion <-> Absender (m)
    MaxDistance = 250.0,
    DistanceAction = 'ban',

    -- Immer canceln und nur legit Typen serverseitig zulassen (Fahrzeugexplosion durch Schaden etc.)
    CancelAll = false,
}

Config.PTFX = {
    Enabled  = true,
    RateLimit = { max = 10, perSeconds = 5, action = 'kick' },
    MaxScale = 3.0,
    ScaleAction = 'ban',
    BlacklistedAssets = { 'scr_rcbarry2', 'scr_xm_orbital', 'scr_ch_finale', 'proj_xmas_firework', 'scr_indep_fireworks' },
    BlacklistedAssetAction = 'ban',
}

Config.Projectiles = {
    Enabled   = true,
    RateLimit = { max = 6, perSeconds = 5, action = 'ban' },
    -- Projektil muss zur ausgerüsteten ox_inventory-Waffe passen
    RequireEquippedWeapon = true,
    MismatchAction = 'ban',
}

-- ---------- 8.6 StateBags -------------------------------------------------
-- Clients dürfen diese Keys NICHT selbst setzen. Änderungen durch Clients
-- werden zurückgesetzt und geflaggt. allowedResources = Ressourcen, die den
-- Key serverseitig setzen dürfen (nur zur Dokumentation/Audit).
Config.StateBags = {
    Enabled = true,
    Protected = {
        isDead      = { action = 'ban',  revert = true },
        dead        = { action = 'ban',  revert = true },
        handcuffed  = { action = 'ban',  revert = true },
        isCuffed    = { action = 'ban',  revert = true },
        isFrozen    = { action = 'ban',  revert = true },
        fuel        = { action = 'warn', revert = true, max = 100.0 },
        invBusy     = { action = 'warn', revert = true },
        instance    = { action = 'ban',  revert = true },
        ['msac:adminDuty'] = { action = 'ban', revert = true },
        ['msac:frozen']    = { action = 'ban', revert = true },
    },
    -- Max. Größe eines einzelnen StateBag-Werts (Bytes) -> Crash-/Spam-Schutz
    MaxValueSize = 8192,
    OversizeAction = 'ban',
    -- Max. Änderungen pro Sekunde pro Spieler
    RateLimit = { max = 30, perSeconds = 1, action = 'kick' },
}

-- ---------- 8.7 Event-/NUI-/Callback-Rate-Limiter ------------------------
Config.RateLimit = {
    Enabled = true,
    -- Gesamte Server-Events pro Spieler
    GlobalEvents   = { max = 60, perSeconds = 1, action = 'kick' },
    -- Pro einzelnem Eventnamen (Standard), Overrides darunter
    PerEvent       = { max = 15, perSeconds = 1, action = 'kick' },
    EventOverrides = {
        ['ox_inventory:swapItems'] = { max = 12, perSeconds = 1 },
        ['esx:onPlayerSpawn']      = { max = 2,  perSeconds = 10 },
    },
    -- ox_lib Callbacks
    Callbacks      = { max = 20, perSeconds = 1, action = 'kick' },
    -- NUI-Messages unserer eigenen UI
    NuiMessages    = { max = 25, perSeconds = 1, action = 'kick' },
    -- Events, die nie rate-limitiert werden
    Ignore = { 'playerJoining', 'playerDropped' },
}

-- ---------- 8.8 Honeypots -------------------------------------------------
-- Diese Events werden als Fallen registriert. Wer sie triggert, wird gebannt.
-- WICHTIG: Ein Honeypot wird automatisch NICHT registriert, wenn die bei
-- `skipIfStarted` angegebene Ressource läuft (sonst Fehlbanns!).
Config.Honeypots = {
    Enabled = true,
    Action  = 'ban',

    Events = {
        -- Klassische, von Mod-Menüs missbrauchte ESX-Events (Legacy)
        { name = 'esx_truckerjob:pay',               skipIfStarted = 'esx_truckerjob' },
        { name = 'esx_garbagejob:pay',               skipIfStarted = 'esx_garbagejob' },
        { name = 'esx_pizza:pay',                    skipIfStarted = 'esx_pizza' },
        { name = 'esx_carthief:pay',                 skipIfStarted = 'esx_carthief' },
        { name = 'esx_godirtyjob:pay',               skipIfStarted = 'esx_godirtyjob' },
        { name = 'esx_banksecurity:pay',             skipIfStarted = 'esx_banksecurity' },
        { name = 'esx_slotmachine:sv:2',             skipIfStarted = 'esx_slotmachine' },
        { name = 'esx_jobs:caution',                 skipIfStarted = 'esx_jobs' },
        { name = 'esx_fueldelivery:pay',             skipIfStarted = 'esx_fueldelivery' },
        { name = 'esx_ranger:pay',                   skipIfStarted = 'esx_ranger' },
        { name = 'esx_drugs:startHarvestWeed',       skipIfStarted = 'esx_drugs' },
        { name = 'esx_moneywash:washMoney',          skipIfStarted = 'esx_moneywash' },
        { name = 'esx_society:setJob',               skipIfStarted = 'esx_society' },
        { name = 'esx_dmvschool:addLicense',         skipIfStarted = 'esx_dmvschool' },
        { name = 'esx_policejob:handcuff',           skipIfStarted = 'esx_policejob' },
        { name = 'esx_billing:sendBill',             skipIfStarted = 'esx_billing' },
        { name = 'esx_vehicleshop:setVehicleOwned',  skipIfStarted = 'esx_vehicleshop' },
        { name = 'esx-qalle-jail:jailPlayer',        skipIfStarted = 'esx-qalle-jail' },
        { name = 'esx:giveInventoryItem',            skipIfStarted = nil },  -- in ESX Legacy + ox_inventory nicht mehr genutzt
        { name = 'ox_inventory:giveItem',            skipIfStarted = nil },  -- existiert nicht als Server-Event
        { name = 'ox_inventory:addItem',             skipIfStarted = nil },
        { name = 'ox_inventory:setPlayerInventory',  skipIfStarted = nil },

        -- Reine Köder-Events (existieren nirgendwo legitim)
        { name = 'give_money_admin' },
        { name = 'spawn_vehicle_bypass' },
        { name = 'ac_disable' },
        { name = 'matrisv:admin:giveMoney' },
        { name = 'matrisv:anticheat:disable' },
        { name = 'msac:bypass:set' },
        { name = 'esx:setAdminGroup' },
        { name = 'txAdmin:menu:noclip' },
    },

    -- Köder-Callbacks (ox_lib / ESX)
    Callbacks = { 'esx:getAdminMoney', 'msac:getConfig', 'matrisv:getWebhook' },

    -- Köder-Commands: wer sie ausführt, wird gebannt (Menüs triggern sie gern)
    Commands = { 'acdisable', 'givemoneyall' },
}

-- =========================================================================
-- 9. CLIENT-MODULE
--    Alle Intervalle sind dynamisch: Im Idle (zu Fuß, still, kein Kampf)
--    werden sie mit IdleMultiplier verlängert, um 0.01–0.02 ms Resmon zu halten.
-- =========================================================================
Config.Client = {
    BaseTickMs      = 1000,  -- Basis-Takt der zentralen Scheduler-Schleife
    IdleMultiplier  = 2.5,   -- Intervalle im Idle verlängern
    ActiveMultiplier= 0.5,   -- in Fahrzeug/Kampf verkürzen
    -- Ping-Kompensation: Distanz-/Zeit-Toleranzen werden um diesen Faktor pro
    -- 100ms Ping erhöht (z. B. 0.10 = +10 % pro 100ms)
    PingCompensationPer100ms = 0.10,
}

-- ---------- 9.1 Godmode / Heilung / Rüstung ------------------------------
Config.Godmode = {
    Enabled       = true,
    IntervalMs    = 3000,
    -- GetPlayerInvincible / GetEntityCanBeDamaged / SetEntityProofs
    InvincibleAction = 'ban',
    ProofsAction     = 'ban',
    -- Max-Health / Max-Armor
    MaxHealth  = 200,
    MaxArmor   = 100,
    MaxHealthAction = 'ban',
    -- Schaden erhalten (CEventNetworkEntityDamage), aber keine Health-Abnahme
    -- über mehrere Treffer -> Semi-Godmode
    NoDamageHits     = 6,
    NoDamageAction   = 'ban',
    Strikes          = 2,
    Window           = 60,
}

Config.Healing = {
    Enabled = true,
    -- Zulässige Heilung pro Sekunde ohne Item/Event (natürliche Regeneration)
    MaxRegenPerSecond   = 1.5,
    -- Health-Sprung, der ohne Heil-Item/Event als Auto-Heal gilt
    MaxInstantHeal      = 25,
    MaxInstantArmor     = 10,
    -- ox_inventory-Items, deren Nutzung ein Heil-/Armor-Fenster öffnet
    HealItems  = { bandage = 30, medikit = 200, firstaid = 100, painkillers = 20 },
    ArmorItems = { armour = 100, armor = 100, bulletproof = 100 },
    ItemWindowMs = 8000,
    -- Events/Ressourcen, die legitim heilen (Revive, Krankenhausbett, Admin-Heal)
    AuthorizedEvents = { 'esx_ambulancejob:revive', 'esx_ambulancejob:heal', 'esx_basicneeds:healPlayer' },
    Action  = 'ban',
    Strikes = 2,
    Window  = 120,
}

-- ---------- 9.2 Noclip / Freecam -----------------------------------------
Config.Noclip = {
    Enabled     = true,
    IntervalMs  = 500,
    -- Höhe über Boden ohne Fall/Fallschirm/Fahrzeug/Ragdoll/Klettern
    MaxHeightAboveGround = 5.0,
    -- Bewegung durch Geometrie: Raycast vorher->nachher trifft Wand, Spieler ist durch
    WallPassCheck = true,
    -- Kollision deaktiviert (GetEntityCollisionDisabled)
    CollisionDisabledAction = 'ban',
    -- Historie: Anzahl verdächtiger Samples innerhalb des Fensters
    HistorySamples = 6,
    Action  = 'ban',
    Strikes = 3,
    Window  = 30,
}

Config.Freecam = {
    Enabled     = true,
    IntervalMs  = 1000,
    -- Distanz Gameplay-Kamera <-> Ped (m). Fahrzeuge/Flugzeuge haben eigene Werte.
    MaxCamDistanceOnFoot   = 12.0,
    MaxCamDistanceVehicle  = 35.0,
    MaxCamDistanceAircraft = 60.0,
    -- Scripted Cams (Kleiderladen, Charakter-Erstellung, Cutscenes) sind ausgenommen,
    -- solange IsCamRendering(eigene Cam) bzw. Bypass gesetzt ist.
    IgnoreScriptedCams = true,
    Action  = 'ban',
    Strikes = 3,
    Window  = 20,
}

-- ---------- 9.3 Teleport / Speed / Superjump / Fall / Zeit ----------------
Config.Teleport = {
    Enabled     = true,
    IntervalMs  = 500,
    MaxDistanceOnFoot  = 25.0,   -- m pro Tick
    MaxDistanceVehicle = 120.0,
    MaxDistanceFalling = 60.0,
    -- Server-seitige Gegenprüfung über GetEntityCoords (OneSync) – der Client
    -- kann seine gemeldete Position nicht fälschen.
    ServerSideVerify = true,
    Action  = 'ban',
    Strikes = 2,
    Window  = 15,
}

Config.Speed = {
    Enabled    = true,
    IntervalMs = 1000,
    MaxOnFoot  = 11.0,      -- m/s (Sprint ~7.1; Toleranz für Rutschen/Gefälle)
    MaxSwimming= 6.0,
    MaxVehicle = {          -- m/s pro Fahrzeugklasse (GetVehicleClass)
        default = 90.0, [8] = 85.0 --[[Motorrad]], [13] = 25.0 --[[Fahrrad]],
        [14] = 45.0 --[[Boot]], [15] = 140.0 --[[Heli]], [16] = 250.0 --[[Flugzeug]],
        [21] = 60.0 --[[Zug]],
    },
    -- Vergleich mit GetVehicleEstimatedMaxSpeed * Faktor
    EstimatedMaxSpeedFactor = 1.45,
    Action  = 'ban',
    Strikes = 3,
    Window  = 30,
}

Config.SuperJump = {
    Enabled       = true,
    MaxJumpHeight = 2.6,   -- m Zuwachs während IsPedJumping
    Action  = 'ban',
    Strikes = 2,
    Window  = 30,
}

Config.FallDamage = {
    Enabled          = true,
    MinFallHeight    = 12.0,   -- ab dieser Fallhöhe MUSS Schaden/Ragdoll entstehen
    IgnoreParachute  = true,
    IgnoreWater      = true,
    Action  = 'ban',
    Strikes = 2,
    Window  = 120,
}

Config.TimeDrift = {
    Enabled          = true,
    -- Vergleich Client-GetGameTimer-Delta vs. Server-os.time/GetGameTimer-Delta
    -- zwischen zwei Heartbeats. Speedhacks beschleunigen die Client-Uhr.
    MaxDriftPercent  = 12.0,
    MinSamples       = 5,
    -- FPS-/Frame-Anomalie (GetFrameTime). Nur Indiz, kein alleiniger Bann.
    FpsAnomaly       = { maxFps = 1000, minFrameTime = 0.0005, action = 'log' },
    Action  = 'kick',
    Strikes = 3,
    Window  = 120,
}

-- ---------- 9.4 Handschellen & Freeze (WICHTIG) ---------------------------
Config.Handcuff = {
    Enabled = true,

    -- !!! Auf diesem Server dürfen Spieler in Handschellen normal laufen/gehen !!!
    -- Bewegung (Gehen, Laufen, Sprinten, Positionsänderung) wird NIE geflaggt.
    -- Diese Option ist fest auf false und nur zur Dokumentation vorhanden.
    FlagMovement = false,

    -- Quellen für den Handcuff-Status (die erste vorhandene gewinnt)
    StateBagKeys = { 'handcuffed', 'isCuffed' },
    -- Alternativ ESX-Events (esx_policejob)
    CuffEvents   = { 'esx_policejob:handcuff' },
    UncuffEvents = { 'esx_policejob:unrestrain' },

    -- Verbotene Aktionen in Handschellen
    Forbidden = {
        weaponDrawn  = { enabled = true, action = 'ban', graceMs = 1500 }, -- Waffe ziehen/halten (außer WEAPON_UNARMED)
        shooting     = { enabled = true, action = 'ban' },
        melee        = { enabled = true, action = 'ban' },                -- Schlagen/Nahkampf
        driving      = { enabled = true, action = 'ban', graceMs = 3000 }, -- als FAHRER steuern
        -- Beifahrer/Rückbank (Abtransport durch Polizei) ist erlaubt!
    },

    -- Handcuff-State verschwindet ohne Polizei-/Item-Event (Self-Uncuff)
    UnauthorizedUncuff = {
        enabled = true,
        action  = 'ban',
        -- Items/Events, die legitim entfesseln (Dietrich, Schlüssel)
        authorizedItems  = { 'handcuff_key', 'lockpick' },
        authorizedEvents = { 'esx_policejob:unrestrain' },
        windowMs = 5000,
    },
    Strikes = 2,
    Window  = 30,
}

Config.Freeze = {
    Enabled = true,
    -- Server friert über StateBag 'msac:frozen' (oder Bypass-Export) ein.
    -- Positionsänderung > Toleranz während Freeze = FreezeEntityPosition-Bypass.
    StateBagKey     = 'msac:frozen',
    MaxMoveDistance = 1.5,
    Action  = 'ban',
    Strikes = 2,
    Window  = 20,
}

-- ---------- 9.5 Ragdoll / Ped-Modifier ------------------------------------
Config.Ragdoll = {
    Enabled = true,
    -- Nach Taser-Treffer (WEAPON_STUNGUN) muss der Ped innerhalb von X ms ragdollen
    StunExpectRagdollMs = 1500,
    -- CanPedRagdoll == false ohne Bypass (z. B. Admin/Script) -> Indiz
    CanRagdollAction    = 'ban',
    Action  = 'ban',
    Strikes = 2,
    Window  = 120,
}

Config.PedModifiers = {
    Enabled = true,
    -- Erlaubte Ped-Modelle (Freemode + Job-Peds). Leer = alle außer Blacklist.
    AllowedModels = { 'mp_m_freemode_01', 'mp_f_freemode_01' },
    EnforceAllowedModels = false,     -- true nur, wenn kein Ped-Menü genutzt wird
    -- Bewegungs-/Lauf-Multiplikatoren
    MaxRunSprintMultiplier  = 1.0,    -- SetRunSprintMultiplierForPlayer
    MaxSwimMultiplier       = 1.0,
    MaxMeleeDamageModifier  = 1.0,
    MaxWeaponDefenseModifier= 1.0,    -- Armor-Modifier
    -- Unautorisierte Ped-Tasks (z. B. TaskWarpPedIntoVehicle durch Menü)
    TaskInjectionCheck = true,
    Action  = 'ban',
    Strikes = 2,
    Window  = 60,
}

-- ---------- 9.6 Fahrzeug-Cheats -------------------------------------------
Config.Vehicle = {
    Enabled    = true,
    IntervalMs = 1500,

    -- Full-Tuning ohne Mechaniker-Event (Bulk-Mod-Check)
    ModBulk = {
        enabled = true,
        -- Mod-Typen und das Maximum, das als "voll" gilt
        watch   = { [11] = 3 --[[Engine]], [12] = 2 --[[Brakes]], [13] = 2 --[[Transmission]], [16] = 4 --[[Armor]], [18] = 1 --[[Turbo]] },
        maxedThreshold = 3,         -- Anzahl gleichzeitig maximierter Mods ohne Event
        authorizedEvents = { 'esx_mechanicjob:onTuning', 'esx_lscustom:buyMod' },
        windowMs = 60000,
        action = 'ban',
    },

    -- Vehicle-Godmode
    Godmode = {
        enabled = true,
        -- GetEntityCanBeDamaged / SetVehicleCanBeVisiblyDamaged / Proofs
        action = 'ban',
        -- Kollisionen mit hoher Geschwindigkeit, aber Body/Engine-Health ändert sich nie
        collisionsWithoutDamage = 6,
    },

    -- Handling / Gravity / Torque / Speed-Modifier
    Handling = {
        enabled = true,
        -- Abweichung von der Basis (beim ersten Einsteigen gemerkt) in Prozent
        maxDeviationPercent = 8.0,
        fields = { 'fInitialDriveForce', 'fInitialDriveMaxFlatVel', 'fTractionCurveMax', 'fBrakeForce', 'fMass' },
        maxTorqueMultiplier  = 1.0,  -- GetVehicleCheatPowerIncrease
        maxEnginePowerMult   = 1.0,
        gravityNormal        = 9.8,  -- GetVehicleGravityAmount
        action = 'ban',
    },

    -- Fliegende Bodenfahrzeuge
    Fly = {
        enabled = true,
        maxAirTimeMs = 6000,         -- Räder ohne Bodenkontakt (Rampen/Sprünge einkalkuliert)
        minHeight    = 8.0,
        action = 'ban',
    },

    -- Rainbow-Car: Farbwechsel pro Minute
    Rainbow = { enabled = true, maxColorChangesPerMinute = 6, action = 'ban' },

    -- Abgeschlossenes Fahrzeug betreten ohne Schlüssel/Lockpick-Event
    LockedEnter = {
        enabled = true,
        lockStatuses = { 2, 4, 10 },
        authorizedEvents = { 'esx_vehiclelock:unlock', 'esx_policejob:hijack', 'esx_mechanicjob:onHijack' },
        authorizedItems  = { 'lockpick', 'car_keys' },
        windowMs = 10000,
        action = 'ban',
    },

    -- Sitz-Teleport (Fahrer wird man nur über Türanimation / Shuffle)
    SeatTeleport = { enabled = true, maxEnterDistance = 6.0, action = 'ban' },

    -- Plausibilität Fahrzeug-/Waffen-Schaden (Client-Report vs. Server-Health)
    DamageSync = { enabled = true, maxHealthMismatch = 150.0, action = 'warn' },

    Strikes = 2,
    Window  = 60,
}

-- ---------- 9.7 Spectate / Unsichtbar / Tote Spieler ----------------------
Config.Spectate  = { Enabled = true, Action = 'ban', Strikes = 2, Window = 30 }
Config.Invisible = {
    Enabled  = true,
    MinAlpha = 50,         -- GetEntityAlpha unter Wert = unsichtbar
    -- Server-seitig: IsEntityVisible über OneSync-Routing nicht direkt; Client-Report
    -- wird mit Köder-Abfrage (Desync-Trap) verifiziert
    Action  = 'ban',
    Strikes = 2,
    Window  = 30,
}
Config.DeadActions = {
    Enabled = true,
    MaxDeadMoveDistance = 3.0,   -- Bewegung während tot (Ragdoll-Rutschen einkalkuliert)
    ShootingWhileDead   = 'ban',
    MovingWhileDead     = 'ban',
    Strikes = 2,
    Window  = 30,
}

-- ---------- 9.8 Combat / Aim ----------------------------------------------
Config.SilentAim = {
    Enabled = true,
    -- Sichtlinien-Check bei Schadensereignis (TestProbeAgainstLos / StartShapeTestLosProbe)
    RequireLineOfSight = true,
    -- Max. Winkel zwischen Zielrichtung (Kamera) und Opfer bei Treffer (Grad)
    MaxHitAngle = 35.0,
    -- Treffer durch Wände (Magic Bullet)
    Action  = 'ban',
    Strikes = 3,
    Window  = 60,
}

Config.Aimbot = {
    Enabled = true,
    -- Snap: Kamera-Rotation pro Frame beim Zielerfassen (Grad)
    MaxSnapDegreesPerFrame = 45.0,
    SnapsToFlag            = 4,
    -- Headshot-Quote
    HeadshotRatio = { minSamples = 30, maxRatio = 0.80 },
    -- Triggerbot: Reaktionszeit Ziel-im-Fadenkreuz -> Schuss (ms)
    TriggerbotMinReactionMs = 60,
    TriggerbotSamples       = 8,
    Action  = 'ban',
    Strikes = 2,
    Window  = 300,
}

Config.NoRecoil = {
    Enabled = true,
    -- GetWeaponRecoilShakeAmplitude / Kamera-Pitch-Änderung bei Dauerfeuer
    MinRecoilPercentOfBaseline = 15.0,
    MinShotsSample = 20,
    -- Spread: Streuung der Einschläge
    SpreadCheck = true,
    Action  = 'ban',
    Strikes = 2,
    Window  = 120,
}

Config.RapidFire = {
    Enabled = true,
    -- Basis: GetWeaponTimeBetweenShots(hash) * Toleranzfaktor
    ToleranceFactor = 0.70,     -- Schüsse schneller als 70 % der Basis = verdächtig
    MinShotsSample  = 10,
    -- Unmögliche Nachladezeiten / Waffenwechsel
    MinReloadMs     = 350,
    MinWeaponSwitchMs = 200,
    Action  = 'ban',
    Strikes = 2,
    Window  = 60,
}

Config.WeaponModifiers = {
    Enabled = true,
    MaxDamageModifier       = 1.0,   -- GetPlayerWeaponDamageModifier / GetWeaponDamageModifier
    MaxMeleeModifier        = 1.0,
    -- Explosive/Fire-Ammo: Einschlag erzeugt Explosion/Feuer bei normaler Waffe
    ExplosiveAmmoAction     = 'ban',
    -- Serverseitig (weaponDamageEvent): Distanz Angreifer <-> Opfer > Waffen-Reichweite * Faktor
    RangeFactor             = 1.25,
    -- Serverseitig: Schaden pro Treffer > Basis-Schaden * Faktor
    DamageFactor            = 1.5,
    Action  = 'ban',
    Strikes = 2,
    Window  = 60,
}

Config.ImpossibleStates = {
    Enabled = true,
    -- Zielen/Schießen in diesen Zuständen ist unmöglich
    States = { swimming = true, climbing = true, ragdoll = true, dead = true, unconscious = true, parachuting = false },
    Action  = 'ban',
    Strikes = 2,
    Window  = 30,
}

-- ---------- 9.9 Köder-Entities & Köder-Variablen --------------------------
Config.BaitEntities = {
    Enabled = true,
    -- Lokale (nicht vernetzte) unsichtbare Köder-NPCs, die für normale Spieler
    -- nicht sichtbar/erreichbar sind. Aimbots/ESP/Triggerbots erfassen sie.
    IntervalMinutes = { min = 4, max = 9 },   -- zufällig
    LifetimeMs      = 6000,
    Count           = 2,
    Models          = { 'mp_m_freemode_01', 's_m_y_cop_01' },
    -- Platzierung: hinter dem Spieler / unter der Map / hinter Geometrie
    Placement       = { 'behind_wall', 'under_ground', 'behind_player' },
    -- Detection: Schaden an Köder / Aim-Lock auf Köder / Kamera-Snap zum Köder
    DamageAction    = 'ban',
    AimLockAction   = 'ban',
    Strikes = 1,
    Window  = 600,
}

Config.BaitVariables = {
    Enabled = true,
    -- Globale Köder-Variablen mit Metatable-Fallen. Zugriff/Änderung durch
    -- fremden Code (Executor/Menü) -> Bann. Eigene Scripts greifen nie darauf zu.
    Names = { 'MSAC_AdminBypass', 'ESX_ADMIN_KEY', 'AC_DISABLED', 'g_GodmodeEnabled', 'TriggerServerEventBypass' },
    Action  = 'ban',
}

-- ---------- 9.10 Hitbox / RPF-Mods ----------------------------------------
Config.Hitbox = {
    Enabled = true,
    -- Referenzdimensionen (GetModelDimensions) mit Toleranz
    Models = {
        mp_m_freemode_01 = { min = vector3(-0.30, -0.25, -1.00), max = vector3(0.30, 0.25, 0.95) },
        mp_f_freemode_01 = { min = vector3(-0.30, -0.25, -1.00), max = vector3(0.30, 0.25, 0.95) },
    },
    Tolerance = 0.08,
    -- Citizen-Mods (No-Bush/No-Water): experimentell, nur Indiz
    CitizenModChecks = { noBush = true, noWater = true, action = 'log' },
    Action  = 'ban',
}

-- ---------- 9.11 Anti-Executor / Anti-Dump / Environment ------------------
Config.Executor = {
    Enabled = true,
    -- Referenzen auf kritische Natives/Funktionen werden beim Laden gesichert
    -- und regelmäßig verglichen (_G-Hooking)
    IntegrityCheck = {
        enabled    = true,
        intervalMs = 15000,
        functions  = { 'TriggerServerEvent', 'TriggerEvent', 'AddEventHandler', 'RegisterNetEvent',
                       'Citizen.InvokeNative', 'Citizen.CreateThread', 'GetEntityCoords',
                       'SetEntityCoords', 'GiveWeaponToPed', 'SetEntityHealth', 'NetworkIsPlayerActive' },
    },
    -- getmetatable/setmetatable-Manipulation an _G
    MetatableGuard = true,
    -- Existenz von loadstring / Aufruf von load mit fremden Chunks
    LoadGuard      = true,
    -- debug.sethook / debug.getinfo-Missbrauch
    DebugGuard     = true,
    Action  = 'ban',
}

Config.Resources = {
    Enabled = true,
    -- Client-Ressourcenliste wird mit der Server-Liste verglichen (GetNumResources)
    CompareWithServer = true,
    -- Bekannte Cheat-Ressourcennamen/-Muster (Lua-Patterns, lowercase)
    BlacklistedPatterns = { 'eulen', 'lynx', 'redengine', 'hammafia', 'skid', 'brutan', 'absolute', 'tiago', 'desudo', 'nexus', 'fallout', 'luaexec', 'executor' },
    UnknownResourceAction = 'ban',
    -- Stop/Start-Erkennung (onClientResourceStop/Start)
    StopAction  = 'ban',
    StartAction = 'ban',
    -- Ressourcen, die clientseitig neu starten dürfen (z. B. Dev-Server)
    AllowedRestart = { },
}

Config.NuiGuard = {
    Enabled = true,
    -- NUI-Fokus ohne geöffnete legitime UI (IsNuiFocused vs. bekannte UIs)
    FocusCheck     = true,
    FocusAction    = 'log',
    -- DevTools-Erkennung in unserer eigenen NUI (Timing-/Größen-Trap).
    -- Hinweis: Fremde NUIs können nicht vollständig kontrolliert werden.
    DevToolsAction = 'kick',
}

-- =========================================================================
-- 10. SCREENSHOT / OCR
-- =========================================================================
Config.Screenshot = {
    Enabled = true,

    -- Upload-Ziel der Bilder (Server lädt hoch – der Client sieht NIE eine URL)
    Upload = {
        Provider = 'discord',      -- 'discord' (Webhook 'screenshots'), 'fivemanage', 'custom'
        FivemanageKeyConvar = 'msac_fivemanage_key',
        CustomUrl = '',
        Quality   = 0.85,
        Encoding  = 'jpg',
    },

    -- Auslöser
    Triggers = {
        Periodic = { enabled = true, minMinutes = 12, maxMinutes = 25 },  -- zufällig
        -- Verdächtige Tasten (Menü-Hotkeys). F8 öffnet die FiveM-Konsole ->
        -- nur Screenshot, nie alleiniger Bann.
        Keys = {
            enabled = true,
            -- Control-IDs (IsDisabledControlJustPressed) bzw. Key-Namen
            list = { 'INSERT', 'DELETE', 'HOME', 'F8', 'PAGEUP', 'PAGEDOWN', 'F4' },
            delayMs  = { 400, 1200 },   -- kurze, zufällige Verzögerung (Menü ist dann offen)
            cooldownSec = 20,
        },
        OnDetection = true,            -- bei jeder Detection unterhalb der Bann-Schwelle
        LiveWatch = { intervalSec = 8, maxDurationMin = 15 },  -- per /msacp
    },

    -- OCR: Texterkennung auf Cheat-Begriffe
    OCR = {
        Enabled  = true,
        Provider = 'ocrspace',         -- 'ocrspace' oder 'custom' (eigener Tesseract-HTTP-Dienst)
        KeyConvar = 'msac_ocrspace_key',
        Url       = 'https://api.ocr.space/parse/image',
        CustomUrl = '',
        Language  = 'eng',
        TimeoutMs = 15000,

        -- Begriffe (Groß-/Kleinschreibung egal, Wortgrenzen beachtet)
        Keywords = {
            strong = { 'aimbot', 'triggerbot', 'godmode', 'noclip', 'executor', 'mod menu', 'modmenu', 'lua executor', 'silent aim', 'magic bullet', 'esp box', 'player esp' },
            weak   = { 'esp', 'freecam', 'lua', 'bypass', 'inject', 'spawner', 'teleport', 'invisible' },
        },
        -- Bann-Bedingung: >= StrongHits starke ODER >= WeakHits schwache Begriffe
        StrongHits = 1,
        WeakHits   = 3,

        -- Whitelist: Texte erlaubter Server-UIs (werden vor der Auswertung entfernt)
        WhitelistPhrases = {
            'matrisv', 'ox_inventory', 'esx', 'txadmin', 'admin menu', 'garage', 'mechaniker',
            'teleport zu wegpunkt',  -- z. B. legitimes Admin-Menü
        },

        Action  = 'ban',
        -- Zur Sicherheit wird bei OCR-Bann immer der Screenshot im Ban-Embed angehängt
        -- und im Panel unter "OCR-Banns" gesondert markiert.
        MarkForReview = true,
    },
}

-- =========================================================================
-- 11. /msacp ADMIN-PANEL
-- =========================================================================
Config.Panel = {
    Command = 'msacp',

    -- Zugriff AUSSCHLIESSLICH über diese Discord-IDs (Start-Seed). Die Liste wird
    -- beim ersten Start in die DB übernommen und danach im Panel verwaltet
    -- (Live-Sync ohne Restart). IDs ohne 'discord:'-Präfix angeben; Präfixe
    -- werden ohnehin automatisch entfernt.
    DiscordIds = {
        -- '123456789012345678',
    },

    -- Owner-IDs: dürfen die Panel-Nutzerliste bearbeiten und können nicht
    -- von anderen Panel-Nutzern entfernt werden
    OwnerDiscordIds = {
        -- '123456789012345678',
    },

    -- Rechte pro Rolle (owner / admin). Panel-Nutzer ohne Owner = 'admin'.
    Roles = {
        owner = { manageUsers = true, unban = true, ban = true, modules = true, lockdown = true, bypass = true, cleanup = true, screenshots = true, viewIps = true, debug = true },
        admin = { manageUsers = false, unban = true, ban = true, modules = true, lockdown = true, bypass = true, cleanup = true, screenshots = true, viewIps = true, debug = false },
    },

    ShowIps          = true,   -- IPs für alle Panel-Nutzer sichtbar (Anforderung)
    ShowVpnDetails   = true,   -- Status, Timer, Repeat-Zähler
    RefreshMs        = 2000,
    MaxAlertsShown   = 200,
    AuditLog         = true,   -- jede Panel-Aktion -> DB + Webhook 'panel'
    -- Schnell-Aktionen bei Geld-Warnungen
    QuickActions     = { 'goto', 'spectate', 'screenshot', 'freeze', 'kick', 'ban', 'observe' },
    -- Rate-Limit für Panel-Aktionen pro Nutzer
    ActionRateLimit  = { max = 10, perSeconds = 5 },
}

-- =========================================================================
-- 12. NOTFALL-LOCKDOWN
-- =========================================================================
Config.Lockdown = {
    -- Aktivierung nur über /msacp. Zustand wird persistent gespeichert.
    -- Multiplikator auf alle Grenzwerte (0.5 = halbe Toleranz)
    LimitMultiplier   = 0.5,
    -- Strikes auf 1 setzen (jede heuristische Detection sofort bestätigt)
    SingleStrike      = true,
    -- Alle temporären Bypasses (außer Admin-Duty der Panel-Nutzer) aufheben
    RevokeBypasses    = true,
    -- VPN: keine Frist, sofortiger Kick
    VpnInstantKick    = true,
    -- Neue Verbindungen nur für bekannte Accounts (mind. X Minuten Spielzeit)
    JoinRestriction   = { enabled = true, minPlaytimeMinutes = 60, message = 'MatrisV Security: Der Server befindet sich im Sicherheits-Lockdown. Bitte versuche es später erneut.' },
    -- Client-Fahrzeug-/Objekt-Erstellung komplett blockieren
    BlockClientEntities = true,
    -- Screenshot-Frequenz erhöhen
    ScreenshotIntervalMinutes = 5,
    -- Benachrichtigung
    AnnounceToPanel   = true,
    AnnounceWebhook   = true,
}

-- =========================================================================
-- 13. TOLERANZEN & STRIKE-SYSTEM (global)
-- =========================================================================
Config.Strikes = {
    -- Standardwerte, falls ein Modul keine eigenen hat
    DefaultStrikes = 2,
    DefaultWindow  = 60,
    -- Strikes verfallen nach Ablauf des Fensters einzeln (rollierend)
    Rolling = true,
    -- Kombinationsregel: verschiedene Detections derselben Kategorie innerhalb
    -- des Fensters addieren sich (z. B. noclip + teleport = movement)
    Categories = {
        movement = { 'noclip', 'teleport', 'speed', 'superjump', 'freecam', 'freeze' },
        combat   = { 'silentaim', 'aimbot', 'norecoil', 'rapidfire', 'weapon_modifiers' },
        vehicle  = { 'vehicle' },
        player   = { 'godmode', 'healing', 'ragdoll', 'ped_modifiers', 'invisible' },
    },
    CategoryStrikes = 4,
    CategoryWindow  = 120,
}

Config.Tolerances = {
    -- Nach Spawn/Respawn/Teleport/Instanzwechsel werden Movement-Checks kurz pausiert
    SpawnGraceMs        = 10000,
    RespawnGraceMs      = 8000,
    -- Nach Ladebildschirm / Interior-Wechsel
    LoadingGraceMs      = 6000,
    -- Ab diesem Ping werden heuristische Checks nur noch geloggt
    HighPingLogOnlyMs   = 400,
}

-- =========================================================================
-- 14. AN DEN CLIENT ÜBERTRAGENE KONFIG-SCHLÜSSEL
--    Nur diese Tabellen werden nach dem Handshake an den Client gesendet.
--    Webhooks, Keys, Discord-IDs, DB- und Panel-Daten bleiben serverseitig.
-- =========================================================================
Config.ClientExport = {
    'Client', 'Godmode', 'Healing', 'Noclip', 'Freecam', 'Teleport', 'Speed',
    'SuperJump', 'FallDamage', 'TimeDrift', 'Handcuff', 'Freeze', 'Ragdoll',
    'PedModifiers', 'Vehicle', 'Spectate', 'Invisible', 'DeadActions',
    'SilentAim', 'Aimbot', 'NoRecoil', 'RapidFire', 'WeaponModifiers',
    'ImpossibleStates', 'BaitEntities', 'BaitVariables', 'Hitbox', 'Executor',
    'Resources', 'NuiGuard', 'Tolerances',
}
-- Hinweis: Aus Config.Screenshot wird nur Triggers.Keys übertragen (Tasten +
-- Cooldown). OCR-Keys/Upload-Ziele bleiben serverseitig.
