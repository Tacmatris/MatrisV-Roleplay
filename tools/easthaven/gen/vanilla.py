"""Original-Props aus GTA V. Es werden nur Namen referenziert - Modell, Textur, Kollision, Licht und LOD-Stufen kommen aus der Installation des Spielers.

Ausrichtung und Ursprungshoehe sind aus den Originalplatzierungen in Los Santos abgeleitet (gta-v-data-dumps, 27.500 Objekte):
  * Vorderseite ist -y (Briefkasten: Strasse bei +y, Bank/Wartehaus: Strasse bei -y, Stuhl: Schreibtisch bei -y)
  * Lampenarm zeigt nach -y, Ampelausleger nach -x
  * Ursprung am Boden, ausser bei den Automaten (+.95 / +.92 m)
lodDist -1 = LOD-Distanz des Original-Archetyps."""
import math, random
import numpy as np
from core import rotz
LOD = -1.
# eigenes Prop -> [(GTA-Prop, dx, dy, dz, dyaw Grad)]; mehrere Listen = Varianten, Auswahl fest nach Position
ONE = lambda n, dx=0., dy=0., dz=0., a=0.: [(n, dx, dy, dz, a)]
SWAP = {
    'eh_p_streetlight': [ONE('prop_streetlight_01')], 'eh_lantern': [ONE('prop_streetlight_09')], 'eh_p_traffic_light': [ONE('prop_traffic_01a', a=90.)],
    'eh_p_park_bench': [ONE('prop_bench_01a')], 'eh_p_mailbox': [ONE('prop_postbox_01a')], 'eh_p_bus_shelter': [ONE('prop_busstop_02')], 'eh_p_food_cart': [ONE('prop_hotdogstand_01')],
    'eh_p_dumpster_eh': [ONE('prop_dumpster_01a'), ONE('prop_dumpster_02a'), ONE('prop_dumpster_02b')],
    'eh_p_vending_machine': [ONE('prop_vend_soda_01', dy=-.07, dz=.95), ONE('prop_vend_soda_02', dy=-.07, dz=.95), ONE('prop_vend_snak_01', dy=-.1, dz=.92)],
    'eh_p_office_chair': [ONE('v_corp_offchair')], 'eh_p_judge_chair': [ONE('prop_off_chair_01')], 'eh_p_visitor_chair': [ONE('prop_off_chair_03')], 'eh_p_water_cooler': [ONE('prop_watercooler', dy=-.03)],
    'eh_p_seat_row': [[('prop_waiting_seat_01', x, -.04, 0., 0.) for x in (-.7, 0., .7)]],
}
HARBOUR = ONE('prop_streetlight_03')          # Hafen und Flughafen
SIZE = {  # Breite x Tiefe x Hoehe in m
    'prop_plant_int_02a': (.84, .83, 1.94), 'prop_plant_int_04b': (.92, .76, .96), 'prop_couch_lg_02': (2.2, .81, .85),
    'prop_air_trailer_1a': (4.26, 1.63, 2.01), 'prop_air_trailer_2a': (4.26, 1.62, 2.01), 'prop_air_trailer_3a': (4.24, 1.62, 1.31), 'prop_air_cargo_01a': (2.16, 1.57, 1.45), 'prop_air_cargo_02a': (1.82, 1.53, 1.67), 'prop_air_cargo_04a': (2.04, 2.39, 1.64), 'prop_air_gasbogey_01': (1.4, 3.05, 1.42), 'prop_air_generator_01': (1.68, 2.56, 1.85), 'prop_air_bagloader': (6.65, 1.62, 2.32), 'prop_air_stair_01': (5.39, 1.98, 4.2), 'prop_air_conelight': (.36, .36, 1.29), 'prop_air_fueltrail1': (1.9, 3.39, 1.81),
    'prop_toolchest_05': (1.69, .72, .96), 'prop_engine_hoist': (1.16, 2.76, 2.19), 'prop_generator_01a': (.85, 1.26, .93), 'prop_barrel_02a': (.56, .56, .97), 'prop_boxpile_02b': (1.85, 1.62, 1.25), 'prop_boxpile_06b': (1.95, 1.66, 1.69), 'prop_boxpile_07d': (2.98, 1.57, 1.55), 'prop_pallet_pile_01': (1.75, 1.98, 1.), 'prop_pallet_pile_02': (1.75, 1.98, 2.23), 'prop_mb_cargo_02a': (2.49, 2.48, 2.27), 'prop_cablespool_01a': (2.18, 1.1, 2.18), 'prop_watercrate_01': (1.12, 1.13, 1.11), 'prop_skip_05a': (2.5, 4.3, 2.25),
    'prop_luggage_01a': (.55, .27, .81), 'prop_luggage_03a': (.44, .4, .9), 'prop_luggage_09a': (.52, .58, .96), 'prop_luggage_07a': (.76, .41, .41)}
