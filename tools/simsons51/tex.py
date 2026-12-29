"""Alle Texturen des Modells werden hier gezeichnet und als DDS mit Mip-Kette geschrieben.  python tex.py ausgabeordner"""
import io
import math
import os
import struct
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
HEAVY = "/usr/share/fonts/opentype/inter/Inter-Black.otf"
BOLD = "/usr/share/fonts/opentype/inter/Inter-Bold.otf"
MED = "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf"
rng = np.random.default_rng(51)
N = "simsons51_"

# --------------------------------------------------------------- DDS mit Mips


def dds(img, path, fmt="DXT1"):
    img = img.convert("RGBA")
    w, h = img.size
    data, n, hdr = [], 0, None
    a = np.asarray(img, np.float32)
    while True:
        b = io.BytesIO()
        Image.fromarray(np.clip(a + .5, 0, 255).astype(np.uint8), "RGBA").save(b, "DDS", pixel_format=fmt)
        r = b.getvalue()
        hdr = hdr or bytearray(r[:128])
        data.append(r[128:])
        n += 1
        hh, ww = a.shape[:2]
        if min(hh, ww) <= 4:
            break
        a = a.reshape(hh//2, 2, ww//2, 2, 4).mean((1, 3))
    fl = struct.unpack_from("<I", hdr, 8)[0] | 0x20000 | 0x80000
    struct.pack_into("<I", hdr, 8, fl)
    struct.pack_into("<I", hdr, 20, len(data[0]))
    struct.pack_into("<I", hdr, 28, n)
    struct.pack_into("<I", hdr, 108, 0x401008)
    open(path, "wb").write(bytes(hdr) + b"".join(data))
    return w, h, n


def noise(w, h, s, amp):
    """kachelbares Rauschen der Koernung s."""
    a = rng.normal(size=(h, w))
    f = np.fft.fft2(a)
    fy, fx = np.meshgrid(np.fft.fftfreq(h), np.fft.fftfreq(w), indexing="ij")
    a = np.fft.ifft2(f*np.exp(-(fx**2 + fy**2)*(s*math.pi)**2*2)).real
    return a/a.std()*amp


def normal(hm, k):
    dx = (np.roll(hm, -1, 1) - np.roll(hm, 1, 1))*k
    dy = (np.roll(hm, -1, 0) - np.roll(hm, 1, 0))*k
    n = np.stack([-dx, dy, np.ones_like(hm)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return rgb(n[..., 0]*127.5 + 127.5, n[..., 1]*127.5 + 127.5, n[..., 2]*127.5 + 127.5)


def rgb(*c):
    c = [np.broadcast_to(np.asarray(q, float), np.broadcast_shapes(*[np.shape(x) for x in c])) for q in c]
    return Image.fromarray(np.clip(np.stack(c, -1), 0, 255).astype(np.uint8))


# --------------------------------------------------------------- Palette fuer glatte Teile (4x4 Zellen)
#            Zelle  Diffus             Glanz (Staerke, Schaerfe, Fresnel)
PALETTE = {"chrome": (0, (92, 96, 100), (244, 244, 244)), "exhaust": (0,), "steel": (1, (142, 142, 140), (120, 140, 80)),
           "black": (2, (9, 9, 10), (120, 215, 62)), "darkalu": (3, (34, 34, 36), (92, 125, 52)), "reflector": (4, (170, 172, 175), (240, 240, 240)),
           "reflector_red": (5, (125, 8, 6), (150, 205, 60)), "plate_white": (6, (222, 221, 214), (60, 125, 35)), "hose": (7, (128, 82, 18), (90, 180, 40)),
           "redplug": (10, (176, 14, 12), (110, 190, 60)), "brass": (11, (168, 128, 58), (150, 170, 110)), "cast": (13, (72, 72, 71), (70, 60, 60)), "cap": (12, (150, 152, 154), (186, 178, 150)), "mirror": (8, (34, 38, 42), (255, 255, 255)), "skin": (9, (190, 140, 110), (30, 60, 20))}


def palette(out):
    d = np.zeros((128, 128, 3))
    s = np.zeros((128, 128, 3))
    for k, v in PALETTE.items():
        if len(v) < 3:
            continue
        i, c, sp = v
        y, x = i//4*32, i % 4*32
        g = noise(32, 32, 3, 1.6)[..., None] if k != "black" else 0
        d[y:y+32, x:x+32] = np.array(c) + g
        s[y:y+32, x:x+32] = np.array(sp) + (g*2 if k in ("steel", "darkalu") else 0)
    save(out, "detail", rgb(*[d[..., i] for i in range(3)]), "DXT1")
    save(out, "detail_s", rgb(*[s[..., i] for i in range(3)]), "DXT1")


TEXTURES = {}


def save(out, name, img, fmt):
    img.save(f"{out}/{N}{name}.png")
    w, h, n = dds(img, f"{out}/{N}{name}.dds", fmt)
    TEXTURES[N + name] = (w, h, n, fmt)


# --------------------------------------------------------------- Kachel-Materialien
def tiles(out):
    h = noise(256, 256, 1.3, 1) + noise(256, 256, 5, .6)
    save(out, "alu", rgb(*[162 + c + h*3.0 for c in (0, 0, -2)]), "DXT1")
    save(out, "alu_s", rgb(98 + h*7, 118 + h*6, 62 + h*3), "DXT1")
    save(out, "alu_n", normal(h, .055), "DXT1")
    h = noise(256, 256, 1.0, 1)
    save(out, "rubber", rgb(*[21 + h*1.6]*3), "DXT1")
    save(out, "rubber_s", rgb(34 + h*5, 82 + h*4, 22 + h*2), "DXT1")
    save(out, "rubber_n", normal(h, .09), "DXT1")
    save(out, "flat_n", rgb(np.full((8, 8), 128), np.full((8, 8), 128), np.full((8, 8), 255)), "DXT1")
    save(out, "rim_s", rgb(np.full((8, 8), 165), np.full((8, 8), 175), np.full((8, 8), 120)), "DXT1")
    # Kunstleder: Voronoi-Narbung
    n = 256
    p = rng.random((900, 2))*n
    yy, xx = np.mgrid[0:n, 0:n]
    d1 = np.full((n, n), 1e9)
    d2 = d1.copy()
    for q in p:
        dx = np.abs(xx - q[0])
        dy = np.abs(yy - q[1])
        d = np.hypot(np.minimum(dx, n-dx), np.minimum(dy, n-dy))
        m = d < d1
        d2 = np.where(m, d1, np.minimum(d2, d))
        d1 = np.where(m, d, d1)
    h = np.clip((d2 - d1)/3.5, 0, 1)
    save(out, "seat", rgb(*[196 + 40*h + noise(n, n, 8, 3)]*3), "DXT1")
    g = Image.new("RGBA", (8, 8), (206, 214, 220, 26))
    save(out, "glass", g, "DXT5")
    save(out, "seat_s", rgb(24 + 26*h, 70 + 34*h, 14 + 14*h), "DXT1")
    save(out, "seat_n", normal(h, .40), "DXT1")
    # Carbon 2x2-Koeper
    yy, xx = np.mgrid[0:64, 0:64]
    w = ((xx//8 + yy//8) % 4 < 2).astype(float)
    t = np.where(w > 0, np.sin((xx % 8 + .5)/8*math.pi), np.sin((yy % 8 + .5)/8*math.pi))
    save(out, "carbon", rgb(*[14 + 24*w*t + 10*(1-w)*t]*3), "DXT1")
    save(out, "carbon_s", rgb(60 + 60*w*t + 25*(1-w)*t, 190 + 0*t, 40 + 0*t), "DXT1")


def tyre(out):
    """u: 1/12 Umfang, v: Wulst - Flanke - Laufflaeche - Flanke - Wulst"""
    W, H = 1024, 1024
    k = 2
    im = Image.new("L", (W*k, H*k), 128)
    d = ImageDraw.Draw(im)
    t0, t1 = .285*H*k, .715*H*k
    d.rectangle([0, t0, W*k, t1], fill=205)
    n = 6
    for i in range(-1, n+1):           # Zickzack-Laengsrillen + Querlamellen
        x = i*W*k/n
        s = W*k/n
        for v in (.36, .455, .545, .64):
            y = v*H*k
            a = 18*k*(1 if v < .5 else -1)
            d.line([(x, y-a), (x+s/2, y+a), (x+s, y-a)], fill=70, width=18*k)
        d.line([(x+s*.25, t0), (x+s*.42, .36*H*k)], fill=80, width=12*k)
        d.line([(x+s*.75, t1), (x+s*.58, .64*H*k)], fill=80, width=12*k)
        d.line([(x+s*.05, .455*H*k), (x+s*.30, .545*H*k)], fill=95, width=8*k)
        d.line([(x+s*.55, .37*H*k), (x+s*.68, .44*H*k)], fill=95, width=8*k)
        d.line([(x+s*.55, .63*H*k), (x+s*.68, .56*H*k)], fill=95, width=8*k)
    for v in (.055, .075, .945, .925, .262, .738):
        d.line([(0, v*H*k), (W*k, v*H*k)], fill=175, width=6*k)
    f = ImageFont.truetype(FONT, 68*k)
    for v, txt, r in ((.165, "2 3/4 - 16   M/C", 180), (.835, "2 3/4 - 16   M/C", 0)):
        q = Image.new("L", (W*k, 96*k), 0)
        dd = ImageDraw.Draw(q)
        l = dd.textlength(txt, f)
        dd.text((W*k/2 - l/2, 8*k), txt, 255, f)
        q = q.rotate(r)
        im.paste(195, (0, int(v*H*k - 48*k)), q)
    im = im.filter(ImageFilter.GaussianBlur(2.2*k)).resize((W, H), Image.LANCZOS)
    hm = np.asarray(im, float)/255
    ns = noise(W, H, 1.6, 1)
    wear = np.clip((np.abs(np.linspace(0, 1, H) - .5)[:, None] < .19)*1.0, 0, 1)
    base = 19 + 8*hm + 6*wear*(hm > .7) + ns*1.0
    save(out, "tyre", rgb(base, base, base*.985), "DXT1")
    save(out, "tyre_s", rgb(16 + 14*hm, 48 + 18*hm, 8 + 0*hm), "DXT1")
    save(out, "tyre_n", normal(hm*3.2 + ns*.02, 1.0), "DXT1")


# --------------------------------------------------------------- Leuchten, Instrumente
def lights(out):
    """Vier Felder: Ruecklicht, Blinker, Scheinwerferglas (durchsichtig), LED."""
    n = 1024
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    h = n//2
    X, Y = ((xx % h) - h/2 + .5)/(h/2*.94), ((yy % h) - h/2 + .5)/(h/2*.94)      # -1..1 im Glas, y nach unten
    r = np.hypot(X, Y)
    a = lambda c: np.array(c, float)
    alpha = np.full((n, n), 255.0)
    # Ruecklicht: Ringe um beide Lampen, dazwischen Rueckstrahler mit Wabenmuster
    k = np.minimum(np.hypot(X, Y + .60), np.hypot(X, Y - .60))
    ring = .5 + .5*np.cos(k*2*math.pi/.085)
    red = a((150, 7, 6))*(.55 + .55*ring**1.5)[..., None] + a((90, 14, 8))*np.exp(-(k/.16)**2)[..., None]
    q, w = X/.052, Y/.045
    row = np.floor(w)
    u = q + .5*(row % 2)
    hexa = np.clip(1.25 - 1.7*np.hypot(u - np.floor(u) - .5, w - row - .5), 0, 1)
    band = (np.abs(Y) < .27) & (np.abs(X) < .90)
    red = np.where(band[..., None], a((196, 12, 9))*(.55 + .75*hexa)[..., None], red)
    red = np.where(((np.abs(np.abs(Y) - .285) < .022) & (np.abs(X) < .93))[..., None], a((70, 4, 4)), red)
    red *= np.where(r > .955, .6, 1)[..., None]
    # Blinker: konzentrische Ringe
    ring = .5 + .5*np.cos(r*2*math.pi/.105)
    amb = a((232, 98, 5))*(.66 + .40*ring)[..., None] + a((30, 50, 20))*np.exp(-(r/.22)**2)[..., None]
    # Scheinwerfer: Riffelglas mit Mittelfeld
    rib = .5 + .5*np.cos(X*2*math.pi/.052)
    fan = .5 + .5*np.cos((X + .12*np.sign(X)*Y)*2*math.pi/.12)
    v = np.where((np.abs(X) < .46) & (np.abs(Y) < .30), .72 + .26*rib, .80 + .16*fan)
    v = np.where(np.abs(np.abs(Y) - .30) < .012, .62, v)
    lens = a((212, 218, 222))*v[..., None]
    la = 118 + 90*(1 - v) + 70*(r > .93)
    led = a((40, 42, 46))*np.ones((n, n, 1))
    led = np.where((np.abs(r - .86) < .055)[..., None], 246, led)
    for i in range(7):
        cx, cy = (0, 0) if i == 0 else (.50*math.cos(i*math.pi/3), .50*math.sin(i*math.pi/3))
        rr = np.hypot(X - cx, Y - cy)
        led = np.where((rr < .225)[..., None], a((150, 158, 168))*(.75 + .25*np.cos(rr*70))[..., None], led)
        led = np.where((rr < .115)[..., None], a((250, 252, 255)), led)
    L, U = xx < h, yy < h
    img = np.zeros((n, n, 3))
    for m, c in ((L & U, red), (~L & U, amb), (L & ~U, lens), (~L & ~U, led)):
        img = np.where(m[..., None], c, img)
    alpha = np.where(L & ~U, la, alpha)
    im = np.concatenate([img, alpha[..., None]], -1).clip(0, 255).astype(np.uint8)
    save(out, "lights", Image.fromarray(im, "RGBA"), "DXT5")


# Zeigerstellung in Grad, 0 = oben, im Uhrzeigersinn
SPEEDO = [(0, -135), (100, 135)]
REV = [(0, -150), (1, -141), (2, -122), (3, -103), (4, -68), (5, -32), (6, 5), (7, 42), (8, 79), (9, 116)]


def dial_faces(k=4, n=512):
    """Zifferblaetter ohne Zeiger, Tacho links, Drehzahlmesser rechts (nach Fotos der Originalinstrumente)."""
    im = Image.new("RGB", (2*n*k, n*k), (9, 9, 10))
    d = ImageDraw.Draw(im)
    C, W_ = n*k/2, (240, 240, 234)
    R = C*.93

    def P(g, a, r):
        t = math.radians(a)
        return g*n*k + C + math.sin(t)*r*R, C - math.cos(t)*r*R

    def txt(g, s, a, r, size, c=W_, font=MED):
        f = ImageFont.truetype(font, int(size*k))
        x, y = P(g, a, r)
        d.text((x, y), s, c, f, anchor="mm")

    def bar(g, a, r0, r1, w, c=W_):
        d.line([P(g, a, r0), P(g, a, r1)], fill=c, width=int(w*k))

    sp = lambda v: float(np.interp(v, *zip(*SPEEDO)))
    rv = lambda v: float(np.interp(v, *zip(*REV)))
    for v in range(0, 101, 10):
        bar(0, sp(v), .70, .84, 11 if v % 20 == 0 else 9)
        if v % 20 == 0 and v:
            txt(0, str(v), sp(v), .53 if v in (40, 60) else .52, 46)
    for v in range(5, 100, 10):
        bar(0, sp(v), .78, .84, 4)
    # Drehzahlmesser: gruener Nutzbereich, roter Bereich, Skala x1000
    box = lambda g, r: [g*n*k + C - r*R, C - r*R, g*n*k + C + r*R, C + r*R]
    d.arc(box(1, .485), rv(4) - 90, rv(7.3) - 90, fill=(20, 112, 62), width=int(20*k))
    d.arc(box(1, .485), rv(7.3) - 90, rv(9) - 90, fill=(190, 26, 20), width=int(20*k))
    for i in range(2, 19):
        v = i/2
        bar(1, rv(v), .62 if i % 2 == 0 else .66, .76, 9 if i % 2 == 0 else 7, (206, 34, 24) if v >= 8 else W_)
    for v in range(1, 10):
        txt(1, str(v), rv(v), .885, 40)
    # Hersteller- und Einheitenaufdruck
    txt(0, "km/h", 180, .80, 24)
    txt(1, "U/min", 180, .56, 24)
    txt(1, "x 1000", 180, .70, 24)
    x, y = P(1, 0, .22)
    q = 15*k
    d.line([(x - 2.2*q, y + q), (x - q, y - .5*q), (x - .3*q, y + .4*q), (x + .5*q, y - q), (x + 2.2*q, y + q), (x - 2.2*q, y + q)], fill=(170, 170, 166), width=2*k)
    # Zaehlwerkfenster
    x, y = P(0, 180, .56)
    d.text((x + 74*k, y), "km", W_, ImageFont.truetype(MED, 15*k), anchor="mm")
    d.rectangle([x - 62*k, y - 18*k, x + 62*k, y + 18*k], fill=(2, 2, 2), outline=(70, 70, 70), width=2*k)
    return im.resize((2*n, n), Image.LANCZOS)


def dials(out, html=None):
    """Zifferblatt-Textur mit Zeigern in Ruhelage; html = Ordner fuer die bewegte Anzeige im Spiel."""
    n = 512
    im = dial_faces()
    if html:
        os.makedirs(html, exist_ok=True)
        im.save(f"{html}/dials.png")
    k = 3
    im = im.resize((2*n*k, n*k), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(MED, 27*k)
    C, R = n*k/2, n*k/2*.93
    for i, c in enumerate("05100"):
        d.text((C + (i - 2)*24*k, C + .56*R), c, (238, 238, 232), f, anchor="mm")
    for g, a in ((0, SPEEDO[0][1]), (1, REV[0][1])):
        t = math.radians(a)
        ox = g*n*k + C
        u, v = (math.sin(t), -math.cos(t)), (math.cos(t), math.sin(t))
        q = lambda l, w: (ox + u[0]*l*R + v[0]*w*k, C + u[1]*l*R + v[1]*w*k)
        d.polygon([q(-.12, -6), q(.60, -5), q(.72, 0), q(.60, 5), q(-.12, 6)], fill=(244, 244, 240))
        d.ellipse([ox - 40*k, C - 40*k, ox + 40*k, C + 40*k], fill=(238, 238, 234))
        d.ellipse([ox - 9*k, C - 9*k, ox + 9*k, C + 9*k], fill=(196, 196, 192))
    save(out, "dials", im.resize((2*n, n), Image.LANCZOS), "DXT1")


# --------------------------------------------------------------- Schriftzuege
def grow(mask, r):
    """Maske rund um r Pixel aufweiten."""
    a = np.pad(np.asarray(mask, np.float32)/255, r + 2)
    fy, fx = np.meshgrid(np.fft.fftfreq(a.shape[0])*a.shape[0], np.fft.rfftfreq(a.shape[1])*a.shape[1], indexing="ij")
    y, x = np.ogrid[-(a.shape[0]//2):a.shape[0] - a.shape[0]//2, -(a.shape[1]//2):a.shape[1] - a.shape[1]//2]
    disc = np.fft.ifftshift((np.hypot(x, y) <= r).astype(np.float32))
    c = np.fft.irfft2(np.fft.rfft2(a)*np.fft.rfft2(disc), a.shape)
    return Image.fromarray(((c > .5)*255).astype(np.uint8)[2:-2, 2:-2])


def wordmark(w, fill=(196, 203, 208), edge=(14, 15, 17), shadow=(14, 15, 17), outline=(250, 250, 248)):
    """Schriftzug 'simson' (RGBA, Breite w): schwere Buchstaben mit Schlagschatten und heller Umrandung wie am Original."""
    H = 300
    f = ImageFont.truetype(HEAVY, H)
    st = 9
    glyphs, x = [], 40.0
    for c in "s\u0131mson":
        glyphs.append((c, x))
        x += f.getlength(c) - .012*H
    L = Image.new("L", (int(x + 90), int(H*1.05)), 0)
    d = ImageDraw.Draw(L)
    for c, q in glyphs:
        d.text((q, 0), c, 255, f, stroke_width=st, stroke_fill=255)
    L = L.crop(L.getbbox())
    L = L.resize((int(L.width*.80), L.height), Image.LANCZOS)
    sep = Image.new("L", (L.width + 30, L.height + 30), 0)
    sep.paste(L, (0, 0))
    sh = np.zeros((sep.height, sep.width), np.uint8)
    if shadow:
        a = np.asarray(sep)
        for i in range(0, 23):
            b = np.roll(np.roll(a, i, 1), i, 0)
            sh = np.maximum(sh, b)
    else:
        sh = np.asarray(sep)
    ro, ri = 13, 4
    inner = grow(Image.fromarray(sh), ri)
    out = grow(inner, ro)
    im = Image.new("RGBA", out.size, (0, 0, 0, 0))
    im.paste(outline if shadow else edge, (0, 0), out)
    if shadow:
        im.paste(edge, (ro, ro), inner)
    im.paste(fill, (ro + ri, ro + ri), sep)
    im = im.crop(im.getbbox())
    return im.resize((max(1, int(w)), max(1, int(im.height*w/im.width))), Image.LANCZOS)


def badge(w, letter="B", fg=(250, 250, 248), dark=(13, 13, 14), red=None):
    """S51-Emblem fuer den Seitendeckel (RGBA, Breite w), nachgezeichnet nach Originalaufkleber."""
    k = 12
    M = 10
    im = Image.new("L", (int((100 + 2*M)*k), int((116 + 2*M)*k)), 0)
    d = ImageDraw.Draw(im)
    q = lambda *p: [((x + M)*k, (y + M)*k) for x, y in p]

    def poly(dr, pts, wd, c):
        for a, b in zip(pts, pts[1:]):
            (x0, y0), (x1, y1) = q(a, b)
            e = wd*k/2
            dr.rectangle([min(x0, x1) - e, min(y0, y1) - e, max(x0, x1) + e, max(y0, y1) + e], fill=c)
    s1 = [(54, 51), (14, 51), (14, 87), (36, 87), (36, 96), (6, 96)]
    s2 = [(54, 61), (25, 61), (25, 77), (47, 77), (47, 107), (6, 107)]
    for s in (s1, s2):
        poly(d, s, 13, 255)
    d.rectangle([*q((3, 37))[0], *q((97, 45))[0]], fill=255)                       # Steg
    d.rectangle([*q((58, 1))[0], *q((97, 45))[0]], fill=255)                       # Feld des Kennbuchstabens
    d.polygon(q((50, 40), (95, 40), (95, 62), (89, 69), (50, 69)), fill=255)       # Feld der 51
    base = im
    out = grow(base, int(3.4*k))
    r = Image.new("RGBA", out.size, (0, 0, 0, 0))
    r.paste(fg, (0, 0), out)
    o = int(3.4*k)
    inner = Image.new("RGBA", base.size, dark)
    e = ImageDraw.Draw(inner)
    for s in (s1, s2):
        poly(e, s, 4.6, fg)
    poly(e, [(10, 40.5), (97, 40.5)], 4.0, fg)
    e.text(q((74, 55.5))[0], "51", fg, ImageFont.truetype(HEAVY, 25*k), anchor="mm")
    e.text(q((77.5, 20))[0], letter, red or (206, 210, 212), ImageFont.truetype(HEAVY, 40*k), anchor="mm")
    r.paste(inner, (o, o), base)
    # leichte Schraege des Originals
    r = r.resize((int(r.width*1.14), r.height), Image.LANCZOS)
    sx, sy = .17, .13
    W_, H_ = r.size
    r = r.transform((int(W_ + sx*H_), int(H_ + sy*W_)), Image.AFFINE, (1, sx, -sx*H_, sy, 1, -sy*W_), Image.BICUBIC)
    r = r.crop(r.getbbox())
    return r.resize((max(1, int(w)), max(1, int(r.height*w/r.width))), Image.LANCZOS)


# --------------------------------------------------------------- Lackierungen
T = 1024
# Regionen im Atlas (x0, y0, x1, y1) und reale Ausdehnung (xr0, xr1, h0, h1) in m
TANK = dict(L=(0, 0, 1024, 358), R=(0, 358, 1024, 716), box=(.470, .934, .575, .820))
COVER = dict(L=(0, 716, 512, 1024), R=(512, 716, 1024, 1024), box=(.292, .620, .350, .620))
PX = 2200


class Side:
    """Isotrope Zeichenflaeche fuer eine Seite; Koordinaten in Metern (xr, h)."""

    def __init__(self, reg, s):
        self.reg, self.s = reg, s
        x0, x1, h0, h1 = reg["box"]
        self.im = Image.new("RGBA", (int((x1-x0)*PX), int((h1-h0)*PX)), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def p(self, xr, h):
        x0, x1, h0, h1 = self.reg["box"]
        u = (x1 - xr) if self.s == "L" else (xr - x0)
        return u*PX, (h1 - h)*PX

    def poly(self, pts, c):
        self.d.polygon([self.p(*q) for q in pts], fill=c)

    def line(self, pts, c, w):
        self.d.line([self.p(*q) for q in pts], fill=c, width=max(1, int(w*PX)), joint="curve")

    def disc(self, xr, h, r, c):
        x, y = self.p(xr, h)
        self.d.ellipse([x-r*PX, y-r*PX, x+r*PX, y+r*PX], fill=c)

    def stamp(self, im, xr, h, rot=0):
        if rot:
            im = im.rotate(rot if self.s == "R" else -rot, expand=True, resample=Image.BICUBIC)
        x, y = self.p(xr, h)
        self.im.alpha_composite(im, (max(0, int(x - im.width/2)), max(0, int(y - im.height/2))))

    def text(self, s, xr, h, size, c, rot=0, edge=None):
        f = ImageFont.truetype(FONT, int(size*PX))
        w = int(ImageDraw.Draw(self.im).textlength(s, f)) + 24
        q = Image.new("RGBA", (w, int(size*PX*1.35)), (0, 0, 0, 0))
        ImageDraw.Draw(q).text((12, 0), s, c, f, stroke_width=8 if edge else 0, stroke_fill=edge)
        self.stamp(q, xr, h, rot)


WHITE, BLACK, RED = (250, 250, 248, 255), (12, 12, 13, 255), (200, 20, 16, 255)


def liv(i, tank, cover, s):
    f, b = (1, -1)
    wm = lambda w, **k: wordmark(int(w*PX), **k)
    bd = lambda w, l="B", **k: badge(int(w*PX), l, **k)
    KL = dict(fill=(16, 16, 16), edge=(240, 240, 236), shadow=None)
    if i == 1:        # S51 B Original
        tank.stamp(wm(.222), .690, .715, 3)
        cover.stamp(bd(.108), .398, .462)
    elif i == 2:      # S51 Enduro
        tank.stamp(wm(.232), .692, .712, 3)
        cover.stamp(bd(.108, "E"), .398, .462)
    elif i == 3:      # S51 Comfort: schwarzer Schriftzug, Zierlinien
        for w, c in ((.007, BLACK), (.0025, (214, 170, 70, 255))):
            tank.line([(.925, .752), (.860, .708), (.640, .672), (.500, .690)], c, w)
        tank.stamp(wm(.190, **KL), .710, .738, 2)
        cover.stamp(bd(.104, "C"), .400, .455)
        cover.line([(.590, .592), (.330, .592)], (214, 170, 70, 255), .003)
    elif i == 4:      # Rallye-Streifen
        tank.poly([(.940, .800), (.940, .770), (.470, .640), (.470, .690)], WHITE)
        tank.poly([(.940, .762), (.940, .750), (.470, .615), (.470, .632)], BLACK)
        tank.stamp(wm(.185), .735, .752, 4)
        cover.poly([(.640, .640), (.560, .640), (.330, .340), (.420, .340)], WHITE)
        cover.poly([(.545, .640), (.525, .640), (.300, .345), (.320, .345)], BLACK)
        cover.stamp(bd(.100), .398, .462)
    elif i == 5:      # Startnummer 51 mit Zielflagge
        n = .021
        for a in range(24):
            for c in range(3):
                tank.poly([(.945-a*n, .690-c*n+.012), (.945-(a+1)*n, .690-c*n+.012), (.945-(a+1)*n, .690-(c+1)*n+.012), (.945-a*n, .690-(c+1)*n+.012)], WHITE if (a+c) % 2 else BLACK)
        tank.stamp(wm(.200), .715, .748)
        cover.disc(.452, .492, .083, BLACK)
        cover.disc(.452, .492, .077, WHITE)
        cover.text("51", .452, .496, .085, BLACK)
    elif i == 6:      # Retro-Streifen der 80er
        cs = [(236, 196, 40, 255), (232, 120, 20, 255), (196, 32, 20, 255), (70, 20, 18, 255)]
        for j, c in enumerate(cs):
            o = -.017*j
            tank.line([(.950, .716+o), (.760, .716+o), (.690, .760+o), (.460, .760+o)], c, .0145)
        for j, c in enumerate(cs):
            cover.line([(.640, .530-.017*j), (.480, .530-.017*j), (.420, .575-.017*j), (.280, .575-.017*j)], c, .0145)
        tank.stamp(wm(.170), .800, .762)
        cover.stamp(bd(.085), .440, .445)
    elif i == 7:      # Werkssport: weisses Feld
        tank.poly([(.945, .840), (.945, .690), (.700, .640), (.590, .840)], WHITE)
        tank.poly([(.700, .640), (.590, .840), (.560, .840), (.672, .634)], (24, 70, 160, 255))
        tank.poly([(.672, .634), (.560, .840), (.545, .840), (.655, .630)], RED)
        tank.stamp(wm(.185, fill=(200, 20, 16), edge=(250, 250, 250), shadow=None), .795, .745)
        cover.poly([(.640, .640), (.470, .640), (.360, .340), (.640, .340)], WHITE)
        cover.poly([(.470, .640), (.455, .640), (.345, .340), (.360, .340)], (24, 70, 160, 255))
        cover.poly([(.455, .640), (.445, .640), (.335, .340), (.345, .340)], RED)
        cover.text("SUHL", .520, .560, .028, BLACK)
        cover.stamp(bd(.085), .505, .480)
    elif i == 8:      # nur Lack
        pass


def liveries(out):
    for i in range(1, 9):
        A = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        for s in "LR":
            t, c = Side(TANK, s), Side(COVER, s)
            liv(i, t, c, s)
            for q in (t, c):
                x0, y0, x1, y1 = q.reg[s]
                a = np.asarray(q.im, np.float32)/255
                a = np.concatenate([a[..., :3]*a[..., 3:], a[..., 3:]], -1)      # vormultipliziert skalieren
                b = np.stack([np.asarray(Image.fromarray(a[..., j]).resize((x1-x0, y1-y0), Image.LANCZOS)) for j in range(4)], -1)
                al = b[..., 3:].clip(0, 1)
                col = np.where(al > .004, b[..., :3]/np.maximum(al, .004), 0)
                A.paste(Image.fromarray((np.concatenate([col, al], -1).clip(0, 1)*255 + .5).astype(np.uint8), "RGBA"), (x0, y0))
        save(out, f"sign_{i}", A, "DXT5")


def livery_uv(tag, x, xr, h):
    """Atlas-Koordinate fuer einen Punkt am Tank bzw. Seitendeckel. xr, h in m."""
    reg = TANK if tag == "tank" else COVER
    s = "L" if x < 0 else "R"
    x0, x1, h0, h1 = reg["box"]
    u = (x1 - xr)/(x1 - x0) if s == "L" else (xr - x0)/(x1 - x0)
    v = (h1 - h)/(h1 - h0)
    a, b, c, d = reg[s]
    m = 1.5
    u, v = min(max(u, 0), 1), min(max(v, 0), 1)
    return (a + m + u*(c - a - 2*m))/T, (b + m + v*(d - b - 2*m))/T


DECAL_UV = {"plaque": (0, 0, 280, 100), "s51": (0, 104, 384, 232), "ifa": (384, 0, 512, 128), "sw_l": (0, 240, 288, 480), "sw_r": (224, 240, 512, 480)}
DECAL_UV["sw_l"], DECAL_UV["sw_r"] = (0, 240, 252, 450), (260, 240, 512, 450)
MESH_UV = ("plaque", "sw_l", "sw_r")


def decals(out):
    """512x512: Lenkerplakette, S51-Schild, IFA-Raute, Schaltersymbole."""
    k = 4
    im = Image.new("RGB", (512*k, 512*k), (14, 14, 15))
    d = ImageDraw.Draw(im)
    wh = (232, 232, 228)
    q = wordmark(236*k, fill=wh, edge=(14, 14, 15), shadow=None)
    im.paste(q, (140*k - q.width//2, 50*k - q.height//2), q)
    b = badge(108*k)
    im.paste(b, (192*k - b.width//2, 168*k - b.height//2), b)
    c, y = 448*k, 64*k
    for r, col in ((62, (225, 225, 222)), (50, (18, 18, 18))):
        d.polygon([(c, y - r*k), (c + r*k, y), (c, y + r*k), (c - r*k, y)], fill=col)
    d.text((c, y), "IFA", (225, 225, 222), ImageFont.truetype(HEAVY, 38*k), anchor="mm")

    def arrow(x, y, s, l=34, h=22):
        d.polygon([((x + s*l)*k, y*k), (x*k, (y - h)*k), (x*k, (y - h*.45)*k), ((x - s*l*.7)*k, (y - h*.45)*k), ((x - s*l*.7)*k, (y + h*.45)*k), (x*k, (y + h*.45)*k), (x*k, (y + h)*k)], outline=wh, width=5*k)

    def lamp(x, y, low):
        d.chord([(x - 26)*k, (y - 22)*k, (x + 18)*k, (y + 22)*k], 90, 270, outline=wh, width=5*k)
        for i in range(-1, 2):
            d.line([(x + 6)*k, (y + i*13)*k, (x + 34)*k, (y + i*13 + (9 if low else 0))*k], fill=wh, width=5*k)
    lamp(48, 296, False)
    lamp(206, 296, True)
    arrow(52, 392, -1)
    arrow(202, 392, 1)
    arrow(312, 392, -1)
    arrow(462, 392, 1)
    f = ImageFont.truetype(BOLD, 30*k)
    d.text((312*k, 296*k), "0", wh, f, anchor="mm")
    d.text((462*k, 296*k), "I", wh, f, anchor="mm")
    save(out, "decals", im.resize((512, 512), Image.LANCZOS), "DXT1")


def main(out, html=None):
    os.makedirs(out, exist_ok=True)
    palette(out)
    tiles(out)
    tyre(out)
    lights(out)
    dials(out, html)
    decals(out)
    liveries(out)
    # Hintergrund in Lackfarbe nur fuer Vorschau-Render
    for i in range(1, 9):
        a = Image.open(f"{out}/{N}sign_{i}.png")
        for nm, c in (("red", (176, 18, 14)),):
            b = Image.new("RGBA", a.size, (*c, 255))
            b.alpha_composite(a)
            b.convert("RGB").save(f"{out}/livery_{i}_{nm}.png")
    import json
    json.dump(TEXTURES, open(f"{out}/textures.json", "w"), indent=1)


if __name__ == "__main__":
    main(*sys.argv[1:3])
