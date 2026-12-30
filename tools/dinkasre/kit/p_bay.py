from parts import part
from p_int import *
# ================================================================ Kofferraum
TZ=.0
def trunk_floor():
    P=np.concatenate([g['v']['Position'][g['i']].mean(1) for g in B.G]);return P
FZ=.394 # Ladeboden (gemessen)
def bottle(M,x,y,z,r=.072,l=.40,mat='blue',d=(1,0,0)):
    d=unit(A(*d));o=A(x,y,z);lathe(M,mat,[(.0001,-l/2-.012),(r*.5,-l/2-.008),(r*.9,-l/2+.012),(r,-l/2+.035),(r,l/2-.075),(r*.93,l/2-.045),(r*.70,l/2-.020),(r*.34,l/2),(r*.30,l/2+.015)],o,d,44);lathe(M,'alu',[(r*.33,l/2+.008),(r*.36,l/2+.012),(r*.36,l/2+.030),(r*.24,l/2+.034),(r*.24,l/2+.060),(.0001,l/2+.062)],o,d,24);e=o+d*(l/2+.046);u=unit(np.cross(d,(0,0,1)));v=np.cross(u,d);tube(M,'steel',[e,e+v*.030],.006,12);lathe(M,'red',[(.0001,.012),(.014,.010),(.016,.004),(.016,-.002),(.006,-.004)],e+v*.036,v,20);tube(M,'steel',spline([e-u*.004,e-u*.04,e-u*.055-v*.05+d*.03,e-u*.02-v*(z-FZ-.006)+d*.10],20),.0045,10)
    for k in(-.24,.18):
        c=o+d*l*k;a=np.linspace(0,2*np.pi,40,endpoint=False);sweep(M,'steel',c+(u*np.cos(a)[:,None]+v*np.sin(a)[:,None])*(r+.0018),rrect(.026,.003,.001,2),d,True);box(M,'black',c-v*(r+.002)+A(0,0,-.012),(.030,r*1.9,.034),.004,np.stack([d,u,v],1));box(M,'steel',c+v*(r+.006),(.022,.016,.010),.002,np.stack([d,u,v],1))
    R=np.stack([d,-u if (np.cross(d,-u)@A(0,-1,1))>0 else u,np.cross(d,-u if (np.cross(d,-u)@A(0,-1,1))>0 else u)],1);nn=unit(A(0,-.75,.66));Y=np.cross(nn,d);text(M,'white','N2O',o+nn*(r-.0012)-d*.02,np.stack([d,Y,nn],1),w=.12,h=.045,depth=.004)
def nos(M,n=1):
    if n==1:bottle(M,0,-1.62,FZ+.092)
    else:bottle(M,0,-1.50,FZ+.092);bottle(M,0,-1.70,FZ+.092,mat='red')
    box(M,'carbon',(0,-1.61,FZ+.006),(.62,.40,.010),.003)
TR=lambda n,l,f:P1('TRUNK',n,l,f)
TR('tk_nos','Nitro-Flasche',lambda M:nos(M));TR('tk_nos2','Doppel-Nitro',lambda M:nos(M,2))
def subs(M):
    y=-1.555;extr(M,'fabric',poly([(y+.16,FZ),(y-.12,FZ),(y-.08,FZ+.200),(y+.16,FZ+.200)],.008),.70,(0,0,0),YZ,.006);n=unit(A(0,-.9806,.196));
    for s in(-1,1):spk(M,A(s*.18,y-.101,FZ+.100),n,.076,'alu','black','red')
    box(M,'lred',(0,y-.101,FZ+.100),(.008,.16,.004),.002,np.stack([A(1,0,0),np.cross(n,A(1,0,0)),n],1));box(M,'alu',(0,-1.795,FZ+.030),(.34,.13,.046),.008)
    for k in range(13):box(M,'steel',(lerp(-.15,.15,k/12),-1.795,FZ+.055),(.006,.12,.010),.002)
    text(M,'red','DINKA AUDIO',(0,-1.795,FZ+.061),XY,w=.17,h=.022,depth=.001)
TR('tk_sub','Subwoofer & Endstufe',subs)
def cell(M):
    box(M,'black',(0,-1.60,FZ+.095),(.50,.36,.150),.022);box(M,'alu',(0,-1.60,FZ+.012),(.56,.42,.020),.004)
    for x in(-.16,.16):sweep(M,'steel',[(x,-1.60-.183,FZ+.02),(x,-1.60-.183,FZ+.173),(x,-1.60+.183,FZ+.173),(x,-1.60+.183,FZ+.02)],rrect(.032,.004,.001,2),(1,0,0))
    lathe(M,'red',[(.0001,.022),(.030,.020),(.036,.015),(.036,.002),(.046,.0),(.046,-.003)],(0,-1.60,FZ+.170),(0,0,1),36);[bolt(M,(.041*np.cos(a),-1.60+.041*np.sin(a),FZ+.171),(0,0,1),.004,'steel') for a in np.arange(8)*np.pi/4]
    decal(M,30,(0,-1.7805,FZ+.095),XZ,.20,.10)
    for x in(-.31,.31):lathe(M,'alu',[(.0001,-.06),(.024,-.058),(.026,-.05),(.026,.05),(.024,.058),(.0001,.06)],(x,-1.72,FZ+.05),(0,1,0),24);tube(M,'red',spline([(x,-1.66,FZ+.05),(x*.98,-1.58,FZ+.07),(x*.78,-1.55,FZ+.10)],14),.008,12)
