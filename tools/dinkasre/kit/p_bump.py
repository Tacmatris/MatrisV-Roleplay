from parts import part
from fit import *
def sdpoly(p,V):
    """Abstand zu Polygon V, innen negativ"""
    p=np.asarray(p,float);V=np.asarray(V,float);d=np.full(len(p),9e9);s=np.ones(len(p));j=len(V)-1
    for i in range(len(V)):
        e=V[j]-V[i];w=p-V[i];b=w-e*np.clip((w@e)/(e@e),0,1)[:,None];d=np.minimum(d,(b*b).sum(1));c=np.stack([p[:,1]>=V[i,1],p[:,1]<V[j,1],e[0]*w[:,1]>e[1]*w[:,0]]);s=np.where(c.all(0)|(~c).all(0),-s,s);j=i
    return s*np.sqrt(d)
def capto(M,mat,P,dr):
    q,f=cap(np.asarray(P,float));n=np.cross(q[f[:,1]]-q[f[:,0]],q[f[:,2]]-q[f[:,0]]).sum(0);M.add(mat,q,f if n@np.asarray(dr,float)>0 else f[:,::-1])
def outward(P,f,c):
    n=np.cross(P[f[:,1]]-P[f[:,0]],P[f[:,2]]-P[f[:,0]]);return f if ((P[f].mean(1)-c)*n).sum()>0 else f[:,::-1]
def loft(M,mat,front,rows,n=81,amax=60,key='paint',endmul=0.,endrise=0.,lift=None):
    """Lippe: rows=(Versatz,z,Bezugshoehe)"""
    s=np.linspace(-1,1,n);e=smooth(.55,1,np.abs(s));R=[]
    for d,z,rz in rows:
        C=offs(polar(front,rz,n,amax,key),d*(1+endmul*e*(d>0)),front);zz=z+endrise*e*(z<-.06)+(0 if lift is None else lift(s)*(z<-.06));R.append(np.c_[C,np.broadcast_to(zz,n)])
    P=np.stack(R,1);p,f=grid(P);c=P.mean((0,1))+A(0,-.35 if front else .35,.03);M.add(mat,p,outward(p,f,c))
    capto(M,mat,P[0],(-.3,-1 if front else 1,0));capto(M,mat,P[-1],(.3,-1 if front else 1,0));return P
def rods(M,front,xs,z0,off,mat='alu',tz=.13):
    """Haltestangen von der Lippe zur Stossstange"""
    for x in xs:
        O=np.array([[x,3 if front else -3,tz]],float);D=A(0,-1 if front else 1,0);H,N=B.ray(O,D,'all');a=H[0]+N[0]*.004;C=polar(front,-.055 if front else .1);y=np.interp(x,C[:,0],C[:,1]);b=A(x*1.02,y+(off if front else -off),z0)
        tube(M,mat,[a,b],.0036,10)
        for q,n in((a,N[0]),(b,A(0,0,1))):lathe(M,'steel',[(.0001,.012),(.006,.011),(.0085,.006),(.0085,-.002)],q-n*.002,n,14)
        m=(a+b)/2;d=unit(b-a);tube(M,'red' if mat=='alu' else mat,[m-d*.014,m+d*.014],.0056,6)
def splitter(M,mat,d=.07,side=.03,z=-.100,back=.30,th=.008,n=81,fence=True,cut=0.):
    s=np.linspace(-1,1,n);C=offs(polar(True,-.055,n),d+side*smooth(.5,1,np.abs(s))-cut*np.exp(-(s/.25)**2));k=np.r_[C,[(C[-1,0]-.005,C[-1,1]-.04)],[(.55,1.45),(-.55,1.45)],[(C[0,0]+.005,C[0,1]-.04)]];extr(M,mat,k,th,(0,0,z),XY,.0025)
    if fence:
        for sg in(-1,1):
            c=C[-1] if sg>0 else C[0];pts=poly([(c[1]-.035,z),(c[1]+.10,z),(c[1]+.075,z+.045),(c[1]-.035,z+.075)],.012);extr(M,mat,pts,.005,(c[0]-sg*.004,0,0),YZ,.001)
    return C
def pp(front,th,z,key='paint',sm=1.):
    """Punkte + Normalen auf der Haut bei Winkel th (Grad) und Hoehe z"""
    th=np.radians(th);c=A(0,1.1,0) if front else A(0,-1.2,0);d=np.c_[np.sin(th),np.cos(th)*(1 if front else -1),0*th];O=c+d*1.7;O[:,2]=z;H,N=B.ray(O,-d,key,1.5);H=fillnan(H);N=unit(fillnan(N));return g1(H,sm),unit(g1(N,sm*2))
