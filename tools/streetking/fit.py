"""Passpruefung: Haengt jedes Bauteil irgendwo fest, und stoesst beim Lenken oder Einfedern etwas an?

python fit.py [Tuningteil|Serie ...]     ohne Angabe: Serienfahrzeug und alle Tuningteile
"""
import math
import sys
import numpy as np
import bpy  # noqa: F401
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bike
import mods
from bike import W, FRONT_AXLE, REAR_AXLE, RAKE
from geom import rotmat

GAP = .0025          # groesserer Abstand gilt als "schwebt"
L = 1
VERB = "-v" in sys.argv        # -v: Mitglieder der losen Gruppen zeigen


def islands(m):
    p = list(range(len(m.v)))

    def root(a):
        while p[a] != a:
            p[a] = p[p[a]]
            a = p[a]
        return a
    # deckungsgleiche Punkte zusammenfassen
    seen = {}
    for i, q in enumerate(np.round(m.v, 5)):
        p[root(i)] = root(seen.setdefault(tuple(q), i))
    for f in m.f:
        for a in f[1:]:
            p[root(a)] = root(f[0])
    g = {}
    for f in m.f:
        g.setdefault(root(f[0]), []).append(f)
    return list(g.values())


def tree(v, f):
    return BVHTree.FromPolygons([tuple(q) for q in v], f)


def scene(name=None):
    drop, extra = mods.build(name, L) if name else ((), [])
    ps = [(p, 0, False) for p in bike.stock_body(L) if p.bone not in drop] + [(p, 0, True) for p in extra]
    ps += [(p, ax, False) for fr, ax in ((True, FRONT_AXLE), (False, REAR_AXLE)) for p in bike.stock_wheel(L, fr)]
    return ps


def floating(name=None):
    it = []
    for p, off, new in scene(name):
        for f in islands(p.mesh):
            u = sorted({i for q in f for i in q})
            k = {a: b for b, a in enumerate(u)}
            v = p.mesh.v[u] + off
            it.append((p, new, v, tree(v, [tuple(k[i] for i in q) for q in f]), v.min(0) - GAP, v.max(0) + GAP))
    lo, hi = np.array([q[4] for q in it]), np.array([q[5] for q in it])
    link = [[] for _ in it]
    for a in range(len(it)):
        for b in np.flatnonzero(((lo[a] <= hi) & (hi[a] >= lo)).all(1)):
            if b <= a:
                continue
            A, B = it[a], it[b]
            ok = bool(A[3].overlap(B[3]))
            for X, Y in ((A, B), (B, A)) if not ok else ():
                c = X[2][((X[2] >= Y[4]) & (X[2] <= Y[5])).all(1)]
                ok = ok or any(Y[3].find_nearest(Vector(q), GAP)[0] is not None for q in c)
                if not ok and len(c):          # ganz im Inneren des anderen Teils
                    o, n = Vector(c[0]), 0
                    for _ in range(20):
                        h = Y[3].ray_cast(o, Vector((.137, .271, .953)))[0]
                        if h is None:
                            break
                        n, o = n + 1, h + Vector((.137, .271, .953))*1e-5
                    ok = n % 2 == 1
            if ok:
                link[a].append(b)
                link[b].append(a)
    start = max(range(len(it)), key=lambda i: len(it[i][2]) if it[i][0].bone == "chassis" else 0)
    done, todo = {start}, [start]
    while todo:
        for b in link[todo.pop()]:
            if b not in done:
                done.add(b)
                todo.append(b)
    n = 0
    for i in range(len(it)):
        if i in done:
            continue
        grp, todo = {i}, [i]                # zusammenhaengende Gruppe nur einmal melden
        while todo:
            for b in link[todo.pop()]:
                if b not in grp:
                    grp.add(b)
                    todo.append(b)
        done |= grp
        g = max(grp, key=lambda q: len(it[q][2]))
        c = (it[g][4] + it[g][5])/2
        n += 1
        if VERB:
            from collections import Counter
            print("     ", dict(Counter(f"{it[q][0].bone}/{it[q][0].mat}" for q in grp)))
        print(f"   schwebt: {'NEU ' if it[g][1] else ''}{len(grp)} Teile um {it[g][0].bone}/{it[g][0].mat} {it[g][0].tag or ''} bei x {c[0]:+.3f} y {c[1]:+.3f} z {c[2]:+.3f}  Groesse {np.round(it[g][5]-it[g][4]-2*GAP, 3)}")
    return n


