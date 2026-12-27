"""Stadt: Strassenraster, Bloecke, Gebaeude, Park, oeffentliche Gebaeude, Strassenmoebel, Hafen, Kueste."""
import math, random
import vanilla
import numpy as np, shapely
from shapely.geometry import Polygon, LineString, Point, box
from world import *
from buildings import R as RND
NC, NR = 8, 15
ax = lambda i: -680. + 120 * i
sy = lambda j: -750. + 100 * j
AW, STW, SWK = 8., 6., 4.       # halbe Avenue, halbe Strasse, Gehweg
Z1 = G0 + SW
# Zeile 0 = Sueden; Spalte 0 = Westen
MAP = ['WNTTTTON', 'WNTTTTOL', 'WNOTTTON', 'WKOTJTON', 'WNAOCPOA', 'WNNAAHAN', 'WNLAOANN', 'NNAAAANR', 'RNAGGANR', 'RRAGGAKR', 'NRAGGARR', 'NQAGGANR', 'RRNAASBR', 'RRNNNNRR', 'RRRRRRRR']
MAP_KIND = {'W': 'Lager', 'N': 'Mietshaeuser', 'T': 'Hochhaeuser', 'O': 'Bueros', 'L': 'Parkplatz', 'K': 'Spielplatz', 'J': 'Justice Square', 'A': 'Apartments', 'C': 'Gericht', 'P': 'PD HQ', 'H': 'Klinik', 'R': 'Reihenhaeuser', 'G': 'Park', 'Q': '12th', 'S': 'St. Brigid', 'B': 'Brigid Square'}
TREES = {'R': ['prop_tree_birch_02', 'prop_tree_maple_02'], 'A': ['prop_tree_maple_03', 'prop_tree_maple_02'], 'N': ['prop_tree_birch_04'], 'O': ['prop_tree_lficus_02'], 'T': ['prop_tree_lficus_02'], 'L': ['prop_tree_birch_04']}
PUB = {'P': ('int_pdhq', -20, 0.), 'Q': ('int_pd12', -20, 0.), 'H': ('int_hosp1', -22, 0.), 'S': ('int_hosp2', -20, 0.), 'C': ('int_court', -12, 1.2)}
bc = lambda c: ax(c) + 60
br = lambda r: sy(r) + 50

def road_av(m, x, y0, y1, cw0=True, cw1=True):
    """Avenue-Abschnitt (Nord-Sued)"""
    R = [(x - AW, y0, x + AW, y1, 'asphalt')] + [(x + d - .06, y0 + 5, x + d + .06, y1 - 5, 'paint_yellow') for d in (-.14, .14)]
    n = int((y1 - y0 - 14) / 9)
    for d in (-3.9, 3.9): R += [(x + d - .06, y0 + 7 + i * 9, x + d + .06, y0 + 10 + i * 9, 'paint_white') for i in range(n)]
    for on, y, s in ((cw0, y0, 1), (cw1, y1, -1)):
        if on: R += [(x - 7.4 + i * 1.2, min(y + s * .8, y + s * 3.6), x - 6.8 + i * 1.2, max(y + s * .8, y + s * 3.6), 'paint_white') for i in range(13)]; a, b = sorted((y + s * 4.4, y + s * 4.8)); R.append((x + (0.3 if s < 0 else -AW + .3), a, x + (AW - .3 if s < 0 else -.3), b, 'paint_white'))
    paint(m, None, R, G0)
def road_st(m, y, x0, x1, cw0=True, cw1=True):
    R = [(x0, y - STW, x1, y + STW, 'asphalt'), (x0 + 5, y - .06, x1 - 5, y + .06, 'paint_yellow')] + [(x0 + 7, y + d - .05, x1 - 7, y + d + .05, 'paint_white') for d in (-3.7, 3.7)]
    for on, x, s in ((cw0, x0, 1), (cw1, x1, -1)):
        if on: R += [(min(x + s * .8, x + s * 3.6), y - 5.4 + i * 1.2, max(x + s * .8, x + s * 3.6), y - 4.8 + i * 1.2, 'paint_white') for i in range(9)]; a, b = sorted((x + s * 4.4, x + s * 4.8)); R.append((a, y + (.3 if s > 0 else -STW + .3), b, y + (STW - .3 if s > 0 else -.3), 'paint_white'))
    paint(m, None, R, G0)
def curb(m, x0, y0, x1, y1, z=G0, out=True):
    m.wall('curb', (x0, y0), (x1, y0), z - .05, z + SW, col=True); m.wall('curb', (x1, y0), (x1, y1), z - .05, z + SW, col=True); m.wall('curb', (x1, y1), (x0, y1), z - .05, z + SW, col=True); m.wall('curb', (x0, y1), (x0, y0), z - .05, z + SW, col=True)
