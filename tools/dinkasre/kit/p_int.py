from parts import part
from fit import *
from p_bump import sdpoly,capto,outward
def P1(slot,n,l,f,hide=(),**k):
    def g():M=Mesh();f(M);return M
    part(slot,n,l,list(hide),**k)(g)
# ================================================================ Schalensitze
SP=[(.215,.215),(.13,.195),(.0,.165),(-.13,.135),(-.24,.125),(-.325,.145),(-.385,.21),(-.42,.31),(-.45,.42),(-.485,.54),(-.515,.64),(-.54,.72),(-.562,.79),(-.58,.86),(-.588,.905)]
SW=[.185,.20,.205,.205,.205,.205,.205,.20,.205,.225,.235,.20,.160,.150,.125]
SH=[.030,.070,.095,.100,.095,.090,.085,.090,.105,.115,.095,.055,.075,.085,.050]
def seat(M,x0,sm,pm,bm,fm=None,txt='white',half=False,frame='steel'):
    n=60;t=np.linspace(0,1,len(SP));tt=np.linspace(0,1,n);c=np.array([[0,a,b] for a,b in SP]);C=np.stack([np.interp(tt,t,g1(c[:,k],.01)) for k in range(3)],1);C=g1(C,1.6);W=g1(np.interp(tt,t,SW),1.2);H=g1(np.interp(tt,t,SH),1.2)
    if half:H=H*np.where(tt<.5,.75,.72)
    T=unit(np.gradient(C,axis=0));X=A(1,0,0);N=unit(np.cross(T,X));N=np.where((N@A(0,.6,.8))[:,None]<0,-N,N)
    m=33;u=np.linspace(-1,1,m);sx=np.sign(u)*(1-(1-np.abs(u))**1.55*1.0);sx=np.sin(u*np.pi/2)*.35+u*.65;hh=smooth(.60,1.0,np.abs(u))**1.25
    S=C[:,None]+X*(W[:,None]*sx[None])[...,None]+N[:,None]*(H[:,None]*hh[None])[...,None]
    Ng=gridn(S);Ng=np.where((Ng*N[:,None]).sum(-1,keepdims=True)<0,-Ng,Ng);shell(M,sm,S,.007,Ng)
    # Kantenwulst
    rim=np.r_[S[:,0],S[-1,1:-1],S[::-1,-1],S[0,::-1][1:-1]]+A(x0*0,0,0)
    sweep(M,'rubber',rim[::2],rrect(.012,.012,.005,3),(1,0,.01),True)
    # Polster: Sitzflaeche, Ruecken, Kopf + Seitenwangen
    v=np.arange(n)/(n-1)
    def padp(a,b,ua,ub,th,mat,q=0,nu=17):
        i=np.linspace(a*(n-1),b*(n-1),max(10,int((b-a)*70)));uu=np.linspace(ua,ub,nu);I0=np.floor(i).astype(int).clip(0,n-2);fr=(i-I0)[:,None,None];Su=np.stack([np.stack([np.interp(uu,u,S[k,:,d]) for d in range(3)],-1) for k in range(n)]);Nu=np.stack([np.stack([np.interp(uu,u,Ng[k,:,d]) for d in range(3)],-1) for k in range(n)])
        B0=Su[I0]*(1-fr)+Su[I0+1]*fr;N0=unit(Nu[I0]*(1-fr)+Nu[I0+1]*fr);ea=np.linspace(0,1,len(i));eb=np.linspace(0,1,nu);e=np.minimum(1,np.minimum(ea,1-ea)[:,None]*len(i)/3.2)*1.;f=np.minimum(1,np.minimum(eb,1-eb)[None]*nu/3.2);k=np.sqrt(np.clip(1-(1-e)**2,0,1))*np.sqrt(np.clip(1-(1-f)**2,0,1))
        h=th*k
        if q:h=h-.0045*k*np.exp(-((np.mod(ea*q,1)-.5)/.07)**2)[:,None]
        Q=B0+N0*(.0076+h)[...,None];p,ff=grid(Q);nn=np.cross(p[ff[0,1]]-p[ff[0,0]],p[ff[0,2]]-p[ff[0,0]]);M.add(mat,p,ff if nn@N0[0,0]>0 else ff[:,::-1])
    padp(.04,.36,-.62,.62,.026,pm,5,21);padp(.43,.70,-.60,.60,.024,pm,5,21);padp(.845,.955,-.55,.55,.020,pm,0,15)
    for s in(-1,1):
        padp(.07,.35,.67*s if s>0 else -.94,.94 if s>0 else -.67,.013,fm or pm,0,9);padp(.44,.73,.67 if s>0 else -.94,.94 if s>0 else -.67,.013,fm or pm,0,9)
    # Gurtschlitze
    k=int(.775*(n-1))
    for s in(-1,1):
        o=C[k]+X*s*.072+N[k]*.004;R=np.stack([X,T[k],N[k]],1);extr(M,'black',rrect(.074,.024,.009,5),.012,o,R,.002);sweep(M,'gloss',o+np.c_[rrect(.074,.024,.009,5),np.full(len(rrect(.074,.024,.009,5)),.006)]@R.T,rrect(.006,.005,.0015,2),N[k],True)
    if bm:
        hip=C[int(.30*(n-1))]+N[int(.30*(n-1))]*.055
        for s in(-1,1):
            I=[int(q*(n-1)) for q in(.775,.70,.60,.50,.42,.36)];P=[C[I[0]]+X*s*.072+N[I[0]]*-.05,C[I[0]]+X*s*.072+N[I[0]]*.020]+[C[i]+X*s*lerp(.072,.028,j/5)+N[i]*(.040+.006*j) for j,i in enumerate(I[1:],1)]+[hip+X*s*.012];sweep(M,bm,spline(P,44),rrect(.048,.0035,.001,2),X);q=C[I[2]]+X*s*.058+N[I[2]]*.045;box(M,'steel',q,(.058,.030,.006),.003,np.stack([X,T[I[2]],N[I[2]]],1))
            a=int(.33*(n-1));sweep(M,bm,spline([C[a]+X*s*(W[a]-.004)+N[a]*.06,C[a]+X*s*W[a]*.75+N[a]*.068,hip+X*s*.03],20),rrect(.044,.0035,.001,2),T[a])
        a=int(.30*(n-1));sweep(M,bm,spline([C[int(.16*(n-1))]+N[int(.16*(n-1))]*.034,C[int(.23*(n-1))]+N[int(.23*(n-1))]*.044,hip],14),rrect(.042,.0035,.001,2),X);lathe(M,'steel',[(.0001,.013),(.016,.012),(.026,.009),(.028,.004),(.028,-.004)],hip,N[a],28);lathe(M,'red',[(.0001,.016),(.010,.0155),(.012,.013)],hip,N[a],18)
    if txt:
        k=int(.905*(n-1));R=np.stack([X*-1,T[k],N[k]],1);R=R if np.linalg.det(R)>0 else np.stack([X,T[k],N[k]],1);R=np.stack([-X,T[k],np.cross(-X,T[k])],1) if (np.cross(-X,T[k])@N[k])>0 else np.stack([X,T[k],np.cross(X,T[k])],1);text(M,txt,'DINKA',C[k]+N[k]*.0285,R,w=.105,h=.022,depth=.0015)
        R2=np.stack([-R[:,0],R[:,1],-R[:,2]],1);k=int(.80*(n-1));text(M,txt,'DINKA RACING',C[k]-N[k]*.0085-T[k]*.05*0,np.stack([-R[:,0],T[k],np.cross(-R[:,0],T[k])],1),w=.17,h=.024,depth=.0015)
    # Konsolen + Schienen
    for s in(-1,1):
        x=s*.215;P=poly([(.16,.045),(-.30,.045),(-.31,.155),(-.24,.165),(-.12,.10),(.05,.105),(.14,.205),(.18,.195)],.012);extr(M,frame,P,.005,(x,0,0),YZ,.001)
        for y,z in((-.27,.135),(.145,.17)):bolt(M,(x+s*.003,y,z),(s,0,0),.008,'steel')
        box(M,'steel',(x-s*.012,-.07,.036),(.035,.56,.022),.004)
    for y in(.12,-.24):box(M,frame,(0,y,.052),(.44,.04,.008),.002)
