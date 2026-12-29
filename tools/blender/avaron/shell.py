"""Aussenhaut des AVARON GT: Kontrollgitter aus dem Konzeptbild, Subdivision, Feinform.

Halbes Fahrzeug, x >= 0. Laengsstationen laufen von der Nase (Parameter +2.28) zum Heck (-2.27). Jede Spalte
des Gitters ist eine Leitlinie des Autos (Dachkante, Guertellinie, Schulter, Schweller ...).
"""
import numpy as np

from .surface import Surf, bump, smoothstep, spline, subdivide, vertex_normals

WHEEL_Y, WHEEL_Z = 1.4975, 0.347
STATIONS = [2.285, 2.18, 2.05, 1.90, 1.72, 1.50, 1.28, 1.08, 0.93, 0.86, 0.76, 0.60, 0.40, 0.18, -0.05, -0.30,
            -0.56, -0.80, -1.02, -1.25, -1.50, -1.68, -1.86, -2.04, -2.17, -2.27]
# Spalte: [(Parameter, x, z), ...]
C = [
    [(2.285, 0, .608), (2.13, 0, .682), (1.82, 0, .770), (1.58, 0, .822), (1.25, 0, .860), (.93, 0, .878), (.86, 0, .884),
     (.76, 0, .925), (.5, 0, 1.050), (.18, 0, 1.153), (-.05, 0, 1.190), (-.30, 0, 1.208), (-.64, 0, 1.194), (-.97, 0, 1.134),
     (-1.3, 0, 1.052), (-1.57, 0, .982), (-1.79, 0, .926), (-2.0, 0, .874), (-2.17, 0, .840), (-2.27, 0, .835)],
    [(2.285, .17, .606), (2.13, .19, .682), (1.82, .21, .771), (1.58, .22, .823), (1.25, .23, .861), (.93, .24, .877), (.86, .24, .883),
     (.76, .24, .922), (.5, .24, 1.045), (.18, .235, 1.147), (-.05, .235, 1.184), (-.30, .235, 1.202), (-.64, .235, 1.188), (-.97, .23, 1.128),
     (-1.3, .23, 1.046), (-1.57, .23, .977), (-1.79, .23, .922), (-2.0, .23, .871), (-2.17, .23, .838), (-2.27, .22, .833)],
    [(2.285, .34, .599), (2.13, .37, .675), (1.82, .41, .766), (1.58, .42, .818), (1.25, .43, .858), (.93, .45, .873), (.86, .455, .879),
     (.76, .455, .910), (.5, .45, 1.027), (.18, .435, 1.127), (-.05, .43, 1.163), (-.30, .43, 1.181), (-.64, .425, 1.167), (-.97, .42, 1.106),
     (-1.3, .42, 1.025), (-1.57, .42, .960), (-1.79, .43, .910), (-2.0, .43, .863), (-2.17, .43, .833), (-2.27, .42, .828)],
    [(2.285, .49, .588), (2.13, .53, .664), (1.82, .58, .755), (1.58, .61, .806), (1.25, .635, .846), (.93, .68, .862), (.86, .695, .866),
     (.76, .690, .888), (.5, .655, .985), (.18, .612, 1.080), (-.05, .597, 1.117), (-.30, .59, 1.135), (-.64, .585, 1.120), (-.97, .580, 1.062),
     (-1.3, .585, .990), (-1.57, .60, .935), (-1.79, .62, .892), (-2.0, .62, .850), (-2.17, .61, .825), (-2.27, .59, .820)],
    [(2.285, .61, .577), (2.13, .655, .652), (1.82, .72, .743), (1.58, .755, .794), (1.25, .765, .834), (.93, .765, .852), (.86, .765, .855),
     (.76, .755, .867), (.5, .735, .925), (.18, .708, .990), (-.05, .700, 1.010), (-.30, .698, 1.018), (-.64, .698, 1.012), (-.97, .695, .995),
     (-1.3, .700, .958), (-1.57, .715, .922), (-1.79, .735, .884), (-2.0, .735, .843), (-2.17, .72, .817), (-2.27, .69, .810)],
    [(2.285, .70, .567), (2.13, .755, .640), (1.82, .83, .728), (1.58, .855, .780), (1.25, .845, .816), (.93, .825, .838), (.86, .822, .842),
     (.76, .815, .848), (.5, .803, .858), (.18, .800, .868), (-.05, .800, .874), (-.30, .802, .880), (-.64, .806, .893), (-.97, .810, .925),
     (-1.3, .825, .925), (-1.57, .845, .902), (-1.79, .842, .868), (-2.0, .822, .828), (-2.17, .795, .803), (-2.27, .76, .797)],
    [(2.285, .762, .558), (2.13, .825, .622), (1.82, .90, .705), (1.58, .920, .752), (1.25, .905, .785), (.93, .888, .806),
     (.5, .872, .826), (.0, .872, .836), (-.30, .874, .840), (-.64, .884, .846), (-.97, .905, .862),
     (-1.3, .935, .868), (-1.57, .945, .855), (-1.79, .930, .828), (-2.0, .890, .795), (-2.17, .852, .778), (-2.27, .815, .775)],
    [(2.285, .805, .540), (2.13, .870, .590), (1.82, .945, .660), (1.58, .962, .700), (1.25, .947, .735), (.93, .930, .752),
     (.5, .918, .768), (.0, .916, .776), (-.30, .918, .778), (-.64, .924, .782), (-.97, .945, .796),
     (-1.3, .975, .800), (-1.57, .985, .786), (-1.79, .970, .765), (-2.0, .928, .742), (-2.17, .885, .730), (-2.27, .845, .728)],
    [(2.285, .825, .470), (2.13, .890, .505), (1.82, .960, .560), (1.58, .975, .590), (1.25, .958, .615), (.93, .938, .628),
     (.5, .928, .635), (.0, .928, .640), (-.30, .925, .635), (-.64, .918, .630), (-.97, .930, .650),
     (-1.3, .975, .680), (-1.57, .992, .680), (-1.79, .978, .655), (-2.0, .938, .635), (-2.17, .895, .625), (-2.27, .855, .620)],
    [(2.285, .838, .385), (2.13, .900, .400), (1.82, .962, .430), (1.58, .975, .450), (1.25, .960, .460), (.93, .940, .465),
     (.5, .934, .465), (.0, .934, .460), (-.30, .926, .450), (-.64, .902, .445), (-.97, .918, .460),
     (-1.3, .970, .520), (-1.57, .988, .530), (-1.79, .975, .510), (-2.0, .938, .500), (-2.17, .895, .490), (-2.27, .850, .485)],
    [(2.285, .845, .295), (2.13, .902, .300), (1.82, .958, .310), (1.58, .970, .320), (1.25, .958, .320), (.93, .945, .310),
     (.5, .944, .305), (.0, .945, .300), (-.30, .942, .300), (-.64, .936, .305), (-.97, .945, .320),
     (-1.3, .970, .360), (-1.57, .978, .370), (-1.79, .962, .365), (-2.0, .925, .365), (-2.17, .880, .365), (-2.27, .835, .365)],
    [(2.285, .842, .215), (2.13, .895, .215), (1.82, .945, .215), (1.58, .955, .215), (1.25, .945, .210), (.93, .938, .200),
     (.0, .938, .195), (-.64, .938, .200), (-.97, .940, .205), (-1.3, .955, .225), (-1.57, .958, .240), (-1.79, .940, .250),
     (-2.0, .900, .262), (-2.17, .855, .272), (-2.27, .810, .278)],
    [(2.285, .825, .150), (2.13, .875, .150), (1.82, .925, .150), (1.58, .935, .150), (.93, .915, .145), (.0, .912, .140),
     (-.97, .912, .145), (-1.57, .925, .170), (-1.79, .900, .185), (-2.0, .860, .205), (-2.17, .815, .222), (-2.27, .770, .230)],
]
CORNER = 7                       # Spalte, an der Front- und Heckflaeche ansetzen
FRONT_Y = [2.285, 2.318, 2.330, 2.334, 2.326, 2.305]        # Mittellinie der Front je Hoehenstufe
REAR_Y = [-2.27, -2.318, -2.372, -2.392, -2.372, -2.335]


