#!/usr/bin/env python3
"""Prueft das Ergebnis von convert.py gegen die Quelle.

    python verify.py libertyv.zip <ausgabe>/liberty-island

Jedes geaenderte 32-Bit-Wort in Ymaps und Kollisionen muss exakt der Verschiebung
entsprechen (Ausnahme: LOD-Distanzen/Streaming-Bereich), alles andere bitgleich sein.
"""
import collections
import os
import re
import struct
import sys
from multiprocessing import Pool

import convert as c

TOLERANCE = 0.002   # Rundung von float32 bei Koordinaten bis 16000


def diff(old, new):
    a, b = memoryview(old).cast("I"), memoryview(new).cast("I")
    return [i * 4 for i in range(len(a)) if a[i] != b[i]]


def f32(d, o, n=1):
    return struct.unpack_from("<%df" % n, d, o)


def shifted(old, new, o, delta):
    return abs(f32(new, o)[0] - f32(old, o)[0] - delta) <= TOLERANCE


def check_ybn(args):
    path, candidates, dx, dy = args
    name = os.path.basename(path)
    new = c.rsc_load(open(path, "rb").read())[1]
    result = None
    for cand in candidates:
        old = c.rsc_load(c.SRC.read(cand))[1]
        if len(old) != len(new):
            continue
        words = diff(old, new)
        if not words:
            result = "lokal"
            break
        if new[0x50:0x5C] == new[0x40:0x4C]:    # reparierter Mittelpunkt
            words = [o for o in words if o not in (0x50, 0x54, 0x58)]
        if all(shifted(old, new, o, dx) or (dy and shifted(old, new, o, dy)) for o in words):
            result = "verschoben"
            break
    if not result:
        return name, None, ["keine passende Quelle"]
    errors, box = [], f32(new, 0x30, 2) + f32(new, 0x20, 2)
    if result == "verschoben" and not all(
            l <= v <= h for l, v, h in zip(f32(new, 0x30, 3), f32(new, 0x50, 3), f32(new, 0x20, 3))):
        errors.append("Mittelpunkt ausserhalb der Box")
    # Vertices muessen in der Bounding-Box ihres Bounds und in der BVH liegen.
    children = [c.ptr(c.u64(new, c.ptr(c.u64(new, 0x70)) + 8 * i)) for i in range(struct.unpack_from("<H", new, 0xA0)[0])]
    verts = 0
    for o in children:
        if not o:
            continue
        q, center = f32(new, o + 0x90, 3), f32(new, o + 0xA0, 3)
        hi, lo = f32(new, o + 0x20, 3), f32(new, o + 0x30, 3)
        n = c.u32(new, o + 0xD0)
        v = struct.unpack_from("<%dh" % (3 * n), new, c.ptr(c.u64(new, o + 0xB0)))
        verts += n
        for axis in range(3):
            s = v[axis::3]
            if min(s) * q[axis] + center[axis] < lo[axis] - 0.5 or max(s) * q[axis] + center[axis] > hi[axis] + 0.5:
                errors.append("Vertices ausserhalb der Box")
        if new[o + 0x10] == 8:
            b = c.ptr(c.u64(new, o + 0x130))
            if max(abs(p - r) for p, r in zip(f32(new, b + 0x20, 3), lo)) > 1:
                errors.append("BVH passt nicht zur Box")
    return name, (result, box, verts), errors


def check_ymap(args):
    path, source, dx, dy, cap = args
    name = os.path.basename(path)
    old, new = c.rsc_load(c.SRC.read(source))[1], c.rsc_load(open(path, "rb").read())[1]
    if len(old) != len(new):
        return name, None, ["Groesse geaendert"]
    m = c.Meta(new)
    errors, allowed = [], {}
    r = m.root
    for o in (64, 80):
        allowed[r + o], allowed[r + o + 4] = dx, dy
    for o in (32, 36, 40, 48, 52, 56):
        allowed[r + o] = None
    ents = list(m.pointers(r + 96))
    for _, o in ents:
        allowed[o + 32], allowed[o + 36] = dx, dy
        allowed[o + 76] = allowed[o + 80] = allowed[o + 8] = None
        if f32(new, o + 76)[0] > cap:
            errors.append("LOD-Distanz zu gross")
        if c.u32(old, o + 8) != c.u32(new, o + 8) and c.u32(old, o + 8) not in c.RENAME_HASH:
            errors.append("Archetyp geaendert")
    a, n = m.array(r + 240)
    for i in range(n):
        allowed[a + 80 * i + 16], allowed[a + 80 * i + 20] = dx, dy
    changed = set(diff(old, new))
    for o in changed:
        if o not in allowed:
            errors.append("unerwartete Aenderung bei 0x%x" % o)
    for o, delta in allowed.items():
        if delta is not None and not shifted(old, new, o, delta):
            errors.append("falsch verschoben bei 0x%x" % o)
    pos = [f32(new, o + 32, 2) for _, o in ents]
    return name, (f32(new, r + 32, 2) + f32(new, r + 48, 2), f32(new, r + 64, 2) + f32(new, r + 80, 2), pos,
                  {c.u32(new, o + 8) for _, o in ents}, n), errors


