"""Zerlegt die Aussenhaut in Panels. Jede Oeffnung ist eine Kurve in einer Projektion (Seite, Front, oben)."""
import numpy as np

from . import shell
from .surface import curve, rounded, sdf, spline, smoothstep

GAP = 0.0018                    # halbe Fugenbreite, ergibt 3,6 mm Spaltmass
ARCH_R = 0.380

_c3, _c5 = shell.C[3], shell.C[5]
rail_z = spline([k[0] for k in _c3], [k[2] for k in _c3])
belt_z = spline([k[0] for k in _c5], [k[2] for k in _c5])


def side(s):
    return s.v[:, [1, 2]]


def front(s):
    return s.v[:, [0, 2]]


def plan(s):
    return s.v[:, [1, 0]]


def corner_f(s):
    """Blick schraeg von vorne: um die Fahrzeugecke gewickelte Koordinate."""
    return np.stack([s.v[:, 0] * 0.8 - s.v[:, 1] * 0.6, s.v[:, 2]], 1)


def corner_r(s):
    return np.stack([s.v[:, 0] * 0.8 + s.v[:, 1] * 0.6, s.v[:, 2]], 1)


def smax(a, b, k=0.03):
    h = np.clip(0.5 + 0.5 * (a - b) / k, 0, 1)
    return b + (a - b) * h + k * h * (1 - h)


def limited(field, mask):
    """Feld nur dort gelten lassen, wo mask wahr ist (z. B. nur Vorderseite)."""
    return np.where(mask, field, 1.0)


# ------------------------------------------------------------------ Kurven
def window_curves():
    top = lambda y: rail_z(y) - 0.030
    low = lambda y: belt_z(y) + 0.014
    b0, b1 = -0.545, -0.572                                    # B-Saeule
    ys = np.linspace(0.36, b0, 14)
    fw = [(0.50, float(low(0.50))), (0.475, float(low(0.475)) + 0.030)] + [(y, float(top(y))) for y in ys]
    fw += [(b0, float(low(b0)))] + [(y, float(low(y))) for y in np.linspace(b0, 0.50, 10)[1:-1]]
    ys = np.linspace(b1, -0.97, 8)
    rw = [(y, float(top(y)) - 0.10 * float(smoothstep(-0.62, -1.10, y)) ** 2 * 0.55) for y in ys]
    rw += [(-1.075, 0.992), (-1.105, 0.968), (-1.08, 0.956)] + [(y, float(low(y))) for y in (-0.95, -0.80, -0.68, b1)]
    return rounded(fw, 0.010, 4), rounded(rw, [0.01] + [0.03] * (len(rw) - 2) + [0.01], 4)


