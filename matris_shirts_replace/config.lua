Config = {}

-- /hemd [0 offen | 1 geschlossen] [Design 0-25]  zieht das Hemd an und zeigt die Oberteil-ID.
-- /hemdinfo  zeigt, aus welchem Paket und welcher Datei das getragene Oberteil stammt.
-- Auf dem Live-Server auf false stellen, dann gibt es beide Befehle nicht.
Config.TestCommand = true
Config.CommandName = 'hemd'

-- drawable = Nummer innerhalb von mp_m_heist4, torso = Koerper (Komponente 3), undershirt = Unterhemd (Komponente 8)
Config.Models = {
    [0] = { label = 'Offen',       drawable = 4, torso = 15, undershirt = 15 },
    [1] = { label = 'Geschlossen', drawable = 3, torso = 0,  undershirt = 15 },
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
