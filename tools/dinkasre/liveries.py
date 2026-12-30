"""Folierungen 2048x2048 (links / rechts / oben), durchsichtig wo der Lack zu sehen bleibt"""
import sys,os
import numpy as np,cv2
from PIL import Image,ImageDraw,ImageFont
R=os.path.dirname(os.path.abspath(__file__));sys.argv=['x'];F=R+'/../fonts/';KR=F+'krona-one.ttf';MI=F+'michroma.ttf'
src=open(R+'/textures2.py').read();ns={'__file__':R+'/textures2.py'};exec(src[:src.index("T={}\n")],ns);mask,emblem=ns['mask'],ns['emblem']
S=2;K=470*S;M=344*S;N=2048*S
class L:
    def __init__(s):s.im=Image.new('RGBA',(N,N),(0,0,0,0));s.d=ImageDraw.Draw(s.im)
    def pl(s,P,side):return [(((2.15-y)*K,(1.06-z)*K) if side==0 else ((y+2.15)*K,640*S+(1.06-z)*K)) for y,z in P]
    def pt(s,P):return [((y+3.1)*M,1280*S+(x+1.1)*M) for y,x in P]
    def side(s,P,c):
        for k in(0,1):s.d.polygon(s.pl(P,k),fill=c)
    def top(s,P,c,mir=True):
        s.d.polygon(s.pt(P),fill=c)
        if mir:s.d.polygon(s.pt([(y,-x) for y,x in P]),fill=c)
    def _paste(s,m,c,xy):s.im.paste(Image.new('RGBA',m.size,c),(int(xy[0]-m.width/2),int(xy[1]-m.height/2)),m)
    def tside(s,t,y,z,w,h,c,font=KR,shear=0.,rot=0,ol=None):
        m=mask(t,font,shear=shear) if isinstance(t,str) else t;k=min(w*K/m.width,h*K/m.height);m=m.resize((max(1,int(m.width*k)),max(1,int(m.height*k))),Image.LANCZOS)
        for sd in(0,1):
            q=m.rotate(rot if sd==0 else -rot,expand=True,resample=Image.BICUBIC) if rot else m;xy=s.pl([(y,z)],sd)[0]
            if ol:
                b=Image.fromarray(cv2.dilate(np.pad(np.array(q),12*S),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9*S,9*S))));s._paste(b,ol,xy)
            s._paste(q,c,xy)
    def ttop(s,t,y,x,w,h,c,back=False,font=KR,shear=0.,ol=None):
        m=mask(t,font,shear=shear) if isinstance(t,str) else t;k=min(w*M/m.width,h*M/m.height);m=m.resize((max(1,int(m.width*k)),max(1,int(m.height*k))),Image.LANCZOS).rotate(-90 if back else 90,expand=True)
        if ol:b=Image.fromarray(cv2.dilate(np.pad(np.array(m),10*S),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(7*S,7*S))));s._paste(b,ol,s.pt([(y,x)])[0])
        s._paste(m,c,s.pt([(y,x)])[0])
    def eside(s,y,z,w):
        e=emblem(int(w*K))
        for sd in(0,1):x=s.pl([(y,z)],sd)[0];s.im.alpha_composite(e,(int(x[0]-e.width/2),int(x[1]-e.height/2)))
    def etop(s,y,x,w,back=False):e=emblem(int(w*M)).rotate(-90 if back else 90,expand=True);q=s.pt([(y,x)])[0];s.im.alpha_composite(e,(int(q[0]-e.width/2),int(q[1]-e.height/2)))
    def number(s,n,y=-.02,z=.36,c=(15,15,15,255),bg=(245,245,245,255),r=.17):
        for sd in(0,1):x=s.pl([(y,z)],sd)[0];s.d.rounded_rectangle((x[0]-r*1.2*K,x[1]-r*K,x[0]+r*1.2*K,x[1]+r*K),r*.35*K,fill=bg)
        s.tside(n,y,z,.30,.21,c,shear=.12)
    def save(s,n):
        im=s.im.resize((2048,2048),Image.LANCZOS);a=np.array(im);al=a[...,3];m=(al>8).astype(np.uint8);rgb=a[...,:3].copy();r=rgb.copy() # Farbe ueber den Rand ziehen, damit keine dunklen Saeume entstehen
        k=np.ones((3,3),np.uint8);cur=m.copy();val=(rgb.astype(np.float32)*m[...,None])
        for _ in range(6):
            w=cv2.blur(cur.astype(np.float32),(3,3));v=cv2.blur(val,(3,3));nw=(cur==0)&(w>0);val[nw]=v[nw]/w[nw][:,None];cur[nw]=1
        a[...,:3]=np.clip(val,0,255);Image.fromarray(a.astype(np.uint8)).save(f'{R}/tex2/liv/{n}.png')