def slab(m, x0, y0, x1, y1, rects, z=Z1):
    """Gehwegplatte mit Bordsteinkante"""
    e = .18; curb(m, x0, y0, x1, y1); paint(m, None, [(x0, y0, x1, y1, 'curb'), (x0 + e, y0 + e, x1 - e, y1 - e, 'sidewalk')] + rects, z)
def driveway(m, x, y, s, w=6.5):
    """abgesenkter Bordstein: Keil in die Strasse; s=-1: Strasse suedlich"""
    q = [(x - w / 2, y + s * .7, G0 + .005), (x + w / 2, y + s * .7, G0 + .005), (x + w / 2, y, Z1 + .002), (x - w / 2, y, Z1 + .002)]; q = q if s < 0 else q[::-1]; m.quad('concrete', *q, col=True)

def lay_row(W, L, rnd, x0, y, front, kinds, last=[None]):
    """fuellt 96 m Blockfront; front=-1 Sued, +1 Nord"""
    ws = {'row': [8], 'shop': [12, 16], 'apt': [24, 32], 'office': [24, 32], 'ware': [24, 32]}; names = {}
    for k, v in L.items(): names.setdefault((v['kind'], v['w']), set()).add(v['base']) if v['kind'] != 'tower' else None
    seq = []; rest = 96
    while rest > 0:
        k = rnd.choice(kinds); o = [w for w in ws[k] if w <= rest and (rest - w == 0 or rest - w >= 8 and ((rest - w) % 8 == 0 and ('row' in kinds or rest - w >= 24 if k in ('apt', 'office', 'ware') else 'row' in kinds or (rest - w) % 4 == 0 and rest - w >= 12)))]
        if not o:
            o = [w for kk in kinds for w in ws[kk] if w == rest]
            if not o: seq = []; rest = 96; continue
            k = next(kk for kk in kinds if rest in ws[kk])
        w = rnd.choice(o); c = sorted(names[(k, w)] - {seq[-1][1] if seq else None}) or sorted(names[(k, w)]); seq.append((k, rnd.choice(c), w)); rest -= w
    x = x0; out = []
    for i, (k, b, w) in enumerate(seq):
        first, end = (i == 0), (i == len(seq) - 1); tag = 'l' if first else 'r' if end else 'm'
        if front > 0: tag = {'l': 'r', 'r': 'l', 'm': 'm'}[tag]
        prev = seq[i - 1][0] if i else k; nxt = seq[i + 1][0] if not end else k
        v = L[f'eh_{b}_{tag}']; d = v['d']; sb = 3.0 if k == 'row' else 0.; cy = y - front * (sb + d / 2); W.bld(f'eh_{b}_{tag}', x + w / 2, cy, Z1, 0 if front < 0 else math.pi); out.append((k, x + w / 2, cy, w, d)); x += w
    return out

