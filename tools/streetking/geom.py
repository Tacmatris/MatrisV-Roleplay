"""Mesh-Primitive fuer den Simson-S51-Generator (Meter, X rechts, Y vorne, Z oben)."""
import math
import numpy as np

# Segment-Faktor je Detailstufe: 0=_hi, 1=High, 2=Medium, 3=Low, 4=VeryLow
FAC = [1.25, 0.60, 0.34, 0.20, 0.12]


class Mesh:
    """Polygonnetz mit UVs pro Ecke."""

    def __init__(self, v, f, uv=None):
        self.v = np.asarray(v, float).reshape(-1, 3)
        self.f = [tuple(int(i) for i in p) for p in f]
        if uv is None:
            uv = box_uv(self.v, self.f)
        self.uv = uv  # Liste (pro Face) von Listen (u,v)

    def moved(self, d):
        return Mesh(self.v + np.asarray(d, float), self.f, self.uv)

    def xform(self, R, t=(0, 0, 0)):
        R = np.asarray(R, float)
        m = Mesh(self.v @ R.T + np.asarray(t, float), self.f, self.uv)
        return m.flipped() if np.linalg.det(R) < 0 else m

    def mirror(self):
        return self.xform(np.diag([-1.0, 1, 1]))

    def flipped(self):
        return Mesh(self.v, [p[::-1] for p in self.f], [u[::-1] for u in self.uv])


def outward(m):
    """Geschlossenes Netz so drehen, dass die Normalen nach aussen zeigen."""
    vol = 0.0
    for p in m.f:
        a = m.v[p[0]]
        for i in range(1, len(p) - 1):
            vol += a @ np.cross(m.v[p[i]], m.v[p[i+1]])
    return m if vol >= 0 else m.flipped()


def join(ms):
    v, f, uv, o = [], [], [], 0
    for m in ms:
        v.append(m.v)
        f += [tuple(i + o for i in p) for p in m.f]
        uv += m.uv
        o += len(m.v)
    return Mesh(np.concatenate(v), f, uv)


def box_uv(v, f, s=5.0):
    """Wuerfelprojektion, s = Texturkacheln pro Meter."""
    out = []
    for p in f:
        a = v[list(p)]
        n = np.zeros(3)
        for i in range(len(a)):
            n += np.cross(a[i], a[(i + 1) % len(a)])
        k = int(np.argmax(np.abs(n)))
        i, j = [(1, 2), (0, 2), (0, 1)][k]
        out.append([(q[i] * s, -q[j] * s) for q in a])
    return out


def rotmat(axis, ang):
    a = np.asarray(axis, float)
    a = a / np.linalg.norm(a)
    c, s = math.cos(ang), math.sin(ang)
    x, y, z = a
    return np.array([[c + x*x*(1-c), x*y*(1-c) - z*s, x*z*(1-c) + y*s],
                     [y*x*(1-c) + z*s, c + y*y*(1-c), y*z*(1-c) - x*s],
                     [z*x*(1-c) - y*s, z*y*(1-c) + x*s, c + z*z*(1-c)]])


def frame(d, up=(0, 0, 1)):
    """Rotationsmatrix, deren dritte Spalte (lokales Z) auf d zeigt."""
    d = np.asarray(d, float)
    d = d / np.linalg.norm(d)
    up = np.asarray(up, float)
    if abs(d @ up) > 0.98:
        up = np.array([0, 1.0, 0]) if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])
    x = np.cross(up, d)
    x /= np.linalg.norm(x)
    return np.stack([x, np.cross(d, x), d], 1)


def spline(p, n):
    """Zentripetaler Catmull-Rom durch alle Punkte, n Stuetzstellen."""
    p = np.asarray(p, float)
    if len(p) == 2:
        return p[0] + (p[1] - p[0]) * np.linspace(0, 1, max(2, n))[:, None]
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    seg = len(p) - 1
    ln = np.linalg.norm(np.diff(p[:, :3], axis=0), axis=1)
    cnt = np.maximum(1, np.round(ln / ln.sum() * (n - 1))).astype(int)
    for i in range(seg):
        a, b, c, d = q[i], q[i+1], q[i+2], q[i+3]
        t0 = 0
        t1 = t0 + max(1e-6, np.linalg.norm(b[:3] - a[:3])) ** .5
        t2 = t1 + max(1e-6, np.linalg.norm(c[:3] - b[:3])) ** .5
        t3 = t2 + max(1e-6, np.linalg.norm(d[:3] - c[:3])) ** .5
        for t in np.linspace(t1, t2, cnt[i] + 1)[:-1]:
            A1 = (t1-t)/(t1-t0)*a + (t-t0)/(t1-t0)*b
            A2 = (t2-t)/(t2-t1)*b + (t-t1)/(t2-t1)*c
            A3 = (t3-t)/(t3-t2)*c + (t-t2)/(t3-t2)*d
            B1 = (t2-t)/(t2-t0)*A1 + (t-t0)/(t2-t0)*A2
            B2 = (t3-t)/(t3-t1)*A2 + (t-t1)/(t3-t1)*A3
            out.append((t2-t)/(t2-t1)*B1 + (t-t1)/(t2-t1)*B2)
    out.append(p[-1])
    return np.array(out)


