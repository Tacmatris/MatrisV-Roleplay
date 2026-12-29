"""Innenraum, Motorraum und Kofferraum. Alles sitzt mit Abstand hinter der Aussenhaut."""
import math

import numpy as np

from . import body, shell, solids
from .exterior import sampler
from .materials import get as mat
from .surface import Surf, rounded, sdf, smoothstep, spline, to_object

SEAT_X = .370


def flipped(s, d):
    """Innenseite einer Flaeche: um d nach innen versetzt und umgedreht."""
    return Surf(s.v - s.n * d, -s.n, [f[::-1] for f in s.f])


def inner_skins(car, P, half):
    # Himmel und Saeulen: Innenseite der Kabine ohne Scheiben
    k = body.curves()
    cab = half.keep(np.maximum.reduce([.895 - half.v[:, 2], half.v[:, 1] - .80, -1.70 - half.v[:, 1]]))
    for n, proj, hi in (("windscreen", body.plan, None), ("windscreen_r", body.plan, None), ("window_f", body.side, None), ("window_q", body.side, None)):
        cab = cab.cut(lambda q: body.limited(sdf(k[n], proj(q)) - .004, (q.v[:, 0] > .5) if n.startswith("window_") else (q.v[:, 2] > .8)), 0, .02)[1]
    car.add(to_object("headliner", flipped(cab.symmetric(), .016), mat("alcantara")), "bodyshell", 1)
    # Tuerverkleidung
    d = P["door"]
    d = d.keep(np.maximum.reduce([.26 - d.v[:, 2], d.v[:, 1] - .70, -.55 - d.v[:, 1]]))
    car.pair(to_object("door_card", flipped(d, .060), mat("leather")), "door_{d}_f", 1)
    o = solids.loft("door_arm", [[(.862 - w, y, z - h), (.862, y, z - h), (.862, y, z + h), (.862 - w * .8, y, z + h)]
                                 for y, w, z, h in ((.42, .010, .60, .015), (.25, .055, .60, .030), (-.05, .072, .59, .035), (-.32, .065, .585, .035), (-.48, .012, .58, .02))], "leather_red", bevel=.006)
    car.pair(o, "door_{d}_f", 1)
    car.pair(solids.tube("door_pull", [(.80, .20, .655), (.775, .15, .690), (.772, .0, .700), (.80, -.05, .665)], .008, "chrome", 8), "door_{d}_f", 0)
    o = solids.prism("door_speaker", [(.50 + math.cos(a) * .075, .40 + math.sin(a) * .075) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)], "x", .846, .862, "plastic", bevel=.004)
    car.pair(o, "door_{d}_f", 0)
    # Bruestung der Tuer am Fensterschacht
    ys = np.linspace(.62, -.55, 12)
    c5 = spline([a[0] for a in shell.C[5]], [a[1] for a in shell.C[5]])
    rings = [[(float(c5(y)) - .012, y, float(body.belt_z(y)) - .004), (float(c5(y)) - .012, y, float(body.belt_z(y)) - .06), (.862, y, .74), (.835, y, .80), (float(c5(y)) - .050, y, float(body.belt_z(y)) - .012)] for y in ys]
    car.pair(solids.loft("door_sill", rings, "leather", angle=50), "door_{d}_f", 1)