# Moebel, deren Ursprung nicht belegt ist: das Client-Skript richtet sie an der echten Modellgroesse aus; fehlt das Modell, erscheint das eigene
SLOT = {'eh_p_plant': ('prop_plant_int_02a', 'prop_plant_int_04b'), 'eh_p_sofa': ('prop_couch_lg_02',)}
OWN = {'eh_p_plant': (-.03, .27), 'eh_p_sofa': (0., .42)}      # Mitte x, Rueckkante y des eigenen Modells
def pick(L, p): return L[int(abs(round(p[0] * 7.3) + round(p[1] * 3.1))) % len(L)]
def swap(n, p, yaw):
    """Ersatz fuer ein eigenes Prop: Liste (name, pos, yaw) oder None"""
    if n not in SWAP: return None
    V = pick(SWAP[n], p)
    return [(q, tuple(rotz([(dx, dy, dz)], yaw)[0] + np.array(p, float)), yaw + math.radians(a)) for q, dx, dy, dz, a in V]
def slot(m, own, p, yaw, inside):
    """Eintrag fuer client/props.lua; Anker = Rueckkante unten Mitte"""
    w, l, h = SIZE[m]; cx, by = OWN[own] if own else (0., l / 2); a = rotz([(cx, by, 0.)], yaw)[0] + np.array(p, float)
    return dict(m=m, f=own, p=a, h=math.degrees(yaw) % 360, s=(w, l, h), i=inside)
def interior(ents):
    """(name, pos, yaw, raum) -> (Entities, Skriptmoebel)"""
    E, S = [], []
    for n, p, yaw, rm in ents:
        V = swap(n, p, yaw)
        if V: E += [(q, a, y, rm) for q, a, y in V]
        elif n in SLOT: S.append(slot(pick(SLOT[n], p), n, p, yaw, True))
        else: E.append((n, p, yaw, rm))
    return E, S
def is_v(n): return not n.startswith('eh_')

def street(W, cx, cy, t, Z):
    """Zusaetzliche Strassenmoebel; Abstand und Drehung zur Fahrbahn wie in Los Santos"""
    R = random.Random(f'{cx}/{cy}'); P = lambda n, x, y, yaw, r: W.prop(n, cx + x, cy + y, Z, yaw, r)
    P(R.choice(('prop_elecbox_04a', 'prop_elecbox_05a')), -44, 42.7, 0, .9)
    if t in 'NAOT':
        P('prop_phonebox_04', 34, -42.7, 180, .7) if R.random() < .6 else None; P('prop_news_disp_02a', 36.5, 42.9, 0, .5) if R.random() < .6 else None
        [P('prop_parknmeter_01', x, s * 43.45, 0 if s > 0 else 180, .3) for s in (-1, 1) for x in (-32, -20, -8, 4, 20, 32)]
    if t in 'JBTO': P('prop_recyclebin_01a', -41.5, 42.8, 180, .5)

