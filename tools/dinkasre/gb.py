"""Gemeinsame Bausteine: Netz -> GTA-Geometrie (Normalen, Tangenten, UV, Folierungs-UV, Fernstufen, XML)"""
import sys,os,re,copy
ROOT=os.path.dirname(os.path.abspath(__file__));sys.path[:0]=[ROOT+'/kit',ROOT+'/../scripts']
from core import *
from mats import MATS
import meshoptimizer as mo,xml.etree.ElementTree as ET
from yftlib import load,geo
from comp import comps
MODEL='dinkasre'
W={'Position':3,'Normal':3,'Tangent':4,'BlendWeights':4,'BlendIndices':4,'Colour0':4}
_c1=load(ROOT+'/../src/car.yft.xml').getroot().findall('Drawable/ShaderGroup/Shaders/Item');_c2=load(ROOT+'/src/car.yft.xml').getroot().findall('Drawable/ShaderGroup/Shaders/Item')
TPL={}
for e in _c2+_c1:TPL.setdefault(e.findtext('Name')[5:],e)
LAY={'paint':('E029BF8E','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 TexCoord1'),'paint2':('F9FB7331','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 TexCoord1'),
 'mesh':('D963B58B','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 TexCoord1 Tangent'),'alpha':('57FD87B6','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 Tangent'),
 'glass':('7C98D207','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 TexCoord1 TexCoord2'),'light':('E515A6E7','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 TexCoord1'),
 'interior':('2A92AEE4','Position BlendWeights BlendIndices Normal Colour0 TexCoord0'),'plate':('8A7A2BEF','Position BlendWeights BlendIndices Normal Colour0 TexCoord0 TexCoord1 Tangent')}
def shader(kind,tex={},par={},src=None):
    e=copy.deepcopy(src if src is not None else TPL[LAY[kind][0]])
    for q in e.find('Parameters'):
        n=q.get('name')
        if q.get('type')=='Texture' and n in tex:
            c=q.find('Name')
            if c is None:c=ET.SubElement(q,'Name')
            c.text=tex[n]
        if n in par:
            for a,v in zip('xyzw',par[n]):q.set(a,'%g'%v)
    return e
def matshader(m):
    c=MATS[m];sh=c['sh'];sp=c.get('spec') or 'dh_spec_mid';rp={'dh_spec_hi':.85,'dh_spec_mid':.35,'dh_spec_low':.08}[sp]
    if sh=='paint':return shader(sh,dict(DiffuseSampler='vehicle_generic_smallspecmap',DiffuseSampler2=MODEL+'_sign_1',DirtSampler='vehicle_genericmud_car',SpecSampler='vehicle_generic_smallspecmap'),dict(matDiffuseColor=(2,1,1,0)))
    if sh=='paint2':return shader(sh,{},dict(matDiffuseColor=(2,2,2,0)))
    if sh=='mesh':return shader(sh,dict(DiffuseSampler=c['tex'],BumpSampler=c['nrm'] or 'blank_normal',SpecSampler=sp,DirtSampler='vehicle_genericmud_car'),dict(reflectivePower=(rp,0,0,0),matDiffuseColor=(2,5,5,0)))
    if sh=='alpha':return shader(sh,dict(DiffuseSampler=c['tex'],SpecSampler=sp),dict(reflectivePower=(rp,0,0,0),matDiffuseColor=(2,5,5,0)))
    if sh=='glass':return shader(sh,dict(DiffuseSampler=c['tex'],DirtSampler='vehicle_generic_glassdirt',SpecSampler='vehicle_generic_smallspecmap'),dict(matDiffuseColor=(1,1,1,0)))
    if sh=='light':return shader(sh,dict(DiffuseSampler=c['tex'],DirtSampler='vehicle_generic_glassdirt',SpecSampler='vehicle_generic_smallspecmap'))
