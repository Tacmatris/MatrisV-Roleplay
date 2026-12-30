"""Baut aus der Original-YFT (CodeWalker-XML) die DINKA-Version.  build_model.py car.yft.xml OUT FONTS MODEL"""
import sys,os,copy,re,numpy as np,xml.etree.ElementTree as ET,meshoptimizer as mo,bpy
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from yftlib import geo
from comp import comps
SRC,OUT,FONTS,MODEL=sys.argv[1:5];HERE=os.path.dirname(os.path.abspath(__file__));os.makedirs(OUT,exist_ok=True)
root=ET.parse(SRC).getroot();D=root.find('Drawable')
BONES=[b.findtext('Name') for b in D.findall('Skeleton/Bones/Item')];TL=BONES.index('misc_a')
SH=D.findall('ShaderGroup/Shaders/Item')
def rename(n):return n.replace('BRZ_','kit_').replace('rbv3_sign',MODEL+'_sign')
for q in D.findall('ShaderGroup/Shaders/Item/Parameters/Item/Name'): q.text=rename(q.text)
class Geo:
    def __init__(s,el):
        s.el=el;s.v,s.i=geo(el);s.lay=[c.tag for c in el.find('VertexBuffer/Layout')];s.sh=int(el.find('ShaderIndex').get('value'));s.v={k:s.v[k] for k in s.lay}
    def keep(s,tm):
        s.i=s.i[tm];s.compact()
    def compact(s):
        u,inv=np.unique(s.i,return_inverse=True);s.v={k:a[u] for k,a in s.v.items()};s.i=inv.reshape(-1,3)
    def add(s,P,I,N,bone,col=(255,255,255,255)):
        n=len(s.v['Position']);m=len(P);new={'Position':P,'Normal':np.tile(N,(m,1)),'BlendWeights':np.tile([0,0,255,0],(m,1)),'BlendIndices':np.tile([0,0,bone,0],(m,1)),'Colour0':np.tile(col,(m,1)),'TexCoord0':np.full((m,2),.5),'TexCoord1':np.full((m,2),.5),'Tangent':np.tile([1,0,0,1],(m,1))}
        for k in s.lay:s.v[k]=np.concatenate([s.v[k],new[k]]) if n else np.asarray(new[k],float)
        s.i=np.concatenate([s.i,I+n]).astype(np.int64)
    def with_tris(s,i):
        g=copy.copy(s);g.i=i;g.compact();return g
    def simplify(s,ratio,err,cull=0,weld=False,sloppy=False):
        if len(s.i)<12:return s
        I=s.i
        if cull: # kleine Einzelteile weglassen, die auf die Entfernung nicht sichtbar sind
            n,l=comps(s.__dict__);p=s.v['Position'][I];lo=np.full((n,3),9e9);hi=-lo
            for a in range(3):np.minimum.at(lo,l,p[:,a]);np.maximum.at(hi,l,p[:,a])
            I=I[np.linalg.norm(hi-lo,axis=1)[l]>cull]
            if len(I)<1:return None
        if weld=='uv': # Fernstufen: Nahtpunkte mit gleicher Lage+UV verschmelzen, Normalen mitteln
            s=copy.copy(s);s.v={k:x.copy() for k,x in s.v.items()};key=np.c_[np.round(s.v['Position'],4),np.round(s.v['TexCoord1' if s.sh==89 else 'TexCoord0'],2)]
            _,f,inv=np.unique(key,axis=0,return_index=True,return_inverse=True);inv=inv.ravel();n=np.zeros((len(f),3));np.add.at(n,inv,s.v['Normal']);l=np.linalg.norm(n,axis=1)
            ok=l>1e-3;s.v['Normal'][f[ok]]=n[ok]/l[ok,None];I=f[inv][I];I=I[(I[:,0]!=I[:,1])&(I[:,1]!=I[:,2])&(I[:,0]!=I[:,2])]
        elif weld: # doppelte Punkte an harten Kanten zusammenlegen
            _,f,inv=np.unique(np.round(s.v['Position'],4),axis=0,return_index=True,return_inverse=True);I=f[inv.ravel()][I]
            I=I[(I[:,0]!=I[:,1])&(I[:,1]!=I[:,2])&(I[:,0]!=I[:,2])]
            if len(I)<1:return None
        p=s.v['Position'].astype(np.float32).copy();idx=I.ravel().astype(np.uint32).copy();d=np.zeros_like(idx)
        n=mo.simplify(d,idx,p,target_index_count=max(3,int(len(idx)*ratio)//3*3),target_error=err,options=mo.SIMPLIFY_ERROR_ABSOLUTE|mo.SIMPLIFY_PRUNE)
        if sloppy and n>len(s.i)*3*ratio*1.6: # verschachtelte/doppelseitige Netze: grobe Vereinfachung
            try:n=mo.simplify_sloppy(d,idx,p,target_index_count=max(3,int(len(s.i)*ratio)*3),target_error=1.)
            except Exception as e:print('sloppy',e)
        if n<3:return None
        return s.with_tris(d[:n].reshape(-1,3).astype(np.int64))
    def xml(s,nb):
        P=s.v['Position'];f=lambda a:' '.join('%.7g'%x for x in a);lo,hi=P.min(0),P.max(0)
        rows=np.concatenate([s.v[k] for k in s.lay],1)
        data='\n'.join(' '.join('%.7g'%x for x in r) for r in rows)
        b='<BoneIDs>'+', '.join(map(str,range(nb)))+'</BoneIDs>' if nb else ''
        return (f'<Item><ShaderIndex value="{s.sh}" /><BoundingBoxMin x="{lo[0]:.7g}" y="{lo[1]:.7g}" z="{lo[2]:.7g}" w="{lo[0]:.7g}" /><BoundingBoxMax x="{hi[0]:.7g}" y="{hi[1]:.7g}" z="{hi[2]:.7g}" w="{hi[0]:.7g}" />{b}'
          '<VertexBuffer><Flags value="0" /><Layout type="GTAV1">'+''.join(f'<{k} />' for k in s.lay)+f'</Layout><Data>\n{data}\n</Data></VertexBuffer><IndexBuffer><Data>\n'+'\n'.join('%d %d %d'%tuple(t) for t in s.i)+'\n</Data></IndexBuffer></Item>')
def models(tag,geos,nb,like):
    g=lambda k:like.find(k).get('value')
    return f'<{tag}><Item>'+''.join(f'<{k} value="{(nb or g(k)) if k=="Unknown1" else g(k)}" />' for k in('RenderMask','Flags','HasSkin','BoneIndex','Unknown1'))+'<Geometries>'+''.join(x.xml(nb) for x in geos)+f'</Geometries></Item></{tag}>'
hi=D.find('DrawableModelsHigh');like=hi.find('Item');G=[Geo(g) for g in like.findall('Geometries/Item')]
def text_mesh(s,font,shear=0):
    c=bpy.data.curves.new('t','FONT');c.body=s;c.font=bpy.data.fonts.load(f'{FONTS}/{font}.ttf',check_existing=True);c.resolution_u=3;c.shear=shear
    o=bpy.data.objects.new('t',c);bpy.context.scene.collection.objects.link(o);bpy.context.view_layer.update();m=o.to_mesh();m.calc_loop_triangles()
    P=np.array([v.co[:2] for v in m.vertices]);I=np.array([t.vertices[:] for t in m.loop_triangles],dtype=np.int64);o.to_mesh_clear()
    a=P[I];cr=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]) if False else (a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,1,1]-a[:,0,1])*(a[:,2,0]-a[:,0,0]);I[cr<0]=I[cr<0][:,::-1]
    return P-P.min(0),I[np.abs(cr)>1e-12]
