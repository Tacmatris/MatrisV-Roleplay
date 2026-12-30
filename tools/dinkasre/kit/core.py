"""Baukasten fuer Tuningteile: Karosserie abtasten, Flaechen/Profile/Schalen erzeugen, Normalen, UV."""
import bpy, numpy as np, pickle, os, sys, math
from mathutils.bvhtree import BVHTree
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
HERE=os.path.dirname(os.path.abspath(__file__));ROOT=os.path.dirname(HERE);sys.path.insert(0,os.path.join(ROOT,'..','scripts'))
from scipy.ndimage import gaussian_filter1d, gaussian_filter, median_filter
def A(*x): return np.array(x,float)
def unit(v): v=np.asarray(v,float);return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)
def smooth(a,b,x): t=np.clip((np.asarray(x,float)-a)/(b-a),0,1);return t*t*(3-2*t)
def lerp(a,b,t): return a+(b-a)*t
# ---------------------------------------------------------------- Netz
class Mesh:
    """Teile je Material: Liste (P,F,UV|None)"""
    def __init__(s): s.p=[]
    def add(s,mat,P,F,uv=None,ang=38,sharp=False): 
        P=np.asarray(P,float).reshape(-1,3);F=np.asarray(F,int).reshape(-1,3)
        if len(F): s.p.append(dict(mat=mat,P=P,F=F,uv=None if uv is None else np.asarray(uv,float),ang=ang))
        return s
    def join(s,o): s.p+=o.p;return s
    def mirror(s):
        """rechte Seite dazu"""
        q=[dict(x,P=x['P']*A(-1,1,1),F=x['F'][:,::-1],uv=x['uv']) for x in s.p];s.p+=q;return s
    def map(s,f): 
        for x in s.p:x['P']=f(x['P'])
        return s
    def tris(s): return sum(len(x['F']) for x in s.p)
def grid(P,cu=False,cv=False,flip=False):
    """P[U,V,3] -> Punkte, Dreiecke"""
    U,V=P.shape[:2];i=np.arange(U*V).reshape(U,V);a=i if not cu else np.r_[i,i[:1]];a=a if not cv else np.c_[a,a[:,:1]]
    q=np.stack([a[:-1,:-1],a[1:,:-1],a[1:,1:],a[:-1,1:]],-1).reshape(-1,4);F=np.r_[q[:,[0,1,2]],q[:,[0,2,3]]]
    if flip:F=F[:,::-1]
    return P.reshape(-1,3),F
def gridn(P):
    du=np.gradient(P,axis=0);dv=np.gradient(P,axis=1);return unit(np.cross(du,dv))
def cap(P,flip=False):
    """ebenes/leicht gewoelbtes Polygon schliessen"""
    t=tessellate_polygon([[Vector(p) for p in P]]);F=np.array(t).reshape(-1,3)
    n=np.cross(np.roll(P,-1,0)-P.mean(0),P-P.mean(0)).sum(0);
    if len(F):
        m=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]).sum(0)
        if (m@n<0)!=flip:F=F[:,::-1]
    return P,F
def shell(M,mat,P,th,N=None,back=None,edge=None,uv=None,closeu=False,inner=True,ang=38):
    """Flaeche P[U,V,3] mit Dicke th nach innen (gegen Normale N); saubere Kanten mit kleiner Fase"""
    N=gridn(P) if N is None else N;th=np.asarray(th,float);th=th[...,None] if th.ndim==2 else th
    Q=P-N*th;p,f=grid(P,cu=closeu);M.add(mat,p,f,uv,ang)
    if inner:p,f=grid(Q,cu=closeu,flip=True);M.add(back or mat,p,f,uv,ang)
    E=[(P[:,0],Q[:,0],0),(P[:,-1],Q[:,-1],1)]+([] if closeu else [(P[0],Q[0],1),(P[-1],Q[-1],0)])
    for a,b,fl in E:
        G=np.stack([a,b],1);p,f=grid(G,cu=closeu and len(a)==P.shape[0],flip=not fl);M.add(edge or mat,p,f)
    return M
def frames(path,up=(0,0,1),closed=False):
    path=np.asarray(path,float);t=unit(np.gradient(path,axis=0)) if not closed else unit(np.roll(path,-1,0)-np.roll(path,1,0))
    up=np.broadcast_to(np.asarray(up,float),path.shape);s=unit(np.cross(t,up));u=np.cross(s,t);return t,s,u
