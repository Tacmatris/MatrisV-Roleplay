"""Passflaechen am Auto + wiederkehrende Bauteile"""
from core import *
import groups
def g1(a,s): return gaussian_filter1d(a,s,axis=0,mode='nearest')
def topz(x,y,key='paint',z0=1.6):
    x,y=np.broadcast_arrays(np.asarray(x,float),np.asarray(y,float));H,N=B.ray(np.stack([x,y,np.full(x.shape,z0)],-1),(0,0,-1),key);return H[...,2]
_pc={}
def polar(front,z,n=81,amax=60,key='paint',sm=1.2):
    """Umriss der Stossstange in Hoehe z: Punkte (x,y) von links nach rechts"""
    k=(front,round(z,4),n,amax,key,sm)
    if k not in _pc:
        th=np.radians(np.linspace(-amax,amax,n));c=A(0,1.1) if front else A(0,-1.2);d=np.c_[np.sin(th),np.cos(th)*(1 if front else -1)];O=np.c_[c+d*1.6,np.full(n,z)];H,N=B.ray(O,np.c_[-d,np.zeros(n)],key,1.45)
        r=np.linalg.norm(H[:,:2]-c,axis=1);r=fillnan(r[:,None])[:,0];r=(r+r[::-1])/2;r=g1(r,sm) if sm else r;_pc[k]=c+d*r[:,None]
    return _pc[k].copy()
def offs(C,d,front=True):
    """Umriss nach aussen versetzen (d Zahl oder je Punkt)"""
    t=unit(np.gradient(C,axis=0));n=np.c_[-t[:,1],t[:,0]] if front else np.c_[t[:,1],-t[:,0]];return C+n*np.asarray(d,float).reshape(-1,1)
def sidex(y,z,key='paint',sm=2.):
    """linke Seite: x bei (y,z)"""
    H,N=B.ray(np.c_[np.full(len(y),-1.4),y,np.full(len(y),z)],(1,0,0),key);x=H[:,0];x=np.where(x>-.7,np.nan,x);x=fillnan(x[:,None])[:,0];return g1(x,sm)
def stock(bone,only=None):
    """Originalteil(e) als Netz: Knochen aus GROUPS; only=Shaderliste"""
    T=groups.tags();P=[];F=[];n=0
    for g,t in zip(B.G,T):
        if only and g['s'] not in only:continue
        m=t==bone
        if m.any():P.append(g['v']['Position']);F.append(g['i'][m]+n);n+=len(P[-1])
    P,F=compact(np.concatenate(P),np.concatenate(F));return weld(P,F,2e-4)
def panel(bone,sh=(0,)):return B.part([bone],list(sh))
def puff(P,F,d):return P+vnorm(P,F)*d
def extrh(M,mat,outer,holes,th,o,R,ang=38,bev=0.):
    """Platte mit Loechern"""
    o=np.asarray(o,float);R=np.asarray(R);ar=lambda p:(p[:,0]*np.roll(p[:,1],-1)-np.roll(p[:,0],-1)*p[:,1]).sum();outer=np.asarray(outer,float);outer=outer if ar(outer)>0 else outer[::-1];hs=[np.asarray(h,float) for h in holes];hs=[h if ar(h)<0 else h[::-1] for h in hs]
    L=[outer]+hs;fl=np.concatenate(L);t=np.array(tessellate_polygon([[Vector((x,y,0)) for x,y in l] for l in L])).reshape(-1,3);a=fl[t];s=(a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,2,0]-a[:,0,0])*(a[:,1,1]-a[:,0,1]);t[s<0]=t[s<0][:,::-1]
    for sg in(1,-1):M.add(mat,np.c_[fl,np.full(len(fl),sg*th/2)]@R.T+o,t if sg>0 else t[:,::-1],None,ang)
    for l in L:
        q=np.stack([np.c_[l,np.full(len(l),th/2)],np.c_[l,np.full(len(l),-th/2)]],0);p,f=grid(q,cv=True);M.add(mat,p@R.T+o,f,None,ang)
    return M