def place(g,s,cx,cz,w,h,plane,face,bone,font='krona-one',shear=0,col=(255,255,255,255)):
    """Schrift auf Ebene y=a*x+b*z+c; face=+1 nach vorn (+y), -1 nach hinten"""
    P,I=text_mesh(s,font,shear);k=min(w/P[:,0].max(),h/P[:,1].max());P=P*k-P.max(0)*k/2
    x=cx+P[:,0]*(-face);z=cz+P[:,1];a,b,c=plane;y=a*x+b*z+c;N=np.array([-a,1,-b])*face;N=N/np.linalg.norm(N)
    X=np.stack([x,y,z],1);t=X[I];nn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]).mean(0)
    g.add(X,I if nn@N>0 else I[:,::-1],N,bone,col);print('Schrift',s,'Breite %.3f Hoehe %.3f'%(np.ptp(x),np.ptp(z)),len(I))
def lsq(p):
    A=np.c_[p[:,0],p[:,2],np.ones(len(p))];return np.linalg.lstsq(A,p[:,1],rcond=None)[0]
def drop(k,cs):
    g=G[k];n,l=comps(g.__dict__);m=np.isin(l,cs);p=g.v['Position'][np.unique(g.i[m])];g.keep(~m);return p
NRM=lambda p,pl:p[:,1]-(pl[0]*p[:,0]+pl[1]*p[:,2]+pl[2])
# hintere Seitenscheiben von misc_a/b auf die Karosserie, damit misc_a fuer die Rueckleuchten frei wird
for g in G:
    if 'BlendIndices' in g.v:
        for b in('misc_a','misc_b'):
            m=(g.v['BlendIndices']==BONES.index(b))&(g.v['BlendWeights']>0);g.v['BlendIndices'][m]=BONES.index('bodyshell')
