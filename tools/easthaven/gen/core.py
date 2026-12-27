"""Mesh-Builder, Materialien und CodeWalker-XML-Export."""
import os, math, json, re
import xml.etree.ElementTree as ET
import numpy as np

# Kollisionsmaterial-Indizes aus GTA V materials.dat
CM = dict(DEFAULT=0, CONCRETE=1, TARMAC=4, ROCK=9, STONE=11, BRICK=13, MARBLE=14, PAVING=15, SAND=19, GRAVEL=34, SOIL=43, GRASS=47, METAL=56, METAL_HOLLOW=59, CORR=63, GRILLE=64, RAILING=65, WOOD=70, WOOD_POL=72,
          WOOD_HOLLOW=75, CERAMIC=81, ROOF=83, PLASTIC=86, RUBBER=93, LINO=95, LAMINATE=96, CARPET=97, CLOTH=100, PLASTER=101, CHAIN=62, GLASS=112, GLASSBP=113, LEATHER=109, TV=110, WATER=125, PAVEMENT=174)

# Material -> (Kachelgroesse in m, Kollisionsmaterial). Kachelgroesse = reale Ausdehnung der Textur.
M = {}
def mat(names, tile, cm, **kw):
    for n in names.split(): M[n] = dict(tile=tile, cm=CM[cm], **kw)
mat('brick_red brick_brown brick_tan brick_dark', 1.2, 'BRICK'); mat('limestone granite', 2.4, 'STONE'); mat('brownstone', 2.4, 'STONE'); mat('trim_stone', 2.0, 'STONE')
mat('conc_panel', 4.0, 'CONCRETE'); mat('concrete conc_dark', 4.0, 'CONCRETE'); mat('stucco', 4.0, 'CONCRETE'); mat('asphalt', 8.0, 'TARMAC'); mat('sidewalk', 3.0, 'PAVEMENT'); mat('curb', 2.0, 'CONCRETE'); mat('plaza', 4.8, 'PAVING')
mat('paver_red', 1.2, 'PAVING'); mat('grass', 7.0, 'GRASS'); mat('dirt', 5.0, 'SOIL'); mat('rock', 6.0, 'ROCK'); mat('sand', 4.0, 'SAND'); mat('ballast', 2.0, 'GRAVEL'); mat('roof_felt', 4.0, 'ROOF'); mat('pond', 6.0, 'CONCRETE'); mat('slate', 2.0, 'ROOF')
mat('metal_black metal_green metal_white metal_grey metal_yellow metal_red metal_blue copper brass steel rust', 1.5, 'METAL'); mat('corr_red corr_blue corr_green corr_grey corr_orange', 1.6, 'CORR')
mat('plastic_grey plastic_black plastic_white', 1.0, 'PLASTIC'); mat('rubber', 1.0, 'RUBBER'); mat('fabric_blue fabric_grey fabric_green fabric_red sheet_white', 1.0, 'CLOTH'); mat('leather_brown', 1.0, 'LEATHER'); mat('paint_white paint_yellow', 2.0, 'TARMAC')
mat('wood_floor', 1.2, 'WOOD_POL'); mat('wood_oak wood_dark', 1.5, 'WOOD'); mat('wood_plank', 1.2, 'WOOD'); mat('laminate', 1.5, 'LAMINATE'); mat('books', 1.0, 'WOOD')
mat('marble_white marble_green', 2.4, 'MARBLE'); mat('marble_check', 2.4, 'MARBLE'); mat('tile_grey tile_white tile_dark', 1.2, 'CERAMIC'); mat('lino_hosp lino_grey', 3.0, 'LINO'); mat('carpet_blue carpet_red carpet_grey', 2.0, 'CARPET')
mat('plaster_white plaster_beige plaster_blue plaster_green plaster_grey', 3.0, 'PLASTER'); mat('ceiling_tile', 1.2, 'PLASTER'); mat('metro_tile', .8, 'CERAMIC'); mat('metro_band', .8, 'CERAMIC'); mat('tactile', .6, 'PAVING')
mat('cw_blue cw_bronze cw_green', 6.8, 'GLASSBP'); mat('cwn_blue cwn_bronze cwn_green', 1, 'GLASSBP', night=1); mat('twr_lime twr_tan twr_red', 7.0, 'STONE'); mat('twrn_lime twrn_tan twrn_red', 1, 'STONE', night=1)
mat(' '.join('lodn_' + w for w in 'brick_red brick_brown brick_tan brick_dark limestone brownstone conc_panel stucco granite'.split()), 1, 'STONE', night=1)
mat('glass glass_frost glass_dark', 2.0, 'GLASS', alpha=1); mat('chainlink', .8, 'CHAIN', cut=1)

