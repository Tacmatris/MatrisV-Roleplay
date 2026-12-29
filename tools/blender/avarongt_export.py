"""Baut aus den Detailstufen die Sollumz-Szene und schreibt CodeWalker-XML fuer alle Spieldateien.

  python avarongt_export.py <lod-ordner> <xml-ordner> [car|mods|wing]
Braucht Sollumz ab 2.9. Danach macht tools/build/stream.sh daraus .yft/.ydr/.ytd/.ytyp.
"""
import math
import os
import sys
from pathlib import Path

import bpy
import addon_utils  # erst nach bpy vorhanden
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import avarongt_rig as rig  # noqa: E402
from avaron.materials import SPEC as LOOK  # noqa: E402

NAME = "avarongt"
O = np.array([0, 0, rig.EXPORT_ORIGIN_Z])
STAGE = {"vh": "VERYHIGH", "h": "HIGH", "m": "MEDIUM", "l": "LOW", "vl": "VERYLOW"}
LIGHT = {"headlight_l": 1, "headlight_r": 2, "taillight_l": 3, "taillight_r": 4, "indicator_lf": 5, "indicator_rf": 6, "indicator_lr": 7, "indicator_rr": 8,
         "brakelight_l": 9, "brakelight_r": 10, "brakelight_m": 11, "reversinglight_l": 12, "reversinglight_r": 13,
         "extralight_1": 14, "extralight_2": 15}
LAMPS = {"led", "beam", "led_red", "led_amber"}
MASS = {"door_dside_f": 42, "door_pside_f": 42, "bonnet": 28, "boot": 22, "bumper_f": 30, "bumper_r": 30, "windscreen": 8, "windscreen_r": 5,
        "window_lf": 2, "window_rf": 2, "window_lr": 2, "window_rr": 2, "chassis_lowlod": 1580, "chassis_dummy": 2900}
GLASS_COL = {"windscreen": 121, "windscreen_r": 122, "window_lf": 120, "window_rf": 120, "window_lr": 120, "window_rr": 120}
GLOSS = {"rubber": f"{NAME}_matt", "plastic": f"{NAME}_matt", "carbon": f"{NAME}_carbon_s", "gloss": f"{NAME}_gloss_s", "rim": f"{NAME}_rim_s",
         "steel": f"{NAME}_metal_s", "chrome": f"{NAME}_chrome_s"}       # wie stark eine Oberflaeche spiegelt
LIMITS = {"door_dside_f": ("z", -68, 0), "door_pside_f": ("z", 0, 68), "bonnet": ("x", 0, 52), "boot": ("x", -55, 0)}


def sollumz():
    for n in ("sollumz", "bl_ext.blender_org.sollumz", "bl_ext.user_default.sollumz", "bl_ext.system.sollumz"):
        try:
            if addon_utils.enable(n, default_set=True) and hasattr(bpy.types.Object, "sollum_type"):
                return __import__(n, fromlist=["x"])
        except Exception as e:                                   # naechsten Installationsort probieren
            print("Sollumz nicht unter", n, "-", e)
    raise SystemExit("Sollumz nicht gefunden (Blender-Erweiterung installieren, Version 2.9 oder neuer)")


SZ = None


def sz(path):
    import importlib
    return importlib.import_module(f"{SZ.__name__}.{path}")


