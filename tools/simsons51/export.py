"""Exportiert Modell, Tuningteile und Texturen als CodeWalker-XML (danach per cwcli in YFT/YTD gewandelt).

python export.py ausgabe body0|body1|...|mods:a,b|assemble
"""
import json
import math
import os
import pickle
import sys
import zlib
import numpy as np
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bike
import mapping
import mods
from bike import BONES, W, REAR_AXLE, FRONT_AXLE, SEAT_F, LIGHT_ID

MODEL = "simsons51"
T = MODEL + "_"
MUD, GLASS, WHITE = "vehicle_genericmud_car", "vehicle_generic_glassdirt", "vehicle_generic_smallspecmap"

# ------------------------------------------------------------------ Shader
ENV = [("envEffTexTileUV", 8), ("envEffScale", 1, .001), ("envEffThickness", 25)]
DIRT = [("dirtColor", .231372, .223529, .203921), ("dirtLevelMod", 1, 1, 1, 1)]
DMG = [("DamagedWheelOffsets", "A", 2), ("DamageTextureOffset", 0), ("DamageMultiplier", 0), ("BoundRadius", 0)]


def mesh_sh(d, n, s, col=(2, 5, 5), refl=.45):
    return ("vehicle_mesh", 0, "PNCTTX", [("DiffuseSampler", d), ("DamageSampler", None), ("DirtSampler", MUD), ("BumpSampler", n), ("SpecSampler", s), *ENV,
            ("reflectivePower", refl), ("specular2Color_DirLerp", 0, .5), *DIRT, ("matDiffuseColor", *col), *DMG])


def paint_sh(col):
    return ("vehicle_paint1", 0, "PNCTT", [("DiffuseSampler", WHITE), ("DamageSampler", None), ("DirtSampler", MUD), ("SpecSampler", WHITE), *ENV, ("reflectivePower", PAINT_REFL),
            ("specular2Color_DirLerp", 0, .5), ("specMapIntMask", 1), ("specularIntensityMult", .15), ("specularFalloffMult", 180), ("specularFresnel", .97), *DIRT, ("matDiffuseColor", *col), *DMG])


def livery_sh(col):
    return ("vehicle_paint3", 0, "PNCTT", [("DiffuseSampler", WHITE), ("DamageSampler", None), ("DiffuseSampler2", T + "sign_1"), ("DirtSampler", MUD), ("SpecSampler", WHITE), *ENV,
               ("diffuse2SpecMod", 8), ("reflectivePower", PAINT_REFL), ("specular2Color_DirLerp", 0, .5), ("specMapIntMask", 1), ("specularIntensityMult", .15), ("specularFalloffMult", 180),
               ("specularFresnel", .97), *DIRT, ("matDiffuseColor2", 1, 1, 1), ("matDiffuseColor", *col), *DMG])


def tire_sh(d, n, s, col, refl=.45):
    return ("vehicle_tire", 0, "PNCTTX", [("DiffuseSampler", d), ("DirtSampler", MUD), ("BumpSampler", n), ("SpecSampler", s), *ENV, ("reflectivePower", refl),
            ("specular2Color_DirLerp", 0, .5), *DIRT, ("matDiffuseColor", *col), ("matWheelWorldViewProj", "A", 4), ("matWheelWorld", "A", 4),
            ("tyreDeformParams2", .262, 1495.05), ("tyreDeformParams", 0, 0, 0, 1)])


