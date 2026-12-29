"""Alle Texturen des Modells werden hier gezeichnet und als DDS mit Mip-Kette geschrieben.  python tex.py ausgabeordner"""
import io
import math
import os
import struct
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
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
PALETTE = {"chrome": (0, (124, 128, 132), (228, 228, 228)), "exhaust": (0,), "steel": (1, (142, 142, 140), (120, 140, 80)),
           "black": (2, (9, 9, 10), (120, 215, 62)), "darkalu": (3, (34, 34, 36), (92, 125, 52)), "reflector": (4, (170, 172, 175), (240, 240, 240)),
           "reflector_red": (5, (125, 8, 6), (150, 205, 60)), "plate_white": (6, (222, 221, 214), (60, 125, 35)), "hose": (7, (128, 82, 18), (90, 180, 40)),
           "mirror": (8, (60, 66, 74), (255, 255, 255)), "skin": (9, (190, 140, 110), (30, 60, 20))}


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
    save(out, "seat", rgb(*[15 + 8*h + noise(n, n, 8, 1)]*3), "DXT1")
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
    W, H = 512, 512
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
            a = 9*k*(1 if v < .5 else -1)
            d.line([(x, y-a), (x+s/2, y+a), (x+s, y-a)], fill=70, width=9*k)
        d.line([(x+s*.25, t0), (x+s*.42, .36*H*k)], fill=80, width=6*k)
        d.line([(x+s*.75, t1), (x+s*.58, .64*H*k)], fill=80, width=6*k)
        d.line([(x+s*.05, .455*H*k), (x+s*.30, .545*H*k)], fill=95, width=4*k)
        d.line([(x+s*.55, .37*H*k), (x+s*.68, .44*H*k)], fill=95, width=4*k)
        d.line([(x+s*.55, .63*H*k), (x+s*.68, .56*H*k)], fill=95, width=4*k)
    for v in (.055, .075, .945, .925, .262, .738):
        d.line([(0, v*H*k), (W*k, v*H*k)], fill=175, width=3*k)
    f = ImageFont.truetype(FONT, 34*k)
    for v, txt, r in ((.165, "2 3/4 - 16   M/C", 180), (.835, "2 3/4 - 16   M/C", 0)):
        q = Image.new("L", (W*k, 48*k), 0)
        dd = ImageDraw.Draw(q)
        l = dd.textlength(txt, f)
        dd.text((W*k/2 - l/2, 4*k), txt, 255, f)
        q = q.rotate(r)
        im.paste(195, (0, int(v*H*k - 24*k)), q)
    im = im.filter(ImageFilter.GaussianBlur(1.6*k)).resize((W, H), Image.LANCZOS)
    hm = np.asarray(im, float)/255
    ns = noise(W, H, 1.2, 1)
    wear = np.clip((np.abs(np.linspace(0, 1, H) - .5)[:, None] < .19)*1.0, 0, 1)
    base = 19 + 8*hm + 6*wear*(hm > .7) + ns*1.0
    save(out, "tyre", rgb(base, base, base*.985), "DXT1")
    save(out, "tyre_s", rgb(16 + 14*hm, 48 + 18*hm, 8 + 0*hm), "DXT1")
    save(out, "tyre_n", normal(hm*3.2 + ns*.02, 1.0), "DXT1")


