"""AVARON GT - massstaeblicher Blockout aus dem Konzeptbild (Blender 4.2+).

    blender -b --factory-startup --python tools/blender/avarongt_blockout.py -- --save avarongt_blockout.blend

Ergebnis ist ein Rohling zum Drueberbauen, kein fertiges Modell: Proportionen, Achsen, Teile-Namen,
Materialien, Carbon- und Livery-UVs stimmen, Details und Innenraum fehlen.
"""
import argparse
import math
import os
import sys

import bpy  # vor bmesh, sonst findet das bpy-Modul ausserhalb von Blender bmesh nicht
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import avarongt_rig as rig  # noqa: E402

# Laengsschnitt: y, halbe Breite, z unten, z Schulter, z Deck (Haube / Guertellinie / Heckdeckel)
HULL = [
    (2.34, 0.50, 0.24, 0.42, 0.50), (2.29, 0.66, 0.18, 0.50, 0.60), (2.20, 0.80, 0.15, 0.55, 0.64),
    (2.02, 0.90, 0.14, 0.62, 0.71), (1.84, 0.945, 0.14, 0.68, 0.765), (1.58, 0.975, 0.14, 0.75, 0.835),
    (1.40, 0.98, 0.14, 0.77, 0.86), (1.10, 0.965, 0.14, 0.78, 0.878), (0.845, 0.94, 0.14, 0.79, 0.875),
    (0.74, 0.935, 0.14, 0.79, 0.875), (0.30, 0.92, 0.14, 0.79, 0.880), (-0.15, 0.915, 0.14, 0.79, 0.885),
    (-0.59, 0.92, 0.14, 0.80, 0.892), (-0.95, 0.94, 0.14, 0.82, 0.905), (-1.25, 0.965, 0.14, 0.84, 0.925),
    (-1.50, 0.98, 0.14, 0.845, 0.942), (-1.67, 0.98, 0.16, 0.84, 0.940), (-1.90, 0.965, 0.19, 0.82, 0.895),
    (-2.08, 0.935, 0.21, 0.79, 0.850), (-2.24, 0.88, 0.22, 0.75, 0.812), (-2.32, 0.83, 0.24, 0.60, 0.660),
    (-2.40, 0.76, 0.27, 0.42, 0.470),
]
# Kabine: y, Dachhoehe, halbe Breite oben, halbe Breite unten
CABIN = [
    (0.845, 0.880, 0.62, 0.70), (0.505, 1.015, 0.60, 0.76), (0.165, 1.150, 0.585, 0.79),
    (-0.23, 1.208, 0.580, 0.80), (-0.60, 1.196, 0.580, 0.80), (-0.97, 1.140, 0.575, 0.78),
    (-1.33, 1.045, 0.570, 0.74), (-1.67, 0.950, 0.560, 0.68),
]
MATERIALS = {  # Name im Blockout: (Farbe, Metall, Rauheit) - der Name nennt gleich Shader und Farbslot
    "paint_primary [vehicle_paint3 | Primary]": ((0.42, 0.006, 0.012, 1), 0.55, 0.28),
    "carbon [vehicle_paint4 | Secondary]": ((0.012, 0.012, 0.014, 1), 0.2, 0.35),
    "caliper [vehicle_paint1 | Dashboard]": ((0.72, 0.36, 0.01, 1), 0.1, 0.35),
    "rim [vehicle_paint1 | Wheel]": ((0.015, 0.015, 0.018, 1), 0.7, 0.3),
    "tyre [vehicle_tire]": ((0.010, 0.010, 0.010, 1), 0.0, 0.8),
    "glass [vehicle_vehglass]": ((0.008, 0.010, 0.014, 1), 0.0, 0.05),
    "light_front [vehicle_lightsemissive]": ((0.75, 0.88, 1.0, 1), 0.0, 0.2),
    "light_rear [vehicle_lightsemissive]": ((1.0, 0.02, 0.01, 1), 0.0, 0.2),
    "metal [vehicle_mesh]": ((0.30, 0.30, 0.32, 1), 1.0, 0.3),
}
PAINT, CARBON, CALIPER, RIM, TYRE, GLASS, LIGHT_F, LIGHT_R, METAL = MATERIALS


