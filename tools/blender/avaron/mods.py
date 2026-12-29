"""Acht Tuning-Teile fuer das Modkit. Jedes ersetzt genau die misc_*-Teile, die carcols.meta abschaltet."""
import numpy as np

from . import body, exterior as ex, solids
from .materials import get as mat
from .surface import rounded, sdf, smoothstep, to_object

BONE = {"spoiler": "boot", "bumf": "bumper_f", "bumr": "bumper_r", "skirt": "chassis"}


def both_sides(o):
    base = o.name
    o.name = base + "_r"
    return [o, solids.mirror(o, base + "_l")]


def full(rings):
    return [[(-x, y, z) for x, y, z in r] for r in rings[::-1][:-1]] + rings


def spoilers(half):
    top = ex.top_z(half, rear=True)
    z = lambda x, y: float(top([[abs(x), y]])[0])
    rings = []
    for x in np.linspace(-.70, .70, 29):
        e = smoothstep(.70, .52, abs(x))
        a, b = z(x, -2.02), z(x, -2.15)
        h = .010 + .052 * e
        rings.append([(x, -2.00, a + .001), (x, -2.12, b + .012 + h * .42), (x, -2.225, b + h), (x, -2.232, b + h - .009), (x, -2.185, b - .004), (x, -2.02, a - .004)])
    duck = [solids.loft("ducktail", rings, "carbon", angle=40)]
    path = [(-1.880, -1.990, z(.519, -1.93) - .006), (-1.888, -1.985, .935), (-1.910, -1.995, .990), (-1.950, -2.020, 1.040), (-2.005, -2.055, 1.066), (-2.070, -2.090, 1.064), (-2.130, -2.115, 1.040), (-2.150, -2.125, 1.028)]
    rings = [[(.519 - .009, a, c), (.519, a + .008, c + .004), (.519 + .009, a, c), (.519 + .009, b, c - .012), (.519, b - .008, c - .016), (.519 - .009, b, c - .012)] for a, b, c in path]
    neck = both_sides(solids.loft("swan_neck", rings, "carbon", angle=40))
    foot = rounded([(.494, -2.00), (.544, -2.00), (.544, -1.86), (.494, -1.86)], .012)
    neck += both_sides(solids.prism("neck_foot", foot, "z", z(.519, -1.98) - .012, z(.519, -1.88) + .010, "gloss", bevel=.002))
    return {"spoiler_street": duck, "spoiler_track": neck}


def fronts(half):
    line = ex.contour(half, .165)
    n = ex.outward(line)
    s = line[:, 1] > 1.86
    L, N = line[s], n[s]

    def plate(name, ext, t=.018, lift=.012):
        rings = []
        for p, q in zip(L, N):
            e = ext(p)
            z = lift * smoothstep(2.0, 1.88, p[1])
            a, b = p + q * e, p - q * .10
            rings.append([(*b, .100 + t + z), (*(a - q * .006), .100 + t + z), (*a, .096 + t + z), (*a, .104 + z), (*(a - q * .006), .100 + z), (*b, .100 + z)])
        return solids.loft(name, full(rings), "carbon", angle=40)

    def lip(e):
        rings = [[(*(p + q * .004), .168), (*(p + q * e), .117), (*(p - q * .02), .117), (*(p - q * .02), .168)] for p, q in zip(L, N)]
        return solids.loft("lip", full(rings), "carbon", angle=40)
    street = [plate("plate", lambda p: .014, .016, 0), lip(.012)]
    track = [plate("plate", lambda p: .062 + .030 * smoothstep(.50, .85, p[0]) - .045 * smoothstep(1.95, 1.86, p[1])), lip(.030)]
    side = half.keep(.70 - half.v[:, 0])
    for i, z0 in enumerate((.225, .330)):                     # zwei Canards je Seite, waagerecht angestellt
        pts = []
        for y in np.linspace(2.13 - .03 * i, 1.905, 9):
            zz = z0 + .040 * smoothstep(2.10, 1.90, y)
            x = float(ex.sampler(side, 0)([[y, zz]])[0])
            w = .052 * smoothstep(2.135 - .03 * i, 2.04, y)
            pts.append([(x - .012, y, zz + .003), (x + w, y - .004, zz + .010), (x + w, y - .004, zz + .006), (x - .012, y, zz - .003)])
        track += both_sides(solids.loft(f"canard{i}", pts, "carbon", angle=40))
    q = rounded([(2.115, .172), (1.965, .262), (1.900, .345), (1.888, .330), (1.888, .170)], [.01, .05, .01, .01, .01])
    s = side.cut(lambda a: sdf(q, body.side(a)))[0].offset(.013)
    track += both_sides(to_object("winglet", s.flange(.016, .002), mat("carbon")))
    return {"bumf_street": street, "bumf_track": track}


def rears():
    def floor(y1, z1, w=.745):
        rings = [[(-a, y, z), (a, y, z), (a, y, z + .008), (-a, y, z + .008)] for y, a, z in ((-1.92, .66, .155), (-2.10, .72, .180), (-2.25, w, (.180 + z1) / 2 + .01), (y1, w, z1))]
        return solids.loft("floor", rings, "carbon", angle=50)

    def fins(xs, tip, low, name):
        out = []
        for i, x in enumerate(xs):
            p = [(-1.96, .138), (-2.20, low), (tip + .02, low + .008), (tip, low + .040), (tip + .03, .250), (-2.18, .235), (-1.96, .175)]
            o = solids.prism(f"{name}{i}", rounded(p, .012, 3), "x", x - .004, x + .004, "carbon", angle=40)
            for v in o.data.vertices:
                v.co.x += .18 * x * (.25 - v.co.z)
            out += both_sides(o)
        return out
    track = [floor(-2.40, .262)] + fins((.090, .180, .270, .360, .450), -2.465, .100, "fin")
    track += [solids.loft("tie", [[(x, -2.440, .150), (x, -2.452, .150), (x, -2.452, .156), (x, -2.440, .156)] for x in (-.462, .462)], "carbon")]
    return {"bumr_street": [floor(-2.36, .236)], "bumr_track": track}


def skirts(P, half):
    line = ex.contour(half, .165)
    n = ex.outward(line)
    s = (line[:, 1] < 1.12) & (line[:, 1] > -1.12)
    L, N = line[s], n[s]

    def blade(e, m):
        rings = [[(*(p - q * .06), .122), (*(p + q * (a - .004)), .122), (*(p + q * a), .117), (*(p + q * a), .110), (*(p + q * (a - .004)), .105), (*(p - q * .06), .105)] for p, q, a in zip(L, N, e)]
        return both_sides(solids.loft("blade", rings, m, angle=40))
    panel = lambda m: both_sides(to_object("panel", P["skirt"].offset(.010).flange(.024, .0014), mat(m)))
    q = rounded([(-.30, .118), (-.55, .290), (-1.092, .345), (-1.10, .118)], .012)
    f = half.keep(.7 - half.v[:, 0]).cut(lambda a: sdf(q, body.side(a)))[0].offset(.026)
    fin = both_sides(to_object("fin", f.flange(.018, .002), mat("carbon")))
    return {"skirt_street": panel("paint") + blade(np.full(len(L), .010), "gloss"),
            "skirt_track": panel("carbon") + blade(.030 + .034 * smoothstep(1.0, -.6, L[:, 1]), "carbon") + fin}


def build(P, half):
    return {**spoilers(half), **fronts(half), **rears(), **skirts(P, half)}
