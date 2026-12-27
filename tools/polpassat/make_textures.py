"""Erzeugt alle Texturen (PNG) und die YTD-Quelle (DDS + CodeWalker-XML).
Aufruf: python make_textures.py <texturordner> <ytd-ordner>"""
import sys, os, io, struct, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
TEX, YTD = sys.argv[1:3]; os.makedirs(TEX, exist_ok=True); os.makedirs(YTD, exist_ok=True)
FONT = '/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf'; F = lambda s: ImageFont.truetype(FONT, int(s))
BLUE, NEON, WHITE, INK = (0, 72, 146, 255), (206, 250, 38, 255), (246, 248, 250, 255), (16, 26, 46, 255)
SS = 2                                             # doppelt gross zeichnen, dann verkleinern
def text(t, h, col, stretch=1.0, track=0):
    f = F(h * 1.45); w = sum(f.getlength(c) + track for c in t); im = Image.new('RGBA', (int(w + 40), int(h * 2.2)), col[:3] + (0,)); d = ImageDraw.Draw(im); x = 20
    for c in t: d.text((x, 0), c, font=f, fill=col); x += f.getlength(c) + track
    im = im.crop(im.getbbox()); return im.resize((int(im.width * h / im.height * stretch), int(h)), Image.LANCZOS)

# ------------------------------------------------------------ Livery-Atlas, Masse passend zu livery_uv() in build_model.py
Y0, Y1, Z_ = -2.50, 2.29, .06; K, k = 418 * SS, 300 * SS; N = 2048 * SS
im = Image.new('RGBA', (N, N), BLUE[:3] + (0,)); d = ImageDraw.Draw(im)
def side(base, left):
    X = (lambda y: (Y1 - y) * K) if left else (lambda y: (y - Y0) * K); Z = lambda z: base * SS - (z - Z_) * K
    P = lambda pts, c: d.polygon([(X(y), Z(z)) for y, z in pts], fill=c)
    P([(2.29, 1.05), (.98, 1.05), (.90, .735), (-1.62, .735), (-1.86, .855), (-2.50, .855), (-2.50, .40), (2.29, .40)], BLUE)     # Blauband, hinten hochgezogen
    P([(-1.67, .735), (-1.91, .855), (-1.96, .855), (-1.72, .735)], WHITE)
    P([(2.29, .355), (-2.50, .355), (-2.50, .392), (2.29, .392)], NEON)                                             # Konturmarkierung
    t = text('POLIZEI', .215 * K, WHITE, 1.12, .035 * K); c = X(-.06), Z(.565); im.alpha_composite(t, (int(c[0] - t.width / 2), int(c[1] - t.height / 2)))
    t = text('110', .085 * K, WHITE, 1.1, 8); im.alpha_composite(t, (int(X(-1.97) - t.width / 2), int(Z(.60) - t.height / 2)))
side(600, True); side(1200, False)
# Haube und Dach (Front im Atlas rechts)
TX, TY = lambda y: (y - Y0) * k, lambda x: 1490 * SS + x * k
for s in (-1, 1): d.polygon([(TX(1.02), TY(s * .92)), (TX(1.02), TY(s * .60)), (TX(2.3), TY(s * .40)), (TX(2.3), TY(s * .92))], fill=BLUE)
t = text('POLIZEI', .155 * k, BLUE, 1.05, .02 * k).rotate(90, expand=True); im.alpha_composite(t, (int(TX(1.55) - t.width / 2), int(TY(0) - t.height / 2)))
t = text('1/20', .26 * k, INK, 1.05, .02 * k).rotate(-90, expand=True); im.alpha_composite(t, (int(TX(-1.05) - t.width / 2), int(TY(0) - t.height / 2)))
# Front und Heck
CX = 1765 * SS; FZ = lambda z: 1500 * SS - (z - .05) * k; HZ = lambda z: 1960 * SS - (z - .05) * k
for Zf in (FZ, HZ): d.rectangle([CX - .95 * k, Zf(.392), CX + .95 * k, Zf(.355)], fill=NEON)
for s in (-1, 1):
    a, b = sorted((CX + s * .95 * k, CX + s * .56 * k)); d.rectangle([a, FZ(.50), b, FZ(.40)], fill=BLUE)
