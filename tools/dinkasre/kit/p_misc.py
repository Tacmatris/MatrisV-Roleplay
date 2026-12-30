from parts import part
from fit import *
from p_bump import sdpoly,capto,opening,outward,towhook,XZF
# ================================================================ Auspuff
def tip(M,mat,x,z=.032,r=.052,y=-2.085,l=.26,ang_=0.,double=True,slash=0.,rolled=True,burnt=False,inner='steel'):
    """Endrohr nach hinten, innen dunkel mit Lochblech"""
    d=unit(A(0,-1,math.tan(np.radians(ang_))));o=A(x,y,z);n=40;a=np.linspace(0,2*np.pi,n+1)[:-1];X=A(1,0,0);Z=np.cross(X,d);Z=Z if Z[2]>0 else -Z
    prof=[(r*.72,-l),(r*.80,-l*.9),(r,-l*.72),(r,-.012),(r+.0035,-.007),(r+.0042,-.002),(r+.0025,.0012),(r-.0015,.0008),(r-.0045,-.003),(r-.0055,-.012)] if rolled else [(r*.8,-l),(r,-l*.75),(r,-.004),(r-.001,0),(r-.0035,0),(r-.004,-.004)]
    def ring(rr,h,sl):q=np.c_[np.cos(a)*rr,np.sin(a)*rr];return o+X*q[:,:1]+Z*q[:,1:]+d*(h+sl*(q[:,1:]/r))
    P=np.stack([ring(q,h,slash*np.clip(1+h/.1,0,1)) for q,h in prof]);p,f=grid(P,cv=True);c=o;rad=p-(o+((p-o)@d)[:,None]*d);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);m=f[:,0]<n*2;f=f if (nn[m]*rad[f[m][:,0]]).sum()>0 else f[:,::-1]
    if burnt:
        v=np.repeat(np.clip(-A(*[h for _,h in prof])/(l*.75),0,1),n);u=np.tile(a/6.283*2,len(prof));M.add('ti',p,f,np.c_[u,v])
    else:M.add(mat,p,f)
    rin=r-.0055
    P=np.stack([ring(rin,-.012,slash*.88),ring(rin,-.13,0)]);p,f=grid(P,cv=True);rad=p-(o+((p-o)@d)[:,None]*d);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);f=f if (nn*rad[f[:,0]]).sum()<0 else f[:,::-1];M.add(inner,p,f)
    if double:lathe(M,inner,[(rin*.78,-.13),(rin*.78,-.035),(rin*.75,-.032),(rin*.73,-.035),(rin*.73,-.13)],o,d,32)
    lathe(M,'black',[(rin,-.128),(.0001,-.128)],o,d,24);lathe(M,'steel',[(r*.62,-l-.25),(r*.62,-l+.005)],o,d,20)
    return d
EXH=['misc_e']
ex=lambda n,l,h=EXH,**k:part('EXHAUST',n,l,h,**k)
def both(f):
    def g():M=Mesh();f(M,-.44);f(M,.44);return M
    return g
ex('ex_big','Doppelrohr poliert')(both(lambda M,x:tip(M,'chrome',x,r=.062,y=-2.11)))
ex('ex_ti','Titan angelassen')(both(lambda M,x:tip(M,'ti',x,r=.060,y=-2.125,burnt=True)))
ex('ex_quad','Vierrohr poliert')(both(lambda M,x:[tip(M,'chrome',x+q*.047,r=.043,y=-2.115,slash=.0) for q in(-1,1)]))
ex('ex_quad_c','Vierrohr Carbon')(both(lambda M,x:[tip(M,'carbon',x+q*.050,r=.046,y=-2.125,inner='steel') for q in(-1,1)]))
def can(M,x,r=.082,l=.42,y=-2.17,z=.02,ang_=7,mat='alu',t=.052,burnt=True):
    d=unit(A(0,-1,math.tan(np.radians(ang_))));o=A(x,y,z);lathe(M,mat,[(.03,-l-.02),(r*.8,-l-.018),(r,-l),(r,-l+.02),(r*1.02,-l+.022),(r*1.02,-l+.034),(r,-l+.036),(r,-.075),(r*1.02,-.073),(r*1.02,-.061),(r,-.059),(r,-.045),(r*.93,-.032),(t+.004,-.028)],o,d,44)
    tip(M,'ti' if burnt else 'chrome',x,z,t,y,.05,ang_,burnt=burnt);tube(M,'steel',[o-d*(l+.01),o-d*(l+.3)+A(0,0,.02)],.034,20)
    lathe(M,'red',[(r+.0004,-l*.62),(r+.0016,-l*.62+.002),(r+.0016,-l*.62+.058),(r+.0004,-l*.62+.06)],o,d,44)
ex('ex_can','Sport-Endtopf Titan rechts')(lambda:(lambda M:(can(M,.42,y=-2.20),M)[1])(Mesh()))
ex('ex_can2','Doppel-Endtopf Titan')(both(lambda M,x:can(M,x,r=.072,t=.046,y=-2.18,z=.015)))
def center(M):
    for s in(-1,1):tip(M,'chrome',s*.062,.012,.056,-2.165,.30,3)
    box(M,'steel',(0,-1.86,.0),(.30,.10,.16),.03,XZ)
