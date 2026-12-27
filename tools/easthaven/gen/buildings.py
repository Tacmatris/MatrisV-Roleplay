"""Gebaeude-Baukasten im Ostkuesten-Stil. Ursprung = Grundstuecksmitte, Front zeigt nach -y."""
import math, zlib
import numpy as np
from core import Mesh, rotz
R = lambda s: np.random.default_rng(zlib.crc32(str(s).encode()))
EPS = .03

class Face:
    """2D-Zeichenflaeche auf einer Aussenwand von a nach b (sichtbar von rechts der Laufrichtung)"""
    def __init__(s, m, a, b):
        s.m = m; s.a = np.array(a, float); d = np.array(b, float) - s.a; s.L = np.linalg.norm(d); s.u = d / s.L; s.n = np.array([s.u[1], -s.u[0]])
    def pt(s, x, z, o=0.): q = s.a + s.u * x + s.n * o; return (q[0], q[1], z)
    def q(s, mt, x0, z0, x1, z1, o=0., uv=None): s.m.quad(mt, s.pt(x0, z0, o), s.pt(x1, z0, o), s.pt(x1, z1, o), s.pt(x0, z1, o), uv=uv)
    def tex(s, mt, x0, z0, x1, z1, o=0.): s.q(mt, x0, z0, x1, z1, o, [(0, 1), (1, 1), (1, 0), (0, 0)])
    def box(s, mt, x0, z0, x1, z1, o0, o1, bottom=True, col=False):
        s.q(mt, x0, z0, x1, z1, o1); P = s.pt
        s.m.quad(mt, P(x0, z1, o1), P(x1, z1, o1), P(x1, z1, o0), P(x0, z1, o0))
        if bottom: s.m.quad(mt, P(x0, z0, o0), P(x1, z0, o0), P(x1, z0, o1), P(x0, z0, o1))
        s.m.quad(mt, P(x0, z0, o0), P(x0, z0, o1), P(x0, z1, o1), P(x0, z1, o0)); s.m.quad(mt, P(x1, z0, o1), P(x1, z0, o0), P(x1, z1, o0), P(x1, z1, o1))
        if col:
            c = 56 if col is True else col; s.m.cquad([P(x0, z0, o1), P(x1, z0, o1), P(x1, z1, o1), P(x0, z1, o1)], c); s.m.cquad([P(x0, z1, o1), P(x1, z1, o1), P(x1, z1, o0), P(x0, z1, o0)], c)
            s.m.cquad([P(x0, z0, o0), P(x0, z0, o1), P(x0, z1, o1), P(x0, z1, o0)], c); s.m.cquad([P(x1, z0, o1), P(x1, z0, o0), P(x1, z1, o0), P(x1, z1, o1)], c)
    def recess(s, mt, x0, z0, x1, z1, d, floor=True):   # Laibung nach innen
        P = s.pt; s.m.quad(mt, P(x0, z0, 0), P(x0, z0, -d), P(x0, z1, -d), P(x0, z1, 0), flip=True); s.m.quad(mt, P(x1, z0, -d), P(x1, z0, 0), P(x1, z1, 0), P(x1, z1, -d), flip=True); s.m.quad(mt, P(x0, z1, -d), P(x1, z1, -d), P(x1, z1, 0), P(x0, z1, 0), flip=True)
        if floor: s.m.quad(mt, P(x0, z0, 0), P(x1, z0, 0), P(x1, z0, -d), P(x0, z0, -d))

