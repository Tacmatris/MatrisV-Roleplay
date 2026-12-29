"""Zuordnung Material -> Textur/Shader und endgueltige UVs je Bauteil."""
import numpy as np
import tex
from bike import REAR_Y, GROUND

#         Shader-Schluessel
SHADER = {"livery": "livery", "paint": "paint", "paint2": "paint2", "alu": "alu", "plastic": "rubber", "rubber": "rubber", "seat": "seat",
          "tyre": "tyre", "rim": "rim", "light": "light", "dial": "dial", "decal": "decal", "plate": "plate", "carbon": "carbon",
          "frame": "frame", "glass": "glass", "quilt": "quilt", "sticker": "sticker", "heat": "heat", "strap": "rubber"}
for _k in tex.PALETTE:
    SHADER[_k] = "detail"

TILE = {"alu": 1.6, "rubber": 2.0, "seat": 2.4, "carbon": 5.0}     # Faktor auf 5 Kacheln/m


# Raeder zeichnet das Spiel mit eigener Radmatrix, die nur vehicle_tire kennt: Alles am Rad braucht diesen Shader.
WHEEL = {"tyre": "tyre", "rim": "rim", "detail": "wheel_detail", "alu": "wheel_alu", "rubber": "wheel_detail"}


def shader(p):
    """Shader-Schluessel eines Bauteils."""
    if p.bone == "wheel":
        return WHEEL[SHADER[p.mat]]
    return SHADER[p.mat]


def cell(mat):
    i = tex.PALETTE[mat][0]
    return (i % 4)/4, (i//4)/8


def final_uv(p):
    """uv0 je Face-Ecke als Liste von Listen."""
    m = p.mesh
    if p.mat == "livery" and p.tag == "tank":
        out = []
        for f in m.f:
            q = m.v[list(f)]
            cx = q[:, 0].mean()
            out.append([tex.livery_uv(p.tag, cx if abs(cx) > 1e-6 else 1.0, a[1] - REAR_Y, a[2] - GROUND) for a in q])
        return out
    if p.mat == "decal":
        x0, y0, x1, y1 = tex.DECAL_UV[p.tag]
        if p.tag in tex.MESH_UV:
            return [[((x0 + u*(x1-x0))/512, (y0 + v*(y1-y0))/512) for u, v in f] for f in m.uv]
        k = {"s51": (0, -1), "ifa": (0, 1)}[p.tag]
        a = m.v[:, k[0]]*k[1]
        u = (a - a.min())/(np.ptp(a) + 1e-9)
        w = (m.v[:, 2].max() - m.v[:, 2])/(np.ptp(m.v[:, 2]) + 1e-9)
        U, V = (x0 + u*(x1-x0))/512, (y0 + w*(y1-y0))/512
        return [[(U[i], V[i]) for i in f] for f in m.f]
    if p.mat == "sticker":
        x0, y0, x1, y1 = tex.STICKER_UV[p.tag]
        return [[((x0 + 2 + u*(x1-x0-4))/1024, (y0 + 2 + v*(y1-y0-4))/1024) for u, v in f] for f in m.uv]
    if p.mat == "heat":             # Verlauf entlang des Kruemmers
        hi = max(c[1] for f in m.uv for c in f)
        return [[(min(.995, v/hi), u*.2) for u, v in f] for f in m.uv]
    if p.mat in tex.PALETTE:
        cx, cy = cell(p.mat)
        allv = np.array([c for f in m.uv for c in f])
        lo, r = allv.min(0), np.ptp(allv, 0) + 1e-9
        return [[(cx + .25*(.2 + .6*(u - lo[0])/r[0]), cy + .125*(.2 + .6*(v - lo[1])/r[1])) for u, v in f] for f in m.uv]
    if p.mat in TILE or SHADER[p.mat] in TILE:
        t = TILE.get(p.mat) or TILE[SHADER[p.mat]]
        return [[(u*t, v*t) for u, v in f] for f in m.uv]
    return m.uv
