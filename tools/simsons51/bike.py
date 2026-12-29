"""Simson S51 B: alle Bauteile, Bones und Tuningteile.

Masse sind reale Millimeter: xr = Abstand vor der Hinterachse, h = Hoehe ueber Boden.
Referenz: Radstand 1210, Laenge 1890, Sitzhoehe 775, Reifen 2.75-16 (d=546).
"""
import math
import numpy as np
from geom import Kit, Mesh, join, rotmat, frame, inset, closed_spline, spline
from geom import rounded as _rounded
from letters import text, arc_text, WORD, HEAVY

REAR_Y = -0.585            # Hinterachse im Fahrzeugraum
GROUND = -0.500            # Boden im Fahrzeugraum
WB = 1.210
R_TYRE = 0.273
RAKE = math.radians(22.0)
FORK_OFF = 0.035
LIV = 1024


def rounded(o, r, k):
    """Wie geom.rounded, aber Konturen (xr in mm, h in m) werden massstabsgerecht gerundet."""
    o = np.asarray(o, float)
    if np.abs(o[:, 0]).max() > 5:
        return _rounded(o * [.001, 1], r if r < 1 else r/1000, k) * [1000, 1]
    return _rounded(o, r, k)


def W(x, xr, h):
    return np.array([x, REAR_Y + xr / 1000.0, h + GROUND])


FRONT_AXLE = W(0, WB * 1000, R_TYRE)
REAR_AXLE = W(0, 0, R_TYRE)
FU = np.array([0, -math.sin(RAKE), math.cos(RAKE)])   # Gabelachse nach oben
FN = np.array([0, math.cos(RAKE), math.sin(RAKE)])    # quer dazu nach vorne


def FK(x, t, off=0.0):
    """Punkt an der Gabel: t entlang des Standrohrs ab Vorderachse."""
    return FRONT_AXLE + np.array([x, 0, 0]) + FU * t + FN * off


STEER = FK(0, 0.50, -FORK_OFF)
SEAT_F = W(0, 285, 0.815)
SEAT_R = W(0, -20, 0.832)
GRIP = (0.300, 800, 1.030)
PIVOT = W(0, 435, 0.285)

# Name, Eltern-Bone, globale Position, X-Drehung (rad)
# Die Reihenfolge ist wichtig: Schwinge, Hinterrad mit fuenf Kindern, Lenker, Gabel, Vorderrad mit fuenf Kindern, dann alle
# starren Teile, chassis_dummy ganz zuletzt. Das Spiel aktualisiert die Bones in Vierergruppen (ChildIndices); bei allen
# funktionierenden Motorraedern steht der letzte Bone in der letzten Gruppe. In v1.3.0 kamen danach noch drei Gruppen;
# darin steckten wheel_lr, misc_d und misc_e: Hinterrad mit eingelenkt neben dem Rahmen, Lenkerrohr und Spiegel unsichtbar.
BONES = [
    ("chassis", None, (0, 0, 0), 0),
    ("swingarm", "chassis", PIVOT, 0),
    ("wheel_lr", "swingarm", REAR_AXLE, 0),
    *[(n, "wheel_lr", REAR_AXLE, 0) for n in ("bikedisc_r", "wheelmeshbk_r", "wheelmeshbk_r_l1", "wheelmeshbk_r_l2", "wheelmeshbk_r_ng")],
    ("handlebars", "chassis", STEER, RAKE),
    ("hbgrip_l", "handlebars", W(-GRIP[0], *GRIP[1:]), 0),
    ("hbgrip_r", "handlebars", W(GRIP[0], *GRIP[1:]), 0),
    ("misc_d", "handlebars", STEER, RAKE),    # Serienlenker
    ("misc_e", "handlebars", STEER, RAKE),    # Serienspiegel
    ("forks_u", "chassis", STEER, RAKE),
    ("forks_l", "forks_u", STEER, RAKE),
    ("wheel_lf", "forks_l", FRONT_AXLE, 0),
    *[(n, "wheel_lf", FRONT_AXLE, 0) for n in ("bikedisc_f", "wheelmeshbk_f", "wheelmeshbk_f_l1", "wheelmeshbk_f_l2", "wheelmeshbk_f_ng")],
    ("misc_g", "forks_l", STEER, RAKE),       # Serienkotfluegel vorne
    ("headlight_l", "forks_u", W(0, 1125, .800), 0),
    ("indicator_lf", "forks_u", W(-.155, 1045, .800), 0),
    ("indicator_rf", "forks_u", W(.155, 1045, .800), 0),
    ("misc_f", "forks_u", STEER, RAKE),       # Serienscheinwerfer
    ("bodyshell", "chassis", (0, 0, 0), 0),
    ("seat_f", "chassis", SEAT_F, 0),
    ("seat_r", "chassis", SEAT_R, 0),
    ("engine", "chassis", W(0, 640, .30), 0),
    ("overheat", "chassis", W(.06, 760, .43), 0),
    ("overheat_2", "chassis", W(-.06, 760, .43), 0),
    ("petroltank", "chassis", W(0, 700, .70), 0),
    ("petrolcap", "chassis", W(0, 760, .82), 0),
    ("exhaust", "chassis", W(.180, -165, .329), 0),
    ("taillight_l", "chassis", W(0, -430, .555), 0),
    ("brakelight_l", "chassis", W(0, -430, .575), 0),
    ("indicator_lr", "chassis", W(-.135, -385, .515), 0),
    ("indicator_rr", "chassis", W(.135, -385, .515), 0),
    ("misc_a", "chassis", (0, 0, 0), 0),      # Serienauspuff
    ("misc_b", "chassis", (0, 0, 0), 0),      # Seriensitzbank
    ("misc_c", "chassis", (0, 0, 0), 0),      # Haltebuegel + Gepaecktraeger
    ("misc_h", "chassis", (0, 0, 0), 0),      # Seitendeckel
    ("misc_i", "chassis", (0, 0, 0), 0),      # Ansauggeraeusch-Daempfer
    ("misc_j", "chassis", (0, 0, 0), 0),      # Serienzylinder
    ("misc_k", "chassis", (0, 0, 0), 0),      # Schutzblech hinten
    ("chassis_dummy", "chassis", (0, 0, 0), 0),
]

LIGHT_ID = {"headlight_l": 1, "taillight_l": 3, "indicator_lf": 5, "indicator_rf": 6,
            "indicator_lr": 7, "indicator_rr": 8, "brakelight_l": 9}


class Part:
    def __init__(self, bone, mat, mesh, light=None, tag=""):
        self.bone, self.mat, self.mesh, self.light, self.tag = bone, mat, mesh, light, tag


