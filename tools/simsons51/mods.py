"""Tuningteile. Jede Funktion liefert Geometrie im Fahrzeugraum; das Spiel haengt sie an den angegebenen Bone."""
import math
import numpy as np
from bike import Builder, rounded, W, FK, FU, FN, RAKE, FORK_OFF, FRONT_AXLE
from geom import join, rotmat, spline, closed_spline, Mesh

X = np.array([1.0, 0, 0])


def silencer(K, bone, a, b, prof, mat="chrome", seg=30, maxL=4, cap=True):
    a, b = np.asarray(a, float), np.asarray(b, float)
    l = np.linalg.norm(b - a)
    K.add(bone, mat, K.lathe([(z*l, r) for z, r in prof], a, b - a, seg, lo=8, cap0=cap, cap1=cap), maxL)


# ------------------------------------------------------------------ Auspuff
def exh_reso(K, b):
    K.header(b, .0140, pts=K.HEADER[:-1] + [(.138, 700, .188)])
    p = [W(.138, 705, .188), W(.146, 560, .186), W(.152, 380, .222), W(.152, 180, .286)]
    r = [.0150, .0300, .0455, .0460]
    q = [W(.152, 180, .286), W(.151, 60, .322), W(.150, -20, .345)]
    K.add(b, "exhaust", K.tube(p + q[1:], r + [.030, .0135], 26, 34), 4)
    if K.L <= 1:        # Schweissnaehte
        for z in (.18, .42, .64, .80):
            pp = spline(np.hstack([np.array(p + q[1:]), np.array(r + [.030, .0135])[:, None]]), 100)
            i = int(z*99)
            d = pp[i+1, :3] - pp[i-1, :3]
            K.add(b, "steel", K.torus(pp[i, :3], d, pp[i, 3] + .0002, .0016, 36, 6), 1)
    s0, s1 = W(.150, -10, .342), W(.153, -235, .412)
    silencer(K, b, s0, s1, [(0, .016), (.03, .0245), (.06, .0260), (.90, .0260), (.93, .0275), (.98, .0275), (1.0, .023), (1.0, .013), (.97, .013), (.97, 0)], "alu", 26)
    K.add(b, "black", K.tube([W(.150, 90, .345), W(.135, 120, .400), W(.118, 163, .590)], .005, 8, 8), 2)


def exh_enduro(K, b):
    o, d, fw = K.cyl_frame()
    p = [o + fw*.052 + d*.018, W(.006, 832, .385), W(.030, 850, .345), W(.078, 835, .322), W(.112, 780, .330), W(.130, 700, .358), W(.140, 640, .378)]
    K.add(b, "chrome", K.tube(p, .0140, 18, 34), 3)
    K.add(b, "steel", K.lathe([(-.006, .016), (-.006, .024), (.004, .024), (.004, .016)], p[0], fw, 20), 1)
    a, e = W(.142, 648, .374), W(.152, -205, .500)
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
        if K.L == 0:
            h = []
            for i in range(1, 25):
                for j in range(6):
                    t = A0 + (A1-A0)*(.12 + .76*(j + .5*(i % 2))/5.5)
                    c = a + u*(l*(.14 + .66*(i+.5)/26)) + F[:, 0]*(.0424*math.cos(t)) + F[:, 1]*(.0424*math.sin(t))
                    nrm = F[:, 0]*math.cos(t) + F[:, 1]*math.sin(t)
                    h.append(K.lathe([(0, .0054), (.0008, .0052), (.0008, 0)], c, nrm, 8, lo=8))
            K.add(b, "chrome", h, 0)
    K.add(b, "black", K.tube([W(.150, -20, .505), W(.135, 40, .560), W(.112, 120, .620)], .006, 8, 6), 2)
    K.add(b, "black", K.tube([a + u*.32 + [-.030, 0, .015], W(.108, 330, .505), W(.085, 330, .560)], .006, 8, 6), 2)