def canard(M,mat,sg,th0,th1,z0,z1,w,curl=.018,n=26,fl=True,front=True):
    t=np.linspace(0,1,n);I,N=pp(front,sg*lerp(th0,th1,t),lerp(z0,z1,t));N2=unit(N*A(1,1,0));wd=w*(np.sin(np.pi*np.clip(t*.62+.02,0,1))**.8);v=np.linspace(0,1,9);P=np.zeros((n,9,3))
    for j,q in enumerate(v):P[:,j]=I-N2*.004+N2*(wd*q)[:,None]+A(0,0,1)*(curl*q**2.6*(.3+.7*t))[:,None]
    N3=gridn(P);N3=np.where(N3[...,2:]<0,-N3,N3);shell(M,mat,P,.0042,N3,ang=50)
    for k in range(len(M.p)-6,len(M.p)):pass
    if fl:
        Q=np.stack([I+N*.0016+A(0,0,-.013),I+N*.0022,I+N*.0016+A(0,0,.0)],1);p,f=grid(Q);nn=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);M.add(mat,p,f if nn@N[0]>0 else f[:,::-1])
        for i in(3,n//2,n-4):bolt(M,I[i]+N[i]*.002+A(0,0,-.008),N[i],.003,'steel',False)
def fixwind(M,k0=0):
    """Schalenflaechen nach aussen drehen (Volumenvorzeichen je Teil)"""
    return M
# ---------------------------------------------------------------- Frontlippen (Serienstossstange bleibt)
LIP=[(.0008,-.030,-.05),(.010,-.045,-.05),(.017,-.066,-.055),(.040,-.090,-.055),(.045,-.096,-.055),(.041,-.102,-.055),(.02,-.103,-.055),(-.10,-.103,-.055)]
def lip(mat,**k):
    M=Mesh();loft(M,mat,True,LIP,endmul=.35,**k);return M
for n,l,m in(('bf_lip_p','Frontlippe lackiert','paint'),('bf_lip_c','Frontlippe Carbon','carbon'),('bf_lip_g','Frontlippe Schwarz glänzend','gloss')):part('BUMPER_F',n,l)(lambda m=m:lip(m))
@part('BUMPER_F','bf_lip3','Frontlippe dreiteilig Carbon')
def _():
    M=lip('carbon',endrise=.012);n=81;s=np.linspace(-1,1,n)
    for sg in(-1,1): # seitliche Aufsaetze
        C=offs(polar(True,-.055,n),.05+.03*smooth(.4,1,np.abs(s)));i=np.where((s*sg>.42))[0];c=C[i] if sg>0 else C[i][::-1];t=np.linspace(0,1,len(c));lo=np.c_[c,np.full(len(c),-.105)];hi=np.c_[c+unit(np.c_[c[:,0]*0+sg*.6,np.full(len(c),.8)])*.012*t[:,None],-.100+.062*smooth(0,.75,t)];P=np.stack([lo,lerp(lo,hi,.35),lerp(lo,hi,.7),hi],1);N=gridn(P);o=A(sg,.7,0);N=np.where((N@o)[...,None]<0,-N,N);shell(M,'carbon',P,.006,N)
    return M
@part('BUMPER_F','bf_split','Splitter Carbon mit Stangen')
def _():M=Mesh();splitter(M,'carbon');rods(M,True,(-.36,.36),-.095,.045);return M
@part('BUMPER_F','bf_split_can','Splitter + Canards Carbon')
def _():
    M=Mesh();splitter(M,'carbon');rods(M,True,(-.36,.36),-.095,.045)
    for s in(-1,1):canard(M,'carbon',s,33,57,.185,.245,.085);canard(M,'carbon',s,38,58,-.035,.0,.06)
    return M
@part('BUMPER_F','bf_can','Canards Carbon')
def _():
    M=Mesh()
    for s in(-1,1):canard(M,'carbon',s,33,57,.185,.245,.08);canard(M,'carbon',s,38,58,-.035,.0,.055)
    return M
# ---------------------------------------------------------------- Komplette Frontstossstangen
_b={}
def skin(front):
    if front not in _b:
        P,F=B.part(['bumper_f' if front else 'bumper_r'],[0]);n=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]);P,F=subdiv(P,F,.02);_b[front]=(P,F)
    P,F=_b[front];return P.copy(),F.copy()
