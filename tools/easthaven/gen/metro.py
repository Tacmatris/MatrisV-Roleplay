"""Metro: Ringtunnel (2 Gleise), 4 Bahnhoefe mit Mittelbahnsteig, Zug-Modelle, Gleisgeometrie fuer das Skript."""
import math
import numpy as np
from world import *
RX0, RX1, RY0, RY1, CR = -140., 340., -580., 500., 60.; TRK = 5.5; ZR = 4.4; ZP = 5.5; ZC = 10.; AMB = (10, 255)
STN = [dict(id='jsq', name='Justice Square', sign='sg_st_jsq', side='w', at=-400.), dict(id='park', name='Linden Park', sign='sg_st_park', side='w', at=240.), dict(id='brg', name='St. Brigid Square', sign='sg_st_brg', side='n', at=100.), dict(id='air', name='Airport', sign='sg_st_air', side='e', at=0.)]
ST0, ST1 = 12., 30.6            # Treppenloch in Bahnsteig-Laengskoordinate (|s|)
def frame(st):
    """(Mittelpunkt, Winkel der Laengsachse +s)"""
    return {'w': ((RX0, st['at']), math.pi / 2), 'e': ((RX1, st['at']), math.pi / 2), 'n': ((st['at'], RY1), 0.), 's': ((st['at'], RY0), 0.)}[st['side']]
def stations():
    out = []
    for s in STN:
        (x, y), a = frame(s); H = []
        for k in (-1, 1):
            p = [(k * ST0, -1.8), (k * ST1, 1.8)]; q = rotz([(u, v, 0) for u, v in p], a)[:, :2] + (x, y); H.append((*q.min(0), *q.max(0)))
        out.append(dict(s, c=(x, y), a=a, holes=H))
    return out
def rails(m, s0, s1, n=1, w=None):
    """Gleisbett gerade, laengs x von s0..s1 (w: Abbildung (s,t,z)->xyz fuer Kurven)"""
    w = w or (lambda s, t, z: (s, t, z)); ds = (s1 - s0) / n
    for i in range(n):
        a, b = s0 + i * ds, s0 + (i + 1) * ds
        for t0 in (-TRK, TRK):
            m.face('ballast', w((a + b) / 2, t0, 99), w(a, t0 - 2, ZR - .3), w(b, t0 - 2, ZR - .3), w(b, t0 + 2, ZR - .3), w(a, t0 + 2, ZR - .3), uv=[(a / 2, 0), (b / 2, 0), (b / 2, 2), (a / 2, 2)], col=True)
            for r in (-.72, .72):
                for (y0, z0), (y1, z1), mt in (((-.035, 0), (.035, 0), 'steel'), ((-.035, -.14), (-.035, 0), 'rust'), ((.035, 0), (.035, -.14), 'rust')): m.face(mt, w((a + b) / 2, t0 + r + (y0 + y1) * 9, ZR + 1 if z0 == z1 else ZR), w(a, t0 + r + y0, ZR + z0), w(b, t0 + r + y0, ZR + z0), w(b, t0 + r + y1, ZR + z1), w(a, t0 + r + y1, ZR + z1), uv=[(a, 0), (b, 0), (b, .1), (a, .1)])
        k = max(1, int(round((b - a) / .8)))
        for j in range(k):
            c = a + (j + .5) * (b - a) / k
            for t0 in (-TRK, TRK): P = [w(c - .12, t0 - 1.25, ZR - .14), w(c + .12, t0 - 1.25, ZR - .14), w(c + .12, t0 + 1.25, ZR - .14), w(c - .12, t0 + 1.25, ZR - .14)]; m.face('conc_dark', w(c, t0, 99), *P); D = lambda p, d=.14: (p[0], p[1], p[2] - d); m.quad('conc_dark', D(P[0]), D(P[1]), P[1], P[0]); m.quad('conc_dark', D(P[1]), D(P[2]), P[2], P[1]); m.quad('conc_dark', D(P[3]), D(P[0]), P[0], P[3])