FLAT = T + "flat_n"
PAINT_REFL = .80        # Umgebungsspiegelung im Lack; Serienfahrzeuge liegen bei .45, Chrom hier bei 1
SHADERS = {
    "livery": livery_sh((2, 1, 1)), "livery2": livery_sh((2, 2, 2)),        # Tank: Primaerfarbe, Seitendeckel: Sekundaerfarbe
    "paint": paint_sh((2, 1, 1)), "paint2": paint_sh((2, 2, 2)),
    "frame": paint_sh((2, 7, 7)),        # Rahmen: Armaturenbrettfarbe
    "detail": mesh_sh(T + "detail", FLAT, T + "detail_s", refl=1), "alu": mesh_sh(T + "alu", T + "alu_n", T + "alu_s", refl=.6),
    "rubber": mesh_sh(T + "rubber", T + "rubber_n", T + "rubber_s"), "seat": mesh_sh(T + "seat", T + "seat_n", T + "seat_s", (2, 6, 6)),        # Sitzbank: Innenraumfarbe
    "carbon": mesh_sh(T + "carbon", FLAT, T + "carbon_s"), "decal": mesh_sh(T + "decals", FLAT, T + "rubber_s"),
    "tyre": tire_sh(T + "tyre", T + "tyre_n", T + "tyre_s", (2, 5, 5)), "rim": tire_sh(WHITE, FLAT, T + "rim_s", (2, 4, 4)),
    "wheel_detail": tire_sh(T + "detail", FLAT, T + "detail_s", (2, 5, 5), 1), "wheel_alu": tire_sh(T + "alu", T + "alu_n", T + "alu_s", (2, 5, 5), .6),        # Speichen, Nabe, Ventil
    "dial": ("vehicle_dash_emissive_opaque", 0, "PNCT", [("DiffuseSampler", T + "dials"), ("DamageSampler", None), ("SpecSampler", T + "rubber_s"), *ENV, ("reflectivePower", .5),
             ("specMapIntMask", 1), ("matDiffuseColor", 2, 5, 5), *DMG]),
    "plate": ("vehicle_licenseplate", 0, "PNCTTX", [("DamageSampler", None), ("DirtSampler", MUD), ("PlateBgSampler", "plate01"), ("PlateBgBumpSampler", "plate01_n"),
              ("FontSampler", "vehicle_generic_plate_font"), ("FontNormalSampler", "vehicle_generic_plate_font_n"), ("DistEpsilonScaleMin", 10, 10), ("DistMapCenterVal", .5), ("FontNormalScale", 5),
              ("LicensePlateFontTint", 1, 1, 1), ("LicensePlateFontExtents", .043, .38, .944627, .840627), ("NumLetters", 16, 4), ("LetterSize", .0625, .25), ("LetterIndex2", 63, 63, 62),
              ("LetterIndex1", 10, 21, 10, 23), *ENV, ("reflectivePower", .45), ("bumpiness", 5), *DIRT, ("matDiffuseColor", 1, 1, 1), *DMG]),
    "light": ("vehicle_lightsemissive", 1, "PNCTT", [("DiffuseSampler", T + "lights"), ("DamageSampler", None), ("DirtSampler", GLASS), ("SpecSampler", WHITE), *ENV, ("reflectivePower", .5),
              ("specMapIntMask", 1), *DIRT, ("dimmerSetPacked", "A", 5), ("emissiveMultiplier", 4), ("matDiffuseColor", .7058824, .7058824, .7058824), *DMG]),
    "glass": ("vehicle_vehglass", 1, "PNCTTT", [("DiffuseSampler", T + "glass"), ("DamageSampler", None), ("DirtSampler", GLASS), ("SpecSampler", WHITE), *ENV, ("reflectivePower", .8),
              ("specMapIntMask", 1), *DIRT, ("matDiffuseColor", .8, .8, .8), *DMG]),
}
ORDER = list(SHADERS)


# ------------------------------------------------------------------ Skelett
def h16(s):
    """Bone-Tag des Spiels: ElfHash % 0xFE8F + 0x170 ueber den Namen in Grossbuchstaben."""
    h = 0
    for c in s.upper():
        h = ((h << 4) + ord(c)) & 0xffffffff
        g = h & 0xf0000000
        if g:
            h ^= g >> 24
        h &= ~g & 0xffffffff
    return h % 0xFE8F + 0x170


def qx(a):
    return (math.sin(a/2), 0.0, 0.0, math.cos(a/2))


def bone_table(bones):
    idx = {b[0]: i for i, b in enumerate(bones)}
    rows = []
    for i, (n, par, pos, rx) in enumerate(bones):
        pos = np.asarray(pos, float)
        pi = idx[par] if par else -1
        if par:
            _, _, pp, pr = bones[pi]
            c, s = math.cos(-pr), math.sin(-pr)
            d = pos - np.asarray(pp, float)
            loc = np.array([d[0], c*d[1] - s*d[2], s*d[1] + c*d[2]])
            q = qx(rx - pr)
        else:
            loc, q = pos, qx(rx)
        sib = next((j for j in range(i+1, len(bones)) if bones[j][1] == par), -1) if par else -1
        rows.append((n, i, pi, sib, loc, q))
    return rows


MOVING = {"chassis": "RotX, RotY, RotZ, TransX, TransY, TransZ, Unk0", "wheel_lf": "RotX, RotY, RotZ, TransX, TransY, TransZ, Unk0", "wheel_lr": "RotX, RotY, RotZ, TransX, TransY, TransZ, Unk0",
          "swingarm": "RotX, RotY, RotZ, Unk0", "forks_u": "RotX, RotY, RotZ, Unk0", "forks_l": "RotX, RotY, RotZ, Unk0", "handlebars": "RotX, RotY, RotZ, Unk0"}


def depth_first(bones):
    """Kinder direkt hinter die Eltern sortieren."""
    out = []

    def go(p):
        for b in bones:
            if b[1] == p:
                out.append(b)
                go(b[0])
    go(None)
    return out


SK = depth_first(BONES)
BI = {b[0]: i for i, b in enumerate(SK)}


def signature(bones):
    """Kennzahlen des Skeletts. Das Spiel merkt sich damit Bone-Zuordnungen, sie muessen also zu genau diesem Skelett gehoeren."""
    t = [(h16(n) if i else 0, p, MOVING.get(n, ""), *(f"{x:.5f}" for x in (*loc, *q))) for n, i, p, s, loc, q in bone_table(bones)]
    return tuple(zlib.crc32(repr([r[:k] for r in t]).encode()) for k in (3, 2, 99))


