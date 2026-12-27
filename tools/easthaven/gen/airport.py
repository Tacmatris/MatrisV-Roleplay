"""Flughafen: Vorfahrt, Terminal-Vorfeld, Rollweg, Piste, Tower, Hangars, Parkplatz, Zaun; ausserdem Anbauten der oeffentlichen Gebaeude."""
import math
import numpy as np
from world import *
from city import road_st, road_av, slab, driveway, sy, ax, AW, STW
from buildings import Face, windows, roof, cornice
TX, TY = 365., 0.
RWX, RW, RY = 640., 22.5, 760.      # Pistenmitte, halbe Breite, halbe Laenge
def digits(ch):
    """7-Segment-artige Pistenziffern als Rechtecke in 3x9 m"""
    S = {'a': (0, 8, 3, 9), 'g': (0, 4, 3, 5), 'd': (0, 0, 3, 1), 'f': (0, 4.5, .8, 9), 'b': (2.2, 4.5, 3, 9), 'e': (0, 0, .8, 4.5), 'c': (2.2, 0, 3, 4.5)}; return [S[k] for k in {'0': 'abcdef', '1': 'bc', '3': 'abgcd', '6': 'afgedc', '8': 'abcdefg'}[ch]]
def ground(W, G, holes):
    X0, X1, Y0, Y1 = ax(8) + AW, 740., -770., 770.
    def g(x, y): return G.setdefault(('air', int((x - X0) // 230), int((y - Y0) // 220)), Mesh())
    R = [(X0, Y0, X1, Y1, 'grass')]; q = lambda *a: R.append(a)
    q(395.25, -420, 500, 420, 'concrete')                                            # Vorfeld
    q(508.5, -740, 531.5, 740, 'asphalt'); q(519.9, -740, 520.1, 740, 'paint_yellow')     # Rollweg
    for y in (-722, -260, 60, 330, 722): q(531.5, y - 12, RWX - RW - 6, y + 12, 'asphalt'); q(531.5, y - .1, RWX - RW - 6, y + .1, 'paint_yellow'); [q(RWX - RW - 26 + i * 1.0, y - 12, RWX - RW - 25.7 + i * 1.0, y + 12, 'paint_yellow') for i in range(4)]
    for y in (-330, -110, 110, 330): q(500, y - 12, 508.5, y + 12, 'asphalt'); q(470, y - .1, 508.5, y + .1, 'paint_yellow')
    for x in (440.,): q(x - .1, -330, x + .1, 330, 'paint_yellow'); q(x + 30 - .1, -330, x + 30 + .1, 330, 'paint_yellow')
    for x in np.arange(397, 499, 1e9): pass
    rx0, rx1 = RWX - RW, RWX + RW; q(rx0 - 6, -RY, rx1 + 6, RY, 'asphalt'); [q(a, -RY + 1, a + .9, RY - 1, 'paint_white') for a in (rx0, rx1 - .9)]
    [q(RWX - .45, y, RWX + .45, y + 30, 'paint_white') for y in np.arange(-RY + 90, RY - 100, 50)]
    for s in (-1, 1):
        for i in range(6): [q(*(sorted((RWX + sg * (3 + i * 3.4), RWX + sg * (4.8 + i * 3.4)))[0], min(s * (RY - 8), s * (RY - 38))), sorted((RWX + sg * (3 + i * 3.4), RWX + sg * (4.8 + i * 3.4)))[1], max(s * (RY - 8), s * (RY - 38)), 'paint_white') for sg in (-1, 1)]
        [q(RWX + sg * 10 - 3, min(s * (RY - 300), s * (RY - 345)), RWX + sg * 10 + 3, max(s * (RY - 300), s * (RY - 345)), 'paint_white') for sg in (-1, 1)]
        for d in (150, 225, 450): [q(RWX + sg * (9 + i * 3) - .9, min(s * (RY - d), s * (RY - d - 22.5)), RWX + sg * (9 + i * 3) + .9, max(s * (RY - d), s * (RY - d - 22.5)), 'paint_white') for sg in (-1, 1) for i in range(3 if d == 150 else 2 if d == 225 else 1)]
        for k, ch in enumerate('36' if s < 0 else '18'):                              # 36 im Sueden, 18 im Norden (auf dem Kopf)
            for a, b, c, d in digits(ch): x0, y0, x1, y1 = -4 + k * 5 + a, b, -4 + k * 5 + c, d; (q(RWX + x0, -RY + 46 + y0, RWX + x1, -RY + 46 + y1, 'paint_white') if s < 0 else q(RWX - x1, RY - 46 - y1, RWX - x0, RY - 46 - y0, 'paint_white'))
    # Standplaetze vor dem Terminal
    for y in (-22, 2, 22): q(417, y - .1, 440, y + .1, 'paint_yellow')
    # Parkplatz P1 suedlich, Frachthof noerdlich, Vorfahrt
    px0, py0, px1, py1 = X0 + 12, -210., 384., -72.
    q(px0, py0, px1, py1, 'asphalt'); [q(px0 + 3 + i * 2.8, y, px0 + 3.12 + i * 2.8, y + 5, 'paint_white') for i in range(29) for y in (-205, -187.9, -182.9, -165.9, -160.9, -143.9, -138.9, -121.9, -116.9, -99.9, -94.9, -78)]
    q(X0, -150, px0, -143, 'asphalt'); q(X0 + 12, 80, 384, 420, 'concrete'); q(X0, 150, X0 + 12, 158, 'asphalt')
    q(X0, sy(7) - STW, 360, sy(7) + STW, 'asphalt'); q(X0, sy(8) - STW, 360, sy(8) + STW, 'asphalt'); q(348, sy(7) - STW, 360, sy(8) + STW, 'asphalt'); q(X0 + 4, sy(7) - .06, 346, sy(7) + .06, 'paint_yellow'); q(X0 + 4, sy(8) - .06, 346, sy(8) + .06, 'paint_yellow')
    q(X0, sy(7) + STW, 348, sy(8) - STW, None); q(360, sy(7) - STW - 4, 365 - .25, sy(8) + STW + 4, None); q(364.75, -36.25, 395.25, 36.25, None); [q(352 + 4 * k - .05, -40 + i * 8, 352 + 4 * k + .05, -37 + i * 8, 'paint_white') for k in (0, 1) for i in range(10)]
    q(364.75, -60, 395.25, -36.25, 'concrete'); q(364.75, 36.25, 395.25, 60, 'concrete')
    # in Kacheln zerlegen
    xs = [X0, 395.25, 508.5, X1]; ys = np.linspace(Y0, Y1, 8)
    for a, b in zip(xs, xs[1:]):
        for c, d in zip(ys, ys[1:]):
            L = [(max(r[0], a), max(r[1], c), min(r[2], b), min(r[3], d), r[4]) for r in R if r[0] < b - .001 and r[2] > a + .001 and r[1] < d - .001 and r[3] > c + .001]; paint(G.setdefault(('air', a, c), Mesh()), None, L, G0)
    m = G.setdefault(('air', X0, ys[3]), Mesh()); H = [(*h, None) for h in holes if X0 < h[0] < 348 and -60 < h[1] < 60]
    slab(m, X0, sy(7) + STW, 348, sy(8) - STW, [(X0 + 4, sy(7) + STW + 4, 344, sy(8) - STW - 4, 'plaza')] + [(x, y, x + 18, y + 22, 'grass') for x in (X0 + 8,) for y in (-36, 14)] + H); curb(m, 360, -60, 364.75, 60); paint(m, None, [(360, -60, 364.75, 60, 'sidewalk')], Z1)
Z1 = G0 + SW
from city import curb
def tower():
    m = Mesh(); L = Mesh(); H = 34
    for i in range(1): m.box('conc_panel', -4, -4, 0, 4, 4, H, skip='b', col=True); m.box('conc_dark', -4.2, -4.2, 0, 4.2, 4.2, 1.2, skip='b', col=True)
    [m.box('win_a_k' if 0 else 'glass_dark', x - .6, -4.03, z, x + .6, -4., z + 1.6) for z in range(6, 32, 5) for x in (-2, 2)]; m.sign('door_glass', (0, -4.22, 1.1), 1.6, 2.2)
    n = 8; A = [(math.cos(math.pi / 8 + i * math.pi / 4), math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(n + 1)]
    for i in range(n):
        a, b = A[i], A[i + 1]; P = lambda p, r, z: (p[0] * r, p[1] * r, z)
        for (r0, z0), (r1, z1), mt in (((4.2, H - 1), (6.4, H + 1.5), 'conc_panel'), ((6.4, H + 1.5), (6.4, H + 2.6), 'metal_white'), ((6.4, H + 2.6), (7.1, H + 5.4), 'glass_dark'), ((7.1, H + 5.4), (7.4, H + 6.2), 'metal_white')): q = [P(a, r0, z0), P(b, r0, z0), P(b, r1, z1), P(a, r1, z1)]; m.quad(mt, *q, col=True)
        m.quad('roof_felt', (0, 0, H + 6.2), P(a, 7.4, H + 6.2), P(b, 7.4, H + 6.2), P(b, 7.4, H + 6.2), n=(0, 0, 1)); m.beam('metal_white', P(a, 6.42, H + 2.6), P(a, 7.12, H + 5.4), .15)
    m.cyl('metal_red', 0, 0, H + 6.2, H + 12, .12, .05, n=6); m.box('em_red', -.15, -.15, H + 12, .15, .15, H + 12.3); m.light((0, 0, H + 12.5), (255, 30, 20), 3, 14, corona=1.2); m.cyl('metal_grey', 2, 1, H + 6.2, H + 8, .5, n=10)
    L.box('conc_panel', -4, -4, 0, 4, 4, H, skip='b'); L.cyl('glass_dark' if 0 else 'metal_white', 0, 0, H - 1, H + 1.5, 4.2, 6.4, n=8, caps=''); L.cyl('steel', 0, 0, H + 1.5, H + 6.2, 6.4, 7.4, n=8); return m, L
def hangar():
    """40 x 36 m, Tor nach -y offen"""
    m = Mesh(); L = Mesh(); w, d, h = 20., 18., 11.; N = 8; arc = [(-w + 2 * w * i / N, h + 4.2 * math.sin(math.pi * i / N)) for i in range(N + 1)]
    for M_, full in ((m, 1), (L, 0)):
        c = dict(col=True) if full else {}
        M_.wall('corr_grey', (w, -d), (w, d), 0, h, **c); M_.wall('corr_grey', (w, d), (-w, d), 0, h, **c); M_.wall('corr_grey', (-w, d), (-w, -d), 0, h, **c)
        for (a, z0), (b, z1) in zip(arc, arc[1:]): M_.quad('corr_grey', (a, -d, z0), (b, -d, z1), (b, d, z1), (a, d, z0), **c); M_.quad('corr_grey', (a, -d, h), (b, -d, h), (b, -d, z1), (a, -d, z0)); M_.quad('corr_grey', (b, d, h), (a, d, h), (a, d, z0), (b, d, z1))
        if not full: M_.wall('metal_grey', (-w, -d), (w, -d), 0, h)
    m.rect('concrete', (-w, -d), (w, d), .02); m.wall('corr_grey', (w - .15, d), (w - .15, -d), 0, h, col=True); m.wall('corr_grey', (-w + .15, d - .15), (w - .15, d - .15), 0, h, col=True); m.wall('corr_grey', (-w + .15, -d), (-w + .15, d), 0, h, col=True)
    for (a, z0), (b, z1) in zip(arc, arc[1:]): m.quad('corr_grey', (a, d, z0 - .1), (b, d, z1 - .1), (b, -d, z1 - .1), (a, -d, z0 - .1)); [m.beam('metal_grey', (a, y, z0 - .3), (b, y, z1 - .3), .2, .4) for y in (-17.6, -9, 0, 9, 17.6)]; m.quad('corr_grey', (b, -d + .15, h), (a, -d + .15, h), (a, -d + .15, z0), (b, -d + .15, z1))
    for s in (-1, 1): [m.box('metal_blue', s * x - 2.4 if s > 0 else s * x - 2.4, -d - .5 + i * .22, 0, s * x + 2.4, -d - .36 + i * .22, h, col=True) for i, x in enumerate((17.4, 15.4))]; [m.box('metal_grey', s * (w - .3) - .2, y - .2, 0, s * (w - .3) + .2, y + .2, h, col=True) for y in (-9, 0, 9)]
    m.box('metal_blue', -w, -d - .3, h - .3, w, -d, h + .3, col=True)
    for x in (-10, 0, 10): [m.box('em_white', x - .5, y - .5, h + 1.6, x + .5, y + .5, h + 1.75) or m.light((x, y, h + 1.4), (235, 240, 255), 6, 16) for y in (-10, 6)]
    m.sign('sg_airport', (0, -d - .32, h + 1.9), 14, 1.3); return m, L
def windsock():
    m = Mesh(); m.cyl('metal_white', 0, 0, 0, 6, .06, n=8, col=True); [m.cyl('metal_red' if 0 else 'corr_orange', 0, 0, 0, .01, .01) for _ in ()]
    for i in range(5): r0, r1 = .4 - i * .05, .35 - i * .05; A = np.linspace(0, 2 * math.pi, 9); [m.quad('corr_orange' if i % 2 == 0 else 'sheet_white', (i * .6, r0 * math.cos(a), 5.8 + r0 * math.sin(a)), ((i + 1) * .6, r1 * math.cos(a), 5.8 + r1 * math.sin(a)), ((i + 1) * .6, r1 * math.cos(b), 5.8 + r1 * math.sin(b)), (i * .6, r0 * math.cos(b), 5.8 + r0 * math.sin(b)), flip=f_) for a, b in zip(A, A[1:]) for f_ in (0, 1)]
    return m
def rlight(col):
    m = Mesh(); m.cyl('metal_yellow', 0, 0, 0, .25, .06, n=6); m.cyl(col, 0, 0, .25, .4, .09, .06, n=8); return m
def build(W, G, holes):
    ground(W, G, holes); bl = lambda *a: W.block_rect(*a); W.mlos.append(('int_term', TX, TY, Z1 + .02)); W.nav['X'] = (TX, TY); bl(364, -37, 396, 37)
    t, tl = tower(); h, hl = hangar()
    for n, a, b, w, d in (('eh_ap_tower', t, tl, 15, 15), ('eh_ap_hangar', h, hl, 40, 36)): W.lib[n] = dict(mesh=a, lod=b, w=w, d=d, h=40, kind='air')
    W.bld('eh_ap_tower', 412, -100, G0, math.pi / 2); [W.bld('eh_ap_hangar', 412, y, G0, math.pi / 2) for y in (120, 175, 230, 285, 340)]
    W.add_arch('eh_ap_sock', windsock(), 'prop', 250); W.ent('eh_ap_sock', (560, -400, G0), .5); W.ent('eh_ap_sock', (560, 420, G0), .5)
    for n, c in (('eh_ap_lw', 'em_white'), ('eh_ap_lr', 'em_red'), ('eh_ap_lg', 'em_green'), ('eh_ap_lb', 'em_blue')): W.add_arch(n, rlight(c), 'prop', 500)
    for y in np.arange(-RY, RY + 1, 40): [W.ent('eh_ap_lw', (RWX + s * (RW + 1.2), y, G0)) for s in (-1, 1)]
    for s in (-1, 1): [W.ent('eh_ap_lg' if 1 else '', (RWX + x, s * (RY + 1), G0)) for x in np.arange(-21, 22, 3)]
    for y in np.arange(-730, 731, 40): [W.ent('eh_ap_lb', (520 + s * 12.2, y, G0)) for s in (-1, 1) if s < 0 or all(abs(y - q) > 14 for q in (-722, -260, 60, 330, 722))]
    for y in (-22, 2, 22): W.ent('eh_p_jet_bridge', (TX + 30.25, y, Z1 + .02 - 0), math.pi / 2)
    X0 = ax(8) + AW
    def fence(a, b, gate=()):
        L = math.dist(a, b); n = int(L // 4); an = math.atan2(b[1] - a[1], b[0] - a[0])
        for i in range(n):
            x, y = a[0] + (b[0] - a[0]) * (i + .5) / n, a[1] + (b[1] - a[1]) * (i + .5) / n
            if any(abs(x - p) < 6.5 and abs(y - q) < 6.5 for p, q in gate): continue
            W.ent('eh_p_fence_panel', (x, y, G0), an); W.block(x, y, .6)
    fence((X0 + 5, -766), (X0 + 5, -214)); fence((X0 + 5, -214), (394, -214)); fence((394, -214), (394, -60.5)); fence((394, 60.5), (394, 424), [(394, 72)] ) if 0 else None; fence((X0 + 5, 424), (X0 + 5, 766)); fence((X0 + 5, 424), (388, 424)); fence((388, 424), (388, 62)); fence((736, -766), (736, 766)); fence((X0 + 5, 766), (736, 766)); fence((X0 + 5, -766), (736, -766))
    for y in np.arange(-190, -80, 34): [W.prop('eh_p_streetlight', x, y, G0, yw, .3, True) for x, yw in ((X0 + 10, 90 - 180 + 180), (386, -90))]
    for y in (-30, 0, 30): W.prop('eh_p_streetlight', 361, y + 8, Z1, -90, .3, True); W.prop('eh_p_park_bench', 363.8, y + 13, Z1, -90, .8) if abs(y + 13) < 34 else None
    [W.prop('eh_p_bollard_quay' if 0 else 'eh_p_planter_box', 361.6, y, Z1, 90, .8) for y in (-26, -14, 14, 26)]; W.prop('eh_p_bus_shelter', 346, 34, Z1, 90, 2); W.prop('eh_p_newsstand', 300, 0, Z1, 0, 1.8); [W.prop('prop_tree_maple_02', 304.5, y, Z1, 0, 2) for y in (-30, -19, 19, 30)]; [W.prop('eh_p_flagpole', 345, y, Z1, 0, .5) for y in (-20, -6)]
    [W.prop('eh_p_streetlight', X0 + 1.2, y, Z1 if 0 else G0, 90, .3, True) if 0 else None for y in ()]
    [W.ent('eh_p_streetlight', (398, y, G0), -math.pi / 2 + math.pi) for y in np.arange(-400, -40, 45)]
    for i in range(8): W.ent(('eh_p_container', 'eh_p_container_blue', 'eh_p_container_green', 'eh_p_container_grey')[i % 4], (320 + (i % 4) * 9, 300 + (i // 4) * 14, G0)); W.block(320 + (i % 4) * 9, 300 + (i // 4) * 14, 4)
    for y, yw in ((230, 0), (360, 0), (395, math.pi)): [W.bld('eh_war0_' + t_, 338 + s * 16, y, G0, yw) for s, t_ in (((-1, 'l'), (1, 'r')) if not yw else ((-1, 'r'), (1, 'l')))]     # Frachthallen
    r = W.rnd
    for i in range(28):
        for y, d in ((-202.5, 1), (-185.4, 1), (-163.4, 1), (-141.4, 1), (-119.4, 1), (-97.4, 1)):
            if r.random() < .16: W.cargens.append(((X0 + 12 + 4.5 + i * 2.8, y, G0 + .5), d * math.pi / 2, r.choice(['asea', 'premier', 'washington', 'stanier', 'intruder', 'minivan', 'taxi', 'baller'])))
    [W.cargens.append(((362 - 4.5, y, G0 + .5), math.pi / 2, 'taxi')) for y in (-20, -13, -6)]
    n = 60                          # Baeume im Gruen
    for _ in range(420):
        x, y = r.uniform(X0 + 14, 384), r.choice((r.uniform(-755, -225), r.uniform(434, 755)))
        if W.free(x, y, 3.5): W.prop(r.choice(['prop_tree_birch_02', 'prop_tree_maple_02', 'prop_bush_med_03', 'prop_tree_eng_oak_01']), x, y, G0, 0, 3.2)

# ---------------------------------------------------------------- Anbauten der oeffentlichen Gebaeude (Aussenmodell in MLO-Koordinaten)
def annex(P, m):
    f0 = P.fp[1] - .25; n = P.name; c = P.fh - .0
    def canopy(x, y0, y1, w, z, sg=None, sw=0, sh=0, col='metal_white'):
        m.box(col, x - w / 2, y0, z, x + w / 2, y1, z + .35, col=True); [m.box('metal_grey', x + s * (w / 2 - .3) - .12, y0 + .3, -.17, x + s * (w / 2 - .3) + .12, y0 + .54, z, col=True) for s in (-1, 1)]; m.quad('em_warm', (x - .8, (y0 + y1) / 2 - .15, z - .01), (x - .8, (y0 + y1) / 2 + .15, z - .01), (x + .8, (y0 + y1) / 2 + .15, z - .01), (x + .8, (y0 + y1) / 2 - .15, z - .01)); m.light((x, (y0 + y1) / 2, z - .3), (255, 226, 180), 4, 9)
        if sg: m.box('metal_black', x - sw / 2 - .1, y0 - .1, z + .4, x + sw / 2 + .1, y0, z + .5 + sh + .1); m.sign(sg, (x, y0 - .105, z + .5 + sh / 2), sw, sh)
    if n == 'int_pdhq': canopy(0, f0 - 3, f0, 7, 3.2); m.box('metal_black', -7.6, f0 - .3, 4.35, 7.6, f0 - .14, 5.75 - .3); m.sign('sg_police_hq', (0, f0 - .31, 4.9), 15, .95); [m.cyl('em_blue', x, f0 - 3.2, 2.4, 2.8, .16, n=10, caps='tb') or m.cyl('metal_black', x, f0 - 3.2, -.17, 2.4, .06, n=8) or m.light((x, f0 - 3.3, 2.6), (60, 110, 255), 4, 7) for x in (-3.9, 3.9)]
    if n == 'int_pd12': canopy(0, f0 - 2, f0, 4.4, 3.1); m.box('metal_black', -5.2, f0 - .3, 4.3, 5.2, f0 - .14, 5.3); m.sign('sg_police_12', (0, f0 - .31, 4.8), 10, .85); [m.cyl('em_green', x, f0 - .5, 2.2, 2.6, .16, n=10, caps='tb') or m.beam('metal_black', (x, f0, 2.2), (x, f0 - .5, 2.2), .05) or m.light((x, f0 - .8, 2.4), (80, 255, 130), 3, 6) for x in (-1.9, 1.9)]
    if n in ('int_hosp1', 'int_hosp2'):
        k = n[-1]; canopy(0, f0 - 4, f0, 9, 3.3, 'sg_hosp' + k, 8.4, .8); xe = P.fp[2] + .25; ye = 5. if k == '1' else 4.; m.box('metal_red', xe, ye - 3, 3.3, xe + 5, ye + 3, 3.65, col=True); [m.box('metal_grey', xe + 4.5, ye + s * 2.7 - .12, -.17, xe + 4.74, ye + s * 2.7 + .12, 3.3, col=True) for s in (-1, 1)]; m.sign('sg_er', (xe + 5.01, ye, 3.95 + .1), 4.4, .7, yaw=math.pi / 2); m.box('metal_black', xe + 4.8, ye - 2.3, 3.65, xe + 5, ye + 2.3, 4.45); m.light((xe + 2.5, ye, 3.0), (255, 240, 235), 5, 9)
    if n == 'int_term':       # Vordach an der Westfront (x=0)
        xf = -.25; m.box('metal_white', xf - 4.2, -36.25, 6.4, xf, 36.25, 6.9, col=True); [m.cyl('metal_white', xf - 3.6, y, -.17, 6.4, .2, n=12, col=True) for y in np.arange(-32, 33, 8)]; m.box('metal_black', xf - 4.35, -9.4, 6.9, xf - 4.2, 9.4, 8.6); m.sign('sg_airport', (xf - 4.36, 0, 7.75), 18.4, 1.5, yaw=-math.pi / 2); [m.quad('em_white', (xf - 2.4, y - 1, 6.39), (xf - 2.4, y + 1, 6.39), (xf - 1.9, y + 1, 6.39), (xf - 1.9, y - 1, 6.39)) or m.light((xf - 2.1, y, 6.1), (240, 246, 255), 5, 13) for y in np.arange(-28, 29, 8)]
    if n == 'int_court':
        zb = -1.2 - .17 + .15; g = zb - .0; w0, w1 = P.fp[0] - .25, P.fp[2] + .25; y1 = P.fp[3] + .25; zg = -1.2 - .02
        for a, b in (((w1, f0), (w1, y1)), ((w1, y1), (w0, y1)), ((w0, y1), (w0, f0))): m.wall('granite', a, b, zg, 0, col=True)
        pw = 12.; D = 4.6; yp = f0 - D       # Portikus-Podest
        for a, b in (((w0, f0), (-pw, f0)), ((-pw, f0), (-pw, yp)), ((pw, yp), (pw, f0)), ((pw, f0), (w1, f0))): m.wall('granite', a, b, zg, 0, col=True)
        m.rect('granite', (-pw, yp), (pw, f0), 0, col=True); m.rect('granite', (-1.7, f0), (1.7, 0), .0); N = 7
        for i in range(N): z = -(i + 1) * 1.22 / (N + 0); y = yp - i * .36; m.quad('limestone', (-pw, y, z), (pw, y, z), (pw, y, z + 1.22 / N), (-pw, y, z + 1.22 / N)); m.rect('limestone', (-pw, y - .36), (pw, y), z) if i < N - 1 else None
        m.cquad([(-pw, yp - .36 * N, zg), (pw, yp - .36 * N, zg), (pw, yp, 0), (-pw, yp, 0)], 11, flags=1); [m.box('granite', s * pw - (0 if s > 0 else 1.2), yp - 2.6, zg, s * pw + (1.2 if s > 0 else 0), f0, .35, col=True, skip='b') for s in (-1, 1)]
        # Rollstuhlrampe Ostseite
        xr = pw + 1.2; m.quad('concrete', (xr + 12, f0 - 2.0, zg), (xr + 12, f0 - .1, zg), (xr, f0 - .1, 0), (xr, f0 - 2., 0), flip=False, col=True); m.wall('granite', (xr, f0 - 2), (xr + 12, f0 - 2), zg, zg + .01); q = [(xr, f0 - 2, zg), (xr + 12, f0 - 2, zg), (xr + 12, f0 - 2, zg), (xr, f0 - 2, 0)]; m.quad('granite', *q); m.beam('metal_black', (xr, f0 - 2, .95), (xr + 12, f0 - 2, zg + .95), .05); m.p and None
        H = 10.2; r = .55
        for x in (-10.5, -6.3, -2.4, 2.4, 6.3, 10.5):
            y = yp + .95; m.box('limestone', x - .75, y - .75, 0, x + .75, y + .75, .4, skip='b'); m.cyl('limestone', x, y, .4, H - .6, r, r * .85, n=16, caps='', col=True); m.box('limestone', x - .7, y - .7, H - .6, x + .7, y + .7, H)
        m.box('trim_stone', -pw, yp + .1, H, pw, f0 + .0, H + 1.8, col=True); m.sign('sg_court', (0, yp + .09, H + .95), 19, 1.15)
        a, b, t = (-pw - .4, yp - .2, H + 1.8), (pw + .4, yp - .2, H + 1.8), (0, yp - .2, H + 5.4); m.quad('limestone', a, b, t, t); e = lambda p: (p[0], f0 + 5, p[2]); m.quad('copper', t, b, e(b), e(t), flip=False); m.quad('copper', a, t, e(t), e(a)); m.quad('limestone', e(b), e(a), e(t), e(t)); m.rect('trim_stone', (-pw - .4, yp - .2), (pw + .4, f0 + 5), H + 1.8, up=False); m.sign('sg_seal', (0, yp - .21, H + 3.2), 2.2, 2.2); m.beam('trim_stone', a, t, .5, .5); m.beam('trim_stone', t, b, .5, .5)
        [m.light((x, yp + 1.5, H - .4), (255, 226, 180), 7, 13) for x in (-8, 0, 8)]
        zt = P.fh * P.total + 1.; cx, cy = 0, 19; m.cyl('limestone', cx, cy, zt - .8, zt + 3.4, 7.4, n=24, caps=''); m.cyl('trim_stone', cx, cy, zt + 3.4, zt + 3.9, 7.8, n=24)
        for i in range(24): an = i * math.pi / 12 + math.pi / 24; m.sign('win_a_k', (cx + 7.42 * math.cos(an), cy + 7.42 * math.sin(an), zt + 1.6), 1.0, 2.2, yaw=an + math.pi / 2) if i % 2 else None
        K = 7
        for j in range(K): a0, a1 = j / K * math.pi / 2, (j + 1) / K * math.pi / 2; m.cyl('copper', cx, cy, zt + 3.9 + 6.6 * math.sin(a0), zt + 3.9 + 6.6 * math.sin(a1), 7.2 * math.cos(a0) + .001, max(7.2 * math.cos(a1), .01), n=24, caps='')
        m.cyl('copper', cx, cy, zt + 10.4, zt + 12.2, .7, .5, n=12); m.cyl('brass', cx, cy, zt + 12.2, zt + 14.2, .12, .02, n=8); m.cbox(cx - 6, cy - 6, zt - 1, cx + 6, cy + 6, zt + 8, 11)
def small_props(W):
    m = Mesh(); L = 21.; [m.box('wood_plank', -.03, -L / 2 + i * .15, .05, .03, -L / 2 + i * .15 + .135, 1.7) for i in range(int(L / .15))]; [m.box('wood_plank', -.08, -L / 2, z, -.03, L / 2, z + .1) for z in (.4, 1.35)]; m.cbox(-.05, -L / 2, 0, .05, L / 2, 1.7, 70); W.add_arch('eh_garden_fence', m, 'prop', 90)
    m = Mesh(); m.cyl('metal_black', 0, .6, 0, 3.4, .08, n=8, col=True); m.beam('metal_black', (0, .6, 3.3), (0, .05, 3.3), .07); m.box('plastic_white', -.9, 0, 2.9, .9, .05, 3.95, col=True); m.sign('metal_red', (0, -.002, 3.25), .6, .04); A = np.linspace(0, 2 * math.pi, 13); [m.beam('metal_red', (.225 * math.cos(a), -.25 + .225 * math.sin(a), 3.05), (.225 * math.cos(b), -.25 + .225 * math.sin(b), 3.05), .02) for a, b in zip(A, A[1:])]; W.add_arch('eh_hoop', m, 'prop', 120)
    m = Mesh(); [m.box('wood_plank', x - .08, y - .08, 0, x + .08, y + .08, 2.9, col=True) for x in (-1.2, 1.2) for y in (-1.2, 1.2)]; m.box('wood_plank', -1.3, -1.3, 1.3, 1.3, 1.3, 1.4, col=True); m.quad('metal_green', (-1.5, -1.5, 2.8), (1.5, -1.5, 2.8), (0, 0, 4), (0, 0, 4)); m.quad('metal_green', (1.5, -1.5, 2.8), (1.5, 1.5, 2.8), (0, 0, 4), (0, 0, 4)); m.quad('metal_green', (1.5, 1.5, 2.8), (-1.5, 1.5, 2.8), (0, 0, 4), (0, 0, 4)); m.quad('metal_green', (-1.5, 1.5, 2.8), (-1.5, -1.5, 2.8), (0, 0, 4), (0, 0, 4)); [m.quad('metal_yellow', (-.4, -1.3, 1.4), (-.4, -4.2, .25), (.4, -4.2, .25), (.4, -1.3, 1.4), flip=k, col=True) for k in (0, 1)]; [m.beam('metal_blue', (s * .42, -1.3, 1.55), (s * .42, -4.2, .4), .05, .25) for s in (-1, 1)]; [m.beam('metal_grey', (x, 1.35 + .0 + .5, 0), (x, 1.3, 1.4), .05) for x in (-.3, .3)]; [m.beam('metal_grey', (-.3, 1.85 - .55 * i / 5, 1.4 * i / 5), (.3, 1.85 - .55 * i / 5, 1.4 * i / 5), .04) for i in range(1, 5)]
    for x in (5, 9.4): [m.beam('metal_blue', (x, y, 0), (x, 0, 2.5), .08) for y in (-1.1, 1.1)]
    m.beam('metal_blue', (5, 0, 2.5), (9.4, 0, 2.5), .08); [m.beam('metal_grey', (x + s * .22, 0, 2.5), (x + s * .22, 0, .5), .02) for x in (6.2, 8.2) for s in (-1, 1)]; [m.box('rubber', x - .25, -.1, .46, x + .25, .1, .5) for x in (6.2, 8.2)]; W.add_arch('eh_playground', m, 'prop', 120)
    m = Mesh(); m.cyl('metal_black', 0, 0, 0, .4, .14, .08, n=10); m.cyl('metal_black', 0, 0, .4, 3.1, .045, n=8, col=True); m.cyl('em_warm', 0, 0, 3.1, 3.5, .13, .17, n=8, caps=''); m.cyl('metal_black', 0, 0, 3.5, 3.7, .24, .03, n=8, caps=''); m.light((0, 0, 3.3), (255, 210, 146), 5, 12, corona=.5, t=0xF0003F); W.add_arch('eh_lantern', m, 'prop', 150)