class Geo:
    """v: Vertexdaten, i: Dreiecke, sh: Index in der Shaderliste"""
    def __init__(s,v,i,sh,lay):s.v={k:np.asarray(v[k],float) for k in lay};s.i=np.asarray(i,np.int64);s.sh=sh;s.lay=list(lay)
    def compact(s):
        u,inv=np.unique(s.i,return_inverse=True);s.v={k:a[u] for k,a in s.v.items()};s.i=inv.reshape(-1,3);return s
    def with_tris(s,i):g=copy.copy(s);g.v=dict(s.v);g.i=np.asarray(i,np.int64);return g.compact()
    def dedupe(s):
        N=s.v['Normal'];l=np.linalg.norm(N,axis=1);z=l<.5
        if z.any(): # Nullnormalen durch Flaechennormale ersetzen
            q=s.v['Position'][s.i];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);f/=np.maximum(np.linalg.norm(f,axis=1),1e-12)[:,None];X=np.zeros_like(N,float);[np.add.at(X,s.i[:,k],f) for k in range(3)];x=np.linalg.norm(X,axis=1);X[x<.1]=(0,0,1);X/=np.linalg.norm(X,axis=1)[:,None];s.v['Normal']=np.where(z[:,None],X,N)
        N=s.v['Normal'];s.v['Normal']=N/np.maximum(np.linalg.norm(N,axis=1),1e-9)[:,None]
        key=np.concatenate([np.round(s.v[k],{'Position':5,'Normal':2,'Tangent':1}.get(k,4)) for k in s.lay],1);_,f,inv=np.unique(key,axis=0,return_index=True,return_inverse=True)
        s.i=f[inv.ravel()][s.i];I=s.i;s.i=I[(I[:,0]!=I[:,1])&(I[:,1]!=I[:,2])&(I[:,0]!=I[:,2])];return s.compact()
    def simplify(s,ratio,err,cull=0,weld=False,uvk='TexCoord0'):
        if len(s.i)<12 and not cull:return s
        I=s.i;v=s.v
        if cull:
            n,l=comps(s.__dict__);p=v['Position'][I];lo=np.full((n,3),9e9);hi=-lo
            for a in range(3):np.minimum.at(lo,l,p[:,a]);np.maximum.at(hi,l,p[:,a])
            I=I[np.linalg.norm(hi-lo,axis=1)[l]>cull]
            if len(I)<1:return None
        g=s
        if weld:
            v={k:x.copy() for k,x in v.items()};b=v['BlendIndices'].max(1) if 'BlendIndices' in v else np.zeros(len(v['Position']))
            key=np.c_[np.round(v['Position'],4),b] if weld is True else np.c_[np.round(v['Position'],4),np.round(v[uvk],2),b]
            _,f,inv=np.unique(key,axis=0,return_index=True,return_inverse=True);inv=inv.ravel();n=np.zeros((len(f),3));np.add.at(n,inv,v['Normal']);l=np.linalg.norm(n,axis=1);ok=l>1e-3
            v['Normal'][f[ok]]=n[ok]/l[ok,None];I=f[inv][I];I=I[(I[:,0]!=I[:,1])&(I[:,1]!=I[:,2])&(I[:,0]!=I[:,2])];g=copy.copy(s);g.v=v
            if len(I)<1:return None
        p=v['Position'].astype(np.float32).copy();x=I.ravel().astype(np.uint32).copy();d=np.zeros_like(x)
        n=mo.simplify(d,x,p,target_index_count=max(3,int(len(x)*ratio)//3*3),target_error=err,options=mo.SIMPLIFY_ERROR_ABSOLUTE|mo.SIMPLIFY_PRUNE)
        return g.with_tris(d[:n].reshape(-1,3)) if n>=3 else None
    def xml(s,nb):
        P=s.v['Position'];lo,hi=P.min(0),P.max(0);rows=np.concatenate([s.v[k] for k in s.lay],1);assert len(P)<65536 and np.isfinite(rows).all(),(len(P),s.sh)
        data='\n'.join(' '.join('%.6g'%x for x in r) for r in rows);b='<BoneIDs>'+', '.join(map(str,range(nb)))+'</BoneIDs>' if nb else ''
        return (f'<Item><ShaderIndex value="{s.sh}" /><BoundingBoxMin x="{lo[0]:.7g}" y="{lo[1]:.7g}" z="{lo[2]:.7g}" w="{lo[0]:.7g}" /><BoundingBoxMax x="{hi[0]:.7g}" y="{hi[1]:.7g}" z="{hi[2]:.7g}" w="{hi[0]:.7g}" />{b}'
          '<VertexBuffer><Flags value="0" /><Layout type="GTAV1">'+''.join(f'<{k} />' for k in s.lay)+f'</Layout><Data>\n{data}\n</Data></VertexBuffer><IndexBuffer><Data>\n'+'\n'.join('%d %d %d'%tuple(t) for t in s.i)+'\n</Data></IndexBuffer></Item>')
TAGS=('DrawableModelsHigh','DrawableModelsMedium','DrawableModelsLow','DrawableModelsVeryLow')
def models(tag,geos,nb,skin=1):
    return f'<{tag}><Item><RenderMask value="255" /><Flags value="{skin}" /><HasSkin value="{skin}" /><BoneIndex value="0" /><Unknown1 value="{nb}" /><Geometries>'+''.join(x.xml(nb if skin else 0) for x in geos)+f'</Geometries></Item></{tag}>'
# ---------------------------------------------------------------- Folierungs-UV (Atlas 2048: links, rechts, oben+Front+Heck)
def side_label(P,F,smooth=5):
    t=P[F];cr=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);ar=np.linalg.norm(cr,axis=1);n=cr/np.maximum(ar,1e-12)[:,None];c=t.mean(1)
    S=np.stack([-n[:,0]*(c[:,0]<.1),n[:,0]*(c[:,0]>-.1),n[:,2]*1.02,n[:,1]*(c[:,1]>1.3),-n[:,1]*(c[:,1]<-1.4)],1);S=np.maximum(S,0)**2+1e-4*np.c_[c[:,0]<0,c[:,0]>=0,np.zeros((len(c),3))]
    if smooth and len(F)>4:
        from scipy.sparse import coo_matrix
        _,inv=np.unique(np.round(P,3),axis=0,return_inverse=True);T=inv.ravel()[F];nv=T.max()+1;M=coo_matrix((np.ones(3*len(T)),(T.ravel(),np.repeat(np.arange(len(T)),3))),shape=(nv,len(T))).tocsr();q=S*ar[:,None];a=ar.copy()
        for _ in range(smooth):
            w=M@a;v=(M@q)/np.maximum(w,1e-12)[:,None];X=v[T].mean(1);q=(S*.35+X*.65)*ar[:,None]
        S=q
    return S.argmax(1)
def livery_uv(P,F,lab):
    """je Ecke"""
    q=P[F];x,y,z=q[...,0],q[...,1],q[...,2];l=lab[:,None];k=470/2048;m=344/2048
    s=np.where(l==3,1.92+(.40-z),np.where(l==4,-2.04-(.56-z),y));top=l>=2
    u=np.where(l==0,(2.15-y)*k,np.where(l==1,(y+2.15)*k,(s+3.1)*m));v=np.where(l==0,(1.06-z)*k,np.where(l==1,640/2048+(1.06-z)*k,1280/2048+(x+1.1)*m));return np.stack([u,v],-1)
def corner_normals(P,F,ang):
    _,g=np.unique(np.round(P,5),axis=0,return_inverse=True);T=g.ravel()[F];t=P[F];fn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);L=np.linalg.norm(fn,axis=1);fu=fn/np.maximum(L,1e-15)[:,None]
    a=np.stack([(unit(t[:,(k+1)%3]-t[:,k])*unit(t[:,(k+2)%3]-t[:,k])).sum(-1) for k in range(3)],1);wa=np.arccos(np.clip(a,-1,1))
    el=np.stack([np.linalg.norm(t[:,(k+1)%3]-t[:,k],axis=1) for k in range(3)],1).max(1);good=(L/np.maximum(el,1e-12)>4.5e-4)&(L/np.maximum(el,1e-12)**2>.004)
    vn=np.zeros((T.max()+1,3));ww=wa*(np.where(good,1.,1e-3)*L)[:,None];[np.add.at(vn,T[:,k],fu*ww[:,k:k+1]) for k in range(3)];vn=unit(vn)
    # Splitterflaechen: Richtung vom (guten) Umfeld uebernehmen, geringes Gewicht
    mv=unit(vn[T].sum(1));fu=np.where((good|((ang or 0)<20))[:,None],fu,mv);wa=wa*np.where(good,1.,1e-3)[:,None]*np.sqrt(np.maximum(L,1e-16))[:,None]
    cv=T.ravel();cf=np.repeat(np.arange(len(F)),3);w=wa.ravel();o=np.argsort(cv,kind='stable');sv=cv[o];st=np.r_[0,np.flatnonzero(np.diff(sv))+1];cnt=np.diff(np.r_[st,len(sv)]);cs=np.cos(np.radians(ang));N=np.zeros((len(cv),3))
    for c in np.unique(cnt):
        idx=o[st[cnt==c][:,None]+np.arange(c)];f=fu[cf[idx]];D=np.einsum('nia,nja->nij',f,f)>=cs-1e-6;D|=np.eye(c,dtype=bool)[None];N[idx]=np.einsum('nij,nja->nia',D*w[idx][:,None,:],f)
    N=N/np.maximum(np.linalg.norm(N,axis=1),1e-12)[:,None];bad=np.linalg.norm(N,axis=1)<.5;N[bad]=fu[cf[bad]];return N.reshape(-1,3,3)