def main():
    source, out = sys.argv[1:3]
    cfg = open(os.path.join(out, "config.lua")).read()
    dx, dy = (int(float(v)) for v in re.search(r"offset = vector3\(([-\d.]+), ([-\d.]+)", cfg).groups())
    box = [float(v) for v in re.search(r"bounds = \{([^}]+)\}", cfg)[1].split(",")]
    cap = 20000 if len(sys.argv) < 4 else int(sys.argv[3])
    src = collections.defaultdict(list)
    for n in c.Source(source).names():
        if "/stream/" in "/" + n:
            src[n.rsplit("/", 1)[-1].lower()].append(n)
    files = {}
    for d, _, fs in os.walk(os.path.join(out, "stream")):
        for f in fs:
            if f.lower() in files:
                sys.exit("Dateiname doppelt: " + f)
            files[f.lower()] = os.path.join(d, f)
    of = lambda e: [(k, p) for k, p in files.items() if k.endswith("." + e)]
    problems = []
    with Pool(None, c.init_worker, (source,)) as pool:
        ymaps = pool.map(check_ymap, [(p, src[k][0], dx, dy, cap) for k, p in of("ymap")], 8)
        ybns = pool.map(check_ybn, [(p, src[k], dx, dy) for k, p in of("ybn")], 4)
    for name, _, errors in ymaps + ybns:
        problems += ["%s: %s" % (name, e) for e in sorted(set(errors))]

    inside = lambda b: b[0] >= box[0] and b[1] >= box[1] and b[2] <= box[2] and b[3] <= box[3]
    area, used, ents, cars = {}, set(), 0, 0
    for name, r, _ in ymaps:
        if not r:
            continue
        stream, _, pos, hashes, n = r
        used |= hashes
        ents += len(pos)
        cars += n
        if pos:
            x, y = zip(*pos)
            b = (min(x), min(y), max(x), max(y))
            if not inside(b):
                problems.append("%s: Objekte ausserhalb der Insel %s" % (name, b))
            key = re.split(r"[_.]", name)[0]
            o = area.get(key, b)
            area[key] = (min(o[0], b[0]), min(o[1], b[1]), max(o[2], b[2]), max(o[3], b[3]))
        if stream[0] < 4500 and stream[1] < 8000 and stream[3] > -4000:
            problems.append("%s: wird schon in Los Santos geladen %s" % (name, stream))
        if max(map(abs, stream)) > c.WORLD_LIMIT:
            problems.append("%s: Streaming-Bereich ueber dem Weltrand" % name)
    kinds, verts, matched = collections.Counter(), 0, 0
    for name, r, _ in ybns:
        if not r:
            continue
        kinds[r[0]] += 1
        verts += r[2]
        if r[0] == "verschoben":
            if not inside(r[1]):
                problems.append("%s: Kollision ausserhalb der Insel %s" % (name, r[1]))
            b = area.get(re.split(r"[_.]", name)[0])     # gleicher Stadtteil wie die Gebaeude?
            if b:
                matched += 1
                if r[1][2] < b[0] or r[1][0] > b[2] or r[1][3] < b[1] or r[1][1] > b[3]:
                    problems.append("%s: Kollision liegt nicht beim Stadtteil" % name)

    # Verweise: Manifest -> Ymap/Ytyp, Archetyp -> Modelldatei
    archs = {}
    c.init_worker(out)
    for k, p in of("ytyp"):
        archs.update(c.scan(os.path.relpath(p, out))[1][0])
    maps = c.ymf_parse(open(files["_manifest_lc_maps.ymf"], "rb").read())
    ymap_hashes = {c.joaat(k[:-5]) for k, _ in of("ymap")}
    if not set(maps["imap2"]) <= ymap_hashes or not {e[0] for e in maps["imap1"]} <= ymap_hashes:
        problems.append("Manifest verweist auf fehlende Ymaps")
    if ymap_hashes - set(maps["imap2"]):
        print("Ymaps ohne Abhaengigkeiten:", len(ymap_hashes - set(maps["imap2"])),
              *sorted(k for k, _ in of("ymap") if c.joaat(k[:-5]) not in set(maps["imap2"])))
    models = {c.joaat(k.rsplit(".", 1)[0]) for e in ("ydr", "ydd", "yft") for k, _ in of(e)}
    asset = lambda h: archs[h][1][1] or archs[h][1][3] or h
    missing = {h for h in used if h in archs and archs[h][0] != c.T_MLO_ARCH and asset(h) not in models}
    print("Versatz %d/%d, %d Ymaps, %d Objekte, %d Parkplaetze" % (dx, dy, len(ymaps), ents, cars))
    print("%d Kollisionen %s, %d Vertices, %d mit Stadtteil abgeglichen" % (len(ybns), dict(kinds), verts, matched))
    print("%d Archetypen, benutzt %d, davon GTA-V-eigen oder fehlend %d, ohne Modelldatei %d"
          % (len(archs), len(used), len(used - set(archs)), len(missing)))
    if missing:
        print("  ohne Modell: " + " ".join("0x%08x" % h for h in sorted(missing)))
    print("PROBLEME: %d" % len(problems))
    for p in problems[:40]:
        print("  " + p)
    return bool(problems)


if __name__ == "__main__":
    sys.exit(main())