def tub(car):
    v = [[(-.80, y, z), (.80, y, z), (.80, y, z - .02), (-.80, y, z - .02)] for y, z in ((.98, .52), (.86, .30), (.62, .205), (-.62, .205), (-.80, .34), (-1.05, .42))]
    car.add(solids.loft("cabin_floor", v, "carpet", angle=30), "chassis", 1)
    car.add(solids.loft("firewall", [[(-.80, .90, .30), (.80, .90, .30), (.80, .86, .30), (-.80, .86, .30)], [(-.72, .86, .872), (.72, .86, .872), (.72, .82, .872), (-.72, .82, .872)]], "carpet"), "chassis", 1)
    side = [(.80, .205), (.80, .42), (.86, .42), (.86, .16)]
    car.pair(solids.loft("sill_inner", [[(a, y, b) for a, b in side] for y in (.72, -.62)], "carpet"), "chassis", 1)
    # Bereich hinter den Vordersitzen: Verkleidung, Notsitze, Hutablage
    rings = []
    for y, z, w in ((-.62, .215, .80), (-.74, .43, .80), (-1.02, .46, .78), (-1.10, .52, .76), (-1.27, .84, .70), (-1.36, .885, .69), (-1.66, .905, .60)):
        rings.append([(-w, y, z), (-w * .55, y, z + .018), (-.09, y, z - .008), (.09, y, z - .008), (w * .55, y, z + .018), (w, y, z), (w, y - .02, z - .04), (-w, y - .02, z - .04)])
    car.add(solids.loft("rear_shelf", rings, "alcantara", angle=40), "chassis", 1)
    for s in (1, -1):
        pad = [(-.17, .0), (.17, .0), (.19, .03), (.13, .055), (-.13, .055), (-.19, .03)]
        car.add(solids.loft(f"rear_seat{s}", [[(s * .36 + a * k, y, z + b * k) for a, b in pad] for y, z, k in ((-.78, .44, .85), (-.84, .455, 1), (-1.00, .47, 1), (-1.06, .53, 1), (-1.19, .75, .95), (-1.22, .82, .7))],
                            "leather", angle=45), "chassis", 1)
    q = [(-1.27, .40), (-1.27, .90), (-.90, .92), (-.62, .90), (-.62, .24)]
    car.pair(solids.prism("rear_side", q, "x", .795, .85, "leather"), "chassis", 1)
    car.pair(solids.prism("kick", [(.95, .30), (.95, .86), (.70, .85), (.66, .22)], "x", .795, .85, "carpet"), "chassis", 1)


def pad(name, sections, material, angle=60, **kw):
    """Polster aus Querschnitten (Mitte, Halbbreite, Dicke, Wange, Richtung)."""
    return solids.loft(name, sections, material, angle=angle, **kw)


def seat(car, sx, side):
    x0 = sx * SEAT_X
    parts = []

    def section(c, along, up, hw, t, bol):
        """Querschnitt mit Seitenwangen: c = Mitte, up = Polsternormale."""
        u = [-1, -.96, -.80, -.62, -.50, 0, .50, .62, .80, .96, 1]
        h = [.0, bol * .75, bol, bol * .62, .0, -.008, .0, bol * .62, bol, bol * .75, .0]
        top = [(x0 + a * hw, c[0] + up[0] * (t + b), c[1] + up[1] * (t + b)) for a, b in zip(u, h)]
        return top + [(x0 + hw * .92, c[0] - up[0] * t * .6, c[1] - up[1] * t * .6), (x0 - hw * .92, c[0] - up[0] * t * .6, c[1] - up[1] * t * .6)]
    # Sitzflaeche
    rings = [section((y, z), None, (0.0 + n, 1.0), w, t, b) for y, z, w, t, b, n in
             ((.215, .372, .195, .020, .005, .5), (.200, .395, .225, .045, .030, .3), (.12, .390, .240, .050, .045, .05), (-.05, .372, .243, .050, .055, 0), (-.20, .365, .240, .050, .055, 0), (-.27, .370, .225, .035, .04, 0))]
    parts.append(pad("s1", rings, "leather"))
    # Lehne
    path = [(-.235, .395), (-.255, .50), (-.285, .62), (-.325, .74), (-.365, .85), (-.395, .925), (-.412, .985)]
    ws, ts, bs = (.205, .245, .255, .258, .235, .180, .125), (.045, .05, .05, .045, .042, .038, .035), (.03, .065, .080, .070, .045, .018, .008)
    rings = []
    for (y, z), w, t, b in zip(path, ws, ts, bs):
        rings.append(section((y, z), None, (.965, .262), w, t, b))
    parts.append(pad("s2", rings, "leather"))
    # Kopfstuetze
    rings = [section((y, z), None, (.97, .22), w, t, .012) for y, z, w, t in ((-.410, .990, .095, .028), (-.412, 1.005, .118, .036), (-.424, 1.055, .124, .038), (-.436, 1.100, .115, .034), (-.442, 1.118, .080, .020))]
    parts.append(pad("s3", rings, "leather"))
    # rote Mittelbahnen und Schale
    for z0, z1, off in ((.47, .86, 0),):
        r = []
        for z in np.linspace(z0, z1, 7):
            y = float(spline([a[1] for a in path], [a[0] for a in path])(z))
            r.append([(x0 - .115, y + .0465, z + .012), (x0, y + .040, z + .010), (x0 + .115, y + .0465, z + .012), (x0 + .115, y + .030, z + .008), (x0 - .115, y + .030, z + .008)])
        parts.append(pad("s4", r, "leather_red"))
    r = [[(x0 - .115, y, z + .0515), (x0, y, z + .0445), (x0 + .115, y, z + .0515), (x0 + .115, y, z + .03), (x0 - .115, y, z + .03)] for y, z in ((.165, .393), (.05, .3815), (-.08, .370), (-.19, .3655))]
    parts.append(pad("s5", r, "leather_red"))
    r = [[(x0 - w, y - .055, z), (x0 - w * .8, y - .085, z), (x0 + w * .8, y - .085, z), (x0 + w, y - .055, z), (x0 + w, y - .02, z), (x0 - w, y - .02, z)] for (y, z), w in zip(path, (.21, .25, .262, .264, .24, .185, .13))]
    parts.append(pad("s6", r, "carbon"))
    parts.append(solids.box("s7", (x0 - .19, -.24, .205), (x0 + .19, .17, .335), "plastic", bevel=.02))
    for s in (1, -1):
        parts.append(solids.tube("belt", [(x0 + s * .07, -.345, .905), (x0 + s * .075, -.285, .80), (x0 + s * .085, -.225, .62), (x0 + s * .10, -.19, .50)], .004, "leather_red", 5))
    car.add(solids.join(f"seat_{side}", parts), f"seat_{side}_f", 1)


