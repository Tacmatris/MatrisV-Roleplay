# usage: render.py pkl texdir out.png view [res] [filter-shaders]
import bpy,sys,pickle,numpy as np,os,math
from mathutils import Vector
pk,tex,out,view=sys.argv[1:5];res=[int(x) for x in (sys.argv[5] if len(sys.argv)>5 else '1200x800').split('x')]
opt=dict(a.split('=',1) for a in sys.argv[6:])
G,S,B,T,P=pickle.load(open(pk,'rb'))
W=pickle.load(open(opt['wheels'],'rb')) if 'wheels' in opt else []
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
if 'mod' in opt:
    g2,s2,*_=pickle.load(open(opt['mod'],'rb'));o0=len(S);S+=s2
    for k,x in enumerate(G):
        if x['s'] in(70,71,72):x['i']=x['i'][:0]
    for x in g2:x['s']+=o0;G.append(x)
    G=[x for x in G if len(x['i'])]
M={}
def mat(si):
    if si in M:return M[si]
    s=S[si];m=bpy.data.materials.new(str(si));m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF'];b.inputs['Roughness'].default_value=.35
    d=s['tex'].get('DiffuseSampler');f=f"{tex}/{d}.png"
    glass=s['name']=='hash_7C98D207'
    ti=None
    if d and os.path.exists(f):
        ti=nt.nodes.new('ShaderNodeTexImage');ti.image=bpy.data.images.load(f,check_existing=True);uv=nt.nodes.new('ShaderNodeUVMap');uv.uv_map='uv0'
        nt.links.new(uv.outputs[0],ti.inputs[0]);nt.links.new(ti.outputs[0],b.inputs['Base Color'])
        if s['bucket']!='0': nt.links.new(ti.outputs[1],b.inputs['Alpha'])
        if s['name']=='hash_E515A6E7': nt.links.new(ti.outputs[0],b.inputs['Emission Color']);b.inputs['Emission Strength'].default_value=float(opt.get('emit','.35'))
    elif glass: b.inputs['Alpha'].default_value=.3
    else: b.inputs['Base Color'].default_value=(.02,.02,.02,1)
    if s['name']=='hash_E029BF8E':
        col=(.6,.6,.62,1) 
        b.inputs['Base Color'].default_value=col
        for l in list(b.inputs['Base Color'].links): nt.links.remove(l)
        lv=opt.get('livery')
        if lv:
            t2=nt.nodes.new('ShaderNodeTexImage');t2.image=bpy.data.images.load(lv,check_existing=True);u2=nt.nodes.new('ShaderNodeUVMap');u2.uv_map=opt.get('luv','uv1');nt.links.new(u2.outputs[0],t2.inputs[0])
            mx=nt.nodes.new('ShaderNodeMixRGB');mx.inputs[1].default_value=col;nt.links.new(t2.outputs[0],mx.inputs[2]);nt.links.new(t2.outputs[1],mx.inputs[0]);nt.links.new(mx.outputs[0],b.inputs['Base Color'])
    M[si]=m;return m
only=set(map(int,opt['only'].split(','))) if 'only' in opt else None
hide=set(map(int,opt['hide'].split(','))) if 'hide' in opt else set()
def add(g,off=(0,0,0),flip=False):
    p=g['v']['Position']+np.array(off);me=bpy.data.meshes.new('m');me.from_pydata(p.tolist(),[],g['i'].tolist())
    for k in range(2):
        n=f'TexCoord{k}'
        if n in g['v'] and len(me.loops)==g['i'].size:
            u=g['v'][n][g['i'].ravel()].copy();u[:,1]=1-u[:,1];l=me.uv_layers.new(name=f'uv{k}');l.data.foreach_set('uv',u.ravel().astype(np.float32))
    me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
    me.materials.append(mat(g['s']));o=bpy.data.objects.new('m',me);sc.collection.objects.link(o);return o
for k,g in enumerate(G):
    if (only is None or k in only) and k not in hide: add(g)
if W and only is None:
    lf=B.index('wheel_lf');rr=B.index('wheel_rr')
    for n in ('wheel_lf','wheel_rf','wheel_lr','wheel_rr'):
        for g in W:
            if g['ci']==W[0]['ci']:
                o=add(g); o.location=T[B.index(n)]
                if n[-2]=='r': o.rotation_euler=(0,0,math.pi)
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.75,.8,.9,1);w.node_tree.nodes['Background'].inputs[1].default_value=float(opt.get('amb','.9'))
l=bpy.data.lights.new('s','SUN');l.energy=2.5;lo=bpy.data.objects.new('s',l);lo.rotation_euler=(.6,.3,.5);sc.collection.objects.link(lo)
V={'rear34':((-3.2,-5.2,1.5),(0,-.3,.15),35),'front34':((3,5.2,1.4),(0,.3,.15),35),'rear':((0,-6,.5),(0,0,.25),50),'front':((0,6,.4),(0,0,.1),50),'side':((-7,0,.6),(0,0,.2),45),'top':((0,0,9),(0,0,0),50),'tail':((-1.2,-4,.6),(-.2,-2,.25),45),'dash':((-.2,-.55,.62),(-.15,.6,.25),20)}
if view in V: c,t,f=V[view]
else: a=[float(x) for x in view.split(',')];c,t,f=a[:3],a[3:6],a[6]
cam=bpy.data.cameras.new('c');cam.lens=f;cam.clip_start=.01;co=bpy.data.objects.new('c',cam);co.location=c;co.rotation_euler=(Vector(t)-Vector(c)).to_track_quat('-Z','Y').to_euler();sc.collection.objects.link(co);sc.camera=co
if view=='top': co.rotation_euler=(0,0,0)
sc.render.engine='CYCLES';sc.cycles.samples=int(opt.get('s','12'));sc.cycles.use_denoising=True;sc.cycles.transparent_max_bounces=16;sc.cycles.max_bounces=4;sc.render.threads_mode='FIXED';sc.render.threads=int(opt.get('t','2'))
sc.view_settings.view_transform='Standard'
sc.render.resolution_x,sc.render.resolution_y=res;sc.render.filepath=out;bpy.ops.render.render(write_still=True)
