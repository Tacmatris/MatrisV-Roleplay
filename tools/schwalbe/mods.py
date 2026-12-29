"""Tuningteile. Alle Koordinaten wie im Modell; der Exporter rechnet sie in das Bone-System um."""
import numpy as np
import meshlib as M
from meshlib import *
import model as MD
from model import A, CH, P1, P2, EX_X, bar_c

B = dict(bone='chassis')


def rebone(parts, b='chassis'):
    for p in parts:
        p.bone = b
    return parts


# --- Auspuff (startet immer am Kruemmerende)
def ex_black():
    return rebone(MD.silencer(mat=A('gun')))


def ex_sport():
    a, b = np.array([EX_X, .705, .2510]), np.array([-.186, -.300, .2740])
    d = (b - a) / np.linalg.norm(b - a)
    out = [revolve('reso', [(.0148, 0), (.0152, .02), (.0200, .10), (.0310, .20), (.0400, .28), (.0400, .38), (.0290, .48), (.0140, .555), (.0125, .575)], c=a, d=d, n=40, crease=20, orient=False, **B, **A('steel'))]
    MD.face_dir2(out[0], a, d)
    for h, r in ((.10, .0205), (.20, .0315), (.28, .0405), (.38, .0405), (.48, .0295)):       # Schweissnaehte
        out.append(MD.face_dir2(revolve('weld', [(r - .0006, h - .003), (r + .0008, h - .001), (r + .0008, h + .001), (r - .0006, h + .003)], c=a, d=d, n=32, orient=False, lod=1, **B, **A('cast')), a, d))
    out.append(revolve('can', [(0, .560), (.0270, .562), (.0320, .575), (.0325, .580), (.0325, .930), (.0320, .940), (.0270, .952), (.0170, .955), (.0165, .990), (.0145, .990), (.0140, .93), (0, .93)], c=a, d=d, n=40, crease=30, **B, **A('alu')))
    for h in (.600, .910):
        out.append(MD.face_dir2(revolve('band', [(.0325, h - .008), (.0338, h - .0075), (.0338, h + .0075), (.0325, h + .008)], 'chrome', a, d, 36, orient=False, lod=1, **B), a, d))
        for i in range(8):
            t = i * np.pi / 4
            R = axis_frame(d)
            n = R[:, 0] * np.cos(t) + R[:, 1] * np.sin(t)
            out.append(revolve('rivet', [(0, .0014), (.0018, .001), (.0024, 0)], 'chrome', a + d * h + n * .0337, n, 8, lod=0, **B))
    out.append(box('hang', a + d * .60 + np.array([.045, 0, .026]), (.075, .018, .004), bevel=.0008, lod=1, **B, **A('steel')))
    return out


def ex_short():
    prof = [(.0148, 0), (.0152, .03), (.0190, .11), (.0225, .20), (.0290, .29), (.0330, .34), (.0335, .345), (.0335, .56), (.0325, .570), (.0240, .578), (.0150, .580), (.0150, .620), (.0135, .620), (.0130, .56), (0, .56)]
    a, b = np.array([EX_X, .705, .2510]), np.array([-.183, -.206, .2680])
    d = (b - a) / np.linalg.norm(b - a)
    out = [revolve('short', prof, c=a, d=d, n=40, crease=30, **B, **CH)]
    for h in (.36, .54):
        out.append(MD.face_dir2(revolve('sband', [(.0335, h - .007), (.0350, h - .0065), (.0350, h + .0065), (.0335, h + .007)], 'chrome', a, d, 36, orient=False, lod=1, **B), a, d))
    out.append(box('shang', a + d * .50 + np.array([.045, 0, .028]), (.075, .018, .004), bevel=.0008, lod=1, **B, **A('steel')))
    return out


# --- Sitzbaenke
def seat_hump():
    return rebone(MD.seat(hump=.085, strap=False))