ex('ex_mid','Mittelauspuff doppelt',EXH+['misc_g'],pair='br')(lambda:(lambda M:(center(M),centerpanel(M),M)[2])(Mesh()))
def centerpanel(M):
    """Heckeinsatz mit mittiger Aussparung"""
    P,F=stock('misc_g',[7]);P,F=subdiv(P,F,.018);d=np.linalg.norm(np.c_[np.maximum(np.abs(P[:,0])-.062,0),P[:,2]-.012],axis=1)-.070;d=np.where(P[:,1]<-1.7,d,.5);d=np.maximum(0,0)+d;d=np.where((P[:,2]<.012)&(np.abs(P[:,0])<.132)&(P[:,1]<-1.7),-np.minimum(.132-np.abs(P[:,0]),.05),d);p,f,E=cut(P,F,d);M.add('plastic',p,f)
    if len(E):
        a=p[E];n=len(a);q=np.concatenate([a[:,0],a[:,1],a[:,1]+A(0,.05,0),a[:,0]+A(0,.05,0)]);i=np.arange(n);f=np.r_[np.c_[i,i+n,i+2*n],np.c_[i,i+2*n,i+3*n]];M.add('black',q,np.r_[f,f[:,::-1]])
    # Blenden ueber den alten Auspuffoeffnungen
    for s in(-1,1):lathe(M,'black',[(.0001,.0),(.075,-.0),(.075,-.03)],(s*.44,-1.985,.035),(0,-1,0),28)
def side(M):
    for s in(-1,1):
        z=-.115;y=-.62;tube(M,'steel',spline([(s*.45,.25,-.12),(s*.60,-.05,-.125),(s*.70,-.35,-.125),(s*.80,-.56,z),(s*.905,y-.02,z)],40),.040,24);o=A(s*.905,y-.02,z);lathe(M,'chrome',[(.040,-.05),(.046,-.045),(.046,-.002),(.044,.001),(.041,-.002),(.040,-.045)],o,unit(A(s*.995,-.18,0)),32);lathe(M,'black',[(.0395,-.03),(.0001,-.03)],o,unit(A(s*.995,-.18,0)),24)
        box(M,'steel',(s*.62,.02,-.10),(.10,.34,.055),.02,XY)
ex('ex_side','Sidepipes')(lambda:(lambda M:(side(M),plugs(M),M)[2])(Mesh()))
def plugs(M):
    for s in(-1,1):lathe(M,'plastic',[(.0001,.0),(.066,-.002),(.069,-.008),(.069,-.05)],(s*.44,-2.0,.035),(0,-1,0),32)
def bosozoku(M):
    for x,h,l in((-.60,1.02,-2.62),(-.49,.92,-2.56),(-.38,.82,-2.50)):
        pth=spline([(x*.95,-1.80,-.02),(x,-2.05,.0),(x,-2.18,.10),(x,-2.28,.40),(x,l,h)],44);tube(M,'chrome',pth,.026,20);d=unit(pth[-1]-pth[-2]);lathe(M,'chrome',[(.026,-.06),(.034,-.02),(.036,.03),(.034,.033),(.031,.03),(.027,-.02)],pth[-1],d,26);lathe(M,'black',[(.027,-.015),(.0001,-.015)],pth[-1],d,20)
    for q in(.14,.55):tube(M,'steel',[(-.61,-2.21-.09*q*2,q+.05),(-.37,-2.21-.09*q*2,q+.05)],.007,10)
ex('ex_boso','Bosozoku-Rohre')(lambda:(lambda M:(bosozoku(M),plugs(M),M)[2])(Mesh()))
# ================================================================ Dach
rz=lambda x,y:g1(fillnan(np.atleast_2d(topz(x,y,'roof')).T)[:,0],1.5)
def ry(x,y):
    x,y=np.broadcast_arrays(np.asarray(x,float),np.asarray(y,float));z=topz(x,y,'shell');return z
@part('ROOF','ro_carbon','Carbondach')
def _():
    M=Mesh();x=np.linspace(-.525,.525,60);t=np.linspace(0,1,40);X,T=np.meshgrid(x,t,indexing='ij');yf=.10-.10*(X/.525)**2*.55;yb=-.925+.0*(X/.525)**2;Y=lerp(yf-.012,yb+.012,T);H,N=B.ray(np.stack([X,Y,np.full(X.shape,1.7)],-1),A(0,0,-1),'shell');Z=fillnan(H[...,2]);ok=np.abs(Z-gaussian_filter1d(Z,2,axis=0))<.01;P=np.stack([X,Y,Z+.0012],-1);p,f=grid(P);nn=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);M.add('carbon',p,f if nn[2]>0 else f[:,::-1]);return M
def rscoop(M,mat='paint',y0=.0,y1=-.34,w=.19,h=.062):
    nx=31;x=np.linspace(-w,w,nx);k=np.abs(x)/w;s=1-smooth(.78,1,k);t=np.linspace(0,1,20);P=[]
    for q in t:y=lerp(y0,y1,q);xx=x*(1-.25*q);P.append(np.c_[xx,np.full(nx,y),ry(xx,np.full(nx,y))+h*s*(1-q**1.9)+.0008])
    P=np.stack(P,1);p,f=grid(P);M.add(mat,p,outward(p,f,P.mean((0,1))-A(0,0,.2)));T0=P[:,0];lo=np.c_[x,np.full(nx,y0-.03),ry(x,np.full(nx,y0-.03))];q=np.stack([T0,T0+A(0,.005,-.004),T0+A(0,-.03,-.009)],1);q[...,2]=np.maximum(q[...,2],lo[:,2:]);p,f=grid(q);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]).sum(0);M.add(mat,p,f if nn[1]>0 else f[:,::-1]);q=np.stack([q[:,2],lo],1);p,f=grid(q);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]).sum(0);M.add('mesh',p,f if nn[1]>0 else f[:,::-1]);M.add('black',p-A(0,.006,0),f if nn[1]>0 else f[:,::-1])
    for xx in(-.065,.065):box(M,mat,(xx,y0-.012,float(ry(xx,y0))+h*.42),(.005,.03,h*.82),.0015)
