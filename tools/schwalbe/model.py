"""Simson Schwalbe KR51/1 - Geometrie. Koordinaten beim Bauen: y=0 Hinterachse, z=0 Boden, +y vorne, links = -x."""
import numpy as np
import meshlib as M
from meshlib import *

WB = 1.190            # Radstand (Datenblatt)
RT, TW = .275, .072   # Reifen 2.75-16
AX_F, AX_R = np.array([0, WB, RT]), np.array([0, 0, RT])
RAKE = np.radians(26.5)
ST = np.array([0, .790, .990])                       # Lenkkopf-Referenzpunkt auf der Lenkachse
# Farbfelder im Atlas (Spalte, Zeile) von 8x8 - Farben siehe textures.py
C = dict(cream=(0, 0), black=(1, 0), alu=(2, 0), steel=(3, 0), gold=(4, 0), brass=(5, 0), dark=(6, 0), greyp=(7, 0),
         rubber=(0, 1), white=(1, 1), red=(2, 1), silver=(3, 1), cast=(4, 1), gun=(5, 1), brown=(6, 1), strap=(7, 1), script=(0, 2), lensred=(1, 2))


def A(c):
    return dict(mat='parts', cell=C[c])


CH = dict(mat='chrome')
P1, P2 = dict(mat='paint1'), dict(mat='paint2')


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


# ------------------------------------------------------------------ Bug / Lampenverkleidung
y_front = pc([.905, .83, .76, .735, .70, .683, .655, .60, .56], [1.060, 1.049, 1.031, 1.026, 1.0225, 1.020, 1.006, .998, .994])
hw_front = pc([.905, .84, .76, .72, .66, .60, .56], [.078, .080, .078, .076, .078, .084, .088])
S_PTS = np.array([(.138, .853, .868), (.141, .868, .850), (.144, .880, .830), (.148, .902, .790), (.153, .922, .740), (.157, .930, .690),
                  (.163, .930, .620), (.167, .926, .570), (.173, .912, .478), (.178, .878, .365), (.180, .852, .305)])
R_PTS = np.array([(.148, .846, .870), (.200, .838, .863), (.234, .842, .842), (.253, .856, .806), (.262, .870, .755), (.265, .880, .690),
                  (.2655, .881, .610), (.266, .877, .550), (.266, .862, .478), (.266, .830, .365), (.265, .812, .305)])
sx, sy = pc(S_PTS[:, 2], S_PTS[:, 0]), pc(S_PTS[:, 2], S_PTS[:, 1])


def z_low(ax):
    return .655 - .084 * smooth((ax - .035) / .135) ** 1.15


def cowl_section(z, s):
    """s in [0,1]: vorne Mitte -> Naht. z,s Arrays gleicher Form"""
    yf, hf, xs, ys = y_front(z), hw_front(z), sx(z), sy(z)
    r = .022
    # Kurve: gerade Front bis hf-r, Rundung, dann leicht konkave Flanke
    k = [0, .30, .42, .55, .78, 1]
    X = np.stack([0 * z, hf - r, hf - .25 * r, hf + .10 * (xs - hf), hf + .46 * (xs - hf), xs], 0)
    Y = np.stack([yf + .0015, yf - .001, yf - .35 * r, yf - r - .10 * (yf - ys - r), yf - .58 * (yf - ys), ys], 0)
    out = np.empty(z.shape + (2,))
    f = CubicSpline(k, np.stack([X, Y], -1), axis=0, bc_type='natural')
    idx = np.indices(z.shape)
    v = np.empty(z.shape + (2,))
    for i in np.ndindex(z.shape[0]):           # zeilenweise gleiches s
        pass
    su = s[0] if s.ndim > 1 else s
    val = f(su)                                 # (ns, rows, ns, 2) -> diagonal
    for j in range(len(su)):
        v[:, j] = val[j][:, j]
    return v


def cowl():
    out = []
    ns, nz = 41, seg(56, 14)
    s = np.r_[-np.linspace(1, 0, ns // 2 + 1), np.linspace(0, 1, ns // 2 + 1)[1:]] if False else np.linspace(-1, 1, seg(61, 21) | 1)
    a = np.abs(s)
    rows = []
    zt = .868
    v = np.linspace(0, 1, nz)
    # Unterkante haengt von x ab -> kurz iterieren
    x0 = np.interp(a, [0, .3, .55, 1], [0, .07, .10, .168])
    zl = z_low(x0)
    Z = zl[None] + (zt - zl[None]) * v[:, None]
    XY = cowl_section(Z, np.broadcast_to(a, Z.shape))
    base = np.stack([XY[..., 0] * np.sign(s)[None], XY[..., 1], Z], -1)
    top = base[-1]
    capr = []
    R = .024
    for ph in np.linspace(0, np.pi / 2, seg(9, 4))[1:]:
        d = R * (1 - np.cos(ph))
        q = top.copy()
        q[:, 0] *= np.maximum(0, 1 - d / np.maximum(sx(zt), 1e-6))
        q[:, 2] = zt + R * np.sin(ph) + (q[:, 1] < .9) * 0
        capr.append(q)
    e = capr[-1]
    for k in np.linspace(1, 0, seg(12, 5))[1:]:
        q = e.copy()
        q[:, 0] *= k
        q[:, 2] += .013 * (1 - k ** 2)
        capr.append(q)
    P = np.concatenate([base, np.stack(capr)], 0)
    front, rear = sheet('cowl', P, 'paint1', .0025, flip=False, back='parts', back_cell=C['dark'], crease=50)
    # Lampenoeffnung ausschneiden (vom Lampenring verdeckt)
    for p in (front, rear):
        c = p.V[p.F].mean(1)
        inside = (np.abs(c[:, 0] / .070) ** 3 + np.abs((c[:, 2] - .8215) / .063) ** 3 < 1) & (c[:, 1] > .98)
        p.F = p.F[~inside]
    out += [front, rear]
    # Keder (Naht Bug / Beinschild)
    for sg in (-1, 1):
        zz = np.linspace(.573, .869, 40)
        path = np.stack([sg * (sx(zz) + .0015), sy(zz) - .001, zz], 1)
        out.append(tube('piping', spline(path, seg(44)), .0046, n=8, **A('greyp'), lod=2))
        for z, off in ((.831, -.012), (.584, -.004)):
            c = np.array([sg * (sx(z) + off * .55), sy(z) - off * .85 + .004, z])
            d = np.array([sg * .62, .78, 0.05])
            out += bolt('cowlbolt', c, d, .0075, .004, hexa=False, lod=1)
    return out


def lamp_ring(name='bezel', scale=1., mat=None, bone='misc_h'):
    mat = mat or A('cream')
    n = seg(72, 20)
    sq = superellipse(n, .0830, .0748, 3.6)
    sq[:, 0] *= 1 - .07 * np.clip(-sq[:, 1] / .0748, 0, 1) ** 1.5
    w = np.arctan2(sq[:, 1], sq[:, 0])
    ci = np.stack([np.cos(w), np.sin(w)], 1)
    zc = .8198
    yp = pc([.735, .76, .80, .83, .90], [1.0275, 1.0345, 1.0445, 1.0515, 1.0625])

    def ring(q, off):
        z = zc + q[:, 1] * scale
        return np.stack([q[:, 0] * scale, yp(z) + off, z], 1)
    rs = [ring(sq * .985, -.020), ring(sq * 1.0, -.012), ring(sq * 1.004, -.001), ring(sq * .995, .0045), ring(sq * .975, .0065), ring(sq * .95, .0055)]
    for t, o in ((.25, .001), (.55, -.006), (.85, -.013), (1, -.017)):
        rs.append(ring(sq * .945 * (1 - t) + ci * .0640 * t, o))
    p = loft(name, rs, caps=False, bone=bone, crease=45, **mat)
    P = np.asarray(rs)
    p = grid(name, P, cv=True, bone=bone, crease=45, flip=True, **mat)
    # Orientierung: Normalen muessen vorne nach +y zeigen
    a, b, c = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    nn = np.cross(b - a, c - a)
    if nn[-n:, 1].sum() < 0:
        p.F = p.F[:, ::-1]
    return p


def headlight():
    out = [lamp_ring()]
    c = np.array([0, 1.0500, .8180])
    d = np.array([0, 1., -.13])
    d /= np.linalg.norm(d)
    r = .0650
    lens = revolve('headlens', [(0, .010), (r * .3, .0092), (r * .6, .0065), (r * .85, .002), (r * .97, -.0025), (r, -.005)], 'lens_head', c - d * .013, d, 48, light=1, bone='headlight_l', orient=False)
    lens = disc_uv(lens, c, d, r)
    out.append(face_dir(lens, d))
    ref = revolve('reflector', [(r * .99, -.004), (r * .85, -.017), (r * .6, -.031), (r * .3, -.040), (.010, -.043)], 'chrome', c - d * .013, d, 40, bone='headlight_l', orient=False, lod=2)
    out.append(face_dir(ref, d))
    out.append(revolve('bulb', [(0, -.012), (.006, -.014), (.009, -.022), (.007, -.034), (.007, -.043)], c=c - d * .013, d=d, n=12, bone='headlight_l', lod=0, **A('white')))
    rim = revolve('lampseal', [(r * .985, -.006), (r * 1.0, -.001), (r * 1.03, -.003), (r * 1.03, -.007)], c=c - d * .013, d=d, n=48, orient=False, lod=1, bone='misc_h', **A('alu'))
    out.append(face_dir(rim, d))
    for sg in (-1, 1):
        out += bolt('ringbolt', (sg * .0755, 1.0500, .817), (sg * .15, 1, -.1), .0038, .003, mat='parts', cell=C['steel'], washer=False, hexa=False, bone='misc_h', lod=0)
    # Hupengitter
    out += horn_grille()
    return out


def face_dir(p, d):
    a, b, c = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    if (np.cross(b - a, c - a) @ np.asarray(d, float)).sum() < 0:
        p.F = p.F[:, ::-1]
    return p


def horn_grille():
    out = []
    c, d = np.array([0, 1.0205, .694]), np.array([0, 1., -.10])
    d /= np.linalg.norm(d)
    r = .0285
    k = dict(bone='misc_l')
    dome = lambda q: .0060 * (1 - (q / r) ** 2)
    out.append(face_dir(revolve('horn_rim', [(r * .90, .0010), (r * .93, .0048), (r * 1.0, .0060), (r * 1.07, .0040), (r * 1.09, -.006)], 'chrome', c, d, 40, orient=False, lod=2, **k), d))
    q = np.linspace(0, r * .91, seg(7, 3))
    out.append(face_dir(revolve('horn_dome', np.c_[q, dome(q)], 'chrome', c, d, 36, orient=False, lod=2, **k), d))
    R = axis_frame(d)
    for i in range(-3, 4):                    # senkrechte Schlitze
        if i == 0:
            continue
        x = i * r * .235
        h = np.sqrt((r * .84) ** 2 - x ** 2)
        lo = -h
        hi = h if abs(i) > 1 else -h * .35
        for a, b in ((lo, hi),) if abs(i) > 1 else ((lo, hi), (h * .35, h)):
            z = np.linspace(a, b, seg(9, 3))
            path = np.stack([np.full_like(z, x), z, dome(np.hypot(x, z)) + .0002], 1) @ R.T + c
            out.append(tube('horn_slot', path, .0004, n=6, ry=.0013, up=d, lod=1, **k, **A('dark')))
    return out


# ------------------------------------------------------------------ Beinschilde
def shield_curves(n):
    t = np.linspace(0, 1, n)
    dl = np.r_[0, np.cumsum(np.linalg.norm(np.diff(R_PTS, axis=0), axis=1))]
    dl /= dl[-1]
    return PchipInterpolator(dl, S_PTS)(t), PchipInterpolator(dl, R_PTS)(t)


def shields():
    out = []
    n, m = seg(56, 14), seg(18, 7)
    S, R = shield_curves(n)
    u = np.linspace(0, 1, m)
    bul = np.interp(np.linspace(0, 1, n), [0, .12, .35, .6, .85, 1], [.000, .012, .026, .026, .020, .014])
    P = S[:, None] * (1 - u)[None, :, None] + R[:, None] * u[None, :, None]
    nrm = np.array([.50, .866, 0])
    P = P + (bul[:, None] * (4 * u * (1 - u)) ** .9)[..., None] * nrm
    P[:, :, 1] -= .004 * u[None] ** 6
    # untere Kante leicht gerundet
    P[-1, :, 2] += .010 * u ** 3 * 0
    for sg in (1, -1):
        parts = sheet('shield', P, 'paint2', .002, flip=True, bone='misc_g', crease=50)
        parts[1].F = parts[1].F[:0]                    # Innenseite kommt vom Innenblech
        rim = np.vstack([R, S[-1:] * .5 + R[-1:] * .5 + nrm * bul[-1] * .9, S[-1:]])
        parts = [parts[0], tube('shield_rim', rim, .0036, 'paint2', n=8, bone='misc_g', lod=1)]
        for p in parts:
            q = p.copy()
            if sg < 0:
                if p.name.startswith('script'):
                    continue
                q.V[:, 0] *= -1
                q.F = q.F[:, ::-1]
            out.append(q)
        if sg < 0:
            out += badge_script(P, u, left=True)
    return out


SCRIPT = {   # Schriftzug "Schwalbe" wie auf dem Foto: kantige Schreibschrift, Einheit = Buchstabenhoehe
    'S': [[(4.6, 1.42), (.42, 1.42), (.18, 1.30), (.12, .86), (.26, .72), (.66, .62), (.70, .22), (.58, .06), (-.10, .0)]],
    'c': [[(.62, .68), (.22, .68), (.10, .56), (.08, .10), (.18, .0), (.58, .0)]],
    'h': [[(.12, 1.22), (.12, .0)], [(.12, .62), (.50, .68), (.58, .56), (.58, .0)]],
    'w': [[(.10, .68), (.10, .10), (.20, .0), (.44, .06), (.50, .68)], [(.50, .10), (.60, .0), (.84, .06), (.90, .68)]],
    'a': [[(.60, .68), (.22, .68), (.10, .56), (.08, .10), (.18, .0), (.50, .04), (.60, .14)], [(.60, .68), (.60, .0)]],
    'l': [[(.12, 1.42), (.12, .10), (.22, .0), (.30, .0)]],
    'b': [[(.12, 1.42), (.12, .0), (.50, .0), (.62, .12), (.62, .56), (.52, .68), (.12, .66)]],
    'e': [[(.10, .32), (.60, .36), (.60, .58), (.50, .68), (.20, .68), (.08, .56), (.08, .12), (.20, .0), (.95, .0)]]}


def badge_script(P, u, left=False):
    """Schwalbe-Schriftzug (Metall, erhaben), folgt der Blechflaeche"""
    n, m = P.shape[:2]
    a0, a1 = .06, .84                      # Anfang/Ende quer ueber das Schild (0 = Naht)
    z0, z1, H = .702, .753, .0125            # Grundlinie steigt an, Buchstabenhoehe
    strokes, x = [], .25
    for ch, adv in zip('Schwalbe', (.86, .74, .76, 1.08, .78, .40, .80, .80)):
        for st in SCRIPT[ch]:
            strokes.append([(x + a + .34 * b, b) for a, b in st])
        x += adv
    tot = x + .45
    strokes.append([(-.15, -.42), (x * .62, -.42)][:0] or [(-.05, -.36), (.9, -.36), (1.15, .0)])     # Auslauf des S unten links
    f = PchipInterpolator(np.linspace(0, 1, n), P, axis=0)
    tab = f(np.linspace(0, 1, 260))
    N = grid_normals(tab)
    if N[130, m // 2] @ np.array([.5, .86, 0]) < 0:
        N = -N

    def place(a, b):
        z = z0 + (z1 - z0) * a + b * H
        fr = np.clip(a0 + a * (a1 - a0), 0, 1) * (m - 1)
        i = min(int(fr), m - 2)
        t = fr - i
        col = tab[:, i] * (1 - t) + tab[:, i + 1] * t
        nc = N[:, i] * (1 - t) + N[:, i + 1] * t
        r = np.interp(-z, -col[:, 2], np.arange(260))
        j = min(int(r), 258)
        p = col[j] * (1 - r + j) + col[j + 1] * (r - j)
        nn = nc[j]
        return p, nn / np.linalg.norm(nn)
    out = []
    for st in strokes:
        q = np.array(st, float)
        q[:, 0] /= tot
        if not left:                         # rechtes Schild: Leserichtung von aussen zur Naht
            q[:, 0] = 1 - q[:, 0]
        # Steigung immer in Leserichtung
        pts, ns = [], []
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q * [tot, 1], axis=0), axis=1))]
        k = max(len(q), seg(3 * L[-1] + 2, 3))
        tt = np.unique(np.r_[L, np.linspace(0, L[-1], k)]) if M.Q > .8 else L
        for a, b in np.stack([np.interp(tt, L, q[:, 0]), np.interp(tt, L, q[:, 1])], 1):
            p, nn = place(a if left else a, b)
            if not left:
                p, nn = place(a, b + 0)
                dz = (z1 - z0) * (1 - 2 * a)
                p = p.copy(); p[2] += dz
            pts.append(p + nn * .0012)
            ns.append(nn)
        pts = np.array(pts)
        up = ns[0]
        if left:
            pts[:, 0] *= -1
            up = up * np.array([-1, 1, 1])
        out.append(tube('script', pts, .0014, 'parts', n=6, ry=.00125, up=up, bone='misc_g', lod=1, crease=50, cell=C['script']))
    return out