def seat_white():
    return rebone(MD.seat(mat=dict(mat='leather_w'), piping='gold'))


def seat_brown():
    return rebone(MD.seat(mat=dict(mat='leather_b'), piping='cream'))


# --- Heck
def rack_big():
    out = MD.rack()
    z = .800
    pts = [(-.105, -.100, z), (-.105, -.330, z), (-.090, -.362, z), (0, -.372, z), (.090, -.362, z), (.105, -.330, z), (.105, -.100, z), (.090, -.090, z), (0, -.090, z), (-.090, -.090, z)]
    out.append(tube('big_frame', spline(pts, seg(90, 28), closed=True, kind='pchip'), .0070, 'chrome', n=12, closed=True, **B))
    for x in (-.055, 0, .055):
        out.append(tube('big_bar', [(x, -.090, z), (x, -.369, z)], .0048, 'chrome', n=10, lod=2, **B))
    for sg in (-1, 1):                         # Stuetzen auf den Seriengepaecktraeger
        out.append(tube('big_leg', [(sg * .056, -.115, z), (sg * .056, -.119, .728)], .0060, 'chrome', n=10, lod=2, **B))
        out.append(tube('big_leg', [(sg * .056, -.315, z), (sg * .056, -.318, .594)], .0060, 'chrome', n=10, lod=2, **B))
    return rebone(out)


def sissybar():
    out = MD.rack()
    pts = [(-.056, -.112, .735), (-.062, -.118, .90), (-.066, -.140, 1.03), (-.050, -.150, 1.085), (0, -.152, 1.100), (.050, -.150, 1.085), (.066, -.140, 1.03), (.062, -.118, .90), (.056, -.112, .735)]
    out.append(tube('sissy', spline(pts, seg(80, 24)), .0075, 'chrome', n=12, **B))
    n = seg(26, 12)
    el = superellipse(n, .066, .058, 4)
    rings = [np.stack([el[:, 0] * s, np.full(n, y) - (el[:, 1] * .10), .985 + el[:, 1] * s], 1) for y, s in ((-.136, .90), (-.128, 1), (-.112, 1), (-.100, .88), (-.097, .5))]
    p = loft('sissypad', rings, 'leather', crease=50, **B)
    p.uv = p.V[:, [0, 2]] / .12
    out.append(p)
    return rebone(out)


def topcase():
    out = rack_big()
    n = seg(40, 16)
    def ring(s, z, f=1):
        el = superellipse(n, .165, .135, 5)
        return np.c_[el * s * f + np.array([0, -.235]), np.full(n, z)]
    out.append(loft('case_low', [ring(.86, .806), ring(.90, .809), ring(.98, .86), ring(1, .925)], crease=40, **B, **A('black')))
    out.append(loft('case_seal', [ring(1.012, .924), ring(1.012, .934)], crease=40, lod=1, **B, **A('rubber')))
    out.append(loft('case_lid', [ring(1, .932), ring(.995, .965), ring(.96, 1.000), ring(.86, 1.020), ring(.5, 1.030)], 'paint1', crease=50, **B))
    out.append(box('case_lock', (0, -.3735, .930), (.034, .008, .030), 'chrome', .002, lod=1, **B))
    for sg in (-1, 1):
        out.append(box('case_refl', (sg * .095, -.368, .885), (.060, .006, .022), bevel=.0015, lod=1, **B, **A('lensred')))
    return rebone(out)


def rack_none():
    out = []
    for sg in (-1, 1):
        out += bolt('rackbolt', (sg * .050, -.098, .7265), (0, -.45, .89), .0055, .004, mat='parts', cell=MD.C['black'], lod=2)
    return rebone(out)


# --- Kotfluegel vorn (am Bone forks_u)
def fender_sport():
    return rebone(MD.fender('fender_s', cut=(.17, .80)) + fbolts(False), 'forks_u')