YZ=np.stack([A(0,1,0),A(0,0,1),A(1,0,0)],1)      # Umriss in (y,z), Dicke in x
XZ=np.stack([A(1,0,0),A(0,0,1),A(0,-1,0)],1)     # Umriss in (x,z), Normale nach hinten
XZF=np.stack([A(-1,0,0),A(0,0,1),A(0,1,0)],1)    # Normale nach vorn
XY=np.eye(3)
def poly(pts,r=.01,n=4):
    """Polygon mit gerundeten Ecken; r Zahl oder je Ecke"""
    pts=np.asarray(pts,float);k=len(pts);r=np.broadcast_to(r,k);o=[]
    for i in range(k):
        p,a,b=pts[i],pts[i-1],pts[(i+1)%k];u,v=unit(a-p),unit(b-p);c=np.clip(u@v,-1,1);an=np.arccos(c);t=min(r[i]/max(np.tan(an/2),.05),np.linalg.norm(a-p)*.48,np.linalg.norm(b-p)*.48);s,e=p+u*t,p+v*t
        if r[i]<=1e-5:o.append(p);continue
        for q in np.linspace(0,1,n+1):o.append((1-q)**2*s+2*q*(1-q)*p+q*q*e)
    return np.array(o)
def decal(M,k,o,R,w,h,d=.0006):
    """Feld k des Aufkleber-Atlas"""
    c,r=k%4,k//4;P=A((-w/2,-h/2,d),(w/2,-h/2,d),(w/2,h/2,d),(-w/2,h/2,d))@np.asarray(R).T+np.asarray(o,float);u0,v0=c/4+.004,r/8+.004;u1,v1=(c+1)/4-.004,(r+1)/8-.004
    M.add('stick',P,[[0,1,2],[0,2,3]],[(u0,v1),(u1,v1),(u1,v0),(u0,v0)]);return M
SIDE_L=np.stack([A(0,-1,0),A(0,0,1),A(-1,0,0)],1);SIDE_R=np.stack([A(0,1,0),A(0,0,1),A(1,0,0)],1)
# ---------------------------------------------------------------- Dinka-Emblem (Vektor, Breite 1, Mitte 0)
def _n(P):return (np.asarray(P,float)-A(565,490))*A(1,-1)/955
LOGO_OUT=_n([(88,58),(565,195),(1042,58),(1042,925),(565,778),(88,925)])
LOGO_IN=_n([(128,108),(565,232),(1002,108),(1002,874),(565,741),(128,874)])
_L=[([155,270],[142,170],[848,812],[335,632],203),([300,415],[180,208],[805,772],[375,597],346),([445,552],[218,243],[765,740],[415,552],488)]
LOGO_BR=[]
for (a,b),(t0,t1),(b0,b1),(n0,n1),nx in _L:
    q=[(a,t0),(b,t1),(b,b1),(a,b0),(a,n1),(nx,n1),(nx,n0),(a,n0)];LOGO_BR+=[_n(q),_n([(1130-x,y) for x,y in q][::-1])]
def logo(M,o,R,w,d=.004,bg='red',fg='chrome'):
    """3D-Plakette; o=Mitte auf der Flaeche, R Spalten (rechts,oben,aussen)"""
    o=A(*o) if not isinstance(o,np.ndarray) else o;R=np.asarray(R);extrh(M,fg,LOGO_OUT*w,[LOGO_IN*w],d,o+R[:,2]*d/2,R,30);extr(M,bg,LOGO_IN*w*1.01,d*.45,o+R[:,2]*d*.225,R)
    for b in LOGO_BR:extr(M,fg,b*w,d*.85,o+R[:,2]*d*.425,R,min(d*.12,.0006))
    return M
def oval(M,o,R,w,h,d,mat='chrome',rim=.10):
    a=np.linspace(0,2*np.pi,57)[:-1];R=np.asarray(R);pr=[(1.0,-d*.6),(1.0,d*.45),(1-rim*.35,d),(1-rim,d*.85),(1-rim*1.15,d*.45),(.0001,d*.45)]
    for i0,i1,m in((0,5,mat),(4,6,'gloss')):
        P=np.stack([np.c_[np.cos(a)*(w/2-(1-k)*h/2),np.sin(a)*h/2*k,np.full(56,z)] if k>.01 else np.c_[np.cos(a)*(w-h)/2,0*a,np.full(56,z)] for k,z in pr[i0:i1]]);p,f=grid(P@R.T+o,cv=True);n=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]).sum(0) if i0 else ((np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])*(p[f].mean(1)-o)).sum())
        M.add(m,p,f if (n@R[:,2] if i0 else n)>0 else f[:,::-1])
