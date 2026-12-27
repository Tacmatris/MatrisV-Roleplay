"""Baut aus dem Passat-Variant-Mesh (CC-BY) ein GTA-V-Fahrzeugfragment.
Aufruf: python build_model.py <quelle.glb> <texturordner> <ausgabeordner>
Benoetigt: bpy, numpy, scipy, Sollumz (als Blender-Add-on aktivierbar)."""
import bpy, sys, os, math, numpy as np
from mathutils import Vector, Matrix
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import ConvexHull

SRC, TEX, OUT = [os.path.abspath(p) for p in sys.argv[1:4]]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.preferences.addon_enable(module='Sollumz')
from Sollumz.ydr.gta5.shader_materials import create_shader
from Sollumz.sollumz_properties import SollumType, LODLevel
from Sollumz.tools.blenderhelper import add_child_of_bone_constraint, create_empty_object, create_blender_object
from Sollumz.ybn.collision_materials import create_collision_material_from_index
from szio.gta5 import ShaderManager

S = 0.967                      # Quelle ist 3 % zu gross (Radstand 2,79 m)
YC, ZC = 0.115, 0.52 / S       # Ursprung: Mitte Radstand, 0,52 m ueber Boden
def T(p): return (np.asarray(p, float) - [0, YC, ZC]) * S

# ------------------------------------------------------------------ Quelle in Inseln zerlegen
bpy.ops.import_scene.gltf(filepath=SRC)
islands = []   # (obj, idx, tris[n,3,3])
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    n = o.name
    if n in ('Object_17', 'Object_18', 'Object_2'): continue   # Podest
    me = o.data; co = np.empty(len(me.vertices) * 3, 'f'); me.vertices.foreach_get('co', co)
    M = np.array(o.matrix_world); co = co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    lv = np.empty(len(me.loops), 'i'); me.loops.foreach_get('vertex_index', lv); tri = lv.reshape(-1, 3)
    _, w = np.unique(np.round(co, 4), axis=0, return_inverse=True); t = w.ravel()[tri]; m = t.max() + 1
    k, lab = connected_components(coo_matrix((np.ones(2 * len(t)), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), shape=(m, m)), directed=False)
    fl = lab[t[:, 0]]
    for i in range(k):
        f = fl == i
        if f.any(): islands.append((int(n[7:]), i, co[tri[f]].astype(float)))
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
print('Inseln', len(islands))

WY = {'f': 1.5575, 'r': -1.3275}; WZ = 0.355
FRONT_SPLIT, REAR_SPLIT = -0.115, -1.13
parts = {}      # (bone, mat, light) -> Liste von Dreiecksfeldern
def add(bone, mat, tris, light=255):
    if len(tris): parts.setdefault((bone, mat, light), []).append(np.asarray(tris, float))

def cut(tris, y):
    """Dreiecke an Ebene y teilen (fuer die durchgehende Seitenscheibe)."""
    import bmesh
    bm = bmesh.new()
    for t in tris: bm.faces.new([bm.verts.new(v) for v in t])
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, 1, 0))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    r = np.array([[v.co[:] for v in f.verts] for f in bm.faces]); bm.free()
    c = r[:, :, 1].mean(1) > y
    return r[c], r[~c]

BASEMAT = {14: 'paint', 13: 'chrome', 12: 'rim', 11: 'redreflector', 10: 'gloss', 6: 'matte', 7: 'plastic', 8: 'plastic',
           9: 'interior', 15: 'lampglass', 16: 'ind', 19: 'head', 20: 'rl', 21: 'rl', 22: 'led', 23: 'led', 3: 'lens', 4: 'redlens', 5: 'glass'}
