"""Modell -> CodeWalker-XML (.yft.xml / .ydr.xml / .ytyp.xml). Aufruf: python export.py <ausgabeordner>"""
import os, sys, numpy as np, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshlib as ML, model as MD, mods, textures
from scipy.spatial.transform import Rotation as Ro
from scipy.spatial import cKDTree

NAME = 'schwalbe'
O = np.array([0, .620, .500])                     # Fahrzeugursprung in Baukoordinaten
f = lambda v: ('%.7g' % float(v))
xyz = lambda t, v: '<%s x="%s" y="%s" z="%s" />' % (t, *map(f, v))


def tag(s):
    x = 0
    for c in s.upper():
        x = (x << 4) + ord(c)
        t = x & 0xF0000000
        if t:
            x ^= t >> 24
        x &= ~t & 0xffffffff
    return x % 0xFE8F + 0x170


# ------------------------------------------------------------------ Skelett
RK = MD.RAKE
RX = Ro.from_rotvec([RK, 0, 0])
AX = np.array([0, -np.sin(RK), np.cos(RK)])
on_axis = lambda z: MD.ST + AX * ((z - MD.ST[2]) / AX[2])
I3 = Ro.identity()
ALL = 'RotX, RotY, RotZ, TransX, TransY, TransZ, Unk0'
RU, R_ = 'RotX, RotY, RotZ, Unk0', 'RotX, RotY, RotZ'
# (Name, Eltern, Weltposition [Baukoord.], Rotation, Flags)
BONES = [
    ('chassis', None, O, I3, ALL),
    ('seat_f', 'chassis', (0, .190, .890), I3, R_),
    ('seat_r', 'chassis', (0, -.075, .900), I3, R_),
    ('engine', 'chassis', (0, .620, .360), I3, R_),
    ('overheat', 'chassis', (0, .800, .440), I3, R_),
    ('petroltank', 'chassis', (0, .200, .640), I3, R_),
    ('exhaust', 'chassis', (MD.EX_X, -.215, .268), I3, R_),
    ('platelight', 'chassis', (0, -.385, .455), I3, R_),
    ('taillight_l', 'chassis', (0, -.402, .514), I3, R_),
    ('brakelight_l', 'chassis', (0, -.402, .493), I3, R_),
    ('headlight_l', 'chassis', (0, 1.052, .818), I3, R_),
    ('bodyshell', 'chassis', O, I3, R_),
    ('dials', 'chassis', MD.DIAL_C, I3, R_),
    ('misc_e', 'chassis', MD.DIAL_C + MD.DIAL_D * .0016, Ro.from_matrix(ML.axis_frame(MD.DIAL_D, (0, 1, 0))), R_),   # Drehachse der Tachonadel
    ('dashglow', 'chassis', MD.DIAL_C + np.array([0, 0, .03]), I3, R_),
    ('misc_a', 'chassis', (MD.EX_X, .300, .260), I3, R_),
    ('misc_b', 'chassis', (0, .220, .800), I3, R_),
    ('misc_c', 'chassis', (0, -.220, .680), I3, R_),
    ('misc_g', 'chassis', (0, .880, .600), I3, R_),
    ('misc_h', 'chassis', (0, 1.050, .820), I3, R_),
    ('misc_l', 'chassis', (0, 1.020, .694), I3, R_),
    ('extra_1', 'chassis', (0, .520, .215), I3, R_),
    ('extra_2', 'chassis', (0, .520, .215), I3, R_),
    ('forks_u', 'chassis', on_axis(.640), RX, RU),
    ('misc_f', 'forks_u', (0, 1.050, .600), RX, R_),
    ('forks_l', 'forks_u', on_axis(.330), RX, ALL),
    ('wheel_lf', 'forks_l', MD.AX_F, I3, ALL),
    ('swingarm', 'chassis', (0, .400, .275), I3, RU),
    ('wheel_lr', 'swingarm', MD.AX_R, I3, ALL),
    ('handlebars', 'chassis', on_axis(.950), RX, RU),
    ('hbgrip_l', 'handlebars', MD.bar_c(-.255), I3, R_),
    ('hbgrip_r', 'handlebars', MD.bar_c(.255), I3, R_),
    ('misc_d', 'handlebars', MD.bar_c(-.322), RX, R_),
    ('indicator_lf', 'handlebars', MD.bar_c(-.3465) + np.array([0, .030, 0]), I3, R_),
    ('indicator_rf', 'handlebars', MD.bar_c(.3465) + np.array([0, .030, 0]), I3, R_),
    ('indicator_lr', 'handlebars', MD.bar_c(-.3465) - np.array([0, .030, 0]), I3, R_),
    ('indicator_rr', 'handlebars', MD.bar_c(.3465) - np.array([0, .030, 0]), I3, R_),
]
# Tiefensuche, damit Eltern vor Kindern stehen (ist oben schon so); Index-Tabellen
BIX = {b[0]: i for i, b in enumerate(BONES)}
BPOS = {b[0]: np.asarray(b[2], float) - O for b in BONES}
BROT = {b[0]: b[3] for b in BONES}


