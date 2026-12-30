"""Vorschau: show.py out.png view[,view] teil+teil ...   (Teile aus parts.PARTS)"""
import sys,os;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from core import *
import bpy
from mats import MATS
VIEW={'dash':((0,-.35,.72),(0,.7,.40),16),'cab':((0,.32,.78),(-.2,-.8,.35),16),'bay2':((-.5,2.6,1.6),(0,1.25,.25),50),'tr2':((.4,-3.0,1.7),(0,-1.6,.25),45),'swh':((-.25,-.42,.68),(-.32,.2,.52),28),'sear':((-1.5,1.0,.9),(-.3,-.25,.4),45),'r34':((-3.3,-5.0,1.5),(0,-.35,.2),42),'r34r':((3.0,-4.6,2.1),(0,-.6,.3),42),'f34':((-3.2,5.0,1.35),(0,.4,.15),42),'f34r':((3.3,5.0,1.5),(0,.4,.2),42),'rear':((0,-6.3,.6),(0,0,.32),62),'front':((0,6.3,.5),(0,0,.28),62),'side':((-7.5,0,.7),(0,0,.33),58),'top':((-.01,-1.5,7),(0,0,0),50),
 'fl':((-2.0,3.9,.5),(-.25,1.75,.12),50),'fc':((-.9,4.3,.45),(0,1.9,.16),50),'rl':((-1.9,-3.9,.55),(-.2,-1.8,.2),50),'rc':((-.7,-4.3,.6),(0,-1.9,.2),50),'hood':((-1.5,3.3,2.0),(0,1.2,.5),45),'skirt':((-3.2,1.4,.45),(-.8,0,.05),42),'roof':((-1.9,-3.1,2.1),(0,-.7,.8),45),'arch':((-2.6,1.9,.6),(-.85,1.2,.15),45),'archr':((-2.6,-2.1,.6),(-.85,-1.3,.15),45),'wing':((-2.2,-3.9,1.6),(0,-1.9,.75),45),
 'int':((-.12,-.62,.80),(-.2,.6,.42),19),'seat':((-1.35,1.5,1.35),(-.05,-.25,.35),40),'bay':((-.9,2.75,1.7),(0,1.25,.4),42),'cage':((-1.7,1.9,1.7),(0,-.5,.5),40),'trunk':((-.7,-3.5,1.7),(0,-1.6,.4),45),'mir':((-2.2,1.7,.8),(-.9,.25,.65),70),'taill':((-1.9,-3.2,.75),(-.55,-1.85,.5),70)}
def matfor(name,tex=ROOT+'/ptex/png',cache={}):
    if name in cache:return cache[name]
    c=MATS[name];m=bpy.data.materials.new(name);m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF'];pv=c.get('pv',{})
    b.inputs['Base Color'].default_value=tuple(pv.get('col',(.05,.05,.05)))+(1,);b.inputs['Metallic'].default_value=pv.get('metal',0);b.inputs['Roughness'].default_value=pv.get('rough',.4)
    if 'coat' in pv:b.inputs['Coat Weight'].default_value=pv['coat'];b.inputs['Coat Roughness'].default_value=.05
    uv=nt.nodes.new('ShaderNodeUVMap');uv.uv_map='uv0';f=f"{tex}/{c.get('tex')}.png"
    if c.get('tex') and os.path.exists(f) and not pv.get('notex'):
        t=nt.nodes.new('ShaderNodeTexImage');t.image=bpy.data.images.load(f,check_existing=True);nt.links.new(uv.outputs[0],t.inputs[0]);nt.links.new(t.outputs[0],b.inputs['Base Color'])
        if c.get('alpha'):nt.links.new(t.outputs[1],b.inputs['Alpha'])
        if 'emit' in pv:nt.links.new(t.outputs[0],b.inputs['Emission Color']);b.inputs['Emission Strength'].default_value=pv['emit']
    if pv.get('a'):b.inputs['Alpha'].default_value=pv['a']
    f=f"{tex}/{c.get('nrm')}.png"
    if c.get('nrm') and os.path.exists(f):
        t=nt.nodes.new('ShaderNodeTexImage');t.image=bpy.data.images.load(f,check_existing=True);t.image.colorspace_settings.name='Non-Color';nt.links.new(uv.outputs[0],t.inputs[0]);nm=nt.nodes.new('ShaderNodeNormalMap');nm.uv_map='uv0';nm.inputs[0].default_value=.8;nt.links.new(t.outputs[0],nm.inputs[1]);nt.links.new(nm.outputs[0],b.inputs['Normal'])
    cache[name]=m;return m
