"""Rendert die zurueckgelesenen Spieldateien (echte Normalen, UV, Shader, Knochen).  final.py out.png ansicht teil,teil... [liv=name] [col=r,g,b] [col2=..] [s=8] [w=960] [lod=High] [lights=1]"""
import sys,os,pickle
from kitpath import *
from yftlib import load,geo,shaders
from show import VIEW,shoot
import show,bpy,parts,json
O=dict(a.split('=') for a in sys.argv[1:] if '=' in a);X=[a for a in sys.argv[1:] if '=' not in a];out,view=X[:2];mods=[m for m in(X[2].split(',') if len(X)>2 else []) if m];RT=ROOT+'/out/rt/';LODN=O.get('lod','High')
def cached(n):
    p=RT+n+'.'+LODN+'.pkl';f=RT+n+'.yft.xml'
    if os.path.exists(p) and os.path.getmtime(p)>os.path.getmtime(f):return pickle.load(open(p,'rb'))
    r=load(f).getroot();S=[(s['name'][5:],s['tex'],s['par'].get('matDiffuseColor')) for s in shaders(r)];tag='DrawableModels'+LODN
    g=lambda e:[(int(q.find('ShaderIndex').get('value')),)+geo(q) for q in e.findall(tag+'/Item/Geometries/Item')]
    b=[(x.findtext('Name'),int(x.find('ParentIndex').get('value')),[float(x.find('Translation').get(c)) for c in'xyz'],[float(x.find('Rotation').get(c)) for c in'xyzw']) for x in r.findall('Drawable/Skeleton/Bones/Item')]
    w=[c.find('Drawable') for c in r.findall('Physics/LOD1/Children/Item') if c.find('Drawable/'+tag) is not None];d=dict(S=S,G=g(r.find('Drawable')),B=b,W=g(w[0]) if w else []);pickle.dump(d,open(p,'wb'));return d
IMG={}
for d in('tex2/liv','tex2/png','ptex/png','png0'):
    for f in os.listdir(ROOT+'/'+d):IMG.setdefault(f[:-4].lower(),f'{ROOT}/{d}/{f}')
liv=IMG.get('dinkasre_liv_'+O['liv']) if 'liv' in O else None;vec=lambda k,d:tuple(float(v) for v in O.get(k,d).split(','));C1=vec('col','.03,.12,.42');C2=vec('col2','.02,.02,.022');MC={};LIT=float(O.get('lights','0'))
def mat(s,lid=None):
    n,t,dc=s;d=t.get('DiffuseSampler');k=(n,d,t.get('BumpSampler'),t.get('SpecSampler'),dc,lid)
    if k in MC:return MC[k]
    m=bpy.data.materials.new(n);m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF'];MC[k]=m;b.inputs['Roughness'].default_value=.5;sp=t.get('SpecSampler') or '';ld=lambda f,raw=0:None
    def tex(f,uvn='uv0',raw=False):
        x=nt.nodes.new('ShaderNodeTexImage');x.image=bpy.data.images.load(f,check_existing=True);u=nt.nodes.new('ShaderNodeUVMap');u.uv_map=uvn;nt.links.new(u.outputs[0],x.inputs[0])
        if raw:x.image.colorspace_settings.name='Non-Color'
        return x
    if n in('E029BF8E','F9FB7331'):
        c=C2 if dc and dc[0]=='2' and dc[1]=='2' else C1;b.inputs['Base Color'].default_value=c+(1,);b.inputs['Metallic'].default_value=.3;b.inputs['Roughness'].default_value=.28;b.inputs['Coat Weight'].default_value=1;b.inputs['Coat Roughness'].default_value=.04
        if n=='E029BF8E' and liv:
            x=tex(liv,'uv1');mx=nt.nodes.new('ShaderNodeMix');mx.data_type='RGBA';mx.inputs[6].default_value=c+(1,);nt.links.new(x.outputs[0],mx.inputs[7]);nt.links.new(x.outputs[1],mx.inputs[0]);nt.links.new(mx.outputs[2],b.inputs['Base Color']);iv=nt.nodes.new('ShaderNodeMath');iv.operation='MULTIPLY_ADD';iv.inputs[1].default_value=-.3;iv.inputs[2].default_value=.3;nt.links.new(x.outputs[1],iv.inputs[0]);nt.links.new(iv.outputs[0],b.inputs['Metallic'])
        return m
    f=IMG.get((d or '').lower())
    if n=='7C98D207' and (d or '').startswith('vehicle_'):b.inputs['Base Color'].default_value=(.02,.03,.04,1);b.inputs['Alpha'].default_value=.28;b.inputs['Roughness'].default_value=.04;return m
    if n=='8A7A2BEF':b.inputs['Base Color'].default_value=(.75,.75,.72,1);return m
    if f:
        x=tex(f);nt.links.new(x.outputs[0],b.inputs['Base Color'])
        if n in('57FD87B6','7C98D207'):nt.links.new(x.outputs[1],b.inputs['Alpha'])
        if n=='E515A6E7' and LIT:nt.links.new(x.outputs[0],b.inputs['Emission Color']);b.inputs['Emission Strength'].default_value=LIT if lid in(1,2,3,4,9,10,11) else 0
    else:b.inputs['Base Color'].default_value=(.012,.012,.012,1);print('ohne Textur',n,d) if d not in('black','dinghyblack') else 0
    if sp=='dh_spec_hi':b.inputs['Roughness'].default_value=.2;b.inputs['Metallic'].default_value=0 if 'carbon' in(d or '') or 'gloss' in(d or '') else .85
    if n=='7C98D207':b.inputs['Roughness'].default_value=.05
    if t.get('BumpSampler') and IMG.get(t['BumpSampler'].lower()):
        x=tex(IMG[t['BumpSampler'].lower()],raw=True);nm=nt.nodes.new('ShaderNodeNormalMap');nm.uv_map='uv0';nm.inputs[0].default_value=.7;nt.links.new(x.outputs[0],nm.inputs[1]);nt.links.new(nm.outputs[0],b.inputs['Normal'])
    return m
