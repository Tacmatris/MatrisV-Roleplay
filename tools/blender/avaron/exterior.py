"""Aussenteile: Panels mit Blechkanten, Leuchten, Grill, Carbon, Endrohre, Fluegel, Raeder, Bremsen."""
import math

import numpy as np

from . import body, shell, solids
from .materials import get as mat
from .surface import Surf, curve, merge, rounded, sdf, smoothstep, spline, to_object

PIVOT = np.array([0.0, -2.170, 1.020])           # wing_aero
CENTRAL = {"windscreen", "windscreen_r", "bonnet", "cowl", "grille", "intake", "rearband", "boot", "plate", "foglight",
           "rearstrip", "diffuser", "bumper_f", "bumper_r", "bodyshell"}


class Car:
    """Sammelt Objekte mit Bone und Detailstufe (0 = nur ganz nah, 1 = nah, 2 = immer)."""

    def __init__(self):
        self.parts = []

    def add(self, obj, bone, detail=2):
        bone = {"extralight_l": "extralight_1", "extralight_r": "extralight_2"}.get(bone, bone)
        for o in obj if isinstance(obj, (list, tuple)) else [obj]:
            o["bone"], o["detail"] = bone, detail
            self.parts.append(o)
        return obj

    def pair(self, obj, bone, detail=2):
        """Rechtes Teil + gespiegeltes linkes. bone enthaelt {s} (r/l) oder {d} (pside/dside)."""
        base = obj.name
        obj.name = base + "_r"
        self.add(obj, bone.format(s="r", d="pside"), detail)
        left = solids.mirror(obj, base + "_l")
        self.add(left, bone.format(s="l", d="dside"), detail)
        return obj, left


def sampler(surf, axis):
    """Tiefe der Aussenhaut als Funktion der beiden anderen Achsen (gewichtete Nachbarn)."""
    keep = [i for i in range(3) if i != axis]
    p, h = surf.v[:, keep], surf.v[:, axis]

    def f(q):
        q = np.atleast_2d(q)
        out = np.empty(len(q))
        for i in range(0, len(q), 512):
            d = ((q[i:i + 512, None, :] - p[None]) ** 2).sum(2)
            idx = np.argpartition(d, 6, axis=1)[:, :6]
            w = 1 / (np.take_along_axis(d, idx, 1) + 1e-7)
            out[i:i + 512] = (h[idx] * w).sum(1) / w.sum(1)
        return out
    return f


def contour(surf, z):
    """Umriss der Aussenhaut (x >= 0) in der Hoehe z, von vorne Mitte nach hinten Mitte."""
    pts = []
    for f in surf.f:
        for k, i in enumerate(f):
            a, b = surf.v[i], surf.v[f[(k + 1) % len(f)]]
            if (a[2] - z) * (b[2] - z) < 0:
                t = (z - a[2]) / (b[2] - a[2])
                pts.append((a + (b - a) * t)[:2])
    p = np.array(pts)
    ang = np.arctan2(p[:, 0], p[:, 1])
    p = p[np.argsort(ang)]
    keep = [0]
    for i in range(1, len(p)):
        if np.linalg.norm(p[i] - p[keep[-1]]) > 0.012:
            keep.append(i)
    return p[keep]


def outward(line):
    t = np.gradient(line, axis=0)
    n = np.stack([-t[:, 1], t[:, 0]], 1)
    n /= np.linalg.norm(n, axis=1)[:, None]
    if (n * line).sum() < 0:
        n = -n
    n[0], n[-1] = (0, np.sign(line[0, 1])), n[-1]
    return n


def both(s, name):
    return s.symmetric() if name in CENTRAL else s


# ------------------------------------------------------------------ Panels
def skin(car, P):
    def put(name, surf, material, bone, depth=.016, detail=2, radius=.0014):
        surf = surf.flange(depth, radius)
        if name in CENTRAL:
            car.add(to_object(name, surf, mat(material)), bone, detail)
        else:
            car.pair(to_object(name, surf, mat(material)), bone, detail)

    s = {k: both(v, k) for k, v in P.items()}
    put("bodyshell", s["bodyshell"], "paint", "bodyshell", .022)
    put("bonnet", s["bonnet"], "paint", "bonnet", .018)
    put("boot", s["boot"], "paint", "boot", .018)
    put("bumper_f", s["bumper_f"], "paint", "bumper_f", .030)
    put("bumper_r", s["bumper_r"], "paint", "bumper_r", .030)
    put("door", s["door"], "paint", "door_{d}_f", .020)
    put("handle", s["handle"].offset(.0008), "paint", "handle_{d}_f", .008, 1)
    put("diffuser", s["diffuser"], "carbon", "bumper_r", .030)
    put("skirt", s["skirt"].offset(.010), "carbon", "misc_d", .024)
    put("cowl", s["cowl"].offset(-.010), "plastic", "bodyshell", .010)
    put("rearstrip", s["rearstrip"].offset(-.006), "carbon", "bumper_r", .006)
    put("rearband", s["rearband"].offset(-.010), "gloss", "boot", .010)
    put("bpillar", s["bpillar"].offset(-.001), "gloss", "bodyshell", .006)
    put("windscreen", s["windscreen"].offset(-.002), "glass", "windscreen", .005)
    put("windscreen_r", s["windscreen_r"].offset(-.002), "glass", "windscreen_r", .005)
    put("window_f", s["window_f"].offset(-.003), "glass", "window_{s}f", .004)
    put("window_q", s["window_q"].offset(-.003), "glass", "window_{s}r", .004)
    # Gummidichtungen: Rahmen um jede Scheibe, verdeckt die Blechkante von innen und aussen
    for n in ("windscreen", "windscreen_r", "window_f", "window_q"):
        seal = back_walls(s[n].offset(.0005), .026)
        o = to_object(n + "_seal", seal, mat("rubber"))
        if n in CENTRAL:
            car.add(o, "bodyshell", 1)
        else:
            car.pair(o, "bodyshell" if n == "window_q" else "door_{d}_f", 1)
    # schwarzer Siebdruckrand der Frontscheiben, innen am Glas
    k = body.curves()
    for n in ("windscreen", "windscreen_r"):
        g = P[n]
        frit = g.band(lambda q: sdf(k[n], body.plan(q)), -.032, 1, .02).symmetric().offset(-.0045)
        car.add(to_object(n + "_frit", frit, mat("plastic")), n, 1)