neck_y = pc([.90, .833, .776, .681, .60, .30], [.738, .756, .766, .776, .779, .779])
neck_w = pc([.90, .80, .70, .62, .55, .30], [.080, .084, .092, .112, .124, .126])


def inner_shield():
    """Innenblech: Rand -> Mulde -> Hals (Lenkkopfverkleidung) -> andere Seite"""
    ns, nz = seg(81, 25) | 1, seg(44, 12)
    s = np.linspace(-1, 1, ns)
    a = 1 - np.abs(s)                         # 0 = Rand, 1 = Mitte hinten
    k = np.array([0, .16, .34, .46, .62, .74, .88, 1.])
    rx, ry = pc(R_PTS[:, 2], R_PTS[:, 0]), pc(R_PTS[:, 2], R_PTS[:, 1])

    def sec(z):
        Rx, Ry, Sy, nw, ny = rx(z), ry(z), sy(z), neck_w(z), neck_y(z)
        pts = np.array([(Rx - .001, Ry - .002), (Rx - .045, Ry + .016), (max(.172, nw + .035), Sy - .030), (nw + .020, Sy - .052),
                        (nw + .002, .842), (nw * .97, .806), (nw * .62, ny + .008), (0, ny)])
        return PchipInterpolator(k, pts)(a)
    ztopf = lambda y, ax: np.minimum(.8680, .832 + (y - .756) * .60) - np.interp(ax, [.148, .200, .234, .253, .262], [0, .006, .026, .062, .112])
    P = np.empty((nz, ns, 3))
    zt = np.full(ns, .86)
    for _ in range(6):
        q = np.array([sec(z)[i] for i, z in enumerate(zt)])
        zt = np.clip(ztopf(q[:, 1], q[:, 0]), .60, .8690)
    for r, v in enumerate(np.linspace(0, 1, nz)):
        z = .3055 + (zt - .3055) * v
        q = np.array([sec(zz)[i] for i, zz in enumerate(z)])
        P[r] = np.stack([q[:, 0] * np.sign(s), q[:, 1], z], 1)
    out = [grid('inner', P, 'paint2', flip=True, crease=60, bone='misc_g')]
    face_dir(out[0], (0, -1, 0))
    fr = out[0].copy(name='inner_front', mat='parts', cell=C['dark'])         # Rueckseite Richtung Motor
    fr.F = fr.F[:, ::-1]
    fr.V = fr.V + np.array([0, .002, 0])
    fr.lod = 2
    out.append(fr)
    e = P[-1]                                   # Abdeckung zwischen Innenblech und Lampengehaeuse
    e = e[np.abs(e[:, 0]) < .212]
    ax = np.abs(e[:, 0])
    top = R_PTS[:4]                             # Oberkante des Beinschilds
    f = np.stack([e[:, 0], np.interp(ax, top[:, 0], np.r_[.858, top[1:, 1]]), np.where(ax < .15, .866 + .034 * (1 - (e[:, 0] / .15) ** 2), np.interp(ax, top[:, 0], top[:, 2]) - .001)], 1)
    c = grid('neckcover', np.array([e, e * .6 + f * .4, f]), 'paint1', crease=60)
    out.append(face_dir(c, (0, -.4, 1)))
    # graue Abdeckplatte am Lenkkopf
    n = seg(28, 12)
    w = np.linspace(0, 2 * np.pi, n, endpoint=False)
    pl = np.stack([.084 * np.cos(w), np.where(np.sin(w) > 0, .062 * np.abs(np.sin(w)) ** .7, -.050 * np.abs(np.sin(w)))], 1)
    d = np.array([0, -.595, .804])
    out.append(extrude('neckplate', pl, .003, c=(0, .800, .8680), d=d, up=(0, 1, .3), bevel=.0008, lod=2, **A('silver')))
    # Lenkschloss links im Schild
    c = np.array([-.172, .872, .752])
    out.append(revolve('lock', [(0, .006), (.006, .006), (.0125, .005), (.0145, .001), (.0145, -.006)], c=c, d=(-.10, -1, .12), n=20, lod=0, **A('gold')))
    out.append(revolve('lock2', [(0, .0075), (.0055, .0072), (.006, .005)], c=c, d=(-.10, -1, .12), n=14, lod=0, **A('black')))
    return out


# ------------------------------------------------------------------ Tunnel + Heck
tun_z = pc([.83, .80, .768, .722, .671, .616, .529, .470], [.682, .655, .625, .582, .546, .525, .516, .515])
tun_w = pc([.83, .80, .65, .47], [.127, .127, .131, .139])