def cage():
    n = len(C)
    cols = [(spline([k[0] for k in c], [k[1] for k in c]), spline([k[0] for k in c], [k[2] for k in c])) for c in C]
    bend = spline([-2.27, -2.17, -2.04, -1.80, 1.50, 1.72, 1.90, 2.05, 2.18, 2.285], [-.105, -.080, -.045, 0, 0, .03, .080, .125, .165, .195])
    verts, index = [], {}

    def add(key, p):
        index[key] = len(verts)
        verts.append(p)

    for s, y in enumerate(STATIONS):
        for c in range(n):
            x, z = float(cols[c][0](y)), float(cols[c][1](y))
            add((s, c), (x, y - float(bend(y)) * (x / 0.86) ** 2.6, z))
    last = len(STATIONS) - 1
    for cap, s, ys in (("f", 0, FRONT_Y), ("r", last, REAR_Y)):
        for lv in range(1, n - CORNER):
            corner = verts[index[(s, CORNER + lv)]]
            for c in range(CORNER):
                fx = verts[index[(s, c)]][0] / verts[index[(s, CORNER)]][0]
                x = corner[0] * fx
                y = ys[lv] + (corner[1] - ys[lv]) * fx ** 3.0
                zc = {"f": [.0, .492, .400, .305, .220, .150], "r": [.0, .700, .585, .455, .345, .265]}[cap][lv]
                add((cap, c, lv), (x, y, zc + (corner[2] - zc) * fx ** 2))
            index[(cap, CORNER, lv)] = index[(s, CORNER + lv)]
        for c in range(CORNER + 1):
            index[(cap, c, 0)] = index[(s, c)]
    faces = [[index[(s, c)], index[(s + 1, c)], index[(s + 1, c + 1)], index[(s, c + 1)]]
             for s in range(last) for c in range(n - 1)]
    for lv in range(n - CORNER - 1):
        for c in range(CORNER):
            faces.append([index[("f", c, lv)], index[("f", c + 1, lv)], index[("f", c + 1, lv + 1)], index[("f", c, lv + 1)]])
            faces.append([index[("r", c, lv)], index[("r", c, lv + 1)], index[("r", c + 1, lv + 1)], index[("r", c + 1, lv)]])
    creases = {}

    def crease(a, b, w):
        creases[(index[a], index[b])] = w

    for s in range(last):
        y = STATIONS[s]
        if -1.3 < y < 0.80:
            crease((s, 3), (s + 1, 3), 0.45)        # Dachkante
            crease((s, 5), (s + 1, 5), 0.75)        # Guertellinie
    for c in range(CORNER):
        crease(("r", c, 0), ("r", c + 1, 0), 0.75)  # Abrisskante am Heck
        crease(("f", c, 0), ("f", c + 1, 0), 0.25)
    return np.array(verts), faces, creases