def windows(F, z0, floors, fh, bays, wall, trim, fr='w', ww=1.1, wh=1.75, sill=.85, seed=0, lit=.34, x0=0., x1=None, arch=False, band=0):
    """Lochfassade mit echten Fensterlaibungen, Sohlbank und Sturz"""
    x1 = F.L if x1 is None else x1; r = R(seed); bw = (x1 - x0) / bays; d = .16
    for k in range(floors):
        a = z0 + k * fh; zs, zt = a + sill, a + sill + wh; top = a + fh
        F.q(wall, x0, a, x1, zs); F.q(wall, x0, zt, x1, top); xs = x0
        for i in range(bays):
            c = x0 + (i + .5) * bw; l, h = c - ww / 2, c + ww / 2; F.q(wall, xs, zs, l, zt); xs = h; F.recess(trim, l, zs, h, zt, d)
            v = r.random(); F.tex(('win_a_', 'win_b_', 'win_c_')[0 if v < .45 else 1 if v < .85 else 2] + fr, l, zs, h, zt, -d)
            if r.random() < lit: F.tex(('win_l_', 'win_m_')[int(r.random() < .5)] + fr, l, zs, h, zt, -d + .02)
            F.box(trim, l - .1, zs - .12, h + .1, zs, 0, .09); F.box(trim, l - .12, zt, h + .12, zt + (.28 if arch else .2), 0, .05)
        F.q(wall, xs, zs, x1, zt)
        if band and k % band == band - 1: F.box(trim, x0, top - .12, x1, top + .06, 0, .1)

def cornice(F, z, trim, h=.7, o=.55):
    F.box(trim, -.0, z - h, F.L, z - h * .55, 0, o * .4); F.box(trim, 0, z - h * .55, F.L, z, 0, o); n = max(2, int(F.L / 1.1))
    [F.box(trim, (i + .5) * F.L / n - .09, z - h * 1.15, (i + .5) * F.L / n + .09, z - h * .55, 0, o * .75) for i in range(n)]
def shopfront(F, z0, h, trim, seed, units=None):
    r = R(seed); n = units or max(1, round(F.L / 6)); w = F.L / n
    for i in range(n):
        a = i * w; b = a + w; s = int(r.integers(16)); F.box(trim, a, z0, a + .35, z0 + h, -.25, .06); F.box(trim, b - .35, z0, b, z0 + h, -.25, .06); F.q(trim, a, z0 + h - .25, b, z0 + h); d0 = a + w * .62 if r.random() < .5 else a + .35; d1 = d0 + 1.1
        F.q('granite', a + .35, z0, b - .35, z0 + .5, -.2)
        for (p, q) in ((a + .35, d0), (d1, b - .35)):
            if q - p > .4: F.tex('shop_a', p, z0 + .5, q, z0 + h - 1.05, -.2); F.tex('shop_l', p, z0 + .5, q, z0 + h - 1.05, -.18)
        F.tex('door_glass', d0, z0, d1, z0 + 2.3, -.18); F.tex('shop_l', d0 + .1, z0 + .3, d1 - .1, z0 + 2.2, -.16); F.tex('shop_a', d0, z0 + 2.3, d1, z0 + h - 1.05, -.2)
        F.box('metal_black', a + .3, z0 + h - 1.05, b - .3, z0 + h - .25, -.2, .1); F.tex(f'shop_{s:02d}', a + w * .1, z0 + h - .98, b - w * .1, z0 + h - .32, .11)
        if r.random() < .62:
            k = int(r.integers(4)); z = z0 + h - 1.05; P = F.pt; c = [P(a + .4, z - .65, 1.3), P(b - .4, z - .65, 1.3), P(b - .4, z, .1), P(a + .4, z, .1)]; U = [(0, 1), (w / 2, 1), (w / 2, 0), (0, 0)]
            F.m.quad(f'awning_{k}', *c, uv=U); F.m.quad(f'awning_{k}', *c, uv=U, flip=True)
            for fl in (0, 1): F.m.quad(f'awning_{k}', P(a + .4, z - .9, 1.3), P(b - .4, z - .9, 1.3), P(b - .4, z - .65, 1.3), P(a + .4, z - .65, 1.3), uv=U, flip=bool(fl))
