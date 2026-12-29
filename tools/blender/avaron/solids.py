"""Grundkoerper fuer harte Teile: Loft, Prisma, Rotationskoerper, Fase, Glaettung nach Winkel."""
import math

import bpy
import bmesh
import numpy as np

from . import materials


def solid(name, verts, faces, mat, bevel=0.0, angle=32, segments=2, subsurf=0, recalc=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in verts], [], faces)
    if recalc:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
    me.materials.append(materials.get(mat))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if subsurf:
        m = o.modifiers.new("s", "SUBSURF")
        m.levels = m.render_levels = subsurf
    if bevel:
        m = o.modifiers.new("b", "BEVEL")
        m.width, m.segments, m.limit_method, m.angle_limit = bevel, segments, "ANGLE", math.radians(angle)
        m.harden_normals = False
    if subsurf or bevel:
        apply(o)
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    o.data.set_sharp_from_angle(angle=math.radians(180 if subsurf else angle + 8))
    return o


def apply(o):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    old = o.data
    o.modifiers.clear()
    o.data = me
    bpy.data.meshes.remove(old)


def loft_data(rings, closed=True, caps=True):
    n, m = len(rings[0]), len(rings)
    v = [p for r in rings for p in r]
    f = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j]
         for i in range(m - 1) for j in range(n if closed else n - 1)]
    if caps and closed:
        f += [list(range(n))[::-1], [(m - 1) * n + j for j in range(n)]]
    return v, f


def loft(name, rings, mat, caps=True, closed=True, **kw):
    v, f = loft_data(rings, closed, caps)
    return solid(name, v, f, mat, **kw)


def prism(name, outline, axis, a, b, mat, **kw):
    """2D-Umriss entlang einer Achse extrudiert. Umriss-Koordinaten in Reihenfolge der uebrigen Achsen."""
    def p(q, h):
        return {"x": (h, q[0], q[1]), "y": (q[0], h, q[1]), "z": (q[0], q[1], h)}[axis]
    return loft(name, [[p(q, h) for q in outline] for h in (a, b)], mat, **kw)


def lathe(name, profile, centre, mat, seg=72, axis="x", closed=False, arc=None, **kw):
    """Profil (Achsposition, Radius) um eine Achse gedreht."""
    c = np.asarray(centre, float)
    full = arc is None
    a0, a1 = (0, 2 * math.pi) if full else arc
    rings = []
    for i in range(seg if full else seg + 1):
        a = a0 + (a1 - a0) * i / seg
        s, co = math.sin(a), math.cos(a)
        ring = []
        for h, r in profile:
            ring.append(c + {"x": (h, s * r, co * r), "y": (s * r, h, co * r), "z": (co * r, s * r, h)}[axis])
        rings.append(ring)
    if full:
        rings.append(rings[0])
    v, f = loft_data(rings, closed=closed, caps=False)
    return solid(name, v, f, mat, **kw)


def tube(name, path, r, mat, seg=10, **kw):
    path = np.asarray(path, float)
    rings, prev = [], None
    for i, p in enumerate(path):
        t = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        up = np.array([0, 0, 1.0]) if prev is None and abs(t[2]) < .9 else (np.array([1.0, 0, 0]) if prev is None else prev)
        u = np.cross(t, up)
        u /= np.linalg.norm(u)
        w = np.cross(u, t)
        prev = w
        rr = r[i] if hasattr(r, "__len__") else r
        rings.append([p + (u * math.cos(a) + w * math.sin(a)) * rr for a in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    return loft(name, rings, mat, **kw)


def box(name, lo, hi, mat, **kw):
    (a, b, c), (d, e, f) = lo, hi
    return prism(name, [(a, b), (d, b), (d, e), (a, e)], "z", c, f, mat, **kw)


def mirror(o, name):
    """Gespiegelte Kopie auf die andere Fahrzeugseite."""
    me = o.data.copy()
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3) * [-1, 1, 1]
    nor = np.empty(len(me.loops) * 3)
    me.corner_normals.foreach_get("vector", nor)
    nor = nor.reshape(-1, 3) * [-1, 1, 1]
    faces = [list(p.vertices)[::-1] for p in me.polygons]
    new = bpy.data.meshes.new(name)
    new.from_pydata([tuple(p) for p in co], [], faces)
    for m in me.materials:
        new.materials.append(m)
    new.polygons.foreach_set("material_index", [p.material_index for p in me.polygons])
    new.polygons.foreach_set("use_smooth", [True] * len(new.polygons))
    ns = []
    for p in me.polygons:
        ns += [tuple(nor[i]) for i in reversed(list(p.loop_indices))]
    new.normals_split_custom_set(ns)
    r = bpy.data.objects.new(name, new)
    bpy.context.scene.collection.objects.link(r)
    return r


def join(name, objs):
    """Fuehrt Objekte zusammen, Materialien und Normalen bleiben."""
    v, f, ns, mi, mats, k = [], [], [], [], [], 0
    for o in objs:
        me = o.data
        mw = np.array(o.matrix_world)
        co = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        v.append(co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3])
        nor = np.empty(len(me.loops) * 3)
        me.corner_normals.foreach_get("vector", nor)
        ns.append(nor.reshape(-1, 3) @ mw[:3, :3].T)
        slot = []
        for m in me.materials:
            if m.name not in mats:
                mats.append(m.name)
            slot.append(mats.index(m.name))
        for p in me.polygons:
            f.append([i + k for i in p.vertices])
            mi.append(slot[p.material_index])
        k += len(me.vertices)
    new = bpy.data.meshes.new(name)
    new.from_pydata([tuple(p) for p in np.vstack(v)], [], f)
    for m in mats:
        new.materials.append(bpy.data.materials[m])
    new.polygons.foreach_set("material_index", mi)
    new.polygons.foreach_set("use_smooth", [True] * len(new.polygons))
    new.normals_split_custom_set([tuple(n) for n in np.vstack(ns)])
    for o in objs:
        me = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        if not me.users:
            bpy.data.meshes.remove(me)
    r = bpy.data.objects.new(name, new)
    bpy.context.scene.collection.objects.link(r)
    return r
