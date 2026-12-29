"""UV-Kanal 0 (Material) und 1 (Design) fuer alle Teile, ohne Handarbeit."""
import math

import numpy as np

TILE = {"carbon": .10, "leather": .075, "leather_red": .075, "alcantara": .10, "plastic": .12, "carpet": .10, "rubber": .15}
SPAN = 5.5


def unwrap(o, zones=None, front_scale=None):
    me = o.data
    nl = len(me.loops)
    mw = np.array(o.matrix_world)
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    local = co.reshape(-1, 3)
    world = local @ mw[:3, :3].T + mw[:3, 3]
    vi = np.empty(nl, int)
    me.loops.foreach_get("vertex_index", vi)
    cnt = np.empty(len(me.polygons), int)
    me.polygons.foreach_get("loop_total", cnt)
    pi = np.repeat(np.arange(len(cnt)), cnt)
    pn = np.empty(len(cnt) * 3)
    me.polygons.foreach_get("normal", pn)
    pn = pn.reshape(-1, 3) @ mw[:3, :3].T
    mi = np.empty(len(cnt), int)
    me.polygons.foreach_get("material_index", mi)
    names = [m.name for m in me.materials]
    p, ax = world[vi], np.abs(pn).argmax(1)[pi]
    tile = np.array([TILE.get(n, .5) for n in names])[mi][pi]
    side = np.where(p[:, 0] > 0, -1.0, 1.0)
    u = np.where(ax == 0, p[:, 1], p[:, 0] * side) / tile
    v = np.where(ax == 2, p[:, 1], p[:, 2]) / tile
    uv = np.stack([u, v], 1)
    is_mat = lambda n: (mi == names.index(n))[pi] if n in names else np.zeros(nl, bool)
    m = is_mat("tyre")
    if m.any():
        q = local[vi]
        a = np.arctan2(q[:, 1], q[:, 2]) / (2 * math.pi)
        first = np.r_[0, np.cumsum(cnt)[:-1]][pi]              # Naht: Winkel an der ersten Ecke ausrichten
        a = a - np.round(a - a[first])
        r = np.hypot(q[:, 1], q[:, 2])
        fr = np.zeros(len(cnt))
        np.add.at(fr, pi, r)
        tread = ((fr / cnt) > .3385)[pi]
        t_uv = np.stack([a * 8, .5 + .5 * np.clip((q[:, 0] + .155) / .31, 0, 1)], 1)
        s_uv = np.stack([a * 2 * np.where(q[:, 0] > 0, 1, -1), np.clip((r - .256) / (.347 - .256), 0, 1) * .495], 1)
        uv[m] = np.where(tread[:, None], t_uv, s_uv)[m]
    m = is_mat("plate")
    if m.any():
        uv[m] = np.stack([(p[:, 0] + .128) / .256, (p[:, 2] - .496) / .106], 1)[m]
    if not {"screen", "media"} & set(names):
        lay = me.uv_layers.get("UVMap 0") or me.uv_layers.new(name="UVMap 0")
        lay.data.foreach_set("uv", uv.astype(np.float32).ravel())
    if zones and "paint" in names:                              # Designs: eine Vorlage fuer das ganze Auto
        n, s, f, y0 = pn[pi], 1 / SPAN, front_scale / SPAN, 2.40
        top = n[:, 2] > .62
        lr = ~top & (np.abs(n[:, 0]) >= np.abs(n[:, 1]) * .9)
        sel = [("top", top), ("left", lr & (n[:, 0] < 0)), ("right", lr & (n[:, 0] >= 0)), ("front", ~top & ~lr & (n[:, 1] > 0)), ("rear", ~top & ~lr & (n[:, 1] <= 0))]
        w = np.zeros((nl, 2))
        for k, q in sel:
            u0, v0 = zones[k]
            a, b = {"left": ((y0 - p[:, 1]) * s, p[:, 2] * s), "right": ((p[:, 1] + 2.5) * s, p[:, 2] * s), "top": ((y0 - p[:, 1]) * s, (p[:, 0] + 1) * s),
                    "front": ((1 - p[:, 0]) * f, p[:, 2] * f), "rear": ((p[:, 0] + 1) * f, p[:, 2] * f)}[k]
            w[q] = np.stack([u0 + a, v0 + b], 1)[q]
        lay = me.uv_layers.get("UVMap 1") or me.uv_layers.new(name="UVMap 1")
        lay.data.foreach_set("uv", w.astype(np.float32).ravel())