def guts(bone,sh=(1,7,9)):
    """uebrige Serienteile an der Stossstange (ohne eigene misc-Knochen)"""
    T=groups.tags();o=[]
    for g,t in zip(B.G,T):
        if g['s'] not in sh:continue
        v=g['v'];bi=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int)[g['i'][:,0]];m=(bi==B.B.index(bone))&(t=='')
        if m.any():o.append(compact(v['Position'],g['i'][m]))
    return o
def opening(M,P,F,poly_,front=True,depth=.035,rimmat='gloss',ins='honey',insd=.045,key=None,rim=True,zmin=-9,shrink=.0):
    """Oeffnung (x>0-Polygon in x,z; gespiegelt) ausschneiden, Rahmen einziehen, Gitter dahinter"""
    V=np.asarray(poly_,float);sg=1 if front else -1
    def fld(P):
        d=sdpoly(np.c_[np.abs(P[:,0]),P[:,2]],V);return np.where(P[:,1]*sg>(1.5 if front else 1.5),d,.5)
    P2,F2,E=cut(P,F,fld(P));vn=vnorm(P2,F2)
    if len(E) and rim:
        c=A(V[:,0].mean(),0,V[:,1].mean())
        a=P2[E];nn=vn[E];inn=np.stack([np.sign(a[...,0])*c[0]-a[...,0],0*a[...,0],c[2]-a[...,2]],-1);inn=unit(inn);d1=unit(-nn*.25+A(0,-sg,0)+inn*.25)
        b=a+unit(-nn+inn*.6)*.004;q=b+d1*depth
        for s,e,mt in((a,b,None),(b,q,rimmat)):
            n=len(s);p=np.concatenate([s[:,0],s[:,1],e[:,1],e[:,0]]);i=np.arange(n);f=np.r_[np.c_[i,i+n,i+2*n],np.c_[i,i+2*n,i+3*n]];w=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);tgt=inn.mean(1);sgn=(w[:n]*(tgt+A(0,sg*.3,0))).sum(1)<0;f[:n][sgn]=f[:n][sgn][:,::-1];f[n:][sgn]=f[n:][sgn][:,::-1];p,f=weld(p,f,2e-5);M.add(mt or 'paint',p,f,None,60)
    if ins:
        x0,x1=V[:,0].min()-.02,V[:,0].max()+.02;z0,z1=V[:,1].min()-.02,V[:,1].max()+.02
        for s in(-1,1):
            X,Z=np.meshgrid(np.linspace(x0,x1,34),np.linspace(z0,z1,26),indexing='ij');O=np.stack([X*s,np.full(X.shape,sg*3.),Z],-1);H,_=B.ray(O,A(0,-sg,0),key or ('bf' if front else 'brp'));Y=H[...,1];Y=np.where(np.abs(Y)<1.45,np.nan,Y)
            m=np.isfinite(Y);
            if m.sum()<10:continue
            from scipy.interpolate import RBFInterpolator
            pts=np.c_[X[m],Z[m]];sel=np.linspace(0,len(pts)-1,min(len(pts),160)).astype(int);Yf=RBFInterpolator(pts[sel],Y[m][sel],smoothing=1e-4,kernel='thin_plate_spline')(np.c_[X.ravel(),Z.ravel()]).reshape(X.shape)
            Q=np.stack([X*s,Yf-sg*insd,Z],-1);p,f=grid(Q);w=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);f=f if w[1]*sg>0 else f[:,::-1];d=sdpoly(np.c_[np.abs(p[:,0]),p[:,2]],V)-.008;p2,f2,_e=cut(p,f,d,-1);p2,f2=compact(p2,f2);M.add(ins,p2,f2)
            p3=p2-A(0,sg*.05,0);M.add('black',p3,f2)
    return P2,F2
def finishskin(M,P,F,mat='paint'):
    P,F=compact(P,F);M.add(mat,P,F,None,45);return M
def chin(P,out=.03,down=.0,side=0.,front=True):
    c=A(0,1.1) if front else A(0,-1.2);r=unit(P[:,:2]-c);w=smooth(.06,-.09,P[:,2])[:,None] if front else smooth(.12,-.05,P[:,2])[:,None];P=P.copy();P[:,:2]+=r*w*out;P[:,2]-=down*w[:,0]
    if side:
        yc=1.58 if front else -1.70;k=smooth(.34,.0,np.abs(P[:,1]-yc))*smooth(.5,.8,np.abs(P[:,0]));P[:,0]+=np.sign(P[:,0])*side*k
    return P
