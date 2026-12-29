"""Zeichnet alle Texturen ausser Carbon und Designs (die kommen aus make_textures.py)."""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
RED, WHITE, GREY = (226, 26, 36), (235, 240, 245), (120, 130, 140)


def font(s):
    return ImageFont.truetype(BOLD, s) if os.path.exists(BOLD) else ImageFont.load_default(s)


def noise(size, blur, seed):
    """Kachelbares Rauschen, Mittelwert 0, Streuung 1."""
    f = np.fft.fft2(np.random.default_rng(seed).normal(size=(size, size)))
    k = np.fft.fftfreq(size)[:, None] ** 2 + np.fft.fftfreq(size)[None] ** 2
    a = np.real(np.fft.ifft2(f * np.exp(-k * (blur * 2 * math.pi) ** 2 / 2)))
    return (a - a.mean()) / a.std()


def normal_map(h, strength):
    dx, dy = np.roll(h, -1, 1) - np.roll(h, 1, 1), np.roll(h, -1, 0) - np.roll(h, 1, 0)
    n = np.dstack([-dx * strength, dy * strength, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return Image.fromarray(((n * .5 + .5) * 255).astype(np.uint8), "RGB")


def tone(rgb, var):
    return Image.fromarray(np.clip(np.array(rgb, float)[None, None] * (1 + var[..., None]), 0, 255).astype(np.uint8), "RGB")


def leather_height(n=512):
    """Lederkorn: Zellen mit weichen Furchen (Abstand zum naechsten und zweitnaechsten Punkt)."""
    rng = np.random.default_rng(4)
    p = rng.random((3200, 2)) * n
    best = np.full((2, n, n), 1e9)
    yy, xx = np.mgrid[0:n, 0:n]
    r = 40
    for x, y in p:
        ix, iy = (np.arange(int(x) - r, int(x) + r) % n), (np.arange(int(y) - r, int(y) + r) % n)
        gy, gx = np.ix_(iy, ix)
        dx, dy = np.arange(int(x) - r, int(x) + r) - x, np.arange(int(y) - r, int(y) + r) - y
        d = np.sqrt(dx[None] ** 2 + dy[:, None] ** 2)
        a, b = best[0][gy, gx], best[1][gy, gx]
        best[1][gy, gx] = np.where(d < a, a, np.minimum(b, d))
        best[0][gy, gx] = np.minimum(a, d)
    return .55 + .45 * np.clip((best[1] - best[0]) / 4.5, 0, 1) ** .6


def tyre(out, w=1024, h=512):
    """Obere Haelfte Laufflaeche (Umfang 1/8), untere Haelfte Flanke (halber Umfang)."""
    s = 2
    height = Image.new("L", (w * s, h * s), 128)
    d = ImageDraw.Draw(height)
    H = h * s // 2
    for i in range(0, 16):                                 # Profil: V-foermige Bloecke
        x = i * w * s // 16
        for a, b, k in ((.03, .24, 1), (.30, .47, 1), (.53, .70, -1), (.76, .97, -1)):
            off = 26 * s * k
            pts = [(x, a * H if k > 0 else b * H), (x + 7 * s, a * H if k > 0 else b * H), (x + off + 7 * s, b * H if k > 0 else a * H), (x + off, b * H if k > 0 else a * H)]
            for m in (-w * s, 0, w * s):
                d.polygon([(px + m, py) for px, py in pts], fill=10)
    d.rectangle([0, H, w * s, h * s], fill=110)
    for y in (H + 14 * s, H + 22 * s, h * s - 26 * s, h * s - 16 * s):
        d.rectangle([0, y, w * s, y + 3 * s], fill=165)
    for i in range(0, w * s, 8 * s):                       # feine Riffelung am Aussenring
        d.line([(i, H + 27 * s), (i + 6 * s, H + 50 * s)], fill=140, width=2 * s)
    text = Image.new("L", (w * s, h * s), 0)
    t = ImageDraw.Draw(text)
    t.text((60 * s, H + 92 * s), "AVARON", font=font(58 * s), fill=255)
    t.text((420 * s, H + 104 * s), "SPORT GT", font=font(38 * s), fill=255)
    t.text((770 * s, H + 104 * s), "265/35 R20  99Y", font=font(26 * s), fill=255)
    hgt = np.maximum(np.asarray(height, float), np.asarray(text, float) * .8)
    hgt = np.asarray(Image.fromarray(hgt.astype(np.uint8)).resize((w, h), Image.LANCZOS), float) / 255
    txt = np.asarray(text.resize((w, h), Image.LANCZOS), float) / 255
    base = 24 + hgt * 14 + noise(1024, 1.2, 1)[:h] * 1.6
    base = base * (1 - txt) + 98 * txt
    Image.fromarray(np.repeat(np.clip(base, 0, 255)[..., None], 3, 2).astype(np.uint8), "RGB").save(f"{out}/avarongt_tyre.png", optimize=True)
    normal_map(hgt, 3.0).save(f"{out}/avarongt_tyre_n.png", optimize=True)


def cluster(out, W=1024, H=346, s=2):
    im = Image.new("RGB", (W * s, H * s), (4, 6, 9))
    d = ImageDraw.Draw(im)
    p = lambda *a: [v * s for v in a]
    cx, cy, r = 512, 196, 158
    for i in range(0, 61):
        a = math.radians(150 + i * 4)
        big = i % 6 == 0
        c = RED if i >= 48 else WHITE
        r0 = r - (26 if big else 14)
        d.line(p(cx + math.cos(a) * r0, cy + math.sin(a) * r0, cx + math.cos(a) * r, cy + math.sin(a) * r), fill=c, width=(5 if big else 2) * s)
        if big and i < 60:
            d.text(p(cx + math.cos(a) * (r - 44), cy + math.sin(a) * (r - 44)), str(i // 6), font=font(20 * s), fill=c, anchor="mm")
    d.arc(p(cx - r - 10, cy - r - 10, cx + r + 10, cy + r + 10), 150, 262, fill=RED, width=7 * s)
    d.text(p(cx, cy - 12), "142", font=font(78 * s), fill=WHITE, anchor="mm")
    d.text(p(cx, cy + 40), "km/h", font=font(20 * s), fill=GREY, anchor="mm")
    d.text(p(cx, cy + 92), "4", font=font(54 * s), fill=RED, anchor="mm")
    d.text(p(60, 40), "SPORT", font=font(30 * s), fill=RED)
    for j, (n, v, f) in enumerate((("ÖL", "96 °C", .62), ("LADEDRUCK", "1,2 bar", .74), ("TANK", "68 %", .68))):
        y = 108 + j * 70
        d.text(p(60, y), n, font=font(17 * s), fill=GREY)
        d.text(p(300, y), v, font=font(20 * s), fill=WHITE, anchor="ra")
        d.rounded_rectangle(p(60, y + 30, 300, y + 38), 4 * s, fill=(30, 36, 42))
        d.rounded_rectangle(p(60, y + 30, 60 + 240 * f, y + 38), 4 * s, fill=RED if j == 1 else WHITE)
    d.text(p(964, 40), "21:48", font=font(30 * s), fill=WHITE, anchor="ra")
    d.ellipse(p(748, 108, 928, 288), outline=(52, 60, 68), width=3 * s)
    d.line(p(748, 198, 928, 198), fill=(52, 60, 68), width=2 * s)
    d.line(p(838, 108, 838, 288), fill=(52, 60, 68), width=2 * s)
    d.ellipse(p(862, 160, 886, 184), fill=RED)
    d.text(p(838, 306), "0,64 G", font=font(18 * s), fill=GREY, anchor="ma")
    im.resize((1024, 512), Image.LANCZOS).save(f"{out}/avarongt_screen.png", optimize=True)


def media(out, W=1024, H=512, s=2):
    im = Image.new("RGB", (W * s, H * s), (6, 8, 11))
    d = ImageDraw.Draw(im)
    p = lambda *a: [v * s for v in a]
    d.text(p(36, 26), "AVARON", font=font(28 * s), fill=WHITE)
    d.text(p(988, 28), "21:48   18 °C", font=font(24 * s), fill=GREY, anchor="ra")
    d.rounded_rectangle(p(36, 84, 640, 476), 22 * s, fill=(16, 21, 27))
    rng = np.random.default_rng(8)
    for i in range(9):
        d.line(p(36, 110 + i * 44, 640, 84 + i * 48 + rng.integers(-20, 20)), fill=(36, 44, 53), width=5 * s)
        d.line(p(70 + i * 68, 84, 60 + i * 70 + rng.integers(-20, 20), 476), fill=(36, 44, 53), width=5 * s)
    d.line(p(120, 470, 180, 330, 330, 300, 360, 190, 560, 150), fill=RED, width=10 * s, joint="curve")
    d.polygon(p(160, 340, 180, 300, 200, 340, 180, 330), fill=WHITE)
    for j, (n, v) in enumerate((("FAHRMODUS", "Sport"), ("FLÜGEL", "Automatik"), ("AUSPUFF", "Offen"))):
        y = 84 + j * 134
        d.rounded_rectangle(p(664, y, 988, y + 122), 18 * s, fill=(60, 10, 14) if j == 0 else (16, 21, 27))
        d.text(p(690, y + 24), n, font=font(18 * s), fill=GREY)
        d.text(p(690, y + 54), v, font=font(36 * s), fill=WHITE)
    im.resize((W // 2, H // 2), Image.LANCZOS).save(f"{out}/avarongt_media.png", optimize=True)


def plate(out):
    """Nur fuer die Renderbilder. Im Spiel zeichnet der Kennzeichen-Shader das echte Spielerkennzeichen."""
    im = Image.new("RGB", (1024, 424), (226, 228, 230))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([12, 12, 1011, 411], 40, outline=(24, 26, 34), width=10)
    d.text((512, 74), "LOS SANTOS", font=font(62), fill=(168, 22, 30), anchor="mm")
    d.text((512, 250), "AVR 871", font=font(196), fill=(22, 26, 44), anchor="mm")
    im.resize((512, 256), Image.LANCZOS).save(f"{out}/avarongt_plate.png", optimize=True)


def swatches(out):
    """Einfarbige Kleinsttexturen fuer Shader, deren Farbe nur ueber die Textur kommt."""
    for n, c in {"gloss": (10, 10, 11, 255), "metal": (150, 150, 154, 255), "led": (232, 244, 255, 255), "led_red": (255, 24, 16, 255),
                 "led_amber": (255, 140, 20, 255), "lens": (225, 235, 245, 28), "lens_red": (120, 6, 8, 150), "glass": (10, 13, 15, 165)}.items():
        im = Image.new("RGBA", (16, 16), c)
        (im if c[3] < 255 else im.convert("RGB")).save(f"{out}/avarongt_{n}.png")


def main(out):
    os.makedirs(out, exist_ok=True)
    h = leather_height()
    normal_map(h, .9).save(f"{out}/avarongt_leather_n.png", optimize=True)
    v = (h - h.mean()) * .35 + noise(512, 24, 2) * .03
    tone((40, 39, 39), v).save(f"{out}/avarongt_leather.png", optimize=True)
    tone((122, 20, 24), v).save(f"{out}/avarongt_leather_red.png", optimize=True)
    tone((27, 27, 28), noise(256, 1.1, 3) * .10).save(f"{out}/avarongt_plastic.png", optimize=True)
    tyre(out)
    cluster(out)
    media(out)
    plate(out)
    swatches(out)


if __name__ == "__main__":
    main(sys.argv[1])
