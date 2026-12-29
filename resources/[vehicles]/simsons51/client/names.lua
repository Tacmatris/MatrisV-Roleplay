-- Anzeigenamen fuer Fahrzeug, Tuningteile und Lackierungen (erzeugt von tools/simsons51/metas.py)
local LANG = 'de' -- 'de' oder 'en'

local labels = {
    { 'SIMSONS51',               'S51', 'S51' },
    { 'SIMSON',                  'Simson', 'Simson' },
    { 'SIMSONS51_EXH_A',         'Resonanzauspuff Chrom', 'Chrome Expansion Chamber' },
    { 'SIMSONS51_EXH_B',         'Enduro-Auspuff hochgelegt', 'High Enduro Exhaust' },
    { 'SIMSONS51_EXH_C',         'Sportauspuff Carbon', 'Carbon Sport Exhaust' },
    { 'SIMSONS51_SEAT_A',        'Höckersitzbank Cafe Racer', 'Cafe Racer Seat' },
    { 'SIMSONS51_SEAT_B',        'Enduro-Sitzbank', 'Enduro Seat' },
    { 'SIMSONS51_FF_A',          'Enduro-Kotflügel hoch', 'High Enduro Fender' },
    { 'SIMSONS51_FF_B',          'Kotflügel gekürzt', 'Shortened Fender' },
    { 'SIMSONS51_FF_C',          'Ohne Schutzbleche (vorne und hinten)', 'No Fenders (Front and Rear)' },
    { 'SIMSONS51_FF_D',          'Ohne Schutzblech vorne', 'No Front Fender' },
    { 'SIMSONS51_REAR_A',        'Heck ohne Gepäckträger', 'Clean Rear' },
    { 'SIMSONS51_REAR_B',        'Gepäckträger mit Topcase', 'Rack with Top Case' },
    { 'SIMSONS51_REAR_C',        'Ohne Schutzblech hinten', 'No Rear Fender' },
    { 'SIMSONS51_REAR_D',        'Heck ohne Gepäckträger und Schutzblech', 'Clean Rear, No Fender' },
    { 'SIMSONS51_BAR_A',         'Enduro-Lenker mit Handschutz', 'Enduro Bar with Handguards' },
    { 'SIMSONS51_LAMP_A',        'Enduro-Lampenmaske', 'Enduro Headlight Mask' },
    { 'SIMSONS51_LAMP_B',        'LED-Scheinwerfer', 'LED Headlight' },
    { 'SIMSONS51_MIR_A',         'Ohne Spiegel', 'No Mirrors' },
    { 'SIMSONS51_MIR_B',         'Zwei Chromspiegel', 'Dual Chrome Mirrors' },
    { 'SIMSONS51_CYL_A',         '60-ccm-Zylinder schwarz', '60cc Black Cylinder' },
    { 'SIMSONS51_CYL_B',         '70-ccm-Rennzylinder', '70cc Race Cylinder' },
    { 'SIMSONS51_AIR_A',         'Offener Sportluftfilter', 'Cone Air Filter' },
    { 'SIMSONS51_COV_A',         'Startnummern-Deckel', 'Race Number Covers' },
    { 'SIMSONS51_COV_B',         'Ohne Seitendeckel', 'No Side Covers' },
    { 'SIMSONS51_BAR_C',         'Sturzbügel Chrom', 'Chrome Crash Bars' },
    { 'SIMSONS51_SLOT_ROOF',     'Sitzbank', 'Seat' },
    { 'SIMSONS51_SLOT_BUMPER_F', 'Schutzbleche', 'Fenders' },
    { 'SIMSONS51_SLOT_BUMPER_R', 'Heck', 'Rear' },
    { 'SIMSONS51_SLOT_WING_R',   'Lenker', 'Handlebar' },
    { 'SIMSONS51_SLOT_GRILL',    'Scheinwerfer', 'Headlight' },
    { 'SIMSONS51_SLOT_WING_L',   'Spiegel', 'Mirrors' },
    { 'SIMSONS51_SLOT_BONNET',   'Zylinder', 'Cylinder' },
    { 'SIMSONS51_SLOT_SPOILER',  'Luftfilter', 'Air Filter' },
    { 'SIMSONS51_SLOT_SKIRT',    'Seitendeckel', 'Side Covers' },
    { 'SIMSONS51_SLOT_CHASSIS',  'Sturzbügel', 'Crash Bars' },
    { 'SIMSONS51_LIV1',          'S51 B Original', 'S51 B Original' },
    { 'SIMSONS51_LIV2',          'S51 Enduro', 'S51 Enduro' },
    { 'SIMSONS51_LIV3',          'S51 Comfort', 'S51 Comfort' },
    { 'SIMSONS51_LIV4',          'Rallye-Streifen', 'Rally Stripes' },
    { 'SIMSONS51_LIV5',          'Startnummer 51', 'Race Number 51' },
    { 'SIMSONS51_LIV6',          'Retro-Streifen', 'Retro Stripes' },
    { 'SIMSONS51_LIV7',          'Werkssport Suhl', 'Works Team Suhl' },
    { 'SIMSONS51_LIV8',          'Ohne Dekor', 'No Decals' },
}

CreateThread(function()
    for _, l in ipairs(labels) do
        AddTextEntry(l[1], LANG == 'en' and l[3] or l[2])
    end
end)
