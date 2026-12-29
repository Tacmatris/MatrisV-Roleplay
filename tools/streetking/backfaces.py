"""Sucht Flaechen, die von aussen zuerst mit der Rueckseite sichtbar waeren (im Spiel: Loecher).

python backfaces.py [L] [Strahlen je Ansicht] [Tuningteil ...]
"""
import sys
from collections import defaultdict
import numpy as np
import bpy  # noqa: F401  (stellt mathutils bereit)
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bike
import mods
from export import corner_normals


def scan(parts, n=90000, dirs=40):
    v, f, own = [], [], []
    for i, p in enumerate(parts):
        o = len(v)
        v += [tuple(q) for q in p.mesh.v]
        li, _, tri = corner_normals(p.mesh)       # gleiche Dreiecke wie im Export
        q = (li[tri] + o).tolist()
        f += q
        own += [i]*len(q)
    t = BVHTree.FromPolygons(v, f)
    lo, hi = np.min(v, 0), np.max(v, 0)
    c, r = (lo + hi)/2, np.linalg.norm(hi - lo)/2
    rng = np.random.default_rng(1)
    hits = defaultdict(list)
    for k in range(dirs):
        z = 1 - (k + .5)/dirs*1.6                # von oben bis schraeg unten
        a = k*2.39996
        d = -np.array([np.sqrt(1 - z*z)*np.cos(a), np.sqrt(1 - z*z)*np.sin(a), z])
        s = np.cross(d, [.3, .1, 1])
        s /= np.linalg.norm(s)
        u = np.cross(s, d)
        for x, y in rng.uniform(-r, r, (n//dirs, 2)):
            o, w = Vector(c - d*(r + 1) + s*x + u*y), Vector(d)
            for _ in range(6):
                p, nrm, i, _d = t.ray_cast(o, w)
                if p is None:
                    break
                q = parts[own[i]]
                if nrm.dot(w) > .05:
                    hits[own[i]].append(tuple(p))
                    break
                if q.mat != "glass" and q.light != "headlight_l":
                    break                        # undurchsichtig
                o = p + w*1e-5
    return hits


if __name__ == "__main__":
    L = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 90000
    ps = mods.build(sys.argv[3], L)[1] if len(sys.argv) > 3 else bike.stock_body(L)
    for i, h in sorted(() if not ps else scan(ps, n).items(), key=lambda x: -len(x[1])):
        m = np.mean(h, 0)
        print(f"{len(h):5d}  {ps[i].bone:12s} {ps[i].mat:14s} {ps[i].tag or ps[i].light or '':12s} Teil {i:3d} x {m[0]:+.3f} y {m[1]:+.3f} z {m[2]:+.3f}  Flaechen {len(ps[i].mesh.f)}")