wheel = []
for (ob, idx, t) in islands:
    p = t.reshape(-1, 3); lo, hi = p.min(0), p.max(0); c = (lo + hi) / 2; side = 'l' if c[0] < 0 else 'r'; dp = 'dside' if side == 'l' else 'pside'
    ax = min(abs(lo[0]), abs(hi[0])) if lo[0] * hi[0] > 0 else 0
    mat = BASEMAT[ob]
    # Raeder: alles innerhalb des Reifenradius um die Radachse
    hit = None
    for k, wy in WY.items():
        r = np.hypot(p[:, 1] - wy, p[:, 2] - WZ).max()
        if ax > 0.66 and r < 0.366: hit = k
    if hit:
        if hit == 'f' and side == 'r': wheel.append(('tire' if ob in (7, 8) else mat, t))
        continue
    if ob == 5:
        if idx in (3, 4):                                                 # Glasdach -> lackiertes Blechdach mit Dachhimmel darunter
            add('chassis', 'paint', t); add('chassis', 'interior', t[:, ::-1] * [1.06, 1, 1] - [0, 0, .022]); continue
        if idx == 1: add('windscreen', 'glass', t); continue
        if idx == 2: add('windscreen_r', 'glassdark', t); continue
        a, b = cut(t, FRONT_SPLIT); b, q = cut(b, REAR_SPLIT)
        add('window_%sf' % side, 'glass', a); add('window_%sr' % side, 'glassdark', b); add('window_%sm' % side, 'glassdark', q); continue
    if ob == 6 and idx == 13: add('chassis', 'paint', t); continue
    if ob == 9 and idx in (0, 65):                                         # Tuerverkleidung: ein Stueck ueber beide Tueren
        a, b = cut(t, FRONT_SPLIT); fr, f = cut(a, 1.03); b, bk = cut(b, -1.12)
        add('chassis', mat, fr); add(f'door_{dp}_f', mat, f); add(f'door_{dp}_r', mat, b); add('chassis', mat, bk); continue
    # Bauteil bestimmen
    if ax > 0.55 and lo[1] > -0.25 and hi[1] < 1.085 and lo[2] > 0.24 and c[1] > -0.1: bone = f'door_{dp}_f'
    elif ax > 0.55 and lo[1] > -1.2 and hi[1] < -0.02 and lo[2] > 0.24: bone = f'door_{dp}_r'
    elif hi[1] < -1.74 and max(abs(lo[0]), abs(hi[0])) < 0.745 and lo[2] > 0.5 and not (ax > 0.60): bone = 'boot'
    elif hi[1] < -1.5 and hi[2] < 0.79 and lo[2] < 0.36: bone = 'bumper_r'
    elif lo[1] > 1.1 and lo[2] > 0.66 and ob == 14: bone = 'bonnet'
    elif lo[1] > 1.75 and hi[2] < 0.72 and not (0.44 < ax and lo[2] > 0.5): bone = 'bumper_f'
    else: bone = 'chassis'
    if ob == 9 and lo[0] > -0.6 and hi[0] < -0.18 and lo[1] > 0.49 and hi[1] < 0.82 and lo[2] > 0.70 and hi[2] < 1.06: bone = 'steeringwheel'
    # Leuchten
    L = 0 if side == 'l' else 1
    if mat == 'head': add('chassis', 'light_white', t, 1 + L); continue
    if mat == 'ind': add('chassis', 'light_orange', t, 5 + L); continue
    if mat == 'rl':
        if c[1] > 0: add('chassis', 'light_white', t, 1 + L); continue
        zc = t[:, :, 2].mean(1); up = zc > 0.835 if c[1] and hi[2] - lo[2] > .05 else np.full(len(t), lo[2] > .86)
        add(bone, 'light_red', t[up], 3 + L); add(bone, 'light_red', t[~up], 9 + L); continue
    if mat == 'led':
        if ax > 0.60: add('chassis', 'light_orange', t, 7 + L)
        else: add('boot', 'light_white', t, 12 + L)
        continue
    if ob == 11 and abs(c[0]) < .1: add('boot', 'light_red', t, 11); continue
    if ob == 3 and 0.65 < c[1] < 0.95: mat = 'chrome'                     # Spiegelglas
    add(bone, mat, t)

# ------------------------------------------------------------------ Zusatzteile (Koordinaten der Quelle)
from mathutils.bvhtree import BVHTree
paint = np.concatenate([x for k, v in parts.items() if k[1] in ('paint', 'plastic', 'gloss') for x in v]).reshape(-1, 3)
bvh = BVHTree.FromPolygons([Vector(v) for v in paint], [(i, i + 1, i + 2) for i in range(0, len(paint), 3)])
def ray(o, d): h = bvh.ray_cast(Vector(o), Vector(d)); return h[0]
def box(c, s, bevel=0.0, rot=None, seg=2):
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=s, verts=bm.verts)
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=seg, affect='EDGES', profile=.5)
    if rot: bmesh.ops.rotate(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts); bmesh.ops.triangulate(bm, faces=bm.faces[:])
    r = np.array([[v.co[:] for v in f.verts] for f in bm.faces]); bm.free(); return r
def cyl(c, r1, r2, h, n=20, rot=None):
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r1, radius2=r2, depth=h)
    if rot: bmesh.ops.rotate(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts); bmesh.ops.triangulate(bm, faces=bm.faces[:])
    r = np.array([[v.co[:] for v in f.verts] for f in bm.faces]); bm.free(); return r
quads = {}   # (bone, mat, light) -> [(4 Ecken, uv-Rechteck)]
def quad(bone, mat, corners, light=255, uv=(0, 0, 1, 1)): quads.setdefault((bone, mat, light), []).append((np.array(corners, float), uv))

roofz = lambda x, y: ray((x, y, 3), (0, 0, -1)).z
BY = 0.02; bz = max(roofz(x, y) for x in (-.5, 0, .5) for y in (BY - .13, BY + .13))
Z0 = bz + 0.010
for sx in (-1, 1): add('extra_1', 'plastic', box((sx * .47, BY, bz - .004), (.07, .20, .04), .006))
add('extra_1', 'plastic', box((0, BY, Z0 + .008), (1.16, .30, .022), .008))
add('extra_1', 'plastic', box((0, BY, Z0 + .060), (.40, .27, .084), .012))               # Mittelteil
for sx in (-1, 1):
    add('extra_1', 'bluedome', box((sx * .390, BY, Z0 + .060), (.38, .29, .084), .024, seg=3))
    add('extra_1', 'plastic', box((sx * .575, BY, Z0 + .055), (.02, .24, .070), .006))
    for fy, base in ((1, 1), (-1, 3)):
        i = base + (0 if sx < 0 else 1)
        add(f'siren{i}', 'light_blue', box((sx * .390, BY + fy * .100, Z0 + .060), (.35, .100, .092), .020), 0)
def sign(bone, mat, y, fy, light=255, dz=0):
    a, b = (.19, -.19) if fy > 0 else (-.19, .19)
    z0, z1 = Z0 + .022, Z0 + .098
    quad(bone, mat, [(a, y, z0), (b, y, z0), (b, y, z1), (a, y, z1)], light)
