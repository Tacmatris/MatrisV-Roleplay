#!/usr/bin/env python3
"""Baut alle Dateien in stream/ aus dem Blender-Modell.

  python tools/build/stream.py --cwtool pfad/cwtool.dll [--work ordner] [--only textures,lods,export,pack]

Voraussetzungen: `pip install bpy pillow numpy szio`, Sollumz ab 2.9 (BLENDER_USER_SCRIPTS zeigt auf den
Ordner mit addons/sollumz), .NET 8 und das Hilfsprogramm aus tools/build/cwtool.
"""
import argparse
import concurrent.futures as cf
import os
import struct
import subprocess
import sys
import tempfile
from io import BytesIO
from pathlib import Path
from xml.sax.saxutils import escape

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
BL, TEX = ROOT / "tools/blender", ROOT / "assets/avarongt/textures"
STREAM = ROOT / "resources/[vehicles]/avarongt/stream"
DXT5 = {"avarongt_sign_1", "avarongt_sign_2", "avarongt_sign_3", "avarongt_sign_4", "avarongt_lens", "avarongt_lens_red"}
SKIP = {"avarongt_livery_template", "avarongt_glass", "avarongt_plate"}      # nur Vorlage bzw. nur fuer Renderbilder
FLAT = {"avarongt_white": (255, 255, 255), "avarongt_flat_n": (128, 128, 255), "avarongt_matt": (28, 28, 28),
        "avarongt_carbon_s": (105, 105, 105), "avarongt_gloss_s": (150, 150, 150), "avarongt_rim_s": (100, 145, 125), "avarongt_metal_s": (175, 175, 175), "avarongt_chrome_s": (225, 225, 225)}


def dds(im, fmt):
    """DDS mit vollstaendiger Mip-Kette bis 4 Pixel."""
    im = im.convert("RGBA" if fmt == "DXT5" else "RGB")
    levels, head, (w, h) = [], None, im.size
    while True:
        b = BytesIO()
        im.save(b, "DDS", pixel_format=fmt)
        head = head or bytearray(b.getvalue()[:128])
        levels.append(b.getvalue()[128:])
        if min(im.size) <= 4:
            break
        im = im.resize((max(4, im.width // 2), max(4, im.height // 2)), Image.BOX)
    flags = struct.unpack_from("<I", head, 8)[0] | 0x20000
    struct.pack_into("<I", head, 8, flags)
    struct.pack_into("<I", head, 28, len(levels))
    struct.pack_into("<I", head, 108, 0x401008)
    return bytes(head) + b"".join(levels), len(levels)


def textures(work):
    d = work / "ytd"
    d.mkdir(parents=True, exist_ok=True)
    items = {p.stem: Image.open(p) for p in sorted(TEX.glob("*.png")) if p.stem not in SKIP}
    items |= {n: Image.new("RGB", (8, 8), c) for n, c in FLAT.items()}
    xml, total = [], 0
    for n, im in sorted(items.items()):
        fmt = "DXT5" if n in DXT5 else "DXT1"
        data, mips = dds(im, fmt)
        (d / f"{n}.dds").write_bytes(data)
        total += len(data)
        xml.append(f' <Item>\n  <Name>{escape(n)}</Name>\n  <Unk32 value="0" />\n  <Usage>{"NORMAL" if n.endswith("_n") else "DIFFUSE"}</Usage>\n  <UsageFlags>0</UsageFlags>\n'
                   f'  <ExtraFlags value="0" />\n  <Width value="{im.width}" />\n  <Height value="{im.height}" />\n  <MipLevels value="{mips}" />\n'
                   f'  <Format>D3DFMT_{fmt}</Format>\n  <FileName>{escape(n)}.dds</FileName>\n </Item>')
    (work / "xml").mkdir(exist_ok=True)
    (work / "xml/avarongt.ytd.xml").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<TextureDictionary>\n' + "\n".join(xml) + "\n</TextureDictionary>\n", encoding="utf-8")
    print(f"{len(items)} Texturen, {total / 1048576:.1f} MB im Grafikspeicher")


def parallel(cmds, workers=4):
    def run(c):
        r = subprocess.run([str(x) for x in c], capture_output=True, text=True)
        tail = [l for l in r.stdout.splitlines() if l.startswith(("Hinweis", "Dreiecke", "geschrieben", "Modell", "Fluegel", "mods:")) or "Teile," in l]
        if r.returncode:
            raise SystemExit(f"Fehler in {' '.join(map(str, c))}\n{r.stdout[-1500:]}{r.stderr[-3000:]}")
        return tail
    with cf.ThreadPoolExecutor(workers) as ex:
        for lines in ex.map(run, cmds):
            print("\n".join(lines))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cwtool", required=True)
    ap.add_argument("--work", default=os.path.join(tempfile.gettempdir(), "avarongt-build"))
    ap.add_argument("--only", default="textures,lods,export,pack")
    a = ap.parse_args()
    work, steps = Path(a.work).resolve(), a.only.split(",")
    work.mkdir(parents=True, exist_ok=True)
    if "textures" in steps:
        textures(work)
    if "lods" in steps:
        parallel([[sys.executable, BL / "avarongt_lods.py", s, work / "lod"] for s in ("vh", "h", "mods", "m", "l", "vl")])
    if "export" in steps:
        parallel([[sys.executable, BL / "avarongt_export.py", work / "lod", work / "xml", s] for s in ("car", "mods", "wing")])
    if "pack" in steps:
        STREAM.mkdir(parents=True, exist_ok=True)
        jobs = [(p, work / "ytd") for p in sorted((work / "xml").glob("*.xml"))] + [(ROOT / "assets/avarongt/source/avarongt_props.ytyp.xml", work)]
        parallel([["dotnet", a.cwtool, "tobin", p, STREAM, t] for p, t in jobs])
        for p in sorted(STREAM.glob("*.y*")):
            print(f"{p.name:34}{p.stat().st_size / 1024:9.0f} KB")


if __name__ == "__main__":
    main()