def seats(*a,**k):
    def f(M):
        for x in(-.336,.336):N=Mesh();seat(N,x,*a,**k);M.join(N.map(lambda p:p+A(x,0,0)))
    return f
SE=lambda n,l,*a,**k:P1('SEATS',n,l,seats(*a,**k),['misc_j'])
SE('se_black','Schalensitze Schwarz','gloss','fabric','belt');SE('se_red','Schalensitze Rot','gloss','fabricr','belt','fabric');SE('se_blue','Schalensitze Blau','gloss','fabricb','beltb','fabric');SE('se_c','Carbon-Schalensitze Alcantara','carbon','alcan','belt');SE('se_c_r','Carbon-Schalensitze Rot','carbon','fabricr','belt','alcan');SE('se_p','Schalensitze lackiert','paint','fabric','belt');SE('se_l','Sport-Schalensitze Leder','plastic','leather',None,txt='red',half=True);SE('se_lr','Sport-Schalensitze Leder rot','plastic','leatherr',None,'leather',half=True)
# ================================================================ Lenkraeder
WC=A(-.3357,.155,.520);WN=unit(A(0,-.956,.2934));WX=A(1,0,0);WY=np.cross(WN,WX);WR=np.stack([WX,WY,WN],1)
W=lambda p:np.asarray(p,float)@WR.T+WC
def rimw(M,mat,R=.158,r=.0135,flat=0,dish=0.,grips=None,mark='red',ov=1.):
    a=np.linspace(0,2*np.pi,97)[:-1];x=R*np.cos(a);y=R*np.sin(a)*ov
    if flat:y=np.maximum(y,-R*flat);y=y+0
    c=np.c_[x,y,np.zeros(96)]
    if flat:c=np.stack([np.interp(np.linspace(0,1,97)[:-1],np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.r_[c,c[:1]],axis=0),axis=1))]/np.linalg.norm(np.diff(np.r_[c,c[:1]],axis=0),axis=1).sum(),np.r_[c[:,k],c[0,k]]) for k in range(3)],1);c=np.stack([gaussian_filter1d(c[:,k],1.3,mode='wrap') for k in range(3)],1)
    c=c+A(0,0,dish);sec=np.c_[1.05*r*np.cos(np.linspace(0,2*np.pi,17)[:-1]),r*np.sin(np.linspace(0,2*np.pi,17)[:-1])]
    if grips:
        ang_=np.degrees(np.arctan2(c[:,1],c[:,0]));g=(np.abs(np.abs(ang_)-0)<52)|(np.abs(np.abs(ang_)-180)<52);idx=np.arange(96)
        sweep(M,mat,W(c),sec,WN,True)
        for s in(1,-1):
            sel=np.where((c[:,0]*s>0)&(np.abs(ang_ if s>0 else np.where(ang_>0,180-ang_,-180-ang_))<48))[0];th=np.arctan2(c[sel,1],c[sel,0]*s);sel=sel[np.argsort(th)];sweep(M,grips,W(c[sel]),sec*1.09,WN)
    else:sweep(M,mat,W(c),sec,WN,True)
    if mark:
        i=np.argsort(-c[:,1])[:5];i=i[np.argsort(c[i,0])];sweep(M,mark,W(c[i]),sec*1.045,WN)
    # Naht innen
    k=c*A(.0,.0,1)+c*A(1-(r*1.03)/R,1-(r*1.03)/R,0);tube(M,'red' if mark=='red' else 'black',W(k),.0009,5,True) if False else None
    return c
