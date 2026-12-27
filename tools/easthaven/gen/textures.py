"""Prozedurale, kachelbare Texturen (Diffuse / Normal / Specular). Alles eigenes Material, keine Fremd-Assets."""
import os, struct, zlib
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import etcpak

FD = '/usr/share/fonts/truetype/'
def font(size, kind='bold'):
    c = {'bold': ['dejavu/DejaVuSans-Bold.ttf', 'liberation/LiberationSans-Bold.ttf'],
         'reg': ['dejavu/DejaVuSans.ttf', 'liberation/LiberationSans-Regular.ttf'],
         'serif': ['dejavu/DejaVuSerif-Bold.ttf', 'liberation/LiberationSerif-Bold.ttf']}[kind]
    for f in c:
        if os.path.exists(FD + f): return ImageFont.truetype(FD + f, size)
    return ImageFont.load_default(size)

def rng(seed): return np.random.default_rng(zlib.crc32(str(seed).encode()))
def noise(n, beta=1.5, seed=0, lo=1, hi=None):
    """kachelbares 1/f-Rauschen, 0..1"""
    r = rng(seed); f = np.fft.fft2(r.standard_normal((n, n)))
    k = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n)); k[0, 0] = 1
    a = k ** -beta; a[k < lo] = 0
    if hi: a[k > hi] = 0
    a[0, 0] = 0
    x = np.real(np.fft.ifft2(f * a)); x = (x - x.mean()) / (x.std() + 1e-9)
    return np.clip(x * .18 + .5, 0, 1)
def white(n, seed): return rng(seed).random((n, n))
def col(c): return np.array(c, float) / 255
def fill(h, c): return np.ones(h.shape + (3,)) * col(c)
def shade(rgb, m): return rgb * m[..., None]
def mix(a, b, m): return a * (1 - m[..., None]) + b * m[..., None]
def blocks(n, rows, cols, gap, offset=.5, seed=0):
    """Verband-Muster -> (Fugenmaske 0..1, Zufallswert pro Stein, u, v im Stein)"""
    y, x = np.mgrid[0:n, 0:n] / n
    ry = y * rows; r = np.floor(ry).astype(int); fy = ry - r
    cx = x * cols + (r % 2) * offset; c = np.floor(cx).astype(int) % cols; fx = cx - np.floor(cx)
    dx = np.minimum(fx, 1 - fx) / cols; dy = np.minimum(fy, 1 - fy) / rows
    d = np.minimum(dx, dy); m = np.clip((gap - d) / (gap * .6), 0, 1)
    return m, rng(seed).random((rows, cols))[r % rows, c], fx, fy

T = {}      # name -> (rgb(a) float, height, spec float)
def pow2(a):
    # Texturen muessen Zweierpotenzen sein (Mipmaps / DXT-Bloecke)
    H, W = a.shape[:2]; h, w = (2 ** int(np.ceil(np.log2(v) - 1e-9)) for v in (H, W))
    if (h, w) == (H, W): return a
    if a.ndim == 2: return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), float) / 255
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), float) / 255
def reg(name, rgb, h=None, spec=None, strength=2.0, alpha=None):
    rgb = pow2(rgb); spec = pow2(np.asarray(spec, float)) if spec is not None else None
    T[name] = dict(rgb=np.clip(rgb, 0, 1), h=h, s=spec, k=strength, a=alpha)

def brick(name, base, mortar, var=.25, n=512, rows=16, cols=6, seed=1):
    m, v, _, _ = blocks(n, rows, cols, .0035, seed=seed)
    g = noise(n, 1.2, seed); f = noise(n, .4, seed + 9)
    b = shade(fill(m, base), .85 + var * (v - .5) * 1.6 + .35 * (g - .5) + .3 * (f - .5))
    b = mix(b, shade(fill(m, mortar), .85 + .4 * (f - .5) + .15), m)
    b = shade(b, .9 + .25 * (noise(n, 2.2, seed + 3) - .5) + .08)
    reg(name, b, (1 - m) * .8 + f * .3, (1 - m) * .22 + .05, 2.5)

def stone(name, base, rows=4, cols=2, n=512, gap=.004, var=.1, seed=2, spec=.18, off=.5):
    m, v, _, _ = blocks(n, rows, cols, gap, off, seed)
    g = noise(n, 1.7, seed); f = noise(n, .5, seed + 1)
    b = shade(fill(m, base), .96 + var * (v - .5) + .3 * (g - .5) + .16 * (f - .5))
    reg(name, shade(b, 1 - .45 * m), (1 - m) + f * .15, spec * (1 - m * .7) + 0 * m, 2)

def plain(name, base, n=512, g=.15, f=.1, seed=3, spec=.12, k=.7, beta=1.8):
    a = noise(n, beta, seed); b = noise(n, .4, str(seed) + 'b')
    reg(name, shade(fill(a, base), .98 + g * (a - .5) * 2 + f * (b - .5) * 2), b * .5 + a * .5, np.full(a.shape, spec) + .1 * (b - .5), k)

def tiles(name, a, b=None, n=512, cnt=4, gap=.004, spec=.6, var=.05, grout=(120, 120, 118), seed=4, checker=False, veins=0):
    m, v, _, _ = blocks(n, cnt, cnt, gap, 0, seed)
    y, x = np.mgrid[0:n, 0:n] * cnt // n
    c = fill(m, a)
    if checker: c = mix(c, fill(m, b), ((x + y) % 2).astype(float))
    c = shade(c, 1 + var * (v - .5) * 2 + .06 * (noise(n, 1.8, seed) - .5))
    if veins:
        w = np.abs(noise(n, 1.9, seed + 5) - .5) * 22; c = shade(c, 1 - veins * np.exp(-w * w))
    reg(name, mix(c, fill(m, grout), m), 1 - m, spec * (1 - m) + .04, 1.2)