# ------------------------------------------------------------------ Material
def shader_for(look, bone):
    """(Schluessel, Shader, Farbslot, {Sampler: Textur}, {Parameter: Werte})"""
    _, _, _, _, shader, slot, tex = LOOK[look]
    dirt, spec, flat = "vehicle_genericmud_car", "vehicle_generic_smallspecmap", f"{NAME}_flat_n"
    if bone.startswith("wheel_"):
        t = {"tyre": (f"{NAME}_tyre", f"{NAME}_tyre_n", "vehicle_generic_tyrewall_spec")}.get(look, (f"{NAME}_white" if look == "rim" else tex, flat, GLOSS.get(look, spec)))
        return look + ".rad", "vehicle_tire", 4 if look == "rim" else 5, {"DiffuseSampler": t[0], "BumpSampler": t[1], "SpecSampler": t[2], "DirtSampler": dirt}, {}
    if look in LAMPS:
        if bone in LIGHT:
            return look, "vehicle_lightsemissive", None, {"DiffuseSampler": tex, "SpecSampler": spec, "DirtSampler": dirt}, {}
        return look + ".dash", "vehicle_dash_emissive", None, {"DiffuseSampler": tex, "SpecSampler": spec}, {}
    if look in ("screen", "media"):
        return look, "vehicle_dash_emissive", None, {"DiffuseSampler": tex, "SpecSampler": spec}, {}
    if look == "plate":                                          # Hintergrund, Schrift und Zeichen setzt das Spiel zur Laufzeit
        return look, shader, None, {"PlateBgSampler": "plate01", "PlateBgBumpSampler": "plate01_n", "FontSampler": "vehicle_generic_plate_font",
                                    "FontNormalSampler": "vehicle_generic_plate_font_n", "DirtSampler": dirt}, {}
    if look == "paint":
        return look, "vehicle_paint3", 1, {"DiffuseSampler": f"{NAME}_white", "DiffuseSampler2": f"{NAME}_sign_1", "SpecSampler": spec, "DirtSampler": dirt}, {}
    if shader == "vehicle_paint1":
        return look, shader, slot, {"DiffuseSampler": f"{NAME}_white", "SpecSampler": spec, "DirtSampler": dirt}, {}
    if look == "glass":
        return look, "vehicle_vehglass", None, {"DiffuseSampler": "vehicle_generic_glasswindows2", "SpecSampler": spec, "DirtSampler": "vehicle_generic_glassdirt"}, {}
    if look == "glass.in":
        return look, "vehicle_vehglass_inner", None, {"DiffuseSampler": "vehicle_generic_glasswindows2", "SpecSampler": spec, "DirtSampler": dirt}, {}
    if look in ("lens", "lens_red"):
        return look, "vehicle_badges", None, {"DiffuseSampler": tex, "BumpSampler": flat, "SpecSampler": spec}, {}
    if shader == "vehicle_interior2":
        if look.startswith("leather"):
            return look, "vehicle_interior", 5, {"DiffuseSampler": tex, "BumpSampler": f"{NAME}_leather_n", "SpecSampler": f"{NAME}_matt"}, {}
        return look, shader, 5, {"DiffuseSampler": tex, "SpecSampler": f"{NAME}_matt"}, {}
    bump = f"{NAME}_carbon_n" if look == "carbon" else flat
    rough = GLOSS.get(look, spec)
    return look, "vehicle_mesh", 5, {"DiffuseSampler": tex, "BumpSampler": bump, "SpecSampler": rough, "DirtSampler": dirt}, {}


def image(name):
    img = bpy.data.images.get(name)
    if not img:
        img = bpy.data.images.new(name, 4, 4)
        img.use_fake_user = True
    return img


def set_textures(m, tex):
    for n in m.node_tree.nodes:
        if n.bl_idname == "ShaderNodeTexImage" and n.name in tex:
            n.image = image(tex[n.name])
            n.texture_properties.embedded = False
    missing = set(tex) - {n.name for n in m.node_tree.nodes if n.bl_idname == "ShaderNodeTexImage"}
    if missing:
        raise SystemExit(f"{m.name}: Sampler {missing} gibt es im Shader nicht")


def set_param(m, name, values):
    n = m.node_tree.nodes[name]
    for i, v in enumerate(values):
        n.set(i, v)