def skeleton_xml(bones, root_tag0=True):
    o = ["<Skeleton><Unknown1C value=\"16777216\" /><Unknown50 value=\"%d\" /><Unknown54 value=\"%d\" /><Unknown58 value=\"%d\" /><Bones>" % (
        signature(bones) if len(bones) > 1 else (2139062143,)*3)]
    for n, i, p, s, t, q in bone_table(bones):
        tag = 0 if i == 0 else h16(n)
        fl = MOVING.get(n, "RotX, RotY, RotZ") if i else MOVING["chassis"]
        o.append(f'<Item><Name>{n}</Name><Tag value="{tag}" /><Index value="{i}" /><ParentIndex value="{p}" /><SiblingIndex value="{s}" /><Flags>{fl}</Flags>'
                 f'<Translation x="{t[0]:.7g}" y="{t[1]:.7g}" z="{t[2]:.7g}" /><Rotation x="{q[0]:.8g}" y="{q[1]:.8g}" z="{q[2]:.8g}" w="{q[3]:.8g}" />'
                 '<Scale x="1" y="1" z="1" /><TransformUnk x="0" y="4" z="-3" w="0" /></Item>')
    o.append("</Bones></Skeleton>")
    return "".join(o)


# ------------------------------------------------------------------ Geometrie
def corner_normals(m, ang=35):
    me = bpy.data.meshes.new("t")
    me.from_pydata([tuple(q) for q in m.v], [], m.f)
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(ang))
    n = np.empty(len(me.loops)*3, np.float32)
    me.corner_normals.foreach_get("vector", n)
    li = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", li)
    me.calc_loop_triangles()
    t = np.empty(len(me.loop_triangles)*3, np.int32)
    me.loop_triangles.foreach_get("loops", t)
    bpy.data.meshes.remove(me)
    return li, n.reshape(-1, 3), t.reshape(-1, 3)


def hemi(k):
    i = np.arange(k) + .5
    z = np.sqrt(1 - i/k)
    p = i*2.399963
    r = np.sqrt(1 - z*z)
    return np.stack([r*np.cos(p), r*np.sin(p), z], 1)


def occluder(parts):
    v, f, o = [], [], 0
    for p, off in parts:
        v += [Vector(q) for q in p.mesh.v + np.asarray(off)]
        f += [tuple(i + o for i in q) for q in p.mesh.f]
        o += len(p.mesh.v)
    return BVHTree.FromPolygons(v, f)


def ambient(tree, P, N, rays=18, dist=.30):
    """Umgebungsverdeckung je Punkt, 0..1. Gleiche Punkte (4 mm, grobe Richtung) werden nur einmal berechnet."""
    key = np.concatenate([np.round(P/.004), np.round(N*3)], 1).astype(np.int32)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    D = hemi(rays)
    res = np.ones(len(first))
    for j, i in enumerate(first):
        n = N[i]
        a = np.array([1.0, 0, 0]) if abs(n[0]) < .8 else np.array([0, 1.0, 0])
        x = np.cross(n, a)
        x /= np.linalg.norm(x) + 1e-9
        y = np.cross(n, x)
        dirs = D[:, :1]*x + D[:, 1:2]*y + D[:, 2:]*n
        o = Vector(P[i] + n*.0025)
        s = 0.0
        for d in dirs:
            h = tree.ray_cast(o, Vector(d), dist)[3]
            if h is not None:
                s += 1 - .55*h/dist
        res[j] = 1 - s/rays
    return res[inv.ravel()]


def geometry(parts, tree, bone_index):
    """parts: [(Part, Versatz)] -> {Shader: Tabellen}"""
    acc = {}
    for p, off in parts:
        li, n, tri = corner_normals(p.mesh)
        P = p.mesh.v[li]
        uv0 = np.array([c for f in mapping.final_uv(p) for c in f], float)
        k = mapping.shader(p)
        # Schmutz-UV: weiche Planarprojektion
        uv1 = uv0.copy() if k.startswith("livery") else np.stack([(P + off)[:, 1]*.9 + P[:, 0]*.35, (P + off)[:, 2]*.9 + P[:, 0]*.35], 1)
        if k == "plate":
            uv1 = uv0*.2
        if k.startswith("livery"):
            uv0 = np.stack([(P + off)[:, 1]*.9 + P[:, 0]*.35, (P + off)[:, 2]*.9 + P[:, 0]*.35], 1)
        G = P + np.asarray(off)
        ao = ambient(tree, G, n) if tree else np.ones(len(P))
        if p.light:
            col = np.tile([255, 255, 0, LIGHT_ID[p.light]], (len(P), 1))
        else:
            r = np.clip(70 + 185*ao, 205 if k == "wheel_detail" else 0, 255).round()        # duenne Speichen nicht im Schatten der Felge versinken lassen
            col = np.stack([r, np.full_like(r, 255), np.full_like(r, 255), np.full_like(r, 255)], 1)
        a = acc.setdefault(k, [[], [], 0])
        a[0].append(np.concatenate([P, n, col, uv0, uv1, np.full((len(P), 1), bone_index(p.bone))], 1))
        a[1].append(tri + a[2])
        a[2] += len(P)
    out = {}
    for k, (tb, tr, _) in acc.items():
        t = np.concatenate(tb)
        tr = np.concatenate(tr)
        r = np.concatenate([np.round(t[:, :3], 5), np.round(t[:, 3:6], 2), t[:, 6:10], np.round(t[:, 10:14], 4), t[:, 14:]], 1)
        _, first, inv = np.unique(r, axis=0, return_index=True, return_inverse=True)
        t, tr = t[first], inv.ravel()[tr]
        # entartete Dreiecke entfernen
        a = np.linalg.norm(np.cross(t[tr[:, 1], :3] - t[tr[:, 0], :3], t[tr[:, 2], :3] - t[tr[:, 0], :3]), axis=1)
        tr = tr[(a > 1e-10) & (tr[:, 0] != tr[:, 1]) & (tr[:, 1] != tr[:, 2]) & (tr[:, 0] != tr[:, 2])]
        used, inv = np.unique(tr, return_inverse=True)
        t, tr = t[used], inv.reshape(-1, 3)
        # Reihenfolge fuer den Vertex-Cache: nach erster Verwendung
        order = np.argsort(np.unique(tr.ravel(), return_index=True)[1])
        rank = np.empty_like(order)
        rank[order] = np.arange(len(order))
        out[k] = (t[order], rank[tr])
    return out


