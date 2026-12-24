-- In ox_inventory/data/items.lua innerhalb der return-Tabelle einfügen.
-- Bild: ox_inventory/web/images/Fallschirmrot.png
-- Danach ox_inventory neu starten (oder den Server), damit das Item neu geladen wird.

['Fallschirmrot'] = {
    label = 'Fallschirm (Rot)',
    weight = 4000,
    stack = false,
    close = true,
    consume = 1,
    description = 'Ein roter Fallschirm. Benutzen, um ihn anzulegen.',
    client = {
        -- Lokales Client-Event: funktioniert unabhängig vom Ordnernamen der Ressource.
        event = 'custom_einreise:useParachute',
    },
},
