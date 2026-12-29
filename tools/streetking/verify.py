"""Prueft die fertigen Binaerdateien (nach Rueckwandlung in XML) auf Struktur- und Geometriefehler.

python verify.py ordner_mit_rueckgewandelten_xml [referenz.yft.xml]
"""
import glob
import os
import sys
import xml.etree.ElementTree as E
import numpy as np
import mods

VANILLA = {"vehicle_genericmud_car", "vehicle_generic_glassdirt", "vehicle_generic_smallspecmap", "plate01", "plate01_n", "vehicle_generic_plate_font", "vehicle_generic_plate_font_n"}
SIZE = dict(Position=3, BlendWeights=4, BlendIndices=4, Normal=3, Colour0=4, TexCoord0=2, TexCoord1=2, TexCoord2=2, Tangent=4)
err = []


def bad(f, *a):
    err.append((f, *a))
    print("FEHLER", f, *a)


def V(e, *k):
    return np.array([float(e.get(x)) for x in k])


def geoms(models):
    for m in models:
        for g in m.find("Geometries"):
            lay = [x.tag for x in g.find("VertexBuffer/Layout")]
            t = np.array(g.findtext("VertexBuffer/Data").split(), float).reshape(-1, sum(SIZE[x] for x in lay))
            c, o = {}, 0
            for x in lay:
                c[x] = t[:, o:o+SIZE[x]]
                o += SIZE[x]
            yield m, g, c, np.array(g.findtext("IndexBuffer/Data").split(), int).reshape(-1, 3)


def check_drawable(f, d, nb, nsh):
    out = {}
    for lod in ("High", "Medium", "Low", "VeryLow"):
        ms = d.find("DrawableModels" + lod)
        if ms is None:
            continue
        n = 0
        for m, g, c, i in geoms(ms):
            n += len(i)
            if int(g.find("ShaderIndex").get("value")) >= nsh:
                bad(f, lod, "Shaderindex")
            if i.max() >= len(c["Position"]) or len(c["Position"]) > 65535:
                bad(f, lod, "Indexbereich")
            if not np.isfinite(c["Position"]).all() or not np.isfinite(c["TexCoord0"]).all():
                bad(f, lod, "NaN")
            ln = np.linalg.norm(c["Normal"], axis=1)
            if ((ln < .9) | (ln > 1.1)).any():
                bad(f, lod, "Normalenlaenge", ln.min(), ln.max())
            if "Tangent" in c:
                dt = np.abs((c["Tangent"][:, :3]*c["Normal"]).sum(1))
                if (dt > .1).mean() > .001:
                    bad(f, lod, "Tangenten", (dt > .1).mean())
            if "BlendIndices" in c and c["BlendIndices"].max() >= nb:
                bad(f, lod, "Boneindex")
            P = c["Position"][i]
            fn = np.cross(P[:, 1]-P[:, 0], P[:, 2]-P[:, 0])
            s = (fn*c["Normal"][i].sum(1)).sum(1)
            if (s < 0).mean() > .004:
                bad(f, lod, "Drehsinn", int(g.find("ShaderIndex").get("value")), round((s < 0).mean(), 4))
        out[lod] = n
    return out


def paths(e, p="", o=None):
    o = set() if o is None else o
    o.add(p + e.tag)
    if e.tag not in ("Data", "Layout"):
        for c in e:
            paths(c, p + e.tag + "/", o)
    return o


def main(rt, ref=None):
    tx = {x.text for x in E.parse(f"{rt}/streetking.ytd.xml").getroot().iter("Name")}
    print("Texturen im YTD:", len(tx))
    allp = set()
    for n in mods.MODS:
        if not os.path.exists(f"{rt}/streetking_{n}.yft.xml"):
            bad(n, "Modell fehlt")
    for fn in sorted(glob.glob(f"{rt}/*.yft.xml")):
        f = os.path.basename(fn)[:-8]
        r = E.parse(fn).getroot()
        d = r.find("Drawable")
        bones = d.find("Skeleton/Bones")
        sh = d.find("ShaderGroup/Shaders")
        for s in sh:
            for p in s.find("Parameters"):
                n = p.findtext("Name")
                if n and n not in tx and n not in VANILLA:
                    bad(f, "Textur fehlt", n)
        res = check_drawable(f, d, len(bones), len(sh))
        lo, hi = V(d.find("BoundingBoxMin"), *"xyz"), V(d.find("BoundingBoxMax"), *"xyz")
        ph = r.find("Physics/LOD1")
        if ph is not None:
            allp |= paths(r)
            ch = ph.find("Children")
            tyre = {i for i, s in enumerate(sh) if s.findtext("Name") in ("vehicle_tire", "hash_1D5F09CE")}
            for k, c in enumerate(ch):
                # Raeder: andere Shader bekommen im Spiel keine Radmatrix und blieben unsichtbar
                if any(int(g.get("value")) not in tyre for g in c.find("Drawable").iter("ShaderIndex")):
                    bad(f, f"Rad {k}: Geometrie ohne vehicle_tire")
                q = check_drawable(f + f"/Kind{k}", c.find("Drawable"), 1, len(sh))
                res = {a: b + q.get(a, 0)*.5 for a, b in res.items()}
            tags = {int(b.find("Tag").get("value")) for b in bones}
            if any(int(c.find("BoneTag").get("value")) not in tags for c in ch):
                bad(f, "Bone-Tag der Physik unbekannt")
            if not (len(ch) == len(ph.find("Transforms")) == len(ph.find("Archetype/Bounds/Children"))):
                bad(f, "Anzahl Physikteile")
            print(f"{f}: {len(bones)} Bones, Masse {float(ph.find('Archetype/Mass').get('value')):.0f}, Box {lo.round(3)} {hi.round(3)}  Dreiecke {res}")
            print("   L x B x H [m]:", (hi - lo).round(3)[[1, 0]], "Hoehe ueber Boden", round(hi[2] + .5, 3))
        else:
            print(f"{f:22s} {res}")
    if ref:
        q = paths(E.parse(ref).getroot())
        print("nur in Referenz:", sorted(x for x in q - allp)[:40])
        print("nur im Modell  :", sorted(x for x in allp - q)[:40])
    print("ERGEBNIS:", "keine Fehler" if not err else f"{len(err)} Fehler")
    return not err


if __name__ == "__main__":
    sys.exit(0 if main(*sys.argv[1:]) else 1)