def fire_escape(F, x, z0, floors, fh, w=3.4):
    d = 1.05; mt = 'metal_black'
    for k in range(floors):
        z = z0 + k * fh; F.box(mt, x - w / 2, z - .05, x + w / 2, z, 0, d, col=True); P = F.pt
        for h in (.5, 1.0): F.m.beam(mt, P(x - w / 2, z + h, d), P(x + w / 2, z + h, d), .035); [F.m.beam(mt, P(x + s * w / 2, z + h, 0), P(x + s * w / 2, z + h, d), .035) for s in (-1, 1)]
        [F.m.beam(mt, P(x - w / 2 + i * w / 4, z, d), P(x - w / 2 + i * w / 4, z + 1, d), .03) for i in range(5)]; F.m.cquad([P(x - w / 2, z, d), P(x + w / 2, z, d), P(x + w / 2, z + 1, d), P(x - w / 2, z + 1, d)], 65)
        if k < floors - 1:
            s = 1 if k % 2 else -1; a, b = x + s * w * .4, x - s * w * .25; [F.m.beam(mt, P(a, z, o), P(b, z + fh, o), .04, .12) for o in (.35, .95)]; n = 11
            for i in range(1, n): t = i / n; q = a + (b - a) * t; zz = z + fh * t; F.m.quad(mt, P(q - .1, zz, .35), P(q + .1, zz, .35), P(q + .1, zz, .95), P(q - .1, zz, .95), n=(0, 0, 1))
    z = z0; [F.m.beam(mt, F.pt(x + w * .4 + o, z - 2.2, d - .1), F.pt(x + w * .4 + o, z, d - .1), .035) for o in (-.2, .2)]; [F.m.beam(mt, F.pt(x + w * .4 - .2, z - 2.1 + i * .32, d - .1), F.pt(x + w * .4 + .2, z - 2.1 + i * .32, d - .1), .025) for i in range(7)]
def water_tower(m, x, y, z):
    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)): m.beam('metal_black', (x + a * 1.15, y + b * 1.15, z), (x + a * 1, y + b * 1, z + 2.6), .14)
    for s in (-1, 1): m.beam('metal_black', (x - 1.1, y + s * 1.1, z + .3), (x + 1.05, y + s * 1.05, z + 2.4), .06); m.beam('metal_black', (x + s * 1.1, y - 1.1, z + .3), (x + s * 1.05, y + 1.05, z + 2.4), .06)
    m.box('metal_black', x - 1.4, y - 1.4, z + 2.6, x + 1.4, y + 1.4, z + 2.75); m.cyl('wood_plank', x, y, z + 2.75, z + 6, 1.45, 1.38, n=14, caps=''); [m.cyl('metal_black', x, y, z + q, z + q + .06, 1.47, n=14, caps='') for q in (3.2, 4.2, 5.2)]; m.cyl('slate', x, y, z + 6, z + 7.1, 1.6, 0, n=14, caps=''); m.cbox(x - 1.4, y - 1.4, z, x + 1.4, y + 1.4, z + 6, 134)
def ac_unit(m, x, y, z, s=1.): m.box('metal_white', x - 1 * s, y - .7 * s, z + .15, x + 1 * s, y + .7 * s, z + 1.15 * s, col=True); [m.cyl('metal_black', x + o * s, y, z + 1.15 * s, z + 1.2 * s, .4 * s, n=10) for o in (-.48, .48)]; [m.box('metal_black', x + a - .1, y - .7 * s, z, x + a + .1, y + .7 * s, z + .15) for a in (-.7 * s, .7 * s)]; m.box('metal_grey', x - .8 * s, y - .71 * s, z + .3, x + .8 * s, y - .7 * s, z + 1 * s)
def roof(m, x0, y0, x1, y1, z, wall, trim, seed, tower=None, ph=.9):
    r = R(seed); t = .3; m.rect('roof_felt', (x0, y0), (x1, y1), z)
    for a, b in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))): F = Face(m, b, a); s = np.array(F.n) * -t; F2 = Face(m, np.array(b) + s * -1 * 0 + F.n * t, np.array(a) + F.n * t); F2.q(wall, 0, z, F2.L, z + ph)
    for a in ((x0, y0, x1, y0 + t), (x0, y1 - t, x1, y1), (x0, y0 + t, x0 + t, y1 - t), (x1 - t, y0 + t, x1, y1 - t)): m.box(trim, a[0], a[1], z + ph, a[2], a[3], z + ph + .1); m.cbox(a[0], a[1], z - .2, a[2], a[3], z + ph + .1, 13)
    w, d = x1 - x0, y1 - y0
    if w > 7 and d > 9:
        bx, by = x0 + w * .3, y1 - 3.4; m.box(wall, bx - 1.4, by - 1.5, z, bx + 1.4, by + 1.5, z + 2.6, col=True, top='roof_felt'); m.sign('door_wood', (bx, by - 1.52, z + 1.05), .95, 2.1)
    if w > 9: [ac_unit(m, x0 + w * q, y0 + d * p, z) for q, p in ((.7, .3), (.72, .55))[:1 + int(r.random() < .6)]]
    if tower if tower is not None else r.random() < .5: water_tower(m, x0 + w * .72 if w > 9 else x0 + w / 2, y1 - 3, z)
    [m.cyl('metal_grey', x0 + w * a, y0 + d * b, z, z + .9, .12, n=8) for a, b in ((.25, .35), (.5, .6), (.4, .2))]