def dash(car, half):
    # Armaturenbrett: Querschnitt ueber die Breite gezogen
    rings = []
    for x in np.linspace(-.795, .795, 27):
        d = math.exp(-((x + SEAT_X) / .20) ** 4)
        e = smoothstep(.55, .80, abs(x))
        rings.append([(x, .84, .868), (x, .66, .888 + .006 * d), (x, .52, .878 + .034 * d), (x, .455 - .025 * d - .03 * e, .862 + .034 * d), (x, .440 - .03 * d - .03 * e, .838 + .034 * d),
                      (x, .475 - .05 * e, .800 + .010 * d), (x, .490 - .05 * e, .735), (x, .500 - .04 * e, .640), (x, .60, .560), (x, .84, .560)])
    car.add(solids.loft("dashboard", rings, "leather", angle=40), "chassis", 1)
    rings = [[(x, .468 - .05 * smoothstep(.55, .80, abs(x)), .792), (x, .458 - .05 * smoothstep(.55, .80, abs(x)), .786), (x, .470 - .05 * smoothstep(.55, .80, abs(x)), .748), (x, .49, .748), (x, .49, .792)] for x in np.linspace(-.12, .795, 14)]
    car.add(solids.loft("dash_trim", rings, "carbon", angle=40), "chassis", 1)
    e = lambda x: .05 * smoothstep(.55, .80, abs(x))
    rings = [[(x, .472 - e(x), .742), (x, .468 - e(x), .736), (x, .480 - e(x), .655), (x, .50, .650), (x, .50, .742)] for x in np.linspace(-.795, .795, 27) if not -.22 < x < -.215]
    car.add(solids.loft("dash_pad", rings, "leather_red", angle=40), "chassis", 1)
    rings = [[(x, .4555 - e(x), .7955), (x, .4545 - e(x), .7935), (x, .47, .7935), (x, .47, .7955)] for x in np.linspace(-.12, .795, 14)]
    car.add(solids.loft("dash_glow", rings, "led_red", angle=40), "interiorlight", 1)
    for i, x in enumerate((.02, .14, .66, -.68)):
        car.add(solids.prism(f"air_vent{i}", rounded([(x - .048, .806), (x + .048, .806), (x + .044, .838), (x - .044, .838)], .008), "y", .425 if x > -.5 else .41, .47, "gloss", bevel=.002), "chassis", 0)
        for j in range(3):
            car.add(solids.box(f"air_fin{i}{j}", (x - .040, .420 if x > -.5 else .404, .811 + j * .009), (x + .040, .43 if x > -.5 else .415, .8135 + j * .009), "chrome"), "chassis", 0)
    # Instrumentendisplay: gleiche Lage wie der Bone dials
    c, t = np.array([-SEAT_X, .405, .845]), math.radians(14)
    def screen(name, c, w, h, t, bone, material):
        def p(a, b, d):
            return c + np.array([a, b * math.sin(t) + d * math.cos(t) * -1, b * math.cos(t) - d * math.sin(t)])
        fr = rounded([(-w - .008, -h - .008), (w + .008, -h - .008), (w + .008, h + .008), (-w - .008, h + .008)], .012, 4)
        car.add(solids.loft(name + "_frame", [[p(a, b, -.012) for a, b in fr], [p(a, b, 0) for a, b in fr]], "gloss", bevel=.0015), bone, 1)
        q = [p(-w, -h, .0008), p(w, -h, .0008), p(w, h, .0008), p(-w, h, .0008)]
        o = solids.solid(name, q, [[0, 1, 2, 3]], material, recalc=False)
        uv = o.data.uv_layers.new(name="UVMap 0")
        for li, co in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
            uv.data[li].uv = co
        car.add(o, bone, 1)
    screen("cluster", c, .118, .040, t, "dials", "screen")
    screen("infotainment", np.array([.075, .425, .735]), .088, .044, math.radians(12), "chassis", "media")
    # Mittelkonsole
    rings = []
    for y, z, w in ((.49, .690, .125), (.40, .640, .120), (.28, .515, .105), (.10, .480, .098), (-.18, .490, .098), (-.24, .545, .092), (-.52, .560, .088), (-.60, .540, .080), (-.62, .30, .080)):
        rings.append([(-w, y, .205), (-w, y, z - .025), (-w + .016, y, z), (w - .016, y, z), (w, y, z - .025), (w, y, .205)])
    car.add(solids.loft("console", rings, "leather", angle=30), "chassis", 1)
    r = [[(-.075, y, z + .0015), (.075, y, z + .0015), (.075, y, z - .01), (-.075, y, z - .01)] for y, z in ((.395, .640), (.285, .518), (.10, .482), (-.17, .492))]
    car.add(solids.loft("console_trim", r, "carbon"), "chassis", 1)
    car.add(solids.lathe("mode_knob", [(.0, .026), (.018, .025), (.021, .021), (.021, 0)], (0, .14, .482), "chrome", 28, axis="z", angle=30), "chassis", 0)
    car.add(solids.loft("shifter", [[(-.014, .02, .482), (.014, .02, .482), (.014, -.02, .482), (-.014, -.02, .482)], [(-.017, .03, .535), (.017, .03, .535), (.017, -.018, .540), (-.017, -.018, .540)], [(-.012, .036, .556), (.012, .036, .556), (.012, -.008, .558), (-.012, -.008, .558)]], "leather_red", bevel=.006), "chassis", 0)
    for i, x in enumerate((-.045, .045)):
        car.add(solids.lathe(f"cup{i}", [(.002, .040), (.004, .036), (-.05, .033), (-.05, 0)], (x, -.10, .4895), "gloss", 24, axis="z", angle=30), "chassis", 0)
    for i, (x, w) in enumerate(((-.31, .030), (-.44, .048))):
        car.add(solids.box(f"pedal{i}", (x - w, .690, .30 + .02 * i), (x + w, .705, .40), "steel", bevel=.004), "chassis", 0)
        car.add(solids.tube(f"pedal_arm{i}", [(x, .705, .37), (x, .76, .52), (x, .80, .60)], .008, "plastic", 6), "chassis", 0)
    # Innenspiegel und Sonnenblenden
    car.add(solids.prism("mirror_in", rounded([(-.115, 1.052), (.115, 1.052), (.108, 1.108), (-.108, 1.108)], .02), "y", .235, .258, "gloss", bevel=.006), "chassis", 1)
    car.add(solids.box("mirror_in_glass", (-.102, .2335, 1.058), (.102, .2350, 1.102), "chrome"), "chassis", 0)
    car.add(solids.tube("mirror_in_arm", [(0, .255, 1.085), (0, .285, 1.105), (0, .30, 1.115)], .008, "plastic", 6), "chassis", 0)