def skeleton_xml():
    n = len(BONES)
    par = [-1 if b[1] is None else BIX[b[1]] for b in BONES]
    x = ['<Skeleton>', '<Unknown1C value="16777216" />', '<Unknown50 value="%d" />' % 0x5C4A17B1, '<Unknown54 value="%d" />' % 0x2E5B9D43, '<Unknown58 value="%d" />' % 0x71C3E8A5, '<Bones>']
    T = []
    for i, (nm, p, pos, rot, fl) in enumerate(BONES):
        sib = next((j for j in range(i + 1, n) if par[j] == par[i] and i > 0), -1)
        if p is None:
            t, q = np.zeros(3), I3
        else:
            t = BROT[p].inv().apply(BPOS[nm] - BPOS[p])
            q = BROT[p].inv() * rot
        Q = q.as_quat()
        T.append((q.as_matrix(), t))
        x += ['<Item>', f'<Name>{nm}</Name>', f'<Tag value="{0 if p is None else tag(nm)}" />', f'<Index value="{i}" />', f'<ParentIndex value="{par[i]}" />', f'<SiblingIndex value="{sib}" />', f'<Flags>{fl}</Flags>',
              xyz('Translation', t), '<Rotation x="%s" y="%s" z="%s" w="%s" />' % tuple(map(f, Q)), '<Scale x="1" y="1" z="1" />', '<TransformUnk x="0" y="0" z="0" w="1" />', '</Item>']
    x += ['</Bones>', '</Skeleton>']
    bt = ['<BoneTransforms unk="1">']
    for (nm, *_), _t in zip(BONES, T):
        R, t = BROT[nm].as_matrix(), BPOS[nm]
        bt.append('<Item>\n' + '\n'.join(' '.join(f(v) for v in (*R[k], t[k])) for k in range(3)) + '\n</Item>')
    bt.append('</BoneTransforms>')
    return '\n'.join(x), '\n'.join(bt)


# ------------------------------------------------------------------ Shader
V4 = lambda n, a=0, b=0, c=0, d=0: f'<Item name="{n}" type="Vector" x="{f(a)}" y="{f(b)}" z="{f(c)}" w="{f(d)}" />'
TX = lambda n, t=None: f'<Item name="{n}" type="Texture"><Name>{t}</Name></Item>' if t else f'<Item name="{n}" type="Texture" />'
ARR = lambda n, k: f'<Item name="{n}" type="Array">' + '<Value x="0" y="0" z="0" w="0" />' * k + '</Item>'


def shader_xml(kind, **k):
    refl = k.get('refl', .45)
    env = [V4('envEffTexTileUV', 8), V4('envEffScale', 1, .001), V4('envEffThickness', 25), V4('reflectivePower', refl)]
    dirt = [V4('dirtColor', .231372, .223529, .203921), V4('dirtLevelMod', 1, 1, 1, 1)]
    dmg = [ARR('DamagedWheelOffsets', 2), V4('DamageTextureOffset'), V4('DamageMultiplier'), V4('BoundRadius')]
    col = V4('matDiffuseColor', *k.get('col', (2, 5, 5)))
    MUD = 'vehicle_genericmud_car'
    if kind == 'vehicle_paint1':
        h, b, p = 'hash_C333CC82', 0, [TX('DiffuseSampler', 'vehicle_generic_smallspecmap'), TX('DamageSampler'), TX('DirtSampler', MUD), TX('SpecSampler', 'vehicle_generic_alloy_silver_spec')] + env + \
            [V4('specular2Color_DirLerp', 0, .5), V4('specMapIntMask', 1), V4('specularIntensityMult', .15), V4('specularFalloffMult', 180), V4('specularFresnel', .97)] + dirt + [col] + dmg
    elif kind == 'vehicle_mesh':
        h, b, p = 'hash_24D1C05C', 0, [TX('DiffuseSampler', k['d']), TX('DamageSampler'), TX('DirtSampler', MUD), TX('BumpSampler', k['n']), TX('SpecSampler', k['s'])] + env + [V4('specular2Color_DirLerp', 0, .5)] + dirt + [col] + dmg
    elif kind == 'vehicle_tire':
        h, b, p = 'hash_80E16BEE', 0, [TX('DiffuseSampler', k['d']), TX('DirtSampler', 'vehicle_generic_tyrewall_dirt'), TX('BumpSampler', k['n']), TX('SpecSampler', k['s'])] + env + [V4('specular2Color_DirLerp', 0, .5)] + dirt + \
            [col, ARR('matWheelWorldViewProj', 4), ARR('matWheelWorld', 4), V4('tyreDeformParams2', .262, 1495.05), V4('tyreDeformParams', 0, 0, 0, 1)]
    elif kind == 'vehicle_lightsemissive':
        h, b, p = 'hash_15C02012', 1, [TX('DiffuseSampler', k['d']), TX('DamageSampler'), TX('DirtSampler', 'vehicle_generic_glassdirt'), TX('SpecSampler', 'vehicle_generic_smallspecmap')] + env + \
            [V4('specMapIntMask', 1)] + dirt + [ARR('dimmerSetPacked', 5), V4('emissiveMultiplier', 4), V4('matDiffuseColor', 1, 1, 1)] + dmg
    elif kind == 'vehicle_vehglass':
        h, b, p = 'hash_B88DC892', 1, [TX('DiffuseSampler', k['d']), TX('DamageSampler'), TX('DirtSampler', 'vehicle_generic_glassdirt'), TX('SpecSampler', 'vehicle_generic_smallspecmap')] + env + [V4('specMapIntMask', 1)] + dirt + [V4('matDiffuseColor', 1, 1, 1)] + dmg
    elif kind == 'vehicle_dash_emissive_opaque':
        h, b, p = 'hash_0F260DED', 0, [TX('DiffuseSampler', k['d']), TX('DamageSampler'), TX('SpecSampler', 'schw_dark_s')] + env + [V4('specMapIntMask', 1), col] + dmg
    elif kind == 'vehicle_licenseplate':
        h, b, p = 'hash_8F5E680F', 0, [TX('DamageSampler'), TX('DirtSampler', MUD), TX('PlateBgSampler', 'plate01'), TX('PlateBgBumpSampler', 'plate01_n'), TX('FontSampler', 'vehicle_generic_plate_font'), TX('FontNormalSampler', 'vehicle_generic_plate_font_n'),
             V4('DistEpsilonScaleMin', 10, 10), V4('DistMapCenterVal', .5), V4('FontNormalScale', 5), V4('LicensePlateFontTint', 1, 1, 1), V4('LicensePlateFontExtents', .043, .38, .944627, .840627), V4('NumLetters', 16, 4), V4('LetterSize', .0625, .25),
             V4('LetterIndex2', 63, 63, 62), V4('LetterIndex1', 10, 21, 10, 23)] + env + [V4('bumpiness', 5)] + dirt + [V4('matDiffuseColor', 1, 1, 1)] + dmg
    return f'<Item>\n<Name>{kind}</Name>\n<FileName>{h}</FileName>\n<RenderBucket value="{b}" />\n<Parameters>\n' + '\n'.join(p) + '\n</Parameters>\n</Item>'