W=(245,245,245,255);BK=(14,14,16,255);RD=(200,18,24,255)
def sponsors(l,c=W,names=('ATOMIC','XERO','FUKARU'),z=.10,y0=1.72):
    for k,n in enumerate(names):l.tside(n,y0-.0,.24-k*.065,.26,.045,c)
def motorsport():
    l=L();l.side([(2.2,.10),(2.2,-.3),(-2.2,-.3),(-2.2,.62),(-1.2,.40),(.8,.12)],BK);l.side([(2.2,.135),(2.2,.10),(.8,.12),(-1.2,.40),(-2.2,.62),(-2.2,.70),(-1.2,.45),(.8,.15)],RD);l.side([(2.2,.165),(2.2,.145),(.8,.165),(-1.2,.47),(-2.2,.725),(-2.2,.745),(-1.2,.49),(.8,.18)],W)
    l.top([(3,.12),(-3,.12),(-3,.34),(3,.34)],BK);l.top([(3,.36),(-3,.36),(-3,.42),(3,.42)],RD);l.number('07',y=.30,z=.36,r=.14);l.tside('DINKA',-.42,.12,.72,.13,W);l.tside('ATOMIC',1.695,.02,.19,.04,W);l.tside('XERO',1.695,-.045,.19,.04,W);l.tside('MOTORSPORT',-.42,-.03,.60,.05,W);l.ttop('DINKA',1.35,0,.22,.2,RD);l.etop(1.62,0,.17);l.ttop('07',-.35,0,.2,.3,RD);l.ttop('SRE',-1.62,0,.2,.09,RD,True);return l
def redwood():
    l=L();l.side([(2.2,.6),(2.2,-.3),(.9,-.3),(.2,1.1),(1.0,1.1)],RD);l.side([(.78,-.3),(.70,-.3),(0,1.1),(.08,1.1)],RD);l.side([(.60,-.3),(.56,-.3),(-.14,1.1),(-.10,1.1)],RD);l.side([(-1.1,-.3),(-2.2,-.3),(-2.2,.9),(-1.7,.9)],RD)
    l.top([(3,0),(3,.9),(1.05,.9),(.70,0)],RD);l.top([(.92,.9),(.84,.9),(.49,0),(.57,0)],RD);l.top([(-1.6,0),(-1.35,.95),(-3,.95),(-3,0)],RD);l.tside('REDWOOD',-.36,.14,.90,.14,RD,ol=W);l.number('88',y=.02,z=.44,c=RD,r=.13);l.ttop('REDWOOD',1.45,0,.95,.14,W);l.tside('ATOMIC',1.695,.02,.19,.04,W);l.tside('FUKARU',1.695,-.045,.19,.04,W);l.tside('DINKA',-1.845,.10,.20,.05,W);l.ttop('DINKA',-1.62,0,.32,.08,W,True);return l
