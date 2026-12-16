-- In ox_inventory/data/items.lua innerhalb von "return { ... }" einfügen.
-- Die Bilder werden direkt aus ms_license geladen (client.image) – kein Kopieren nötig.

['ms_id_card'] = {
    label = 'Personalausweis',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Personalausweis der San Andreas Republic',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_id_card.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_driver_license'] = {
    label = 'Führerschein',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Führerschein der San Andreas Republic',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_driver_license.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_vip_card'] = {
    label = 'VIP-Ausweis',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'VIP-Ausweis der San Andreas Republic',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_vip_card.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_weapon_permit'] = {
    label = 'Waffenschein',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Waffenberechtigung (HWF / SB / LW)',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_weapon_permit.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_weapon_permit_ext'] = {
    label = 'Erw. Waffenschein (Fahrzeug)',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'STG/SSG – Lagerung und Führung in Fahrzeugen',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_weapon_permit_ext.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_weapon_permit_public'] = {
    label = 'Erw. Waffenschein (Öffentlich)',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'STG/SSG – öffentliches Rumführen',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_weapon_permit_public.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},
