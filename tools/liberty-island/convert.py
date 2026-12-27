#!/usr/bin/env python3
"""Baut die LibertyV-Total-Conversion in eine Add-on-Insel fuer FiveM um.

    python convert.py libertyv.zip <ausgabe>/liberty-island

Nur Python 3.9+ noetig, keine weiteren Pakete. Details: README.md
"""
import argparse
import collections
import os
import re
import shutil
import struct
import sys
import time
import zipfile
import zlib
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))

# Ausdehnung der Insel in den Original-Koordinaten (minX, minY, maxX, maxY).
ISLAND = (-2100, -1200, 3300, 2800)
# Ausserhalb von +-16000 gibt es keine verlaessliche Physik/Entities mehr.
WORLD_LIMIT = 16000
# Navmesh-Raster endet bei 9000, Verkehrs-Nodes bei 8192: dort sind ynv/ynd nutzlos.

# Kaputte Reste im Original: Platzhalter ohne sinnvolle Position.
DROP_YMAPS = {
    "manhatsw_strbig0", "manhatsw_strbig1",      # leer, Extents bei (-12261, -12006)
    "manhat03_interior_v_bahama_milo_",          # Innenraum bei (-12261, -12006), Archetyp 0
    "brook_s2_stream5_lod",                      # ein einzelnes LOD weit im Meer
}
# Namen, die es auch in Los Santos gibt. Umbenennen statt dort Texturen zu ueberschreiben.
RENAME = {n: "lc_" + n for n in ("ss1_14_grnd", "bh1_49", "ss1_14_pool_water2", "bh1_49_water2")}

T_ENTITY, T_MLO_INST = 0xCE501483, 0x09CC28BE
T_BASE_ARCH, T_TIME_ARCH, T_MLO_ARCH = 0x82D6FC83, 0x76B0C56C, 0x10506455
MODEL_EXT = ("ytd", "ydr", "ydd", "yft")


def joaat(s):
    h = 0
    for c in s.lower().encode():
        h = (h + c) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


RENAME_HASH = {joaat(a): joaat(b) for a, b in RENAME.items()}


# --- Quelle (Zip oder Ordner) -------------------------------------------------

class Source:
    def __init__(self, path):
        self.path = path
        self.zip = None if os.path.isdir(path) else zipfile.ZipFile(path)

    def names(self):
        if self.zip:
            return [i.filename for i in self.zip.infolist() if not i.is_dir()]
        out = []
        for d, _, fs in os.walk(self.path):
            out += [os.path.relpath(os.path.join(d, f), self.path).replace(os.sep, "/") for f in fs]
        return out

    def read(self, name):
        if self.zip:
            return self.zip.read(name)
        with open(os.path.join(self.path, name), "rb") as f:
            return f.read()


SRC = None


def init_worker(path):
    global SRC
    SRC = Source(path)


# --- RSC7 / META --------------------------------------------------------------

def rsc_load(raw):
    if raw[:4] != b"RSC7":
        raise ValueError("keine RSC7-Datei")
    return raw[:16], bytearray(zlib.decompressobj(-15).decompress(raw[16:]))


def rsc_save(header, data):
    c = zlib.compressobj(6, zlib.DEFLATED, -15)
    return header + c.compress(bytes(data)) + c.flush()


def ptr(v):
    return v & 0x0FFFFFFF


def u32(d, o):
    return struct.unpack_from("<I", d, o)[0]


def u64(d, o):
    return struct.unpack_from("<Q", d, o)[0]


