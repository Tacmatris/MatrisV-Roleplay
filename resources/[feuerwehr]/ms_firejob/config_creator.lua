-- Vorschläge in der Auswahl vom /stationcreator. Darunter stehen dort alle Modelle des Spiels, eigene lassen sich im Suchfeld eintippen.
-- Was es auf dem Server nicht gibt, zeigt der Creator nicht an.
Config.Creator = {
    distance = 60.0,           -- ab hier erscheinen NPCs und Objekte der Wachen
    reach = 25.0,              -- so weit weg lässt sich etwas hinstellen
    pickDistance = 15.0,       -- so weit weg lassen sich vorhandene Props auswählen
    npcs = {
        { model = 's_m_y_fireman_01', label = 'Feuerwehrmann' }, { model = 's_m_m_paramedic_01', label = 'Rettungssanitäter' }, { model = 's_m_m_doctor_01', label = 'Arzt' },
        { model = 's_f_y_scrubs_01', label = 'Pflegerin' }, { model = 's_m_m_security_01', label = 'Wachmann' }, { model = 's_m_m_janitor', label = 'Hausmeister' },
        { model = 's_m_m_autoshop_01', label = 'Mechaniker' }, { model = 's_m_y_construct_01', label = 'Bauarbeiter' }, { model = 'a_f_y_business_01', label = 'Büroangestellte' },
        { model = 'a_m_y_business_01', label = 'Büroangestellter' }, { model = 'a_c_rottweiler', label = 'Hund' },
    },
    poses = {                  -- was der NPC tut, der erste Eintrag ist vorausgewählt
        { scenario = 'WORLD_HUMAN_CLIPBOARD', label = 'Klemmbrett' }, { scenario = 'WORLD_HUMAN_GUARD_STAND', label = 'Wache stehen' }, { scenario = 'WORLD_HUMAN_STAND_IMPATIENT', label = 'Warten' },
        { scenario = 'WORLD_HUMAN_AA_COFFEE', label = 'Kaffee trinken' }, { scenario = 'WORLD_HUMAN_STAND_MOBILE', label = 'Handy' }, { scenario = 'WORLD_HUMAN_SMOKING', label = 'Rauchen' },
        { scenario = 'WORLD_HUMAN_JANITOR', label = 'Fegen' },
    },
    objects = {                -- group = Überschrift in der Auswahl, gleiche Gruppen hintereinander schreiben
        { group = 'Feuerwehr', model = 'prop_fire_hosereel', label = 'Schlauchhaspel' }, { group = 'Feuerwehr', model = 'prop_fire_hosebox_01', label = 'Schlauchkasten' },
        { group = 'Feuerwehr', model = 'prop_fire_exting_1a', label = 'Feuerlöscher' }, { group = 'Feuerwehr', model = 'prop_medstation_01', label = 'Verbandskasten' },
        { group = 'Feuerwehr', model = 'prop_gascyl_01a', label = 'Gasflasche' }, { group = 'Feuerwehr', model = 'prop_generator_01a', label = 'Stromerzeuger' },
        { group = 'Feuerwehr', model = 'prop_worklight_03b', label = 'Lichtmast' }, { group = 'Feuerwehr', model = 'prop_roadcone02a', label = 'Leitkegel' },
        { group = 'Spinde und Schränke', model = 'p_cs_locker_01_s', label = 'Spind' }, { group = 'Spinde und Schränke', model = 'prop_cabinet_01', label = 'Schrank' },
        { group = 'Spinde und Schränke', model = 'bkr_prop_gunlocker_01a', label = 'Stahlschrank' }, { group = 'Spinde und Schränke', model = 'prop_toolchest_01', label = 'Werkzeugwagen' },
        { group = 'Technik', model = 'prop_laptop_01a', label = 'Laptop' }, { group = 'Technik', model = 'prop_monitor_w_large', label = 'Bildschirm' },
        { group = 'Technik', model = 'prop_tv_flat_01', label = 'Fernseher' }, { group = 'Technik', model = 'prop_printer_01', label = 'Drucker' }, { group = 'Technik', model = 'prop_elecbox_10', label = 'Schaltkasten' },
        { group = 'Möbel', model = 'prop_table_03', label = 'Tisch' }, { group = 'Möbel', model = 'prop_bench_01a', label = 'Bank' }, { group = 'Möbel', model = 'prop_couch_01', label = 'Sofa' },
        { group = 'Möbel', model = 'v_corp_offchair', label = 'Bürostuhl' }, { group = 'Möbel', model = 'prop_fridge_01', label = 'Kühlschrank' }, { group = 'Möbel', model = 'prop_vend_coffe_01', label = 'Kaffeeautomat' },
    },
}