def boxuv(P,F,sc):
    n=np.abs(np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]));k=n.argmax(1);q=P[F];ax=np.array([[1,2],[0,2],[0,1]])[k];return np.take_along_axis(q,ax[:,None,:].repeat(3,1),2)/sc*A(1,-1)
def tangents(q,uv,N):
    e1,e2=q[:,1]-q[:,0],q[:,2]-q[:,0];d1,d2=uv[:,1]-uv[:,0],uv[:,2]-uv[:,0];r=d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1];r=np.where(np.abs(r)<1e-12,1e-12,r)[:,None];T=(e1*d2[:,1:]-e2*d1[:,1:])/r;Bt=(e2*d1[:,:1]-e1*d2[:,:1])/r
    T=T[:,None]-N*(N*T[:,None]).sum(-1,keepdims=True);l=np.linalg.norm(T,axis=-1,keepdims=True);alt=np.cross(N,np.where(np.abs(N[...,2:])<.9,[0,0,1.],[1.,0,0]));T=np.where(l>1e-9,T/np.maximum(l,1e-12),unit(alt));w=np.sign((np.cross(N,T)*Bt[:,None]).sum(-1));w[w==0]=1;return np.concatenate([T,w[...,None]],-1)
def mesh_geos(M,shlist,bone=0,off=(0,0,0),rot=None,lid=None):
    """Mesh (Fahrzeugkoordinaten) -> Geo je Material; shlist wird ergaenzt: [(name,xml)]"""
    D={}
    for p in M.p:
        F=p['F'];P=p['P'];t=P[F];ok=np.linalg.norm(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]),axis=1)>1e-12;uv=p['uv']
        if uv is not None and len(uv)!=len(P):uv=uv.reshape(-1,3,2)[ok]
        F=F[ok]
        if not len(F):continue
        if uv is not None and uv.ndim==2:uv=uv[F]
        c=MATS[p['mat']];N=corner_normals(P,F,p['ang'] or 1)
        if uv is None:uv=boxuv(P,F,c.get('sc') or .25)
        q=P[F];n=len(F)*3
        if c['sh']=='paint':
            (q,N,uv),lb,J=liverycut([q,N,uv]);N=unit(N);n=len(q)*3;soup=q.reshape(-1,3);uv1=livery_uv(soup,np.arange(len(soup)).reshape(-1,3),lb)
        else:uv1=uv
        D.setdefault(p['mat'],[]).append((q,N,uv,uv1,tangents(q,uv,N)))
    G=[]
    for m,L in D.items():
        q,N,uv,uv1,T=[np.concatenate([l[k] for l in L]) for k in range(5)];c=MATS[m];n=len(q)*3;q=q.reshape(-1,3)-A(*off);N=N.reshape(-1,3);T=T.reshape(-1,4).copy()
        if rot is not None:q=q@rot;N=N@rot;T[:,:3]=T[:,:3]@rot
        if c['sh'] in('mesh','alpha','interior'):o=np.floor(uv.reshape(-1,3,2).min(1));uv=(uv.reshape(-1,3,2)-o[:,None])
        a=255 if c['sh']!='light' else (c.get('lid') if lid is None else lid)
        col=np.tile([255,255,255,a],(n,1)).astype(float)
        if c['sh']=='light' and a in(1,3):col[:,3]=np.repeat(np.where(q.reshape(-1,3,3).mean(1)[:,0]+off[0]<0,a,a+1),3)
        v=dict(Position=q,BlendWeights=np.tile([0,0,255,0],(n,1)),BlendIndices=np.tile([0,0,bone,0],(n,1)),Normal=N,Colour0=col,TexCoord0=uv.reshape(-1,2),TexCoord1=uv1.reshape(-1,2),TexCoord2=uv.reshape(-1,2),Tangent=T)
        names=[x[0] for x in shlist]
        if m not in names:shlist.append((m,matshader(m)));names.append(m)
        G.append(Geo(v,np.arange(len(q)).reshape(-1,3),names.index(m),LAY[c['sh']][1].split()).dedupe())
    return G
