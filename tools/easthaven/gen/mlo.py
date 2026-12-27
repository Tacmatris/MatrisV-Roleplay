"""Grundriss-Compiler: Raeume + Oeffnungen + Einrichtung -> Raum-Shells, Portale, Kollision, Aussenhuelle, Tuerdaten."""
import math
import numpy as np
import vanilla
from core import *
from buildings import Face, cornice, ac_unit, R
import props as PR
WT, EX = .1, .25            # halbe Innenwand, Aussenwand ausserhalb der Grenzlinie
LEAF = {}                   # Tuerblatt-Modelle
class Room:
    def __init__(s, id, x0, y0, x1, y1, z=0., h=3.4, floor='tile_grey', wall='plaster_white', wains=None, ceil='ceiling_tile', tc='int_office_Lobby', win=False, lum=1., warm=False, panels=True, skirt='plastic_grey', title=None):
        s.__dict__.update({k: v for k, v in locals().items() if k != 's'}); s.name = id; s.side = {}
class Plan:
    def __init__(s, name, title, fp, fh=4., floors=1, total=4, wall='limestone', trim='trim_stone', bay=3., win=(1.5, 1.9, .95), base='granite', frame='k'):
        s.__dict__.update({k: v for k, v in locals().items() if k != 's'}); s.rooms = {}; s.op = []; s.items = []; s.extra = {}; s.stairs = []
    def room(s, id, *a, **k): s.rooms[id] = Room(id, *a, **k); return s.rooms[id]
    def side_of(s, r, x, y):
        for sd, d in (('s', abs(y - r.y0)), ('n', abs(y - r.y1)), ('w', abs(x - r.x0)), ('e', abs(x - r.x1))):
            if d < .01 and r.x0 - .01 <= x <= r.x1 + .01 and r.y0 - .01 <= y <= r.y1 + .01: return sd
        raise ValueError(f'{s.name}: Oeffnung ({x},{y}) liegt nicht auf Wand von {r.id}')
    def door(s, a, b, x, y, w=1.2, h=2.2, typ='office', label=None, job=None, z=None):
        A = s.rooms[a]; z = max(A.z, s.rooms[b].z if b else A.z) if z is None else z; s.op.append(dict(a=a, b=b, x=x, y=y, w=w, z0=z, z1=z + h, typ=typ, label=label, job=job, sa=s.side_of(A, x, y))); 
        if b: s.op[-1]['sb'] = s.side_of(s.rooms[b], x, y)
    def put(s, prop, room, x, y, yaw=0., z=0.): s.items.append((prop, room, x, y, math.radians(yaw), s.rooms[room].z + z))
    def at(s, prop, room, side, t, gap=.03, z=0.):
        """Prop mit dem Ruecken an die Wand 'side' stellen, t = Koordinate entlang der Wand"""
        r = s.rooms[room]; lo, hi = props_bb(prop); d = hi[1] + WT + gap
        x, y, a = {'n': (t, r.y1 - d, 0), 's': (t, r.y0 + d, 180), 'w': (r.x0 + d, t, 90), 'e': (r.x1 - d, t, -90)}[side]; s.put(prop, room, x, y, a, z)
    def sign(s, room, side, t, z, tex, w, h): s.rooms[room].side.setdefault('signs', []).append((side, t, z, tex, w, h))
_bb = {}
def props_bb(n):
    if n not in _bb: _bb[n] = PR.make(n).bounds(True)
    return _bb[n]
WALLS = {'s': lambda r: ((r.x1, r.y0), (r.x0, r.y0)), 'e': lambda r: ((r.x1, r.y1), (r.x1, r.y0)), 'n': lambda r: ((r.x0, r.y1), (r.x1, r.y1)), 'w': lambda r: ((r.x0, r.y0), (r.x0, r.y1))}
OUT = {'s': (0, -1), 'n': (0, 1), 'e': (1, 0), 'w': (-1, 0)}