part('ROOF','ro_scoop','Rallye-Dachhutze lackiert')(lambda:(lambda M:(rscoop(M),M)[1])(Mesh()))
part('ROOF','ro_scoop_c','Rallye-Dachhutze Carbon')(lambda:(lambda M:(rscoop(M,'carbon'),M)[1])(Mesh()))
def vort(M,mat='black',n=9):
    for x in np.linspace(-.44,.44,n):
        y=-.885-.0*x;z=float(ry(x,y));z2=float(ry(x,y+.07));extr(M,mat,poly([(y-.012,z-.003),(y-.020,z+.030),(y-.004,z+.027),(y+.055,z2+.004),(y+.062,z2-.003)],.006,3),.0042,(x,0,0),YZ,.0012);P=A((x-.012,y-.018,0),(x+.012,y-.018,0),(x+.007,y+.066,0),(x-.007,y+.066,0));P[:,2]=ry(P[:,0],P[:,1])+.0022;M.add(mat,P,[[0,1,2],[0,2,3]]);R=np.r_[P,P-A(0,0,.004)];M.add(mat,R,[[0,4,5],[0,5,1],[1,5,6],[1,6,2],[2,6,7],[2,7,3],[3,7,4],[3,4,0]])
part('ROOF','ro_vort','Wirbelgeneratoren')(lambda:(lambda M:(vort(M),M)[1])(Mesh()))
def rspoil(M,mat):
    nx=61;x=np.linspace(-.52,.52,nx);k=np.abs(x)/.52;yb=-.895;t=np.linspace(0,1,14);z0=ry(x,np.full(nx,yb));z0=g1(fillnan(z0[:,None])[:,0],2);L=.15*(1-.45*smooth(.7,1,k));T=[];U=[]
    for q in t:y=yb+.03-(L+.03)*q;T.append(np.c_[x,y,z0+.002+.020*np.sin(q*1.35)*(1-.6*smooth(.75,1,k))+(.012*q**3)])
    T=np.stack(T,1);U=T[:,::-1].copy();U[...,2]-=.006+.010*(1-np.linspace(1,0,14))[None];P=np.concatenate([T,U],1);p,f=grid(P);M.add(mat,p,outward(p,f,P.mean((0,1))));capto(M,mat,P[0],(-1,0,0));capto(M,mat,P[-1],(1,0,0))
    for s in(-1,0,1):pass
part('ROOF','ro_spoil_p','Dachkantenspoiler lackiert')(lambda:(lambda M:(rspoil(M,'paint'),M)[1])(Mesh()))
part('ROOF','ro_spoil_c','Dachkantenspoiler Carbon')(lambda:(lambda M:(rspoil(M,'carbon'),M)[1])(Mesh()))
def gz(x,y,s=2.):z=topz(x,y,'shell');return z
def louver(M,mat='black'):
    for k in range(8):
        y=-1.02-k*.069;w=.505-.0*k;x=np.linspace(-w,w,41);z=g1(fillnan(gz(x,np.full(41,y))[:,None])[:,0],2);z2=g1(fillnan(gz(x,np.full(41,y-.075))[:,None])[:,0],2);a=np.c_[x,np.full(41,y),z+.012];b=np.c_[x,np.full(41,y-.080),z2+.034];P=np.stack([a,lerp(a,b,.5)+A(0,0,.002),b],1);N=gridn(P);N=np.where(N[...,2:]<0,-N,N);shell(M,mat,P,.004,N)
    for xx in(-.50,-.17,.17,.50):
        y=np.linspace(-1.0,-1.60,24);z=g1(fillnan(gz(np.full(24,xx),y)[:,None])[:,0],1.);sweep(M,mat,np.c_[np.full(24,xx),y,z+.0135],rrect(.010,.022,.002,2),(1,0,0))
part('ROOF','ro_louv','Heckscheiben-Jalousie')(lambda:(lambda M:(louver(M),M)[1])(Mesh()))
def crossbars(M,ys=(-.14,-.70),h=.085,mat='alu'):
    zt=[]
    for y in ys:
        z=float(ry(0,y))+h;zt.append(z);box(M,mat,(0,y,z),(1.16,.045,.018),.007)
        for s in(-1,1):
            x=s*.545;H,N=B.ray(A((x,y,1.7)),A(0,0,-1),'shell');zz=H[0,2];extr(M,'plastic',poly([(x-s*.030,z-.008),(x+s*.030,z-.008),(x+s*.050,zz+.004-.02),(x-s*.045,zz+.004)],.008),.06,(0,y,0),XZ,.004);box(M,'rubber',(x,y,zz+.001),(.075,.07,.012),.004);box(M,'plastic',(s*.588,y,z),(.012,.05,.024),.005);bolt(M,(x,y,z+.009),(0,0,1),.006,'steel')
    return zt
