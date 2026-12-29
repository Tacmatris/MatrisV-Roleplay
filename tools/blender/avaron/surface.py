"""Flaechen-Werkzeuge: Splines, Subdivision, Schneiden entlang von Kurven, Spaltmass-Kanten.

Ein Mesh ist hier ein `Surf`: Punkte, glatte Normalen und Flaechen als numpy/Listen. Die Normalen stammen
von der ungeschnittenen Aussenhaut und bleiben beim Schneiden erhalten, deshalb laeuft die Spiegelung
ohne Knick ueber Tuer-, Hauben- und Stossfaengerfugen.
"""
import bpy
import numpy as np


def spline(xs, ys):
    """Monotone kubische Interpolation (PCHIP), ueberschwingt nicht."""
    order = np.argsort(xs)
    x, y = np.asarray(xs, float)[order], np.asarray(ys, float)[order]
    h, d = np.diff(x), np.diff(y) / np.diff(x)
    m = np.zeros(len(x))
    if len(x) == 2:
        m[:] = d[0]
    else:
        for i in range(1, len(x) - 1):
            if d[i - 1] * d[i] > 0:
                w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
                m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
        m[0], m[-1] = d[0], d[-1]

    def f(q):
        q = np.clip(np.asarray(q, float), x[0], x[-1])
        i = np.clip(np.searchsorted(x, q) - 1, 0, len(x) - 2)
        t = (q - x[i]) / h[i]
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * y[i] + (t3 - 2 * t2 + t) * h[i] * m[i]
                + (-2 * t3 + 3 * t2) * y[i + 1] + (t3 - t2) * h[i] * m[i + 1])
    return f