def holed(F, z0, z1, holes, bands, off=0., col=True, tight=False):
    """Wand mit Rechteck-Oeffnungen; holes = [(x0,x1,z0,z1)], bands = [(bis_z, material)]"""
    xs = sorted({0., F.L} | {max(0, min(F.L, v)) for h in holes for v in h[:2]})
    for a, b in zip(xs, xs[1:]):
        if b - a < 1e-4: continue
        hs = sorted((h[2], h[3]) for h in holes if h[0] <= a + 1e-4 and h[1] >= b - 1e-4); z = z0; seg = []
        for p, q in hs:
            if p > z + 1e-4: seg.append((z, p))
            z = max(z, q)
        if z < z1 - 1e-4: seg.append((z, z1))
        for p, q in seg:
            l = p
            for t, m in bands:
                e = min(q, t)
                if e > l + 1e-4: F.q(m, a, l, b, e, off); l = e
            if col: F.m.cquad([F.pt(a, p, off), F.pt(b, p, off), F.pt(b, q, off), F.pt(a, q, off)], info(bands[-1][1])['cm'])

def compile_plan(P):
    rid = {k: i + 1 for i, k in enumerate(P.rooms)}; shells = {}; X0, Y0, X1, Y1 = P.fp; portals = []; doors = []; ext = []   # ext: Oeffnungen in der Aussenwand (side, t, w, z0, z1, real)
    fx = {'s': (X0, X1), 'n': (X0, X1), 'w': (Y0, Y1), 'e': (Y0, Y1)}
    bays = {sd: [(a + (i + .5) * (b - a) / max(1, round((b - a) / P.bay))) for i in range(max(1, round((b - a) / P.bay)))] for sd, (a, b) in fx.items()}
    ww, wh, sl = P.win; used = {sd: [] for sd in fx}
    for o in P.op:
        if not o['b']: t = o['x'] if o['sa'] in 'sn' else o['y']; ext.append((o['sa'], t, o['w'], o['z0'], o['z1'], 'door')); used[o['sa']].append((t - o['w'] / 2 - .3, t + o['w'] / 2 + .3, o['z0'], o['z1'] + .4))
    wins = {}
    for r in P.rooms.values():
        if not r.win: continue
        for sd, edge in (('s', r.y0 == Y0), ('n', r.y1 == Y1), ('w', r.x0 == X0), ('e', r.x1 == X1)):
            if not edge: continue
            lo, hi = (r.x0, r.x1) if sd in 'sn' else (r.y0, r.y1); L = []; zz = (r.z + sl, r.z + sl + wh) if r.win is True else (r.z + r.win[0], r.z + r.win[1])
            for t in bays[sd]:
                if t - ww / 2 > lo + .25 and t + ww / 2 < hi - .25 and not any(a < t + ww / 2 and b > t - ww / 2 and zz[0] < d for a, b, c, d in used[sd] if c < zz[1]): L.append((t, *zz)); ext.append((sd, t, ww, *zz, 'win'))
            if L: wins[(r.id, sd)] = L
    def portal(a, b, sd, t0, t1, z0, z1, typ):
        ra = P.rooms[a]; x, y = {'s': (None, ra.y0), 'n': (None, ra.y1), 'w': (ra.x0, None), 'e': (ra.x1, None)}[sd]
        c = [(t if x is None else x, t if y is None else y, z) for t, z in ((t0, z0), (t1, z0), (t1, z1), (t0, z1))]; n = np.cross(np.subtract(c[1], c[0]), np.subtract(c[2], c[0])); ou = np.array([*OUT[sd], 0])
        if n @ ou < 0: c = c[::-1]                   # Normale muss von roomFrom nach roomTo zeigen
        portals.append(dict(frm=rid[a], to=rid[b] if b else 0, c=c, typ=typ))
    for r in P.rooms.values():
        m = Mesh((25, 255)); m.room = rid[r.id]; shells[r.id] = m; zt = r.z + r.h; bands = ([(r.z + r.wains[1], r.wains[0])] if r.wains else []) + [(zt, r.wall)]
        m.rect(r.floor, (r.x0 + WT, r.y0 + WT), (r.x1 - WT, r.y1 - WT), r.z) if r.id not in P.extra.get('nofloor', ()) else None
        m.rect(r.ceil, (r.x0 + WT, r.y0 + WT), (r.x1 - WT, r.y1 - WT), zt, up=False)
        m.cquad([(r.x0, r.y0, r.z), (r.x1, r.y0, r.z), (r.x1, r.y1, r.z), (r.x0, r.y1, r.z)], info(r.floor)['cm']); m.cquad([(r.x0, r.y1, zt), (r.x1, r.y1, zt), (r.x1, r.y0, zt), (r.x0, r.y0, zt)], 101)
        for sd in 'senw':
            (ax, ay), (bx, by) = WALLS[sd](r); ux, uy = OUT[sd]; F = Face(m, (ax - ux * WT, ay - uy * WT), (bx - ux * WT, by - uy * WT)); org = np.array((ax, ay)); D = F.u; H = []
            tt = lambda t: ((t - ax) * D[0] if sd in 'sn' else (t - ay) * D[1])
            for o in P.op:
                if (o['a'] == r.id and o['sa'] == sd) or (o['b'] == r.id and o['sb'] == sd):
                    c = tt(o['x'] if sd in 'sn' else o['y']); H.append((c - o['w'] / 2, c + o['w'] / 2, o['z0'], o['z1'], o))
            for t, a, b in wins.get((r.id, sd), ()): c = tt(t); H.append((c - ww / 2, c + ww / 2, a, b, None))
            holed(F, r.z, zt, [h[:4] for h in H], bands)
            xs = [0.] + [v for h in sorted(H, key=lambda h: h[0]) if h[2] <= r.z + .05 for v in h[:2]] + [F.L]     # Sockelleiste
            [F.box(r.skirt, a, r.z, b, r.z + .1, 0, .015, bottom=False) for a, b in zip(xs[::2], xs[1::2]) if b - a > .02]
            if r.wains: xs2 = xs; [F.box(r.skirt, a, r.z + r.wains[1] - .02, b, r.z + r.wains[1] + .04, 0, .025) for a, b in zip(xs2[::2], xs2[1::2]) if b - a > .02 and not any(h[4] is None and h[0] < b and h[1] > a for h in H)]
            for h in H:
                o = h[4]; real = o is None or not o['b']; d = WT + EX if real else 2 * WT
                if o and o['b'] == r.id: # nur Zarge
                    pass
                else:
                    tr = 'metal_white' if real or (o and o['typ'] in ('cell', 'steel', 'bars')) else 'wood_oak'; F.recess(tr, h[0], h[2], h[1], h[3], d); c = info('metal_white')['cm']
                    for a in (h[0], h[1]): m.cquad([F.pt(a, h[2], 0), F.pt(a, h[2], -d), F.pt(a, h[3], -d), F.pt(a, h[3], 0)][::1 if a == h[0] else -1][::-1], c)
                    m.cquad([F.pt(h[0], h[2], 0), F.pt(h[1], h[2], 0), F.pt(h[1], h[2], -d), F.pt(h[0], h[2], -d)], info(r.floor)['cm']); m.cquad([F.pt(h[0], h[3], -d), F.pt(h[1], h[3], -d), F.pt(h[1], h[3], 0), F.pt(h[0], h[3], 0)], c)
                if o is None:                       # echtes Fenster: Rahmen + Glas
                    g = -.2; F.q('glass', h[0], h[2], h[1], h[3], g); m.quad('glass', F.pt(h[1], h[2], g - .01), F.pt(h[0], h[2], g - .01), F.pt(h[0], h[3], g - .01), F.pt(h[1], h[3], g - .01)); m.cquad([F.pt(h[0], h[2], g), F.pt(h[1], h[2], g), F.pt(h[1], h[3], g), F.pt(h[0], h[3], g)], 113, flags=4); m.cquad([F.pt(h[1], h[2], g), F.pt(h[0], h[2], g), F.pt(h[0], h[3], g), F.pt(h[1], h[3], g)], 113, flags=4)
                    for a, b, c, e in ((h[0], h[2], h[1], h[2] + .06), (h[0], h[3] - .06, h[1], h[3]), (h[0], h[2], h[0] + .06, h[3]), (h[1] - .06, h[2], h[1], h[3]), ((h[0] + h[1]) / 2 - .025, h[2], (h[0] + h[1]) / 2 + .025, h[3])): [m.beam('metal_black', F.pt((a + c) / 2, b, g), F.pt((a + c) / 2, e, g), c - a, .06) if e - b > c - a else m.beam('metal_black', F.pt(a, (b + e) / 2, g), F.pt(c, (b + e) / 2, g), .06, e - b)]
                    F.box('marble_white', h[0] - .08, h[2] - .04, h[1] + .08, h[2], 0, .1)
                elif o['typ'] not in ('open', 'bars') or o['b'] is None:   # Futter / Bekleidung
                    k = 'metal_grey' if o['typ'] in ('steel', 'cell', 'glass2') else 'wood_dark'; [F.box(k, a, h[2], b, h[3] + .07, 0, .02) for a, b in ((h[0] - .07, h[0]), (h[1], h[1] + .07))]; F.box(k, h[0], h[3], h[1], h[3] + .07, 0, .02)
                if o and o['typ'] == 'bars' and o['a'] == r.id:
                    n = int(round((h[1] - h[0]) / .11)); [m.beam('metal_grey', F.pt(h[0] + (i + .5) * (h[1] - h[0]) / n, h[2], -WT), F.pt(h[0] + (i + .5) * (h[1] - h[0]) / n, h[3], -WT), .028) for i in range(n)]; [F.m.beam('metal_grey', F.pt(h[0], z, -WT), F.pt(h[1], z, -WT), .05, .05) for z in (h[2] + .03, h[2] + 1.1, h[3] - .03)]
                    for s in (0, 1): q = [F.pt(h[0], h[2], -WT), F.pt(h[1], h[2], -WT), F.pt(h[1], h[3], -WT), F.pt(h[0], h[3], -WT)]; m.cquad(q[::-1] if s else q, 65, flags=12)
                if o and o['label'] and o['a'] == r.id: c = (h[0] + h[1]) / 2; F.tex('rm_' + o['label'], c - .62, h[3] + .14, c + .62, h[3] + .37, .02)
            for sg in r.side.get('signs', ()):
                if sg[0] == sd: c = tt(sg[1]); F.box('metal_black', c - sg[4] / 2 - .03, sg[2] - sg[5] / 2 - .03, c + sg[4] / 2 + .03, sg[2] + sg[5] / 2 + .03, 0, .04); F.tex(sg[3], c - sg[4] / 2, sg[2] - sg[5] / 2, c + sg[4] / 2, sg[2] + sg[5] / 2, .045)
        W, D_ = r.x1 - r.x0, r.y1 - r.y0; nx, ny = max(1, round(W / 3.6)), max(1, round(D_ / 3.6)); warm = (255, 222, 176) if r.warm else (244, 248, 255)
        if r.panels:
            for i in range(nx):
                for j in range(ny):
                    x, y = r.x0 + (i + .5) * W / nx, r.y0 + (j + .5) * D_ / ny; a, b = (.6, .3) if W >= D_ else (.3, .6); m.box('metal_white', x - a - .03, y - b - .03, zt - .03, x + a + .03, y + b + .03, zt, skip='tb')
                    m.quad('em_warm' if r.warm else 'em_white', (x - a, y - b, zt - .028), (x - a, y + b, zt - .028), (x + a, y + b, zt - .028), (x + a, y - b, zt - .028)); q = [(x - a - .03, y - b - .03), (x + a + .03, y + b + .03)]; m.rect('metal_white', *q, zt - .02, up=False)
        lx, ly = max(1, round(W / 6.5)), max(1, round(D_ / 6.5)); [m.light((r.x0 + (i + .5) * W / lx, r.y0 + (j + .5) * D_ / ly, zt - .35), warm, 2.6 * r.lum * (r.h / 3.4) ** 1.2, max(6.5, r.h * 1.9 + 1.5)) for i in range(lx) for j in range(ly)]
    for (a, sd), L in wins.items(): t = [x[0] for x in L]; portal(a, None, sd, min(t) - ww / 2, max(t) + ww / 2, L[0][1], L[0][2], 'win')
    for i, o in enumerate(P.op):
        t = o['x'] if o['sa'] in 'sn' else o['y']; portal(o['a'], o['b'], o['sa'], t - o['w'] / 2, t + o['w'] / 2, o['z0'], o['z1'], o['typ'])
        if o['typ'] in ('open', 'bars'): continue
        hor = o['sa'] in 'sn'; yaw = 0 if hor else math.pi / 2; ty = o['typ']; dbl = ty in ('glass2', 'wood2'); lw = o['w'] / 2 if dbl else o['w']; h = o['z1'] - o['z0']; key = f'eh_leaf_{ty}_{int(round(lw * 100))}x{int(round(h * 100))}'; LEAF[key] = (ty, lw, h)
        ox, oy = np.array(OUT[o['sa']]) * ((.08 if o['b'] is None else 0) - (.07 if ty == 'cell' else 0)); L = []
        for s in ((-1, 1) if dbl else (0,)): c = s * lw / 2; dx = s * lw * .96 if dbl else (o.get('dir', 1) * lw * .97); L.append(dict(m=key, x=float(o['x'] + ox + (c if hor else 0)), y=float(o['y'] + oy + (0 if hor else c)), z=o['z0'], h=math.degrees(yaw), dx=dx if hor else 0, dy=0 if hor else dx))
        doors.append(dict(id=f'{P.name}_{i}', x=o['x'], y=o['y'], z=o['z0'], leaves=L, auto=ty in ('glass2',), job=o['job'], label=o['label'], room=rid[o['a']]))
    for st in P.stairs: stairs(shells[st[0]], P.rooms[st[0]], *st[1:])
    ent = [('eh_' + P.name + '_' + k, (0, 0, 0), 0., rid[k]) for k in P.rooms] + [('eh_p_' + p, (x, y, z), yaw, rid[r]) for p, r, x, y, yaw, z in P.items]
    ex = exterior(P, ext, bays, used); own = ent; ent, furn = vanilla.interior(ent); return dict(shells=shells, portals=portals, doors=doors, own=own, furn=furn, entities=ent, ext=ex[0], lod=ex[1], rid=rid)