def rack(M):
    zt=crossbars(M);z=max(zt)+.012
    for s in(-1,1):tube(M,'plastic',spline([(s*.50,.06,z),(s*.50,-.42,z),(s*.50,-.90,z)],10),.011,12);tube(M,'plastic',spline([(s*.50,.06,z),(s*.50,.09,z+.05),(s*.48,.07,z+.10)],12),.011,12);tube(M,'plastic',[(s*.50,-.90,z),(s*.50,-.92,z+.09)],.011,12);tube(M,'plastic',[(s*.48,.07,z+.10),(s*.50,-.92,z+.09)],.011,12)
    for y,h in((.07,.10),(-.92,.09),(-.92,0)):tube(M,'plastic',[(-.50,y,z+h),(.50,y,z+h)],.011,12)
    for y in np.linspace(-.02,-.84,8):box(M,'plastic',(0,y,z),(.98,.03,.008),.002)
    return z
part('ROOF','ro_rack','Dachträger',['misc_d'])(lambda:(lambda M:(rack(M),M)[1])(Mesh()))
def cargo(M):
    z=rack(M)+.006;box(M,'alu',(-.20,-.40,z+.10),(.42,.60,.20),.018)
    for yy in(-.22,-.58):box(M,'black',(-.20,yy,z+.10),(.426,.03,.206),.004);box(M,'steel',(-.412,yy,z+.14),(.008,.035,.05),.003)
    decal(M,3,(-.4105,-.40,z+.09),SIDE_L,.26,.13)
    for q in(0,1): # Ersatzreifen
        lathe(M,'rubber',[(.18,-.09),(.23,-.095),(.292,-.085),(.310,-.06),(.314,0),(.310,.06),(.292,.085),(.23,.095),(.18,.09)],(.235,-.42,z+.10+q*0),(0,0,1),56) if q==0 else lathe(M,'alu',[(.0001,.05),(.05,.05),(.06,.035),(.15,.045),(.178,.085),(.183,.088),(.183,-.08)],(.235,-.42,z+.10),(0,0,1),40)
    for x in(-.33,-.07,.235):tube(M,'beltb',spline([(x,-.92,z),(x,-.72,z+.205),(x,-.40,z+.212),(x,-.08,z+.205),(x,.07,z)],20) if x<0 else spline([(x,-.92,z),(x,-.72,z+.20),(x,-.42,z+.198),(x,-.10,z+.20),(x,.07,z)],20),.009,6)
part('ROOF','ro_cargo','Dachträger mit Alukiste & Ersatzrad',['misc_d'])(lambda:(lambda M:(cargo(M),M)[1])(Mesh()))
def boxr(M):
    zt=crossbars(M);z=max(zt)+.012;n=34;t=np.linspace(0,1,n);R=[]
    for q in t:
        y=lerp(.16,-1.10,q);s=np.clip(np.sin(np.pi*np.clip(q*.94+.03,0,1)),0,1)**.42;w=.36*s;h=.24*s**1.2;pr=rrect(2*w,h,min(w,h)*.42,6);R.append(np.c_[pr[:,0]+.10,np.full(len(pr),y),pr[:,1]+z+.012+h/2])
    P=np.stack(R);p,f=grid(P,cv=True);M.add('gloss',p,outward(p,f,P.mean((0,1)))) ;capto(M,'gloss',P[0],(0,1,0));capto(M,'gloss',P[-1],(0,-1,0));text(M,'white','DINKA',(.10-.3605,-.45,z+.13),SIDE_L,w=.30,h=.045,depth=.001);text(M,'white','DINKA',(.10+.3605,-.45,z+.13),SIDE_R,w=.30,h=.045,depth=.001)
part('ROOF','ro_box','Dachbox',['misc_d'])(lambda:(lambda M:(boxr(M),M)[1])(Mesh()))
def lbar(M,y=.02,w=.86):
    z=float(ry(0,y))+.052;box(M,'plastic',(0,y-.012,z),(w,.055,.062),.008);box(M,'chrome',(0,y+.0155,z),(w-.03,.004,.048),.001,XY)
    for k in range(14):
        x=lerp(-w/2+.045,w/2-.045,k/13);lathe(M,'lwhite',[(.0001,.0),(.012,.0),(.021,.006),(.0225,.007)],(x,y+.0145,z),(0,1,0),18)
    box(M,'lens',(0,y+.0245,z),(w-.02,.003,.052),.001)
    for s in(-1,1):x=s*(w/2-.06);extr(M,'steel',poly([(y-.035,z),(y+.0,z),(y+.005,float(ry(x,y))+.001),(y-.05,float(ry(x,y-.05))+.001)],.005),.006,(x,0,0),YZ,.001)
    for k in range(20):box(M,'plastic',(lerp(-w/2+.03,w/2-.03,k/19),y-.043,z),(.004,.014,.055),.001)