def sprunk():
    l=L();G=(30,160,50,255);LG=(150,220,40,255);l.side([(2.2,.35),(2.2,-.3),(-2.2,-.3),(-2.2,.95),(-1.5,.70),(-.6,.28),(.6,.12)],G)
    rng=np.random.default_rng(4);
    for k in range(95):
        y=rng.uniform(-2.0,1.9);z=.12+max(0,(.6-y))*.24+rng.normal(0,.055);r=rng.uniform(.006,.030)
        for sd in(0,1):p=l.pl([(y,z)],sd)[0];l.d.ellipse((p[0]-r*K,p[1]-r*K,p[0]+r*K,p[1]+r*K),fill=LG if k%2 else W)
    l.top([(3,.40),(3,.95),(-3,.95),(-3,.40),(-1,.55),(1,.55)],G);l.top([(3,.36),(3,.40),(1,.55),(-1,.55),(-3,.40),(-3,.36),(-1,.51),(1,.51)],LG);l.tside('SPRUNK',-.10,.16,1.05,.20,W,shear=.18,ol=(10,60,20,255));l.ttop('SPRUNK',1.4,0,.72,.18,G,shear=.18,ol=W);l.tside('DINKA',1.695,-.02,.19,.05,W);l.ttop('SPRUNK',-1.62,0,.6,.1,G,True,shear=.18,ol=W);return l
def ecola():
    l=L();l.side([(2.2,1.1),(2.2,-.3),(-2.2,-.3),(-2.2,1.1)],(190,12,20,255));l.top([(3.1,-1.1),(3.1,1.1),(-3.1,1.1),(-3.1,-1.1)],(190,12,20,255),False)
    y=np.linspace(2.2,-2.2,90);c=.23+.13*np.sin(y*1.7+.4);t=.045+.030*np.cos(y*1.3);l.side(list(zip(y,c+t))+list(zip(y[::-1],(c-t)[::-1])),W);c=c-.13;l.side(list(zip(y,c+.012))+list(zip(y[::-1],(c-.012)[::-1])),W)
    x=.42*np.sin(y*1.1);l.top(list(zip(y,x+.07))+list(zip(y[::-1],(x-.07)[::-1])),W,False);l.tside('eCOLA',-.05,.47,.70,.17,W,shear=.22);l.ttop('eCOLA',1.38,-.0,.70,.20,W,shear=.22,ol=(120,6,12,255));l.tside('DINKA',1.695,-.02,.19,.05,W);l.ttop('eCOLA',-1.62,0,.5,.10,W,True,shear=.22);return l
def globe():
    l=L();B=(16,58,150,255);O=(245,120,10,255);l.side([(2.2,1.1),(2.2,.30),(-.2,.30),(-1.2,1.1)],B);l.side([(2.2,.29),(2.2,.20),(-.30,.20),(-1.45,1.1),(-1.24,1.1),(-.21,.29)],O);l.side([(2.2,.185),(2.2,.165),(-.35,.165),(-1.55,1.1),(-1.50,1.1),(-.33,.185)],W)
    l.top([(3,0),(3,1.1),(-1.0,1.1),(-1.4,0)],B);l.top([(-1.42,0),(-1.02,1.1),(-1.22,1.1),(-1.62,0)],O);l.number('43',y=.0,z=.42,r=.14);l.tside('GLOBE OIL',-.40,.06,.85,.11,B);l.ttop('GLOBE',1.22,0,.7,.16,W);l.ttop('OIL',1.45,0,.3,.12,O);l.tside('RON',1.695,.0,.18,.06,B);l.tside('JACKAL RACING',-.40,-.05,.55,.05,B);l.ttop('43',-.4,0,.3,.3,W);l.ttop('DINKA',-1.75,0,.3,.07,B,True);return l
def drift():
    l=L();P=[(255,40,150),(140,30,230),(0,200,235),(250,250,250)];rng=np.random.default_rng(11)
    for k in range(80):
        y=rng.uniform(-2.2,1.4);z=rng.uniform(-.3,.1)+max(0,-y+.3)*.24;w=rng.uniform(.25,.8);h=rng.uniform(.03,.13);c=P[k%4 if k%7 else 3]+(255,);l.side([(y,z),(y-w,z+h*1.6),(y-w*.75,z+h*.2),(y-w*.4,z-h*.6)],c)
    for k in range(60):
        x=rng.uniform(.25,1.0);y=rng.uniform(-2.8,2.6);w=rng.uniform(.25,.7);h=rng.uniform(.03,.11);l.top([(y,x),(y-w,x-h*1.4),(y-w*.7,x+h*.3),(y-w*.3,x+h)],P[k%4]+(255,))
    l.tside('DINKA',-.08,.20,1.10,.20,W,shear=.2,ol=BK);l.ttop('SRE',1.38,0,.55,.2,W,shear=.2,ol=BK);l.tside('07',-1.55,.52,.3,.16,W,shear=.2,ol=BK);l.tside('ATOMIC',1.695,.0,.19,.04,W,ol=BK);l.ttop('DINKA',-1.62,0,.5,.1,W,True,shear=.2,ol=BK);return l