def stairs(m, r, rise, mat='conc_dark'):
    """Zweilaeufige Treppe: Lauf 1 West nach Norden, Podest, Lauf 2 Ost zurueck, Austritt Sued"""
    x0, x1, y0, y1 = r.x0 + WT, r.x1 - WT, r.y0 + WT, r.y1 - WT; xm = (x0 + x1) / 2; n = 12; rs = rise / 2 / n; tr = .29; ya = y0 + 1.6; yb = ya + n * tr; z = r.z; P = lambda a, b, c: (a, b, c)
    for k, (a, b) in enumerate(((x0, xm - .08), (xm + .08, x1))):
        for i in range(n):
            if k == 0: p, q, h = ya + i * tr, ya + (i + 1) * tr, z + (i + 1) * rs; m.quad(mat, (a, p, h - rs), (b, p, h - rs), (b, p, h), (a, p, h)); m.rect('tile_dark', (a, p), (b, q), h); m.box('metal_yellow', a, p, h - .02, b, p + .04, h + .003, skip='bnew')
            else: q, p, h = yb - i * tr, yb - (i + 1) * tr, z + rise / 2 + (i + 1) * rs; m.quad(mat, (b, q, h - rs), (a, q, h - rs), (a, q, h), (b, q, h)); m.rect('tile_dark', (a, p), (b, q), h); m.box('metal_yellow', a, q - .04, h - .02, b, q, h + .003, skip='bsew')
        z0, z1 = (z, z + rise / 2) if k == 0 else (z + rise, z + rise / 2); m.cquad([(a, ya - tr * (k == 0), z0), (b, ya - tr * (k == 0), z0), (b, yb, z1), (a, yb, z1)], 1, flags=1)
        for X, f in ((a, 1), (b, 0)): q = [(X, ya, z0 - .02 if k == 0 else z0 - .25), (X, yb, z1 - .25), (X, yb, z1), (X, ya, z0 + (.0 if k else rs))]; m.quad(mat, *q, flip=bool(f)); 
        m.quad(mat, (b, ya, z0 - .25 * k - .02), (a, ya, z0 - .25 * k - .02), (a, yb, z1 - .25), (b, yb, z1 - .25), flip=False) if k else m.quad(mat, (b, ya, z0 - .02), (a, ya, z0 - .02), (a, yb, z1 - .25), (b, yb, z1 - .25))
        X = xm + (.1 if k else -.1); m.beam('metal_black', (X, ya, z0 + .95), (X, yb, z1 + .95), .05); [m.beam('metal_black', (X, ya + (yb - ya) * j / 9, z0 + (z1 - z0) * j / 9), (X, ya + (yb - ya) * j / 9, z0 + (z1 - z0) * j / 9 + .95), .025) for j in range(10)]; m.cquad([(X, ya, z0), (X, yb, z1), (X, yb, z1 + 1), (X, ya, z0 + 1)][::1 if k else -1], 65)
    for a, b, h in (((x0, yb), (x1, y1), z + rise / 2), ((x0, y0), (x1, ya), z + rise)): m.box('tile_dark' if 0 else mat, *a, h - .22, *b, h, col=1, top='tile_dark')
    h = z + rise; m.beam('metal_black', (x0, ya, h + 1), (xm, ya, h + 1), .05); [m.beam('metal_black', (x0 + .1 + (xm - x0 - .1) * j / 9, ya, h), (x0 + .1 + (xm - x0 - .1) * j / 9, ya, h + 1), .025) for j in range(10)]
    for q in (0, 1): c = [(x0, ya, h), (xm, ya, h), (xm, ya, h + 1), (x0, ya, h + 1)]; m.cquad(c[::-1] if q else c, 65)

