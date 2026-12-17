-- In ox_inventory/data/items.lua innerhalb der return-Tabelle einfügen.
-- Bilder: ox_inventory/web/images/Fallschirmrot.png und willkommenspaket.png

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

['willkommenspaket'] = {
    label = 'Willkommenspaket',
    weight = 500,
    stack = true,
    close = true,
    consume = 1,
    description = 'Ein kleines Starterpaket: $1000, 5 Sandwiches und 5 Wasser.',
    client = {
        anim = { dict = 'mp_arresting', clip = 'a_uncuff', flag = 49 },
        usetime = 2000,
    },
    server = {
        export = 'custom_einreise.willkommenspaket',
    },
},
