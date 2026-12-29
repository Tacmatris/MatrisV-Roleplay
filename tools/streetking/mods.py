"""Tuningteile. Jede Funktion liefert Geometrie im Fahrzeugraum; das Spiel haengt sie an den angegebenen Bone."""
import math
import numpy as np
from bike import Builder, rounded, W, FK, FU, FN, RAKE, FORK_OFF, FRONT_AXLE
from letters import text
from geom import join, rotmat, spline, closed_spline, Mesh

X = np.array([1.0, 0, 0])


def silencer(K, bone, a, b, prof, mat="chrome", seg=30, maxL=4, cap=True):
    a, b = np.asarray(a, float), np.asarray(b, float)
    l = np.linalg.norm(b - a)
    K.add(bone, mat, K.lathe([(z*l, r) for z, r in prof], a, b - a, seg, lo=8, cap0=cap, cap1=cap), maxL)


# ------------------------------------------------------------------ Auspuff
def exh_reso(K, b):
    K.header(b, .0140, pts=K.HEADER[:-1] + [(.138, 700, .188)])
    p = [W(.138, 705, .188), W(.148, 560, .184), W(.160, 380, .206), W(.166, 215, .250)]
    r = [.0150, .0290, .0440, .0410]
    q = [W(.166, 215, .250), W(.167, 90, .294), W(.168, -20, .334)]
    K.add(b, "exhaust", K.tube(p + q[1:], r + [.030, .0135], 26, 34), 4)
    if K.L <= 1:        # Schweissnaehte
        for z in (.18, .42, .64, .80):
            pp = spline(np.hstack([np.array(p + q[1:]), np.array(r + [.030, .0135])[:, None]]), 100)
            i = int(z*99)
            d = pp[i+1, :3] - pp[i-1, :3]
            K.add(b, "steel", K.torus(pp[i, :3], d, pp[i, 3] + .0002, .0016, 36, 6), 1)
    s0, s1 = W(.168, -10, .330), W(.170, -235, .410)
    silencer(K, b, s0, s1, [(0, .016), (.03, .0245), (.06, .0260), (.90, .0260), (.93, .0275), (.98, .0275), (1.0, .023), (1.0, .013), (.97, .013), (.97, 0)], "alu", 26)
    K.add(b, "black", K.tube([W(.160, 215, .285), W(.150, 206, .300), W(.130, 200, .322)], .005, 8, 8), 2)