def hub(M,dish,mat='black',l=.11):
    lathe(M,mat,[(.0001,-.004),(.037,-.004),(.040,-.008),(.034,-.045),(.032,-.05)],W((0,0,dish*0)),WN,32);lathe(M,'rubber',[(.036+.004*(k%2),-.05-.010*k) for k in range(8)],W((0,0,0)),WN,32)
    for k in range(6):q=k*np.pi/3;bolt(M,W((.026*np.cos(q),.026*np.sin(q),-.0038+.001)),WN,.0042,'steel',False)
def horn(M,txt='D',mat='red'):lathe(M,'gloss',[(.0001,.0045),(.016,.004),(.0195,.002),(.020,-.004)],W((0,0,0)),WN,32);logo(M,W((0,0,.0040)),WR,.026,.0016)
def spoke(M,mat,ang_,R,dish,w0=.022,w1=.014,holes=3,th=.004):
    a=np.radians(ang_);d=A(np.cos(a),np.sin(a),0);t=np.linspace(0,1,14);r=lerp(.026,R-.004,t);z=dish*smooth(.25,.95,t)-.004*(1-t);c=np.c_[d[0]*r,d[1]*r,z];side=A(-d[1],d[0],0);w=lerp(w0,w1,smooth(0,.6,t));S=np.stack([c+side*(w*u)[:,None] for u in np.linspace(-1,1,5)],1);S=S@WR.T+WC;N=gridn(S);N=np.where((N@WN)[...,None]<0,-N,N);shell(M,mat,S,th,N,ang=35)
    for k in range(holes):q=.36+.18*k;p=np.stack([np.interp(q,t,c[:,j]) for j in range(3)]);i=int(q*13);lathe(M,'black',[(.0001,.0004),(.0062-.0006*k,.0004)],p@WR.T+WC+N[i,2]*0,N[i,2],18)
