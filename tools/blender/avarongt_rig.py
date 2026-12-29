"""AVARON GT - Rigging, Bodenkontakt und Pruefung fuer GTA V / FiveM (Blender 4.2+).

Im Text-Editor von Blender ausfuehren oder:
    blender auto.blend --python tools/blender/avarongt_rig.py -- --fix --armature --save out.blend

Ohne --fix wird nur geprueft und nichts veraendert. Alle Masse in Metern, Front = +Y, Dach = +Z,
links = -X, Arbeitsraum mit Reifenunterkante auf Z = 0. Die Zahlen stammen aus dem Konzeptbild
(Seitenansicht, Reifen 265/35 R20 = 0.694 m als Massstab).
"""
import argparse
import math
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

# --------------------------------------------------------------------------- Spezifikation
WHEELBASE_HALF = 1.4975
TYRE_RADIUS = 0.347
TRACK_F, TRACK_R = 0.830, 0.810
EXPORT_ORIGIN_Z = 0.55       # GTA-Ursprung liegt ueber dem Boden, nicht auf der Strasse
SUSPENSION_UPPER = 0.06      # fSuspensionUpperLimit aus handling.meta
MIN_RESERVE = 0.02           # Restabstand bei voll eingefederter Karosserie
WING_MIN, WING_MAX = 0.0, 55.0   # Grad, muss zu Config.Aero in config.lua passen
EYE_OFFSET = Vector((0.0, -0.195, 0.600))  # PovCameraOffset aus vehicles.meta
TOLERANCE = 0.005

EXHAUSTS = ("exhaust", "exhaust_2", "exhaust_3", "exhaust_4")