def exh_enduro(K, b):
    o, d, fw = K.cyl_frame()
    p = [o + fw*.052 + d*.018, W(.006, 832, .385), W(.030, 850, .345), W(.080, 835, .322), W(.120, 780, .330), W(.152, 700, .356), W(.169, 640, .376)]
    K.add(b, "chrome", K.tube(p, .0140, 18, 34), 3)
    K.add(b, "steel", K.lathe([(-.006, .016), (-.006, .024), (.004, .024), (.004, .016)], p[0], fw, 20), 1)
    a, e = W(.169, 648, .374), W(.205, -205, .500)
    silencer(K, b, a, e, [(0, .015), (.02, .017), (.09, .031), (.12, .0345), (.86, .0345)], "exhaust", 30)
    silencer(K, b, a, e, [(.85, .0350), (.97, .0350), (.99, .031), (1.0, .024), (1.0, .011), (1.02, .011), (1.02, .009), (.99, .009), (.99, 0)], "chrome", 30)
    # gelochtes Hitzeschutzblech
    l = np.linalg.norm(e - a)
    u = (e - a)/l
    F = np.stack([X, np.cross(u, X), u], 1)
    if K.L <= 2:
        n, m = K.n(26, 8), K.n(14, 5)
        A0, A1 = math.radians(-95), math.radians(95)
        o3 = lambda i, j, r: a + u*(l*(.14 + .66*i/n)) + F[:, 0]*(r*math.cos(A0 + (A1-A0)*j/m)) + F[:, 1]*(r*math.sin(A0 + (A1-A0)*j/m))
        rg = [[o3(i, j, .0425) for j in range(m+1)] + [o3(i, j, .0405) for j in range(m, -1, -1)] for i in range(n+1)]
        K.add(b, "black", K.grid(rg, True, True, True), 2)
        for f in (.18, .47, .76):            # Abstandshalter zwischen Daempfer und Blech
            for t in (-1.2, 0, 1.2):
                n_ = F[:, 0]*math.cos(t) + F[:, 1]*math.sin(t)
                K.add(b, "steel", K.cyl(a + u*l*f + n_*.033, a + u*l*f + n_*.0412, .0050, 8), 1)
        if K.L == 0:
            h = []
            for i in range(1, 25):
                for j in range(6):
                    t = A0 + (A1-A0)*(.12 + .76*(j + .5*(i % 2))/5.5)
                    c = a + u*(l*(.14 + .66*(i+.5)/26)) + F[:, 0]*(.0424*math.cos(t)) + F[:, 1]*(.0424*math.sin(t))
                    nrm = F[:, 0]*math.cos(t) + F[:, 1]*math.sin(t)
                    h.append(K.lathe([(0, .0054), (.0008, .0052), (.0008, 0)], c, nrm, 8, lo=8))
            K.add(b, "chrome", h, 0)
    K.add(b, "black", K.tube([W(.182, 60, .480), W(.160, 85, .560), W(.128, 120, .618), W(.092, 124, .632)], .006, 8, 8), 2)
    K.add(b, "black", K.cyl(W(.108, 243, .440), W(.166, 243, .436), .006, 8), 2)


def exh_sport(K, b):
    K.header(b, .0150, "darkalu")
    p = [W(.138, 692, .190), W(.148, 560, .184), W(.166, 420, .198), W(.174, 330, .222)]
    K.add(b, "darkalu", K.tube(p, [.0155, .024, .031, .020], 22, 20), 4)
    a, e = W(.173, 345, .217), W(.188, -40, .364)
    silencer(K, b, a, e, [(0, .017), (.03, .030), (.08, .0400), (.10, .0405), (.12, .0405)], "alu", 28)
    silencer(K, b, a, e, [(.11, .0398), (.88, .0398)], "carbon", 28)
    silencer(K, b, a, e, [(.87, .0405), (.92, .0405), (.985, .031), (1.0, .024), (1.0, .019), (.96, .019), (.96, 0)], "alu", 28)
    K.add(b, "black", K.tube([W(.158, 215, .285), W(.148, 206, .300), W(.130, 200, .322)], .006, 8, 8), 2)


# ------------------------------------------------------------------ Sitzbank
def _seat(K, bone, st, e=3.4, seam=(), mat="seat"):
    a = np.array(st, float)
    m = {0: 40, 1: 22, 2: 12, 3: 7, 4: 4}[K.L]
    ii = np.linspace(0, len(a)-1, m)
    k = K.n(40, 8)
    rings = []
    for i in ii:
        xr, lo, hi, w = (np.interp(i, range(len(a)), a[:, c]) for c in range(4))
        r = []
        for t in np.arange(k)/k*2*math.pi + math.pi/k:
            cx, sz = math.cos(t), math.sin(t)
            z = (lo+hi)/2 + (hi-lo)/2*np.sign(sz)*abs(sz)**(2/e)
            x = w*np.sign(cx)*abs(cx)**(2/e)*(1 - .16*max(0, (z-(lo+hi)/2)/(hi-lo)*2))
            r.append(W(x, xr, z))
        rings.append(r[::-1])
    K.add(bone, mat, K.grid(rings, True, True, True), 4)
    if K.L <= 1:
        for xr in seam:
            lo, hi, w = (np.interp(-xr, -a[:, 0], a[:, c]) for c in (1, 2, 3))
            p = []
            for t in np.linspace(math.radians(5), math.radians(175), 24):
                cx, sz = math.cos(t), math.sin(t)
                z = (lo+hi)/2 + (hi-lo)/2*abs(sz)**(2/e)
                p.append(W(w*np.sign(cx)*abs(cx)**(2/e)*(1 - .16*max(0, (z-(lo+hi)/2)/(hi-lo)*2)), xr, z + .0002))
            K.add(bone, mat, K.tube(p, .0032, 6, smooth=False), 1)