def recess(P, name, depth, grow=0.0):
    """Wandung und Rueckwand hinter einer Oeffnung."""
    s = both(P[name], name)
    return s.flange(0.0005, 0.0005), s.offset(-depth)


def back_walls(surf, depth, direction=None):
    """Nur die Wandung: Rand der Oeffnung nach innen gezogen."""
    es = surf.border()
    ids = sorted({i for e in es for i in e})
    r = {i: k for k, i in enumerate(ids)}
    d = -surf.n[ids] if direction is None else np.tile(np.asarray(direction, float), (len(ids), 1))
    v0 = surf.v[ids]
    v = np.vstack([v0, v0 + d * depth])
    f = [[r[j], r[i], r[i] + len(ids), r[j] + len(ids)][::-1] for i, j in es]
    n = np.zeros_like(v)
    for q in f:
        n[q] += np.cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]])
    n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12
    return Surf(v, n, f)


def honeycomb(name, outline, depth_of, pitch, y_off, material, wall=.010, thick=.13, half=True, edge=.55):
    """Wabengitter in der Frontprojektion (x, z), folgt der Aussenhaut."""
    r = pitch / math.sqrt(3)
    xs, zs = outline[:, 0], outline[:, 1]
    cells = []
    i0 = 0 if half else int(math.floor(xs.min() / pitch)) - 1
    for i in range(i0, int(xs.max() / pitch) + 2):
        for j in range(int(math.floor(zs.min() / (1.5 * r))) - 1, int(zs.max() / (1.5 * r)) + 2):
            cells.append(((i + (j % 2) * .5) * pitch, j * 1.5 * r))
    c = np.array(cells)
    c = c[sdf(outline, c) < r * edge]
    if half:
        m = c[c[:, 0] > 1e-6] * [-1, 1]
        c = np.vstack([c, m])
    ang = np.radians(np.arange(6) * 60 + 30)
    hexa = np.stack([np.cos(ang), np.sin(ang)], 1) * r
    v, f = [], []
    pts = np.vstack([c[:, None] + hexa[None], c[:, None] + hexa[None] * (1 - thick)]).reshape(-1, 2)
    y = depth_of(np.abs(pts) * [1, 0] + pts * [0, 1]) + y_off
    k = len(c)
    P3 = np.stack([pts[:, 0], y, pts[:, 1]], 1).reshape(2, k, 6, 3)
    for q in range(k):
        b = len(v)
        v += list(P3[0, q]) + list(P3[1, q]) + list(P3[1, q] - [0, wall * np.sign(y_off * -1 or 1), 0])
        for e in range(6):
            g = (e + 1) % 6
            f += [[b + e, b + g, b + 6 + g, b + 6 + e], [b + 6 + e, b + 6 + g, b + 12 + g, b + 12 + e]]
    me = solids.solid(name, v, f, material, recalc=False, angle=25)
    return me


def front_end(car, P, skin_half):
    k = body.curves()
    nose = skin_half.keep(1.80 - skin_half.v[:, 1])
    y_of = sampler(nose.keep(.35 - nose.n[:, 1]), 1)
    # Grill: Wandung, Waben, Rueckwand, Carbonrahmen
    for n, depth, pitch, off in (("grille", .075, .036, -.034), ("intake", .10, .040, -.045)):
        s = P[n].symmetric()
        car.add(to_object(n + "_wall", back_walls(s, depth, (0, -1, 0)), mat("gloss")), "bumper_f")
        back = s.copy()
        back.v[:, 1] -= depth
        car.add(to_object(n + "_back", back, mat("rubber")), "bumper_f")
        car.add(honeycomb(n + "_mesh", k[n], y_of, pitch, off, "plastic"), "bumper_f", 1)
    ring = nose.keep(1.9 - nose.v[:, 1]).band(lambda q: sdf(k["grille"], body.front(q)), -.013, .005).symmetric().offset(.005)
    car.add(to_object("grille_frame", ring.flange(.02, .002), mat("steel")), "bumper_f", 1)
    # Mittelsteg unter dem Emblem und drei Streben im unteren Einlass
    zz = np.linspace(.555, .325, 7)
    w = np.array([.058, .044, .032, .026, .022, .020, .022])
    yy = y_of(np.stack([zz * 0, zz], 1))
    v = [[(-a, y + .001, z), (0, y + .012, z), (a, y + .001, z), (a, y - .04, z), (-a, y - .04, z)] for z, a, y in zip(zz, w, yy)]
    car.add(solids.loft("grille_strut", v, "carbon", bevel=.002), "bumper_f", 1)
    for i, x in enumerate((0.0, .20, .385)):
        z = np.array([.300, .235, .168])
        y = y_of(np.stack([z * 0 + x, z], 1))
        for sx in ((1,) if x == 0 else (1, -1)):
            car.add(solids.loft(f"intake_fin_{i}{sx}", [[(sx * x - .004, a, b), (sx * x + .004, a, b), (sx * x + .004, a - .07, b), (sx * x - .004, a - .07, b)]
                                                          for a, b in zip(y + .002, z)], "carbon"), "bumper_f", 1)
    # Tagfahrlicht-Taschen
    s = P["pocket"]
    car.pair(to_object("pocket_wall", back_walls(s, .065, (-.25, -.97, 0)), mat("gloss")), "bumper_f")
    back = s.copy()
    back.v += np.array([-.25, -.97, 0]) * .065
    car.pair(to_object("pocket_back", back, mat("rubber")), "bumper_f")
    ps = sampler(s, 1)
    o = honeycomb("pocket_mesh", k["pocket"], ps, .034, -.036, "plastic", half=False, edge=-.45)
    car.pair(o, "bumper_f", 1)
    blade = rounded([(.585, .327), (.735, .375), (.848, .412), (.846, .388), (.74, .343), (.610, .300)], .006)
    tip = nose.keep(1.9 - nose.v[:, 1])
    b = tip.cut(lambda q: sdf(blade, body.front(q)), 0, .008)[0]
    car.pair(to_object("drl", b.offset(-.004).flange(.012, .002), mat("led")), "extralight_{s}")
    rim = tip.band(lambda q: sdf(k["pocket"], body.front(q)), -.007, .004)
    car.pair(to_object("pocket_trim", rim.offset(.003).flange(.012, .001), mat("carbon")), "bumper_f", 1)
    headlights(car, P, k)
    emblem(car, "emblem_f", y_of, .525, .200, .012, "bonnet", 1)


