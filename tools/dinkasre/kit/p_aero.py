from parts import part
from fit import *
# ================================================================ Heckspoiler
XE=[0,.2,.4,.5,.6,.65,.7,.735];YE=[-2.045,-2.043,-2.0,-1.945,-1.86,-1.82,-1.765,-1.72]
ye=lambda x:np.interp(np.abs(x),XE,YE)
def lid(x,y):
    z=topz(x,y);return z
def ducktail(M,mat,h=.07,ov=.05,run=.24,w=.735,tip=.45,th=.007):
    x=np.linspace(-w,w,81);e=g1(ye(x),2.);k=np.abs(x)/w;hh=h*(1-(1-tip)*smooth(.55,1,k));rr=run*(1-.55*smooth(.6,1,k));oo=ov*(1-.6*smooth(.6,1,k))
    y0=e+rr;z0=topz(x,y0);z1=topz(x,e+.03);z0=g1(fillnan(z0[:,None])[:,0],1.5)+.0012;z1=g1(fillnan(z1[:,None])[:,0],1.5);sl=(z1-z0)/(rr-.03)
    t=np.linspace(0,1,20)[None];L=(rr+oo)[:,None];ze=z1+hh
    H=lambda t,a,b,ma,mb:(2*t**3-3*t**2+1)*a+(t**3-2*t**2+t)*ma+(-2*t**3+3*t**2)*b+(t**3-t**2)*mb
    Y=y0[:,None]-L*t;Z=H(t,z0[:,None],ze[:,None],sl[:,None]*L,(hh/L[:,0]*1.9)[:,None]*L)
    # Kante und Rueckseite
    n=9;s=np.linspace(0,1,n)[None];yb=e-oo;Y2=(yb-.002)[:,None]+(oo-.004)[:,None]*(s**1.6);Z2=(ze-th)[:,None]*(1-s)+(z1-.035)[:,None]*s
    P=np.stack([np.broadcast_to(x[:,None],(81,20+n+1)),np.c_[Y,yb-.004,Y2],np.c_[Z,ze-th*.5,Z2]],-1)
    p,f=grid(P);M.add(mat,p,f)
    for i,fl in((0,1),(-1,0)):
        q,g=cap(P[i]);nn=np.cross(q[g[:,1]]-q[g[:,0]],q[g[:,2]]-q[g[:,0]]).sum(0);g=g if (nn[0]<0)==(i==0) else g[:,::-1];M.add(mat,q,g)
    return P
@part('SPOILER','sp_delete','Ohne Spoiler',['misc_b'],bone='boot')
def _():
    M=Mesh() # Blindstopfen in den Bohrungen
    for x in(-.52,.52):
        for y in(-1.79,-1.93):
            z=topz(A(x),A(y))[0];lathe(M,'paint',[(.0001,.0022),(.005,.002),(.0062,.0008),(.0066,-.002)],(x,y,z),(0,0.12,1),18)
    return M
for n,l,m,a in(('sp_duck_p','Ducktail lackiert','paint',{}),('sp_duck_c','Ducktail Carbon','carbon',{}),('sp_duck_xl','Ducktail XL Carbon','carbon',dict(h=.115,ov=.085,run=.27)),('sp_lip_c','Abrisskante Carbon','carbon',dict(h=.028,ov=.018,run=.09)),('sp_lip_p','Abrisskante lackiert','paint',dict(h=.028,ov=.018,run=.09))):
    def f(m=m,a=a):
        M=Mesh();P=ducktail(M,m,**a)
        if a.get('h',.07)>.06: # Verschraubung
            for i in(6,16,26,40,54,64,74):
                p=P[i,1];n=unit(np.cross(P[i+1,1]-P[i-1,1],P[i,2]-P[i,0]));n=n if n[2]>0 else -n;bolt(M,p+n*.0005,n,.0042,'steel')
        return M
    part('SPOILER',n,l,['misc_b'],bone='boot')(f)