def seat_cafe(K, b):
    _seat(K, b, [(474, .682, .708, .070), (468, .674, .734, .088), (440, .668, .756, .100), (360, .667, .763, .108), (250, .667, .764, .114), (120, .667, .768, .117), (40, .667, .778, .115), (20, .672, .772, .105)],
          seam=(400, 350, 300, 250, 200, 150, 100))
    # Hoecker in Tankfarbe
    st = [(62, .667, .780, .110), (45, .666, .832, .1175), (15, .666, .852, .1195), (-40, .667, .856, .1180), (-110, .670, .846, .1090), (-180, .680, .824, .0900), (-228, .694, .796, .0650), (-250, .710, .772, .0350)]
    a = np.array(st, float)
    m = {0: 30, 1: 16, 2: 9, 3: 5, 4: 4}[K.L]
    k = K.n(40, 8)
    fine = spline(np.hstack([a[:, :1]/1000, a[:, 1:]]), 200)
    rings = []
    for i in np.linspace(0, len(fine)-1, m).astype(int):
        xr, lo, hi, w = fine[i]
        r = []
        for t in np.arange(k)/k*2*math.pi + math.pi/k:
            cx, sz = math.cos(t), math.sin(t)
            e = 2.7
            r.append(W(w*np.sign(cx)*abs(cx)**(2/e), xr*1000, (lo+hi)/2 + (hi-lo)/2*np.sign(sz)*abs(sz)**(2/e)))
        rings.append(r[::-1])
    K.add(b, "paint", K.grid(rings, True, True, True), 4)
    K.add(b, "black", K.box(W(0, 200, .667), (.180, .480, .010), bev=.003), 2)
    for s in (-1, 1):
        K.bolt(W(.1185*s, 15, .757), (s, 0, 0), .006, .004, bone=b)


def seat_enduro(K, b):
    _seat(K, b, [(560, .800, .812, .040), (545, .782, .826, .062), (505, .750, .823, .080), (474, .684, .806, .094), (430, .669, .782, .104), (370, .667, .7675, .111), (300, .667, .7655, .115), (200, .667, .7660, .117), (90, .667, .7700, .119),
                  (-10, .667, .7800, .118), (-100, .668, .7920, .115), (-165, .674, .7960, .108), (-205, .684, .7900, .096), (-218, .706, .770, .076)], e=3.0,
          seam=[int(q) for q in np.linspace(400, -140, 15)])
    K.add(b, "black", K.box(W(0, 130, .667), (.190, .620, .010), bev=.003), 2)


def seat_original(K, b):
    K.seat_s51(b)


# ------------------------------------------------------------------ Kotfluegel vorne
def fender_enduro(K, b):
    c = W(0, 1195, .335)
    K.fender(b, "paint2", c, .322, 28, 158, w=.044, drop=.024, seg=40, flap=False, crown=.018)
    for s in (-1, 1):                        # Streben von der unteren Gabelbruecke
        K.add(b, "steel", K.tube([FK(.030*s, .524, .004), FK(.030*s, .440, .004), W(.030*s, 1062, .634)], .0060, 8, 6), 2)
    K.add(b, "steel", K.box(FK(0, .512, .002), (.076, .030, .012), rotmat((1, 0, 0), RAKE), bev=.002), 1)


def fender_short(K, b):
    K.fender(b, "paint2", FRONT_AXLE, .300, 78, 168, w=.050, drop=.022, seg=30, flap=False)
    for s in (-1, 1):
        K.add(b, "steel", K.tube([FK(.070*s, .182, -.010), W(.054*s, 1118, .530), W(.044*s, 1150, .570)], .0045, 8, 6, flat=.6), 2)


