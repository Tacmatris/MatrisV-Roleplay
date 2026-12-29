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
N = "streetking_"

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
           "reflector_red": (5, (125, 8, 6), (150, 205, 60)), "plate_white": (6, (222, 221, 214), (60, 125, 35)), "hose": (11,),
           "redplug": (10, (176, 14, 12), (110, 190, 60)), "brass": (11, (168, 128, 58), (150, 170, 110)), "cast": (13, (72, 72, 71), (70, 60, 60)), "cap": (12, (150, 152, 154), (186, 178, 150)), "mirror": (8, (34, 38, 42), (255, 255, 255)), "visor": (16, (9, 10, 13), (150, 235, 60)), "helm": (17, (11, 11, 12), (72, 150, 46)), "stitch": (14, (120, 22, 26), (30, 60, 20)), "neon": (15, (96, 214, 40), (70, 120, 35)), "greyprint": (9, (74, 76, 80), (40, 90, 25)), "burnt": (7, (112, 100, 88), (104, 96, 48)), "skin": (9,)}


def palette(out):
    d = np.zeros((256, 128, 3))
    s = np.zeros((256, 128, 3))
    for k, v in PALETTE.items():
        if len(v) < 3:
            continue
        i, c, sp = v
        y, x = i//4*32, i % 4*32
        g = noise(32, 32, 3, 1.6)[..., None] if k not in ("black", "helm", "visor") else 0
        d[y:y+32, x:x+32] = np.array(c) + g
        s[y:y+32, x:x+32] = np.array(sp) + (g*2 if k in ("steel", "darkalu") else 0)
    save(out, "detail", rgb(*[d[..., i] for i in range(3)]), "DXT1")
    save(out, "detail_s", rgb(*[s[..., i] for i in range(3)]), "DXT1")


TEXTURES = {}


def save(out, name, img, fmt):
    img.save(f"{out}/{N}{name}.png")
    w, h, n = dds(img, f"{out}/{N}{name}.dds", fmt)
    TEXTURES[N + name] = (w, h, n, fmt)


STICKER_UV = {"home": (0, 0, 268, 384), "octan": (272, 0, 656, 180), "figure": (664, 0, 824, 384), "gold": (832, 0, 1024, 192), "xlogo": (832, 196, 1006, 384), "akf": (0, 392, 512, 630),
              "oval": (520, 392, 1016, 592), "bear": (0, 640, 300, 1016), "flitzer": (310, 640, 1018, 860), "strip": (310, 880, 1018, 960), "ifa": (272, 190, 460, 378), "s51": (470, 190, 654, 378)}
PRIMARY = (196, 24, 12)      # Lackton der Vorlage, nur fuer die Vorschau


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
    """u: 1/12 Umfang (4 Teilungen), v: Wulst - Flanke - Laufflaeche - Flanke - Wulst"""
    W, H = 1024, 1024
    k = 2
    im = Image.new("L", (W*k, H*k), 128)
    d = ImageDraw.Draw(im)
    t0, t1 = .262*H*k, .738*H*k
    d.rectangle([0, t0, W*k, t1], fill=84)
    for i in range(-2, 6):
        for q in TREAD:
            p = [((i + u)/4*W*k, v*H*k) for u, v in q]
            d.polygon(p, fill=214)
            a, b = np.array(p[0])*.5 + np.array(p[3])*.5, np.array(p[1])*.5 + np.array(p[2])*.5      # feine Lamelle im Block
            d.line([tuple(a*.82 + b*.18), tuple(a*.18 + b*.82)], fill=150, width=5*k)
    for v in (.055, .075, .945, .925, .240, .760):
        d.line([(0, v*H*k), (W*k, v*H*k)], fill=175, width=6*k)
    f = ImageFont.truetype(FONT, 64*k)
    for v, txt, r in ((.155, "2 3/4 - 16   M+S", 180), (.845, "2 3/4 - 16   M+S", 0)):
        q = Image.new("L", (W*k, 96*k), 0)
        dd = ImageDraw.Draw(q)
        l = dd.textlength(txt, f)
        dd.text((W*k/2 - l/2, 8*k), txt, 255, f)
        q = q.rotate(r)
        im.paste(195, (0, int(v*H*k - 48*k)), q)
    im = im.filter(ImageFilter.GaussianBlur(2.2*k)).resize((W, H), Image.LANCZOS)
    hm = np.asarray(im, float)/255
    ns = noise(W, H, 1.6, 1)
    band = (np.abs(np.linspace(0, 1, H) - .5)[:, None] < .238)*1.0
    base = 20 + 8*hm + 9*band*(hm > .7) - 8*band*(hm < .45) + ns*1.0
    save(out, "tyre", rgb(base, base, base*.985), "DXT1")
    save(out, "tyre_s", rgb(16 + 14*hm, 48 + 18*hm, 8 + 0*hm), "DXT1")
    save(out, "tyre_n", normal(hm*3.0 + ns*.02, 1.0), "DXT1")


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


