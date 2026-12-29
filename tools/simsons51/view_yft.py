"""Rendert die fertigen (rueckgewandelten) YFT-Dateien.

python view_yft.py ausgabe_%.png ansichten rt-ordner texturordner [w=1200] [s=24] [lod=hi|High|Medium|Low|VeryLow] [mods=a,b] [livery=1] [c1=RRGGBB] [c2=RRGGBB] [man=1] [check=1] [steer=grad] [swing=grad]
"""
import math
import sys
import xml.etree.ElementTree as E
import numpy as np
import bpy
from PIL import Image
from mathutils import Matrix, Quaternion, Vector
import bike
import render
import mods as M
from verify import geoms

JN = {}


def joaat(s):
    h = 0
    for c in s.encode():
        h = (h + c) & 0xffffffff
        h = (h + (h << 10)) & 0xffffffff
        h ^= h >> 6
    h = (h + (h << 3)) & 0xffffffff
    h ^= h >> 11
    return (h + (h << 15)) & 0xffffffff


for n in ("mesh", "paint1", "paint3", "tire", "lightsemissive", "licenseplate", "dash_emissive_opaque", "vehglass"):
    JN["hash_%08X" % joaat("vehicle_" + n)] = JN["vehicle_" + n] = n


def make_mat(name, s, tex, col, livery, check):
    kind = JN[s.findtext("Name")]
    ps = {p.get("name"): (p.findtext("Name") if p.get("type") == "Texture" else [float(p.get(k) or 0) for k in "xyzw"]) for p in s.find("Parameters")}
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt, L = m.node_tree, m.node_tree.links
    b = nt.nodes["Principled BSDF"]

    def img(n, uv, nc=False):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(f"{tex}/{n}.png", check_existing=True)
        if nc:
            t.image.colorspace_settings.name = "Non-Color"
        u = nt.nodes.new("ShaderNodeUVMap")
        u.uv_map = uv
        L.new(u.outputs[0], t.inputs[0])
        return t
    c = ps.get("matDiffuseColor", [1, 1, 1, 0])
    base = col.get(int(c[1]), (1, 1, 1)) if c[0] == 2 else (1, 1, 1)
    d = ps.get("DiffuseSampler")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "ao"
    ao = nt.nodes.new("ShaderNodeSeparateColor")
    L.new(vc.outputs[0], ao.inputs[0])
    if d and d.startswith("simson"):
        src = img(d, "uv0").outputs[0]
    else:
        q = nt.nodes.new("ShaderNodeRGB")
        q.outputs[0].default_value = (*base, 1)
        src = q.outputs[0]
    if kind == "paint3" and livery:
        t = img(ps["DiffuseSampler2"][:-1] + str(livery), "uv1")
        t.image.alpha_mode = "CHANNEL_PACKED"
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type = "RGBA"
        L.new(t.outputs[1], x.inputs[0])
        L.new(src, x.inputs[6])
        L.new(t.outputs[0], x.inputs[7])
        src = x.outputs[2]
    x = nt.nodes.new("ShaderNodeMix")
    x.data_type, x.blend_type = "RGBA", "MULTIPLY"
    x.inputs[0].default_value = .85
    L.new(src, x.inputs[6])
    L.new(ao.outputs[0], x.inputs[7])
    L.new(x.outputs[2], b.inputs["Base Color"])
    sp = ps.get("SpecSampler")
    if kind in ("paint1", "paint3"):
        b.inputs["Roughness"].default_value = .25
        b.inputs["Coat Weight"].default_value = 1
        b.inputs["Coat IOR"].default_value = 1.8
        b.inputs["Coat Roughness"].default_value = .02
    elif sp and sp.startswith("simson"):
        t = img(sp, "uv0", True)
        q = nt.nodes.new("ShaderNodeSeparateColor")
        L.new(t.outputs[0], q.inputs[0])
        r = nt.nodes.new("ShaderNodeMapRange")
        r.inputs[1].default_value, r.inputs[2].default_value, r.inputs[3].default_value, r.inputs[4].default_value = .1, .9, .72, .08
        L.new(q.outputs[1], r.inputs[0])
        L.new(r.outputs[0], b.inputs["Roughness"])
        r = nt.nodes.new("ShaderNodeMapRange")
        r.inputs[1].default_value, r.inputs[2].default_value, r.inputs[3].default_value, r.inputs[4].default_value = .28, .45, 0, 1
        L.new(q.outputs[2], r.inputs[0])
        if d and ("detail" in d or not d.startswith("simson")):
            L.new(r.outputs[0], b.inputs["Metallic"])
            k = nt.nodes.new("ShaderNodeMix")          # Spiegelmetall: helle Grundfarbe wie die Umgebungsspiegelung im Spiel
            k.data_type = "RGBA"
            L.new(r.outputs[0], k.inputs[0])
            L.new(x.outputs[2], k.inputs[6])
            L.new(t.outputs[0], k.inputs[7])
            L.new(k.outputs[2], b.inputs["Base Color"])
        elif "alu" in d:
            b.inputs["Metallic"].default_value = .85
    elif kind == "lightsemissive":
        b.inputs["Roughness"].default_value = .08
        b.inputs["Coat Weight"].default_value = .8
    n = ps.get("BumpSampler")
    if n and n.startswith("simson"):
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "uv0"
        L.new(img(n, "uv0", True).outputs[0], nm.inputs[1])
        L.new(nm.outputs[0], b.inputs["Normal"])
    if kind == "licenseplate":
        b.inputs["Base Color"].default_value = (.85, .85, .82, 1)
    if kind == "vehglass" or (kind == "lightsemissive"):
        t = img(d, "uv0")
        L.new(t.outputs[1], b.inputs["Alpha"])
        b.inputs["Roughness"].default_value = .02
        if kind == "vehglass":
            gl, tr_, mx, fr = (nt.nodes.new("ShaderNode" + k) for k in ("BsdfGlossy", "BsdfTransparent", "MixShader", "Fresnel"))
            gl.inputs["Roughness"].default_value = .01
            L.new(fr.outputs[0], mx.inputs[0])
            L.new(tr_.outputs[0], mx.inputs[1])
            L.new(gl.outputs[0], mx.inputs[2])
            L.new(mx.outputs[0], nt.nodes["Material Output"].inputs[0])
            return m
    if d and "seat" in d:
        k = nt.nodes.new("ShaderNodeMix")
        k.data_type, k.blend_type = "RGBA", "MULTIPLY"
        k.inputs[0].default_value = 1
        k.inputs[7].default_value = (*base, 1)
        L.new(x.outputs[2], k.inputs[6])
        L.new(k.outputs[2], b.inputs["Base Color"])
    if check:
        g, e, x = (nt.nodes.new("ShaderNode" + k) for k in ("NewGeometry", "Emission", "MixShader"))
        e.inputs[0].default_value = (1, 0, 1, 1)
        L.new(g.outputs["Backfacing"], x.inputs[0])
        L.new(b.outputs[0], x.inputs[1])
        L.new(e.outputs[0], x.inputs[2])
        L.new(x.outputs[0], nt.nodes["Material Output"].inputs[0])
    return m


