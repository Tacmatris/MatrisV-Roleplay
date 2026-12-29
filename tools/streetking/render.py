"""Vorschau-Render mit Cycles.  python render.py out.png ansicht [L] [breite] [samples] [optionen]"""
import math
import os
import sys
import numpy as np
import bpy
import bike

MATS = {  # Farbe, metallisch, rauh
    "paint": ((.56, .010, .004), 0, .14), "livery": ((.56, .010, .004), 0, .14), "paint2": ((.010, .010, .011), 0, .12),
    "chrome": ((.86, .87, .88), 1, .07), "alu": ((.62, .62, .61), 1, .36), "steel": ((.50, .50, .50), 1, .35),
    "black": ((.012, .012, .013), 0, .25), "plastic": ((.018, .018, .018), 0, .45), "rubber": ((.014, .014, .014), 0, .75),
    "seat": ((.016, .015, .015), 0, .55), "tyre": ((.018, .018, .018), 0, .85), "rim": ((.70, .70, .70), 1, .22),
    "exhaust": ((.86, .87, .88), 1, .10), "light": ((.9, .5, .3), 0, .1), "reflector": ((.9, .9, .9), 1, .1), "dial": ((.03, .03, .03), 0, .3),
    "plate": ((.8, .8, .8), 0, .4), "decal": ((.8, .8, .8), 0, .4), "visor": ((.006, .007, .010), .35, .03), "mirror": ((.8, .8, .85), 1, .02), "hose": ((.5, .35, .1), 0, .3),
    "reflector_red": ((.55, .01, .01), 0, .15), "plate_white": ((.85, .85, .83), 0, .3), "carbon": ((.02, .02, .022), 0, .2), "darkalu": ((.06, .06, .065), .8, .35), "heat": ((.5, .5, .5), 1, .12), "sticker": ((.8, .8, .8), 0, .35), "quilt": ((.05, .05, .05), 0, .6), "strap": ((.016, .016, .016), 0, .7), "helm": ((.014, .014, .015), 0, .42),
    "stitch": ((.20, .012, .015), 0, .6), "neon": ((.16, .62, .05), 0, .4), "greyprint": ((.075, .078, .085), 0, .4), "burnt": ((.33, .28, .225), .7, .42), "skin": ((.55, .35, .25), 0, .6),
    "frame": ((.012, .012, .013), 0, .25), "glass": ((.8, .8, .8), 0, .02), "redplug": ((.5, .01, .01), 0, .3), "brass": ((.6, .4, .12), 1, .3), "cap": ((.6, .6, .6), 1, .25), "cast": ((.10, .10, .10), 0, .6)}
LIVERY = "livery_1"
PREVIEW = {"livery": ("livery", None), "dial": ("streetking_dials", None), "light": ("streetking_lights", None), "decal": ("streetking_decals", None), "sticker": ("streetking_stickers", None),
           "heat": ("streetking_heat", None), "tyre": ("streetking_tyre", "streetking_tyre_n")}
LIGHTC = {"headlight_l": (.85, .87, .88), "taillight_l": (.45, .01, .01), "brakelight_l": (.50, .01, .01)}


def material(name, rgb, metal, rough, tex=None, check=False):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if tex:
        im = nt.nodes.new("ShaderNodeTexImage")
        im.image = bpy.data.images.load(tex, check_existing=True)
        nt.links.new(im.outputs["Color"], b.inputs["Base Color"])
    if check:
        g = nt.nodes.new("ShaderNodeNewGeometry")
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (1, 0, 1, 1)
        e.inputs[1].default_value = 3
        x = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(g.outputs["Backfacing"], x.inputs[0])
        nt.links.new(b.outputs[0], x.inputs[1])
        nt.links.new(e.outputs[0], x.inputs[2])
        nt.links.new(x.outputs[0], nt.nodes["Material Output"].inputs[0])
    return m