def material(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    color, metal, rough = MATERIALS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = color
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = color
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if name in (LIGHT_F, LIGHT_R):
        b.inputs["Emission Color"].default_value = color
        b.inputs["Emission Strength"].default_value = 4.0
    return m


def add(name, verts, faces, mat, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.materials.append(material(mat))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def loft(name, rings, mat, smooth=False):
    n = len(rings[0])
    verts = [v for r in rings for v in r]
    faces = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j]
             for i in range(len(rings) - 1) for j in range(n)]
    faces += [list(range(n))[::-1], [(len(rings) - 1) * n + j for j in range(n)]]
    return add(name, verts, faces, mat, smooth)


def prism(name, outline, x0, x1, mat):
    """Umriss in (y, z), extrudiert von x0 nach x1."""
    return loft(name, [[(x, y, z) for y, z in outline] for x in (x0, x1)], mat)


def slab(name, outline, z0, z1, mat):
    """Umriss in (x, y), extrudiert von z0 nach z1."""
    return loft(name, [[(x, y, z) for x, y in outline] for z in (z0, z1)], mat)


def sym(outline):
    return outline + [(-x, y) for x, y in reversed(outline)]


def cylinder(name, centre, r, half_w, mat, inner=0.0, seg=64):
    """Achse = X. Mit inner > 0 als Ring."""
    rings = []
    prof = [(-half_w, r * 0.965), (-half_w * 0.8, r), (half_w * 0.8, r), (half_w, r * 0.965)]
    if inner:
        prof += [(half_w, inner), (-half_w, inner)]
    for i in range(seg):
        a = 2 * math.pi * i / seg
        rings.append([(centre[0] + x, centre[1] + math.sin(a) * rr, centre[2] - math.cos(a) * rr) for x, rr in prof])
    n = len(prof)
    verts = [v for r_ in rings for v in r_]
    loop = range(n) if inner else range(n - 1)
    faces = [[i * n + j, i * n + (j + 1) % n, ((i + 1) % seg) * n + (j + 1) % n, ((i + 1) % seg) * n + j]
             for i in range(seg) for j in loop]
    if not inner:
        faces += [[i * n for i in range(seg)], [i * n + n - 1 for i in range(seg)]]
    return add(name, verts, faces, mat, True)