HB=['bumper_f','misc_o','misc_a']
def base_f():
    M=Mesh()
    for p,f in guts('bumper_f'):M.add('plastic',p,f)
    return M
INT_A=poly([(.535,-.017),(.80,-.019),(.838,.06),(.835,.165),(.79,.21),(.66,.195),(.555,.11)],.022,5)
INT_B=poly([(.535,-.017),(.80,-.019),(.840,.05),(.842,.19),(.80,.248),(.70,.238),(.60,.18),(.545,.08)],.022,5)
def slats(M,mat,V,n,front=True,w=.016,th=.006,back=.012):
    """waagerechte Lamellen, der Haut folgend"""
    V=np.asarray(V,float);z=np.linspace(V[:,1].min(),V[:,1].max(),n+2)[1:-1]
    for zz in z:
        x=np.linspace(V[:,0].min(),V[:,0].max(),60);ok=sdpoly(np.c_[x,np.full(60,zz)],V)<-.006
        if ok.sum()<6:continue
        xs=np.linspace(x[ok][0],x[ok][-1],22)
        for s in(-1,1):
            H,N=B.ray(np.c_[xs*s,np.full(22,3. if front else -3.),np.full(22,zz)],A(0,-1 if front else 1,0),'bf' if front else 'brp');y=H[:,1];y=np.where(np.abs(y)<1.45,np.nan,y)
            C=polar(front,zz);yy=np.interp(xs,C[:,0],C[:,1]);y=np.where(np.isfinite(y),y,np.nan);k=np.isfinite(y)
            if k.sum()>3:cf=np.polyfit(xs[k],y[k],2);y=np.polyval(cf,xs)
            else:y=yy
            sweep(M,mat,np.c_[xs*s,y-(back if front else -back),np.full(22,zz)],rrect(w,th,.002,2),(0,0,1))
def bumper(polyg,mats=('gloss','honey'),ch=(.02,.0,.0),extra=None,lipm=None,depth=.035,skinmat='paint',polys=()):
    M=base_f();P,F=skin(True);P=P;P,F=opening(M,P,F,polyg,True,depth,mats[0],mats[1])
    for q in polys:P,F=opening(M,P,F,q,True,depth,mats[0],mats[1])
    finishskin(M,P,F,skinmat)
    if extra:extra(M)
    if any(ch):
        for x in M.p:x['P']=chin(x['P'],*ch)
    if lipm:lipm(M)
    return M
def lipc(M,mat='carbon',out=.02,**k):
    R=[(.0022+out*.68,-.027,-.03)]+[(a+out*.93,b,c) for a,b,c in LIP[1:-1]]+[LIP[-1]];loft(M,mat,True,R,endmul=.35,**k)
part('BUMPER_F','bf_street','Street-Stoßstange',HB)(lambda:bumper(INT_A,lipm=lambda M:lipc(M,'gloss')))
part('BUMPER_F','bf_fins','Sport-Stoßstange mit Lamellen',HB)(lambda:bumper(INT_A,extra=lambda M:slats(M,'paint',INT_A,3),lipm=lambda M:lipc(M,'paint')))
def drl(M):
    for s in(-1,1):
        I,N=pp(True,s*np.linspace(41,49,16),np.linspace(.175,-.0,16));sweep(M,'lwhite',I+N*(-.012)+A(s*.0,0,0),rrect(.012,.008,.003,3),(0,1,.2));sweep(M,'gloss',I+N*(-.017),rrect(.026,.012,.004,3),(0,1,.2))
part('BUMPER_F','bf_led','LED-Stoßstange mit Tagfahrlicht',HB)(lambda:bumper(INT_A,extra=drl,lipm=lambda M:lipc(M)))
def towhook(M,x,front=True,z=.21,mat='red'):
    H,N=B.ray(A((x,3 if front else -3,z)),A(0,-1 if front else 1,0),'all');y=H[0,1];sg=1 if front else -1;tube(M,'steel',[(x,y-.03*sg,z),(x,y+.045*sg,z)],.006,12);a=np.linspace(0,2*np.pi,28,endpoint=False);p=np.c_[np.full(28,x),y+sg*(.075+.030*np.cos(a)),z+.030*np.sin(a)];sweep(M,mat,p,rrect(.010,.012,.003,2),(1,0,0),True)
def race(M):
    n=81;s=np.linspace(-1,1,n);splitter(M,'carbon',.10,.04);rods(M,True,(-.40,-.2,.2,.40),-.095,.075)
    for q in(-1,1):canard(M,'carbon',q,32,57,.215,.285,.095,.022)
    towhook(M,.36)
