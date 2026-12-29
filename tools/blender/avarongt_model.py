"""AVARON GT: baut das komplette Modell, speichert die .blend und rendert auf Wunsch.

  python avarongt_model.py build                         Modell -> assets/avarongt/avarongt_model.blend
  python avarongt_model.py render out/ vorne heck34 ...  Bilder (Ansichten: avaron/studio.py)
     Optionen: --size 1920x1080 --samples 64 --paint 0.36,0.004,0.01 --livery 2 --threads 2
Laeuft mit `pip install bpy` oder ueber `blender -b -P avarongt_model.py -- build`.
"""
import argparse
import os
import sys
import time

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BLEND = os.path.join(ROOT, "assets", "avarongt", "avarongt_model.blend")
TEX = os.path.join(ROOT, "assets", "avarongt", "textures")

import avarongt_rig as rig  # noqa: E402
from avaron import exterior, interior, materials, studio, uv  # noqa: E402


def triangles(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def build(levels=3):
    t = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car = exterior.Car()
    panels, half = exterior.build(car, levels)
    interior.build(car, panels, half)
    bpy.context.view_layer.update()
    unknown = {o["bone"] for o in car.parts} - set(rig.SPEC)
    if unknown:
        raise SystemExit(f"Bones ohne Eintrag im Rig: {sorted(unknown)}")
    for o in car.parts:
        uv.unwrap(o, rig.LIVERY_ZONES, rig.LIVERY_FRONT_SCALE)
    print(f"Modell: {len(car.parts)} Teile, {sum(map(triangles, car.parts))} Dreiecke, {time.time() - t:.1f} s")
    return car


def load(path=BLEND):
    bpy.ops.wm.open_mainfile(filepath=path)
    return [o for o in bpy.data.objects if o.type == "MESH" and "bone" in o]


def livery(n):
    """Design n ueber den Lack legen (UVMap 1, wie im Spiel)."""
    m = materials.get("paint")
    nt = m.node_tree
    b = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED")
    old = b.inputs["Base Color"].links[0].from_socket
    img, uvn, mix = (nt.nodes.new(x) for x in ("ShaderNodeTexImage", "ShaderNodeUVMap", "ShaderNodeMix"))
    img.image, uvn.uv_map, mix.data_type = bpy.data.images.load(f"{TEX}/avarongt_sign_{n}.png"), "UVMap 1", "RGBA"
    nt.links.new(uvn.outputs[0], img.inputs[0])
    nt.links.new(img.outputs["Alpha"], mix.inputs[0])
    nt.links.new(old, mix.inputs[6])
    nt.links.new(img.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])


def paint(rgb):
    m = materials.get("paint")
    mix = next(x for x in m.node_tree.nodes if x.type == "MIX")
    mix.inputs[6].default_value = (*[min(1, c * 1.4) for c in rgb], 1)
    mix.inputs[7].default_value = (*[c * .42 for c in rgb], 1)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("job", choices=("build", "render"))
    ap.add_argument("out", nargs="?", default=BLEND)
    ap.add_argument("views", nargs="*")
    ap.add_argument("--size", default="1920x1080")
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--threads", type=int, default=0)
    ap.add_argument("--paint")
    ap.add_argument("--livery", type=int, default=0)
    ap.add_argument("--blend", default=BLEND)
    a = ap.parse_args(argv)
    if a.job == "build":
        build()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a.out), compress=True)
        return
    parts = load(a.blend)
    materials.bind_textures(TEX)
    if a.paint:
        paint([float(c) for c in a.paint.split(",")])
    if a.livery:
        livery(a.livery)
    w, h = map(int, a.size.split("x"))
    studio.setup(w, h, a.samples, a.threads)
    opened = False
    for v in a.views:                       # Ansichten mit offenen Klappen ans Ende stellen
        if v in ("offen", "sitze") and not opened:
            opened = True
            studio.swing(parts, rig.SPEC, {"door_dside_f": ("Z", -58), "door_pside_f": ("Z", 58), "bonnet": ("X", 48), "boot": ("X", -48)})
        studio.shoot(v, os.path.join(os.path.abspath(a.out), v + ".png"))


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