def sw(M,rm='alcan',sp='gloss',dish=.03,flat=0,mark='red',grips=None,sa=(0,180,270),R=.158,holes=3,**k):rimw(M,rm,R,flat=flat,dish=dish,grips=grips,mark=mark);[spoke(M,sp,a,R if a!=270 or not flat else R*flat,dish,holes=holes) for a in sa];hub(M,dish);horn(M)
ST=lambda n,l,f:P1('STEERING',n,l,f,['steeringwheel'],bone='steeringwheel')
ST('st_race','Rennlenkrad Alcantara',lambda M:sw(M));ST('st_dish','Drift-Lenkrad tief geschüsselt',lambda M:sw(M,'leather','red',.062,mark='yellow'));ST('st_flat','Sportlenkrad abgeflacht',lambda M:sw(M,'leather','plastic',.022,flat=.80,grips='alcan'))
def wood(M):sw(M,'wood','chrome',.034,mark=None,sa=(0,180,270))
ST('st_wood','Klassik-Holzlenkrad',wood);ST('st_p','Tuninglenkrad in Sekundärfarbe',lambda M:sw(M,'leather','paint2',.045,mark='white',sa=(20,160,270)))
def gtw(M):
    # Butterfly mit Display
    for s in(-1,1):
        c=np.array([(s*.075,.075,.004),(s*.115,.078,.004),(s*.142,.055,.004),(s*.150,.0,.004),(s*.140,-.055,.004),(s*.112,-.078,.004),(s*.075,-.072,.004)]);sweep(M,'alcan',W(spline(c,30)),np.c_[.017*np.cos(np.linspace(0,2*np.pi,17)[:-1]),.0145*np.sin(np.linspace(0,2*np.pi,17)[:-1])],WN)
    extr(M,'carbon',poly([(-.10,.080),(.10,.080),(.125,.045),(.118,-.02),(.105,-.078),(.045,-.088),(-.045,-.088),(-.105,-.078),(-.118,-.02),(-.125,.045)],.014,4),.012,W((0,0,-.002)),WR,.002)
    u=lambda x,y:(x/1024,y/1024);box(M,'gloss',W((0,.034,.0055)),(.118,.062,.006),.003,WR);M.add('gauge',W(A((-.054,.007,.0089),(.054,.007,.0089),(.054,.061,.0089),(-.054,.061,.0089))),[[0,1,2],[0,2,3]],[u(590,880),u(1010,880),u(1010,360),u(590,360)])
    for i,(x,y,m) in enumerate(((-.090,.055,'red'),(.090,.055,'blue'),(-.094,.028,'yellow'),(.094,.028,'white'),(-.096,.0,'purple'),(.096,.0,'gold'),(-.088,-.030,'white'),(.088,-.030,'red'))):lathe(M,'black',[(.0095,.004),(.0095,.0075),(.0080,.0085),(.0072,.0075)],W((x,y,0)),WN,20);lathe(M,m,[(.0001,.0100),(.0055,.0097),(.0068,.0085),(.0070,.005)],W((x,y,0)),WN,20)
    for x in(-.045,0,.045):lathe(M,'alu',[(.0001,.016),(.0085,.0155),(.010,.014),(.0105,.004)],W((x,-.040,0)),WN,24);box(M,'white',W((x,-.0345,.0157)),(.0015,.006,.001),.0002,WR)
    text(M,'white','DINKA',W((0,-.068,.004)),WR,w=.055,h=.010,depth=.0008);hub(M,0)
    for s in(-1,1):extr(M,'carbon',poly([(s*.05,-.02),(s*.135,-.012),(s*.138,.04),(s*.05,.03)],.008),.003,W((0,0,-.030)),WR,.0008)
ST('st_gt','GT3-Lenkrad mit Display',gtw)
# ================================================================ Schaltknauf
KP=A(0,.130,.300);KD=unit(A(0,-.10,1))
def knob(M,k):
    lathe(M,'steel',[(.0045,-.055),(.0045,.05)],KP,KD,16);o=KP+KD*.03
    if k=='ball':lathe(M,'white',[(.0001,.074)]+[(.023*np.sin(a),.051+.023*np.cos(a)) for a in np.linspace(.15,2.75,20)]+[(.008,.028)],o-KD*.0,KD,32);text(M,'black','6',o+KD*.0735,np.stack([A(1,0,0),np.cross(KD,A(1,0,0)),KD],1),h=.014,depth=.001)
    if k in('ti','red','alu'):lathe(M,{'ti':'ti','red':'red','alu':'alu'}[k],[(.0001,.080),(.012,.079),(.0155,.076),(.017,.070),(.017,.050),(.0145,.036),(.0125,.020),(.013,.006),(.0115,.0)],o,KD,36)
    if k=='wood':lathe(M,'wood',[(.0001,.078)]+[(.021*np.sin(a),.055+.023*np.cos(a)) for a in np.linspace(.15,2.6,16)]+[(.009,.020),(.0085,.0)],o,KD,32);lathe(M,'gold',[(.0092,.0),(.0105,.002),(.0105,.010),(.009,.012)],o,KD,24)
    if k=='skull':pass
    if k=='long':lathe(M,'alu',[(.0045,.0),(.007,.003),(.007,.09),(.0045,.093)],KP,KD,20);o=KP+KD*.085;lathe(M,'purple',[(.0001,.05),(.013,.049),(.016,.044),(.016,.012),(.012,.002),(.006,.0)],o,KD,30);[lathe(M,'black',[(.0162,z),(.0168,z+.0015),(.0162,z+.003)],o,KD,30) for z in(.016,.024,.032)]
    if k=='seq':tube(M,'carbon',spline([KP-KD*.06,KP+KD*.05,KP+KD*.12+A(-.02,0,0),KP+KD*.18+A(-.03,-.01,0)],24),.0065,14);q=KP+KD*.18+A(-.03,-.01,0);lathe(M,'alcan',[(.0001,.040),(.011,.037),(.014,.02),(.0145,-.01),(.011,-.03),(.006,-.034)],q,unit(KD+A(-.12,0,0)),26);lathe(M,'red',[(.0001,.044),(.005,.043),(.006,.038)],q,unit(KD+A(-.12,0,0)),16)