def sweep(M,mat,path,prof,up=(0,0,1),closed=False,scale=None,twist=None,caps=True,ang=38):
    """geschlossenes Profil prof[K,2] (Seite,Hoch) entlang Pfad"""
    path=np.asarray(path,float);prof=np.asarray(prof,float);t,s,u=frames(path,up,closed);n=len(path)
    sc=np.ones(n) if scale is None else np.asarray(scale,float)
    pr=np.broadcast_to(prof,(n,)+prof.shape).copy() if prof.ndim==2 else prof.copy();pr=pr*sc[:,None,None]
    if twist is not None:
        c,d=np.cos(twist)[:,None],np.sin(twist)[:,None];pr=np.stack([pr[...,0]*c-pr[...,1]*d,pr[...,0]*d+pr[...,1]*c],-1)
    P=path[:,None]+s[:,None]*pr[...,:1]+u[:,None]*pr[...,1:]
    a=pr[0];area=(a[:,0]*np.roll(a[:,1],-1)-np.roll(a[:,0],-1)*a[:,1]).sum();fl=area>0
    p,f=grid(P,cu=closed,cv=True,flip=not fl);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))];M.add(mat,p,f,None,ang)
    if caps and not closed:
        for e,k in((P[0],1),(P[-1],0)):
            q,g=cap(e);nn=np.cross(q[g[:,1]]-q[g[:,0]],q[g[:,2]]-q[g[:,0]]).sum(0);w=t[0]*-1 if k else t[-1]
            if nn@w<0:g=g[:,::-1]
            M.add(mat,q,g)
    return M
def circ(r,n=16,ry=None): a=np.arange(n)*2*np.pi/n;return np.c_[np.cos(a)*r,np.sin(a)*(ry or r)]
def rrect(w,h,r,n=4):
    """abgerundetes Rechteck, gegen Uhrzeiger"""
    o=[]
    for cx,cy,a0 in((w/2-r,h/2-r,0),(-w/2+r,h/2-r,90),(-w/2+r,-h/2+r,180),(w/2-r,-h/2+r,270)):
        for k in range(n+1):a=math.radians(a0+90*k/n);o.append((cx+r*math.cos(a),cy+r*math.sin(a)))
    return np.array(o)
def tube(M,mat,path,r,n=14,closed=False,caps=True): 
    path=np.asarray(path,float);d=path[-1]-path[0];up=(0,0,1) if abs(unit(np.diff(path,axis=0))[:,2]).max()<.92 else ((1,0,0) if abs(unit(np.diff(path,axis=0))[:,0]).max()<.92 else (.6,.75,.27))
    return sweep(M,mat,path,circ(1,n),up,closed,np.broadcast_to(r,len(path)),caps=caps)
def spline(pts,n=40,closed=False):
    """Catmull-Rom, gleichmaessig verteilt"""
    from scipy.interpolate import splprep,splev
    pts=np.asarray(pts,float);k=min(3,len(pts)-1)
    if closed:pts=np.r_[pts,pts[:1]]
    tck,_=splprep(pts.T,s=0,k=k,per=closed);u=np.linspace(0,1,2000);q=np.array(splev(u,tck)).T;l=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]
    t=np.linspace(0,l[-1],n+(1 if closed else 0));q=np.stack([np.interp(t,l,q[:,i]) for i in range(pts.shape[1])],1);return q[:-1] if closed else q
def basis(n,up=(0,0,1)):
    n=unit(n);up=np.asarray(up,float)
    if abs(n@unit(up))>.97:up=A(0,1,0)
    x=unit(np.cross(up,n));y=np.cross(n,x);return np.stack([x,y,n],1)   # Spalten: rechts, hoch, Normale
def lathe(M,mat,prof,o,axis,n=32,ang=38,capends=False):
    """Profil (r,h) um Achse durch o"""
    prof=np.asarray(prof,float);R=basis(axis);a=np.arange(n)*2*np.pi/n
    L=np.stack([np.cos(a)[:,None]*prof[None,:,0],np.sin(a)[:,None]*prof[None,:,0],np.broadcast_to(prof[:,1],(n,len(prof)))],-1)
    p,f=grid(L@R.T+np.asarray(o),cu=True,flip=False);M.add(mat,p,f,None,ang);return M