def exh_sport(K, b):
    K.header(b, .0150, "darkalu")
    p = [W(.138, 692, .190), W(.144, 560, .188), W(.150, 420, .206), W(.152, 330, .228)]
    K.add(b, "darkalu", K.tube(p, [.0155, .024, .031, .020], 22, 20), 4)
    a, e = W(.152, 345, .224), W(.166, -40, .372)
    silencer(K, b, a, e, [(0, .017), (.03, .030), (.08, .0400), (.10, .0405), (.12, .0405)], "alu", 28)
    silencer(K, b, a, e, [(.11, .0398), (.88, .0398)], "carbon", 28)
    silencer(K, b, a, e, [(.87, .0405), (.92, .0405), (.985, .031), (1.0, .024), (1.0, .019), (.96, .019), (.96, 0)], "alu", 28)
    K.add(b, "black", K.tube([W(.150, 130, .345), W(.132, 175, .430), W(.116, 170, .590)], .005, 8, 8), 2)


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
    _seat(K, b, [(474, .662, .705, .070), (468, .652, .735, .088), (440, .644, .762, .100), (360, .642, .772, .108), (250, .642, .776, .114), (120, .642, .782, .117), (40, .644, .790, .115), (20, .655, .785, .105)],
          seam=(400, 350, 300, 250, 200, 150, 100))
    # Hoecker in Tankfarbe
    st = [(62, .642, .790, .110), (45, .641, .842, .1175), (15, .641, .862, .1195), (-40, .642, .866, .1180), (-110, .648, .856, .1090), (-180, .662, .832, .0900), (-228, .684, .802, .0650), (-250, .705, .776, .0350)]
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
    K.add(b, "black", K.box(W(0, 200, .640), (.180, .480, .012), bev=.003), 2)
    for s in (-1, 1):
        K.bolt(W(.1185*s, 0, .690), (s, 0, 0), .006, .004, bone=b)


def seat_enduro(K, b):
    _seat(K, b, [(560, .800, .812, .040), (545, .780, .826, .062), (500, .745, .826, .080), (470, .660, .820, .092), (420, .645, .815, .102), (330, .643, .806, .110), (220, .643, .806, .116), (80, .643, .812, .119),
                  (-60, .643, .820, .118), (-160, .645, .826, .112), (-205, .655, .822, .102), (-218, .690, .800, .080)], e=3.0,
          seam=[int(q) for q in np.linspace(400, -140, 15)])
    K.add(b, "black", K.box(W(0, 130, .640), (.190, .620, .012), bev=.003), 2)


# ------------------------------------------------------------------ Kotfluegel vorne
def fender_enduro(K, b):
    c = W(0, 1195, .335)
    K.fender(b, "plastic", c, .358, 28, 158, w=.066, drop=.026, seg=40, flap=False, crown=.018)
    for s in (-1, 1):
        K.add(b, "steel", K.box(FK(.040*s, .508, -.010), (.016, .050, .020), rotmat((1, 0, 0), RAKE), bev=.002), 1)


def fender_short(K, b):
    K.fender(b, "paint", FRONT_AXLE, .300, 78, 168, w=.050, drop=.022, seg=30, flap=False)
    for s in (-1, 1):
        K.add(b, "steel", K.tube([FK(.070*s, .182, -.010), W(.054*s, 1118, .530), W(.044*s, 1150, .570)], .0045, 8, 6, flat=.6), 2)


# ------------------------------------------------------------------ Heck
def rear_topcase(K, b):
    K.rack(b)
    o = rounded([(-242, .668), (-520, .668), (-540, .720), (-524, .860), (-262, .860), (-240, .800)], 22, K.n(6, 1))
    to = lambda xx, s=1: (lambda a, h, x: W(x, a, h))
    K.add(b, "plastic", K.plate(o*[.001, 1], -.150, .150, .006, lambda a, h, x: W(x, a*1000, h)), 4)
    lid = rounded([(-236, .792), (-544, .792), (-548, .830), (-526, .872), (-262, .872), (-234, .840)], 20, K.n(6, 1))
    K.add(b, "paint", K.plate(lid*[.001, 1], -.156, .156, .008, lambda a, h, x: W(x, a*1000, h)), 3)
    K.add(b, "chrome", K.box(W(0, -548, .790), (.050, .010, .036), bev=.003), 1)
    for s in (-1, 1):
        K.add(b, "reflector_red", K.box(W(.100*s, -541, .745), (.060, .006, .022), bev=.002), 1)
        K.add(b, "steel", K.cyl(W(.060*s, -330, .650), W(.060*s, -330, .672), .010, 10), 1)


