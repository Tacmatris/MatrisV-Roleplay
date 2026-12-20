---@type DoorlockConfig
---@diagnostic disable-next-line: missing-fields
Config = {}

-- RedM / VORP Fassung (1889). Alle Werte sind Standardvorgaben und koennen frei angepasst werden.

---Benachrichtigung anzeigen, wenn eine Tuer erfolgreich auf- oder zugeschlossen wurde.
Config.Notify = true

---Dauerhafter Hinweis (ox_lib TextUI) solange man in Reichweite einer Tuer steht.
Config.DrawTextUI = true

---DrawSprite-Symbole wie in FiveM. In RedM gibt es kein SET_DRAW_ORIGIN, daher standardmaessig aus.
---Wer eine eigene Textur-Bibliothek hat, kann hier eine Tabelle wie im Original eintragen.
Config.DrawSprite = false

---Taste zum Auf- und Zuschliessen (E, F, G, H, R, Q, X, Z, ENTER, SPACE).
Config.InteractKey = 'G'

---Grundlautstaerke der Tuer-Geraeusche (0.0 - 1.0). Wird mit der Entfernung abgeschwaecht.
Config.SoundVolume = 0.6

---Erlaubt dem angegebenen Ace-Principal den Befehl 'command.doorlock' (/doorlock).
Config.CommandPrincipal = 'group.admin'

---Spieler mit 'command.doorlock' duerfen jede Tuer benutzen.
Config.PlayerAceAuthorised = false

---Standard-Schwierigkeit des Geschicklichkeitstests beim Aufbrechen.
Config.LockDifficulty = { 'easy', 'easy', 'medium' }

---Dietriche duerfen auch zum Verschliessen einer offenen Tuer benutzt werden.
Config.CanPickUnlockedDoors = false

---Gegenstaende, die als Dietrich funktionieren (Itemnamen aus ox_inventory).
Config.LockpickItems = {
    'kit_lockpick'
}

---Animation beim Aufbrechen (RDR3-Animationsbibliothek).
Config.LockpickAnim = {
    dict = 'script_ca@carust@02@ig@ig1_rustlerslockpickingconv01',
    clip = 'idle_01_smhthug_01',
}

---In RedM koennen keine eigenen Audiobanken geladen werden, Geraeusche laufen immer ueber NUI.
Config.NativeAudio = false