def gta_material(look, bone):
    key, shader, slot, tex, par = shader_for(look, bone)
    m = bpy.data.materials.get("gta." + key)
    if m:
        return m
    m = sz("ydr.gta5.shader_materials").create_shader(shader + ".sps")
    m.name = "gta." + key
    set_textures(m, tex)
    if slot is not None:
        set_param(m, "matDiffuseColor", (2.0, float(slot), float(slot)))
    for k, v in par.items():
        set_param(m, k, v)
    return m


LOOK["glass.in"] = (*LOOK["glass"][:4], "vehicle_vehglass_inner", 0, LOOK["glass"][6])


# ------------------------------------------------------------------ Geometrie
def arrays(o):
    """Dreiecke eines Objekts als Felder: Ecken, Normalen, UVs, Farben, Materialnamen."""
    me = o.data
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    tl, tv, tm = np.empty(nt * 3, int), np.empty(nt * 3, int), np.empty(nt, int)
    me.loop_triangles.foreach_get("loops", tl)
    me.loop_triangles.foreach_get("vertices", tv)
    me.loop_triangles.foreach_get("material_index", tm)
    get = lambda col, attr, k, n, t=np.float32: (lambda a: (col.foreach_get(attr, a), a.reshape(-1, k))[1])(np.empty(n * k, t))
    co = get(me.vertices, "co", 3, len(me.vertices)).astype(float)
    nor = get(me.corner_normals, "vector", 3, len(me.loops)).astype(float)
    uvs = [get(me.uv_layers[n].data, "uv", 2, len(me.loops)) if n in me.uv_layers else np.zeros((len(me.loops), 2), np.float32) for n in ("UVMap 0", "UVMap 1")]
    col = get(me.color_attributes["Color 1"].data, "color_srgb", 4, len(me.loops)) if "Color 1" in me.color_attributes else np.ones((len(me.loops), 4), np.float32)
    return co, tv, nor[tl], [u[tl] for u in uvs], col[tl], np.array([m.name.split(".")[0] for m in me.materials])[tm]


def mesh(name, objs, bone, origin, local=False):
    """Ein Mesh aus mehreren Teilen, Koordinaten relativ zu origin."""
    V, F, N, U, W, C, M, k = [], [], [], [], [], [], [], 0
    for o in objs:
        co, tv, n, (u, w), c, looks = arrays(o)
        mw = np.array(o.matrix_world)
        co = co @ mw[:3, :3].T + (0 if local else mw[:3, 3]) - (0 if local else origin)
        n = n @ mw[:3, :3].T
        looks = looks.astype(object)
        glow = np.isin(looks, list(LAMPS))
        c = c.copy()
        c[:, 3] = 1.0
        if bone in LIGHT:
            c[np.repeat(glow, 3), 3] = LIGHT[bone] / 255
        sets = [(tv.reshape(-1, 3), n, u, w, c, looks)]
        base = len(co)
        g = looks == "glass"
        if g.any():                                             # Innenseite der Scheiben: umgedrehte Kopie
            q = np.repeat(g, 3)
            r = lambda a: a[q].reshape(-1, 3, *a.shape[1:])[:, ::-1].reshape(-1, *a.shape[1:])
            sets.append((tv[q].reshape(-1, 3)[:, ::-1] + base, -r(n), r(u), r(w), r(c), np.array(["glass.in"] * int(g.sum()), object)))
            co = np.vstack([co, co])                            # eigene Ecken, sonst gilt die Kopie als Dublette
        V.append(co)
        for f, *rest in sets:
            F.append(f + k)
            for lst, a in zip((N, U, W, C, M), rest):
                lst.append(a)
        k += len(co)
    me = bpy.data.meshes.new(name)
    F, M = np.vstack(F), np.concatenate(M)
    me.from_pydata([tuple(p) for p in np.vstack(V)], [], [tuple(map(int, t)) for t in F])
    looks = sorted(set(M))
    for l in looks:
        me.materials.append(gta_material(l, bone))
    me.polygons.foreach_set("material_index", [looks.index(l) for l in M])
    me.polygons.foreach_set("use_smooth", [True] * len(F))
    n = np.vstack(N)
    U, W = np.vstack(U), np.vstack(W)
    for nm, a in (("UVMap 0", U), ("UVMap 1", W), ("UVMap 2", U)):
        me.uv_layers.new(name=nm).data.foreach_set("uv", a.astype(np.float32).ravel())
    me.color_attributes.new("Color 1", "BYTE_COLOR", "CORNER").data.foreach_set("color_srgb", np.vstack(C).astype(np.float32).ravel())
    me.normals_split_custom_set([tuple(v) for v in n / (np.linalg.norm(n, axis=1)[:, None] + 1e-12)])
    before = len(me.polygons)
    if me.validate(clean_customdata=False) and len(me.polygons) != before:
        print(f"Hinweis: {name}: {before - len(me.polygons)} von {before} Dreiecken waren entartet und sind entfernt")
    return me