def tunnel():
    out = []
    ny, nt = seg(36, 10), seg(40, 14)
    Y = np.linspace(.812, .474, ny)
    th = np.linspace(0, np.pi, nt)
    c, s = np.cos(th), np.sin(th)
    e = 2 / 2.9
    P = np.stack([tun_w(Y)[:, None] * np.sign(c) * np.abs(c) ** e, np.repeat(Y[:, None], nt, 1), .322 + (tun_z(Y)[:, None] - .322) * s ** e], -1)
    f, b = sheet('tunnel', P, 'paint1', .002, back='parts', back_cell=C['dark'])
    if (f.V[f.F[:200]].mean(1)[:, 0]).mean() > 0:
        pass
    outn = f.V[f.F].mean(1) - np.array([0, .65, .40])
    a, bb, cc = f.V[f.F[:, 0]], f.V[f.F[:, 1]], f.V[f.F[:, 2]]
    if np.einsum('ij,ij->i', np.cross(bb - a, cc - a), outn).sum() < 0:
        f, b = sheet('tunnel', P, 'paint1', .002, flip=True, back='parts', back_cell=C['dark'])
    out += [f, b]
    for y in (.8115, .4765):                       # Gummikeder an den Fugen
        k = 1.004
        path = np.stack([tun_w(y) * k * np.sign(c) * np.abs(c) ** e, np.full(nt, y), .322 + (tun_z(y) * 1.002 - .322) * s ** e], 1)
        out.append(tube('seam', path, .0022, n=6, lod=1, **A('black')))
    out.append(revolve('choke', [(0, .016), (.007, .016), (.0095, .013), (.0095, .008), (.006, .005), (.006, 0)], c=(0, .625, .5270), d=(0, .30, 1), n=12, lod=1, **A('black')))
    # Benzinhahn-Hebel in der Ecke
    out.append(tube('tap', [(-.055, .452, .528), (-.060, .458, .552), (-.060, .474, .564)], .0035, n=8, lod=0, **A('black')))
    out.append(revolve('tapk', [(0, .007), (.009, .007), (.009, -.004), (0, -.004)], c=(-.058, .455, .540), d=(-.2, 1, .4), n=12, lod=0, **A('black')))
    # Zierleiste am Trittbrett
    for sg in (-1, 1):
        out.append(box('sill', (sg * .1385, .665, .3400), (.010, .270, .026), 'chrome', .003, lod=1))
        out.append(box('sill_in', (sg * .1437, .665, .3400), (.002, .250, .013), bevel=.0006, lod=0, **A('dark')))
    return out


b_yf = pc([.758, .64, .614, .580, .550, .525, .508, .30], [.423, .423, .4235, .428, .437, .452, .4785, .4785])
b_yr = pc([.758, .751, .728, .678, .610, .544, .460, .350, .288], [-.045, -.058, -.107, -.187, -.258, -.302, -.328, -.342, -.352])
b_w = pc([.758, .735, .70, .64, .55, .42, .28], [.128, .141, .156, .166, .172, .173, .171])
b_low = pc([.4785, .341, .185, .170, .158, .147, .132, .110, .076, 0, -.029, -.110, -.168, -.248, -.313, -.36],
           [.314, .311, .309, .314, .326, .350, .378, .394, .400, .397, .393, .368, .344, .321, .304, .293])
PANEL = np.array([(.344, .20), (.344, .318), (.347, .442), (.345, .530), (.330, .584), (.292, .615), (.222, .627), (.10, .627), (-.014, .614), (-.100, .582),
                  (-.165, .530), (-.208, .465), (-.243, .395), (-.275, .33), (-.29, .20)])
RIBS = [((.286, .5345), (-.104, .5245)), ((.267, .4635), (-.115, .4530))]


def panel_disp(y, z):
    poly = spline(PANEL[1:-1], 160, kind='pchip')
    poly = np.vstack([PANEL[:1], poly, PANEL[-1:]])
    p = np.stack([y.ravel(), z.ravel()], 1)
    a, b = poly[:-1], poly[1:]
    ab = b - a
    dmin = np.full(len(p), 9.)
    for i in range(len(a)):
        t = np.clip(((p - a[i]) @ ab[i]) / (ab[i] @ ab[i] + 1e-12), 0, 1)
        dmin = np.minimum(dmin, np.linalg.norm(p - a[i] - t[:, None] * ab[i], axis=1))
    from matplotlib.path import Path
    ins = Path(np.vstack([poly, poly[:1]])).contains_points(p)
    d = np.where(ins, dmin, -dmin)
    h = .0045 * smooth((d + .004) / .012) + .0028 * np.exp(-((d - .006) / .0055) ** 2)
    for (y0, z0), (y1, z1) in RIBS:
        a0, v = np.array([y0, z0]), np.array([y1 - y0, z1 - z0])
        t = np.clip(((p - a0) @ v) / (v @ v), 0, 1)
        dd = np.linalg.norm(p - a0 - t[:, None] * v, axis=1)
        r = .0100 - .0050 * t
        h += .0065 * (1 - .35 * t) * np.sqrt(np.clip(1 - (dd / r) ** 2, 0, 1)) + 0
    return h.reshape(y.shape)


def rear_body():
    out = []
    nz = max(24, seg(110))
    nside = max(40, seg(170))
    nf, nc = seg(7, 4), seg(9, 5)

    def plan(z, half):
        yf, yr, w = b_yf(z), b_yr(z), b_w(z)
        # half: Liste (kind, t)
        L = yf - yr
        X, Y = [], []
        rc, rr = .045, .040
        def side_w(y):
            t = np.clip((y - yr) / .40, 0, 1)
            back = .42 + .58 * np.sin(np.pi / 2 * t) ** .85
            fr = 1 - .22 * (1 - smooth((yf - y) / .16)) 
            return w * back * fr
        for kind, t in half:
            if kind == 0:
                x = t * (side_w(yf - rc) - rc)
                y = yf
            elif kind == 1:
                an = t * np.pi / 2
                wc = side_w(yf - rc * (1 - np.cos(an)))
                x = wc - rc * (1 - np.sin(an))
                y = yf - rc * (1 - np.cos(an))
            elif kind == 2:
                y = yf - rc - t * (L - rc - rr)
                x = side_w(y)
            elif kind == 3:
                an = t * np.pi / 2
                y = yr + rr * (1 - np.sin(an))
                x = side_w(yr + rr) - rr * (1 - np.cos(an))
            else:
                y = yr
                x = (1 - t) * (side_w(yr + rr) - rr)
            X.append(x)
            Y.append(y)
        return np.array(X), np.array(Y)
    half = [(0, t) for t in np.linspace(0, 1, nf)[:-1]] + [(1, t) for t in np.linspace(0, 1, nc)[:-1]] + [(2, t) for t in np.linspace(0, 1, nside)] \
        + [(3, t) for t in np.linspace(0, 1, nc)[1:]] + [(4, t) for t in np.linspace(0, 1, nf)[1:]]
    zz = np.linspace(.284, .7515, 160)
    tabX, tabY = np.array([plan(z, half) for z in zz]).transpose(1, 0, 2)
    fx, fy = PchipInterpolator(zz, tabX, axis=0), PchipInterpolator(zz, tabY, axis=0)
    ns = len(half)
    zl = np.full(ns, .30)
    for _ in range(4):
        yl = np.array([np.interp(zl[j], zz, tabY[:, j]) for j in range(ns)])
        zl = b_low(yl)
    v = np.linspace(0, 1, nz)
    Z = zl[None] + (.7515 - zl[None]) * v[:, None]
    X, Y = np.empty_like(Z), np.empty_like(Z)
    for j in range(ns):
        X[:, j] = np.interp(Z[:, j], zz, tabX[:, j])
        Y[:, j] = np.interp(Z[:, j], zz, tabY[:, j])
    P = np.stack([X, Y, Z], -1)
    N = grid_normals(P)
    if N[nz // 2, ns // 2, 0] < 0:
        N = -N
    h = panel_disp(Y, Z) * np.clip((N[..., 0] - .35) / .3, 0, 1)
    P0 = P.copy()
    P = P + N * h[..., None]
    # obere Kante abrunden (unter der Sitzbank)
    cap = P[-1].copy()
    caprows = [cap]
    for k in (.9, .5, 0):
        q = cap.copy()
        q[:, 0] *= k
        q[:, 1] = .20 + (q[:, 1] - .20) * max(k, .0)
        q[:, 2] += .003
        caprows.append(q)
    P = np.concatenate([P, np.stack(caprows[1:])], 0)
    R = grid('body', P, 'paint1', crease=55, target=(15000, 9000, 3200, 1100, 260))
    a, b, c = R.V[R.F[:, 0]], R.V[R.F[:, 1]], R.V[R.F[:, 2]]
    if np.cross(b - a, c - a)[:, 0].sum() < 0:
        R.F = R.F[:, ::-1]
    L = R.mirror()
    full = Part('body', np.vstack([R.V, L.V]), np.vstack([R.F, L.F + len(R.V)]), 'paint1', crease=55, target=(30000, 13000, 4200, 1300, 260))
    out.append(full)
    # Innenseite (dunkel), grobes Gitter
    k1, k2 = max(1, nz // 24), max(1, ns // 40)
    Pi = P0[::k1, ::k2] - N[::k1, ::k2] * .005
    I = grid('body_in', Pi, crease=60, lod=1, **A('dark'))
    a, b, c = I.V[I.F[:, 0]], I.V[I.F[:, 1]], I.V[I.F[:, 2]]
    if np.cross(b - a, c - a)[:, 0].sum() > 0:
        I.F = I.F[:, ::-1]
    out += [I, I.mirror()]
    # umgelegte Unterkante
    e = P[0]
    path = np.vstack([e, (e * np.array([-1, 1, 1]))[::-1][1:]])
    m = (path[:, 1] < .470)
    out.append(tube('body_edge', spline(path[m], seg(150, 40), kind='linear'), .0030, 'paint1', n=6, lod=1))
    for sg in (-1, 1):
        out += bolt('bodybolt', (sg * .1430, .446, .334), (sg, .1, 0), .0075, .004, hexa=True, lod=1)
    return out


# ------------------------------------------------------------------ Kotfluegel vorn
F_R = np.array([(1.402, .567), (1.352, .611), (1.285, .642), (1.203, .660), (1.104, .664), (1.034, .653), (.970, .628), (.922, .585), (.890, .500), (.868, .390), (.850, .290), (.836, .222)])
F_L = np.array([(1.372, .551), (1.318, .549), (1.257, .547), (1.191, .541), (1.122, .522), (1.081, .487), (1.046, .430), (1.018, .362), (.990, .296), (.965, .252), (.926, .216), (.876, .204)])
F_W = np.array([.050, .061, .069, .076, .082, .087, .088, .085, .080, .076, .072, .066])


def fender(name='fender', bone='misc_f', cut=None, mat='paint1', lipmat=None):
    nt, ns = seg(64, 18), seg(37, 13) | 1
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(F_R, axis=0), axis=1))]
    d /= d[-1]
    t = np.linspace(0, 1, nt)
    if cut:
        t = np.linspace(cut[0], cut[1], nt)
    Rr, Ll, W = (PchipInterpolator(d, q)(t) for q in (F_R, F_L, F_W))
    th = np.linspace(0, np.pi, ns)
    if M.Q > .4:                              # Mittelgrat fein aufloesen
        th = np.unique(np.r_[th[np.abs(th - np.pi / 2) > .16], np.pi / 2 + np.array([-.12, -.08, -.045, -.018, 0, .018, .045, .08, .12])])
        ns = len(th)
    c, s = np.cos(th), np.sin(th)
    ex = np.interp(t, [0, .35, .7, 1], [2.0, 2.15, 2.4, 2.5])[:, None]
    X = np.sign(c)[None] * np.abs(c)[None] ** (2 / ex)
    H = s[None] ** (2 / ex)
    P = np.empty((nt, ns, 3))
    P[..., 0] = W[:, None] * X * (1 + .055 * (1 - H) ** 6 * np.sin(np.pi * np.clip(t, 0, 1))[:, None] ** .5)
    yz = Ll[:, None] + (Rr - Ll)[:, None] * H[..., None]
    u = (Rr - Ll)
    u = u / np.linalg.norm(u, axis=1, keepdims=True)
    crease = .0035 * np.exp(-(P[..., 0] / .0048) ** 2) * smooth((np.clip(t, 0, .5)) / .03)[:, None] * (1 - smooth((t - .60) / .15))[:, None]
    yz = yz + u[:, None] * crease[..., None]
    P[..., 1:] = yz
    if cut is None or cut[0] == 0:            # vordere Kante in der Draufsicht runden
        k = np.exp(-(t / .06) ** 2)[:, None]
        P[..., 1] -= k * .012 * (X ** 2)
    f, b = sheet(name, P, mat, .0025, bone=bone, back='parts', back_cell=C['dark'], crease=50, target=(9000, 4500, 1500, 420, 110))
    a, bb, cc = f.V[f.F[:, 0]], f.V[f.F[:, 1]], f.V[f.F[:, 2]]
    nn = np.cross(bb - a, cc - a)
    mid = f.V[f.F].mean(1)
    if (nn[:, 0] * mid[:, 0]).sum() < 0:
        f, b = sheet(name, P, mat, .0025, flip=True, bone=bone, back='parts', back_cell=C['dark'], crease=50, target=(9000, 4500, 1500, 420, 110))
    b.lod = 2
    b.target = (2500, 1200, 400, 0, 0)
    out = [f, b]
    edge = np.vstack([P[::-1, 0], P[0, 1:-1], P[:, -1]])
    out.append(tube(name + '_lip', spline(edge, seg(120, 36), kind='linear'), .0030, lipmat or mat, n=6, bone=bone, lod=1))
    return out