def add(s,v,i,M=None,o=(0,0,0),lid=None):
    if not len(i):return
    u,inv=np.unique(i,return_inverse=True);F=inv.reshape(-1,3);P=v['Position'][u];N=v['Normal'][u]
    if M is not None:P=P@M.T;N=N@M.T
    P=P+o;me=bpy.data.meshes.new('m');me.vertices.add(len(P));me.vertices.foreach_set('co',P.astype(np.float32).ravel());me.loops.add(len(F)*3);me.loops.foreach_set('vertex_index',F.ravel().astype(np.int32));me.polygons.add(len(F));me.polygons.foreach_set('loop_start',np.arange(0,len(F)*3,3,dtype=np.int32));me.polygons.foreach_set('loop_total',np.full(len(F),3,np.int32))
    for k,q in(('uv0','TexCoord0'),('uv1','TexCoord1')):
        if q in v:l=me.uv_layers.new(name=k);x=v[q][u][F.ravel()].copy();x[:,1]=1-x[:,1];l.data.foreach_set('uv',x.astype(np.float32).ravel())
    me.materials.append(mat(s,lid));me.update();me.validate();me.polygons.foreach_set('use_smooth',np.ones(len(me.polygons),bool))
    if len(me.polygons)==len(F):me.normals_split_custom_set_from_vertices(unit(N).tolist())
    ob=bpy.data.objects.new('m',me);bpy.context.scene.collection.objects.link(ob)
def rotm(q):
    x,y,z,w=q;return A((1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)),(2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)),(2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)))
show.scene([],wheels=False,ground=True,inner='inner' in O);[bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o.type=='MESH' and not(o.data.materials and o.data.materials[0].name=='g')]
base=cached('dinkasre_hi' if LODN=='High' and 'std' not in O else 'dinkasre');Bn=[b[0] for b in base['B']];AB=[];RO=[]
for n,p,t,q in base['B']:RO.append((RO[p] if p>=0 else np.eye(3))@rotm(q));AB.append((AB[p]+RO[p]@A(*t)) if p>=0 else A(*t))
hide=set();MM=[]
for m in mods:
    if m.startswith('tl_'):hide.add('misc_c');MM.append(('dinkasre_'+m,'chassis'));continue
    p=parts.PARTS[m];hide|={'misc_p' if h=='steeringwheel' else h for h in p['hide']};MM.append(('dinkasre_'+m,p['bone']))
    if p.get('split'):MM.append(('dinkasre_'+m+'_r',p['split']))
if 'open' in O:hide|=set(O['open'].split('+'))
hid=[Bn.index(h) for h in hide]
for sh,v,i in base['G']:
    b=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int);i=i[~np.isin(b[i[:,0]],hid)];s=base['S'][sh]
    if s[0]=='E515A6E7':
        l=v['Colour0'][i[:,0],3].round().astype(int)
        for k in np.unique(l):add(s,v,i[l==k],lid=k)
    else:add(s,v,i)
wo={'f':0,'r':0}
for m in mods:
    w=parts.PARTS.get(m,{}).get('woff',(0,0));wo['f']=max(wo['f'],w[0]);wo['r']=max(wo['r'],w[1])
for n in('wheel_lf','wheel_rf','wheel_lr','wheel_rr'):
    k=Bn.index(n);o=AB[k]+A((-1 if n[-2]=='l' else 1)*wo[n[-1]],0,0)
    for sh,v,i in base['W']:add(base['S'][sh],v,i,np.diag([-1.,-1,1]) if n[-2]=='r' else None,o)
for n,bo in MM:
    d=cached(n);k=Bn.index(bo)
    for sh,v,i in d['G']:
        s=d['S'][sh]
        if s[0]=='E515A6E7':
            l=v['Colour0'][i[:,0],3].round().astype(int)
            for q in np.unique(l):add(s,v,i[l==q],RO[k],AB[k],lid=q)
        else:add(s,v,i,RO[k],AB[k])
W=int(O.get('w','760'))
for v in view.split('+'):shoot(out if '+' not in view else out.replace('.png','_'+v+'.png'),v,s=int(O.get('s','6')),threads=int(O.get('th','2')),res=(W,W*2//3))
