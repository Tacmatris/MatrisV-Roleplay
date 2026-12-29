"""Kleine Mesh-Bibliothek (numpy). Einheiten: Meter. +Y vorne, +X rechts, +Z oben."""
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator

Q = 1.0  # globale Aufloesung (LOD)


def seg(n, lo=3):
    return max(lo, int(round(n * Q)))


class Part:
    def __init__(s, name, V, F, mat, bone='chassis', uv=None, cell=None, crease=40, light=0, lod=3, target=None):
        s.name, s.V, s.F = name, np.asarray(V, float).reshape(-1, 3), np.asarray(F, int).reshape(-1, 3)
        s.mat, s.bone, s.uv, s.cell, s.crease, s.light, s.lod, s.target = mat, bone, uv, cell, crease, light, lod, target

    def copy(s, **k):
        p = Part(s.name, s.V.copy(), s.F.copy(), s.mat, s.bone, None if s.uv is None else s.uv.copy(), s.cell, s.crease, s.light, s.lod, s.target)
        for a, b in k.items():
            setattr(p, a, b)
        return p

    def move(s, d):
        s.V = s.V + np.asarray(d, float)
        return s

    def xform(s, M):
        M = np.asarray(M, float)
        s.V = s.V @ M[:3, :3].T + (M[:3, 3] if M.shape[1] > 3 else 0)
        if np.linalg.det(M[:3, :3]) < 0:
            s.F = s.F[:, ::-1]
        return s

    def mirror(s, **k):
        p = s.copy(**k)
        p.V[:, 0] *= -1
        p.F = p.F[:, ::-1]
        return p


def spline(pts, n, closed=False, kind='cubic', t=None):
    """Kurve durch pts, n Punkte, nach Bogenlaenge verteilt."""
    p = np.asarray(pts, float)
    if closed:
        p = np.vstack([p, p[:1]])
    d = np.r_[0, np.cumsum(np.sqrt(np.linalg.norm(np.diff(p, axis=0), axis=1)) if kind == 'cubic' else np.linalg.norm(np.diff(p, axis=0), axis=1))]
    if kind == 'linear' or len(p) < 3:
        f = lambda u: np.stack([np.interp(u, d, p[:, k]) for k in range(p.shape[1])], 1)
    elif kind == 'pchip':
        f = PchipInterpolator(d, p)
    else:
        f = CubicSpline(d, p, bc_type='periodic' if closed else 'natural')
    fine = np.linspace(0, d[-1], 600)
    P = f(fine)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    if t is None:
        t = np.linspace(0, 1, n + (1 if closed else 0))
        if closed:
            t = t[:-1]
    return f(np.interp(np.asarray(t) * L[-1], L, fine))


def pc(x, y):
    """monotone Interpolation; x wird sortiert"""
    x, y = np.asarray(x, float), np.asarray(y, float)
    o = np.argsort(x)
    f = PchipInterpolator(x[o], y[o])
    return lambda v: f(np.clip(v, x.min(), x.max()))


def grid_faces(n, m, cu=False, cv=False, off=0):
    i = np.arange(n if cu else n - 1)
    j = np.arange(m if cv else m - 1)
    I, J = np.meshgrid(i, j, indexing='ij')
    a = I * m + J
    b = ((I + 1) % n) * m + J
    c = ((I + 1) % n) * m + (J + 1) % m
    d = I * m + (J + 1) % m
    f = np.stack([a, b, c, a, c, d], -1).reshape(-1, 3)
    return f + off


def grid_uv(n, m, su=1., sv=1.):
    U, V = np.meshgrid(np.linspace(0, su, n), np.linspace(0, sv, m), indexing='ij')
    return np.stack([U, V], -1).reshape(-1, 2)