# ------------------------------------------------------------------ Vorderradschwinge
def front_susp():
    out = []
    fx = dict(bone='forks_l')
    for sg in (-1, 1):
        x = sg * .0600
        path = [(sg * .068, .900, .288), (sg * .068, .97, .286), (sg * .065, 1.06, .288), (sg * .061, 1.12, .288), (x, 1.165, .279), (x, 1.19, .275)]
        out.append(tube('link', spline(path, seg(26, 8)), np.linspace(.0150, .0115, seg(26, 8)), 'paint1', n=12, ry=np.linspace(.0085, .0065, seg(26, 8)), up=(0, 0, 1), **fx))
        out.append(revolve('linkeye', [(0, .007), (.016, .007), (.0175, .004), (.0175, -.004), (.016, -.007), (0, -.007)], 'paint1', (x, 1.19, .275), (sg, 0, 0), 20, lod=2, **fx))
        # Achsmutter
        out += [q for q in bolt('axnut', (sg * .0670, 1.19, .275), (sg, 0, 0), .0105, .009, bone='forks_l', lod=2)]
        out.append(revolve('axend', [(0, .006), (.0055, .006), (.006, .004), (.006, -.002)], 'chrome', (sg * .0775, 1.19, .275), (sg, 0, 0), 10, lod=0, **fx))
        # Federbein: Auge an der Schwinge, Huelse schwarz bis in den Kotfluegel
        lo, hi = np.array([sg * .0690, 1.092, .306]), np.array([sg * .0560, 1.018, .515])
        d = (hi - lo) / np.linalg.norm(hi - lo)
        L = np.linalg.norm(hi - lo)
        out.append(revolve('shock_eye', [(0, .013), (.012, .013), (.0135, .010), (.0135, -.010), (.012, -.013), (0, -.013)], c=lo, d=(1, 0, 0), n=18, lod=2, **fx, **A('cast')))
        out.append(revolve('shock_neck', [(.010, .006), (.011, .022), (.0145, .030), (.0145, .040)], c=lo, d=d, n=16, lod=1, orient=False, **fx, **A('steel')))
        out.append(revolve('shock_low', [(0, .034), (.0175, .034), (.0185, .037), (.0185, L * .52), (.0170, L * .53)], c=lo, d=d, n=24, **fx, **A('black')))
        out.append(revolve('shock_up', [(.0190, L * .44), (.0205, L * .445), (.0205, L * .96), (0, L * .98)], c=lo, d=d, n=24, bone='forks_u', **A('black')))
        out += bolt('shockbolt', lo + np.array([sg * .013, 0, 0]), (sg, 0, 0), .0075, .005, bone='forks_l', lod=1)
        # Lagerbolzen in den Kotfluegelenden (fbolts)
        out += bolt('fbolt_hi', (sg * .0875, 1.007, .5705), (sg, .05, .15), .0085, .008, bone='misc_f', lod=1)
        out += bolt('fbolt_lo', (sg * .0775, .905, .288), (sg, 0, 0), .0095, .008, bone='forks_l', lod=1)
        # Gabelholm (verdeckt)
        out.append(tube('fork', [(sg * .046, .905, .288), (sg * .048, .925, .40), (sg * .046, .955, .56), (sg * .03, .935, .64)], .0120, n=10, bone='forks_u', lod=1, **A('black')))
    out.append(tube('forkbridge', [(-.05, .945, .60), (0, .938, .648), (.05, .945, .60)], .016, n=10, bone='forks_u', lod=1, **A('black')))
    out.append(tube('linkaxle', [(-.075, .905, .288), (.075, .905, .288)], .009, n=10, lod=1, **fx, **A('steel')))
    out.append(tube('steertube', [(0, .938, .648), (0, .80, .957)], .0165, n=14, bone='forks_u', lod=2, **A('dark')))
    # Bremszug
    out.append(tube('brakecable', spline([(.062, 1.150, .225), (.070, 1.09, .200), (.078, 1.00, .235), (.070, .93, .36), (.05, .90, .60)], seg(26, 7)), .0032, n=6, lod=0, **fx, **A('black')))
    return out