def _m(d, n='schw_flat_n', s='schw_parts_s', **k):
    return dict(kind='vehicle_mesh', d=d, n=n, s=s, **k)


SH = collections.OrderedDict([
    ('paint1', dict(kind='vehicle_paint1', col=(2, 1, 1), refl=.55)), ('paint2', dict(kind='vehicle_paint1', col=(2, 2, 2), refl=.55)),
    ('chrome', _m('schw_chrome', s='schw_white_s', refl=1.2)), ('mirror', _m('schw_chrome', s='schw_white_s', refl=1.6)), ('parts', _m('schw_parts')),
    ('leather', _m('schw_leather', 'schw_leather_n', 'schw_leather_s', refl=.25)), ('leather_w', _m('schw_leather_w', 'schw_leather_n', 'schw_leather_s', refl=.25)), ('leather_b', _m('schw_leather_b', 'schw_leather_n', 'schw_leather_s', refl=.25)),
    ('mat', _m('schw_mat', 'schw_mat_n', 'schw_dark_s', refl=.1)), ('emblem', _m('schw_emblem')), ('dial', dict(kind='vehicle_dash_emissive_opaque', d='schw_dial')),
    ('lights', dict(kind='vehicle_lightsemissive', d='schw_lights', refl=.6)), ('glass', dict(kind='vehicle_vehglass', d='schw_glass', refl=.6)), ('glass_d', dict(kind='vehicle_vehglass', d='schw_glass_d', refl=.6)), ('plate', dict(kind='vehicle_licenseplate')),
    ('w_tyre', dict(kind='vehicle_tire', d='schw_tyre', n='schw_tyre_n', s='schw_tyre_s', refl=.1)), ('w_chrome', dict(kind='vehicle_tire', d='schw_chrome', n='schw_flat_n', s='schw_white_s', refl=1.2)),
    ('w_alu', dict(kind='vehicle_tire', d='schw_alu', n='schw_flat_n', s='schw_alu_s', refl=.45)), ('w_black', dict(kind='vehicle_tire', d='schw_tyre', n='schw_flat_n', s='schw_tyre_s', refl=.1))])
MATMAP = dict(lens_head=('lights', 0, 0), lens_orange=('lights', 1, 0), lens_red=('lights', 0, 1), tyre=('w_tyre',), tread=('w_tyre',))
LAY = dict(vehicle_paint1=(1, 0), vehicle_mesh=(1, 1), vehicle_tire=(1, 1), vehicle_lightsemissive=(1, 0), vehicle_vehglass=(1, 0), vehicle_dash_emissive_opaque=(1, 0), vehicle_licenseplate=(1, 0))


# ------------------------------------------------------------------ Dezimieren (bpy)
def decimate(p, target):
    import bpy
    V, inv = np.unique(np.round(p.V, 6), axis=0, return_inverse=True)
    F = inv.ravel()[p.F]
    F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    if len(F) <= target:
        return p
    n = ML.corner_normals(V, F, 60)
    me = bpy.data.meshes.new('d')
    me.from_pydata(V.tolist(), [], F.tolist())
    o = bpy.data.objects.new('d', me)
    bpy.context.scene.collection.objects.link(o)
    m = o.modifiers.new('m', 'DECIMATE')
    m.ratio = target / len(F)
    m.use_symmetry = True
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    e.calc_loop_triangles()
    W = np.empty(len(e.vertices) * 3); e.vertices.foreach_get('co', W)
    G = np.empty(len(e.loop_triangles) * 3, int); e.loop_triangles.foreach_get('vertices', G)
    W, G = W.reshape(-1, 3), G.reshape(-1, 3)
    bpy.data.objects.remove(o)
    q = p.copy(V=W, F=G, uv=None if p.uv is None else p.uv[cKDTree(p.V).query(W)[1]])
    # Normalen vom feinen Netz uebernehmen, wenn sie zur Flaeche passen
    cp = V[F].reshape(-1, 3)
    cn = n.reshape(-1, 3)
    own = ML.corner_normals(W, G, p.crease).reshape(-1, 3)
    d, ix = cKDTree(cp).query(W[G].reshape(-1, 3), k=8)
    s = np.einsum('ijk,ik->ij', cn[ix], own)
    w = np.where(s > .75, 1 / (d + 1e-4), 0)
    N = np.einsum('ij,ijk->ik', w, cn[ix]) + own * 1e-3
    q.N = (N / np.linalg.norm(N, axis=1, keepdims=True)).reshape(-1, 3, 3)
    return q