def headlights(car, P, k):
    g = P["headlight"]
    uv = lambda q: body.corner_f(q)
    car.pair(to_object("headlight_glass", g.offset(-.001).flange(.006, .001), mat("lens")), "headlight_{s}")
    inw = np.array([-.55, -.80, -.10])
    car.pair(to_object("headlight_wall", back_walls(g, .085, inw), mat("gloss")), "headlight_{s}")
    back = g.copy()
    back.v += inw * .085
    car.pair(to_object("headlight_back", back, mat("plastic")), "headlight_{s}")
    # Lichtsignatur: Band an der Oberkante und drei schraege Klingen
    mid = spline([-.985, -.86, -.70, -.53, -.34], [.482, .535, .580, .618, .632])
    band = g.band(lambda q: sdf(k["headlight"], uv(q)), -.0170, -.0080, .008)
    band = band.keep(mid(uv(band)[:, 0]) - band.v[:, 2])
    g = g.dense(.012)
    car.pair(to_object("headlight_sig", band.offset(-.012).flange(.010, .001), mat("led")), "extralight_{s}")
    for i, (a, w) in enumerate(((-.735, .062), (-.610, .066), (-.480, .070))):
        base = float(spline([-.985, -.76, -.55, -.385], [.478, .522, .556, .600])(a))
        h = [.052, .068, .062][i]
        q = rounded([(a, base + .018), (a + w, base + .030), (a + w + .018, base + .030 + h), (a + .018, base + .018 + h)], .008)
        s = g.keep(sdf(q, uv(g)))
        s.v = s.v + inw * .034
        car.pair(to_object(f"headlight_led{i}", s.flange(.03, .002, inward=inw), mat("beam")), "headlight_{s}")
        q2 = rounded([(a - .010, base + .006), (a + w + .006, base + .020), (a + w + .030, base + .042 + h), (a + .012, base + .030 + h)], .010)
        fr = g.keep(sdf(q2, uv(g)))
        fr = fr.keep(-sdf(q, uv(fr)))
        fr.v = fr.v + inw * .030
        car.pair(to_object(f"headlight_bezel{i}", fr.flange(.02, .001, inward=inw), mat("steel")), "headlight_{s}", 1)
    q = rounded([(-.93, .492), (-.80, .522), (-.79, .533), (-.92, .505)], .003)
    s = g.keep(sdf(q, uv(g))).offset(-.012)
    if not s.empty():
        car.pair(to_object("indicator_f", s.flange(.006, .001), mat("led_amber")), "indicator_{s}f")


def emblem(car, name, y_of, z, h, gap, bone, sign):
    """Pfeilstern: Mittelspitze mit zwei Fluegeln, facettiert. Liegt an der Neigung des Blechs an."""
    s = h
    ya, y0, yb = (float(v) for v in y_of([[0, z - .3 * h], [0, z], [0, z + .3 * h]]))
    c, tilt = np.array([0, y0 + sign * gap, z]), math.degrees(math.atan2(sign * (yb - ya), .6 * h))
    tip, waist, foot = (0, .56 * s), (.165 * s, -.10 * s), (0, -.50 * s)
    t = math.radians(tilt)

    def place(x, z, d):
        return c + np.array([x, sign * (d * math.cos(t) + z * math.sin(t)), z * math.cos(t) - d * math.sin(t)])
    v, f = [], []

    def facet(outline, ridge, height=.016):
        """Pyramidenartige Facetten vom Umriss zum Grat."""
        b = len(v)
        for x, z in outline:
            v.append(place(x, z, 0))
        for x, z in outline:
            v.append(place(x, z, -.006))
        r = len(v)
        for x, z in ridge:
            v.append(place(x, z, height))
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            f.append([b + i, b + j, b + n + j, b + n + i])
            m = lambda q: min(range(len(ridge)), key=lambda k_: (ridge[k_][0] - outline[q][0]) ** 2 + (ridge[k_][1] - outline[q][1]) ** 2)
            a, e = m(i), m(j)
            f.append([b + i, b + j, r + e] if a == e else [b + i, b + j, r + e, r + a])
    facet([tip, waist, foot, (-waist[0], waist[1])], [(0, .30 * s), (0, -.22 * s)], .020)
    for m in (1, -1):
        facet([(m * .115 * s, .14 * s), (m * .50 * s, -.20 * s), (m * .29 * s, -.19 * s), (m * .20 * s, -.44 * s), (m * .085 * s, -.28 * s), (m * .18 * s, -.10 * s)],
              [(m * .24 * s, -.05 * s), (m * .185 * s, -.24 * s)], .012)
    o = solids.solid(name, v, f, "chrome", angle=8)
    car.add(o, bone, 1)