def extr(M,mat,poly,th,o,R,bev=0.,ang=38,holes=None,nb=2):
    """2D-Umriss (gegen Uhrzeiger) mit Dicke th, Fase bev, Lage o + Rotationsmatrix R(rechts,hoch,normal)"""
    poly=np.asarray(poly,float)
    if (poly[:,0]*np.roll(poly[:,1],-1)-np.roll(poly[:,0],-1)*poly[:,1]).sum()<0:poly=poly[::-1]
    d=unit(np.roll(poly,-1,0)-poly);e=unit(poly-np.roll(poly,1,0));n1=np.c_[d[:,1],-d[:,0]];n2=np.c_[e[:,1],-e[:,0]];m=n1+n2;m=m/np.maximum((m*n1).sum(1,keepdims=True),.35)
    rings=[]
    ks=[0.] if bev<=0 else [math.pi/2*k/nb for k in range(nb+1)]
    for k in ks:rings.append((poly-m*bev*(1-math.sin(k)),th/2-bev*(1-math.cos(k))))
    rings=rings[::1]
    top=[(p,h) for p,h in rings];bot=[(p,-h) for p,h in rings[::-1]];S=top+bot
    P=np.stack([np.c_[p,np.full(len(p),h)] for p,h in S],0)
    q,f=grid(P,cv=True,flip=False);M.add(mat,q@np.asarray(R).T+o,f,None,ang)
    for (pp,h),fl in((S[0],0),(S[-1],1)):
        t=np.array(tessellate_polygon([[Vector((x,y,0)) for x,y in pp]])).reshape(-1,3);a=pp[t];s=(a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,2,0]-a[:,0,0])*(a[:,1,1]-a[:,0,1])
        t[s<0]=t[s<0][:,::-1]
        if fl:t=t[:,::-1]
        M.add(mat,np.c_[pp,np.full(len(pp),h)]@np.asarray(R).T+o,t,None,ang)
    return M
def box(M,mat,c,size,bev=.002,R=None): 
    w,h,d=size;return extr(M,mat,rrect(w,h,min(max(bev,1e-4),w/2.01,h/2.01),2),d,np.asarray(c,float),np.eye(3) if R is None else R,min(bev,d/2.1))
def bolt(M,p,n,r=.006,mat='steel',wash=True):
    R=basis(n);p=np.asarray(p,float);n=unit(n)
    if wash:lathe(M,mat,[(r*1.65,-.002),(r*1.65,.0008),(r*1.45,.0014),(r*.9,.0014)],p,n,14)
    extr(M,mat,circ(r,6),r*.9,p+n*(.001+r*.45),R,r*.16);lathe(M,'black',[(r*.45,r*.95),(0,r*.95)],p,n,6)
_fc={}
def text(M,mat,s,o,R,w=None,h=None,depth=.0012,font='krona-one',shear=0.,bev=False):
    """erhabene Schrift, zentriert auf o; R=(rechts,hoch,normal)"""
    import bpy
    k=(s,font,shear)
    if k not in _fc:
        c=bpy.data.curves.new('t','FONT');c.body=s;c.font=bpy.data.fonts.load(os.path.join(ROOT,'..','fonts',font+'.ttf'),check_existing=True);c.resolution_u=4;c.shear=shear;c.extrude=.5
        ob=bpy.data.objects.new('t',c);bpy.context.scene.collection.objects.link(ob);bpy.context.view_layer.update();m=ob.to_mesh();m.calc_loop_triangles()
        P=np.array([v.co[:] for v in m.vertices]);I=np.array([t.vertices[:] for t in m.loop_triangles]);ob.to_mesh_clear();_fc[k]=(P,I)
    P,I=_fc[k];P=P.copy();lo,hi=P.min(0),P.max(0);sc=min((w or 9)/(hi[0]-lo[0]),(h or 9)/(hi[1]-lo[1]));P[:,:2]=(P[:,:2]-(lo[:2]+hi[:2])/2)*sc;P[:,2]=P[:,2]*depth*2
    M.add(mat,P@np.asarray(R).T+np.asarray(o),I,None,20);return M