def fender_kralle(K, b):
    """Serienschutzblech mit gruener Kralle (zweite Fotovariante)."""
    K.front_fender(b, stickers="kralle")


def fender_clean(K, b):
    K.front_fender(b, stickers=None)


# ------------------------------------------------------------------ Heck
def rear_rack(K, b):
    K.rack(b)


def rear_topcase(K, b):
    K.rack(b)
    o = rounded([(-260, .668), (-538, .668), (-558, .720), (-542, .860), (-280, .860), (-258, .800)], 22, K.n(6, 1))
    to = lambda xx, s=1: (lambda a, h, x: W(x, a, h))
    K.add(b, "plastic", K.plate(o*[.001, 1], -.150, .150, .006, lambda a, h, x: W(x, a*1000, h)), 4)
    lid = rounded([(-254, .792), (-562, .792), (-566, .830), (-544, .872), (-280, .872), (-252, .840)], 20, K.n(6, 1))
    K.add(b, "paint", K.plate(lid*[.001, 1], -.156, .156, .008, lambda a, h, x: W(x, a*1000, h)), 3)
    K.add(b, "chrome", K.box(W(0, -566, .790), (.050, .010, .036), bev=.003), 1)
    for s in (-1, 1):
        K.add(b, "reflector_red", K.box(W(.100*s, -559, .745), (.060, .006, .022), bev=.002), 1)
        for xr in (-300, -365):            # Fuesse sitzen auf den Querstreben des Traegers
            K.add(b, "steel", K.cyl(W(.060*s, xr, .643), W(.060*s, xr, .672), .010, 10), 2)


# ------------------------------------------------------------------ Lenker
def bar_enduro(K, b):
    K.handlebar(b, mat="darkalu")
    K.add(b, "darkalu", K.tube([W(-.142, 896, .988), W(-.06, 903, .990), W(.06, 903, .990), W(.142, 896, .988)], .0065, 10, 10), 3)
    K.add(b, "paint", K.lathe([(0, .012), (.004, .0165), (.146, .0165), (.150, .012)], W(-.075, 903, .990), X, 18, cap0=True, cap1=True), 2)
    for s in (-1, 1):
        o = rounded(np.array([(.205, 1.033), (.300, 1.045), (.385, 1.025), (.400, .977), (.380, .922), (.300, .905), (.215, .927), (.196, .977)])*[1, 1], .02, K.n(4, 1))
        q = lambda x, h: W(x*s, 905 - 900*(x-.28)**2*3.0 - (max(0, x-.33)*1200), h)
        cen = o.mean(0)
        fr = [[q(*(cen + (p-cen)*f)) + np.array([0, .008*(1-f**2) + .010, 0]) for p in o] for f in (1.0, .75, .5, .25, .04)]
        bk = [[g - np.array([0, .0095, 0]) for g in r] for r in fr[::-1]]
        K.add(b, "plastic", K.grid(bk + fr, True, True, True), 3)
        K.add(b, "darkalu", K.tube([W(.372*s, 757, .987), W(.392*s, 775, .985), W(.388*s, 818, .981), W(.360*s, 868, .977)], .006, 8, 12), 2)
        K.add(b, "darkalu", K.tube([W(.175*s, 878, 1.002), W(.205*s, 908, .990), W(.230*s, 904, .985)], .006, 8, 8), 2)