def to_object(p, off=(0, 0, 0), check=False, texdir=None):
    me = bpy.data.meshes.new(p.bone)
    me.from_pydata([tuple(q) for q in p.mesh.v + np.array(off)], [], p.mesh.f)
    uv = me.uv_layers.new(name="uv")
    import mapping
    co = np.array([(c[0], 1 - c[1]) for f in mapping.final_uv(p) for c in f], np.float32).ravel()
    uv.data.foreach_set("uv", co)
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(35))
    rgb, mt, ro = MATS[p.mat]
    nm = p.mat
    if p.light:
        nm = "l_" + p.light
        rgb = LIGHTC.get(p.light, (.75, .22, .01))
    tex = None
    if texdir and p.mat in PREVIEW:
        tex, nrm = (f"{texdir}/{c}.png" if c else None for c in PREVIEW[p.mat])
        tex = tex.replace("livery", LIVERY)
        nm += "_t"
        m = material(nm, rgb, mt, ro, tex, check)
        if p.mat == "light" and not m.get("a"):
            m["a"] = 1
            t = next(n for n in m.node_tree.nodes if n.type == "TEX_IMAGE")
            m.node_tree.links.new(t.outputs[1], m.node_tree.nodes["Principled BSDF"].inputs["Alpha"])
        if nrm and not m.get("n"):
            m["n"] = 1
            nt = m.node_tree
            im, no = nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeNormalMap")
            im.image = bpy.data.images.load(nrm, check_existing=True)
            im.image.colorspace_settings.name = "Non-Color"
            nt.links.new(im.outputs[0], no.inputs[1])
            nt.links.new(no.outputs[0], nt.nodes["Principled BSDF"].inputs["Normal"])
    g = material(nm, rgb, mt, ro, tex, check) if p.mat == "glass" else None
    if g:
        g.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = .06
    me.materials.append(material(nm, rgb, mt, ro, tex, check))
    o = bpy.data.objects.new(p.bone, me)
    bpy.context.collection.objects.link(o)
    return o



def surroundings(w, h):
    """Einfaches Rundumbild: Himmel mit Wolken, Haeuser- und Baumreihe, Strasse. Zeile 0 = unten."""
    r = np.random.default_rng(4)
    el = (np.arange(h) + .5)/h*180 - 90
    sky = np.array([.78, .86, .95])*np.exp(-np.maximum(el, 0)/28)[:, None] + np.array([.12, .27, .60])*(1 - np.exp(-np.maximum(el, 0)/28))[:, None]
    im = np.repeat(sky[:, None], w, 1)
    x = np.arange(w)/w*2*math.pi
    c = sum(r.uniform(.4, 1)/(k**.7)*np.sin(k*x[None] + r.uniform(0, 6))*np.cos(el[:, None]*k/14 + r.uniform(0, 6)) for k in range(2, 26))
    c = np.clip((c - .5)*1.1, 0, 1)*(el > 6)[:, None]
    im = im*(1 - c[..., None]) + 1.5*c[..., None]
    road = np.array([.17, .17, .18])*(1 + .5*np.exp(np.minimum(el, 0)/9))[:, None]
    im = np.where((el < 0)[:, None, None], road[:, None], im)
    q = 0
    while q < w:
        b = int(r.uniform(18, 60))
        tree = r.random() < .45
        top = r.uniform(7, 21)
        col = np.array([.05, .10, .035]) if tree else np.array([.42, .36, .30])*r.uniform(.4, 1.2)
        for i in range(q, min(w, q + b)):
            u = (i - q)/b*2 - 1
            m = (el > 0) & (el < (top*math.sqrt(max(0, 1 - u*u)) if tree else top))
            im[m, i] = col
            if not tree and (i - q) % 9 in (3, 4, 5):
                im[m & ((el % 4.5) > 2), i] = (.10, .13, .17)
        q += b + int(r.uniform(-4, 22))
    out = np.ones((h, w, 4), np.float32)
    out[..., :3] = im
    return out


def scene(w, h, samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 5
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.view_settings.view_transform = "AgX"
    wd = bpy.data.worlds.new("w")
    sc.world = wd
    wd.use_nodes = True
    nt = wd.node_tree
    bg = nt.nodes["Background"]
    # Umgebung fuer Spiegelungen; die Kamera selbst sieht nur einen ruhigen Hintergrund
    im = bpy.data.images.new("umgebung", 1024, 512, float_buffer=True)
    im.pixels.foreach_set(surroundings(1024, 512).ravel())
    t = nt.nodes.new("ShaderNodeTexEnvironment")
    t.image = im
    lp = nt.nodes.new("ShaderNodeLightPath")
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0])
    nt.links.new(t.outputs[0], mx.inputs[6])
    mx.inputs[7].default_value = (.50, .53, .56, 1)
    nt.links.new(mx.outputs[2], bg.inputs[0])
    bg.inputs[1].default_value = .9
    for loc, en, sz in (((-3, 2.5, 3.2), 90, 1.6), ((3, 1.5, 3), 75, 1.8), ((0, -3.5, 2.6), 55, 1.5)):
        l = bpy.data.lights.new("a", "AREA")
        l.energy, l.size = en, sz
        o = bpy.data.objects.new("a", l)
        o.location = loc
        d = np.array([0, 0, 0]) - np.array(loc)
        import mathutils
        o.rotation_euler = mathutils.Vector(d).to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(o)
    fl = bpy.data.meshes.new("f")
    fl.from_pydata([(-80, -80, -.5), (80, -80, -.5), (80, 80, -.5), (-80, 80, -.5)], [], [(0, 1, 2, 3)])
    fl.materials.append(material("floor", (.50, .47, .43), 0, 1))
    bpy.data.materials["floor"].node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0
    bpy.context.collection.objects.link(bpy.data.objects.new("f", fl))