def exterior(P, ext, bays, used):
    X0, Y0, X1, Y1 = P.fp; e = EX; x0, y0, x1, y1 = X0 - e, Y0 - e, X1 + e, Y1 + e; m = Mesh(); H = P.fh * P.total; ww, wh, sl = P.win; r = R(P.name); zg = P.extra.get('z', 0.); lb = Mesh(); fr = P.frame
    for sd, a, b, o0 in (('s', (x0, y0), (x1, y0), x0), ('e', (x1, y0), (x1, y1), y0), ('n', (x1, y1), (x0, y1), x1), ('w', (x0, y1), (x0, y0), y1)):
        F = Face(m, a, b); tt = lambda t: abs(t - o0); holes = []; fake = []
        for s, t, w, z0, z1, ty in ext:
            if s == sd: c = tt(t); holes.append((c - w / 2, c + w / 2, z0, z1)); (F.box(P.trim, c - w / 2 - .12, z0 - .14, c + w / 2 + .12, z0, 0, .1), F.box(P.trim, c - w / 2 - .12, z1, c + w / 2 + .12, z1 + .22, 0, .06)) if ty == 'win' else (F.box('metal_grey', c - w / 2 - .12, z0, c - w / 2, z1 + .12, 0, .06), F.box('metal_grey', c + w / 2, z0, c + w / 2 + .12, z1 + .12, 0, .06), F.box('metal_grey', c - w / 2, z1, c + w / 2, z1 + .12, 0, .06))
        for k in range(P.total):
            for t in bays[sd]:
                c = tt(t); z0 = k * P.fh + sl; h = (c - ww / 2, c + ww / 2, z0, z0 + wh)
                if any(q[0] - .25 < h[1] and q[1] + .25 > h[0] and q[2] - .3 < h[3] and q[3] + .45 > h[2] for q in holes) or any(a - .1 < t + ww / 2 and b_ + .1 > t - ww / 2 and h[2] < d for a, b_, _, d in used[sd] + P.extra.get('keep', {}).get(sd, [])): continue
                fake.append(h)
        holed(F, 0, H, holes + fake, [(P.fh * .22, P.base), (P.fh - .1, P.extra.get('ground', P.wall)), (H, P.wall)])
        for h in fake:
            F.recess(P.trim, *(h[0], h[2], h[1], h[3]), .2); v = r.random(); F.tex(('win_a_', 'win_b_', 'win_c_')[0 if v < .4 else 1 if v < .85 else 2] + fr, h[0], h[2], h[1], h[3], -.2)
            if r.random() < .5: F.tex(('win_l_', 'win_m_')[int(r.random() < .4)] + fr, h[0], h[2], h[1], h[3], -.18)
            F.box(P.trim, h[0] - .12, h[2] - .14, h[1] + .12, h[2], 0, .1); F.box(P.trim, h[0] - .12, h[3], h[1] + .12, h[3] + .22, 0, .06); m.cquad([F.pt(h[0], h[2], -.02), F.pt(h[1], h[2], -.02), F.pt(h[1], h[3], -.02), F.pt(h[0], h[3], -.02)], 113)
        F.box(P.trim, 0, P.fh - .12, F.L, P.fh + .1, 0, .14); cornice(F, H + .3, P.trim); F.q(P.wall, 0, H, F.L, H + .9); G = Face(lb, a, b); nb = len(bays[sd]); G.q('lod_' + P.wall, 0, 0, F.L, H + .9, 0, [(0, P.total), (nb, P.total), (nb, 0), (0, 0)]); G.q('lodn_' + P.wall, 0, 0, F.L, H + .9, .25, [(0, P.total / 8), (nb / 8, P.total / 8), (nb / 8, 0), (0, 0)])
    from buildings import roof
    roof(m, x0, y0, x1, y1, H, P.wall, P.trim, P.name, False); m.cquad([(x0, y0, H), (x1, y0, H), (x1, y1, H), (x0, y1, H)], 83); lb.rect('roof_felt', (x0, y0), (x1, y1), H + .5); return m, lb