sign('extra_1', 'sign_polizei', BY + .1365, 1)
sign('extra_1', 'sign_off', BY - .1365, -1)
sign('extra_2', 'sign_stop', BY - .1385, -1, 0)
sign('extra_3', 'sign_folgen', BY - .1385, -1, 0)
# Frontblitzer im Grill, Heckblitzer hinter der Heckscheibe
for sx, i in ((-1, 5), (1, 6)):
    h = ray((sx * .24, 4, .60), (0, -1, 0)); y = h.y + .012
    add('chassis', 'plastic', box((sx * .24, y - .008, .60), (.115, .02, .034), .004)); add(f'siren{i}', 'light_blue', box((sx * .24, y + .004, .60), (.10, .014, .024), .004), 0)
for sx, i in ((-1, 7), (1, 8)):
    add('boot', 'plastic', box((sx * .40, -1.985, 1.225), (.20, .03, .035), .004)); add(f'siren{i}', 'light_blue', box((sx * .40, -2.002, 1.225), (.18, .012, .025), .004), 0)
# Kennzeichen vorn und hinten im EU-Format 520 x 110
def plate(bone, z, fy):
    y = max((abs(ray((x, fy * 4, zz), (0, -fy, 0)).y) for x in (-.2, 0, .2) for zz in (z - .04, z, z + .04))) + .006
    W, H, E = .52 / S, .11 / S, .042 / S; s = -fy  # s: Leserichtung von links nach rechts
    add(bone, 'plastic', box((0, fy * (y - .004), z), (W + .012, .012, H + .012), .002))
    yy = fy * (y + .0035); x0 = -s * W / 2; x1 = x0 + s * E; x2 = s * W / 2
    P = lambda a, b: [(a, yy, z - H / 2), (b, yy, z - H / 2), (b, yy, z + H / 2), (a, yy, z + H / 2)]
    quad(bone, 'plate_eu', P(x0, x1)); quad(bone, 'plate', P(x1, x2), uv=(0.02, 0.13, 0.98, 0.65))
plate('bumper_f', .435, 1); plate('boot', .605, -1)
# Innenraum: Funk/Tablet, Anhaltekelle, Kofferraumausstattung, Trennung zur Karosserie
R = Matrix.Rotation(math.radians(-20), 3, 'X')
add('chassis', 'interior', box((.03, .70, .90), (.25, .018, .165), .006, R))
q = [R @ Vector(v) for v in ((-.115, -.0105, -.070), (.115, -.0105, -.070), (.115, -.0105, .070), (-.115, -.0105, .070))]
quad('chassis', 'mdt', [tuple(v + Vector((.03, .70, .90))) for v in q], 0)
add('chassis', 'interior', box((0, -1.62, .565), (1.16, 1.02, .03)))
add('chassis', 'interior', box((0, -1.09, .72), (1.16, .05, .34), .01))
for x, y, w, d, h, m in ((-.36, -1.45, .40, .50, .24, 'gearblue'), (.05, -1.40, .36, .42, .20, 'gearblack'), (.42, -1.45, .28, .52, .28, 'gearred')):
    add('chassis', m, box((x, y, .58 + h / 2), (w, d, h), .012)); add('chassis', 'interior', box((x, y - d / 2 - .006, .58 + h * .7), (.12, .012, .03), .004))
for k in range(3): add('chassis', 'gearorange', cyl((-.05, -1.86, .66 + k * .05), .085, .018, .16)); 
add('chassis', 'gearorange', box((-.05, -1.86, .588), (.20, .20, .016), .003))
# Motorraum und Unterboden
add('chassis', 'matte', box((0, 1.62, .50), (1.06, .62, .16), .02)); add('chassis', 'gearblack', box((-.02, 1.66, .61), (.56, .42, .07), .025, seg=3))
add('chassis', 'matte', box((.42, 1.80, .62), (.24, .18, .15), .01)); add('chassis', 'plastic', box((-.44, 1.72, .62), (.18, .30, .10), .02))
add('chassis', 'matte', box((0, 1.27, .52), (1.24, .03, .50)))
add('chassis', 'matte', box((0, .07, .175), (1.30, 4.3, .02)))

# ------------------------------------------------------------------ Texturen und Shader
def img(name):
    if name in bpy.data.images: return bpy.data.images[name]
    f = os.path.join(TEX, name + '.png')
    i = bpy.data.images.load(f) if os.path.exists(f) else bpy.data.images.new(name, 16, 16)   # fehlende kommen aus dem Spiel (Kennzeichen)
    i.name = name; return i
def shader(key, sps, tex, layer=None, col=None, **par):
    m = create_shader(sps + '.sps'); m.name = key
    for n in m.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.name in tex: n.image = img(tex[n.name]); n.texture_properties.embedded = False
    for k, v in par.items():
        n = m.node_tree.nodes.get(k)
        if n is None: print('Parameter fehlt', sps, k); continue
        for i, x in enumerate(v if isinstance(v, (tuple, list)) else (v,)): n.set(['X', 'Y', 'Z', 'W'][i], x)
    if layer: m.sz_paint_layer = layer
    return m
D, SP, N = 'polpassat_dirt', 'polpassat_spec', 'polpassat_flat_n'
def solid(key, tex, refl=.3, layer='DEFAULT', spec=.6, fall=60.):
    return shader(key, 'vehicle_paint1', {'DiffuseSampler': tex, 'DirtSampler': D, 'SpecSampler': SP}, layer, reflectivePower=refl, specularIntensityMult=spec, specularFalloffMult=fall)
