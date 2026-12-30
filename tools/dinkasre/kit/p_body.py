from parts import part
from fit import *
from p_bump import sdpoly,capto,opening,outward
# ================================================================ Kotfluegelverbreiterungen
def archbase(cy,r,th,s=2.):
    H,N=B.ray(np.c_[np.full(len(th),-1.4),cy+r*np.cos(th),.05+r*np.sin(th)],(1,0,0),'paint');x=H[:,0];x=np.where(x>-.72,np.nan,x)
    if np.isnan(x).all():return x
    return g1(fillnan(x[:,None])[:,0],s)
def arch(M,mat,cy,w=.08,out=.045,rin=.366,a0=-15,a1=195,n=75,shape=1.0,edge=.004,lipd=.014,bolts=0,wend=.7,oend=.55,flat=0.,bmat='steel',bump=None,front=True):
    """Verbreiterung links. a in Grad: 0=vorn, 90=oben, 180=hinten"""
    a=np.linspace(a0,a1,n);th=np.radians(a);e=np.minimum(smooth(a0,a0+42,a),smooth(a1,a1-42,a));W=w*(wend+(1-wend)*e);O=out*(oend+(1-oend)*e)
    if bump is not None:O=O*bump(a)
    v=np.linspace(0,1,12);R=[];nb=[]
    for k in v:
        r=rin+W*(1-k);rr=np.maximum(r,.378);x=np.array([archbase(cy,q,th)[i] for i,q in enumerate(rr)]) if False else None;R.append(r)
    rg=np.linspace(.378,rin+w+.02,9);X=np.stack([archbase(cy,q,th) for q in rg],1);X=g1(fillnan(X),1.)
    bx=lambda r:np.array([np.interp(r[i],rg,X[i]) for i in range(n)])
    prof=lambda k:(k**shape*(1-flat)+flat*np.minimum(1,k*3.2))
    L=[]
    r=rin+W;L.append((r+.0005,bx(r)+.004));L.append((r,bx(r)-edge))
    for k in v[1:]:r=rin+W*(1-k);L.append((r,bx(np.maximum(r,.378))-edge-O*prof(k)))
    xo=L[-1][1];r=rin
    L+= [(r-.003+0*a,xo+.003),(r-.004+0*a,xo+.007),(r+.0+0*a,xo+lipd),(r+.006+0*a,xo+lipd+.004),(r+.006+0*a,bx(np.full(n,.378))+.02)]
    P=np.stack([np.stack([x,cy+r*np.cos(th),.05+r*np.sin(th)],-1) for r,x in L],1);p,f=grid(P)
    q=P[n//2,6];i=(n//2)*P.shape[1]+6;m=(f==i).any(1);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])[m].sum(0);f=f if nn[0]<0 else f[:,::-1];M.add(mat,p,f)
    for j,d in((0,(0,.3,-1)),(-1,(0,-.3,-1))):capto(M,mat,P[j],d)
    N=gridn(P);N=np.where((N[...,:1]>0),-N,N)
    if bolts:
        for i in np.linspace(3,n-4,bolts).round().astype(int):
            pt=lerp(P[i,2],P[i,3],.55);bolt(M,pt,N[i,2],.0058,bmat)
    return P,N
F_,R_=1.211,-1.322
def fl(M,style,cy):
    fr=cy>0
    if style=='lip_c':arch(M,'carbon',cy,.026,.012,edge=.003,lipd=.012)
    if style=='lip_p':arch(M,'paint',cy,.03,.016,edge=.002,lipd=.012)
    if style=='oem':arch(M,'paint',cy,.10,.034,shape=1.7,edge=.0015)
    if style=='bolt':arch(M,'paint',cy,.082,.050,shape=.75,edge=.005,bolts=11)
    if style=='bolt_c':arch(M,'carbon',cy,.082,.050,shape=.75,edge=.005,bolts=11)
    if style=='rally':arch(M,'plastic',cy,.075,.052,flat=.9,edge=.008,bolts=9,bmat='black',wend=.9,oend=.8)
    if style=='xl':
        P,N=arch(M,'paint',cy,.115,.078,shape=.85,edge=.006,bolts=13,wend=.62,oend=.6)
        # Entlueftung hinter dem Rad + Carbonkante
        i0=(58,63,68) if fr else (52,57,62)
        for i in i0:
            a=P[i,3]+N[i,3]*.001;b=P[i,8]+N[i,8]*.001;pa=np.array([lerp(P[i,3],P[i,8],t) for t in np.linspace(0,1,6)]);k=np.array([P[i,j]+N[i,j]*.0006 for j in range(3,10)]);sweep(M,'black',k,rrect(.018,.0025,.001,1),N[i,5])
    if style=='kaido':arch(M,'paint',cy,.095,.085,shape=1.25,edge=.002,wend=.45,oend=.2,rin=.362)
FL=[('lip_c','Radlaufleisten Carbon',0),('lip_p','Radlaufleisten lackiert',0),('oem','Verbreiterung OEM+ glatt',.012),('bolt','Verbreiterung verschraubt lackiert',.028),('bolt_c','Verbreiterung verschraubt Carbon',.028),('rally','Rallye-Verbreiterung Kunststoff',.028),('kaido','Kaido-Verbreiterung',.045),('xl','Widebody XL verschraubt',.05)]
for s,l,wo in FL:
    def f(s=s):M=Mesh();fl(M,s,F_);return M.mirror()
    part('WING_L','ff_'+s,l,woff=(wo,0))(f)
    def f(s=s):M=Mesh();fl(M,s,R_);return M.mirror()
    part('WING_R','fr_'+s,l,woff=(0,wo))(f)
def flouv(M,mat='black'):
    """Lamellen oben im Kotfluegel"""
    for k in range(6):
        y=1.33-k*.045;xs=np.linspace(-.80,-.685,12);P=[]
        for dy,dz in((.020,.0006),(.008,.0075),(-.004,.012),(-.010,.0095),(-.012,.0005)):z=topz(xs,np.full(12,y+dy));P.append(np.c_[xs,np.full(12,y+dy),g1(z,1.5)+dz*np.sin(np.linspace(.35,np.pi-.35,12))])
        P=np.stack(P,1);p,f=grid(P);M.add(mat if mat!='black' else 'paint',p,outward(p,f,P.mean((0,1))-A(0,0,.05)))
        z=topz(xs,np.full(12,y-.014));q=np.stack([np.c_[xs,np.full(12,y-.0095),g1(z,1.5)+.001+.0085*np.sin(np.linspace(.35,np.pi-.35,12))],np.c_[xs,np.full(12,y-.0098),g1(z,1.5)+.0004]],1);p,f=grid(q);nn=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);M.add('black',p,f if nn[1]<0 else f[:,::-1])