def shell_lod(w, d, H, bays, floors, wall, sides, y0=None, z0=0., m=None, wx=None):
    m = m or Mesh(); x = (wx or w) / 2; a, b = (-d / 2 if y0 is None else y0), d / 2; c = [(-x, a), (x, a), (x, b), (-x, b)]; bd = max(1, round((b - a) / (w / bays)))
    for i, nb in ((0, bays), (1, bd), (2, bays), (3, bd)):
        F = Face(m, c[i], c[(i + 1) % 4])
        if i in (0, 2) or sides[0 if i == 3 else 1]: F.q('lod_' + wall, 0, z0, F.L, H, 0, [(0, floors), (nb, floors), (nb, 0), (0, 0)]); F.q('lodn_' + wall, 0, z0, F.L, H, .25, [(0, floors / 8), (nb / 8, floors / 8), (nb / 8, 0), (0, 0)])
        else: F.q(wall, 0, z0, F.L, H)
    m.rect('roof_felt', (-x, a), (x, b), H); return m

def house(name, w, d, floors, wall, trim, base, sides=(0, 0), fr='w', fh=3.3, bays=None, escape=False, gh=None, ww=1.1, wh=1.75, arch=False, tower=None, band=0, corn=True):
    """Blockrand-Gebaeude; sides = (links, rechts) freistehende Seite mit Fenstern"""
    m = Mesh(); sd = name; gh = gh or {'shop': 4.4, 'stoop': 1.3, 'lobby': 4.6, 'ware': 4.8}[base]; bays = bays or max(2, round(w / 2.6)); H = gh + floors * fh; y0, y1 = -d / 2, d / 2; x = w / 2
    F = Face(m, (-x, y0), (x, y0)); windows(F, gh, floors, fh, bays, wall, trim, fr, ww, wh, seed=sd + 'f', arch=arch, band=band)
    if base == 'shop': shopfront(F, 0, gh, trim, sd)
    if base == 'lobby':
        dw = 2.4; c = w / 2; n = max(1, int((w / 2 - 2.4) / 3)); xs = 0.
        for l, h in [(c - 2 - (n - i) * 3 + .5, c - 2 - (n - i) * 3 + 2.5) for i in range(n)] + [(c - dw / 2, c + dw / 2)] + [(c + 2 + i * 3 + .5, c + 2 + i * 3 + 2.5) for i in range(n)]:
            dr = abs((l + h) / 2 - c) < .1; z = 0 if dr else .9; t = 3 if dr else 3.6; F.q('limestone', xs, 0, l, gh); xs = h; F.recess(trim, l, z, h, t, .3); F.tex('door_glass' if dr else 'shop_a', l, z, h, t, -.3); F.tex('shop_l', l, z, h, t, -.27); F.q('limestone', l, t, h, gh)
            if not dr: F.q('limestone', l, 0, h, z)
        F.q('limestone', xs, 0, w, gh); F.box('metal_green', c - 1.7, 3.1, c + 1.7, 3.35, 0, 2.6); [F.box('brass', c + s * 1.5 - .04, 0, c + s * 1.5 + .04, 3.1, 2.4, 2.48) for s in (-1, 1)]; F.box(trim, 0, gh - .3, w, gh, 0, .2); F.box('granite', 0, 0, c - dw / 2, .5, 0, .06); F.box('granite', c + dw / 2, 0, w, .5, 0, .06)
    if base == 'stoop':
        F.q(wall, 0, 0, w, gh); dx = w * .2; F.box(trim, 0, gh - .15, w, gh + .02, 0, .08)
        for i in range(1, bays): c = (i + .5) * w / bays; F.tex('win_b_' + fr, c - .5, .25, c + .5, 1.05, .01); [F.box('metal_black', c - .45 + j * .18, .2, c - .43 + j * .18, 1.1, .03, .05) for j in range(6)]
        n = 7; st = gh / n
        for i in range(n): m.box('brownstone', -x + dx - .75, y0 - .9 - (i + 1) * .3 + .3 - .0, 0, -x + dx + .75, y0 - .9 - i * .3 + .3, gh - i * st - st * .0 - 0) if False else m.box('brownstone', -x + dx - .75, y0 - .9 - (i + 1) * .28, 0, -x + dx + .75, y0 - .9 - i * .28, gh - (i + 1) * st + st * .0, skip='nb')
        m.box('brownstone', -x + dx - .75, y0 - .9, 0, -x + dx + .75, y0, gh, skip='nb', col=11); e = y0 - .9 - n * .28; q = [(-x + dx - .75, e, 0), (-x + dx + .75, e, 0), (-x + dx + .75, y0 - .9, gh), (-x + dx - .75, y0 - .9, gh)]; m.cquad(q, 11, flags=1)
        for s in (-1, 1): X = -x + dx + s * .82; m.quad('brownstone', (X, e, 0), (X, y0, 0), (X, y0, gh + .15), (X, e, .35), flip=s < 0); m.beam('metal_black', (X, e, .95), (X, y0 - .9, gh + .95), .05); m.beam('metal_black', (X, y0 - .9, gh + .95), (X, y0, gh + .95), .05); [m.beam('metal_black', (X, e + (y0 - .9 - e) * k / 5, gh * k / 5 + .1), (X, e + (y0 - .9 - e) * k / 5, gh * k / 5 + .95), .03) for k in range(6)]
        F.box(trim, dx - .75, gh, dx - .55, gh + 2.75, 0, .14); F.box(trim, dx + .55, gh, dx + .75, gh + 2.75, 0, .14); F.box(trim, dx - .85, gh + 2.7, dx + .85, gh + 3.0, 0, .3); F.tex('door_wood', dx - .55, gh, dx + .55, gh + 2.7, .04)
    if base == 'ware':
        n = max(1, round(w / 8)); k = w / n; F.q(wall, 0, 0, w, gh)
        for i in range(n): c = (i + .5) * k; F.box('metal_grey', c - 1.95, 0, c + 1.95, 3.9, 0, .08); F.q('corr_grey', c - 1.8, 0, c + 1.8, 3.7, .09); F.box('metal_yellow', c - 2.15, 0, c - 1.97, 1, 0, .3); F.box('metal_yellow', c + 1.97, 0, c + 2.15, 1, 0, .3)
    B = Face(m, (x, y1), (-x, y1)); windows(B, gh, floors, fh, max(2, bays - 1), wall, trim, fr, ww, wh, seed=sd + 'b', lit=.25); B.q(wall, 0, 0, w, gh); B.box('metal_grey', w * .3, 0, w * .3 + 1.1, 2.2, 0, .04)
    if escape: fire_escape(F if escape == 1 else B, w / 2, gh + .1, floors, fh)
    for s, (a, b) in enumerate((((-x, y1), (-x, y0)), ((x, y0), (x, y1)))):
        S = Face(m, a, b)
        if sides[s]: windows(S, gh, floors, fh, max(2, round(d / 3.6)), wall, trim, fr, ww, wh, seed=sd + 's%d' % s, lit=.3); S.q('limestone' if base == 'lobby' else wall, 0, 0, d, gh); S.box(trim, 0, gh - .25, d, gh, 0, .08); cornice(S, H + .5, trim) if corn else None
        else: S.q(wall, 0, 0, d, H + .9)
    if corn: cornice(F, H + .5, trim)
    F.q(wall, 0, H, w, H + .9); B.q(wall, 0, H, w, H + .9); [Face(m, a, b).q(wall, 0, H, d, H + .9) for s, (a, b) in enumerate((((-x, y1), (-x, y0)), ((x, y0), (x, y1)))) if sides[s]]
    roof(m, -x, y0, x, y1, H, wall, trim, sd, tower); m.cbox(-x, y0, -.3, x, y1, H, 13); tot = floors + max(1, round(gh / fh)); L = shell_lod(w, d, H + .9, bays, tot, wall, sides); return m, L, H