def grid_normals(P):
    du = np.gradient(P, axis=0)
    dv = np.gradient(P, axis=1)
    N = np.cross(du, dv)
    L = np.linalg.norm(N, axis=-1, keepdims=True)
    bad = L[..., 0] < 1e-12
    N = N / np.maximum(L, 1e-12)
    if bad.any():
        N[bad] = 0
    return N


def grid(name, P, mat, flip=False, cu=False, cv=False, uv=None, **k):
    n, m = P.shape[:2]
    F = grid_faces(n, m, cu, cv)
    if flip:
        F = F[:, ::-1]
    return Part(name, P.reshape(-1, 3), F, mat, uv=uv if uv is not None else None, **k)


def sheet(name, P, mat, th=.003, flip=False, back=None, back_cell=None, **k):
    """Blech: Aussenflaeche P, Innenflaeche nach innen versetzt, Rand geschlossen. -> Liste Parts"""
    n, m = P.shape[:2]
    N = grid_normals(P) * (-1 if flip else 1)   # aussen
    B = P - N * th
    F = grid_faces(n, m)
    if flip:
        F = F[:, ::-1]
    idx = np.arange(n * m).reshape(n, m)
    loop = np.r_[idx[:, 0], idx[-1, 1:], idx[-2::-1, -1], idx[0, -2:0:-1]]
    a, b = loop, np.roll(loop, -1)
    # Kante leicht gerundet: Mittelring nach aussen
    V = np.vstack([P.reshape(-1, 3)[loop], B.reshape(-1, 3)[loop]])
    L = len(loop)
    i = np.arange(L)
    j = (i + 1) % L
    R = np.vstack([np.stack([i, i + L, j + L], 1), np.stack([i, j + L, j], 1)])
    if flip:
        R = R[:, ::-1]
    front = Part(name, np.vstack([P.reshape(-1, 3), V]), np.vstack([F, R + n * m]), mat, **k)
    bk = dict(k)
    if back is not None:
        bk['cell'] = back_cell
    rear = Part(name + '_in', B.reshape(-1, 3), F[:, ::-1], back or mat, **bk)
    return [front, rear]


def frames(path, closed=False, up=None):
    p = np.asarray(path, float)
    if closed:
        T = np.roll(p, -1, 0) - np.roll(p, 1, 0)
    else:
        T = np.gradient(p, axis=0)
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-12)
    a = np.array([0, 0, 1.]) if up is None else np.asarray(up, float)
    if abs(T[0] @ a) > .95 and up is None:
        a = np.array([1., 0, 0])
    A = []
    n = a - T[0] * (a @ T[0])
    n /= np.linalg.norm(n)
    for t in T:
        n = n - t * (n @ t)
        n /= np.linalg.norm(n)
        A.append(n)
    A = np.array(A)
    return T, A, np.cross(T, A)


def tube(name, path, r, mat, n=12, caps=True, closed=False, up=None, ry=None, prof=None, uvs=(1, 1), **k):
    """Rohr entlang path. r skalar/Array; ry optional zweite Halbachse; prof optional Profil (k,2) normiert"""
    path = np.asarray(path, float)
    T, A, B = frames(path, closed, up)
    m = len(path)
    r = np.broadcast_to(np.asarray(r, float), (m,))
    ry_ = r if ry is None else np.broadcast_to(np.asarray(ry, float), (m,))
    if prof is None:
        n = seg(n, 3)
        w = np.linspace(0, 2 * np.pi, n, endpoint=False)
        prof = np.stack([np.cos(w), np.sin(w)], 1)
    n = len(prof)
    P = path[:, None] + A[:, None] * (prof[None, :, 0:1] * r[:, None, None]) + B[:, None] * (prof[None, :, 1:2] * ry_[:, None, None])
    F = grid_faces(m, n, closed, True)[:, ::-1]
    V = P.reshape(-1, 3)
    U = np.stack(np.meshgrid(np.linspace(0, uvs[0], m), np.arange(n) / n * uvs[1], indexing='ij'), -1).reshape(-1, 2)
    if caps and not closed:
        for e, fl in ((0, False), (m - 1, True)):
            c = len(V)
            V = np.vstack([V, path[e:e + 1], P[e]])
            U = np.vstack([U, [[0, 0]], np.zeros((n, 2))])
            i = np.arange(n)
            f = np.stack([np.full(n, c), c + 1 + i, c + 1 + (i + 1) % n], 1)
            F = np.vstack([F, f[:, ::-1] if not fl else f])
    p = Part(name, V, F, mat, uv=U, **k)
    return fix_out(p) if not closed else p