SHADERS = {}
def load_shaders(path):
    for it in ET.parse(path).getroot():
        for f in it.find('FileName'):
            lay = [l.text.split() for l in it.find('Layouts')]
            SHADERS[f.text] = (it.findtext('Name'), int(f.get('bucket')), lay[0], [(p.get('name'), p.get('type'), [p.get(a) for a in 'xyzw']) for p in it.find('Parameters')])
TEX = {}
def info(m):
    if m in M: return M[m]
    d = dict(tile=1.0, cm=CM['PLASTIC'])
    if m.startswith(('win_', 'shop_', 'door_')): d['cm'] = CM['GLASSBP']
    if m.startswith('em_') or m.startswith('scr_'): d['em'] = 1
    if m in ('win_l_w', 'win_l_k', 'win_l_g', 'win_m_w', 'win_m_k', 'win_m_g', 'shop_l', 'win_ind_l'): d['night'] = 1
    M[m] = d; return d
def shader_of(m):
    i = info(m); t = 'eh_' + m
    if i.get('night'): return 'emissivenight_geomnightonly.sps'
    if i.get('em'): return 'emissive.sps'
    if i.get('alpha'): return 'normal_spec_alpha.sps'
    if i.get('cut'): return 'cutout_fence.sps'
    if t + '_n' in TEX: return 'normal_spec.sps'
    return 'spec.sps' if t + '_s' in TEX else 'default.sps'
PARAM = {'emissivenight_geomnightonly.sps': {'emissiveMultiplier': 2.2}, 'emissive.sps': {'emissiveMultiplier': 3.0}, 'normal_spec.sps': {'specularIntensityMult': .45, 'specularFalloffMult': 60.0, 'wetnessMultiplier': .6}, 'spec.sps': {'specularIntensityMult': .3, 'specularFalloffMult': 40.0},
         'normal_spec_alpha.sps': {'specularIntensityMult': .9, 'specularFalloffMult': 300.0, 'wetnessMultiplier': 0.0}}
INTERIOR_DRY = {'wetnessMultiplier': 0.0}

def rotz(p, yaw):
    c, s = math.cos(yaw), math.sin(yaw); q = np.array(p, float); return np.stack([q[..., 0] * c - q[..., 1] * s, q[..., 0] * s + q[..., 1] * c, q[..., 2]], -1)