def tower(name, w, d, skin, base, tiers, crown='flat'):
    """Hochhaus: tiers = [(Breitenfaktor, Hoehe bis)], skin cw_* (Glas) oder twr_* (Stein)"""
    m = Mesh(); L = Mesh(); glass = skin.startswith('cw'); t = 6.8 if glass else 7.0; gh = 7.; tn = 13.6 if glass else 28.; night = (skin.replace('cw_', 'cwn_') if glass else skin.replace('twr_', 'twrn_')); z = gh; nd = 27.2 if glass else 28.
    c = [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]
    for i in range(4):
        F = Face(m, c[i], c[(i + 1) % 4]); n = max(3, round(F.L / 5)); k = F.L / n
        for j in range(n): a = j * k; F.box(base, a, 0, a + .8, gh, -.4, .15); F.q(base, a + .8, gh - 1.2, a + k, gh); g = 'door_glass' if i in (0, 2) and j == n // 2 else 'shop_a'; F.tex(g, a + .8, 0, a + k, gh - 1.2, -.35); F.tex('shop_l', a + .8, 0, a + k, gh - 1.2, -.32)
        F.box(base, 0, gh - .4, F.L, gh, 0, .35); Face(L, c[i], c[(i + 1) % 4]).q(base, 0, 0, F.L, gh)
    F = Face(m, c[0], c[1]); F.box('metal_grey', w / 2 - 4, 4.2, w / 2 + 4, 4.5, 0, 3.2)
    for f, top in tiers:
        a, b = w * f / 2, d * f / 2; c = [(-a, -b), (a, -b), (a, b), (-a, b)]
        for M_ in (m, L):
            for i in range(4):
                F = Face(M_, c[i], c[(i + 1) % 4]); nw = round(F.L / t * 4) / 4 if glass else round(F.L / t * 2) / 2; nh = (top - z) / t; F.q(skin, 0, z, F.L, top, 0, [(0, nh), (nw, nh), (nw, 0), (0, 0)]); F.q(night, 0, z, F.L, top, .07, [(0, (top - z) / nd), (nw * t / nd, (top - z) / nd), (nw * t / nd, 0), (0, 0)])
                if M_ is m: F.box('metal_grey' if glass else base, 0, z, .5, top, 0, .22); F.box('metal_grey' if glass else base, F.L - .5, z, F.L, top, 0, .22); F.box('metal_grey' if glass else base, 0, top - 1, F.L, top + .4, 0, .3)
            M_.rect('roof_felt', (-a, -b), (a, b), top)
        m.cbox(-a, -b, -.3 if f == tiers[0][0] else z - 1, a, b, top, 1); z = top
    a, b = w * tiers[-1][0] / 2, d * tiers[-1][0] / 2; m.box('metal_grey', -a * .6, -b * .6, z, a * .6, b * .6, z + 4, col=True, top='roof_felt'); [ac_unit(m, x, -b * .78, z, 1.2) for x in (-a * .5, 0, a * .5)]
    if crown == 'spire': [M_.cyl('copper', 0, 0, z + (4 if M_ is m else 0), z + 13, a * .55, a * .2, n=8, smooth=False) or M_.cyl('metal_grey', 0, 0, z + 13, z + 34, .5, .08, n=6) for M_ in (m, L)]; m.cyl('em_red', 0, 0, z + 34, z + 34.4, .2, n=6)
    else: m.cyl('metal_grey', a * .3, 0, z + 4, z + 16, .18, .06, n=6); m.cyl('em_red', a * .3, 0, z + 16, z + 16.4, .2, n=6)
    return m, L, z