class Meta:
    def __init__(self, d):
        self.d = d
        root, = struct.unpack_from("<i", d, 0x1C)
        table = ptr(u64(d, 0x30))
        count, = struct.unpack_from("<h", d, 0x4C)
        self.blocks = []
        for i in range(count):
            name, length, p = struct.unpack_from("<IIQ", d, table + 16 * i)
            self.blocks.append((name, length, ptr(p)))
        self.root = self.blocks[root - 1][2]

    def array(self, o):
        """(Offset, Anzahl) eines Array-Felds."""
        v, n = struct.unpack_from("<QH", self.d, o)
        if not n or not v & 0xFFF:
            return 0, 0
        return self.blocks[(v & 0xFFF) - 1][2] + ((v >> 12) & 0xFFFFF), n

    def pointers(self, o):
        """(Typ, Offset) je Eintrag eines Pointer-Arrays."""
        a, n = self.array(o)
        for i in range(n):
            v = u64(self.d, a + 8 * i)
            name, _, base = self.blocks[(v & 0xFFF) - 1]
            yield name, base + ((v >> 12) & 0xFFFFF)

    def structs(self, name, size):
        for n, length, o in self.blocks:
            if n == name:
                for i in range(length // size):
                    yield o + size * i


# --- Analyse ------------------------------------------------------------------

def scan(name):
    raw = SRC.read(name)
    ext = name.rsplit(".", 1)[-1].lower()
    if ext == "ymf":
        return name, ymf_parse(raw)
    d = rsc_load(raw)[1]
    if ext == "ydr":
        return name, struct.unpack_from("<3f", d, 0x30) + struct.unpack_from("<3f", d, 0x40)
    if ext == "ybn":
        return name, struct.unpack_from("<2f", d, 0x30) + struct.unpack_from("<2f", d, 0x20)
    m = Meta(d)
    if ext == "ymap":
        return name, [(t, u32(d, o + 8)) for t, o in m.pointers(m.root + 96)]
    archs = {}
    for t, o in m.pointers(m.root + 24):
        arch, txd, _, dd, phys, _, asset = struct.unpack_from("<7I", d, o + 88)
        archs[arch] = (t, (txd, dd, phys, asset),
                       struct.unpack_from("<3f", d, o + 32) + struct.unpack_from("<3f", d, o + 48))
    children = {u32(d, o + 8) for t in (T_ENTITY, T_MLO_INST) for o in m.structs(t, 128 if t == T_ENTITY else 160)}
    return name, (archs, children)


# --- YMF (PSO, big endian) ----------------------------------------------------

def pso_sections(b):
    o, out = 0, {}
    while o + 8 <= len(b):
        ident, length = struct.unpack_from(">4sI", b, o)
        if length < 8:
            break
        out[ident] = b[o:o + length]
        o += length
    return out


def ymf_parse(b):
    s = pso_sections(b)
    data, pmap = s[b"PSIN"], s[b"PMAP"]
    root, n = struct.unpack_from(">IH", pmap, 8)
    offs = [struct.unpack_from(">I", pmap, 16 + 16 * i + 4)[0] for i in range(n)]

    def array(o):
        p, _, n = struct.unpack_from(">IIH", data, o)
        return (offs[(p & 0xFFF) - 1] + (p >> 12), n) if n and p else (0, 0)

    def hashes(o):
        a, n = array(o)
        return list(struct.unpack_from(">%dI" % n, data, a)) if n else []

    r = offs[root - 1]
    out = {}
    a, n = array(r + 16)
    out["hd"] = [data[a + 132 * i + 4:a + 132 * i + 68].split(b"\0")[0].decode() for i in range(n)]
    a, n = array(r + 32)
    out["imap1"] = [struct.unpack_from(">3I", data, a + 12 * i) for i in range(n)]
    for key, o, size in (("imap2", 48, 24), ("ityp2", 64, 24), ("interiors", 80, 24)):
        a, n = array(r + o)
        out[key] = {u32be(data, a + size * i): hashes(a + size * i + 8) for i in range(n)}
    return out


def u32be(d, o):
    return struct.unpack_from(">I", d, o)[0]


def ymf_build(template, imap1, imap2):
    """Neues Manifest, das nur Ymap-Abhaengigkeiten enthaelt."""
    def pad(n):
        return -n % 16

    root = bytearray(96)
    b1 = b"".join(struct.pack(">3I", *e) for e in imap1)
    b3, items = b"", bytearray()
    for name, deps in imap2.items():
        n = len(deps)
        items += struct.pack(">IHHIIHHI", name, 0, 0, (len(b3) << 12) | 4, 0, n, n, 0)
        b3 += struct.pack(">%dI" % n, *deps)
    struct.pack_into(">IIHH", root, 32, 2, 0, len(imap1), len(imap1))
    struct.pack_into(">IIHH", root, 48, 3, 0, len(imap2), len(imap2))
    data, entries = b"\x70" * 8, []
    for ident, block in ((0x93A68A2F, bytes(root)), (0xD0AD6E62, b1), (0xC11F3EE1, bytes(items)), (6, b3)):
        data += b"\0" * pad(len(data) + 8)
        entries.append((ident, len(data) + 8, 0, len(block)))
        data += block
    pmap = struct.pack(">IHH", 1, len(entries), 0x7070) + b"".join(struct.pack(">4I", *e) for e in entries)
    t = pso_sections(template)
    return (b"PSIN" + struct.pack(">I", len(data) + 8) + data
            + b"PMAP" + struct.pack(">I", len(pmap) + 8) + pmap + t[b"PSCH"] + t[b"PSIG"])


# --- Patches ------------------------------------------------------------------

def shift(d, o, dx, dy):
    x, y = struct.unpack_from("<2f", d, o)
    struct.pack_into("<2f", d, o, x + dx, y + dy)


def lod_distance(v, cap):
    """Kuerzt die extremen LOD-Distanzen (bis 20 km), haelt aber deren Reihenfolge."""
    if v <= 2000:
        return v
    return 2000 + (min(v, 20000) - 2000) * (cap - 2000) / 18000


def patch_ymap(d, dx, dy, cap):
    m = Meta(d)
    r = m.root
    for off, what in ((112, "containerLods"), (128, "boxOccluders"), (144, "occludeModels"), (192, "props"),
                      (208, "grass"), (224, "timecycle"), (264, "lodlights"), (400, "distantlights")):
        if m.array(r + off)[1]:
            raise ValueError("Ymap enthaelt nicht unterstuetzte Daten: " + what)
    # Streaming-Bereich auf die gekuerzte LOD-Distanz begrenzen (sonst laedt die Insel in Los Santos).
    for axis in range(3):
        lo, = struct.unpack_from("<f", d, r + 64 + 4 * axis)
        hi, = struct.unpack_from("<f", d, r + 80 + 4 * axis)
        s, = struct.unpack_from("<f", d, r + 32 + 4 * axis)
        e, = struct.unpack_from("<f", d, r + 48 + 4 * axis)
        struct.pack_into("<f", d, r + 32 + 4 * axis, max(s, lo - cap))
        struct.pack_into("<f", d, r + 48 + 4 * axis, min(e, hi + cap))
    for o in (32, 48, 64, 80):
        shift(d, r + o, dx, dy)
    for o in (32, 48):   # nicht ueber den Weltrand hinaus
        x, y = struct.unpack_from("<2f", d, r + o)
        struct.pack_into("<2f", d, r + o, *(max(-WORLD_LIMIT, min(WORLD_LIMIT, v)) for v in (x, y)))
    for _, o in m.pointers(r + 96):
        shift(d, o + 32, dx, dy)
        for f in (76, 80):
            v, = struct.unpack_from("<f", d, o + f)
            struct.pack_into("<f", d, o + f, lod_distance(v, cap))
        h = u32(d, o + 8)
        struct.pack_into("<I", d, o + 8, RENAME_HASH.get(h, h))
    a, n = m.array(r + 240)
    for i in range(n):
        shift(d, a + 80 * i + 16, dx, dy)


def patch_ytyp(d):
    m = Meta(d)
    for _, o in m.pointers(m.root + 24):
        for f in (88, 92, 100, 104, 112):
            h = u32(d, o + f)
            struct.pack_into("<I", d, o + f, RENAME_HASH.get(h, h))
    for o in m.structs(T_ENTITY, 128):
        h = u32(d, o + 8)
        struct.pack_into("<I", d, o + 8, RENAME_HASH.get(h, h))


def patch_ybn(d, dx, dy):
    seen = set()

    def bvh(o):
        if o and o not in seen:
            seen.add(o)
            for f in (0x20, 0x30, 0x40):
                shift(d, o + f, dx, dy)

    def bound(o):
        if o in seen:
            return
        seen.add(o)
        for f in (0x20, 0x30, 0x40, 0x50):   # BoxMax, BoxMin, BoxCenter, SphereCenter
            shift(d, o + f, dx, dy)
        kind = d[o + 0x10]
        if kind == 10:
            # In der Quelle ist SphereCenter hier oft Datenmuell (bis 1e9): dann Boxmitte nehmen.
            hi, lo, center = (struct.unpack_from("<3f", d, o + f) for f in (0x20, 0x30, 0x50))
            if not all(l <= v <= h for l, v, h in zip(lo, center, hi)):
                d[o + 0x50:o + 0x5C] = d[o + 0x40:o + 0x4C]
        if kind in (4, 8):
            shift(d, o + 0xA0, dx, dy)       # GeometryCenter; Vertices sind relativ dazu
            if kind == 8:
                bvh(ptr(u64(d, o + 0x130)))
        elif kind == 10:
            children, t1, t2, boxes = (ptr(p) for p in struct.unpack_from("<4Q", d, o + 0x70))
            n, = struct.unpack_from("<H", d, o + 0xA0)
            for i in range(n):
                for t in (t1, t2):
                    if t and any(abs(v) > 1e-4 for v in struct.unpack_from("<3f", d, t + 64 * i + 48)):
                        raise ValueError("Ybn mit verschobenen Kindern wird nicht unterstuetzt")
                p = u64(d, children + 8 * i)
                if p:
                    bound(ptr(p))
                if boxes and boxes + 32 * i not in seen:
                    seen.add(boxes + 32 * i)
                    shift(d, boxes + 32 * i, dx, dy)
                    shift(d, boxes + 32 * i + 16, dx, dy)
            bvh(ptr(u64(d, o + 0xA8)))
        else:
            raise ValueError("Bound-Typ %d wird nicht unterstuetzt" % kind)

    bound(0)


def build(job):
    kind, src, dst, args = job
    raw = SRC.read(src)
    if kind != "copy":
        header, d = rsc_load(raw)
        {"ymap": patch_ymap, "ybn": patch_ybn, "ytyp": patch_ytyp}[kind](d, *args)
        raw = rsc_save(header, d)
    with open(dst, "wb") as f:
        f.write(raw)
    return len(raw)


# --- Wasser -------------------------------------------------------------------

def build_water(text, dx, dy, rect):
    out = ['<?xml version="1.0" encoding="UTF-8"?>', "<WaterData>"]
    for section in ("WaterQuads", "CalmingQuads", "WaveQuads"):
        out.append("  <%s>" % section)
        body = re.search("<%s>(.*?)</%s>" % (section, section), text, re.S)
        for item in re.findall("<Item>(.*?)</Item>", body[1], re.S) if body else []:
            v = dict(re.findall(r'<(\w+) value="([^"]*)"', item))
            for k, off, lo, hi in (("minX", dx, rect[0], rect[2]), ("maxX", dx, rect[0], rect[2]),
                                   ("minY", dy, rect[1], rect[3]), ("maxY", dy, rect[1], rect[3])):
                # Quads am alten Weltrand (+-8000) bis zum neuen Rand ziehen.
                old = int(v[k])
                v[k] = str(lo if old <= -8000 else hi if old >= 8000 else max(lo, min(hi, old + off)))
            if int(v["minX"]) >= int(v["maxX"]) or int(v["minY"]) >= int(v["maxY"]):
                continue
            out.append("    <Item>")
            out += ['      <%s value="%s" />' % kv for kv in v.items()]
            out.append("    </Item>")
        out.append("  </%s>" % section)
    return "\n".join(out + ["</WaterData>", ""])


# --- Hauptprogramm ------------------------------------------------------------

def stem(filename):
    return filename.rsplit(".", 1)[0]


def model_stem(filename):
    s = stem(filename)
    s = re.sub(r"\+hi(fr|dr|dd)?$", "", s)
    return s[:-3] if s.endswith("_hi") and filename.endswith((".yft", ".ydr")) else s


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("quelle", help="libertyv.zip oder entpackter Ordner")
    ap.add_argument("ausgabe", help="Zielordner der neuen Resource (darf nicht existieren)")
    ap.add_argument("--dx", type=int, default=12500, help="Verschiebung nach Osten in Metern (Standard 12500)")
    ap.add_argument("--dy", type=int, default=0, help="Verschiebung nach Norden in Metern (Standard 0)")
    ap.add_argument("--sichtweite", type=int, default=5000, help="maximale LOD-Distanz in Metern (Standard 5000)")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    a = ap.parse_args()
    dx, dy, cap = a.dx, a.dy, a.sichtweite
    box = (ISLAND[0] + dx, ISLAND[1] + dy, ISLAND[2] + dx, ISLAND[3] + dy)
    if max(map(abs, box)) > WORLD_LIMIT:
        ap.error("Insel laege bei %s und damit ausserhalb der Weltgrenze +-%d" % (box, WORLD_LIMIT))
    if not 2000 < cap <= 20000:
        ap.error("--sichtweite muss zwischen 2001 und 20000 liegen")
    if os.path.exists(a.ausgabe):
        ap.error("Zielordner existiert bereits: " + a.ausgabe)
    if box[0] - cap < 4500 and box[1] - cap < 8000 and box[3] + cap > -4000:
        print("WARNUNG: Die Insel wird bei dieser Lage/Sichtweite schon in Los Santos geladen.")

    start = time.time()
    src = Source(a.quelle)
    names = src.names()
    manifest = [n for n in names if n.endswith("__resource.lua") and "/stream/" not in "/" + n]
    if len(manifest) != 1:
        ap.error("Das sieht nicht nach der LibertyV-Resource aus (kein eindeutiges __resource.lua)")
    base = manifest[0][:-len("__resource.lua")]
    files = collections.defaultdict(list)          # Dateiname -> alle Varianten
    for n in names:
        if n.startswith(base + "stream/"):
            files[n.rsplit("/", 1)[-1].lower()].append(n)

    def folder(n):
        return n[len(base) + 7:].rpartition("/")[0]

    def of(ext):
        return [k for k in files if k.endswith("." + ext)]

    with Pool(a.jobs, init_worker, (a.quelle,)) as pool:
        want = [n for e in ("ytyp", "ymap", "ymf") for k in of(e) for n in files[k]]
        want += [n for e in ("ydr", "ybn") for k in of(e) if len(files[k]) > 1 for n in files[k]]
        info = dict(pool.imap_unordered(scan, want, 16))
        print("%d Dateien, %d analysiert" % (len(names), len(want)))
        stats = collections.Counter()

        # 1. Ytyp-Varianten: die mit den meisten Archetypen
        pick = {}
        for k in of("ytyp"):
            pick[k] = max(files[k], key=lambda n: (len(info[n][0]), folder(n) == "manhat445"))
        archs, defined = {}, collections.defaultdict(list)
        for k, n in pick.items():
            for h, v in info[n][0].items():
                archs.setdefault(h, v)
                defined[h].append(stem(k))
        mlos = {h for h, v in archs.items() if v[0] == T_MLO_ARCH}

        ymfs = {n: info[n] for k in of("ymf") for n in files[k]}
        interior = set(mlos)
        for y in ymfs.values():
            for h, bounds in y["interiors"].items():
                interior.update([h], bounds)

        # 2. Abhaengigkeiten Ymap -> Ytyp neu berechnen (im Original unvollstaendig)
        requested = sorted(set(re.findall(r"DLC_ITYP_REQUEST['\"] ['\"]([\w]+)\.ytyp", src.read(manifest[0]).decode())))
        imap1, deps = {}, {}
        for y in ymfs.values():
            for e in y["imap1"]:
                imap1.setdefault(e[0], e)
            for h, v in y["imap2"].items():
                deps.setdefault(h, [])
                deps[h] += [x for x in v if x not in deps[h]]
        ymaps = {k: files[k][0] for k in of("ymap") if stem(k) not in DROP_YMAPS}
        for k in list(of("ymap")):
            if len(files[k]) != 1:
                raise ValueError("mehrdeutige Ymap: " + k)
        requested_hashes = {joaat(r) for r in requested}
        added, unresolved = 0, collections.Counter()
        for k, n in ymaps.items():
            need, have = {e[1] for e in info[n]}, deps.setdefault(joaat(stem(k)), [])
            for h in [h for h in need if h in mlos]:
                for t in defined[h]:
                    if joaat(t) in have or len(defined[h]) == 1:
                        need |= info[pick[t + ".ytyp"]][1]
            for h in sorted(need):
                options = [joaat(t) for t in defined.get(h, ())]
                if options and not requested_hashes.intersection(options) and not set(have).intersection(options):
                    have.append(options[0])
                    added += 1
        keep = {joaat(stem(k)) for k in ymaps}
        deps = {h: v for h, v in deps.items() if h in keep and v}
        imap1 = [e for h, e in imap1.items() if h in keep]
        print("Ymap-Abhaengigkeiten ergaenzt: %d (max. %d je Ymap)" % (added, max(map(len, deps.values()))))

        # 3. Varianten von Kollisionen und Modellen waehlen
        def in_world(n):
            x0, y0, x1, y1 = info[n]
            return x0 > ISLAND[0] and y0 > ISLAND[1] and x1 < ISLAND[2] and y1 < ISLAND[3]

        dep_use = collections.Counter(h for v in deps.values() for h in v)
        for k in of("ybn"):
            v = files[k]
            if len(v) > 1:
                if joaat(stem(k)) in interior:
                    v = sorted(v, key=lambda n: (dep_use[joaat(folder(n).rpartition("/")[2])], n))
                else:
                    v = [n for n in v if in_world(n)]
                    if len(v) != 1:
                        raise ValueError("Kollision nicht eindeutig: " + k)
                stats["Kollisions-Duplikate aufgeloest"] += 1
            pick[k] = v[-1]

        def model_score(k, n):
            arch = archs.get(joaat(stem(k)))
            miss = max(abs(p - q) for p, q in zip(info[n], arch[2])) if arch and n in info else 0
            where = folder(n)
            order = 0 if where.startswith("[interiors]") else 1 if where == "manhat445" else 2
            return (round(miss, 1), order, n)

        # 4. Nur Modelle/Texturen uebernehmen, die die Insel wirklich benutzt
        gtxd = src.read(base + "gtxd.meta").decode()
        refs = set(archs) | {h for v in archs.values() for h in v[1]}
        refs |= {joaat(n) for n in re.findall(r"<(?:parent|child)>([^<]+)<", gtxd)}
        dropped = []
        for e in MODEL_EXT:
            for k in of(e):
                if joaat(model_stem(k)) not in refs:
                    dropped.append(k)
                    continue
                pick[k] = min(files[k], key=lambda n: model_score(k, n))
                stats["Modell-/Textur-Duplikate aufgeloest"] += len(files[k]) > 1

        # 5. Ausgabe
        stream = os.path.join(a.ausgabe, "stream")
        os.makedirs(stream)
        jobs = []
        for k, n in {**pick, **ymaps}.items():
            e = k.rsplit(".", 1)[-1]
            sub = "models" if e in MODEL_EXT else e
            os.makedirs(os.path.join(stream, sub), exist_ok=True)
            s, tail = model_stem(k), k[len(model_stem(k)):]
            dst = os.path.join(stream, sub, (RENAME.get(s, s) + tail))
            if e == "ymap":
                jobs.append(("ymap", n, dst, (dx, dy, cap)))
            elif e == "ybn" and joaat(stem(k)) not in interior:
                jobs.append(("ybn", n, dst, (dx, dy)))
                stats["Kollisionen verschoben"] += 1
            elif e == "ytyp" and RENAME_HASH.keys() & (info[n][1] | set(info[n][0])
                                                       | {h for v in info[n][0].values() for h in v[1]}):
                jobs.append(("ytyp", n, dst, ()))
            else:
                jobs.append(("copy", n, dst, ()))
            stats[e] += 1
        jobs.sort(key=lambda j: j[0] == "copy")
        size = 0
        for i, written in enumerate(pool.imap_unordered(build, jobs, 8), 1):
            size += written
            if i % 4000 == 0:
                print("  %d/%d Dateien" % (i, len(jobs)))

    # 6. Manifeste: eindeutige Namen, sonst ueberschreiben sich die sieben "_manifest.ymf" gegenseitig
    template = None
    seen = set()
    for n, y in sorted(ymfs.items()):
        raw = src.read(n)
        if y["imap1"] or y["imap2"]:
            if y["imap1"]:
                template = raw
            if not (y["ityp2"] or y["interiors"] or y["hd"]):
                continue                            # komplett durch das neue Manifest ersetzt
        content = pso_sections(raw)[b"PSIN"]
        if content in seen:
            continue
        seen.add(content)
        tag = re.sub(r"\W+", "_", folder(n).replace("/stream", "").rpartition("/")[2]) or "root"
        with open(os.path.join(stream, "_manifest_lc_%s_%d.ymf" % (tag, len(seen))), "wb") as f:
            f.write(raw)
    with open(os.path.join(stream, "_manifest_lc_maps.ymf"), "wb") as f:
        f.write(ymf_build(template, imap1, deps))

    # 7. Metadaten und Skripte
    def write(name, text):
        with open(os.path.join(a.ausgabe, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)

    for old, new in RENAME.items():
        gtxd = re.sub("(<(?:parent|child)>)%s(?=<)" % old, r"\g<1>" + new, gtxd)
    write("gtxd.meta", gtxd)
    proxies = src.read(base + "interiorproxies.meta").decode()
    write("interiorproxies.meta", re.sub(
        r"[ \t]*<Item>([^<]+)</Item>\r?\n", lambda m: "" if m[1].lower() + ".ymap" not in ymaps else m[0], proxies))
    rect = (max(box[0] - 2500, -WORLD_LIMIT), max(box[1] - 3500, -WORLD_LIMIT),
            min(box[2] + 3500, WORLD_LIMIT), min(box[3] + 3500, WORLD_LIMIT))
    write("water_liberty.xml", build_water(src.read(base + "water.xml").decode(), dx, dy, rect))
    write("config.lua", "-- Von convert.py erzeugt\nLiberty = {\n"
          "    offset = vector3(%d.0, %d.0, 0.0),\n"
          "    -- Insel (minX, minY, maxX, maxY)\n    bounds = { %d.0, %d.0, %d.0, %d.0 },\n"
          "    -- Bereich, in dem water_liberty.xml gilt\n    water = { %d, %d, %d, %d },\n}\n" % (dx, dy, *box, *rect))
    ityps = "\n".join("data_file 'DLC_ITYP_REQUEST' 'stream/ytyp/%s.ytyp'" % r for r in requested)
    with open(os.path.join(HERE, "resource", "fxmanifest.lua"), encoding="utf-8") as f:
        write("fxmanifest.lua", f.read().replace("-- @ITYPS@", ityps))
    for n in ("client.lua", "server.lua"):
        shutil.copyfile(os.path.join(HERE, "resource", n), os.path.join(a.ausgabe, n))

    for k, v in sorted(stats.items()):
        print("  %-38s %d" % (k, v))
    print("  %-38s %d" % ("ungenutzte Modelle/Texturen entfernt", len(dropped)))
    print("Insel: X %d bis %d, Y %d bis %d" % (box[0], box[2], box[1], box[3]))
    print("Fertig: %s (%.1f GB, %.0f s)" % (a.ausgabe, size / 1e9, time.time() - start))


if __name__ == "__main__":
    sys.exit(main())