part('ROOF','ro_lbar','LED-Lichtbalken')(lambda:(lambda M:(lbar(M),M)[1])(Mesh()))
def rracing(M):rscoop(M,'carbon');rspoil(M,'carbon');vort(M,'carbon')
part('ROOF','ro_race','Rennpaket Dach (Hutze, Spoiler, Finnen)')(lambda:(lambda M:(rracing(M),M)[1])(Mesh()))
# ================================================================ Kuehlergrill (Mittelteil)
GR=[(-.1,-.004),(.40,-.004),(.455,.055),(.498,.18),(.498,.245),(.470,.256),(-.1,.256)]
GC=lambda x:2.033-.092*(np.abs(x)/.5)**3.6
def gbase(M,ins='honey',dep=.035,frame='gloss'):
    V=poly([(-.41,-.004),(.41,-.004),(.455,.06),(.492,.19),(.485,.243),(.462,.250),(-.462,.250),(-.485,.243),(-.492,.19),(-.455,.06)],.012,4)
    C=GC
    def fy(x,z):return C(x)-.045*smooth(.03,-.02,z)*0-.012*smooth(.2,.0,z)
    X,Z=np.meshgrid(np.linspace(-.51,.51,60),np.linspace(-.01,.26,18),indexing='ij');Q=np.stack([X,fy(X,Z)-dep,Z],-1);p,f=grid(Q);w=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);f=f if w[1]>0 else f[:,::-1];d=sdpoly(p[:,[0,2]],V)-.002
    if ins:p2,f2,_=cut(p,f,d,-1);p2,f2=compact(p2,f2);M.add(ins,p2,f2)
    p2,f2,_=cut(p,f,d,-1);p2,f2=compact(p2,f2);M.add('black',p2-A(0,.05,0),f2)
    if frame:
        q=[];k=len(V)
        for i in range(k):
            a,b=V[i],V[(i+1)%k];m=max(1,int(np.linalg.norm(b-a)/.03))
            for j in range(m):q.append(lerp(a,b,j/m))
        q=np.array(q);sweep(M,frame,np.c_[q[:,0],fy(q[:,0],q[:,1])-.006,q[:,1]],rrect(.016,.011,.003,3),(0,1,0),True)
    return V,fy
GH=['misc_f','misc_a']
gr=lambda n,l:part('GRILL',n,l,GH,bone='bumper_f')
def emb(M,y,x=0.,z=.128,s=1.,mat='chrome'):
    lathe(M,mat,[(.0001,.004),(.030*s,.004),(.033*s,.002),(.034*s,-.004)],(x,y,z),(0,1,0),40);logo(M,(x,y+.004,z),XZF,.05*s,.002)
def g_honey():M=Mesh();V,fy=gbase(M,'honey');return M
gr('gr_honey','Wabengrill Schwarz')(g_honey)
def g_mesh():M=Mesh();V,fy=gbase(M,'mesh',frame='carbon');text(M,'red','DINKA',(.30,float(fy(.3,.06))-.022,.05),XZF,w=.14,h=.024,depth=.004);return M
gr('gr_mesh','Renngitter mit Dinka-Schriftzug')(g_mesh)
def g_slat(mat,n=5):
    M=Mesh();V,fy=gbase(M,None);x=np.linspace(-.5,.5,41)
    for z in np.linspace(.02,.235,n):
        ok=sdpoly(np.c_[x,np.full(41,z)],V)<.002;xs=np.linspace(x[ok][0],x[ok][-1],31);sweep(M,mat,np.c_[xs,fy(xs,z)-.018,np.full(31,z)],rrect(.030,.010,.004,3),(0,.35,1))
    return M
gr('gr_slat','Lamellengrill Chrom')(lambda:g_slat('chrome'))
gr('gr_slat_g','Lamellengrill Schwarz glänzend')(lambda:g_slat('gloss',6))
def g_vert():
    M=Mesh();V,fy=gbase(M,None,frame='chrome')
    for x in np.linspace(-.44,.44,17):
        z=np.linspace(-.02,.27,60);ok=sdpoly(np.c_[np.full(60,x),z],V)<.002;zs=np.linspace(z[ok][0],z[ok][-1],9);sweep(M,'gloss',np.c_[np.full(9,x),fy(np.full(9,x),zs)-.018,zs],rrect(.010,.026,.003,3),(1,0,0))
    M.p and lathe(M,'chrome',[(.0001,.012),(.044,.010),(.050,.004),(.051,-.02)],(0,float(fy(0,.13))-.006,.128),(0,1,0),44);logo(M,(0,float(fy(0,.13))+.005,.128),XZF,.074,.0035);return M
gr('gr_vert','Senkrecht-Grill mit Dinka-Emblem')(g_vert)
def g_led():
    M=g_honey();x=np.linspace(-.44,.44,40);fy=GC
    sweep(M,'lwhite',np.c_[x,fy(x)-.010,np.full(40,.236)],rrect(.010,.008,.003,3),(0,0,1));return M
gr('gr_led','Wabengrill mit LED-Leiste')(g_led)
def g_open():
    M=Mesh();V,fy=gbase(M,None,frame='gloss')
    from p_bump import intercooler
    N=Mesh();intercooler(N,.0,.245,.36,1.965)
    M.join(N);return M
gr('gr_ic','Offen mit Ladeluftkühler')(g_open)
# ================================================================ Kennzeichenhalter / Embleme vorn
part('PLTHOLDER','ph_none','Ohne Kennzeichen vorn',['misc_a'])(lambda:tiny((.0,1.95,.05),'bumper_f'))
def tiny(p,b):
    M=Mesh();bolt(M,A(*p),(0,1,0),.003,'black',False);return M
def plate(M,o,k,w=.36,h=.10,frame='gloss',tilt=0.):
    R=XZF@np.array([[math.cos(tilt),-math.sin(tilt),0],[math.sin(tilt),math.cos(tilt),0],[0,0,1]]);box(M,frame,o,(w,h,.008),.004,R);box(M,'white' if k!=6 else 'plastic',A(*o)+R[:,2]*.0035,(w-.014,h-.014,.003),.001,R);decal(M,k,A(*o)+R[:,2]*.0055,R,(h-.02)*2,h-.02)