for n,l in(('ball','Schaltknauf Kugel weiß'),('ti','Schaltknauf Titan'),('red','Schaltknauf Rot eloxiert'),('alu','Schaltknauf Alu'),('wood','Schaltknauf Holz'),('long','Schalthebelverlängerung violett'),('seq','Sequenzieller Schalthebel')):P1('KNOB','kn_'+n,l,lambda M,n=n:knob(M,n),['misc_k'])
# ================================================================ Zusatzinstrumente
def dz(x,y,z0=.76):
    x,y=np.broadcast_arrays(np.asarray(x,float),np.asarray(y,float));H,N=B.ray(np.stack([x,y,np.full(x.shape,z0)],-1),(0,0,-1),'int');return H[...,2]
def gauge(M,k,o,n,r=.026,cup='gloss',ring='steel',up=(0,0,1)):
    """Rundinstrument k (0-2) mit Gehaeuse; n zeigt zum Fahrer"""
    n=unit(A(*n));X=unit(np.cross(up,n));Y=np.cross(n,X);o=A(*o);lathe(M,cup,[(.0001,-.040),(r*.75,-.038),(r*1.02,-.026),(r*1.10,-.006),(r*1.10,.0035),(r*1.02,.0055)],o,n,36);lathe(M,ring,[(r*1.03,.004),(r*1.02,.0062),(r*.965,.0055),(r*.945,.001)],o,n,36);a=np.linspace(0,2*np.pi,41)[:-1];cx=(170,512,854)[k];p=np.r_[[o+n*.0012],o+n*.0012+(X*np.cos(a)[:,None]+Y*np.sin(a)[:,None])*r*.96];uv=np.r_[[(cx/1024,170/1024)],np.c_[(cx+160*np.cos(a))/1024,(170-160*np.sin(a))/1024]];M.add('gauge',p,[[0,1+i,1+(i+1)%40] for i in range(40)],uv)
    q=np.radians((205,250,150)[k]);d=X*np.cos(q)+Y*np.sin(q);s=np.cross(n,d);M.add('red',[o+n*.0024-d*r*.15+s*r*.05,o+n*.0024-d*r*.15-s*r*.05,o+n*.0024+d*r*.72],[[1,2,0]]);lathe(M,'black',[(.0001,.0045),(r*.12,.004),(r*.13,.001)],o,n,14)
    return X,Y
EYE=A(-.33,-.42,.80)
def pod3(M):
    for k in range(3):
        x=(-.075,0,.075)[k];y=.40;z=float(dz(x,y))+.030;o=A(x,y,z);gauge(M,k,o,EYE*A(.45,1,1)-o,.027,'plastic');box(M,'plastic',(x,y+.012,z-.024),(.035,.03,.03),.006)
def pillar(M):
    for k in range(2):
        q=(.0,.42)[k];o=A(-.565,.355,.715)*(1-q)+A(-.515,.205,.815)*q;gauge(M,k,o,EYE-o,.0235,'plastic')
    tube(M,'plastic',spline([(-.60,.45,.625),(-.585,.40,.69),(-.555,.32,.745),(-.525,.23,.80)],20),.017,14)
def tach(M,x=-.20,y=.36):
    z=float(dz(x,y));o=A(x,y,z+.062);n=unit(EYE-o);X=unit(np.cross((0,0,1),n));Y=np.cross(n,X);r=.046;tube(M,'steel',[(x,y+.02,z),(x,y+.018,z+.03)],.006,12);lathe(M,'steel',[(.0001,.004),(.018,.0035),(.020,-.002)],(x,y+.02,z),(0,0,1),24);lathe(M,'gloss',[(.0001,-.050),(r*.8,-.048),(r*1.02,-.032),(r*1.08,-.004),(r*1.08,.004),(r*.99,.0065)],o,n,44);lathe(M,'chrome',[(r*1.0,.005),(r*.99,.0072),(r*.955,.006),(r*.94,.001)],o,n,44)
    a=np.linspace(0,2*np.pi,49)[:-1];p=np.r_[[o+n*.0012],o+n*.0012+(X*np.cos(a)[:,None]+Y*np.sin(a)[:,None])*r*.95];uv=np.r_[[(300/1024,620/1024)],np.c_[(300+270*np.cos(a))/1024,(620-270*np.sin(a))/1024]];M.add('gauge',p,[[0,1+i,1+(i+1)%48] for i in range(48)],uv);q=np.radians(222);d=X*np.cos(q)+Y*np.sin(q);s=np.cross(n,d);M.add('red',[o+n*.003-d*r*.18+s*r*.035,o+n*.003-d*r*.18-s*r*.035,o+n*.003+d*r*.80],[[1,2,0]]);lathe(M,'black',[(.0001,.006),(r*.10,.0055),(r*.11,.001)],o,n,16)
    o2=o+X*r*1.35+Y*r*.55;lathe(M,'gloss',[(.0001,-.035),(.012,-.033),(.0155,-.015),(.0155,.004),(.0135,.005)],o2,n,24);lathe(M,'red',[(.0001,.0045),(.009,.004),(.0133,.001)],o2,n,24)