def fender_chrome():
    out = MD.fender(lipmat='chrome') + fbolts(True)
    # Zierkamm mit Schwalbe auf dem Grat
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(MD.F_R, axis=0), axis=1))]
    d /= d[-1]
    t = np.linspace(.035, .40, seg(26, 8))
    r, l = PchipInterpolator(d, MD.F_R)(t), PchipInterpolator(d, MD.F_L)(t)
    u = (r - l) / np.linalg.norm(r - l, axis=1, keepdims=True)
    path = np.c_[np.zeros(len(t)), r + u * .0045]
    k = np.sin(np.linspace(.15, np.pi - .1, len(t))) ** .5
    out.append(tube('crest', path, .0040 * k + .0010, 'chrome', n=10, ry=.0040 * k + .001, lod=2, bone='forks_u'))
    return rebone(out, 'forks_u')


def fbolts(low):
    out = []
    for sg in (-1, 1):
        out += bolt('fbolt_hi', (sg * .0875, 1.007, .5705), (sg, .05, .15), .0085, .008, bone='forks_u', lod=1)
    return out


# --- Spritzlappen hinten
def mudflap():
    n = seg(13, 5)
    x = np.linspace(-.062, .062, n)
    v = np.linspace(0, 1, seg(13, 5))
    P = np.stack([np.stack([x * (1 + .12 * t), np.full(n, -.352 - .018 * t - .010 * t * t), np.full(n, .312 - .165 * t + .012 * t ** 8 * 0) + .010 * t ** 6 * (np.abs(x) / .062) ** 4], 1) for t in v])
    out = sheet('flap', P, 'parts', .004, cell=MD.C['rubber'], **B)
    out.append(box('flap_clamp', (0, -.352, .308), (.126, .010, .016), 'chrome', .002, lod=2, **B))
    for sg in (-1, 1):
        out.append(revolve('flap_refl', [(0, .0045), (.013, .0035), (.015, 0), (.015, -.003)], c=(sg * .035, -.3685, .215), d=(0, -1, .14), n=22, lod=1, **B, **A('lensred')))
        out.append(MD.face_dir(revolve('flap_ring', [(.0148, .001), (.0162, .003), (.0175, 0), (.0175, -.003)], 'chrome', (sg * .035, -.3685, .215), (0, -1, .14), 22, orient=False, lod=1, **B), (0, -1, .14)))
    return rebone(out)


# --- Sturzbuegel
def crashbar(mat):
    out = []
    for sg in (-1, 1):
        pts = [(.150, .800, .296), (.225, .845, .292), (.288, .905, .300), (.312, .945, .350), (.315, .962, .440), (.306, .965, .530), (.284, .955, .590), (.262, .925, .612), (.250, .893, .612)]
        q = np.array(pts) * np.array([sg, 1, 1])
        out.append(tube('crash', spline(q, seg(70, 22)), .0095, n=12, **B, **mat))
        out.append(tube('crash_x', [np.array([sg * .3125, .950, .400]), np.array([sg * .258, .868, .400])], .0065, n=10, lod=2, **B, **mat))
        out.append(MD.face_dir(revolve('crash_pad', [(0, .004), (.014, .004), (.016, .002), (.016, -.004)], c=q[-1] + np.array([0, .002, 0]), d=(sg * .4, 1, 0), n=16, lod=1, orient=False, **B, **mat), (sg * .4, 1, 0)))
    return rebone(out)


def crash_chrome():
    return crashbar(CH)


def crash_black():
    return crashbar(A('black'))