def ntri(L):return sum(len(g.i) for g in L)
def best(g,ratio,err,cull,uvk='TexCoord0',sloppy=False):
    L=[h for h in(g.simplify(ratio,err,cull,w,uvk) for w in(False,'uv')) if h is not None]
    if not L:return None
    h=min(L,key=lambda x:len(x.i));tg=len(g.i)*ratio
    if sloppy and len(h.i)>max(tg*1.7,60):
        p=h.v['Position'].astype(np.float32).copy();x=h.i.ravel().astype(np.uint32).copy();d=np.zeros_like(x);n=mo.simplify_sloppy(d,x,p,target_index_count=int(tg)*3,target_error=float(err/max(np.ptp(p,axis=0).max(),1e-3)))
        if n>=3 and n<len(x):h=h.with_tris(d[:n].reshape(-1,3))
    return h
def cutsoup(L,d):
    """Dreieckssuppe (Liste von (n,3,k)-Feldern) an d=0 teilen; gibt Felder + Ursprungsindex"""
    d=np.where(np.abs(d)<1e-6,1e-6,d);s=d>0;c=s.sum(1);id0=np.arange(len(d));keep=(c==0)|(c==3);R=[[x[keep]] for x in L];I=[id0[keep]]
    for one in(1,2):
        m=c==one
        if not m.any():continue
        lone=(s[m] if one==1 else ~s[m]).argmax(1);o=(lone[:,None]+np.arange(3))%3;r=np.arange(m.sum())[:,None];D=d[m][r,o];t1=(D[:,0]/(D[:,0]-D[:,1]))[:,None];t2=(D[:,0]/(D[:,0]-D[:,2]))[:,None]
        for k,x in enumerate(L):
            q=x[m][r,o];a,b,e=q[:,0],q[:,1],q[:,2];p=a+(b-a)*t1;w=a+(e-a)*t2;R[k]+=[np.stack([a,p,w],1),np.stack([p,b,e],1),np.stack([p,e,w],1)]
        I+=[id0[m]]*3
    return [np.concatenate(x) for x in R],np.concatenate(I)