def pose(sk, steer=0, swing=0):
    """Stellt das Skelett wie das Spiel (Lenkung an forks_u und handlebars, Schwinge) und gibt je Bone die Verschiebung gegen die Ruhelage zurueck."""
    B = list(sk.find("Bones"))
    A = lambda b, t, k: [float(b.find(t).get(x)) for x in k]
    rest, now = [], []
    for b in B:
        L = Matrix.LocRotScale(Vector(A(b, "Translation", "xyz")), Quaternion(A(b, "Rotation", "wxyz")), None)
        n, p = b.findtext("Name"), int(b.find("ParentIndex").get("value"))
        turn = Matrix.Rotation(math.radians(steer), 4, "Z") if n in ("forks_u", "handlebars") else Matrix.Rotation(math.radians(swing), 4, "X") if n == "swingarm" else Matrix()
        rest.append(rest[p] @ L if p >= 0 else L)
        now.append(now[p] @ L @ turn if p >= 0 else L)
    return {b.findtext("Name"): np.array(a @ r.inverted()) for b, r, a in zip(B, rest, now)}


def load(fn, lod, tex, col, livery, check, hide=(), steer=0, swing=0, wrong=None):
    r = E.parse(fn).getroot()
    d = r.find("Drawable")
    names = [b.findtext("Name") for b in d.find("Skeleton/Bones")]
    mats = [make_mat(f"{fn[-20:]}{i}", s, tex, col, livery, check) for i, s in enumerate(d.find("ShaderGroup/Shaders"))]
    D = pose(d.find("Skeleton"), steer, swing)
    if len(names) == 1 and steer:                # Anbauteil am Lenker: dreht um die Lenkachse des Motorrads
        A = Matrix.Translation(Vector(bike.STEER)) @ Matrix.Rotation(bike.RAKE, 4, "X")
        D = {names[0]: np.array(A @ Matrix.Rotation(math.radians(steer), 4, "Z") @ A.inverted())}
    if wrong:                                    # Fehlerbild nachstellen: Bone folgt einem fremden Bone
        D[wrong[0]] = D[wrong[1]]
    DM = np.array([D[n] for n in names])
    jobs = [(d, (0, 0, 0), None)]
    ch = r.find("Physics/LOD1/Children")
    if ch is not None:
        T = r.find("Physics/LOD1/Transforms")
        for k, w in ((3, "wheel_lr"), (5, "wheel_lf")):
            jobs.append((ch[k].find("Drawable"), [float(x) for x in T[k].text.split()[12:15]], w))
    for dr, off, w in jobs:
        for m, g, c, i in geoms(dr.find("DrawableModels" + lod)):
            if "BlendIndices" in c and hide:
                hb = [names.index(h) for h in hide]
                i = i[~np.isin(c["BlendIndices"][i[:, 0], 2], hb)]
            if not len(i):
                continue
            me = bpy.data.meshes.new("m")
            pos, nor = c["Position"] + off, c["Normal"]
            if steer or swing:
                M4 = np.repeat(D[w or names[0]][None], len(pos), 0) if w or "BlendIndices" not in c else DM[c["BlendIndices"][:, 2].astype(int)]
                pos, nor = np.einsum("nij,nj->ni", M4[:, :3, :3], pos) + M4[:, :3, 3], np.einsum("nij,nj->ni", M4[:, :3, :3], nor)
            me.from_pydata(pos.tolist(), [], i.tolist())
            for k, u in (("uv0", "TexCoord0"), ("uv1", "TexCoord1")):
                if u in c:
                    uv = c[u][i.ravel()].copy()
                    uv[:, 1] = 1 - uv[:, 1]
                    me.uv_layers.new(name=k).data.foreach_set("uv", uv.astype(np.float32).ravel())
            a = me.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
            q = np.ones((len(c["Position"]), 4), np.float32)
            q[:, :3] = c["Colour0"][:, :1]/255
            a.data.foreach_set("color", q.ravel())
            me.shade_smooth()
            me.normals_split_custom_set_from_vertices(nor.tolist())
            me.materials.append(mats[int(g.find("ShaderIndex").get("value"))])
            bpy.context.collection.objects.link(bpy.data.objects.new("m", me))


