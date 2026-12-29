-- Anzeigenamen fuer Fahrzeug, Tuningteile und Lackierungen (erzeugt von tools/streetking/metas.py)
local LANG = 'de' -- 'de' oder 'en'

local labels = {
    { 'STREETKING',               'StreetKing', 'StreetKing' },
    { 'SIMSON',                   'Simson', 'Simson' },
    { 'STREETKING_EXH_A',         'Resonanzauspuff Chrom', 'Chrome Expansion Chamber' },
    { 'STREETKING_EXH_B',         'Enduro-Auspuff hochgelegt', 'High Enduro Exhaust' },
    { 'STREETKING_EXH_C',         'Sportauspuff Carbon', 'Carbon Sport Exhaust' },
    { 'STREETKING_SEAT_A',        'Höckersitzbank Cafe Racer', 'Cafe Racer Seat' },
    { 'STREETKING_SEAT_B',        'Enduro-Sitzbank', 'Enduro Seat' },
    { 'STREETKING_SEAT_C',        'Originalsitzbank S51 mit Halteriemen', 'Stock S51 Seat with Strap' },
    { 'STREETKING_FF_A',          'Enduro-Kotflügel hoch', 'High Enduro Fender' },
    { 'STREETKING_FF_B',          'Kotflügel gekürzt', 'Shortened Fender' },
    { 'STREETKING_FF_C',          'Ohne Schutzbleche (vorne und hinten)', 'No Fenders (Front and Rear)' },
    { 'STREETKING_FF_D',          'Ohne Schutzblech vorne', 'No Front Fender' },
    { 'STREETKING_FF_E',          'Aufkleber grüne Kralle', 'Green Claw Stickers' },
    { 'STREETKING_FF_F',          'Ohne Aufkleber', 'No Stickers' },
    { 'STREETKING_REAR_A',        'Gepäckträger mit Haltebügel', 'Rack with Grab Rail' },
    { 'STREETKING_REAR_B',        'Gepäckträger mit Topcase', 'Rack with Top Case' },
    { 'STREETKING_REAR_C',        'Ohne Schutzblech hinten', 'No Rear Fender' },
    { 'STREETKING_BAR_A',         'Enduro-Lenker mit Handschutz', 'Enduro Bar with Handguards' },
    { 'STREETKING_LAMP_A',        'Enduro-Lampenmaske', 'Enduro Headlight Mask' },
    { 'STREETKING_LAMP_B',        'LED-Scheinwerfer', 'LED Headlight' },
    { 'STREETKING_MIR_A',         'Ohne Spiegel', 'No Mirrors' },
    { 'STREETKING_MIR_B',         'Zwei Chromspiegel', 'Dual Chrome Mirrors' },
    { 'STREETKING_CYL_A',         '60-ccm-Zylinder schwarz', '60cc Black Cylinder' },
    { 'STREETKING_CYL_B',         '70-ccm-Rennzylinder', '70cc Race Cylinder' },
    { 'STREETKING_AIR_A',         'Offener Sportluftfilter', 'Cone Air Filter' },
    { 'STREETKING_COV_A',         'Startnummern-Deckel', 'Race Number Covers' },
    { 'STREETKING_COV_C',         'Seitendeckel ohne Aufkleber', 'Clean Side Covers' },
    { 'STREETKING_COV_B',         'Ohne Seitendeckel', 'No Side Covers' },
    { 'STREETKING_BAR_C',         'Sturzbügel Chrom', 'Chrome Crash Bars' },
    { 'STREETKING_SLOT_ROOF',     'Sitzbank', 'Seat' },
    { 'STREETKING_SLOT_BUMPER_F', 'Schutzbleche', 'Fenders' },
    { 'STREETKING_SLOT_BUMPER_R', 'Heck', 'Rear' },
    { 'STREETKING_SLOT_WING_R',   'Lenker', 'Handlebar' },
    { 'STREETKING_SLOT_GRILL',    'Scheinwerfer', 'Headlight' },
    { 'STREETKING_SLOT_WING_L',   'Spiegel', 'Mirrors' },
    { 'STREETKING_SLOT_BONNET',   'Zylinder', 'Cylinder' },
    { 'STREETKING_SLOT_SPOILER',  'Luftfilter', 'Air Filter' },
    { 'STREETKING_SLOT_SKIRT',    'Seitendeckel', 'Side Covers' },
    { 'STREETKING_SLOT_CHASSIS',  'Sturzbügel', 'Crash Bars' },
    { 'STREETKING_LIV1',          'Simson Türkis (Original)', 'Simson Teal (Original)' },
    { 'STREETKING_LIV2',          'Rallye-Streifen', 'Rally Stripes' },
    { 'STREETKING_LIV3',          'Startnummer 51', 'Race Number 51' },
    { 'STREETKING_LIV4',          'Retro-Streifen', 'Retro Stripes' },
    { 'STREETKING_LIV5',          'Werkssport', 'Works Team' },
    { 'STREETKING_LIV6',          'StreetKing', 'StreetKing' },
    { 'STREETKING_LIV7',          'Simson Schwarz', 'Simson Black' },
    { 'STREETKING_LIV8',          'Ohne Dekor', 'No Decals' },
}

CreateThread(function()
    for _, l in ipairs(labels) do
        AddTextEntry(l[1], LANG == 'en' and l[3] or l[2])
    end
end)
