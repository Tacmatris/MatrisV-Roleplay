"""StreetKing (umgebaute rote Simson S51): alle Bauteile, Bones und Tuningteile.

Masse sind reale Millimeter: xr = Abstand vor der Hinterachse, h = Hoehe ueber Boden.
Referenz: Radstand 1210, Laenge 1890, Sitzhoehe 775, Reifen 2.75-16 (d=546).
"""
import math
import numpy as np
from geom import Kit, Mesh, join, rotmat, frame, inset, closed_spline, spline, area2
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
SEAT_F = W(0, 285, 0.800)
SEAT_R = W(0, 10, 0.806)
GRIP = (0.300, 800, 0.997)
PIVOT = W(0, 435, 0.285)
HELMET = W(.022, 292, 0.7645)     # Aufstandspunkt des Helms auf der Bank

# Name, Eltern-Bone, globale Position, X-Drehung (rad)
BONES = [
    ("chassis", None, (0, 0, 0), 0),
    ("bodyshell", "chassis", (0, 0, 0), 0),
    ("seat_f", "chassis", SEAT_F, 0),
    ("seat_r", "chassis", SEAT_R, 0),
    ("engine", "chassis", W(0, 640, .30), 0),
    ("overheat", "chassis", W(.06, 760, .43), 0),
    ("overheat_2", "chassis", W(-.06, 760, .43), 0),
    ("petroltank", "chassis", W(0, 700, .70), 0),
    ("petrolcap", "chassis", W(0, 760, .82), 0),
    ("exhaust", "chassis", W(.180, -188, .333), 0),
    ("taillight_l", "chassis", W(0, -410, .560), 0),
    ("brakelight_l", "chassis", W(0, -410, .590), 0),
    ("indicator_lr", "chassis", W(-.150, -345, .530), 0),
    ("indicator_rr", "chassis", W(.150, -345, .530), 0),
    ("misc_a", "chassis", (0, 0, 0), 0),      # Serienauspuff
    ("misc_b", "chassis", (0, 0, 0), 0),      # Seriensitzbank
    ("extra_1", "chassis", HELMET, 0),        # Helm auf der Sitzbank, im Spiel als Extra 1 schaltbar
    ("misc_h", "chassis", (0, 0, 0), 0),      # Seitendeckel
    ("misc_i", "chassis", (0, 0, 0), 0),      # Ansauggeraeusch-Daempfer
    ("misc_j", "chassis", (0, 0, 0), 0),      # Serienzylinder
    ("misc_k", "chassis", (0, 0, 0), 0),      # Schutzblech hinten
    ("swingarm", "chassis", PIVOT, 0),
    ("wheel_lr", "swingarm", REAR_AXLE, 0),
    ("forks_u", "chassis", STEER, RAKE),
    ("headlight_l", "forks_u", W(0, 1125, .800), 0),
    ("indicator_lf", "forks_u", W(-.185, 1005, .855), 0),
    ("indicator_rf", "forks_u", W(.185, 1005, .855), 0),
    ("misc_f", "forks_u", STEER, RAKE),       # Serienscheinwerfer
    ("forks_l", "forks_u", STEER, RAKE),
    ("wheel_lf", "forks_l", FRONT_AXLE, 0),
    ("misc_g", "forks_l", STEER, RAKE),       # Serienkotfluegel vorne
    ("handlebars", "chassis", STEER, RAKE),
    ("hbgrip_l", "handlebars", W(-GRIP[0], *GRIP[1:]), 0),
    ("hbgrip_r", "handlebars", W(GRIP[0], *GRIP[1:]), 0),
    ("misc_d", "handlebars", STEER, RAKE),    # Serienlenker
    ("misc_e", "handlebars", STEER, RAKE),    # Serienspiegel
    ("chassis_dummy", "chassis", (0, 0, 0), 0),
]

LIGHT_ID = {"headlight_l": 1, "taillight_l": 3, "indicator_lf": 5, "indicator_rf": 6,
            "indicator_lr": 7, "indicator_rr": 8, "brakelight_l": 9}


# Umrisse der Konturaufkleber, Breite und Hoehe jeweils -.5 bis .5
AKF_O = np.array([(-.50, -.40), (-.36, -.50), (.30, -.50), (.36, -.38), (.47, -.38), (.50, .02), (.47, .50), (.10, .50), (.04, .36), (-.06, .50), (-.22, .50), (-.34, .20)])
BEAR_O = np.array([(-.50, -.42), (-.30, -.50), (.42, -.50), (.50, -.30), (.34, -.20), (.30, .02), (.40, .16), (.42, .38), (.30, .50), (.14, .42), (-.10, .42), (-.24, .50), (-.38, .38), (-.36, .14), (-.24, -.02), (-.30, -.18), (-.48, -.22)])
FIG_O = np.array([(-.42, -.50), (-.05, -.50), (.0, -.44), (.10, -.50), (.46, -.50), (.44, -.40), (.28, -.20), (.42, -.08), (.40, .08), (.30, .14), (.42, .24), (.36, .42), (.12, .50), (-.12, .50), (-.36, .42), (-.44, .24), (-.30, .14), (-.44, .04), (-.42, -.12), (-.28, -.22)])


class Part:
    def __init__(self, bone, mat, mesh, light=None, tag=""):
        self.bone, self.mat, self.mesh, self.light, self.tag = bone, mat, mesh, light, tag