# ------------------------------------------------------------------ Raeder (lokal, Achse = x, Mitte = 0)
def wheel(front=True):
    b = 'wheel_lf' if front else 'wheel_lr'
    k = dict(bone=b)
    out = []
    hw = TW / 2
    # Reifen: Karkasse + Stollen
    prof = [(.2075, -.0235), (.2095, -.0265), (.2150, -.0300), (.2280, -.0345), (.2420, -.0360), (.2540, -.0340), (.2630, -.0275), (.2692, -.0160), (.2708, 0)]
    prof = prof + [(r, -h) for r, h in prof[-2::-1]]
    n = 96
    t = revolve('tyre', prof, 'tyre', d=(1, 0, 0), n=n, uvs=(24, 1), crease=60, **k)
    out.append(t)
    if M.Q > .5:
        out += tread(k)
    else:
        out.append(revolve('tread_lo', [(.262, -.030), (.2715, -.017), (.2745, 0), (.2715, .017), (.262, .030)], 'tread', d=(1, 0, 0), n=n, uvs=(20, 1), orient=False, **k))
        face_out(out[-1])
    # Stahlfelge 1.5x16, verchromt
    rim = [(.2130, -.0265), (.2150, -.0250), (.2150, -.0225), (.2090, -.0205), (.2030, -.0185), (.1985, -.0125), (.1965, -.0060), (.1965, .0060), (.1985, .0125), (.2030, .0185), (.2090, .0205), (.2150, .0225), (.2150, .0250), (.2130, .0265)]
    r1 = revolve('rim_in', rim, 'w_chrome', d=(1, 0, 0), n=84, orient=False, crease=35, **k)
    out.append(face_out(r1, -1))
    r2 = revolve('rim_out', [(r + .0018 * (abs(h) < .021), h) for r, h in rim], 'w_chrome', d=(1, 0, 0), n=64, orient=False, crease=35, lod=1, **k)
    out.append(face_out(r2, 1))
    # Nabe mit Kuehlrippen
    hp = [(0, -.0470), (.0200, -.0470), (.0230, -.0445), (.0600, -.0430), (.0740, -.0410), (.0780, -.0385), (.0790, -.0325)]
    for x in np.linspace(-.027, .027, 7):
        hp += [(.0725, x - .0042), (.0725, x - .0022), (.0800, x - .0012), (.0800, x + .0012), (.0725, x + .0022)]
    hp += [(.0790, .0325), (.0780, .0385), (.0740, .0410), (.0600, .0430), (.0230, .0445), (.0200, .0470), (0, .0470)]
    out.append(revolve('hub', hp, 'w_alu', d=(1, 0, 0), n=48, crease=32, **k))
    for sg in (-1, 1):
        out.append(face_dir(revolve('hubring', [(.079, .0335), (.0845, .0340), (.0845, .0375), (.079, .0380)], 'w_alu', d=(sg, 0, 0), n=48, orient=False, lod=1, **k), (sg, 0, 0)))
        out.append(tube('axle', [(sg * .044, 0, 0), (sg * (.066 if front else .084), 0, 0)], .0065, 'w_chrome', n=12, lod=1, **k))
    # 36 Speichen, 3-fach gekreuzt, mit Nippeln
    for i in range(36):
        sg = 1 if i % 2 else -1
        kk = 1 if (i // 2) % 2 else -1
        a0 = np.radians(i * 10)
        a1 = a0 + kk * np.radians(44)
        rh, rr = .0815, .1975
        p0 = np.array([sg * .0365, rh * np.cos(a1), rh * np.sin(a1)])
        p1 = np.array([sg * .0045, rr * np.cos(a0), rr * np.sin(a0)])
        off = np.array([sg * .0016 * kk, 0, 0])
        out.append(tube('spoke', [p0 + off, p1], .00155, 'w_chrome', n=6 if M.Q > .8 else 3, lod=3, caps=M.Q > .8, crease=80, target=None, **k))
        dd = (p0 - p1) / np.linalg.norm(p0 - p1)
        out.append(tube('nipple', [p1 - dd * .002, p1 + dd * .010], .0028, 'w_chrome', n=6, lod=0, **k))
        out.append(revolve('spokehead', [(0, .0012), (.0028, .0008), (.003, 0), (.003, -.0006)], 'w_chrome', p0 + off * 1.2, (sg, 0, 0), 8, lod=0, **k))
    # Ventil
    out.append(tube('valve', [(0, .1975 * np.cos(.09), .1975 * np.sin(.09)), (0, .172 * np.cos(.09), .172 * np.sin(.09))], .0030, 'w_black', n=8, lod=0, **k))
    if not front:      # Kettenrad (rechts)
        w = np.linspace(0, 2 * np.pi, 34 * 4, endpoint=False)
        rr = .068 + .004 * np.sign(np.sin(w * 34)) * .9
        out.append(extrude('sprocket', np.stack([rr * np.cos(w), rr * np.sin(w)], 1), .005, 'w_alu', (.0560, 0, 0), (1, 0, 0), bevel=.0006, lod=0, **k))
    return out


def face_out(p, sg=1):
    """Normalen radial (Achse x) nach aussen (sg=1) / innen"""
    a, b, c = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    m = p.V[p.F].mean(1) * np.array([0, 1, 1])
    if np.einsum('ij,ij->i', np.cross(b - a, c - a), m).sum() * sg < 0:
        p.F = p.F[:, ::-1]
    return p


def tread(k):
    """Blockprofil: 5 Reihen versetzte Stollen, folgen der Reifenrundung"""
    V, F, U = [], [], []
    rows = [(-.0282, .0085, 84, .20, 0), (-.0160, .0120, 72, .15, .5), (-.0015 * 0, .0155, 72, .13, 0), (.0160, .0120, 72, .15, .5), (.0282, .0085, 84, .20, 0)]
    Rp = pc([-.036, -.030, -.0275, -.0160, 0, .0160, .0275, .030, .036], [.2540, .2600, .2632, .2692, .2708, .2692, .2632, .2600, .2540])
    for x0, w, n, gap, ph in rows:
        da = 2 * np.pi / n
        for i in range(n):
            a0 = (i + ph) * da
            a1 = a0 + da * (1 - gap)
            base, top = [], []
            for lift, ins in ((-.001, 0), (.0042, .0007)):
                for (xs, an) in ((-1, a0), (1, a0), (1, a1), (-1, a1)):
                    x = x0 + xs * (w / 2 - ins)
                    aa = an + (ins / .27) * (1 if an == a0 else -1)
                    slope = (Rp(x + 1e-4) - Rp(x - 1e-4)) / 2e-4
                    nx, nr = -slope / np.hypot(slope, 1), 1 / np.hypot(slope, 1)
                    r = Rp(x) + lift * nr
                    base.append((x + lift * nx, r * np.cos(aa), r * np.sin(aa)))
            o = len(V)
            V += base
            U += [(.5 + (b[0]) * 6, i * .37 % 1) for b in base]
            q = [(4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4), (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7)]
            F += [(a + o, b + o, c + o) for a, b, c in q]
    p = Part('tread', V, F, 'tread', uv=np.array(U), crease=30, **k)
    return [face_out(p)]


# ------------------------------------------------------------------ Heckschwinge, Motor, Auspuff
def rear_susp():
    out = []
    k = dict(bone='swingarm')
    for sg in (-1, 1):
        x = sg * .0830
        out.append(tube('arm', spline([(sg * .07, .400, .275), (sg * .078, .25, .278), (x, .12, .283), (x, 0, .275), (x, -.045, .272)], seg(20, 6)), .0165, 'paint1', n=12, ry=.009, up=(0, 0, 1), **k))
        out += bolt('raxnut', (sg * .0925, 0, .275), (sg, 0, 0), .0105, .009, bone='swingarm', lod=1)
        out += bolt('rshockb', (sg * .0925, .075, .297), (sg, 0, 0), .0080, .006, bone='swingarm', lod=0)
        lo, hi = np.array([sg * .088, .060, .305]), np.array([sg * .092, .120, .560])
        d = (hi - lo) / np.linalg.norm(hi - lo)
        L = np.linalg.norm(hi - lo)
        out.append(revolve('rshock_l', [(0, .0), (.013, 0), (.0175, .012), (.0175, L * .55)], c=lo, d=d, n=18, lod=1, **k, **A('black')))
        out.append(revolve('rshock_u', [(.020, L * .45), (.0205, L * .47), (.0205, L), (0, L)], c=lo, d=d, n=18, lod=1, bone='chassis', **A('black')))
    # Kettenkasten rechts
    n = seg(40, 16)
    w = np.linspace(0, 2 * np.pi, n, endpoint=False)
    p = np.stack([np.where(np.cos(w) > 0, .300, 0) + np.cos(w) * np.where(np.cos(w) > 0, .042, .078), np.sin(w) * np.where(np.cos(w) > 0, .036, .078)], 1)
    prof = np.c_[np.full(n, .0665), p[:, 0], p[:, 1] + .278]
    rings = []
    for x, s in ((.0540, 1), (.0665, 1), (.0700, .96), (.0705, .5)):
        c = np.array([.12, .278])
        q = prof.copy()
        q[:, 0] = x
        q[:, 1:] = c + (q[:, 1:] - c) * s
        rings.append(q)
    out.append(loft('chaincase', rings, caps=False, lod=2, **k, **A('black')))
    # Bremshebel hinten + Gestaenge
    out.append(tube('brakerod', [(.090, .52, .245), (.092, .20, .215), (.088, .03, .220)], .0028, n=6, lod=0, **k, **A('steel')))
    # hinterer Innenkotfluegel
    a = np.linspace(np.radians(18), np.radians(172), seg(26, 9))
    x = np.linspace(-1, 1, seg(9, 5))
    P = np.stack([np.repeat((.056 * x)[None], len(a), 0), (.302 - .012 * x[None] ** 4) * np.cos(a)[:, None], RT + (.302 - .012 * x[None] ** 4) * np.sin(a)[:, None]], -1)
    P = P[(P[:, 0, 1] < .30)]
    for fl in (False, True):
        out.append(grid('hugger', P + (0 if not fl else np.array([0, 0, .0015])), flip=fl, lod=1, **A('dark')))
    return out


def engine():
    out = []
    # Kurbelgehaeuse
    def pod(x0, x1, c, ry, rz, mat, s=(1, 1, .93, .55), dx=(0, .7, .92, 1)):
        n = seg(36, 12)
        el = superellipse(n, ry, rz, 2.6)
        rings = [np.c_[np.full(n, x0 + (x1 - x0) * d), c[0] + el[:, 0] * k, c[1] + el[:, 1] * k] for k, d in zip(s, dx)]
        return loft('case', rings, lod=2, crease=35, **A(mat))
    out.append(pod(0, -.098, (.545, .302), .150, .066, 'cast'))
    out.append(pod(0, .098, (.560, .302), .140, .066, 'cast'))
    out.append(revolve('gencover', [(0, .012), (.040, .012), (.047, .009), (.049, 0)], c=(.098, .59, .302), d=(1, 0, 0), n=32, lod=1, **A('alu')))
    # Zylinder, nach vorn geneigt, mit Rippen
    lo, hi = np.array([-.012, .660, .345]), np.array([-.024, .800, .450])
    d = (hi - lo) / np.linalg.norm(hi - lo)
    pr = [(.030, 0)]
    L = np.linalg.norm(hi - lo)
    for i in range(11):
        h = .022 + i * (L - .035) / 11
        r = .052 if i < 8 else .056
        pr += [(.034, h), (r, h + .001), (r, h + .0035), (.034, h + .0045)]
    pr += [(.034, L), (.018, L + .004), (0, L + .004)]
    out.append(revolve('cylinder', pr, c=lo, d=d, n=32, crease=30, lod=1, **A('gun')))
    out.append(tube('plug', [hi + d * .002, hi + d * .035], .007, n=8, lod=0, **A('white')))
    out.append(tube('plugcap', spline([hi + d * .022, hi + d * .045, hi + d * .05 + np.array([.01, -.01, .02]), (.02, .80, .60)], seg(12, 5)), .0055, n=8, lod=0, **A('black')))
    # Geblaesehaube (KR51/1 = geblaesegekuehlt)
    out.append(revolve('shroud', [(0, .060), (.055, .058), (.064, .048), (.066, .030), (.066, -.030), (.064, -.048), (.055, -.052), (.030, -.053)], c=(.030, .790, .440), d=(1, 0, 0), n=36, lod=1, orient=False, **A('gun')))
    face_ax(out[-1])
    out.append(face_dir(revolve('fan_in', [(0, 0), (.032, 0)], c=(-.022, .790, .440), d=(-1, 0, 0), n=24, orient=False, lod=1, **A('dark')), (-1, 0, 0)))
    for i in range(12):
        a = i * np.pi / 6
        out.append(box('fanfin', (-.0235, .790 + .022 * np.cos(a), .440 + .022 * np.sin(a)), (.003, .018, .0022), bevel=.0004, d=(0, -np.sin(a), np.cos(a)), up=(1, 0, 0), lod=0, **A('steel')))
    out.append(tube('port', [(-.032, .794, .440), (-.032, .806, .395)], [.024, .019], n=20, lod=1, **A('gun')))
    out.append(box('lip', (-.036, .824, .444), (.062, .006, .030), bevel=.002, d=(0, -.25, 1), lod=1, **A('steel')))
    # Rahmenrohre
    out.append(tube('frame', spline([(0, .855, .800), (0, .820, .64), (0, .70, .515), (0, .56, .455), (0, .42, .43), (0, .30, .46)], seg(24, 8)), .022, n=12, lod=1, **A('black')))
    out.append(tube('head', [(0, .892, .755), (0, .815, .925)], .027, n=16, lod=1, **A('black')))
    for sg in (-1, 1):
        out.append(tube('subframe', spline([(sg * .05, .800, .60), (sg * .055, .765, .50), (sg * .062, .740, .36), (sg * .07, .690, .262), (sg * .07, .52, .240), (sg * .065, .40, .27)], seg(24, 8)), .0105, n=10, lod=1, **A('black')))
    # Vergaser/Luftfilterkasten im Tunnel ist verdeckt
    return out


def face_ax(p):
    c = p.V.mean(0)
    a, b, d = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    if np.einsum('ij,ij->i', np.cross(b - a, d - a), p.V[p.F].mean(1) - c).sum() < 0:
        p.F = p.F[:, ::-1]
    return p


EX_X = -.180


def header():
    out = []
    port = np.array([-.040, .790, .372])
    path = spline([(-.032, .802, .400), (-.034, .812, .350), (-.046, .824, .300), (-.076, .816, .258), (-.118, .785, .238), (-.156, .740, .2425), (EX_X, .675, .2520)], seg(40, 12))
    out.append(tube('header', path, .0140, n=16, **A('brass')))
    d = np.array([-.03, .10, -1.])
    c = path[0] + (path[1] - path[0]) * .5
    out.append(revolve('exnut', [(.0145, 0), (.0215, .001), (.0225, .004), (.0225, .016), (.0205, .019), (.0205, .023), (.0225, .026), (.0225, .034), (.0150, .036)], 'chrome', (-.032, .8060, .392), (0, .12, -1.), 24, lod=1))
    for i in range(10):                              # Kuehlrippen der Kruemmermutter
        a = i * np.pi / 5
        out.append(box('exfin', np.array([-.033, .8078, .381]) + np.array([np.cos(a) * .0225, np.sin(a) * .0225, 0]), (.004, .004, .012), 'chrome', .0006, lod=0))
    return out


def silencer(name='exh', bone='misc_a', mat=None, prof=None, end=None):
    """Zigarre: konisch, verchromt, Achse leicht fallend"""
    mat = mat or CH
    a, b = np.array([EX_X, .705, .2510]), np.array([-.183, -.206, .2680])
    d = (b - a) / np.linalg.norm(b - a)
    L = np.linalg.norm(b - a)
    prof = prof or [(.0148, .0), (.0152, .03), (.0190, .11), (.0225, .22), (.0275, .325), (.0288, .331), (.0288, .337), (.0300, .343), (.0335, .47), (.0345, .55), (.0345, .70), (.0325, .79), (.0275, .860), (.0215, .895), (.0135, .908), (.0125, .905), (.0120, .88), (.0118, .84), (0, .84)]
    out = [revolve(name, prof, c=a, d=d, n=40, bone=bone, crease=35, **mat)]
    for h, r in ((.500, .0350), (.655, .0355)):
        out.append(face_dir2(revolve(name + '_clamp', [(r, h - .007), (r + .0022, h - .0065), (r + .0022, h + .0065), (r, h + .007)], 'chrome', a, d, 36, orient=False, bone=bone, lod=1), a, d))
        out += bolt(name + '_cb', a + d * h + np.array([0, 0, -.040]), (-1, 0, 0), .0055, .006, bone=bone, lod=0)
        out.append(box(name + '_lug', a + d * h + np.array([.002, 0, -.039]), (.014, .010, .012), 'chrome', .001, bone=bone, lod=0))
    out.append(face_dir2(revolve(name + '_pc', [(.0155, .028), (.0190, .029), (.0190, .048), (.0170, .049)], 'chrome', a, d, 24, orient=False, bone=bone, lod=1), a, d))
    # Halter zum Rahmen
    out.append(box(name + '_hang', a + d * .500 + np.array([.045, 0, .028]), (.075, .018, .004), bevel=.0008, bone=bone, lod=1, **A('steel')))
    return out


def face_dir2(p, a, d):
    """Rotationsflaeche nach aussen von Achse (a,d)"""
    m = p.V[p.F].mean(1) - a
    m = m - np.outer(m @ d, d)
    q, b, c = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    if np.einsum('ij,ij->i', np.cross(b - q, c - q), m).sum() < 0:
        p.F = p.F[:, ::-1]
    return p


# ------------------------------------------------------------------ Trittbretter, Hebel, Staender
def boards():
    out = []
    for sg in (-1, 1):
        n = seg(9, 4)
        a = np.linspace(0, np.pi / 2, n)
        x0, x1, y0, y1, r = .124, .276, .540, .835, .045
        pts = [(x0, y0 + .004), (x0, y1)] + [(x1 - .010, y1)] + [(x1, y1 - .05)] + [(x1 - r + r * np.cos(t), y0 + r - r * np.sin(t)) for t in a] + [(x1 - .09, y0)]
        poly = np.array(pts)
        poly = spline(poly, seg(60, 20), closed=True, kind='linear')
        for nm, sc, z, h, mat, bv in (('board', 1, .307, .016, A('alu'), .003), ('boardlip', 1.012, .3035, .006, A('silver'), .002), ('mat', .945, .3165, .004, dict(mat='mat'), .001)):
            c = poly.mean(0)
            q = c + (poly - c) * sc
            p = extrude(nm, np.stack([q[:, 0] * sg, q[:, 1]], 1), h, c=(0, 0, z), d=(0, 0, 1), up=(0, 1, 0), bevel=bv, lod=3 if nm == 'board' else 2, **mat)
            if nm == 'mat':
                p.uv = p.V[:, [1, 0]] * np.array([1 / .10, 1 / .10])
            out.append(p)
        for y in (.571, .795):
            out.append(revolve('matscrew', [(0, .0015), (.0055, .0015), (.0065, 0)], 'chrome', (sg * .211, y, .3185), (0, 0, 1), 14, lod=0))
        out.append(box('boardarm', (sg * .13, .69, .294), (.16, .025, .012), bevel=.002, lod=1, **A('black')))
        out.append(box('boardarm', (sg * .13, .585, .294), (.16, .025, .012), bevel=.002, lod=1, **A('black')))
    # Kickstarter (links)
    kick = spline([(-.140, .548, .336), (-.166, .553, .346), (-.180, .560, .385), (-.190, .546, .416), (-.196, .505, .431), (-.200, .440, .4375), (-.204, .410, .4380), (-.2085, .3995, .4372)], seg(40, 14))
    out.append(tube('kick', kick, .0066, 'chrome', n=12, lod=2))
    d = kick[-1] - kick[-4]
    d /= np.linalg.norm(d)
    out.append(revolve('kickrub', [(0, -.008), (.0095, -.008), (.0110, -.004), (.0110, .040), (.0095, .044), (0, .044)], c=kick[-1], d=d, n=16, lod=1, **A('black')))
    out.append(revolve('kickend', [(0, .0455), (.006, .0455), (.007, .044)], 'chrome', kick[-1], d, 12, lod=0))
    out.append(revolve('kickhub', [(0, .030), (.016, .030), (.019, .026), (.019, 0)], c=(-.132, .546, .334), d=(-1, 0, 0), n=20, lod=1, **A('steel')))
    # Schaltwippe
    sh = spline([(-.190, .716, .426), (-.190, .690, .416), (-.192, .628, .378), (-.193, .572, .344), (-.190, .540, .336), (-.186, .505, .344), (-.186, .486, .347)], seg(36, 12))
    out.append(tube('shift', sh, .0056, 'chrome', n=10, ry=np.interp(np.linspace(0, 1, len(sh)), [0, .12, .3, .8, 1], [.012, .010, .0062, .0062, .012]), up=(0, 0, 1), lod=2))
    out.append(tube('shiftrub', sh[:max(3, len(sh) // 8)] + np.array([0, 0, .0018]), .0062, n=10, ry=.013, up=(0, 0, 1), lod=0, **A('brown')))
    out.append(tube('shiftshaft', [(-.10, .546, .334), (-.197, .546, .336)], .0065, n=10, lod=1, **A('steel')))
    # Bremspedal (rechts)
    br = spline([(.135, .545, .325), (.176, .550, .325), (.190, .600, .335), (.198, .680, .356), (.200, .740, .372)], seg(26, 9))
    out.append(tube('brake', br, .0060, 'chrome', n=10, lod=2))
    out.append(box('brakepad', (.200, .748, .376), (.040, .048, .007), bevel=.002, d=(0, -.2, 1), lod=1, **A('black')))
    # Sozius-Fussrasten
    for sg in (-1, 1):
        p0, p1 = np.array([sg * .188, .190, .318]), np.array([sg * .228, .264, .390])
        out.append(tube('pegarm', spline([(sg * .09, .17, .275), (sg * .160, .160, .280), (sg * .182, .176, .296), p0], seg(10, 4)), .0065, 'chrome', n=10, lod=1))
        d = (p1 - p0) / np.linalg.norm(p1 - p0)
        pr = [(0, 0), (.009, 0)]
        for i in range(9):
            h = .012 + i * .0095
            pr += [(.0105, h), (.0125, h + .0015), (.0125, h + .006), (.0105, h + .0075)]
        pr += [(.0125, .100), (.0165, .102), (.0165, .108), (.012, .112), (0, .112)]
        out.append(revolve('peg', pr, c=p0, d=d, n=18, crease=30, lod=1, **A('black')))
    return out


def stand(down=True):
    out = []
    b = 'extra_1' if down else 'extra_2'
    for sg in (-1, 1):
        if down:
            p = [(sg * .058, .520, .215), (sg * .066, .528, .175), (sg * .074, .550, .100), (sg * .082, .566, .038), (sg * .088, .580, .006)]
        else:
            p = [(sg * .058, .520, .215), (sg * .066, .480, .205), (sg * .085, .400, .190), (sg * .105, .330, .175), (sg * .112, .300, .160)]
        q = spline(p, seg(18, 7))
        out.append(tube('stand', q, np.linspace(.0115, .0085, len(q)), n=10, ry=np.linspace(.0075, .0055, len(q)), bone=b, lod=1, **A('gun')))
        e = q[-1]
        out.append(box('standfoot', e + np.array([sg * .004, .004, .001]), (.030, .034, .008), bevel=.002, bone=b, lod=1, **A('cast')))
    out.append(tube('standaxle', [(-.075, .520, .215), (.075, .520, .215)], .009, n=10, bone=b, lod=1, **A('steel')))
    if down:                                            # Tritthebel links
        out.append(tube('standlever', spline([(-.092, .557, .070), (-.130, .585, .058), (-.146, .612, .072)], seg(10, 4)), .0060, n=8, bone=b, lod=0, **A('cast')))
    return out


# ------------------------------------------------------------------ Sitzbank
s_w = pc([.516, .49, .44, .36, .25, .10, 0, -.045, -.075], [.082, .108, .122, .131, .135, .134, .130, .123, .112])
s_t = pc([.516, .49, .44, .36, .25, .12, .02, -.045, -.075], [.826, .843, .849, .848, .845, .846, .850, .849, .838])
s_b = pc([.516, .49, .465, .43, .38, 0, -.075], [.803, .780, .763, .754, .7515, .7515, .7535])


def seat(name='seat', mat=None, bone='misc_b', hump=0, strap=True, piping='black', trim=True):
    mat = mat or dict(mat='leather')
    out = []
    ny, n = seg(56, 16), seg(56, 18)
    Y = np.linspace(.512, -.073, ny)
    k = np.minimum(1, np.minimum((.5135 - Y) / .020, (Y + .0745) / .016))
    k = np.sqrt(np.clip(1 - (1 - np.clip(k, 0, 1)) ** 2, 0.02, 1))
    rings = []
    for y, kk in zip(Y, k):
        zt, zb, w = s_t(y), s_b(y), s_w(y)
        zt = zt + hump * smooth((.06 - y) / .10)
        el = superellipse(n, 1, 1, 3.6)
        c, h = (zt + zb) / 2, (zt - zb) / 2
        x = el[:, 0] * w * (.30 + .70 * kk) * (1 - .045 * np.clip(el[:, 1], 0, 1) - .05 * np.clip(-el[:, 1], 0, 1))
        z = c + el[:, 1] * h * (.55 + .45 * kk) + .004 * np.clip(el[:, 1], 0, 1) * (1 - (x / w) ** 2)
        z = z + .022 * smooth((y - .44) / .05) * np.clip(-el[:, 1], 0, 1) * (1 - np.clip(np.abs(x) / w, 0, 1) ** 3)     # Nase unten ausgeschnitten
        rings.append(np.stack([x, np.full(n, y), z], 1))
    R = np.array(rings)
    p = loft(name, R, bone=bone, crease=60, **mat)
    p.uv = np.stack([p.V[:, 1] / .12, (p.V[:, 0] + p.V[:, 2]) / .12], 1)
    out.append(p)
    # umlaufender Keder an der Oberkante
    for sg in (1, -1):
        j = int(round(n * (.125 if sg > 0 else .375)))
        j = j % n
        path = R[1:-1, j]
        out.append(tube(name + '_welt', spline(path + np.array([sg * .0006, 0, .0006]), seg(60, 14)), .0022, n=6, bone=bone, lod=0, **A(piping)))
        jb = int(round(n * (.93 if sg > 0 else .57))) % n
        # Zierleiste
        if trim:
            yy = np.linspace(.484, -.062, seg(34, 9))
            xx = s_w(yy) * .962
            zz = s_b(yy) + .0045 + .010 * smooth((yy - .425) / .04)
            path = np.stack([sg * xx, yy, zz], 1)
            out.append(tube(name + '_trim', path, .0068, 'chrome', n=8, ry=.0022, up=(0, 0, 1), bone=bone, lod=2))
            for y in (.44, .30, .13, -.03):
                x = s_w(y) * .962 + .0018
                out.append(revolve(name + '_rivet', [(0, .0016), (.0026, .0010), (.0032, 0)], 'chrome', (sg * x, y, s_b(y) + .0045 + .010 * smooth((y - .425) / .04)), (sg, 0, 0), 10, bone=bone, lod=0))
    # Unterboden
    out.append(box(name + '_base', (0, .195, .7510), (.215, .46, .006), bevel=.001, bone=bone, lod=2, **A('dark')))
    if strap:
        i = int(np.argmin(np.abs(Y - .203)))
        ring = R[i]
        top = ring[ring[:, 2] > .765]
        top = top[np.argsort(np.arctan2(top[:, 2] - .765, top[:, 0]))]
        c = np.array([0, .185, .80])
        path = np.vstack([[(.1395, .203, .724)], [(.1380, .203, .757)], top * np.array([1.012, 1, 1]) + np.array([0, 0, .0016]), [(-.1380, .203, .757)], [(-.1395, .203, .724)]])
        path = spline(path, seg(60, 18), kind='pchip')
        out.append(tube(name + '_strap', path, .0018, n=8, ry=.0115, up=(1, 0, .2), bone=bone, lod=1, **A('strap')))
        for sg in (-1, 1):
            out.append(revolve(name + '_stud', [(0, .006), (.0045, .006), (.006, .0045), (.0100, .004), (.0115, .001), (.0115, -.004)], c=(sg * .1445, .203, .723), d=(sg, 0, .1), n=18, bone=bone, lod=1, **A('gold')))
            out.append(revolve(name + '_studc', [(0, .0075), (.004, .007), (.0048, .004)], c=(sg * .1445, .203, .723), d=(sg, 0, .1), n=12, bone=bone, lod=0, **A('black')))
    return out


# ------------------------------------------------------------------ Lenker
HB = dict(bone='handlebars')
_by, _bz = pc([0, .06, .12, .17, .25, .40], [.820, .816, .806, .790, .750, .667]), pc([0, .045, .08, .12, .17, .25, .40], [.957, .959, .964, .971, .980, .996, 1.029])
bar_c = lambda x: np.array([float(x), float(_by(abs(x))), float(_bz(abs(x)))])


def handlebar():
    out = []
    nx, n = seg(49, 17) | 1, seg(32, 14)
    X = np.linspace(-.158, .158, nx)
    hz, hy = pc([0, .035, .075, .115, .158], [.0355, .0350, .0275, .0200, .0168]), pc([0, .035, .075, .115, .158], [.0400, .0390, .0325, .0250, .0212])
    dz = (lambda a: 0.0)
    rings = []
    for x in X:
        a = abs(x)
        el = superellipse(n, hy(a), hz(a), 3.0)
        c = bar_c(x)
        # Vorderseite faellt nach unten-hinten
        yy = el[:, 0] - .10 * el[:, 1]
        rings.append(np.stack([np.full(n, x), c[1] + yy, c[2] + dz(a) + el[:, 1]], 1))
    out.append(loft('nacelle', rings, crease=50, **P1, **HB))
    for sg in (-1, 1):
        a = .1255
        el = superellipse(n, hy(a) * 1.012, hz(a) * 1.012, 3.0)
        c = bar_c(sg * a)
        path = np.stack([np.full(n, sg * a), c[1] + el[:, 0] - .1 * el[:, 1], c[2] + dz(a) + el[:, 1]], 1)
        out.append(tube('nac_gap', path, .0009, n=4, closed=True, lod=0, **HB, **A('dark')))
        # Rohr + Armatur
        out.append(tube('bar', [bar_c(sg * x) for x in np.linspace(.150, .322, seg(9, 4))], .0112, 'chrome', n=14, lod=3, **HB))
        cc = bar_c(sg * .172)
        dd = bar_c(sg * .185) - bar_c(sg * .160)
        dd /= np.linalg.norm(dd)
        out.append(revolve('perch', [(.0112, -.013), (.0165, -.012), (.0175, -.009), (.0175, .009), (.0165, .012), (.0112, .013)], c=cc, d=dd, n=20, lod=1, orient=False, **HB, **A('alu')))
        face_dir2(out[-1], cc, dd)
        out.append(box('perchblk', cc + np.array([sg * .006, .022, -.004]), (.030, .026, .016), bevel=.003, lod=1, **HB, **A('alu')))
        out += bolt('perchbolt', cc + np.array([sg * .010, .028, -.012]), (0, .0, -1), .0050, .004, washer=False, bone='handlebars', lod=0)
        # Hebel: flach, Kugelende
        lv = spline([bar_c(sg * x) + np.array([0, y, z]) for x, y, z in ((.178, .026, -.004), (.208, .040, -.006), (.250, .042, -.013), (.290, .036, -.018), (.318, .032, -.019))], seg(24, 8))
        out.append(tube('lever', lv, np.linspace(.0045, .0034, len(lv)), n=10, ry=np.interp(np.linspace(0, 1, len(lv)), [0, .2, .7, 1], [.0095, .0075, .0062, .0052]), up=(0, 0, 1), lod=2, **HB, **A('alu')))
        out.append(revolve('leverball', [(0, .0062), (.0035, .0052), (.0060, .0015), (.0060, -.0015), (.0035, -.0052), (0, -.0062)], c=lv[-1], d=(0, 0, 1), n=12, lod=0, **HB, **A('alu')))
        # Griff mit Laengsrippen + Bund
        gp = np.array([bar_c(sg * x) for x in np.linspace(.194, .316, seg(9, 4))])
        if M.Q > .5:
            w = np.linspace(0, 2 * np.pi, 26 * 2, endpoint=False)
            r = np.where(np.arange(52) % 2, 1.0, .925)
            prof = np.stack([np.cos(w) * r, np.sin(w) * r], 1)
            out.append(tube('grip', gp, .0168, prof=prof, crease=25, target=None, **HB, **A('rubber')))
            for x in (.214, .234, .254, .274, .294):
                c0 = bar_c(sg * x)
                out.append(face_dir2(revolve('gripring', [(.0150, -.0010), (.0159, -.0008), (.0159, .0008), (.0150, .0010)], c=c0, d=dd, n=26, orient=False, lod=0, **HB, **A('rubber')), c0, dd))
        else:
            out.append(tube('grip', gp, .0165, n=14, **HB, **A('rubber')))
        c0 = bar_c(sg * .1945)
        out.append(revolve('flange', [(0, -.0025), (.0245, -.0025), (.0262, 0), (.0245, .0025), (0, .0025)], c=c0, d=dd, n=28, lod=1, **HB, **A('rubber')))
        out += blinker(sg)
        # Schalter
    out.append(box('switch', bar_c(-.139) + np.array([0, -.004, .0205]), (.024, .018, .008), bevel=.002, lod=0, **HB, **A('alu')))
    out.append(box('switchk', bar_c(-.139) + np.array([.001, -.006, .0265]), (.006, .010, .006), bevel=.001, lod=0, **HB, **A('black')))
    # Emblem Simson (Scheibe + Schwingen)
    c = np.array([0, .8605, .9540])
    d = np.array([0, 1., .10])
    d /= np.linalg.norm(d)
    wing = np.array([(-.0290, .0055), (-.0275, -.0015), (-.0190, -.0085), (0, -.0100), (.0190, -.0085), (.0275, -.0015), (.0290, .0055), (.0160, .0080), (0, .0100), (-.0160, .0080)])
    out.append(extrude('emblem_w', wing, .0028, 'chrome', c - np.array([0, .0004, 0]), d, bevel=.0008, lod=1, **HB))
    q = revolve('emblem_r', [(.0138, .0012), (.0144, .0030), (.0165, .0032), (.0176, .0018), (.0176, -.002)], 'chrome', c, d, 32, orient=False, lod=1, **HB)
    out.append(face_dir(q, d))
    q = disc_uv(revolve('emblem_d', [(0, .0014), (.0142, .0014)], 'emblem', c, d, 28, orient=False, lod=1, **HB), c, d, .0142)
    out.append(face_dir(q, d))
    # rote Kontrollleuchte
    rl = superellipse(seg(28, 12), .0190, .0135, 4)
    base = np.array([0, .814, .990])
    rings = [np.stack([rl[:, 0] * s, base[1] + rl[:, 1] * s * .8, np.full(len(rl), base[2] + h)], 1) for s, h in ((1.08, -.010), (1.05, 0), (1.0, .010), (.90, .0185), (.70, .0215), (.3, .0225))]
    out.append(loft('telltale', rings, lod=1, **HB, **A('lensred')))
    # Lenkerklemme und Zuege
    ax = np.array([0, -np.sin(RAKE), np.cos(RAKE)])
    out.append(tube('stem', [ST - ax * .125, ST - ax * .035], .0150, n=16, lod=1, **HB, **A('steel')))
    out.append(revolve('stemclamp', [(0, -.010), (.022, -.010), (.0235, -.007), (.0235, .007), (.022, .010), (0, .010)], c=ST - ax * .083, d=ax, n=22, lod=1, **HB, **A('cast')))
    out += bolt('clampbolt', ST - ax * .083 + np.array([-.024, .004, 0]), (-1, 0, 0), .0060, .006, bone='handlebars', lod=0)
    for sg, x1, yy in ((-1, -.024, .868), (-1, -.036, .856), (1, .024, .868), (1, .038, .854)):
        p0 = bar_c(sg * .165) + np.array([0, .024, -.012])
        path = spline([p0, p0 + np.array([-sg * .035, .008, -.018]), (sg * .085, .846, .948), (x1 * 1.5, yy, .912), (x1, yy - .004, .872)], seg(22, 8))
        out.append(tube('cable', path, .0030, n=7, lod=0, **HB, **A('black')))
    return out


def blinker(sg):
    """Ochsenauge: cremefarbenes Gehaeuse, orange Glaeser vorn und hinten"""
    out = []
    c = bar_c(sg * .3465)
    ov = [(.0268, -.0165), (.0295, -.0130), (.0312, -.0060), (.0316, 0), (.0312, .0060), (.0295, .0130), (.0268, .0165)]
    h = revolve('ox_body', ov, c=c, d=(0, 1, 0), n=32, sx=1.03, orient=False, crease=60, **HB, **A('cream'))
    out.append(face_dir2(h, c, np.array([0, 1., 0])))
    nk = bar_c(sg * .314)
    path = [nk, nk * .55 + c * .45, c]
    out.append(tube('ox_neck', path, [.0145, .0185, .0235], n=18, lod=1, **HB, **A('cream')))
    for f in (1, -1):
        b = {(1, -1): 'indicator_lf', (1, 1): 'indicator_rf', (-1, -1): 'indicator_lr', (-1, 1): 'indicator_rr'}[(f, sg)]
        li = {'indicator_lf': 5, 'indicator_rf': 6, 'indicator_lr': 7, 'indicator_rr': 8}[b]
        d = np.array([0, f, 0.])
        L = revolve('ox_lens', [(0, .0295), (.0080, .0288), (.0160, .0262), (.0225, .0220), (.0258, .0180), (.0266, .0150)], 'lens_orange', c, d, 32, orient=False, sx=1.03, bone=b, light=li)
        out.append(face_dir(disc_uv(L, c, d, .0296), d))
        out.append(face_dir(revolve('ox_ring', [(.0262, .0168), (.0270, .0178), (.0282, .0165), (.0285, .0140)], c=c, d=d, n=32, orient=False, sx=1.03, lod=0, **HB, **A('cream')), d))
        out += bolt('ox_screw', c + np.array([.0235 * 1.05, f * .0215, 0]), d, .0022, .002, mat='parts', cell=C['steel'], washer=False, hexa=False, bone=HB['bone'], lod=0)
    return out


def mirror(sg=-1, bone='misc_d', kind='std'):
    out = []
    k = dict(bone=bone)
    b0 = bar_c(sg * .322)
    if kind == 'std':
        arm = spline([b0 + np.array([0, .012, -.020]), b0 + np.array([0, .024, .0]), b0 + np.array([sg * .001, .036, .034]), b0 + np.array([sg * .008, .054, .062]), b0 + np.array([sg * .015, .060, .078])], seg(24, 8))
        out.append(tube('mir_arm', arm, .0050, n=10, lod=1, **k, **A('alu')))
        out.append(revolve('mir_clamp', [(.0150, -.007), (.0185, -.006), (.0185, .006), (.0150, .007)], c=b0, d=(1, 0, 0), n=20, orient=False, lod=1, **k, **A('alu')))
        face_dir2(out[-1], b0, np.array([1., 0, 0]))
        out += bolt('mir_bolt', b0 + np.array([0, .012, -.026]), (0, 0, -1), .0050, .005, bone=bone, lod=0)
        c = b0 + np.array([sg * .022, .046, .082])
        n = seg(44, 16)
        w = np.linspace(0, 2 * np.pi, n, endpoint=False)
        # Form aus den Fotos: aussen breit gerundet, innen-unten spitzer zulaufend
        px = .0600 * np.sign(np.cos(w)) * np.abs(np.cos(w)) ** (2 / 2.3)
        pz = .0430 * np.sign(np.sin(w)) * np.abs(np.sin(w)) ** (2 / 2.3)
        pz = pz * (1 + .20 * px / .060) + .10 * px
        sh = np.stack([px * sg, pz], 1)
        mat = P1
    else:
        arm = spline([b0 + np.array([0, .012, -.004]), b0 + np.array([sg * .004, .016, .035]), b0 + np.array([sg * .02, .006, .085])], seg(20, 8))
        out.append(tube('mir_arm', arm, .0045, 'chrome', n=10, lod=1, **k))
        out.append(face_dir2(revolve('mir_clamp', [(.0150, -.007), (.0185, -.006), (.0185, .006), (.0150, .007)], 'chrome', b0, (1, 0, 0), 20, orient=False, lod=1, **k), b0, np.array([1., 0, 0])))
        c = b0 + np.array([sg * .022, -.004, .125])
        w = np.linspace(0, 2 * np.pi, seg(44, 16), endpoint=False)
        sh = np.stack([np.cos(w), np.sin(w)], 1) * .0475
        mat = CH
    tilt = np.array([sg * -.12, -1, -.04])
    tilt /= np.linalg.norm(tilt)
    R = axis_frame(tilt)
    if (R[:, 0] @ np.array([1., 0, 0])) < 0:
        sh = sh * np.array([-1, 1])
    def ring(s, h):
        return np.c_[sh * s, np.full(len(sh), h)] @ R.T + c
    out.append(loft('mir_shell', [ring(s, h) for s, h in ((.12, -.0165), (.45, -.0150), (.75, -.0110), (.93, -.0045), (1, .0020), (1, .0048), (.965, .0052))], caps=True, crease=50, **k, **mat))
    out.append(face_dir(grid('mir_glass', np.array([ring(.965, .0056), ring(.5, .0066), ring(.001, .0070)]), 'mirror', cv=True, bone=bone), tilt))
    out.append(revolve('mir_ball', [(0, .0085), (.007, .006), (.0095, 0), (.0095, -.006)], c=c - tilt * .018, d=-tilt, n=14, lod=0, **k, **A('silver')))
    if kind == 'std':                          # Verbindung Arm -> Kugelgelenk
        out.append(tube('mir_arm2', [arm[-1], c - tilt * .020], .0050, n=10, lod=1, **k, **A('alu')))
    else:
        out.append(tube('mir_arm2', [arm[-1], c - tilt * .020], .0045, 'chrome', n=10, lod=1, **k))
    return out


# ------------------------------------------------------------------ Cockpit
DIAL_C, DIAL_D, DIAL_R = np.array([.046, .952, .9090]), np.array([0, -.105, 1.]) / np.hypot(.105, 1), .0290


def cockpit():
    out = []
    c, d = DIAL_C, DIAL_D
    r = DIAL_R
    out.append(face_dir2(revolve('dial_gasket', [(r * 1.18, -.006), (r * 1.20, .0010), (r * 1.10, .0016)], c=c, d=d, n=36, orient=False, lod=0, **A('black')), c, d))
    out.append(revolve('dial_ring', [(r * 1.16, -.020), (r * 1.17, .0030), (r * 1.12, .0062), (r * 1.05, .0070), (r * 1.0, .0060), (r * .985, .0020)], 'chrome', c, d, 44, orient=False, lod=2))
    # Ring: oben sichtbar -> Normalen aussen/oben
    p = out[-1]
    face_dir(p, d)
    f = revolve('dial_face', [(0, .0016), (r * .5, .0016), (r * 1.0, .0016)], 'dial', c, d, 40, orient=False, bone='chassis', lod=2)
    # Zifferblatt lesbar vom Fahrer: oben = +y, rechts = +x
    q = (f.V - c)
    f.uv = np.stack([.5 + q[:, 0] / (2 * r), .5 - (q[:, 1] * d[2] - q[:, 2] * d[1]) / (2 * r)], 1)
    out.append(face_dir(f, d))
    out.append(face_dir(revolve('dial_glass', [(0, .0068), (r * .5, .0066), (r * .99, .0058)], 'glass', c, d, 32, orient=False, lod=1), d))
    # Zuendschloss
    c2, d2 = np.array([-.044, .940, .9070]), np.array([0, -.04, 1.])
    out.append(revolve('ign_plate', [(0, .0040), (.018, .0042), (.0275, .0032), (.0315, .0012), (.0320, -.016)], 'chrome', c2, d2, 40, lod=2))
    out.append(revolve('ign_hole', [(0, .0052), (.0085, .0052), (.0095, .0040)], c=c2, d=d2, n=18, lod=0, **A('dark')))
    kn = np.array([(-.0060, -.0180), (.0060, -.0180), (.0075, 0), (.0050, .0170), (0, .0205), (-.0050, .0170), (-.0075, 0)])
    out.append(extrude('ign_key', kn, .0150, c=c2 + np.array([0, 0, .0125]), d=d2, up=(.35, 1, 0), bevel=.0018, lod=1, **A('black')))
    out.append(revolve('ign_plug', [(0, .0025), (.009, .0022), (.0118, 0), (.0118, -.003)], c=(.004, .902, .9045), d=(0, 0, 1), n=20, lod=0, **A('silver')))
    return out


def needle():
    """Tachonadel, lokal um 0; zeigt bei Rotation 0 nach +y; Drehachse = z"""
    r = DIAL_R
    out = [extrude('needle', [(-.0016, -.0065), (.0016, -.0065), (.0011, r * .80), (0, r * .88), (-.0011, r * .80)], .0008, c=(0, 0, .0030), d=(0, 0, 1), up=(0, 1, 0), bevel=.0002, **A('red')),
           revolve('needlehub', [(0, .0016), (.0040, .0014), (.0050, .0004), (.0050, -.0006)], c=(0, 0, .0032), d=(0, 0, 1), n=20, **A('red'))]
    return out


# ------------------------------------------------------------------ Heck: Ruecklicht, Kennzeichen, Gepaecktraeger
def tail():
    out = []
    n = seg(32, 14)

    def rr(a, b, y, zc=.514, e=6):
        el = superellipse(n, a, b, e)
        return np.stack([el[:, 0], np.full(n, y), zc + el[:, 1]], 1)
    out.append(loft('tl_house', [rr(.036, .044, -.290), rr(.041, .048, -.325), rr(.044, .051, -.352), rr(.044, .051, -.356)], crease=40, lod=2, **P1))
    out.append(loft('tl_gasket', [rr(.045, .052, -.3555), rr(.045, .052, -.3585)], crease=40, lod=0, **A('black')))
    L = loft('taillens', [rr(.0435, .0505, -.3580), rr(.0435, .0505, -.3930), rr(.0415, .0485, -.3990), rr(.034, .041, -.4015), rr(.010, .012, -.4020)], 'lens_red', bone='taillight_l', light=3, crease=45)
    L.uv = np.stack([.5 + L.V[:, 0] / .09, .5 - (L.V[:, 2] - .514) / .104], 1)
    out.append(L)
    # Bremslicht: unterer Teil, 0.4 mm davor
    B = loft('brakelens', [rr(.0375, .0195, -.4000, .493), rr(.0355, .0175, -.4030, .493), rr(.012, .006, -.4038, .493)], 'lens_red', bone='taillight_l', light=9, crease=45, lod=2)
    B.uv = np.stack([.5 + B.V[:, 0] / .09, .5 - (B.V[:, 2] - .514) / .104], 1)
    out.append(B)
    for x in (-.028, .028):
        out += bolt('tl_screw', (x, -.4020, .533), (0, -1, 0), .0026, .002, mat='parts', cell=C['steel'], washer=False, hexa=False, lod=0)
    # Kennzeichentraeger
    out.append(box('plateholder', (0, -.3660, .380), (.126, .146, .005), bevel=.002, d=(0, -1, .10), up=(0, 0, 1), lod=2, **A('silver')))
    c, d, up = np.array([0, -.3705, .3850]), np.array([0, -1, .10]) / np.hypot(1, .10), None
    hx, hz = .0590, .0330
    R = np.array([0, .10, 1.]) / np.hypot(1, .10)
    V = [c + np.array([-hx, 0, 0]) - R * hz, c + np.array([hx, 0, 0]) - R * hz, c + np.array([hx, 0, 0]) + R * hz, c + np.array([-hx, 0, 0]) + R * hz]
    # von hinten gesehen ist links = -x
    p = Part('plate', V, [(0, 1, 2), (0, 2, 3)], 'plate', uv=np.array([(0, 1), (1, 1), (1, 0), (0, 0)], float), lod=2)
    out.append(face_dir(p, d))
    out.append(box('plateneck', (0, -.352, .445), (.050, .022, .030), bevel=.003, lod=1, **A('black')))
    return out


def rack(name='rack', bone='misc_c'):
    out = []
    k = dict(bone=bone)
    top, bot = np.array([0, -.086, .762]), np.array([0, -.330, .597])
    for sg in (-1, 1):
        x = sg * .056
        a, b = top + np.array([x, 0, 0]), bot + np.array([x, 0, 0])
        out.append(tube(name + '_bar', [a, b], .0078, n=12, lod=2, **k, **A('black')))
        for t in (.0, .5, 1):
            out.append(revolve(name + '_col', [(0, -.009), (.0098, -.009), (.0105, -.007), (.0105, .007), (.0098, .009), (0, .009)], 'chrome', a + (b - a) * t, b - a, 14, lod=0, **k))
        # Halter zur Karosserie
        nn = np.array([0, .56, -.83])
        out.append(tube(name + '_leg', [a + (b - a) * .05, a + (b - a) * .05 + np.array([0, .050, -.022])], .0055, n=8, lod=1, **k, **A('black')))
        out.append(tube(name + '_leg', [a + (b - a) * .97, a + (b - a) * .97 + np.array([0, .050, -.034])], .0055, n=8, lod=1, **k, **A('black')))
    out.append(tube(name + '_mid', [top + (bot - top) * .10, bot - (bot - top) * .08], .0065, n=10, lod=1, **k, **A('black')))
    for t in (.10, .92):
        c = top + (bot - top) * t
        out.append(tube(name + '_cross', [c - np.array([.056, 0, 0]), c + np.array([.056, 0, 0])], .0055, 'chrome', n=10, lod=1, **k))
    # Buegel oben (klappbar) und unten
    ub = spline([(-.056, -.088, .763), (-.056, -.100, .800), (-.050, -.108, .822), (0, -.112, .829), (.050, -.108, .822), (.056, -.100, .800), (.056, -.088, .763)], seg(40, 14))
    lb = spline([(-.056, -.330, .597), (-.056, -.368, .588), (-.054, -.396, .602), (-.047, -.410, .624), (0, -.413, .630), (.047, -.410, .624), (.054, -.396, .602), (.056, -.368, .588), (.056, -.330, .597)], seg(48, 16))
    out.append(tube(name + '_hoop', ub, .0050, 'chrome', n=10, lod=2, **k))
    out.append(tube(name + '_hoop', lb, .0050, 'chrome', n=10, lod=2, **k))
    # Spannriemen
    s0, s1 = top + (bot - top) * .10 + np.array([.012, -.006, .010]), bot - (bot - top) * .02 + np.array([.012, -.010, .012])
    out.append(tube(name + '_strap', [s0, (s0 + s1) / 2 + np.array([0, -.004, .003]), s1], .0014, n=6, ry=.0100, up=(0, -.56, .83), lod=1, **k, **A('strap')))
    out.append(box(name + '_buckle', (s0 + s1) / 2 + np.array([0, -.005, .005]), (.026, .020, .004), bevel=.001, d=(0, -.56, .83), up=(0, 1, 0), lod=0, **k, **A('silver')))
    for p in out:
        p.V[:, 2] -= .011
    return out


def base_parts():
    out = []
    for f in (cowl, headlight, shields, inner_shield, tunnel, rear_body, fender, front_susp, rear_susp, engine, header, silencer, boards, seat, handlebar, mirror, cockpit, tail, rack):
        out += f()
    out += stand(True) + stand(False)
    return out