def inter(key, tex): return shader(key, 'vehicle_interior2', {'DiffuseSampler': tex, 'SpecSampler': 'polpassat_specdark'}, 'DEFAULT', reflectivePower=.02)
def light(key, tex, mult): return shader(key, 'vehicle_lightsemissive', {'DiffuseSampler': tex, 'DirtSampler': D, 'SpecSampler': SP}, 'DEFAULT', emissiveMultiplier=mult)
def glass(key, tex, sps='vehicle_vehglass'): return shader(key, sps, {'DiffuseSampler': tex, 'DirtSampler': D, 'SpecSampler': SP}, 'DEFAULT', reflectivePower=.6)
INNER = 'vehicle_vehglass_inner' if ShaderManager.find_shader('vehicle_vehglass_inner.sps') else 'vehicle_vehglass'
C = 'polpassat_c_'
MATS = {
 'paint': shader('paint', 'vehicle_paint3', {'DiffuseSampler': C + 'white', 'DiffuseSampler2': 'polpassat_sign_1', 'DirtSampler': D, 'SpecSampler': SP}, 'PRIMARY', reflectivePower=.45),
 'chrome': solid('chrome', C + 'chrome', 1.0, spec=1., fall=200.), 'rim': solid('rim', C + 'silver', .5), 'gloss': solid('gloss', C + 'gloss', .5),
 'matte': solid('matte', C + 'matte', .02, spec=.1), 'plastic': solid('plastic', C + 'plastic', .08, spec=.2), 'redreflector': solid('redreflector', C + 'red', .4),
 'bluedome': solid('bluedome', C + 'blue', .5), 'gearblue': solid('gearblue', C + 'blue', .05), 'gearblack': solid('gearblack', C + 'gloss', .1),
 'gearred': solid('gearred', C + 'red', .05), 'gearorange': solid('gearorange', C + 'orange', .05), 'sign_polizei': solid('sign_polizei', 'polpassat_polizei', .1),
 'sign_off': solid('sign_off', C + 'gloss', .2), 'plate_eu': solid('plate_eu', 'polpassat_eu', .05),
 'interior': inter('interior', 'polpassat_interior'), 'lampglass': inter('lampglass', C + 'white'),
 'light_white': light('light_white', C + 'lampwhite', 6.), 'light_orange': light('light_orange', C + 'orange', 6.), 'light_red': light('light_red', C + 'red', 5.),
 'light_blue': light('light_blue', C + 'siren', 14.), 'sign_stop': light('sign_stop', 'polpassat_stop', 5.), 'sign_folgen': light('sign_folgen', 'polpassat_folgen', 5.), 'mdt': light('mdt', 'polpassat_mdt', 1.),
 'glass': glass('glass', 'polpassat_glass'), 'glassdark': glass('glassdark', 'polpassat_glassdark'),
 'lens': glass('lens', 'polpassat_lens', INNER), 'redlens': glass('redlens', 'polpassat_redlens', INNER),
 'tire': shader('tire', 'vehicle_tire', {'DiffuseSampler': 'polpassat_tire', 'DirtSampler': D, 'BumpSampler': N, 'SpecSampler': 'polpassat_specdark'}, 'DEFAULT', reflectivePower=.0),
 'plate': shader('plate', 'vehicle_licenseplate', {'PlateBgSampler': 'plate01', 'PlateBgBumpSampler': 'plate01_n', 'FontSampler': 'vehicle_generic_plate_font', 'FontNormalSampler': 'vehicle_generic_plate_font_n', 'DirtSampler': D},
                 'DEFAULT', DistEpsilonScaleMin=(10., 10., 0., 0.), DistMapCenterVal=.5, FontNormalScale=1., LicensePlateFontTint=(1., 1., 1., 1.), LicensePlateFontExtents=(.043, .38, .945, .841),
                 NumLetters=(16., 4.), LetterSize=(.0625, .0625), LetterIndex1=(10., 21., 10., 23.), LetterIndex2=(10., 23., 8., 1.)),
}

# ------------------------------------------------------------------ Skelett
def mean(bone, mats=None):
    p = np.concatenate([x for k, v in parts.items() if k[0] == bone and (not mats or k[1] in mats) for x in v]).reshape(-1, 3); return p.min(0), p.max(0)
B = []   # name, parent, pos (Quelle), rot, limit(achse, min, max)
def bone(n, par, pos, rot=None, lim=None): B.append((n, par, T(pos), rot, lim))
bone('chassis', None, (0, YC, ZC)); bone('bodyshell', 'chassis', (0, YC, ZC))
OPEN = 1.22
for sd, d, sg in (('l', 'dside', -1), ('r', 'pside', 1)):
    for fr, yh in (('f', 1.03), ('r', -.085)):
        lim = ('Z', -OPEN, 0) if sg < 0 else ('Z', 0, OPEN)
        bone(f'door_{d}_{fr}', 'chassis', (sg * .87, yh, .60), None, lim)
        lo, hi = mean(f'window_{sd}{fr}'); bone(f'window_{sd}{fr}', f'door_{d}_{fr}', (lo + hi) / 2)
        bone(f'handle_{d}_{fr}', f'door_{d}_{fr}', (sg * .93, yh - .95 if fr == 'f' else yh - .87, .83))
    lo, hi = mean(f'window_{sd}m'); bone(f'window_{sd}m', 'chassis', (lo + hi) / 2)
bone('bonnet', 'chassis', (0, 1.16, .945), None, ('X', 0, 1.0)); bone('boot', 'chassis', (0, -1.80, 1.36), None, ('X', -1.35, 0))
lo, hi = mean('windscreen'); bone('windscreen', 'chassis', (lo + hi) / 2); lo, hi = mean('windscreen_r'); bone('windscreen_r', 'boot', (lo + hi) / 2)
bone('bumper_f', 'chassis', (0, 2.2, .45)); bone('bumper_r', 'chassis', (0, -2.2, .5))
for n, k, sg in (('lf', 'f', -1), ('rf', 'f', 1), ('lr', 'r', -1), ('rr', 'r', 1)):
    bone(f'wheel_{n}', 'chassis', (sg * .805, WY[k], WZ)); bone(f'suspension_{n}', 'chassis', (sg * .60, WY[k], WZ)); bone(f'hub_{n}', f'wheel_{n}', (sg * .805, WY[k], WZ))