# ------------------------------------------------------------------ Geometrie sammeln
def gather(parts, origin, rot=I3, bones=True, wheel=False):
    G = collections.defaultdict(lambda: [[], [], [], [], [], [], []])
    for p in parts:
        if not len(p.F):
            continue
        m = MATMAP.get(p.mat, (p.mat,))
        N = getattr(p, 'N', None)
        N = ML.corner_normals(p.V, p.F, p.crease) if N is None else N
        V = p.V[p.F].reshape(-1, 3)
        k = len(V)
        if p.cell:
            uv = np.tile((np.array(p.cell) + .5) / 8, (k, 1))
        elif p.mat.startswith('paint'):
            uv = np.stack([(V[:, 1] + .5) / 2, (1.2 - V[:, 2]) / 1.3], 1)
        elif p.uv is not None:
            uv = p.uv[p.F].reshape(-1, 2)
            if len(m) == 3:
                uv = (np.clip(uv, .01, .99) + np.array(m[1:])) / 2
        else:
            uv = V[:, [1, 2]] * 4
        if p.mat == 'tread':
            uv = np.stack([np.full(k, .3), .5 + V[:, 0] * .4], 1)
        uv1 = uv
        if m[0] == 'plate':
            uv1 = np.stack([np.interp(uv[:, 0], [0, 1], [.283, .4145]), np.interp(uv[:, 1], [0, 1], [.4161, .4932])], 1)
            uv1 = np.stack([uv1[:, 0], np.where(uv[:, 1] > .5, .4161, .4932)], 1)
            uv = np.stack([uv[:, 0], 1 - uv[:, 1]], 1)
        n = N.reshape(-1, 3)
        # Tangente aus UV-Gradient
        P = V.reshape(-1, 3, 3)
        T3 = uv.reshape(-1, 3, 2)
        e1, e2, d1, d2 = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0], T3[:, 1] - T3[:, 0], T3[:, 2] - T3[:, 0]
        det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
        ok = np.abs(det) > 1e-12
        tg = np.where(ok[:, None], (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / np.where(ok, det, 1)[:, None], e1)
        bt = np.where(ok[:, None], (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / np.where(ok, det, 1)[:, None], 0)
        tg, bt = tg.repeat(3, 0), bt.repeat(3, 0)
        tg = tg - n * np.einsum('ij,ij->i', n, tg)[:, None]
        L = np.linalg.norm(tg, axis=1)
        alt = np.cross(n, np.where(np.abs(n[:, :1]) < .9, [[1., 0, 0]], [[0, 1., 0]]))
        tg = np.where(L[:, None] > 1e-9, tg / np.maximum(L, 1e-9)[:, None], alt / np.linalg.norm(alt, axis=1, keepdims=True))
        hand = np.where(np.einsum('ij,ij->i', np.cross(n, tg), bt) < 0, -1., 1.)
        g = G[m[0]]
        g[0].append(V if wheel else rot.inv().apply(V - origin))
        g[1].append(np.full(k, BIX[p.bone] if bones else 0))
        g[2].append(rot.inv().apply(n))
        c = np.tile([255, 255, 255, 255], (k, 1)) if not (p.light or m[0] == 'lights') else np.tile([255, 255, 0, p.light], (k, 1))
        g[3].append(c)
        g[4].append(uv); g[5].append(uv1)
        g[6].append(np.c_[rot.inv().apply(tg), hand])
    out = {}
    for m in SH:
        if m in G:
            a = [np.concatenate(x) for x in G[m]]
            key = np.c_[np.round(a[0] * 2e5), a[1], np.round(a[2] * 400), a[3], np.round(a[4] * 8192), np.round(a[5] * 8192), a[6][:, 3], np.round(a[6][:, :3] * 6) if LAY[SH[m]['kind']][1] else a[1] * 0]
            key = np.ascontiguousarray(key.astype(np.int64)).view([('', np.int64)] * key.shape[1]).ravel()
            _, i, inv = np.unique(key, return_index=True, return_inverse=True)
            F = inv.reshape(-1, 3)
            F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
            # Vertexreihenfolge nach erster Verwendung
            u, first = np.unique(F, return_index=True)
            order = u[np.argsort(first)]
            re = np.full(len(i), -1); re[order] = np.arange(len(order))
            out[m] = [x[i][order] for x in a], re[F]
    return out


def chunks(a, F, lim=60000):
    if len(a[0]) <= lim:
        return [(a, F)]
    out, s = [], 0
    while s < len(F):
        e = min(len(F), s + 21000)
        while len(np.unique(F[s:e])) > lim:
            e = s + (e - s) * 9 // 10
        u, inv = np.unique(F[s:e], return_inverse=True)
        out.append(([x[u] for x in a], inv.reshape(-1, 3)))
        s = e
    return out


def model_xml(lvl, geo, shidx, nb, skinned=True):
    x = [f'<DrawableModels{lvl}>', '<Item>', '<RenderMask value="255" />', f'<Flags value="{int(skinned)}" />', f'<HasSkin value="{int(skinned)}" />', '<BoneIndex value="0" />', f'<Unknown1 value="{nb if skinned else 0}" />', '<Geometries>']
    for m, (a, F) in geo.items():
        _, tang = LAY[SH[m]['kind']]
        for a_, F_ in chunks(a, F):
            lo, hi = a_[0].min(0), a_[0].max(0)
            x += ['<Item>', f'<ShaderIndex value="{shidx[m]}" />', '<BoundingBoxMin x="%s" y="%s" z="%s" w="0" />' % tuple(map(f, lo)), '<BoundingBoxMax x="%s" y="%s" z="%s" w="0" />' % tuple(map(f, hi))]
            if skinned:
                x.append('<BoneIDs>' + ', '.join(map(str, range(nb))) + '</BoneIDs>')
            lay = ['Position'] + (['BlendWeights', 'BlendIndices'] if skinned else []) + ['Normal', 'Colour0', 'TexCoord0', 'TexCoord1'] + (['Tangent'] if tang else [])
            x += ['<VertexBuffer>', '<Flags value="0" />', '<Layout type="GTAV1">'] + [f'<{l} />' for l in lay] + ['</Layout>', '<Data>']
            for i in range(len(a_[0])):
                r = ['%.6f %.6f %.6f' % tuple(a_[0][i])]
                if skinned:
                    r += ['0 0 255 0', f'0 0 {int(a_[1][i])} 0']
                r += ['%.4f %.4f %.4f' % tuple(a_[2][i]), '%d %d %d %d' % tuple(a_[3][i]), '%.5f %.5f' % tuple(a_[4][i]), '%.5f %.5f' % tuple(a_[5][i])]
                if tang:
                    r.append('%.4f %.4f %.4f %d' % tuple(a_[6][i]))
                x.append('   '.join(r))
            x += ['</Data>', '</VertexBuffer>', '<IndexBuffer>', '<Data>'] + [' '.join(map(str, r)) for r in F_.reshape(-1, 3)] + ['</Data>', '</IndexBuffer>', '</Item>']
    return '\n'.join(x + ['</Geometries>', '</Item>', f'</DrawableModels{lvl}>'])


LV = ('High', 'Medium', 'Low', 'VeryLow')


def bbox(geos):
    P = np.vstack([a[0] for g in geos for a, F in g.values()])
    return P.min(0), P.max(0)


def drawable_head(name, geos, lo, hi):
    c = (lo + hi) / 2
    P = np.vstack([a[0] for g in geos for a, F in g.values()])
    r = np.linalg.norm(P - c, axis=1).max()
    fl = [1 if k < len(geos) else 0 for k in range(4)]
    dist = [9998 if k < len(geos) else 9998 for k in range(4)]
    return c, r, [f'<Name>{name}</Name>' if name else '<Name />', '<Matrix>\n1 0 0\n0 1 0\n0 0 1\n0 0 0\n</Matrix>', xyz('BoundingSphereCenter', c), f'<BoundingSphereRadius value="{f(r)}" />', xyz('BoundingBoxMin', lo), xyz('BoundingBoxMax', hi)] + \
        [f'<LodDist{n} value="{d}" />' for n, d in zip(('High', 'Med', 'Low', 'Vlow'), dist)] + [f'<Flags{n} value="{d}" />' for n, d in zip(('High', 'Med', 'Low', 'Vlow'), fl)]


# ------------------------------------------------------------------ Physik
MAT_BIKE = 116


def tri_mass(V, F):
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    v = np.einsum('ij,ij->i', a, np.cross(b, c)) / 6
    return abs(v.sum()), ((a + b + c) / 4 * v[:, None]).sum(0) / v.sum()


def hull(pts):
    from scipy.spatial import ConvexHull
    pts = np.asarray(pts, float)
    h = ConvexHull(pts)
    V = pts[h.vertices]
    re = {v: i for i, v in enumerate(h.vertices)}
    F = np.array([[re[i] for i in s] for s in h.simplices])
    c = V.mean(0)
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    fl = np.einsum('ij,ij->i', n, V[F].mean(1) - c) < 0
    F[fl] = F[fl][:, ::-1]
    return V, F


def collision():
    """Kollisionsnetz aus wenigen konvexen Koerpern, folgt der Aussenform"""
    H = []
    def loft_(rows):
        H.append(hull([(sx * w, y, z) for w, y, z in rows for sx in (-1, 1)]))
    k = .025                                                       # Margin -> etwas nach innen
    loft_([(.140, .40, .33), (.140, .40, .73), (.115, -.05, .73), (.140, -.05, .42), (.090, -.24, .60), (.110, -.24, .36), (.05, -.33, .33), (.05, -.30, .52)])    # Heck
    loft_([(.110, .49, .76), (.110, -.05, .76), (.110, .49, .83), (.110, -.05, .83)])                                                                                    # Sitz
    loft_([(.105, .80, .34), (.105, .40, .33), (.090, .80, .62), (.090, .45, .49)])                                                                                      # Tunnel
    loft_([(.245, .86, .33), (.245, .90, .60), (.235, .87, .79), (.130, .80, .84), (.130, .90, .33), (.130, .80, .33), (.055, 1.03, .87), (.055, 1.00, .70), (.09, .80, .60)])     # Beinschild/Lampe
    loft_([(.150, .78, .98), (.150, .80, .94), (.330, .69, 1.00), (.330, .71, 1.04), (.05, .84, .97)])                                                                  # Lenker
    loft_([(.050, 1.36, .57), (.060, 1.20, .63), (.060, 1.02, .62), (.050, 1.02, .55), (.050, 1.20, .565)])                                                             # Kotfluegel
    loft_([(.040, -.28, .47), (.040, -.38, .47), (.040, -.38, .55), (.040, -.28, .55), (.045, -.345, .33)])                                                             # Ruecklicht/Kennz.
    loft_([(.190, .55, .24), (.190, -.18, .25), (.150, .55, .27), (.150, -.18, .28), (.250, .80, .30), (.250, .56, .30)])                                               # Trittbrett/Auspuff
    V, F, o = [], [], 0
    for v, t in H:
        V.append(v - O); F.append(t + o); o += len(v)
    return np.vstack(V), np.vstack(F), H


def bound_xml(typ, lo, hi, margin, vol, inert, pos, extra='', cen=None, mat=0, R=None):
    c = (np.asarray(lo) + hi) / 2 if cen is None else cen
    R = np.eye(3) if R is None else R
    r = np.linalg.norm((np.asarray(hi) - lo) / 2)
    if typ == 'Disc':
        r = hi[1]
    if typ == 'Capsule':
        r = hi[1]
    ct = '\n'.join(' '.join(f(v) for v in (*R[k], 0)) for k in range(3)) + '\n' + ' '.join(f(v) for v in (*pos, 1))
    return '\n'.join([f'<Item type="{typ}">', xyz('BoxMin', lo), xyz('BoxMax', hi), xyz('BoxCenter', c), xyz('SphereCenter', c), f'<SphereRadius value="{f(r)}" />', f'<Margin value="{f(margin)}" />', f'<Volume value="{f(vol)}" />', xyz('Inertia', inert),
                      f'<MaterialIndex value="{mat}" />', '<MaterialColourIndex value="0" />', '<ProceduralID value="0" />', '<RoomID value="0" />', '<PedDensity value="0" />', '<UnkFlags value="0" />', '<PolyFlags value="0" />', '<UnkType value="2" />',
                      '<CompositeTransform>', ct, '</CompositeTransform>', extra, '</Item>']), ct


def physics_xml(wheel_geo, shidx):
    V, F, _ = collision()
    lo, hi = V.min(0) - .025, V.max(0) + .025
    vol, cg = tri_mass(V, F)
    s = hi - lo
    unit = lambda s: np.array([s[1] ** 2 + s[2] ** 2, s[0] ** 2 + s[2] ** 2, s[0] ** 2 + s[1] ** 2]) / 12
    gc = (V.min(0) + V.max(0)) / 2
    ex = '\n'.join([xyz('GeometryCenter', gc), '<UnkFloat1 value="0" />', '<UnkFloat2 value="0" />', '<Materials>', '<Item>', f'<Type value="{MAT_BIKE}" />', '<ProceduralID value="0" />', '<RoomID value="0" />', '<PedDensity value="0" />', '<Flags>NONE</Flags>',
                    '<MaterialColourIndex value="0" />', '<Unk value="0" />', '</Item>', '</Materials>', '<Vertices>'] + ['%s, %s, %s' % tuple(map(f, v)) for v in V - gc] + ['</Vertices>', '<Polygons>'] +
                   ['<Triangle m="0" v1="%d" v2="%d" v3="%d" f1="0" f2="0" f3="0" />' % tuple(t) for t in F] + ['</Polygons>'])
    C, T = [], []
    def add(*a, **k):
        x, t = bound_xml(*a, **k)
        C.append(x)
        T.append('<Item>\n' + t[:-2] + ' 0\n</Item>')
    add('Geometry', lo, hi, .025, vol, unit(s), np.zeros(3), ex)
    Rs = Ro.from_rotvec([np.pi / 2, 0, 0]).as_matrix()
    add('Capsule', np.array([-.22, -.44, -.22]), np.array([.22, .44, .22]), .22, .112, np.array([.0586, .0223, .0586]), BPOS['seat_f'] + np.array([0, 0, .30]), R=Rs)
    hw, r = .045, MD.RT
    wi = np.array([r * r / 4 + hw * hw / 3, r * r / 2, r * r / 4 + hw * hw / 3])
    for w in ('wheel_lr', 'wheel_lf'):
        add('Disc', np.array([-hw, -r, -r]), np.array([hw, r, r]), hw, np.pi * r * r * 2 * hw, wi, BPOS[w])
    ground = -O[2]
    blo, bhi = np.array([-.33, .5 * (-.62 - .38) * 0 - .98, ground + .16]), np.array([.33, .76, .52])
    bc, bh = (blo + bhi) / 2, (bhi - blo) / 2
    add('Box', -bh, bh, .04, np.prod(2 * bh), unit(2 * bh), bc, mat=MAT_BIKE)
    masses = [48., 49.087463, 9., 8., 185.]
    inert = [unit(s) * masses[0], np.array([.0586, .0223, .0586]) * masses[1], wi * masses[2], wi * masses[3], unit(2 * bh) * masses[4]]
    vols = [vol, .112, np.pi * r * r * 2 * hw, np.pi * r * r * 2 * hw, np.prod(2 * bh)]
    names = ['chassis', 'seat_f', 'wheel_lr', 'wheel_lf', 'chassis_dummy']
    tags = [0, tag('seat_f'), tag('wheel_lr'), tag('wheel_lf'), 39433]
    M = sum(masses)
    clo = np.minimum.reduce([lo, blo, BPOS['wheel_lr'] - [hw, r, r]])
    chi = np.maximum.reduce([hi, bhi, BPOS['wheel_lf'] + [hw, r, r], BPOS['seat_f'] + [.22, .22, .74]])
    It = unit(np.array([.6, 1.5, .8])) * M
    r3 = lambda t, v: xyz(t, [v] * 3)
    x = ['<Physics>', '<LOD1>', f'<Unknown14 value="{f(It.max() / 1e4)}" />', f'<Unknown18 value="{f(It.max())}" />', '<Unknown1C value="0" />', xyz('PositionOffset', [0, 0, 0]), xyz('Unknown40', [0, 0, 0]), xyz('Unknown50', [0, 0, 0]),
         r3('DampingLinearC', .02), r3('DampingLinearV', .02), r3('DampingLinearV2', .01), r3('DampingAngularC', .02), r3('DampingAngularV', .02), r3('DampingAngularV2', .01),
         '<Archetype>', f'<Name>{NAME}</Name>', f'<Mass value="{f(M)}" />', f'<MassInv value="{f(1 / M)}" />', '<Unknown48 value="1" />', '<Unknown4C value="150" />', '<Unknown50 value="6.2831855" />', '<Unknown54 value="1" />', xyz('InertiaTensor', It), xyz('InertiaTensorInv', 1 / It),
         '<Bounds type="Composite">', xyz('BoxMin', clo), xyz('BoxMax', chi), xyz('BoxCenter', (clo + chi) / 2), xyz('SphereCenter', (clo + chi) / 2), f'<SphereRadius value="{f(np.linalg.norm(chi - clo) / 2)}" />', '<Margin value="0" />', f'<Volume value="{f(sum(vols))}" />', xyz('Inertia', It / M),
         '<MaterialIndex value="0" />', '<MaterialColourIndex value="0" />', '<ProceduralID value="0" />', '<RoomID value="0" />', '<PedDensity value="0" />', '<UnkFlags value="0" />', '<PolyFlags value="0" />', '<UnkType value="2" />', '<Children>'] + C + ['</Children>', '</Bounds>', '</Archetype>',
         '<Transforms>'] + T + ['</Transforms>', '<Groups>']
    for i, (n, m) in enumerate(zip(names, masses)):
        x += ['<Item>', f'<Name>{n}</Name>', f'<ParentIndex value="{255 if i == 0 else 0}" />', '<GlassWindowIndex value="0" />', '<GlassFlags value="0" />', '<Strength value="100" />', '<ForceTransmissionScaleUp value="0.25" />', '<ForceTransmissionScaleDown value="0.25" />', '<JointStiffness value="0" />',
              '<MinSoftAngle1 value="-1" />', '<MaxSoftAngle1 value="1" />', '<MaxSoftAngle2 value="1" />', '<MaxSoftAngle3 value="1" />', '<RotationSpeed value="0" />', '<RotationStrength value="0" />', '<RestoringStrength value="0" />', '<RestoringMaxTorque value="0" />', '<LatchStrength value="0" />',
              f'<Mass value="{f(m)}" />', '<MinDamageForce value="100" />', '<DamageHealth value="1000" />', '<UnkFloat5C value="0" />'] + [f'<UnkFloat{k} value="1" />' for k in ('60', '64', '68', '6C', '70', '74', '78', 'A8')] + ['</Item>']
    x += ['</Groups>', '<Children>']
    for i, (n, t, m, I, vv) in enumerate(zip(names, tags, masses, inert, vols)):
        x += ['<Item>', f'<GroupIndex value="{i}" />', f'<BoneTag value="{t}" />', f'<PristineMass value="{f(m)}" />', f'<DamagedMass value="{f(m)}" />', '<UnkFloat value="0" />', '<UnkVec x="0" y="0" z="0" w="0" />', '<InertiaTensor x="%s" y="%s" z="%s" w="%s" />' % (*map(f, I), f(vv * m)), '<Drawable>']
        if n in wheel_geo:
            g = wheel_geo[n]
            lo_, hi_ = bbox(g)
            x += drawable_head('', g, lo_, hi_)[2] + [model_xml(LV[k], q, shidx, 0, False) for k, q in enumerate(g)]
        else:
            z = [0, 0, 0]
            x += ['<Name />', '<Matrix>\n1 0 0\n0 1 0\n0 0 1\n0 0 0\n</Matrix>', xyz('BoundingSphereCenter', z), '<BoundingSphereRadius value="0" />', xyz('BoundingBoxMin', z), xyz('BoundingBoxMax', z)] + [f'<LodDist{q} value="0" />' for q in ('High', 'Med', 'Low', 'Vlow')] + [f'<Flags{q} value="0" />' for q in ('High', 'Med', 'Low', 'Vlow')]
        x += ['</Drawable>', '</Item>']
    return '\n'.join(x + ['</Children>', '</LOD1>', '</Physics>'])


# ------------------------------------------------------------------ Fragment schreiben
def fragment(path, name, geos, skel, bt, phys=None, nb=1, used=None, dname='skel'):
    lo, hi = bbox(geos)
    shidx = used
    c, r, head = drawable_head(dname, geos, lo, hi)
    if phys:                                  # Raeder mit einrechnen
        lo2, hi2 = np.minimum(lo, BPOS['wheel_lr'] - [.05, MD.RT, MD.RT]), np.maximum(hi, BPOS['wheel_lf'] + [.05, MD.RT, MD.RT])
        c, r = (lo2 + hi2) / 2, np.linalg.norm(hi2 - lo2) / 2
        head[2], head[3], head[4], head[5] = xyz('BoundingSphereCenter', c), f'<BoundingSphereRadius value="{f(r)}" />', xyz('BoundingBoxMin', lo2), xyz('BoundingBoxMax', hi2)
    x = ['<?xml version="1.0" encoding="UTF-8"?>', '<Fragment>', f'<Name>pack:/{name}</Name>', xyz('BoundingSphereCenter', c), f'<BoundingSphereRadius value="{f(r)}" />', '<UnknownB0 value="0" />', '<UnknownB8 value="0" />', '<UnknownBC value="0" />', '<UnknownC0 value="65280" />',
         f'<UnknownC4 value="{65 if phys else 67}" />', '<UnknownCC value="0" />', '<GravityFactor value="1" />', '<BuoyancyFactor value="1" />', '<Drawable>'] + head + ['<ShaderGroup>', '<Shaders>'] + [shader_xml(**SH[m]) for m in used] + ['</Shaders>', '</ShaderGroup>', skel]
    x += [model_xml(LV[k], g, shidx, nb) for k, g in enumerate(geos)]
    x += ['</Drawable>', bt] + ([phys] if phys else []) + ['</Fragment>']
    open(path, 'w').write('\n'.join(x))
    return lo, hi


def build_level(lv, q):
    ML.Q = q
    P = [p for p in MD.base_parts() if p.lod >= lv]
    if lv:                                     # Heck immer fein erzeugen, dann reduzieren
        ML.Q = .85
        b = [p for p in MD.rear_body() if p.name == 'body']
        P = [p for p in P if p.name != 'body'] + b
        ML.Q = q
    P = [decimate(p, p.target[lv]) if p.target and p.name == 'body' else p for p in P]
    ML.Q = max(q, .26)
    W = {n: [p for p in MD.wheel(n == 'wheel_lf') if p.lod >= lv] for n in ('wheel_lr', 'wheel_lf')}
    ML.Q = q
    return P, W


def vlow(P, W):
    keep = [p for p in P if (np.ptp(p.V, axis=0).max() > .16 or p.name in ('grip', 'bar', 'ox_body', 'headlens', 'taillens')) and p.name not in ('cowl_in', 'body_in', 'fender_in', 'hugger', 'tunnel_in')]
    keep = [decimate(p, max(24, int(len(p.F) * .30))) if len(p.F) > 60 else p for p in keep]
    ww = {}
    for n in W:
        k = {'tyre': 340, 'rim_in': 110, 'hub': 90}
        ww[n] = [decimate(p, k[p.name]) for p in W[n] if p.name in k] + [p for p in W[n] if p.name == 'spoke'][::2]
    return keep, ww


def ntri(g):
    return sum(len(F) for a, F in g.values())


def needle(out):
    """Tachonadel als eigenes Objekt (.ydr) mit Archetyp (.ytyp); das Client-Skript dreht es um z"""
    G = {}
    for k, q in enumerate((1., .35)):
        ML.Q = q
        P = MD.needle()
        G[k] = gather(P, np.zeros(3), bones=False, wheel=True)['parts']
    lo, hi = G[0][0][0].min(0), G[0][0][0].max(0)
    c, r = (lo + hi) / 2, np.linalg.norm(hi - lo) / 2
    nm = NAME + '_needle'
    tex = '\n'.join(['<TextureDictionary>', '<Item>', '<Name>schw_needle</Name>', '<Unk32 value="128" />', '<Usage>DIFFUSE</Usage>', '<UsageFlags>UNK24</UsageFlags>', '<ExtraFlags value="0" />', '<Width value="256" />', '<Height value="256" />', '<MipLevels value="7" />', '<Format>D3DFMT_DXT1</Format>', '<FileName>schwalbe/schw_parts.dds</FileName>', '</Item>', '</TextureDictionary>'])
    x = ['<?xml version="1.0" encoding="UTF-8"?>', '<Drawable>', f'<Name>{nm}.#dr</Name>', xyz('BoundingSphereCenter', c), f'<BoundingSphereRadius value="{f(r)}" />', xyz('BoundingBoxMin', lo), xyz('BoundingBoxMax', hi)] + \
        [f'<LodDist{a} value="{b}" />' for a, b in (('High', 4), ('Med', 25), ('Low', 9998), ('Vlow', 9998))] + [f'<Flags{a} value="{b}" />' for a, b in (('High', 1), ('Med', 1), ('Low', 0), ('Vlow', 0))] + \
        ['<ShaderGroup>', tex, '<Shaders>', '<Item>', '<Name>default</Name>', '<FileName>default.sps</FileName>', '<RenderBucket value="0" />', '<Parameters>', TX('DiffuseSampler', 'schw_needle'), V4('HardAlphaBlend', 1), V4('useTessellation', 0), V4('wetnessMultiplier', 1), V4('globalAnimUV1', 0, 1), V4('globalAnimUV0', 1), '</Parameters>', '</Item>', '</Shaders>', '</ShaderGroup>']
    for k, lv in enumerate(('High', 'Medium')):
        a, F = G[k]
        l, h = a[0].min(0), a[0].max(0)
        x += [f'<DrawableModels{lv}>', '<Item>', '<RenderMask value="255" />', '<Flags value="0" />', '<HasSkin value="0" />', '<BoneIndex value="0" />', '<Unknown1 value="0" />', '<Geometries>', '<Item>', '<ShaderIndex value="0" />', '<BoundingBoxMin x="%s" y="%s" z="%s" w="0" />' % tuple(map(f, l)), '<BoundingBoxMax x="%s" y="%s" z="%s" w="0" />' % tuple(map(f, h)),
              '<VertexBuffer>', '<Flags value="0" />', '<Layout type="GTAV1">', '<Position />', '<Normal />', '<Colour0 />', '<TexCoord0 />', '</Layout>', '<Data>']
        x += ['%.6f %.6f %.6f   %.4f %.4f %.4f   255 0 0 255   %.5f %.5f' % (*a[0][i], *a[2][i], *a[4][i]) for i in range(len(a[0]))]
        x += ['</Data>', '</VertexBuffer>', '<IndexBuffer>', '<Data>'] + [' '.join(map(str, t)) for t in F] + ['</Data>', '</IndexBuffer>', '</Item>', '</Geometries>', '</Item>', f'</DrawableModels{lv}>']
    open(f'{out}/{nm}.ydr.xml', 'w').write('\n'.join(x + ['</Drawable>']))
    open(f'{out}/{nm}.ytyp.xml', 'w').write('\n'.join(['<?xml version="1.0" encoding="UTF-8"?>', '<CMapTypes>', '<extensions />', '<archetypes>', '<Item type="CBaseArchetypeDef">', '<lodDist value="30" />', '<flags value="32" />', '<specialAttribute value="0" />', xyz('bbMin', lo), xyz('bbMax', hi), xyz('bsCentre', c), f'<bsRadius value="{f(r)}" />', '<hdTextureDist value="15" />',
        f'<name>{nm}</name>', '<textureDictionary />', '<clipDictionary />', '<drawableDictionary />', '<physicsDictionary />', '<assetType>ASSET_TYPE_DRAWABLE</assetType>', f'<assetName>{nm}</assetName>', '<extensions />', '</Item>', '</archetypes>', f'<name>{nm}</name>', '<dependencies />', '<compositeEntityTypes />', '</CMapTypes>']))


def main(out):
    os.makedirs(out, exist_ok=True)
    skel, bt = skeleton_xml()
    nb = len(BONES)
    hi = build_level(0, 1.)
    lv = [build_level(1, .50), build_level(2, .28), build_level(3, .15)]
    lv.append(vlow(*lv[2]))
    for fn, L in ((NAME + '_hi', [hi]), (NAME, lv)):
        G = [gather(P, O) for P, W in L]
        WG = {n: [gather(W[n], O, bones=False, wheel=True) for P, W in L] for n in ('wheel_lr', 'wheel_lf')}
        used = {}
        for m in SH:
            if any(m in g for g in G + WG['wheel_lr'] + WG['wheel_lf']):
                used[m] = len(used)
        ph = physics_xml(WG, used)
        b = fragment(f'{out}/{fn}.yft.xml', NAME, G, skel, bt, ph, nb, used)
        print(fn, 'Dreiecke Aufbau', [ntri(g) for g in G], 'je Rad', [ntri(g) for g in WG['wheel_lf']], 'Masse m', np.round(b[1] - b[0], 3))
    for nm, lab, vmt, bone, off, fn in mods.MODS:
        G = []
        for k, q in enumerate((.75, .40, .20)):
            ML.Q = q
            G.append(gather([p for p in fn() if p.lod >= k], BPOS[bone] + O, BROT[bone], bones=False))
        used = {}
        for m in SH:
            if any(m in g for g in G):
                used[m] = len(used)
        sk = '\n'.join(['<Skeleton>', '<Unknown1C value="16777216" />', '<Unknown50 value="0" />', '<Unknown54 value="0" />', '<Unknown58 value="0" />', '<Bones>', '<Item>', f'<Name>{nm}</Name>', '<Tag value="0" />', '<Index value="0" />', '<ParentIndex value="-1" />', '<SiblingIndex value="-1" />', f'<Flags>{ALL}</Flags>',
                        xyz('Translation', [0, 0, 0]), '<Rotation x="0" y="0" z="0" w="1" />', '<Scale x="1" y="1" z="1" />', '<TransformUnk x="0" y="0" z="0" w="1" />', '</Item>', '</Bones>', '</Skeleton>'])
        fragment(f'{out}/{nm}.yft.xml', nm, G, sk, '<BoneTransforms unk="1">\n<Item>\n1 0 0 0\n0 1 0 0\n0 0 1 0\n</Item>\n</BoneTransforms>', None, 1, used)
        print(nm, vmt, bone, [ntri(g) for g in G])
    needle(out)
    ML.Q = 1.
    textures.build(out)


if __name__ == '__main__':
    main(sys.argv[1])
