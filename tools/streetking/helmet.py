"""Schwarzer Crosshelm mit Brille fuer die Sitzbank. Haengt am Bone extra_1 und ist damit im Spiel als Extra 1 schaltbar.

Helmkoordinaten: X rechts, Y Blickrichtung, Z oben, Ursprung mittig in der Aufstandsflaeche. a = Azimut (0 = vorn, + = rechts).
"""
import math
import numpy as np
from geom import Mesh, rotmat, rounded, frame
from letters import text, HEAVY

BONE = "extra_1"
STRAP_TEXT = "Matris"          # Schriftzug auf dem Brillenband
YAW, PITCH = 124, -8           # Blick nach links hinten, Kinn auf der Sitzbank
APORT = math.radians(72)       # halbe Oeffnung des Sichtfensters
Z0, UP = .134, .130


def smooth(x, a, b):
    t = np.clip((x - a)/(b - a), 0, 1)
    return t*t*(3 - 2*t)


def radius(a, z):
    """Waagerechter Abstand der Aussenschale von der Mittelachse."""
    ca, sa = math.cos(a), math.sin(a)
    ry = .128 if ca > 0 else .140
    k = math.sqrt(max(1e-6, 1 - (max(0, z - Z0)/UP)**2.25)) if z > Z0 else 1 - (.115 + .075*(1 - ca)/2)*((Z0 - z)/Z0)**1.8
    r = 1/math.sqrt((sa/.123)**2 + (ca/ry)**2)*k
    # Kinnteil: laeuft vorn spitz zu
    c = float(1 - smooth(z, .082, .128))
    aa = abs((a + math.pi) % (2*math.pi) - math.pi)
    r += c*(.078*math.exp(-(aa/.42)**2) + .020*math.exp(-((aa - .80)/.40)**2))
    r += .004*math.exp(-((z - .050)/.012)**2)*math.exp(-(aa/.9)**4)            # umlaufende Kante im Kinnteil
    r -= .006*math.exp(-((aa - 2.45)/.35)**2)*math.exp(-((z - .075)/.035)**2)   # Mulde im Nacken
    return r


def shell(a, z, off=0.0):
    r = radius(a, z) + off
    return np.array([math.sin(a)*r, math.cos(a)*r, z])


def zb(a):
    return .004 + .034*(1 - math.cos(a))/2 + .010*math.exp(-(a/.30)**2)


def plo(a):
    return .1080 + .012*min(1, abs(a)/APORT)**2


def phi(a):
    return .1900 - .010*min(1, abs(a)/APORT)**2


def ang(a):
    return (a + math.pi) % (2*math.pi) - math.pi


def crown(a, t):
    """Zeilen oberhalb des Sichtfensters, t = 0..1 bis zum Scheitel."""
    z1 = phi(np.clip(ang(a), -APORT, APORT))
    s = math.asin(np.clip((z1 - Z0)/UP, 0, 1))
    return Z0 + UP*math.sin(s + (math.pi/2 - s)*t)