class Mesh:
    def __init__(s, amb=(255, 255)):
        s.p = {}; s.c = []; s.lights = []; s.amb = amb; s.room = 0
    def quad(s, m, a, b, c, d, uv=None, col=False, n=None, amb=None, flip=False):
        P = np.array([a, b, c, d], float)
        if flip: P = P[::-1]; uv = uv[::-1] if uv is not None else None
        if n is None:
            n = np.cross(P[2] - P[0], P[3] - P[1]); L = np.linalg.norm(n)
            if L < 1e-9: return
            n = n / L
        n = np.asarray(n, float); t = info(m)['tile']
        if uv is None:
            if abs(n[2]) > .7: uv = np.stack([P[:, 0], -P[:, 1]], 1) / t
            else:
                h = np.array([-n[1], n[0]]); h /= np.linalg.norm(h) + 1e-9; uv = np.stack([P[:, 0] * h[0] + P[:, 1] * h[1], -P[:, 2]], 1) / t
            uv = uv - np.floor(uv.min(0))
        am = amb or s.amb
        s.p.setdefault(m, []).append((P, np.repeat(n[None], 4, 0) if n.ndim == 1 else n, np.asarray(uv, float), np.repeat([[am[0], am[1], 255, 255]], 4, 0)))
        if col: s.cquad(P, info(m)['cm'] if col is True else col)
    def face(s, m, to, *P, **k):
        """Viereck, dessen Vorderseite zum Punkt 'to' zeigt"""
        q = np.array(P, float); n = np.cross(q[2] - q[0], q[3] - q[1]); s.quad(m, *(q if n @ (np.asarray(to, float) - q.mean(0)) >= 0 else q[::-1]), **k)
    def cquad(s, P, cm, room=None, flags=0): s.c.append((np.asarray(P, float), cm, s.room if room is None else room, flags))
    def rect(s, m, a, b, z, up=True, uv=None, col=False, **k):   # horizontale Flaeche
        (x0, y0), (x1, y1) = a, b
        q = [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]
        s.quad(m, *(q if up else q[::-1]), uv=uv, col=col, **k)
    def wall(s, m, a, b, z0, z1, uv=None, col=False, **k):       # sichtbar von rechts der Richtung a->b
        s.quad(m, (*a, z0), (*b, z0), (*b, z1), (*a, z1), uv=uv, col=col, **k)
    def box(s, m, x0, y0, z0, x1, y1, z1, skip='', col=False, top=None, uvb=False):
        """Quader; skip: Seiten aus 'nsewtb' weglassen; top: anderes Material oben; uvb: UV 0..1 je Seite"""
        U = [(0, 1), (1, 1), (1, 0), (0, 0)] if uvb else None
        if 's' not in skip: s.wall(m, (x0, y0), (x1, y0), z0, z1, U)
        if 'e' not in skip: s.wall(m, (x1, y0), (x1, y1), z0, z1, U)
        if 'n' not in skip: s.wall(m, (x1, y1), (x0, y1), z0, z1, U)
        if 'w' not in skip: s.wall(m, (x0, y1), (x0, y0), z0, z1, U)
        if 't' not in skip: s.rect(top or m, (x0, y0), (x1, y1), z1, uv=U)
        if 'b' not in skip: s.rect(m, (x0, y0), (x1, y1), z0, up=False, uv=U)
        if col: s.cbox(x0, y0, z0, x1, y1, z1, info(m)['cm'] if col is True else col)
    def cbox(s, x0, y0, z0, x1, y1, z1, cm):
        v = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
        for i in range(4):
            a, b = v[i], v[(i + 1) % 4]; s.cquad([(*a, z0), (*b, z0), (*b, z1), (*a, z1)], cm)
        s.cquad([(*q, z1) for q in v], cm); s.cquad([(*q, z0) for q in v[::-1]], cm)
    def cyl(s, m, x, y, z0, z1, r, r1=None, n=10, caps='t', col=False, smooth=True):
        r1 = r if r1 is None else r1; t = info(m)['tile']; A = np.linspace(0, 2 * np.pi, n + 1); C, S = np.cos(A), np.sin(A)
        for i in range(n):
            j = i + 1; P = [(x + r * C[i], y + r * S[i], z0), (x + r * C[j], y + r * S[j], z0), (x + r1 * C[j], y + r1 * S[j], z1), (x + r1 * C[i], y + r1 * S[i], z1)]
            N = np.array([(C[i], S[i], 0), (C[j], S[j], 0), (C[j], S[j], 0), (C[i], S[i], 0)]) if smooth else None
            u0, u1 = A[i] * max(r, r1) / t, A[j] * max(r, r1) / t; s.quad(m, *P, uv=[(u0, -z0 / t), (u1, -z0 / t), (u1, -z1 / t), (u0, -z1 / t)], n=N)
            if 't' in caps and r1 > 0: s.fan(m, (x, y, z1), P[3], P[2])
            if 'b' in caps: s.fan(m, (x, y, z0), P[1], P[0])
        if col: q = max(r, r1) * .85; s.cbox(x - q, y - q, z0, x + q, y + q, z1, info(m)['cm'])
    def fan(s, m, o, a, b): s.quad(m, o, a, b, b, n=(0, 0, 1 if (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]) > 0 else -1))
    def beam(s, m, a, b, w, h=None, uvb=False):
        """Balken/Rohr zwischen zwei Punkten"""
        a, b = np.array(a, float), np.array(b, float); h = h or w; d = b - a; L = np.linalg.norm(d)
        if L < 1e-6: return
        d /= L; up = np.array([0, 0, 1.]) if abs(d[2]) < .95 else np.array([0, 1., 0]); r = np.cross(d, up); r /= np.linalg.norm(r); u = np.cross(r, d); r *= w / 2; u *= h / 2; t = info(m)['tile']
        c = [-r - u, r - u, r + u, -r + u]
        for i in range(4):
            j = (i + 1) % 4; e = np.linalg.norm(c[j] - c[i]); s.quad(m, a + c[i], a + c[j], b + c[j], b + c[i], uv=[(0, 0), (e / t, 0), (e / t, L / t), (0, L / t)], flip=True)
        s.quad(m, a + c[0], a + c[1], a + c[2], a + c[3], flip=False); s.quad(m, b + c[3], b + c[2], b + c[1], b + c[0])
    def sign(s, m, c, w, h, yaw=0., double=False):
        """Tafel mit voller Textur, Vorderseite zeigt bei yaw=0 nach -y"""
        for k in ((0, 1) if double else (0,)):
            q = rotz([(-w / 2, -.004, -h / 2), (w / 2, -.004, -h / 2), (w / 2, -.004, h / 2), (-w / 2, -.004, h / 2)], yaw + k * math.pi) + np.array(c, float); s.quad(m, *q, uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    def light(s, p, col=(255, 236, 205), I=4., fall=8., typ='Point', dirv=(0, 0, -1), cone=60, flags=0, corona=0., t=0xFFFFFF, fade=0):
        s.lights.append(dict(p=np.array(p, float), c=col, I=I, f=fall, t=typ, d=np.array(dirv, float), cone=cone, flags=flags, corona=corona, time=t, fade=fade))
    def add(s, o, at=(0, 0, 0), yaw=0., room=None):
        at = np.array(at, float)
        for m, L in o.p.items(): s.p.setdefault(m, []).extend([(rotz(P, yaw) + at, rotz(N, yaw), U, C) for P, N, U, C in L])
        s.c.extend([(rotz(P, yaw) + at, cm, r if room is None else room, f) for P, cm, r, f in o.c])
        for l in o.lights: s.lights.append(dict(l, p=rotz(l['p'], yaw) + at, d=rotz(l['d'], yaw)))
        return s
    def bounds(s, col=False):
        A = [P for L in s.p.values() for P, *_ in L] + ([c[0] for c in s.c] if col or not s.p else [])
        A = np.concatenate(A); return A.min(0), A.max(0)
    def nverts(s): return sum(len(L) for L in s.p.values()) * 4

# ---------------------------------------------------------------- XML
def f(x): return ('%.5f' % x).rstrip('0').rstrip('.') if x == x else '0'
def vx(tag, v): return f'<{tag} ' + ' '.join(f'{a}="{f(c)}"' for a, c in zip('xyzw', v)) + ' />'
C1 = 'MAP_WEAPON, MAP_DYNAMIC, MAP_ANIMAL, MAP_COVER, MAP_VEHICLE'
C2 = 'VEHICLE_NOT_BVH, VEHICLE_BVH, PED, RAGDOLL, ANIMAL, ANIMAL_RAGDOLL, OBJECT, PLANT, PROJECTILE, EXPLOSION, FORKLIFT_FORKS, TEST_WEAPON, TEST_CAMERA, TEST_AI, TEST_SCRIPT, TEST_VEHICLE_WHEEL, GLASS'
def bbox_xml(lo, hi):
    c = (lo + hi) / 2; return ''.join([vx('BoxMin', lo), vx('BoxMax', hi), vx('BoxCenter', c), vx('SphereCenter', c), f'<SphereRadius value="{f(np.linalg.norm(hi - lo) / 2)}" />'])
def bounds_xml(polys, tag='Bounds'):
    """Composite aus GeometryBVH-Teilen (je < 30000 Vertices)"""
    polys = [p for p in polys if len(p[0]) >= 3]
    if not polys: return ''
    allp = np.concatenate([p[0] for p in polys]); LO, HI = allp.min(0) - .02, allp.max(0) + .02; out = [f'<{tag} type="Composite">', bbox_xml(LO, HI), '<Margin value="0.04" /><Volume value="1" /><Inertia x="1" y="1" z="1" /><MaterialIndex value="0" /><MaterialColourIndex value="0" /><ProceduralID value="0" /><RoomID value="0" /><PedDensity value="0" /><UnkFlags value="0" /><PolyFlags value="0" /><UnkType value="2" /><Children>']
    polys.sort(key=lambda p: (round(p[0][:, 0].mean() / 80), round(p[0][:, 1].mean() / 80)))
    chunk, n, chunks = [], 0, []
    for p in polys:
        if n + len(p[0]) > 24000: chunks.append(chunk); chunk, n = [], 0
        chunk.append(p); n += len(p[0])
    chunks.append(chunk)
    for ch in chunks:
        pts = np.concatenate([p[0] for p in ch]); lo, hi = pts.min(0) - .02, pts.max(0) + .02; ctr = (lo + hi) / 2
        mats = sorted({(p[1], p[2], p[3]) for p in ch}); mi = {m: i for i, m in enumerate(mats)}; V, vi, T = [], {}, []
        for P, cm, room, fl in ch:
            ids = []
            for q in P:
                k = (round(q[0] - ctr[0], 3), round(q[1] - ctr[1], 3), round(q[2] - ctr[2], 3))
                if k not in vi: vi[k] = len(V); V.append(k)
                ids.append(vi[k])
            for j in range(1, len(ids) - 1):
                t = (ids[0], ids[j], ids[j + 1])
                if len(set(t)) < 3: continue
                a, b, c = (np.array(V[i]) for i in t)
                if np.linalg.norm(np.cross(b - a, c - a)) < 1e-4: continue
                T.append(f'<Triangle m="{mi[(cm, room, fl)]}" v1="{t[0]}" v2="{t[1]}" v3="{t[2]}" f1="0" f2="0" f3="0" />')
        fl = lambda x: ', '.join(n for b, n in ((1, 'FLAG_STAIRS'), (4, 'FLAG_SEE_THROUGH'), (8, 'FLAG_SHOOT_THROUGH')) if x & b) or 'NONE'
        out.append('<Item type="GeometryBVH">' + bbox_xml(lo, hi) + '<Margin value="0.04" /><Volume value="1" /><Inertia x="1" y="1" z="1" /><MaterialIndex value="0" /><MaterialColourIndex value="0" /><ProceduralID value="0" /><RoomID value="0" /><PedDensity value="0" /><UnkFlags value="0" /><PolyFlags value="0" /><UnkType value="1" />'
                   '<CompositeTransform>1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 1</CompositeTransform>' + f'<CompositeFlags1>{C1}</CompositeFlags1><CompositeFlags2>{C2}</CompositeFlags2>' + vx('GeometryCenter', ctr) + '<UnkFloat1 value="0" /><UnkFloat2 value="0" /><Materials>' +
                   ''.join(f'<Item><Type value="{m}" /><ProceduralID value="0" /><RoomID value="{r}" /><PedDensity value="0" /><Flags>{fl(x)}</Flags><MaterialColourIndex value="0" /><Unk value="0" /></Item>' for m, r, x in mats) +
                   '</Materials><Vertices>\n' + '\n'.join('%.3f, %.3f, %.3f' % v for v in V) + '\n</Vertices><Polygons>' + ''.join(T) + '</Polygons></Item>')
    return ''.join(out) + f'</Children></{tag}>'

def shader_xml(m, dry=False):
    fn = shader_of(m); name, bucket, lay, params = SHADERS[fn]; t = 'eh_' + m; ov = dict(PARAM.get(fn, {}))
    if dry: ov.update(INTERIOR_DRY)
    x = [f'<Item><Name>{name}</Name><FileName>{fn}</FileName><RenderBucket value="{bucket}" /><Parameters>']
    for n, ty, v in params:
        if ty == 'Texture': x.append(f'<Item name="{n}" type="Texture"><Name>' + {'DiffuseSampler': t, 'BumpSampler': t + '_n' if t + '_n' in TEX else 'eh_flat_n', 'SpecSampler': t + '_s' if t + '_s' in TEX else t}[n] + '</Name></Item>')
        else:
            w = [float(q) if q is not None else 0. for q in v]
            if n in ov: w[0] = ov[n]
            if n == 'globalAnimUV0': w = [1, 0, 0, 0]
            if n == 'globalAnimUV1': w = [0, 1, 0, 0]
            x.append(f'<Item name="{n}" type="Vector" ' + ' '.join(f'{a}="{f(q)}"' for a, q in zip('xyzw', w)) + ' />')
    return ''.join(x) + '</Parameters></Item>', lay

def geo_arrays(L):
    P = np.concatenate([q[0] for q in L]); N = np.concatenate([q[1] for q in L]); U = np.concatenate([q[2] for q in L]); C = np.concatenate([q[3] for q in L]); n = len(L)
    Q = P.reshape(n, 4, 3); UQ = U.reshape(n, 4, 2); e1, e2 = Q[:, 1] - Q[:, 0], Q[:, 3] - Q[:, 0]; d1, d2 = UQ[:, 1] - UQ[:, 0], UQ[:, 3] - UQ[:, 0]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; det = np.where(np.abs(det) < 1e-9, 1e-9, det); T = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / det[:, None]; B = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / det[:, None]
    T = np.repeat(T, 4, 0); B = np.repeat(B, 4, 0); T -= N * (T * N).sum(1, keepdims=True); l = np.linalg.norm(T, axis=1, keepdims=True); T = np.where(l > 1e-9, T / np.maximum(l, 1e-9), [1, 0, 0]); w = np.where((np.cross(N, T) * B).sum(1) < 0, 1., -1.)
    I = (np.arange(n)[:, None] * 4 + np.array([0, 1, 2, 0, 2, 3])).ravel()
    tri = P[I].reshape(-1, 3, 3); ok = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) > 1e-8; I = I.reshape(-1, 3)[ok].ravel()
    return P, N, U, C, np.concatenate([T, w[:, None]], 1), I

