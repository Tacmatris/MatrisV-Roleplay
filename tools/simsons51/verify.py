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


def update_groups(par):
    """Vierergruppen, in denen das Spiel die Bones aktualisiert (gleiche Regel wie Skeleton.BuildIndices in CodeWalker)."""
    kids = lambda i: [j for j, p in enumerate(par) if p == i]
    out, layer = [], kids(0)
    while layer:
        g, layer = layer[:4], layer[4:]
        out.append(g)
        layer = [c for b in g for c in kids(b)] + layer
    return out


def check_skeleton(f, sk):
    """Aufbau wie bei funktionierenden Motorraedern: Eltern vor Kindern, Teilbaeume zusammenhaengend, je Rad fuenf Kinder direkt dahinter."""
    get = lambda b, k: int(b.find(k).get("value"))
    B = list(sk.find("Bones"))
    N, par, sib, tag = [b.findtext("Name") for b in B], *([get(b, k) for b in B] for k in ("ParentIndex", "SiblingIndex", "Tag"))
    if [get(b, "Index") for b in B] != list(range(len(B))) or len(set(tag)) < len(tag):
        bad(f, "Bone-Index oder Bone-Tag doppelt")
    for i in range(1, len(B)):
        if not 0 <= par[i] < i:
            bad(f, N[i], "Eltern-Bone nicht davor")
        if sib[i] != next((j for j in range(i+1, len(B)) if par[j] == par[i]), -1):
            bad(f, N[i], "Geschwister-Bone")
        e = next((j for j in range(i+1, len(B)) if par[j] < i), len(B))
        if any(par[j] >= i for j in range(e, len(B)) if par[j] < e):
            bad(f, N[i], "Teilbaum nicht zusammenhaengend")
    if len(B) - 1 not in update_groups(par)[-1]:
        bad(f, "letzter Bone nicht in der letzten Aktualisierungsgruppe")
    for w, e in (("wheel_lr", "r"), ("wheel_lf", "f")):
        i = N.index(w)
        if N[i+1:i+6] != ["bikedisc_" + e] + [f"wheelmeshbk_{e}" + x for x in ("", "_l1", "_l2", "_ng")] or par[i+1:i+6] != [i]*5:
            bad(f, w, "Rad-Kinder fehlen")
    return N, par, sib, tag, [int(sk.find(f"Unknown{k}").get("value")) for k in (50, 54, 58)]


def check_mod_place(n, d, sk):
    """Setzt das Tuningteil wie das Spiel mit der Matrix seines Bones an und vergleicht mit der geplanten Lage am Fahrzeug."""
    B, i = list(sk.find("Bones")), mods.MODS[n][3]
    i = next(k for k, b in enumerate(B) if b.findtext("Name") == i)
    P = np.concatenate([c["Position"][np.unique(t)] for _, _, c, t in geoms(d.find("DrawableModelsHigh"))])
    while i >= 0:
        x, y, z, w = V(B[i].find("Rotation"), *"xyzw")
        R = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
        P = P @ R.T + V(B[i].find("Translation"), *"xyz")
        i = int(B[i].find("ParentIndex").get("value"))
    ps = mods.build(n, 0)[1]
    if ps:
        Q = np.concatenate([p.mesh.v for p in ps])
        e = max(np.abs(P.min(0) - Q.min(0)).max(), np.abs(P.max(0) - Q.max(0)).max())
        if e > .002:
            bad(n, f"Tuningteil sitzt {e*1000:.0f} mm neben seinem Platz")


def main(rt, ref=None):
    tx = {x.text for x in E.parse(f"{rt}/simsons51.ytd.xml").getroot().iter("Name")}
    print("Texturen im YTD:", len(tx))
    allp, skel = set(), []
    body = E.parse(f"{rt}/simsons51.yft.xml").getroot().find("Drawable/Skeleton")
    for n in mods.MODS:
        if not os.path.exists(f"{rt}/simsons51_{n}.yft.xml"):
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
        if f[10:] in mods.MODS:
            check_mod_place(f[10:], d, body)
        lo, hi = V(d.find("BoundingBoxMin"), *"xyz"), V(d.find("BoundingBoxMax"), *"xyz")
        ph = r.find("Physics/LOD1")
        if ph is not None:
            allp |= paths(r)
            skel.append(check_skeleton(f, d.find("Skeleton")))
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
    if len(skel) != 2 or skel[0] != skel[1]:
        bad("Skelett", "simsons51 und simsons51_hi verschieden")
    if ref:
        q = paths(E.parse(ref).getroot())
        print("nur in Referenz:", sorted(x for x in q - allp)[:40])
        print("nur im Modell  :", sorted(x for x in allp - q)[:40])
    print("ERGEBNIS:", "keine Fehler" if not err else f"{len(err)} Fehler")
    return not err


if __name__ == "__main__":
    sys.exit(0 if main(*sys.argv[1:]) else 1)
