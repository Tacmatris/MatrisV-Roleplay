"""Rendert die FERTIGEN Binaerdateien (ueber den Dump des Konverters) mit Blender/Cycles - keine Generator-Daten."""
import bpy, sys, os, struct, math, json, random
import numpy as np
from mathutils import Vector
class Pv:
    def __init__(s, dump, tex, night=False):
        s.dump, s.tex, s.night = dump, tex, night; bpy.ops.wm.read_factory_settings(use_empty=True); s.me = {}; s.mt = {}; s.sc = bpy.context.scene
        sc = s.sc; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4; sc.cycles.transparent_max_bounces = 12; sc.render.threads_mode = 'AUTO'; sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'
        w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; nt = w.node_tree; bg = nt.nodes['Background']
        if night: bg.inputs[0].default_value = (.012, .02, .05, 1); bg.inputs[1].default_value = 1.
        else: bg.inputs[0].default_value = (.45, .62, .9, 1); bg.inputs[1].default_value = .75
        su = bpy.data.lights.new('sun', 'SUN'); su.energy = .06 if night else 4.2; su.angle = .01; su.color = (.6, .7, 1) if night else (1, .93, .82); o = bpy.data.objects.new('sun', su); o.rotation_euler = (math.radians(48), 0, math.radians(35)); sc.collection.objects.link(o); s.sun = o
    def material(s, tex, sps):
        k = (tex, sps)
        if k in s.mt: return s.mt[k]
        m = bpy.data.materials.new(tex); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'); s.mt[k] = m; p = f'{s.tex}/{tex}.png'
        if not os.path.exists(p): b.inputs['Base Color'].default_value = (1, 0, 1, 1); print('FEHLT', tex); return m
        ti = nt.nodes.new('ShaderNodeTexImage'); ti.image = bpy.data.images.load(p, check_existing=True); nt.links.new(ti.outputs[0], b.inputs['Base Color']); em = 'emissive' in sps; b.inputs['Roughness'].default_value = .75
        if em: nt.links.new(ti.outputs[0], b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value = 2.5 if s.night else 1.2
        if 'alpha' in sps or 'cutout' in sps: nt.links.new(ti.outputs[1], b.inputs['Alpha'])
        n = f'{s.tex}/{tex}_n.png'
        if os.path.exists(n): i = nt.nodes.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(n, check_existing=True); i.image.colorspace_settings.name = 'Non-Color'; nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(i.outputs[0], nm.inputs[1]); nt.links.new(nm.outputs[0], b.inputs['Normal'])
        sp = f'{s.tex}/{tex}_s.png'
        if os.path.exists(sp): i = nt.nodes.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(sp, check_existing=True); i.image.colorspace_settings.name = 'Non-Color'; mr = nt.nodes.new('ShaderNodeMapRange'); mr.inputs[3].default_value = .9; mr.inputs[4].default_value = .12; nt.links.new(i.outputs[0], mr.inputs[0]); nt.links.new(mr.outputs[0], b.inputs['Roughness'])
        out = next(q for q in nt.nodes if q.type == 'OUTPUT_MATERIAL'); mx = nt.nodes.new('ShaderNodeMixShader'); tr = nt.nodes.new('ShaderNodeBsdfTransparent'); ge = nt.nodes.new('ShaderNodeNewGeometry')   # Rueckseiten unsichtbar wie im Spiel
        nt.links.new(ge.outputs['Backfacing'], mx.inputs[0]); nt.links.new(b.outputs[0], mx.inputs[1]); nt.links.new(tr.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], out.inputs[0])
        return m
    def mesh(s, name):
        if name in s.me: return s.me[name]
        p = f'{s.dump}/{name}.ydr.bin'
        if not os.path.exists(p): s.me[name] = None; return None
        d = open(p, 'rb').read(); o = 0
        def rs():
            nonlocal o; n = d[o]; o += 1; t = d[o:o + n].decode(); o += n; return t
        gc, = struct.unpack_from('<i', d, o); o += 4; V, UV, F, MI, mats = [], [], [], [], []; base = 0
        for g in range(gc):
            tex, sps = rs(), rs(); bk = d[o]; o += 1; vc, = struct.unpack_from('<i', d, o); o += 4; a = np.frombuffer(d, '<f4', vc * 8, o).reshape(-1, 8); o += vc * 32; ic, = struct.unpack_from('<i', d, o); o += 4; ix = np.frombuffer(d, '<u2', ic, o).reshape(-1, 3).astype(np.int64); o += ic * 2
            if 'geomnightonly' in sps and not s.night: continue
            V.append(a[:, :3]); UV.append(a[:, 6:8]); F.append(ix + base); MI.append(np.full(len(ix), len(mats))); mats.append(s.material(tex.lower(), sps)); base += vc
        me = bpy.data.meshes.new(name); V, UV, F, MI = map(np.concatenate, (V, UV, F, MI)); me.vertices.add(len(V)); me.vertices.foreach_set('co', V.ravel()); me.loops.add(F.size); me.loops.foreach_set('vertex_index', F.ravel()); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start', np.arange(0, F.size, 3))
        for m in mats: me.materials.append(m)
        me.polygons.foreach_set('material_index', MI); u = me.uv_layers.new(); q = UV[F.ravel()].copy(); q[:, 1] = 1 - q[:, 1]; u.data.foreach_set('uv', q.ravel()); me.update(calc_edges=True); s.me[name] = me; return me
    def place(s, name, pos, yaw=0.):
        me = s.mesh(name)
        if me is None: return None
        o = bpy.data.objects.new(name, me); o.location = pos; o.rotation_euler = (0, 0, yaw); s.sc.collection.objects.link(o); return o
    def lamp(s, p, I=100, c=(1, .9, .75), r=.2, typ='POINT'): l = bpy.data.lights.new('l', typ); l.energy = I; l.color = c; l.shadow_soft_size = r; o = bpy.data.objects.new('l', l); o.location = p; s.sc.collection.objects.link(o); return o
    def shot(s, path, eye, at, fov=65, size=(1280, 720), spp=24):
        c = bpy.data.cameras.new('c'); c.angle = math.radians(fov); c.clip_end = 9000; c.clip_start = .05; o = bpy.data.objects.new('c', c); o.location = eye; o.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler(); s.sc.collection.objects.link(o); s.sc.camera = o; s.sc.render.resolution_x, s.sc.render.resolution_y = size; s.sc.cycles.samples = spp; s.sc.render.filepath = path; bpy.ops.render.render(write_still=True)