STEER = {"forks_u", "forks_l", "handlebars", "misc_d", "misc_e", "misc_f", "misc_g"}
LOWER = {"forks_l", "misc_g"}


def rubs(v1, v0, m, q):
    """Beruehrung beim Einschlag, die es geradeaus noch nicht gibt (Lagerstellen beruehren sich immer)."""
    def lager(g):                         # Lenkkopf und Lagerschalen drehen um dieselbe Achse
        d = q.v[sorted({i for a in g for i in a})] - bike.STEER
        return np.linalg.norm(d - np.outer(d @ bike.FU, bike.FU), axis=1).max() < .030
    fq = [tree(q.v, g) for g in islands(q) if not lager(g)]
    for f in islands(m):
        a, b = tree(v1, f), tree(v0, f)
        if any(a.overlap(t) and not b.overlap(t) for t in fq):
            return True
    return False


def collisions(name=None, base=None):
    """Teile an Gabel/Lenker gegen den Rest bei 30 Grad Einschlag; Vorderrad gegen Neuteile bei 60 mm Einfederung."""
    up = rotmat((1, 0, 0), RAKE)[:, 2]
    if up[1] > 0:
        up = up*[1, -1, 1]
    piv = bike.STEER
    ps = scene(name)
    n = 0
    hits = set()
    for ang in (-30, 30):
        R = rotmat(up, math.radians(ang))
        turn = lambda v: (v - piv) @ R.T + piv
        fix = [(p, new, tree(p.mesh.v + off, p.mesh.f)) for p, off, new in ps if p.bone not in STEER and p.bone != "wheel"]
        for p, off, new in ps:
            if p.bone not in STEER or p.mat == "rubber" and p.bone in ("forks_u", "handlebars", "forks_l"):     # Zuege sind biegsam
                continue
            t = tree(turn(p.mesh.v + off), p.mesh.f)
            for q, nq, tq in fix:
                h = t.overlap(tq)
                if len(h) > 2 and rubs(turn(p.mesh.v + off), p.mesh.v + off, p.mesh, q.mesh):
                    hits.add((p.bone, p.mat, q.bone, q.mat, q.tag, new or nq))
    return hits


def travel(name):
    """Neuteile an festen/oberen Bones gegen das eingefederte Vorderrad und Hinterrad."""
    up = rotmat((1, 0, 0), RAKE)[:, 2]
    if up[1] > 0:
        up = up*[1, -1, 1]
    out = set()
    for fr, ax, d in ((True, FRONT_AXLE, up*.060), (False, REAR_AXLE, np.array([0, 0, .055]))):
        for w in bike.stock_wheel(L, fr):
            if w.mat != "tyre":
                continue
            for s in (0, 1):
                t = tree(w.mesh.v + ax + d*s, w.mesh.f)
                for p in mods.build(name, L)[1]:
                    if s and p.bone in ("forks_l", "swingarm"):
                        continue
                    if t.overlap(tree(p.mesh.v, p.mesh.f)):
                        out.add(f"{p.mat} trifft {'Vorder' if fr else 'Hinter'}rad {'eingefedert' if s else 'im Stand'}")
    return out


if __name__ == "__main__":
    base = collisions()
    for n in [None if a == "Serie" else a for a in sys.argv[1:] if a != "-v"] or [None, *mods.MODS]:
        print("==", n or "Serie")
        k = floating(n)
        c = collisions(n) - base if n else base
        for h in sorted(map(str, c)):
            print("   Einschlag 30 Grad:", h)
        for h in sorted(travel(n)) if n else ():
            print("  ", h)