def append(path, keep=lambda n: True):
    with bpy.data.libraries.load(str(path)) as (a, b):
        b.objects = [n for n in a.objects if keep(n)]
    objs = [o for o in b.objects if o and o.type == "MESH"]
    for o in objs:
        bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    return objs


def link(o, parent=None):
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    return o


def model(name, meshes, parent):
    o = link(bpy.data.objects.new(name, next(iter(meshes.values()))), parent)
    o.sollum_type = "sollumz_drawable_model"
    lv = sz("sollumz_properties").LODLevel
    for stage, me in meshes.items():
        o.sz_lods.get_lod(lv[STAGE[stage]]).mesh = me
    o.sz_lods.active_lod_level = lv[STAGE["h" if "h" in meshes else next(iter(meshes))]]
    return o


def skin_to(o, bone):
    """Bindet alle Detailstufen an den Bone. Blender speichert Vertexgruppen je Mesh, nicht je Objekt."""
    lods = [l.mesh for l in (o.sz_lods.get_lod(x) for x in sz("sollumz_properties").LODLevel) if l.mesh]
    active = o.data
    for me in lods:
        o.data = me
        o.vertex_groups.clear()
        o.vertex_groups.new(name=bone).add(list(range(len(me.vertices))), 1.0, "REPLACE")
    o.data = active


# ------------------------------------------------------------------ Skelett
def armature(name, bones):
    arm = link(bpy.data.objects.new(name, bpy.data.armatures.new(name)))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (parent, pos) in bones.items():
        e = arm.data.edit_bones.new(n)
        head = Vector(pos) - Vector(O) if parent and tuple(pos) != (0, 0, 0) else Vector()
        t = math.radians(rig.TILT.get(n, 0.0))
        e.head, e.tail, e.roll = head, head + Vector((0, .05 * math.cos(t), -.05 * math.sin(t))), 0.0
        if parent:
            e.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.sollum_type = "sollumz_fragment"
    for b in arm.data.bones:
        flags = ["RotX", "RotY", "RotZ"] + (["TransX", "TransY", "TransZ"] if b.name in ("chassis",) or b.name.startswith("wheel_") else [])
        for f in flags:
            b.bone_properties.flags.add().name = f
    for n, (axis, lo, hi) in LIMITS.items():
        if n in arm.data.bones:
            c = arm.pose.bones[n].constraints.new("LIMIT_ROTATION")
            c.owner_space = "LOCAL"
            c.use_limit_x = c.use_limit_y = c.use_limit_z = True
            setattr(c, "min_" + axis, math.radians(lo))
            setattr(c, "max_" + axis, math.radians(hi))
    return arm


def drawable(arm, name):
    d = link(bpy.data.objects.new(name, None), arm)
    d.sollum_type = "sollumz_drawable"
    for a in ("high", "med", "low", "vlow"):
        setattr(d.drawable_properties, "lod_dist_" + a, 9998.0)
    return d


