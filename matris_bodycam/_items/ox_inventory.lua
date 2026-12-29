-- In ox_inventory/data/items.lua innerhalb der grossen Tabelle einfuegen

['bodycam'] = {
    label = 'AVION Bodycam',
    description = 'Zeichnet den Einsatz auf',
    weight = 300,
    stack = false,
    close = true,
    consume = 0,
    client = { image = 'bodycam.png', export = 'matris_bodycam.useBodycam' },
},

['panikbutton'] = {
    label = 'Panikbutton',
    description = 'Ruft Kollegen zur Hilfe',
    weight = 100,
    stack = false,
    close = true,
    consume = 0,
    client = { image = 'panikbutton.png', export = 'matris_bodycam.usePanikbutton' },
},