def wood(name, base, planks=6, n=512, spec=.3, seed=5, joint=.5, horiz=False):
    y, x = np.mgrid[0:n, 0:n] / n
    p = np.floor(x * planks).astype(int); r = rng(seed).random(planks)
    fx = x * planks - p; g = noise(n, 1.3, seed)
    st = noise(n, .75, seed + 1); st = np.real(np.fft.ifft2(np.fft.fft2(st) * np.exp(-(np.fft.fftfreq(n)[:, None] * n / 1.6) ** 2)))
    st = (st - st.min()) / (np.ptp(st) + 1e-9)
    j = np.clip((.02 - np.minimum(fx, 1 - fx)) / .012, 0, 1)
    ey = (y + r[p]) % 1; j = np.maximum(j, np.clip((.003 - np.minimum(ey, 1 - ey)) / .002, 0, 1)) if joint else j * 0
    b = shade(fill(x, base), .8 + .35 * (r[p] - .5) * (1 if joint else .2) + .5 * st + .05 * (g - .5)); b = shade(b, 1 - .65 * j)
    if horiz: b, j, st = b.transpose(1, 0, 2), j.T, st.T
    reg(name, b, (1 - j) + st * .1, spec * (1 - j), 1.2)

def window_tex(name, glass, frame, lit=None, panes=(1, 2), blind=0, n=256, seed=6):
    """einzelne Fensterscheibe; lit -> nachts leuchtend"""
    y, x = np.mgrid[0:n, 0:n] / n
    g = noise(n, 1.8, seed)
    b = shade(fill(x, glass), .7 + .7 * (1 - y) + .35 * (g - .5)) if lit is None else shade(fill(x, lit), .65 + .5 * (1 - np.hypot(x - .5, y - .35)) + .2 * (g - .5))
    if blind:
        s = (np.floor(y * 28) % 2) * .18 + .75; b = np.where((y < blind)[..., None], shade(fill(x, (205, 200, 188) if lit is None else (250, 214, 150)), s), b)
    e = np.minimum.reduce([x, 1 - x, y, 1 - y]) < .045
    for i in range(1, panes[0]): e |= np.abs(x - i / panes[0]) < .018
    for i in range(1, panes[1]): e |= np.abs(y - i / panes[1]) < .022
    f = shade(fill(x, frame), .95 + .1 * g)
    if lit is not None: f = f * .25
    reg(name, np.where(e[..., None], f, b), e * 1.0, np.where(e, .2, .95), 1)

def curtain(name, glass, mull, n=512, cols=4, rows=2, seed=7, spandrel=.28, lit=False):
    """Vorhangfassade: 4 Achsen x 2 Geschosse"""
    y, x = np.mgrid[0:n, 0:n] / n
    fx = (x * cols) % 1; fy = (y * rows) % 1; c = (x * cols).astype(int); r = (y * rows).astype(int)
    v = rng(seed).random((rows, cols))[r, c]; g = noise(n, 2, seed)
    b = shade(fill(x, glass), .75 + .35 * v + .4 * (g - .5) + .25 * (1 - fy)); sp = fy > 1 - spandrel
    b = np.where(sp[..., None], shade(fill(x, glass), .5 + .05 * v), b)
    e = (np.minimum(fx, 1 - fx) < .03) | (np.abs(fy - (1 - spandrel)) < .012) | (np.minimum(fy, 1 - fy) < .012)
    if lit:
        on = (v > .55) & ~sp & ~e
        b = np.where(on[..., None], shade(fill(x, (255, 226, 170)), .55 + .45 * v), 0 * b)
        reg(name, b); return
    reg(name, np.where(e[..., None], shade(fill(x, mull), .9 + .2 * g), b), e * 1.0, np.where(e, .3, np.where(sp, .6, .95)), 1.5)

def facade_lod(name, wall, trim, glass=(58, 68, 80), n=128, w=.42, h=.55):
    """Fern-Textur: 1 Achse x 1 Geschoss"""
    base = T[wall]['rgb']; s = base.shape[0] // n; base = base[:n * s, :n * s].reshape(n, s, n, s, 3).mean((1, 3)) if s else base
    y, x = np.mgrid[0:n, 0:n] / n
    inw = (np.abs(x - .5) < w / 2) & (np.abs(y - .5) < h / 2); fr = (np.abs(x - .5) < w / 2 + .03) & (np.abs(y - .5) < h / 2 + .03)
    b = np.where(fr[..., None], col(trim), base); b = np.where(inw[..., None], shade(fill(x, glass), .7 + .6 * (1 - y)), b)
    reg(name, b)

def facade_night(name, src, cols, rows, prob, n=512, w=.42, h=.55, cells=1, seed=0):
    """Nachtversion einer Fassadentextur: abgedunkelte Wand + zufaellig beleuchtete Fenster (cols x rows Achsen/Geschosse)"""
    a = T[src]['rgb']; y, x = np.mgrid[0:n, 0:n] / n
    k = a.shape[0]; b = a[((y * rows / (2 if cells == 4 else cells)) % 1 * k).astype(int), ((x * cols / cells) % 1 * k).astype(int)] * .05
    fx, fy = (x * cols) % 1, (y * rows) % 1; r = rng(name + str(seed)).random((rows, cols, 2))[(y * rows).astype(int), (x * cols).astype(int)]
    on = (np.abs(fx - .5) < w / 2 - .02) & (np.abs(fy - .5) < h / 2 - .02) & (r[..., 0] < prob)
    c = mix(fill(x, (255, 214, 150)), fill(x, (236, 240, 255)), (r[..., 1] > .75).astype(float)); reg(name, np.where(on[..., None], shade(c, .5 + .5 * r[..., 1]), b))