def carbon_aero(car, P, skin_half):
    line = contour(skin_half, .165)
    n = outward(line)
    sel = line[:, 1] > 1.86
    L, N = line[sel], n[sel]
    # Splitter: Platte mit hochgezogenem Ende
    ext = .030 + .018 * smoothstep(.55, .85, L[:, 0]) - .030 * smoothstep(1.95, 1.86, L[:, 1])
    lift = .012 * smoothstep(2.0, 1.88, L[:, 1])
    rings = []
    for p, q, e, z in zip(L, N, ext, lift):
        a, b = p + q * e, p - q * .10
        rings.append([(*b, .118 + z), (*(a - q * .006), .118 + z), (*a, .112 + z), (*a, .104 + z), (*(a - q * .006), .100 + z), (*b, .100 + z)])
    full = [[(-x, y, z) for x, y, z in r] for r in rings[::-1][:-1]] + rings
    car.add(solids.loft("splitter", full, "carbon", angle=40), "misc_b")
    lip = [[(*(p + q * .004), .168), (*(p + q * (e * .55)), .117 + z), (*(p - q * .02), .117 + z), (*(p - q * .02), .168)] for p, q, e, z in zip(L, N, ext, lift)]
    full = [[(-x, y, z) for x, y, z in r] for r in lip[::-1][:-1]] + lip
    car.add(solids.loft("splitter_lip", full, "carbon", angle=40), "misc_b")
    # Winglet vor dem Vorderrad, folgt der Aussenhaut
    q = rounded([(2.115, .172), (1.965, .262), (1.900, .345), (1.888, .330), (1.888, .170)], [.01, .05, .01, .01, .01])
    s = skin_half.keep(.7 - skin_half.v[:, 0]).cut(lambda a: sdf(q, body.side(a)))[0].offset(.013)
    car.pair(to_object("canard", s.flange(.016, .002), mat("carbon")), "misc_b", 1)
    # Schwellerklinge
    sel = (line[:, 1] < 1.12) & (line[:, 1] > -1.12)
    L, N = line[sel], n[sel]
    e = .016 + .020 * smoothstep(1.0, -.6, L[:, 1])
    rings = [[(*(p - q * .06), .122), (*(p + q * (a - .004)), .122), (*(p + q * a), .117), (*(p + q * a), .110), (*(p + q * (a - .004)), .105), (*(p - q * .06), .105)]
             for p, q, a in zip(L, N, e)]
    car.pair(solids.loft("skirt_blade", rings, "carbon", angle=40), "misc_d")
    q = [(-.46, .118), (-.62, .262), (-1.085, .300), (-1.10, .118)]
    s = skin_half.keep(.7 - skin_half.v[:, 0]).cut(lambda a: sdf(rounded(q, .012), body.side(a)))[0].offset(.022)
    car.pair(to_object("skirt_fin", s.flange(.016, .002), mat("carbon")), "misc_d", 1)