def tangents(t, tr, u=10):
    P, N, uv = t[:, :3], t[:, 3:6], t[:, u:u+2]
    e1, e2 = P[tr[:, 1]] - P[tr[:, 0]], P[tr[:, 2]] - P[tr[:, 0]]
    d1, d2 = uv[tr[:, 1]] - uv[tr[:, 0]], uv[tr[:, 2]] - uv[tr[:, 0]]
    det = d1[:, 0]*d2[:, 1] - d1[:, 1]*d2[:, 0]
    det = np.where(np.abs(det) < 1e-12, 1e-12, det)[:, None]
    T_ = (e1*d2[:, 1:] - e2*d1[:, 1:])/det
    B_ = (e2*d1[:, :1] - e1*d2[:, :1])/det
    T_ /= np.linalg.norm(T_, axis=1)[:, None] + 1e-12
    B_ /= np.linalg.norm(B_, axis=1)[:, None] + 1e-12
    A, B = np.zeros_like(P), np.zeros_like(P)
    for i in range(3):
        np.add.at(A, tr[:, i], T_)
        np.add.at(B, tr[:, i], B_)
    A -= N*(A*N).sum(1)[:, None]
    l = np.linalg.norm(A, axis=1)
    bad = l < 1e-6
    alt = np.cross(N, np.where(np.abs(N[:, :1]) < .8, [[1.0, 0, 0]], [[0, 1.0, 0]]))
    A = np.where(bad[:, None], alt, A)
    A /= np.linalg.norm(A, axis=1)[:, None] + 1e-12
    w = np.where((np.cross(N, A)*B).sum(1) < 0, -1, 1)
    return np.concatenate([A, w[:, None]], 1)


def fmt(a, f):
    return [" ".join(f % v for v in r) for r in a]


def geometry_xml(k, t, tr, skinned, nb, sidx):
    lay = SHADERS[k][2]
    cols, tags = [fmt(t[:, :3], "%.6g")], ["Position"]
    if skinned:
        cols += [["0 0 255 0"]*len(t), ["0 0 %d 0" % b for b in t[:, 14].astype(int)]]
        tags += ["BlendWeights", "BlendIndices"]
    cols += [fmt(t[:, 3:6], "%.4g"), fmt(t[:, 6:10].astype(int), "%d"), fmt(t[:, 10:12], "%.6g")]
    tags += ["Normal", "Colour0", "TexCoord0"]
    if "TT" in lay:
        cols.append(fmt(t[:, 12:14], "%.6g"))
        tags.append("TexCoord1")
    if "TTT" in lay:
        cols.append(fmt(t[:, 12:14], "%.6g"))
        tags.append("TexCoord2")
    if "X" in lay:
        cols.append(fmt(tangents(t, tr), "%.4g"))
        tags.append("Tangent")
    lo, hi = t[:, :3].min(0), t[:, :3].max(0)
    b = lambda n, v: f'<{n} x="{v[0]:.6g}" y="{v[1]:.6g}" z="{v[2]:.6g}" w="{v[0]:.6g}" />'
    bid = "<BoneIDs>%s</BoneIDs>" % ", ".join(map(str, range(nb))) if skinned else ""
    return (f'<Item><ShaderIndex value="{sidx[k]}" />{b("BoundingBoxMin", lo)}{b("BoundingBoxMax", hi)}{bid}<VertexBuffer><Flags value="0" /><Layout type="GTAV1">'
            + "".join(f"<{x} />" for x in tags) + "</Layout><Data>\n" + "\n".join("   ".join(r) for r in zip(*cols)) + "\n</Data></VertexBuffer><IndexBuffer><Data>\n"
            + " ".join(map(str, tr.ravel().tolist())) + "\n</Data></IndexBuffer></Item>")


def chunks(t, tr, lim=60000):
    """Teilt grosse Netze, da ein Index nur 16 Bit hat."""
    if len(t) <= lim:
        return [(t, tr)]
    c = t[tr[:, 0], 1]
    m = c < np.median(c)
    out = []
    for q in (tr[m], tr[~m]):
        u, inv = np.unique(q, return_inverse=True)
        out += chunks(t[u], inv.reshape(-1, 3), lim)
    return out