def drawable_xml(name, mesh, dist=9998, embed=True, dry=False):
    lo, hi = mesh.bounds(); c = (lo + hi) / 2; mats = sorted(mesh.p, key=lambda m: SHADERS[shader_of(m)][1]); SX = [shader_xml(m, dry) for m in mats]
    o = [f'<?xml version="1.0" encoding="UTF-8"?><Drawable><Name>{name}</Name>', vx('BoundingSphereCenter', c), f'<BoundingSphereRadius value="{f(np.linalg.norm(hi - lo) / 2)}" />', vx('BoundingBoxMin', lo), vx('BoundingBoxMax', hi),
         f'<LodDistHigh value="{dist}" /><LodDistMed value="9998" /><LodDistLow value="9998" /><LodDistVlow value="9998" /><FlagsHigh value="1" /><FlagsMed value="0" /><FlagsLow value="0" /><FlagsVlow value="0" /><ShaderGroup><Shaders>', ''.join(s[0] for s in SX), '</Shaders></ShaderGroup><DrawableModelsHigh><Item><RenderMask value="255" /><Flags value="0" /><HasSkin value="0" /><BoneIndex value="0" /><Unknown1 value="0" /><Geometries>']
    for i, m in enumerate(mats):
        L = mesh.p[m]
        for k in range(0, len(L), 15000):
            P, N, U, C, T, I = geo_arrays(L[k:k + 15000]); lay = SX[i][1]; cols = {'Position': (P, '%.4f %.4f %.4f'), 'Normal': (N, '%.4f %.4f %.4f'), 'Colour0': (C, '%d %d %d %d'), 'TexCoord0': (U, '%.5f %.5f'), 'Tangent': (T, '%.4f %.4f %.4f %d')}
            fmt = '   '.join(cols[x][1] for x in lay); D = np.concatenate([cols[x][0] for x in lay], 1); gl, gh = P.min(0), P.max(0)
            o.append(f'<Item><ShaderIndex value="{i}" />' + vx('BoundingBoxMin', (*gl, gl[0])) + vx('BoundingBoxMax', (*gh, gh[0])) + '<VertexBuffer><Flags value="0" /><Layout type="GTAV1">' + ''.join(f'<{x} />' for x in lay) + '</Layout><Data>\n' + '\n'.join([fmt % tuple(r) for r in D.tolist()]) + '\n</Data></VertexBuffer><IndexBuffer><Data>\n' + ' '.join(map(str, I.tolist())) + '\n</Data></IndexBuffer></Item>')
    o.append('</Geometries></Item></DrawableModelsHigh>')
    if embed and mesh.c: o.append(bounds_xml(mesh.c))
    o.append('<Lights>' if mesh.lights else '<Lights />')
    for l in mesh.lights:
        d = l['d'] / np.linalg.norm(l['d']); t = np.cross(d, [0, 1, 0] if abs(d[1]) < .9 else [1, 0, 0]); t /= np.linalg.norm(t)
        o.append('<Item>' + vx('Position', l['p']) + '<Colour r="%d" g="%d" b="%d" />' % tuple(l['c']) + f'<Flashiness value="0" /><Intensity value="{f(l["I"])}" /><Flags value="{l["flags"]}" /><BoneId value="0" /><Type>{l["t"]}</Type><GroupId value="0" /><TimeFlags value="{l["time"]}" /><Falloff value="{f(l["f"])}" /><FalloffExponent value="32" />' + vx('CullingPlaneNormal', (0, 0, 1)) + '<CullingPlaneOffset value="200" /><Unknown45 value="0" /><Unknown46 value="0" /><VolumeIntensity value="0" /><VolumeSizeScale value="1" /><VolumeOuterColour r="255" g="255" b="255" /><LightHash value="0" /><VolumeOuterIntensity value="0" />'
                 f'<CoronaSize value="{f(l["corona"])}" /><VolumeOuterExponent value="1" /><LightFadeDistance value="{l["fade"]}" /><ShadowBlur value="0" /><ShadowFadeDistance value="0" /><SpecularFadeDistance value="0" /><VolumetricFadeDistance value="0" /><ShadowNearClip value="0.05" /><CoronaIntensity value="{1 if l["corona"] else 0}" /><CoronaZBias value="0.1" />' + vx('Direction', d) + vx('Tangent', t) + f'<ConeInnerAngle value="{f(l["cone"] * .6)}" /><ConeOuterAngle value="{l["cone"]}" />' + vx('Extent', (1, 1, 1)) + '<ProjectedTextureHash /></Item>')
    if mesh.lights: o.append('</Lights>')
    return ''.join(o) + '</Drawable>'