# ------------------------------------------------------------------ Scheinwerfer
def light_enduro(K, b):
    c = np.array([(-.052, -.128), (.052, -.128), (.094, -.060), (.108, .040), (.086, .112), (-.086, .112), (-.108, .040), (-.094, -.060)])
    o = rounded(c, .024, K.n(5, 1))
    if len(o) < 8:
        o = c
    R = rotmat((1, 0, 0), math.radians(12))
    P = lambda p, y: W(0, 1130, .808) + R @ np.array([p[0], y, p[1]])
    lv = [(1.0, -.030), (1.02, -.012), (1.0, 0.0), (.96, .012), (.80, .024)]
    rg = [[P(p*f, y - .30*abs(p[0]*f)**1.5) for p in o] for f, y in lv]
    K.add(b, "paint", K.grid(rg, True, True, True), 4)
    d = R @ np.array([0, 1.0, 0])
    q = P((0, -.012), .016)
    K.add(b, "plastic", K.lathe([(-.010, .066), (.016, .066), (.019, .063), (.017, .058), (.010, .0565)], q, d, 36, lo=8), 3)
    K.lens(b, q + d*.012, d, .0590, .010)
    K.reflector(b, q + d*.006, d, .82)
    K.add(b, "decal", K.plate(np.array([(-.045, .066), (.045, .066), (.045, .096), (-.045, .096)]), .0120, .0235, 0, lambda x, z, y: P((x, z), y)), 1, tag="s51")
    for s in (-1, 1):
        K.add(b, "rubber", K.cyl(FK(.073*s, .572, 0), FK(.073*s, .598, 0), .0195, 18, .002), 2)      # Schelle am Standrohr
        K.add(b, "steel", K.tube([FK(.088*s, .585, 0), np.array([.096*s, .465, .318]), np.array([.097*s, .516, .316])], .0060, 8, 8, flat=.6), 2)


def light_led(K, b):
    c, d = W(0, 1108, .800), np.array([0, 1, -.02])
    K.add(b, "darkalu", K.lathe([(-.070, .020), (-.066, .044), (-.040, .066), (-.004, .0760), (.012, .0760), (.018, .0735), (.016, .0690), (.004, .0670)], c, d, 44, lo=8, cap0=True), 4)
    K.lens(b, c + d*.006, d, .0680, .006, cell=(.75, .75))
    if K.L <= 1:
        for i in range(12):
            t = i/12*2*math.pi
            e = c + d*(-.030) + np.array([math.cos(t)*.066, 0, math.sin(t)*.066])
            K.add(b, "darkalu", K.box(e, (.004, .050, .010), rotmat((0, 1, 0), -t), bev=0), 1)
    for s in (-1, 1):
        K.bolt(W(.076*s, 1080, .800), (s, 0, 0), .007, .006, bone=b)


# ------------------------------------------------------------------ Spiegel, Motor, Verkleidung
def mirror_dual(K, b):
    for s in (-1, 1):
        K.mirror_round(b, s, "chrome", .170)


def cyl_black(K, b):
    K.cylinder(b, 9, .134, .130, .088, .060, "darkalu", "alu")


def cyl_race(K, b):
    K.cylinder(b, 10, .150, .146, .092, .062, "alu", "paint")


def intake_cone(K, b):
    """Steht senkrecht zwischen Vergaser und Batteriekasten; ein Kruemmer fuehrt vom Vergaser nach oben."""
    a, d = W(0, 597, .482), np.array([0, -.05, 1.0])
    d = d/np.linalg.norm(d)
    K.add(b, "rubber", K.cyl(W(0, 624, .4525), W(0, 598, .4525), .0215, 20), 2)
    m = [(math.sin(t)*.0240, math.cos(t)*.0240) for t in np.linspace(-math.pi/2, math.pi/2, K.n(12, 4)+1)]
    K.add(b, "rubber", K.lathe([(z, max(r, 0)) for z, r in m], W(0, 599, .4560), d, 20), 2)
    K.add(b, "rubber", K.lathe([(-.020, .0215), (-.004, .0215), (-.004, .0285), (.003, .0285), (.003, 0)], a, d, 20), 2)
    n = 22
    if K.L <= 1:
        rg = []
        for z, r in ((.000, .0265), (.004, .0275), (.068, .0225), (.071, .0210)):
            t = np.arange(n*2)/(n*2)*2*math.pi
            q = r*(1 - .08*(np.arange(n*2) % 2))
            rg.append(a + d*z + (q*np.cos(t))[:, None]*X + (q*np.sin(t))[:, None]*np.cross(d, X))
        K.add(b, "reflector_red", K.grid(rg, True, True, True), 1)
    else:
        K.add(b, "reflector_red", K.lathe([(0, .0265), (.071, .0215)], a, d, 14, cap0=True, cap1=True), 3)
    K.add(b, "chrome", K.lathe([(.068, .0228), (.076, .0224), (.080, .0190), (.080, 0)], a, d, 24, cap0=True), 2)