def tunnel(m, s0, s1, n=1, w=None, lights=True):
    w = w or (lambda s, t, z: (s, t, z)); ds = (s1 - s0) / n; rails(m, s0, s1, n, w)
    for i in range(n):
        a, b = s0 + i * ds, s0 + (i + 1) * ds
        # Sohle neben dem Gleis, Waende, Decke, Mittelwand
        for t0, t1, z in ((-8.2, -7.5, ZR - .3), (-3.5, -.25, ZR - .3), (.25, 3.5, ZR - .3), (7.5, 8.2, ZR - .3)): m.face('conc_dark', w(a, t0, 99), w(a, t0, z), w(b, t0, z), w(b, t1, z), w(a, t1, z), col=True)
        for t0, t1 in ((-8.2, -.25), (.25, 8.2)): m.face('conc_dark', w(a, 0, 0), w(a, t1, 9.2), w(b, t1, 9.2), w(b, t0, 9.2), w(a, t0, 9.2), col=True)
        for t in (-8.2, -.25, .25, 8.2): m.face('conc_panel', w((a + b) / 2, TRK if t > 0 else -TRK, 6.5), w(b, t, ZR - .3), w(a, t, ZR - .3), w(a, t, 9.2), w(b, t, 9.2), col=True)
        for t, s in ((-8.1, 1), (8.1, -1)):
            for z in (6.6, 6.9, 7.2): m.face('rubber', w((a + b) / 2, s * -TRK, z), w(a, t, z), w(b, t, z), w(b, t, z + .09), w(a, t, z + .09))
    if lights:
        c = (s0 + s1) / 2
        for t, s in ((-8.15, 1), (8.15, -1)): p = [w(c - .6, t + s * .08, 7.8), w(c + .6, t + s * .08, 7.8), w(c + .6, t + s * .08, 7.95), w(c - .6, t + s * .08, 7.95)]; m.face('em_white', w(c, 0 + t * .5, 7.8), *p); q = w(c, t + s * .8, 7.8); m.light(q, (226, 236, 255), 3.2, 11)
def station(st, seed=0):
    """Bahnhof 80 m, Laengsachse +x, Mittelbahnsteig"""
    m = Mesh(AMB); rails(m, -40, 40, 4); W2 = 4.0; W3 = 8.2; tm, tb = 'metro_tile', 'metro_band'
    fl = [(-40, -W2, 40, W2, 'tile_grey'), (-40, -W2, 40, -W2 + .12, 'conc_dark'), (-40, W2 - .12, 40, W2, 'conc_dark'), (-40, -W2 + .12, 40, -W2 + .72, 'tactile'), (-40, W2 - .72, 40, W2 - .12, 'tactile')]
    paint(m, None, fl, ZP); [m.face('conc_dark', (a, s * 8, 5), (a, s * W2, ZR - .3), (b, s * W2, ZR - .3), (b, s * W2, ZP), (a, s * W2, ZP), col=True) for s in (-1, 1) for a, b in ((-40, 0), (0, 40))]
    for s in (-1, 1): m.face('conc_dark', (0, s * 7, 9), (-40, s * 7.5, ZR - .3), (40, s * 7.5, ZR - .3), (40, s * W3, ZR - .3), (-40, s * W3, ZR - .3), col=True)
    for i in range(4):                       # Aussenwaende: Fliesen, Farbband, Stationsname
        a, b = -40 + i * 20, -20 + i * 20
        for s in (-1, 1):
            q = lambda z0, z1, mt: m.face(mt, ((a + b) / 2, 0, 7), (b, s * W3, z0), (a, s * W3, z0), (a, s * W3, z1), (b, s * W3, z1), col=True)
            q(ZR - .3, 7.4, tm); q(7.4, 8.2, tb); q(8.2, ZC, tm); m.sign(st['sign'], ((a + b) / 2, s * (W3 - .03), 7.8), 4.4, .8, yaw=0 if s > 0 else math.pi)
    paint(m, None, [(-40, -W3, 40, W3, 'plaster_white')] + [(min(k * ST0, k * ST1), -1.8, max(k * ST0, k * ST1), 1.8, None) for k in (-1, 1)], 0, col=False)
    L = m.p.pop('plaster_white'); m.p['conc_panel'] = m.p.get('conc_panel', []) + [(P[::-1] * (1, 1, 0) + (0, 0, ZC), -N, U[::-1], C) for P, N, U, C in L]; m.c += [(P[::-1] * (1, 1, 0) + (0, 0, ZC), 1, 0, 0) for P, N, U, C in L]
    for e, sg in ((-40, 1), (40, -1)):       # Stirnwaende: ueber/neben den Tunnelroehren
        for y0, y1, z0, z1 in ((-W3, W3, 9.2, ZC), (-4.0, 4.0, ZP, 9.2)): m.face(tm, (0, 0, 7), (e, y0, z0), (e, y1, z0), (e, y1, z1), (e, y0, z1), col=True)
    for x in (-36, -8, -3.5, 3.5, 8, 36):      # Stuetzen
        m.box('metal_green', x - .2, -.2, ZP, x + .2, .2, ZC, skip='tb', col=True); m.box('metal_green', x - .3, -.3, ZP, x + .3, .3, ZP + .25, skip='b'); m.box('metal_green', x - .35, -.35, ZC - .3, x + .35, .35, ZC, skip='t')
        for s in (-1, 1): m.sign(st['sign'], (x, s * .23, 8.2), 1.9, .36, yaw=0 if s < 0 else math.pi) if abs(x) == 8 else None
    for x in (-30, -20, -10, 0, 10, 20, 30):
        for s in (-1, 1): y = s * 2.9; m.box('metal_white', x - 1.25, y - .12, ZC - .12, x + 1.25, y + .12, ZC, skip='t'); m.quad('em_white', (x - 1.2, y - .1, ZC - .125), (x - 1.2, y + .1, ZC - .125), (x + 1.2, y + .1, ZC - .125), (x + 1.2, y - .1, ZC - .125)); m.light((x, y, ZC - .4), (240, 246, 255), 4.2, 10)
    for k in (-1, 1): stairs_up(m, k, st)
    return m