# ------------------------------------------------------------------ Lenker
def bar_enduro(K, b):
    K.handlebar(b, mat="darkalu")
    K.add(b, "darkalu", K.tube([W(-.150, 889, 1.000), W(-.06, 893, 1.004), W(.06, 893, 1.004), W(.150, 889, 1.000)], .0065, 10, 10), 3)
    K.add(b, "paint", K.lathe([(0, .012), (.004, .0165), (.146, .0165), (.150, .012)], W(-.075, 893, 1.004), X, 18, cap0=True, cap1=True), 2)
    for s in (-1, 1):
        o = rounded(np.array([(.205, 1.066), (.300, 1.078), (.385, 1.058), (.400, 1.010), (.380, .955), (.300, .938), (.215, .960), (.196, 1.010)])*[1, 1], .02, K.n(4, 1))
        q = lambda x, h: W(x*s, 905 - 900*(x-.28)**2*3.0 - (max(0, x-.33)*1200), h)
        cen = o.mean(0)
        fr = [[q(*(cen + (p-cen)*f)) + np.array([0, .008*(1-f**2) + .010, 0]) for p in o] for f in (1.0, .75, .5, .25, .04)]
        bk = [[g - np.array([0, .0095, 0]) for g in r] for r in fr[::-1]]
        K.add(b, "plastic", K.grid(bk + fr, True, True, True), 3)
        K.add(b, "darkalu", K.tube([W(.372*s, 750, 1.020), W(.392*s, 770, 1.018), W(.386*s, 815, 1.014), W(.360*s, 868, 1.010)], .006, 8, 12), 2)
        K.add(b, "darkalu", K.tube([W(.175*s, 875, 1.022), W(.205*s, 905, 1.020), W(.230*s, 902, 1.018)], .006, 8, 8), 2)


# ------------------------------------------------------------------ Scheinwerfer
def light_enduro(K, b):
    c = np.array([(-.052, -.128), (.052, -.128), (.094, -.060), (.108, .040), (.086, .112), (-.086, .112), (-.108, .040), (-.094, -.060)])
    o = rounded(c, .024, K.n(5, 1))
    if len(o) < 8:
        o = c
    R = rotmat((1, 0, 0), math.radians(12))
    P = lambda p, y: W(0, 1112, .806) + R @ np.array([p[0], y, p[1]])
    lv = [(1.0, -.070), (1.02, -.030), (1.0, 0.0), (.96, .012), (.80, .024)]
    rg = [[P(p*f, y - .30*abs(p[0]*f)**1.5) for p in o] for f, y in lv]
    K.add(b, "paint", K.grid(rg, True, True, True), 4)
    d = R @ np.array([0, 1.0, 0])
    q = P((0, -.012), .016)
    K.add(b, "plastic", K.lathe([(-.010, .066), (.016, .066), (.019, .063), (.017, .058), (.010, .0565)], q, d, 36, lo=8), 3)
    K.lens(b, q + d*.012, d, .0590, .010)
    K.reflector(b, q + d*.006, d, .82)
    K.add(b, "decal", K.plate(np.array([(-.045, .066), (.045, .066), (.045, .096), (-.045, .096)]), .0225, .0235, 0, lambda x, z, y: P((x, z), y)), 1, tag="s51")
    for s in (-1, 1):
        K.add(b, "rubber", K.box(FK(.073*s, .60, .012), (.034, .030, .014), rotmat((1, 0, 0), RAKE), bev=.003), 1)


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
        K.mirror_round(b, s, "chrome", .165)