def naca(n=28,t=.12,m=.09,p=.4,te=.004):
    """umgedrehtes Fluegelprofil (Abtrieb), Sehne 0..1, geschlossen"""
    b=np.linspace(0,np.pi,n);x=(1-np.cos(b))/2;yt=5*t*(.2969*np.sqrt(x)-.126*x-.3516*x**2+.2843*x**3-.1036*x**4)+te/2*x
    yc=np.where(x<p,m/p**2*(2*p*x-x*x),m/(1-p)**2*((1-2*p)+2*p*x-x*x));up=np.c_[x,-(yc)+yt];lo=np.c_[x,-(yc)-yt];return np.r_[up[::-1],lo[1:]]
# ---------------------------------------------------------------- Schneiden ueber Distanzfeld
def cut(P,F,d,keep=1,uv=None):
    """Dreiecke entlang d=0 trennen; behaelt d*keep>0. Rueckgabe P,F,Randkanten"""
    P=np.asarray(P,float);d=np.asarray(d,float)*keep;d=np.where(abs(d)<1e-7,1e-7,d);n=len(P);new=[];E={};out=[];rim=[]
    s=d>0;c=s[F].sum(1);out=[F[c==3]];mix=F[(c==1)|(c==2)]
    def mid(a,b):
        k=(a,b) if a<b else (b,a)
        if k not in E:t=d[k[0]]/(d[k[0]]-d[k[1]]);E[k]=n+len(new);new.append(P[k[0]]*(1-t)+P[k[1]]*t)
        return E[k]
    T=[]
    for t in mix:
        k=s[t];
        if k.sum()==1:
            i=int(np.argmax(k));a,b,cc=t[i],t[(i+1)%3],t[(i+2)%3];x,y=mid(a,b),mid(a,cc);T.append((a,x,y));rim.append((x,y))
        else:
            i=int(np.argmin(k));a,b,cc=t[i],t[(i+1)%3],t[(i+2)%3];x,y=mid(a,b),mid(a,cc);T+=[(x,b,cc),(x,cc,y)];rim.append((y,x))
    P2=np.r_[P,np.array(new).reshape(-1,3)];F2=np.r_[out[0],np.array(T,int).reshape(-1,3)];return P2,F2,np.array(rim,int).reshape(-1,2)
def compact(P,F,*ex):
    u,i=np.unique(F,return_inverse=True);return (P[u],i.reshape(-1,3))+tuple(e[u] for e in ex)
def weld(P,F,tol=1e-4):
    _,f,i=np.unique(np.round(P/tol),axis=0,return_index=True,return_inverse=True);F=i.ravel()[F];F=F[(F[:,0]!=F[:,1])&(F[:,1]!=F[:,2])&(F[:,0]!=F[:,2])];return P[f],F
def vnorm(P,F):
    n=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]);N=np.zeros_like(P)
    for k in range(3):np.add.at(N,F[:,k],n)
    return unit(N)
def subdiv(P,F,mx):
    """Kanten laenger mx halbieren (einheitlich je Kante, keine Risse)"""
    while 1:
        e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]];l=np.linalg.norm(P[e[:,0]]-P[e[:,1]],axis=1).reshape(3,-1).T
        if (l>mx).sum()==0:return P,F
        k=l.argmax(1);es=np.sort(e,1);key=es[:,0]*len(P)+es[:,1];key=key.reshape(3,-1).T;sel=np.unique(key[np.arange(len(F)),k][l.max(1)>mx])
        # nur laengste Kante je Dreieck teilen; betroffene Nachbarn mitteilen
        idx={int(x):len(P)+i for i,x in enumerate(sel)};a,b=sel//len(P),sel%len(P);P=np.r_[P,(P[a]+P[b])/2];hit=np.isin(key,sel);out=[F[hit.sum(1)==0]];T=[]
        for f,kk,h in zip(F[hit.sum(1)>0],key[hit.sum(1)>0],hit[hit.sum(1)>0]):
            m=[idx[int(x)] if y else None for x,y in zip(kk,h)];c=h.sum()
            if c==3:T+=[(f[0],m[0],m[2]),(m[0],f[1],m[1]),(m[2],m[1],f[2]),(m[0],m[1],m[2])]
            elif c==1:
                i=int(np.argmax(h));T+=[(f[i],m[i],f[(i+2)%3]),(m[i],f[(i+1)%3],f[(i+2)%3])]
            else:
                i=int(np.argmin(h));j,k2=(i+1)%3,(i+2)%3;T+=[(f[k2],m[k2],m[j]),(f[i],f[j],m[j]),(f[i],m[j],m[k2])]
        F=np.r_[out[0],np.array(T,int).reshape(-1,3)]
