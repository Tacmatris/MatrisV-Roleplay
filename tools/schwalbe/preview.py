"""Cycles-Vorschau. python preview.py out.png cam [mods] ; cam: Name aus CAMS"""
import sys, os, json, numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import bpy, meshlib as ML, model as MD
COL = dict(paint1=((.40, .42, .30), .0, .22), paint2=((.40, .42, .30), .0, .22), chrome=((.85, .85, .86), 1, .08), tyre=((.018, .018, .02), 0, .6), tread=((.018, .018, .02), 0, .7),
           w_chrome=((.8, .8, .82), 1, .12), w_alu=((.42, .41, .40), .9, .42), w_black=((.02, .02, .02), 0, .5), leather=((.012, .012, .016), 0, .38), leather_w=((.66, .60, .46), 0, .4), leather_b=((.13, .045, .02), 0, .4), glass_d=((.1, .1, .12), 0, .02), mat=((.11, .085, .07), 0, .85), dial=((.85, .8, .62), 0, .5),
           glass=((.9, .95, 1), 0, .02), lens_head=((.85, .9, .95), 0, .05), lens_orange=((.95, .25, .01), 0, .15), lens_red=((.75, .02, .02), 0, .15), mirror=((.9, .9, .92), 1, .02), emblem=((.75, .72, .65), .3, .3), plate=((.85, .85, .85), 0, .4))
CELL = {(0, 0): ((.62, .55, .42), 0, .3), (1, 0): ((.012, .012, .013), 0, .4), (2, 0): ((.55, .55, .55), .9, .3), (3, 0): ((.35, .35, .35), .9, .35), (4, 0): ((.72, .62, .36), .8, .25), (5, 0): ((.20, .13, .07), .9, .35), (6, 0): ((.012, .012, .012), 0, .8), (7, 0): ((.30, .31, .28), 0, .4),
        (0, 1): ((.015, .015, .016), 0, .65), (1, 1): ((.8, .8, .78), 0, .4), (2, 1): ((.6, .03, .02), 0, .4), (3, 1): ((.45, .45, .45), .4, .4), (4, 1): ((.32, .31, .30), .8, .5), (5, 1): ((.06, .06, .06), .5, .5), (6, 1): ((.20, .12, .07), 0, .7), (7, 1): ((.03, .03, .035), 0, .55), (0, 2): ((.80, .74, .52), .3, .3), (1, 2): ((.70, .02, .02), 0, .1)}


def mat_for(p, cache={}):
    k = (p.mat, tuple(p.cell) if p.cell else None)
    if k in cache:
        return cache[k]
    c, m, r = CELL[k[1]] if p.mat == 'parts' else COL[p.mat]
    M = bpy.data.materials.new(str(k))
    M.use_nodes = True
    b = M.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*c, 1)
    b.inputs['Metallic'].default_value = m
    b.inputs['Roughness'].default_value = r
    if p.mat.startswith('paint'):
        b.inputs['Coat Weight'].default_value = 1
        b.inputs['Coat Roughness'].default_value = .03
    if p.mat in ('lens_head', 'glass', 'glass_d'):
        b.inputs['Transmission Weight'].default_value = .9 if p.mat == 'lens_head' else 1
        b.inputs['IOR'].default_value = 1.1
    # Rueckseiten sichtbar machen: magenta
    if os.environ.get('BACK'):
        nt = M.node_tree
        g, mx, e = nt.nodes.new('ShaderNodeNewGeometry'), nt.nodes.new('ShaderNodeMixShader'), nt.nodes.new('ShaderNodeEmission')
        e.inputs[0].default_value = (1, 0, 1, 1)
        nt.links.new(g.outputs['Backfacing'], mx.inputs[0]); nt.links.new(b.outputs[0], mx.inputs[1]); nt.links.new(e.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], nt.nodes['Material Output'].inputs[0])
    cache[k] = M
    return M


