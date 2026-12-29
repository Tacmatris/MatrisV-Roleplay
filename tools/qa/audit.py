#!/usr/bin/env python3
"""Audit fuer den AVARON GT und alle Add-on-Fahrzeuge daneben (nur Python-Standardbibliothek).

    python3 tools/qa/audit.py resources

Prueft Metas, Querverweise, Modkit-Kollisionen, fehlende Streaming-Dateien, LOD-Paare und den echten
VRAM-Bedarf aus dem RSC7-Header. Exit-Code 1 bei Fehlern
oder solange Streaming-Dateien fehlen.
"""
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zlib
from collections import defaultdict
from pathlib import Path

CAR = "avarongt"
MB = 1024 * 1024
YTD_TARGET, YTD_LIMIT = 8 * MB, 16 * MB
# Hoechste Modkit-ID, die auch aeltere Spielstaende sicher uebertragen
KIT_MAX = 1023

errors, warnings, absent = 0, 0, 0


def out(level, text):
    global errors, warnings
    errors += level == "FEHLER"
    warnings += level == "WARNUNG"
    print(f"[{level:7}] {text}")


def page_bytes(flags):
    """Groesse aus RSC7-Seitenflags (gleiches Verfahren wie CodeWalker)."""
    parts = ((27, 1, 0), (26, 1, 1), (25, 1, 2), (24, 1, 3), (17, 0x7F, 4), (11, 0x3F, 5), (7, 0xF, 6), (5, 3, 7), (4, 1, 8))
    return (0x200 << (flags & 0xF)) * sum(((flags >> shift) & mask) << mul for shift, mask, mul in parts)


def rsc7(path):
    """(RAM, VRAM) in Byte oder None, wenn keine kompilierte Ressource."""
    with open(path, "rb") as f:
        head = f.read(16)
    if len(head) < 16 or head[:4] != b"RSC7":
        return None
    _, sys_flags, gfx_flags = struct.unpack("<III", head[4:])
    return page_bytes(sys_flags), page_bytes(gfx_flags)


def parse(path):
    try:
        return ET.parse(path).getroot()
    except ET.ParseError as e:
        out("FEHLER", f"{path}: kein gueltiges XML ({e})")


def text(node, tag):
    return (node.findtext(tag) or "").strip()


def check_kits(root):
    kits, lights = defaultdict(set), defaultdict(set)
    for p in root.rglob("carcols*.meta"):
        x = parse(p)
        if x is None:
            continue
        for store, tag in ((kits, "Kits"), (lights, "Lights")):
            for item in x.findall(f"{tag}/Item"):
                node = item.find("id")
                if node is not None:
                    store[int(node.get("value"))].add(str(p.relative_to(root)))
    for label, store in (("Modkit", kits), ("Lichtprofil", lights)):
        for i, files in sorted(store.items()):
            if len(files) > 1:
                out("FEHLER", f"{label}-ID {i} mehrfach vergeben: {', '.join(sorted(files))}")
            if label == "Modkit" and i > KIT_MAX:
                out("WARNUNG", f"Modkit-ID {i} liegt ueber {KIT_MAX}: {', '.join(files)}")
    out("OK", f"{len(kits)} Modkits und {len(lights)} Lichtprofile geprueft")


