--[[
    rm_shops :: config.lua
    Alle Geldbetraege in CENT (Integer). 100 = $1.00.

    Laden-Arten:
      * Betriebsladen (job = '<job_key>'): Personal des Jobs (rm_job_creator) fuellt auf, setzt Preise,
        oeffnet/schliesst. Umsatz (netto) geht in die Job-Kasse, Steuer in die Stadtkasse.
      * NPC-Laden (job = nil): fester Bestand mit automatischem Nachschub, Umsatz verschwindet (Geldsenke),
        nur der Steueranteil geht an die Stadtkasse.

    Rechte (Capabilities im Job-Creator):  shop.restock  shop.set_price (max_percent)  shop.manage
    Koordinaten sind Richtwerte - bitte im Spiel pruefen und an Map/MLOs anpassen.
]]
Config = {}

Config.Debug = false

-- Interaktion: 'auto' = ox_target wenn gestartet, sonst RM.Points (Prompt)
Config.UseTarget = 'auto'
Config.PromptKey = 'E'
Config.PromptRadius = 1.8
Config.DistanceTolerance = 2.0          -- Netzwerk-Toleranz fuer Server-Abstandspruefungen (m)

-- Blip-Farben (RDR-Blip-Modifier-Namen; bei Bedarf im Spiel pruefen). nil = Standardfarbe
Config.BlipColors = { Open = 'BLIP_MODIFIER_MP_COLOR_8', Closed = 'BLIP_MODIFIER_MP_COLOR_10' }

Config.MaxCartLines = 20
Config.MaxLineCount = 200
Config.MaxCartTotal = 5000000           -- $50.000 je Einkauf

-- Steuer: rm_government kann je Stadt ueberschreiben (Export GetTaxRate(city, 'sales')), sonst dieser Wert
Config.SalesTaxPercent = 5.0

-- Preisgrenzen relativ zum Grundpreis (zusaetzlich zum max_percent der Capability shop.set_price)
Config.PriceBounds = { MaxDiscount = 50, MaxMarkup = 100 }

-- Selbstbedienung, wenn kein Personal im Dienst ist (nur bei selfService = true)
Config.SelfService = { Markup = 15 }

-- Ankauf (Laden kauft von Spielern)
Config.Buyback = {
    DailyLimitPerCustomer = 20000,      -- $200 je Kunde/Laden/Tag
    MaxPerTransaction = 10000,
    MaxFactorOfPrice = 0.8,             -- Ankaufpreis hoechstens 80 % des aktuellen Verkaufspreises
}

-- Grosshandel: Personal mit shop.manage bestellt Nachschub aus der Job-Kasse
Config.Wholesale = {
    Factor = 0.6,                       -- Einkaufspreis = Grundpreis * Faktor
    DailyLimitPerShop = 200000,         -- $2.000 je Laden/Tag
}

Config.Receipt = { Item = 'document_receipt', MinTotal = 500 }
Config.Prescription = { Item = 'document_medical_note', Type = 'prescription' }

-- Steueranteil auf Verkaeufe der ox_inventory-NPC-Laeden an die Stadtkasse (Geldquelle fuer Stadtkassen)
Config.OxShopTax = { Enabled = true, Percent = 5.0 }

-- ox_inventory-Laeden am selben Ort wie ein Betriebsladen: Kaeufe dort werden gesperrt,
-- solange Personal des Betriebs im Dienst ist (Spieler sollen beim Personal kaufen).
-- Schluessel = ox-Ladentyp, Index = Standort-Nummer in ox_inventory/data/shops.lua
Config.OxShopGuard = {
    GeneralStore = { [1] = 'valentine_store' },
    Doctor = { [1] = 'valentine_pharmacy' },
}

local function item(name, price, stock, max, extra)
    local e = { name = name, price = price, stock = stock, max = max }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
end