# ------------------------------------------------------------------ Kollision
def hull(points, limit=56):
    """Konvexe Huelle mit hoechstens `limit` Ecken: Extrempunkte in gleichmaessig verteilten Richtungen."""
    import bmesh
    p = np.asarray(points)
    i = np.arange(limit) + .5
    phi, th = np.arccos(1 - 2 * i / limit), math.pi * (1 + 5 ** .5) * i
    d = np.stack([np.cos(th) * np.sin(phi), np.sin(th) * np.sin(phi), np.cos(phi)], 1)
    d = np.vstack([d, np.eye(3), -np.eye(3)])
    scale = np.ptp(p, axis=0).clip(.02)
    q = p[np.unique((((p - p.mean(0)) / scale) @ d.T).argmax(0))]
    bm = bmesh.new()
    for v in q:
        bm.verts.new(v)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[g for g in r["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("col")
    bm.to_mesh(me)
    bm.free()
    return me


def bound(comp, arm, name, bone, me, kind, mat, mass):
    o = link(bpy.data.objects.new(name + ".col", me), comp)
    o.sollum_type = "sollumz_bound_" + kind
    me.materials.clear()
    me.materials.append(sz("ybn.collision_materials").create_collision_material_from_index(mat))
    if mat in (120, 121, 122):
        f = me.materials[0].collision_flags
        f.see_through = f.shoot_through_fx = True
    sz("tools.blenderhelper").add_child_of_bone_constraint(o, arm, bone)
    o.child_properties.mass = mass
    o.child_properties.shattermap_mode = "MANUAL_NO_SHATTERMAP" if mat in (120, 121, 122) else "NO"
    b = arm.data.bones[bone]
    b.sollumz_use_physics = True
    return o


def points(objs, origin, test=lambda p: np.ones(len(p), bool)):
    out = []
    for o in objs:
        p = np.array([o.matrix_world @ v.co for v in o.data.vertices])
        out.append(p[test(p)] - origin)
    return np.vstack(out)


def collisions(arm, by_bone):
    comp = link(bpy.data.objects.new(NAME + ".col", None), arm)
    comp.sollum_type = "sollumz_bound_composite"
    pos = {n: np.array(p) if parent and tuple(p) != (0, 0, 0) else O for n, (parent, p) in rig.SPEC.items()}
    named = lambda b, *n: [o for o in by_bone[b] if o.name.startswith(n)]
    body = named("bodyshell", "bodyshell") + named("misc_d", "skirt_l", "skirt_r")
    # Wagenkoerper in Einzelteilen: Raeder bleiben frei (Reifen treffbar, kein Haengenbleiben am Bordstein), Fenster offen
    w = points(body + named("chassis", "floor"), 0 * O)
    ends = np.clip((np.abs(w[:, 1]) - 1.3) / .7, 0, 1)
    tub = np.stack([np.clip(w[:, 0], -.62, .62), w[:, 1], np.clip(w[:, 2], .13 + .09 * ends, .80)], 1)
    mid = np.stack([w[:, 0] * .93, np.clip(w[:, 1], -1.06, 1.06), np.clip(w[:, 2], .14, .80)], 1)[(np.abs(w[:, 1]) < 1.10) & (w[:, 2] < .80)]
    belt = w[(w[:, 2] > .73) & (w[:, 2] < .90)] * [.96, .98, 1]
    for name, p, k, kg in (("chassis", tub, 50, 680), ("chassis_links", mid[mid[:, 0] < -.55], 28, 140), ("chassis_rechts", mid[mid[:, 0] > .55], 28, 140),
                           ("chassis_guertel", belt, 40, 230), ("chassis_dach", points(named("bodyshell", "bodyshell"), 0 * O, lambda p: p[:, 2] > 1.09), 40, 60)):
        bound(comp, arm, name, "chassis", hull(p - O, k), "geometry", 116, kg)
    outline = points(body + named("bumper_f", "bumper_f") + named("bumper_r", "bumper_r"), 0 * O)
    outline[:, 2] = np.maximum(outline[:, 2], .16)
    bound(comp, arm, "chassis_lowlod", "chassis_lowlod", hull(outline - O, 60), "geometry", 116, MASS["chassis_lowlod"])
    for n in ("door_dside_f", "door_pside_f", "bonnet", "boot", "bumper_f", "bumper_r"):
        sel = named(n, "door_l", "door_r", "bonnet", "boot", "bumper_f", "bumper_r")
        sel = [o for o in sel if "inner" not in o.name]
        top, low = .92 if n.startswith("door") else 9, .18 if n.startswith("bumper") else 0
        bound(comp, arm, n, n, hull(points(sel, pos[n], lambda p: (p[:, 2] < top) & (p[:, 2] > low)), 40), "geometry", 116, MASS[n])
    for n, m in GLASS_COL.items():
        sel = [o for o in by_bone[n] if "_seal" not in o.name and "_frit" not in o.name]
        bound(comp, arm, n, n, hull(points(sel, pos[n]), 20), "geometry", m, MASS[n])
    mh = sz("tools.meshhelper")
    for n in ("wheel_lf", "wheel_rf", "wheel_lr", "wheel_rr"):
        me = bpy.data.meshes.new("rad")
        mh.create_disc(me, rig.TYRE_RADIUS, .265 if n.endswith("f") else .305)
        bound(comp, arm, n, n, me, "disc", 0, 38)
    allp = points([o for b in ("bodyshell", "bumper_f", "bumper_r") for o in by_bone[b]], O)
    lo, hi = allp.min(0), allp.max(0)
    me = bpy.data.meshes.new("box")
    mh.create_box_from_extents(me, Vector(lo), Vector(hi))
    bound(comp, arm, "chassis_dummy", "chassis_dummy", me, "box", 116, MASS["chassis_dummy"])
    return comp


# ------------------------------------------------------------------ Schreiben
def write(kind, obj, folder):
    from szio.gta5 import AssetFormat, AssetTarget, AssetVersion
    ie = sz("iecontext")
    name = obj.name
    fn = {"yft": lambda: sz("yft.yftexport").export_yft(obj), "ydr": lambda: sz("ydr.ydrexport").export_ydr(obj)}[kind]
    t = (AssetTarget(AssetFormat.CWXML, AssetVersion.GEN8),)
    with ie.export_context_scope(ie.ExportContext(name, ie.ExportSettings(targets=t))):
        b = fn()
        if not b:
            raise SystemExit(f"Export {name} fehlgeschlagen")
        b.save(Path(folder), t)
    print("geschrieben:", name, kind)


def car(lods, out):
    arm = armature(NAME, rig.SPEC)
    d = drawable(arm, NAME + ".mesh")
    meshes, counts, vl = {}, {}, {}
    for stage in STAGE:
        objs = [o for o in append(Path(lods) / f"{stage}.blend") if "bone" in o]
        by = {}
        for o in objs:
            by.setdefault(o["bone"], []).append(o)
        for bone, group in by.items():
            if bone == "wing_aero" or bone in ("wheel_rf", "wheel_rr"):      # Blatt ist ein eigenes Prop, rechte Raeder spiegelt das Spiel
                continue
            wheel = bone.startswith("wheel_")
            me = mesh(f"{bone}.{stage}", group, bone, O, local=wheel)
            meshes.setdefault(bone, {})[stage] = me
            counts[stage] = counts.get(stage, 0) + len(me.polygons)
        if stage == "l":
            vl = {b: [o for o in g] for b, g in by.items()}
        else:
            for o in objs:
                bpy.data.objects.remove(o)
    for bone in [b.name for b in arm.data.bones if b.name in meshes]:
        wheel = bone.startswith("wheel_")
        o = model(bone + (".child" if wheel else ""), meshes[bone], d)
        if wheel:
            o.sollumz_is_physics_child_mesh = True
            sz("tools.blenderhelper").add_child_of_bone_constraint(o, arm, bone)
        else:
            skin_to(o, bone)
    collisions(arm, vl)
    for g in vl.values():
        for o in g:
            bpy.data.objects.remove(o)
    p = arm.fragment_properties.lod_properties
    for n, v in (("damping_linear_c", .02), ("damping_linear_v", .02), ("damping_linear_v2", .01), ("damping_angular_c", .02), ("damping_angular_v", .02), ("damping_angular_v2", .01)):
        setattr(p, n, (v, v, v))
    p.archetype_properties.max_speed, p.archetype_properties.max_ang_speed = 150.0, 6.28318548
    for b in arm.data.bones:                                         # Werte der Originalfahrzeuge
        if b.sollumz_use_physics:
            g = b.group_properties
            g.strength, g.force_transmission_scale_up, g.force_transmission_scale_down = 100.0, .25, .25
            g.min_soft_angle_1, g.max_soft_angle_1, g.max_soft_angle_2, g.max_soft_angle_3 = -1.0, 1.0, 1.0, 1.0
            g.min_damage_force, g.damage_health = 100.0, 1000.0
    bpy.context.view_layer.update()
    print("Dreiecke je Stufe:", counts)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.abspath(out), "avarongt_sollumz.blend"), compress=True)
    write("yft", arm, out)


