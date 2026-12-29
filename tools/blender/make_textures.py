"""Erzeugt Livery-Vorlage, vier Start-Designs und nahtloses Sichtcarbon als PNG.

    python3 tools/blender/make_textures.py assets/avarongt/textures      (braucht pillow + numpy)

Die Zonen kommen direkt aus avarongt_rig.py, Vorlage und livery_uv() koennen also nicht auseinanderlaufen.
"""
import ast
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
N, SS = 1024, 2  # Ausgabegroesse, Supersampling


def constants(*names):
    tree = ast.parse(open(os.path.join(HERE, "avarongt_rig.py"), encoding="utf-8").read())
    out = {}
    for node in tree.body:
        if isinstance(node, ast.Assign) and getattr(node.targets[0], "id", None) in names:
            out[node.targets[0].id] = ast.literal_eval(node.value)
    return out


C = constants("LIVERY_SPAN", "LIVERY_ZONES", "LIVERY_FRONT_SCALE", "WHEELBASE_HALF", "TYRE_RADIUS")
S = 1.0 / C["LIVERY_SPAN"]


def px(zone, x=0.0, y=0.0, z=0.0):
    """Weltkoordinate -> Pixel. Gleiche Formeln wie livery_uv()."""
    u0, v0 = C["LIVERY_ZONES"][zone]
    f = S * C["LIVERY_FRONT_SCALE"]
    u, v = {"left": (u0 + (2.40 - y) * S, v0 + z * S), "right": (u0 + (y + 2.50) * S, v0 + z * S),
            "top": (u0 + (2.40 - y) * S, v0 + (x + 1.0) * S),
            "front": (u0 + (1.0 - x) * f, v0 + z * f), "rear": (u0 + (x + 1.0) * f, v0 + z * f)}[zone]
    return u * N * SS, (1.0 - v) * N * SS


def canvas():
    return Image.new("RGBA", (N * SS, N * SS), (0, 0, 0, 0))


def poly(d, zone, pts, fill):
    d.polygon([px(zone, **p) for p in pts], fill=fill)


def disc(d, zone, r, fill, **at):
    cx, cy = px(zone, **at)
    k = r * S * N * SS * (C["LIVERY_FRONT_SCALE"] if zone in ("front", "rear") else 1.0)
    d.ellipse([cx - k, cy - k, cx + k, cy + k], fill=fill)
    return cx, cy, k


def save(img, path, size=N):
    # Farbe unter transparenten Pixeln mitskalieren wuerde dunkle Raender geben: vormultipliziert verkleinern
    a = np.asarray(img).astype(np.float32) / 255.0
    pre = np.dstack([a[..., :3] * a[..., 3:], a[..., 3:]])
    f = a.shape[0] // size
    small = pre.reshape(size, f, size, f, 4).mean((1, 3))
    alpha = small[..., 3:]
    rgb = np.where(alpha > 1e-4, small[..., :3] / np.maximum(alpha, 1e-4), 1.0)
    Image.fromarray((np.dstack([rgb, alpha]) * 255 + 0.5).astype(np.uint8), "RGBA").save(path, optimize=True)


def stripes():
    img = canvas()
    d = ImageDraw.Draw(img)
    for s in (-1, 1):
        for a, b, col in ((0.07, 0.29, (240, 240, 238, 255)), (0.32, 0.345, (226, 165, 28, 255))):
            poly(d, "top", [dict(x=s * a, y=2.40), dict(x=s * b, y=2.40), dict(x=s * b, y=-2.50), dict(x=s * a, y=-2.50)], col)
            for zone in ("front", "rear"):
                poly(d, zone, [dict(x=s * a, z=0.0), dict(x=s * b, z=0.0), dict(x=s * b, z=1.0), dict(x=s * a, z=1.0)], col)
    return img


def number():
    img = canvas()
    d = ImageDraw.Draw(img)
    white, black = (240, 240, 238, 255), (12, 12, 14, 255)
    for zone in ("left", "right"):
        poly(d, zone, [dict(y=-0.95, z=0.0), dict(y=-1.30, z=0.0), dict(y=-0.55, z=1.0), dict(y=-0.20, z=1.0)], white)
        poly(d, zone, [dict(y=-1.36, z=0.0), dict(y=-1.42, z=0.0), dict(y=-0.67, z=1.0), dict(y=-0.61, z=1.0)], (226, 165, 28, 255))
    for zone, at, r in (("left", dict(y=0.12, z=0.52), 0.25), ("right", dict(y=0.12, z=0.52), 0.25), ("top", dict(x=0.0, y=1.55), 0.30)):
        disc(d, zone, r, black, **at)
        cx, cy, k = disc(d, zone, r * 0.94, white, **at)
        font = ImageFont.load_default(size=int(k * 1.25))
        if zone == "top":  # auf der Haube von vorne lesbar
            t = Image.new("RGBA", (int(k * 2), int(k * 2)), (0, 0, 0, 0))
            ImageDraw.Draw(t).text((k, k), "07", font=font, fill=black, anchor="mm", stroke_width=int(k * .045))
            t = t.rotate(-90)
            img.alpha_composite(t, (int(cx - k), int(cy - k)))
        else:
            d.text((cx, cy), "07", font=font, fill=black, anchor="mm", stroke_width=int(k * .045))
    return img