LIB = {}        # name -> dict(mesh, lod, w, d, h, kind)
def build_library():
    def add(kind, nm, w, d, fn):
        for tag, sd in (('m', (0, 0)), ('l', (1, 0)), ('r', (0, 1))): a, b, h = fn(f'{nm}_{tag}', sd); LIB[f'eh_{nm}_{tag}'] = dict(mesh=a, lod=b, w=w, d=d, h=h, kind=kind, base=nm, tag=tag)
    H = lambda *a, **k: (lambda n, sd: house(n, *a, sides=sd, **k))
    for i, (fl, wl, tr, fr) in enumerate(((3, 'brownstone', 'brownstone', 'k'), (4, 'brick_red', 'trim_stone', 'k'), (3, 'brick_dark', 'brownstone', 'w'), (4, 'limestone', 'trim_stone', 'k'))): add('row', f'row{i}', 8, 15, H(8, 15, fl, wl, tr, 'stoop', fr=fr, bays=3, arch=True, tower=False))
    for i, (w, fl, wl, tr, fr, es) in enumerate(((12, 4, 'brick_red', 'trim_stone', 'w', 1), (12, 5, 'brick_brown', 'limestone', 'g', 1), (16, 5, 'brick_tan', 'trim_stone', 'g', 1), (16, 6, 'brick_dark', 'trim_stone', 'w', 1), (12, 3, 'stucco', 'trim_stone', 'k', 0), (16, 4, 'brick_red', 'brownstone', 'k', 1))): add('shop', f'ten{i}', w, 24, H(w, 24, fl, wl, tr, 'shop', fr=fr, escape=es, arch=i % 2 == 0))
    for i, (w, fl, wl, tr) in enumerate(((24, 9, 'brick_tan', 'limestone'), (24, 11, 'limestone', 'trim_stone'), (32, 8, 'brick_red', 'trim_stone'))): add('apt', f'apt{i}', w, 26, H(w, 26, fl, wl, tr, 'lobby', fr='k', band=4, tower=True))
    for i, (w, fl, wl) in enumerate(((24, 7, 'conc_panel'), (32, 9, 'granite'))): add('office', f'off{i}', w, 26, H(w, 26, fl, wl, 'trim_stone', 'lobby', fr='k', fh=3.6, ww=1.9, wh=2.0, tower=False, corn=False, band=1, bays=w // 3))
    for i, (w, fl, wl) in enumerate(((32, 2, 'brick_dark'), (24, 3, 'brick_brown'))): add('ware', f'war{i}', w, 26, H(w, 26, fl, wl, 'conc_dark', 'ware', fr='k', fh=4, ww=2.2, wh=2.2, tower=i == 1, bays=w // 4))
    for nm, a in (('twa', (40, 34, 'cw_blue', 'granite', [(1, 96), (.8, 148)])), ('twb', (36, 36, 'twr_lime', 'limestone', [(1, 63), (.78, 112), (.55, 154)], 'spire')), ('twc', (44, 32, 'cw_bronze', 'granite', [(1, 122.4)])), ('twd', (34, 34, 'twr_tan', 'limestone', [(1, 56), (.75, 98)], 'flat')), ('twe', (38, 30, 'cw_green', 'conc_panel', [(1, 81.6), (.7, 102)])), ('twf', (36, 32, 'twr_red', 'limestone', [(1, 49), (.8, 84)], 'flat'))):
        x, y, h = tower(nm, *a); LIB['eh_' + nm] = dict(mesh=x, lod=y, w=a[0], d=a[1], h=h, kind='tower', base=nm, tag='m')
    return LIB