def rear_end(car, P, skin_half):
    k = body.curves()
    tail = skin_half.keep(skin_half.v[:, 1] + 1.8)
    y_of = sampler(tail.keep(.35 + tail.n[:, 1]), 1)
    # Rueckleuchten
    g = P["taillight"]
    car.pair(to_object("taillight_glass", g.offset(-.001).flange(.006, .001), mat("lens_red")), "taillight_{s}")
    inw = np.array([-.45, .87, 0])
    car.pair(to_object("taillight_wall", back_walls(g, .060, inw), mat("gloss")), "taillight_{s}")
    back = g.copy()
    back.v += inw * .060
    car.pair(to_object("taillight_back", back, mat("gloss")), "taillight_{s}")
    sig = g.band(lambda q: sdf(k["taillight"], body.corner_r(q)), -.0165, -.0080, .008)
    sig = sig.keep(-1.00 - body.corner_r(sig)[:, 0])
    g = g.dense(.012)
    uv = body.corner_r(g)
    car.pair(to_object("taillight_sig", sig.offset(-.012).flange(.012, .001), mat("led_red")), "taillight_{s}")
    for i, a in enumerate((-.86, -.745, -.635)):
        q = rounded([(a, .682 - .004 * i), (a + .058, .682 - .006 * i), (a + .098, .757 + .004 * i), (a + .040, .757 + .003 * i)], .006)
        s = g.keep(sdf(q, uv))
        s.v = s.v + inw * .022
        car.pair(to_object(f"taillight_bar{i}", s.flange(.02, .001, inward=inw), mat("led_red")), "brakelight_{s}" if i else "indicator_{s}r")
    q = rounded([(-1.04, .700), (-.90, .704), (-.90, .714), (-1.04, .706)], .002)
    s = g.keep(sdf(q, uv)).offset(-.014)
    if not s.empty():
        car.pair(to_object("reverse", s.flange(.006, .001), mat("beam")), "reversinglight_{s}", 1)
    # Kennzeichenmulde
    s = P["plate"].symmetric()
    car.add(to_object("plate_wall", back_walls(s, .035, (0, 1, 0)), mat("paint")), "bumper_r")
    b = s.copy()
    b.v[:, 1] += .035
    car.add(to_object("plate_back", b, mat("gloss")), "bumper_r")
    y0, y1 = float(y_of([[0, .600]])[0]) + .022, float(y_of([[0, .498]])[0]) + .022
    car.add(solids.loft("plate", [[(-.128, y1, .496), (.128, y1, .496), (.128, y0, .602), (-.128, y0, .602)],
                                   [(-.128, y1 + .004, .496), (.128, y1 + .004, .496), (.128, y0 + .004, .602), (-.128, y0 + .004, .602)]], "plate"), "bumper_r")
    # Auspuffkammer und vier Endrohre
    s = P["exhaust"]
    car.pair(to_object("exhaust_wall", back_walls(s, .16, (0, 1, 0)), mat("carbon")), "bumper_r")
    b = s.copy()
    b.v[:, 1] += .16
    car.pair(to_object("exhaust_back", b, mat("rubber")), "bumper_r")
    for i, x in enumerate((.663, .488)):
        def ring(w, h, y, sk=.012, x=x):
            base = rounded([(-w, -h * .62), (-w * .80, -h), (w * .72, -h), (w, -h * .55), (w * .92, h * .66), (w * .74, h), (-w * .72, h), (-w * .96, h * .62)], h * .5, 3)
            return [(x + a + sk * b_ / h, y + a * .55, .301 + b_) for a, b_ in base]
        yb = (-2.385, -2.425)[i]
        prof = [(.0745, .0430, yb + .16), (.0760, .0440, yb + .035), (.0765, .0445, yb + .008), (.0750, .0430, yb), (.0715, .0395, yb), (.0690, .0370, yb + .008), (.0665, .0350, yb + .13)]
        o = solids.loft(f"exhaust_tip_{4 - i}", [ring(*p) for p in prof], "chrome", caps=False, angle=40)
        car.add(o, "bumper_r")
        car.add(solids.mirror(o, f"exhaust_tip_{1 + i}"), "bumper_r")
        car.pair(solids.loft(f"exhaust_core_{i}", [ring(.0670, .0355, yb + .118), ring(.0670, .0355, yb + .120)], "rubber"), "bumper_r", 1)
    # Nebelschlussleuchte in der Mitte
    fog = P["foglight"].symmetric()
    car.add(to_object("brakelight_mid", fog.offset(.004).flange(.02, .002), mat("led_red")), "brakelight_m")
    end = tail.keep(tail.v[:, 1] + 2.0)
    ring = end.band(lambda q: sdf(k["foglight"], body.front(q)), .003, .013).symmetric()
    car.add(to_object("fog_frame", ring.offset(.010).flange(.016, .001), mat("steel")), "bumper_r", 1)
    # Diffusorfinnen
    for i, x in enumerate((.215, .300, .385)):
        out = [(-1.96, .138), (-2.20, .128), (-2.375, .150), (-2.395, .180), (-2.365, .250), (-2.18, .235), (-1.96, .175)]
        o = solids.prism(f"diffuser_fin_{i}", rounded(out, .012, 3), "x", x - .004, x + .004, "carbon", angle=40)
        lean = [.03, .05, .07][i]
        for vv in o.data.vertices:
            vv.co.x += lean * (.25 - vv.co.z)
        car.pair(o, "misc_c", 1)
    top = [(-.150, .262), (-.092, .215), (-.050, .232), (0, .175), (.050, .232), (.092, .215), (.150, .262)]
    ring = lambda y, t, k=1: [(a * k, y, b) for a, b in top] + [(a * k, y, b - t) for a, b in top[::-1]]
    car.add(solids.loft("diffuser_w", [ring(-2.05, .016), ring(-2.36, .018), ring(-2.405, .010)], "carbon", bevel=.002, angle=30), "misc_c")
    rings = []
    for y, w, z in ((-1.92, .66, .155), (-2.10, .72, .180), (-2.25, .76, .215), (-2.34, .745, .248)):
        rings.append([(-w, y, z), (w, y, z), (w, y, z + .008), (-w, y, z + .008)])
    car.add(solids.loft("diffuser_floor", rings, "carbon", angle=50), "misc_c")
    # seitliche Entlueftung hinter dem Hinterrad
    s = P["rearvent"]
    car.pair(to_object("rearvent_wall", back_walls(s, .05, (-.6, .8, 0)), mat("gloss")), "bumper_r", 1)
    b = s.copy()
    b.v += np.array([-.6, .8, 0]) * .05
    car.pair(to_object("rearvent_back", b, mat("rubber")), "bumper_r", 1)
    rim = tail.band(lambda q: sdf(k["rearvent"], body.corner_r(q)), -.004, .003, .008)
    car.pair(to_object("rearvent_trim", rim.offset(.002).flange(.010, .001), mat("gloss")), "bumper_r", 1)
    emblem(car, "emblem_r", y_of, .772, .120, .004, "boot", -1)


def airfoil(chord, thick, camber, n=11):
    """Umgedrehtes Profil (Abtrieb), Nase bei 0, Hinterkante bei -chord."""
    t = (1 - np.cos(np.linspace(0, math.pi, n))) / 2
    yt = 5 * thick * (.2969 * np.sqrt(t) - .1260 * t - .3516 * t ** 2 + .2843 * t ** 3 - .1036 * t ** 4)
    yc = -camber * 4 * t * (1 - t)
    up = np.stack([-t * chord, (yc + yt) * chord], 1)
    dn = np.stack([-t * chord, (yc - yt) * chord], 1)
    return np.vstack([up, dn[-2:0:-1]])