class Arch:
    __slots__ = 'name txd lod lo hi mesh embed flags dry lodfrom'.split()
    def __init__(s, name, mesh, txd, lod=100., embed=True, flags=32, dry=False):   # 32 = Static
        s.name, s.mesh, s.txd, s.lod, s.embed, s.flags, s.dry = name, mesh, txd, lod, embed and bool(mesh.c), flags, dry; s.lo, s.hi = mesh.bounds()
def arch_xml(a):
    c = (a.lo + a.hi) / 2
    return f'<Item type="CBaseArchetypeDef"><lodDist value="{f(a.lod)}" /><flags value="{a.flags}" /><specialAttribute value="0" />' + vx('bbMin', a.lo) + vx('bbMax', a.hi) + vx('bsCentre', c) + f'<bsRadius value="{f(np.linalg.norm(a.hi - a.lo) / 2)}" /><hdTextureDist value="{f(min(a.lod, 100))}" /><name>{a.name}</name><textureDictionary>{a.txd}</textureDictionary><clipDictionary /><drawableDictionary /><physicsDictionary>{a.name if a.embed else ""}</physicsDictionary><assetType>ASSET_TYPE_DRAWABLE</assetType><assetName>{a.name}</assetName><extensions /></Item>'
def ytyp_xml(name, archs, mlos=()):
    return f'<?xml version="1.0" encoding="UTF-8"?><CMapTypes><extensions /><archetypes>' + ''.join(map(arch_xml, archs)) + ''.join(mlos) + f'</archetypes><name>{name}</name><dependencies /><compositeEntityTypes itemType="CCompositeEntityType" /></CMapTypes>'