sw = np.concatenate([x for k, v in parts.items() if k[0] == 'steeringwheel' for x in v]); swp = sw.reshape(-1, 3)
rimtop, rimbot = swp[swp[:, 2].argmax()], swp[swp[:, 1] < .60][swp[swp[:, 1] < .60][:, 2].argmin()]
tilt = math.atan2(rimtop[1] - rimbot[1], rimtop[2] - rimbot[2]); swc = np.array([-.365, (rimtop[1] + rimbot[1]) / 2, (rimtop[2] + rimbot[2]) / 2])
print('Lenkrad', swc, 'Neigung', math.degrees(tilt)); bone('steeringwheel', 'chassis', swc, -tilt)
for n, p in {'seat_dside_f': (-.365, .10, .50), 'seat_pside_f': (.365, .10, .50), 'seat_dside_r': (-.37, -.76, .53), 'seat_pside_r': (.37, -.76, .53),
             'engine': (0, 1.65, .60), 'petroltank': (.3, -1.0, .35), 'petrolcap': (.90, -1.38, .86), 'exhaust': (-.56, -2.40, .27), 'exhaust_2': (.56, -2.40, .27), 'overheat': (.2, 1.9, .80), 'overheat_2': (-.2, 1.9, .80),
             'headlight_l': (-.70, 2.18, .63), 'headlight_r': (.70, 2.18, .63), 'taillight_l': (-.70, -2.28, .85), 'taillight_r': (.70, -2.28, .85), 'indicator_lf': (-.72, 2.2, .565), 'indicator_rf': (.72, 2.2, .565),
             'indicator_lr': (-.68, -2.28, .84), 'indicator_rr': (.68, -2.28, .84), 'brakelight_l': (-.70, -2.28, .80), 'brakelight_r': (.70, -2.28, .80), 'brakelight_m': (0, -2.0, 1.33),
             'reversinglight_l': (-.53, -2.34, .84), 'reversinglight_r': (.53, -2.34, .84), 'interiorlight': (0, .3, 1.30), 'platelight': (0, -2.42, .69), 'extra_1': (0, BY, Z0), 'extra_2': (0, BY - .1385, Z0 + .06), 'extra_3': (0, BY - .1385, Z0 + .06)}.items():
    bone(n, 'chassis', p)
for i in range(1, 9): lo, hi = mean(f'siren{i}'); bone(f'siren{i}', 'boot' if i > 6 else 'chassis', (lo + hi) / 2)

arm = bpy.data.armatures.new('polpassat'); frag = bpy.data.objects.new('polpassat', arm); bpy.context.scene.collection.objects.link(frag); frag.sollum_type = SollumType.FRAGMENT
bpy.context.view_layer.objects.active = frag; bpy.ops.object.mode_set(mode='EDIT')
for n, par, pos, rot, lim in B:
    e = arm.edit_bones.new(n); e.head = pos; e.tail = Vector(pos) + Vector((0, .05, 0)); e.roll = 0
    if rot: e.matrix = Matrix.Translation(pos) @ Matrix.Rotation(rot, 4, 'X')
    if par: e.parent = arm.edit_bones[par]
bpy.ops.object.mode_set(mode='OBJECT')
allf = lambda b, f: b.bone_properties.set_flags_enum(f)
for n, par, pos, rot, lim in B:
    allf(arm.bones[n], 0x77)
    if lim:
        c = frag.pose.bones[n].constraints.new('LIMIT_ROTATION'); c.owner_space = 'LOCAL'; c.use_limit_x = c.use_limit_y = c.use_limit_z = True
        setattr(c, 'min_' + lim[0].lower(), lim[1]); setattr(c, 'max_' + lim[0].lower(), lim[2])
BPOS = {b[0]: b[2] for b in B}
drw = create_empty_object(SollumType.DRAWABLE, 'polpassat.drawable'); drw.parent = frag

# ------------------------------------------------------------------ Mesh je LOD
#  Stufe: (Reduktion, kleinste Insel in m, Karosserie-Reduktion)
LODS = {LODLevel.VERYHIGH: (.30, 0, .62), LODLevel.HIGH: (.115, .03, .30), LODLevel.MEDIUM: (.055, .10, .12), LODLevel.LOW: (.03, .35, .03), LODLevel.VERYLOW: (.02, .7, .010)}
KEEP = {'light_blue', 'bluedome', 'gearblue', 'gearblack', 'gearred', 'gearorange'}
# --- Livery-Atlas 2048 x 2048: Seiten 418 px/m, Rest 300 px/m (siehe make_textures.py)
Y0, Y1, Z_ = -2.50, 2.29, .06
def livery_uv(P, Nn):
    """P [n,3,3] Fahrzeugkoordinaten ueber Boden (m), Nn [n,3] Flaechennormalen."""
    x, y, z = P[..., 0], P[..., 1], P[..., 2] ; px = np.zeros(P.shape[:2]); py = np.zeros_like(px)
    a = np.abs(Nn); top = (a[:, 2] > np.where(y.mean(1) < -1.95, .88, .60)) & (z.mean(1) > .6); sidef = ~top & (a[:, 0] >= a[:, 1] * .8); rest = ~top & ~sidef
    l, r = sidef & (Nn[:, 0] < 0), sidef & (Nn[:, 0] >= 0); f, h = rest & (Nn[:, 1] > 0), rest & (Nn[:, 1] <= 0)
    K, k = 418, 300; g = lambda m: m[:, None]
    px = np.where(g(l), (Y1 - y) * K, px); py = np.where(g(l), 600 - (z - Z_) * K, py)           # linke Seite: Front links im Bild
    px = np.where(g(r), (y - Y0) * K, px); py = np.where(g(r), 1200 - (z - Z_) * K, py)
    px = np.where(g(top), (y - Y0) * k, px); py = np.where(g(top), 1490 + x * k, py)
    px = np.where(g(f), 1765 - x * k, px); py = np.where(g(f), 1500 - (z - .05) * k, py)
    px = np.where(g(h), 1765 + x * k, px); py = np.where(g(h), 1960 - (z - .05) * k, py)
    return np.stack([px / 2048, 1 - py / 2048], -1)