def stairs_up(m, k, st):
    """Treppe Bahnsteig -> Strasse; steigt in Richtung k*s"""
    n = 50; z0, z1 = ZP, Z1_; rs = (z1 - z0) / n; s0 = ST0 + .4; tr = (ST1 - 1.6 - s0) / n; w = 1.6; X = lambda s: k * s
    def Q(mt, *p, **kw): p = [(X(a), b, c) for a, b, c in p]; m.quad(mt, *(p if k > 0 else p[::-1]), **kw)
    for i in range(n):
        a, b, h = s0 + i * tr, s0 + (i + 1) * tr, z0 + (i + 1) * rs; Q('granite', (a, w, h - rs), (a, -w, h - rs), (a, -w, h), (a, w, h)); Q('granite', (a, -w, h), (b, -w, h), (b, w, h), (a, w, h))
    e = s0 + n * tr; Q('granite', (e, -w, z1), (ST1, -w, z1), (ST1, w, z1), (e, w, z1), col=True)
    P = [(X(s0 - tr), -w, z0), (X(e), -w, z1), (X(e), w, z1), (X(s0 - tr), w, z0)]; P = P if k > 0 else P[::-1]; m.cquad(P, 11, flags=1)
    U = [(X(s0), w, z0), (X(s0 + 1.2), w, z0), (X(e), w, z1 - .7), (X(e), -w, z1 - .7), (X(s0 + 1.2), -w, z0), (X(s0), -w, z0)]
    m.face('conc_dark', (X(e), 0, 0), U[1], U[2], U[3], U[4], col=True)
    # Schachtwaende (Podestseite + Laengsseiten) von Bahnsteigdecke bis Strasse
    for s in (-1, 1):
        y = s * 1.8; m.face('metro_tile', (X(ST0 + 5), 0, 12), (X(ST0), y, ZC), (X(ST1), y, ZC), (X(ST1), y, z1), (X(ST0), y, z1), col=True)
        # Wange von der Stufe bis zur Wand
        a, b = (X(s0), z0), (X(e), z1); p = [(a[0], s * w, a[1]), (b[0], s * w, b[1]), (b[0], s * w, b[1] + .95), (a[0], s * w, a[1] + .95)]; m.beam('steel', p[3], p[2], .06); m.cquad(p, 65); m.cquad(p[::-1], 65)
        for j in range(13): t = j / 12; xx = a[0] + (b[0] - a[0]) * t; zz = z0 + (z1 - z0) * t; m.beam('metal_black', (xx, s * w, zz - .05), (xx, s * w, zz + .95), .035)
        g = [(X(s0), s * w, z0), (X(e), s * w, z1), (X(e), s * w, z1 - .7), (X(s0 + 1.2), s * w, z0)]; [m.quad('conc_dark', *(g if f_ else g[::-1])) for f_ in (0, 1)]
    c = (X((ST0 + ST1) / 2), 0, 12); m.face('metro_tile', c, (X(ST0), 1.8, ZC), (X(ST0), -1.8, ZC), (X(ST0), -1.8, z1), (X(ST0), 1.8, z1), col=True); m.face('metro_tile', c, (X(ST1), 1.8, ZC), (X(ST1), -1.8, ZC), (X(ST1), -1.8, z1), (X(ST1), 1.8, z1), col=True)
    for s in (-1, 1): a, b = sorted((X(ST0), X(ST1))); y0, y1 = sorted((s * w, s * 1.8)); m.rect('granite', (a, y0), (b, y1), z1) if 0 else None
    m.light((X(ST0 + 9), 0, 12.6), (255, 240, 214), 3.5, 10)