P1('DASH','da_pod','Dreifach-Instrumente Mitte',pod3);P1('DASH','da_pil','A-Säulen-Instrumente',pillar);P1('DASH','da_tach','Drehzahlmesser mit Schaltblitz',tach)
def allg(M):pod3(M);pillar(M);tach(M)
P1('DASH','da_all','Alle Zusatzinstrumente',allg)
def display(M,o,w=.17,h=.105,tilt=.32,mat='gloss'):
    n=unit(A(0,-math.cos(tilt),math.sin(tilt)));X=A(1,0,0);Y=np.cross(n,X);R=np.stack([X,Y,n],1);o=A(*o);box(M,mat,o-n*.008,(w,h,.018),.006,R);u=lambda x,y:(x/1024,y/1024);p=A((-w/2+.006,-h/2+.007,.0014),(w/2-.006,-h/2+.007,.0014),(w/2-.006,h/2-.007,.0014),(-w/2+.006,h/2-.007,.0014))@R.T+o;M.add('gauge',p,[[0,1,2],[0,2,3]],[u(590,880),u(1010,880),u(1010,360),u(590,360)])
    for i in range(9):lathe(M,('lwhite','yellow','red')[i//3] if i//3 else 'white',[(.0001,.0045),(.0028,.004),(.0034,.001)],o+R@A(lerp(-w*.36,w*.36,i/8),h/2+.004,.0),n,10)
    box(M,mat,o-n*.007+Y*(h/2+.004),(w*.86,.012,.014),.004,R)
P1('DIAL','di_race','Digitales Renndisplay Fahrer',lambda M:(display(M,(-.336,.325,.655),.150,.088,.25),tube(M,'black',[(-.336,.345,.61),(-.336,.34,.64)],.008,12)))
P1('DIAL','di_mid','Großes Display Mittelkonsole',lambda M:display(M,(0,.238,.535),.20,.125,.12,'carbon'))
# ================================================================ Armaturenbrett-Bezug
def dcover(M,mat):
    x=np.linspace(-.60,.66,86);t=np.linspace(0,1,26);X,T=np.meshgrid(x,t,indexing='ij');Y=.60-.26*T;Z=dz(X,Y,.76);ok=np.isfinite(Z)&(Z>.585);Z=np.where(ok,Z,np.nan);Z=fillnan(fillnan(Z,1),0);Z=gaussian_filter1d(gaussian_filter1d(Z,.7,axis=0),.7,axis=1);P=np.stack([X,Y,Z+.0032],-1);p,f=grid(P);w=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);f=f if w[:,2].sum()>0 else f[:,::-1];k=ok.ravel()[f].all(1);M.add(mat,p,f[k])
P1('TRIM_A','tr_alc','Armaturenbrett Alcantara',lambda M:dcover(M,'alcan'));P1('TRIM_A','tr_c','Armaturenbrett Carbon',lambda M:dcover(M,'carbon'));P1('TRIM_A','tr_r','Armaturenbrett Leder rot',lambda M:dcover(M,'leatherr'));P1('TRIM_A','tr_p','Armaturenbrett in Wagenfarbe',lambda M:dcover(M,'paint'))
# ================================================================ Deko
def ell(M,mat,o,r,n=(18,12),R=np.eye(3)):
    a=np.linspace(0,np.pi,n[1]);b=np.linspace(0,2*np.pi,n[0],endpoint=False);P=np.stack([np.stack([np.sin(q)*np.cos(b)*r[0],np.sin(q)*np.sin(b)*r[1],np.full(len(b),np.cos(q)*r[2])],-1) for q in a])@np.asarray(R).T+A(*o);p,f=grid(P,cv=True);M.add(mat,p,outward(p,f,A(*o)))
def duck(M,x=.12,y=.40):
    z=float(dz(x,y));ell(M,'yellow',(x,y,z+.018),(.020,.027,.018));ell(M,'yellow',(x,y-.013,z+.045),(.0145,.0145,.0140));ell(M,'red',(x,y-.029,z+.042),(.0075,.009,.0028));ell(M,'yellow',(x,y+.026,z+.026),(.010,.012,.008))
    for s in(-1,1):ell(M,'black',(x+s*.0068,y-.0245,z+.050),(.0024,.0024,.0030),(10,8));ell(M,'yellow',(x+s*.019,y+.003,z+.021),(.006,.017,.010))
def daruma(M,x=.12,y=.40):
    z=float(dz(x,y));ell(M,'red',(x,y,z+.030),(.029,.028,.031),(28,18));ell(M,'white',(x,y-.0135,z+.034),(.020,.0165,.016),(22,14))
    for s in(-1,1):ell(M,'black',(x+s*.0085,y-.0290,z+.037),(.0045,.0022,.0050),(12,8));tube(M,'black',spline([(x+s*.004,y-.0295,z+.0455),(x+s*.010,y-.0275,z+.048),(x+s*.016,y-.022,z+.045)],8),.0014,6)
    for q in(-1,0,1):tube(M,'gold',spline([(x+q*.010,y-.0245,z+.014),(x+q*.012,y-.0235,z+.009),(x+q*.013,y-.020,z+.005)],8),.0012,6)
MX=A(0,.075,.80)
def mirp():
    H,N=B.ray(A((0,-.4,.83)),A(0,1,0),'all');return H[0]
def hang(M,mat='black',l=.055):tube(M,mat,[MX+A(0,0,.012),MX-A(0,0,l)],.0011,6);return MX-A(0,0,l)
def dice(M):
    for s,l,m in((-1,.055,'white'),(1,.078,'red')):
        tube(M,'black',[MX+A(s*.004,0,.014),MX+A(s*.018,0,-l+.018)],.0010,6);o=MX+A(s*.022,0,-l);R=np.array([[.83,-.55,0],[.55,.83,0],[0,0,1]])@np.array([[1,0,0],[0,.92,-.39],[0,.39,.92]]);box(M,m,o,(.036,.036,.036),.005,R)
        for ax in range(3):
            for sg in(-1,1):
                d=np.eye(3)[ax]*sg;u=np.eye(3)[(ax+1)%3];v=np.eye(3)[(ax+2)%3];k=ax*2+(sg>0);dots={0:[(0,0)],1:[(-1,-1),(1,1),(-1,1),(1,-1),(0,0)],2:[(-1,-1),(1,1)],3:[(-1,-1),(1,1),(-1,1),(1,-1)],4:[(-1,-1),(1,1),(0,0)],5:[(-1,-1),(-1,0),(-1,1),(1,-1),(1,0),(1,1)]}[k]
                for a,b in dots:lathe(M,'black' if m=='white' else 'white',[(.0001,.0004),(.0032,.0003),(.0034,-.0002)],o+R@(d*.0181+(u*a+v*b)*.0095),R@d,12)
def omamori(M):
    q=hang(M,'red',.035);extr(M,'red',poly([(-.015,-.052),(.015,-.052),(.015,-.010),(.009,0),(-.009,0),(-.015,-.010)],.003),.007,q,XZ,.002);box(M,'gold',q+A(0,-.004,-.031),(.017,.001,.032),.0004,XZ);logo(M,q+A(0,-.0045,-.031),XZ,.015,.0006);ell(M,'white',q+A(0,-.002,.004),(.006,.004,.005),(12,8))
def fresh(M):
    q=hang(M,'white',.030);extr(M,'red',np.c_[.024*np.cos(np.linspace(0,2*np.pi,37)[:-1]),-.026+.024*np.sin(np.linspace(0,2*np.pi,37)[:-1])],.002,q,XZ,.0004);logo(M,q+A(0,-.0010,-.026),XZ,.036,.0006,'black','white')
def phone(M):
    x,y=.105,.335;z=float(dz(x,y));tube(M,'black',spline([(x,y,z),(x,y-.012,z+.03),(x,y-.02,z+.045)],10),.006,12);lathe(M,'black',[(.0001,.008),(.022,.007),(.026,-.001)],(x,y,z),(0,0,1),24);n=unit(A(-.35,-.9,.18));X=unit(np.cross((0,0,1),n));Y=np.cross(n,X);R=np.stack([X,Y,n],1);o=A(x,y-.026,z+.078);box(M,'gloss',o,(.052,.104,.008),.004,R);box(M,'lens',o+n*.0042,(.047,.098,.0008),.0003,R);[box(M,'black',o-n*.002+X*s*.028-Y*.01,(.006,.03,.018),.002,R) for s in(-1,1)];text(M,'red','DINKA GPS',o+n*.0048+Y*.03,R,w=.034,h=.008,depth=.0002)
def trophy(M):
    x,y=.36,.46;z=float(dz(x,y));box(M,'gloss',(x,y,z+.010),(.040,.040,.020),.003);lathe(M,'gold',[(.012,.020),(.005,.026),(.004,.038),(.010,.045),(.019,.060),(.021,.078),(.0195,.078),(.017,.062),(.0001,.050)],(x,y,z),(0,0,1),32);[tube(M,'gold',spline([(x+s*.019,y,z+.072),(x+s*.032,y,z+.068),(x+s*.028,y,z+.054),(x+s*.014,y,z+.050)],12),.0018,8) for s in(-1,1)]
for n,l,f in(('dice','Würfel am Spiegel',dice),('oma','Glücksbringer am Spiegel',omamori),('fresh','Dinka-Duftscheibe',fresh),('duck','Gummiente',duck),('dar','Daruma-Figur',daruma),('phone','Handyhalter mit Navi',phone),('troph','Rennpokal',trophy)):P1('ORNAMENT','or_'+n,l,f)
P1('ORNAMENT','or_all','Komplettes Deko-Paket',lambda M:(dice(M),duck(M,.20,.42),daruma(M,-.13,.44),phone(M),trophy(M)))
# ================================================================ Tueren innen: Schlaufen
def straps(M,mat):
    for s in(-1,1):
        P=[]
        for y,z in((-.02,.335),(-.36,.36)):H,N=B.ray(A((-.40,y,z)).reshape(1,3),A(-1,0,0),'int');H=H*A(-s,1,1);P.append(H[0]);bolt(M,H[0]-A(s*.004,0,0),(-s,0,0),.007,'steel')
        a,b=P;m=(a+b)/2-A(s*.045,0,.012);sweep(M,mat,spline([a-A(s*.002,0,0),lerp(a,m,.5)-A(s*.016,0,0),m,lerp(b,m,.5)-A(s*.016,0,0),b-A(s*.002,0,0)],26),rrect(.030,.0035,.0012,2),(0,0,1))
for c,l in(('belt','rot'),('beltb','blau')):P1('DOORSP','do_'+c,'Türschlaufen '+l,lambda M,c=c:straps(M,c),bone='door_dside_f',split='door_pside_f')
# ================================================================ Plaketten Beifahrerseite
def plaq(M,mat,t1,t2,tm='black'):
    H,N=B.ray(A((.33,-.05,.50)),A(0,1,0),'int');Z=np.arange(.47,.55,.01);h,_=B.ray(np.c_[np.full(8,.33),np.full(8,-.05),Z[:8]],A(0,1,0),'int');sl=np.polyfit(Z[:8],fillnan(h[:,1:2])[:,0],1)[0];Y=unit(A(0,sl,1));X=A(1,0,0);n=np.cross(X,Y);R=np.stack([X,Y,n],1);o=A(.33,H[0,1],.505)+n*.002;box(M,mat,o,(.15,.044,.004),.0015,R);text(M,tm,t1,o+n*.002+Y*.007,R,w=.115,h=.013,depth=.0008);text(M,tm,t2,o+n*.002-Y*.011,R,w=.09,h=.008,depth=.0008)
    for a in(-1,1):
        for b in(-1,1):bolt(M,o+X*a*.068+Y*b*.016+n*.002,n,.0024,'steel',False)
for n,l,a in(('alu','Plakette Alu „Dinka SRE“',('alu','DINKA SRE','LOS SANTOS')),('gold','Plakette Gold „Limited“',('gold','DINKA SRE','LIMITED 07/86')),('red','Plakette „Dinka Racing“',('red','DINKA RACING','MOTORSPORT','white'))):P1('PLAQUE','pl_'+n,l,lambda M,a=a:plaq(M,*a))
# ================================================================ Audio auf der Hutablage
def spk(M,o,n,r=.075,ring='alu',cone='black',dust='gloss'):
    lathe(M,cone,[(r*1.12,-.004),(r*1.12,.004),(r*1.06,.007),(r*.98,.006)],o,n,40);lathe(M,'rubber',[(r*.98,.004),(r*.93,.0095),(r*.86,.0095),(r*.82,.004)],o,n,40);lathe(M,cone if cone!='black' else 'plastic',[(r*.82,.004),(r*.30,-.018)],o,n,40);lathe(M,dust,[(.0001,-.004),(r*.18,-.007),(r*.30,-.0175)],o,n,30);lathe(M,ring,[(r*1.10,.0042),(r*1.09,.0085),(r*1.03,.0088),(r*1.02,.005)],o,n,40)
    n=unit(A(*n));X=unit(np.cross((0,1,.01),n));Y=np.cross(n,X)
    for k in range(6):q=k*np.pi/3+.3;bolt(M,A(*o)+(X*np.cos(q)+Y*np.sin(q))*r*1.065+n*.0082,n,.0035,'steel',False)
def shelfz(x,y):H,N=B.ray(np.array([[x,y,.735]]),(0,0,-1),'nohood');return H[0,2]
def ice(M,big=False):
    for s in(-1,1):o=A(s*.36,-1.47,shelfz(s*.36,-1.47)+.006);spk(M,o,(0,.05,1),.082,'alu','black');o=A(s*.19,-1.49,shelfz(s*.19,-1.49)+.004);spk(M,o,(0,.05,1),.045,'red')
P1('ICE','ic_shelf','Lautsprecher Hutablage',ice)