def mirror_cage(v, f, creases):
    k = len(v)
    seam = np.abs(v[:, 0]) < 1e-9
    m = lambda i: i if seam[i] else i + k
    ff = f + [[m(i) for i in p][::-1] for p in f]
    cr = dict(creases)
    cr.update({(m(a), m(b)): w for (a, b), w in creases.items()})
    vv = np.vstack([v, v * [-1, 1, 1]])
    used = np.zeros(len(vv), bool)
    for p in ff:
        used[p] = True
    r = np.cumsum(used) - 1
    return vv[used], [[int(r[i]) for i in p] for p in ff], {(int(r[a]), int(r[b])): w for (a, b), w in cr.items()}


def seg_dist(p, a, b):
    """Abstand und Laufparameter zu einer 2D-Strecke."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    e = b - a
    t = np.clip(((p - a) @ e) / (e @ e), 0, 1)
    return np.linalg.norm(p - (a + t[:, None] * e), axis=1), t


def sculpt(v, n):
    """Feinform: Radlaeufe, Haubensicken, Tuerkehle, Charakterlinie. Verschiebt entlang der Normalen."""
    x, y, z = np.abs(v[:, 0]), v[:, 1], v[:, 2]
    side = smoothstep(0.55, 0.80, np.abs(n[:, 0]))
    top = smoothstep(0.55, 0.85, n[:, 2])
    d = np.zeros(len(v))
    # ausgestellte Radlaeufe
    for wy, amp in ((WHEEL_Y, 0.012), (-WHEEL_Y, 0.014)):
        r = np.hypot(y - wy, z - WHEEL_Z)
        up = smoothstep(-0.25, 0.05, z - WHEEL_Z)
        d += side * up * amp * bump(r, 0.385, 0.045)
    # Haube: mittlere Kuppel mit klarer Kante, laeuft zum Emblem zusammen
    edge = 0.20 + 0.30 * smoothstep(2.25, 0.95, y)
    hood = top * smoothstep(0.88, 1.05, y) * smoothstep(2.30, 2.05, y)
    d += hood * 0.011 * smoothstep(edge + 0.018, edge - 0.018, x)
    d -= hood * 0.006 * bump(x, edge + 0.045, 0.05)
    # Charakterlinie: vom Scheinwerfer durch die Tuer bis in den hinteren Radlauf
    line = spline([-1.2, -0.6, 0.3, 1.0, 1.9], [0.735, 0.712, 0.700, 0.690, 0.650])(y)
    fade = smoothstep(-1.10, -0.75, y) * smoothstep(1.35, 0.95, y)
    d += side * fade * 0.0045 * (np.exp(-np.abs(z - line) / 0.020))
    # Kehle vor dem Hinterrad (Zuluft-Optik) und Tuerlicht unten
    pq = np.stack([y, z], 1)
    dist, t = seg_dist(pq, (-0.10, 0.335), (-0.98, 0.560))
    d -= side * 0.018 * np.exp(-(dist / 0.110) ** 2) * smoothstep(0.0, 0.85, t)
    dist, t = seg_dist(pq, (0.62, 0.315), (-0.90, 0.330))
    d += side * 0.006 * np.exp(-(dist / 0.035) ** 2) * smoothstep(0, .15, t)
    # leichte Mulde hinter dem Vorderrad fuer die Kiemenoeffnung
    dist, t = seg_dist(pq, (1.02, 0.575), (0.62, 0.590))
    d -= side * 0.010 * np.exp(-(dist / 0.07) ** 2)
    # Heck: Diffusorkante springt unter dem Stossfaenger vor
    tail = smoothstep(-1.98, -2.12, y) * smoothstep(-.15, -.55, n[:, 1])
    d += tail * 0.030 * smoothstep(.432, .408, z)
    # Dach: flache Doppelkuppel
    roof = top * smoothstep(-1.0, -0.75, y) * smoothstep(0.12, -0.1, y)
    d -= roof * 0.006 * bump(x, 0.0, 0.14)
    return v + n * d[:, None]


def build(levels=3):
    v, f, cr = mirror_cage(*cage())
    v, f = subdivide(v, f, levels, cr)
    v = sculpt(v, vertex_normals(v, f))
    n = vertex_normals(v, f)
    # nur die rechte Haelfte weitergeben, Naht exakt auf x = 0
    v[np.abs(v[:, 0]) < 1e-5, 0] = 0.0
    n[v[:, 0] == 0.0, 0] = 0.0
    half = [p for p in f if all(v[i, 0] >= 0 for i in p)]
    return Surf(v, n, half).compact()