Z1_ = Z1 = G0 + SW
def entrance(st):
    """oberirdisches Gelaender + Portal, Laengsachse +x (eine Seite k=+1)"""
    m = Mesh(); a, b = ST0, ST1; z = 0.
    m.box('granite', a - .25, -2.05, z, a, 2.05, z + .5, col=True, skip='b'); [m.box('granite', a, s * 1.8 if s > 0 else -2.05, z, b, 2.05 if s > 0 else -1.8, z + .5, col=True, skip='b') for s in (-1, 1)]
    for s in (-1, 1):
        y = s * 1.925; m.beam('metal_green', (a - .12, y, z + 1.15), (b, y, z + 1.15), .06); [m.box('metal_green', x - .012, y - .012, z + .5, x + .012, y + .012, z + 1.15) for x in np.arange(a, b, .22)]; [m.box('metal_green', x - .05, y - .05, z + .5, x + .05, y + .05, z + 1.25) for x in (a - .1, (a + b) / 2, b - .06)]; q = [(a - .12, y, z + .5), (b, y, z + .5), (b, y, z + 1.2), (a - .12, y, z + 1.2)]; m.cquad(q, 65); m.cquad(q[::-1], 65)
        m.cyl('metal_green', b - .1, y, z + .5, z + 3.2, .06, n=8); m.cyl('em_warm', b - .1, y, z + 3.2, z + 3.5, .17, n=12, caps='tb'); m.light((b + .1, y, z + 3.3), (255, 214, 150), 3, 8, t=0xF0003F)
    y = [(a - .12, -1.925 + i * .22) for i in range(18)]; m.beam('metal_green', (a - .12, -1.925, z + 1.15), (a - .12, 1.925, z + 1.15), .06); [m.box('metal_green', x - .012, v - .012, z + .5, x + .012, v + .012, z + 1.15) for x, v in y]; q = [(a - .12, -1.9, z + .5), (a - .12, 1.9, z + .5), (a - .12, 1.9, z + 1.2), (a - .12, -1.9, z + 1.2)]; m.cquad(q, 65); m.cquad(q[::-1], 65)
    m.box('metal_black', b - .16, -1.95, z + 2.55, b - .04, 1.95, z + 3.05); m.sign(st['sign'], (b - .035, 0, z + 2.8), 2.6, .42, yaw=math.pi / 2); m.sign('sg_metro', (b - .165, 0, z + 2.8), 1.5, .42, yaw=-math.pi / 2); return m

