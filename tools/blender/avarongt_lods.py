"""Detailstufen aus dem Modell: jedes Teil wird so weit reduziert, bis eine Abweichung in Metern erreicht ist.

  python avarongt_lods.py <stufe> <ordner>      stufe: vh h m l vl mods   ->  <ordner>/<stufe>.blend
Die Stufen haengen nicht voneinander ab und koennen gleichzeitig laufen.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import avarongt_model as model  # noqa: E402
import avarongt_rig as rig  # noqa: E402
from avaron import uv  # noqa: E402

# Stufe: (Toleranz aussen, Toleranz innen/versteckt, kleinste Wichtigkeit, Ambient-Strahlen)
LODS = {"vh": (.00018, .0005, 0, 20), "h": (.0007, .0020, 0, 14), "m": (.0035, .010, 1, 8), "l": (.012, .040, 2, 6), "vl": (.018, .070, 2, 5)}
HIDDEN = ("headliner", "door_card", "door_sill", "door_arm", "cabin_floor", "firewall", "sill_inner", "rear_", "kick", "seat", "dash", "console", "engine",
          "trunk", "bonnet_inner", "boot_inner", "steering", "column", "liner", "floor", "grille_back", "intake_back", "pocket_back", "pocket_wall", "exhaust_back",
          "vent_back", "hoodvent_back", "rearvent_back", "taillight_back", "headlight_back", "pedal", "cup", "disc", "grille_mesh", "intake_mesh", "pocket_mesh")
VL_ONLY = ("bodyshell", "bonnet", "boot", "door", "bumper_f", "bumper_r", "windscreen", "window_f", "window_q", "diffuser", "skirt", "wing_blade", "wheel", "floor", "bpillar",
           "grille_back", "intake_back", "headlight_back", "taillight_back", "headlight_glass", "taillight_glass", "headlight_led", "taillight_bar", "exhaust", "plate", "cowl", "rearband")
SKIP_LOW = ("headliner", "door_card", "door_sill", "seat", "dash", "engine", "trunk", "bonnet_inner", "boot_inner")


def base(o):
    """Name ohne Seitenkennung. Bei bumper_r, windscreen_r usw. heisst _r hinten, nicht rechts."""
    side = o.name.endswith("_l") or o.name.endswith("_r") and o.name[:-1] + "l" in bpy.data.objects
    return o.name[:-2] if side else o.name


def tree(me):
    return BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])


def deviation(points, me):
    t = tree(me)
    d = sorted(t.find_nearest(p)[3] for p in points)
    return d[int(len(d) * .985)] if d else 0.0


def reduce(o, tol):
    """Kleinstes Verhaeltnis, das die Toleranz einhaelt (Intervallsuche), Normalen vom Original."""
    me = o.data
    tris = model.triangles(o)
    if tris < 24:
        return
    step = max(1, len(me.vertices) // 700)
    pts = [v.co.copy() for v in list(me.vertices)[::step]]
    mod = o.modifiers.new("d", "DECIMATE")
    mod.use_collapse_triangulate = True

    def attempt(r):
        mod.ratio = r
        dg = bpy.context.evaluated_depsgraph_get()
        return bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    lo, hi, best = math.log(max(.004, 8 / tris)), 0.0, None
    for _ in range(7):
        mid = (lo + hi) / 2
        cand = attempt(math.exp(mid))
        if len(cand.polygons) and deviation(pts, cand) <= tol:
            if best:
                bpy.data.meshes.remove(best)
            hi, best = mid, cand
        else:
            lo = mid
            bpy.data.meshes.remove(cand)
    o.modifiers.clear()
    if not best:
        return
    transfer_normals(me, best)
    o.data = best


def triangles_of(me):
    """Ecken, Dreiecke, Eckennormalen, Flaechennormalen als Felder."""
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    v, tv, tl, cn = np.empty(len(me.vertices) * 3, np.float32), np.empty(n * 3, np.int32), np.empty(n * 3, np.int32), np.empty(len(me.loops) * 3, np.float32)
    me.vertices.foreach_get("co", v)
    me.loop_triangles.foreach_get("vertices", tv)
    me.loop_triangles.foreach_get("loops", tl)
    me.corner_normals.foreach_get("vector", cn)
    v, tv = v.reshape(-1, 3).astype(float), tv.reshape(-1, 3)
    f = np.cross(v[tv[:, 1]] - v[tv[:, 0]], v[tv[:, 2]] - v[tv[:, 0]])
    return v, tv, tl.reshape(-1, 3), cn.reshape(-1, 3)[tl].reshape(-1, 3, 3).astype(float), f / (np.linalg.norm(f, axis=1)[:, None] + 1e-20)


def transfer_normals(src, dst):
    """Normalen des Originals auf die reduzierte Form. Es zaehlen nur Flaechen, die in dieselbe Richtung zeigen,
    sonst faerbt die umgeschlagene Blechkante auf die Aussenhaut ab und das Blech wirkt verbeult."""
    v, tv, _, cn, fn = triangles_of(src)
    ok = np.linalg.norm(fn, axis=1) > .5
    tv, cn, fn = tv[ok], cn[ok], fn[ok]
    t = BVHTree.FromPolygons(v.tolist(), tv.tolist())
    V, TV, TL, _, FN = triangles_of(dst)
    corner = V[TV]
    mid = corner.mean(1, keepdims=True)
    away = mid - corner
    q = corner + away * np.minimum(.25, .004 / (np.linalg.norm(away, axis=2, keepdims=True) + 1e-12))   # knapp innerhalb der Flaeche
    hit, pos = np.empty(TV.shape, int), np.empty(q.shape)
    for a in range(len(TV)):
        for b in range(3):
            p, n, k, d = t.find_nearest(q[a, b].tolist())
            if fn[k] @ FN[a] < .8:
                r = t.find_nearest_range(q[a, b].tolist(), d * 3 + .012)
                p, n, k, d = min(r, key=lambda c: c[3] + .03 * (1 - fn[c[2]] @ FN[a])) if r else (p, n, k, d)
            hit[a, b], pos[a, b] = k, p
    A, B, C = (v[tv[hit]][..., i, :] for i in range(3))
    area = lambda x, y, z: np.linalg.norm(np.cross(y - x, z - x), axis=-1)
    w = np.stack([area(pos, B, C), area(pos, C, A), area(pos, A, B)], -1) + 1e-15
    N = (cn[hit] * (w / w.sum(-1, keepdims=True))[..., None]).sum(-2)
    N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-12
    F = np.repeat(FN[:, None], 3, 1)
    bad = (N * F).sum(-1) < .25
    N[bad] = F[bad]
    fan, flat = {}, N.reshape(-1, 3)                             # fast gleiche Normalen je Ecke zusammenfassen
    for i, vi in enumerate(TV.ravel()):
        fan.setdefault(int(vi), []).append(i)
    out = flat.copy()
    for idx in fan.values():
        rest = list(idx)
        while rest:
            m = [i for i in rest if flat[rest[0]] @ flat[i] > .93]
            s = flat[m].sum(0)
            out[m] = s / np.linalg.norm(s)
            rest = [i for i in rest if i not in m]
    loops = np.zeros((len(dst.loops), 3))
    loops[TL.ravel()] = out
    dst.polygons.foreach_set("use_smooth", [True] * len(dst.polygons))
    dst.normals_split_custom_set(loops.tolist())


def ambient(parts, rays):
    """Umgebungsverdeckung in die Vertexfarben (wie bei Original-Fahrzeugen): Fugen und Innenraum werden dunkler."""
    rng = np.random.default_rng(1)
    a, z = rng.random(rays) * 2 * math.pi, np.sqrt(rng.random(rays))
    hemi = np.stack([np.cos(a) * np.sqrt(1 - z ** 2), np.sin(a) * np.sqrt(1 - z ** 2), z], 1)
    V, F = [], []
    for o in parts:
        if any(m.name in ("glass", "lens", "lens_red") for m in o.data.materials):
            continue
        k = len(V)
        V += [o.matrix_world @ v.co for v in o.data.vertices]
        F += [[i + k for i in p.vertices] for p in o.data.polygons]
    t = BVHTree.FromPolygons(V, F)
    from mathutils import Vector
    for o in parts:
        me, mw = o.data, o.matrix_world
        ca = me.color_attributes.get("Color 1") or me.color_attributes.new("Color 1", "BYTE_COLOR", "CORNER")
        val = {}
        out = np.ones((len(me.loops), 4), np.float32)
        plain = all(m.name in ("glass", "lens", "lens_red", "led", "beam", "led_red", "led_amber", "screen", "media") for m in me.materials)
        if not plain:
            nor = me.corner_normals
            for li, l in enumerate(me.loops):
                n = nor[li].vector
                key = (l.vertex_index, round(n.x, 1), round(n.y, 1), round(n.z, 1))
                if key not in val:
                    w = (mw.to_3x3() @ n).normalized()
                    u = w.orthogonal().normalized()
                    v = w.cross(u)
                    p = mw @ me.vertices[l.vertex_index].co + w * .004
                    hit = 0.0
                    for h in hemi:
                        d = t.ray_cast(p, Vector(u * h[0] + v * h[1] + w * h[2]), .45)[3]
                        if d is not None:
                            hit += 1 - (d / .45) ** 2
                    val[key] = max(.30, 1 - .75 * hit / rays)
                out[li, :3] = val[key]
        ca.data.foreach_set("color_srgb", out.ravel())


def mods(folder):
    """Tuning-Teile in drei Stufen. Objektname: <teil>|<stufe>"""
    from avaron import body, mods as parts, shell, solids
    bpy.ops.wm.read_factory_settings(use_empty=True)
    half = shell.build(3)
    P = body.panels(3, half)
    out = []
    for stage in ("h", "m", "l"):
        for name, objs in parts.build(P, half).items():
            for o in objs:
                reduce(o, LODS[stage][0])
            o = solids.join(f"{name}|{stage}", objs)
            uv.unwrap(o, rig.LIVERY_ZONES, rig.LIVERY_FRONT_SCALE)
            ambient([o], LODS[stage][3])
            o["mod"], o["bone"] = name, parts.BONE[name.split("_")[0]]
            out.append(o)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.abspath(folder), "mods.blend"), compress=True)
    print("mods:", {o.name: model.triangles(o) for o in out})


def main(stage, folder):
    if stage == "mods":
        return mods(folder)
    tol, tol_in, need, rays = LODS[stage]
    parts = model.load()
    keep = []
    names = {o.name: base(o) for o in parts}
    for o in parts:
        b = names[o.name]
        ok = o["detail"] >= need or (stage == "l" and b in ("bpillar",))
        if stage in ("l", "vl") and b.startswith(SKIP_LOW):
            ok = False
        if stage == "vl":
            ok = b.startswith(VL_ONLY) and "_seal" not in b and "_frit" not in b and "_inner" not in b
        if ok:
            keep.append(o)
        else:
            bpy.data.objects.remove(o)
    before = sum(map(model.triangles, keep))
    done = {}
    for o in keep:
        b = names[o.name]
        if o.name.endswith("_l") and b + "_r" in done:        # linke Seite = Spiegelbild der rechten
            from avaron import solids
            r = bpy.data.objects[b + "_r"]
            name, bone, det = o.name, o["bone"], o["detail"]
            n = solids.mirror(r, name + "_neu")
            n["bone"], n["detail"] = bone, det
            n.location = r.location
            n.location.x = -r.location.x
            continue
        reduce(o, tol_in if b.startswith(HIDDEN) else tol)
        done[o.name] = 1
    for o in list(keep):
        if o.name.endswith("_l") and bpy.data.objects.get(o.name + "_neu"):
            n = o.name
            bpy.data.objects.remove(o)
            bpy.data.objects[n + "_neu"].name = n
    parts = [o for o in bpy.data.objects if o.type == "MESH" and "bone" in o]
    bpy.context.view_layer.update()
    for o in parts:
        uv.unwrap(o, rig.LIVERY_ZONES, rig.LIVERY_FRONT_SCALE)
    ambient(parts, rays)
    os.makedirs(folder, exist_ok=True)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.abspath(folder), stage + ".blend"), compress=True)
    print(f"{stage}: {len(parts)} Teile, {before} -> {sum(map(model.triangles, parts))} Dreiecke")


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    main(a[0], a[1])