def to_mesh(name, tris, weld=2e-4):
    p = tris.reshape(-1, 3); _, i, w = np.unique(np.round(p / weld).astype(np.int64), axis=0, return_index=True, return_inverse=True); f = w.ravel().reshape(-1, 3)
    ok = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2]); me = bpy.data.meshes.new(name); me.from_pydata(p[i].tolist(), [], f[ok].tolist()); me.validate(); return me
def arr(me):
    me.calc_loop_triangles(); v = np.empty(len(me.vertices) * 3, 'f'); me.vertices.foreach_get('co', v); t = np.empty(len(me.loop_triangles) * 3, 'i'); me.loop_triangles.foreach_get('vertices', t); return v.reshape(-1, 3)[t].reshape(-1, 3, 3)
def reduce(tris, ratio, solid_t=None):
    me = to_mesh('tmp', tris); o = bpy.data.objects.new('tmp', me); bpy.context.scene.collection.objects.link(o)
    if ratio < 1: d = o.modifiers.new('d', 'DECIMATE'); d.ratio = ratio; d.use_collapse_triangulate = True
    if solid_t: s = o.modifiers.new('s', 'SOLIDIFY'); s.thickness = solid_t; s.offset = -1
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); m2 = bpy.data.meshes.new_from_object(ev); r = arr(m2)
    bpy.data.objects.remove(o); bpy.data.meshes.remove(me); bpy.data.meshes.remove(m2); return r