def cover_number(K, b):
    """Ovale Startnummerntafeln, auf die gewoelbten Seitendeckel gelegt."""
    for s in (-1, 1):
        f = K.cover(s, b, "paint2", "", stickers=False)(.452, .522)
        t = np.arange(K.n(44, 10))/K.n(44, 10)*2*math.pi
        o = np.stack([np.cos(t), np.sin(t)], 1)*[.078, .062]
        K.add(b, "plastic", K.patch(o*1.06, f, step=.012), 2)
        K.add(b, "plate_white", K.patch(o, K.lifted(f, .0008), step=.012), 3)
        if K.L <= 2:
            K.add(b, "plastic", text("51", .070, K.lifted(f, .0012), w=.088, depth=.0010, res=(4, 2, 1)[K.L]), 2)


def crashbar(K, b):
    for s in (-1, 1):
        K.add(b, "chrome", K.tube([W(.040*s, 772, .600), W(.095*s, 800, .602), W(.205*s, 858, .580), W(.262*s, 866, .500), W(.262*s, 845, .400), W(.215*s, 806, .258), W(.128*s, 745, .160), W(.050*s, 690, .172)], .0115, 14, 40), 4)
        K.add(b, "chrome", K.cyl(W(.213*s, 804, .256), W(.263*s, 852, .430), .0060, 10), 2)
        K.add(b, "rubber", K.lathe([(0, .012), (.004, .0155), (.082, .0155), (.086, .012)], W(.264*s, 851, .420), (0, .15, 1), 14, cap0=True, cap1=True), 2)
        d = W(.036*s, 860, .682) - W(.040*s, 640, .488)      # Schelle am Rahmenunterzug
        c = W(.040*s, 640, .488) + d*.6
        K.add(b, "steel", K.cyl(c - d*.055, c + d*.055, .0125, 16, .002), 2)
    K.add(b, "steel", K.box(W(0, 688, .176), (.110, .034, .018), bev=.003), 2)


def cover_clean(K, b):
    for s in (-1, 1):
        K.cover(s, b, stickers=False)


def nothing(K, b):
    pass