def wing(M,mat,span,chord,y,z,aoa=8,drop=0.,rise=0.,nx=61,m=.09,t=.115,sweepb=0.):
    """Fluegel; y,z = Vorderkante Mitte. drop: Profil in der Mitte flacher (3D-Form)"""
    x=np.linspace(-span/2,span/2,nx);k=np.abs(x)/(span/2);pr=naca(26,t,m);a=np.radians(aoa-drop*smooth(.45,.8,1-k));zz=z+rise*smooth(.35,.75,1-k)
    Q=np.zeros((nx,len(pr),3))
    for i in range(nx):
        c,s=math.cos(a[i]),math.sin(a[i]);u=pr[:,0]*chord;v=pr[:,1]*chord;Q[i]=np.c_[np.full(len(u),x[i]),y-sweepb*k[i]**2-(u*c+v*s*0-v*s*0),zz[i]+u*s+v*c]
    p,f=grid(Q,cv=True);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);c0=Q.mean(1).repeat(len(pr),0);out=((p[f].mean(1)-c0[f[:,0]])*nn).sum()
    M.add(mat,p,f if out>0 else f[:,::-1])
    for i,s in((0,-1),(-1,1)):
        q,g=cap(Q[i]);w=np.cross(q[g[:,1]]-q[g[:,0]],q[g[:,2]]-q[g[:,0]]).sum(0);M.add(mat,q,g if w[0]*s>0 else g[:,::-1])
    return Q
def endplate(M,mat,x,y,z,kind=0,th=.006,txt=None,tm='white'):
    s=np.sign(x)
    if kind==0:pts=[(.05,.03),(.02,.085),(-.27,.10),(-.31,.06),(-.31,-.09),(-.22,-.13),(-.02,-.11),(.045,-.05)];r=.02
    elif kind==1:pts=[(.09,.02),(.05,.09),(-.10,.13),(-.33,.13),(-.36,.09),(-.36,-.03),(-.30,-.20),(-.05,-.20),(.07,-.10)];r=.03
    elif kind==2:pts=[(.03,.02),(.0,.05),(-.25,.065),(-.28,.03),(-.28,-.05),(-.2,-.07),(0,-.06),(.03,-.02)];r=.012
    else:pts=[(.06,.0),(-.02,.10),(-.34,.16),(-.36,.12),(-.31,.02),(-.31,-.12),(-.24,-.17),(0,-.17),(.06,-.1)];r=.02
    P=poly(pts,r,5);extr(M,mat,P,th,(x,y,z),YZ,.0018)
    for a,b in((-.06,-.004),(-.2,.012)):
        for sg in(1,-1):bolt(M,(x+sg*th/2,y+a,z+b),(sg,0,0),.004,'steel')
    if txt:text(M,tm,txt,(x+s*(th/2),y-.14,z-(.075 if kind!=2 else .034)),SIDE_L if s<0 else SIDE_R,w=.17,h=.028,depth=.0006)
def stand(M,mat,x,pts,th=.008,holes=(),r=.012,bev=.0015):
    if holes:extrh(M,mat,poly(pts,r,5),holes,th,(x,0,0),YZ)
    else:extr(M,mat,poly(pts,r,5),th,(x,0,0),YZ,bev)
def foot(M,mat,x,y,l=.14,w=.045,th=.006):
    """Fussplatte auf dem Heckdeckel mit 4 Schrauben, folgt der Flaeche"""
    X,Y=np.meshgrid(np.linspace(x-w/2,x+w/2,5),np.linspace(y+l/2,y-l/2,9),indexing='ij');Z=topz(X,Y);Z=fillnan(fillnan(Z,1),0);P=np.stack([X,Y,Z+th],-1);N=gridn(P);N=np.where(N[...,2:]<0,-N,N);p,f=grid(P);nn=np.cross(p[f[0,1]]-p[f[0,0]],p[f[0,2]]-p[f[0,0]]);f=f if nn[2]>0 else f[:,::-1];M.add(mat,p,f)
    rim=np.r_[P[:,0],P[-1,1:],P[::-1,-1][1:],P[0,::-1][1:-1]];q=np.stack([rim,rim-A(0,0,th+.004)],0);p,f=grid(q,cv=True);c=rim.mean(0);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);f=f if ((p[f].mean(1)-c)*nn).sum()>0 else f[:,::-1];M.add(mat,p,f)
    for i in(1,3):
        for j in(1,7):bolt(M,P[i,j],N[i,j],.0045,'steel')
    return float(np.nanmean(Z[:,4]))