class Kit:
    """Primitive, deren Aufloesung von der Detailstufe L abhaengt."""

    def __init__(self, L):
        self.L = L
        self.fac = FAC[L]

    def n(self, k, lo=3):
        return max(lo, int(round(k * self.fac)))

    def grid(self, rings, closed=True, cap0=False, cap1=False, uv=None, loop=False):
        """Quad-Netz aus Ringen gleicher Punktzahl. closed = Ringe umlaufend."""
        rings = [np.asarray(r, float) for r in rings]
        m, k = len(rings), len(rings[0])
        v = np.concatenate(rings)
        f, u = [], []
        if uv is None:
            per = np.linalg.norm(np.diff(np.vstack([rings[m//2], rings[m//2][:1]]), axis=0), axis=1).sum()
            ln = [0.0]
            for i in range(1, m):
                ln.append(ln[-1] + np.linalg.norm(rings[i].mean(0) - rings[i-1].mean(0)) + 1e-9)
            r_u = max(1.0, round(per * 5))
            uv = lambda i, j: (j / k * r_u, ln[i % m] * 5 if i < m else (ln[-1]) * 5)
        kk = k if closed else k - 1
        mm = m if loop else m - 1
        for i in range(mm):
            i2 = (i + 1) % m
            for j in range(kk):
                j2 = (j + 1) % k
                f.append((i*k + j, i*k + j2, i2*k + j2, i2*k + j))
                u.append([uv(i, j), uv(i, j+1), uv(i+1, j+1), uv(i+1, j)])
        for cap, i in ((cap0, 0), (cap1, m-1)):
            if cap:
                p = tuple(i*k + j for j in range(k))
                if i == 0:
                    p = p[::-1]
                f.append(p)
                u.append(box_uv(v, [p])[0])
        g = Mesh(v, f, u)
        return outward(g) if (closed and cap0 and cap1) else g

    def tube(self, path, r, seg=12, n=None, caps=True, smooth=True, flat=1.0, up=None):
        """Rohr entlang eines Pfads. r: Zahl oder Liste je Pfadpunkt. flat: Querstauchung."""
        path = np.asarray(path, float)
        rr = np.full(len(path), r, float) if np.isscalar(r) else np.asarray(r, float)
        pr = np.hstack([path, rr[:, None]])
        n = n or (2 if len(path) == 2 else len(path) * 6)
        q = spline(pr, self.n(n, 2 if len(path) == 2 else min(n, len(path)))) if smooth else pr
        P, R = q[:, :3], q[:, 3]
        T = np.gradient(P, axis=0) if len(P) > 2 else np.repeat((P[1]-P[0])[None], 2, 0)
        T /= np.linalg.norm(T, axis=1)[:, None]
        F = frame(T[0], up if up is not None else (0, 0, 1))
        s = self.n(seg)
        a = np.arange(s) / s * 2 * math.pi
        rings, x, y = [], F[:, 0], F[:, 1]
        for i in range(len(P)):
            if i:
                w = np.cross(T[i-1], T[i])
                l = np.linalg.norm(w)
                if l > 1e-9:
                    M = rotmat(w, math.asin(min(1, l)))
                    x, y = M @ x, M @ y
            rings.append(P[i] + R[i] * (np.cos(a)[:, None] * x + flat * np.sin(a)[:, None] * y))
        return self.grid(rings, True, caps, caps)

    def lathe(self, prof, o=(0, 0, 0), d=(1, 0, 0), seg=32, up=(0, 0, 1), cap0=False, cap1=False, uvs=None, lo=5, phase=0.0):
        """Rotationskoerper. prof: [(Axialposition, Radius)...] entlang d."""
        s = self.n(seg, lo)
        a = np.arange(s) / s * 2 * math.pi + phase
        F = frame(d, up)
        o = np.asarray(o, float)
        rings = [o + F[:, 2] * z + max(r, 1e-5) * (np.cos(a)[:, None] * F[:, 0] + np.sin(a)[:, None] * F[:, 1]) for z, r in prof]
        ln = [0.0]
        for i in range(1, len(prof)):
            ln.append(ln[-1] + math.hypot(prof[i][0]-prof[i-1][0], prof[i][1]-prof[i-1][1]))
        ru = max(1, round(max(r for _, r in prof) * 2 * math.pi * 5))
        uv = uvs or (lambda i, j: (j / s * ru, ln[i] * 5))
        return self.grid(rings, True, cap0, cap1, uv=uv)

    def cyl(self, a, b, r, seg=16, bev=0.0, r2=None, lo=3):
        """Zylinder/Kegel von a nach b mit optionaler Fase."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        l = np.linalg.norm(b - a)
        r2 = r if r2 is None else r2
        if bev > 0 and self.L <= 1:
            p = [(0, r - bev), (bev, r), (l - bev, r2), (l, r2 - bev)]
        else:
            p = [(0, r), (l, r2)]
        return self.lathe(p, a, b - a, seg, cap0=True, cap1=True, lo=lo)

    def box(self, c, s, R=None, bev=0.0):
        """Quader mit gefasten Kanten (nur feine Stufen)."""
        hx, hy, hz = np.asarray(s, float) / 2
        b = min(bev, hx*.95, hy*.95, hz*.95) if self.L <= 2 else 0
        if b > 0:
            def ring(z, i):
                x, y = hx - i, hy - i
                q = b if i == 0 else b * .4
                return [(-x+q, -y, z), (x-q, -y, z), (x, -y+q, z), (x, y-q, z), (x-q, y, z), (-x+q, y, z), (-x, y-q, z), (-x, -y+q, z)]
            m = self.grid([ring(-hz, b*.8), ring(-hz+b, 0), ring(hz-b, 0), ring(hz, b*.8)], True, True, True)
        else:
            q = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]
            m = self.grid([[(x, y, -hz) for x, y in q], [(x, y, hz) for x, y in q]], True, True, True)
        m = Mesh(m.v, m.f)
        m = m.xform(R) if R is not None else m
        return m.moved(c)

    def plate(self, outline, x0, x1, bev=0.0, to3=None):
        """Extrudierte Kontur. outline: [(a,b)] gegen den Uhrzeigersinn, to3(a,b,x)->(x,y,z)."""
        o = np.asarray(outline, float)
        if area2(o) < 0:
            o = o[::-1]
        lv = [(x0, bev), (x0 + bev, 0), (x1 - bev, 0), (x1, bev)] if bev > 0 and self.L <= 1 else [(x0, 0), (x1, 0)]
        rings = []
        for x, ins in lv:
            p = inset(o, ins) if ins else o
            rings.append([to3(a, b, x) for a, b in p])
        m = self.grid(rings, True, True, True)
        return outward(Mesh(m.v, m.f))

    def torus(self, c, d, R, r, seg=40, sec=10, a0=0, a1=2*math.pi, up=(0, 0, 1)):
        F = frame(d, up)
        full = abs(a1 - a0 - 2*math.pi) < 1e-6
        s = self.n(seg, 6)
        k = self.n(sec, 3)
        t = np.linspace(a0, a1, s + 1)
        t = t[:-1] if full else t
        b = np.arange(k) / k * 2 * math.pi
        rings = [np.asarray(c) + ((R + r*np.cos(b))[:, None] * (math.cos(q)*F[:, 0] + math.sin(q)*F[:, 1]) + (r*np.sin(b))[:, None] * F[:, 2]) for q in t]
        return outward(self.grid(rings, True, not full, not full, loop=full))


def area2(o):
    x, y = o[:, 0], o[:, 1]
    return float((x * np.roll(y, -1) - np.roll(x, -1) * y).sum())


def inset(o, d):
    """Kontur (CCW) um d nach innen versetzen."""
    e = np.roll(o, -1, 0) - o
    n = np.stack([-e[:, 1], e[:, 0]], 1)
    n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12
    m = n + np.roll(n, 1, 0)
    m /= np.maximum((m * m).sum(1)[:, None] / 2, 0.35)
    return o + m * d


def rounded(o, r, k):
    """Ecken einer Kontur mit Radius r und k Segmenten abrunden."""
    o = np.asarray(o, float)
    out = []
    for i in range(len(o)):
        p, a, b = o[i], o[i-1], o[(i+1) % len(o)]
        u, w = a - p, b - p
        lu, lw = np.linalg.norm(u), np.linalg.norm(w)
        q = min(r, lu*.49, lw*.49)
        s, e = p + u/lu*q, p + w/lw*q
        for t in np.linspace(0, 1, k + 1):
            out.append((1-t)**2*s + 2*t*(1-t)*p + t*t*e)
    return np.array(out)


def closed_spline(o, n):
    o = np.asarray(o, float)
    m = len(o)
    out = []
    for q in np.arange(n) / n * m:
        i = int(q)
        t = q - i
        a, b, c, d = o[(i-1) % m], o[i % m], o[(i+1) % m], o[(i+2) % m]
        out.append(.5*((2*b) + (c-a)*t + (2*a-5*b+4*c-d)*t*t + (3*b-a-3*c+d)*t**3))
    return np.array(out)
