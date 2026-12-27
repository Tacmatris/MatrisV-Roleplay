"""Welt-Container: Archetypen, Entities, statische Kollision, Lampen; Koordinaten lokal (Insel-Nullpunkt), Export verschiebt um ORIGIN."""
import math, random
import numpy as np
from core import *
# x: Insel reicht rund 1 km weiter nach Osten; FiveM/OneSync und das Wasser des Spiels enden bei +-16000
ORIGIN = np.array([14800., -800., 0.]); G0 = 14.; SW = .15      # Gelaendehoehe Strasse, Bordsteinhoehe
class World:
    def __init__(s):
        s.arch = {}; s.ents = []; s.col = []; s.occ = {}; s.cargens = []; s.tcm = []; s.mlos = []; s.data = {}; s.err = []
    def add_arch(s, name, mesh, group, lod=100., embed=True, flags=32, dry=False):
        if name in s.arch: raise ValueError(name)
        s.arch[name] = a = Arch(name, mesh, 'eh_' + group, lod, embed, flags, dry); return a
    def ent(s, name, pos, yaw=0., layer='prop', lod=None, pair=None, scale=1.): s.ents.append(dict(n=name, p=np.array(pos, float), y=yaw, layer=layer, lod=lod, pair=pair, scale=scale))
    def solid(s, mesh_or_polys, pos=(0, 0, 0), yaw=0.):
        P = mesh_or_polys.c if isinstance(mesh_or_polys, Mesh) else mesh_or_polys; at = np.array(pos, float); s.col += [(rotz(p, yaw) + at, cm, 0, fl) for p, cm, r, fl in P]
    # --- Belegung (Kreise) fuer Aussenmoebel
    def free(s, x, y, r):
        k = (int(x // 8), int(y // 8)); return all((x - a) ** 2 + (y - b) ** 2 >= (r + q) ** 2 for i in (-1, 0, 1) for j in (-1, 0, 1) for a, b, q in s.occ.get((k[0] + i, k[1] + j), ()))
    def block(s, x, y, r): s.occ.setdefault((int(x // 8), int(y // 8)), []).append((x, y, r))
    def block_rect(s, x0, y0, x1, y1):
        for x in np.arange(x0 + 1, x1, 2.): [s.block(x, y, 1.42) for y in np.arange(y0 + 1, y1, 2.)]
    def prop(s, name, x, y, z, yaw=0., r=.6, force=False, scale=1.):
        if not force and not s.free(x, y, r): return False
        s.block(x, y, r); s.ent(name, (x, y, z), math.radians(yaw), scale=scale); return True

def paint(m, base, rects, z, col=True, maxs=40., C=None, flip=False):
    """Flaeche aus sich ueberdeckenden Rechtecken (x0,y0,x1,y1,mat|None); spaetere gewinnen. Wird zerschnitten statt gestapelt - kein Z-Fighting."""
    R = [tuple(r) for r in rects]; X0, Y0, X1, Y1 = min(r[0] for r in R), min(r[1] for r in R), max(r[2] for r in R), max(r[3] for r in R)
    if base: R = [(X0, Y0, X1, Y1, base)] + R
    xs = sorted({round(v, 4) for r in R for v in (r[0], r[2])}); act = []; done = []
    def flush(run): done.append(run)
    prev = {}
    for a, b in zip(xs, xs[1:]):
        if b - a < 1e-4: continue
        S = [r for r in R if r[0] <= a + 1e-4 and r[2] >= b - 1e-4]; ys = sorted({round(v, 4) for r in S for v in (r[1], r[3])}); runs = []
        for p, q in zip(ys, ys[1:]):
            if q - p < 1e-4: continue
            mt = None
            for r in S:
                if r[1] <= p + 1e-4 and r[3] >= q - 1e-4: mt = r[4]
            if runs and runs[-1][2] == mt and abs(runs[-1][1] - p) < 1e-6: runs[-1][1] = q
            else: runs.append([p, q, mt])
        cur = {}
        for p, q, mt in runs:
            if mt is None: continue
            k = (p, q, mt)
            if k in prev and abs(prev[k][1] - a) < 1e-6 and b - prev[k][0] < maxs: cur[k] = (prev[k][0], b)
            else: cur[k] = (a, b)
        for k, v in prev.items():
            if cur.get(k, (None,))[0] != v[0]: flush((v[0], k[0], v[1], k[1], k[2]))
        prev = cur
    for k, v in prev.items(): flush((v[0], k[0], v[1], k[1], k[2]))
    for x0, y0, x1, y1, mt in done:
        n = max(1, math.ceil((y1 - y0) / maxs))
        for i in range(n): m.rect(mt, (x0, y0 + (y1 - y0) * i / n), (x1, y0 + (y1 - y0) * (i + 1) / n), z)
    if col:   # Kollision grob: nur Materialklasse, Markierungen ignorieren
        cr = [(r[0], r[1], r[2], r[3], r[4]) for r in R if not (r[4] or '').startswith('paint_')]; t = Mesh(); paint(t, None, cr, z, col=False, maxs=26.)
        for mt, L in t.p.items(): m.c += [(q[0], info(mt)['cm'], 0, 0) for q in L]
    return m
def tri(m, mat_, a, b, c, col=True):
    m.quad(mat_, a, b, c, c, n=None if abs(np.linalg.norm(np.cross(np.subtract(c, a), np.subtract(c, b)))) > 1e-9 else (0, 0, 1))
    if col: m.c.append((np.array([a, b, c], float), info(mat_)['cm'], 0, 0))
def poly(m, mat_, P, z, col=True):
    """Shapely-Polygon (auch mit Loechern) als ebene Flaeche"""
    import shapely
    if P.is_empty: return
    for g in getattr(P, 'geoms', [P]):
        if g.geom_type != 'Polygon' or g.area < 1e-3: continue
        for t in shapely.constrained_delaunay_triangles(g).geoms:
            c = np.array(t.exterior.coords)[:3]
            if (c[1][0] - c[0][0]) * (c[2][1] - c[0][1]) - (c[1][1] - c[0][1]) * (c[2][0] - c[0][0]) < 0: c = c[::-1]
            tri(m, mat_, *[(x, y, z) for x, y in c], col=col)