def smoothstep(a, b, v):
    t = np.clip((np.asarray(v, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def bump(v, centre, width):
    return np.exp(-(((np.asarray(v, float) - centre) / width) ** 2))


def curve(points, n=14, closed=True, sharp=()):
    """Catmull-Rom durch 2D-Punkte. Indizes in `sharp` bleiben Ecken."""
    p = np.asarray(points, float)
    k = len(p)
    out = []
    for i in range(k if closed else k - 1):
        a, b = p[i], p[(i + 1) % k]
        prev = p[(i - 1) % k] if (closed or i > 0) else 2 * a - b
        nxt = p[(i + 2) % k] if (closed or i + 2 < k) else 2 * b - a
        scale = np.linalg.norm(b - a)
        ta = (b - a) if i in sharp else (b - prev) * scale / (np.linalg.norm(b - a) + np.linalg.norm(a - prev) + 1e-9)
        tb = (b - a) if (i + 1) % k in sharp else (nxt - a) * scale / (np.linalg.norm(nxt - b) + np.linalg.norm(b - a) + 1e-9)
        for t in np.linspace(0, 1, n, endpoint=False):
            t2, t3 = t * t, t * t * t
            out.append((2 * t3 - 3 * t2 + 1) * a + (t3 - 2 * t2 + t) * ta + (-2 * t3 + 3 * t2) * b + (t3 - t2) * tb)
    if not closed:
        out.append(p[-1])
    return np.array(out)


def rounded(points, r, n=5):
    """Polygon mit verrundeten Ecken. r = Zahl oder Liste je Ecke."""
    p = np.asarray(points, float)
    rs = np.broadcast_to(r, len(p))
    out = []
    for i in range(len(p)):
        a, b, c = p[i - 1], p[i], p[(i + 1) % len(p)]
        u, v = (a - b), (c - b)
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        d = min(rs[i], lu * 0.48, lv * 0.48)
        if d < 1e-5:
            out.append(b)
            continue
        s, e = b + u / lu * d, b + v / lv * d
        for t in np.linspace(0, 1, n + 1):
            out.append((1 - t) ** 2 * s + 2 * t * (1 - t) * b + t * t * e)
    return np.array(out)


def sdf(poly, q):
    """Vorzeichenbehafteter Abstand der Punkte q zum geschlossenen Polygon (innen negativ)."""
    a = np.asarray(poly, float)
    b = np.roll(a, -1, axis=0)
    q = np.asarray(q, float)
    lo, hi = a.min(0) - 0.08, a.max(0) + 0.08
    near = ((q >= lo) & (q <= hi)).all(1)
    if len(q) > 64 and near.sum() < len(q):         # weit weg reicht die Box als Abstand
        out = np.linalg.norm(np.maximum(np.maximum(lo - q, q - hi), 0), axis=1) + 0.08
        if near.any():
            out[near] = sdf(poly, q[near])
        return out
    best = np.full(len(q), 1e9)
    inside = np.zeros(len(q), bool)
    for (ax, ay), (bx, by) in zip(a, b):
        ex, ey = bx - ax, by - ay
        L = ex * ex + ey * ey
        if L < 1e-16:
            continue
        t = np.clip(((q[:, 0] - ax) * ex + (q[:, 1] - ay) * ey) / L, 0, 1)
        dx, dy = q[:, 0] - (ax + t * ex), q[:, 1] - (ay + t * ey)
        best = np.minimum(best, dx * dx + dy * dy)
        cond = (ay > q[:, 1]) != (by > q[:, 1])
        with np.errstate(divide="ignore", invalid="ignore"):
            cross = q[:, 0] < (bx - ax) * (q[:, 1] - ay) / (by - ay) + ax
        inside ^= cond & cross
    d = np.sqrt(best)
    return np.where(inside, -d, d)


class Surf:
    def __init__(self, v, n, f):
        self.v, self.n, self.f = np.asarray(v, float).reshape(-1, 3), np.asarray(n, float).reshape(-1, 3), f

    def copy(self):
        return Surf(self.v.copy(), self.n.copy(), [list(f) for f in self.f])

    def empty(self):
        return not self.f

    def compact(self):
        used = np.zeros(len(self.v), bool)
        for f in self.f:
            used[f] = True
        remap = np.cumsum(used) - 1
        return Surf(self.v[used], self.n[used], [[int(remap[i]) for i in f] for f in self.f])

    def keep(self, field):
        """Behaelt alles, wo field < 0 ist, schneidet Flaechen exakt auf field = 0."""
        field = np.asarray(field, float).copy()
        field[np.abs(field) < 1e-6] = -1e-6
        v, n, faces, cache = [], [], [], {}
        inside = field < 0
        base = len(self.v)

        def cut(i, j):
            key = (i, j) if i < j else (j, i)
            if key not in cache:
                a, b = key
                t = field[a] / (field[a] - field[b])
                v.append(self.v[a] + (self.v[b] - self.v[a]) * t)
                n.append(self.n[a] + (self.n[b] - self.n[a]) * t)
                cache[key] = base + len(v) - 1
            return cache[key]

        for f in self.f:
            flags = [inside[i] for i in f]
            if all(flags):
                faces.append(list(f))
            elif any(flags):
                poly = []
                for k, i in enumerate(f):
                    j = f[(k + 1) % len(f)]
                    if inside[i]:
                        poly.append(i)
                    if inside[i] != inside[j]:
                        poly.append(cut(i, j))
                if len(poly) >= 3:
                    faces.append(poly)
        if not v:
            return Surf(self.v, self.n, faces).compact()
        nn = np.array(n)
        nn /= np.linalg.norm(nn, axis=1)[:, None] + 1e-12
        return Surf(np.vstack([self.v, v]), np.vstack([self.n, nn]), faces).compact()

    def refine(self, marked):
        """Teilt markierte Flaechen (n-Eck -> n Vierecke), Kantenmitten folgen der Kruemmung.

        Nachbarn uebernehmen die neuen Kantenmitten, es entstehen also keine Risse.
        """
        v, n, mids, faces = [], [], {}, []
        base = len(self.v)
        for f, m in zip(self.f, marked):
            if m:
                for k, i in enumerate(f):
                    j = f[(k + 1) % len(f)]
                    key = (i, j) if i < j else (j, i)
                    if key not in mids:
                        a, b = self.v[key[0]], self.v[key[1]]
                        na, nb = self.n[key[0]], self.n[key[1]]
                        c = (a + b) / 2
                        if na @ nb > 0.8 and a[0] + b[0] > 1e-9:
                            c = c - 0.375 * (((c - a) @ na) * na + ((c - b) @ nb) * nb)
                        nn = na + nb
                        mids[key] = base + len(v)
                        v.append(c)
                        n.append(nn / (np.linalg.norm(nn) + 1e-12))
        for f, m in zip(self.f, marked):
            loop = []
            for k, i in enumerate(f):
                j = f[(k + 1) % len(f)]
                loop.append(i)
                e = mids.get((i, j) if i < j else (j, i))
                if e is not None:
                    loop.append(e)
            if not m:
                faces.append(loop)
                continue
            c = base + len(v)
            pts = [mids[(i, f[(k + 1) % len(f)]) if i < f[(k + 1) % len(f)] else (f[(k + 1) % len(f)], i)] for k, i in enumerate(f)]
            v.append(np.mean([v[q - base] for q in pts], axis=0))
            nn = np.mean([n[q - base] for q in pts], axis=0)
            n.append(nn / (np.linalg.norm(nn) + 1e-12))
            for k, i in enumerate(f):
                faces.append([i, pts[k], c, pts[k - 1]])
        if not v:
            return self
        return Surf(np.vstack([self.v, v]), np.vstack([self.n, n]), faces)

    def dense(self, size):
        """Verfeinert, bis keine Flaeche groesser als `size` ist."""
        s = self
        for _ in range(5):
            big = [np.ptp(s.v[f], axis=0).max() > size for f in s.f]
            if not any(big):
                break
            s = s.refine(big)
        return s

    def cut(self, fn, gap=0.0, size=0.009):
        """Schneidet entlang fn(surf) = 0 mit verfeinertem Rand. Ergibt (innen, aussen)."""
        s = self
        field = np.asarray(fn(s), float)
        for _ in range(4):
            marked = [field[f].min() < gap + .001 and field[f].max() > -gap - .001 and np.ptp(s.v[f], axis=0).max() > size for f in s.f]
            if not any(marked):
                break
            s = s.refine(marked)
            field = np.asarray(fn(s), float)
        inner = s.keep(field + gap)
        return inner, (s if gap == 0 else s).keep(gap - field)

    def band(self, fn, lo, hi, size=0.006):
        """Streifen lo < fn < hi, auch wenn er schmaler als eine Flaeche ist."""
        return self.cut(lambda q: fn(q) - hi, 0, size)[0].cut(lambda q: lo - fn(q), 0, size)[0]

    def offset(self, d):
        return Surf(self.v + self.n * d, self.n, self.f)

    def mirrored(self):
        s = np.array([-1.0, 1.0, 1.0])
        return Surf(self.v * s, self.n * s, [f[::-1] for f in self.f])

    def symmetric(self, eps=2e-4):
        """Beide Haelften, an x = 0 verschweisst."""
        self.v[np.abs(self.v[:, 0]) < eps, 0] = 0.0
        self.n[self.v[:, 0] == 0.0, 0] = 0.0
        m, k = self.mirrored(), len(self.v)
        seam = self.v[:, 0] == 0.0
        return Surf(np.vstack([self.v, m.v]), np.vstack([self.n, m.n]),
                    self.f + [[i if seam[i] else i + k for i in f] for f in m.f]).compact()

    def border(self):
        """Randkanten in Umlaufrichtung der Flaechen."""
        edges = {}
        for f in self.f:
            for k, i in enumerate(f):
                j = f[(k + 1) % len(f)]
                edges[(i, j)] = True
        return [e for e in edges if (e[1], e[0]) not in edges]

    def flange(self, depth=0.014, radius=0.0014, where=None, inward=None):
        """Umgeschlagene Blechkante am Rand: kleine Rundung, dann `depth` nach innen."""
        es = [e for e in self.border() if where is None or (where(self.v[e[0]]) and where(self.v[e[1]]))]
        if not es:
            return self
        out = {}
        for i, j in es:
            t = self.v[j] - self.v[i]
            o = np.cross(t, self.n[i] + self.n[j])
            o /= np.linalg.norm(o) + 1e-12
            for k in (i, j):
                out[k] = out.get(k, 0) + o
        v, n, idx = [], [], {}
        for k, o in out.items():
            o = o / (np.linalg.norm(o) + 1e-12)
            nn = self.n[k]
            down = -nn if inward is None else np.asarray(inward, float)
            p1 = self.v[k] + o * radius * 0.7 - nn * radius * 0.3
            p2 = self.v[k] + o * radius - nn * radius
            p3 = p2 + down * depth
            idx[k] = len(self.v) + len(v)
            v += [p1, p2, p3]
            d = o + nn
            n += [d / np.linalg.norm(d), o, o]
        faces = []
        for i, j in es:
            a, b = idx[i], idx[j]
            faces += [[j, i, a, b], [b, a, a + 1, b + 1], [b + 1, a + 1, a + 2, b + 2]]
        return Surf(np.vstack([self.v, v]), np.vstack([self.n, n]), self.f + faces)


def merge(*surfs):
    surfs = [s for s in surfs if s is not None and not s.empty()]
    v, n, f, k = [], [], [], 0
    for s in surfs:
        v.append(s.v)
        n.append(s.n)
        f += [[i + k for i in p] for p in s.f]
        k += len(s.v)
    return Surf(np.vstack(v), np.vstack(n), f)


def vertex_normals(v, f):
    n = np.zeros_like(v)
    for p in f:
        a = np.zeros(3)
        q = v[p]
        for k in range(1, len(p) - 1):
            a += np.cross(q[k] - q[0], q[k + 1] - q[0])
        n[p] += a
    return n / (np.linalg.norm(n, axis=1)[:, None] + 1e-12)


def subdivide(v, f, levels, creases=None):
    """Catmull-Clark ueber den Blender-Modifier. creases = {(i, j): 0..1}."""
    me = bpy.data.meshes.new("cage")
    me.from_pydata([tuple(p) for p in v], [], f)
    if creases:
        att = me.attributes.new("crease_edge", "FLOAT", "EDGE")
        for e in me.edges:
            a, b = e.vertices
            att.data[e.index].value = creases.get((a, b), creases.get((b, a), 0.0))
    o = bpy.data.objects.new("cage", me)
    bpy.context.scene.collection.objects.link(o)
    m = o.modifiers.new("s", "SUBSURF")
    m.levels = m.render_levels = levels
    m.boundary_smooth = "PRESERVE_CORNERS"
    dg = bpy.context.evaluated_depsgraph_get()
    e = o.evaluated_get(dg).to_mesh()
    vv = np.empty(len(e.vertices) * 3)
    e.vertices.foreach_get("co", vv)
    ff = [list(p.vertices) for p in e.polygons]
    bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.meshes.remove(me)
    return vv.reshape(-1, 3), ff


def to_object(name, surf, material, smooth=True, collection=None):
    """Surf als Blender-Objekt mit den gespeicherten Normalen."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in surf.v], [], surf.f)
    me.materials.append(material)
    me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
    if smooth:
        me.normals_split_custom_set_from_vertices([tuple(p) for p in surf.n])
    o = bpy.data.objects.new(name, me)
    (collection or bpy.context.scene.collection).objects.link(o)
    return o