def curves():
    k = {}
    k["windscreen"] = rounded([(.822, -.2), (.822, .20), (.812, .45), (.782, .655), (.50, .618), (.185, .566), (.158, .40), (.150, .2), (.150, -.2)],
                              [0, .1, .1, .035, .2, .05, .1, .1, 0])
    k["windscreen_r"] = rounded([(-1.005, -.2), (-1.005, .20), (-1.015, .40), (-1.045, .520), (-1.30, .535), (-1.560, .545), (-1.600, .40), (-1.612, .2), (-1.612, -.2)],
                                [0, .1, .1, .05, .2, .05, .1, .1, 0])
    k["window_f"], k["window_q"] = window_curves()
    k["bonnet"] = rounded([(2.262, -.2), (2.262, .18), (2.240, .36), (2.185, .50), (2.05, .625), (1.88, .700), (1.55, .745), (1.20, .748), (.905, .732), (.880, .40), (.884, .2), (.884, -.2)],
                          [0, .1, .1, .08, .1, .1, .2, .2, .035, .2, .1, 0])
    k["cowl"] = rounded([(.8835, -.2), (.8835, .2), (.8795, .40), (.9045, .732), (.86, .735), (.785, .665), (.812, .45), (.822, .2), (.822, -.2)], [0, .1, .2, .01, .03, .01, .1, .1, 0])
    belt = [(y, float(belt_z(y)) - 0.002) for y in np.linspace(0.70, -0.570, 9)]
    k["door"] = rounded(belt + [(-.606, .74), (-.592, .56), (-.520, .34), (-.390, .258), (.10, .236), (.665, .208), (.742, .300), (.752, .55), (.748, .78)],
                        [.02] + [.05] * 7 + [.012] + [.15, .15, .12, .06, .1, .05, .10, .2, .05])
    k["handle"] = rounded([(-.255, .772), (-.440, .778), (-.450, .752), (-.265, .746)], .011)
    k["fuel"] = rounded([(-1.24, .770), (-1.40, .775), (-1.40, .660), (-1.24, .655)], .030)
    k["headlight"] = rounded([(-.965, .506), (-.86, .560), (-.70, .628), (-.53, .682), (-.350, .690), (-.338, .665), (-.385, .600), (-.55, .556), (-.76, .522), (-.945, .478)],
                             [.008, .1, .1, .08, .012, .015, .05, .08, .1, .012])
    k["grille"] = rounded([(-.2, .578), (.415, .574), (.548, .478), (.395, .345), (.30, .332), (-.2, .332)], [0, .035, .03, .05, .04, 0])
    k["intake"] = rounded([(-.2, .300), (.392, .300), (.575, .185), (.565, .165), (-.2, .165)], [0, .03, .02, .01, 0])
    k["pocket"] = rounded([(.560, .338), (.745, .398), (.862, .440), (.852, .300), (.800, .262), (.640, .222), (.552, .292)], [.012, .1, .015, .05, .04, .03, .03])
    k["vent"] = rounded([(1.060, .640), (.790, .628), (.785, .515), (.960, .512)], [.012, .02, .015, .03])
    k["taillight"] = rounded([(-1.060, .716), (-.97, .752), (-.80, .782), (-.560, .776), (-.458, .748), (-.468, .722), (-.60, .664), (-.74, .656), (-.93, .682), (-1.065, .690)],
                             [.008, .1, .1, .06, .015, .02, .05, .1, .1, .008])
    k["rearband"] = rounded([(-.2, .714), (.60, .714), (.60, .690), (-.2, .690)], 0)
    k["plate"] = rounded([(-.2, .610), (.262, .610), (.290, .582), (.262, .488), (-.2, .488)], [0, .015, .015, .02, 0])
    k["diffuser"] = rounded([(-.2, .420), (.66, .420), (.775, .388), (.880, .245), (.90, .10), (-.2, .10)], [0, .06, .05, .04, 0, 0])
    k["exhaust"] = rounded([(.395, .362), (.735, .362), (.768, .330), (.750, .252), (.720, .240), (.415, .240), (.382, .268), (.380, .335)], .022)
    k["foglight"] = rounded([(-.2, .392), (.030, .392), (.030, .262), (-.2, .262)], 0.004)
    k["rearstrip"] = rounded([(-.2, .472), (.47, .472), (.500, .440), (-.2, .440)], 0)
    k["rearvent"] = rounded([(-.604, .575), (-.570, .560), (-.566, .330), (-.590, .305), (-.606, .34)], .010)
    k["skirt"] = rounded([(1.2, .05), (1.2, .182), (1.05, .182), (-.36, .234), (-.50, .270), (-1.3, .308), (-1.3, .05)], [0, 0, .02, .05, .06, 0, 0])
    return k