def steering(car):
    """Lenkrad mit Drehachse in der Saeule. Neigung wie TILT im Rig-Skript."""
    c, t = np.array([-SEAT_X, .270, .790]), math.radians(22)
    ax = np.array([0, math.cos(t), -math.sin(t)])
    up = np.array([0, math.sin(t), math.cos(t)])
    rt = np.array([1.0, 0, 0])
    R = .172
    parts, rings, thumb = [], [], []
    path = []
    for a in np.linspace(0, 2 * math.pi, 56, endpoint=False):
        x, z = math.sin(a) * R, math.cos(a) * R
        z = max(z, -R * .80)                                  # unten abgeflacht
        path.append(c + rt * x * (1.02) + up * z)
    path.append(path[0])
    path.append(path[1])
    parts.append(solids.tube("rim_", path, .0155, "alcantara", 10, caps=False))
    for a in (90, 270, 180):
        r = math.radians(a)
        d = rt * math.sin(r) + up * math.cos(r)
        s = rt * math.cos(r) - up * math.sin(r)
        end = R * (.80 if a == 180 else 1.0) - .006
        ringss = []
        for q, w, off in ((.03, .030, .012), (.08, .022, .006), (end, .014, 0)):
            ringss.append([c + d * q + s * w + ax * (off + .005), c + d * q + s * w * .8 + ax * (off - .006), c + d * q - s * w * .8 + ax * (off - .006), c + d * q - s * w + ax * (off + .005)])
        parts.append(solids.loft("spoke_", ringss, "carbon", bevel=.002))
    hub = rounded([(-.062, .040), (.062, .040), (.050, -.050), (-.050, -.050)], .022, 5)
    parts.append(solids.loft("hub_", [[c + rt * a * k + up * b * k + ax * h for a, b in hub] for h, k in ((.06, .5), (.02, .95), (-.006, 1), (-.016, .90), (-.019, .6))], "leather", angle=40))
    for m, h in ((1, .0), (-1, .0)):
        parts.append(solids.loft("paddle", [[c + rt * m * a + up * b + ax * d for a, b, d in q] for q in
                                            ([(.075, .015, .030), (.140, .055, .030), (.150, .020, .030), (.145, -.025, .030), (.080, -.012, .030)],
                                             [(.075, .015, .034), (.140, .055, .034), (.150, .020, .034), (.145, -.025, .034), (.080, -.012, .034)])], "carbon"))
    tri = [(0, .024), (.010, -.006), (.022, -.012), (0, -.022), (-.022, -.012), (-.010, -.006)]
    parts.append(solids.loft("logo", [[c + rt * a + up * b + ax * h for a, b in tri] for h in (-.018, -.0215)], "chrome", angle=20))
    dial = solids.lathe("dial", [(.0, .013), (.010, .0125), (.012, .010), (.012, 0)], (0, 0, 0), "leather_red", 20, axis="z", angle=30)
    from mathutils import Matrix, Vector
    m = Matrix((tuple(rt), tuple(np.cross(-ax, rt)), tuple(-ax))).transposed().to_4x4()
    m.translation = Vector(c + rt * .040 - up * .058 - ax * .008)
    dial.matrix_world = m
    import bpy
    bpy.context.view_layer.update()
    parts.append(dial)
    car.add(solids.join("steeringwheel_mesh", parts), "steeringwheel", 1)
    car.add(solids.tube("column", [c + ax * .055, c + ax * .20], .032, "plastic", 12), "chassis", 1)