def twill(size, tows):
    """2x2-Koeper: Schuss/Kette-Muster und Hoehenprofil. Nahtlos, wenn tows durch 4 teilbar ist."""
    c = (np.arange(size) + 0.5) * tows / size
    x, y = np.meshgrid(c, c)
    over = ((np.floor(x) + np.floor(y)) % 4) < 2
    across = np.where(over, y % 1.0, x % 1.0) - 0.5
    return over, np.cos(across * math.pi)


def carbon_accents():
    mask = Image.new("L", (N * SS, N * SS), 0)
    d = ImageDraw.Draw(mask)
    for zone in ("left", "right"):
        d.polygon([px(zone, y=y, z=z) for y, z in ((1.02, 0.0), (1.02, 0.30), (-0.30, 0.36), (-1.05, 0.62), (-1.05, 0.0))], fill=235)
    d.polygon([px("top", x=x, y=y) for x, y in ((-0.20, 2.40), (-0.36, 0.80), (0.36, 0.80), (0.20, 2.40))], fill=235)
    over, h = twill(N * SS, 256)
    g = np.where(over, 34, 16) * (0.55 + 0.45 * h)
    rgb = np.repeat(g[..., None], 3, 2).astype(np.uint8)
    return Image.fromarray(np.dstack([rgb, np.asarray(mask)]), "RGBA")


def template():
    img = Image.new("RGBA", (N * SS, N * SS), (24, 24, 28, 255))
    d = ImageDraw.Draw(img)
    font = ImageFont.load_default(size=22 * SS)
    line = (110, 200, 255, 255)
    for zone, (a, b) in {"left": (dict(y=2.40, z=1.24), dict(y=-2.50, z=0)), "right": (dict(y=-2.50, z=1.24), dict(y=2.40, z=0)),
                         "top": (dict(x=1.0, y=2.40), dict(x=-1.0, y=-2.50)), "front": (dict(x=1.0, z=1.2), dict(x=-1.0, z=0)),
                         "rear": (dict(x=-1.0, z=1.2), dict(x=1.0, z=0))}.items():
        d.rectangle([*px(zone, **a), *px(zone, **b)], fill=(40, 40, 48, 255), outline=line, width=2 * SS)
        x, y = px(zone, **a)
        d.text((x + 8 * SS, y + 6 * SS), {"left": "LINKS", "right": "RECHTS", "top": "OBEN", "front": "FRONT", "rear": "HECK"}[zone], font=font, fill=line)
    for zone in ("left", "right"):
        for yw in (C["WHEELBASE_HALF"], -C["WHEELBASE_HALF"]):
            disc(d, zone, C["TYRE_RADIUS"], (16, 16, 18, 255), y=yw, z=C["TYRE_RADIUS"])
        for yl in (0.74, -0.59):
            d.line([px(zone, y=yl, z=0.14), px(zone, y=yl, z=0.86)], fill=(200, 200, 205, 255), width=2 * SS)
    for yl in (0.845, -1.67):
        d.line([px("top", x=-0.76, y=yl), px("top", x=0.76, y=yl)], fill=(200, 200, 205, 255), width=2 * SS)
    return img


def carbon_maps(out, size=512, tows=32):
    over, h = twill(size, tows)
    tone = np.where(over, 44, 24) * (0.60 + 0.40 * h)
    Image.fromarray(np.repeat(tone[..., None], 3, 2).astype(np.uint8), "RGB").save(f"{out}/avarongt_carbon_d.png", optimize=True)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 1.2
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 1.2
    n = np.dstack([-dx, dy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(f"{out}/avarongt_carbon_n.png", optimize=True)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    Image.new("RGBA", (64, 64), (255, 255, 255, 0)).save(f"{out}/avarongt_sign_1.png")  # "Ohne Design"
    for i, fn in ((2, stripes), (3, number), (4, carbon_accents)):
        save(fn(), f"{out}/avarongt_sign_{i}.png")
    save(template(), f"{out}/avarongt_livery_template.png")
    carbon_maps(out)
    print("Texturen geschrieben nach", out)