# ---------------------------------------------------------------- Karosserie
class Body:
    def __init__(s):
        s.G,s.S,s.B,s.T,s.PA=pickle.load(open(ROOT+'/src/car.pkl','rb'));s.abs=[]
        for t,p in zip(s.T,s.PA):s.abs.append(A(*t)+(s.abs[p] if p>=0 else 0))
        s._b={};s._w=pickle.load(open(ROOT+'/src/wheels.pkl','rb'))
    def bone(s,n): return s.abs[s.B.index(n)]
    def part(s,bones=None,sh=None,nb=None):
        """verschweisste Dreiecke nach Knochen/Shader"""
        P=[];F=[];n=0
        for g in s.G:
            if sh is not None and g['s'] not in sh:continue
            v=g['v'];bi=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int);t=bi[g['i'][:,0]];m=np.ones(len(t),bool)
            if bones:m&=np.isin(t,[s.B.index(b) for b in bones])
            if nb:m&=~np.isin(t,[s.B.index(b) for b in nb])
            P.append(v['Position']);F.append(g['i'][m]+n);n+=len(v['Position'])
        P,F=compact(np.concatenate(P),np.concatenate(F));return weld(P,F)
    def tree(s,key,bones=None,sh=None,nb=None):
        if key not in s._b:P,F=s.part(bones,sh,nb);s._b[key]=BVHTree.FromPolygons(P.tolist(),F.tolist())
        return s._b[key]
    def ray(s,O,D,key='paint',far=3.):
        """Trefferpunkte (NaN ohne Treffer) und Normale"""
        t=s.tree(key,**SETS[key]);O=np.asarray(O,float);D=np.broadcast_to(np.asarray(D,float),O.shape);sh=O.shape;O=O.reshape(-1,3);D=D.reshape(-1,3);H=np.full(O.shape,np.nan);N=np.full(O.shape,np.nan)
        for i,(o,d) in enumerate(zip(O,D)):
            h=t.ray_cast(o,d,far)
            if h[0] is not None:H[i]=h[0];N[i]=h[1]
        N=np.where((N*D).sum(1,keepdims=True)>0,-N,N);return H.reshape(sh),N.reshape(sh)
PANEL=['bodyshell','bonnet','boot','bumper_f','bumper_r','door_dside_f','door_pside_f','wing_lf','wing_rf']
SETS=dict(nohood=dict(sh=[0,1,2,3,4,5,6,7,8,9,10,11,12,13],bones=['bodyshell','chassis','wing_lf','wing_rf','engine','bumper_f']),paint=dict(sh=[0]),shell=dict(sh=[0,1,2,3,7],nb=['chassis','door_dside_f','door_pside_f']),all=dict(sh=[0,1,2,3,7,13]),hood=dict(sh=[0],bones=['bonnet']),boot=dict(sh=[0],bones=['boot']),bf=dict(sh=[0],bones=['bumper_f']),br=dict(sh=[0,7],bones=['bumper_r']),brp=dict(sh=[0],bones=['bumper_r']),glass=dict(sh=[3]),int=dict(sh=[4]),roof=dict(sh=[0],bones=['bodyshell']))
def fillnan(a,ax=0):
    a=np.moveaxis(np.array(a,float),ax,0);s=a.shape;a=a.reshape(s[0],-1);x=np.arange(s[0])
    for k in range(a.shape[1]):
        m=np.isfinite(a[:,k])
        if m.any():a[:,k]=np.interp(x,x[m],a[m,k])
    return np.moveaxis(a.reshape(s),0,ax)
B=Body()
# ---------------------------------------------------------------- Loecher unter Serienanbauteilen schliessen
def loops(P,F):
    from collections import defaultdict
    e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]];S=set(map(tuple,e.tolist()));b=sorted((a,c) for a,c in S if (c,a) not in S);nx=defaultdict(list)
    for a,c in b:nx[a].append(c)
    L=[];used=set()
    for a,c in b:
        if (a,c) in used:continue
        l=[a];used.add((a,c));x=c
        while x!=a:
            l.append(x);n=[y for y in nx[x] if (x,y) not in used]
            if not n:break
            used.add((x,n[0]));x=n[0]
        L.append(l)
    return L