def build(K):
    L = K.L
    parts0 = len(K.parts)
    A = lambda mat, m, maxL=4: K.add(BONE, mat, m, maxL)
    na = {0: 88, 1: 44, 2: 24, 3: 14, 4: 8}[L]
    n1, n2, n3 = {0: (16, 5, 16), 1: (8, 3, 8), 2: (4, 1, 5), 3: (2, 1, 3), 4: (1, 1, 2)}[L]
    # Azimute so verteilt, dass die Fensterkanten auf Spalten liegen
    nf = max(2, int(round(na*.42/2))*2)
    az = np.concatenate([np.linspace(-APORT, APORT, nf + 1)[:-1], np.linspace(APORT, 2*math.pi - APORT, na - nf + 1)[:-1]])
    rows = []
    for t in np.linspace(0, 1, n1 + 1):
        rows.append([zb(a) + (plo(np.clip(ang(a), -APORT, APORT)) - zb(a))*t for a in az])
    for t in np.linspace(0, 1, n2 + 1)[1:]:
        rows.append([plo(q) + (phi(q) - plo(q))*t for q in np.clip([ang(a) for a in az], -APORT, APORT)])
    for t in np.linspace(0, 1, n3 + 1)[1:]:
        rows.append([crown(a, min(t, .985)) for a in az])
    rg = [[shell(a, z) for a, z in zip(az, r)] for r in rows]
    m = K.grid(rg, True, False, True)
    k = len(az)
    hole = {i*k + j for i in range(n1, n1 + n2) for j in range(nf)}
    keep = [q for q in range(len(m.f)) if q not in hole]
    out = Mesh(m.v, [m.f[q] for q in keep], [m.uv[q] for q in keep])
    f = out.f[0]
    n = np.cross(out.v[f[1]] - out.v[f[0]], out.v[f[2]] - out.v[f[0]])
    if n @ (out.v[f[0]]*[1, 1, 0]) < 0:
        out = out.flipped()
    A("helm", out)
    # Innenfutter: dunkle Schale hinter dem Fenster, Boden
    ks = K.n(26, 7)
    aa = np.arange(ks)/ks*2*math.pi
    inn = [[shell(a, z, -.018) for a in aa] for z in (.012, .070, .110, .160, .205, .235, .252)]
    q = K.grid(inn, True, False, True)
    n = np.cross(q.v[q.f[0][1]] - q.v[q.f[0][0]], q.v[q.f[0][2]] - q.v[q.f[0][0]])
    A("rubber", q if n @ (q.v[q.f[0][0]]*[1, 1, 0]) > 0 else q.flipped(), 3)
    A("rubber", K.grid([[shell(a, zb(a), 0) for a in aa], [shell(a, zb(a) + .010, -.020) for a in aa]], True).flipped(), 2)
    if L <= 1:
        A("rubber", K.tube([shell(a, zb(a), -.001) for a in np.linspace(0, 2*math.pi, 60 if L == 0 else 30)], .0036, 6, smooth=False, caps=False), 1)
        # Gummidichtung um das Fenster
        w = [(a, plo(a)) for a in np.linspace(-APORT, APORT, 26)] + [(APORT, z) for z in np.linspace(plo(APORT), phi(APORT), 6)[1:-1]]
        w += [(a, phi(a)) for a in np.linspace(APORT, -APORT, 26)] + [(-APORT, z) for z in np.linspace(phi(APORT), plo(APORT), 6)[1:]]
        A("rubber", K.tube([shell(a, z, .0005) for a, z in w], .0036, 6, smooth=False, caps=False), 1)

    # ------------------------------------------------------------ Brille
    def gog(a, z, off=0.0):
        r = 1/math.sqrt((math.sin(a)/.1215)**2 + (math.cos(a)/.1420)**2) - .10*max(0, abs(z - .150) - .012)**1.0*.35 + off
        return np.array([math.sin(a)*r, math.cos(a)*r, z])
    AG = math.radians(67)

    def contour(s, kp):
        """Brillenumriss (a, z); s = Versatz nach innen in m."""
        o = []
        aw, zt, zl = AG - s/.13, .1835 - s, .1165 + s
        for t in np.linspace(0, 2*math.pi, kp, endpoint=False):
            c, q = math.cos(t), math.sin(t)
            e = 5.0
            u, v = np.sign(c)*abs(c)**(2/e), np.sign(q)*abs(q)**(2/e)
            z = (zt + zl)/2 + (zt - zl)/2*v
            if v < 0:                       # Nasenausschnitt
                z += .020*math.exp(-(u*aw/.17)**2)*(-v)
            o.append((u*aw, z - .004*u*u*(v > 0)))
        return o
    kp = K.n(72, 14)
    if L <= 3:
        ring = [[gog(a, z, o) for a, z in contour(s, kp)] for s, o in ((-.0005, -.016), (0, .0010), (.0022, .0045), (.0085, .0050), (.0110, .0020), (.0118, -.004))]
        g = K.grid(ring, True)
        n = np.cross(g.v[g.f[2*kp][1]] - g.v[g.f[2*kp][0]], g.v[g.f[2*kp][2]] - g.v[g.f[2*kp][0]])
        A("darkalu", g if n @ (g.v[g.f[2*kp][0]]*[1, 1, 0]) > 0 else g.flipped(), 3)
        if L <= 1:
            for s, o in ((.0014, .0032), (.0098, .0040)):       # helle Zierkanten am Rahmen
                p = [gog(a, z, o) for a, z in contour(s, kp)]
                A("steel", K.tube(p + p[:1], .0011, 5, smooth=False, caps=False), 1)
    # Dunkel getoente Scheibe
    inner = contour(.0112 if L <= 3 else 0, kp)
    c = [(a, z) for a, z in inner]
    mid = .1530
    lens = [[gog(a*f_, mid + (z - mid)*f_, .0005) for a, z in c] for f_ in ((1, .66, .33, .02) if L <= 2 else (1, .4, .02))]
    g = K.grid(lens, True, False, True)
    n = np.cross(g.v[g.f[0][1]] - g.v[g.f[0][0]], g.v[g.f[0][2]] - g.v[g.f[0][0]])
    A("visor", g if n @ (g.v[g.f[0][0]]*[1, 1, 0]) > 0 else g.flipped())
    if L <= 1:          # Bandhalter und Belueftungsschlitze am Rahmen
        for s in (-1, 1):
            a = AG*s*1.02
            R = np.stack([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]], 1)
            A("darkalu", K.box(gog(a, .150, .0035), (.010, .010, .046), R, bev=.002), 1)
        for a in np.linspace(-.62, .62, 9):
            R = np.stack([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]], 1)
            A("black", K.box(gog(a, .1800, .0055), (.010, .0020, .0026), R), 0)

    # ------------------------------------------------------------ Brillenband mit Schriftzug
    zc = lambda a: .1490 - .006*smooth(abs(ang(a)), 1.1, 2.4)
    HW = .0235

    def band(a, z, off):
        r = max(radius(a, zc(a)), radius(a, zc(a) + z)) if abs(z) < HW + 1e-9 else radius(a, zc(a) + z)
        return np.array([math.sin(a)*(r + off), math.cos(a)*(r + off), zc(a) + z])
    arc = np.linspace(AG, 2*math.pi - AG, K.n(54, 8))
    sec = [(-HW, .0002), (-HW, .0030), (-HW*.4, .0032), (HW*.4, .0032), (HW, .0030), (HW, .0002)]
    g = K.grid([[band(a, z, o) for z, o in sec] for a in arc], False)
    f = g.f[len(g.f)//2]
    n = np.cross(g.v[f[1]] - g.v[f[0]], g.v[f[2]] - g.v[f[0]])
    A("strap", g if n @ (g.v[f[0]]*[1, 1, 0]) > 0 else g.flipped())
    if L <= 3:
        for s in (-1, 1):
            am = s*math.radians(108)
            rm = radius(am, zc(am)) + .003
            w_ = .098
            res = (4, 2, 1, 1)[L]
            A("plate_white", text(STRAP_TEXT, .0310, lambda a, b, z: band(am - a/rm, b, .0036 + z), w=w_, depth=(.0008, .0006, .0012, .002)[L], res=res), 3)
    if L == 0:
        for z in (-HW*.86, HW*.86):         # Naehte am Bandrand
            A("darkalu", K.tube([band(a, z, .0033) for a in np.linspace(AG*1.1, 2*math.pi - AG*1.1, 70)], .0005, 4, smooth=False), 0)
        for q in (-1, 1):                   # Verstellschnallen hinten
            a = math.pi + q*.42
            R = np.stack([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]], 1)
            A("black", K.box(band(a, 0, .0050), (.013, .0040, .050), R, bev=.0012), 0)

    # ------------------------------------------------------------ Schirm
    nu, nv = {0: (33, 22), 1: (17, 11), 2: (9, 6), 3: (5, 4), 4: (5, 2)}[L]

    def peak(u, v, dz=0.0):
        s = abs(u)
        w = np.interp(v, [0, .30, .62, 1], [.104, .1290, .116, .094])
        zcen = np.interp(v, [0, .18, .50, .80, 1], [.253, .270, .288, .297, .296])
        drop = np.interp(v, [0, .16, .30, .55, .80, 1], [.064, .084, .088, .054, .030, .022])
        y = -.088 + .345*v + .105*(1 - v)**2*s**3 + .016*v*v*s*s
        z = zcen - drop*s**2.3
        b = 0
        if L <= 2:                      # zwei Laengsrippen, vertiefter Mittelkanal
            b = .0060*math.exp(-((s - .40)/.085)**4)*float(smooth(v, .06, .25)) - .0035*math.exp(-(s/.22)**4)*float(smooth(v, .2, .4))
        # an den Schlaefen liegt der Schirm auf der Schale auf
        x = w*np.sign(u)*s**.90
        return np.array([x, y, z + b + dz])
    U, V = np.linspace(-1, 1, nu), np.linspace(0, 1, nv)
    # Rippenkanten scharf treffen
    if L == 0:
        U = np.sort(np.concatenate([np.linspace(-1, 1, 17), [s*x for s in (-1, 1) for x in (.29, .315, .345, .455, .485, .51, .20, .235)]]))
    top = [[peak(u, v) for u in U] for v in V]
    low = [[peak(u, v, -.0035) for u in U] for v in V]
    A("helm", K.grid([t + b[::-1] for t, b in zip(top, low)], True, True, True))
    if L <= 1:
        F = np.eye(3)
        for s in (-1, 1):
            # Schraube am Drehpunkt mit Rosette
            p = peak(s*.93, .24)
            nrm = np.array([s, .05, .38])
            A("darkalu", K.lathe([(-.003, .0105), (.002, .0105), (.0035, .0085), (.0035, 0)], p, nrm, 20, cap0=True), 1)
            K.slot(p + nrm/np.linalg.norm(nrm)*.0032, nrm, .0045, .0025, bone=BONE)
            # Lufteinlaesse im Schirm
            for v, l in ((.50, .046), (.70, .034)):
                q = peak(s*.62, v)
                e = peak(s*.62, v + .02) - q
                e /= np.linalg.norm(e)
                t = peak(s*.66, v) - q
                nn = np.cross(e, t)*(-s)
                nn /= np.linalg.norm(nn)
                R = np.stack([np.cross(e, nn), e, nn], 1)
                A("black", K.box(q + nn*.0003, (.0095, l, .0020), R, bev=.0008), 1)
                A("darkalu", K.box(q + nn*.0016 + R[:, 0]*.0056, (.0018, l*.94, .0014), R), 0)
            # Schaleneinlaesse ueber dem Fenster
            a = s*.52
            p = shell(a, .2020, .0002)
            R = np.stack([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]], 1)
            A("black", K.box(p, (.030, .008, .007), R, bev=.002), 1)
        K.slot(peak(0, .30) + [0, 0, .0004], (0, 0, 1), .0050, .0030, bone=BONE)

    # ------------------------------------------------------------ Kinnteil
    if L <= 2:
        for i, z in enumerate((.040, .053, .066, .079)):       # Kinngitter
            a = .30 - .02*abs(i - 1.5)
            p = [shell(q, z, .0012) for q in np.linspace(-a, a, 9)]
            A("darkalu" if L < 2 else "black", K.tube(p, .0026, 6, 8, flat=.7), 1)
        for z0, z1 in ((.034, .086),):
            g = [[shell(q, z, .0006) for q in np.linspace(-.33, .33, K.n(12, 4))] for z in np.linspace(z0, z1, K.n(8, 3))]
            q = K.grid(g, False)
            n = np.cross(q.v[q.f[0][1]] - q.v[q.f[0][0]], q.v[q.f[0][2]] - q.v[q.f[0][0]])
            A("black", q if n[1] > 0 else q.flipped(), 2)
    if L <= 1:
        for s in (-1, 1):
            # seitliche Luftschlitze und graue Konturlinien
            for z in (.060, .070, .080):
                p = [shell(s*q, z + (q - .45)*.030, .0006) for q in np.linspace(.42, .66, 7)]
                A("black", K.tube(p, .0024, 6, 8, flat=.6), 1)
            for pts in (((.36, .098), (.62, .100), (.95, .088), (1.30, .070)), ((.37, .032), (.70, .024), (1.15, .030), (1.55, .046))):
                qa = np.array(pts)
                q = np.stack([np.interp(np.linspace(0, 3, 16), range(4), qa[:, j]) for j in (0, 1)], 1)
                A("greyprint", K.tube([shell(s*x, z, .0003) for x, z in q], .0009, 4, smooth=False, flat=.5), 1)
            am, zm = s*1.10, .052
            rm = radius(am, zm)
            A("greyprint", text("RAVEN", .0250, lambda a, b, z: shell(am - a/rm, zm + b + a*s*.18, .0006 + z), w=.098, depth=.0004, res=(3, 1)[L]), 1)
    # ------------------------------------------------------------ auf die Bank setzen
    import bike
    R = rotmat((0, 0, 1), math.radians(YAW)) @ rotmat((1, 0, 0), math.radians(PITCH))
    low_ = min((shell(a, zb(a), 0) @ R.T)[2] for a in np.linspace(-math.pi, math.pi, 90))
    t = bike.HELMET + np.array([0, 0, -low_ - .004])
    for p in K.parts[parts0:]:
        p.mesh = p.mesh.xform(R, t)