# name: (parent, position). Reihenfolge = Reihenfolge im Skelett.
SPEC = {
    "chassis":          (None, (0.0, 0.0, 0.0)),
    "chassis_dummy":    ("chassis", (0.0, 0.0, 0.0)),
    "bodyshell":        ("chassis", (0.0, 0.0, 0.0)),
    # Raeder: wheel_* dreht und lenkt, hub_* lenkt nur mit (deshalb sitzt dort der Sattel)
    "wheel_lf":         ("chassis", (-TRACK_F, WHEELBASE_HALF, TYRE_RADIUS)),
    "wheel_rf":         ("chassis", (TRACK_F, WHEELBASE_HALF, TYRE_RADIUS)),
    "wheel_lr":         ("chassis", (-TRACK_R, -WHEELBASE_HALF, TYRE_RADIUS)),
    "wheel_rr":         ("chassis", (TRACK_R, -WHEELBASE_HALF, TYRE_RADIUS)),
    "hub_lf":           ("chassis", (-TRACK_F, WHEELBASE_HALF, TYRE_RADIUS)),
    "hub_rf":           ("chassis", (TRACK_F, WHEELBASE_HALF, TYRE_RADIUS)),
    "hub_lr":           ("chassis", (-TRACK_R, -WHEELBASE_HALF, TYRE_RADIUS)),
    "hub_rr":           ("chassis", (TRACK_R, -WHEELBASE_HALF, TYRE_RADIUS)),
    "caliper_lf":       ("hub_lf", (-TRACK_F + 0.02, WHEELBASE_HALF - 0.175, TYRE_RADIUS + 0.02)),
    "caliper_rf":       ("hub_rf", (TRACK_F - 0.02, WHEELBASE_HALF - 0.175, TYRE_RADIUS + 0.02)),
    "caliper_lr":       ("hub_lr", (-TRACK_R + 0.02, -WHEELBASE_HALF + 0.175, TYRE_RADIUS + 0.02)),
    "caliper_rr":       ("hub_rr", (TRACK_R - 0.02, -WHEELBASE_HALF + 0.175, TYRE_RADIUS + 0.02)),
    # Tueren und Klappen: Punkt liegt auf der Scharnierachse
    "door_dside_f":     ("chassis", (-0.900, 0.740, 0.540)),
    "door_pside_f":     ("chassis", (0.900, 0.740, 0.540)),
    "handle_dside_f":   ("door_dside_f", (-0.935, -0.430, 0.780)),
    "handle_pside_f":   ("door_pside_f", (0.935, -0.430, 0.780)),
    "bonnet":           ("chassis", (0.0, 0.845, 0.865)),
    "boot":             ("chassis", (0.0, -1.670, 0.940)),
    "bumper_f":         ("chassis", (0.0, 2.050, 0.400)),
    "bumper_r":         ("chassis", (0.0, -2.100, 0.450)),
    # Glas
    "windscreen":       ("chassis", (0.0, 0.505, 1.010)),
    "windscreen_r":     ("chassis", (0.0, -1.330, 1.045)),
    "window_lf":        ("door_dside_f", (-0.740, 0.040, 1.000)),
    "window_rf":        ("door_pside_f", (0.740, 0.040, 1.000)),
    "window_lr":        ("chassis", (-0.720, -0.900, 0.990)),
    "window_rr":        ("chassis", (0.720, -0.900, 0.990)),
    # Innenraum
    "seat_dside_f":     ("chassis", (-0.370, -0.220, 0.420)),
    "seat_pside_f":     ("chassis", (0.370, -0.220, 0.420)),
    "steeringwheel":    ("chassis", (-0.370, 0.270, 0.790)),
    "dials":            ("chassis", (-0.370, 0.420, 0.820)),
    "interiorlight":    ("chassis", (0.0, -0.100, 1.120)),
    # Technik. overheat/overheat_2 sitzen in den beiden Hauben-Auslaessen
    "engine":           ("chassis", (0.0, 1.400, 0.600)),
    "overheat":         ("chassis", (-0.340, 1.130, 0.865)),
    "overheat_2":       ("chassis", (0.340, 1.130, 0.865)),
    "petroltank":       ("chassis", (0.0, -1.100, 0.350)),
    "petrolcap":        ("chassis", (0.930, -1.450, 0.800)),
    # Vier Endrohre, paarweise gespiegelt: aussen links/rechts, innen links/rechts
    "exhaust":          ("chassis", (-0.663, -2.460, 0.300)),
    "exhaust_2":        ("chassis", (0.663, -2.460, 0.300)),
    "exhaust_3":        ("chassis", (-0.488, -2.460, 0.300)),
    "exhaust_4":        ("chassis", (0.488, -2.460, 0.300)),
    # Licht
    "headlight_l":      ("chassis", (-0.700, 2.060, 0.610)),
    "headlight_r":      ("chassis", (0.700, 2.060, 0.610)),
    "taillight_l":      ("chassis", (-0.620, -2.200, 0.740)),
    "taillight_r":      ("chassis", (0.620, -2.200, 0.740)),
    "indicator_lf":     ("chassis", (-0.800, 1.980, 0.630)),
    "indicator_rf":     ("chassis", (0.800, 1.980, 0.630)),
    "indicator_lr":     ("chassis", (-0.800, -2.120, 0.740)),
    "indicator_rr":     ("chassis", (0.800, -2.120, 0.740)),
    "brakelight_l":     ("chassis", (-0.560, -2.220, 0.740)),
    "brakelight_r":     ("chassis", (0.560, -2.220, 0.740)),
    "brakelight_m":     ("chassis", (0.0, -2.400, 0.320)),
    "reversinglight_l": ("chassis", (-0.450, -2.240, 0.720)),
    "reversinglight_r": ("chassis", (0.450, -2.240, 0.720)),
    "extralight_1":     ("chassis", (-0.700, 2.150, 0.360)),   # Tagfahrlicht links
    "extralight_2":     ("chassis", (0.700, 2.150, 0.360)),    # Tagfahrlicht rechts
    "extralight_3":     ("chassis", (-0.680, -2.180, 0.760)),  # Leuchtenbogen hinten links
    "extralight_4":     ("chassis", (0.680, -2.180, 0.760)),   # Leuchtenbogen hinten rechts
    "platelight":       ("chassis", (0.0, -2.290, 0.690)),
    # Anbauteile, die Modkits abschalten (turnOffBones in carcols.meta)
    "misc_a":           ("boot", (0.0, -2.100, 0.850)),        # Fluegelstuetzen Serie
    "misc_b":           ("bumper_f", (0.0, 2.150, 0.120)),     # Splitter Serie
    "misc_c":           ("bumper_r", (0.0, -2.250, 0.250)),    # Diffusor Serie
    "misc_d":           ("chassis", (0.0, 0.0, 0.140)),        # Seitenschweller Serie
    "wing_aero":        ("boot", (0.0, -2.170, 1.020)),        # Drehachse Fluegelblatt = lokale X-Achse
    # Welcome-Light-Segmente, innen > aussen (extra_ten ist in GTA der Name fuer Extra 10)
    "extra_ten":        ("chassis", (0.0, 0.0, 0.700)),
    "extra_11":         ("chassis", (0.0, 0.0, 0.700)),
    "extra_12":         ("chassis", (0.0, 0.0, 0.700)),
}
MIRRORED = [(l, r) for l, r in (
    ("wheel_lf", "wheel_rf"), ("wheel_lr", "wheel_rr"), ("hub_lf", "hub_rf"), ("hub_lr", "hub_rr"),
    ("caliper_lf", "caliper_rf"), ("caliper_lr", "caliper_rr"), ("door_dside_f", "door_pside_f"),
    ("overheat", "overheat_2"), ("exhaust", "exhaust_2"), ("exhaust_3", "exhaust_4"),
    ("headlight_l", "headlight_r"), ("taillight_l", "taillight_r"),
    ("extralight_1", "extralight_2"), ("extralight_3", "extralight_4"),
)]
# Bones, deren lokale Y-Achse nicht waagerecht liegt. GTA dreht das Lenkrad um genau diese Achse,
# sie muss deshalb der Lenksaeule folgen (Grad Neigung nach vorne unten), sonst eiert das Lenkrad.
# Am fertigen Innenraum nachjustieren: Dummy "steeringwheel" um X drehen, der Wert wird uebernommen.
TILT = {"steeringwheel": 22.0}
COLLECTION = "AVARONGT_DUMMIES"
SHAPES = {"wheel": ("CIRCLE", TYRE_RADIUS), "exhaust": ("CONE", 0.06), "wing_aero": ("ARROWS", 0.25)}


