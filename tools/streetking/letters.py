"""Echte 3D-Buchstaben fuer Praegungen und Gussschriften."""
import functools
import numpy as np
import bpy
from geom import Mesh

HEAVY = "/usr/share/fonts/opentype/inter/Inter-Black.otf"
BOLD = "/usr/share/fonts/opentype/inter/Inter-Bold.otf"
WORD = "s\u0131mson"        # Simson-Schriftzug: i ohne Punkt


@functools.lru_cache(None)
def raw(txt, font, res):
    c = bpy.data.curves.new("t", "FONT")
    c.body, c.font, c.extrude, c.resolution_u, c.size = txt, bpy.data.fonts.load(font, check_existing=True), .5, res, 1
    o = bpy.data.objects.new("t", c)
    m = bpy.data.meshes.new_from_object(o)
    v = np.array([q.co for q in m.vertices])
    f = [tuple(p.vertices) for p in m.polygons]
    bpy.data.objects.remove(o)
    bpy.data.meshes.remove(m)
    lo, hi = v.min(0), v.max(0)
    v[:, :2] -= (lo[:2] + hi[:2])/2
    return v/np.array([1, hi[1]-lo[1], 1]), f, (hi[0]-lo[0])/(hi[1]-lo[1]), hi[1]-lo[1]


def text(txt, h, fn, w=None, depth=.001, font=HEAVY, res=3):
    """Zentrierter Text der Hoehe h (Breite w erzwingbar); fn(a, b, z) bildet Textebene und Tiefe 0..depth in den Raum ab."""
    v, f, asp, k = raw(txt, font, res)
    x = v[:, 0]/k*h
    if w:
        x = x*w/(asp*h)
    q = [np.asarray(fn(a, b*h, (z + .5)*depth)) for a, b, z in zip(x, v[:, 1], v[:, 2])]
    o, e = np.asarray(fn(0, 0, 0)), 1e-4
    det = np.linalg.det([np.asarray(fn(*d)) - o for d in ((e, 0, 0), (0, e, 0), (0, 0, e))])
    m = Mesh(np.array(q), f)
    return m if det > 0 else m.flipped()


def arc_text(txt, h, R, a0, step, place, **k):
    """Buchstaben einzeln auf einem Kreis; place(x, y, z) bildet die Kreisebene in den Raum ab. Winkel in rad, im Uhrzeigersinn, 0 = oben."""
    out = []
    for i, c in enumerate(txt):
        if c == " ":
            continue
        t = a0 + step*(i - (len(txt)-1)/2)
        s, co = np.sin(t), np.cos(t)
        out.append(text(c, h, lambda a, b, z, s=s, co=co: place((R+b)*s + a*co, (R+b)*co - a*s, z), **k))
    return out