def cyl_black(K, b):
    K.cylinder(b, 9, .134, .130, .088, .060, "darkalu", "alu")


def cyl_race(K, b):
    K.cylinder(b, 10, .150, .146, .092, .062, "alu", "paint")


def intake_cone(K, b):
    a, d = W(0, 616, .455), np.array([0, -1, .32])
    d = d/np.linalg.norm(d)
    K.add(b, "rubber", K.lathe([(-.006, .0225), (.018, .0235), (.020, .031), (.028, .032)], a, d, 24, cap0=True), 2)
    n = 24
    if K.L <= 1:
        rg = []
        for z, r in ((.026, .0315), (.030, .0325), (.080, .0270), (.083, .0255)):
            t = np.arange(n*2)/(n*2)*2*math.pi
            q = r*(1 - .07*(np.arange(n*2) % 2))
            rg.append(a + d*z + (q*np.cos(t))[:, None]*X + (q*np.sin(t))[:, None]*np.cross(d, X))
        K.add(b, "reflector_red", K.grid(rg, True, True, True), 1)
    else:
        K.add(b, "reflector_red", K.lathe([(.026, .031), (.083, .026)], a, d, 14, cap0=True, cap1=True), 3)
    K.add(b, "chrome", K.lathe([(.080, .0272), (.088, .0268), (.092, .023), (.092, 0)], a, d, 24, cap0=True), 2)


def cover_number(K, b):
    """Ovale Startnummerntafeln auf den Seitendeckeln."""
    for s in (-1, 1):
        K.cover(s, b, "paint", "")
        t = np.arange(K.n(40, 10))/K.n(40, 10)*2*math.pi
        o = np.stack([.098*np.cos(t), .074*np.sin(t)], 1)
        cx, cz, x0 = .447, .492, .1340
        P = lambda p, x: W(s*(x - 1.2*p[0]**2 - 1.2*p[1]**2), (cx + p[0])*1000, cz + p[1])
        K.add(b, "plate_white", K.grid([[P(p, x0 - .010) for p in o], [P(p, x0) for p in o], [P(p*.94, x0 + .002) for p in o], [P(p*.5, x0 + .002) for p in o]], True, True, True), 3)
        # Ziffern "51"
        if K.L <= 2:
            st = {"5": [(.030, .050), (-.022, .050), (-.026, .006), (.012, .010), (.030, -.012), (.020, -.040), (-.010, -.050), (-.030, -.040)],
                  "1": [(-.020, .030), (.006, .050), (.006, -.050)]}
            for ch, off in (("5", -.036), ("1", .036)):
                w = s         # Blickrichtung: Ziffern von aussen lesbar
                pts = [P(np.array([w*(p[0]*.9 + off), p[1]*.92]), x0 + .0025) for p in st[ch]]
                K.add(b, "plastic", K.tube(pts, .0062, 6, 16, smooth=False if ch == "1" else True, flat=1), 2)


def crashbar(K, b):
    for s in (-1, 1):
        K.add(b, "chrome", K.tube([W(.030*s, 890, .672), W(.090*s, 905, .660), W(.205*s, 890, .610), W(.262*s, 868, .500), W(.262*s, 845, .400), W(.215*s, 800, .270), W(.120*s, 740, .196), W(.050*s, 690, .190)], .0115, 14, 40), 4)
        K.add(b, "chrome", K.cyl(W(.215*s, 802, .272), W(.263*s, 852, .430), .0060, 10), 2)
        K.add(b, "rubber", K.lathe([(0, .012), (.004, .0155), (.082, .0155), (.086, .012)], W(.264*s, 851, .420), (0, .15, 1), 14, cap0=True, cap1=True), 2)
    K.add(b, "steel", K.box(W(0, 888, .674), (.075, .030, .030), bev=.004), 2)
    K.add(b, "steel", K.box(W(0, 688, .192), (.110, .034, .014), bev=.003), 2)