# --- Packtaschen
def bags():
    out = []
    full = MD.rear_body()[0]
    V = full.V
    for sg in (-1, 1):
        y0, y1, z0, z1 = -.235, .055, .455, .690
        m = (V[:, 0] * sg > 0) & (V[:, 1] > y0) & (V[:, 1] < y1) & (V[:, 2] > z0) & (V[:, 2] < z1)
        w = [np.abs(V[m & (np.abs(V[:, 1] - q) < .02), 0]).max() for q in (y0 + .02, y1 - .02)]
        xi, yaw = max(w[1], (w[0] + w[1]) / 2) + .004, np.arctan2(w[1] - w[0], y1 - y0 - .04)
        first = len(out)
        n = seg(36, 14)
        el = superellipse(n, (y1 - y0) / 2, (z1 - z0) / 2, 6)
        c = np.array([(y0 + y1) / 2, (z0 + z1) / 2])
        def ring(x, s):
            q = el * s
            q = q + np.array([0, 0])
            return np.c_[np.full(n, sg * x), c + q]
        p = loft('bag', [ring(xi, .965), ring(xi + .006, 1), ring(xi + .070, 1), ring(xi + .084, .95), ring(xi + .088, .80)], 'leather_b', crease=50, **B)
        p.uv = np.stack([p.V[:, 1] / .12, (p.V[:, 2] + np.abs(p.V[:, 0])) / .12], 1)
        out.append(p)
        # Klappe
        yy = np.linspace(y0 - .004, y1 + .004, seg(9, 4))
        prof = [(xi - .001, z1 + .001), (xi + .045, z1 + .006), (xi + .078, z1 + .002), (xi + .0905, z1 - .018), (xi + .0925, z1 - .060), (xi + .0925, z1 - .105)]
        P = np.array([[(sg * x, y, z - (.018 * np.abs(2 * (y - c[0]) / (y1 - y0)) ** 4 if i == len(prof) - 1 else 0) * -1) for y in yy] for i, (x, z) in enumerate(prof)])
        fl = sheet('bagflap', P, 'leather_b', .003, flip=False, **B)
        MD.face_dir(fl[0], (sg, 0, .5)); MD.face_dir(fl[1], (-sg, 0, -.5))
        for f in fl:
            f.uv = np.stack([f.V[:, 1] / .12, (f.V[:, 2] - np.abs(f.V[:, 0])) / .12], 1)
        out += fl
        for y in (y0 + .070, y1 - .070):
            q = [(sg * (xi + .0945), y, z1 - .050), (sg * (xi + .0945), y, z1 - .125), (sg * (xi + .0905), y, z1 - .165)]
            out.append(tube('bagstrap', q, .0014, n=6, ry=.0095, up=(1, 0, 0), lod=1, **B, **A('brown')))
            out.append(box('bagbuckle', (sg * (xi + .0960), y, z1 - .122), (.004, .026, .022), 'chrome', .001, lod=1, **B))
        # Halteriemen ueber das Heck unter die Sitzbank
        y = c[0] + .045
        out.append(tube('bagyoke', spline([(sg * (xi + .02), y, z1 - .002), (sg * (xi + .004), y, z1 + .030), (sg * (.130), y, .746)], seg(10, 4)), .0016, n=6, ry=.0180, up=(sg, 0, .3), lod=1, **B, **A('brown')))
        cs, sn = np.cos(yaw * sg), np.sin(yaw * sg)       # der Heckverjuengung folgen, Drehpunkt = Vorderkante
        for p in out[first:]:
            q = p.V - np.array([sg * xi, y1, 0])
            f = np.clip((np.abs(p.V[:, 0]) - .128) / .02, 0, 1) if p.name == 'bagyoke' else 1
            p.V = p.V + np.stack([(q[:, 0] * cs + q[:, 1] * sn) - q[:, 0], (-q[:, 0] * sn + q[:, 1] * cs) - q[:, 1], 0 * q[:, 2]], 1) * (f[:, None] if np.ndim(f) else 1)
    return rebone(out)


# --- Lampenring
def ring_paint():
    return rebone([MD.lamp_ring(mat=P1)] + ring_extra())


def ring_chrome():
    return rebone([MD.lamp_ring(mat=CH)] + ring_extra())