def assemble(name, items, local=None):
    """items: [(tris, mat, bone, light, uv oder None)] -> Mesh mit UVs, Farben, Normalen und Vertexgruppen"""
    mats = sorted({i[1] for i in items}); vs, fs, mi, uv0, uv1, col, grp = [], [], [], [], [], [], []; off = 0
    for tris, mat, bn, light, uv in items:
        P = tris.reshape(-1, 3); _, i, w = np.unique(np.round(P / 2e-4).astype(np.int64), axis=0, return_index=True, return_inverse=True); f = w.ravel().reshape(-1, 3)
        ok = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2]); f = f[ok]; tr = tris[ok]
        if not len(f): continue
        n = np.cross(tr[:, 1] - tr[:, 0], tr[:, 2] - tr[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        G = tr + [0, 0, .52 if local is None else 0]
        ax = np.abs(n).argmax(1); ij = np.array([[1, 2], [0, 2], [0, 1]])[ax]
        planar = np.stack([np.take_along_axis(tr, ij[:, None, :1].repeat(3, 1), 2)[..., 0], np.take_along_axis(tr, ij[:, None, 1:].repeat(3, 1), 2)[..., 0]], -1)
        u0 = uv[ok] if uv is not None else planar * 1.5
        if mat == 'tire':
            a = np.arctan2(tr[..., 1], tr[..., 2]); a = np.where(a - a[:, :1] > np.pi, a - 2 * np.pi, a); a = np.where(a - a[:, :1] < -np.pi, a + 2 * np.pi, a)
            u0 = np.stack([a / (2 * np.pi) * 12, (np.hypot(tr[..., 1], tr[..., 2]) - .22) / .125], -1)
        u1 = livery_uv(G, n) if mat == 'paint' else planar * .5
        vs.append(P[i]); fs.append(f + off); mi.append(np.full(len(f), mats.index(mat))); uv0.append(u0); uv1.append(u1); col.append(np.full(len(f) * 3, light)); grp.append((bn, off, len(i))); off += len(i)
    V = np.concatenate(vs); F = np.concatenate(fs); me = bpy.data.meshes.new(name); me.from_pydata(V.tolist(), [], F.tolist())
    assert len(me.polygons) == len(F)
    for m in mats: me.materials.append(MATS[m])
    me.polygons.foreach_set('material_index', np.concatenate(mi).astype('i'))
    for nme, u in (('UVMap 0', uv0), ('UVMap 1', uv1), ('UVMap 2', uv0)):
        l = me.uv_layers.new(name=nme); l.data.foreach_set('uv', np.concatenate(u).reshape(-1).astype('f'))
    ca = me.color_attributes.new('Color 1', 'BYTE_COLOR', 'CORNER'); c = np.ones((len(F) * 3, 4), 'f'); c[:, 3] = np.concatenate(col) / 255; ca.data.foreach_set('color_srgb', c.reshape(-1))
    me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(38)); return me, grp

def quad_items(sel):
    r = []
    for (bn, mat, light), qs in quads.items():
        if not sel(bn, mat): continue
        for c, (u0, v0, u1, v1) in qs:
            c = T(c); U = np.array([(u0, v0), (u1, v0), (u1, v1), (u0, v1)]); r.append((c[[[0, 1, 2], [0, 2, 3]]], mat, bn, light, U[[[0, 1, 2], [0, 2, 3]]]))
    return r
body = create_blender_object(SollumType.DRAWABLE_MODEL, 'polpassat.body', bpy.data.meshes.new('x')); body.parent = drw
wob = create_blender_object(SollumType.DRAWABLE_MODEL, 'polpassat.wheel_lf', bpy.data.meshes.new('y')); wob.parent = drw; wob.sollumz_is_physics_child_mesh = True; add_child_of_bone_constraint(wob, frag, 'wheel_lf')
for lod, (rat, small, brat) in LODS.items():
    for o in (body, wob): o.sz_lods.active_lod_level = lod                       # erst umschalten, dann Mesh setzen
    items = []; far = lod in (LODLevel.LOW, LODLevel.VERYLOW)
    for (bn, mat, light), ts in parts.items():
        ts2 = [t for t in ts if small == 0 or np.linalg.norm(np.ptp(t.reshape(-1, 3), 0)) > small or mat in KEEP and not far]
        if far and (mat in ('interior', 'lampglass', 'redreflector', 'light_blue') or bn.startswith(('siren', 'extra_2', 'extra_3')) and lod == LODLevel.VERYLOW): continue
        if not ts2: continue
        t = T(np.concatenate(ts2)); n = len(t)
        q = brat if mat in ('paint', 'glass', 'glassdark') else .35 if mat == 'bluedome' and lod == LODLevel.LOW else 1 if (mat in KEEP and not far) else rat if n > 60 else 1
        if mat in ('glass', 'glassdark'): q = min(1, brat * 1.2)
        items.append((reduce(t, q), mat, bn, light, None))
        # Innenseiten der beweglichen Blechteile
        if mat == 'paint' and bn.startswith(('door_', 'bonnet', 'boot')) and not far:
            big = [x for x in ts2 if len(x) > 2300 and np.ptp(x[:, :, 1 if bn.startswith(('door', 'bonnet')) else 0]) > .9]
            if big:
                s = T(np.concatenate(big)); m = (s.reshape(-1, 3).min(0) + s.reshape(-1, 3).max(0)) / 2; s = m + (s - m) * .975   # Innenschale: kleiner und nach innen versetzt
                s = s + ([-.034 * np.sign(m[0]), 0, 0] if bn.startswith('door') else [0, 0, -.022] if bn == 'bonnet' else [0, .030, 0]); s = reduce(s, .30 * brat, .022)
                items.append((s, 'interior', bn, 255, None))
    items += quad_items(lambda b, m: not far or (lod == LODLevel.LOW and m in ('plate', 'plate_eu', 'sign_polizei', 'sign_off')))
    me, grp = assemble(f'polpassat.body.{lod.name}', items)
    body.data = me                                                          # Vertexgruppen haengen am Mesh, daher erst zuweisen
    gi = {b[0]: body.vertex_groups.new(name=b[0]) for b in B}
    for bn, o0, n in grp: gi[bn].add(list(range(o0, o0 + n)), 1.0, 'REPLACE')
    body.sz_lods.get_lod(lod).mesh = me
    wit = []
    for mat in {w[0] for w in wheel}:
        t = np.concatenate([w[1] for w in wheel if w[0] == mat]); c = np.array([.805, WY['f'], WZ]); t = ((t - c) * S) * [-1, 1, 1]; t = t[:, ::-1]
        wit.append((reduce(t, min(1, {LODLevel.VERYHIGH: .32, LODLevel.HIGH: .13, LODLevel.MEDIUM: .05, LODLevel.LOW: .015, LODLevel.VERYLOW: .006}[lod])), mat, 'wheel_lf', 255, None))
    wm, _ = assemble(f'polpassat.wheel.{lod.name}', wit, local=1); wob.data = wm; wob.sz_lods.get_lod(lod).mesh = wm
    print(lod.name, 'Karosserie', len(me.polygons), 'Rad', len(wm.polygons), 'max. Verts/Material', max(np.bincount([p.material_index for p in me.polygons]) * 3))
for o in (body, wob): o.sz_lods.active_lod_level = LODLevel.HIGH
mod = body.modifiers.new('skel', 'ARMATURE'); mod.object = frag

# ------------------------------------------------------------------ Kollisionen
comp = create_empty_object(SollumType.BOUND_COMPOSITE, 'polpassat.col'); comp.parent = frag
cm = {}
def cmat(i):
    if i not in cm: cm[i] = create_collision_material_from_index(i)
    return cm[i]
F1 = ('vehicle_not_bvh', 'vehicle_bvh'); F2 = ('map_weapon', 'map_dynamic', 'map_animal', 'map_cover', 'map_vehicle', 'vehicle_not_bvh', 'vehicle_bvh', 'ped', 'ragdoll', 'animal', 'animal_ragdoll', 'object', 'object_env_cloth', 'plant', 'projectile', 'explosion', 'pickup', 'foliage', 'forklift_forks', 'test_weapon', 'test_camera', 'test_ai', 'test_script', 'test_vehicle_wheel', 'glass')
def bound(bn, pts, mass, mi=116, win=False, limit=60):
    pts = np.asarray(pts, float); h = ConvexHull(pts); v = pts[h.vertices]
    me = bpy.data.meshes.new(f'{bn}.col'); import bmesh
    bm = bmesh.new(); [bm.verts.new(p - BPOS[bn]) for p in v]; r = bmesh.ops.convex_hull(bm, input=bm.verts[:]); bmesh.ops.delete(bm, geom=list({g for g in r['geom_interior'] + r['geom_unused'] if g.is_valid and isinstance(g, bmesh.types.BMVert)}), context='VERTS')
    bmesh.ops.triangulate(bm, faces=bm.faces[:]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bm.to_mesh(me); bm.free()
    o = create_blender_object(SollumType.BOUND_GEOMETRY, f'{bn}.col', me)
    if len(me.polygons) > limit:
        bpy.context.view_layer.objects.active = o; d = o.modifiers.new('d', 'DECIMATE'); d.ratio = limit / len(me.polygons); bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.ops.object.modifier_apply(modifier='d')
    o.data.materials.append(cmat(mi)); o.parent = comp; add_child_of_bone_constraint(o, frag, bn); finish(o, bn, mass); o.child_properties.shattermap_mode = 'MANUAL_NO_SHATTERMAP' if win else 'NO'
def finish(o, bn, mass):
    o.child_properties.mass = mass; arm.bones[bn].sollumz_use_physics = True; arm.bones[bn].group_properties.strength = -1
    for grp, names in ((o.composite_flags1, F1), (o.composite_flags2, F2)):
        for n in names:
            if hasattr(grp, n): setattr(grp, n, True)
            else: print('Flag fehlt', n)
allp = {}
for (bn, mat, l), ts in parts.items(): allp.setdefault(bn, []).append((mat, T(np.concatenate(ts)).reshape(-1, 3)))
def pts(bn, mats=None, f=None):
    p = np.concatenate([x for m, x in allp[bn] if mats is None or m in mats]); return p if f is None else p[f(p)]
g = lambda y, z: (y, z)
cp = pts('chassis', ('paint', 'chrome', 'gloss')); zg = .52
def region(y0, y1, z0, z1, x0=0, side=0):
    m = (cp[:, 1] > y0) & (cp[:, 1] < y1) & (cp[:, 2] > z0 - zg) & (cp[:, 2] < z1 - zg) & (np.abs(cp[:, 0]) > x0)
    if side: m &= cp[:, 0] * side > 0
    return cp[m]
bx = lambda x0, x1, y0, y1, z0, z1: np.array([(x, y, z - zg) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)])
bound('chassis', bx(-.80, .80, -1.75, 1.85, .16, .30), 520)                                 # Bodengruppe
bound('chassis', bx(-.62, .62, .98, 2.02, .30, .82), 330)                                   # Motorraum
bound('chassis', bx(-.62, .62, -2.10, -1.12, .28, .62), 170)                                # Heckboden
roof = cp[(cp[:, 2] > 1.27 - zg) & (cp[:, 1] < .55)]; bound('chassis', roof, 60)
for sg in (-1, 1):
    bound('chassis', region(.95, 2.0, .62, 1.0, .70, sg), 40)                               # Kotfluegel
    bound('chassis', region(-2.2, -1.16, .62, .92, .74, sg), 50)                            # hintere Seitenwand
    bound('chassis', region(-2.2, -1.70, .85, 1.36, .50, sg), 20)                           # D-Saeule
    bound('chassis', np.concatenate([region(.30, 1.15, .90, 1.36, .50, sg)]), 15)           # A-Saeule
    d = 'dside' if sg < 0 else 'pside'; s2 = 'l' if sg < 0 else 'r'
    for fr in 'fr':
        bound(f'door_{d}_{fr}', pts(f'door_{d}_{fr}', ('paint',), lambda p: (p[:, 2] < .92 - zg) & (np.abs(p[:, 0]) < .92)), 45, 116)
        bound(f'window_{s2}{fr}', pts(f'window_{s2}{fr}'), 4, 121, True)
    bound(f'window_{s2}m', pts(f'window_{s2}m'), 3, 121, True)
bound('bonnet', pts('bonnet'), 30); bound('boot', pts('boot', ('paint',)), 35)
bound('windscreen', pts('windscreen'), 12, 121, True); bound('windscreen_r', pts('windscreen_r'), 8, 121, True)
bound('bumper_f', pts('bumper_f', ('paint',)), 25, 117); bound('bumper_r', pts('bumper_r', ('paint',)), 25, 117)
for n in ('lf', 'rf', 'lr', 'rr'):
    o = create_blender_object(SollumType.BOUND_DISC, f'wheel_{n}.col'); R_, Wd = .355 * S, .235
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=R_, radius2=R_, depth=Wd, matrix=Matrix.Rotation(math.pi / 2, 4, 'Y')); bm.to_mesh(o.data); bm.free()
    o.data.materials.append(cmat(93)); o.parent = comp; add_child_of_bone_constraint(o, frag, f'wheel_{n}'); finish(o, f'wheel_{n}', 30); o.child_properties.shattermap_mode = 'NO'
bpy.context.view_layer.update()
os.makedirs(OUT, exist_ok=True); bpy.ops.file.pack_all() if False else None
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'polpassat.blend'))

# ------------------------------------------------------------------ Export nach CodeWalker-XML
from Sollumz.iecontext import ExportContext, ExportSettings, export_context_scope
from Sollumz.yft.yftexport import export_yft
from szio.gta5 import AssetFormat, AssetVersion, AssetTarget
from pathlib import Path
TARGETS = (AssetTarget(AssetFormat.CWXML, AssetVersion.GEN8),)
with export_context_scope(ExportContext('polpassat', ExportSettings(targets=TARGETS))):
    b = export_yft(frag)
b.save(Path(OUT), TARGETS); print('Export', sorted(os.listdir(OUT)))