def leaf_mesh(ty, w, h):
    m = Mesh((90, 255)); t = .022; a = w / 2
    if ty in ('glass2',):
        [m.box('metal_black', p, -t, q, s, t, u) for p, q, s, u in ((-a, 0, -a + .06, h), (a - .06, 0, a, h), (-a + .06, 0, a - .06, .12), (-a + .06, h - .08, a - .06, h))]; m.box('glass', -a + .06, -.006, .12, a - .06, .006, h - .08); m.box('steel', -a + .1, -.05, .9, -a + .13, .05, 1.4)
    elif ty == 'cell': n = int(w / .11); [m.box('metal_grey', -a + (i + .5) * w / n - .014, -.014, 0, -a + (i + .5) * w / n + .014, .014, h) for i in range(n)]; [m.box('metal_grey', -a, -.03, z, a, .03, z + .06) for z in (0, 1.0, h - .06)]; m.box('metal_black', a - .24, -.05, .95, a - .06, .05, 1.2)
    elif ty == 'steel': m.box('metal_grey', -a, -t, 0, a, t, h); m.box('glass_dark', -.12, -t - .003, 1.45, .12, t + .003, 1.8); [m.box('steel', -a + .1, s * .04 - .012, .95, -a + .3, s * .04 + .012, 1.0) for s in (-1, 1)]; m.box('steel', -a, -t - .002, 0, a, t + .002, .25)
    else: m.box('wood_oak' if ty == 'office' else 'wood_dark', -a, -t, 0, a, t, h); [m.box('brass' if ty == 'wood2' else 'steel', -a + .08, s * .045 - .012, .95, -a + .26, s * .045 + .012, .98) for s in (-1, 1)]; (m.box('glass_frost', -a + .3, -t - .003, 1.0, a - .3, t + .003, h - .3) if ty == 'office' else [m.box('wood_oak', -a + .14, -t - .006, z0, a - .14, t + .006, z1) for z0, z1 in ((.2, .85), (1.1, h - .25))])
    m.cbox(-a, -.04, 0, a, .04, h, 65 if ty == 'cell' else 113 if ty == 'glass2' else 56 if ty == 'steel' else 70); return m