def dial_faces(k=4, n=512):
    """Tacho bis 100 km/h ohne Zeiger."""
    im = Image.new("RGB", (n*k, n*k), (9, 9, 10))
    d = ImageDraw.Draw(im)
    C, W_ = n*k/2, (240, 240, 234)
    R = C*.93

    def P(a, r):
        t = math.radians(a)
        return C + math.sin(t)*r*R, C - math.cos(t)*r*R

    def txt(s, a, r, size, c=W_, font=MED):
        d.text(P(a, r), s, c, ImageFont.truetype(font, int(size*k)), anchor="mm")
    sp = lambda v: float(np.interp(v, *zip(*SPEEDO)))
    for v in range(0, 101, 10):
        d.line([P(sp(v), .70), P(sp(v), .84)], fill=W_, width=int((11 if v % 20 == 0 else 9)*k))
        if v % 20 == 0 and v:
            txt(str(v), sp(v), .53 if v in (40, 60) else .52, 46)
    for v in range(5, 100, 10):
        d.line([P(sp(v), .78), P(sp(v), .84)], fill=W_, width=4*k)
    txt("km/h", 180, .80, 24)
    x, y = P(180, .56)
    d.text((x + 74*k, y), "km", W_, ImageFont.truetype(MED, 15*k), anchor="mm")
    d.rectangle([x - 62*k, y - 18*k, x + 62*k, y + 18*k], fill=(2, 2, 2), outline=(70, 70, 70), width=2*k)
    return im.resize((n, n), Image.LANCZOS)