def stockmat(si,cache={}):
    if si in cache:return cache[si]
    s=B.S[si];n=s['name'];d=s['tex'].get('DiffuseSampler');m=bpy.data.materials.new('s%d'%si);m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF'];b.inputs['Roughness'].default_value=.45
    if si==0:m=matfor('paint')
    elif n=='hash_7C98D207':b.inputs['Base Color'].default_value=(.02,.03,.04,1);b.inputs['Alpha'].default_value=.28;b.inputs['Roughness'].default_value=.05
    else:
        f=f'{ROOT}/png0/{d}.png'
        if d and os.path.exists(f):
            t=nt.nodes.new('ShaderNodeTexImage');t.image=bpy.data.images.load(f,check_existing=True);uv=nt.nodes.new('ShaderNodeUVMap');uv.uv_map='uv0';nt.links.new(uv.outputs[0],t.inputs[0]);nt.links.new(t.outputs[0],b.inputs['Base Color'])
        else:b.inputs['Base Color'].default_value=(.015,.015,.015,1)
    cache[si]=m;return m
def addmesh(P,F,mat,uv=None,ang=38,name='p'):
    F=F[(F[:,0]!=F[:,1])&(F[:,1]!=F[:,2])&(F[:,0]!=F[:,2])]
    if not len(F):return
    me=bpy.data.meshes.new(name);me.from_pydata(P.tolist(),[],F.tolist())
    if uv is not None:
        l=me.uv_layers.new(name='uv0');x=uv[F.ravel()] if len(uv)==len(P) else uv;x=x.copy();x[:,1]=1-x[:,1];l.data.foreach_set('uv',x.ravel().astype(np.float32))
    me.materials.append(mat)
    if ang:me.shade_smooth();me.set_sharp_from_angle(angle=math.radians(ang))
    o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o);return o
def boxuv(P,F,sc):
    n=np.abs(np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]));k=n.argmax(1);q=P[F];ax=np.array([[1,2],[0,2],[0,1]])[k];return np.take_along_axis(q,ax[:,None,:].repeat(3,1),2).reshape(-1,2)/sc
def scene(hide=(),wheels=True,amb=.55,ground=True,woff=0.,inner=False):
    bpy.ops.wm.read_factory_settings(use_empty=True);matfor.__defaults__[1].clear();stockmat.__defaults__[0].clear();import core;core._fc.clear()
    from groups import tags
    T=tags();hb=set(hide)|{'badge'}
    for k,g in enumerate(B.G):
        v=g['v'];bi=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int);bn=np.array([B.B[x] for x in bi[g['i'][:,0]]],object);t=T[k];bn=np.where(t!='',t,bn);m=~np.isin(bn,list(hb))
        if m.any():
            P,F,u=compact(v['Position'],g['i'][m],v['TexCoord0']);o=addmesh(P,F,stockmat(g['s']),u,0)
            o.data.shade_smooth()
    if wheels:
        for n in('wheel_lf','wheel_rf','wheel_lr','wheel_rr'):
            for g in B._w:
                P=g['v']['Position'].copy()
                if n[-2]=='r':P=P*A(-1,-1,1)
                P=P+B.bone(n)+A(-woff if n[-2]=='l' else woff,0,0);o=addmesh(P,g['i'],stockmat(g['s']),g['v']['TexCoord0'],0);o.data.shade_smooth()
    sc=bpy.context.scene;w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;nt=w.node_tree;bg=nt.nodes['Background'];g=nt.nodes.new('ShaderNodeTexGradient');mp=nt.nodes.new('ShaderNodeMapping');tc=nt.nodes.new('ShaderNodeTexCoord');cr=nt.nodes.new('ShaderNodeValToRGB')
    mp.inputs['Rotation'].default_value=(0,math.pi/2,0);nt.links.new(tc.outputs['Generated'],mp.inputs[0]);nt.links.new(mp.outputs[0],g.inputs[0]);nt.links.new(g.outputs[0],cr.inputs[0]);nt.links.new(cr.outputs[0],bg.inputs[0])
    e=cr.color_ramp.elements;e[0].position=.0;e[0].color=(.95,.97,1,1);e[1].position=1;e[1].color=(.55,.68,.9,1)
    bg.inputs[1].default_value=amb;l=bpy.data.lights.new('s','SUN');l.energy=2.6;l.angle=.15;lo=bpy.data.objects.new('s',l);lo.rotation_euler=(.65,-.35,.4);sc.collection.objects.link(lo)
    for y in(.35,-.5):
        pl=bpy.data.lights.new('p','AREA');pl.energy=5;pl.size=.5;po=bpy.data.objects.new('p',pl);po.location=(0,y,.93);sc.collection.objects.link(po);pl.energy=5 if inner else 0
    if ground:
        gm=bpy.data.materials.new('g');gm.use_nodes=True;gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.32,.33,.35,1);gm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.8;addmesh(A((-9,-9,-.29),(9,-9,-.29),(9,9,-.29),(-9,9,-.29)),np.array([[0,1,2],[0,2,3]]),gm,None,0)