# ------------------------------------------------------------------ Zerlegung (rechte Haelfte)
def panels(levels=3, base=None):
    """name -> Surf der rechten Haelfte, noch ohne Kanten."""
    s = base or shell.build(levels)
    k, out = curves(), {}

    def take(name, field_fn, gap=GAP, size=.014):
        nonlocal s
        out[name], s = s.cut(field_fn, gap, size)

    def hole(field_fn):
        nonlocal s
        s = s.cut(field_fn, 0, .02)[1]

    for wy in (shell.WHEEL_Y, -shell.WHEEL_Y):
        hole(lambda q: np.hypot(q.v[:, 1] - wy, q.v[:, 2] - shell.WHEEL_Z) - ARCH_R)
    up = lambda q: (q.v[:, 2] > 0.80) & (q.n[:, 2] > 0.2)
    take("windscreen", lambda q: limited(sdf(k["windscreen"], plan(q)), up(q)), 0.0012)
    take("windscreen_r", lambda q: limited(sdf(k["windscreen_r"], plan(q)), up(q)), 0.0012)
    glassy = lambda q: (q.v[:, 0] > 0.50) & (q.v[:, 2] > 0.80)
    take("window_f", lambda q: limited(sdf(k["window_f"], side(q)), glassy(q)), 0.0012)
    take("window_q", lambda q: limited(sdf(k["window_q"], side(q)), glassy(q)), 0.0012)
    take("bpillar", lambda q: limited(np.maximum(np.abs(q.v[:, 1] + .5585) - .016, sdf(rounded(
        [(-.50, float(rail_z(-.5)) - .032), (-.62, float(rail_z(-.62)) - .032), (-.62, .905), (-.50, .899)], 0), side(q))), glassy(q)), 0.0)
    hoodmask = lambda q: (q.v[:, 2] > 0.50) & (q.n[:, 2] > 0.30) & (q.v[:, 1] > 0.6)
    take("bonnet", lambda q: limited(sdf(k["bonnet"], plan(q)), hoodmask(q)))
    take("cowl", lambda q: limited(sdf(k["cowl"], plan(q)), hoodmask(q)), 0.0)
    take("headlight", lambda q: limited(sdf(k["headlight"], corner_f(q)), q.v[:, 1] > 1.6))
    take("grille", lambda q: limited(sdf(k["grille"], front(q)), q.v[:, 1] > 1.9), 0.0)
    take("intake", lambda q: limited(sdf(k["intake"], front(q)), q.v[:, 1] > 1.9), 0.0)
    take("pocket", lambda q: limited(sdf(k["pocket"], front(q)), q.v[:, 1] > 1.9), 0.0)
    take("taillight", lambda q: limited(sdf(k["taillight"], corner_r(q)), q.v[:, 1] < -1.7))
    take("rearband", lambda q: limited(sdf(k["rearband"], front(q)), q.v[:, 1] < -2.0), 0.0)

    def boot(q):
        x, y, z = q.v.T
        w = spline([.55, .68, .79, .95], [.50, .545, .600, .628])(z)
        return limited(smax(smax(x - w, y + 1.655, .05), .640 - z, .05), y < -1.5)
    take("boot", boot)
    take("plate", lambda q: limited(sdf(k["plate"], front(q)), q.v[:, 1] < -2.0), 0.0)
    take("exhaust", lambda q: limited(sdf(k["exhaust"], front(q)), q.v[:, 1] < -1.95), 0.0)
    take("foglight", lambda q: limited(sdf(k["foglight"], front(q)), q.v[:, 1] < -2.0), 0.0008)
    take("rearstrip", lambda q: limited(sdf(k["rearstrip"], front(q)), q.v[:, 1] < -2.0), 0.0)
    take("rearvent", lambda q: limited(sdf(k["rearvent"], corner_r(q)), q.v[:, 1] < -1.7), 0.0)
    take("diffuser", lambda q: limited(sdf(k["diffuser"], front(q)), q.v[:, 1] < -1.92))
    take("bumper_f", lambda q: limited(1.850 - q.v[:, 1] - 0.10 * smoothstep(.45, .70, q.v[:, 2]) * 0, q.v[:, 2] < 2))
    take("bumper_r", lambda q: smax(q.v[:, 1] + 1.935, q.v[:, 2] - .648, .02))
    take("skirt", lambda q: sdf(k["skirt"], side(q)))
    take("handle", lambda q: limited(sdf(k["handle"], side(q)), q.v[:, 0] > .8), 0.0008)
    take("door", lambda q: limited(sdf(k["door"], side(q)), q.v[:, 0] > .7))
    take("vent", lambda q: limited(sdf(k["vent"], side(q)), q.v[:, 0] > .8), 0.0)
    out["bodyshell"] = s
    return out