def nothing(K, b):
    pass


# Name: (Slot, Funktion, ersetzte Serien-Bones, Bone zum Anhaengen, Label deutsch, Label englisch)
MODS = {
    "exh_a": ("VMT_EXHAUST", exh_reso, ["misc_a"], "chassis", "Resonanzauspuff Chrom", "Chrome Expansion Chamber"),
    "exh_b": ("VMT_EXHAUST", exh_enduro, ["misc_a"], "chassis", "Enduro-Auspuff hochgelegt", "High Enduro Exhaust"),
    "exh_c": ("VMT_EXHAUST", exh_sport, ["misc_a"], "chassis", "Sportauspuff Carbon", "Carbon Sport Exhaust"),
    "seat_a": ("VMT_ROOF", seat_cafe, ["misc_b"], "chassis", "Höckersitzbank Cafe Racer", "Cafe Racer Seat"),
    "seat_b": ("VMT_ROOF", seat_enduro, ["misc_b"], "chassis", "Enduro-Sitzbank", "Enduro Seat"),
    "ff_a": ("VMT_BUMPER_F", fender_enduro, ["misc_g"], "forks_u", "Enduro-Kotflügel hoch", "High Enduro Fender"),
    "ff_b": ("VMT_BUMPER_F", fender_short, ["misc_g"], "forks_l", "Kotflügel gekürzt", "Shortened Fender"),
    "rear_a": ("VMT_BUMPER_R", nothing, ["misc_c"], "chassis", "Heck ohne Gepäckträger", "Clean Rear"),
    "rear_b": ("VMT_BUMPER_R", rear_topcase, ["misc_c"], "chassis", "Gepäckträger mit Topcase", "Rack with Top Case"),
    "bar_a": ("VMT_WING_R", bar_enduro, ["misc_d"], "handlebars", "Enduro-Lenker mit Handschutz", "Enduro Bar with Handguards"),
    "lamp_a": ("VMT_GRILL", light_enduro, ["misc_f"], "forks_u", "Enduro-Lampenmaske", "Enduro Headlight Mask"),
    "lamp_b": ("VMT_GRILL", light_led, ["misc_f"], "forks_u", "LED-Scheinwerfer", "LED Headlight"),
    "mir_a": ("VMT_WING_L", nothing, ["misc_e"], "handlebars", "Ohne Spiegel", "No Mirrors"),
    "mir_b": ("VMT_WING_L", mirror_dual, ["misc_e"], "handlebars", "Zwei Chromspiegel", "Dual Chrome Mirrors"),
    "cyl_a": ("VMT_BONNET", cyl_black, ["misc_j"], "chassis", "60-ccm-Zylinder schwarz", "60cc Black Cylinder"),
    "cyl_b": ("VMT_BONNET", cyl_race, ["misc_j"], "chassis", "70-ccm-Rennzylinder", "70cc Race Cylinder"),
    "air_a": ("VMT_SPOILER", intake_cone, ["misc_i"], "chassis", "Offener Sportluftfilter", "Cone Air Filter"),
    "cov_a": ("VMT_SKIRT", cover_number, ["misc_h"], "chassis", "Startnummern-Deckel", "Race Number Covers"),
    "cov_b": ("VMT_SKIRT", nothing, ["misc_h"], "chassis", "Ohne Seitendeckel", "No Side Covers"),
    "bar_c": ("VMT_CHASSIS", crashbar, [], "chassis", "Sturzbügel Chrom", "Chrome Crash Bars"),
}


# Austrittspunkt der Auspuffgase bei den Tuning-Anlagen
TAIL = {"exh_a": W(.153, -240, .413), "exh_b": W(.152, -230, .504), "exh_c": W(.166, -45, .374)}


def build(name, L):
    slot, fn, drop, bone, *_ = MODS[name]
    K = Builder(L)
    fn(K, bone)
    return drop, K.parts