# ---------------------------------------------------------------- Zug
CARL, CARW, CZ = 17.4, 2.85, 1.1; DX = (-5.6, 0., 5.6); DW = .68
def car(cab=0, closed_side=1):
    """Wagen: x laengs, z=0 Schienenoberkante. Tueroeffnungen auf der Bahnsteigseite (+y), Rueckseite mit festen Tueren"""
    m = Mesh((60, 255)); L, W = CARL / 2, CARW / 2; H = 3.75; z = CZ; e = 'metal_white'
    seg = []; x = -L
    for d in DX: seg.append((x, d - DW)); x = d + DW
    seg.append((x, L))
    for s in (1, -1):
        Y = s * W; yi = s * (W - .09)
        def wq(mt, a, b, z0, z1, y, out): p = [(a, y, z0), (b, y, z0), (b, y, z1), (a, y, z1)]; m.quad(mt, *(p if (s < 0) == out else p[::-1]))
        for a, b in seg:
            wq('steel', a, b, z - .25, z + .75, Y, True); wq('metal_blue', a, b, z + .75, z + .95, Y, True); wq('steel', a, b, z + 1.95, H, Y, True); wq('plastic_white', a, b, z, z + .95, yi, False); wq('plastic_white', a, b, z + 1.95, H - .3, yi, False)
            n = max(1, round((b - a) / 1.7)); fw = (b - a) / n
            for i in range(n):
                p, q = a + i * fw, a + (i + 1) * fw
                for u, v in ((p, p + .12), (q - .12, q)): wq('steel', u, v, z + .95, z + 1.95, Y, True); wq('plastic_white', u, v, z + .95, z + 1.95, yi, False)
                wq('glass', p + .12, q - .12, z + .95, z + 1.95, Y - s * .03, True); wq('glass', p + .12, q - .12, z + .95, z + 1.95, Y - s * .05, False)
            p0, p1 = sorted((Y, yi)); m.cbox(a, p0, z - .25, b, p1, H, 56)
        for d in DX:
            wq('steel', d - DW, d + DW, z + 2.0, H, Y, True); wq('plastic_white', d - DW, d + DW, z + 2.0, H - .3, yi, False); wq('steel', d - DW, d + DW, z - .25, z, Y, True)
            for u in (d - DW, d + DW): a_, b_ = sorted((Y, yi)); m.quad('steel', (u, a_, z), (u, b_, z), (u, b_, z + 2), (u, a_, z + 2), flip=u < d) if 1 else 0
            if s != closed_side: leaf(m, d, s, 1); leaf(m, d, s, -1); m.cbox(d - DW, min(Y, yi), z, d + DW, max(Y, yi), z + 2, 56)
    m.rect('lino_grey', (-L, -W + .05), (L, W - .05), z, col=True); m.rect('metal_black', (-L, -W), (L, W), z - .25, up=False); m.rect('plastic_white', (-L, -W + .09), (L, W - .09), H - .3, up=False); m.cquad([(-L, W, H - .3), (L, W, H - .3), (L, -W, H - .3), (-L, -W, H - .3)], 56)
    N = 5
    for i in range(N):                       # gewoelbtes Dach
        t0, t1 = (i / N - .5) * 2, ((i + 1) / N - .5) * 2; g = lambda t: H + .28 * (1 - t * t); m.quad('steel', (-L, t0 * W, g(t0)), (L, t0 * W, g(t0)), (L, t1 * W, g(t1)), (-L, t1 * W, g(t1)))
    m.cquad([(-L, -W, H + .1), (L, -W, H + .1), (L, W, H + .1), (-L, W, H + .1)], 56); [m.box('metal_grey', x - 1.4, -.8, H + .2, x + 1.4, .8, H + .5) for x in (-4.5, 4.5)]
    for e_, s in ((-L, -1), (L, 1)):           # Stirnseiten
        front = (cab == s); p = lambda y0, z0, y1, z1, mt, d=0.: m.quad(mt, *((lambda q: q if s > 0 else q[::-1])([(e_ + s * d, y0, z0), (e_ + s * d, y1, z0), (e_ + s * d, y1, z1), (e_ + s * d, y0, z1)]))); pi = lambda y0, z0, y1, z1, mt: m.quad(mt, *((lambda q: q if s < 0 else q[::-1])([(e_ - s * .06, y0, z0), (e_ - s * .06, y1, z0), (e_ - s * .06, y1, z1), (e_ - s * .06, y0, z1)])))
        if front:
            p(-W, z - .25, W, z + 1, 'metal_blue'); p(-W, z + 1, -W + .15, H, 'steel'); p(W - .15, z + 1, W, H, 'steel'); p(-W + .15, z + 2.1, W - .15, H, 'metal_black', 0); p(-W + .15, z + 1, W - .15, z + 2.1, 'glass_dark'); m.sign('sg_metro', (e_ + s * .02, 0, z + 2.35), 1.6, .4, yaw=math.pi / 2 * s); [m.sign('em_white', (e_ + s * .02, y, z + .35), .3, .2, yaw=math.pi / 2 * s) for y in (-1, 1)]; [m.sign('em_red', (e_ + s * .02, y, z + .62), .22, .1, yaw=math.pi / 2 * s) for y in (-1, 1)]
            pi(-W, z, W, H - .3, 'plastic_grey'); m.light((e_ + s * .6, 0, z + .4), (235, 240, 255), 9, 22, 'Spot', dirv=(s, 0, -.1), cone=45)
        else: p(-W, z - .25, W, H, 'steel'); pi(-W, z, W, H - .3, 'plastic_white'); p(-.4, z, .4, z + 2, 'glass_dark', .01); m.box('rubber', min(e_, e_ + s * .3), -.6, z - .1, max(e_, e_ + s * .3), .6, z + 2.1)
        m.cbox(e_ - .08, -W, z - .25, e_ + .08, W, H, 56)
    for x in (-5.8, 5.8):                     # Drehgestelle
        m.box('metal_black', x - 1.6, -1.05, .25, x + 1.6, 1.05, .8); [[m.beam('steel', (x + d, y - .06, .43), (x + d, y + .06, .43), .8, .8) if 0 else m.box('steel', x + d - .42, y - .06, .02, x + d + .42, y + .06, .84) for y in (-.72, .72)] for d in (-1.05, 1.05)]
    m.box('metal_black', -3.4, -1.1, .35, 3.4, 1.1, .85)
    for a, b in seg:                          # Sitzbaenke laengs + Haltestangen
        l = b - a
        if l < 2: continue
        for s in (-1, 1): y0, y1 = sorted((s * (W - .1), s * (W - .55))); m.box('fabric_blue', a + .3, y0, z + .38, b - .3, y1, z + .48); m.box('metal_grey', a + .35, y0, z, b - .35, y1 if s < 0 else y1, z + .38, skip='tb'); yb0, yb1 = sorted((s * (W - .1), s * (W - .18))); m.box('fabric_blue', a + .3, yb0, z + .48, b - .3, yb1, z + .92); m.cbox(a + .3, y0, z, b - .3, y1, z + .48, 100)
        [m.cyl('metal_yellow', x, s * .75, z, H - .3, .018, n=6, caps='') for x in (a + .28, b - .28) for s in (-1, 1)]
    for s in (-1, 1): m.beam('metal_yellow', (-L + .3, s * .6, z + 2.0), (L - .3, s * .6, z + 2.0), .035); m.box('em_white', -L + .6, s * .9 - .07, H - .33, L - .6, s * .9 + .07, H - .3)
    [m.light((x, 0, H - .5), (240, 246, 255), 2.4, 6) for x in (-6, -2, 2, 6)]; [m.sign('scr_metro' if 'eh_scr_metro' in TEX else 'scr_map', (x, s * (W - .1), z + 2.15), 1.2, .28, yaw=0 if s > 0 else math.pi) for x in DX for s in (1, -1)]
    return m