part('BUMPER_F','bf_race','Race-Stoßstange mit Splitter',HB)(lambda:bumper(INT_B,mats=('carbon','mesh'),lipm=race))
def ta(M):
    splitter(M,'carbon',.15,.06,back=.4);rods(M,True,(-.42,-.22,.22,.42),-.095,.12,'alu')
    for q in(-1,1):canard(M,'carbon',q,30,57,.225,.30,.12,.03);canard(M,'carbon',q,34,58,.06,.11,.09,.024);canard(M,'carbon',q,37,58,-.05,-.015,.075,.018)
    towhook(M,.36,mat='yellow')
part('BUMPER_F','bf_ta','Time-Attack-Front',HB)(lambda:bumper(INT_B,mats=('carbon','mesh'),ch=(.03,.0,.0),lipm=ta))
def wide(M):
    lipc(M,'carbon',out=.036)
    for q in(-1,1):
        canard(M,'carbon',q,36,57,.20,.25,.07,.02)
        for t in np.linspace(8,56,6):
            C=polar(True,-.05,81);c=A(0,1.1);d=A(np.sin(np.radians(q*t)),np.cos(np.radians(q*t)));r=np.interp(np.radians(q*t),np.arctan2(C[:,0],C[:,1]-1.1),np.linalg.norm(C-c,axis=1));e=1+.35*smooth(.55,1,t/60);p=c+d*(r+.0135*e+.0335*e);bolt(M,A(p[0],p[1],-.058),unit(A(d[0],d[1],.5)),.0042)
part('BUMPER_F','bf_wide','Widebody-Front',HB)(lambda:bumper(INT_B,mats=('gloss','honey'),ch=(.028,.0,.0),lipm=wide))
def intercooler(M,z0=-.055,z1=.225,w=.52,y=1.90):
    h=z1-z0;box(M,'fins',(0,y,(z0+z1)/2),(w*2-.12,h,.05),.004,XZF)
    for k in range(9):box(M,'alu',(0,y+.0265,z0+h*(k+.5)/9),(w*2-.12,.006,.004),.0015,XZF)
    for s in(-1,1):
        extr(M,'alu',poly([(0,z0-.01),(.075,z0+.02),(.09,z1-.06),(.05,z1+.012),(0,z1+.012)],.02),.075,(s*(w-.06),y,0),np.stack([A(s,0,0),A(0,0,1),A(0,-s,0)],1),.012);tube(M,'alu',spline([(s*(w+.0),y,z1-.07),(s*(w+.09),y-.01,z1-.075),(s*(w+.14),y-.09,z1-.06),(s*(w+.15),y-.2,z1-.03)],20),.030,20);lathe(M,'blue',[(.031,-.02),(.034,-.018),(.034,.018),(.031,.02)],(s*(w+.055),y-.002,z1-.072),(1,0,-.03),24)
    text(M,'black','DINKA',(0,y+.0295,(z0+z1)/2),XZF,w=.5,h=.09,depth=.0006)
CEN=[(-.1,-.066),(.48,-.066),(.555,.02),(.565,.19),(.52,.262),(-.1,.262)]
def driftf():
    M=Mesh();P,F=skin(True);P,F=opening(M,P,F,INT_B,True,.03,'gloss',None)
    d=sdpoly(np.c_[np.abs(P[:,0]),P[:,2]],CEN);d=np.where(P[:,1]>1.75,d,.5);P,F,E=cut(P,F,d);finishskin(M,P,F);intercooler(M)
    a=P[E];
    for s0,s1 in a[::1]:pass
    # Kantenschutz
    q=np.concatenate([a[:,0],a[:,1],a[:,1]+A(0,-.018,0),a[:,0]+A(0,-.018,0)]);n=len(a);i=np.arange(n);f=np.r_[np.c_[i,i+n,i+2*n],np.c_[i,i+2*n,i+3*n]];f=np.r_[f,f[:,::-1]];M.add('gloss',q,f)
    X,Z=np.meshgrid(np.linspace(-.83,.83,30),np.linspace(-.08,.30,8),indexing='ij');Y=1.80-.45*(np.abs(X)/.83)**3;p,f=grid(np.stack([X,Y,Z],-1));w=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);M.add('black',p,f if w[1]>0 else f[:,::-1])
    lipc(M,'plastic');towhook(M,-.60,z=.225,mat='red');towhook(M,.60,z=.225,mat='red')
    for k in range(5): # Kabelbinder an einem "Riss"
        H,N=B.ray(A((.70+.006*k,3,.268+.0*k)),A(0,-1,0),'bf')
    return M