def ring_grille():
    out = [MD.lamp_ring(mat=CH)] + ring_extra()
    c, d = np.array([0, 1.0555, .8180]), np.array([0, 1., -.13]) / np.hypot(1, .13)
    R = axis_frame(d)
    dome = lambda q: .010 * (1 - (q / .070) ** 2)
    for i in range(-3, 4):
        x = i * .0175
        h = np.sqrt(.066 ** 2 - x ** 2)
        z = np.linspace(-h, h, seg(13, 5))
        out.append(tube('gr_v', np.stack([np.full_like(z, x), z, dome(np.hypot(x, z)) + .003], 1) @ R.T + c, .0017, 'chrome', n=8, lod=2))
    for zz in (-.024, .024):
        h = np.sqrt(.066 ** 2 - zz ** 2)
        x = np.linspace(-h, h, seg(13, 5))
        out.append(tube('gr_h', np.stack([x, np.full_like(x, zz), dome(np.hypot(x, zz)) + .0012], 1) @ R.T + c, .0015, 'chrome', n=8, lod=1))
    w = np.linspace(0, 2 * np.pi, seg(40, 14), endpoint=False)
    out.append(tube('gr_r', np.stack([.0665 * np.cos(w), .0665 * np.sin(w), np.full_like(w, .0035)], 1) @ R.T + c, .0024, 'chrome', n=8, closed=True, lod=2))
    return rebone(out)


def ring_extra():
    return [p for p in MD.headlight() if p.bone == 'misc_h' and p.name != 'bezel']


# --- Spiegel (am Bone handlebars)
def mirror_round():
    return rebone(MD.mirror(-1, kind='round') + MD.mirror(1, kind='round'), 'handlebars')


def mirror_pair():
    return rebone(MD.mirror(-1) + MD.mirror(1), 'handlebars')


def mirror_none():
    b0 = bar_c(-.322)
    return rebone([MD.face_dir2(revolve('plug', [(.0150, -.004), (.0162, -.003), (.0162, .003), (.0150, .004)], c=b0, d=(1, 0, 0), n=20, orient=False, lod=2, **A('black')), b0, np.array([1., 0, 0]))], 'handlebars')


# --- Windschild (am Bone handlebars)
def screen(h, w, mat):
    out = []
    ns, nv = seg(33, 11) | 1, seg(21, 7)
    s = np.linspace(-1, 1, ns)
    z0 = 1.012
    P = np.empty((nv, ns, 3))
    for i, v in enumerate(np.linspace(0, 1, nv)):
        ww = w * (.86 + .14 * np.sin(np.pi * min(v * 1.2, 1) * .5)) * (1 - max(0, v - .72) ** 2 * 4.2)
        top = z0 + h - .10 * h * np.abs(s) ** 4
        bot = z0 + .018 * np.abs(s) ** 2 - .020 * (1 - np.abs(s) ** 2)
        z = bot + (top - bot) * v
        P[i] = np.stack([s * ww, .925 - .060 * s ** 2 - (z - z0) * .36, z], 1)
    g = grid('screen', P, mat)
    MD.face_dir(g, (0, 1, 0))
    b = g.copy(name='screen_b')
    b.F = b.F[:, ::-1]
    N = grid_normals(P).reshape(-1, 3)
    b.V = b.V + np.sign(-(N[:, 1:2])) * N * .0025
    out += [g, b]
    edge = np.vstack([P[0], P[1:-1, -1], P[-1, ::-1], P[-2:0:-1, 0]])
    out.append(tube('screen_edge', edge, .0030, n=6, closed=True, lod=2, **A('rubber')))
    f = lambda x, z: np.array([x, .925 - .060 * (x / (w * .92)) ** 2 - (z - z0) * .36, z])
    for sg in (-1, 1):                          # Halter vom Lenkerrohr
        x = .168
        b0 = bar_c(sg * x)
        for z in (1.030, 1.100):
            e = f(sg * x * .93, z)
            out.append(tube('screen_arm', [b0 + np.array([0, .008, .010]), e], .0050, 'chrome', n=10, lod=2))
            out += bolt('screen_bolt', e + np.array([0, .004, 0]), (0, 1, .36), .0065, .004, lod=1)
        out.append(MD.face_dir2(revolve('screen_clamp', [(.0112, -.008), (.0170, -.0075), (.0170, .0075), (.0112, .008)], 'chrome', b0, (1, 0, 0), 20, orient=False, lod=1), b0, np.array([1., 0, 0])))
    return rebone(out, 'handlebars')