def models_xml(tag, geos, skinned, nb, sidx):
    ks = [k for k in ORDER if k in geos]
    return (f'<{tag}><Item><RenderMask value="255" /><Flags value="{int(skinned)}" /><HasSkin value="{int(skinned)}" /><BoneIndex value="0" /><Unknown1 value="{nb if skinned else 0}" />'
            "<Geometries>" + "".join(geometry_xml(k, t, tr, skinned, nb, sidx) for k in ks for t, tr in chunks(*geos[k])) + f"</Geometries></Item></{tag}>")


def shader_xml(keys):
    o = ["<ShaderGroup><Shaders>"]
    for k in keys:
        n, b, _, ps = SHADERS[k]
        o.append(f'<Item><Name>{n}</Name><FileName>{n}.sps</FileName><RenderBucket value="{b}" /><Parameters>')
        for p in ps:
            if len(p) == 2 and (p[1] is None or isinstance(p[1], str)):
                o.append(f'<Item name="{p[0]}" type="Texture" />' if p[1] is None else f'<Item name="{p[0]}" type="Texture"><Name>{p[1]}</Name></Item>')
            elif p[1] == "A":
                o.append(f'<Item name="{p[0]}" type="Array">' + '<Value x="0" y="0" z="0" w="0" />'*p[2] + "</Item>")
            else:
                v = list(p[1:]) + [0]*(5 - len(p))
                o.append(f'<Item name="{p[0]}" type="Vector" x="{v[0]:.9g}" y="{v[1]:.9g}" z="{v[2]:.9g}" w="{v[3]:.9g}" />')
        o.append("</Parameters></Item>")
    return "".join(o) + "</Shaders></ShaderGroup>"


LODS = ["High", "Medium", "Low", "VeryLow"]


def bounds_of(geos):
    p = np.concatenate([g[0][:, :3] for g in geos.values()])
    lo, hi = p.min(0), p.max(0)
    c = (lo + hi)/2
    return lo, hi, c, np.linalg.norm(p - c, axis=1).max()


def vec(n, v):
    return f'<{n} x="{v[0]:.7g}" y="{v[1]:.7g}" z="{v[2]:.7g}" />'


def drawable_xml(name, lods, bones, keys, skinned=True, matrix=((1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, 0)), matrices=False, dist=9998):
    sidx = {k: i for i, k in enumerate(keys)}
    if lods:
        lo, hi, c, r = bounds_of(lods[0])
    else:
        lo = hi = c = (0, 0, 0)
        r = 0
    if not skinned:
        c = (0, 0, 0)
    mt = "\n".join(" ".join(f"{x:.7g}" for x in q) for q in matrix)
    o = [f"<Drawable><Name>{name}</Name>" if name else "<Drawable><Name />", f"<Matrix>{mt}</Matrix>"]
    if matrices:
        o.append(f'<Matrices capacity="64"><Item id="0">{mt}</Item></Matrices>')
    o += [vec("BoundingSphereCenter", c), f'<BoundingSphereRadius value="{r:.7g}" />', vec("BoundingBoxMin", lo), vec("BoundingBoxMax", hi)]
    d = dist if lods else 0
    o += [f'<LodDist{n} value="{d}" />' for n in ("High", "Med", "Low", "Vlow")]
    o += [f'<Flags{n} value="{int(i < len(lods))}" />' for i, n in enumerate(("High", "Med", "Low", "Vlow"))]
    if name:
        o.append(shader_xml(keys))
        o.append(skeleton_xml(bones))
    nb = len(bones) if bones else 0
    o += [models_xml("DrawableModels" + LODS[i], g, skinned, nb, sidx) for i, g in enumerate(lods)]
    return "".join(o) + "</Drawable>", c, r


def fragment_xml(name, lods, bones, keys, physics=""):
    d, c, r = drawable_xml("skel", lods, bones, keys)
    ident = "<Item>1 0 0 0\n0 1 0 0\n0 0 1 0</Item>"
    return ('<?xml version="1.0" encoding="UTF-8"?>\n<Fragment>' + f"<Name>pack:/{name}</Name>" + vec("BoundingSphereCenter", c) + f'<BoundingSphereRadius value="{r:.7g}" />'
            '<UnknownB0 value="0" /><UnknownB8 value="0" /><UnknownBC value="0" /><UnknownC0 value="65280" /><UnknownC4 value="67" /><UnknownCC value="0" />'
            '<GravityFactor value="1" /><BuoyancyFactor value="1" />' + d + '<BoneTransforms unk="1">' + ident*len(bones) + "</BoneTransforms>" + physics + "<Lights /></Fragment>")