#        Kamera            Ziel            ortho-Hoehe / Brennweite
VIEWS = {"wheel": ((-1.3, 1.15, -.05), (0, .60, -.22), "p", 60), "left": ((-6, 0.02, .12), (0, .02, .12), "o", 2.05), "right": ((6, .02, .12), (0, .02, .12), "o", 2.05),
         "front": ((0, 6, .12), (0, 0, .12), "o", 2.05), "rear": ((0, -6, .12), (0, 0, .12), "o", 2.05), "top": ((0, 0, 6), (0, .001, 0), "o", 2.05),
         "fl": ((-2.3, 2.1, .75), (0, .02, .02), "p", 50), "fr": ((2.3, 2.1, .75), (0, .02, .02), "p", 50), "rl": ((-2.2, -2.2, .8), (0, -.02, .02), "p", 50),
         "rr": ((2.2, -2.2, .8), (0, -.02, .02), "p", 50), "engl": ((-1.3, .35, .10), (0, .08, -.05), "p", 60), "engr": ((1.3, .35, .10), (0, .08, -.05), "p", 60),
         "cockpit": ((-.25, -.45, 1.05), (0, .40, .38), "p", 38), "fork": ((-.55, 1.15, .12), (-.07, .53, .02), "p", 60), "cover": ((-.75, .15, -.12), (-.10, .04, -.20), "p", 85), "dials": ((-.02, .14, .86), (0, .47, .415), "p", 60), "tail": ((-.75, -1.55, .45), (0, -.85, .08), "p", 55), "helm": ((-1.05, .42, .62), (-.02, -.31, .40), "p", 75), "helm2": ((-.75, -1.25, .62), (-.02, -.31, .40), "p", 75), "speedo": ((.12, .06, .95), (.03, .37, .44), "p", 60), "seat": ((-.55, -1.25, .85), (0, -.45, .24), "p", 55), "coverr": ((.95, .12, .12), (.10, -.10, .02), "p", 62), "coverl": ((-.95, .12, .12), (-.10, -.10, .02), "p", 62),
         "fendf": ((.35, 1.65, .55), (0, .70, .06), "p", 65), "tankr": ((1.15, .75, .75), (0, .15, .22), "p", 60), "hubr": ((.75, 1.05, .05), (.03, .62, -.2), "p", 70), "nose": ((-.95, 1.6, .55), (0, .50, .18), "p", 50)}


def camera(view):
    import mathutils
    loc, tgt, k, f = VIEWS[view]
    c = bpy.data.cameras.new("c")
    if k == "o":
        c.type, c.ortho_scale = "ORTHO", f
    else:
        c.lens = f
    o = bpy.data.objects.new("c", c)
    o.location = loc
    o.rotation_euler = (mathutils.Vector(tgt) - mathutils.Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o


def bike_parts(L, drop=(), extra=()):
    out = [(p, (0, 0, 0)) for p in bike.stock_body(L) if p.bone not in drop]
    for front, ax in ((True, bike.FRONT_AXLE), (False, bike.REAR_AXLE)):
        out += [(p, ax) for p in bike.stock_wheel(L, front)]
    return out + [(p, (0, 0, 0)) for p in extra]


def main():
    a = sys.argv[1:]
    out, views = a[0], a[1].split(",")
    L = int(a[2]) if len(a) > 2 else 0
    w = int(a[3]) if len(a) > 3 else 1200
    sm = int(a[4]) if len(a) > 4 else 24
    opt = dict(x.split("=") for x in a[5:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene(w, int(w*.68), sm)
    global LIVERY
    LIVERY = "livery_" + opt.get("liv", "1")
    extra, drop = [], set()
    if "nohelm" in opt:
        drop.add("extra_1")
    for m in filter(None, opt.get("mods", "").split(",")):
        import mods
        d, ps = mods.build(m, L)
        drop |= set(d)
        extra += ps
    if "man" in opt:
        import mannequin
        extra += mannequin.parts()
    for p, off in bike_parts(L, drop, extra):
        to_object(p, off, "check" in opt, opt.get("tex"))
    if "mat" in opt:
        for k in opt["mat"].split(","):
            n, c = k.split(":")
            for m in bpy.data.materials:
                if m.name in (n,):
                    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*[int(c[i:i+2], 16)/255 for i in (0, 2, 4)], 1)
    for v in views:
        camera(v)
        bpy.context.scene.render.filepath = out.replace("%", v)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