XB=(.665,.715);ZB=(.40,.56) # Trennlinien Seite/Front bzw. Seite/Heck (|x|) und Oben/Front bzw. Oben/Heck (z)
def liverycut(L,it=6):
    """L[0]=Ecken (n,3,3). Sauber geschnittene Felder: oben (2), Seiten (0,1), Front (3), Heck (4) -> (L,label,Ursprung)"""
    P=L[0];_,inv=np.unique(np.round(P.reshape(-1,3),3),axis=0,return_inverse=True);T=inv.reshape(-1,3);nv=T.max()+1;fn=np.cross(P[:,1]-P[:,0],P[:,2]-P[:,0]);N=np.zeros((nv,3));[np.add.at(N,T[:,k],fn) for k in range(3)];N=unit(N)
    f=N[:,2]-.95*np.abs(N[:,0]);e=np.r_[T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]];e=np.r_[e,e[:,::-1]];c=np.bincount(e[:,0],minlength=nv)
    for _ in range(it):f=.5*f+.5*np.bincount(e[:,0],f[e[:,1]],nv)/np.maximum(c,1)
    J=np.arange(len(P));L=list(L)+[f[T][...,None]]
    def go(d):
        nonlocal L,J;L,I=cutsoup(L,d);J=J[I]
    zone=lambda k:(L[0][...,1].min(1)>1.5) if k else (L[0][...,1].max(1)<-1.62)
    go(L[-1][...,0])
    for k in(1,0):
        z=zone(k);go(np.where(z[:,None],L[0][...,2]-ZB[1-k],1.))
        for sg in(-1,1):z=zone(k);go(np.where(z[:,None],sg*L[0][...,0]-XB[1-k],1.))
    c=L[0].mean(1);f=L[-1][...,0].mean(1);fr=zone(1);re=zone(0);sd=(c[:,0]>=0).astype(int);a=np.abs(c[:,0]);top=(f>0)&~(fr&(c[:,2]<ZB[0]))&~(re&(c[:,2]<ZB[1]));lab=np.where(fr&(a<XB[0]),3,np.where(re&(a<XB[1]),4,sd));return L[:-1],np.where(top,2,lab),J