_guid = [1000]
def ent_xml(name, pos, yaw=0., lod=100., flags=1572864, parent=-1, level='LODTYPES_DEPTH_ORPHANHD', nchild=0, childlod=0., mlo=None, scale=1., interior=False):
    _guid[0] += 1; h = yaw / 2; sg = 1 if (mlo is not None) else -1    # normale Entities speichern die inverse Rotation
    return f'<Item type="{"CMloInstanceDef" if mlo is not None else "CEntityDef"}"><archetypeName>{name}</archetypeName><flags value="{flags}" /><guid value="{_guid[0]}" />' + vx('position', pos) + f'<rotation x="0" y="0" z="{f(sg * math.sin(h))}" w="{f(math.cos(h))}" /><scaleXY value="{f(scale)}" /><scaleZ value="{f(scale)}" /><parentIndex value="{parent}" /><lodDist value="{f(lod)}" /><childLodDist value="{f(childlod)}" /><lodLevel>{level}</lodLevel><numChildren value="{nchild}" /><priorityLevel>PRI_REQUIRED</priorityLevel><extensions /><ambientOcclusionMultiplier value="255" /><artificialAmbientOcclusion value="255" /><tintValue value="0" />' + (f'<groupId value="0" /><floorId value="0" /><defaultEntitySets /><numExitPortals value="{mlo}" /><MLOInstflags value="0" />' if mlo is not None else '') + '</Item>'