def bl():M=Mesh();fl(M,'bolt',F_);flouv(M);return M.mirror()
part('WING_L','ff_louv','Verschraubt + Kotflügel-Lamellen',woff=(.028,0))(bl)
@part('WING_L','ff_louv0','Kotflügel-Lamellen')
def _():M=Mesh();flouv(M);return M.mirror()
# ================================================================ Hauben
_h={}
def hskin():
    if 1 not in _h:
        P,F=B.part(['bonnet'],[0]);P,F=weld(P,F,1e-5);_h[1]=subdiv(P,F,.016)
    P,F=_h[1];return P.copy(),F.copy()
def hz(x,y):
    z=topz(x,y,'hood');return z
def hoodvent(M,P,F,V,nsl=4,mir=True,depth=.035,slmat='plastic',base='black',ang_=-32,rim=.0035,rimmat='gloss'):
    """Oeffnung in der Haube mit schraegen Lamellen; V Polygon (x,y)"""
    V=np.asarray(V,float);X=np.abs(P[:,0]) if mir else P[:,0];d=sdpoly(np.c_[X,P[:,1]],V);n0=vnorm(P,F);d=np.where((P[:,2]>.40)&(n0[:,2]>.2),d,.5);P,F,E=cut(P,F,d);n=vnorm(P,F);a=P[E];nn=n[E]
    c=A(*V.mean(0));inn=np.stack([(np.sign(a[...,0]) if mir else 1)*c[0]-a[...,0],c[1]-a[...,1],0*a[...,0]],-1);inn=unit(inn);b=a+unit(nn+inn*.6)*rim;c2=a+inn*rim*1.6;q=c2-A(0,0,depth)
    for s,e,mt in((a,b,rimmat),(b,c2,rimmat),(c2,q,'black')):
        k=len(s);p=np.concatenate([s[:,0],s[:,1],e[:,1],e[:,0]]);i=np.arange(k);f=np.r_[np.c_[i,i+k,i+2*k],np.c_[i,i+2*k,i+3*k]];w=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);t=(inn if mt=='black' else (nn+(-inn if s is a else inn)*.8)).mean(1);sg=np.r_[(w[:k]*t).sum(1)<0]*1>0;f[:k][sg]=f[:k][sg][:,::-1];f[k:][sg]=f[k:][sg][:,::-1];p,f=weld(p,f,2e-5);M.add(mt,p,f,None,50)
    for s in((-1,1) if mir else (1,)):
        x0,x1=V[:,0].min(),V[:,0].max();y0,y1=V[:,1].min(),V[:,1].max();gx,gy=np.meshgrid(np.linspace(x0-.01,x1+.01,16),np.linspace(y0-.01,y1+.01,16),indexing='ij');z=hz(gx*s,gy);z=fillnan(fillnan(z,0),1)-depth*.96;Q=np.stack([gx*s,gy,z],-1);p,f=grid(Q);w=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);f=f if w[2]>0 else f[:,::-1];dd=sdpoly(np.c_[p[:,0]*s,p[:,1]],V)-.006;p,f,_e=cut(p,f,dd,-1);p,f=compact(p,f);M.add(base,p,f)
        for y in np.linspace(y0,y1,nsl+2)[1:-1]:
            x=np.linspace(x0,x1,60);ok=sdpoly(np.c_[x,np.full(60,y)],V)<-.001
            if ok.sum()<4:continue
            xs=np.linspace(x[ok][0],x[ok][-1],14);z=fillnan(hz(xs*s,np.full(14,y))[:,None])[:,0];t=np.radians(ang_);up=A(0,math.sin(t),math.cos(t));sweep(M,slmat,np.c_[xs*s,np.full(14,y),z-.012],rrect((y1-y0)/(nsl+1)*1.05,.003,.0012,2),up if abs(ang_)>0 else (0,0,1))
    return P,F