d.rectangle([CX - .95 * k, HZ(.525), CX + .95 * k, HZ(.40)], fill=BLUE)
t = text('POLIZEI', .052 * k, BLUE, 1.2, .016 * k); im.alpha_composite(t, (int(CX - t.width / 2), int(HZ(.888) - t.height / 2)))
for s in (-1, 1): d.polygon([(CX + s * .95 * k, HZ(.50)), (CX + s * .44 * k, HZ(.50)), (CX + s * .52 * k, HZ(.75)), (CX + s * .95 * k, HZ(.75))], fill=BLUE)
# transparente Bereiche behalten Blau als Farbe, damit die Kanten beim Verkleinern nicht dunkel werden
T = {'polpassat_sign_1': im.resize((2048, 2048), Image.BOX)}

rng = np.random.default_rng(7)
def noise(n, scales, lo, hi):
    a = np.zeros((n, n))
    for s, w in scales: a += w * np.asarray(Image.fromarray(rng.random((s, s)).astype('f')).resize((n, n), Image.BICUBIC))
    a = (a - a.min()) / np.ptp(a); return lo + a * (hi - lo)
def gray(a, tint=(1, 1, 1)): return Image.fromarray(np.clip(np.stack([a * c for c in tint], -1), 0, 255).astype('u1')).convert('RGBA')
T['polpassat_dirt'] = gray(noise(512, ((8, 1), (32, .6), (128, .4), (256, .3)), 20, 235)); T['polpassat_interior'] = gray(noise(256, ((16, .4), (128, 1)), 26, 40), (1, 1, 1.04))
for n, c in {'white': (255,) * 3, 'chrome': (222, 226, 230), 'silver': (176, 180, 184), 'gloss': (12, 12, 14), 'matte': (14, 14, 14), 'plastic': (24, 24, 26), 'red': (168, 10, 12), 'orange': (255, 122, 16), 'blue': (6, 34, 150), 'siren': (40, 90, 255), 'lampwhite': (244, 247, 255)}.items(): T['polpassat_c_' + n] = Image.new('RGBA', (16, 16), c + (255,))
for n, c in {'spec': (190, 170, 120, 255), 'specdark': (40, 40, 30, 255), 'flat_n': (128, 128, 255, 255), 'glass': (18, 26, 26, 92), 'glassdark': (8, 10, 11, 190), 'lens': (210, 220, 225, 40), 'redlens': (150, 6, 10, 150)}.items(): T['polpassat_' + n] = Image.new('RGBA', (16, 16), c)
# Reifenflanke und Profil
a = np.full((256, 256), 26.); a[:, ::1] += rng.normal(0, 2, (256, 256)); a[:70] -= 10
for i in range(0, 256, 32): a[:60, i:i + 5] = 6
a[120:123] += 14; a[200:203] += 10; T['polpassat_tire'] = gray(a)
def panel(w, h, bg, fn): p = Image.new('RGBA', (w * 2, h * 2), bg); fn(p, ImageDraw.Draw(p)); return p.resize((w, h), Image.LANCZOS)
def center(p, t, x, y): p.alpha_composite(t, (int(x - t.width / 2), int(y - t.height / 2)))
T['polpassat_polizei'] = panel(512, 128, WHITE, lambda p, d: center(p, text('POLIZEI', 150, BLUE, 1.1, 18), 512, 128))
def matrix(t, col):
    p = Image.new('L', (128, 32)); w = text(t, 21, (255, 255, 255, 255), 118 / max(118, text(t, 21, WHITE, 1, 2).width), 2); w = w.resize((min(w.width, 118), 21)); p.paste(w.split()[3], (64 - w.width // 2, 6)); o = Image.new('RGBA', (1024, 256), (8, 8, 9, 255)); d = ImageDraw.Draw(o); q = np.asarray(p)
    for y in range(32):
        for x in range(128): d.ellipse([x * 8 + 1, y * 8 + 1, x * 8 + 7, y * 8 + 7], fill=col if q[y, x] > 110 else (22, 20, 20, 255))
    return o.resize((512, 128), Image.LANCZOS)
T['polpassat_stop'] = matrix('STOP POLIZEI', (255, 40, 24, 255)); T['polpassat_folgen'] = matrix('BITTE FOLGEN', (255, 60, 24, 255))
def eu(p, d):
    for i in range(12):
        import math
        x, y = 64 + 38 * math.sin(i * math.pi / 6), 92 - 38 * math.cos(i * math.pi / 6); d.regular_polygon((x, y, 8), 5, fill=(255, 204, 0, 255))
    center(p, text('D', 70, WHITE), 64, 200)
T['polpassat_eu'] = panel(64, 128, (0, 51, 153, 255), eu)
def mdt(p, d):
    d.rectangle([0, 0, 512, 44], fill=(10, 58, 120, 255)); d.text((14, 6), 'POLIZEI  LEITSTELLE', font=F(24), fill=WHITE)
    for i, (t, c) in enumerate((('Status 1  Einsatzbereit', (40, 170, 90)), ('Status 3  Einsatz uebernommen', (230, 160, 30)), ('Status 4  Am Einsatzort', (210, 60, 50)))): d.rectangle([14, 52 + i * 66, 498, 108 + i * 66], fill=(24, 34, 50, 255)); d.rectangle([14, 52 + i * 66, 24, 108 + i * 66], fill=c + (255,)); d.text((40, 64 + i * 66), t, font=F(24), fill=WHITE)
T['polpassat_mdt'] = panel(256, 128, (9, 14, 24, 255), mdt)
for n, p in T.items(): p.save(f'{TEX}/{n}.png')

# ------------------------------------------------------------ DDS mit Mipmaps + YTD-XML
def dds(p, alpha):
    fmt = 'DXT5' if alpha else 'DXT1'; bs = 16 if alpha else 8; w, h = p.size; data = b''; mips = 0; q = p if alpha else p.convert('RGB').convert('RGBA')
    while min(q.size) >= 4:
        b = io.BytesIO(); q.save(b, 'DDS', pixel_format=fmt); raw = b.getvalue()[128:]; assert len(raw) == max(1, q.width // 4) * max(1, q.height // 4) * bs, (q.size, len(raw)); data += raw; mips += 1; q = q.resize((q.width // 2, q.height // 2), Image.BOX) if min(q.size) > 4 else Image.new('RGBA', (1, 1))
    hd = struct.pack('<4s7I44x', b'DDS ', 124, 0xA1007, h, w, (w // 4) * (h // 4) * bs, 0, mips) + struct.pack('<2I4s5I', 32, 4, fmt.encode(), 0, 0, 0, 0, 0) + struct.pack('<5I', 0x401008, 0, 0, 0, 0)
    return hd + data, fmt, mips
x = ['<?xml version="1.0" encoding="UTF-8"?>', '<TextureDictionary>']; tot = 0
for n, p in sorted(T.items()):
    al = p.getextrema()[3][0] < 255; b, fmt, m = dds(p, al); open(f'{YTD}/{n}.dds', 'wb').write(b); tot += len(b)
    x.append(f'<Item><Name>{n}</Name><Unk32 value="128" /><Usage>DIFFUSE</Usage><UsageFlags>0</UsageFlags><ExtraFlags value="0" /><Width value="{p.width}" /><Height value="{p.height}" /><MipLevels value="{m}" /><Format>D3DFMT_{fmt}</Format><FileName>{n}.dds</FileName></Item>')
open(f'{YTD}/../polpassat.ytd.xml', 'w').write('\n'.join(x + ['</TextureDictionary>'])); print(len(T), 'Texturen', tot // 1024, 'KB')