def leaf(m, d, s, h, open_=0.):
    """Tuerfluegel h=-1 links/+1 rechts an Tuer d"""
    a, b = sorted((d, d + h * DW)); y = s * (CARW / 2 - .05); z = CZ
    for sg in (1, -1):
        yy = y + sg * .02; p = lambda x0, z0, x1, z1, mt: m.quad(mt, *((lambda q: q if sg < 0 else q[::-1])([(x0, yy, z0), (x1, yy, z0), (x1, yy, z1), (x0, yy, z1)])))
        p(a, z, b, z + .8, 'steel'); p(a, z + 1.85, b, z + 2, 'steel'); p(a, z + .8, a + .1, z + 1.85, 'steel'); p(b - .1, z + .8, b, z + 1.85, 'steel'); p(a + .1, z + .8, b - .1, z + 1.85, 'glass')
    if not open_: pass
def leaves(h):
    m = Mesh((60, 255)); [leaf(m, d, 1, h) for d in DX]; [m.cbox(min(d, d + h * DW), CARW / 2 - .09, CZ, max(d, d + h * DW), CARW / 2 - .01, CZ + 2, 56) for d in DX]; return m

def build(W, G):
    S = stations(); st = {}
    for s in S: st[s['id']] = m = station(s); W.add_arch('eh_mt_st_' + s['id'], m, 'metro', 160, False); p = (*s['c'], 0.); W.ent('eh_mt_st_' + s['id'], p, s['a'], 'metro'); W.solid(m, p, s['a'])
    t = Mesh(AMB); tunnel(t, -10, 10, 1); W.add_arch('eh_mt_tun', t, 'metro', 120, False)
    c = Mesh(AMB); w = lambda s, u, z: ((CR - u) * math.cos(s), (CR - u) * math.sin(s), z)      # Kurve: Winkel s, u>0 nach innen
    tunnel(c, 0, math.pi / 4, 6, w, False)
    for k in (1, 3, 5): a = math.pi / 24 * k; [c.light(w(a, u, 7.8), (226, 236, 255), 3.2, 11) for u in (-7.4, 7.4)]; [c.face('em_white', w(a, 0, 7.8), w(a - .01, u, 7.8), w(a + .01, u, 7.8), w(a + .01, u, 7.95), w(a - .01, u, 7.95)) for u in (-8.1, 8.1)]
    W.add_arch('eh_mt_cur', c, 'metro', 140, False)
    for cx, cy, a in ((RX1 - CR, RY1 - CR, 0), (RX0 + CR, RY1 - CR, 1), (RX0 + CR, RY0 + CR, 2), (RX1 - CR, RY0 + CR, 3)):
        for k in (0, 1): y = a * math.pi / 2 + k * math.pi / 4; W.ent('eh_mt_cur', (cx, cy, 0), y, 'metro'); W.solid(c, (cx, cy, 0), y)
    occ = {s['side']: [] for s in S} | {k: [] for k in 'nsew'}
    for s in S: occ[s['side']].append((s['at'] - 40, s['at'] + 40))
    for sd, a, b in (('w', RY0 + CR, RY1 - CR), ('e', RY0 + CR, RY1 - CR), ('n', RX0 + CR, RX1 - CR), ('s', RX0 + CR, RX1 - CR)):
        for u in np.arange(a + 10, b, 20):
            if any(p - 1 < u < q + 1 for p, q in occ[sd]): continue
            pos, an = {'w': ((RX0, u, 0), math.pi / 2), 'e': ((RX1, u, 0), math.pi / 2), 'n': ((u, RY1, 0), 0), 's': ((u, RY0, 0), 0)}[sd]; W.ent('eh_mt_tun', pos, an, 'metro'); W.solid(t, pos, an)
    for s in S:
        W.add_arch('eh_mt_ent_' + s['id'], (e := entrance(s)), 'metro', 180)
        for k in (0, 1): a = s['a'] + k * math.pi; p = (*s['c'], Z1); W.ent('eh_mt_ent_' + s['id'], p, a, 'prop'); q = rotz([(ST1 + 1.6, 2.8, 0), (ST1 + 1.4, -3.0, 0)], a) + p; W.ent('eh_p_metro_sign', q[0], a + math.pi / 2)
        for t0 in (-24, 0, 24):               # Baenke/Automaten auf dem Bahnsteig
            for sg in (-1, 1):
                if t0: continue
                q = rotz([(sg * 6., 0, 0)], s['a'])[0] + (*s['c'], ZP); W.ent('eh_p_metro_bench', q, s['a'])
        for dx, n in ((-1.5, 'eh_p_ticket_machine'), (-.55, 'eh_p_ticket_machine'), (.5, 'eh_p_ticket_machine'), (1.45, 'prop_atm_01')): q = rotz([(dx, .0, 0)], s['a'])[0] + (*s['c'], ZP); W.ent(n, q, s['a'])
        q = rotz([(-37.8, 0, 0)], s['a'])[0] + (*s['c'], ZP); W.ent('eh_p_vending_machine', q, s['a'] - math.pi / 2)
    x0, y0, x1, y1 = RX0 - 10, RY0 - 10, RX1 + 10, RY1 + 10
    for sd, lo, hi in (('w', y0, y1), ('e', y0, y1), ('n', RX0 + 10, RX1 - 10), ('s', RX0 + 10, RX1 - 10)):      # Farbstimmung der Original-Metro: Bahnsteig / Tunnel
        cut = [lo] + [v for p in sorted(occ[sd]) for v in p] + [hi]
        for k, (p, q_) in enumerate(zip(cut, cut[1:])):
            a, b = {'w': ((x0, p), (RX0 + 10, q_)), 'e': ((RX1 - 10, p), (x1, q_)), 'n': ((p, RY1 - 10), (q_, y1)), 's': ((p, y0), (q_, RY0 + 10))}[sd]; W.tcm.append(('METRO_platform' if k % 2 else 'METRO_Tunnels', (*a, 3.), (*b, 10.4), 100, 3))
    W.add_arch('eh_metro_cab', car(1), 'train', 400); W.add_arch('eh_metro_tail', car(-1), 'train', 400); W.add_arch('eh_metro_car', car(0), 'train', 400); W.add_arch('eh_metro_dl', leaves(-1), 'train', 120); W.add_arch('eh_metro_dr', leaves(1), 'train', 120)
    W.data['metro'] = dict(ring=[RX0, RY0, RX1, RY1, CR], track=TRK, zr=ZR, zp=ZP, stations=[dict(id=s['id'], name=s['name'], x=s['c'][0], y=s['c'][1], side=s['side'], at=s['at']) for s in S], car=[CARL, CARW, CZ])