def wing(car):
    # Blatt: Drehachse bei 30 % Tiefe, im Ruhezustand 0 Grad
    xs = np.array([-.955, -.93, -.80, -.55, -.30, 0, .30, .55, .80, .93, .955])
    rings = []
    for x in xs:
        a = abs(x)
        ch = .325 - .050 * smoothstep(.45, .95, a)
        up = .020 * smoothstep(.40, .95, a)
        p = airfoil(ch, .105, .055)
        rings.append([(x, PIVOT[1] + .30 * ch + q[0], PIVOT[2] + .010 + up + q[1]) for q in p])
    blade = [solids.loft("wing_main", rings, "carbon", angle=50)]
    g = [[(x, r[10][1] + .003, r[10][2] - .002), (x, r[10][1] - .003, r[10][2] - .002), (x, r[10][1] - .006, r[10][2] + .014), (x, r[10][1] - .002, r[10][2] + .014)]
         for x, r in zip(xs[1:-1], rings[1:-1])]
    blade.append(solids.loft("wing_gurney", g, "carbon", angle=50))
    for s in (1, -1):
        e = rounded([(.115, .012), (.02, .060), (-.200, .066), (-.235, .040), (-.225, -.045), (.06, -.038)], .022)
        blade.append(solids.prism(f"wing_end{s}", [(PIVOT[1] + a, PIVOT[2] + .022 + b) for a, b in e], "x", s * .952, s * .960, "carbon", angle=50))
        blade.append(solids.prism(f"wing_end_trim{s}", [(PIVOT[1] - .02 + a * .35, PIVOT[2] + .034 + b * .30) for a, b in e], "x", s * .9602, s * .9612, "paint", angle=50))
    b = solids.join("wing_blade", blade)
    car.add(b, "wing_aero")
    # Stuetzen: vom Heckdeckel nach oben, tragen die Drehachse von unten
    for_z = [(-1.965, -2.075, .868), (-1.985, -2.085, .895), (-2.040, -2.125, .945), (-2.095, -2.185, .985), (-2.120, -2.215, 1.004)]
    rings = []
    for a, c, z in for_z:
        t = .0075
        rings.append([(.519 - t, a - .006, z), (.519, a, z), (.519 + t, a - .006, z), (.519 + t, c + .006, z), (.519, c, z), (.519 - t, c + .006, z)])
    car.pair(solids.loft("wing_pylon", rings, "carbon", angle=40), "misc_a")
    foot = rounded([(-1.945, .497), (-2.095, .497), (-2.095, .541), (-1.945, .541)], .012)
    o = solids.prism("wing_foot", [(b_, a) for a, b_ in foot], "z", .842, .876, "gloss", bevel=.002)
    car.pair(o, "misc_a", 1)


def mirrors(car, skin_half):
    sec = [(-.078, .30), (-.070, .72), (-.045, .96), (.0, 1.0), (.040, .92), (.066, .70), (.080, .36)]
    rings = []
    base = rounded([(-.105, -.040), (.085, -.050), (.112, -.012), (.105, .038), (-.060, .052), (-.112, .020)], .035, 5)
    cx, cy, cz = 1.005, .425, .945
    rings.append([(cx + a * .93, cy - .050, cz + b * .90) for a, b in base])
    for dy, s in ((-.056, .97), (-.040, 1.0), (.0, .98), (.030, .88), (.052, .70), (.066, .42), (.071, .12)):
        rings.append([(cx + a * s - .012 * (1 - s), cy + dy, cz + b * s) for a, b in base])
    o = solids.loft("mirror_shell", rings, "carbon", angle=50)
    o.data.materials.append(mat("paint"))
    for f in o.data.polygons:
        if f.center.z > cz + .006 and f.center.y > cy - .045:
            f.material_index = 1
    car.pair(o, "door_{d}_f")
    g = [(cx + a * .90, cy - .0535, cz + b * .86) for a, b in base]
    car.pair(solids.solid("mirror_glass", g + [(p[0], p[1] + .002, p[2]) for p in g], [list(range(len(g))), [i + len(g) for i in range(len(g))][::-1]], "chrome"), "door_{d}_f", 1)
    arm = [[(.800, .475, .868), (.800, .385, .868), (.800, .385, .886), (.800, .475, .886)],
           [(.875, .468, .888), (.875, .395, .888), (.875, .395, .903), (.875, .468, .903)],
           [(.940, .455, .905), (.940, .400, .905), (.940, .400, .922), (.940, .455, .922)]]
    car.pair(solids.loft("mirror_arm", arm, "gloss", bevel=.004), "door_{d}_f")
    rings = []
    for dy, k in ((-.034, 1.0), (-.018, .990), (0, .980), (.016, .935), (.030, .880), (.042, .790)):
        x, y = cx + .1105 * k - .012 * (1 - k), cy + dy
        rings.append([(x - .006, y, cz + .001), (x + .0022, y, cz - .001), (x + .0012, y, cz - .010), (x - .008, y, cz - .010)])
    car.pair(solids.loft("mirror_blinker", rings, "led_amber", angle=40), "indicator_{s}f", 1)