def subtract(target, cutters):
    for c in cutters:
        mod = target.modifiers.new("cut", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "DIFFERENCE", "EXACT", c
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(target.evaluated_get(dg))
    target.modifiers.clear()
    target.data = me
    for c in cutters:
        bpy.data.objects.remove(c, do_unlink=True)


def split(obj, classify, extra_materials=None):
    """Teilt ein Mesh nach Flaechenmitte in benannte Objekte auf."""
    me, groups = obj.data, {}
    for p in me.polygons:
        groups.setdefault(classify(p.center, p.normal), []).append(p)
    out = []
    for name, polys in groups.items():
        idx, verts, faces = {}, [], []
        for p in polys:
            f = []
            for vi in p.vertices:
                if vi not in idx:
                    idx[vi] = len(verts)
                    verts.append(me.vertices[vi].co.copy())
                f.append(idx[vi])
            faces.append(f)
        new = bpy.data.meshes.new(name)
        new.from_pydata(verts, [], faces)
        new.materials.append(material((extra_materials or {}).get(name, me.materials[0].name)))
        o = bpy.data.objects.new(name, new)
        bpy.context.scene.collection.objects.link(o)
        out.append(o)
    bpy.data.objects.remove(obj, do_unlink=True)
    return out


def hull():
    rings = []
    for y, w, zb, zs, zd in HULL:
        mid = zb + (zs - zb) * 0.45
        half = [(w * 0.90, zb), (w * 0.985, zb + 0.07), (w, mid), (w * 0.985, zs - 0.06), (w * 0.93, zs),
                (w * 0.74, zd - 0.018), (w * 0.38, zd)]
        rings.append([(x, y, z) for x, z in half] + [(-x, y, z) for x, z in reversed(half)])
    body = loft("hull", rings, PAINT)
    cutters = []
    for y, t in ((rig.WHEELBASE_HALF, rig.TRACK_F), (-rig.WHEELBASE_HALF, rig.TRACK_R)):
        for s in (-1, 1):
            cutters.append(cylinder("cut", (s * (t + 0.10), y, rig.TYRE_RADIUS), 0.385, 0.32, PAINT))
    subtract(body, cutters)

    def part(c, n):
        if c.y > 2.02:
            return "bumper_f_mesh"
        if c.y < -2.08:
            return "bumper_r_mesh"
        top = n.z > 0.5 and c.z > 0.6
        if top and c.y > 0.845 and abs(c.x) < 0.76:
            return "bonnet_mesh"
        if top and c.y < -1.67 and abs(c.x) < 0.76:
            return "boot_mesh"
        if -0.59 < c.y < 0.74 and abs(c.x) > 0.7 and abs(n.x) > 0.3 and c.z < 0.86:
            return "door_dside_f_mesh" if c.x < 0 else "door_pside_f_mesh"
        return "bodyshell_mesh"
    return split(body, part)


def cabin():
    rings = []
    for y, zr, wt, wb in CABIN:
        zb = 0.86
        half = [(wb, zb), (wt + (wb - wt) * 0.25, zb + (zr - zb) * 0.80), (wt * 0.92, zr - 0.012), (wt * 0.45, zr)]
        rings.append([(x, y, z) for x, z in half] + [(-x, y, z) for x, z in reversed(half)])
    glass = {n: GLASS for n in ("windscreen_mesh", "windscreen_r_mesh", "window_lf_mesh", "window_rf_mesh",
                                "window_lr_mesh", "window_rr_mesh")}

    def part(c, n):
        if abs(n.x) > 0.6 and -1.33 < c.y < 0.505:
            side = "l" if c.x < 0 else "r"
            return f"window_{side}{'f' if c.y > -0.5 else 'r'}_mesh"
        if n.z > 0.3 and c.y > 0.165:
            return "windscreen_mesh"
        if n.z > 0.3 and c.y < -0.97:
            return "windscreen_r_mesh"
        return "roof_mesh"
    return split(loft("cabin", rings, PAINT), part, glass)


def wheels():
    for name, y, t, w in (("lf", rig.WHEELBASE_HALF, -rig.TRACK_F, 0.265), ("rf", rig.WHEELBASE_HALF, rig.TRACK_F, 0.265),
                          ("lr", -rig.WHEELBASE_HALF, -rig.TRACK_R, 0.305), ("rr", -rig.WHEELBASE_HALF, rig.TRACK_R, 0.305)):
        c, s = (t, y, rig.TYRE_RADIUS), (1 if t > 0 else -1)
        tyre = cylinder(f"wheel_{name}_mesh", c, rig.TYRE_RADIUS, w / 2, TYRE, inner=0.262, seg=96)
        ring = cylinder(f"rim_{name}", c, 0.264, w / 2 - 0.008, RIM, inner=0.240)
        hub = cylinder(f"rimhub_{name}", (t + s * 0.085, y, rig.TYRE_RADIUS), 0.045, 0.025, RIM)
        spokes = []
        for i in range(5):                      # fuenf Doppelspeichen wie im Bild
            for d in (-0.13, 0.13):
                a = 2 * math.pi * i / 5 + d
                hd, od = Vector((0, math.sin(a * 1.0) * 0.03, math.cos(a) * 0.03)), Vector((0, math.sin(a + d) * 0.245, math.cos(a + d) * 0.245))
                side = Vector((0, od.z, -od.y)).normalized() * 0.012
                x0, x1 = t + s * 0.075, t + s * 0.105
                spokes.append(loft("spoke", [[(x0, *(Vector((0, y, c[2])) + p + side)[1:]), (x1, *(Vector((0, y, c[2])) + p + side)[1:]),
                                              (x1, *(Vector((0, y, c[2])) + p - side)[1:]), (x0, *(Vector((0, y, c[2])) + p - side)[1:])]
                                             for p in (hd, od)], RIM))
        join(tyre, [ring, hub] + spokes)
        tyre.data.transform(Matrix.Translation(-Vector(c)))
        tyre.location = c
        cylinder(f"brakedisc_{name}", (t + s * 0.02, y, c[2]), 0.195, 0.016, METAL)
        d = -1 if y > 0 else 1                  # Sattel hinten an der Vorderachse, vorne an der Hinterachse
        arc = [(math.radians(a), r) for r, rng in ((0.205, range(-32, 33, 8)), (0.135, range(32, -33, -8))) for a in rng]
        prism(f"caliper_{name}_mesh", [(y + d * math.cos(a) * r, c[2] + 0.02 + math.sin(a) * r) for a, r in arc],
              t - 0.035, t + 0.055 if s > 0 else t + 0.035, CALIPER)
        if s < 0:                               # nach aussen zeigen lassen
            bpy.data.objects[f"caliper_{name}_mesh"].location.x = -0.02


def join(target, others):
    bm = bmesh.new()
    for o in [target] + others:
        for m in o.data.materials:
            if m.name not in target.data.materials:
                target.data.materials.append(m)
        slot = target.data.materials.find(o.data.materials[0].name)
        start = len(bm.faces)
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        for f in bm.faces[start:]:
            f.material_index = slot
            f.smooth = o is target
    bm.to_mesh(target.data)
    bm.free()
    for o in others:
        bpy.data.objects.remove(o, do_unlink=True)


def aero_parts():
    slab("splitter", sym([(0.0, 2.39), (0.45, 2.38), (0.80, 2.27), (0.94, 2.06), (0.93, 1.92), (0.0, 1.92)]), 0.100, 0.122, CARBON)
    for s, n in ((-1, "l"), (1, "r")):
        prism(f"skirt_{n}", [(1.08, 0.105), (-1.08, 0.110), (-1.08, 0.250), (-0.55, 0.235), (-0.30, 0.160), (1.08, 0.135)],
              s * 0.86, s * 0.955, CARBON)
        slab(f"canard_{n}", [(s * 0.88, 2.10), (s * 0.965, 1.90), (s * 0.90, 1.90)], 0.24, 0.255, CARBON)
    loft("diffuser", [[(s * w, y, z) for s, z in ((1, zb), (1, zt), (-1, zt), (-1, zb))]
                      for y, w, zb, zt in ((-1.95, 0.72, 0.150, 0.20), (-2.25, 0.80, 0.185, 0.36), (-2.42, 0.78, 0.225, 0.40))], CARBON)
    for i, x in enumerate((-0.36, -0.22, 0.22, 0.36)):
        prism(f"diffuser_fin_{i + 1}", [(-1.98, 0.125), (-2.43, 0.145), (-2.43, 0.24), (-1.98, 0.17)], x - 0.006, x + 0.006, CARBON)
    # vier eckige Endrohre
    for i, x in enumerate((-0.663, -0.488, 0.488, 0.663)):
        def ring(w, h, y):
            return [(x + sx * w, y, 0.300 + sz * h) for sx, sz in ((1, .55), (.75, 1), (-.75, 1), (-1, .55), (-1, -.55), (-.75, -1), (.75, -1), (1, -.55))]
        loft(f"exhaust_tip_{i + 1}", [ring(0.076, 0.044, -2.20), ring(0.080, 0.047, -2.46), ring(0.070, 0.037, -2.46), ring(0.066, 0.034, -2.30)], METAL)
    # Fluegelblatt: im Modell flach (0 Grad), Drehachse x durch wing_aero
    py, pz = rig.SPEC["wing_aero"][1][1:]
    prof = [(0.10, 0.000), (0.06, 0.017), (-0.05, 0.024), (-0.20, 0.016), (-0.32, 0.006),
            (-0.32, 0.000), (-0.20, -0.004), (-0.05, -0.008), (0.06, -0.010)]
    loft("wing_blade", [[(x, py + y * k, pz + 0.012 + dz + z * k) for y, z in prof]
                        for x, k, dz in ((-0.94, .80, .018), (-0.50, 1, 0), (0.50, 1, 0), (0.94, .80, .018))], CARBON)
    for s, n in ((-1, "l"), (1, "r")):
        prism(f"wing_pylon_{n}", [(-1.98, 0.86), (-2.17, 0.81), (-2.20, pz - 0.004), (-2.13, pz - 0.004)], s * 0.510, s * 0.528, CARBON)


def lights_and_details():
    def quad(name, pts, mat, depth=0.02):
        c = [Vector(p) for p in pts]
        n = (c[1] - c[0]).cross(c[2] - c[0]).normalized()
        n = n if n.y * c[0].y > 0 else -n
        return loft(name, [[p - n * depth for p in c], [p + n * depth * 0.4 for p in c]], mat)

    for s, n in ((-1, "l"), (1, "r")):
        quad(f"headlight_{n}_mesh", [(s * .50, 2.265, .585), (s * .60, 2.255, .635), (s * .86, 2.045, .700), (s * .875, 2.045, .610)], LIGHT_F, .03)
        quad(f"extralight_{n}_front", [(s * .56, 2.300, .350), (s * .57, 2.300, .385), (s * .83, 2.205, .415), (s * .83, 2.205, .390)], LIGHT_F, .03)
        quad(f"taillight_{n}_mesh", [(s * .34, -2.275, .745), (s * .50, -2.262, .800), (s * .85, -2.215, .800), (s * .86, -2.262, .690)], LIGHT_R, .03)
        slab(f"mirror_{n}", [(s * .93, .50), (s * 1.06, .46), (s * 1.05, .36), (s * .93, .38)], .885, .965, CARBON)
        slab(f"mirror_arm_{n}", [(s * .80, .46), (s * .95, .46), (s * .95, .41), (s * .80, .41)], .865, .890, CARBON)
        quad(f"hood_vent_{n}", [(s * .29, 1.23, .884), (s * .38, 1.17, .880), (s * .42, 1.03, .878), (s * .35, 1.05, .884)], CARBON, .006)
    quad("brakelight_m_mesh", [(-.028, -2.435, .25), (.028, -2.435, .25), (.028, -2.435, .40), (-.028, -2.435, .40)], LIGHT_R, .01)
    quad("grille", [(-.52, 2.335, .440), (-.36, 2.362, .305), (.36, 2.362, .305), (.52, 2.335, .440), (.40, 2.330, .520), (-.40, 2.330, .520)], CARBON, .02)
    quad("grille_lower", [(-.42, 2.350, .260), (-.60, 2.330, .150), (.60, 2.330, .150), (.42, 2.350, .260)], CARBON, .03)
    quad("plate", [(-.26, -2.392, .53), (.26, -2.392, .53), (.26, -2.345, .64), (-.26, -2.345, .64)], GLASS, .015)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hull()
    cabin()
    wheels()
    aero_parts()
    lights_and_details()
    bpy.context.view_layer.update()
    objs = rig.meshes()
    rig.carbon_uv([o for o in objs if CARBON in o.data.materials])
    painted = [o for o in objs if PAINT in o.data.materials]
    rig.carbon_uv(painted, tile=1.0)       # UVMap 0 am Lack: Dirt-/Detailkanal
    rig.livery_uv(painted)
    return rig.run(fix=True, armature=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--save", help="Zieldatei .blend")
    args = ap.parse_args(argv)
    result = build()
    if args.save:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.save), compress=True)
    if bpy.app.background and result.errors:
        sys.exit(1)