class Report:
    def __init__(self):
        self.lines, self.errors, self.warnings = [], 0, 0

    def add(self, level, text):
        self.errors += level == "FEHLER"
        self.warnings += level == "WARNUNG"
        self.lines.append(f"[{level:7}] {text}")

    def ok(self, text): self.add("OK", text)
    def warn(self, text): self.add("WARNUNG", text)
    def error(self, text): self.add("FEHLER", text)

    def dump(self):
        print("\n=== AVARON GT Rig-Report ===")
        print("\n".join(self.lines))
        print(f"=== {self.errors} Fehler, {self.warnings} Warnungen ===\n")


# --------------------------------------------------------------------------- Hilfen
def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def starts(obj, *prefixes):
    return obj.name.lower().startswith(prefixes)


def tyre_meshes():
    return [o for o in meshes() if starts(o, "wheel_", "wheelmesh_", "tyre", "tire", "reifen")]


def verts_world(obj):
    return [obj.matrix_world @ v.co for v in obj.data.vertices]


def bounds(objs):
    pts = [p for o in objs for p in verts_world(o)]
    if not pts:
        return None
    lo = Vector(min(p[i] for p in pts) for i in range(3))
    return lo, Vector(max(p[i] for p in pts) for i in range(3))


def transform_scene(matrix):
    for o in bpy.context.scene.objects:
        if o.parent is None:
            o.matrix_world = matrix @ o.matrix_world
    bpy.context.view_layer.update()


