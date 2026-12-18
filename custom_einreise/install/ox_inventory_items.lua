-- In ox_inventory/data/items.lua innerhalb der return-Tabelle einfügen.
-- Bild: ox_inventory/web/images/Fallschirmrot.png

['Fallschirmrot'] = {
    label = 'Fallschirm (Rot)',
    weight = 4000,
    stack = false,
    close = true,
    description = 'Ein roter Fallschirm. Benutzen, um ihn anzulegen.',
    client = {
        export = 'custom_einreise.useParachute',
    },
},