# --------------------------------------------------------------- Leuchten, Instrumente
def lights(out):
    n = 512
    yy, xx = np.mgrid[0:n, 0:n]
    img = np.zeros((n, n, 3))
    h = n//2
    q = lambda a: a % h
    r = np.hypot(q(xx) - h/2 + .5, q(yy) - h/2 + .5)/(h/2)
    rib = .5 + .5*np.cos(q(xx)*2*math.pi/8)
    dia = (.5 + .5*np.cos((xx+yy)*2*math.pi/14))*(.5 + .5*np.cos((xx-yy)*2*math.pi/14))
    a = lambda c: np.array(c, float)
    red = a((178, 10, 8))*(.62 + .38*dia)[..., None] + a((60, 8, 6))*(1-r)[..., None].clip(0)
    amb = a((235, 104, 6))*(.70 + .30*rib)[..., None]
    lens = a((205, 210, 214))*(.74 + .26*rib)[..., None]*(1 - .22*(np.abs(r-.62) < .02))[..., None]
    band = (np.abs(q(yy) - h*.5) < h*.13) | (np.abs(q(xx) - h/2) < h*.05)
    lens = np.where(band[..., None], lens*.88 + 22, lens)
    led = a((52, 54, 58))*np.ones((n, n, 1))
    led = np.where((np.abs(r - .84) < .07)[..., None], 245, led)
    for i in range(7):
        cx, cy = (0, 0) if i == 0 else (.46*math.cos(i*math.pi/3), .46*math.sin(i*math.pi/3))
        rr = np.hypot((q(xx) - h/2)/(h/2) - cx, (q(yy) - h/2)/(h/2) - cy)
        led = np.where((rr < .21)[..., None], a((160, 168, 178)), led)
        led = np.where((rr < .12)[..., None], a((250, 252, 255)), led)
    L, U = xx < h, yy < h
    img = np.where((L & U)[..., None], red, img)
    img = np.where((~L & U)[..., None], amb, img)
    img = np.where((L & ~U)[..., None], lens, img)
    img = np.where((~L & ~U)[..., None], led, img)
    save(out, "lights", rgb(*[img[..., i] for i in range(3)]), "DXT1")