def add(parts, steer=0):
    import collections
    from mathutils import Matrix
    G = collections.defaultdict(list)
    ax = np.array([0, -np.sin(MD.RAKE), np.cos(MD.RAKE)])
    RM = np.array(Matrix.Rotation(np.radians(steer), 3, ax.tolist()))
    turn = {'handlebars', 'misc_d', 'misc_f', 'forks_u', 'forks_l', 'wheel_lf', 'indicator_lf', 'indicator_rf', 'indicator_lr', 'indicator_rr'}
    for p in parts:
        if not len(p.F):
            continue
        V = p.V
        if p.bone == 'wheel_lf':
            V = V + MD.AX_F
        if p.bone == 'wheel_lr':
            V = V + MD.AX_R
        if steer and p.bone in turn:
            V = (V - MD.ST) @ RM.T + MD.ST
        G[(p.mat, p.cell)].append((p, V))
    for k, L in G.items():
        Vs, Fs, Ns, o = [], [], [], 0
        for p, V in L:
            Vs.append(V); Fs.append(p.F + o); o += len(V)
            Ns.append(ML.corner_normals(V, p.F, p.crease).reshape(-1, 3))
        me = bpy.data.meshes.new(str(k))
        me.from_pydata(np.vstack(Vs).tolist(), [], np.vstack(Fs).tolist())
        me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
        me.normals_split_custom_set(np.vstack(Ns).tolist())
        me.materials.append(mat_for(L[0][0]))
        ob = bpy.data.objects.new(str(k), me)
        bpy.context.scene.collection.objects.link(ob)


CAMS = dict(left=((-4.2, .50, .80), (0, .50, .52), 50), right=((4.2, .50, .85), (0, .50, .52), 50), fl=((-1.9, 2.75, 1.05), (0, .62, .55), 50), front=((0, 4.6, 1.0), (0, .5, .56), 60), rl=((-2.0, -1.9, 1.35), (0, .45, .52), 50), rr=((2.0, -1.9, 1.25), (0, .45, .52), 50),
            fr=((1.9, 2.75, 1.05), (0, .62, .55), 50), rider=((0, -.05, 1.48), (0, .93, .93), 28), top=((-.01, .3, 4.5), (0, .5, 0), 50), nose=((-.75, 1.75, 1.05), (-.02, .95, .83), 50), low=((-.55, 1.45, .50), (-.03, .80, .38), 45), rear=((-.75, -1.25, .95), (0, -.12, .55), 50), hub=((-.8, 1.45, .35), (0, 1.17, .29), 50))


def scene(cam, res=(1000, 750), samples=24):
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.render.resolution_x, s.render.resolution_y = res
    s.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True
    nt = w.node_tree
    tc, sep, ramp = nt.nodes.new('ShaderNodeTexCoord'), nt.nodes.new('ShaderNodeSeparateXYZ'), nt.nodes.new('ShaderNodeValToRGB')
    nt.links.new(tc.outputs['Generated'], sep.inputs[0]); nt.links.new(sep.outputs[2], ramp.inputs[0]); nt.links.new(ramp.outputs[0], nt.nodes['Background'].inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = .0, (.10, .13, .07, 1); e[1].position, e[1].color = .9, (.45, .58, .80, 1); mm = nt.nodes.new('ShaderNodeMath'); mm.operation = 'MULTIPLY_ADD'; mm.inputs[1].default_value = .5; mm.inputs[2].default_value = .5; nt.links.new(sep.outputs[2], mm.inputs[0]); nt.links.new(mm.outputs[0], ramp.inputs[0])
    a = e.new(.48); a.color = (.16, .20, .10, 1); a = e.new(.53); a.color = (.85, .88, .92, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 2.2; sun.data.angle = .2; sun.rotation_euler = (.75, -.45, 0); s.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=30)
    g = bpy.context.object; m = bpy.data.materials.new('g'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.17, .19, .13, 1); g.data.materials.append(m)
    set_cam(cam)


def set_cam(cam):
    from mathutils import Vector
    s = bpy.context.scene
    loc, tgt, lens = CAMS[cam] if isinstance(cam, str) else cam
    c = bpy.data.objects.get('cam') or bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    if c.name not in s.collection.objects:
        s.collection.objects.link(c)
    c.location = loc; c.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); c.data.lens = lens; s.camera = c
    c.data.clip_start = .01


if __name__ == '__main__':
    out, cams = sys.argv[1], sys.argv[2].split(',')
    ML.Q = float(os.environ.get('Q', 1))
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    parts = MD.base_parts() + MD.wheel(True) + MD.wheel(False)
    parts = [p for p in parts if p.bone != 'extra_2']
    n = MD.needle()
    R = ML.axis_frame(MD.DIAL_D, (0, 1, 0))
    for p in n:
        p.V = p.V @ R.T + MD.DIAL_C
    parts += n
    print('tris', sum(len(p.F) for p in parts))
    add(parts, float(os.environ.get('STEER', 0)))
    scene(cams[0], res=tuple(int(v) for v in os.environ.get('RES', '1000x750').split('x')), samples=int(os.environ.get('S', 16)))
    for c in cams:
        set_cam(c)
        bpy.context.scene.render.filepath = f'{out}_{c}.png'
        bpy.ops.render.render(write_still=True)