def check_car(res):
    global absent
    data, stream = res / "data", res / "stream"
    metas = {n: parse(data / f"{n}.meta") for n in ("vehicles", "handling", "carcols", "carvariations")}
    if None in metas.values():
        return
    veh = metas["vehicles"].find("InitDatas/Item")
    model, txd = text(veh, "modelName"), text(veh, "txdName")
    handling = metas["handling"].find("HandlingData/Item")
    var = metas["carvariations"].find("variationData/Item")
    kit = metas["carcols"].find("Kits/Item")
    light = metas["carcols"].find("Lights/Item/id").get("value")

    for label, a, b in (
        ("handlingId", text(veh, "handlingId"), text(handling, "handlingName")),
        ("Variation modelName", text(var, "modelName"), model),
        ("Modkit", text(var, "kits/Item"), text(kit, "kitName")),
        ("Modkit-ID im Namen", text(kit, "kitName").split("_")[0], kit.find("id").get("value")),
        ("Lichtprofil", var.find("lightSettings").get("value"), light),
    ):
        out("OK" if a == b else "FEHLER", f"{label}: {a}" + ("" if a == b else f" passt nicht zu {b}"))

    n_liv = min(sum(i.get("value") == "true" for i in c.findall("liveries/Item")) for c in var.findall("colors/Item"))
    names = len(kit.findall("liveryNames/Item"))
    has_flag = "FLAG_HAS_LIVERY" in text(veh, "flags").split()
    out("OK" if n_liv == names and has_flag else "FEHLER", f"{n_liv} Liveries aktiv, {names} benannt, FLAG_HAS_LIVERY {'gesetzt' if has_flag else 'fehlt'}")

    up = float(handling.find("fSuspensionUpperLimit").get("value"))
    tmin, tmax = (float(handling.find(f"fTractionCurve{k}").get("value")) for k in ("Min", "Max"))
    out("OK" if tmin <= tmax else "FEHLER", f"Traktion min {tmin} <= max {tmax}")
    out("OK" if up <= 0.08 else "WARNUNG", f"Einfederweg {up * 100:.0f} cm bei 10 cm Splitter-Freigang")

    # Streaming-Dateien
    want = [f"{model}.yft", f"{model}_hi.yft", f"{txd}.ytd"]
    want += [f"{text(m, 'modelName')}.yft" for m in kit.findall("visibleMods/Item")]
    cfg = (res / "config.lua").read_text(encoding="utf-8")
    if re.search(r"backend\s*=\s*'prop'", cfg):
        prop = re.search(r"propModel\s*=\s*'([^']+)'", cfg).group(1)
        want += [f"{prop}.ydr", "avarongt_props.ytyp"]
    have = {p.name.lower() for p in stream.rglob("*") if p.is_file()}
    missing = [w for w in want if w.lower() not in have]
    if missing:
        absent = len(missing)
        out("FEHLT", f"{len(missing)} von {len(want)} Streaming-Dateien: " + ", ".join(missing))
    else:
        out("OK", "Alle Streaming-Dateien vorhanden")

    ytd = next((p for p in stream.rglob("*") if p.name.lower() == f"{txd}.ytd"), None)
    if ytd and rsc7(ytd):
        raw = zlib.decompressobj(-15).decompress(ytd.read_bytes()[16:]).lower()
        gone = [n for n in (f"{txd}_sign_{i + 1}" for i in range(n_liv)) if n.encode() + b"\0" not in raw]
        out("FEHLER" if gone else "OK", "Livery-Texturen in der .ytd: " + (", ".join(gone) + " fehlen" if gone else "vollstaendig"))

    manifest = (res / "fxmanifest.lua").read_text(encoding="utf-8")
    active = "\n".join(line.split("--")[0] for line in manifest.splitlines())
    for ref in sorted(set(re.findall(r"'([\w./]+\.(?:lua|meta|html|css|js|rel|awc))'", active))):
        if not (res / ref).is_file():
            out("FEHLER", f"fxmanifest verweist auf fehlende Datei {ref}")


def check_stream(root):
    total = 0
    for p in sorted(root.rglob("*")):
        if p.suffix.lower() not in (".ytd", ".yft", ".ydr"):
            continue
        size = rsc7(p)
        rel = p.relative_to(root)
        if size is None:
            out("FEHLER", f"{rel}: keine kompilierte RSC7-Datei (verschluesselt, XML oder umbenannt?)")
            continue
        vram = size[1]
        total += vram
        level = "FEHLER" if vram > YTD_LIMIT else "WARNUNG" if vram > YTD_TARGET else "OK"
        if level != "OK" or CAR in p.name.lower():
            out(level, f"{rel}: {vram / MB:.1f} MB VRAM, {size[0] / MB:.1f} MB RAM, {p.stat().st_size / MB:.1f} MB Datei")
    if total:
        out("OK", f"Summe VRAM aller gestreamten Fahrzeugdateien: {total / MB:.0f} MB")


def main():
    root = Path(sys.argv[1] if len(sys.argv) > 1 else "resources").resolve()
    cars = [p.parent for p in root.rglob("fxmanifest.lua") if p.parent.name == CAR]
    if not cars:
        sys.exit(f"Ressource {CAR} nicht unter {root} gefunden")
    check_car(cars[0])
    check_kits(root)
    check_stream(root)
    print(f"\n{errors} Fehler, {warnings} Warnungen")
    if absent:
        print(f"Noch nicht spielbar: {absent} Modell-/Texturdateien fehlen in stream/")
    sys.exit(1 if errors or absent else 0)


if __name__ == "__main__":
    main()