def hood(mat='paint',vents=(),disp=None,extra=None,pins=False,emat=None):
    M=Mesh();P,F=hskin()
    if disp is not None:
        n=vnorm(P,F);up=smooth(.1,.5,n[:,2]);P=P.copy();P[:,2]+=disp(P[:,0],P[:,1])*up
        global _dz;_dz=disp
    for V,k in vents:P,F=hoodvent(M,P,F,V,**k)
    P,F=compact(P,F);M.add(mat,P,F,None,45)
    p,f=B.part(['bonnet'],[7]);M.add('plastic',p,f)
    if extra:extra(M)
    if pins:
        for s in(-1,1):
            for x,y in((.46,1.60),) if pins==1 else ((.46,1.60),(.56,.90)):hoodpin(M,s*x,y,disp)
    return M
def hoodpin(M,x,y,disp=None):
    z=hz(A(x),A(y))[0]+(disp(A(x),A(y))[0] if disp is not None else 0);H,N=B.ray(A((x,y,1.6)),A(0,0,-1),'hood');n=N[0];p=A(x,y,z)
    lathe(M,'alu',[(.0001,.0028),(.019,.0026),(.021,.0014),(.0215,-.001)],p,n,28);lathe(M,'steel',[(.0001,.017),(.004,.0165),(.0055,.015),(.0055,.002)],p,n,16);tube(M,'steel',[p+n*.0115+A(-.013,.0,0),p+n*.0115+A(.017,.0,0)],.0014,8)
    a=np.linspace(0,1.6*np.pi,18);tube(M,'steel',np.c_[p[0]+.017+.006*np.sin(a),p[1]+.006-.006*np.cos(a),np.full(18,p[2]+n[2]*.0115)],.0012,6)
HD=['bonnet']
hp=lambda *a,**k:part('BONNET',*a,HD,bone='bonnet',**k)
hp('ho_c','Haube Carbon')(lambda:hood('carbon'))
hp('ho_c_pin','Haube Carbon mit Haubenhaltern')(lambda:hood('carbon',pins=2))
V1=poly([(.16,1.02),(.40,.98),(.36,1.24),(.20,1.27)],.03,6)
hp('ho_v_p','Belüftete Haube lackiert')(lambda:hood('paint',[(V1,dict(nsl=4))]))
hp('ho_v_c','Belüftete Haube Carbon')(lambda:hood('carbon',[(V1,dict(nsl=4))],pins=1))
V2=poly([(-.24,1.30),(.24,1.30),(.30,1.13),(-.30,1.13)],.03,6)
hp('ho_ext_c','GT-Haube mit Kühlerauslass Carbon')(lambda:hood('carbon',[(V2,dict(nsl=3,mir=False,ang_=-50)),(poly([(.38,1.20),(.51,1.14),(.50,.93),(.40,.93)],.025,5),dict(nsl=5))],pins=2))
hp('ho_ext_p','GT-Haube mit Kühlerauslass lackiert')(lambda:hood('paint',[(V2,dict(nsl=3,mir=False,slmat='carbon',ang_=-50)),(poly([(.38,1.20),(.51,1.14),(.50,.93),(.40,.93)],.025,5),dict(nsl=5,slmat='carbon'))],pins=2))
def dsc(x,y): # Powerdome
    k=np.abs(x);return .032*smooth(.27,.17,k)*smooth(.72,.98,y)*smooth(1.72,1.35,y)