TLG=[88,89,90]
for k in TLG:
    m=g_=G[k].v;g_['BlendIndices']=np.where(g_['BlendWeights']>0,TL,0).astype(float)
# HKS am Ladeluftkuehler
p=drop(98,[4,5,6]);drop(100,[28,29,30]);place(G[98],'DINKA',0,-.232,.33,.075,(0,.19,.19*.301+2.1055),1,BONES.index('bodyshell'))
# HKS am Kennzeichenrahmen
p=G[115].v['Position'];pl=lsq(p[p[:,0]>-.05]);G[115].i=G[115].i[:0];G[115].v={k:a[:0] for k,a in G[115].v.items()}
place(G[115],'DINKA MOTORSPORT',0,.181,.26,.014,(pl[0],pl[1],pl[2]-.0006),-1,BONES.index('boot'),shear=.2)
# "personal" am Lenkrad
p=drop(11,list(range(12,27)));ga=G[32]
# Logo war auch als Aussparung in der Speiche: Flaeche davor schliessen, Textur passend fortgesetzt
bx=(-.3945,-.3565,.1835,.2025);V=ga.v['Position'];m=(V[:,0]>bx[0])&(V[:,0]<bx[1])&(V[:,2]>bx[2])&(V[:,2]<bx[3])&(ga.v['Normal'][:,1]<-.6);q=V[m]
pl=lsq(q);off=NRM(q,pl).min();print('Lenkrad Ebene',pl,off,'Punkte',m.sum())
Y=lambda x,z,d:pl[0]*x+pl[1]*z+pl[2]+off-d
X=np.array([(x,Y(x,z,.0002),z) for x,z in((bx[0],bx[2]),(bx[1],bx[2]),(bx[1],bx[3]),(bx[0],bx[3]))]);N=np.array([pl[0],-1,pl[1]]);N/=np.linalg.norm(N)
I=np.array([[0,1,2],[0,2,3]]);t=X[I[0]]
if np.cross(t[1]-t[0],t[2]-t[0])@N<0:I=I[:,::-1]
n0=len(V);A=np.c_[q[:,0],q[:,2],np.ones(len(q))];uvs={k:np.linalg.lstsq(A,ga.v[k][m],rcond=None)[0] for k in('TexCoord0','TexCoord1') if k in ga.v}
ga.add(X,I,N,BONES.index('steeringwheel'),np.median(ga.v['Colour0'][m],0))
for k,c in uvs.items():ga.v[k][n0:]=np.c_[X[:,0],X[:,2],np.ones(4)]@c
place(G[11],'DINKA',-.3755,.193,.034,.010,(pl[0],pl[1],pl[2]+off-.0005),-1,BONES.index('steeringwheel'))
# Lack: kaputte Glanz-UVs (Werte bis 10000) durch das saubere Folierungs-UV ersetzen, dann exakt doppelte Punkte entfernen
n0=n1=0
for g in G:
    if len(g.i)<1:continue
    n0+=len(g.v['Position'])
    if g.sh==89 and np.ptp(g.v['TexCoord0'])>50:g.v['TexCoord0']=g.v['TexCoord1'].copy()
    key=np.concatenate([np.round(g.v[k].reshape(len(g.v['Position']),-1).astype(float),{'Position':5,'Normal':2,'Tangent':1}.get(k,4)) for k in g.lay],1)
    _,f,inv=np.unique(key,axis=0,return_index=True,return_inverse=True);g.i=f[inv.ravel()][g.i];g.i=g.i[(g.i[:,0]!=g.i[:,1])&(g.i[:,1]!=g.i[:,2])&(g.i[:,0]!=g.i[:,2])];g.compact();n1+=len(g.v['Position'])
print('LOD-Vorstufe: Punkte',n0,'->',n1)
def ntri(gs):return sum(len(g.i) for g in gs)
def clean(e):
    for t in('DrawableModelsHigh','DrawableModelsMedium','DrawableModelsLow','DrawableModelsVeryLow'):
        x=e.find(t)
        if x is not None:e.remove(x)
def setflags(e,n):
    for i,t in enumerate(('FlagsHigh','FlagsMed','FlagsLow','FlagsVlow')):e.find(t).set('value',str(int(i<n)))
TAGS=('DrawableModelsHigh','DrawableModelsMedium','DrawableModelsLow','DrawableModelsVeryLow')
ENGINE={80,81,82,83,84,85};SMALL={4,33,34,71,93,94,95,96,97,98,99,101,115}
INNER=set(range(5,35))|set(range(77,86))|{93,94,95,96,97}
def tune(g,k,li,r,e,cull,weld):
    if li==0:return g.simplify(r,e)
    if g.sh in(89,73,84,90,70,71,72): return g.simplify(r*(2.5 if g.sh==89 else 1),e,0 if li<3 else .05,'uv' if li>1 else False) # Lack/Folierung/Leuchten: UV-Naehte erhalten
    if len(WG_ID) and id(g) in WG_ID: return g.simplify(r,e,cull,True,True)
    if k in INNER or k==2 or k==3: return g.simplify(r*.6,e,cull,True,True)
    return g.simplify(r,e,cull,True)