part('PLTHOLDER','ph_dinka','Showplakette Dinka Racing',['misc_a'],bone='bumper_f')(lambda:(lambda M:(plate(M,(0,2.052,.065),2),M)[1])(Mesh()))
part('PLTHOLDER','ph_tilt','Showplakette schräg versetzt',['misc_a'],bone='bumper_f')(lambda:(lambda M:(plate(M,(-.26,2.050,.075),25,tilt=.18),M)[1])(Mesh()))
def tow2(M):towhook(M,-.36,True,.16,'red')
part('PLTHOLDER','ph_tow','Abschlepphaken rot',['misc_a'],bone='bumper_f')(lambda:(lambda M:(tow2(M),M)[1])(Mesh()))
def strap(M,front=True,x=-.33,z=.02,mat='belt'):
    y=2.02 if front else -2.09;s=1 if front else -1;box(M,'steel',(x,y,z),(.05,.02,.008),.002);P=spline([(x,y,z+.004),(x,y+s*.05,z+.006),(x,y+s*.085,z-.035),(x,y+s*.08,z-.10)],24);sweep(M,mat,P,rrect(.038,.004,.0015,2),(1,0,0));bolt(M,(x,y+s*.004,z+.006),(0,0,1),.007,'steel')
part('PLTHOLDER','ph_strap','Abschleppschlaufe',['misc_a'],bone='bumper_f')(lambda:(lambda M:(strap(M),M)[1])(Mesh()))
# ================================================================ Kotfluegelkiemen (FENDER)
def vents(mat):
    M=Mesh();P,F=stock('misc_l');M.add(mat,P,F);return M
FE=lambda n,l,h=('misc_l',):part('FENDER',n,l,list(h))
FE('fe_c','Kotflügelkiemen Carbon')(lambda:vents('carbon'))
FE('fe_chr','Kotflügelkiemen Chrom')(lambda:vents('chrome'))
FE('fe_red','Kotflügelkiemen Rot')(lambda:vents('red'))
def badge(M,txt,mat,y=.76,z=.40,w=.13,h=.022):
    for s in(-1,1):
        H,N=B.ray(A((s*1.4,y,z)),A(-s,0,0),'paint');n=N[0];X=unit(np.cross(A(0,0,1),n));Z=np.cross(n,X);text(M,mat,txt,H[0]+n*.0006,np.stack([X,Z,n],1),w=w,h=h,depth=.0025)
FE('fe_dinka','Schriftzug Dinka Racing seitlich',())(lambda:(lambda M:(badge(M,'DINKA RACING','chrome'),M)[1])(Mesh()))
FE('fe_dinka_r','Schriftzug Dinka Racing rot',())(lambda:(lambda M:(badge(M,'DINKA RACING','red'),M)[1])(Mesh()))
# ================================================================ Antennen
AE=lambda n,l:part('AERIAL',n,l,['misc_d'])
def shark(mat):M=Mesh();P,F=stock('misc_d');M.add(mat,P,F);return M
AE('ae_del','Ohne Antenne')(lambda:tiny((0,-.75,.985),''))
AE('ae_p','Haifischflosse lackiert')(lambda:shark('paint'))
AE('ae_c','Haifischflosse Carbon')(lambda:shark('carbon'))
def rod(M,x,y,l,b,mat='black',r=.0022,ball=None):
    z=float(topz(x,y,'shell'));lathe(M,'plastic',[(.0001,.016),(.007,.015),(.013,.006),(.016,-.003)],(x,y,z),(0,0,1),22);p=spline([(x,y,z+.012),(x,y-b*.3,z+l*.5),(x,y-b,z+l)],22);tube(M,mat,p,r,8);lathe(M,ball or mat,[(.0001,.007),(.004,.005),(.005,0),(.004,-.005),(.0025,-.007)],p[-1],(0,0,1),14)
    for k in range(5):q=p[2+k];lathe(M,'steel',[(r+.0002,-.003),(r+.0012,-.0015),(r+.0012,.0015),(r+.0002,.003)],q,unit(p[3+k]-q),10)
AE('ae_short','Kurzstabantenne')(lambda:(lambda M:(rod(M,0,-.76,.10,.03,r=.0045),M)[1])(Mesh()))
AE('ae_whip','Rallye-Antennen')(lambda:(lambda M:(rod(M,-.18,-.62,.42,.20),rod(M,.18,-.62,.42,.20),M)[2])(Mesh()))
AE('ae_flag','Antenne mit Dinka-Wimpel')(lambda:(lambda M:(rod(M,0,-.74,.36,.06),flag(M),M)[2])(Mesh()))
def flag(M):
    z=float(topz(0,-.74,'shell'))+.36;t=np.linspace(0,1,16);P=np.stack([np.c_[.010*np.sin(t*7),-.80-.17*t,z-.012-.05*t],np.c_[.010*np.sin(t*7),-.792-.17*t,z-.10+.02*t]],1);N=gridn(P);shell(M,'red',P,.001,N);
    for s,R in((-1,SIDE_L),(1,SIDE_R)):text(M,'white','DINKA',(s*.0145,-.868,z-.064),R,w=.085,h=.02,depth=.0004)