def stripes(c):
    l=L();l.top([(3.1,.07),(-3.1,.07),(-3.1,.30),(3.1,.30)],c);l.top([(3.1,.33),(-3.1,.33),(-3.1,.345),(3.1,.345)],c);l.side([(1.0,-.02),(-1.05,-.02),(-1.05,.04),(1.0,.04)],c);l.side([(1.0,.052),(-1.05,.052),(-1.05,.060),(1.0,.060)],c);l.tside('DINKA SRE',-.78,.085,.34,.035,c);return l
def panda():
    l=L();l.side([(2.2,.20),(2.2,-.3),(-2.2,-.3),(-2.2,.22),(-1.3,.20),(1.0,.18)],BK);l.top([(1.95,-.62),(1.95,.62),(.72,.70),(.72,-.70)],BK,False);l.tside('DINKA MOTOR SHOP',.0,.26,.95,.06,BK);l.top([(3.1,.95),(2.32,.95),(2.32,0),(3.1,0)],BK);l.top([(-3.1,1.0),(-2.62,1.0),(-2.62,0),(-3.1,0)],BK);return l
def atomic():
    l=L();Y=(250,200,0,255);l.side([(.9,-.3),(.9,.12),(-.6,.14),(-1.3,.55),(-2.2,.62),(-2.2,-.3)],BK)
    for k in range(9):y=.95-k*.16;l.side([(y,.14),(y-.07,.14),(y-.36,.80),(y-.29,.80)],Y if k%2==0 else BK)
    l.top([(3,.10),(3,.95),(1.7,.95),(.7,.10)],Y);l.top([(1.6,.95),(1.45,.95),(.45,.10),(.60,.10)],BK);l.top([(-1.3,.0),(-1.0,.95),(-3,.95),(-3,0)],BK);l.tside('ATOMIC',-.12,.055,.80,.085,Y);l.ttop('ATOMIC',1.38,0,.62,.13,BK,ol=Y);l.number('29',y=1.28-.0,z=.55,r=.0001) if 0 else None;l.ttop('ATOMIC',-1.62,0,.6,.10,Y,True);l.tside('DINKA',1.695,.0,.19,.05,BK);return l
LIV=[('liv_dinka','Dinka Motorsport',motorsport),('liv_redwood','Redwood Racing',redwood),('liv_sprunk','Sprunk',sprunk),('liv_ecola','eCola',ecola),('liv_globe','Globe Oil',globe),('liv_atomic','Atomic Reifen',atomic),('liv_drift','Drift Neon',drift),('liv_panda','Panda Zweifarbig',panda),('liv_str_b','Rallyestreifen Schwarz',lambda:stripes(BK)),('liv_str_w','Rallyestreifen Weiß',lambda:stripes(W))]
if __name__=='__main__':
    from multiprocessing import Pool
    os.makedirs(R+'/tex2/liv',exist_ok=True)
    def go(k):LIV[k][2]().save('dinkasre_'+LIV[k][0])
    with Pool(4) as p:p.map(go,range(len(LIV)),1)
    X=Image.new('RGB',(2100,840),(70,90,120))
    for k,(n,_,_) in enumerate(LIV):i=Image.open(f'{R}/tex2/liv/dinkasre_{n}.png').resize((415,415));X.paste(i,(k%5*420,k//5*420),i)
    X.save(R+'/view/liv.png')