hexc = lambda s: tuple((int(s[i:i+2], 16)/255)**2.2 for i in (0, 2, 4))


def main():
    out, views, rt, tex = sys.argv[1:5]
    o = dict(x.split("=") for x in sys.argv[5:])
    w = int(o.get("w", 1200))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    render.scene(w, int(w*float(o.get("asp", .68))), int(o.get("s", 24)))
    col = {1: hexc(o.get("c1", "B0100C")), 2: hexc(o.get("c2", o.get("c1", "B0100C"))), 4: hexc(o.get("c4", "C8CACC")), 6: hexc(o.get("c6", "141415")), 7: hexc(o.get("c7", "0A0A0B"))}
    ms = [m for m in o.get("mods", "").split(",") if m]
    hide = [b for m in ms for b in M.MODS[m][2]]
    lod = o.get("lod", "hi")
    lv = int(o.get("livery", 1))
    ps = dict(steer=float(o.get("steer", 0)), swing=float(o.get("swing", 0)), wrong=o["wrong"].split(":") if "wrong" in o else None)
    f = f"{rt}/simsons51_hi.yft.xml" if lod == "hi" else f"{rt}/simsons51.yft.xml"
    load(f, "High" if lod == "hi" else lod, tex, col, lv, "check" in o, hide, **ps)
    for m in ms:
        load(f"{rt}/simsons51_{m}.yft.xml", "High" if lod == "hi" else lod, tex, col, lv, "check" in o, steer=ps["steer"] if M.MODS[m][3] in ("forks_u", "forks_l", "handlebars") else 0)
    if "man" in o:
        import mannequin
        for p in mannequin.parts():
            render.to_object(p)
    for v in views.split(","):
        render.camera(v)
        bpy.context.scene.render.filepath = out.replace("%", v)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