def slots(y0,z0,y1,z1,n,r,wd=.6):
    """Langloecher/Bohrungen entlang einer Linie"""
    return [circ(r*(1-.12*i),14)+A(lerp(y0,y1,(i+.5)/n),lerp(z0,z1,(i+.5)/n)) for i in range(n)]
def gt(mat='carbon',span=1.5,chord=.24,z=.97,y=-1.80,xs=.42,smat='alu',ep=0,epm='carbon',txt='DINKA',**k):
    M=Mesh();Q=wing(M,mat,span,chord,y,z,**k)
    for s in(-1,1):
        endplate(M,epm,s*(span/2+.003),y,z,ep,txt=txt);x=s*xs;zl=foot(M,smat,x,-1.80,.17);zw=z+.004
        pts=[(-1.72,zl),(-1.885,zl-.012),(-1.93,zw+.02),(-1.905,zw+.03),(-1.83,zw)];stand(M,smat,x,pts,.008,slots(-1.808,zl+.045,-1.868,zw-.05,3,.021))
        for q in(-1.86,-1.91):
            for sg in(1,-1):bolt(M,(x+sg*.004,q,zw+.0+(-1.83-q)*.12),(sg,0,0),.0045,'steel')
    return M
part('SPOILER','sp_gt_low','GT-Flügel flach Carbon',['misc_b'],bone='boot')(lambda:gt(z=.86,span=1.36,chord=.2,ep=2,txt=None,aoa=6))
part('SPOILER','sp_gt','GT-Flügel Carbon',['misc_b'],bone='boot')(lambda:gt())
part('SPOILER','sp_gt_p','GT-Flügel lackiert',['misc_b'],bone='boot')(lambda:gt(mat='paint',epm='paint',smat='plastic'))
part('SPOILER','sp_gt3d','GT-Flügel 3D-Profil',['misc_b'],bone='boot')(lambda:gt(span=1.62,chord=.27,z=1.02,aoa=11,drop=8,rise=-.035,ep=0,txt='DINKA'))
def swan(span=1.66,chord=.27,z=1.02,y=-1.83,xs=.36,ep=1,mat='carbon',smat='alu',epm='carbon',txt='DINKA RACING',**k):
    M=Mesh();wing(M,mat,span,chord,y,z,**k)
    for s in(-1,1):
        endplate(M,epm,s*(span/2+.003),y,z,ep,txt=txt);x=s*xs;zl=foot(M,smat,x,-1.72,.2,.05)
        a=spline([(-1.655,zl+.004),(-1.70,z-.12),(-1.735,z+.03),(-1.80,z+.085),(-1.90,z+.07),(-1.955,z+.043)],26);b=spline([(-1.985,z+.043),(-1.90,z+.026),(-1.85,z+.03),(-1.795,z+.02),(-1.775,z-.06),(-1.80,zl-.003)],26);extr(M,smat,np.r_[a,b],.009,(x,0,0),YZ,.0018)
        for q in(-1.90,-1.95):
            for sg in(1,-1):bolt(M,(x+sg*.0045,q,z+.052),(sg,0,0),.0045,'steel')
    return M
part('SPOILER','sp_swan','Schwanenhals-Flügel',['misc_b'],bone='boot')(lambda:swan())
def dual():
    M=swan(span=1.74,chord=.27,z=1.05,ep=1,txt='DINKA');wing(M,'carbon',1.74,.12,-2.075,1.115,aoa=26,m=.1,t=.11);return M