# Name: (Slot, Funktion, ersetzte Serien-Bones, Bone zum Anhaengen, Label deutsch, Label englisch)
MODS = {
    "exh_a": ("VMT_EXHAUST", exh_reso, ["misc_a"], "chassis", "Resonanzauspuff Chrom", "Chrome Expansion Chamber"),
    "exh_b": ("VMT_EXHAUST", exh_enduro, ["misc_a"], "chassis", "Enduro-Auspuff hochgelegt", "High Enduro Exhaust"),
    "exh_c": ("VMT_EXHAUST", exh_sport, ["misc_a"], "chassis", "Sportauspuff Carbon", "Carbon Sport Exhaust"),
    "seat_a": ("VMT_ROOF", seat_cafe, ["misc_b"], "chassis", "Höckersitzbank Cafe Racer", "Cafe Racer Seat"),
    "seat_b": ("VMT_ROOF", seat_enduro, ["misc_b"], "chassis", "Enduro-Sitzbank", "Enduro Seat"),
    "seat_c": ("VMT_ROOF", seat_original, ["misc_b"], "chassis", "Originalsitzbank S51 mit Halteriemen", "Stock S51 Seat with Strap"),
    "ff_a": ("VMT_BUMPER_F", fender_enduro, ["misc_g"], "forks_u", "Enduro-Kotflügel hoch", "High Enduro Fender"),
    "ff_b": ("VMT_BUMPER_F", fender_short, ["misc_g"], "forks_l", "Kotflügel gekürzt", "Shortened Fender"),
    "ff_c": ("VMT_BUMPER_F", nothing, ["misc_g", "misc_k"], "chassis", "Ohne Schutzbleche (vorne und hinten)", "No Fenders (Front and Rear)"),
    "ff_d": ("VMT_BUMPER_F", nothing, ["misc_g"], "chassis", "Ohne Schutzblech vorne", "No Front Fender"),
    "ff_e": ("VMT_BUMPER_F", fender_kralle, ["misc_g"], "forks_l", "Aufkleber grüne Kralle", "Green Claw Stickers"),
    "ff_f": ("VMT_BUMPER_F", fender_clean, ["misc_g"], "forks_l", "Ohne Aufkleber", "No Stickers"),
    "rear_a": ("VMT_BUMPER_R", rear_rack, [], "chassis", "Gepäckträger mit Haltebügel", "Rack with Grab Rail"),
    "rear_b": ("VMT_BUMPER_R", rear_topcase, [], "chassis", "Gepäckträger mit Topcase", "Rack with Top Case"),
    "rear_c": ("VMT_BUMPER_R", nothing, ["misc_k"], "chassis", "Ohne Schutzblech hinten", "No Rear Fender"),
    "bar_a": ("VMT_WING_R", bar_enduro, ["misc_d"], "handlebars", "Enduro-Lenker mit Handschutz", "Enduro Bar with Handguards"),
    "lamp_a": ("VMT_GRILL", light_enduro, ["misc_f"], "forks_u", "Enduro-Lampenmaske", "Enduro Headlight Mask"),
    "lamp_b": ("VMT_GRILL", light_led, ["misc_f"], "forks_u", "LED-Scheinwerfer", "LED Headlight"),
    "mir_a": ("VMT_WING_L", nothing, ["misc_e"], "handlebars", "Ohne Spiegel", "No Mirrors"),
    "mir_b": ("VMT_WING_L", mirror_dual, ["misc_e"], "handlebars", "Zwei Chromspiegel", "Dual Chrome Mirrors"),
    "cyl_a": ("VMT_BONNET", cyl_black, ["misc_j"], "chassis", "60-ccm-Zylinder schwarz", "60cc Black Cylinder"),
    "cyl_b": ("VMT_BONNET", cyl_race, ["misc_j"], "chassis", "70-ccm-Rennzylinder", "70cc Race Cylinder"),
    "air_a": ("VMT_SPOILER", intake_cone, ["misc_i"], "chassis", "Offener Sportluftfilter", "Cone Air Filter"),
    "cov_a": ("VMT_SKIRT", cover_number, ["misc_h"], "chassis", "Startnummern-Deckel", "Race Number Covers"),
    "cov_c": ("VMT_SKIRT", cover_clean, ["misc_h"], "chassis", "Seitendeckel ohne Aufkleber", "Clean Side Covers"),
    "cov_b": ("VMT_SKIRT", nothing, ["misc_h"], "chassis", "Ohne Seitendeckel", "No Side Covers"),
    "bar_c": ("VMT_CHASSIS", crashbar, [], "chassis", "Sturzbügel Chrom", "Chrome Crash Bars"),
}


# Austrittspunkt der Auspuffgase bei den Tuning-Anlagen
TAIL = {"exh_a": W(.170, -240, .412), "exh_b": W(.206, -230, .504), "exh_c": W(.188, -45, .366)}


def build(name, L):
    slot, fn, drop, bone, *_ = MODS[name]
    K = Builder(L)
    fn(K, bone)
    return drop, K.parts