def _nohood():pass
def _fill():
    W=[('boot',(.52,-1.857,.67),1),('boot',(-.52,-1.857,.67),1),('bodyshell',(.473,-1.638,.7045),0),('bodyshell',(-.473,-1.638,.7045),0),('bodyshell',(0,-.75,.994),0)]
    for bone,c,_ in W:
        P,F=B.part([bone],[0]);best=None
        for l in loops(P,F):
            if len(l)<9:continue
            p=P[l];m=(p.min(0)+p.max(0))/2;d=np.linalg.norm(m-A(*c));sz=np.ptp(p,axis=0).max()
            if best is None or d-sz*.02<best[0]:best=(d-sz*.02,l)
        l=best[1];p=P[l];q,f=cap(p);n=np.cross(q[f[:,1]]-q[f[:,0]],q[f[:,2]]-q[f[:,0]]).sum(0)
        if n[2]<0:f=f[:,::-1]
        AN=np.concatenate([g['v']['Normal'] for g in B.G if g['s']==0]);AP=np.concatenate([g['v']['Position'] for g in B.G if g['s']==0]);N=[]
        for x in p:
            d=np.linalg.norm(AP-x,axis=1);m=(d<3e-3)&(AN[:,2]>.3);N.append(AN[m].mean(0) if m.any() else A(0,0,1))
        N=unit(np.array(N));N=unit(N*.5+unit(np.cross(q[f[:,1]]-q[f[:,0]],q[f[:,2]]-q[f[:,0]]).sum(0))*.5);k=len(p);bi=B.B.index(bone)
        B.G.append(dict(v=dict(Position=p,BlendWeights=np.tile(A(0,0,255,0),(k,1)),BlendIndices=np.tile(A(0,0,bi,0),(k,1)),Normal=N,Colour0=np.full((k,4),255.),TexCoord0=np.full((k,2),.5),TexCoord1=np.zeros((k,2))),i=f,s=0,bones=B.G[0]['bones'],fill=1))
    B._b.clear()
