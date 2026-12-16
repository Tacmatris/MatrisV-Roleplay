Config = {}

-- Slots ---------------------------------------------------------------------
Config.MaxSlots        = 5   -- Gesamtzahl Slots im Multicharacter (muss zu um-multicharacter Config.DefaultSlots passen)
Config.FreeSlots       = 2   -- kostenlos fuer jeden Spieler
Config.PurchasableMax  = 3   -- maximal per Tebex kaufbare Slots

-- VIP-Stufe -> zusaetzliche (zeitlich begrenzte) Slots. Werte kommen von matris_vip.
Config.VipSlots = {
    silver  = 1,
    gold    = 2,
    diamond = 3,
}

-- Identifier ----------------------------------------------------------------
-- Muss zu um-multicharacter Config.Identifier und Config.Prefix passen.
Config.IdentifierType = 'license'
Config.CharPrefix     = 'char'

-- Tebex ---------------------------------------------------------------------
-- Tebex-Paket "Char slots", Befehl (Game Server Command, "Kauf"):
--   matris_slots_addcode {transaction} {purchaseQuantity}
-- Bei Rueckerstattung / Chargeback:
--   matris_slots_revoke {transaction}
Config.Commands = {
    addCode = 'matris_slots_addcode',
    revoke  = 'matris_slots_revoke',
    info    = 'matris_slots_info',     -- Konsole: matris_slots_info <license-hash>
}

-- Erlaubtes Format einer Tebex-Transaktions-ID, z. B. tbx-26929122a16272-11b56d
Config.CodePattern   = '^tbx%-%w+%-%w+$'
Config.CodeMaxLength = 64

-- Anti-Bruteforce: maximal X Fehlversuche je Spieler im Zeitfenster
Config.Redeem = {
    maxFailures   = 5,
    windowSeconds = 600,
}

-- Schutz gegen gesperrte Chars -----------------------------------------------
-- Laedt ein Spieler einen Char in einem gesperrten Slot (z. B. weil das UI
-- umgangen wurde), wird er getrennt. Der Char und sein Inventar bleiben erhalten.
Config.KickLockedCharacters = true

-- Nach erfolgreichem Einloesen in der Charakterauswahl das Menue neu laden, damit der
-- neue Slot sofort offen ist. Nur wenn der Spieler noch keinen Charakter geladen hat.
-- ANNAHME: um-multicharacter oeffnet die Auswahl mit diesem Client-Event (wie bei /relog).
Config.RefreshMultichar = {
    enabled = true,
    event   = 'um-multicharacter:client:chooseChar',
    delayMs = 1500,
}

-- Spieler-Befehl im Spiel, um einen Tebex-Code einzuloesen (zusaetzlich zum Multicharacter-UI)
Config.PlayerRedeemCommand = 'charslot'
Config.PlayerStatusCommand = 'charslots' -- zeigt die eigenen Slots an

Config.Locale = {
    redeem_title       = 'Char-Slot freischalten',
    redeem_label       = 'Tebex-Transaktions-ID (tbx-...)',
    invalid_format     = 'Ungueltiges Format. Die ID beginnt mit "tbx-".',
    unknown_code       = 'Diese ID ist unbekannt oder schon eingeloest. Nach dem Kauf kann es ein paar Minuten dauern.',
    too_many_attempts  = 'Zu viele Fehlversuche. Bitte warte ein paar Minuten.',
    max_reached        = 'Du hast bereits alle kaufbaren Slots freigeschaltet.',
    busy               = 'Bitte warte kurz.',
    status             = 'Spielbar: %d von %d Slots | gekauft: %d von %d',
    success            = 'Slot freigeschaltet! Du hast jetzt %d von %d Slots.',
    success_refresh    = 'Slot freigeschaltet! Du hast jetzt %d von %d Slots. Die Auswahl wird neu geladen …',
    locked_kick        = 'Dieser Charakter liegt in einem gesperrten Slot. Schalte den Slot frei (Tebex "Char slots" oder VIP), dann ist er wieder spielbar.',
}