def side_details(car, P, skin_half):
    s = P["vent"]
    inw = np.array([-.80, -.60, 0])
    car.pair(to_object("vent_wall", back_walls(s, .055, inw), mat("gloss")), "bodyshell", 1)
    b = s.copy()
    b.v += inw * .055
    car.pair(to_object("vent_back", b, mat("rubber")), "bodyshell", 1)
    door = skin_half.keep(.75 - skin_half.v[:, 0])
    for i, z in enumerate((.612, .586)):
        q = rounded([(1.03 - .02 * i, z), (.80, z - .010), (.80, z - .018), (1.02 - .02 * i, z - .009)], .002)
        f = door.cut(lambda a: sdf(q, body.side(a)), 0, .008)[0].offset(-.012)
        car.pair(to_object(f"vent_fin{i}", f.flange(.03, .001), mat("carbon")), "bodyshell", 1)
    q = rounded([(1.015, .546), (.778, .538), (.766, .522), (.985, .522)], [.012, .006, .006, .012])
    f = door.cut(lambda a: sdf(q, body.side(a)), 0, .008)[0].offset(.006)
    car.pair(to_object("vent_blade", f.flange(.03, .002), mat("steel")), "bodyshell", 1)
    # Haubenauslaesse ueber overheat / overheat_2
    top = P["bonnet"]
    q = rounded([(1.255, .292), (1.215, .372), (1.045, .428), (1.020, .392), (1.110, .312)], .012)
    hole, P["bonnet"] = top.cut(lambda a: sdf(q, body.plan(a)))
    car.pair(to_object("hoodvent_wall", back_walls(hole, .035, (0, 0, -1)), mat("gloss")), "bonnet", 1)
    b = hole.copy()
    b.v[:, 2] -= .035
    car.pair(to_object("hoodvent_back", b, mat("rubber")), "bonnet", 1)
    for i in range(3):
        c = 1.205 - i * .058
        q2 = [(c, .27), (c - .010, .27), (c - .010, .45), (c, .45)]
        f = hole.cut(lambda a: sdf(np.array(q2), body.plan(a)), 0, .008)[0]
        if not f.empty():
            car.pair(to_object(f"hoodvent_fin{i}", f.offset(-.007).flange(.02, .0008), mat("carbon")), "bonnet", 1)
    trim = skin_half.keep(.6 - skin_half.v[:, 2]).band(lambda a: sdf(q, body.plan(a)), -.006, .004)
    car.pair(to_object("hoodvent_trim", trim.offset(.002).flange(.006, .001), mat("carbon")), "bonnet", 1)
    # Fensterleiste an der Guertellinie
    ys = np.linspace(.49, -1.09, 26)
    c5x = spline([a[0] for a in shell.C[5]], [a[1] for a in shell.C[5]])
    rings = []
    sx = sampler(skin_half.keep(np.maximum(.55 - skin_half.v[:, 0], .78 - skin_half.v[:, 2])), 0)
    zz = body.belt_z(ys) + .008 + .030 * smoothstep(-.95, -1.09, ys)
    xx = sx(np.stack([ys, zz], 1))
    for x, y, z in zip(xx, ys, zz):
        rings.append([(x + .001, y, z + .006), (x + .005, y, z), (x + .002, y, z - .007), (x - .006, y, z - .004), (x - .008, y, z + .006)])
    car.pair(solids.loft("belt_trim", rings, "gloss", angle=40), "bodyshell", 1)
    # Scheibenwischer
    top = top_z(skin_half)
    for i, (x0, x1, y1) in enumerate(((-.42, .16, .775), (.10, .56, .770))):
        z = lambda x, y: float(top([[abs(x), y]])[0])
        a, b_ = np.array([x0, .842, .0]), np.array([x1, y1, .0])
        path = []
        for t in np.linspace(0, 1, 9):
            p = a + (b_ - a) * t
            p[1] -= .018 * math.sin(t * math.pi)
            p[2] = z(p[0], p[1]) + .010
            path.append(p)
        car.add(solids.tube(f"wiper_{i}", path, .0045, "rubber", 6), "bodyshell", 1)


def top_z(skin_half, rear=False):
    """Hoehe der Oberseite als Funktion von (x, y), vorne (Haube, Windlauf) oder hinten (Heckdeckel)."""
    y = skin_half.v[:, 1]
    return sampler(skin_half.keep(np.maximum(y + 1.6 if rear else .45 - y, .15 - skin_half.n[:, 2])), 2)


def wheel(name, width, seg=80):
    """Rad um den Ursprung, Aussenseite +x. Gibt ein verbundenes Objekt zurueck."""
    w, R, r = width / 2, .347, .262
    # Reifen mit drei Laengsrillen
    tread = []
    grooves = (-.58, 0, .58)
    for u in np.linspace(-.86, .86, 25):
        g = min(abs(u - c) for c in grooves) < .05
        tread.append((u * w * .93, R - .0015 * (u / .86) ** 2 * 2 - (.007 if g else 0)))
    side_ = [(w * .90, R - .008), (w * .975, R - .022), (w * 1.02, R - .046), (w * 1.01, R - .066), (w * .95, r + .010), (w * .90, r + .002), (w * .80, r - .006)]
    prof = [(-a, b) for a, b in side_[::-1]] + tread + side_
    parts = [solids.lathe("tyre", prof, (0, 0, 0), "tyre", seg, angle=28)]
    o = w * .92
    barrel = [(o - .004, r + .002), (o + .004, r - .001), (o + .003, r - .008), (o - .008, r - .012), (o - .022, r - .016), (o - .05, r - .030), (0, r - .034), (-w * .85, r - .022), (-w * .92, r - .002)]
    parts.append(solids.lathe("barrel", barrel, (0, 0, 0), "rim", seg, angle=35))
    hub_x, rim_x = o - .060, o - .012
    # fuenf Doppelspeichen
    for i in range(5):
        for d in (-1, 1):
            a0 = 2 * math.pi * i / 5
            rings = []
            for t in np.linspace(0, 1, 8):
                rad = .048 + (.2475 - .048) * t
                ang = a0 + d * math.radians(7.5 + 8.0 * t ** 1.2) * (1 if t > .02 else .8)
                hw = .0165 - .0070 * smoothstep(0, .55, t) + .0065 * smoothstep(.80, 1.0, t)
                face = hub_x + (rim_x - hub_x) * (1 - (1 - t) ** 1.7) - .006 * math.sin(t * math.pi)
                dep = .034 - .010 * t
                er, et = np.array([0, math.sin(ang), math.cos(ang)]), np.array([0, math.cos(ang), -math.sin(ang)])
                c = er * rad
                ring = [(face - dep, hw * .75), (face - .006, hw), (face - .0005, hw * .72), (face + .0012, 0), (face - .0005, -hw * .72), (face - .006, -hw), (face - dep, -hw * .75)]
                rings.append([c + et * q + np.array([h, 0, 0]) for h, q in ring])
            parts.append(solids.loft("spoke", rings, "rim", angle=26))
    hub = [(hub_x - .045, .060), (hub_x - .008, .064), (hub_x - .001, .058), (hub_x + .002, .048), (hub_x + .001, .034), (hub_x + .006, .033), (hub_x + .009, .029), (hub_x + .0105, .0)]
    parts.append(solids.lathe("hub", hub, (0, 0, 0), "rim", 40, angle=30))
    cap = [(hub_x + .0106, .0), (hub_x + .0112, .012), (hub_x + .0106, .022)]
    parts.append(solids.lathe("cap", cap, (0, 0, 0), "chrome", 24, angle=30))
    for i in range(5):
        a = 2 * math.pi * (i + .5) / 5
        c = (0, math.sin(a) * .0415, math.cos(a) * .0415)
        parts.append(solids.lathe("nut", [(hub_x - .004, .0085), (hub_x + .010, .0075), (hub_x + .012, .005), (hub_x + .012, 0)], c, "steel", 6, angle=20))
    a = math.pi / 5
    parts.append(solids.tube("valve", [(o - .02, math.sin(a) * .236, math.cos(a) * .236), (o + .004, math.sin(a) * .228, math.cos(a) * .228)], .003, "rubber", 6))
    return solids.join(name, parts)