def renorm(g,ang=42,smooth=0):
    """Normalen nach dem Vereinfachen aus der Flaeche neu bestimmen"""
    F=g.i;P=g.v['Position'];t=P[F];a=np.linalg.norm(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]),axis=1);F=F[a>1e-9]
    if not len(F):return g
    N=corner_normals(P,F,ang);v={k:x[F].reshape(-1,x.shape[1]) for k,x in g.v.items()};v['Normal']=N.reshape(-1,3)
    if 'Tangent' in v:T=v['Tangent'];n=v['Normal'];x=T[:,:3]-n*(n*T[:,:3]).sum(1,keepdims=True);l=np.linalg.norm(x,axis=1,keepdims=True);v['Tangent']=np.c_[np.where(l>1e-3,x/np.maximum(l,1e-9),unit(np.cross(n,A(.3,.5,.8)))),T[:,3]]
    h=Geo(v,np.arange(len(F)*3).reshape(-1,3),g.sh,g.lay).dedupe()
    for _ in range(smooth): # sanft glaetten, harte Kanten bleiben
        N=h.v['Normal'];_,w=np.unique(np.c_[np.round(h.v['Position'],5),np.round(N*4)],axis=0,return_inverse=True);w=w.ravel();m=w.max()+1;M0=np.zeros((m,3));np.add.at(M0,w,N);M0=unit(M0);T=w[h.i];S=M0.copy()
        for a,b in((0,1),(1,2),(2,0),(1,0),(2,1),(0,2)):d=(M0[T[:,a]]*M0[T[:,b]]).sum(1);np.add.at(S,T[:,a],M0[T[:,b]]*np.where(d>.82,.8,0)[:,None])
        h.v['Normal']=unit(S)[w]
    return h