Config.Shops = {
    valentine_store = {
        label = 'Handelshaus Valentine',
        job = 'store_valentine',
        city = 'valentine',
        currency = 'cash',
        coords = vector3(-324.28, 803.60, 117.88),     -- Tresen (Richtwert, gleicher Laden wie ox GeneralStore #1)
        storage = vector3(-322.40, 799.40, 117.88),    -- Lagerraum fuer Personal
        blip = { sprite = 'blip_shop_store', name = 'Handelshaus Valentine' },
        selfService = true,
        buyback = true,
        items = {
            item('consumable_bread', 45, 40, 120, { category = 'food', buy = 15 }),
            item('consumable_cheese', 85, 20, 80, { category = 'food', buy = 30 }),
            item('consumable_jerky', 65, 30, 100, { category = 'food', buy = 25 }),
            item('consumable_canned_beans', 55, 30, 100, { category = 'food' }),
            item('consumable_apple', 15, 50, 150, { category = 'food', buy = 5 }),
            item('consumable_coffee', 80, 25, 80, { category = 'drink' }),
            item('consumable_water', 25, 40, 120, { category = 'drink' }),
            item('provision_rope', 160, 10, 30, { category = 'tools' }),
            item('provision_lamp_oil', 55, 20, 60, { category = 'tools' }),
            item('provision_matches', 10, 60, 200, { category = 'tools' }),
            item('kit_canteen', 160, 8, 20, { category = 'tools' }),
            item('kit_campfire', 210, 6, 20, { category = 'tools' }),
            item('horse_hay', 25, 40, 120, { category = 'horse', buy = 8 }),
            item('horse_oats', 75, 30, 100, { category = 'horse' }),
            item('consumable_bandage', 80, 20, 60, { category = 'medicine' }),
        },
    },

    valentine_pharmacy = {
        label = 'Apotheke Dr. Valentine',
        job = 'doctor',
        city = 'valentine',
        currency = 'cash',
        coords = vector3(-288.20, 808.50, 119.40),     -- Tresen in der Arztpraxis (Richtwert)
        storage = vector3(-286.10, 811.20, 119.40),
        blip = { sprite = 'blip_shop_doctor', name = 'Apotheke' },
        selfService = false,                           -- nur mit Personal im Dienst
        buyback = true,
        items = {
            item('consumable_bandage', 75, 30, 100, { category = 'medicine' }),
            item('consumable_bandage_herbal', 150, 15, 50, { category = 'medicine' }),
            item('consumable_ointment', 120, 15, 50, { category = 'medicine' }),
            item('consumable_smelling_salts', 100, 10, 40, { category = 'medicine' }),
            item('tonic_antidote', 200, 10, 40, { category = 'medicine' }),
            item('tonic_health_cure', 300, 10, 40, { category = 'medicine' }),
            -- Rezeptpflichtig: nur gegen gueltiges, signiertes Rezept (document_medical_note, Typ prescription)
            item('tonic_laudanum', 450, 10, 30, { category = 'medicine', prescription = true }),
            item('tonic_morphine', 900, 5, 20, { category = 'medicine', prescription = true, wholesale = false }),
            -- Kraeuter kauft die Apotheke von Sammlern an
            item('herb_yarrow', 30, 0, 80, { category = 'herbs', buy = 12 }),
            item('herb_echinacea', 40, 0, 80, { category = 'herbs', buy = 15 }),
            item('herb_goldenseal', 60, 0, 60, { category = 'herbs', buy = 25 }),
        },
    },

    saint_denis_market = {
        label = 'Markthalle Saint Denis',
        job = nil,                                     -- NPC-Laden
        city = 'saint_denis',
        currency = 'cash',
        coords = vector3(2648.10, -1293.70, 52.24),    -- Richtwert
        blip = { sprite = 'blip_shop_store', name = 'Markthalle' },
        selfService = true,
        buyback = true,
        autoRestock = { IntervalMinutes = 30, Amount = 6 },
        items = {
            item('consumable_bread', 50, 40, 80, { category = 'food' }),
            item('consumable_apple', 18, 60, 120, { category = 'food', buy = 4 }),
            item('consumable_cheese', 95, 20, 40, { category = 'food' }),
            item('consumable_coffee', 85, 20, 40, { category = 'drink' }),
            item('meat_game_raw', 40, 0, 60, { category = 'food', buy = 15 }),
            item('meat_venison_raw', 60, 0, 60, { category = 'food', buy = 22 }),
        },
    },
}