TR('tk_cell','Renntank',cell)
def tools(M):
    lathe(M,'rubber',[(.17,-.055),(.20,-.060),(.243,-.055),(.258,-.035),(.260,0),(.258,.035),(.243,.055),(.20,.060),(.17,.055)],(-.105,-1.61,FZ+.066),(0,0,1),56);lathe(M,'alu',[(.0001,.02),(.05,.02),(.06,.008),(.14,.016),(.168,.052),(.173,.056),(.173,-.05)],(-.105,-1.61,FZ+.066),(0,0,1),44);[bolt(M,(-.105+.032*np.cos(a),-1.61+.032*np.sin(a),FZ+.086),(0,0,1),.007,'steel') for a in np.arange(5)*2*np.pi/5]
    box(M,'red',(.265,-1.60,FZ+.062),(.19,.34,.12),.010);box(M,'black',(.265,-1.60,FZ+.085),(.193,.343,.006),.002);tube(M,'steel',spline([(.265,-1.50,FZ+.12),(.265,-1.50,FZ+.145),(.265,-1.70,FZ+.145),(.265,-1.70,FZ+.12)],20),.006,10);[box(M,'steel',(.265+d,-1.773,FZ+.085),(.022,.006,.030),.002) for d in(-.055,.055)];decal(M,3,(.265,-1.7712,FZ+.040),XZ,.10,.05)
TR('tk_tools','Ersatzrad & Werkzeugkiste',tools)
# ================================================================ Motorraum
E1=lambda n,l,f:P1('ENGINEBAY1',n,l,f)
def ecover(M,mat,tm='red'):
    """Motorabdeckung ueber der Ansaugbruecke"""
    x=np.linspace(-.24,.24,41);t=np.linspace(0,1,17);X,T=np.meshgrid(x,t,indexing='ij');Y=1.235-.19*T;Z=.578+.007*np.cos(X/.24*1.4)-.010*T*0+0*X;e=np.maximum(np.abs(X)/.24,np.abs(T-.5)*2);Z=Z-.022*smooth(.86,1.,e);hz=topz(X,Y,'hood');Z=np.minimum(Z,np.where(np.isfinite(hz),hz-.016,9));P=np.stack([X,Y,Z],-1);N=gridn(P);N=np.where(N[...,2:]<0,-N,N);shell(M,mat,P,.004,N)
    text(M,tm,'DINKA',(0,1.155,float(Z[20,8])+.0002),np.stack([A(-1,0,0),A(0,-1,0),A(0,0,1)],1),w=.24,h=.045,depth=.003);[lathe(M,'alu',[(.0001,.005),(.008,.0045),(.010,.002),(.010,-.002)],(a*.205,1.14+b*.07,.571),(0,0,1),18) for a in(-1,1) for b in(-1,1)]
for m,l,t in(('carbon','Motorabdeckung Carbon','red'),('red','Motorabdeckung Rot','white'),('paint','Motorabdeckung Wagenfarbe','white'),('alu','Motorabdeckung Alu gebürstet','black')):E1('e1_'+m,l,lambda M,m=m,t=t:ecover(M,m,t))
E2=lambda n,l,f:P1('ENGINEBAY2',n,l,f)
def camber(M,mat):
    for s in(-1,1):
        c=A(s*.545,1.168,.0);H,N=B.ray(A((c[0],c[1],.60)),A(0,0,-1),'nohood');z=.468;n=unit(A(-s*.10,0,1));o=A(c[0],c[1],max(H[0,2],z)+.003);lathe(M,mat,[(.022,.006),(.060,.006),(.064,.004),(.065,-.001),(.022,-.001)],o,n,40);lathe(M,'steel',[(.0001,.022),(.008,.021),(.0095,.018),(.0095,.008),(.018,.0075),(.021,.005)],o,n,24)
        for k in range(3):q=k*2*np.pi/3+.5;bolt(M,o+A(.047*np.cos(q),.047*np.sin(q),.006),n,.0065,'steel')
        for k in range(9):q=np.radians(-50+k*12.5);box(M,'white',o+A(.0575*np.cos(q),.0575*np.sin(q),.0062),(.0045,.0008,.0006),.0001,np.stack([A(np.cos(q),np.sin(q),0),A(-np.sin(q),np.cos(q),0),A(0,0,1)],1))
for m,l in(('red','rot'),('gold','gold'),('blue','blau'),('purple','violett')):E2('e2_'+m,'Domlager '+l+' eloxiert',lambda M,m=m:camber(M,m))
E3=lambda n,l,f:P1('ENGINEBAY3',n,l,f)
def panel_(M,mat,tm='red'):
    x=np.linspace(-.40,.40,61);t=np.linspace(0,1,9);X,T=np.meshgrid(x,t,indexing='ij');yf=1.835-.12*(X/.4)**2;Y=yf-.15*T;hz=topz(X,Y,'hood');Z=np.where(np.isfinite(hz),hz,.45)-.017;Z=np.minimum(Z,.452);Z=g1(Z,1.5);P=np.stack([X,Y,Z],-1);N=gridn(P);N=np.where(N[...,2:]<0,-N,N);shell(M,mat,P,.003,N);i=30;Yv=unit(P[i,0]-P[i,8]);R=np.stack([A(-1,0,0),-Yv,N[i,4]],1);text(M,tm,'DINKA RACING',P[i,4]+N[i,4]*.0002,R,w=.30,h=.034,depth=.002)
    for xx in(4,18,42,56):
        for j in(1,7):bolt(M,P[xx,j],N[xx,j],.005,'steel')
for m,l,t in(('carbon','Kühlerabdeckung Carbon','red'),('alu','Kühlerabdeckung Alu','black'),('paint','Kühlerabdeckung Wagenfarbe','white'),('red','Kühlerabdeckung Rot','white')):E3('e3_'+m,l,lambda M,m=m,t=t:panel_(M,m,t))