hp('ho_dome','Powerdome-Haube lackiert')(lambda:hood('paint',disp=dsc))
def cowl(x,y):
    k=np.abs(x);w=.24+.05*smooth(1.6,.8,y);return .062*smooth(w,w-.045,k)*smooth(1.62,.86,y)**.8*(y>.7)
def cowle(M):pass
hp('ho_cowl','Cowl-Haube lackiert')(lambda:hood('paint',disp=cowl))
def scoop(M,mat='paint',w=.25,h=.062,y0=1.13,y1=.76):
    nx=41;x=np.linspace(-w,w,nx);t=np.linspace(0,1,26);P=[];k=np.abs(x)/w;s=(1-smooth(.80,1.0,k))
    for q in t:
        y=lerp(y0,y1,q);z=hz(x*(1-.12*q),np.full(nx,y));z=fillnan(z[:,None])[:,0];P.append(np.c_[x*(1-.12*q),np.full(nx,y+(.02*k**2)*(1-q)),g1(z,2)+h*s*(1-q**2.2)*(1-.12*k**2)+.0008])
    P=np.stack(P,1);p,f=grid(P);M.add(mat,p,outward(p,f,P.mean((0,1))-A(0,0,.2)))
    F0=P[:,0];lo=F0.copy();z=g1(fillnan(hz(x,np.full(nx,y0+.0))[:,None])[:,0],2);lo[:,2]=z;ed=6
    rim=np.stack([F0,F0+A(0,.006,-.003)*1,F0+A(0,.005,-.010),F0+A(0,-.05,-.012)],1);rim[...,2]=np.maximum(rim[...,2],lo[:,2:]+.0002);p,f=grid(rim);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]).sum(0);M.add(mat,p,f if nn[1]>0 else f[:,::-1])
    bk=np.stack([np.c_[F0[:,0],np.full(nx,y0-.045),np.maximum(F0[:,2]-.010,lo[:,2])],np.c_[lo[:,0],np.full(nx,y0-.045),lo[:,2]]],1);p,f=grid(bk);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]).sum(0);M.add('mesh',p,f if nn[1]>0 else f[:,::-1]);p2=p-A(0,.01,0);M.add('black',p2,f if nn[1]>0 else f[:,::-1])
    fl_=np.stack([lo+A(0,.004,.0005),np.c_[lo[:,0],np.full(nx,y0-.046),lo[:,2]+.0008]],1);p,f=grid(fl_);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]).sum(0);M.add('black',p,f if nn[2]>0 else f[:,::-1])
    box(M,mat,(0,y0-.02,float(lo[nx//2,2])+h*.42),(.006,.03,h*.80),.002)
hp('ho_scoop','Rallye-Haube mit Hutze')(lambda:hood('paint',extra=lambda M:scoop(M)))
hp('ho_scoop_c','Carbon-Haube mit Hutze')(lambda:hood('carbon',extra=lambda M:scoop(M,'carbon'),pins=1))
def louv(M,mat):
    for s in(-1,1):
        for k in range(9):
            y=1.38-k*.055;xs=s*np.linspace(.17,.42,14);b=np.sin(np.linspace(.3,np.pi-.3,14));P=[]
            for dy,dz in((.024,.0004),(.010,.0065),(-.003,.0125),(-.010,.0105)):P.append(np.c_[xs,np.full(14,y+dy),g1(hz(xs,np.full(14,y+dy)),1)+dz*b+.0004])
            P=np.stack(P,1);p,f=grid(P);M.add(mat,p,outward(p,f,P.mean((0,1))-A(0,0,.05)));z=g1(hz(xs,np.full(14,y-.0105)),1);q=np.stack([P[:,-1]+A(0,.0004,-.001*0),np.c_[xs,np.full(14,y-.0100),z+.0003]],1);p,f=grid(q);nn=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);M.add('black',p,f if nn[1]<0 else f[:,::-1])
hp('ho_louv','Hot-Rod-Haube mit Kiemen')(lambda:hood('paint',extra=lambda M:louv(M,'paint'),pins=1))
VN=poly([(.235,1.34),(.265,1.34),(.315,1.13),(.325,1.10),(.175,1.10),(.185,1.13)],.012,4)
hp('ho_naca','Haube mit NACA-Einlässen Carbon')(lambda:hood('carbon',[(VN,dict(nsl=0,depth=.028,rimmat='carbon'))],pins=2))
hp('ho_ta','Time-Attack-Haube Carbon')(lambda:hood('carbon',[(poly([(-.36,1.44),(.36,1.44),(.42,1.20),(-.42,1.20)],.035,6),dict(nsl=5,mir=False,ang_=-52,slmat='carbon',depth=.05)),(poly([(.20,1.06),(.42,1.04),(.40,.86),(.24,.86)],.025,5),dict(nsl=5))],pins=2))