def dials(out, html=None):
    """Zifferblatt-Textur mit Zeiger in Ruhelage; html = Ordner fuer die bewegte Anzeige im Spiel."""
    n = 512
    im = dial_faces()
    if html:
        os.makedirs(html, exist_ok=True)
        im.save(f"{html}/dials.png")
    k = 3
    im = im.resize((n*k, n*k), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(MED, 27*k)
    C, R = n*k/2, n*k/2*.93
    for i, c in enumerate("05100"):
        d.text((C + (i - 2)*24*k, C + .56*R), c, (238, 238, 232), f, anchor="mm")
    t = math.radians(SPEEDO[0][1])
    u, v = (math.sin(t), -math.cos(t)), (math.cos(t), math.sin(t))
    q = lambda l, w: (C + u[0]*l*R + v[0]*w*k, C + u[1]*l*R + v[1]*w*k)
    d.polygon([q(-.12, -6), q(.60, -5), q(.72, 0), q(.60, 5), q(-.12, 6)], fill=(244, 244, 240))
    d.ellipse([C - 40*k, C - 40*k, C + 40*k, C + 40*k], fill=(238, 238, 234))
    d.ellipse([C - 9*k, C - 9*k, C + 9*k, C + 9*k], fill=(196, 196, 192))
    save(out, "dials", im.resize((n, n), Image.LANCZOS), "DXT1")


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
TANK = dict(L=(0, 0, 1024, 512), R=(0, 512, 1024, 1024), box=(.445, .975, .580, .820))
PX = 2600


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


def liv(i, tank, s):
    f, b = (1, -1)
    wm = lambda w, **k: wordmark(int(w*PX), **k)
    TEAL = dict(fill=(122, 160, 158), edge=(16, 30, 30), shadow=(16, 30, 30), outline=(214, 232, 222))
    KL = dict(fill=(16, 16, 16), edge=(240, 240, 236), shadow=None)

    def raute(xr, h, r=.0165):
        q = lambda k: [(xr - r*k, h), (xr, h + r*k), (xr + r*k, h), (xr, h - r*k)]
        tank.poly(q(1), (190, 194, 192, 255))
        tank.poly(q(.90), (14, 14, 15, 255))
        tank.text("IFA", xr, h, .0092, (196, 200, 198, 255), 0)
    if i == 1:        # wie auf den Fotos
        tank.stamp(wm(.158, **TEAL), .743, .713, 5)
        raute(.822, .768)
    elif i == 2:      # Rallye-Streifen
        tank.poly([(.970, .800), (.970, .768), (.450, .640), (.450, .692)], WHITE)
        tank.poly([(.970, .760), (.970, .748), (.450, .614), (.450, .632)], BLACK)
        tank.stamp(wm(.170, **TEAL), .742, .748, 5)
    elif i == 3:      # Startnummer 51 mit Zielflagge
        n = .021
        for a in range(27):
            for c in range(3):
                x, y = .970 - a*n, .676 - c*n + .012
                tank.poly([(x, y), (x-n, y), (x-n, y-n), (x, y-n)], WHITE if (a+c) % 2 else BLACK)
        tank.disc(.640, .734, .050, BLACK)
        tank.disc(.640, .734, .046, WHITE)
        tank.text("51", .640, .736, .050, BLACK)
        tank.stamp(wm(.130, **TEAL), .790, .738, 5)
    elif i == 4:      # Retro-Streifen der 80er
        for j, c in enumerate([(236, 196, 40, 255), (232, 120, 20, 255), (246, 240, 226, 255), (40, 18, 18, 255)]):
            o = -.0165*j
            tank.line([(.980, .722+o), (.770, .722+o), (.700, .766+o), (.440, .766+o)], c, .0140)
        tank.stamp(wm(.150, **TEAL), .800, .766, 3)
    elif i == 5:      # Werkssport: weisses Feld
        tank.poly([(.980, .840), (.980, .670), (.700, .600), (.590, .840)], WHITE)
        tank.poly([(.716, .570), (.590, .840), (.560, .840), (.688, .565)], (24, 70, 160, 255))
        tank.poly([(.688, .565), (.560, .840), (.545, .840), (.671, .560)], RED)
        tank.stamp(wm(.158, fill=(200, 20, 16), edge=(250, 250, 250), shadow=None), .790, .740, 5)
    elif i == 6:      # StreetKing
        q = Image.new("RGBA", (1500, 460), (0, 0, 0, 0))
        dd = ImageDraw.Draw(q)
        ft = ImageFont.truetype(HEAVY, 210)
        dd.text((750, 262), "StreetKing", (250, 250, 248, 255), ft, anchor="mm", stroke_width=16, stroke_fill=(14, 14, 15, 255))
        dd.polygon([(600, 118), (590, 24), (672, 74), (750, 6), (828, 74), (910, 24), (900, 118)], fill=(232, 178, 40, 255), outline=(14, 14, 15, 255), width=10)
        q = q.crop(q.getbbox())
        w = int(.260*PX)
        tank.stamp(q.resize((w, int(q.height*w/q.width)), Image.LANCZOS), .712, .722, 5)
        tank.line([(.950, .700), (.830, .686), (.620, .648), (.470, .690)], (250, 250, 248, 255), .0035)
    elif i == 7:      # schwarzer Schriftzug
        tank.stamp(wm(.170, **KL), .743, .713, 5)
        raute(.822, .768)
    elif i == 8:      # nur Lack
        pass


def liveries(out):
    for i in range(1, 9):
        A = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        for s in "LR":
            q = Side(TANK, s)
            liv(i, q, s)
            x0, y0, x1, y1 = q.reg[s]
            a = np.asarray(q.im, np.float32)/255
            a = np.concatenate([a[..., :3]*a[..., 3:], a[..., 3:]], -1)      # vormultipliziert skalieren
            b = np.stack([np.asarray(Image.fromarray(a[..., j]).resize((x1-x0, y1-y0), Image.LANCZOS)) for j in range(4)], -1)
            al = b[..., 3:].clip(0, 1)
            # Farbe ueber den Rand hinausziehen, damit Mip-Stufen keinen dunklen Saum bekommen
            col = np.where(al > .004, b[..., :3]/np.maximum(al, .004), 0)
            A.paste(Image.fromarray((np.concatenate([col, al], -1).clip(0, 1)*255 + .5).astype(np.uint8), "RGBA"), (x0, y0))
        save(out, f"sign_{i}", A, "DXT5")


def livery_uv(tag, x, xr, h):
    """Atlas-Koordinate fuer einen Punkt am Tank. xr, h in m."""
    reg = TANK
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
    quilt(out)
    heat(out)
    tyre(out)
    lights(out)
    dials(out, html)
    decals(out)
    stickers(out)
    liveries(out)
    # Hintergrund in Lackfarbe nur fuer Vorschau-Render
    for i in range(1, 9):
        a = Image.open(f"{out}/{N}sign_{i}.png")
        b = Image.new("RGBA", a.size, (*PRIMARY, 255))
        b.alpha_composite(a)
        b.convert("RGB").save(f"{out}/livery_{i}.png")
    import json
    json.dump(TEXTURES, open(f"{out}/textures.json", "w"), indent=1)

def _tread():
    q = []
    for m in (1, -1):
        v = lambda x: .5 + m*x
        o = 0 if m > 0 else .5
        q.append([(o + .06, v(.010)), (o + .46, v(.010)), (o + .74, v(.078)), (o + .34, v(.078))])        # Mittelblock, schraeg
        q.append([(o + .62, v(.010)), (o + .94, v(.010)), (o + 1.20, v(.070)), (o + .88, v(.070))])
        q.append([(o + .40, v(.094)), (o + .80, v(.094)), (o + .98, v(.225)), (o + .52, v(.225))])        # Schulterblock
        q.append([(o + .94, v(.088)), (o + 1.26, v(.100)), (o + 1.36, v(.180)), (o + 1.10, v(.180))])
    return q

TREAD = _tread()


def quilt(out):
    """Gestepptes Rautenfeld, eine Kachel = 50 mm; Naehte liegen auf den Diagonalen."""
    n = 256
    yy, xx = (np.mgrid[0:n, 0:n] + .5)/n
    f = lambda s: np.abs(s - np.round(s))*2
    q = np.minimum(f(xx + yy), f(xx - yy))
    puff = q**.55
    g = noise(n, n, 1.2, 1)*.03 + noise(n, n, 3, 1)*.03
    save(out, "quilt", rgb(*[150 + 78*puff + noise(n, n, 2, 4)]*3), "DXT1")
    save(out, "quilt_s", rgb(20 + 16*puff, 62 + 24*puff, 12 + 8*puff), "DXT1")
    save(out, "quilt_n", normal(puff*9 + g*3, .55), "DXT1")

def heat(out):
    """Anlassfarben des Kruemmers entlang u: Chrom, Stroh, Rot, Violett, Blau, Chrom."""
    stops = [(0, (96, 80, 62)), (.05, (128, 96, 58)), (.12, (150, 92, 40)), (.18, (150, 60, 44)), (.25, (112, 44, 92)), (.33, (50, 56, 140)), (.41, (62, 100, 150)), (.50, (134, 116, 74)), (.60, (108, 106, 98)), (1, (92, 96, 100))]
    u = (np.arange(256) + .5)/256
    d = np.stack([np.interp(u, [s for s, _ in stops], [c[j] for _, c in stops]) for j in range(3)], 1)[None].repeat(16, 0)
    save(out, "heat", rgb(*[d[..., j] for j in range(3)]), "DXT1")

def stickers(out):
    """Alle Aufkleber der Vorlage, neu gezeichnet. Unleserliche Kleinschrift der Fotos ist nur angedeutet."""
    k = 3
    im = Image.new("RGB", (1024*k, 1024*k), (236, 236, 232))
    d = ImageDraw.Draw(im)
    F = lambda p, s: ImageFont.truetype(p, int(s*k))
    wh, bl, org = (240, 240, 236), (16, 16, 18), (226, 104, 28)

    def box(t):
        x0, y0, x1, y1 = STICKER_UV[t]
        return x0*k, y0*k, x1*k, y1*k

    def fill(t, c):
        x0, y0, x1, y1 = box(t)
        d.rectangle([x0 - 2*k, y0 - 2*k, x1 + 2*k, y1 + 2*k], fill=c)
        return x0, y0, x1 - x0, y1 - y0

    def fit(s, font, w, x, y, c, dr=None, h=None):
        """Text auf Breite w setzen, Mitte x/y; h = erzwungene Hoehe."""
        f = ImageFont.truetype(font, 400)
        b = f.getbbox(s)
        q = Image.new("L", (b[2]-b[0] + 8, b[3]-b[1] + 8), 0)
        ImageDraw.Draw(q).text((4 - b[0], 4 - b[1]), s, 255, f)
        hh = h or q.height*w/q.width
        q = q.resize((max(1, int(w)), max(1, int(hh))), Image.LANCZOS)
        im.paste(c, (int(x - q.width/2), int(y - q.height/2)), q)
    # weisse Karte "HOME" mit orangem Motiv
    x, y, w, h = fill("home", wh)
    d.rectangle([x + 6*k, y + 6*k, x + w - 6*k, y + h - 6*k], outline=(150, 150, 148), width=2*k)
    for j, (n, yy) in enumerate(((7, 34), (5, 62))):       # angedeutete Kleinschrift
        for i in range(n):
            bx = x + (28 + i*(212/n))*k
            d.rectangle([bx, y + yy*k, bx + (212/n - 9)*k, y + (yy + 17)*k], fill=(96, 98, 100))
    cx, cy = x + w/2, y + 178*k
    d.rectangle([x + 24*k, y + 96*k, x + w - 24*k, y + 262*k], fill=(206, 210, 210))
    for i in range(5):
        d.rectangle([x + 24*k, y + (112 + i*32)*k, x + w - 24*k, y + (120 + i*32)*k], fill=(170, 176, 178))
    d.polygon([(cx, cy - 76*k), (cx + 34*k, cy - 26*k), (cx + 24*k, cy + 40*k), (cx + 46*k, cy + 78*k), (cx - 46*k, cy + 78*k), (cx - 24*k, cy + 40*k), (cx - 34*k, cy - 26*k)], fill=org)
    d.ellipse([cx - 13*k, cy - 32*k, cx + 13*k, cy - 6*k], fill=wh)
    d.polygon([(cx - 34*k, cy - 10*k), (cx - 58*k, cy + 46*k), (cx - 26*k, cy + 30*k)], fill=(190, 78, 20))
    d.polygon([(cx + 34*k, cy - 10*k), (cx + 58*k, cy + 46*k), (cx + 26*k, cy + 30*k)], fill=(190, 78, 20))
    fit("HOME", HEAVY, w - 34*k, cx, y + 322*k, (40, 42, 44), h=76*k)
    # orange-weisser Streifen
    x, y, w, h = fill("octan", org)
    d.rectangle([x, y, x + w, y + 60*k], fill=wh)
    d.polygon([(x, y + 60*k), (x + 120*k, y + 60*k), (x + 60*k, y + h), (x, y + h)], fill=(196, 60, 24))
    for i in range(6):
        d.rectangle([x + (30 + i*54)*k, y + 18*k, x + (72 + i*54)*k, y + 40*k], fill=(120, 60, 34))
    fit("SIMSON", HEAVY, 220*k, x + 236*k, y + 120*k, wh, h=54*k)
    # Figur mit weisser Muetze und rosa Brille
    x, y, w, h = fill("figure", (228, 228, 226))
    P = lambda a, b: (x + a*k, y + b*k)
    d.rounded_rectangle([*P(36, 14), *P(128, 100)], 34*k, fill=(246, 246, 246), outline=(120, 120, 122), width=3*k)
    d.rectangle([*P(24, 78), *P(138, 96)], fill=(206, 208, 212))
    d.rectangle([*P(36, 96), *P(126, 158)], fill=(188, 140, 112))
    d.rounded_rectangle([*P(26, 98), *P(136, 132)], 12*k, fill=(206, 30, 122), outline=(96, 12, 60), width=3*k)
    d.rectangle([*P(44, 104), *P(74, 112)], fill=(250, 160, 210))
    d.polygon([P(18, 160), P(142, 160), P(134, 274), P(28, 274)], fill=(238, 238, 236), outline=(120, 120, 122))
    d.polygon([P(68, 160), P(94, 160), P(82, 214)], fill=(40, 42, 48))
    d.rectangle([*P(60, 224), *P(104, 250)], fill=(120, 122, 126))
    d.polygon([P(32, 274), P(76, 274), P(66, 372), P(16, 372)], fill=(214, 214, 214), outline=(110, 110, 112))
    d.polygon([P(84, 274), P(130, 274), P(146, 372), P(96, 372)], fill=(214, 214, 214), outline=(110, 110, 112))
    # goldener Rundaufkleber
    x, y, w, h = fill("gold", (196, 150, 52))
    d.ellipse([x + 4*k, y + 4*k, x + w - 4*k, y + h - 4*k], fill=(24, 22, 20))
    d.ellipse([x + 18*k, y + 18*k, x + w - 18*k, y + h - 18*k], outline=(214, 172, 74), width=10*k)
    fit("S", HEAVY, 62*k, x + w/2, y + h/2, (214, 172, 74))
    # rotes Feld mit weissem X
    x, y, w, h = fill("xlogo", (206, 28, 44))
    for s in (-1, 1):
        d.line([(x + w/2 - s*52*k, y + 40*k), (x + w/2 + s*52*k, y + h - 40*k)], fill=wh, width=26*k)
    d.ellipse([x + w/2 - 24*k, y + h/2 - 26*k, x + w/2 + 24*k, y + h/2 + 22*k], fill=wh)
    # AKF: schwarze Schrift auf weissem Grund
    x, y, w, h = fill("akf", wh)
    f = F(HEAVY, 178)
    q = Image.new("L", (int(w), int(h)), 0)
    ImageDraw.Draw(q).text((w*.49, h*.52), "AKF", 255, f, anchor="mm")
    q = q.transform(q.size, Image.AFFINE, (1, .16, -.08*h, 0, 1, 0), Image.BICUBIC)
    im.paste(bl, (int(x), int(y)), q)
    # heller Laengsaufkleber
    x, y, w, h = fill("oval", (226, 228, 226))
    d.ellipse([x + 26*k, y + 42*k, x + 150*k, y + 160*k], fill=(70, 74, 78))
    d.ellipse([x + 52*k, y + 66*k, x + 124*k, y + 136*k], fill=(226, 228, 226))
    fit("Vogelserie", BOLD, 270*k, x + 316*k, y + 92*k, (54, 58, 62), h=62*k)
    d.rectangle([x + 182*k, y + 138*k, x + 446*k, y + 146*k], fill=(120, 126, 130))
    # Comicbaer auf Banner
    x, y, w, h = fill("bear", (222, 224, 222))
    P = lambda a, b: (x + a*k, y + b*k)
    g1, g2, dk = (150, 156, 160), (92, 98, 104), (30, 32, 36)
    for a in (74, 214):
        d.ellipse([*P(a - 36, 22), *P(a + 36, 96)], fill=g1, outline=dk, width=5*k)
        d.ellipse([*P(a - 16, 42), *P(a + 16, 76)], fill=(204, 190, 190))
    d.ellipse([*P(66, 40), *P(222, 172)], fill=g1, outline=dk, width=5*k)
    d.ellipse([*P(98, 82), *P(134, 116)], fill=wh)
    d.ellipse([*P(156, 82), *P(192, 116)], fill=wh)
    d.ellipse([*P(110, 92), *P(126, 110)], fill=dk)
    d.ellipse([*P(164, 92), *P(180, 110)], fill=dk)
    d.ellipse([*P(126, 106), *P(164, 152)], fill=g2)
    d.ellipse([*P(84, 166), *P(210, 296)], fill=g2, outline=dk, width=5*k)
    d.rectangle([*P(104, 190), *P(190, 226)], fill=(46, 142, 128))
    d.polygon([P(8, 290), P(292, 262), P(292, 338), P(8, 366)], fill=wh, outline=dk)
    fit("STREETKING", HEAVY, 250*k, x + 150*k, y + 314*k, dk, h=36*k)
    # DDRFlitzer
    x, y, w, h = fill("flitzer", (12, 12, 13))
    ye = (240, 204, 30)
    d.rounded_rectangle([x + 10*k, y + 10*k, x + w - 10*k, y + h - 10*k], 34*k, outline=ye, width=13*k)
    f1 = F(HEAVY, 132)
    a, b = f1.getlength("DDR"), f1.getlength("Flitzer")
    s = min(1, (w - 66*k)/(a + b))
    for t, x0, c in (("DDR", 0, ye), ("Flitzer", a, wh)):
        q = Image.new("L", (int(f1.getlength(t)) + 20, int(190*k)), 0)
        ImageDraw.Draw(q).text((0, 95*k), t, 255, f1, anchor="lm")
        q = q.resize((int(q.width*s), int(190*k)), Image.LANCZOS)
        im.paste(c, (int(x + 34*k + x0*s), int(y + h/2 - 95*k)), q)
    # orange Leiste an der Rahmenstrebe
    x, y, w, h = fill("strip", (14, 14, 15))
    d.rounded_rectangle([x + 10*k, y + 10*k, x + 190*k, y + 70*k], 12*k, outline=(234, 150, 34), width=7*k)
    fit("S51", HEAVY, 130*k, x + 100*k, y + 40*k, (234, 150, 34), h=36*k)
    fit("SIMSON SUHL", BOLD, 440*k, x + 446*k, y + 40*k, (234, 150, 34), h=36*k)
    # IFA-Raute
    x, y, w, h = fill("ifa", bl)
    c = (x + w/2, y + h/2)
    r = w/2
    d.polygon([(c[0], c[1] - r*.90), (c[0] + r*.90, c[1]), (c[0], c[1] + r*.90), (c[0] - r*.90, c[1])], outline=(200, 204, 204), width=6*k)
    fit("IFA", HEAVY, 96*k, *c, (206, 210, 210), h=44*k)
    x, y, w, h = fill("s51", bl)
    fit("S51", HEAVY, w*.84, x + w/2, y + h/2, wh)
    save(out, "stickers", im.resize((1024, 1024), Image.LANCZOS), "DXT1")


if __name__ == "__main__":
    main(*sys.argv[1:3])
