-- Auswahl im /stationcreator. Modelle, die es auf dem Server nicht gibt, zeigt der Creator nicht an.
-- Jedes andere Modell lässt sich dort auch eintippen oder in der Umgebung anvisieren und kopieren.
Config.Creator = {
    distance = 60.0,           -- ab hier erscheinen NPCs und Objekte der Wachen
    reach = 40.0,              -- so weit kann man zielen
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
    objects = {
        { model = 'p_cs_locker_01_s', label = 'Spind' }, { model = 'prop_cabinet_01', label = 'Schrank' }, { model = 'prop_toolchest_01', label = 'Werkzeugwagen' },
        { model = 'prop_laptop_01a', label = 'Laptop' }, { model = 'prop_monitor_w_large', label = 'Bildschirm' }, { model = 'prop_elecbox_10', label = 'Schaltkasten' },
        { model = 'prop_fire_exting_1a', label = 'Feuerlöscher' }, { model = 'prop_table_03', label = 'Tisch' }, { model = 'prop_bench_01a', label = 'Bank' },
        { model = 'prop_vend_coffe_01', label = 'Kaffeeautomat' }, { model = 'prop_roadcone02a', label = 'Leitkegel' },
    },
}