class Builder(Kit):
    def __init__(self, L):
        super().__init__(L)
        self.parts = []

    def add(self, bone, mat, mesh, maxL=3, light=None, tag=""):
        if self.L <= maxL and mesh is not None:
            if isinstance(mesh, (list, tuple)):
                mesh = join(mesh)
            self.parts.append(Part(bone, mat, mesh, light, tag))

    # ---------------------------------------------------------------- Helfer
    def bolt(self, p, d, r=.0055, l=.005, mat="steel", bone="chassis"):
        if self.L <= 1:
            d = np.asarray(d, float) / np.linalg.norm(d)
            self.parts.append(Part(bone, mat, self.lathe([(-.002, r*1.45), (.001, r*1.45), (.001, r), (l, r), (l, r*.0)], p, d, 6 if self.L else 8, lo=6, cap0=True)))

    def slot(self, p, d, r=.005, l=.004, mat="steel", bone="chassis"):
        """Schlitzschraube mit Zylinderkopf."""
        if self.L > 1:
            return
        d = np.asarray(d, float)/np.linalg.norm(d)
        self.add(bone, mat, self.lathe([(0, r*1.35), (.0008, r*1.35), (.0009, r), (l*.8, r), (l, r*.86), (l, 0)], p, d, 14, lo=8, cap0=True), 1)
        self.add(bone, "black", self.box(np.asarray(p) + d*l, (r*1.62, r*.34, .0006), frame(d)), 0)

    def quad(self, bone, tag, c, ux, uy, w, h, maxL=1):
        """Rechteckiges Schild mit Atlasbild; ux, uy = Bildrichtungen rechts/oben."""
        c, ux, uy = np.asarray(c, float), np.asarray(ux, float), np.asarray(uy, float)
        ux, uy = ux/np.linalg.norm(ux), uy/np.linalg.norm(uy)
        v = [c + ux*w/2*a + uy*h/2*b for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        self.add(bone, "decal", Mesh(v, [(0, 1, 2, 3)], [[(0, 1), (1, 1), (1, 0), (0, 0)]]), maxL, tag=tag)

    def pair(self, fn):
        return [fn(-1), fn(1)]

    # ================================================================ Raeder
    def wheel(self, front):
        """Drahtspeichenrad 16 Zoll, Mittelpunkt im Ursprung, Achse X."""
        K = self
        # Reifen 2.75-16
        prof = [(-.0185, .206), (-.0290, .212), (-.0345, .226), (-.0358, .238), (-.0335, .250), (-.0300, .2575),
                (-.0240, .2650), (-.0150, .2705), (-.0060, .2728), (.0060, .2728), (.0150, .2705), (.0240, .2650),
                (.0300, .2575), (.0335, .250), (.0358, .238), (.0345, .226), (.0290, .212), (.0185, .206)]
        if K.L == 2:
            prof = [prof[i] for i in (0, 2, 3, 5, 7, 10, 12, 14, 15, 17)]
        elif K.L >= 3:
            prof = [prof[i] for i in (0, 3, 6, 11, 14, 17)]
        s = K.n(72, 10)
        n = len(prof)
        ln = [0]
        for i in range(1, n):
            ln.append(ln[-1] + math.hypot(prof[i][0]-prof[i-1][0], prof[i][1]-prof[i-1][1]))
        K.add("wheel", "tyre", K.lathe(prof, seg=72, lo=10, uvs=lambda i, j: (j/s*12, ln[i]/ln[-1])), 4)
        # Alufelge mit Tiefbett
        rim = [(-.0215, .2205), (-.0235, .2165), (-.0215, .2085), (-.0150, .2035), (0, .2015), (.0150, .2035), (.0215, .2085), (.0235, .2165), (.0215, .2205)]
        inner = [(.0215, .2205), (.0195, .2130), (0, .2075), (-.0195, .2130), (-.0215, .2205)]
        if K.L >= 2:
            rim = [rim[i] for i in (0, 2, 4, 6, 8)]
        K.add("wheel", "rim", K.lathe(rim, seg=72, lo=10).flipped(), 3)
        if K.L <= 1:
            K.add("wheel", "rim", K.lathe(inner, seg=72).flipped(), 1)
        # Vollnabe mit Kuehlrippen
        rb = .070 if front else .078
        hub = [(-.046, .018), (-.046, rb*.80), (-.043, rb*.92), (-.034, rb)]
        if K.L <= 1:
            z = -.034
            for i in range(6):
                hub += [(z + .0035, rb), (z + .0045, rb - .006), (z + .0085, rb - .006), (z + .0095, rb)]
                z += .0105
        hub += [(.034, rb), (.044, rb*.90), (.046, rb*.55), (.050, rb*.5), (.050, .018)]
        K.add("wheel", "alu", K.lathe(hub, seg=48, lo=8, cap0=True, cap1=True), 3)
        # Speichenflansche
        for x in (-.034, .034):
            K.add("wheel", "alu", K.lathe([(-.002, rb-.004), (-.002, rb+.008), (.002, rb+.008), (.002, rb-.004)], (x, 0, 0), (1, 0, 0), 48), 1)
        # 36 Speichen, dreifach gekreuzt
        N = 36
        sp = []
        rs = (.0018, .0021, .0028, .0036, 0)[K.L]        # in der Ferne etwas staerker, sonst flimmern sie
        for i in range(N):
            sx = -1 if i % 2 else 1
            a = i / N * 2 * math.pi
            tw = (1 if (i // 2) % 2 else -1) * math.radians(38)
            ra = rb + .004
            p = np.array([sx*.034, math.cos(a+tw)*ra, math.sin(a+tw)*ra])
            q = np.array([sx*.004, math.cos(a)*.2025, math.sin(a)*.2025])
            sp.append(K.lathe([(0, rs), (np.linalg.norm(q-p), rs)], p, q-p, 6, lo=3 if K.L else 5))
            if K.L == 0:
                d = (q-p)/np.linalg.norm(q-p)
                sp.append(K.lathe([(0, .0017), (.001, .0031), (.013, .0031), (.013, 0)], q-d*.012, d, 6, lo=6))
        if K.L <= 3:
            K.add("wheel", "chrome", sp if K.L <= 2 else sp[::2], 3)
        # Ventil
        K.add("wheel", "rubber", K.cyl((0, 0, -.2015), (0, 0, -.165), .0035, 8), 0)

    # ================================================================ Rahmen
    def chassis_static(self):
        K, A = self, self.add
        ch = "chassis"
        # Zentralrohr, Steuerkopf
        A(ch, "frame", K.tube([W(0, 958, .785), W(0, 760, .705), W(0, 600, .650), W(0, 505, .585), W(0, 462, .490), W(0, 445, .380), W(0, 438, .255)], .0215, 16, 34))
        A(ch, "frame", K.cyl(FK(0, .537, -FORK_OFF), FK(0, .642, -FORK_OFF), .0245, 24, .002))
        A(ch, "steel", [K.cyl(FK(0, a, -FORK_OFF), FK(0, a+.008, -FORK_OFF), .0275, 24, .001) for a in (.529, .642)], 1)
        A(ch, "frame", K.plate([(958, .774), (820, .655), (800, .700), (942, .806)], -.004, .004, 0, lambda a, b, x: W(x, a, b)), 1)
        # Verschraubte Unterzuege vom Steuerkopf zum Motorhalter
        for s in (-1, 1):
            A(ch, "frame", K.tube([W(.026*s, 906, .722), W(.036*s, 860, .682), W(.040*s, 640, .488), W(.040*s, 545, .402)], [.0088, .0088, .0088, .0080], 12, 14), 3)
            K.bolt(W(.034*s, 905, .722), (s, 0, 0), .0065, .006)
            K.bolt(W(.046*s, 545, .396), (s, 0, 0), .0065, .006)
        A(ch, "frame", K.box(W(0, 905, .722), (.060, .026, .030), rotmat((1, 0, 0), .75), bev=.004), 2)
        # Zuendspule vorn unter dem Tank
        a, b = W(-.040, 905, .660), W(-.040, 838, .612)
        A(ch, "alu", K.lathe([(0, .013), (.002, .0185), (.006, .0200), (.066, .0200), (.069, .0215), (.073, .0215), (.076, .0185)], a, b-a, 28, lo=6, cap0=True, cap1=True), 3)
        A(ch, "steel", [K.lathe([(z, .0202), (z, .0218), (z+.009, .0218), (z+.009, .0202)], a, b-a, 28) for z in (.020, .046)], 1)
        A(ch, "steel", K.box(W(-.030, 872, .652), (.022, .040, .006), rotmat((1, 0, 0), .62), bev=.001), 1)
        A(ch, "rubber", K.lathe([(0, .0105), (.010, .0095), (.018, .0050), (.024, .0040)], b, b-a, 14, cap0=True), 1)
        # Sitztraeger, Streben, Schwingenaufnahme
        for s in (-1, 1):
            x = .092*s
            A(ch, "frame", K.tube([W(.02*s, 640, .655), W(.07*s, 575, .638), W(x, 480, .632), W(x, 200, .632), W(x, -120, .634), W(.085*s, -215, .636)], .0100, 12, 22))
            A(ch, "frame", K.tube([W(x, 205, .628), W(.090*s, 330, .455), W(.080*s, 425, .322), W(.060*s, 448, .285)], .0100, 12, 14))
            A(ch, "frame", K.tube([W(.095*s, 262, .555), W(.112*s, 235, .420), W(.118*s, 195, .325)], .0075, 10, 10), 2)
            A(ch, "frame", K.tube([W(.095*s, 350, .405), W(.112*s, 262, .355), W(.118*s, 195, .325)], .0075, 10, 8), 2)
            A(ch, "frame", K.plate(rounded([(405, .235), (475, .235), (478, .330), (420, .335)], .012, 3), -.004, .004, 0, lambda a, b, y: W(.058*s+y, a, b)), 2)
            A(ch, "steel", K.cyl(W(.050*s, 435, .285), W(.103*s, 435, .285), .009, 12), 1)
            K.bolt(W(.103*s, 435, .285), (s, 0, 0), .009, .008)
            A(ch, "frame", K.box(W(.098*s, 165, .612), (.010, .034, .040), bev=.003), 2)
            K.bolt(W(.121*s, 165, .600), (s, 0, 0), .008, .009)
            # Sozius-Fussrasten, hochgeklappt
            A(ch, "rubber", self.ribbed(W(.130*s, 200, .345), W(.137*s, 214, .435), .0135, 8), 2)
            A(ch, "steel", K.box(W(.128*s, 198, .330), (.022, .022, .032), bev=.002), 1)
            # Fahrer-Fussrasten
            A(ch, "frame", K.tube([W(.040*s, 520, .225), W(.095*s, 528, .230), W(.135*s, 530, .262), W(.165*s, 530, .270)], .0085, 10, 10), 2)
            A(ch, "rubber", self.ribbed(W(.160*s, 530, .270), W(.268*s, 530, .276), .0155, 10), 3)
        for xr, h in ((560, .640), (330, .632), (-95, .632)):
            A(ch, "frame", K.cyl(W(-.092, xr, h), W(.092, xr, h), .008, 10), 2)
        A(ch, "frame", K.box(W(0, 440, .235), (.120, .070, .050), bev=.008), 2)
        # Hauptstaender, eingeklappt
        for s in (-1, 1):
            A(ch, "alu", K.tube([W(.045*s, 470, .205), W(.070*s, 380, .180), W(.100*s, 250, .158), W(.128*s, 205, .150)], [.012, .011, .010, .010], 10, 10, flat=.6), 2)
            A(ch, "alu", K.box(W(.128*s, 200, .149), (.040, .030, .012), bev=.003), 1)
        A(ch, "alu", K.cyl(W(-.060, 470, .205), W(.060, 470, .205), .013, 12), 2)
        A(ch, "steel", self.spring(W(-.052, 455, .215), W(-.052, 300, .185), .0065, .0014, 16), 0)
        # Luftfilterkasten / Batteriefach zwischen den Deckeln
        A(ch, "plastic", K.plate(rounded([(330, .600), (322, .500), (395, .385), (500, .385), (565, .470), (582, .600)], .02, 3), -.072, .072, .006, lambda a, b, x: W(x, a, b)))
        # Kabelbaum
        A(ch, "rubber", K.tube([W(.018, 905, .700), W(.030, 780, .640), W(.032, 640, .590), W(.030, 560, .560)], .006, 8, 14), 1)

    def ribbed(self, a, b, r, k):
        """Geripptes Gummi (Fussraste/Griff)."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        l = np.linalg.norm(b - a)
        if self.L >= 2:
            return self.lathe([(0, r), (l, r)], a, b-a, 14, cap0=True, cap1=True)
        p = [(0, r*.6), (0, r*.9), (.003, r)]
        for i in range(k):
            z0 = .004 + (l - .010) * i / k
            w = (l - .010) / k
            p += [(z0 + w*.12, r), (z0 + w*.62, r), (z0 + w*.72, r*.84), (z0 + w*.95, r*.84)]
        p += [(l - .005, r), (l - .002, r*1.02), (l, r*.9), (l, 0)]
        return self.lathe(p, a, b-a, 20, cap0=True)

    def spring(self, a, b, R, r, turns):
        a, b = np.asarray(a, float), np.asarray(b, float)
        F = frame(b - a)
        l = np.linalg.norm(b - a)
        n = max(24, int(turns * 10 * self.fac))
        t = np.linspace(0, 1, n)
        q = t * turns * 2 * math.pi
        p = a + (np.cos(q)*R)[:, None]*F[:, 0] + (np.sin(q)*R)[:, None]*F[:, 1] + (t*l)[:, None]*F[:, 2]
        return self.tube(p, r, 6, smooth=False)

    # ================================================================ Tank
    def tank(self):
        K, A = self, self.add
        #      xr   oben  unten  halbe Breite  Exponent
        st = [(932, .752, .708, .030, 2.2), (930, .776, .692, .058, 2.5), (922, .790, .684, .074, 2.8), (900, .801, .671, .086, 3.0),
              (860, .8075, .652, .098, 3.1), (800, .811, .626, .110, 3.2), (740, .811, .603, .1185, 3.2), (690, .809, .588, .1230, 3.2),
              (640, .806, .5835, .1255, 3.2), (590, .801, .588, .1255, 3.2), (545, .794, .603, .1230, 3.1), (510, .784, .622, .1175, 3.0),
              (488, .770, .638, .1080, 2.8), (476, .750, .655, .0930, 2.5), (472, .725, .680, .0600, 2.2)]
        st = np.array(st, float)
        m = {0: 46, 1: 24, 2: 13, 3: 8, 4: 5}[K.L]
        # Stationen: an den Enden dichter
        q = np.linspace(0, 1, m)
        q = .5 - .5*np.cos(np.pi*q)*(.35 + .65*np.abs(np.cos(np.pi*q)))
        idx = q * (len(st)-1)
        rows = np.array([[np.interp(i, range(len(st)), st[:, c]) for c in range(5)] for i in idx])
        if K.L <= 1:  # glaetten
            fine = spline(np.hstack([st[:, :1]/1000, st[:, 1:4], st[:, 4:]/100]), 400)
            t = np.linspace(0, 1, len(fine))
            rows = np.stack([np.interp(q, t, fine[:, c]) for c in range(5)], 1)
            rows[:, 0] *= 1000
            rows[:, 4] *= 100
        k = K.n(56, 8)
        rings = []
        band = K.L <= 1
        for xr, top, bot, hw, e in rows:
            c = bot + (top-bot)*.42
            if band:        # Umfangspunkte so legen, dass die beiden Sicken neben dem Mittelband scharf bleiben
                bw = min(.030 + .017*math.exp(-((xr-760)/40)**2), hw*.55)
                xs = [bw+.0045, bw+.0022, bw, bw*.5, 0, -bw*.5, -bw, -bw-.0022, -bw-.0045]
                dz = [0, -.0016, .0018, .0022, .0022, .0022, .0018, -.0016, 0]
                fade = min(1, max(0, (930-xr)/45))*min(1, max(0, (xr-492)/50))
                ta = [math.acos(np.clip(np.sign(x)*(abs(x)/hw)**(e/2), -1, 1)) for x in xs]
                rest = np.linspace(ta[-1], 2*math.pi + ta[0], k + 1)[1:-1]
                a = list(zip(ta, dz)) + [(t, 0) for t in rest]
            else:
                a = [(t, 0) for t in np.arange(k)/k*2*math.pi + math.pi/k]
                fade = 0
            r = []
            for t, d in a:
                cx, sz = math.cos(t), math.sin(t)
                x = hw*np.sign(cx)*abs(cx)**(2/e)
                z = np.sign(sz)*abs(sz)**(2/e)
                z = c + (top-c)*z if z > 0 else c + (c-bot)*z
                r.append(W(x, xr, z + d*fade))
            rings.append(r[::-1])
        A("chassis", "livery", K.grid(rings, True, True, True), 4, tag="tank")
        # Schweissfalz an der Unterkante
        if K.L <= 1:
            for s in (-1, 1):
                p = [W(s*(r[3]*.80), r[0], r[2] + .008) for r in rows[4:-4]]
                A("chassis", "paint", K.tube(p, .0030, 6, smooth=False), 1)
        # Tankdeckel "1:50 Mixture"
        c = W(0, 760, .811)
        A("chassis", "paint", K.lathe([(-.01, .036), (.004, .034), (.006, .031)], c, (0, .03, 1), 32), 1)
        prof = [(.004, .0330), (.006, .0340), (.007, .0352), (.018, .0352), (.0200, .0340), (.0205, .0325), (.0198, .0315), (.0198, .0305), (.0204, .0300), (.0204, 0)]
        A("chassis", "cap", K.lathe(prof, c, (0, .03, 1), 48, lo=8), 2)
        if K.L == 0:
            n_ = np.array([0, .03, 1.0])/np.linalg.norm([0, .03, 1])
            fy = np.array([0, 1.0, -.03])
            pl = lambda x, y, z: c + n_*(.0203 + z) + np.array([x, 0, 0]) + fy*y
            A("chassis", "cap", [text(WORD, .0082, pl, w=.034, depth=.0009)] + arc_text("MIXTURE 1:50 ", .0052, .0245, 0, .235, pl, depth=.0008, res=2) + arc_text("MIXTURE 1:50 ", .0052, .0245, math.pi, .235, pl, depth=.0008, res=2), 0)
            A("chassis", "darkalu", K.cyl(c + n_*.0202, c + n_*.0208, .0013, 8), 0)
        # Benzinhahn + Schlauch + Schauglas
        A("chassis", "alu", [K.cyl(W(-.030, 660, .592), W(-.030, 660, .555), .0085, 12), K.cyl(W(-.030, 660, .570), W(-.056, 660, .570), .006, 10),
                             K.box(W(-.060, 660, .562), (.004, .010, .026), bev=.001)], 1)
        A("chassis", "hose", K.tube([W(-.030, 660, .556), W(-.034, 655, .520), W(-.030, 640, .480), W(-.022, 632, .452)], .0042, 8, 12), 1)
        A("chassis", "hose", K.lathe([(0, .004), (.004, .010), (.026, .010), (.030, .004)], W(-.034, 654, .528), (0, -.15, -1), 14), 0)

    # ================================================================ Motor M531/M541
    def engine(self):
        K, A = self, self.add
        ch = "chassis"
        to = lambda a, b, x: W(x, a, b)
        case = [(520, .213), (655, .203), (725, .222), (764, .262), (766, .312), (722, .362), (560, .372), (500, .345), (484, .285), (492, .232)]
        rc = rounded(case, .022, K.n(5, 1))
        sc = lambda o, f, c=(630, .287): (np.array(o) - c)*f + c
        A(ch, "alu", K.plate(rc*[.001, 1], -.078, .066, .004, lambda a, b, x: W(x, a*1000, b)), 4)
        # Trennfuge
        if K.L <= 1:
            A(ch, "alu", K.plate(sc(rc, 1.012)*[.001, 1], -.010, -.004, .001, lambda a, b, x: W(x, a*1000, b)), 1)
        # Kupplungsdeckel links (Ellipse zweistufig)
        cov = [(560, .222), (655, .212), (722, .230), (755, .268), (756, .308), (716, .352), (590, .362), (545, .338)]
        cr = np.array(rounded(np.array(cov)*[.001, 1], .03, K.n(6, 1)))
        A(ch, "alu", K.plate(cr, -.098, -.076, .007, lambda a, b, x: W(x, a*1000, b)), 3)
        dc = W(-.097, 620, .287)
        A(ch, "alu", K.lathe([(-.004, .0535), (.006, .0525), (.0120, .0505), (.0140, .0480), (.0145, .0455), (.0145, .0130), (.0125, .0125), (.0125, 0)], dc, (-1, 0, 0), 56, lo=8), 3)
        A(ch, "rubber", K.lathe([(.0120, .0118), (.0165, .0112), (.0172, .0100), (.0172, 0)], dc, (-1, 0, 0), 24), 1)
        A(ch, "black", K.box(dc + [-.0174, 0, 0], (.0012, .0150, .0026), rotmat((1, 0, 0), .5)), 0)
        if K.L <= 1:        # vertiefte Sichel mit Gangzahl 4
            m_ = [(.0440*math.cos(t), .0440*math.sin(t)) for t in np.linspace(-1.12, 1.12, K.n(20, 6))]
            m_ += [(.0190 + .0060*math.cos(t), .0400*math.sin(t)) for t in np.linspace(1.3, -1.3, K.n(14, 5))]
            m_ = np.array(m_)
            A(ch, "cast", K.plate(m_*.98 + [.0006, 0], .0140, .0148, 0, lambda a, b, x: dc + [-x, a, b]), 1)
            i_ = np.stack([.0310 + (m_[:, 0] - .0310)*.84, m_[:, 1]*.94], 1)
            t_ = lambda q, x: [dc + [-x, a, b] for a, b in q]
            A(ch, "alu", K.grid([t_(q, x) for q, x in ((i_, .0140), (i_, .0156), (m_, .0156), (m_, .0140))], True, False, False), 1)
            A(ch, "alu", text("4", .034, lambda a, b, z: dc + [-.0148 - z, .0325 - a, b], w=.0190, depth=.0022, res=4), 1)
            # IFA-Raute vorn auf dem Deckel
            q = W(-.098, 716, .292)
            rh = lambda r: np.array([(r*1.15, 0), (0, r), (-r*1.15, 0), (0, -r)])
            A(ch, "alu", K.plate(rh(.0165), -.001, .0012, .0004, lambda a, b, x: q + [-x, a, b]), 1)
            A(ch, "darkalu", K.plate(rh(.0140), .0010, .0014, 0, lambda a, b, x: q + [-x, a, b]), 1)
            A(ch, "alu", text("IFA", .0078, lambda a, b, z: q + [-.0013 - z, -a, b], w=.0150, depth=.0010, res=2), 0)
        # Rote Oeleinfuellschraube, Kontrollschraube, Kupplungsnachsteller
        A(ch, "redplug", K.lathe([(-.003, .0125), (.0045, .0120), (.0055, .0108), (.0055, .0100), (.0045, .0095), (.0045, 0)], W(-.097, 566, .345), (-1, 0, 0), 24), 2)
        A(ch, "black", K.box(W(-.1018, 566, .345), (.0014, .0150, .0024), rotmat((1, 0, 0), .5)), 0)
        A(ch, "steel", K.lathe([(-.002, .0070), (.003, .0070), (.003, .0045), (.0015, 0)], W(-.098, 688, .244), (-1, 0, 0), 14), 1)
        for xr, h in ((560, .236), (655, .223), (742, .262), (735, .335), (668, .356), (600, .357)):
            A(ch, "alu", K.cyl(W(-.090, xr, h), W(-.0990, xr, h), .0085, 16, .001), 1)
            self.slot(W(-.0990, xr, h), (-1, 0, 0), .0048, .0035)
        # Lichtmaschinendeckel rechts mit Schriftfeld
        A(ch, "alu", K.lathe([(-.006, .072), (.016, .071), (.030, .068), (.034, .063), (.035, .020), (.035, 0)], W(.066, 655, .292), (1, 0, 0), 48, lo=8), 3)
        if K.L <= 1:        # Schriftzug im abgesetzten Rahmen
            fr = lambda w_, h_: rounded([(-w_, -h_), (w_, -h_), (w_, h_), (-w_, h_)], h_*.7, K.n(5, 2))
            pr = lambda a, b, x: W(x, 655 + a*1000, .292 + b)
            o_, i_ = fr(.0470, .0170), fr(.0452, .0152)
            A(ch, "alu", K.grid([[pr(a, b, .1005) for a, b in o_], [pr(a, b, .1024) for a, b in o_], [pr(a, b, .1024) for a, b in i_], [pr(a, b, .1005) for a, b in i_]], True, False, False), 1)
            A(ch, "alu", text("SIMSON", .0145, lambda a, b, z: W(.1006 + z, 655 + a*1000, .292 + b), w=.074, depth=.0015, res=4), 1)
        A(ch, "alu", K.plate(np.array(rounded([(.500, .240), (.590, .235), (.590, .345), (.505, .345)], .015, 3)), .064, .088, .005, lambda a, b, x: W(x, a*1000, b)), 2)
        A(ch, "alu", K.plate(np.array(rounded([(.502, .276), (.566, .276), (.566, .312), (.502, .312)], .016, K.n(5, 2))), .086, .0950, .003, lambda a, b, x: W(x, a*1000, b)), 2)
        for xr, h in ((515, .252), (578, .246), (518, .333), (578, .334)):
            self.slot(W(.088, xr, h), (1, 0, 0), .0048, .0035)
        for t in (.9, 2.2, 3.9, 5.4):
            q = W(.066, 655, .292) + [0, .0775*math.cos(t), .0775*math.sin(t)]
            A(ch, "alu", K.cyl(q - [.010, 0, 0], q + [.012, 0, 0], .0080, 14, .001), 1)
            self.slot(q + [.012, 0, 0], (1, 0, 0), .0045, .0032)
        # Motorhalter
        for s in (-1, 1):
            A(ch, "black", K.plate(rounded([(470, .300), (515, .352), (560, .372), (545, .390), (495, .372), (452, .330)], 6, 2), -.003, .003, 0, lambda a, b, x: W(.045*s+x, a, b)), 1)
        # Kickstarter + Schalthebel (beide links, koaxial)
        A(ch, "steel", K.cyl(W(-.076, 522, .275), W(-.120, 522, .275), .0150, 18, .002), 2)
        A(ch, "chrome", K.tube([W(-.116, 522, .277), W(-.120, 524, .310), W(-.124, 508, .332), W(-.128, 470, .340), W(-.134, 390, .331), W(-.138, 372, .322)], [.0105, .0090, .0078, .0072, .0068, .0068], 12, 20, flat=.8), 2)
        A(ch, "rubber", self.ribbed(W(-.132, 374, .329), W(-.137, 372, .272), .0095, 6), 2)
        A(ch, "alu", K.tube([W(-.108, 522, .262), W(-.114, 560, .238), W(-.120, 640, .230), W(-.122, 692, .234)], [.0085, .0068, .0060, .0060], 10, 14, flat=.7), 2)
        A(ch, "rubber", self.ribbed(W(-.122, 692, .234), W(-.160, 694, .234), .0085, 4), 2)
        # Bremspedal rechts mit Gestaenge
        A(ch, "steel", K.cyl(W(.058, 455, .238), W(.106, 455, .238), .0070, 14, .001), 2)     # Pedalwelle
        A(ch, "black", K.tube([W(.104, 455, .238), W(.113, 485, .262), W(.122, 528, .268), W(.145, 580, .254), W(.180, 640, .240), W(.196, 672, .233)], .0065, 10, 16, flat=.8), 2)
        A(ch, "rubber", K.box(W(.205, 680, .237), (.052, .034, .010), bev=.003), 2)
        # Vergaser BVF 16N1
        A(ch, "alu", K.lathe([(-.050, .013), (-.030, .0135), (-.028, .021), (-.014, .021), (-.012, .017), (.016, .0175), (.020, .021), (.034, .021)], W(0, 652, .452), (0, -1, .02), 20, lo=6, cap0=True, cap1=True), 2)
        A(ch, "alu", [K.cyl(W(0, 646, .446), W(-.002, 640, .506), .0165, 22, .002), K.box(W(0, 648, .448), (.044, .034, .026), bev=.004)], 2)
        bw_ = rounded([(-.0225, -.0215), (.0225, -.0215), (.0225, .0215), (-.0225, .0215)], .009, K.n(5, 1))
        bl = lambda k_, z: [W(a*k_, 649 + b*k_*1000, z) for a, b in bw_]
        A(ch, "alu", K.grid([bl(.70, .394), bl(.86, .396), bl(.93, .403), bl(.95, .428), bl(1.08, .430), bl(1.08, .4365)], True, True, True), 2)
        for a, b in ((-.0185, -18), (.0185, -18), (-.0185, 18), (.0185, 18)):
            self.slot(W(a, 649 + b, .4365), (0, 0, 1), .0034, .0045)
        A(ch, "brass", K.cyl(W(0, 649, .395), W(0, 649, .388), .0050, 6), 0)
        for h, y in ((.452, 640), (.462, 655)):        # Leerlaufschrauben
            A(ch, "brass", K.lathe([(0, .0038), (.005, .0038), (.005, 0)], W(-.0220, y, h), (-1, 0, 0), 12), 1)
            A(ch, "black", K.box(W(-.0272, y, h), (.0006, .0068, .0012)), 0)
        A(ch, "alu", K.tube([W(-.010, 668, .456), W(-.020, 672, .458), W(-.028, 668, .456)], .0040, 10, 6), 1)
        A(ch, "darkalu", K.lathe([(-.002, .0178), (.004, .0182), (.013, .0178), (.015, .0120), (.020, .0070), (.020, .0045)], W(-.002, 640, .506), (0, -.1, 1), 12), 2)
        A(ch, "steel", K.lathe([(0, .0040), (.012, .0040), (.013, .0052), (.018, .0052), (.018, .0030)], W(-.002, 638, .525), (0, -.1, 1), 6, lo=6), 1)
        A(ch, "rubber", K.tube([W(-.002, 636, .541), W(.004, 645, .590), W(.012, 720, .645), W(.018, 860, .692), W(.022, 925, .720)], .0030, 8, 22), 1)
        A(ch, "steel", [K.lathe([(-.005, .0225), (-.005, .0242), (.005, .0242), (.005, .0225)], W(0, 622, .4525), (0, -1, .02), 26), K.box(W(-.0250, 622, .4525), (.008, .011, .012), bev=.001)], 1)
        self.slot(W(-.0290, 622, .4525), (-1, 0, 0), .0036, .003)
        # Zuendkabel + Kerzenstecker
        A(ch, "rubber", K.tube([W(-.040, 826, .603), W(-.040, 806, .592), W(-.022, 790, .582), self.plug_end() + [0, -.020, .010], self.plug_end()], .0036, 8, 22), 1)
        # Kupplungszug
        A(ch, "rubber", K.tube([W(-.064, 930, .720), W(-.080, 850, .610), W(-.082, 765, .480), W(-.070, 700, .385), W(-.060, 650, .372)], .0032, 6, 20), 1)

    CYL_O = (712, .352)
    CYL_A = math.radians(33)

    def cyl_frame(self):
        d = np.array([0, math.sin(self.CYL_A), math.cos(self.CYL_A)])   # Zylinderachse nach vorne geneigt
        fwd = np.array([0, math.cos(self.CYL_A), -math.sin(self.CYL_A)])
        return W(0, *self.CYL_O), d, fwd

    def plug_end(self, h=.084, head=.058):
        o, d, fw = self.cyl_frame()
        return o + d*(h + .018 + head*.62 + .040) - fw*.018

    def cylinder(self, bone, nf=8, w=.126, dp=.122, h=.084, head=.058, mat="alu", hmat="alu"):
        """Verrippter Zylinder mit Kopf; nf Rippen."""
        K, A = self, self.add
        o, d, fw = self.cyl_frame()
        X = np.array([1.0, 0, 0])
        T = lambda a, b, z: o + X*a + fw*b + d*z
        def slab(z0, z1, wx, wy, r, bev=0.0):
            c = rounded([(-wx/2, -wy/2), (wx/2, -wy/2), (wx/2, wy/2), (-wx/2, wy/2)], r, K.n(4, 1))
            return K.plate(c, z0, z1, bev, lambda a, b, z: T(a, b, z))
        nn = {0: nf, 1: nf, 2: max(3, nf//2), 3: 0, 4: 0}[K.L]
        if nn:
            A(bone, mat, K.lathe([(-.004, .037), (h+.002, .037)], o, d, 24, cap0=True, cap1=True), 2)
            p = h/nn
            for i in range(nn):
                tp = .92 + .08*min(1, i/3)
                A(bone, mat, slab(p*i + p*.32, p*(i+1) - p*.18, w*tp, dp*tp, .016), 2)
        else:
            A(bone, mat, slab(-.002, h, w*.98, dp*.98, .016), 4)
        # Zylinderkopf: Sockel, darauf Laengsrippen
        z = h
        A(bone, hmat, slab(z, z+.020, w*1.02, dp*1.02, .016, .003), 4)
        kk = {0: 9, 1: 9, 2: 5, 3: 0, 4: 0}[K.L]
        if kk:
            for i in range(kk):
                x = (i/(kk-1) - .5)*(w - .006)
                th = .0036 if kk == 9 else .007
                edge = i in (0, kk-1)
                hh = head*(1 - .08*abs(2*i/(kk-1) - 1)**3)
                th *= 1.5 if edge and kk == 9 else 1
                out = rounded([(-dp*.50, 0), (dp*.50, 0), (dp*.47, hh*.62), (dp*.34, hh*.94), (-dp*.40, hh*.94), (-dp*.48, hh*.70)], .010, K.n(3, 1))
                A(bone, hmat, K.plate(out, x - th/2, x + th/2, .0010 if edge else 0, lambda a, b, q: T(q, a, z + .018 + b*.78)), 2)
        else:
            A(bone, hmat, slab(z+.018, z+.018+head*.62, w*.9, dp*.9, .012), 4)
        # Kerzenstecker
        t = h + .018 + head*.62
        A(bone, "rubber", K.tube([T(0, .018, t-.02), T(0, .018, t+.020), T(0, .008, t+.034), T(0, -.018, t+.040)], [.0085, .0085, .0085, .0065], 10, 10), 1)
        # Stehbolzenmuttern
        for a in (-1, 1):
            for b in (-1, 1):
                K.bolt(T(a*.030, b*.030, z+.020), d, .0055, .008, bone=bone)
        # Ansaugstutzen
        A(bone, "alu", K.tube([T(0, -.034, .055), W(0, 682, .455), W(0, 668, .452)], .0125, 12, 6), 2)
        A(bone, "alu", K.tube([T(0, .036, .022), T(0, .060, .018)], .0165, 14, 3), 2)

    def intake(self, bone="misc_i"):
        K, A = self, self.add
        p = [W(0, 622, .453), W(0, 600, .462), W(0, 572, .490)]
        if K.L <= 1:
            q = spline(np.array(p), 22)
            r = [.0225 + (.0025 if i % 2 else 0) for i in range(len(q))]
            A(bone, "rubber", K.tube(q, r, 18, smooth=False), 1)
        else:
            A(bone, "rubber", K.tube(p, .0235, 10, 3), 3)
        A(bone, "steel", K.lathe([(-.004, .0240), (-.004, .0255), (.004, .0255), (.004, .0240)], W(0, 616, .455), (0, -1, .1), 20), 1)

    # ================================================================ Verkleidung
    COVER = [(612, .560), (586, .600), (520, .612), (400, .612), (332, .606), (300, .578), (300, .520), (322, .448), (362, .388), (412, .360), (470, .366), (530, .410), (585, .480), (610, .528)]

    def cover(self, s, bone="misc_h", mat="livery", tag="cover", bulge=.030):
        K = self
        o = np.array(self.COVER)*[.001, 1]
        c = np.array([.452, .505])
        out = closed_spline(o, K.n(56, 8))
        lv = {0: [1.0, .996, .985, .972, .962, .952, .940, .90, .84, .76, .66, .54, .40, .26, .12], 1: [1, .985, .962, .945, .86, .72, .5, .25], 2: [1, .95, .75, .35], 3: [1, .8], 4: [1, .8]}[K.L]
        f = lambda r: bulge*max(0, 1 - r**3.2)**.5 - (.0032*math.exp(-((r-.962)/.008)**2) if K.L <= 1 else 0)       # umlaufende Sicke am Rand
        rings = []
        if K.L <= 2:
            rings.append([W(s*.082, p[0]*1000, p[1]) for p in out])
        for r in lv:
            q = c + (out - c)*(r if r < 1 else 1)
            rings.append([W(s*(.100 + f(r)), p[0]*1000, p[1]) for p in q])
        if s > 0:
            rings = [g[::-1] for g in rings]
        m = K.grid(rings, True, True, True)
        # Aussenseite muss nach aussen zeigen
        cx = m.v[list(m.f[-1])]
        nrm = np.cross(cx[1]-cx[0], cx[2]-cx[0])
        if nrm[0]*s < 0:
            m = m.flipped()
        self.add(bone, mat, m, 4, tag=tag)
        # Drehverschluss, Zuendschloss (nur links), gepraegtes Suhl-S
        def surf(xr, h):
            q = c + (np.array([xr/1000, h]) - c)
            ang = q - c
            k = (out - c)
            i = int(np.argmax((k @ ang)/np.linalg.norm(k, axis=1)))
            return s*(.100 + f(min(1, np.linalg.norm(ang)/np.linalg.norm(k[i]))))
        x = surf(455, .583)
        self.add(bone, "chrome", K.lathe([(-.004, .0135), (.003, .0125), (.005, .010), (.005, 0)], W(x, 455, .583), (s, 0, .25), 20), 1)
        self.add(bone, "steel", K.box(W(x + s*.006, 455, .584), (.003, .015, .003)), 0)
        if s < 0:
            x = surf(345, .556)
            self.add(bone, "plastic", K.lathe([(-.006, .0150), (.004, .0140), (.006, .011), (.006, 0)], W(x, 345, .556), (s, 0, .15), 20), 1)
            self.add(bone, "chrome", K.box(W(x + s*.014, 345, .556), (.016, .002, .010)), 0)
        x = surf(455, .583)
        self.add(bone, "paint2" if mat == "livery" else mat, K.torus(W(x - s*.0006, 455, .583), (s, 0, .25), .0175, .0024, 32, 8), 0)

    def seat(self, bone="misc_b"):
        K, A = self, self.add
        #     xr   unten  oben  halbe Breite
        st = [(474, .668, .715, .070), (470, .654, .742, .086), (455, .646, .764, .098), (425, .643, .775, .106), (360, .642, .7790, .112), (280, .642, .7800, .118),
              (200, .642, .7815, .122), (160, .642, .7825, .123), (120, .642, .7840, .124), (40, .642, .7885, .125), (-40, .642, .7935, .125), (-110, .643, .8000, .123),
              (-160, .645, .8060, .119), (-190, .652, .8060, .113), (-206, .668, .7960, .104), (-212, .690, .7750, .085)]
        a = np.array(st, float)
        m = {0: 44, 1: 22, 2: 12, 3: 7, 4: 4}[K.L]
        ii = np.linspace(0, len(a)-1, m)
        rows = [[np.interp(i, range(len(a)), a[:, c]) for c in range(4)] for i in ii]
        k = K.n(44, 8)
        rings = []
        for xr, lo, hi, w in rows:
            r = []
            for t in np.arange(k)/k*2*math.pi + math.pi/k:
                cx, sz = math.cos(t), math.sin(t)
                e = 3.6
                x = w*np.sign(cx)*abs(cx)**(2/e)
                z = np.sign(sz)*abs(sz)**(2/(e if sz < 0 else 3.0))
                z = (lo+hi)/2 + (hi-lo)/2*z
                x *= 1 - .10*max(0, (z-(lo+hi)/2)/(hi-lo)*2)          # oben etwas schmaler
                if sz > 0:
                    z -= .004*(1-(x/w)**2) if -120 < xr < 420 else 0   # Mulde
                r.append(W(x, xr, z))
            rings.append(r[::-1])
        A(bone, "seat", K.grid(rings, True, True, True), 4)
        # Halteriemen
        if K.L <= 2:
            def loop(xr, d):
                lo, hi, w = (np.interp(-xr, -a[:, 0], a[:, c]) for c in (1, 2, 3))
                r = []
                for t in np.arange(k)/k*2*math.pi + math.pi/k:
                    cx, sz = math.cos(t), math.sin(t)
                    x = (w+d)*np.sign(cx)*abs(cx)**(2/3.6)
                    z = np.sign(sz)*abs(sz)**(2/(3.6 if sz < 0 else 3.0))
                    z = (lo+hi)/2 + ((hi-lo)/2+d)*z
                    x *= 1 - .10*max(0, (z-(lo+hi)/2)/(hi-lo)*2)
                    r.append(W(x, xr, z))
                return r[::-1]
            A(bone, "plastic", K.grid([loop(172, -.001), loop(171, .003), loop(147, .003), loop(146, -.001)], True, True, True), 2)
        R_ = np.array([W(0, -209.5, .770) - W(0, -212.5, .700)])[0]
        up_ = R_/np.linalg.norm(R_)
        nn_ = np.cross(up_, [1.0, 0, 0])
        cc_ = W(0, -211.5, .733) - nn_*.0015 if nn_[1] > 0 else W(0, -211.5, .733) + nn_*.0015
        A(bone, "decal", Mesh([cc_ + np.array([1.0, 0, 0])*a + up_*b for a, b in ((0, -.026), (.026, 0), (0, .026), (-.026, 0))], [(0, 1, 2, 3)]), 1, tag="ifa")
        # Keder + Traegerblech
        for s in (-1, 1):
            p = [W(s*(r[3]*(1-abs(1-.024/(r[2]-r[1]))**3.6)**(1/3.6) + .0008), r[0], r[1]+.012) for r in rows[2:-2]]
            if K.L <= 1:
                A(bone, "chrome", K.tube(p, .0032, 6, smooth=False), 1)
        A(bone, "black", K.box(W(0, 130, .640), (.190, .620, .012), bev=.003), 2)

    def fender(self, bone, mat, c, r, a0, a1, w=.056, drop=.030, seg=40, flap=True, crown=.012, maxL=4):
        """Kotfluegel: Bogen um Achse X. Winkel in Grad, 0 = vorne, 90 = oben."""
        K, A = self, self.add
        pts = [(-1, -drop), (-1, -drop*.45), (-.94, -.004), (-.75, crown*.45), (-.45, crown*.85), (0, crown), (.45, crown*.85), (.75, crown*.45), (.94, -.004), (1, -drop*.45), (1, -drop)]
        if K.L >= 2:
            pts = [pts[i] for i in (0, 2, 5, 8, 10)]
        s = K.n(seg, 5)
        rings_o, rings_i = [], []
        for t in np.radians(np.linspace(a0, a1, s+1)):
            u = np.array([0, math.cos(t), math.sin(t)])
            e = min(1, 6*min(abs(t-math.radians(a0)), abs(t-math.radians(a1)))/1.0 + .55)
            rings_o.append([np.array(c) + np.array([w*x*(.9+.1*e), 0, 0]) + u*(r + y) for x, y in pts])
            rings_i.append([np.array(c) + np.array([w*x*(.9+.1*e)*(1-.0015/w), 0, 0]) + u*(r + y - .0018) for x, y in pts])
        rings = [o + i[::-1] for o, i in zip(rings_o, rings_i)] if K.L <= 2 else rings_o
        m = K.grid(rings, K.L <= 2, K.L <= 2, K.L <= 2)
        mid = rings_o[s//2]
        # Orientierung pruefen: Aussenflaeche nach aussen
        k = len(rings[0])
        q = m.f[(s//2)*(k if K.L <= 2 else k-1) + len(pts)//2]
        n = np.cross(m.v[q[1]]-m.v[q[0]], m.v[q[2]]-m.v[q[0]])
        if n @ (np.array(mid[len(pts)//2]) - np.array(c)) < 0:
            m = m.flipped()
        A(bone, mat, m if K.L <= 2 else join([m, m.flipped()]), maxL)
        if flap:
            t = math.radians(flap if flap is not True else a1)
            u = np.array([0, math.cos(t), math.sin(t)])
            d = np.array([0, -math.sin(t), math.cos(t)]) * (1 if a1 > a0 else -1)
            base = np.array(c) + u*(r - .004)
            rg = []
            for q, ww, out in ((-.018, .92, .004), (.0, .95, .003), (.035, 1.02, .012), (.062, 1.10, .030), (.080, 1.0, .046)):
                g = [base + d*q + u*(out + .010*(1 - x**2)) + np.array([w*ww*x, 0, 0]) for x in (-1, -.6, 0, .6, 1)]
                rg.append(g + [e - u*.003 for e in g[::-1]])
            A(bone, "rubber", K.grid(rg, True, True, True), 3)

    def rear_fender(self, bone="misc_k", mat="paint"):
        K, A = self, self.add
        c = W(0, 2, .312)
        self.fender(bone, mat, c, .318, 2, 192, w=.058, seg=52)
        for s in (-1, 1):
            A(bone, "steel", K.tube([W(.060*s, 0, .622), W(.088*s, 0, .634)], .005, 8, 2), 1)

    TAIL_END = (.085, -215, .636)        # Ende der oberen Rahmenrohre

    def rear_lights(self, bone="chassis", carrier=True):
        """Runde Ruecklichteinheit, Blinker, Kennzeichen."""
        K, A = self, self.add
        c = W(0, -372, .555)
        d = np.array([0, -1, -.05])
        if carrier:
            # Halter: zwei Rohre von den Rahmenenden zur Lampenplatte, Strebe zum Schutzblech
            ex, ey, ez = self.TAIL_END
            for q in (-1, 1):
                A(bone, "black", K.tube([W(ex*q, ey + 30, ez - .010), W(ex*q*.92, ey - 25, ez - .018), W(.040*q, -315, .588), W(.016*q, -342, .562)], .0075, 10, 12), 3)
                K.bolt(W(ex*q + .006*q, ey + 22, ez - .010), (q, 0, 0), .0060, .005)
            A("misc_k", "black", K.tube([W(0, -196, .561), W(0, -225, .568), W(0, -300, .560), W(0, -342, .550)], .0070, 10, 10, flat=.6), 2)
            K.bolt(W(0, -200, .563), (0, -.6, .8), .0060, .004, bone="misc_k")
            A(bone, "black", K.box(W(0, -338, .545), (.050, .012, .090), bev=.003), 2)
        A(bone, "plastic", K.lathe([(-.030, .022), (-.026, .040), (-.004, .058), (.020, .0605), (.024, .0605)], c, d, 40, lo=8, cap0=True), 3)
        dome = [(.022, .0590), (.050, .0585), (.055, .0560), (.0575, .045), (.0590, 0)]
        # obere Haelfte Bremslicht, untere Haelfte Schlusslicht
        k = K.n(20, 5)
        F = frame(d)
        for lo, hi, lb in ((0, math.pi, "brakelight_l"), (math.pi, 2*math.pi, "taillight_l")):
            up = np.array([0, 0, 1.0])
            up = up - d*(up @ d)/(d @ d)
            up /= np.linalg.norm(up)
            sx = np.cross(up, d)
            sx /= np.linalg.norm(sx)
            a = np.linspace(lo, hi, k+1)
            rg = [[c + d*z + r*(math.cos(t)*sx + math.sin(t)*up) for t in a] for z, r in dome]
            uv = lambda i, j, rg=rg: self._lens_uv(rg[i][j], c, sx, up, .062, (.25, .25))
            m = K.grid(rg, False, uv=uv)
            n = np.cross(m.v[m.f[0][1]]-m.v[m.f[0][0]], m.v[m.f[0][2]]-m.v[m.f[0][0]])
            if n @ (m.v[m.f[0][0]] - c) < 0:
                m = m.flipped()
            A(bone, "light", m, 4, light=lb)
        # Rechteckiger Rueckstrahler mit Steg, zwei Schlitzschrauben
        up = np.array([0, -.05, 1.0])/np.linalg.norm([.05, 1])
        if K.L <= 1:
            for q in (-1, 1):
                A(bone, "reflector_red", K.box(c + d*.0590 + up*.0168*q, (.112, .0070, .0026), rotmat((1, 0, 0), .05), bev=.0006), 1)
                A(bone, "reflector_red", K.box(c + d*.0580 + np.array([.0548*q, 0, 0]), (.0026, .0070, .0340), rotmat((1, 0, 0), .05), bev=.0006), 1)
                self.slot(c + d*.0560 + np.array([.0385*q, 0, 0]) - up*.0262, d, .0030, .0040, bone=bone)
        A(bone, "chrome", K.lathe([(.020, .0600), (.020, .0622), (.026, .0622), (.026, .0600)], c, d, 40), 1)
        for s in (-1, 1):
            A(bone, "black", K.tube([W(.02*s, -335, .520), W(.105*s, -338, .515)], .0055, 8, 2), 2)
            self.indicator(bone, W(.135*s, -338, .515), (0, -1, 0), "indicator_lr" if s < 0 else "indicator_rr")
        # Kennzeichen
        n = np.array([0, -.94, .34])
        R = np.stack([[-1, 0, 0], np.cross(n, [-1, 0, 0]), n], 1)
        pc = W(0, -362, .435)
        A(bone, "plastic", K.box(pc - n*.004, (.136, .112, .005), R, bev=.002), 3)
        hw, hh = .0640, .0525
        v = [pc + R @ np.array(q) for q in ((-hw, -hh*.62, 0), (hw, -hh*.62, 0), (hw, hh*.62, 0), (-hw, hh*.62, 0))]
        A(bone, "plate", Mesh(v, [(0, 1, 2, 3)], [[(1, 0), (0, 0), (0, 1), (1, 1)]]), 2)
        A(bone, "black", K.box(W(0, -340, .478), (.040, .008, .060), bev=.001), 2)

    @staticmethod
    def _lens_uv(p, c, sx, up, r, cell):
        """UV in einem Viertel des Lichtatlas; cell = Zellmitte."""
        q = np.asarray(p) - c
        return (cell[0] + (q @ sx)/r*.235, cell[1] - (q @ up)/r*.235)

    def indicator(self, bone, c, d, lb, stalk=None):
        K, A = self, self.add
        d = np.asarray(d, float)
        A(bone, "plastic", K.lathe([(-.040, .009), (-.038, .017), (-.022, .029), (0, .0360), (.006, .0370)], c, d, 24, lo=6, cap0=True), 3)
        up = np.array([0, 0, 1.0])
        sx = np.cross(up, d)
        prof = [(.005, .0360), (.017, .0350), (.026, .0300), (.031, .0190), (.033, 0)]
        s = K.n(24, 6)
        F = frame(d)
        def uv(i, j):
            t = j/s*2*math.pi
            r = prof[i][1]
            p = c + r*(math.cos(t)*F[:, 0] + math.sin(t)*F[:, 1])
            return self._lens_uv(p, c, sx, up, .037, (.75, .25))
        A(bone, "light", K.lathe(prof, c, d, 24, lo=6, uvs=uv), 3, light=lb)

    def rack(self, bone="misc_c"):
        K, A = self, self.add
        r = .0068
        A(bone, "chrome", K.tube([W(-.098, -190, .640), W(-.100, -222, .700), W(-.100, -214, .815), W(-.088, -210, .850), W(-.055, -209, .860), W(.055, -209, .860), W(.088, -210, .850), W(.100, -214, .815), W(.100, -222, .700), W(.098, -190, .640)], r, 12, 48))
        A(bone, "chrome", K.tube([W(-.095, -150, .640), W(-.098, -260, .642), W(-.095, -400, .650), W(-.075, -432, .652), W(.075, -432, .652), W(.095, -400, .650), W(.098, -260, .642), W(.095, -150, .640)], r, 12, 40))
        for xr in (-300, -365):
            A(bone, "chrome", K.cyl(W(-.097, xr, .646), W(.097, xr, .646), .0050, 10), 2)
        for x in (-.035, .035):
            A(bone, "chrome", K.cyl(W(x, -245, .644), W(x, -428, .653), .0045, 10), 2)
        for s in (-1, 1):
            A(bone, "steel", K.box(W(.098*s, -195, .640), (.006, .040, .020), bev=.002), 1)

    # ================================================================ Schwinge
    def swingarm(self):
        K, A = self, self.add
        b = "swingarm"
        for s in (-1, 1):
            A(b, "frame", K.tube([W(.070*s, 435, .285), W(.080*s, 330, .284), W(.092*s, 200, .280), W(.094*s, 60, .275), W(.092*s, -28, .273)], [.0165, .0165, .0155, .0145, .0130], 14, 14, flat=.8), 3)
            A(b, "steel", K.cyl(W(.060*s, 0, .273), W(.116*s, 0, .273), .0075, 12), 2)
            K.bolt(W(.108*s, 0, .273), (s, 0, 0), .0105, .012, bone=b)
            A(b, "steel", K.box(W(.106*s, 18, .273), (.006, .050, .016), bev=.002), 1)
            # Federbein: Huelse, Feder, Daempfer
            t, e = W(.112*s, 163, .600), W(.112*s, 98, .305)
            q = lambda f: t + (e - t)*f
            A("chassis", "chrome", K.lathe([(0, .012), (.004, .0205), (.012, .0225), (.165, .0225), (.168, .0200)], t, e-t, 28, lo=6, cap0=True, cap1=True), 3)
            A(b, "frame", K.lathe([(0, .0175), (.150, .0175), (.156, .012), (.168, .010)], q(.42), e-t, 24, lo=6, cap0=True, cap1=True), 3)
            A(b, "chrome", self.spring(q(.36), q(.52), .0165, .0026, 6), 0)
            A(b, "steel", K.cyl(e - [.014*s, 0, 0], e + [.014*s, 0, 0], .011, 14, .001), 2)
            K.bolt(e + [.014*s, 0, 0], (s, 0, 0), .0075, .008, bone=b)
        A(b, "frame", K.cyl(W(-.072, 435, .285), W(.072, 435, .285), .019, 18), 2)
        A(b, "frame", K.cyl(W(-.078, 325, .284), W(.078, 325, .284), .013, 14), 2)
        # Bremsankerplatte links mit Hebel und Bowdenzug
        A(b, "alu", K.lathe([(-.008, .072), (-.008, .076), (.006, .076), (.011, .070), (.014, .030), (.020, .022), (.020, 0)], W(-.047, 0, .273), (-1, 0, 0), 44, lo=8), 2)
        A(b, "steel", K.tube([W(-.058, 32, .232), W(-.074, 30, .220), W(-.078, 24, .190), W(-.080, 20, .165)], [.008, .008, .006, .005], 8, 8, flat=.6), 1)
        A(b, "steel", K.tube([W(-.080, 22, .168), W(-.092, 200, .232), W(-.090, 400, .262)], .0025, 6, 10), 1)
        A(b, "alu", K.tube([W(-.062, 48, .235), W(-.085, 90, .262)], .007, 8, 2, flat=.5), 1)
        # Kettenkasten rechts + geriffelte Kettenschutzschlaeuche
        A(b, "plastic", K.lathe([(0, .064), (.002, .074), (.022, .074), (.027, .068), (.028, .026)], W(.047, 0, .273), (1, 0, 0), 40, lo=8, cap1=True), 3)
        for (y0, z0, y1, z1) in ((508, .322, 62, .328), (506, .250, 62, .218)):
            p0, p1 = W(.064, y0, z0), W(.062, y1, z1)
            l = np.linalg.norm(p1-p0)
            if K.L <= 1:
                n = 46 if K.L == 0 else 24
                pr = []
                for i in range(n):
                    z = l*i/n
                    pr += [(z, .0118), (z + l/n*.30, .0146), (z + l/n*.60, .0146), (z + l/n*.90, .0118)]
                A(b, "rubber", K.lathe(pr, p0, p1-p0, 16, cap0=True, cap1=True), 1)
            else:
                A(b, "rubber", K.lathe([(0, .0140), (l, .0140)], p0, p1-p0, 12, cap0=True, cap1=True), 3)

    # ================================================================ Gabel
    FX = .073

    def forks(self):
        K, A = self, self.add
        u, l = "forks_u", "forks_l"
        for s in (-1, 1):
            x = self.FX*s
            A(u, "chrome", K.cyl(FK(x, .20), FK(x, .672), .0140, 20, .001), 3)
            A(u, "steel", K.lathe([(0, .0150), (.004, .0150), (.006, .0115), (.006, 0)], FK(x, .671), FU, 16), 1)
            # Faltenbalg
            z0, z1 = .232, .505
            if K.L <= 1:
                n = 19
                pr = [(z0, .0205), (z0+.010, .0205)]
                w = (z1 - z0 - .022)/n
                for i in range(n):
                    r = .0265 - .0025*i/n
                    z = z0 + .011 + w*i
                    pr += [(z + w*.10, r*.76), (z + w*.50, r), (z + w*.62, r)]
                pr += [(z1-.008, .0195), (z1, .0195), (z1, .0140)]
                A(u, "rubber", K.lathe(pr, FK(x, 0), FU, 24, cap0=True), 1)
            else:
                A(u, "rubber", K.lathe([(z0, .0205), (z1, .0205)], FK(x, 0), FU, 14, lo=5, cap0=True, cap1=True), 4)
            # Gleitrohr mit Achsaufnahme
            A(l, "alu", K.lathe([(-.026, .010), (-.022, .0165), (.030, .0175), (.040, .0185), (.222, .0190), (.226, .0232), (.240, .0232)], FK(x, 0), FU, 24, lo=6, cap0=True, cap1=True), 4)
            A(l, "steel", K.cyl(FK(x*.62, 0), FK(x + .026*s, 0), .0075, 12), 2)
            K.bolt(FK(x + .018*s, 0), (s, 0, 0), .0105, .010, bone=l)
            A(l, "alu", K.box(FK(x, .182, .0), (.026, .040, .020), rotmat((1, 0, 0), RAKE), bev=.003), 1)
            # Scheinwerferhalter und Blinker vorne
            A(u, "black", K.tube([FK(x, .575, 0), W(.060*s + x*.35, 1028, .806)], .006, 8, 3, flat=.6), 2)
            A(u, "black", K.tube([FK(x, .565, .004), W(.120*s, 1010, .800), W(.150*s, 1012, .800)], .0058, 8, 6), 2)
            self.indicator(u, W(.155*s, 1016, .800), (0, 1, 0), "indicator_lf" if s < 0 else "indicator_rf")
        A(u, "steel", K.cyl(FK(0, .512, -FORK_OFF), FK(0, .668, -FORK_OFF), .0120, 14), 1)       # Lenkschaft
        # Gabelbruecken
        def clamp(t, th, y0, y1, bone, mat="black"):
            o = rounded([(-self.FX-.021, y0+.030), (-self.FX-.021, y1), (self.FX+.021, y1), (self.FX+.021, y0+.030), (.030, y0), (-.030, y0)], .014, 3)
            return K.plate(o, 0, th, .002, lambda a, b, z: FK(a, t + z, b))
        A(u, "black", clamp(.518, .026, -.062, .021, u), 3)
        A(u, "black", clamp(.648, .012, -.060, .021, u), 3)
        A(u, "chrome", K.lathe([(0, .0140), (.008, .0140), (.011, .0110), (.011, 0)], FK(0, .660, -FORK_OFF), FU, 6, lo=6), 1)
        # Bremsankerplatte vorne (links) mit Zug
        A(l, "alu", K.lathe([(-.008, .064), (-.008, .068), (.005, .068), (.010, .062), (.012, .026), (.016, .020), (.016, 0)], W(-.0465, 1210, .273), (-1, 0, 0), 40, lo=8), 2)
        A(l, "steel", K.tube([W(-.062, 1176, .300), W(-.066, 1168, .332)], [.007, .005], 8, 2), 1)
        A(l, "rubber", K.tube([W(-.066, 1168, .332), W(-.070, 1140, .420), W(-.072, 1105, .520)], .0032, 6, 8), 1)
        # Bremszug / Tachowelle an der oberen Gabel
        A(u, "rubber", K.tube([W(-.072, 1105, .520), W(-.080, 1070, .640), W(-.070, 1050, .760), W(-.090, 1010, .900)], .0032, 6, 14), 1)
        A(u, "rubber", K.tube([W(.045, 1190, .330), W(.050, 1160, .480), W(.052, 1110, .640), W(.052, 1080, .760), W(.045, 1040, .890)], .0032, 6, 16), 1)

    def front_fender(self, bone="misc_g", mat="paint"):
        K, A = self, self.add
        self.fender(bone, mat, FRONT_AXLE, .303, 42, 192, w=.054, seg=46)
        for s in (-1, 1):
            A(bone, "steel", K.tube([FK(.070*s, .182, -.010), W(.056*s, 1128, .540), W(.046*s, 1160, .580)], .0045, 8, 6, flat=.6), 2)
            A(bone, "steel", K.tube([FK(.070*s, .020, -.012), W(.060*s, 1040, .270), W(.053*s, 930, .235)], .0032, 6, 8), 2)

    def headlight(self, bone="misc_f"):
        K, A = self, self.add
        c = W(0, 1112, .800)
        d = np.array([0, 1, -.02])
        A(bone, "plastic", K.lathe([(-.096, .020), (-.094, .038), (-.078, .058), (-.045, .0725), (-.012, .0775), (0, .0780)], c, d, 44, lo=8, cap0=True), 4)
        A(bone, "chrome", K.lathe([(-.012, .0785), (-.010, .0808), (.006, .0808), (.014, .0770), (.014, .0715), (.008, .0700)], c, d, 44, lo=8), 3)
        self.lens(bone, c + d*.008, d, .0705, .012)
        self.reflector(bone, c, d)
        A(bone, "chrome", K.box(c + d*.0165 + [0, 0, -.0745], (.012, .006, .010), bev=.001), 1)
        for s in (-1, 1):
            K.bolt(W(.078*s, 1070, .800), (s, 0, 0), .007, .006, bone=bone)

    def reflector(self, bone, c, d, k=1.0):
        """Spiegel und Gluehlampe hinter dem durchsichtigen Glas."""
        K, A = self, self.add
        A(bone, "reflector", K.lathe([(z*k, r*k) for z, r in ((.006, .0700), (-.012, .062), (-.030, .044), (-.040, .020), (-.041, 0))], c, d, 32), 4)
        A(bone, "chrome", K.lathe([(-.040*k, .011), (-.030*k, .011), (-.028*k, .0085), (-.028*k, 0)], c, d, 18), 1)
        A(bone, "plate_white", K.lathe([(-.028*k, .0050), (-.022*k, .0085), (-.014*k, .0095), (-.007*k, .0070), (-.004*k, 0)], c, d, 18), 1)

    def lens(self, bone, c, d, r, dome, lb="headlight_l", cell=(.25, .75), maxL=4):
        K = self
        prof = [(0, r), (dome*.45, r*.86), (dome*.80, r*.55), (dome, 0)]
        F = frame(d)
        s = K.n(36, 8)
        up = np.array([0, 0, 1.0])
        sx = np.cross(up, d)
        def uv(i, j):
            t = j/s*2*math.pi
            p = c + prof[i][1]*(math.cos(t)*F[:, 0] + math.sin(t)*F[:, 1])
            return self._lens_uv(p, c, sx, up, r*1.02, cell)
        self.add(bone, "light", K.lathe(prof, c, d, 36, lo=8, uvs=uv), maxL, light=lb)

    # ================================================================ Lenker
    BAR = [(0, 936, .905), (.050, 936, .905), (.090, 928, .920), (.130, 905, .975), (.165, 880, 1.018), (.205, 858, 1.033), (.245, 832, 1.034), (.360, 758, 1.022)]

    def handlebar(self, bone="misc_d", bar=None, mat="chrome", brace=False):
        K, A = self, self.add
        bar = bar or self.BAR
        p = [W(-x, a, b) for x, a, b in bar[:0:-1]] + [W(x, a, b) for x, a, b in bar]
        A(bone, mat, K.tube(p, .0110, 14, 56), 4)
        for s in (-1, 1):
            A(bone, "alu", [K.box(W(.040*s, 936, .890), (.022, .034, .034), rotmat((1, 0, 0), RAKE), bev=.004), K.box(W(.040*s, 936, .915), (.022, .030, .012), rotmat((1, 0, 0), RAKE), bev=.003)], 2)

    def controls(self, bone="handlebars"):
        """Griffe, Hebel, Schalter, Instrumente: bleiben bei jedem Lenker."""
        K, A = self, self.add
        for s in (-1, 1):
            a, b = W(.236*s, 838, 1.034), W(.366*s, 754, 1.0215)
            d = (b-a)/np.linalg.norm(b-a)
            if K.L <= 1:
                l = np.linalg.norm(b-a)
                A(bone, "rubber", K.lathe([(-.004, .0120), (-.004, .0200), (-.002, .0206), (.003, .0206), (.005, .0165), (.009, .0160)], a, d, 26, cap0=True), 1)
                A(bone, "rubber", K.lathe([(l-.010, .0160), (l-.006, .0176), (l+.001, .0176), (l+.006, .0140), (l+.006, 0)], a, d, 26, cap0=True), 1)
                nb, na = 9, 8            # Gummibloecke: laengs x umlaufend
                Fg, w = frame(d), (l - .018)/9
                ang = [(j + q)/na*2*math.pi for j in range(na) for q in ((.05, .17, .83, .95) if K.L == 0 else (.10, .90))]
                hi_ = [0, 1, 1, 0] if K.L == 0 else [1, 1]
                rg = []
                for i in range(nb):
                    for q, on in ((.02, 0), (.12, 1), (.80, 1), (.90, 0)):
                        z = .008 + w*(i + q)
                        rg.append([a + d*z + (.0150 + .0018*(on and hi_[k_ % len(hi_)]))*(math.cos(t)*Fg[:, 0] + math.sin(t)*Fg[:, 1]) for k_, t in enumerate(ang)])
                A(bone, "rubber", K.grid(rg, True, True, True), 1)
            else:
                A(bone, "rubber", K.cyl(a, b, .0165, 12), 4)
            # Armatur
            c = W(.205*s, 859, 1.030)
            R = frame(d, (0, 0, 1))
            A(bone, "plastic", K.box(c, (.046, .040, .044), R, bev=.005), 3)
            A(bone, "plastic", K.lathe([(-.006, .0100), (-.006, .0235), (.006, .0235), (.006, .0100)], c + d*.027, d, 26), 2)
            # Schalterflaeche zum Fahrer geneigt: Lichtschalter, Blinkerschieber, Hupe
            nf = np.array([0, -.62, .78])
            ex = d*s
            uy = np.cross(nf, ex)
            fc = c + nf*.0225
            Rf = np.stack([ex, uy, nf], 1)
            A(bone, "plastic", K.box(fc - nf*.004, (.040, .034, .012), Rf, bev=.0025), 2)
            if K.L <= 1:
                self.quad(bone, "sw_l" if s < 0 else "sw_r", fc + nf*.0023, ex, uy, .0360, .0300, 1)
                A(bone, "darkalu", K.box(fc + nf*.0040 + uy*.0070, (.0130, .0070, .0050), Rf, bev=.0012), 1)
                A(bone, "darkalu", K.box(fc + nf*.0040 - uy*.0065, (.0100, .0060, .0050), Rf, bev=.0012), 1)
                A(bone, "darkalu" if s < 0 else "redplug", K.lathe([(0, .0078), (.005, .0078), (.007, .0066), (.0075, 0)], c + [-.004*s, -.020, -.014], (0, -1, -.25), 20, cap0=True), 1)
                for q in (-1, 1):
                    self.slot(c + ex*.017*q - np.array([0, 0, .0215]), (0, 0, -1), .0030, .002, bone=bone)
            # Hebel mit Kugelende
            h = [W(.195*s, 882, 1.026), W(.225*s, 896, 1.022), W(.285*s, 868, 1.010), W(.350*s, 822, .996), W(.372*s, 806, .992)]
            A(bone, "alu", K.tube(h, [.0075, .0070, .0058, .0052, .0050], 10, 18, flat=.65), 2)
            A(bone, "alu", K.lathe([(-.0075, 0), (-.005, .0060), (0, .0082), (.005, .0060), (.0075, 0)], h[-1], (s, -.5, 0), 12, lo=6), 1)
            A(bone, "alu", K.box(W(.198*s, 876, 1.028), (.022, .026, .018), R, bev=.004), 2)
            A(bone, "steel", K.lathe([(-.0015, .0052), (.001, .0052), (.004, .0045), (.004, 0)], W(.197*s, 884, 1.037), (0, 0, 1), 6, lo=6), 1)
            A(bone, "steel", K.lathe([(0, .0046), (.006, .0046), (.007, .0062), (.013, .0062), (.013, .0036)], W(.188*s, 884, 1.026), (-s, .25, -.25), 12), 1)
            A(bone, "rubber", K.tube([W(.182*s, 886, 1.024), W(.130*s, 930, .985), W(.080*s, 965, .930), W(.055*s, 960, .850), W(.030*s, 935, .770)], .0033, 6, 20), 1)
        # Tacho und Drehzahlmesser
        for s, g in ((-1, 0), (1, 1)):
            c = W(.046*s, 1010, .915)
            d = np.array([0, -.60, .80])
            A(bone, "plastic", K.lathe([(-.062, .014), (-.060, .026), (-.040, .0320), (.004, .0335), (.010, .0335)], c, d, 32, lo=8, cap0=True), 3)
            A(bone, "chrome", K.lathe([(.006, .0335), (.008, .0350), (.013, .0345), (.0145, .0320), (.012, .0305)], c, d, 32), 1)
            seg = K.n(48, 8)
            A(bone, "black", K.lathe([(.0098, .0312), (.0128, .0308), (.0128, .0316)], c, d, 40).flipped(), 1)
            A(bone, "glass", K.lathe([(.0134, .0318), (.0142, .022), (.0146, 0)], c, d, 40, lo=8), 1)
            A(bone, "rubber", K.lathe([(-.0635, .0062), (-.060, .0140)], c, d, 16, cap0=True), 1)
            K.bolt(W(.030*s, 936, .892), (0, -.1, 1), .0055, .004, bone=bone)
            up = np.array([0, .80, .60])
            sx = np.cross(up, d)
            q = [c + d*.0118 + .0312*(math.cos(t)*sx + math.sin(t)*up) for t in np.arange(seg)/seg*2*math.pi]
            uv = [(.25 + .5*g + .24*math.cos(t), .5 - .48*math.sin(t)) for t in np.arange(seg)/seg*2*math.pi]
            m = Mesh(q, [tuple(range(seg))], [uv])
            n = np.cross(m.v[1]-m.v[0], m.v[2]-m.v[0])
            A(bone, "dial", m if n @ d > 0 else m.flipped(), 2)
            A(bone, "black", K.box(W(.030*s, 965, .888), (.026, .080, .005), rotmat((1, 0, 0), -.12), bev=.001), 2)
        # Plakette ueber der Lenkerklemmung
        nb_ = np.array([0, -.34, .94])
        pc = W(0, 936, .9265)
        ub = np.cross(nb_, [1.0, 0, 0])
        Rb = np.stack([[1.0, 0, 0], ub, nb_], 1)
        A(bone, "black", K.box(pc, (.066, .040, .008), Rb, bev=.002), 2)
        self.quad(bone, "plaque", pc + nb_*.0043, (1, 0, 0), ub, .056, .020, 1)
        for s in (-1, 1):
            A(bone, "black", K.box(pc + np.array([.040*s, 0, 0]), (.017, .046, .011), Rb, bev=.002), 1)
            for q in (-1, 1):
                A(bone, "steel", K.lathe([(0, .0046), (.004, .0046), (.004, 0)], pc + np.array([.040*s, 0, 0]) + nb_*.0052 + ub*.0145*q, nb_, 6, lo=6), 1)

    def mirror_round(self, bone, s, mat="plastic", up=.150):
        K, A = self, self.add
        b = W(.210*s, 860, 1.050)
        m = W(.300*s, 832, 1.050 + up)
        A(bone, "chrome", K.tube([b, b + [0, 0, .030], W(.232*s, 858, 1.052 + up*.55), m - [.010*s, -.012, .010]], .0040, 8, 14), 2)
        d = np.array([.10*s, -1, .02])
        A(bone, mat, K.lathe([(-.022, .010), (-.020, .030), (-.010, .050), (0, .0560), (.006, .0565), (.008, .0535)], m, d, 32, lo=8, cap0=True), 3)
        A(bone, "mirror", K.lathe([(.0079, .0540), (.0085, .030), (.0088, 0)], m, d, 32, lo=8), 3)

    # ================================================================ Auspuff
    HEADER = [(0, 783, .392), (.004, 815, .372), (.014, 838, .320), (.030, 832, .250), (.060, 796, .200), (.104, 742, .184), (.138, 690, .190)]

    def header(self, bone, r=.0135, mat="chrome", pts=None, tail=()):
        K, A = self, self.add
        o, d, fw = self.cyl_frame()
        p = [o + fw*.052 + d*.018] + [W(*q) for q in (pts or self.HEADER)[1:]] + [W(*q) for q in tail]
        A(bone, mat, K.tube(p, r, 18, 40), 3)
        A(bone, "steel", K.lathe([(-.006, r+.002), (-.006, r+.010), (.004, r+.010), (.004, r+.002)], p[0], fw, 20), 1)

    def exhaust_stock(self, bone="misc_a"):
        K, A = self, self.add
        self.header(bone)
        a, b = W(.138, 692, .190), W(.180, -160, .328)
        l = np.linalg.norm(b-a)
        f = .74*l
        A(bone, "exhaust", K.lathe([(0, .0155), (.010, .0165), (.080, .024), (.170, .0340), (.200, .0350), (f, .0350)], a, b-a, 32, lo=8, cap0=True), 4)
        A(bone, "chrome", K.lathe([(f-.012, .0352), (f-.012, .0378), (f+.012, .0378), (f+.012, .0352)], a, b-a, 32), 2)
        A(bone, "chrome", K.lathe([(f, .0356), (l-.020, .0356), (l-.006, .0325), (l, .0240), (l, .0110), (l+.022, .0110), (l+.022, .0092), (l-.005, .0092), (l-.005, 0)], a, b-a, 32, lo=8), 4)
        A(bone, "steel", K.lathe([(-.010, .0172), (-.010, .0195), (.004, .0195), (.004, .0172)], a, b-a, 20), 1)
        q = lambda t: a + (b-a)*t
        A(bone, "black", K.tube([q(.70) + [-.020, 0, .022], q(.70) + [-.040, .045, .070], W(.119, 192, .330)], .0060, 8, 6), 2)
        K.bolt(q(.735) + [0, 0, .038], (0, 0, 1), .005, .010, bone=bone)


# ==================================================================== Baugruppen
def stock_body(L):
    b = Builder(L)
    b.chassis_static()
    b.tank()
    b.engine()
    b.cylinder("misc_j")
    b.intake()
    b.cover(-1)
    b.cover(1)
    b.seat()
    b.rear_fender()
    b.rear_lights()
    b.rack()
    b.swingarm()
    b.forks()
    b.front_fender()
    b.headlight()
    b.handlebar()
    b.controls()
    b.mirror_round("misc_e", -1)
    b.exhaust_stock()
    return b.parts


def stock_wheel(L, front):
    b = Builder(L)
    b.wheel(front)
    return b.parts