WG_ID=set()
def lods(gs,spec,skip):
    out=[]
    for li,(r,e,cull,weld) in enumerate(spec):
        L=[]
        for k,g in enumerate(gs):
            if k in skip[li]:continue
            h=g if r>=1 else tune(g,k,li,r,e,cull,weld)
            if h is not None and len(h.i):L.append(h)
        out.append(L);print(sorted([(len(g.i),g.sh) for g in L])[-9:]);print('LOD',li,ntri(L),'Dreiecke',sum(len(g.v['Position']) for g in L),'Punkte')
    return out
GLASSY=set(TLG)
body_full=[G];none=set()
body=lods(G,[(.32,.0012,0,0),(.13,.004,.03,1),(.07,.008,.08,1),(.02,.025,.2,1)],[none,none,ENGINE|SMALL,ENGINE|SMALL|set(range(5,35))-{8,9}])
ch=[c for c in root.find('Physics/LOD1/Children') if c.find('Drawable/DrawableModelsHigh') is not None];assert len(ch)==1
wd=ch[0].find('Drawable');wl=wd.find('DrawableModelsHigh/Item');WG=[Geo(g) for g in wl.findall('Geometries/Item')]
WG_ID|=set(map(id,WG));wheel=lods(WG,[(.35,.0004,0,0),(.15,.003,.03,1),(.05,.008,.06,1),(.015,.03,.1,1)],[none]*4)
def write(path,name,bl,wls):
    clean(D);clean(wd);root.find('Name').text='pack:/'+name;setflags(D,len(bl));setflags(wd,len(wls))
    for e,t in((D,'@B@'),(wd,'@W@')): ET.SubElement(e,'X').text=t
    s=ET.tostring(root,encoding='unicode')
    for e in(D,wd):e.remove(e.find('X'))
    s=s.replace('<X>@B@</X>',''.join(models(TAGS[i],g,len(BONES),like) for i,g in enumerate(bl))).replace('<X>@W@</X>',''.join(models(TAGS[i],g,0,wl) for i,g in enumerate(wls)))
    open(path,'w').write('<?xml version="1.0" encoding="UTF-8"?>\n'+s)
like=copy.deepcopy(like);wl=copy.deepcopy(wl)
write(f'{OUT}/{MODEL}_hi.yft.xml',MODEL+'_hi',body_full,[WG]);write(f'{OUT}/{MODEL}.yft.xml',MODEL,body,wheel)
# Tuningteile: Rueckleuchten je Farbe
T=open(HERE+'/mod_template.xml').read()
for c in('white','cyan','yellow','pink','purple','blue'):
    sh='';L=[]
    for n,k in enumerate(TLG):
        g=copy.copy(G[k]);g.v={a:b.copy() for a,b in g.v.items()};g.sh=n;g.v['BlendIndices'][:]=0
        e=copy.deepcopy(SH[G[k].sh]);e.find("Parameters/Item[@name='DiffuseSampler']/Name").text={88:'tl_ring_',89:'tl_bar_',90:'tl_glass_'}[k]+c
        if k==88:g.v['TexCoord0']=(g.v['TexCoord0']-.5)*2
        sh+=ET.tostring(e,encoding='unicode');L.append(g)
    M=[L]+[[x for x in(g.simplify(r,e) for g in L) if x is not None] for r,e in((.4,.002),(.15,.008))]
    P=np.concatenate([g.v['Position'] for g in L]);lo,h=P.min(0),P.max(0);cc=(lo+h)/2;ra=np.linalg.norm(P-cc,axis=1).max();n=f'{MODEL}_tl_{c}'
    t=T.replace('@SHADERS@',sh).replace('@NAME@',n).replace('@MODELS@',''.join(models(TAGS[i],m,1,like) for i,m in enumerate(M)))
    vec=lambda tag,v:f'<{tag} x="{v[0]:.7g}" y="{v[1]:.7g}" z="{v[2]:.7g}" />'
    t=re.sub(r'<BoundingSphereCenter [^>]*>',vec('BoundingSphereCenter',cc),t);t=re.sub(r'<BoundingSphereRadius [^>]*>',f'<BoundingSphereRadius value="{ra:.7g}" />',t)
    a=t.index('<BoundingBoxMin');b=t.index('<LodDistHigh');t=t[:a]+vec('BoundingBoxMin',lo)+vec('BoundingBoxMax',h)+t[b:]
    open(f'{OUT}/{n}.yft.xml','w').write(t)
print('Tuningteil',[ntri(m) for m in M])