def screen_high():
    return screen(.400, .230, 'glass')


def screen_low():
    return screen(.185, .190, 'glass_d')


# (Datei, Label, deutsche Bezeichnung, VMT, Bone, ausgeblendete Serienteile, Funktion)
MODS = [
    ('schw_ex1', 'Auspuff schwarz', 'EXHAUST', 'chassis', ['misc_a'], ex_black),
    ('schw_ex2', 'Reso-Sportauspuff', 'EXHAUST', 'chassis', ['misc_a'], ex_sport),
    ('schw_ex3', 'Kurzer Chromauspuff', 'EXHAUST', 'chassis', ['misc_a'], ex_short),
    ('schw_seat1', 'Hoeckersitzbank', 'BONNET', 'chassis', ['misc_b'], seat_hump),
    ('schw_seat2', 'Sitzbank cremeweiss', 'BONNET', 'chassis', ['misc_b'], seat_white),
    ('schw_seat3', 'Sitzbank braun', 'BONNET', 'chassis', ['misc_b'], seat_brown),
    ('schw_rack1', 'Chrom-Gepaecktraeger', 'SPOILER', 'chassis', ['misc_c'], rack_big),
    ('schw_rack2', 'Sissybar', 'SPOILER', 'chassis', ['misc_c'], sissybar),
    ('schw_rack3', 'Topcase', 'SPOILER', 'chassis', ['misc_c'], topcase),
    ('schw_rack4', 'Ohne Gepaecktraeger', 'SPOILER', 'chassis', ['misc_c'], rack_none),
    ('schw_fend1', 'Kurzer Kotfluegel', 'BUMPER_F', 'forks_u', ['misc_f'], fender_sport),
    ('schw_fend2', 'Kotfluegel mit Chromzier', 'BUMPER_F', 'forks_u', ['misc_f'], fender_chrome),
    ('schw_flap1', 'Spritzlappen', 'BUMPER_R', 'chassis', [], mudflap),
    ('schw_bar1', 'Sturzbuegel Chrom', 'SKIRT', 'chassis', [], crash_chrome),
    ('schw_bar2', 'Sturzbuegel schwarz', 'SKIRT', 'chassis', [], crash_black),
    ('schw_bag1', 'Leder-Packtaschen', 'CHASSIS', 'chassis', [], bags),
    ('schw_ring1', 'Lampenring in Wagenfarbe', 'GRILL', 'chassis', ['misc_h'], ring_paint),
    ('schw_ring2', 'Lampenring Chrom', 'GRILL', 'chassis', ['misc_h'], ring_chrome),
    ('schw_ring3', 'Chromring mit Steinschlaggitter', 'GRILL', 'chassis', ['misc_h'], ring_grille),
    ('schw_mir1', 'Runde Chromspiegel (Paar)', 'WING_L', 'handlebars', ['misc_d'], mirror_round),
    ('schw_mir2', 'Originalspiegel (Paar)', 'WING_L', 'handlebars', ['misc_d'], mirror_pair),
    ('schw_mir3', 'Ohne Spiegel', 'WING_L', 'handlebars', ['misc_d'], mirror_none),
    ('schw_wind1', 'Tourenscheibe', 'ROOF', 'handlebars', [], screen_high),
    ('schw_wind2', 'Sportscheibe getoent', 'ROOF', 'handlebars', [], screen_low),
]