def ymap_xml(name, ents, lo, hi, slo, shi, parent='', flags=0, content=1, tcm=(), cargens=()):
    return f'<?xml version="1.0" encoding="UTF-8"?><CMapData><name>{name}</name><parent>{parent}</parent><flags value="{flags}" /><contentFlags value="{content}" />' + vx('streamingExtentsMin', slo) + vx('streamingExtentsMax', shi) + vx('entitiesExtentsMin', lo) + vx('entitiesExtentsMax', hi) + '<entities>' + ''.join(ents) + '</entities><containerLods itemType="rage__fwContainerLodDef" /><boxOccluders itemType="BoxOccluder" /><occludeModels itemType="OccludeModel" /><physicsDictionaries /><instancedData><ImapLink /><PropInstanceList itemType="rage__fwPropInstanceListDef" /><GrassInstanceList itemType="rage__fwGrassInstanceListDef" /></instancedData><timeCycleModifiers itemType="CTimeCycleModifier">' + \
        ''.join(f'<Item><name>{n.lower()}</name>' + vx('minExtents', a) + vx('maxExtents', b) + f'<percentage value="{p}" /><range value="{r}" /><startHour value="{(h or (0, 23))[0]}" /><endHour value="{(h or (0, 23))[1]}" /></Item>' for n, a, b, p, r, *h in tcm) + '</timeCycleModifiers><carGenerators itemType="CCarGen">' + \
        ''.join('<Item>' + vx('position', p) + f'<orientX value="{f(5 * math.cos(y))}" /><orientY value="{f(5 * math.sin(y))}" /><perpendicularLength value="2.6" /><carModel>{m}</carModel><flags value="0" /><bodyColorRemap1 value="-1" /><bodyColorRemap2 value="-1" /><bodyColorRemap3 value="-1" /><bodyColorRemap4 value="-1" /><popGroup /><livery value="-1" /></Item>' for p, y, m in cargens) + \
        '</carGenerators><LODLightsSOA><direction itemType="FloatXYZ" /><falloff /><falloffExponent /><timeAndStateFlags /><hash /><coneInnerAngle /><coneOuterAngleOrCapExt /><coronaIntensity /></LODLightsSOA><DistantLODLightsSOA><position itemType="FloatXYZ" /><RGBI /><numStreetLights value="0" /><category value="0" /></DistantLODLightsSOA><block><version value="0" /><flags value="0" /><name>easthaven</name><exportedBy>easthaven-gen</exportedBy><owner>matrisv</owner><time></time></block></CMapData>'