def check(P, C):
    """Plausibilitaet: Props im Raum, keine Ueberschneidung, Tueren frei, jeder Raum erreichbar"""
    err = []; boxes = {}; flat = {'ceiling_panel', 'pendant', 'op_lamp', 'fids_board'}
    for p, r, x, y, yaw, z in P.items:
        q = P.rooms[r]; lo, hi = props_bb(p); c = rotz([(a, b, 0) for a in (lo[0], hi[0]) for b in (lo[1], hi[1])], yaw); a, b = c.min(0)[:2] + (x, y), c.max(0)[:2] + (x, y); z0, z1 = z + lo[2], z + hi[2]
        if a[0] < q.x0 + WT - .02 or a[1] < q.y0 + WT - .02 or b[0] > q.x1 - WT + .02 or b[1] > q.y1 - WT + .02 or z1 > q.z + q.h + .02: err.append(f'{P.name}/{r}: {p} ragt aus dem Raum ({a.round(2)} {b.round(2)})')
        for o in P.op:
            if r in (o['a'], o['b']) and o['typ'] != 'bars' and z0 < o['z1'] and z1 > o['z0'] + .1:
                hx, hy = (o['w'] / 2, .75) if o['sa'] in 'sn' else (.75, o['w'] / 2)
                if a[0] < o['x'] + hx and b[0] > o['x'] - hx and a[1] < o['y'] + hy and b[1] > o['y'] - hy: err.append(f'{P.name}/{r}: {p} blockiert Tuer bei {o["x"], o["y"]}')
        for (p2, a2, b2, y0, y1) in boxes.get(r, []):
            if a[0] < b2[0] - .03 and b[0] > a2[0] + .03 and a[1] < b2[1] - .03 and b[1] > a2[1] + .03 and z0 < y1 - .02 and z1 > y0 + .02 and not ({p, p2} & {'office_chair', 'judge_chair', 'visitor_chair'}) : err.append(f'{P.name}/{r}: {p} ueberschneidet {p2} bei {x:.1f},{y:.1f}')
        boxes.setdefault(r, []).append((p, a, b, z0, z1))
    seen = {None}; ch = True
    while ch:
        ch = False
        for o in P.op:
            if o['typ'] != 'bars' and (o['a'] in seen) != (o['b'] in seen): seen |= {o['a'], o['b']}; ch = True
    err += [f'{P.name}: Raum {k} nicht erreichbar' for k in P.rooms if k not in seen]
    for q in C['portals']: err += [f'{P.name}: Portal ausserhalb'] if len({tuple(np.round(c, 3)) for c in q['c']}) != 4 else []
    A = list(P.rooms.values())
    for i, a in enumerate(A):
        for b in A[i + 1:]:
            if a.x0 < b.x1 - .01 and b.x0 < a.x1 - .01 and a.y0 < b.y1 - .01 and b.y0 < a.y1 - .01 and a.z < b.z + b.h - .01 and b.z < a.z + a.h - .01: err.append(f'{P.name}: Raeume {a.id}/{b.id} ueberschneiden sich')
    return err