part('BUMPER_F','bf_drift','Drift-Front mit offenem Ladeluftkühler',HB+['misc_f'])(driftf)
# ---------------------------------------------------------------- Schweller
Y0,Y1=.832,-.944
def skirt(rows,n=61,y0=.825,y1=-.936,mat='carbon',mod=None):
    """linke Seite: rows=(nach aussen, z, Bezugshoehe)"""
    M=Mesh();y=np.linspace(y0,y1,n);t=np.linspace(0,1,n);R=[]
    for d,z,rz in rows:
        x=sidex(y,rz)-(d if mod is None else mod(t,d,z)[0]);R.append(np.c_[x,y,np.broadcast_to(z if mod is None else mod(t,d,z)[1],n)])
    P=np.stack(R,1);p,f=grid(P);c=P.mean((0,1))+A(.12,0,.02);n_=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);f=f if (n_[:,0]).sum()<0 else f[:,::-1];M.add(mat,p,f);capto(M,mat,P[0],(0,1,0));capto(M,mat,P[-1],(0,-1,0));return M,P
SK=[(.0006,-.030,-.03),(.008,-.042,-.035),(.014,-.060,-.045),(.034,-.082,-.045),(.038,-.088,-.045),(.034,-.094,-.045),(-.10,-.094,-.045)]
for n,l,m in(('sk_p','Schwellerleisten lackiert','paint'),('sk_c','Schwellerleisten Carbon','carbon'),('sk_g','Schwellerleisten Schwarz glänzend','gloss')):part('SKIRT',n,l)(lambda m=m:skirt(SK,mat=m)[0].mirror())
def winglet(M,mat,y,x,h=.085,l=.13,z=-.092,sg=1):
    extr(M,mat,poly([(y,z),(y-l*sg,z),(y-l*sg*1.02,z+h),(y-l*sg*.72,z+h*1.02),(y-l*sg*.2,z+h*.35)],.012),.005,(x,0,0),YZ,.001)
@part('SKIRT','sk_blade','Schwellerschwerter mit Winglets')
def _():
    M,P=skirt([(.0006,-.050,-.045),(.02,-.080,-.045),(.062,-.090,-.045),(.066,-.094,-.045),(.062,-.098,-.045),(-.10,-.098,-.045)],mat='carbon',mod=lambda t,d,z:(d*(1+.45*smooth(.6,1,t)) if d>.03 else d,z));e=P[-1,3];winglet(M,'carbon',Y1+.13,e[0]+.004)
    for yy in(.55,.05,-.45):
        x=sidex(np.array([yy,yy-.01]),.02)[0];tube(M,'alu',[(x-.003,yy,.03),(x-.052,yy-.0,-.088)],.0035,10);lathe(M,'steel',[(.0001,.01),(.006,.009),(.008,.004),(.008,-.002)],(x-.001,yy,.03),(-1,0,0),14);lathe(M,'steel',[(.0001,.01),(.006,.009),(.008,.004),(.008,-.002)],(x-.052,yy,-.092),(0,0,1),14)
    return M.mirror()
@part('SKIRT','sk_box','Box-Schweller lackiert')
def _():
    f=lambda t,d,z:(d*(.35+.65*smooth(0,.12,t))+.008*smooth(.7,1,t)*(d>.02),z)
    M,P=skirt([(.0006,.045,.045),(.014,.034,.03),(.040,.018,.02),(.048,-.0,.0),(.044,-.045,-.03),(.052,-.075,-.045),(.056,-.088,-.045),(.05,-.096,-.045),(-.10,-.096,-.045)],mat='paint',mod=f)
    c=P[40,4];text(M,'white','DINKA',(min(P[28:40,4,0].min(),P[28:40,5,0].min())+.0012,P[34,4,1],-.022),SIDE_L,w=.20,h=.026,depth=.004)
    for k in range(4): # Luftauslaesse hinten
        yy=-.62-k*.065;x=np.interp(-yy,-P[:,3,1],P[:,3,0]);extr(M,'black',poly([(yy,-.052),(yy-.030,-.052),(yy-.046,.0),(yy-.016,.0)],.006),.006,(x-.002,0,0),YZ,.001)
    return M.mirror()