class Builder(Kit):
    # Stuetzwerte, abgenommen an der entzerrten Seitenansicht
    # Tank: xr, oben, halbe Breite, unten, untere Kante
    TANK = [(908, .765, .045, .705, .716), (900, .785, .062, .698, .712), (880, .800, .082, .690, .713), (855, .8085, .102, .680, .708), (835, .811, .116, .672, .702),
            (760, .810, .124, .645, .680), (690, .807, .127, .618, .655), (630, .803, .128, .598, .634), (590, .799, .127, .594, .628), (555, .795, .126, .600, .632),
            (515, .790, .123, .618, .646), (485, .784, .119, .640, .662), (468, .772, .108, .660, .680), (460, .750, .085, .690, .700)]
    COVER_PX = [(418, 325), (430, 300), (460, 290), (510, 289), (550, 293), (575, 315), (587, 345), (583, 375), (565, 405), (540, 425), (510, 433), (480, 428), (455, 405), (432, 370), (418, 345)]
    COVER_C = (.4300, .5100)
    # Sitzbank: xr, unten, oben, halbe Breite
    SEAT = [(476, .690, .728, .078), (470, .678, .750, .094), (456, .671, .762, .104), (425, .668, .7655, .110), (360, .667, .7650, .114), (280, .667, .7630, .118), (200, .667, .7620, .121),
            (120, .667, .7625, .123), (40, .667, .7645, .124), (-30, .668, .7670, .123), (-80, .669, .7665, .120), (-115, .672, .7620, .113), (-138, .678, .7510, .102), (-150, .688, .7370, .084), (-154, .700, .7230, .060)]
    QUILT = .050
    # Reifenquerschnitt: quer, Radius
    TPROF = [(-.0185, .206), (-.0290, .212), (-.0345, .226), (-.0358, .238), (-.0335, .250), (-.0300, .2570),
             (-.0240, .2638), (-.0150, .2683), (-.0060, .2702), (.0060, .2702), (.0150, .2683), (.0240, .2638),
             (.0300, .2570), (.0335, .250), (.0358, .238), (.0345, .226), (.0290, .212), (.0185, .206)]
    TAIL_C = (-352, .578)      # Mitte der Ruecklichteinheit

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
        self.tyre()
        # Alufelge mit Tiefbett
        rim = [(-.0215, .2205), (-.0235, .2165), (-.0215, .2085), (-.0150, .2035), (0, .2015), (.0150, .2035), (.0215, .2085), (.0235, .2165), (.0215, .2205)]
        inner = [(.0215, .2205), (.0195, .2130), (0, .2075), (-.0195, .2130), (-.0215, .2205)]
        if K.L >= 2:
            rim = [rim[i] for i in (0, 2, 4, 6, 8)]
        K.add("wheel", "rim", K.lathe(rim, seg=72, lo=10).flipped(), 3)
        if K.L <= 1:
            K.add("wheel", "rim", K.lathe(inner, seg=72).flipped(), 1)
        # Vollnabe mit Kuehlrippen
        rb = .074 if front else .078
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
        a, b = W(-.004, 866, .640), W(-.004, 794, .592)
        A(ch, "alu", K.lathe([(0, .013), (.002, .0185), (.006, .0200), (.066, .0200), (.069, .0215), (.073, .0215), (.076, .0185)], a, b-a, 28, lo=6, cap0=True, cap1=True), 3)
        A(ch, "steel", [K.lathe([(z, .0202), (z, .0218), (z+.009, .0218), (z+.009, .0202)], a, b-a, 28) for z in (.020, .046)], 1)
        A(ch, "steel", K.box(W(0, 838, .642), (.074, .030, .004), rotmat((1, 0, 0), .60), bev=.001), 1)
        A(ch, "steel", K.cyl(W(0, 838, .640), W(0, 823, .664), .0070, 10), 1)
        A(ch, "rubber", K.lathe([(0, .0105), (.010, .0095), (.018, .0050), (.024, .0040)], b, b-a, 14, cap0=True), 1)
        # Sitztraeger, Streben, Schwingenaufnahme
        for s in (-1, 1):
            x = .092*s
            A(ch, "frame", K.tube([W(.02*s, 640, .655), W(.07*s, 575, .650), W(x, 480, .654), W(x, 200, .655), W(x, -120, .655), W(.088*s, -168, .660), W(.088*s, -206, .668)], .0100, 12, 22))
            A(ch, "frame", K.tube([W(x, 205, .652), W(.090*s, 330, .455), W(.080*s, 425, .322), W(.060*s, 448, .285)], .0100, 12, 14))
            A(ch, "frame", K.tube([W(.095*s, 262, .553), W(.110*s, 235, .420), W(.118*s, 200, .292)], .0075, 10, 10), 2)
            A(ch, "frame", K.tube([W(.095*s, 350, .405), W(.112*s, 262, .345), W(.118*s, 200, .292)], .0075, 10, 8), 2)
            A(ch, "frame", K.plate(rounded([(405, .235), (475, .235), (478, .330), (420, .335)], .012, 3), -.004, .004, 0, lambda a, b, y: W(.058*s+y, a, b)), 2)
            A(ch, "steel", K.cyl(W(.050*s, 435, .285), W(.103*s, 435, .285), .009, 12), 1)
            K.bolt(W(.103*s, 435, .285), (s, 0, 0), .009, .008)
            A(ch, "frame", K.box(W(.096*s, 163, .636), (.012, .034, .050), bev=.003), 2)
            A(ch, "steel", K.cyl(W(.088*s, -206, .668), W(.088*s, -214, .671), .0112, 14, .001), 2)
            K.bolt(W(.088*s, -214, .671), (0, -1, .35), .0062, .007)
            if s < 0 and K.L <= 1:
                a, b = W(-.0975, 257, .535), W(-.1080, 238, .437)
                u = (b - a)/np.linalg.norm(b - a)
                m = K.tube([W(.095*s, 262, .553), W(.110*s, 235, .420), W(.118*s, 200, .292)], .0075, 10, 10)
                f = self.onto(m, (a + b)/2 + [-.03, 0, 0], u, np.cross([1.0, 0, 0], u)*-1, (1, 0, 0), .0007)
                self.sticker(ch, "strip", self.rrect(.098, .0110, .001, 1), f, 1, step=.003)
            # Sozius-Fussrasten, hochgeklappt
            A(ch, "rubber", self.ribbed(W(.133*s, 204, .292), W(.139*s, 214, .398), .0145, 10), 3)
            A(ch, "steel", K.box(W(.128*s, 200, .284), (.026, .024, .034), bev=.002), 2)
            # Fahrer-Fussrasten
            A(ch, "frame", K.tube([W(.040*s, 520, .225), W(.095*s, 528, .230), W(.135*s, 530, .262), W(.165*s, 530, .270)], .0085, 10, 10), 2)
            A(ch, "rubber", self.ribbed(W(.160*s, 530, .270), W(.268*s, 530, .276), .0155, 10), 3)
        for xr, h in ((560, .650), (330, .655), (-95, .655)):
            A(ch, "frame", K.cyl(W(-.092, xr, h), W(.092, xr, h), .008, 10), 2)
        A(ch, "frame", K.box(W(0, 440, .235), (.120, .070, .050), bev=.008), 2)
        # Hauptstaender aus Alu, eingeklappt: zwei I-Profile mit breiten Fuessen
        for s in (-1, 1):
            p, q = W(.046*s, 462, .198), W(.112*s, 196, .186)
            d = (q-p)/np.linalg.norm(q-p)
            R = np.stack([np.cross(d, [0, 0, 1.0]), d, np.cross(np.cross(d, [0, 0, 1.0]), d)], 1)
            R[:, 0] /= np.linalg.norm(R[:, 0])
            R[:, 2] /= np.linalg.norm(R[:, 2])
            l = np.linalg.norm(q-p)
            A(ch, "alu", K.box((p+q)/2, (.006, l, .022), R, bev=.001), 3)
            for z in (-1, 1):
                A(ch, "alu", K.box((p+q)/2 + R[:, 2]*.0115*z, (.018, l, .004), R, bev=.001), 2)
            A(ch, "alu", K.box(q + d*.008, (.034, .020, .030), R, bev=.003), 2)
        A(ch, "alu", K.box(W(0, 330, .192), (.146, .016, .012), bev=.003), 2)
        A(ch, "alu", K.cyl(W(-.060, 466, .200), W(.060, 466, .200), .013, 12), 2)
        A(ch, "steel", self.spring(W(-.052, 455, .215), W(-.066, 330, .200), .0065, .0014, 16), 0)
        # Luftfilterkasten / Batteriefach zwischen den Deckeln
        A(ch, "plastic", K.plate(rounded([(330, .600), (322, .500), (395, .385), (500, .385), (565, .470), (582, .600)], .02, 3), -.072, .072, .006, lambda a, b, x: W(x, a, b)))
        self.horn()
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
        m = {0: 54, 1: 28, 2: 15, 3: 9, 4: 6}[K.L]
        n = {0: (12, 16, 10), 1: (6, 9, 5), 2: (3, 5, 3), 3: (2, 2, 2), 4: (1, 2, 1)}[K.L]
        rings = []
        for xr, top, hw, bot, lc in self.tank_rows(m):
            h = self.tank_ring(xr, top, hw, bot, lc, n)
            if K.L <= 1:                    # Kanten leicht brechen
                h = h.copy()
                for i in (n[0], n[0]+n[1]):
                    h[i] = h[i]*.7 + (h[i-1] + h[i+1])*.15
            r = [self.tank_point(x, xr, top, z) for x, z in h]
            r += [self.tank_point(-x, xr, top, z) for x, z in h[-2:0:-1]]
            rings.append(r)
        A("chassis", "livery", K.grid(rings, True, True, True), 4, tag="tank")
        # Umlaufender Schweissfalz unten
        if K.L <= 1:
            rows = self.tank_rows(40)[5:-3]
            for s in (-1, 1):
                p = [self.tank_point(s*hw*.70, xr, top, lc - .66*(lc-bot) - .0008) for xr, top, hw, bot, lc in rows]
                A("chassis", "paint", K.tube(p, .0034, 6, smooth=False, flat=.7), 1)
        # Tankdeckel: flacher schwarzer Teller, darauf der gewoelbte silberne Verschluss
        c = W(0, 745, .8085)
        d = np.array([0, .012, 1.0])
        A("chassis", "plastic", K.lathe([(-.004, .0530), (.004, .0545), (.009, .0540), (.0125, .0500), (.0130, .0360), (.0130, 0)], c, d, 48, lo=8), 3)
        A("chassis", "cap", K.lathe([(.012, .0325), (.0145, .0335), (.0195, .0332), (.0230, .0300), (.0255, .0220), (.0265, .0100), (.0267, 0)], c, d, 44, lo=8), 3)
        A("chassis", "black", K.lathe([(.0130, .0345), (.0142, .0345), (.0142, .0325)], c, d, 44), 0)
        if K.L == 0:
            for t in np.arange(6)/6*2*math.pi:        # Griffmulden am Tellerrand
                q = c + d*.0100 + .0515*np.array([math.cos(t), math.sin(t), 0])
                A("chassis", "black", K.box(q, (.012, .012, .004), rotmat((0, 0, 1), t), bev=.0015), 0)
        # Benzinhahn links unter dem Tank, silberner Hebel, durchsichtiger Schlauch
        x = -.078
        A("chassis", "alu", [K.lathe([(0, .0105), (.007, .0105), (.007, .0085), (.026, .0085), (.030, .0110), (.044, .0110), (.050, .0070)], W(x, 574, .604), (0, 0, -1), 14, cap0=True, cap1=True),
                             K.cyl(W(x-.006, 574, .567), W(x-.024, 574, .567), .0075, 12, .001)], 2)
        A("chassis", "chrome", K.tube([W(x-.021, 574, .567), W(x-.024, 560, .566), W(x-.026, 538, .570)], [.0050, .0045, .0055], 8, 6, flat=.5), 1)
        A("chassis", "black", K.lathe([(0, .0090), (.014, .0095), (.017, .0070), (.017, 0)], W(x, 574, .556), (0, 0, -1), 14, cap0=True), 1)
        A("chassis", "hose", K.tube([W(x+.008, 580, .566), W(-.052, 596, .545), W(-.034, 625, .500), W(-.022, 634, .462)], .0042, 8, 14), 1)
        A("chassis", "hose", K.lathe([(0, .004), (.004, .0085), (.024, .0085), (.028, .004)], W(-.044, 611, .522), (.4, .6, -1), 14), 0)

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
        A(ch, "chrome", K.tube([W(-.116, 522, .277), W(-.122, 524, .318), W(-.128, 508, .372), W(-.134, 470, .418), W(-.138, 436, .432), W(-.140, 420, .432)], [.0115, .0100, .0088, .0080, .0074, .0070], 12, 24, flat=.75), 3)
        A(ch, "rubber", self.ribbed(W(-.139, 430, .432), W(-.146, 352, .424), .0100, 8), 3)
        A(ch, "steel", K.lathe([(-.008, .0165), (.006, .0165), (.006, .0085), (.010, .0080), (.010, 0)], W(-.118, 522, .275), (-1, 0, 0), 20), 1)
        A(ch, "alu", K.tube([W(-.108, 522, .262), W(-.114, 552, .238), W(-.120, 592, .220), W(-.122, 628, .216)], [.0085, .0070, .0062, .0062], 10, 14, flat=.7), 2)
        A(ch, "rubber", self.ribbed(W(-.122, 628, .216), W(-.164, 630, .216), .0088, 5), 2)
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

    def cylinder(self, bone, nf=8, w=.126, dp=.122, h=.084, head=.058, mat="burnt", hmat="burnt"):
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
        A(bone, "chrome", K.lathe([(-.020, .0090), (.012, .0090), (.013, .0115), (.044, .0115), (.046, .0095), (.046, 0)], T(0, .018, t), d*.86 + fw*.5, 18, lo=6), 2)
        A(bone, "rubber", K.tube([T(0, .036, t+.026), T(0, .022, t+.040), T(0, -.018, t+.040)], [.0062, .0060, .0046], 10, 8), 1)
        # Zuendkabel von der Spule zum Kerzenstecker
        e = self.plug_end(h, head)
        A(bone, "rubber", K.tube([W(-.004, 784, .585), W(-.004, 770, .572), W(-.010, 775, .555), e + [0, -.020, .010], e], .0036, 8, 22), 1)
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

    def cover(self, s, bone="misc_h", mat="paint2", tag="cover", bulge=.036, stickers=True):
        K = self
        o = np.array([self.px(*q) for q in self.COVER_PX])
        c = np.array(self.COVER_C)
        out = closed_spline(o, K.n(64, 9))
        lv = {0: [1.0, .996, .985, .972, .962, .955, .945, .925, .89, .84, .76, .66, .54, .40, .26, .12], 1: [1, .985, .955, .93, .87, .76, .58, .30], 2: [1, .95, .80, .42], 3: [1, .8], 4: [1, .8]}[K.L]
        rings = []
        if K.L <= 2:
            rings.append([W(s*.070, *(c + (p - c)*.97)*[1000, 1]) for p in out])
            rings.append([W(s*.076, p[0]*1000, p[1]) for p in out])
        for r in lv:
            rings.append([W(s*(.098 + self.cover_f(r, bulge)), *(c + (p - c)*r)*[1000, 1]) for p in out])
        if s > 0:
            rings = [g[::-1] for g in rings]
        m = K.grid(rings, True, True, True)
        cx = m.v[list(m.f[-1])]
        nrm = np.cross(cx[1]-cx[0], cx[2]-cx[0])
        if nrm[0]*s < 0:
            m = m.flipped()
        self.add(bone, mat, m, 4, tag=tag)
        at = lambda xr, h: self.onto(m, W(s*.16, xr*1000, h), (0, 1.0*s, 0), (0, 0, 1), (-s, 0, 0))
        # Verchromter Drehverschluss
        xr, h = self.px(497, 300)
        q = at(xr, h)(0, 0)
        d = np.array([s, 0, .35])
        self.add(bone, "chrome", K.lathe([(-.006, .0125), (.002, .0125), (.004, .0112), (.006, .0085), (.013, .0080), (.0145, .0065), (.0145, 0)], q, d, 24), 1)
        self.add(bone, "chrome", K.box(q + d/np.linalg.norm(d)*.0135, (.0050, .0210, .0085), frame(d), bev=.0015), 1)
        self.add(bone, "black", K.torus(q + d*.0006, d, .0140, .0012, 28, 6), 0)
        if s < 0:           # gepraegte Kante im linken Deckel
            f = at(.480, .455)
            p = [f(a, b, .0002) for a, b in ((-.046, .026), (-.043, -.004), (-.024, -.020), (.006, -.016), (.026, .006))]
            self.add(bone, mat, K.tube(p, .0024, 6, 26), 1)
        if not stickers or K.L > 2:
            return at
        R, T = self.rrect, self.turned
        # Vorn ist rechts am Fahrzeug bildrechts, links am Fahrzeug bildlinks: ux zeigt immer in Leserichtung
        if s > 0:
            self.sticker(bone, "oval", T(np.array([(-.0420, -.0130), (.0330, -.0170), (.0425, -.0060), (.0400, .0100), (.0250, .0170), (-.0330, .0145), (-.0430, .0020)]), 20), at(*self.px(456, 318)))
            self.sticker(bone, "home", T(R(.0500, .0690, .004), 3), at(*self.px(536, 317)))
            self.sticker(bone, "akf", T(AKF_O*[.0860, .0400], -4), self.lifted(at(*self.px(522, 350)), .0004))
            self.sticker(bone, "bear", T(BEAR_O*[.066, .084], 4), at(*self.px(481, 349)))
        else:
            self.sticker(bone, "octan", T(R(.0600, .0280, .003), 10), at(.508, .513))
            self.sticker(bone, "home", T(R(.0500, .0690, .004), 9), self.lifted(at(.500, .558), .0005))
            self.sticker(bone, "figure", T(FIG_O*[.040, .096], -6), at(.392, .535))

    def seat(self, bone="misc_b", quilt=True):
        K, A = self, self.add
        a = np.array(self.SEAT, float)
        m = {0: 74, 1: 30, 2: 13, 3: 8, 4: 5}[K.L]
        ii = np.linspace(0, len(a)-1, m)
        if K.L <= 1:                    # Laengspunkte gleichmaessig ueber die Bank, Enden dichter
            e = np.interp(ii, range(len(a)), a[:, 0])
            u = np.linspace(a[0, 0], a[-1, 0], m)
            xs = .45*e + .55*u
        else:
            xs = np.interp(ii, range(len(a)), a[:, 0])
        nt = {0: 37, 1: 17, 2: 7, 3: 5, 4: 3}[K.L]
        # Oberseite: gesteppt, eigene UVs (ein Rautenfeld je Kachel)
        P = self.QUILT
        rows, uv = [], []
        us = np.linspace(-1, 1, nt)
        if K.L <= 1:        # Raster so legen, dass die Naehte genau auf Punkten liegen
            g = P*1000/(8 if K.L == 0 else 4)
            xs = sorted(set([474, 470, 464, 456] + [q*g for q in range(int(-140/g), int(452/g)+1)] + [-143, -148]), reverse=True)
            cx = np.arange(int(80/g) + 1)*g/1000
            ex = {0: (.915, .955, .985, 1), 1: (.93, 1)}[K.L]
        inner = [x for x in xs if -149 < x < 474.5]
        for xr in inner:
            r, q = [], []
            if K.L <= 1:
                w9 = self.seat_at(xr)[2]*.90
                hx = [c*min(1, w9*.90/cx[-1])/w9 for c in cx] + list(ex)
                us = np.array([-c for c in hx[:0:-1]] + hx)
            for u in us:
                p, x = self.seat_pt(xr, u)
                s1, s2 = (x*1000 + xr)/1000/P, (x*1000 - xr)/1000/P
                f = min(abs(s1 - round(s1)), .5)*2, min(abs(s2 - round(s2)), .5)*2
                edge = min(1, (1-abs(u))*6)*min(1, max(0, 440-xr)/40)*min(1, max(0, xr+110)/40)
                if quilt and K.L == 0:
                    p = p + np.array([0, 0, .0036*(min(f)**.6 - .70)*edge])
                r.append(p)
                q.append((x/P, xr/1000/P))
            rows.append(r)
            uv.append(q)
        top = K.grid(rows, False, uv=lambda i, j: uv[i][j])
        if quilt and K.L == 0:          # Vierecke entlang der tieferen Diagonale teilen, sonst verdecken Grate die Naehte
            f, u = [], []
            for q, t in zip(top.f, top.uv):
                z = top.v[list(q), 2]
                for d in ((0, 1, 2), (0, 2, 3)) if z[0] + z[2] <= z[1] + z[3] else ((0, 1, 3), (1, 2, 3)):
                    f.append(tuple(q[i] for i in d))
                    u.append([t[i] for i in d])
            top = Mesh(top.v, f, u)
        n = np.cross(top.v[top.f[0][1]]-top.v[top.f[0][0]], top.v[top.f[0][2]]-top.v[top.f[0][0]])
        A(bone, "quilt" if quilt else "seat", top if n[2] > 0 else top.flipped(), 4)
        # Seiten, Stirnseiten und Boden aus glattem Kunstleder
        side = []
        self._top = top if n[2] > 0 else top.flipped()
        ks = {0: 9, 1: 5, 2: 3, 3: 2, 4: 1}[K.L]
        ext = [(xs[0], 0)] + [(x, 1) for x in inner] + [(xs[-1], 0)]
        for xr, on in ext:
            lo, hi, w = self.seat_at(xr if on else (inner[0] if xr > 0 else inner[-1]))
            zt = self.seat_pt(xr if on else (inner[0] if xr > 0 else inner[-1]), 1)[0]
            half = []
            for t in np.linspace(0, 1, ks+1):
                x = np.interp(t, [0, .22, .60, 1], [w*.90, w*.985, w, w*.93])
                z0, z2 = zt[2] - GROUND, lo + (hi-lo)*.42
                z = np.interp(t, [0, .22, .60, 1], [z0, z0 - min(.014, .45*(z0-z2)), z2, lo])
                half.append((x, z))
            k = 1 if on else .93
            zm = (lo+hi)/2
            side.append([W(x*k, xr, zm + (z-zm)*k) for x, z in half] + [W(-x*k, xr, zm + (z-zm)*k) for x, z in half[::-1]])
        rg = [g for g in side]
        body = K.grid(rg, False)
        bot = K.grid([[g[ks], g[ks+1]] for g in rg], False)
        del bot
        n = np.cross(body.v[body.f[0][1]]-body.v[body.f[0][0]], body.v[body.f[0][2]]-body.v[body.f[0][0]])
        body = body if n[0] > 0 else body.flipped()
        caps = []
        for g, sgn in ((rg[0], 1), (rg[-1], -1)):
            c = Mesh(np.array(g), [tuple(range(len(g)))])
            nn = np.cross(c.v[1]-c.v[0], c.v[len(g)-1]-c.v[0])
            caps.append(c if nn[1]*sgn > 0 else c.flipped())
        # Deckstreifen zwischen Oberseite und Stirnflaechen
        for g, r, sgn in ((rg[0], rows[0], 1), (rg[-1], rows[-1], -1)):
            e0, e1 = np.array(g[0]), np.array(g[-1])
            q = [e0 + (e1-e0)*(.5 - .5*u) for u in np.linspace(-1, 1, len(r))]
            c = K.grid([r, q], False)
            nn = np.cross(c.v[c.f[0][1]]-c.v[c.f[0][0]], c.v[c.f[0][2]]-c.v[c.f[0][0]])
            caps.append(c if nn[2] + .3*nn[1]*sgn > 0 else c.flipped())
        A(bone, "seat", [body] + caps, 4)
        if K.L <= 1:
            # Kedernaht um die Oberseite und rote Steppfaeden
            for s in (-1, 1):
                p = [self.seat_pt(x, s)[0] + [s*.0006, 0, .0004] for x in np.linspace(inner[0], inner[-1], 60 if K.L == 0 else 26)]
                A(bone, "seat", K.tube(p, .0024, 6, smooth=False), 1)
            for x in (inner[0], inner[-1]):
                A(bone, "seat", K.tube([self.seat_pt(x, u)[0] + [0, 0, .0003] for u in np.linspace(-1, 1, 14)], .0024, 6, smooth=False), 1)
            if quilt:
                A(bone, "stitch", self.stitches(), 1)
        A(bone, "black", K.box(W(0, 160, .666), (.196, .590, .010), bev=.003), 2)

    def seat_s51(self, bone="misc_b"):
        K, A = self, self.add
        #     xr   unten  oben  halbe Breite
        st = [(474, 0.686, 0.6990, .070), (470, 0.672, 0.7260, .086), (455, 0.667, 0.7480, .098), (425, 0.667, 0.7590, .106), (360, 0.667, 0.7630, .112), (280, 0.667, 0.7640, .118),
              (200, 0.667, 0.7655, .122), (160, 0.667, 0.7665, .123), (120, 0.667, 0.7680, .124), (40, 0.667, 0.7725, .125), (-40, 0.667, 0.7775, .125), (-110, 0.667, 0.7840, .123),
              (-160, 0.667, 0.7900, .119), (-190, 0.670, 0.7900, .113), (-206, 0.686, 0.7800, .104), (-212, 0.708, 0.7590, .085)]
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
        R_ = np.array([W(0, -209.5, .756) - W(0, -212.5, .700)])[0]
        up_ = R_/np.linalg.norm(R_)
        nn_ = np.cross(up_, [1.0, 0, 0])
        cc_ = W(0, -211.5, .727) - nn_*.0015 if nn_[1] > 0 else W(0, -211.5, .727) + nn_*.0015
        A(bone, "decal", Mesh([cc_ + np.array([1.0, 0, 0])*a + up_*b for a, b in ((0, -.026), (.026, 0), (0, .026), (-.026, 0))], [(0, 1, 2, 3)]), 1, tag="ifa")
        # Keder + Traegerblech
        for s in (-1, 1):
            p = [W(s*(r[3]*(1-abs(1-.024/(r[2]-r[1]))**3.6)**(1/3.6) + .0008), r[0], r[1]+.012) for r in rows[2:-2]]
            if K.L <= 1:
                A(bone, "chrome", K.tube(p, .0032, 6, smooth=False), 1)
        A(bone, "black", K.box(W(0, 130, .667), (.190, .620, .010), bev=.003), 2)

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

    def rear_fender(self, bone="misc_k", mat="paint2"):
        K, A = self, self.add
        c = W(0, 2, .312)
        self.fender(bone, mat, c, .318, 2, 181, w=.060, seg=56, flap=False, crown=.015)
        for s in (-1, 1):
            A(bone, "steel", K.tube([W(.060*s, 0, .622), W(.088*s, 0, .650)], .005, 8, 2), 1)
        # Goldener Rundaufkleber rechts hinten
        m = self.parts[-1].mesh if K.L > 1 else next(p.mesh for p in self.parts if p.bone == bone and p.mat == mat)
        if K.L <= 1:
            p = W(.0585, -205, .545)
            t = np.arange(20)/20*2*math.pi
            u = np.array([0, -205 - 2, 233.0])
            u = u/np.linalg.norm(u)
            f = self.onto(m, W(.10, -205, .532), np.cross([1.0, 0, 0], u)*-1, u, (-1, 0, 0))
            self.sticker(bone, "gold", np.stack([np.cos(t), np.sin(t)], 1)*.0105, f, 1)

    TAIL_END = (.085, -215, .636)        # Ende der oberen Rahmenrohre

    def rear_lights(self, bone="chassis", carrier=True):
        """Runde Ruecklichteinheit am Schutzblech, Blinker, Kennzeichen."""
        K, A = self, self.add
        xr0, h0 = self.TAIL_C
        c = W(0, xr0, h0)
        d = np.array([0, -1, -.05])
        if carrier:
            # schwarzer Blechhalter auf dem Schutzblech, Rohre zu den Rahmenenden
            for q in (-1, 1):
                A(bone, "black", K.tube([W(.088*q, -188, .662), W(.074*q, -236, .628), W(.044*q, -290, .596), W(.030*q, -326, .580)], .0070, 10, 12), 3)
                A(bone, "black", K.plate([(-332, .612), (-332, .470), (-318, .470), (-262, .540), (-300, .612)], -.0015, .0015, 0, lambda a, b, x, q=q: W(.034*q + x, a, b)), 2)
            A(bone, "black", K.box(W(0, -330, .548), (.074, .004, .150), bev=.001), 2)
        A(bone, "plastic", K.lathe([(-.026, .030), (-.022, .046), (-.006, .0580), (.018, .0605), (.024, .0605)], c, d, 40, lo=8, cap0=True), 3)
        dome = [(.022, .0590), (.046, .0585), (.051, .0560), (.0535, .045), (.0550, 0)]
        k = K.n(20, 5)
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
        up = np.array([0, -.05, 1.0])/np.linalg.norm([.05, 1])
        if K.L <= 1:
            for q in (-1, 1):
                A(bone, "reflector_red", K.box(c + d*.0550 + up*.0168*q, (.112, .0070, .0026), rotmat((1, 0, 0), .05), bev=.0006), 1)
                A(bone, "reflector_red", K.box(c + d*.0540 + np.array([.0548*q, 0, 0]), (.0026, .0070, .0340), rotmat((1, 0, 0), .05), bev=.0006), 1)
                self.slot(c + d*.0520 + np.array([.0385*q, 0, 0]) - up*.0262, d, .0030, .0040, bone=bone)
        A(bone, "black", K.lathe([(.020, .0600), (.020, .0625), (.027, .0625), (.027, .0600)], c, d, 40), 1)
        for s in (-1, 1):
            A(bone, "steel", K.tube([W(.030*s, -326, .528), W(.090*s, -322, .530), W(.150*s, -312, .531)], .0060, 10, 6), 3)
            self.indicator(bone, W(.156*s, -334, .530), (.06*s, -1, 0), "indicator_lr" if s < 0 else "indicator_rr", 1.10)
        # Kennzeichen auf schraegem Halter
        n = np.array([0, -.90, .43])
        n /= np.linalg.norm(n)
        R = np.stack([[-1, 0, 0], np.cross(n, [-1, 0, 0]), n], 1)
        pc = W(0, -366, .432)
        A(bone, "plastic", K.box(pc - n*.004, (.136, .112, .005), R, bev=.002), 3)
        hw, hh = .0640, .0525
        v = [pc + R @ np.array(q) for q in ((-hw, -hh*.62, 0), (hw, -hh*.62, 0), (hw, hh*.62, 0), (-hw, hh*.62, 0))]
        A(bone, "plate", Mesh(v, [(0, 1, 2, 3)], [[(1, 0), (0, 0), (0, 1), (1, 1)]]), 2)
        A(bone, "black", K.plate([(-333, .490), (-333, .462), (-372, .436), (-362, .462)], -.024, .024, 0, lambda a, b, x: W(x, a, b)), 2)
        for q in (-1, 1):
            K.bolt(pc + R @ np.array([.036*q, .043, .002]), n, .0036, .003, bone=bone)

    @staticmethod
    def _lens_uv(p, c, sx, up, r, cell):
        """UV in einem Viertel des Lichtatlas; cell = Zellmitte."""
        q = np.asarray(p) - c
        return (cell[0] + (q @ sx)/r*.235, cell[1] - (q @ up)/r*.235)

    def indicator(self, bone, c, d, lb, k=1.0):
        """Runder Blinker: schwarze Schale, gewoelbte orange Streuscheibe mit zwei Schrauben."""
        K, A = self, self.add
        d = np.asarray(d, float)
        d = d/np.linalg.norm(d)
        sc = lambda pr: [(z*k, r*k) for z, r in pr]
        A(bone, "plastic", K.lathe(sc([(-.034, .010), (-.032, .018), (-.020, .0285), (-.004, .0355), (.004, .0368), (.007, .0368)]), c, d, 26, lo=6, cap0=True), 3)
        up = np.array([0, 0, 1.0])
        sx = np.cross(up, d)
        sx /= np.linalg.norm(sx)
        prof = sc([(.006, .0355), (.018, .0350), (.0215, .0335), (.0245, .0270), (.0265, .0150), (.0272, 0)])
        s = K.n(28, 6)
        F = frame(d)

        def uv(i, j):
            t = j/s*2*math.pi
            r = prof[i][1]
            p = c + r*(math.cos(t)*F[:, 0] + math.sin(t)*F[:, 1])
            return self._lens_uv(p, c, sx, up, .0365*k, (.75, .25))
        A(bone, "light", K.lathe(prof, c, d, 28, lo=6, uvs=uv), 3, light=lb)
        if K.L <= 1:
            for q in (-1, 1):
                self.slot(c + d*.0245*k + up*.0230*k*q, d, .0026, .0022, bone=bone)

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
            self.shock(s)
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
            A(u, "chrome", K.cyl(FK(x, .20), FK(x, .678), .0145, 22, .001), 3)
            A(u, "steel", K.lathe([(0, .0152), (.005, .0152), (.007, .0115), (.007, 0)], FK(x, .677), FU, 6, lo=6), 1)
            # Faltenbalg
            z0, z1 = .232, .505
            if K.L <= 1:
                n = 19
                pr = [(z0, .0205), (z0+.010, .0205)]
                w = (z1 - z0 - .022)/n
                for i in range(n):
                    r = .0280 - .0030*i/n
                    z = z0 + .011 + w*i
                    pr += [(z + w*.10, r*.74), (z + w*.50, r), (z + w*.62, r)]
                pr += [(z1-.008, .0195), (z1, .0195), (z1, .0140)]
                A(u, "rubber", K.lathe(pr, FK(x, 0), FU, 24, cap0=True), 1)
            else:
                n = (0, 0, 9, 1, 1)[K.L]
                pr = [(z0, .0205)]
                for i in range(n if n > 1 else 0):
                    w = (z1-z0)/n
                    pr += [(z0 + w*(i+.1), .0200), (z0 + w*(i+.6), .0270)]
                A(u, "rubber", K.lathe(pr + [(z1, .0205)], FK(x, 0), FU, 14, lo=5, cap0=True, cap1=True), 4)
            # Gleitrohr mit Achsaufnahme und Schelle
            A(l, "alu", K.lathe([(-.026, .010), (-.022, .0165), (.030, .0175), (.040, .0185), (.186, .0190), (.188, .0215), (.206, .0215), (.208, .0190), (.222, .0190), (.226, .0232), (.240, .0232)], FK(x, 0), FU, 24, lo=6, cap0=True, cap1=True), 4)
            A(l, "steel", K.cyl(FK(x*.62, 0), FK(x + .026*s, 0), .0075, 12), 2)
            K.bolt(FK(x + .018*s, 0), (s, 0, 0), .0105, .010, bone=l)
            A(l, "alu", K.box(FK(x, .197, -.020), (.016, .016, .018), rotmat((1, 0, 0), RAKE), bev=.002), 1)
            K.bolt(FK(x + .008*s, .197, -.023), (s, 0, 0), .0050, .006, bone=l)
            A(l, "alu", K.box(FK(x + .016*s, .012, -.012), (.012, .026, .036), rotmat((1, 0, 0), RAKE), bev=.003), 1)
            # Scheinwerferhalter
            A(u, "black", K.tube([FK(x, .575, 0), W(.060*s + x*.35, 1030, .806), W(.072*s, 1066, .800)], .0065, 8, 6, flat=.6), 2)
            # Blinker auf silbernem Arm, der am Standrohr geklemmt ist
            p0 = FK(x, .610, 0)
            A(u, "steel", K.cyl(p0 - FU*.011, p0 + FU*.011, .0180, 18, .001), 2)
            c = W(.185*s, 1005, .857)
            A(u, "steel", K.tube([p0, p0 + [.020*s, .010, .002], c - [.014*s, .020, 0]], .0062, 10, 6), 3)
            self.indicator(u, c, (.10*s, 1, 0), "indicator_lf" if s < 0 else "indicator_rf", 1.17)
        A(u, "steel", K.cyl(FK(0, .512, -FORK_OFF), FK(0, .680, -FORK_OFF), .0120, 14), 1)       # Lenkschaft

        # Gabelbruecken: unten schmal, oben die breite schwarze Platte
        def clamp(t, th, y0, y1, bone, wx=.021, mat="black"):
            o = rounded([(-self.FX-wx, y0+.030), (-self.FX-wx, y1), (self.FX+wx, y1), (self.FX+wx, y0+.030), (.030, y0), (-.030, y0)], .014, 3)
            return K.plate(o, 0, th, .002, lambda a, b, z: FK(a, t + z, b))
        A(u, "black", clamp(.518, .026, -.062, .021, u), 3)
        A(u, "black", clamp(.652, .012, -.066, .030, u, .025), 3)
        A(u, "chrome", K.lathe([(0, .0165), (.009, .0165), (.012, .0125), (.012, 0)], FK(0, .664, -FORK_OFF), FU, 6, lo=6), 1)
        A(u, "black", K.box(FK(0, .592, .006), (.100, .010, .100), rotmat((1, 0, 0), RAKE), bev=.002), 2)      # Elektrik hinter der Lampe
        # Bremsankerplatte vorne rechts mit Hebel, Feder und Zug
        c = W(.0465, 1210, .273)
        A(l, "alu", K.lathe([(-.008, .076), (-.008, .0800), (.005, .0800), (.009, .0750), (.011, .0450), (.013, .0260), (.017, .0200), (.017, 0)], c, (1, 0, 0), 48, lo=8), 3)
        A(l, "alu", K.tube([c + [.006, -.034, .018], c + [.012, -.030, .040], c + [.010, -.020, .060]], [.007, .009, .006], 8, 6, flat=.6), 1)      # Momentabstuetzung
        A(l, "steel", K.cyl(c + [.004, .026, -.034], c + [.024, .026, -.034], .0080, 14, .001), 1)
        A(l, "steel", K.tube([c + [.022, .026, -.034], c + [.026, .012, -.050], c + [.026, -.014, -.064]], [.0075, .0060, .0050], 8, 6, flat=.6), 1)
        K.bolt(c + [.024, .026, -.034], (1, 0, 0), .0055, .005, bone=l)
        A(l, "steel", self.spring(c + [.026, -.012, -.063], c + [.024, -.040, -.030], .0048, .0010, 8), 0)
        A(l, "steel", K.cyl(c + [.026, -.014, -.064], c + [.022, -.052, -.020], .0014, 6), 1)
        A(l, "alu", K.cyl(c + [.022, -.050, -.022], c + [.020, -.066, .000], .0045, 8), 1)
        A(l, "rubber", K.tube([c + [.020, -.066, .000], W(.074, 1090, .330), W(.086, 1010, .430), W(.088, 980, .520)], .0032, 6, 14), 2)
        A(u, "rubber", K.tube([W(.088, 980, .520), W(.092, 975, .600), W(.086, 985, .720), W(.092, 975, .830), W(.110, 950, .930), W(.170, 902, .985)], .0032, 6, 20), 2)

    def front_fender(self, bone="misc_g", mat="paint2", stickers="flitzer"):
        K, A = self, self.add
        r, w, crown = .303, .060, .015
        self.fender(bone, mat, FRONT_AXLE, r, 57, 191, w=w, seg=52, flap=False, crown=crown, drop=.032)
        for s in (-1, 1):
            A(bone, "steel", K.tube([FK(.070*s, .190, -.010), W(.060*s, 1118, .545), W(.052*s, 1146, .590)], .0050, 8, 6, flat=.6), 2)
            A(bone, "steel", K.tube([FK(.070*s, .020, -.012), W(.062*s, 1040, .262), W(.058*s, 925, .225)], .0034, 6, 8), 2)
        P = self.fender_place(FRONT_AXLE, r, crown, w)
        for t, sg in ((190, 1), (180, 1)):         # Nieten am hinteren Ende
            for x in (-.030, .030):
                q = P(x, math.radians(t))
                K.bolt(q, q - FRONT_AXLE - [x, 0, 0], .0032, .0016, bone=bone)
        if not stickers or K.L > 2:
            return
        lift = (.0006, .0010, .0022)[K.L]
        R0 = r + crown

        def band(tag, w_, h_, deg, x0=0.0, rot=0, maxL=2):
            # quer ueber das Schutzblech, lesbar von vorn: rechts im Bild = links am Fahrzeug
            o = self.turned(self.rrect(w_, h_, min(w_, h_)*.18), rot)
            t0 = math.radians(deg)
            self.sticker(bone, tag, o, lambda a, b: P(-(a + x0), t0 + b/R0, lift), maxL, step=.008)
        if stickers == "flitzer":
            band("flitzer", .1060, .0330, 64.5)
            band("flitzer", .1060, .0330, 92)
            band("xlogo", .0250, .0270, 78, -.040, 4)
            if K.L <= 1:                    # weisser Schriftzug aus echten Buchstaben
                t0 = math.radians(78)
                A(bone, "plate_white", text("k custom", .0165, lambda a, b, z: P(-(a + .014), t0 + (b + .0025)/R0, lift*.6 + z), w=.0690, depth=.0003, res=2), 1)
                A(bone, "plate_white", text("simson moped", .0042, lambda a, b, z: P(-(a + .018), t0 + (b - .0125)/R0, lift*.6 + z), w=.0400, depth=.0003, res=1), 0)
        elif stickers == "kralle":
            band("flitzer", .1060, .0330, 62.5)
            band("flitzer", .1060, .0330, 95)
            t0 = math.radians(79)
            claw = [[(-.0040, .040), (.0035, .036), (.0030, .012), (.0060, -.010), (.0010, -.036), (-.0035, -.040), (-.0010, -.012), (-.0055, .010)],
                    [(-.0045, .044), (.0040, .038), (.0036, .010), (.0060, -.014), (.0020, -.034), (-.0030, -.046), (-.0012, -.012), (-.0058, .014)],
                    [(-.0035, .038), (.0040, .030), (.0030, .008), (.0055, -.008), (.0008, -.030), (-.0040, -.038), (-.0014, -.010), (-.0050, .012)]]
            for i, o in enumerate(claw):
                o = np.array(o)*[1.25, .95] + [(i-1)*.0200, 0]
                A(bone, "neon", self.patch(o, lambda a, b: P(-(a + .10*b), t0 + b/R0, lift), step=.008), 2)

    def headlight(self, bone="misc_f"):
        K, A = self, self.add
        c = W(0, 1112, .800)
        d = np.array([0, 1, -.02])
        A(bone, "plastic", K.lathe([(-.090, 0), (-.089, .022), (-.084, .040), (-.070, .058), (-.045, .0725), (-.012, .0775), (0, .0780)], c, d, 48, lo=8), 4)
        A(bone, "chrome", K.lathe([(-.016, .0785), (-.014, .0812), (.008, .0812), (.016, .0775), (.016, .0715), (.008, .0700)], c, d, 48, lo=8), 3)
        self.lens(bone, c + d*.008, d, .0705, .014)
        self.reflector(bone, c, d)
        A(bone, "chrome", K.box(c + d*.0175 + [0, 0, -.0745], (.012, .006, .010), bev=.001), 1)
        self.slot(c + d*.020 + [0, 0, -.0745], (0, 1, 0), .0022, .002, bone=bone)
        for s in (-1, 1):
            A(bone, "chrome", K.lathe([(-.004, .0095), (.003, .0095), (.005, .0075), (.005, 0)], W(.0775*s, 1078, .800), (s, 0, 0), 18, cap0=True), 1)
            K.bolt(W(.082*s, 1078, .800), (s, 0, 0), .0055, .005, bone=bone)
        A(bone, "rubber", K.lathe([(0, .012), (.010, .010), (.020, .0065)], c - d*.088 + [0, 0, -.018], (0, -1, -.4), 12, cap0=True, cap1=True), 1)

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
    BAR = [(0, 930, .935), (.055, 930, .935), (.095, 922, .950), (.135, 900, .985), (.170, 880, 1.000), (.210, 858, 1.003), (.250, 832, 1.000), (.360, 765, .988)]

    def handlebar(self, bone="misc_d", bar=None, mat="chrome"):
        K, A = self, self.add
        bar = bar or self.BAR
        p = [W(-x, a, b) for x, a, b in bar[:0:-1]] + [W(x, a, b) for x, a, b in bar]
        A(bone, mat, K.tube(p, .0110, 14, 60), 4)
        for s in (-1, 1):       # Klemmboecke: konische Alu-Saeulen mit Kappe
            b, t = FK(.040*s, .662, -.046), W(.040*s, 930, .935)
            ax = (t - b)/np.linalg.norm(t - b)
            l = np.linalg.norm(t - b)
            A(bone, "alu", K.lathe([(-.002, .0185), (.004, .0185), (l*.55, .0150), (l-.010, .0150), (l-.004, .0165), (l+.012, .0165), (l+.016, .0140), (l+.016, 0)], b, ax, 24, lo=6, cap0=True), 3)
            A(bone, "steel", K.lathe([(0, .0060), (.005, .0060), (.006, .0045), (.006, 0)], b + ax*(l+.0155), ax, 6, lo=6), 1)
            A(bone, "black", K.box(t + [.0, 0, 0], (.0345, .0012, .0300), rotmat((1, 0, 0), RAKE)), 0)

    def controls(self, bone="handlebars"):
        """Griffe, Hebel, Schalter, Tacho: bleiben bei jedem Lenker."""
        K, A = self, self.add
        for s in (-1, 1):
            a, b = W(.236*s, 841, 1.001), W(.366*s, 761, .9872)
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
            c = W(.205*s, 861, .998)
            R = frame(d, (0, 0, 1))
            A(bone, "plastic", K.box(c, (.046, .040, .044), R, bev=.005), 3)
            A(bone, "plastic", K.lathe([(-.006, .0100), (-.006, .0235), (.006, .0235), (.006, .0100)], c + d*.027, d, 26), 2)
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
            # Schwarze Hebel mit Kugelende
            h = [W(.195*s, 884, .994), W(.225*s, 898, .990), W(.285*s, 872, .977), W(.350*s, 828, .962), W(.376*s, 810, .957)]
            A(bone, "darkalu", K.tube(h, [.0080, .0078, .0066, .0056, .0052], 10, 18, flat=.65), 3)
            A(bone, "darkalu", K.lathe([(-.0080, 0), (-.0055, .0062), (0, .0085), (.0055, .0062), (.0080, 0)], h[-1], (s, -.5, 0), 12, lo=6), 1)
            A(bone, "alu", K.box(W(.198*s, 878, .996), (.022, .026, .018), R, bev=.004), 2)
            A(bone, "steel", K.lathe([(-.0015, .0052), (.001, .0052), (.004, .0045), (.004, 0)], W(.197*s, 886, 1.005), (0, 0, 1), 6, lo=6), 1)
            A(bone, "steel", K.lathe([(0, .0046), (.006, .0046), (.007, .0062), (.013, .0062), (.013, .0036)], W(.188*s, 886, .994), (-s, .25, -.25), 12), 1)
            A(bone, "rubber", K.tube([W(.182*s, 888, .992), W(.135*s, 945, .975), W(.085*s, 985, .925), W(.055*s, 975, .845), W(.030*s, 940, .765)], .0033, 6, 20), 1)
        # Gaszug und Kabelstrang
        A(bone, "rubber", K.tube([W(.180, 866, .985), W(.140, 912, .962), W(.095, 948, .915), W(.040, 955, .830), W(.020, 930, .730)], .0030, 6, 18), 1)
        A(bone, "rubber", K.tube([W(-.180, 866, .982), W(-.130, 908, .955), W(-.085, 955, .900), W(-.040, 990, .845)], .0045, 6, 16), 1)
        # Einzelner Tacho rechts im schwarzen Topf
        c, d = W(.062, 985, .950), np.array([0, -.35, .937])
        A(bone, "plastic", K.lathe([(-.068, .0190), (-.066, .0265), (-.058, .0300), (-.030, .0312), (-.029, .0322), (-.024, .0322), (-.023, .0312), (.004, .0318), (.010, .0318)], c, d, 36, lo=8, cap0=True), 4)
        A(bone, "black", K.lathe([(.006, .0318), (.008, .0336), (.013, .0332), (.0145, .0305), (.012, .0292)], c, d, 36, lo=8), 2)
        A(bone, "black", K.lathe([(.0098, .0300), (.0128, .0294), (.0128, .0302)], c, d, 40).flipped(), 1)
        A(bone, "glass", K.lathe([(.0134, .0304), (.0142, .021), (.0146, 0)], c, d, 40, lo=8), 1)
        A(bone, "steel", K.lathe([(-.078, .0075), (-.068, .0075), (-.066, .0140)], c, d, 6, lo=6, cap0=True), 1)
        seg = K.n(48, 8)
        up = np.array([0, .937, .35])
        sx = np.cross(up, d)
        an = np.arange(seg)/seg*2*math.pi
        q = [c + d*.0118 + .0300*(math.cos(t)*sx + math.sin(t)*up) for t in an]
        uv = [(.5 + .48*math.cos(t), .5 - .48*math.sin(t)) for t in an]
        m = Mesh(q, [tuple(range(seg))], [uv])
        n = np.cross(m.v[1]-m.v[0], m.v[2]-m.v[0])
        A(bone, "dial", m if n @ d > 0 else m.flipped(), 3)
        A(bone, "steel", K.tube([W(.062, 996, .885), W(.062, 988, .872), W(.056, 975, .862)], .0070, 8, 6), 2)        # Halter auf der Gabelbruecke
        A(bone, "black", K.box(W(.058, 975, .8745), (.046, .054, .005), rotmat((1, 0, 0), RAKE), bev=.001), 2)
        A(bone, "rubber", K.tube([c - d*.077, W(.060, 1008, .840), W(.050, 985, .770), W(.040, 930, .715)], .0038, 6, 14), 1)       # Tachowelle

    def mirror_round(self, bone, s, mat="plastic", up=.205):
        K, A = self, self.add
        b = W(.208*s, 866, 1.018)
        m = W(.285*s, 838, 1.018 + up)
        A(bone, "steel", K.lathe([(-.010, .0085), (.004, .0085), (.004, .0060), (.012, .0060)], b, (0, 0, 1), 6, lo=6, cap0=True), 1)
        A(bone, "chrome", K.tube([b, b + [0, 0, .026], b + [.008*s, 0, .040], W(.246*s, 852, 1.018 + up*.58), m - [.012*s, -.012, .020]], .0040, 8, 18), 3)
        d = np.array([.12*s, -1, .02])
        A(bone, mat, K.lathe([(-.026, 0), (-.0255, .012), (-.022, .028), (-.012, .047), (-.002, .0550), (.006, .0565), (.008, .0535)], m, d, 36, lo=8), 3)
        A(bone, "mirror", K.lathe([(.0079, .0540), (.0085, .030), (.0088, 0)], m, d, 36, lo=8), 3)
        A(bone, "plastic", K.lathe([(-.006, .0080), (.010, .0095), (.012, 0)], m - d/np.linalg.norm(d)*.028 + [0, 0, -.012], (0, 0, 1), 12, cap0=True), 1)

    # ================================================================ Auspuff
    HEADER = [(0, 783, .392), (.004, 815, .372), (.014, 838, .320), (.030, 832, .250), (.060, 796, .200), (.104, 742, .184), (.138, 690, .190)]

    def header(self, bone, r=.0135, mat="chrome", pts=None, tail=()):
        K, A = self, self.add
        o, d, fw = self.cyl_frame()
        p = [o + fw*.052 + d*.018] + [W(*q) for q in (pts or self.HEADER)[1:]] + [W(*q) for q in tail]
        A(bone, "heat" if mat == "chrome" else mat, K.tube(p, r, 18, 44), 3)
        A(bone, "alu", K.lathe([(-.012, r+.002), (-.012, r+.0115), (.000, r+.0120), (.002, r+.0085), (.012, r+.0080), (.013, r+.002)], p[0], fw, 24, lo=6), 2)
        if K.L <= 1:            # Ueberwurfmutter mit Nuten
            F = frame(fw)
            for t in np.arange(8)/8*2*math.pi:
                q = p[0] - fw*.006/np.linalg.norm(fw) + (r+.0118)*(F[:, 0]*math.cos(t) + F[:, 1]*math.sin(t))
                A(bone, "darkalu", K.box(q, (.0030, .0030, .0085), rotmat(fw, t) @ F), 0)

    def exhaust_stock(self, bone="misc_a"):
        K, A = self, self.add
        self.header(bone)
        a, b = W(.138, 692, .190), W(.180, -185, .3315)
        l = np.linalg.norm(b-a)
        u = (b-a)/l
        A(bone, "exhaust", K.lathe([(0, .0165), (.008, .0180), (.10, .0212), (.24, .0262), (.38, .0312), (.47, .0342), (.52, .0350), (l-.010, .0350), (l-.003, .0342), (l, .0322), (l, .0150), (l-.028, .0146)], a, b-a, 36, lo=8, cap0=True), 4)
        A(bone, "cast", K.lathe([(l-.0270, .0147), (l-.0272, 0)], a, b-a, 18), 2)
        # Schelle am Kruemmeruebergang mit Schraube
        A(bone, "steel", K.lathe([(-.012, .0168), (-.012, .0205), (.004, .0215), (.012, .0215), (.012, .0182)], a, b-a, 24, lo=6), 2)
        A(bone, "steel", K.box(a + u*.002 + [0, 0, -.026], (.010, .016, .014), bev=.001), 1)
        K.bolt(a + u*.002 + [.005, 0, -.027], (1, 0, 0), .0045, .006, bone=bone)
        # Blechnaht
        q = lambda t: a + u*t
        A(bone, "exhaust", K.tube([q(t) + np.array([0, 0, -1.0])*(np.interp(t, [.10, .52, l], [.0212, .0350, .0350]) + .0002) for t in (.12, .30, .52, l-.03)], .0014, 6, 10), 0)
        # Haltelasche hinten: Schelle, Winkel, schwarze Strebe zum Federbein
        t = (692 - 70)/(692 + 185)*l
        A(bone, "chrome", K.lathe([(t-.010, .0352), (t-.010, .0372), (t+.010, .0372), (t+.010, .0352)], a, b-a, 32, lo=8), 2)
        A(bone, "chrome", K.box(q(t) + [-.004, 0, .046], (.012, .018, .026), bev=.002), 2)
        K.bolt(q(t) + [.002, 0, .049], (1, 0, 0), .0055, .008, bone=bone)
        A(bone, "black", K.tube([q(t) + [-.012, 0, .050], W(.146, 80, .360), W(.140, 105, .610), W(.134, 128, .632), W(.128, 158, .630)], .0055, 10, 16), 3)

    def patch(self, outline, place, tag=None, step=.010):
        """2D-Kontur (m) mit Innenpunkten vernetzen und ueber place(a, b) auf eine Flaeche legen."""
        from mathutils import Vector
        from mathutils.geometry import delaunay_2d_cdt
        o = np.asarray(outline, float)
        if area2(o) < 0:
            o = o[::-1]
        lo, hi = o.min(0), o.max(0)
        st = step*(1, 1.4, 2.5, 4, 6)[self.L]
        nx, ny = max(1, int(np.ceil((hi[0]-lo[0])/st))), max(1, int(np.ceil((hi[1]-lo[1])/st)))
        n = len(o)
        # Rand fein genug teilen, damit er der Woelbung folgt
        ring = []
        for i in range(n):
            a, b = o[i], o[(i+1) % n]
            k = max(1, int(np.ceil(np.linalg.norm(b-a)/st)))
            ring += [a + (b-a)*j/k for j in range(k)]
        pts = [Vector(p) for p in ring]
        for i in range(1, nx):
            for j in range(1, ny):
                pts.append(Vector((lo[0] + (hi[0]-lo[0])*i/nx, lo[1] + (hi[1]-lo[1])*j/ny)))
        v, _, f, *_ = delaunay_2d_cdt(pts, [], [list(range(len(ring)))], 1, 1e-6)
        v = np.array([q[:] for q in v])
        uv = np.stack([(v[:, 0]-lo[0])/(hi[0]-lo[0]), (hi[1]-v[:, 1])/(hi[1]-lo[1])], 1)
        q = np.array([place(a, b) for a, b in v])
        m = Mesh(q, f, [[tuple(uv[i]) for i in t] for t in f])
        c = o.mean(0)
        e = 1e-3
        p0, px, py = (np.asarray(place(*(c + d))) for d in ((0, 0), (e, 0), (0, e)))
        self._pn = np.cross(px-p0, py-p0)
        return m

    def onto(self, mesh, origin, ux, uy, d, lift=None):
        """Projektion: Punkt (a, b) der Ebene origin/ux/uy entlang d auf das Netz, um lift abgehoben."""
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        t = BVHTree.FromPolygons([tuple(q) for q in mesh.v], mesh.f)
        lift = lift if lift is not None else (.0009, .0011, .0020, .003, .004)[self.L]
        origin, ux, uy = (np.asarray(q, float) for q in (origin, ux, uy))
        d = np.asarray(d, float)/np.linalg.norm(d)

        def f(a, b, z=0.0):
            p = origin + ux*a + uy*b
            h, n, _, _ = t.ray_cast(Vector(p - d*.06), Vector(d), .15)
            return (np.array(h) if h is not None else p) - d*(lift + z)
        return f

    def sticker(self, bone, tag, outline, place, maxL=2, step=.006):
        m = self.patch(outline, place, step=step)
        self.add(bone, "sticker", m, maxL, tag=tag)

    @staticmethod
    def rrect(w, h, r, k=4):
        return rounded([(-w/2, -h/2), (w/2, -h/2), (w/2, h/2), (-w/2, h/2)], r, k)

    @staticmethod
    def turned(o, deg):
        a = math.radians(deg)
        return np.asarray(o) @ np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]])

    def tank_ring(self, xr, top, hw, bot, lc, n):
        """Halber Querschnitt: Oberseite, Kante, Seitenfeld, untere Kante, Boden. n = Punkte je Abschnitt."""
        H = top - lc
        seg = [[(0, top), (.32, top-.0006), (.60, top-.0032), (.785, top-.0090)],
               [(.785, top-.0090), (.855, top-.014-.085*H), (.925, top-.012-.24*H), (.975, top-.50*H), (1.0, top-.80*H), (1.0, lc)],
               [(1.0, lc), (.84, lc-.36*(lc-bot)), (.62, lc-.80*(lc-bot)), (.40, bot+.0012), (0, bot)]]
        out = []
        for i, (s, k) in enumerate(zip(seg, n)):
            q = spline(np.array(s), 60)
            l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q*[hw, 1], axis=0), axis=1))])
            t = np.linspace(0, l[-1], k+1)
            p = np.stack([np.interp(t, l, q[:, j]) for j in (0, 1)], 1)
            out.append(p if i == 2 else p[:-1])
        return np.concatenate(out)*[hw, 1]

    def tank_rows(self, m):
        a = np.array(self.TANK, float)
        t = np.linspace(0, 1, 600)
        l = np.concatenate([[0], np.cumsum(np.hypot(np.diff(a[:, 0])/1000, np.diff(a[:, 2])))])
        f = np.stack([np.interp(t*l[-1], l, a[:, c]) for c in range(5)], 1)
        g = np.exp(-(np.arange(-30, 31)/6.0)**2)
        g /= g.sum()
        s = np.stack([np.convolve(np.pad(f[:, c], 30, "reflect", reflect_type="odd"), g, "valid") for c in range(5)], 1)
        q = np.linspace(0, 1, m)
        return np.stack([np.interp(q, t, s[:, c]) for c in range(5)], 1)

    def tank_point(self, x, xr, top, z):
        """Die Nase kippt nach vorn unten."""
        k = min(1, max(0, (xr - 780)/80))
        return W(x, xr + 450*(top - z)*k, z)

    @staticmethod
    def px(x, y):
        """Bildpunkt der entzerrten Seitenansicht -> (xr, h) in m."""
        return -.42 + (x + 10)/600, 1.18 - (y + 40)/600

    def cover_f(self, r, bulge):
        return bulge*max(0, 1 - r**3.0)**.55 - (.0026*math.exp(-((r-.955)/.010)**2) if self.L <= 1 else 0)

    @staticmethod
    def lifted(f, z):
        return lambda a, b, q=0.0: f(a, b, q + z)

    def horn(self):
        """Runde verchromte Hupe mit Rippen, rechts vor dem Seitendeckel."""
        K, A = self, self.add
        c, d = W(.060, 612, .552), np.array([.80, .60, .05])
        A("chassis", "black", K.lathe([(-.034, .012), (-.032, .020), (-.014, .026), (-.004, .0305)], c, d, 32, lo=6, cap0=True), 3)
        A("chassis", "chrome", K.lathe([(-.006, .0318), (-.002, .0330), (.003, .0328), (.0065, .0290), (.0085, .0200), (.0095, 0)], c, d, 36, lo=8), 3)
        F = frame(d)
        for i in range(-4, 5):              # senkrechte Lamellen
            a = i*.0058
            b = math.sqrt(max(0, .0265**2 - a*a))
            z = .0088 - .0022*(a/.026)**2
            A("chassis", "black", K.box(c + F[:, 2]*(z - .0006) + F[:, 0]*a, (.0019, b*2, .0034), F, bev=.0004), 1)
        A("chassis", "steel", K.tube([c - F[:, 2]*.030, W(.034, 596, .575), W(.020, 600, .640)], .0060, 8, 6, flat=.5), 2)

    def seat_at(self, xr):
        a = np.array(self.SEAT, float)
        return [np.interp(-xr, -a[:, 0], a[:, c]) for c in (1, 2, 3)]

    def seat_pt(self, xr, u):
        """Oberseite der Bank: u = -1..1 quer, 0 = Mitte. Liefert Punkt und Bogenlaenge zur Mitte."""
        lo, hi, w = self.seat_at(xr)
        x = u*w*.90
        k = abs(u)
        z = hi - .0065*k**2.2 - .013*max(0, (k - .80)/.20)**2
        return W(x, xr, z), x

    def stitches(self):
        """Duenne rote Naehte in den Steppfurchen, auf die fertige Oberseite projiziert; bei L0 einzelne Stiche."""
        P, out = self.QUILT*1000, []
        h = (.00055, .0008)[min(self.L, 1)]
        f = self.onto(self._top, W(0, 0, .80), (1, 0, 0), (0, 1, 0), (0, 0, -1), .0007)
        st = P/8 if self.L == 0 else P/4
        for d in (-1, 1):
            for k in range(-14, 24):
                run = []
                for i in range(int(-108/st), int(108/st) + 1):
                    x = i*st
                    xr = d*(k*P - x)
                    if -136 < xr < 462 and abs(x) < self.seat_at(xr)[2]*870:
                        run.append(f(x/1000, xr/1000))
                for a, b in zip(run, run[1:]):
                    t = (b - a)/np.linalg.norm(b - a)
                    s = np.cross([0, 0, 1.0], t)
                    s = s/np.linalg.norm(s)*h
                    n = (1, 2)[self.L == 0]
                    for i in range(n):
                        p, q = a + (b-a)*i/n, a + (b-a)*(i + (1 if n == 1 else .70))/n
                        g = Mesh([p+s, p-s, q-s, q+s], [(0, 1, 2, 3)])
                        out.append(g if np.cross(g.v[1]-g.v[0], g.v[2]-g.v[0])[2] > 0 else g.flipped())
        return out

    def shock(self, s):
        """Federbein mit freiliegender Chromfeder ueber schwarzem Rohr, Alu-Topf unten."""
        K, A = self, self.add
        b = "swingarm"
        t, e = W(.112*s, 163, .625), W(.112*s, 98, .305)
        l = np.linalg.norm(e-t)
        q = lambda f: t + (e - t)*f
        A("chassis", "chrome", K.lathe([(-.013, .006), (-.011, .0105), (-.004, .0125), (.012, .0125), (.016, .0180), (.020, .0245), (.030, .0250), (.034, .0215), (.034, .010)], t, e-t, 28, lo=6, cap0=True, cap1=True), 3)
        A("chassis", "steel", K.cyl(t - [.018*s, 0, 0], t + [.017*s, 0, 0], .0095, 16, .001), 2)
        K.bolt(t + [.017*s, 0, 0], (s, 0, 0), .0080, .009, mat="chrome")
        A("chassis", "black", K.cyl(q(.10), q(.56), .0105, 14), 2)
        A(b, "black", K.cyl(q(.42), q(.72), .0135, 14), 3)
        if K.L <= 1:
            A("chassis", "chrome", self.spring(q(.032/l), q(.70), .0215, .0034, 15), 1)
        else:
            n = 11 if K.L == 2 else 6
            pr = []
            for i in range(n):
                z = l*(.032/l + (.70 - .032/l)*i/n)
                w = l*(.70 - .032/l)/n
                pr += [(z, .0185), (z + w*.45, .0250)]
            A("chassis", "chrome", K.lathe(pr + [(l*.70, .0185)], t, e-t, 16, lo=5), 4)
        A(b, "alu", K.lathe([(l*.690, .0245), (l*.700, .0255), (l*.720, .0255), (l*.728, .0215), (l*.90, .0205), (l*.915, .0170), (l*.940, .0125), (l*.965, .0120)], t, e-t, 26, lo=6, cap0=True, cap1=True), 3)
        A(b, "steel", K.cyl(e - [.015*s, 0, 0], e + [.015*s, 0, 0], .0120, 16, .001), 2)
        K.bolt(e + [.015*s, 0, 0], (s, 0, 0), .0080, .010, bone=b)

    def fender_place(self, c, r, crown, w):
        """Abbildung (Winkel-Bogenlaenge b, quer a) auf die Aussenflaeche eines Schutzblechs."""
        cr = np.array([(0, crown), (.45, crown*.85), (.75, crown*.45), (.94, -.004)])
        c = np.asarray(c, float)

        def f(a, t, z=0.0):
            y = np.interp(abs(a)/w, cr[:, 0], cr[:, 1])
            u = np.array([0, math.cos(t), math.sin(t)])
            return c + np.array([a, 0, 0]) + u*(r + y + z)
        return f

    def tyre(self):
        """Stollenreifen 2.75-16: glatter Unterbau, bei L0 echte Profilbloecke."""
        K = self
        prof = [(x, r + (.0028 if r > .262 and K.L >= 1 else 0)) for x, r in self.TPROF]
        full = np.array(self.TPROF)
        fl = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(full, axis=0), axis=1))])
        fl /= fl[-1]
        keep = {2: (0, 2, 3, 5, 7, 10, 12, 14, 15, 17), 3: (0, 3, 6, 11, 14, 17), 4: (0, 3, 6, 11, 14, 17)}.get(K.L, range(len(prof)))
        prof, v = [prof[i] for i in keep], [fl[i] for i in keep]
        s = K.n(80, 10)
        K.add("wheel", "tyre", K.lathe(prof, seg=80, lo=10, uvs=lambda i, j: (j/s*12, v[i])), 4)
        if K.L > 0:                 # ab L1 traegt die Normalmap das Profil
            return
        # Profil: tex.TREAD beschreibt eine Teilung als Vierecke (u, v); 48 Teilungen je Umdrehung
        import tex
        X, R = np.interp, full
        cen = lambda q: np.array([X(q, fl, R[:, 0]), X(q, fl, R[:, 1])])

        def nor(q):
            a, b = cen(q - .012), cen(q + .012)
            t = (b - a)/np.linalg.norm(b - a)
            return np.array([-t[1], t[0]])
        F = frame((1, 0, 0))
        V, Fc, U = [], [], []
        h = .0040
        for i in range(48):
            for quad in tex.TREAD:
                quad = np.array(quad, float)
                nq = 2 if abs(quad[:, 1] - .5).max() > .15 else 1
                base = len(V)
                g = []
                for j in range(nq + 1):
                    f = j/nq
                    p0, p1 = quad[0] + (quad[3]-quad[0])*f, quad[1] + (quad[2]-quad[1])*f
                    for z, ins in ((-.0006, 0), (h, .05)):
                        for e, (p, o) in enumerate(((p0, p1), (p1, p0))):
                            g.append(((p + (o-p)*ins), z))
                for (u, vv), z in g:
                    x = cen(vv) + nor(vv)*z
                    a = (i + u)/48*2*math.pi
                    V.append(np.array([x[0], 0, 0]) + x[1]*(math.cos(a)*F[:, 0] + math.sin(a)*F[:, 1]))
                    U.append(((i + u)/4, vv))
                ix = lambda j, z, e: base + j*4 + z*2 + e
                fs = []
                for j in range(nq):
                    fs += [(ix(j, 1, 0), ix(j, 1, 1), ix(j+1, 1, 1), ix(j+1, 1, 0)), (ix(j, 0, 0), ix(j, 1, 0), ix(j+1, 1, 0), ix(j+1, 0, 0)), (ix(j, 1, 1), ix(j, 0, 1), ix(j+1, 0, 1), ix(j+1, 1, 1))]
                fs += [(ix(0, 0, 0), ix(0, 0, 1), ix(0, 1, 1), ix(0, 1, 0)), (ix(nq, 1, 0), ix(nq, 1, 1), ix(nq, 0, 1), ix(nq, 0, 0))]
                a, b, c = (np.array(V[q]) for q in fs[0][:3])
                n = np.cross(b-a, c-a)
                if n @ (a*[0, 1, 1]) < 0:
                    fs = [q[::-1] for q in fs]
                Fc += fs
        K.add("wheel", "tyre", Mesh(V, Fc, [[U[q] for q in f] for f in Fc]), 1)


# ==================================================================== Baugruppen
def stock_body(L):
    import helmet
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
    b.swingarm()
    b.forks()
    b.front_fender()
    b.headlight()
    b.handlebar()
    b.controls()
    b.mirror_round("misc_e", -1)
    b.exhaust_stock()
    helmet.build(b)
    return b.parts


def stock_wheel(L, front):
    b = Builder(L)
    b.wheel(front)
    return b.parts