# ================================================================ Spiegel (Tueren, je Seite)
def mir(mat):
    def f():
        M=Mesh()
        for b in('misc_h','misc_i'):
            T=groups.tags();SH=sorted({g['s'] for g,t in zip(B.G,T) if (t==b).any()})
            for s in SH:P,F=stock(b,[s]);M.add('chrome' if s in(9,) else 'plastic',P,F)
        for x in M.p:
            P,F=x['P'],x['F'];cy=P[F].mean(1);n=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]);n=unit(n);gl=(n[:,1]<-.85)&(np.abs(cy[:,0])>.80)&(cy[:,1]<.235);x['F']=F[~gl];M.g=gl;a=(P,F[gl])
            y=dict(x);y['F']=a[1];y['mat']='chrome';up=(cy[~gl][:,2]>.598)&(np.abs(cy[~gl][:,0])>.79);z=dict(x);z['F']=x['F'][up];z['mat']=mat;x['F']=x['F'][~up];M._add=[y,z] if not hasattr(M,'_add') else M._add+[y,z]
        for q in M._add:
            if len(q['F']):M.p.append(q)
        return M
    return f
MI=lambda n,l:part('MIRROR',n,l,['misc_h','misc_i'],bone='door_dside_f',split='door_pside_f')
MI('mi_p','Spiegelkappen lackiert')(mir('paint'));MI('mi_c','Spiegelkappen Carbon')(mir('carbon'));MI('mi_chr','Spiegelkappen Chrom')(mir('chrome'))
def gtm(M,mat):
    for s in(-1,1):
        H,N=B.ray(A((s*1.4,.40,.60)),A(-s,0,0),'all');b=H[0];n=30;t=np.linspace(0,1,n);R=[]
        for q in np.linspace(0,1,16):
            y=.42-.115*q;k=np.sin(np.pi*np.clip(.16+.60*q,0,1))**.7;pr=rrect(.175*k,.105*k,.036*k,6);R.append(np.c_[pr[:,0]+s*.955,np.full(len(pr),y),pr[:,1]+.70])
        P=np.stack(R);p,f=grid(P,cv=True);M.add(mat,p,outward(p,f,P.mean((0,1))));capto(M,mat,P[0],(0,1,0));q=P[-1];c=q.mean(0);q2=c+(q-c)*.94;pp=np.stack([q,q2,q2+A(0,.008,0)]);p,f=grid(pp,cv=True);w=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);m=w[:len(q)*2].sum(0);M.add('black',p,np.r_[f,f[:,::-1]]);capto(M,'chrome',q2+A(0,.006,0),(0,-1,0))
        for dz in(0,.018):tube(M,'carbon' if mat=='carbon' else 'plastic',spline([b+A(s*-.004,.012-dz,.035*0+dz*.6),A(s*.88,.39-dz,.625+dz),A(s*.935,.37-dz,.668)],14),.0075,12)
        lathe(M,'plastic',[(.0001,.008),(.022,.007),(.026,.0),(.026,-.004)],b+A(0,.004,.006),(s,0,.1),22)
MI('mi_gt_c','GT-Rennspiegel Carbon')(lambda:(lambda M:(gtm(M,'carbon'),M)[1])(Mesh()))
MI('mi_gt_p','GT-Rennspiegel lackiert')(lambda:(lambda M:(gtm(M,'paint'),M)[1])(Mesh()))
def fmir(M,mat='chrome'):
    for s in(-1,1):
        y=1.38;x=s*.74;z=float(topz(x,y));tube(M,'chrome',spline([(x,y,z-.002),(x+s*.004,y+.004,z+.06),(x+s*.01,y+.0,z+.105)],12),.0065,14);lathe(M,'chrome',[(.0001,.006),(.018,.004),(.022,-.003)],(x,y,z),(0,0,1),22);R=[]
        for q in np.linspace(0,1,14):k=np.sin(np.pi*np.clip(.5*q+.02,0,1))**.55;a=np.linspace(0,2*np.pi,28,endpoint=False);R.append(np.c_[x+s*.012+.052*k*np.cos(a),np.full(28,y+.050-.085*q),z+.135+.036*k*np.sin(a)])
        P=np.stack(R);p,f=grid(P,cv=True);M.add(mat,p,outward(p,f,P.mean((0,1))));capto(M,'chrome',P[-1],(0,-1,0));capto(M,mat,P[0],(0,1,0))
part('MIRROR','mi_fend','Kotflügelspiegel Kaido',['misc_h','misc_i'])(lambda:(lambda M:(fmir(M),M)[1])(Mesh()))
part('MIRROR','mi_del','Spiegel entfernt',['misc_h','misc_i'])(lambda:mdel())
def mdel():
    M=Mesh()
    for s in(-1,1):
        for y in(.37,.42):H,N=B.ray(A((s*1.4,y,.585)),A(-s,0,0),'all');bolt(M,H[0],N[0],.0045,'black',False)
    return M
# ================================================================ Windabweiser
def defl(mat,w=.045,o=.022):
    M=Mesh()
    for s in(-1,1):
        P,F=B.part(['window_lf' if s<0 else 'window_rf'],[3]);y=np.linspace(.36,-.60,50);zt=np.array([P[np.abs(P[:,1]-q)<.03][:,2].max() if (np.abs(P[:,1]-q)<.03).any() else np.nan for q in y]);zt=g1(fillnan(zt[:,None])[:,0],2.5);R=[]
        for k,(dz,ox) in enumerate(((.010,.004),(-.004,.013),(-w*.5,o),(-w,o+.004))):
            z=zt+dz;H,N=B.ray(np.c_[np.full(50,s*1.3),y,np.minimum(z,zt-.012)],A(-s,0,0),'glass');x=g1(fillnan(H[:,:1])[:,0],2.);sl=(z-np.minimum(z,zt-.012))*.55;fd=np.minimum(1,np.minimum(np.arange(50),np.arange(50)[::-1])/6);R.append(np.c_[x+s*(ox*(.35+.65*fd))-s*sl,y,z*1.0+(1-fd)*(-dz*.5 if k==3 else 0)])
        P=np.stack(R,1);N=gridn(P);N=np.where((N[...,:1]*s)<0,-N,N);shell(M,mat,P,.0025,N)
    return M