def tower_facade(name, wall, trim, glass=(52, 62, 74), n=512, seed=0):
    """Steinhochhaus: 2 Achsen x 2 Geschosse mit Lisenen und Bruestungsfeldern"""
    base = T[wall]['rgb'][:n, :n]; y, x = np.mgrid[0:n, 0:n] / n; fx, fy = (x * 2) % 1, (y * 2) % 1; v = rng(name).random((2, 2))[(y * 2).astype(int), (x * 2).astype(int)]
    win = (np.abs(fx - .5) < .24) & (np.abs(fy - .5) < .3); fr = (np.abs(fx - .5) < .275) & (np.abs(fy - .5) < .33); sp = (np.abs(fx - .5) < .275) & ~fr; bar = win & ((np.abs(fx - .5) < .012) | (np.abs(fy - .42) < .012)); pil = np.clip(1.1 - .35 * (np.abs(fx - .5) < .3), 0, 1.1)
    b = shade(base, pil); b = np.where(sp[..., None], b * .78, b); b = np.where(fr[..., None], col(trim), b); b = np.where(win[..., None], shade(fill(x, glass), .6 + .5 * v + .4 * (1 - fy)), b); b = np.where(bar[..., None], col(trim) * .8, b)
    reg(name, b, np.where(win, 0., 1.) - .3 * sp, np.where(win, .9, .12), 2.5)