def fix_out(p):
    """Geschlossenen Koerper nach aussen orientieren (Volumenvorzeichen)."""
    a, b, c = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    o = p.V.mean(0)
    if np.einsum('ij,ij->i', a - o, np.cross(b - o, c - o)).sum() < 0:
        p.F = p.F[:, ::-1]
    return p


def axis_frame(d, up=(0, 0, 1)):
    d = np.asarray(d, float)
    d /= np.linalg.norm(d)
    u = np.asarray(up, float)
    if abs(u @ d) > .97:
        u = np.array([0, 1., 0])
    x = np.cross(u, d)
    x /= np.linalg.norm(x)
    return np.stack([x, np.cross(d, x), d], 1)   # Spalten: x, y, Achse


def revolve(name, prof, mat, c=(0, 0, 0), d=(0, 0, 1), n=24, up=(0, 0, 1), uvs=(1, 1), sx=1, sy=1, orient=True, **k):
    """prof: Liste (radius, hoehe)"""
    pr = np.asarray(prof, float)
    n = seg(n, 5)
    w = np.linspace(0, 2 * np.pi, n + 1)
    R = axis_frame(d, up)
    P = np.stack([pr[:, None, 0] * np.cos(w) * sx, pr[:, None, 0] * np.sin(w) * sy, np.repeat(pr[:, 1:2], n + 1, 1)], -1)
    V = P.reshape(-1, 3) @ R.T + np.asarray(c, float)
    F = grid_faces(len(pr), n + 1)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pr, axis=0), axis=1))]
    U = np.stack(np.meshgrid(L / max(L[-1], 1e-9) * uvs[1], w / (2 * np.pi) * uvs[0], indexing='ij'), -1).reshape(-1, 2)[:, ::-1]
    p = Part(name, V, F, mat, uv=U, **k)
    a, b, cc = p.V[F[:, 0]], p.V[F[:, 1]], p.V[F[:, 2]]
    p.F = F[np.linalg.norm(np.cross(b - a, cc - a), axis=1) > 1e-14]
    return fix_out(p) if orient else p


def disc_uv(p, c, d, r, up=(0, 0, 1)):
    R = axis_frame(d, up)
    q = (p.V - np.asarray(c)) @ R
    p.uv = np.stack([.5 + q[:, 0] / (2 * r), .5 - q[:, 1] / (2 * r)], 1)
    return p


def superellipse(n, a, b, e=4.):
    w = np.linspace(0, 2 * np.pi, n, endpoint=False)
    c, s = np.cos(w), np.sin(w)
    return np.stack([a * np.sign(c) * np.abs(c) ** (2 / e), b * np.sign(s) * np.abs(s) ** (2 / e)], 1)


def loft(name, rings, mat, caps=True, uvs=(1, 1), **k):
    """rings (m,n,3) geschlossene Querschnitte"""
    P = np.asarray(rings, float)
    m, n = P.shape[:2]
    V = P.reshape(-1, 3)
    F = grid_faces(m, n, False, True)
    U = np.stack(np.meshgrid(np.linspace(0, uvs[0], m), np.arange(n) / n * uvs[1], indexing='ij'), -1).reshape(-1, 2)
    if caps:
        for e, fl in ((0, True), (m - 1, False)):
            c = len(V)
            V = np.vstack([V, P[e].mean(0)[None], P[e]])
            U = np.vstack([U, np.zeros((n + 1, 2))])
            i = np.arange(n)
            f = np.stack([np.full(n, c), c + 1 + i, c + 1 + (i + 1) % n], 1)
            F = np.vstack([F, f if fl else f[:, ::-1]])
    return fix_out(Part(name, V, F, mat, uv=U, **k))