part('SPOILER','sp_swan2','Time-Attack Doppelflügel',['misc_b'],bone='boot')(dual)
def chassisw():
    M=Mesh();z=1.12;y=-1.98;span=1.8;wing(M,'carbon',span,.29,y,z,aoa=10,drop=5,rise=-.03)
    for s in(-1,1):
        endplate(M,'carbon',s*(span/2+.003),y,z,3,txt='DINKA');x=s*.34
        stand(M,'alu',x,[(-1.99,.30),(-2.13,.30),(-2.17,.42),(-2.13,z-.04),(-2.13,z+.03),(-2.05,z),(-2.055,.7),(-2.075,.45)],.009,slots(-2.11,.5,-2.095,z-.1,6,.02))
        H,N=B.ray(A((x,-3,.33)),A(0,1,0),'shell');box(M,'alu',(x,H[0,1]-.003,.345),(.07,.10,.008),.004,XZ)
        for dx in(-.024,.024):
            for dz in(.31,.38):bolt(M,(x+dx,H[0,1]-.007,dz),(0,-1,0),.0045,'steel')
        tube(M,'alu',[(x,-2.10,z-.10),(s*.60,-2.055,.34)],.008,12);lathe(M,'steel',[(0.0001,.012),(.014,.01),(.016,0),(.014,-.01),(.0001,-.012)],(x,-2.10,z-.10),(1,0,0),14)
    tube(M,'alu',[(-.34,-2.105,.62),(.34,-2.105,.62)],.009,12);return M
part('SPOILER','sp_chassis','Rennflügel rahmenmontiert',['misc_b'])(chassisw)
def duckgt():
    M=Mesh();ducktail(M,'paint');z=.99
    wing(M,'carbon',1.56,.24,-1.80,z,aoa=9)
    for s in(-1,1):
        endplate(M,'carbon',s*.783,-1.80,z,0,txt='FUKARU');x=s*.40;zl=topz(A(x),A(-1.74))[0]
        stand(M,'plastic',x,[(-1.66,zl+.004),(-1.79,zl+.004),(-1.90,z+.03),(-1.87,z+.03),(-1.82,z+.004)],.010,slots(-1.755,zl+.06,-1.84,z-.05,3,.018));foot(M,'plastic',x,-1.725,.15,.045)
    return M
part('SPOILER','sp_duckgt','Ducktail + GT-Flügel',['misc_b'],bone='boot')(duckgt)
def street():
    """einteiliger Strassenfluegel wie aus dem Werkszubehoer, lackiert"""
    M=Mesh();nx=81;x=np.linspace(-.70,.70,nx);k=np.abs(x)/.70;pr=naca(22,.16,.05);Q=np.zeros((nx,len(pr),3));e=g1(ye(x),3)
    zl=g1(fillnan(topz(x,e+.09)[:,None])[:,0],2.5);zz=.86-.0*k;zz=np.where(1,zz*(1-smooth(.80,.985,k))+(zl+.006)*smooth(.80,.985,k),0)
    for i in range(nx):c=.17*(1-.15*k[i]);u=pr[:,0]*c;v=pr[:,1]*c;Q[i]=np.c_[np.full(len(u),x[i]),e[i]+.17-.05*smooth(.8,1,k[i])-u*.99,zz[i]+u*.14+v]
    p,f=grid(Q,cv=True);nn=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);c0=Q.mean(1).repeat(len(pr),0);f=f if ((p[f].mean(1)-c0[f[:,0]])*nn).sum()>0 else f[:,::-1];M.add('paint',p,f)
    box(M,'lred',(0,-2.045,.871),(.26,.006,.008),.002,XZ);return M
part('SPOILER','sp_street','Straßenflügel lackiert',['misc_b'],bone='boot')(street)
for n,l,m in(('sp_oem_p','Serienflügel lackiert','paint'),):
    def f(m=m):
        M=Mesh();P,F=stock('misc_b',[14]);M.add(m,P,F);return M
    part('SPOILER',n,l,['misc_b'],bone='boot')(f)