@part('SKIRT','sk_wide','Widebody-Schweller mit Carbonschwert')
def _():
    f=lambda t,d,z:(d*(1+.12*smooth(.75,1,t)+.12*smooth(.2,0,t)),z)
    M,P=skirt([(.0006,.03,.03),(.018,.020,.02),(.034,-.005,.0),(.036,-.05,-.03),(.030,-.085,-.045),(-.10,-.088,-.045)],mat='paint',mod=f)
    M2,Q=skirt([(-.02,-.086,-.045),(.075,-.086,-.045),(.080,-.090,-.045),(.075,-.094,-.045),(-.10,-.094,-.045)],mat='carbon',mod=lambda t,d,z:(d*(1+.4*smooth(.6,1,t)) if d>0 else d,z));M.join(M2);winglet(M,'carbon',Y1+.15,Q[-1,2,0]+.004,.11,.15)
    for i in range(5,60,8):p=(P[i,2]+P[i,3])/2;bolt(M,p,(-1,0,0),.0045)
    return M.mirror()
# ---------------------------------------------------------------- Heck
def diffuser(M,mat='carbon',w=.62,y0=-1.62,z0=-.085,y1=-2.17,z1=-.012,nf=6,fh=.075,over=.03,ends=True,pw=1.8,fm=None,taper=.12):
    ny=26;t=np.linspace(0,1,ny);X=np.linspace(-1,1,41);W=w*(1-taper*(t-.5)*0);P=np.zeros((41,ny,3));C=polar(False,.15,81,60,'brp');xo=np.argsort(C[:,0]);bump=np.interp(X*w,C[xo,0],C[xo,1]);ye=bump-(np.interp(0,C[xo,0],C[xo,1])-y1)
    for i,x in enumerate(X):P[i]=np.c_[np.full(ny,x*w),lerp(y0,ye[i],t),lerp(z0,z1,t**pw)]
    N=gridn(P);N=np.where(N[...,2:]<0,-N,N);shell(M,mat,P,.006,N)
    xs=np.linspace(-1,1,nf)*(w*(.98 if ends else .8))
    for j,x in enumerate(xs):
        e=j in(0,nf-1) and ends;yy=lerp(y0+.10,np.interp(x/w,X,ye),t);z=np.interp(yy,P[20,::-1,1],P[20,::-1,2])-.004;h=fh*(1.0 if not e else 1.05)*smooth(0,.5,t)+.002;top=np.c_[yy,z];bot=np.c_[yy-over*smooth(.6,1,t)*0,np.maximum(z-h,-.145)];Q=np.r_[top,[(yy[-1]-over,z[-1]+.004)],[(yy[-1]-over*.6,bot[-1,1]+.012)],bot[::-1]];extr(M,fm or mat,Q,.005,(x,0,0),YZ,.0009)
    return P
part('BUMPER_R','br_trim_c','Heckeinsatz Carbon',['misc_g'])(lambda:trim('carbon'))
part('BUMPER_R','br_trim_p','Heckeinsatz lackiert',['misc_g'])(lambda:trim('paint'))
def trim(mat):
    M=Mesh();P,F=stock('misc_g',[7]);M.add(mat,P,F)
    P,F=stock('misc_g',[1,2]);M.add('lred3',puff(P,F,.0),F);return M
@part('BUMPER_R','br_diff','Diffusor Carbon')
def _():M=Mesh();diffuser(M);return M
@part('BUMPER_R','br_diff_g','Diffusor Schwarz glänzend')
def _():M=Mesh();diffuser(M,'gloss',nf=5);return M
@part('BUMPER_R','br_diff_xl','Renndiffusor XL Carbon')
def _():
    M=Mesh();P=diffuser(M,w=.70,y1=-2.30,z1=.0,nf=8,fh=.10,over=.02,pw=1.6)
    for x in(-.24,.24):
        a=A(x,-2.115,.12);b=A(x,-2.255,-.005);tube(M,'alu',[a,b],.0045,10);tube(M,'red',[lerp(a,b,.42),lerp(a,b,.58)],.0068,6);lathe(M,'steel',[(.0001,.012),(.007,.01),(.009,.004),(.009,-.004)],a,(0,-1,0),14);lathe(M,'steel',[(.0001,.012),(.007,.01),(.009,.004),(.009,-.002)],b,(0,0,1),14)
    return M