def bays(car, P):
    """Motorraum und Kofferraum, sichtbar bei offenen Klappen."""
    rings = []
    for y, w, z in ((2.02, .52, .56), (1.90, .60, .60), (1.20, .59, .70), (.92, .60, .78)):
        rings.append([(-w, y, z), (-w * .98, y, .30), (w * .98, y, .30), (w, y, z)])
    car.add(solids.loft("engine_bay", rings, "plastic", caps=False, closed=False, angle=30), "chassis", 1)
    parts = [solids.box("block", (-.26, .98, .33), (.26, 1.62, .60), "steel", bevel=.02)]
    for s in (1, -1):
        parts.append(solids.loft("head", [[(s * .10, y, .66), (s * .27, y, .60), (s * .30, y, .53), (s * .10, y, .53)] for y in (1.02, 1.60)], "leather_red", bevel=.012))
        for i in range(4):
            parts.append(solids.tube("runner", [(s * .20, 1.09 + i * .145, .635), (s * .14, 1.09 + i * .145, .690), (s * .05, 1.09 + i * .145, .700)], .022, "steel", 10))
        parts.append(solids.lathe("turbo", [(-.05, .03), (-.05, .075), (-.02, .085), (.02, .085), (.05, .06), (.05, 0)], (s * .40, 1.72, .46), "steel", 24, angle=30))
        parts.append(solids.tube("pipe", [(s * .40, 1.72, .54), (s * .36, 1.80, .62), (s * .22, 1.84, .66), (s * .06, 1.76, .69)], .030, "chrome", 12))
        parts.append(solids.tube("strut", [(s * .54, 1.30, .72), (s * .20, 1.02, .775), (0, .94, .80)], .012, "carbon", 8))
    parts.append(solids.loft("plenum", [[(-.075, y, .690), (.075, y, .690), (.060, y, .738 - d), (-.060, y, .738 - d)] for y, d in ((1.02, .01), (1.10, 0), (1.60, .012), (1.68, .025))], "carbon", bevel=.010))
    parts.append(solids.box("radiator", (-.46, 1.98, .30), (.46, 2.03, .56), "plastic", bevel=.005))
    parts.append(solids.box("tank", (.36, 1.02, .58), (.54, 1.22, .70), "plastic", bevel=.02))
    parts.append(solids.box("battery", (-.55, 1.02, .55), (-.36, 1.24, .69), "plastic", bevel=.01))
    car.add(solids.join("engine_mesh", parts), "engine", 1)
    rings = [[(-w, y, zt), (-w * .95, y, .42), (w * .95, y, .42), (w, y, zt)] for y, w, zt in ((-1.70, .52, .88), (-2.0, .52, .82), (-2.20, .50, .74))]
    car.add(solids.loft("trunk", rings, "carpet", closed=False, caps=False, angle=30), "chassis", 1)
    for n, d, m in (("bonnet", .020, "plastic"), ("boot", .016, "carpet")):
        s = P[n]
        if n == "boot":
            s = s.keep(.70 - s.v[:, 2])
        car.add(to_object(n + "_inner", flipped(s.symmetric(), d), mat(m)), n, 1)


def fit_inside(car, half, names, dx=.035, dz=.022):
    """Drueckt Innenteile so weit nach innen, dass sie nirgends durch die Aussenhaut stehen."""
    side, top = half.keep(.30 - half.n[:, 0]), half.keep(.25 - half.n[:, 2])
    fx, fz = sampler(side, 0), sampler(top, 2)
    for o in car.parts:
        if not o.name.startswith(names):
            continue
        me = o.data
        v = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("co", v)
        v = v.reshape(-1, 3)
        v[:, 2] = np.minimum(v[:, 2], fz(np.stack([np.abs(v[:, 0]), v[:, 1]], 1)) - dz)
        v[:, 0] = np.sign(v[:, 0]) * np.minimum(np.abs(v[:, 0]), fx(v[:, 1:]) - dx)
        me.vertices.foreach_set("co", v.ravel())
        me.update()


def build(car, P, half):
    inner_skins(car, P, half)
    tub(car)
    seat(car, -1, "dside")
    seat(car, 1, "pside")
    dash(car, half)
    steering(car)
    bays(car, P)
    fit_inside(car, half, ("dash", "firewall", "kick", "rear_side", "rear_shelf", "rear_seat", "mirror_in", "air_", "door_card", "engine_bay", "trunk"))