def yards(W, G0, Zd, dock):
    """Vorfeld, Hangars, Frachthof, Kai: Ausstattung ueber client/props.lua. Rueckgabe: Liste slot()"""
    S = []; R = random.Random('easthaven-yards')
    def put(m, x, y, z, deg=0., free=True):
        w, l, h = SIZE[m]; r = math.hypot(w, l) / 2
        if free and not W.free(x, y, r): return
        W.block(x, y, r); S.append(slot(m, None, (x, y, z), math.radians(deg), False))
    for i, y in enumerate((-10.5, 12.5)):            # zwischen den Fluggastbruecken
        put('prop_air_trailer_1a', 402, y - 3, G0, 90); put('prop_air_trailer_3a', 402, y + 3, G0, 90); put('prop_air_gasbogey_01', 407, y + 2.5, G0, 0); put('prop_air_generator_01', 407, y - 2, G0, 0)
    put('prop_air_bagloader', 413, -34, G0, 0); put('prop_air_stair_01', 413, 36, G0, 0); put('prop_air_stair_01', 413, 41, G0, 0); put('prop_air_fueltrail1', 402, -46, G0, 0); put('prop_air_fueltrail1', 406, -46, G0, 0)
    for y in (-34, -10, 14, 34): put('prop_air_conelight', 444, y, G0)
    for i, x in enumerate((400, 404, 408, 412)): put(('prop_air_cargo_01a', 'prop_air_cargo_02a', 'prop_air_cargo_04a')[i % 3], x, 62, G0, 90)
    for y in (120, 175, 230, 285, 340):              # Hangars: an der Rueckwand, Vorderseite zum Tor (+x)
        put('prop_toolchest_05', 397.2, y - 6, G0, 90, False); put('prop_toolchest_05', 397.2, y - 3.6, G0, 90, False); put('prop_engine_hoist', 399, y + 6, G0, 0, False); put('prop_generator_01a', 398, y + 1.5, G0, 90, False); [put('prop_barrel_02a', 397 + a, y + 10 + b, G0, 0, False) for a, b in ((0, 0), (.7, .1), (.3, .75))]
    B = ('prop_boxpile_02b', 'prop_boxpile_06b', 'prop_boxpile_07d', 'prop_pallet_pile_01', 'prop_pallet_pile_02', 'prop_mb_cargo_02a', 'prop_cablespool_01a', 'prop_watercrate_01')
    for x in range(312, 380, 9):
        for y in (262, 270, 278): put(R.choice(B), x + R.uniform(-1, 1), y, G0, R.choice((0, 90, 180))) if R.random() < .7 else None
    X0, Y0, X1, Y1 = dock
    for y in np.arange(Y0 + 41, Y1 - 12, 34):        # Kai: zwischen Fahrstreifen und Containerreihen
        if abs(y + 450) < 26: continue
        for k in range(3): put(R.choice(B), X0 + 35.5, y - 5 + k * 5, Zd, 90 * R.randrange(4))
        if R.random() < .4: put('prop_skip_05a', X1 - 6, y, Zd, 90)
    return S

def apply(W):
    """Strassenmoebel in W.ents durch Originale ersetzen; e['o'] merkt sich das eigene Modell (nur fuer die Vorschau)"""
    N = []; TL = []
    for e in W.ents:
        n = e['n']
        if n == 'eh_p_streetlight' and (e['p'][0] > 390 or e['p'][0] < -704): V = [(HARBOUR[0][0], e['p'], e['y'])]
        else: V = swap(n, e['p'], e['y'])
        if not V: N.append(e); continue
        for i, (q, p, y) in enumerate(V):
            N.append(dict(e, n=q, p=np.array(p, float), y=y, lod=None, o=(n, e['p'], e['y']) if i == 0 else ('', p, y)))
            if q == 'prop_traffic_01a': TL.append(dict(x=p[0], y=p[1], z=p[2], ew=abs(math.cos(e['y'])) > .5))      # Signal nach +-x = Ost-West-Verkehr
    W.ents = N; return TL