def dials(out):
    k, n = 4, 256
    im = Image.new("RGB", (2*n*k, n*k), (10, 10, 11))
    d = ImageDraw.Draw(im)
    C = n*k/2
    fb, fs = ImageFont.truetype(FONT, 21*k), ImageFont.truetype(FONT, 13*k)
    for g, (mx, step, sub, txt, t2) in enumerate(((100, 20, 4, "km/h", "SIMSON"), (10, 1, 2, "1/min", "x1000"))):
        ox = g*n*k
        R = C*.92
        P = lambda f, r: (ox + C - math.cos(math.radians(-45 + 270*f))*r if False else ox + C + math.cos(math.radians(135 + 270*f))*r, C + math.sin(math.radians(135 + 270*f))*r)
        m = mx//step*sub
        for i in range(m+1):
            big = i % sub == 0
            d.line([P(i/m, R*(.80 if big else .88)), P(i/m, R*.97)], fill=(238, 238, 232), width=(4 if big else 2)*k)
            if big:
                s = str(i//sub*step)
                f = fb if mx == 100 else fs if False else fb
                b = d.textbbox((0, 0), s, f)
                x, y = P(i/m, R*.62)
                d.text((x - b[2]/2, y - (b[1]+b[3])/2), s, (238, 238, 232), f)
        if g:
            for i in range(72, 100):
                d.line([P(i/100, R*.90), P(i/100, R*.965)], fill=(205, 22, 16), width=4*k)
        for s, y, c in ((txt, .30, (238, 238, 232)), (t2, -.27, (200, 200, 195))):
            b = d.textbbox((0, 0), s, fs)
            d.text((ox + C - b[2]/2, C + y*C - b[3]/2), s, c, fs)
        if not g:       # Kilometerzaehler
            d.rectangle([ox + C - 34*k, C + .50*C, ox + C + 34*k, C + .50*C + 19*k], fill=(235, 235, 230))
            d.text((ox + C - 29*k, C + .505*C), "05100", (10, 10, 10), fs)
        d.line([P(0, R*.78), P(.5, -0) if False else (ox + C, C)], fill=(225, 60, 14), width=5*k)
        d.ellipse([ox + C - 13*k, C - 13*k, ox + C + 13*k, C + 13*k], fill=(28, 28, 30))
    save(out, "dials", im.resize((2*n, n), Image.LANCZOS), "DXT1")


# --------------------------------------------------------------- Schriftzuege
def strokes(ch):
    """Blockige Kleinbuchstaben des Tankschriftzugs, Hoehe 1, Rueckgabe Breite, Striche."""
    t = {"s": (.86, [[(.76, .12), (.12, .12), (.12, .50), (.74, .50), (.74, .88), (.10, .88)]]),
         "i": (.34, [[(.17, .44), (.17, .88)], [(.17, .10), (.17, .14)]]),
         "m": (1.18, [[(.12, .88), (.12, .12), (.94, .12), (1.06, .24), (1.06, .88)], [(.59, .14), (.59, .88)]]),
         "o": (.92, [[(.14, .12), (.78, .12), (.78, .88), (.14, .88), (.14, .12)]]),
         "n": (.92, [[(.12, .88), (.12, .12), (.68, .12), (.80, .24), (.80, .88)]])}
    return t[ch]


def wordmark(h, fill=(250, 250, 248), edge=(12, 12, 12), shadow=(12, 12, 12), sh=.13):
    """Zeichnet den Schriftzug 'simson' als RGBA."""
    k = 3
    H = h*k
    w = sum(strokes(c)[0] + .06 for c in "simson")
    im = Image.new("RGBA", (int((w + .5)*H), int(1.5*H)), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def run(ox, oy, wd, col):
        x = .2
        for c in "simson":
            cw, st = strokes(c)
            for s in st:
                p = [((x + a)*H + ox, (.22 + b)*H + oy) for a, b in s]
                r = wd*H/2
                d.line(p, fill=col, width=int(wd*H), joint="curve")
                for q in p:
                    e = r*(.98)
                    d.rounded_rectangle([q[0]-e, q[1]-e, q[0]+e, q[1]+e], r*.45, fill=col)
            x += cw + .06
    if shadow:
        for i in range(1, 9):
            run(sh*H*i/8, sh*H*i/8, .35, shadow)
    run(0, 0, .35, edge)
    run(0, 0, .255, fill)
    b = im.getbbox()
    im = im.crop(b)
    return im.resize((max(1, int(im.width*.80/k)), max(1, im.height//k)), Image.LANCZOS)


def badge(h, top="B", red=(200, 20, 16), fg=(250, 250, 248), dark=(12, 12, 12), word=None):
    """Seitendeckel-Emblem: Linien-S, 51, Kennbuchstabe."""
    k = 4
    H = h*k
    im = Image.new("RGBA", (int(1.9*H), int(1.35*H)), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    S = [(.62, .42), (.18, .42), (.18, .70), (.60, .70), (.60, 1.0), (.10, 1.0)]
    p = [(a*H, b*H) for a, b in S]
    for wd, c in ((.30, dark), (.235, fg), (.12, dark), (.05, fg)):
        d.line(p, fill=c, width=int(wd*H), joint="curve")
        r = wd*H/2
        for q in (p[0], p[-1]):
            d.rectangle([q[0]-r*.5, q[1]-r, q[0]+r*.5, q[1]+r], fill=c)
    f = ImageFont.truetype(FONT, int(.46*H))
    x = .82*H
    d.rectangle([x, .27*H, x + .72*H, .73*H], fill=dark)
    d.text((x + .05*H, .21*H), "51", fg, f)
    if word:
        f2 = ImageFont.truetype(FONT, int(.21*H))
        l = d.textlength(word, f2)
        d.rectangle([.05*H, .02*H, .05*H + l + .1*H, .25*H], fill=red)
        d.text((.10*H, .0*H), word, fg, f2)
    elif top:
        d.rectangle([x, .02*H, x + .34*H, .27*H], fill=red)
        f2 = ImageFont.truetype(FONT, int(.24*H))
        d.text((x + .07*H, -.01*H), top, fg, f2)
    im = im.crop(im.getbbox())
    return im.resize((max(1, im.width//k), max(1, im.height//k)), Image.LANCZOS)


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
    wm = lambda h, **k: wordmark(int(h*1.32*PX), **k)
    bd = lambda h, **k: badge(int(h*1.28*PX), **k)
    if i == 1:        # S51 B Original
        tank.stamp(wm(.036), .715, .728)
        cover.stamp(bd(.062), .405, .455)
    elif i == 2:      # S51 Enduro
        tank.stamp(wm(.040), .715, .722)
        cover.stamp(bd(.062, word="ENDURO"), .410, .455)
    elif i == 3:      # S51 Comfort: schwarzer Schriftzug, Zierlinien
        for w, c in ((.007, BLACK), (.0025, (214, 170, 70, 255))):
            tank.line([(.925, .752), (.860, .708), (.640, .672), (.500, .690)], c, w)
        tank.stamp(wm(.034, fill=(16, 16, 16), edge=(240, 240, 236), shadow=None), .710, .742)
        cover.stamp(bd(.058, word="COMFORT"), .415, .455)
        cover.line([(.590, .592), (.330, .592)], (214, 170, 70, 255), .003)
    elif i == 4:      # Rallye-Streifen
        tank.poly([(.940, .800), (.940, .770), (.470, .640), (.470, .690)], WHITE)
        tank.poly([(.940, .762), (.940, .750), (.470, .615), (.470, .632)], BLACK)
        tank.stamp(wm(.036), .720, .770)
        cover.poly([(.640, .640), (.560, .640), (.330, .340), (.420, .340)], WHITE)
        cover.poly([(.545, .640), (.525, .640), (.300, .345), (.320, .345)], BLACK)
        cover.stamp(bd(.055), .400, .470)
    elif i == 5:      # Startnummer 51 mit Zielflagge
        n = .021
        for a in range(24):
            for c in range(3):
                tank.poly([(.945-a*n, .690-c*n+.012), (.945-(a+1)*n, .690-c*n+.012), (.945-(a+1)*n, .690-(c+1)*n+.012), (.945-a*n, .690-(c+1)*n+.012)], WHITE if (a+c) % 2 else BLACK)
        tank.stamp(wm(.037), .720, .755)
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
        tank.stamp(wm(.030), .800, .765)
        cover.stamp(bd(.050), .440, .425)
    elif i == 7:      # Werkssport: weisses Feld
        tank.poly([(.945, .840), (.945, .690), (.700, .640), (.590, .840)], WHITE)
        tank.poly([(.700, .640), (.590, .840), (.560, .840), (.672, .634)], (24, 70, 160, 255))
        tank.poly([(.672, .634), (.560, .840), (.545, .840), (.655, .630)], RED)
        tank.stamp(wm(.034, fill=(200, 20, 16), edge=(250, 250, 250), shadow=None), .790, .750)
        cover.poly([(.640, .640), (.470, .640), (.360, .340), (.640, .340)], WHITE)
        cover.poly([(.470, .640), (.455, .640), (.345, .340), (.360, .340)], (24, 70, 160, 255))
        cover.poly([(.455, .640), (.445, .640), (.335, .340), (.345, .340)], RED)
        cover.text("SUHL", .520, .545, .030, BLACK)
        cover.stamp(bd(.050), .500, .470)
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


def decals(out):
    """256x256: oben Motorschild 'simson' (4:1), Mitte S51-Schild (3:1), unten IFA-Raute."""
    im = Image.new("RGB", (256, 256), (132, 132, 130))
    q = wordmark(38, fill=(30, 30, 30), edge=(30, 30, 30), shadow=None)
    q = q.resize((int(q.width*44/q.height), 44), Image.LANCZOS)
    im.paste(q, (128 - q.width//2, 10), q)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 64, 256, 150], fill=(14, 14, 15))
    b = badge(58, top=None)
    b = b.resize((int(b.width*70/b.height), 70), Image.LANCZOS)
    im.paste(b, (128 - b.width//2, 72), b)
    d.rectangle([0, 150, 256, 256], fill=(18, 18, 18))
    k = 4
    r = Image.new("RGB", (104*k, 104*k), (18, 18, 18))
    e = ImageDraw.Draw(r)
    c = 52*k
    e.polygon([(c, 3*k), (101*k, c), (c, 101*k), (3*k, c)], fill=(225, 225, 222))
    e.polygon([(c, 13*k), (91*k, c), (c, 91*k), (13*k, c)], fill=(18, 18, 18))
    f = ImageFont.truetype(FONT, 30*k)
    bb = e.textbbox((0, 0), "IFA", f)
    e.text((c - bb[2]/2, c - (bb[1]+bb[3])/2), "IFA", (225, 225, 222), f)
    im.paste(r.resize((104, 104), Image.LANCZOS), (76, 151))
    save(out, "decals", im, "DXT1")


DECAL_UV = {"engine": (0, 0, 256, 64), "s51": (30, 66, 226, 148), "ifa": (76, 151, 180, 255)}


def main(out):
    os.makedirs(out, exist_ok=True)
    palette(out)
    tiles(out)
    tyre(out)
    lights(out)
    dials(out)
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
    main(sys.argv[1])