def build(W, L, P, stations):
    rnd = RND('easthaven-city'); W.lib = L
    def bld(name, x, y, z, yaw):
        v = L[name]; W.ent(name, (x, y, z), yaw, 'bld', pair=name + '_lod'); W.solid(v['mesh'], (x, y, z), yaw); hw, hd = v['w'] / 2, v['d'] / 2; W.block_rect(x - hw - .3, y - hd - .3, x + hw + .3, y + hd + .3)
    W.bld = bld; holes = [h for s in stations for h in s['holes']]; W.nav = {}
    for h in holes: W.block_rect(h[0] - 1.2, h[1] - 1.2, h[2] + 1.2, h[3] + 1.2)
    G = {}                                   # Bodenmesh je Region
    def gm(x, y):
        k = (int((x + 700) // 240), int((y + 770) // 200)); return G.setdefault(k, Mesh())
    park = lambda c, r: 0 <= c < NC and 0 <= r < NR and MAP[r][c] == 'G'
    # ---- Strassen
    for i in range(NC + 1):
        for j in range(NR + 1):
            X, Y = ax(i), sy(j); inpark = park(i - 1, j - 1) and park(i, j) and park(i - 1, j) and park(i, j - 1)
            if not inpark: paint(gm(X, Y), None, [(X - AW, Y - STW, X + AW, Y + STW, 'asphalt')], G0); W.prop('eh_p_manhole', X + 2.5, Y + 1.5, G0 + .002, 0, .1, True)
            if j < NR and not (park(i - 1, j) and park(i, j)): road_av(gm(X, Y + 50), X, Y + STW, Y + 100 - STW)
            if i < NC and not (park(i, j - 1) and park(i, j)): road_st(gm(X + 60, Y), Y, X + AW, X + 120 - AW)
    # ---- Aussenring-Gehweg (4 m) westlich/suedlich/noerdlich; Osten grenzt an den Flughafen
    x0, x1, y0, y1 = ax(0) - AW, ax(NC) + AW, sy(0) - STW, sy(NR) + STW
    for a, b, c, d in [(x0 - 4, y0 - 4, x1 + 4, y0), (x0 - 4, y1, x1 + 4, y1 + 4), (x0 - 4, y0, x0, sy(3) - STW), (x0 - 4, sy(3) + STW, x0, y1)]:
        n = max(1, round(max(c - a, d - b) / 120))
        for i in range(n):
            q = (a + (c - a) * i / n, b, a + (c - a) * (i + 1) / n, d) if c - a > d - b else (a, b + (d - b) * i / n, c, b + (d - b) * (i + 1) / n); m = gm((q[0] + q[2]) / 2, (q[1] + q[3]) / 2); curb(m, *q) if i in (0, n - 1) or 1 else 0; paint(m, None, [(*q, 'sidewalk')], Z1)
    trees = []; W.trees = trees
    def tree(n, x, y, z, s=None): trees.append((x, y)); W.prop(n, x, y, z, rnd.random() * 360, 1.0, scale=s or rnd.uniform(.85, 1.1))
    def furniture(cx, cy, t):
        """Gehwegmoeblierung rund um einen Block"""
        for s, yaw in ((-1, 0), (1, 180)):
            [W.prop('eh_p_streetlight', cx + x, cy + s * 43, Z1, yaw, .35, True) for x in (-26, 26)]
            if s < 0: W.prop('prop_fire_hydrant_1', cx - 6, cy - 43.2, Z1, 0, .4)
            W.prop('prop_bin_05a', cx + s * 45.5, cy + s * 42.9, Z1, 0, .4)
        for s, yaw in ((-1, -90), (1, 90)):
            [W.prop('eh_p_streetlight', cx + s * 51, cy + y, Z1, yaw, .35, True) for y in (-22, 22)]
        T = TREES.get(t)
        if T:
            n = rnd.choice(T)
            for s in (-1, 1): [tree(n, cx + x, cy + s * 42.8, Z1) for x in (-38, -14, 14, 38)]; [tree(n, cx + s * 50.8, cy + y, Z1) for y in (-32, -11, 11, 32)]
        k = rnd.random()
        if t in 'NAOTWCPH': W.prop('eh_p_mailbox', cx + 40, cy - 42.7, Z1, 180, .4) if k < .5 else W.prop('prop_news_disp_01a', cx + 41, cy - 42.7, Z1, 180, .5)
        if t in 'NAOTL' and k > .45: W.prop('eh_p_bus_shelter', cx + 50.2, cy + 3, Z1, 90, 2.0)
        if t in 'OT' and k < .6: W.prop('eh_p_newsstand', cx - 30, cy + 41.6, Z1, 0, 1.6); W.prop('eh_p_food_cart', cx + 30, cy - 41.6, Z1, 0, 1.3)
        if t in 'NAOT': [W.prop('eh_p_park_bench', cx + x, cy - 41.9, Z1, 0, .8) for x in (-20, 8)]
        vanilla.street(W, cx, cy, t, Z1)
    for i in range(NC + 1):                 # Ampeln: Mast an NO-/SW-/NW-/SO-Ecke
        for j in range(NR + 1):
            if (i + j) % 2 or i in (0, NC) or j in (0, NR): continue
            if park(i - 1, j - 1) and park(i, j) and park(i - 1, j) and park(i, j - 1): continue
            for a, b, yaw in ((AW + .8, STW + .9, -90), (-AW - .8, -STW - .9, 90), (-AW - .8, STW + .9, 0), (AW + .8, -STW - .9, 180)): W.prop('eh_p_traffic_light', ax(i) + a, sy(j) + b, Z1, yaw, .3, True)
    # ---- Bloecke
    for r in range(NR):
        for c in range(NC):
            t = MAP[r][c]; cx, cy = bc(c), br(r); m = gm(cx, cy); X = lambda *q: (cx + q[0], cy + q[1], cx + q[2], cy + q[3], q[4]); hl = [(*h, None) for h in holes if cx - 52 < h[0] < cx + 52 and cy - 44 < h[1] < cy + 44]
            if t == 'G': continue
            pits = [X(x - .6, s * 42.8 - .6, x + .6, s * 42.8 + .6, 'dirt') for s in (-1, 1) for x in (-38, -14, 14, 38)] + [X(s * 50.8 - .6, y - .6, s * 50.8 + .6, y + .6, 'dirt') for s in (-1, 1) for y in (-32, -11, 11, 32)] if t in TREES else []
            S = lambda rects: slab(m, cx - 52, cy - 44, cx + 52, cy + 44, pits + [X(*q) for q in rects] + hl)
            if t in PUB:
                nm, fy, up = PUB[t]; p = P[nm]; fp = p.fp; e = .25; fx0, fy0, fx1, fy1 = fp[0] - e, fy + fp[1] - e, fp[2] + e, fy + fp[3] + e
                Rr = [(-48, -40, 48, 40, 'plaza'), (-46, -36, fx0 - 3, fy1, 'grass'), (fx1 + (10 if t in 'HS' else 3), -36, 46, fy1, 'grass'), (-48, fy1 + 4, 48, 40, 'asphalt')]; yy0, yy1 = fy1 + 4, 40
                Rr += [(-41 + i * 3, 34.6, -40.88 + i * 3, 39.8, 'paint_white') for i in range(28) if abs(-41 + i * 3 - 34) > 5] + [(30.5, 40, 37.5, 44, 'concrete'), (fx0, fy0, fx1, fy1, None)]; S(Rr); driveway(m, cx + 34, cy + 44, 1)
                if t in 'HS':   # Rettungszufahrt im Osten
                    pass
                W.mlos.append((nm, cx, cy + fy, Z1 + .02 + up)); W.block_rect(cx + fx0 - .6, cy + fy0 - .6, cx + fx1 + .6, cy + fy1 + .6); W.nav[t] = (cx, cy + fy)
                W.block_rect(cx - 5, cy - 40, cx + 5, cy + fy0); furniture(cx, cy, t)
                for i in range(27):
                    if i % 3 == 0 and abs(-39.5 + i * 3 - 34) > 6: W.cargens.append(((cx - 39.5 + i * 3, cy + 37.2, Z1 + .5), -math.pi / 2, {'P': 'police3', 'Q': 'police', 'H': 'ambulance', 'S': 'ambulance', 'C': 'oracle2'}[t]))
                gx = np.arange(-44, 45, 6)
                for x in gx:
                    if x < fx0 - 5 or x > fx1 + 12: tree(rnd.choice(['prop_tree_maple_02', 'prop_tree_birch_02']), cx + x, cy + rnd.uniform(-33, fy1 - 5), Z1)
                for x in (-9, -6, 6, 9): W.prop('eh_p_planter_box', cx + x * 1.4, cy - 38, Z1, 0, 1.0)
                [W.prop('eh_p_park_bench', cx + x, cy - 36.4, Z1, 180, .9) for x in (-17, 17)]; [W.prop('eh_p_flagpole', cx + x, cy - 33, Z1, 0, .5) for x in ((-8, 8) if t != 'C' else (-24, 24))]
                continue
            if t in 'RNAOW':
                inner = {'R': 'grass', 'N': 'concrete', 'A': 'paver_red', 'O': 'concrete', 'W': 'concrete'}[t]; kinds = {'R': ['row'], 'N': ['shop'], 'A': ['apt'] if rnd.random() < .6 else ['apt', 'shop'], 'O': ['office'], 'W': ['ware']}[t]
                rec = [(-48, -40, 48, 40, inner)] + ([(-48, -40, 48, -37, 'paver_red'), (-48, 37, 48, 40, 'paver_red'), (-.6, -22, .6, 22, 'paver_red')] if t == 'R' else [(-30, -8, 30, 8, 'grass')] if t == 'A' else [])
                B = lay_row(W, L, rnd, cx - 48, cy - 40, -1, kinds) + lay_row(W, L, rnd, cx - 48, cy + 40, 1, kinds)
                if t == 'R':
                    for k, x, y, w, d in B: s = 1 if y > cy else -1; ye = y - s * d / 2; W.ent('eh_garden_fence', (x + w / 2, (ye + cy) / 2, Z1), 0, 'prop')
                for i in range(5):
                    x, y = cx + rnd.uniform(-42, 42), cy + rnd.uniform(-20, 20) * (1 if t == 'R' else .45)
                    if t in 'RA': tree(rnd.choice(['prop_tree_birch_02', 'prop_tree_maple_02']), x, y, Z1)
                if t in 'NOW': [W.prop('eh_p_dumpster_eh', cx + x, cy + s * 9.5 * (1 if t == 'N' else .8), Z1, 0 if s > 0 else 180, 1.2) for x, s in ((-33, 1), (-10, -1), (15, 1), (36, -1))]
                if t == 'N': [tree('prop_tree_birch_04', cx + x, cy, Z1) for x in (-24, 4, 27)]
                if t == 'A': [W.prop('eh_p_park_bench', cx + x, cy + 10, Z1, 0, .9) for x in (-15, 0, 15)]
                S(rec); furniture(cx, cy, t)
            elif t == 'T':
                q = [k for k in L if L[k]['kind'] == 'tower']; W._t = getattr(W, '_t', 0); a, b = q[(W._t * 2) % 6], q[(W._t * 2 + 1 + W._t // 3) % 6]; b = b if a != b else q[(q.index(a) + 1) % 6]; W._t += 1
                S([(-48, -40, 48, 40, 'plaza'), (-4, -30, 4, 30, 'grass')]); [bld(k, cx + x, cy + y, Z1, yw) for k, x, y, yw in ((a, -26, -14, 0), (b, 26, 14, math.pi))]; [tree('prop_tree_lficus_02', cx, cy + y, Z1) for y in (-24, -8, 8, 24)]
                [W.prop('eh_p_planter_box', cx + x, cy + y, Z1, 0, 1.0) for x, y in ((14, -30), (22, -30), (30, -30), (38, -30), (-14, 30), (-22, 30), (-30, 30), (-38, 30))]; [W.prop('eh_p_park_bench', cx + x, cy + y, Z1, yw, .9) for x, y, yw in ((18, -27, 180), (34, -27, 180), (-18, 27, 0), (-34, 27, 0))]; furniture(cx, cy, t)
            elif t == 'L':
                rows = [(-41 + i * 2.8, y, -40.88 + i * 2.8, y + 5, 'paint_white') for i in range(30) for y in (-36, -4.9, .1, 31)] + [(-41, -.06, 40.3, .06, 'paint_white')]; S([(-48, -40, 48, 40, 'grass'), (-44, -37, 44, 37, 'asphalt')] + rows + [(-47.99, -21, -44, -14, 'asphalt'), (-52, -21, -48, -14, 'concrete')]); m.quad('concrete', (cx - 52.7, cy - 21, G0 + .005), (cx - 52, cy - 21, Z1 + .002), (cx - 52, cy - 14, Z1 + .002), (cx - 52.7, cy - 14, G0 + .005), col=True)
                for i in range(29):
                    for y, d in ((-33.5, 1), (33.5, -1), (-2.5, 1), (2.5, -1)):
                        if rnd.random() < .3: W.cargens.append(((cx - 39.5 + i * 2.8, cy + y, Z1 + .5), d * math.pi / 2, rnd.choice(['asea', 'premier', 'washington', 'emperor', 'intruder', 'ingot', 'minivan', 'granger', 'burrito'])))
                [W.prop('eh_p_streetlight', cx + x, cy + s * 38.6, Z1, 180 if s < 0 else 0, .3) for x in (-20, 20) for s in (-1, 1)]; W.block_rect(cx - 52, cy - 22, cx - 44, cy - 13); furniture(cx, cy, t)
            elif t == 'K':
                S([(-48, -40, 48, 40, 'grass'), (-42, -34, -12, 34, 'paver_red'), (6, -30, 40, 30, 'asphalt')] + [(x0_, -14, x0_ + .1, 14, 'paint_white') for x0_ in (15.4, 30.5)] + [(15.4, y, 30.6, y + .1, 'paint_white') for y in (-14, -.05, 13.9)] + [(21, y, 21.1, y + 5.8, 'paint_white') for y in (-14, 8.2)] + [(25, y, 25.1, y + 5.8, 'paint_white') for y in (-14, 8.2)] + [(21, y, 25.1, y + .1, 'paint_white') for y in (-8.3, 8.2)])
                W.ent('eh_hoop', (cx + 23, cy - 14.6, Z1), math.pi); W.ent('eh_hoop', (cx + 23, cy + 14.6, Z1), 0.); W.ent('eh_playground', (cx - 27, cy, Z1), 0.); W.block_rect(cx - 36, cy - 8, cx - 18, cy + 8)
                [W.prop('eh_p_park_bench', cx - 40, cy + y, Z1, 90, .9) for y in (-20, -12, 12, 20)]; [tree('prop_tree_maple_02', cx + x, cy + y, Z1) for x in (-3,) for y in (-30, -18, -6, 6, 18, 30)]; [tree('prop_tree_maple_02', cx + 44, cy + y, Z1) for y in (-24, 0, 24)]
                for a, b, c_, d in ((4.5, -32, 41.5, -32), (4.5, 32, 41.5, 32)): [W.ent('eh_p_fence_panel', (cx + a + 2 + 4 * i, cy + b, Z1)) for i in range(9)]
                furniture(cx, cy, 'N')
            elif t in 'JB':
                S([(-48, -40, 48, 40, 'plaza')] + [(x, y, x + 14, y + 14, 'grass') for x in (-44, 30) for y in (-34, 20)]); fx = 26 if t == 'J' else -26
                if t == 'J': W.prop('eh_p_scales_statue', cx + 28, cy, Z1, -90, 3, True); W.prop('eh_p_fountain', cx - 28, cy, Z1, 0, 5.6, True)
                else: W.prop('eh_p_fountain', cx, cy + 24, Z1, 0, 5.6, True)
                [tree('prop_tree_maple_02', cx + x + 7 + a, cy + y + 7 + b, Z1) for x in (-44, 30) for y in (-34, 20) for a, b in ((-4, -4), (4, 4))]
                [W.prop('eh_p_park_bench', cx + x, cy + y, Z1, yw, .9) for x in (-37, 37) for y, yw in ((-18.4, 0), (18.4, 180))]; W.prop('eh_p_newsstand', cx + 18, cy - 34, Z1, 180, 1.6); W.prop('eh_p_food_cart', cx - 18, cy - 34, Z1, 180, 1.4); furniture(cx, cy, t); [W.prop('eh_p_planter_box', cx + x, cy + y, Z1, 90, 1.) for x in (-47, 47) for y in (-6, 6)]
    # ---- Linden Park
    cs = [c for c in range(NC) if park(c, 9)]; px0, px1 = ax(cs[0]) + AW, ax(cs[-1] + 1) - AW; py0, py1 = sy(8) + STW, sy(12) - STW; A = box(px0 + 4, py0 + 4, px1 - 4, py1 - 4); m = Mesh(); G['park'] = m; cx, cy = (px0 + px1) / 2, (py0 + py1) / 2
    curb(m, px0, py0, px1, py1); paint(m, None, [(px0, py0, px1, py1, 'curb'), (px0 + .18, py0 + .18, px1 - .18, py1 - .18, 'sidewalk'), (px0 + 4, py0 + 4, px1 - 4, py1 - 4, None)], Z1)
    th = np.linspace(0, 2 * math.pi, 49); pond = Polygon([(cx - 52 + (30 + 6 * math.sin(3 * a) + 4 * math.cos(2 * a)) * math.cos(a), cy + 66 + (42 + 7 * math.cos(3 * a)) * math.sin(a)) for a in th[:-1]]); rim = pond.buffer(1.2)
    W1 = lambda pts, w: LineString(np.array(shapely.segmentize(LineString(pts), 6).coords)).buffer(w / 2) ; crv = lambda f, n=40: [f(i / n) for i in range(n + 1)]
    loop = LineString([(cx + 86 * math.cos(a) * (1 + .06 * math.sin(4 * a)), cy + 168 * math.sin(a) * (1 + .04 * math.cos(3 * a))) for a in th]).buffer(2.4); mid = LineString(crv(lambda t: (px0 + 224 * t, cy - 20 + 22 * math.sin(t * 6.3)))).buffer(2.); ns = LineString(crv(lambda t: (cx + 10 + 26 * math.sin(t * 5), py0 + 388 * t))).buffer(2.)
    sq = box(-140 - 10, 196, -140 + 10, 284); ho = shapely.unary_union([box(*h) for h in holes if px0 < h[0] < px1 and py0 < h[1] < py1]); con = [LineString([(-140, 200), (px1 - 2, 200)]).buffer(1.8), LineString([(-140, 280), (px1 - 2, 280)]).buffer(1.8), LineString([(-150, 240), (cx, 240)]).buffer(1.8)]
    paths = shapely.unary_union([loop, mid, ns, *con]).intersection(A).difference(rim).difference(sq); lawn = A.difference(paths).difference(rim).difference(sq)
    poly(m, 'paver_red', paths, Z1); poly(m, 'grass', lawn, Z1); poly(m, 'plaza', sq.difference(ho), Z1); poly(m, 'granite', rim.difference(pond), Z1); poly(m, 'pond', pond, Z1 - .12, col=False); poly(m, 'granite', Polygon(), 0); co = list(pond.exterior.coords)
    mm = Mesh(); poly(mm, 'dirt', pond, Z1 - .55); m.c += mm.c
    for a, b in zip(co, co[1:]): m.wall('granite', a, b, Z1 - .3, Z1); q = [(*a, Z1 - .6), (*b, Z1 - .6), (*b, Z1), (*a, Z1)]; m.cquad(q, 11); m.cquad(q[::-1], 11); 
    tz = paths.union(rim).union(sq).buffer(1.6)
    for x, y in [(rnd.uniform(px0 + 7, px1 - 7), rnd.uniform(py0 + 7, py1 - 7)) for _ in range(900)]:
        if len(trees) and not tz.contains(Point(x, y)) and W.free(x, y, 3.6): tree(rnd.choice(['prop_tree_maple_02', 'prop_tree_maple_03', 'prop_tree_birch_02', 'prop_tree_eng_oak_01', 'prop_tree_birch_04']), x, y, Z1, rnd.uniform(.85, 1.25)); W.block(x, y, 2.6)
    for ln in (loop.exterior, mid.exterior, ns.exterior):
        for d in np.arange(6, ln.length, 21):
            p, q = ln.interpolate(d), ln.interpolate(d + .5); a = math.degrees(math.atan2(q.y - p.y, q.x - p.x)); nx, ny = math.cos(math.radians(a - 90)), math.sin(math.radians(a - 90))
            for s in (1, -1):
                X_, Y_ = p.x + s * nx * .7, p.y + s * ny * .7
                if lawn.buffer(-.35).contains(Point(X_, Y_)): W.prop('eh_p_park_bench', X_, Y_, Z1, a + (180 if s < 0 else 0) + 180, .9); X2, Y2 = X_ + math.cos(math.radians(a)) * 5, Y_ + math.sin(math.radians(a)) * 5; lawn.contains(Point(X2, Y2)) and W.prop('eh_lantern', X2, Y2, Z1, 0, .4); break
    for h in ((20, 23), (0, 6)): W.tcm.append(('StreetLighting', (ax(0) - 12, sy(0) - 10, 12.), (ax(8) + 8, sy(15) + 10, 60.), 100, 12, *h))     # Naechtliche Strassenbeleuchtung wie in Los Santos
    W.park = dict(x=(px0, px1), y=(py0, py1)); 
    for y in np.arange(py0 + 20, py1, 40): [W.prop('eh_p_streetlight', x, y, Z1, yw, .3, True) for x, yw in ((px0 + 1, -90), (px1 - 1, 90))]
    for x in np.arange(px0 + 20, px1, 40): [W.prop('eh_p_streetlight', x, y, Z1, yw, .3, True) for y, yw in ((py0 + 1, 0), (py1 - 1, 180))]
    return G

def shore(W, G, inner, east=(740.,)):
    """Kueste: Grasboeschung, Fels/Sand, Meeresgrund. inner = (x0,y0,x1,y1) Kante des ebenen Landes; Dockbereich ausgespart"""
    x0, y0, x1, y1 = inner; rnd = np.random.default_rng(7); step = 12.; pts = []
    def side(a, b, n):
        L = math.dist(a, b); k = max(1, round(L / step)); return [((a[0] + (b[0] - a[0]) * i / k, a[1] + (b[1] - a[1]) * i / k), n) for i in range(k)]
    def corner(p, a0): return [(p, (math.cos(a0 + math.pi / 2 * i / 8), math.sin(a0 + math.pi / 2 * i / 8))) for i in range(9)]
    pts = corner((x0, y0), math.pi)[1:] ; pts = [(p, (math.cos(math.pi + math.pi / 2 * i / 8), math.sin(math.pi + math.pi / 2 * i / 8))) for i, (p, _) in enumerate([((x0, y0), 0)] * 9)]
    pts += side((x0, y0), (x1, y0), (0, -1))[1:] + corner((x1, y0), -math.pi / 2) + side((x1, y0), (x1, y1), (1, 0))[1:] + corner((x1, y1), 0) + side((x1, y1), (x0, y1), (0, 1))[1:] + corner((x0, y1), math.pi / 2) + side((x0, y1), (x0, y0), (-1, 0))[1:]
    n = len(pts); t = np.arange(n) / n * 2 * math.pi; w = 34 + sum(a * np.sin(k * t + p) for k, a, p in ((3, 9, .4), (5, 7, 1.9), (11, 6, .7), (23, 3.5, 2.2), (41, 2, 5))); jag = rnd.normal(0, 1, (n, 8))
    prof = [(0, G0, 'grass'), (.22, 12.2, 'grass'), (.45, 9., 'rock'), (.62, 5.6, 'rock'), (.8, 2.2, 'rock'), (1.0, -.8, 'rock'), (1.5, -6, 'dirt'), (2.6, -18, 'dirt')]; bea = [(0, G0, 'grass'), (.25, 11.6, 'grass'), (.5, 7.4, 'grass'), (.8, 3.2, 'sand'), (1.5, 1.3, 'sand'), (2.0, -.6, 'sand'), (2.6, -4, 'sand'), (3.2, -18, 'dirt')]
    V = []
    for i, (p, d) in enumerate(pts):
        s = max(0, min(1, (-d[1] - .3) / .5)) * max(0, min(1, (min(p[0] - x0, x1 - p[0]) + 40) / 80)); row = []     # Suedseite = Strand
        for k in range(8):
            f = prof[k][0] * (1 - s) + bea[k][0] * s; z = prof[k][1] * (1 - s) + bea[k][1] * s; j = 0 if k in (0, 7) else jag[i, k] * (1 - .8 * s); r = f * w[i] + j * 1.1; row.append((p[0] + d[0] * r, p[1] + d[1] * r, z + (0 if k == 0 else j * .45)))
        V.append((row, s))
    dock = lambda p: p[0] < x0 + 1 and W.dock[1] <= p[1] <= W.dock[3]
    for i in range(n):
        a, b = V[i], V[(i + 1) % n]; pa, pb = pts[i][0], pts[(i + 1) % n][0]
        if dock(pa) and dock(pb) and pts[i][1][0] < -.99: continue
        key = ('shore', int(((pa[0] + 1000) // 300)), int((pa[1] + 1000) // 300)); m = G.setdefault(key, Mesh())
        for k in range(7):
            mt = bea[k + 1][2] if a[1] > .5 else prof[k + 1][2]; q = [a[0][k + 1], b[0][k + 1], b[0][k], a[0][k]]; nn = None
            for T in ((q[0], q[1], q[2]), (q[0], q[2], q[3])): tri(m, mt, *T)
        s = a[1]; p0, p1, p2 = np.array(a[0][0]), np.array(a[0][1]), np.array(a[0][2]); q = p0 + (p1 - p0) * W.rnd.uniform(.3, .9)
        if W.rnd.random() < .55 and not (520 < q[0] < 740 and abs(q[1]) > 765): W.prop(W.rnd.choice(['prop_tree_birch_02', 'prop_tree_maple_02', 'prop_bush_med_03', 'prop_bush_lrg_01b']), *q[:2], q[2] - .1, 0, 1.4)
    return V

def docks(W, G, x0, land):
    """Containerhafen im Westen (z=3) mit Rampe, Stuetzmauer, Kranbahn"""
    X0, Y0, X1, Y1 = W.dock; Z = 3.; ry = sy(3); m = G.setdefault('dock_s', Mesh()); m2 = G.setdefault('dock_n', Mesh()); rx0 = X1 - 120
    for q, a, b in ((m, Y0, ry - 7), (m2, ry + 7, Y1)):
        lanes = [(X0 + 22, a, X0 + 22.15, b, 'paint_yellow'), (X0 + 31, a, X0 + 31.15, b, 'paint_yellow'), (X0 + 3, a, X0 + 3.3, b, 'metal_grey'), (X0 + 18.4, a, X0 + 18.7, b, 'metal_grey')]
        paint(q, None, [(X0, a, X1, b, 'concrete'), (X0 + 22.15, a, X0 + 31, b, 'asphalt')] + lanes, Z); q.wall('conc_dark', (X0, b), (X0, a), -12, Z, col=True)
        yy = np.linspace(a, b, max(2, round((b - a) / 20))); [q.wall('conc_panel', (X1, p2), (X1, p1), Z, G0 + (SW if 1 else 0), col=True) for p1, p2 in zip(yy, yy[1:])]
    # Rampe
    paint(m2, None, [(X0, ry - 7, rx0, ry + 7, 'asphalt')], Z); m2.wall('conc_dark', (X0, ry + 7), (X0, ry - 7), -12, Z, col=True); N = 6
    for i in range(N):
        a, b = rx0 + (X1 - rx0) * i / N, rx0 + (X1 - rx0) * (i + 1) / N; za, zb = Z + (G0 - Z) * i / N, Z + (G0 - Z) * (i + 1) / N
        for y0, y1, mt in ((ry - 7, ry - 6, 'concrete'), (ry - 6, ry - .1, 'asphalt'), (ry - .1, ry + .1, 'paint_yellow'), (ry + .1, ry + 6, 'asphalt'), (ry + 6, ry + 7, 'concrete')): m2.quad(mt, (a, y0, za), (b, y0, zb), (b, y1, zb), (a, y1, za), col=True)
        m2.quad('conc_panel', (a, ry - 7, Z), (b, ry - 7, Z), (b, ry - 7, zb), (a, ry - 7, za), col=True); m2.quad('conc_panel', (b, ry + 7, Z), (a, ry + 7, Z), (a, ry + 7, za), (b, ry + 7, zb), col=True)
        for s in (-1, 1): y = ry + s * 6.7; m2.beam('metal_grey', (a, y, za + .75), (b, y, zb + .75), .08, .3); m2.beam('metal_grey', (a, y, za), (a, y, za + .8), .1); q = [(a, y, za), (b, y, zb), (b, y, zb + .95), (a, y, za + .95)]; m2.cquad(q, 65); m2.cquad(q[::-1], 65)
    paint(m2, None, [(X1, ry - 6, ax(0) - AW, ry + 6, 'asphalt'), (X1, ry - 7, ax(0) - AW - 4, ry - 6, 'concrete'), (X1, ry + 6, ax(0) - AW - 4, ry + 7, 'concrete')], G0)
    # Seitenmauern zur Kueste
    for y, s, q in ((Y0, -1, m), (Y1, 1, m2)):
        a, b = ((X0, y), (X1, y)) if s < 0 else ((X1, y), (X0, y)); q.wall('conc_dark', a, b, -12, Z, col=True); q.wall('conc_panel', b, a, Z, G0, col=True)
    rnd = W.rnd; cl = ['eh_p_container', 'eh_p_container_blue', 'eh_p_container_green', 'eh_p_container_orange', 'eh_p_container_grey']
    for Y in np.arange(Y0 + 24, Y1 - 12, 34):
        if abs(Y - ry) < 26: continue
        for bx_ in (X0 + 44, X0 + 66, X0 + 88):
            for i in range(5):
                h = rnd.choice((1, 2, 2, 3)); [W.ent(rnd.choice(cl), (bx_ + i * 2.62, Y, Z + k * 2.6), 0 if rnd.random() < .5 else math.pi) for k in range(h)]
        W.prop('eh_p_streetlight', X1 - 1.2, Y + 12, Z, -90, .3, True)
    for y in (Y0 + 90, Y0 + 230, Y1 - 90, Y1 - 210): W.ent('eh_p_quay_crane', (X0 + 10.9, y, Z), -math.pi / 2)
    [W.ent('eh_p_bollard_quay', (X0 + .8, y, Z)) for y in np.arange(Y0 + 8, Y1 - 5, 18)]
    n = int((Y1 - Y0 - 10) / 4); [W.ent('eh_p_rail_iron', (X1 + .4, Y0 + 7 + i * 4, G0 + SW if X1 + .4 > ax(0) - AW - 4 else G0), math.pi / 2) for i in range(n) if abs(Y0 + 7 + i * 4 - ry) > 9]