# ------------------------------------------------------------------ Physik
def hull(pts):
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({v for v in r["geom_interior"] if isinstance(v, bmesh.types.BMVert)} | {v for v in r["geom_unused"] if isinstance(v, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.index_update()
    v = np.array([q.co for q in bm.verts])
    f = [[q.index for q in x.verts] for x in bm.faces]
    vol = sum(np.dot(v[a], np.cross(v[b], v[c])) for a, b, c in f)/6
    if vol < 0:
        f, vol = [q[::-1] for q in f], -vol
    # Schwerpunkt und Einheitstraegheit
    com, I2 = np.zeros(3), np.zeros(3)
    for a, b, c in f:
        w = np.dot(v[a], np.cross(v[b], v[c]))/6
        s = v[a] + v[b] + v[c]
        com += w*s/4
        I2 += w*(s*s + v[a]**2 + v[b]**2 + v[c]**2)/20
    com /= vol
    I2 = I2/vol - com**2
    bm.free()
    return v, f, vol, com, np.array([I2[1]+I2[2], I2[0]+I2[2], I2[0]+I2[1]])


def mirror_pts(p):
    return [(s*x, *W(0, xr, h)[1:]) for x, xr, h in p for s in ((-1, 1) if x else (1,))]


HULL_REAR = mirror_pts([(.125, 470, .775), (.125, -200, .800), (.12, 470, .15), (.12, 200, .15), (.17, -160, .30), (.14, -200, .62), (.10, -430, .62), (.07, -425, .45), (.17, 300, .22)])
HULL_FRONT = mirror_pts([(.12, 480, .80), (.12, 860, .80), (.12, 480, .15), (.11, 760, .16), (.13, 860, .30), (.36, 770, 1.035), (.36, 860, 1.00), (.20, 860, 1.05), (.17, 1040, .84), (.08, 1125, .84), (.08, 1125, .72), (.16, 1040, .76)])


def physics_xml(name, wheel_lods, keys):
    D = 300.0
    bnd, chd, trs = [], [], []
    com_all, mass_all, inert = np.zeros(3), 0, []
    seat_c = SEAT_F + np.array([0, 0, .381])
    base = lambda lo, hi, bc, sc, r, mar, vol, I, mi: (vec("BoxMin", lo) + vec("BoxMax", hi) + vec("BoxCenter", bc) + vec("SphereCenter", sc) + f'<SphereRadius value="{r:.7g}" /><Margin value="{mar:.7g}" />'
        f'<Volume value="{vol:.7g}" />' + vec("Inertia", I) + f'<MaterialIndex value="{mi}" /><MaterialColourIndex value="0" /><ProceduralID value="0" /><RoomID value="0" /><PedDensity value="0" />'
        '<UnkFlags value="0" /><PolyFlags value="0" /><UnkType value="2" />')
    mat = lambda R, t, w, s=" ": "\n".join(" ".join(f"{x:.7g}" for x in list(R[i]) + [0]) for i in range(3)) + "\n" + " ".join(f"{x:.7g}" for x in list(t) + [w])
    I3 = np.eye(3)
    RS = np.array([[1.0, 0, 0], [0, 0, -1], [0, 1, 0]])
    ZL = vec("BoxCenter", (0, 0, 0))

    def add(kind, body, R, t, vol, I, group, tag, drawable, com):
        nonlocal com_all, mass_all
        bnd.append(f'<Item type="{kind}">' + body + f"<CompositeTransform>{mat(R, t, 1)}</CompositeTransform>")
        trs.append(f"<Item>{mat(R, t, 0)}</Item>")
        m = D*vol
        A = np.asarray(I)*m
        chd.append(f'<Item><GroupIndex value="{group}" /><BoneTag value="{tag}" /><PristineMass value="{m:.7g}" /><DamagedMass value="{m:.7g}" /><UnkFloat value="0" /><UnkVec x="0" y="0" z="0" w="0" />'
                   f'<InertiaTensor x="{A[0]:.7g}" y="{A[1]:.7g}" z="{A[2]:.7g}" w="{m*vol:.7g}" /><EventSet />{drawable}</Item>')
        inert.append((m, A, np.asarray(com, float), group))

    lo_all, hi_all = [], []
    for pts in (HULL_REAR, HULL_FRONT):
        v, f, vol, com, I = hull(pts)
        lo, hi = v.min(0), v.max(0)
        c = (lo + hi)/2
        body = base(lo, hi, c, com, np.linalg.norm(v - com, axis=1).max(), .04, vol, I, 0)
        geo = (vec("GeometryCenter", c) + '<UnkFloat1 value="1E-06" /><UnkFloat2 value="0.02" /><Materials><Item><Type value="116" /><ProceduralID value="0" /><RoomID value="0" /><PedDensity value="0" />'
               '<Flags>NONE</Flags><MaterialColourIndex value="0" /><Unk value="0" /></Item></Materials><Vertices>' + "\n".join(", ".join(f"{x:.7g}" for x in q - c) for q in v) + "</Vertices><Polygons>"
               + "".join(f'<Triangle m="0" v1="{a}" v2="{b}" v3="{d}" f1="0" f2="0" f3="0" />' for a, b, d in f) + "</Polygons>")
        add("Geometry", body, I3, (0, 0, 0), vol, I, 0, 0, drawable_xml("", [], None, [], matrices=True)[0], com)
        bnd[-1] += geo + "</Item>"
        lo_all.append(lo)
        hi_all.append(hi)
    Z = (0, 0, 0)
    add("Capsule", base((-.25, -.5, -.25), (.25, .5, .25), Z, Z, .61237246, .25, .163625, (.075625, .02875, .075625), 0), RS, seat_c, .163625, (.075625, .02875, .075625), 1, h16("seat_f"),
        drawable_xml("", [], None, [], matrix=(*RS.T, seat_c - SEAT_F))[0], seat_c)
    bnd[-1] += "</Item>"
    lo_all.append(seat_c - (.25, .25, .5))
    hi_all.append(seat_c + (.25, .25, .5))
    r, hw = bike.R_TYRE, .040
    vol = math.pi*r*r*hw*2
    I = ((3*r*r + 4*hw*hw)/12, r*r/2, (3*r*r + 4*hw*hw)/12)
    for g, (tag, ax, lods) in enumerate((("wheel_lr", REAR_AXLE, wheel_lods[1]), ("wheel_lf", FRONT_AXLE, wheel_lods[0])), 2):
        for _ in range(2):
            add("Disc", base((-hw, -r, -r), (hw, r, r), Z, Z, r, hw, vol, I, 0), I3, ax, vol, I, g, h16(tag), drawable_xml("", lods, None, keys, skinned=False, matrices=True)[0], ax)
            bnd[-1] += "</Item>"
        lo_all.append(ax - (hw, r, r))
        hi_all.append(ax + (hw, r, r))
    lo, hi = np.array([-.36, -.92, -.36]), np.array([.36, .72, .56])
    c, h = (lo + hi)/2, (hi - lo)/2
    vol = float(np.prod(h*2))
    I = np.array([h[1]**2 + h[2]**2, h[0]**2 + h[2]**2, h[0]**2 + h[1]**2])/3
    add("Box", base(-h, h, Z, Z, np.linalg.norm(h), .04, vol, I, 116), I3, c, vol, I, 4, h16("chassis_dummy"), drawable_xml("", [], None, [], matrix=((1, 0, 0), (0, 1, 0), (0, 0, 1), c))[0], c)
    bnd[-1] += "</Item>"
    lo_all.append(lo)
    hi_all.append(hi)
    M = sum(q[0] for q in inert)
    com = sum(q[0]*q[2] for q in inert)/M
    Itot = np.zeros(3)
    for m, A, p, _ in inert:
        d = (p - com)**2
        Itot += A + m*np.array([d[1]+d[2], d[0]+d[2], d[0]+d[1]])
    lo, hi = np.min(lo_all, 0), np.max(hi_all, 0)
    bc = (lo + hi)/2
    imax = max(q[1].max() for q in inert)
    gx = []
    for g, (n, par, k) in enumerate((("chassis", 255, .15626995), ("seat_f", 0, 1), ("wheel_lr", 0, 1), ("wheel_lf", 0, 1), ("chassis_dummy", 0, 1))):
        m = sum(q[0] for q in inert if q[3] == g)
        v = [("ParentIndex", par), ("GlassWindowIndex", 0), ("GlassFlags", 0), ("Strength", 100), ("ForceTransmissionScaleUp", .25), ("ForceTransmissionScaleDown", .25), ("JointStiffness", 0), ("MinSoftAngle1", -1),
             ("MaxSoftAngle1", 1), ("MaxSoftAngle2", 1), ("MaxSoftAngle3", 1), ("RotationSpeed", 0), ("RotationStrength", 0), ("RestoringStrength", 0), ("RestoringMaxTorque", 0), ("LatchStrength", 0),
             ("Mass", m), ("MinDamageForce", 100), ("DamageHealth", 1000), ("UnkFloat5C", 0)] + [(f"UnkFloat{x}", 1) for x in ("60", "64", "68", "6C", "70", "74", "78")] + [("UnkFloatA8", k)]
        gx.append(f"<Item><Name>{n}</Name>" + "".join(f'<{a} value="{b:.7g}" />' for a, b in v) + "</Item>")
    zero = "".join(vec(n, Z) for n in ("PositionOffset", "Unknown40", "Unknown50"))
    damp = "".join(vec("Damping" + n, (x,)*3) for n, x in (("LinearC", .02), ("LinearV", .02), ("LinearV2", .01), ("AngularC", .02), ("AngularV", .02), ("AngularV2", .01)))
    arch = (f'<Archetype><Name>{name}</Name><Mass value="{M:.7g}" /><MassInv value="{1/M:.7g}" /><Unknown48 value="1" /><Unknown4C value="150" /><Unknown50 value="6.2831855" /><Unknown54 value="1" />'
            + vec("InertiaTensor", Itot) + vec("InertiaTensorInv", 1/Itot) + '<Bounds type="Composite">'
            + base(lo, hi, bc, com, np.linalg.norm((hi-lo)/2) + np.linalg.norm(bc-com), 0, sum(q[0] for q in inert)/D, (1, 1, 1), 0) + "<Children>" + "".join(bnd) + "</Children></Bounds></Archetype>")
    return (f'<Physics><LOD1><Unknown14 value="{imax/10000:.7g}" /><Unknown18 value="{imax:.7g}" /><Unknown1C value="0" />' + zero + damp + arch + "<Transforms>" + "".join(trs) + "</Transforms><Groups>"
            + "".join(gx) + "</Groups><Children>" + "".join(chd) + "</Children></LOD1></Physics>")


# ------------------------------------------------------------------ Ablauf
def static_scene(drop=()):
    return [(p, (0, 0, 0)) for p in bike.stock_body(2) if p.bone not in drop] + [(p, ax) for f, ax in ((True, FRONT_AXLE), (False, REAR_AXLE)) for p in bike.stock_wheel(2, f)]


def stage_body(out, L):
    body = [(p, (0, 0, 0)) for p in bike.stock_body(L)]
    tree = occluder(static_scene()) if L < 4 else None
    g = geometry(body, tree, lambda b: BI[b])
    w = []
    for front in (True, False):
        ps = [(p, (0, 0, 0)) for p in bike.stock_wheel(L, front)]
        w.append(geometry(ps, occluder([(p, (0, 0, 0)) for p in bike.stock_wheel(min(L, 2), front)]) if L < 4 else None, lambda b: 0))
    pickle.dump((g, w), open(f"{out}/body{L}.pkl", "wb"))


def to_bone(t, bone):
    """Fahrzeugkoordinaten -> Koordinaten des Bones. Das Spiel setzt ein Tuningteil mit Lage und Neigung seines Bones an."""
    _, _, pos, rx = next(b for b in BONES if b[0] == bone)
    c, s = math.cos(rx), math.sin(rx)
    R = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])         # Bone -> Fahrzeug
    t = t.copy()
    t[:, :3] = (t[:, :3] - np.asarray(pos, float)) @ R
    t[:, 3:6] = t[:, 3:6] @ R
    return t


def stage_mods(out, names):
    for n in names:
        slot, fn, drop, bone, *_ = mods.MODS[n]
        name = f"{MODEL}_{n}"
        lods = []
        scene = static_scene(drop)
        for L in (0, 2, 3):
            _, ps = mods.build(n, L)
            if not ps:
                K = bike.Builder(3)          # unsichtbar kleines Platzhalterteil im Rahmenrohr
                ps = [bike.Part(bone, "black", K.box(W(0, 442, .330), (.004, .004, .004)))]
            ps = [(p, (0, 0, 0)) for p in ps]
            g = geometry(ps, occluder(scene + ps), lambda b: 0)
            lods.append({k: (to_bone(t, bone), tr) for k, (t, tr) in g.items()})
        keys = [k for k in ORDER if any(k in g for g in lods)]
        assert bone == "chassis" or n not in mods.TAIL
        b = [(name, None, (0, 0, 0), 0)] + ([("exhaust_3", name, mods.TAIL[n], 0)] if n in mods.TAIL else [])
        open(f"{out}/{name}.yft.xml", "w").write(fragment_xml(name, lods, b, keys))
        print(name, [sum(len(t[1]) for t in g.values()) for g in lods], keys)


def stage_assemble(out):
    B = [pickle.load(open(f"{out}/body{L}.pkl", "rb")) for L in range(5)]
    stats = {}
    for name, ls in ((MODEL, (1, 2, 3, 4)), (MODEL + "_hi", (0,))):
        lods = [B[L][0] for L in ls]
        wh = [[B[L][1][i] for L in ls] for i in (0, 1)]
        keys = [k for k in ORDER if any(k in g for g in lods) or any(k in g for q in wh for g in q)]
        open(f"{out}/{name}.yft.xml", "w").write(fragment_xml(name, lods, SK, keys, physics_xml(name, wh, keys)))
        tr = lambda g: sum(len(t[1]) for t in g.values())
        vt = lambda g: sum(len(t[0]) for t in g.values())
        stats[name] = [dict(dreiecke=tr(B[L][0]) + tr(B[L][1][0]) + tr(B[L][1][1]), vertices=vt(B[L][0]) + vt(B[L][1][0]) + vt(B[L][1][1]), max_vertices=max(len(t[0]) for g in (B[L][0], *B[L][1]) for t in g.values()), geometrien=len(B[L][0])) for L in ls]
    print(json.dumps(stats, indent=1))


def stage_ytd(out, texdir):
    tx = json.load(open(f"{texdir}/textures.json"))
    o = ['<?xml version="1.0" encoding="UTF-8"?>\n<TextureDictionary>']
    for n, (w, h, m, f) in sorted(tx.items()):
        o.append(f'<Item><Name>{n}</Name><Unk32 value="128" /><Usage>DEFAULT</Usage><UsageFlags>UNK24</UsageFlags><ExtraFlags value="0" /><Width value="{w}" /><Height value="{h}" />'
                 f'<MipLevels value="{m}" /><Format>D3DFMT_{f}</Format><FileName>{n}.dds</FileName></Item>')
    open(f"{out}/{MODEL}.ytd.xml", "w").write("".join(o) + "</TextureDictionary>")


if __name__ == "__main__":
    out, st = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    if st.startswith("body"):
        stage_body(out, int(st[4:]))
    elif st.startswith("mods:"):
        stage_mods(out, st[5:].split(","))
    elif st == "assemble":
        stage_assemble(out)
        stage_ytd(out, sys.argv[3])