def extrude(name, poly, depth, mat, c=(0, 0, 0), d=(0, 0, 1), up=(0, 0, 1), bevel=.0, **k):
    """konvexes/sternfoermiges Polygon (k,2) entlang d extrudieren, mit Fase"""
    poly = np.asarray(poly, float)
    R = axis_frame(d, up)
    cen = poly.mean(0)
    def ring(z, ins):
        q = cen + (poly - cen) * (1 - ins / np.maximum(np.linalg.norm(poly - cen, axis=1, keepdims=True), 1e-9))
        return np.c_[q, np.full(len(q), z)] @ R.T + np.asarray(c, float)
    h = depth / 2
    rs = [ring(-h, bevel), ring(-h + bevel, 0), ring(h - bevel, 0), ring(h, bevel)] if bevel > 0 else [ring(-h, 0), ring(h, 0)]
    return loft(name, rs, mat, **k)


def box(name, c, s, mat, bevel=.0015, d=(0, 0, 1), up=(0, 1, 0), **k):
    s = np.asarray(s, float) / 2
    return extrude(name, [(-s[0], -s[1]), (s[0], -s[1]), (s[0], s[1]), (-s[0], s[1])], s[2] * 2, mat, c, d, up, bevel, **k)


def bolt(name, c, d, r=.008, h=.005, mat='chrome', cell=None, washer=True, hexa=True, bone='chassis', lod=1):
    out = []
    if washer:
        out.append(revolve(name + '_w', [(0, 0), (r * 1.25, 0), (r * 1.25, .0012), (0, .0012)], mat, c, d, 16, cell=cell, bone=bone, lod=lod))
    c2 = np.asarray(c, float) + np.asarray(d, float) / np.linalg.norm(d) * .0012
    if hexa:
        w = np.arange(6) * np.pi / 3
        poly = np.stack([np.cos(w), np.sin(w)], 1) * r
        out.append(extrude(name, poly, h, mat, c2 + np.asarray(d) / np.linalg.norm(d) * h / 2, d, bevel=r * .12, cell=cell, bone=bone, lod=lod))
    else:
        out.append(revolve(name, [(0, 0), (r, 0), (r, h * .5), (r * .8, h * .85), (r * .35, h), (r * .35, h * .5), (0, h * .5)], mat, c2, d, 16, cell=cell, bone=bone, lod=lod))
    return out


def corner_normals(V, F, crease):
    """Eck-Normalen mit Knickwinkel, flaechen-gewichtet"""
    key = np.round(V / 2e-5).astype(np.int64)
    _, w = np.unique(key, axis=0, return_inverse=True)
    w = w.ravel()
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    fn = np.cross(b - a, c - a)
    ar = np.linalg.norm(fn, axis=1)
    fu = fn / np.maximum(ar, 1e-20)[:, None]
    corner_v = w[F].ravel()
    face = np.repeat(np.arange(len(F)), 3)
    o = np.argsort(corner_v, kind='stable')
    cv, cf = corner_v[o], face[o]
    st = np.r_[0, np.flatnonzero(np.diff(cv)) + 1, len(cv)]
    out = np.empty((len(F) * 3, 3))
    cosc = np.cos(np.radians(crease))
    for s, e in zip(st[:-1], st[1:]):
        fs = cf[s:e]
        U = fu[fs]
        M = (U @ U.T) >= cosc
        N = M @ fn[fs]
        L = np.linalg.norm(N, axis=1, keepdims=True)
        out[o[s:e]] = np.where(L > 1e-20, N / np.maximum(L, 1e-20), U)
    return out.reshape(-1, 3, 3)