def brakes(car):
    for ax, y, t, s_ in (("f", shell.WHEEL_Y, .830, -1), ("r", -shell.WHEEL_Y, .810, 1)):
        x = t + (.0105 if ax == "f" else .029)      # Topf endet hinter der Felgennabe
        c = (x, y, .347)
        prof = [(-.016, .110), (-.016, .196), (-.014, .198), (-.004, .198), (-.003, .185), (.003, .185), (.004, .198), (.014, .198), (.016, .196), (.016, .110), (.020, .104), (.036, .095), (.038, .055), (.030, .0)]
        parts = [solids.lathe("disc", prof, c, "steel", 64, angle=30)]
        for ring_r, k0 in ((.130, 0), (.150, .5), (.172, .0)):           # gelochte Scheibe als dunkle Senkungen
            for i in range(24):
                a = 2 * math.pi * (i + k0 + ring_r * 9) / 24
                parts.append(solids.lathe("hole", [(.0163, 0), (.0163, .0042)], (x, y + math.sin(a) * ring_r, .347 + math.cos(a) * ring_r), "rubber", 6))
        car.pair(solids.join(f"disc_{ax}", parts), "hub_{s}" + ax, 1)
        # Sattel: Bogen mit Bruecke und Bolzen
        a0, a1 = math.radians(90 * s_ - 37), math.radians(90 * s_ + 37)
        rings = []
        for a in np.linspace(a0, a1, 13):
            e = abs((a - (a0 + a1) / 2) / ((a1 - a0) / 2))
            ri, ro = .128 + .012 * e ** 3, .216 - .012 * e ** 3
            hx = .050 - .006 * e ** 4
            sec = [(-.045, ri), (hx - .010, ri), (hx, ri + .010), (hx + .002, (ri + ro) / 2), (hx - .004, ro - .012), (hx - .016, ro), (-.045, ro)]
            rings.append([(x + h, y + math.sin(a) * r, .347 + math.cos(a) * r) for h, r in sec])
        cp = [solids.loft("cal", rings, "caliper", bevel=.003, angle=30)]
        for a in np.linspace(a0 + .22, a1 - .22, 3):
            cc = (x, y + math.sin(a) * .172, .347 + math.cos(a) * .172)
            cp.append(solids.lathe("bolt", [(.046, .017), (.0535, .017), (.0545, .015), (.0545, .008), (.052, .007), (.052, 0)], cc, "caliper", 16, angle=30))
        car.pair(solids.join(f"caliper_{ax}", cp), "caliper_{s}" + ax)


def wheels(car):
    out = {}
    for ax, y, t, w in (("f", shell.WHEEL_Y, .830, .265), ("r", -shell.WHEEL_Y, .810, .305)):
        o = wheel("wheel_r" + ax, w)
        o.location = (t, y, .347)
        car.add(o, "wheel_r" + ax)
        l = solids.mirror(o, "wheel_l" + ax)
        l.location = (-t, y, .347)
        car.add(l, "wheel_l" + ax)
    return out


def underbody(car, skin_half):
    line = contour(skin_half, .165)
    # Radhausschalen
    for ax, wy in (("f", shell.WHEEL_Y), ("r", -shell.WHEEL_Y)):
        prof = [(.905, body.ARCH_R + .004), (.86, body.ARCH_R + .008), (.62, body.ARCH_R + .008), (.60, body.ARCH_R - .01), (.60, .05)]
        car.pair(solids.lathe(f"liner_{ax}", prof, (0, wy, .347), "rubber", 28, arc=(math.radians(-122), math.radians(122)), angle=30), "chassis")
    # Unterboden mit Aussparung an den Raedern
    ys = np.linspace(2.26, -1.95, 90)
    o = np.argsort(line[:, 1])
    fx = lambda y: np.interp(y, line[o, 1], line[o, 0])
    rings = []
    for y in ys:
        wx = float(fx(y)) - .030
        for wy in (shell.WHEEL_Y, -shell.WHEEL_Y):
            if abs(y - wy) < body.ARCH_R:
                wx = min(wx, .605)
        rings.append([(-wx, y, .148), (wx, y, .148), (wx, y, .160), (-wx, y, .160)])
    car.add(solids.loft("floor", rings, "plastic", angle=30), "chassis")


def build(car, levels=3):
    s = shell.build(levels)
    P = body.panels(levels, s)
    side_details(car, P, s)
    skin(car, P)
    front_end(car, P, s)
    rear_end(car, P, s)
    carbon_aero(car, P, s)
    wing(car)
    mirrors(car, s)
    wheels(car)
    brakes(car)
    underbody(car, s)
    return P, s