def mlo_xml(P, C):
    lo = np.array([P.fp[0] - 1, P.fp[1] - 1, -1.]); hi = np.array([P.fp[2] + 1, P.fp[3] + 1, max(r.z + r.h for r in P.rooms.values()) + 1]); c = (lo + hi) / 2; ents = []; att = {}
    for i, (n, p, yaw, rm) in enumerate(C['entities']): ents.append(ent_xml(n, p, yaw, vanilla.LOD if vanilla.is_v(n) else 100., level='LODTYPES_DEPTH_ORPHANHD')); att.setdefault(rm, []).append(i)
    pc = lambda i: sum(q['frm'] == i or q['to'] == i for q in C['portals'])
    rm = f'<Item><name>limbo</name>' + vx('bbMin', lo) + vx('bbMax', hi) + f'<blend value="1" /><timecycleName /><secondaryTimecycleName /><flags value="0" /><portalCount value="{pc(0)}" /><floorId value="0" /><exteriorVisibiltyDepth value="-1" /><attachedObjects></attachedObjects></Item>'
    for k, r in P.rooms.items(): i = C['rid'][k]; rm += f'<Item><name>{k}</name>' + vx('bbMin', (r.x0, r.y0, r.z)) + vx('bbMax', (r.x1, r.y1, r.z + r.h)) + f'<blend value="1" /><timecycleName>{(r.tc or "").lower()}</timecycleName><secondaryTimecycleName /><flags value="96" /><portalCount value="{pc(i)}" /><floorId value="0" /><exteriorVisibiltyDepth value="-1" /><attachedObjects>{" ".join(map(str, att.get(i, [])))}</attachedObjects></Item>'
    po = ''.join(f'<Item><roomFrom value="{q["frm"]}" /><roomTo value="{q["to"]}" /><flags value="0" /><mirrorPriority value="0" /><opacity value="0" /><audioOcclusion value="0" /><corners>' + ''.join('<Item>%s, %s, %s</Item>' % tuple(map(f, v)) for v in q['c']) + '</corners><attachedObjects></attachedObjects></Item>' for q in C['portals'])
    return f'<Item type="CMloArchetypeDef"><lodDist value="150" /><flags value="0" /><specialAttribute value="0" />' + vx('bbMin', lo) + vx('bbMax', hi) + vx('bsCentre', c) + f'<bsRadius value="{f(np.linalg.norm(hi - lo) / 2)}" /><hdTextureDist value="0" /><name>eh_{P.name}</name><textureDictionary /><clipDictionary /><drawableDictionary /><physicsDictionary>eh_{P.name}</physicsDictionary><assetType>ASSET_TYPE_ASSETLESS</assetType><assetName /><extensions /><mloFlags value="0" /><entities>{"".join(ents)}</entities><rooms itemType="CMloRoomDef">{rm}</rooms><portals itemType="CMloPortalDef">{po}</portals><entitySets itemType="CMloEntitySet" /><timeCycleModifiers itemType="CMloTimeCycleModifier" /></Item>'
