# data/doorhashes.lua (optional, aber empfohlen)

RedM kann Türen nur über ihre **RDR3-Tür-ID** (Door-Hash) zuverlässig auf- und
zuschließen. Aus dem Tür-Objekt selbst lässt sich diese ID nicht auslesen. Deshalb
sucht ox_doorlock beim Anlegen einer Tür in einer Liste nach Modell und Position.

Diese Liste ist **nicht** mitgeliefert, weil sie aus einem Community-Projekt ohne
Lizenzangabe stammt. So richtest du sie selbst ein:

1. Lade `doorhashes.lua` aus dem Projekt *femga/rdr3_discoveries* herunter
   (Ordner `doorHashes/`).
2. Lege die Datei unverändert hier ab: `ox_doorlock/data/doorhashes.lua`.
3. Starte die Ressource neu.

Das erwartete Format pro Eintrag ist:

```lua
[doorhash] = {doorhash, modelhash, "modelname", x, y, z},
```

Eigene Einträge im selben Format können einfach ergänzt werden.

## Ohne Liste

- Im Tür-Editor kann die Tür-ID auch von Hand eingetragen werden (Feld
  „RDR3-Tür-ID“).
- Findet ox_doorlock keine ID, wird die Tür im verschlossenen Zustand nur
  **eingefroren** (Position und Ausrichtung fixiert). Das funktioniert für die
  meisten einfachen Türen, ist aber weniger zuverlässig als das Türsystem des
  Spiels, z. B. bei Doppeltüren oder wenn mehrere Spieler gleichzeitig daran
  stehen.
