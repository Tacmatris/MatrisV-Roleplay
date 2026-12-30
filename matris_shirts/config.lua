Config = {}

-- /hemd [Modell 0-3] [Design 0-25]  -> zieht das Hemd an und zeigt die globale Drawable-ID.
-- Auf dem Live-Server auf false stellen, dann laeuft kein Befehl.
Config.TestCommand = true
Config.CommandName = 'hemd'

-- Koerper (Komponente 3) und Unterhemd (Komponente 8) fuer den Testbefehl.
-- Falls bei dir Haut durchs Hemd schaut, hier andere Werte eintragen.
Config.Models = {
    [0] = { label = 'Offen - Miami & Hawaii',        designs = 'new',      torso = 15, undershirt = 15 },
    [1] = { label = 'Geschlossen - Miami & Hawaii',  designs = 'new',      torso = 0,  undershirt = 15 },
    [2] = { label = 'Offen - Cayo Perico HD',        designs = 'original', torso = 15, undershirt = 15 },
    [3] = { label = 'Geschlossen - Cayo Perico HD',  designs = 'original', torso = 0,  undershirt = 15 },
}

-- Namen der neuen Designs (Textur-ID = Index)
Config.Designs = {
    [0] = 'Vice Sunset',
    [1] = 'Vice Classic Teal',
    [2] = 'Ocean Drive Deco',
    [3] = 'Neon Grid 86',
    [4] = 'Flamingo Club',
    [5] = 'Memphis 84',
    [6] = 'Biscayne Nights',
    [7] = 'Cheetah Cruise',
    [8] = 'Leopard Lounge',
    [9] = 'Pastel Boardwalk',
    [10] = 'Neon Palms',
    [11] = 'Speedboat Bay',
    [12] = 'Malibu Cocktails',
    [13] = 'Aloha Red',
    [14] = 'Plumeria Navy',
    [15] = 'Monstera Jungle',
    [16] = 'Pineapple Express',
    [17] = 'Honu Lagoon',
    [18] = 'Pipeline',
    [19] = 'Tapa Kapa',
    [20] = 'Volcano Sunset',
    [21] = 'Surf Shack',
    [22] = 'Tiki Night',
    [23] = 'Paradise Parrots',
    [24] = 'Ukulele Lounge',
    [25] = 'Black Gold Hibiscus',
}