def put(M):
    from mats import MATS
    for x in M.p:
        u=x['uv'];F=x['F']
        if u is None:u=boxuv(x['P'],F,MATS[x['mat']].get('sc',.25))
        elif len(u)==len(x['P']):u=u[F.ravel()]
        # flaechenweise UV: Punkte bleiben geteilt fuer glatte Normalen
        addmesh(x['P'],F,matfor(x['mat']),u if len(u)==F.size else None,x['ang'])
def shoot(out,view,res=(760,507),s=10,threads=1):
    sc=bpy.context.scene;c,t,f=VIEW[view] if isinstance(view,str) else view
    cam=bpy.data.cameras.new('c');cam.lens=f;cam.clip_start=.01;co=bpy.data.objects.new('c',cam);co.location=c;co.rotation_euler=(Vector(t)-Vector(c)).to_track_quat('-Z','Y').to_euler();sc.collection.objects.link(co);sc.camera=co
    sc.render.engine='CYCLES';sc.cycles.samples=s;sc.cycles.use_denoising=True;sc.cycles.transparent_max_bounces=12;sc.cycles.max_bounces=3;sc.render.threads_mode='FIXED';sc.render.threads=threads;sc.view_settings.view_transform='AgX';sc.render.resolution_x,sc.render.resolution_y=res;sc.render.filepath=out;sc.render.use_persistent_data=True
    bpy.ops.render.render(write_still=True);sc.collection.objects.unlink(co)
if __name__=='__main__':
    import parts
    out,views=sys.argv[1:3];names=[x for x in (sys.argv[3] if len(sys.argv)>3 else '').split('+') if x];s=int(sys.argv[4]) if len(sys.argv)>4 else 5
    L=[parts.PARTS[n] for n in names];hide=[h for p in L for h in p['hide']]+(['bonnet'] if 'bay2' in views else [])+(['boot','windscreen_r','misc_b'] if 'tr2' in views else [])+(['bodyshell_','door_dside_f','misc_h','window_lf'] if 'sear' in views else [])+(['windscreen'] if 'cab' in views else []);M=[parts.build(n) for n in names]
    print({n:m.tris() for n,m in zip(names,M)});scene(hide,woff=max([max(p.get('woff',(0,0))) for p in L]+[0]),inner=any(v in('int','seat','cage','dash','cab','swh','sear') for v in views.split(',')))
    for m in M:put(m)
    vs=views.split(',')
    for i,v in enumerate(vs):shoot(out if len(vs)==1 else out[:-4]+f'_{v}.png',v,s=s)
VIEW['z1']=((-.25,2.9,.45),(-.0,1.98,.34),110);VIEW['z2']=((.5,-3.3,.8),(.18,-2.03,.58),62)