def mods(lods, out):
    objs = append(Path(lods) / "mods.blend", lambda n: "|" in n)
    groups = {}
    for o in objs:
        n, stage = o.name.split("|")
        groups.setdefault(n, {})[stage] = o
    for n, stages in groups.items():
        bone = next(iter(stages.values()))["bone"]
        parent, p = rig.SPEC[bone]
        origin = np.array(p) if parent else O
        arm = armature(f"{NAME}_{n}", {f"{NAME}_{n}": (None, (0, 0, 0))})
        d = drawable(arm, arm.name + ".mesh")
        m = model(arm.name + ".model", {s: mesh(f"{n}.{s}", [stages[s]], bone, origin) for s in ("h", "m", "l")}, d)
        skin_to(m, arm.name)
        bpy.context.view_layer.update()
        write("yft", arm, out)


def wing(lods, out):
    """Fluegelblatt als Prop. Props kennen die Fahrzeug-Shader nicht, deshalb normal_spec."""
    pivot = np.array(rig.SPEC["wing_aero"][1])
    m = {}
    for stage in ("h", "m", "l"):
        o = append(Path(lods) / f"{stage}.blend", lambda n: n == "wing_blade")[0]
        me = mesh(f"wing.{stage}", [o], "chassis", pivot)
        mat = bpy.data.materials.get("gta.wing")
        if not mat:
            mat = sz("ydr.gta5.shader_materials").create_shader("normal_spec.sps")
            mat.name = "gta.wing"
            set_textures(mat, {"DiffuseSampler": f"{NAME}_carbon_d", "BumpSampler": f"{NAME}_carbon_n", "SpecSampler": f"{NAME}_carbon_s"})
        me.materials.clear()
        me.materials.append(mat)
        me.polygons.foreach_set("material_index", [0] * len(me.polygons))
        m[stage] = me
        bpy.data.objects.remove(o)
    d = link(bpy.data.objects.new(f"{NAME}_wing", None))
    d.sollum_type = "sollumz_drawable"
    for a, v in (("high", 25.0), ("med", 60.0), ("low", 150.0), ("vlow", 9998.0)):
        setattr(d.drawable_properties, "lod_dist_" + a, v)
    model(f"{NAME}_wing.model", m, d)
    bpy.context.view_layer.update()
    v = np.array([p.co for p in m["h"].vertices])
    print("Fluegel bbMin", v.min(0).round(3), "bbMax", v.max(0).round(3))
    write("ydr", d, out)


def main(lods, out, what="car"):
    global SZ
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SZ = sollumz()
    {"car": car, "mods": mods, "wing": wing}[what](lods, out)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    main(*a)
