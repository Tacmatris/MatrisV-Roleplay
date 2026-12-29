"""Durchdringungen: Wie tief stecken Tuningteile in Serienteilen, in anderen Tuningteilen oder Serienteile ineinander?

python clip.py [mm]     meldet alles ab der angegebenen Tiefe (Standard 6)
Klemmen, Kruemmer im Zylinder und aehnliche Verbindungen sind gewollt und tauchen hier ebenfalls auf.
"""
import sys
import numpy as np
import bpy  # noqa: F401
from mathutils import Vector
import bike
import fit
import mods

RAY = Vector((.137, .271, .953))
MIN = float(sys.argv[1])/1000 if len(sys.argv) > 1 else .006


def split(ps):
    out = []
    for p, off in ps:
        for f in fit.islands(p.mesh):
            v = p.mesh.v[sorted({i for q in f for i in q})] + off
            out.append((p, v, fit.tree(p.mesh.v + off, f), v.min(0), v.max(0)))
    return out


def depth(a, b):
    """Groesste Tiefe, mit der Punkte von a im Koerper b liegen."""
    if (a[3] > b[4]).any() or (b[3] > a[4]).any() or not a[2].overlap(b[2]):
        return 0, None
    best, at = 0, None
    for q in a[1][((a[1] > b[3]) & (a[1] < b[4])).all(1)]:
        d = b[2].find_nearest(Vector(q))[3]
        if d > best:
            o, k = Vector(q), 0
            for _ in range(20):
                h = b[2].ray_cast(o, RAY)[0]
                if h is None:
                    break
                k, o = k + 1, h + RAY*1e-5
            if k % 2:
                best, at = d, q
    return best, at


def report(title, A, B):
    d = {}
    for a in A:
        for b in B:
            for x, y in ((a, b), (b, a)):
                e, at = depth(x, y)
                k = (f"{a[0].bone}/{a[0].mat}", f"{b[0].bone}/{b[0].mat}")
                if e > MIN and e > d.get(k, (0,))[0]:
                    d[k] = (e, at)
    for k, (e, at) in sorted(d.items(), key=lambda q: -q[1][0]):
        print(f"{title}: {k[0]} in {k[1]}  {e*1000:.0f} mm bei {np.round(at, 3)}")


if __name__ == "__main__":
    stock = split([(p, np.zeros(3)) for p in bike.stock_body(1)]
                  + [(p, ax) for fr, ax in ((True, bike.FRONT_AXLE), (False, bike.REAR_AXLE)) for p in bike.stock_wheel(1, fr)])
    built = {n: mods.build(n, 1) for n in mods.MODS}
    parts = {n: split([(p, np.zeros(3)) for p in ps]) for n, (_, ps) in built.items()}
    swap = {b for drop, _ in built.values() for b in drop}
    report("Serie", [s for s in stock if s[0].bone in swap], [s for s in stock if s[0].bone not in swap])
    names = list(built)
    for i, n in enumerate(names):
        report(n, parts[n], [s for s in stock if s[0].bone not in built[n][0]])
        for m in names[i+1:]:
            if mods.MODS[n][0] != mods.MODS[m][0]:
                report(f"{n} + {m}", parts[n], parts[m])