def sign(name, lines, bg, fg, size=(512, 128), kind='bold', border=None, emblem=None, pad=.86):
    im = Image.new('RGB', size, tuple(bg)); d = ImageDraw.Draw(im); W, H = size
    if border: d.rectangle([4, 4, W - 5, H - 5], outline=tuple(border), width=max(3, H // 32))
    x0 = 0
    if emblem: emblem(d, H // 2, H // 2, int(H * .36)); x0 = H * .8
    if isinstance(lines, str): lines = [lines]
    rh = H * pad / len(lines)
    for i, t in enumerate(lines):
        fs = int(rh * .82)
        while fs > 6:
            f = font(fs, kind); bb = d.textbbox((0, 0), t, font=f)
            if bb[2] - bb[0] < (W - x0) * .92 and bb[3] - bb[1] < rh * .8: break
            fs -= 2
        cy = H * (1 - pad) / 2 + rh * (i + .5)
        d.text((x0 + (W - x0) / 2 - (bb[0] + bb[2]) / 2, cy - (bb[1] + bb[3]) / 2), t, font=f, fill=tuple(fg))
    reg(name, np.asarray(im, float) / 255, spec=np.full((H, W), .3))

def em_star(d, x, y, r, c=(226, 190, 90)):
    p = []
    for i in range(14):
        a = np.pi * i / 7 - np.pi / 2; q = r if i % 2 == 0 else r * .62
        p.append((x + q * np.cos(a), y + q * np.sin(a)))
    d.polygon(p, fill=c); d.ellipse([x - r * .42, y - r * .42, x + r * .42, y + r * .42], fill=(24, 40, 78))
    d.polygon([(x, y - r * .3), (x + r * .28, y + r * .2), (x - r * .28, y + r * .2)], fill=c)
def em_cross(d, x, y, r, c=(200, 32, 40)):
    d.rounded_rectangle([x - r, y - r, x + r, y + r], r // 4, fill=(255, 255, 255))
    d.rectangle([x - r * .22, y - r * .7, x + r * .22, y + r * .7], fill=c); d.rectangle([x - r * .7, y - r * .22, x + r * .7, y + r * .22], fill=c)
def em_scales(d, x, y, r, c=(214, 178, 92)):
    d.ellipse([x - r, y - r, x + r, y + r], outline=c, width=max(2, r // 14)); w = max(2, r // 14)
    d.line([x, y - r * .6, x, y + r * .55], fill=c, width=w); d.line([x - r * .55, y - r * .4, x + r * .55, y - r * .4], fill=c, width=w)
    for s in (-1, 1): d.pieslice([x + s * r * .55 - r * .25, y - r * .2, x + s * r * .55 + r * .25, y + r * .3], 0, 180, fill=c)
    d.rectangle([x - r * .3, y + r * .5, x + r * .3, y + r * .6], fill=c)
def em_metro(d, x, y, r, c=(238, 122, 34)):
    d.rounded_rectangle([x - r, y - r, x + r, y + r], r // 3, fill=c)
    d.line([(x - r * .6, y + r * .55), (x - r * .6, y - r * .5), (x, y + r * .2), (x + r * .6, y - r * .5), (x + r * .6, y + r * .55)], fill=(255, 255, 255), width=max(3, r // 4), joint='curve')
def em_plane(d, x, y, r, c=(250, 205, 60)):
    d.polygon([(x - r, y + r * .1), (x + r, y - r * .5), (x + r * .3, y + r * .6), (x + r * .05, y + r * .15)], fill=c)

SHOPS = ['HARBOR DELI', 'NONNA ROSA PIZZA', 'EASTSIDE LAUNDRY', 'PIER 9 COFFEE', 'KWIK CUTS BARBER', 'LUCKY LANTERN', 'GOLDMAN PAWN', 'CORNER PHARMACY',
         'BAGEL WORKS', 'MERIDIAN BOOKS', 'TIDE & ANCHOR PUB', 'ELECTRO HUT', 'FLORA FLOWERS', 'IRONSIDE HARDWARE', 'SAL\'S SHOES', 'NIGHT OWL DINER']
SHOPC = [((28, 78, 52), (244, 232, 200)), ((150, 30, 28), (255, 244, 220)), ((32, 74, 130), (255, 255, 255)), ((58, 38, 26), (240, 214, 170)), ((20, 20, 24), (232, 60, 52)),
         ((168, 24, 30), (250, 206, 80)), ((20, 26, 44), (236, 196, 88)), ((240, 242, 240), (24, 130, 72)), ((214, 160, 60), (50, 30, 16)), ((40, 46, 72), (228, 224, 210)),
         ((16, 40, 54), (214, 180, 110)), ((250, 206, 40), (22, 22, 26)), ((236, 226, 230), (150, 40, 90)), ((176, 72, 26), (255, 246, 230)), ((60, 60, 64), (250, 250, 250)), ((22, 18, 40), (80, 220, 236))]

def build_all():
    # --- Fassaden / aussen
    brick('brick_red', (142, 66, 50), (176, 166, 152), seed=11); brick('brick_brown', (104, 70, 54), (150, 138, 124), seed=12)
    brick('brick_tan', (186, 158, 120), (198, 188, 170), .18, seed=13); brick('brick_dark', (84, 50, 46), (110, 102, 96), seed=14)
    stone('limestone', (206, 196, 174), 4, 2, seed=21); stone('brownstone', (122, 84, 66), 5, 2, seed=22, var=.08); stone('granite', (134, 134, 138), 4, 2, seed=23, spec=.4)
    stone('trim_stone', (214, 206, 188), 1, 1, gap=.0005, seed=24); stone('conc_panel', (160, 158, 152), 2, 2, gap=.003, off=0, seed=25)
    plain('concrete', (150, 148, 142), 512, .12, .1, 31); plain('conc_dark', (92, 92, 90), 512, .2, .14, 32); plain('stucco', (214, 204, 184), 512, .08, .1, 33)
    # --- Boden aussen
    n = 1024; a = noise(n, 1.9, 41); f = white(n, 41); f2 = noise(n, .2, 42)
    b = shade(fill(a, (72, 72, 74)), .9 + .3 * (a - .5) + .35 * (f2 - .5) + .12 * (f - .5)); cr = np.abs(noise(n, 1.7, 43) - .5) * 60
    crack = np.exp(-cr * cr) * (noise(n, 2.2, 44) > .58); reg('asphalt', shade(b, 1 - .45 * crack), f2 + -.6 * crack, .10 + .12 * f2, 2.2)
    stone('sidewalk', (164, 160, 152), 2, 2, 1024, .0022, .08, 45, .12, 0); stone('curb', (142, 142, 142), 1, 2, gap=.003, seed=46)
    stone('plaza', (176, 166, 150), 6, 6, 1024, .0016, .16, 47, .25, 0); brick('paver_red', (134, 84, 70), (110, 104, 98), .2, 512, 10, 5, 48)
    a = noise(1024, 1.3, 51); f = noise(1024, .15, 52); reg('grass', shade(mix(fill(a, (72, 96, 40)), fill(a, (112, 122, 62)), a), .7 + .65 * f), f + a * .4, .04 + .05 * f, 2)
    a = noise(512, 1.4, 53); f = noise(512, .2, 54); reg('dirt', shade(fill(a, (108, 86, 62)), .7 + .4 * a + .25 * f), f, .04 + 0 * a, 1.5)
    a = noise(512, 1.0, 55, 3); reg('rock', shade(fill(a, (112, 108, 102)), .45 + 1.1 * a), a * 4, .1 + 0 * a, 3); reg('ballast', shade(fill(a, (104, 98, 92)), .35 + .7 * white(512, 56) * .5 + .9 * noise(512, .5, 57, 20)), noise(512, .5, 57, 20) * 3, .08 + 0 * a, 3)
    a = noise(512, 1.6, 58); f = noise(512, .1, 59); reg('roof_felt', shade(fill(a, (84, 82, 80)), .8 + .3 * a + .22 * f), f, .05 + 0 * a, 1)
    a = noise(512, 1.3, 60); plain('sand', (206, 186, 148), 512, .10, .28, seed=61, spec=.04, k=1.4); reg('pond', shade(fill(a, (38, 62, 62)), .8 + .4 * a), a, .95 + 0 * a, .8)
    m, v, _, _ = blocks(512, 8, 1, .004, 0, 61); reg('slate', shade(fill(m, (86, 92, 98)), (.85 + .3 * v) * (1 - .5 * m)), 1 - m, .25 + 0 * m)
    # --- Metalle, Farben
    for nm, c, sp in [('metal_black', (34, 35, 37), .4), ('metal_green', (38, 72, 56), .35), ('metal_white', (222, 222, 218), .4), ('metal_grey', (128, 132, 136), .5), ('metal_yellow', (226, 172, 36), .4),
                      ('metal_red', (168, 34, 30), .45), ('metal_blue', (34, 66, 122), .45), ('copper', (104, 150, 130), .25), ('brass', (178, 142, 70), .8), ('plastic_grey', (96, 98, 102), .25),
                      ('plastic_black', (26, 26, 28), .3), ('plastic_white', (232, 232, 230), .35), ('fabric_blue', (44, 62, 102), .04), ('fabric_grey', (104, 104, 108), .04), ('fabric_green', (62, 104, 92), .04),
                      ('fabric_red', (128, 32, 34), .04), ('leather_brown', (92, 54, 36), .35), ('sheet_white', (228, 234, 236), .05), ('paint_white', (236, 236, 230), .12), ('paint_yellow', (228, 176, 44), .12), ('rubber', (30, 30, 30), .1)]:
        plain(nm, c, 128, .05, .05, 'c' + nm, sp, .4)
    a = noise(512, .3, 71); a = np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-(np.fft.fftfreq(512)[None, :] * 512 / 5) ** 2))); a = (a - a.min()) / np.ptp(a)
    reg('steel', shade(fill(a, (176, 180, 184)), .85 + .25 * a), a, .8 + 0 * a, .3); a = noise(256, 1.4, 72); reg('rust', shade(mix(fill(a, (96, 56, 36)), fill(a, (70, 60, 56)), a), .7 + .6 * a), a, .1 + 0 * a, 1)
    x = np.mgrid[0:256, 0:256][1] / 256; w = np.clip(np.sin(x * 2 * np.pi * 8) * 1.8, -1, 1) * .5 + .5; g = noise(256, 1.8, 73)
    for nm, c in [('corr_red', (150, 48, 38)), ('corr_blue', (40, 76, 124)), ('corr_green', (48, 100, 72)), ('corr_grey', (150, 152, 152)), ('corr_orange', (196, 98, 36))]:
        reg(nm, shade(fill(x, c), (.72 + .32 * w) * (.85 + .3 * g)), w, .25 + 0 * w, 4)
    # --- Holz, Stoff
    wood('wood_floor', (142, 96, 60), 6, seed=81); wood('wood_oak', (150, 104, 62), 3, seed=82, joint=0); wood('wood_dark', (84, 50, 32), 3, seed=83, joint=0, spec=.4); wood('wood_plank', (118, 100, 80), 6, seed=84, spec=.06); wood('laminate', (196, 176, 146), 1, 256, .3, 85, 0)
    # --- innen
    tiles('marble_white', (226, 222, 214), cnt=2, gap=.0012, spec=.85, veins=.28, grout=(170, 166, 158), seed=91); tiles('marble_green', (54, 80, 68), cnt=2, gap=.0012, spec=.85, veins=-.5, grout=(40, 50, 44), seed=92)
    tiles('marble_check', (224, 220, 210), (52, 52, 56), cnt=4, gap=.001, spec=.85, checker=True, veins=.2, seed=93)
    tiles('tile_grey', (158, 158, 156), cnt=4, spec=.45, seed=94); tiles('tile_white', (232, 234, 232), cnt=4, spec=.7, seed=95, grout=(176, 178, 176)); tiles('tile_dark', (70, 72, 76), cnt=4, spec=.45, seed=96, grout=(44, 44, 46))
    a = noise(512, .3, 97); b = noise(512, .8, 98, 8); reg('lino_hosp', shade(fill(a, (184, 198, 196)), .95 + .1 * (a - .5) + .14 * (b - .5)), a, .55 + 0 * a, .2); reg('lino_grey', shade(fill(a, (150, 152, 154)), .95 + .12 * (a - .5) + .2 * (b - .5)), a, .5 + 0 * a, .2)
    for nm, c in [('carpet_blue', (52, 64, 92)), ('carpet_red', (118, 32, 36)), ('carpet_grey', (92, 94, 98))]: a = noise(256, .15, nm); reg(nm, shade(fill(a, c), .75 + .5 * a), a * 2, .02 + 0 * a, 1.5)
    for nm, c in [('plaster_white', (226, 226, 220)), ('plaster_beige', (212, 200, 176)), ('plaster_blue', (150, 170, 190)), ('plaster_green', (166, 192, 180)), ('plaster_grey', (170, 172, 174))]: plain(nm, c, 256, .025, .04, 'p' + nm, .06, .4)
    m, v, _, _ = blocks(512, 2, 2, .006, 0, 99); a = white(512, 100); a = (a > .93) * (1 - m); b = shade(fill(m, (224, 224, 218)), .98 + .04 * v - .3 * a); reg('ceiling_tile', mix(b, fill(m, (240, 240, 238)), m), m * 1.5 - a * .3, .05 + .2 * m, 1)
    # U-Bahn-Fliesen: Metro-Verband weiss
    m, v, _, _ = blocks(512, 8, 4, .003, .5, 101); reg('metro_tile', mix(shade(fill(m, (232, 230, 218)), .93 + .1 * v), fill(m, (150, 146, 136)), m), 1 - m, .85 * (1 - m) + .05, 2)
    m, v, _, _ = blocks(256, 4, 8, .006, 0, 102); reg('metro_band', mix(shade(np.where((v > .5)[..., None], fill(m, (196, 92, 28)), fill(m, (32, 66, 92))), .85 + .3 * v), fill(m, (150, 146, 136)), m), 1 - m, .8 * (1 - m) + .05, 2)
    m, v, _, _ = blocks(256, 8, 8, .008, 0, 103); reg('tactile', mix(shade(fill(m, (222, 178, 48)), .95 + .1 * v), fill(m, (190, 146, 34)), m), 1 - m, .2 + 0 * m, 3)
    # --- Fenster
    fr = {'w': (226, 224, 216), 'k': (38, 38, 40), 'g': (46, 70, 58)}
    for k, c in fr.items():
        window_tex('win_a_' + k, (62, 76, 90), c, seed=111); window_tex('win_b_' + k, (52, 62, 74), c, blind=.45, seed=112); window_tex('win_c_' + k, (72, 84, 92), c, blind=.96, seed=113)
        window_tex('win_l_' + k, None, c, lit=(255, 212, 138), seed=114); window_tex('win_m_' + k, None, c, lit=(255, 190, 110), blind=.5, seed=115)
    window_tex('shop_a', (58, 66, 70), (40, 40, 42), panes=(3, 1), seed=116, n=512); window_tex('shop_l', None, (40, 40, 42), lit=(255, 236, 196), panes=(3, 1), seed=117)
    window_tex('door_wood', (92, 56, 36), (70, 40, 26), panes=(2, 3), seed=118); window_tex('door_glass', (58, 70, 78), (44, 44, 48), panes=(2, 1), seed=119)
    window_tex('win_ind', (84, 98, 100), (50, 54, 52), panes=(4, 4), seed=120); window_tex('win_ind_l', None, (50, 54, 52), lit=(255, 226, 170), panes=(4, 4), seed=121); window_tex('win_cab', (30, 38, 46), (24, 24, 26), panes=(1, 1), seed=122)
    curtain('cw_blue', (82, 100, 116), (150, 156, 160), seed=131); curtain('cw_bronze', (104, 92, 76), (58, 48, 40), seed=132); curtain('cw_green', (84, 106, 100), (196, 200, 198), seed=133); 
    for w, tr in [('brick_red', (206, 196, 176)), ('brick_brown', (196, 184, 160)), ('brick_tan', (214, 206, 188)), ('brick_dark', (190, 180, 160)), ('limestone', (190, 180, 160)), ('brownstone', (150, 112, 90)), ('conc_panel', (120, 118, 112)), ('stucco', (190, 180, 160)), ('granite', (200, 200, 200))]:
        facade_lod('lod_' + w, w, tr)
        facade_night('lodn_' + w, 'lod_' + w, 8, 8, .34)
    tower_facade('twr_lime', 'limestone', (70, 66, 58)); tower_facade('twr_tan', 'brick_tan', (64, 52, 44)); tower_facade('twr_red', 'brick_red', (206, 196, 176))
    for k in ('lime', 'tan', 'red'): facade_night('twrn_' + k, 'twr_' + k, 8, 8, .38, 1024, .46, .58, 2)
    for k in ('blue', 'bronze', 'green'): facade_night('cwn_' + k, 'cw_' + k, 8, 8, .42, 512, .92, .62, 4)
    # --- Glas, Zaun, Emissiv
    n = 64; o = np.ones((n, n)); reg('glass', fill(o, (150, 176, 184)), o * .5, o, .1, o * .22); reg('glass_frost', fill(o, (214, 224, 226)), o * .5, o, .1, o * .8); reg('glass_dark', fill(o, (40, 50, 58)), o * .5, o, .1, o * .62)
    y, x = np.mgrid[0:256, 0:256] / 256 * 8; d = np.minimum(np.abs((x + y) % 1 - .5), np.abs((x - y) % 1 - .5)); reg('chainlink', fill(x, (150, 154, 156)), d, .4 + 0 * d, 1, (d < .09) * 1.0)
    for nm, c in [('em_white', (255, 250, 238)), ('em_warm', (255, 214, 150)), ('em_red', (255, 40, 30)), ('em_green', (40, 255, 120)), ('em_blue', (60, 120, 255)), ('em_amber', (255, 160, 30))]: reg(nm, fill(np.ones((32, 32)), c))
    signs()

def screen(name, kind):
    im = Image.new('RGB', (256, 160), (16, 26, 44)); d = ImageDraw.Draw(im); r = rng(name)
    if kind == 'pc':
        d.rectangle([0, 0, 256, 14], fill=(38, 84, 146)); d.text((6, 1), 'EASTHAVEN CITY NET', font=font(9), fill=(255, 255, 255)); d.rectangle([6, 22, 84, 150], fill=(30, 44, 70)); d.ellipse([28, 30, 62, 64], fill=(150, 160, 176)); d.rectangle([22, 68, 68, 100], fill=(150, 160, 176))
        for i in range(12): d.rectangle([94, 26 + i * 10, 94 + int(r.integers(50, 150)), 30 + i * 10], fill=(120, 164, 214) if i % 4 else (240, 196, 84))
    if kind == 'ekg':
        for j, c in enumerate([(70, 255, 120), (80, 190, 255), (255, 220, 80)]):
            p = [(x, 30 + j * 46 + (-26 if x % 64 in (30, 31, 32) else 12 if x % 64 in (34, 35, 36) else 3 * np.sin(x / 9))) for x in range(0, 200)]; d.line(p, fill=c, width=2); d.text((206, 16 + j * 46), ['78', '98', '16'][j], font=font(24), fill=c)
    if kind == 'xray':
        d.rectangle([0, 0, 256, 160], fill=(6, 10, 16)); [d.arc([70, 14 + i * 14, 186, 50 + i * 14], 190, 350, fill=(150, 176, 196), width=4) for i in range(7)]; d.rectangle([124, 6, 132, 150], fill=(176, 196, 210))
    if kind == 'fids':
        d.rectangle([0, 0, 256, 22], fill=(250, 200, 40)); d.text((8, 3), 'DEPARTURES', font=font(14), fill=(20, 20, 20))
        for i, (t, c, g) in enumerate([('08:15', 'MAINLAND', 'A1'), ('09:40', 'NORTH POINT', 'A2'), ('11:05', 'DESERT STRIP', 'A3'), ('12:30', 'CAPE MARLOW', 'A1'), ('14:10', 'MAINLAND', 'A2'), ('16:55', 'PORT ELLERY', 'A3')]):
            d.text((8, 30 + i * 21), t, font=font(12), fill=(255, 220, 90)); d.text((62, 30 + i * 21), c, font=font(12), fill=(240, 240, 240)); d.text((222, 30 + i * 21), g, font=font(12), fill=(120, 230, 150))
    if kind == 'map':
        for i in range(9): d.line([28 * i + 10, 0, 28 * i + 10, 160], fill=(40, 66, 96)); d.line([0, 18 * i + 8, 256, 18 * i + 8], fill=(40, 66, 96))
        for i in range(9): x, y = r.integers(16, 240), r.integers(12, 150); d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=[(255, 70, 60), (70, 150, 255), (90, 240, 130)][i % 3])
    reg(name, np.asarray(im, float) / 255)

def signs():
    for i, (s, (bg, fg)) in enumerate(zip(SHOPS, SHOPC)): sign(f'shop_{i:02d}', s, bg, fg, (512, 64), border=fg)
    for i, (a, b) in enumerate([((168, 34, 34), (238, 232, 220)), ((30, 84, 60), (238, 232, 220)), ((34, 62, 112), (238, 232, 220)), ((44, 44, 48), (44, 44, 48))]):
        x = np.mgrid[0:128, 0:128][1]; m = ((x // 16) % 2).astype(float); reg(f'awning_{i}', shade(mix(fill(m, a), fill(m, b), m), .94 + .12 * noise(128, 1.4, 300 + i)), noise(128, .3, 310), .04 + 0 * m, .5)
    navy, gold, wh = (22, 38, 74), (226, 190, 90), (250, 250, 250)
    sign('sg_police_hq', ['EASTHAVEN POLICE', 'HEADQUARTERS'], navy, wh, (1024, 256), emblem=em_star); sign('sg_police_12', ['POLICE', '12TH PRECINCT'], navy, wh, (1024, 256), emblem=em_star)
    sign('sg_police', 'POLICE', navy, wh, (512, 128)); sign('sg_hosp1', ['EASTHAVEN GENERAL', 'HOSPITAL'], (246, 248, 248), (24, 70, 120), (1024, 256), emblem=em_cross); sign('sg_hosp2', ['ST. BRIGID', 'MEDICAL CENTER'], (246, 248, 248), (20, 104, 92), (1024, 256), emblem=lambda d, x, y, r: em_cross(d, x, y, r, (20, 124, 104)))
    sign('sg_er', 'EMERGENCY', (196, 28, 34), wh, (512, 128)); sign('sg_court', 'EASTHAVEN  SUPREME  COURT', (206, 196, 174), (70, 60, 46), (2048, 128), 'serif'); sign('sg_doj', ['DEPARTMENT', 'OF JUSTICE'], (30, 36, 52), gold, (1024, 256), 'serif', emblem=em_scales)
    sign('sg_justice', 'EQUAL JUSTICE FOR ALL', (58, 38, 26), gold, (1024, 128), 'serif'); sign('sg_airport', 'EASTHAVEN INTERNATIONAL AIRPORT', (30, 44, 66), wh, (2048, 128), emblem=em_plane)
    for k, t in [('jsq', 'JUSTICE SQUARE'), ('park', 'LINDEN PARK'), ('brg', 'ST. BRIGID SQUARE'), ('air', 'AIRPORT')]: sign('sg_st_' + k, t, (24, 28, 34), wh, (1024, 128), emblem=em_metro)
    sign('sg_metro', 'METRO', (238, 122, 34), wh, (512, 128)); sign('sg_dir', 'M1  EASTHAVEN LOOP', (24, 28, 34), (255, 196, 60), (512, 64)); sign('sg_exit', 'EXIT', (20, 120, 60), wh, (256, 96)); sign('sg_tickets', 'TICKETS', (24, 60, 110), wh, (256, 64))
    for k, t in [('recep', 'RECEPTION'), ('cells', 'HOLDING CELLS'), ('intr', 'INTERVIEW ROOM'), ('armory', 'ARMORY'), ('lockers', 'LOCKER ROOM'), ('evid', 'EVIDENCE'), ('chief', 'CHIEF OF POLICE'), ('brief', 'BRIEFING ROOM'), ('office', 'OFFICES'), ('garage', 'STAFF ONLY'),
                 ('surg', 'SURGERY'), ('ward', 'WARD'), ('icu', 'INTENSIVE CARE'), ('radio', 'RADIOLOGY'), ('lab', 'LABORATORY'), ('pharm', 'PHARMACY'), ('morgue', 'MORGUE'), ('exam', 'EXAMINATION'), ('triage', 'TRIAGE'), ('waiting', 'WAITING AREA'),
                 ('ctrm', 'COURTROOM 1'), ('judge', "JUDGE'S CHAMBERS"), ('jury', 'JURY ROOM'), ('dojd', 'DEPT. OF JUSTICE'), ('ag', 'ATTORNEY GENERAL'), ('records', 'RECORDS'), ('gates', 'GATES A1 - A3'), ('checkin', 'CHECK-IN'), ('security', 'SECURITY'), ('baggage', 'BAGGAGE CLAIM')]:
        sign('rm_' + k, t, (40, 46, 56), wh, (512, 96))
    sign('sg_seal', '', (58, 38, 26), gold, (256, 256), emblem=None)
    im = Image.new('RGB', (256, 256), (58, 38, 26)); em_scales(ImageDraw.Draw(im), 128, 128, 108); reg('sg_seal', np.asarray(im, float) / 255)
    im = Image.new('RGB', (256, 256), navy); em_star(ImageDraw.Draw(im), 128, 128, 112); reg('sg_badge', np.asarray(im, float) / 255)
    im = Image.new('RGB', (256, 160), (24, 52, 96)); d = ImageDraw.Draw(im); d.rectangle([0, 100, 256, 160], fill=(238, 122, 34)); d.rectangle([0, 94, 256, 104], fill=wh); d.polygon([(100, 90), (128, 26), (156, 90)], fill=wh); reg('flag_city', np.asarray(im, float) / 255)
    im = Image.new('RGB', (256, 192), (150, 112, 74)); d = ImageDraw.Draw(im); r = rng('nb')
    for i in range(12): x, y = 10 + (i % 4) * 62, 10 + (i // 4) * 60; d.rectangle([x, y, x + 44, y + 48], fill=[(250, 250, 244), (252, 240, 170), (206, 226, 244), (246, 210, 210)][int(r.integers(4))]); [d.line([x + 5, y + 8 + j * 7, x + 36, y + 8 + j * 7], fill=(110, 110, 110)) for j in range(5)]
    reg('noticeboard', np.asarray(im, float) / 255)
    im = Image.new('RGB', (256, 160), (244, 246, 246)); d = ImageDraw.Draw(im); [d.line([20, 20 + i * 18, int(r.integers(90, 230)), 20 + i * 18], fill=[(30, 60, 150), (170, 30, 30), (30, 30, 30)][i % 3], width=3) for i in range(7)]; reg('whiteboard', np.asarray(im, float) / 255)
    im = Image.new('RGB', (128, 256), (180, 26, 32)); d = ImageDraw.Draw(im); d.rectangle([14, 20, 92, 180], fill=(30, 36, 44)); [d.rectangle([20 + (i % 4) * 18, 28 + (i // 4) * 30, 32 + (i % 4) * 18, 50 + (i // 4) * 30], fill=[(240, 190, 40), (60, 160, 90), (230, 230, 230), (220, 90, 40), (60, 110, 200)][i % 5]) for i in range(20)]; d.rectangle([98, 60, 118, 110], fill=(210, 210, 210)); d.text((14, 200), 'SNACKS', font=font(20), fill=wh); reg('vending', np.asarray(im, float) / 255)
    im = Image.new('RGB', (128, 128), (128, 100, 78)); d = ImageDraw.Draw(im)
    for i in range(4): [d.rectangle([4 + j * 8, 4 + i * 31, 10 + j * 8, 29 + i * 31], fill=[(128, 34, 34), (34, 60, 104), (40, 88, 60), (190, 170, 130), (60, 50, 60)][int(r.integers(5))]) for j in range(15)]; d.rectangle([0, 29 + i * 31, 128, 33 + i * 31], fill=(76, 48, 32))
    reg('books', np.asarray(im, float) / 255)
    for k in ('pc', 'ekg', 'xray', 'fids', 'map'): screen('scr_' + k, k)

# ---------- Ausgabe ----------
def mips(a):
    out = [a]
    while min(a.shape[:2]) > 4:
        a = (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4; out.append(a)
    return out
def write_dds(path, a, fmt):
    ms = mips(a.astype(np.float32)); H, W = a.shape[:2]; data = b''
    for m in ms:
        u = np.clip(m * 255 + .5, 0, 255).astype(np.uint8); h, w = u.shape[:2]
        if u.shape[2] == 3: u = np.dstack([u, np.full((h, w), 255, np.uint8)])
        u = np.ascontiguousarray(u)
        data += etcpak.compress_bc3(u.tobytes(), w, h) if fmt == 'DXT5' else etcpak.compress_bc1(u.tobytes(), w, h)
    top = max(1, W // 4) * max(1, H // 4) * (16 if fmt == 'DXT5' else 8)
    hd = struct.pack('<4s7I44x', b'DDS ', 124, 0xA1007, H, W, top, 0, len(ms)) + struct.pack('<2I4s5I', 32, 4, fmt.encode(), 0, 0, 0, 0, 0) + struct.pack('<4I4x', 0x401008, 0, 0, 0)
    open(path, 'wb').write(hd + data); return len(ms)
def normal_map(h, k):
    n = h.shape[0]; s = k * n / 512 * 1.6
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s
    v = np.dstack([-dx, dy, np.ones_like(h)]); v /= np.linalg.norm(v, axis=2, keepdims=True); return v * .5 + .5

def export(outdir):
    os.makedirs(outdir, exist_ok=True); info = {}
    def one(it):
        nm, t = it; a = t['rgb']
        if t['a'] is not None: a = np.dstack([a, t['a']])
        def put(n, x, f):
            m = write_dds(f'{outdir}/{n}.dds', x, f); info[n] = (x.shape[1], x.shape[0], m, f)
            Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8)).save(f'{outdir}/{n}.png')
        put('eh_' + nm, a, 'DXT5' if a.shape[2] == 4 else 'DXT1')
        if t['h'] is not None: put('eh_' + nm + '_n', normal_map(np.asarray(t['h'], float), t['k']), 'DXT5')
        if t['s'] is not None: s = np.clip(np.asarray(t['s'], float), 0, 1); s = (s[::2, ::2] + s[1::2, ::2] + s[::2, 1::2] + s[1::2, 1::2]) / 4 if min(s.shape) >= 64 else s; put('eh_' + nm + '_s', np.repeat(s[..., None], 3, 2), 'DXT1')     # Glanzkarte in halber Aufloesung
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(4) as ex: list(ex.map(one, T.items()))
    n = 16; f = np.dstack([np.full((n, n), .5), np.full((n, n), .5), np.ones((n, n))]); info['eh_flat_n'] = (n, n, write_dds(f'{outdir}/eh_flat_n.dds', f, 'DXT5'), 'DXT5'); Image.fromarray((f * 255).astype(np.uint8)).save(f'{outdir}/eh_flat_n.png')
    import json; json.dump(info, open(f'{outdir}/info.json', 'w')); return info

if __name__ == '__main__':
    import sys, time; t = time.time(); build_all(); i = export(sys.argv[1]); print(len(T), 'Materialtexturen,', len(i), 'Dateien', round(time.time() - t, 1), 's')