def bvh(objs):
    verts, faces = [], []
    for o in objs:
        base = len(verts)
        verts += verts_world(o)
        faces += [[base + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(verts, faces) if faces else None


def dummy(name):
    o = bpy.data.objects.get(name)
    return o if o and o.type == "EMPTY" else None


# --------------------------------------------------------------------------- 1) Massstab, Achsen, Boden
def check_scale(rep, fix):
    b = bounds(meshes())
    if not b:
        rep.warn("Keine Meshes in der Szene, nur Dummies werden angelegt")
        return False
    size = b[1] - b[0]
    length = max(size.x, size.y)
    for factor, unit in ((0.01, "Zentimeter"), (0.001, "Millimeter"), (0.0254, "Zoll")):
        if 4.0 < length * factor < 6.0:
            rep.warn(f"Modell liegt in {unit} vor (Laenge {length:.0f}), Faktor {factor}")
            if fix:
                transform_scene(Matrix.Scale(factor, 4))
                rep.ok("Massstab auf Meter korrigiert")
            return True
    (rep.ok if 4.5 < length < 5.1 else rep.warn)(f"Fahrzeuglaenge {length:.3f} m (Soll 4.78 m)")
    return True


def heading(rep):
    """Richtung der Fahrzeugfront in der XY-Ebene, aus eindeutig benannten Teilen."""
    def centre(*prefixes):
        pts = [sum(verts_world(o), Vector()) / len(o.data.vertices) for o in meshes() if starts(o, *prefixes)]
        return sum(pts, Vector()) / len(pts) if pts else None

    front = centre("bonnet", "headlight", "bumper_f", "wheel_lf", "wheel_rf")
    rear = centre("boot", "taillight", "bumper_r", "wheel_lr", "wheel_rr")
    if front is None or rear is None:
        rep.warn("Front nicht erkennbar: Teile wie bonnet/boot oder headlight/taillight benennen")
        return None
    d = front - rear
    d.z = 0.0
    return d.normalized()


def check_orientation(rep, fix):
    b = bounds(meshes())
    size = b[1] - b[0]
    if size.z > min(size.x, size.y):
        rep.error("Modell steht nicht auf den Raedern (Z ist nicht die kleinste Achse)")
        return
    d = heading(rep)
    if d is None:
        return
    angle = math.degrees(math.atan2(d.x, d.y))  # 0 = +Y
    snapped = round(angle / 90.0) * 90.0
    if abs(snapped) < 1.0:
        rep.ok("Front zeigt nach +Y, Dach nach +Z")
        return
    rep.warn(f"Front ist um {snapped:.0f} Grad verdreht")
    if fix:
        transform_scene(Matrix.Rotation(math.radians(snapped), 4, "Z"))
        rep.ok("Front auf +Y gedreht")


def check_ground(rep, fix):
    tyres = tyre_meshes()
    if not tyres:
        rep.warn("Keine Reifen-Meshes (wheel_*), Bodenkontakt nicht pruefbar")
        return
    low = min(p.z for o in tyres for p in verts_world(o))
    if abs(low) <= 0.001:
        rep.ok("Reifenunterkante liegt auf Z = 0")
    else:
        rep.warn(f"Reifenunterkante bei Z = {low:+.4f} m")
        if fix:
            transform_scene(Matrix.Translation((0.0, 0.0, -low)))
            rep.ok("Fahrzeug auf Z = 0 gesetzt")
    per_wheel = {o.name: min(p.z for p in verts_world(o)) for o in tyres}
    spread = max(per_wheel.values()) - min(per_wheel.values())
    (rep.ok if spread < 0.003 else rep.error)(f"Hoehenunterschied zwischen den Raedern: {spread * 1000:.1f} mm")


def check_clearance(rep):
    body = [o for o in meshes() if o not in tyre_meshes() and not starts(o, "caliper", "hub_", "col_", "shadow")]
    if not body:
        return
    low_obj, low = min(((o, min(p.z for p in verts_world(o))) for o in body), key=lambda t: t[1])
    reserve = low - SUSPENSION_UPPER
    text = f"Tiefster Karosseriepunkt {low * 100:.1f} cm ({low_obj.name}), eingefedert {reserve * 100:.1f} cm"
    (rep.ok if reserve >= MIN_RESERVE else rep.error)(text + f" (mindestens {MIN_RESERVE * 100:.0f} cm)")
    # Boeschungswinkel: flachste Linie vom Reifen zur Karosserie davor bzw. dahinter
    for label, sign in (("vorne", 1.0), ("hinten", -1.0)):
        contact = sign * WHEELBASE_HALF
        pts = [p for o in body for p in verts_world(o) if (p.y - contact) * sign > 0.45]
        if pts:
            ang = min(math.degrees(math.atan2(p.z, (p.y - contact) * sign)) for p in pts)
            (rep.ok if ang >= 6.0 else rep.warn)(f"Rampenwinkel {label}: {ang:.1f} Grad (ab 6 Grad bordsteintauglich)")


# --------------------------------------------------------------------------- 2) Raeder und Dummies
def fix_wheel_pivots(rep, fix):
    """Ursprung jedes Rads exakt in die Nabe legen, sonst eiert es."""
    for o in tyre_meshes():
        pts = verts_world(o)
        lo = Vector(min(p[i] for p in pts) for i in range(3))
        hi = Vector(max(p[i] for p in pts) for i in range(3))
        centre = (lo + hi) / 2.0
        off = (o.matrix_world.translation - centre).length
        if abs((hi.y - lo.y) - (hi.z - lo.z)) > 0.004:
            rep.warn(f"{o.name}: nicht rund ({hi.y - lo.y:.3f} x {hi.z - lo.z:.3f} m)")
        if off <= 0.001:
            rep.ok(f"{o.name}: Pivot in der Nabe")
        elif fix:
            local = o.matrix_world.inverted() @ centre
            o.data.transform(Matrix.Translation(-local))
            o.matrix_world = o.matrix_world @ Matrix.Translation(local)
            bpy.context.view_layer.update()
            rep.ok(f"{o.name}: Pivot um {off * 1000:.1f} mm in die Nabe verschoben")
        else:
            rep.warn(f"{o.name}: Pivot {off * 1000:.1f} mm neben der Nabe")


def measured_positions():
    """Positionen, die am echten Modell gemessen werden koennen, ersetzen die Bildwerte."""
    out = {}
    for name in ("wheel_lf", "wheel_rf", "wheel_lr", "wheel_rr"):
        o = next((m for m in tyre_meshes() if name in m.name.lower()), None)
        if o:
            out[name] = out[name.replace("wheel", "hub")] = o.matrix_world.translation.copy()
    # Endrohre: Mitte der hintersten Flaeche. Namen: exhaust_tip_1 .. exhaust_tip_4 (Reihenfolge egal)
    tips = []
    for o in meshes():
        if starts(o, "exhaust_tip"):
            pts = verts_world(o)
            rear = min(p.y for p in pts)
            ring = [p for p in pts if p.y < rear + 0.01]
            lo = Vector(min(p[i] for p in ring) for i in range(3))
            hi = Vector(max(p[i] for p in ring) for i in range(3))
            tips.append(Vector(((lo.x + hi.x) / 2, rear, (lo.z + hi.z) / 2)))
    if len(tips) == 4:
        left = sorted((t for t in tips if t.x < 0), key=lambda t: t.x)    # aussen, innen
        right = sorted((t for t in tips if t.x > 0), key=lambda t: -t.x)  # aussen, innen
        if len(left) == len(right) == 2:
            for (ln, rn), l, r in zip((("exhaust", "exhaust_2"), ("exhaust_3", "exhaust_4")), left, right):
                # Spiegelpaar mitteln: exakt symmetrisch, auch wenn das Mesh es nicht ganz ist
                x, y, z = (abs(l.x) + r.x) / 2, (l.y + r.y) / 2, (l.z + r.z) / 2
                out[ln], out[rn] = Vector((-x, y, z)), Vector((x, y, z))
    return out


def ensure_dummies(rep, fix):
    coll = bpy.data.collections.get(COLLECTION)
    if not coll and fix:
        coll = bpy.data.collections.new(COLLECTION)
        bpy.context.scene.collection.children.link(coll)
    measured = measured_positions()
    created, moved, missing = [], [], []
    for name, (_, pos) in SPEC.items():
        want = measured.get(name, Vector(pos))
        obj = dummy(name)
        if obj is None:
            if not fix:
                missing.append(name)
                continue
            clash = bpy.data.objects.get(name)
            if clash:  # Mesh traegt den Bone-Namen: Mesh umbenennen, sonst heisst der Dummy "wheel_lf.001"
                clash.name = f"{name}_mesh"
            obj = bpy.data.objects.new(name, None)
            shape, size = next((s for key, s in SHAPES.items() if name.startswith(key)), ("PLAIN_AXES", 0.08))
            obj.empty_display_type, obj.empty_display_size = shape, size
            coll.objects.link(obj)
            obj.matrix_world = Matrix.Translation(want) @ Matrix.Rotation(math.radians(-TILT.get(name, 0.0)), 4, "X")
            created.append(name)
        elif name in measured and (obj.matrix_world.translation - want).length > TOLERANCE:
            if fix:
                obj.matrix_world = Matrix.Translation(want)
            moved.append(name)
    bpy.context.view_layer.update()
    if missing:
        rep.error("Fehlende Dummies: " + ", ".join(missing))
    if created:
        rep.ok(f"{len(created)} Dummies angelegt")
    if moved:
        (rep.ok if fix else rep.warn)("Abweichend vom Mesh" + (", korrigiert: " if fix else ": ") + ", ".join(moved))
    if fix:  # Elternstruktur wie spaeter im Skelett, Weltposition bleibt erhalten
        for name, (parent, _) in SPEC.items():
            obj, par = dummy(name), dummy(parent) if parent else None
            if obj and par and obj.parent != par:
                world = obj.matrix_world.copy()
                obj.parent = par
                obj.matrix_world = world
        bpy.context.view_layer.update()


def check_symmetry(rep):
    bad = []
    for l, r in MIRRORED:
        a, b = dummy(l), dummy(r)
        if a and b:
            pa, pb = a.matrix_world.translation, b.matrix_world.translation
            if (Vector((-pa.x, pa.y, pa.z)) - pb).length > 0.001:
                bad.append(f"{l}/{r}")
    rep.error("Nicht spiegelsymmetrisch: " + ", ".join(bad)) if bad else rep.ok("Alle Links/Rechts-Paare sind symmetrisch")
    pos = [dummy(n) for n in EXHAUSTS]
    if all(pos):
        p = [o.matrix_world.translation for o in pos]
        same = max(v.z for v in p) - min(v.z for v in p) < 0.02
        (rep.ok if same else rep.warn)("4 Endrohre: " + ", ".join(f"{n}=({v.x:+.3f}|{v.y:.3f}|{v.z:.3f})" for n, v in zip(EXHAUSTS, p)))


# --------------------------------------------------------------------------- 3) Fluegel und Cockpitsicht
def check_wing(rep, fix):
    blade = next((o for o in meshes() if starts(o, "wing_blade", "avarongt_wing")), None)
    pivot = dummy("wing_aero")
    if not blade or not pivot:
        rep.warn("wing_blade oder wing_aero fehlt, Fluegelpruefung uebersprungen")
        return
    if fix:
        # Ursprung des Blatts = Drehachse, dann passt das exportierte Prop ohne Offset auf den Bone
        centre = pivot.matrix_world.translation
        local = blade.matrix_world.inverted() @ centre
        blade.data.transform(Matrix.Translation(-local))
        blade.matrix_world = blade.matrix_world @ Matrix.Translation(local)
        con = blade.constraints.get("AERO_LIMIT") or blade.constraints.new("LIMIT_ROTATION")
        con.name, con.owner_space = "AERO_LIMIT", "LOCAL"
        con.use_limit_x = con.use_limit_y = con.use_limit_z = True
        con.min_x, con.max_x = math.radians(-WING_MAX), math.radians(-WING_MIN)
        bpy.context.view_layer.update()
    body = bvh([o for o in meshes() if o is not blade and not starts(o, "wing_pylon")])
    centre = pivot.matrix_world.translation
    pts, faces = verts_world(blade), [list(p.vertices) for p in blade.data.polygons]
    hits = []
    for deg in range(int(WING_MIN), int(WING_MAX) + 1, 5):
        rot = Matrix.Translation(centre) @ Matrix.Rotation(math.radians(-deg), 4, "X") @ Matrix.Translation(-centre)
        if BVHTree.FromPolygons([rot @ p for p in pts], faces).overlap(body):
            hits.append(deg)
    if hits:
        rep.error(f"Fluegel schneidet die Karosserie bei {hits} Grad")
    else:
        rep.ok(f"Fluegel frei beweglich von {WING_MIN:.0f} bis {WING_MAX:.0f} Grad")


def check_first_person(rep):
    seat, dials = dummy("seat_dside_f"), dummy("dials")
    if not seat or not dials:
        return
    eye = seat.matrix_world.translation + EYE_OFFSET
    down = math.degrees(math.atan2(eye.z - dials.matrix_world.translation.z, dials.matrix_world.translation.y - eye.y))
    (rep.ok if 5.0 < down < 22.0 else rep.warn)(f"Blick aufs Display: {down:.1f} Grad nach unten (gut: 5 bis 22)")
    shell = [o for o in meshes() if starts(o, "bodyshell", "roof")]
    if shell:
        hit = bvh(shell).ray_cast(eye, Vector((0.0, 0.0, 1.0)))
        if hit[0]:
            room = hit[0].z - eye.z
            (rep.ok if room > 0.10 else rep.warn)(f"Kopffreiheit der Kamera: {room * 100:.0f} cm")
    hood = [o for o in meshes() if starts(o, "bonnet", "wing_lf")]
    if hood:
        top = max((p for o in hood for p in verts_world(o)), key=lambda p: math.atan2(p.z - eye.z, p.y - eye.y))
        ang = math.degrees(math.atan2(eye.z - top.z, top.y - eye.y))
        (rep.ok if 1.0 < ang < 12.0 else rep.warn)(f"Haubenkante liegt {ang:.1f} Grad unter der Blickachse (gut: 1 bis 12)")


# --------------------------------------------------------------------------- 4) Sichtcarbon-UVs
def carbon_uv(objs, tile=0.10, uv_name="UVMap 0"):
    """Box-Projektion in echten Metern: jede Carbon-Flaeche bekommt dieselbe Webgroesse und Richtung.

    tile = Kantenlaenge einer Texturkachel in Metern. Rechts wird gespiegelt, damit das Fischgraet
    an der Fahrzeugmitte zusammenlaeuft.
    """
    for o in objs:
        layer = o.data.uv_layers.get(uv_name) or o.data.uv_layers.new(name=uv_name)
        normal_m = o.matrix_world.to_3x3().inverted().transposed()
        for poly in o.data.polygons:
            n = normal_m @ poly.normal
            axis = max(range(3), key=lambda i: abs(n[i]))
            for li in poly.loop_indices:
                p = o.matrix_world @ o.data.vertices[o.data.loops[li].vertex_index].co
                side = -1.0 if p.x > 0 else 1.0
                u, v = {0: (p.y, p.z), 1: (p.x * side, p.z), 2: (p.x * side, p.y)}[axis]
                layer.data[li].uv = (u / tile, v / tile)


# Livery-Vorlage: Zonen in UV-Koordinaten, Massstab ueberall 5.5 m = 1.0
LIVERY_SPAN = 5.5
LIVERY_ZONES = {               # u0, v0 der Zone, Weltpunkt an dieser Ecke
    "left":  (0.02, 0.765), "right": (0.02, 0.530), "top": (0.02, 0.165),
    "front": (0.02, 0.005), "rear": (0.52, 0.005),
}
LIVERY_FRONT_SCALE = 0.72      # Front und Heck etwas kleiner, damit alles in ein Quadrat passt


def livery_uv(objs, uv_name="UVMap 1"):
    """Zweiter UV-Kanal fuer avarongt_sign_1..4: planar projiziert und von aussen lesbar."""
    s, y0 = 1.0 / LIVERY_SPAN, 2.40
    for o in objs:
        layer = o.data.uv_layers.get(uv_name) or o.data.uv_layers.new(name=uv_name)
        normal_m = o.matrix_world.to_3x3().inverted().transposed()
        for poly in o.data.polygons:
            n = (normal_m @ poly.normal).normalized()
            if n.z > 0.62:
                zone = "top"
            elif abs(n.x) >= abs(n.y) * 0.9:
                zone = "left" if n.x < 0 else "right"
            else:
                zone = "front" if n.y > 0 else "rear"
            u0, v0 = LIVERY_ZONES[zone]
            f = s * LIVERY_FRONT_SCALE
            for li in poly.loop_indices:
                p = o.matrix_world @ o.data.vertices[o.data.loops[li].vertex_index].co
                layer.data[li].uv = {
                    "left": (u0 + (y0 - p.y) * s, v0 + p.z * s),
                    "right": (u0 + (p.y + 2.50) * s, v0 + p.z * s),   # lesbar: Heck links, Front rechts
                    "top": (u0 + (y0 - p.y) * s, v0 + (p.x + 1.0) * s),
                    "front": (u0 + (1.0 - p.x) * f, v0 + p.z * f),
                    "rear": (u0 + (p.x + 1.0) * f, v0 + p.z * f),
                }[zone]


# --------------------------------------------------------------------------- 5) Armature
def build_armature(rep, name="avarongt"):
    """Skelett aus den Dummies, Ursprung EXPORT_ORIGIN_Z ueber dem Boden, bereit fuer Sollumz."""
    old = bpy.data.objects.get(name)
    if old and old.type == "ARMATURE":
        bpy.data.objects.remove(old, do_unlink=True)
    arm = bpy.data.objects.new(name, bpy.data.armatures.new(name))
    bpy.context.scene.collection.objects.link(arm)
    arm.location.z = EXPORT_ORIGIN_Z
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    inv = arm.matrix_world.inverted()
    for bone_name, (parent, _) in SPEC.items():
        src = dummy(bone_name)
        if not src:
            continue
        head = Vector() if bone_name in ("chassis", "chassis_dummy", "bodyshell") else inv @ src.matrix_world.translation
        eb = arm.data.edit_bones.new(bone_name)
        axis = Vector((0.0, 0.05, 0.0))  # Bone-Achsen = Weltachsen ...
        if bone_name in TILT:            # ... ausser beim Lenkrad
            axis = src.matrix_world.to_quaternion() @ axis
        eb.head, eb.tail, eb.roll = head, head + axis, 0.0
        if parent:
            eb.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    if hasattr(arm, "sollum_type"):
        arm.sollum_type = "sollumz_fragment"
        rep.ok("Sollumz erkannt: Armature als Fragment markiert")
    rep.ok(f"Armature mit {len(arm.data.bones)} Bones, Ursprung {EXPORT_ORIGIN_Z:.2f} m ueber dem Boden")
    return arm


# --------------------------------------------------------------------------- Ablauf
def run(fix=False, armature=False):
    rep = Report()
    if check_scale(rep, fix):
        check_orientation(rep, fix)
        fix_wheel_pivots(rep, fix)
        check_ground(rep, fix)
        check_clearance(rep)
    ensure_dummies(rep, fix)
    check_symmetry(rep)
    if meshes():
        check_wing(rep, fix)
        check_first_person(rep)
    if armature:
        build_armature(rep)
    rep.dump()
    return rep


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--fix", action="store_true", help="korrigieren statt nur pruefen")
    ap.add_argument("--armature", action="store_true", help="Skelett erzeugen")
    ap.add_argument("--save", help="Ergebnis als .blend speichern")
    args = ap.parse_args(argv)
    report = run(args.fix, args.armature)
    if args.save:
        bpy.ops.wm.save_as_mainfile(filepath=args.save)
    if bpy.app.background and report.errors:
        sys.exit(1)