WD=lambda n,l:part('DEFLECT',n,l,bone='door_dside_f',split='door_pside_f')
WD('wd_smoke','Windabweiser getönt')(lambda:defl('smoke'));WD('wd_black','Windabweiser schwarz')(lambda:defl('gloss'))
# ================================================================ Ueberrollkaefige
def bar(M,mat,pts,r=.019,n=None,k=12):p=np.array(pts,float);tube(M,mat,spline(p,n or max(12,len(p)*8)) if len(p)>2 else p,r,16)
def pad(M,a,b,mat='rubber',r=.034):a,b=A(*a),A(*b);d=unit(b-a);tube(M,mat,[a,b],r,16);[lathe(M,'red',[(r+.001,-.006),(r+.002,-.004),(r+.002,.004),(r+.001,.006)],p,d,18) for p in(lerp(a,b,.12),lerp(a,b,.88))]
def ftplate(M,p,mat):box(M,mat,p,(.10,.09,.006),.003);[bolt(M,A(*p)+A(dx,dy,.003),(0,0,1),.005,'steel') for dx in(-.035,.035) for dy in(-.03,.03)]
Y=-.52
def hoop(M,mat):
    bar(M,mat,[(-.60,Y,.02),(-.605,Y,.40),(-.575,Y,.66),(-.50,Y,.855),(-.40,Y,.915),(0,Y,.925),(.40,Y,.915),(.50,Y,.855),(.575,Y,.66),(.605,Y,.40),(.60,Y,.02)],.021,90)
    for s in(-1,1):ftplate(M,(s*.60,Y,.015),mat)
def halfc(M,mat):
    hoop(M,mat);bar(M,mat,[(-.605,Y,.42),(.605,Y,.42)])
    for s in(-1,1):bar(M,mat,[(s*.42,Y,.905),(s*.47,-1.36,.42)]);ftplate(M,(s*.47,-1.37,.415),mat)
    bar(M,mat,[(.585,Y,.62),(-.58,Y,.12)])
def cross(M,mat):bar(M,mat,[(.40,Y-.02,.90),(-.46,-1.33,.44)],.017);bar(M,mat,[(-.40,Y-.02,.90),(.46,-1.33,.44)],.017);bar(M,mat,[(-.585,Y,.62),(.58,Y,.12)])
def full(M,mat,door=True):
    halfc(M,mat)
    for s in(-1,1):
        bar(M,mat,[(s*.47,Y,.885),(s*.49,-.15,.915),(s*.485,.10,.86),(s*.55,.34,.70),(s*.60,.50,.55),(s*.625,.56,.35),(s*.625,.55,.02)],.019,60);ftplate(M,(s*.62,.55,.012),mat)
        if door:bar(M,mat,[(s*.605,Y,.36),(s*.632,.0,.23),(s*.628,.55,.12)],.017);bar(M,mat,[(s*.605,Y,.12),(s*.640,.0,.20),(s*.628,.55,.36)],.017)
        pad(M,(s*.488,-.08,.905),(s*.487,-.36,.898))
    bar(M,mat,[(-.485,.10,.86),(0,.12,.885),(.485,.10,.86)],.018,20)
CA=lambda n,l:part('CHASSIS',n,l)
for n,l,f in(('ca_hoop','Überrollbügel',lambda M,m:halfc(M,m)),('ca_half','Halbkäfig mit Kreuz',lambda M,m:(halfc(M,m),cross(M,m))),('ca_full','Vollkäfig',lambda M,m:full(M,m)),('ca_fullx','Rennkäfig verkreuzt',lambda M,m:(full(M,m),cross(M,m)))):
    for c,cl in(('paint2','Sekundärfarbe'),('plastic','schwarz')) if n!='ca_hoop' else (('paint2','Sekundärfarbe'),):
        def g(f=f,c=c):M=Mesh();f(M,c);return M
        CA(n+('' if c=='paint2' else '_b'),l+' ('+cl+')')(g)
CA('ca_ti','Rennkäfig Titan')(lambda:(lambda M:(full(M,'alu'),cross(M,'alu'),M)[2])(Mesh()))
# ================================================================ Scheinwerfer
def hl(mat,d=.0014,ring=None):
    """getoente Scheinwerferscheibe: Kopie der Serienscheibe knapp davor"""
    def f():
        M=Mesh();P,F=B.part(None,[3]);t=P[F];n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);c=t.mean(1);m=(c[:,1]>1.38)&(c[:,2]<.62)&(np.abs(c[:,0])>.40)&(n[:,1]>0);P,F=compact(P,F[m]);P,F=weld(P,F,1e-5);M.add(mat,puff(P,F,d),F,None,60);return M
    return f
for n,l,m in(('smoke','Scheinwerfer Smoke dunkel','smoke'),('grey','Scheinwerfer leicht getönt','smoke2'),('yel','Scheinwerfer Gelb (Le-Mans-Stil)','gyel'),('blue','Scheinwerfer Blau getönt','gblue'),('red','Scheinwerfer Rot getönt','gred')):part('HEADLIGHT','hl_'+n,l,[])(hl(m))
def stockb(b,sh=(3,)):
    try:return B.part([b],list(sh))
    except Exception:return np.zeros((0,3)),np.zeros((0,3),int)
