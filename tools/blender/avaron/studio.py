"""Studio wie im Konzeptbild: dunkler Hintergrund, spiegelnder Boden, grosse Lichtwannen."""
import math

import bpy
from mathutils import Matrix, Vector

VIEWS = {  # Kamera, Ziel, Brennweite
    "vorne": ((0, 9.5, .92), (0, 0, .60), 112), "hinten": ((0, -9.5, 1.02), (0, 0, .62), 112),
    "seite": ((-13.5, -.10, .80), (0, -.10, .56), 87), "seite_r": ((13.5, -.10, .80), (0, -.10, .56), 87),
    "front34": ((-4.6, 6.6, 1.25), (-.05, .15, .50), 60), "heck34": ((-4.7, -6.3, 1.45), (.0, -.20, .55), 60),
    "front34_r": ((4.6, 6.6, 1.25), (.05, .15, .50), 60), "oben": ((-3.6, 5.2, 4.6), (0, .1, .4), 58),
    "detail_licht": ((-2.05, 3.75, .82), (-.60, 2.05, .50), 78), "detail_rad": ((-3.3, 2.15, .62), (-.88, 1.42, .40), 74),
    "detail_heck": ((-1.55, -4.55, .95), (-.28, -2.2, .48), 62), "detail_fluegel": ((-2.35, -3.9, 1.55), (-.35, -2.05, .90), 60),
    "innen": ((.05, -.50, 1.055), (-.10, .45, .70), 17), "fahrer": ((-.37, -.36, 1.00), (-.27, .6, .78), 20),
    "sitze": ((-2.35, 1.05, 1.45), (-.30, -.10, .62), 42),
    "offen": ((-5.0, 5.6, 2.35), (0, .05, .62), 52),
}


def look(o, target):
    o.rotation_euler = (Vector(target) - o.location).to_track_quat("-Z", "Y").to_euler()


def area(loc, target, size, energy, color=(1, 1, 1)):
    d = bpy.data.lights.new("Licht", "AREA")
    d.shape, d.size, d.size_y, d.energy, d.color = "RECTANGLE", size[0], size[1], energy, color
    o = bpy.data.objects.new("Licht", d)
    o.location = loc
    bpy.context.scene.collection.objects.link(o)
    look(o, target)
    o.visible_camera = False
    return o


def setup(width=1920, height=1080, samples=64, threads=0):
    sc = bpy.context.scene
    r = sc.render
    r.engine = "CYCLES"
    r.resolution_x, r.resolution_y, r.resolution_percentage = width, height, 100
    r.image_settings.file_format = "PNG"
    sc.cycles.samples, sc.cycles.use_denoising = samples, True
    sc.cycles.adaptive_threshold = .02
    sc.cycles.max_bounces, sc.cycles.transparent_max_bounces = 7, 12
    sc.cycles.caustics_reflective = sc.cycles.caustics_refractive = False
    r.use_persistent_data = True
    if threads:
        r.threads_mode, r.threads = "FIXED", threads
    sc.view_settings.view_transform = "AgX"
    try:
        sc.view_settings.look = "AgX - Medium High Contrast"
    except TypeError:
        pass
    sc.view_settings.exposure = .35
    w = bpy.data.worlds.new("Studio")
    sc.world = w
    if not w.node_tree:
        w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.0045, .0055, .010, 1)
    # Boden: dunkler, leicht rauer Beton mit Spiegelung
    bpy.ops.mesh.primitive_plane_add(size=80)
    g = bpy.context.object
    g.name = "Studioboden"
    m = bpy.data.materials.new("Studioboden")
    if not m.node_tree:
        m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (.013, .013, .016, 1)
    n, mr = nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeMapRange")
    n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = 140, 8
    mr.inputs[3].default_value, mr.inputs[4].default_value = .26, .46
    b.inputs["Specular IOR Level"].default_value = .11
    nt.links.new(n.outputs[0], mr.inputs[0])
    nt.links.new(mr.outputs[0], b.inputs["Roughness"])
    g.data.materials.append(m)
    # Lichtwannen: eine lange oben, zwei seitlich, zwei schmale an Front und Heck
    for s in (1, -1):
        area((s * 1.15, 0, 3.6), (s * .5, 0, 0), (.42, 7.0), 95, (1, .98, .95))
        area((s * 5.2, .4, 2.5), (0, 0, .75), (6.6, .50), 150, (1, .97, .93))
        area((s * 4.4, 4.6, 1.9), (0, 1.8, .5), (2.4, .7), 90, (.86, .92, 1))
        area((s * 4.4, -4.6, 1.9), (0, -1.8, .5), (2.4, .7), 90, (1, .90, .84))
    area((0, 6.6, 3.0), (0, 1.8, .5), (4.0, .7), 130, (.92, .95, 1))
    area((0, -6.6, 3.0), (0, -1.8, .6), (4.0, .7), 130, (1, .95, .90))


def cabin_light():
    for p, e in (((0, .02, 1.09), 5), ((0, -.62, 1.04), 4), ((-.40, .34, .66), 1.2), ((.40, .34, .66), 1.2)):
        area(p, (p[0], p[1] + .1, 0), (.40, .25), e * 2.2, (1, .93, .86)).visible_glossy = False


def camera(name):
    loc, target, lens = VIEWS[name]
    c = bpy.data.cameras.new(name)
    c.lens, c.clip_start = lens, .02
    o = bpy.data.objects.new(name, c)
    o.location = loc
    bpy.context.scene.collection.objects.link(o)
    look(o, target)
    bpy.context.scene.camera = o
    return o


def swing(parts, spec, angles):
    """Klappen oeffnen: jedes Teil folgt den Drehungen seines Bones und aller Eltern-Bones."""
    for o in parts:
        b = o["bone"]
        while b:
            parent, pos = spec[b]
            if b in angles:
                axis, deg = angles[b]
                p = Matrix.Translation(Vector(pos))
                o.matrix_world = p @ Matrix.Rotation(math.radians(deg), 4, axis) @ p.inverted() @ o.matrix_world
            b = parent


def shoot(name, path):
    if name in ("innen", "fahrer") and not bpy.data.objects.get("Kabine"):
        cabin_light()
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("Kabine", None))
    camera(name)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
