from fit import *
def plane(x,z,key,front,w):
    """Ebene auf der Haut: Mittelpunkt + Rahmen (rechts, oben, aussen) aus Sicht des Betrachters"""
    s=1 if front else -1;X=np.linspace(-w/2,w/2,5);O=np.array([[x+a,3*s,z+b] for a in X for b in((-.01,0,.01) if x else (-.03,-.02,0,.02,.03))]);H,N=B.ray(O,A(0,-s,0),key);H=H[np.isfinite(H).all(1)];c=np.linalg.lstsq(np.c_[H[:,0],H[:,2],np.ones(len(H))],H[:,1],rcond=None)[0];n=unit(A(-c[0],1,-c[1])*s);r=unit(np.cross((0,0,1),n));u=np.cross(n,r);y=c@A(x,z,1);res=((H[:,1]-np.c_[H[:,0],H[:,2],np.ones(len(H))]@c)*s).max();return A(x,y+s*res,z),np.stack([r,u,n],1)
def front_badge():
    M=Mesh();o,R=plane(0,.352,'bf',True,.20);logo(M,o-R[:,2]*.0012,R,.088,.0060);return M
def rear_badge():
    M=Mesh();o,R=plane(0,.619,'boot',False,.18);logo(M,o-R[:,2]*.0008,R,.076,.0055)
    for x,t,w,h in((.375,'SRE',.118,.032),(-.375,'DINKA',.128,.024)): # Betrachter von hinten: rechts = +x
        o,R=plane(x,.628,'boot',False,w);text(M,'chrome',t,o-R[:,2]*.0008,R,w=w,h=h,depth=.0045)
        if t=='SRE':extr(M,'red',A((-.062,-.0225),(.050,-.0225),(.058,-.0185),(-.062,-.0185)),.0035,o+R[:,2]*.0010,R,.0004)
    return M
def grille_badge():
    M=Mesh();text(M,'chrome','SRE',(-.31,1.984,.075),XZF@np.array([[.985,0,.17],[0,1,0],[-.17,0,.985]]),w=.075,h=.022,depth=.006);return M