_fill()
def _smoothbadge():
    """ovale Emblemmulden vorn und am Heckdeckel entfernen, Blech glatt weiterfuehren"""
    from scipy.interpolate import RBFInterpolator
    for bone,c,n,ra,rb in(('bumper_f',A(0,1.985,.349),unit(A(0,.608,.794)),.0835,.053)  ,):
        r=unit(np.cross(A(0,0,1),n));u=np.cross(n,r);bi=B.B.index(bone);R=np.stack([r,u,n],1);PP=[];FF=[];NN=[];k0=0
        for g in B.G:
            if g['s']!=0:continue
            v=g['v'];P=v['Position'];q=(P-c)@R;b=v['BlendIndices'][np.arange(len(P)),v['BlendWeights'].argmax(1)].astype(int);near=(np.abs(q[:,0])<.3)&(np.abs(q[:,1])<.3)&(np.abs(q[:,2])<.12)&(b==bi)
            ins=near&((q[:,0]/ra)**2+(q[:,1]/rb)**2<1)&(q[:,2]>-.05);t=near[g['i']].all(1);kill=ins[g['i']].any(1);g['i0']=g['i']
            PP.append(q);NN.append(v['Normal']@R);FF.append(g['i'][t&~kill]+k0);k0+=len(P);g['i']=g['i'][~kill]
        Q=np.concatenate(PP);N=np.concatenate(NN);F=np.concatenate(FF);_,f,inv=np.unique(np.round(Q,4),axis=0,return_index=True,return_inverse=True);F=inv.ravel()[F];Q=Q[f];F=F[(F[:,0]!=F[:,1])&(F[:,1]!=F[:,2])&(F[:,0]!=F[:,2])]
        an=lambda l:np.unwrap(np.arctan2(Q[l][:,1]/rb,Q[l][:,0]/ra));L=[l for l in loops(Q,F) if len(l)>7 and abs(abs(an(l+l[:1])[-1]-an(l+l[:1])[0])-2*np.pi)<.2];l=min(L,key=lambda l:np.linalg.norm(Q[l][:,:2],axis=1).max());p=Q[l]
        used=np.unique(F);K=Q[used];m=(np.linalg.norm(K[:,:2]/A(ra,rb),axis=1)<2.3);K=K[m];nr=N[f][used][m];ok=nr[:,2]>.90;K=np.concatenate([K[ok],p]);_,j=np.unique(np.round(K[:,:2],4),axis=0,return_index=True);K=K[j];h=RBFInterpolator(K[:,:2],K[:,2],kernel='thin_plate_spline',smoothing=2e-6)
        if bone=='boot':co=np.linalg.lstsq(np.c_[p[:,:2],np.ones(len(p))],p[:,2],rcond=None)[0];h=lambda x:x@co[:2]+co[2]
        T=np.linspace(0,1,9);G=[p]+[np.c_[p[:,:2]*(1-t),0*p[:,0]] for t in T[1:-1]]+[A((0,0,0)).reshape(1,3)];d0=p[:,2]-h(p[:,:2])
        for t,x in zip(T[1:-1],G[1:-1]):x[:,2]=h(x[:,:2])+d0*(1-t)**2
        G[-1][0,2]=h(np.zeros((1,2)))[0];X=np.concatenate(G);m=len(p);I=[]
        for a in range(len(T)-2):
            for i in range(m):j=(i+1)%m;I+=[(a*m+i,a*m+j,a*m+m+i),(a*m+j,a*m+m+j,a*m+m+i)]
        a=(len(T)-2)*m;I+=[(a+i,a+(i+1)%m,a+m) for i in range(m)];I=np.array(I);cr=np.cross(X[I[:,1]]-X[I[:,0]],X[I[:,2]]-X[I[:,0]])
        if cr[:,2].sum()<0:I=I[:,::-1]
        e=1e-3;gx=(h(X[:,:2]+A(e,0))-h(X[:,:2]-A(e,0)))/2/e;gy=(h(X[:,:2]+A(0,e))-h(X[:,:2]-A(0,e)))/2/e;Nn=unit(np.c_[-gx,-gy,np.ones(len(X))])
        AQ=np.concatenate(PP)
        for i in range(m): # am Rand die Originalnormalen
            w=(np.linalg.norm(AQ-p[i],axis=1)<2e-4)&(N[:,2]>.6)
            if w.any():Nn[i]=unit(N[w].mean(0))
        k=len(X);B.G.append(dict(v=dict(Position=X@R.T+c,BlendWeights=np.tile(A(0,0,255,0),(k,1)),BlendIndices=np.tile(A(0,0,bi,0),(k,1)),Normal=Nn@R.T,Colour0=np.full((k,4),255.),TexCoord0=np.full((k,2),.5),TexCoord1=np.zeros((k,2))),i=I,s=0,bones=B.G[0]['bones'],fill=1));B._bd=getattr(B,'_bd',[])+[(m,np.abs(p[:,:2]).max(0))]
    # Heckdeckel: Mulde samt gefalteten Waenden ausschneiden und als glatte Flaeche schliessen
    K=[];tot=0
    for g in B.G:
        if g['s']!=0:continue
        P=g['v']['Position'];m=(P[:,1]<-2.03)&(P[:,1]>-2.06)&((P[:,0]/.0655)**2+((P[:,2]-.6192)/.0345)**2<1)
        if not m.any():continue
        t=m[g['i']].all(1);K.append((g,m,t));tot+=t.sum()
    for g,m,t in K:g['i']=g['i'][~t]
    # darunter muss geschlossenes Blech liegen (Strahlen von hinten)
    T=np.concatenate([g['v']['Position'][g['i']] for g in B.G if g['s']==0]);T=T[(T[...,1].max(1)<-1.98)&(np.abs(T[...,0]).min(1)<.2)];miss=0
    for x in np.linspace(-.055,.055,12):
        for z in np.linspace(.592,.646,8):
            a,b,c=T[:,0][:,[0,2]],T[:,1][:,[0,2]],T[:,2][:,[0,2]];p=A(x,z);d=(b[:,0]-a[:,0])*(c[:,1]-a[:,1])-(b[:,1]-a[:,1])*(c[:,0]-a[:,0]);d=np.where(np.abs(d)<1e-12,1e-12,d);u=((p[0]-a[:,0])*(c[:,1]-a[:,1])-(p[1]-a[:,1])*(c[:,0]-a[:,0]))/d;v=((b[:,0]-a[:,0])*(p[1]-a[:,1])-(b[:,1]-a[:,1])*(p[0]-a[:,0]))/d;h=(u>=0)&(v>=0)&(u+v<=1);y=T[h][...,1].mean(1);miss+=not (len(y) and y.min()<-2.03)
    print('Heckoval',tot,'Dreiecke entfernt, Strahlen ohne Blech dahinter',miss,'von 96')
    B._b.clear()
_smoothbadge()