def spats(M,mat,ch=0.):
    """seitliche Heckansaetze unter den Ecken"""
    for s in(-1,1):
        n=30;th=np.linspace(24,60,n);t=np.linspace(0,1,n);R=[]
        for d,z,rz in((.001,.012,.02),(.012,-.0,.0),(.020,-.03,-.0),(.040,-.055,-.0),(.044,-.062,-.0),(.038,-.068,-.0),(-.05,-.068,-.0)):I,N=pp(False,s*th,np.full(n,rz),'brp',1.5);I=I+unit(N*A(1,1,0))*(d+ch*smooth(.5,1,t))[:,None];I[:,2]=z;R.append(I)
        P=np.stack(R,1);p,f=grid(P);M.add(mat,p,outward(p,f,P.mean((0,1))+A(-s*.15,.15,.0)));capto(M,mat,P[0],(-s,0,0));capto(M,mat,P[-1],(0,1,0))
part('BUMPER_R','br_spat','Heckansätze Carbon')(lambda:(lambda M:(spats(M,'carbon'),M)[1])(Mesh()))
part('BUMPER_R','br_spat_diff','Heckansätze + Diffusor Carbon')(lambda:(lambda M:(spats(M,'carbon'),diffuser(M),M)[2])(Mesh()))
RV=[(.735,.04),(.815,.03),(.845,.12),(.84,.25),(.80,.285),(.755,.24)]
HR=['bumper_r']
def rearb(polyg,mats=('gloss','honey'),ch=(0,0,0),lipm=None,extra=None,trimm='plastic',hide_trim=False):
    M=Mesh();P,F=skin(False);P,F=opening(M,P,F,polyg,False,.03,mats[0],mats[1]);finishskin(M,P,F)
    if extra:extra(M)
    if any(ch):
        for x in M.p:x['P']=chin(x['P'],*ch,front=False)
    if lipm:lipm(M)
    return M
part('BUMPER_R','br_vent','Street-Heck mit Luftauslässen',HR)(lambda:rearb(RV,extra=lambda M:slats(M,'gloss',RV,4,False,back=.010),lipm=lambda M:diffuser(M)))
part('BUMPER_R','br_race','Race-Heck mit Renndiffusor',HR)(lambda:rearb(RV,('carbon','mesh'),lipm=lambda M:(spats(M,'carbon'),diffuser(M,w=.70,y1=-2.28,z1=-.005,nf=8,fh=.095,over=.02,pw=1.6),towhook(M,-.50,False,.30))))
part('BUMPER_R','br_wide','Widebody-Heck',HR)(lambda:rearb(RV,ch=(.01,0,.035),lipm=lambda M:(spats(M,'carbon',.03),diffuser(M,w=.66,y1=-2.22,nf=7,fh=.085))))
def drift_r():
    """offenes Heck: Pralltraeger, Rohrbuegel, Kuehlergitter"""
    M=Mesh();P,F=skin(False);d=P[:,2]-(.225+.0*np.abs(P[:,0]))-.05*smooth(.62,.80,np.abs(P[:,0]))*-1;P,F,E=cut(P,F,P[:,2]-(.24-.16*smooth(.60,.82,np.abs(P[:,0]))));finishskin(M,P,F)
    a=P[E];n=len(a);q=np.concatenate([a[:,0],a[:,1],a[:,1]+A(0,.02,.002),a[:,0]+A(0,.02,.002)]);i=np.arange(n);f=np.r_[np.c_[i,i+n,i+2*n],np.c_[i,i+2*n,i+3*n]];M.add('gloss',q,np.r_[f,f[:,::-1]])
    tube(M,'paint2',spline([(-.70,-1.72,.13),(-.62,-1.93,.13),(-.40,-2.03,.13),(0,-2.06,.13),(.40,-2.03,.13),(.62,-1.93,.13),(.70,-1.72,.13)],60),.022,18)
    for x in(-.42,-.14,.14,.42):tube(M,'paint2',[(x,-2.03-.02*(abs(x)<.2),.13),(x,-1.80,.17)],.017,14);tube(M,'paint2',[(x,-2.035-.02*(abs(x)<.2),.13),(x*1.05,-1.90,-.05)],.013,12)
    tube(M,'paint2',spline([(-.62,-1.70,-.045),(-.50,-1.88,-.05),(0,-1.905,-.05),(.50,-1.88,-.05),(.62,-1.70,-.045)],40),.016,16)
    X,Z=np.meshgrid(np.linspace(-.78,.78,16),np.linspace(-.06,.30,6),indexing='ij');Y=-1.83+.25*(np.abs(X)/.78)**4;p,f=grid(np.stack([X,Y,Z],-1));w=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);M.add('black',p,f if w[1]<0 else f[:,::-1])
    towhook(M,-.55,False,.30);return M
part('BUMPER_R','br_drift','Drift-Heck offen mit Rohrbügel',HR+['misc_g'])(drift_r)
