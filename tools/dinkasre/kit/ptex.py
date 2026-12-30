"""Texturen der Anbauteile -> ptex/png/*.png"""
import numpy as np,cv2,os
from PIL import Image,ImageDraw,ImageFont
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));O=R+'/ptex/png/';FD=R+'/../fonts/';rng=np.random.default_rng(7)
def sv(n,a,al=None):
    a=np.clip(a,0,255).astype(np.uint8);a=np.repeat(a[...,None],3,2) if a.ndim==2 else a
    if al is not None:a=np.dstack([a[...,:3],np.clip(al,0,255).astype(np.uint8)])
    Image.fromarray(a).save(O+n+'.png')
def nrm(n,h,k=2.,al=None):
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*k;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*k;v=np.dstack([-gx,gy,np.ones_like(h)]);v/=np.linalg.norm(v,axis=2,keepdims=True);sv(n,v*127.5+127.5,al)
def tile_noise(s,sig):
    a=rng.normal(size=(s,s));f=np.fft.fft2(a);y=np.fft.fftfreq(s)[:,None];x=np.fft.fftfreq(s)[None];g=np.exp(-2*(np.pi*sig)**2*(x*x+y*y));a=np.real(np.fft.ifft2(f*g));return a/a.std()
def solid(n,c,j=2.,s=64):sv(n,np.array(c,float)[None,None]+tile_noise(s,1.2)[...,None]*j)
# Carbon 2x2-Koeper: 512 px = 8 Faserbuendel
S=512;N=8;t=S//N;y,x=np.mgrid[:S,:S];i=x//t;j=y//t;warp=((i+j)%4<2);u=(x%t)/t;v=(y%t)/t
# Koeper: Kettbuendel laeuft ueber 2, Schuss ueber 2
lx=((x+ t*0)%(2*t))/(2*t)
a=np.where(warp,np.sin(np.pi*u),np.sin(np.pi*v));fib=np.where(warp,np.sin(x*2*np.pi/4.)*.5,np.sin(y*2*np.pi/4.)*.5)
dirl=np.where(warp,1.,.45);d=16+30*dirl*(.35+.65*a)+fib*3+tile_noise(S,.8)*1.5
sv('dh_carbon',np.dstack([d,d*1.01,d*1.04]));nrm('dh_carbon_n',a*.9+fib*.05,2.2)
solid('dh_paint',(255,255,255),0)
p=tile_noise(256,1.3);sv('dh_plastic',26+p*2.);nrm('dh_plastic_n',p*.12,2)
solid('dh_gloss',(9,9,10),.3);solid('dh_black',(7,7,7),.5);solid('dh_white',(214,214,212),1);solid('dh_yellow',(232,176,18),1.5);solid('dh_rubber',(17,17,17),1.5)
b=np.cumsum(rng.normal(size=(256,1)),0)*0+rng.normal(size=(256,1))*1.;b=cv2.GaussianBlur(np.repeat(b,256,1),(1,3),0)+cv2.GaussianBlur(rng.normal(size=(256,256)),(61,1),0)*4
sv('dh_alu',168+b*5);nrm('dh_brush_n',b*.05,1.5);solid('dh_steel',(118,119,122),2);solid('dh_chrome',(214,216,220),.5);solid('dh_gold',(206,158,58),1.5)
solid('dh_red',(168,14,16),1);solid('dh_blue',(18,62,170),1);solid('dh_purple',(92,28,150),1)
# Titan angelassen: v 0 (heiss, Ende) -> 1 (blank)
g=np.linspace(0,1,256);st=[(0,(70,72,96)),(.12,(38,64,150)),(.25,(60,120,190)),(.36,(120,70,150)),(.48,(176,110,96)),(.6,(196,160,96)),(.75,(172,166,156)),(1,(160,160,162))]
c=np.stack([np.interp(g,[s[0] for s in st],[s[1][k] for s in st]) for k in range(3)],1);sv('dh_ti',np.repeat(c[:,None],64,1)+rng.normal(size=(256,64,1))*2)
# Gitter: Rauten und Waben mit Alpha
def sdf_lines(S,kind,n):
    y,x=np.mgrid[:S*2,:S*2]/(S*2)
    if kind=='mesh':
        a=np.abs(((x+y)*n)%1-.5);b=np.abs(((x-y)*n)%1-.5);return .5-np.maximum(a,b)
    # Waben, kachelbar: n Spalten, Reihen so dass Verhaeltnis passt
    q=np.full(x.shape,9.);q2=q.copy();W=1/n;H=W*1.732050808;k=round(1/H);H=1/k
    pts=[(c*W,r*H) for c in range(-1,n+2) for r in range(-1,k+2)]+[((c+.5)*W,(r+.5)*H) for c in range(-1,n+2) for r in range(-1,k+2)]
    for px,py in pts:
        dx,dy=(x-px)/W,(y-py)/H*1.732050808;dd=dx*dx+dy*dy;m=dd<q;q2=np.where(m,q,np.minimum(q2,dd));q=np.where(m,dd,q)
    return (np.sqrt(q2)-np.sqrt(q))/2
def grille(n,S,kind,k,w,col):
    d=sdf_lines(S,kind,k);h=np.clip(1-d/w,0,1);al=cv2.resize((d<w).astype(np.float32),(S,S),interpolation=cv2.INTER_AREA);hh=cv2.resize(np.sqrt(np.clip(1-(d/w)**2,0,1)).astype(np.float32),(S,S),interpolation=cv2.INTER_AREA)
    sv(n,col+hh*26,np.clip(al*1.35,0,1)*255);nrm(n+'_n',hh,1.6)
grille('dh_mesh',256,'mesh',3,.13,20);grille('dh_honey',512,'honey',6,.13,16)
y,x=np.mgrid[:256,:256];h=np.abs(((y/256*8)%1)-.5)*2;z=np.sin(x/256*2*np.pi*16)*.5+.5;sv('dh_fins',60+90*(h>.75)+30*z*(h<=.75));nrm('dh_fins_n',(h>.75)*1.+.3*z*(h<=.75),1.2)
w=np.sin(x/256*2*np.pi*32)*np.sin(y/256*2*np.pi*32);w2=tile_noise(256,1);nrm('dh_fabric_n',w*.35+w2*.08,1.6)
for n,c in(('dh_fabric',(24,24,26)),('dh_fabricr',(128,14,18)),('dh_fabricb',(16,44,120))):sv(n,np.array(c,float)*(1+w[...,None]*.22)+w2[...,None]*2)
al=tile_noise(256,1.);sv('dh_alcan',np.dstack([30+al*3.4]*3));nrm('dh_alcan_n',al*.22,1.4)
c=np.random.default_rng(3).random((420,2))*256;q=np.full((256,256),1e9);q2=q.copy()
for px,py in c:
    dx=np.abs(x-px);dx=np.minimum(dx,256-dx);dy=np.abs(y-py);dy=np.minimum(dy,256-dy);dd=dx*dx+dy*dy;m=dd<q;q2=np.where(m,q,np.minimum(q2,dd));q=np.where(m,dd,q)
h=np.clip((np.sqrt(q2)-np.sqrt(q))/5,0,1);nrm('dh_leather_n',h,1.1);sv('dh_leather',22+h*7);sv('dh_leatherr',np.dstack([112+h*26,13+h*4,15+h*4]))
gr=np.sin((x/256*2*np.pi*2)+np.sin(y/256*2*np.pi)*2.2)*.5+tile_noise(256,3)*.25+np.repeat(tile_noise(256,1)[:1],256,0)*.18;sv('dh_wood',np.dstack([96+gr*30,48+gr*18,20+gr*9]))
for n,cc in(('dh_belt',(170,18,20)),('dh_beltb',(20,48,150))):
    e=np.ones((256,256));e[:,:14]=.6;e[:,-14:]=.6;sv(n,np.array(cc,float)*(e*(1+.16*np.sin(y/256*2*np.pi*40)))[...,None])
for n,cc in(('dh_spec_hi',(225,225,0)),('dh_spec_mid',(110,130,0)),('dh_spec_low',(40,60,0))):solid(n,cc,0,16)
solid('dh_lens',(40,40,44),0,16);solid('dh_smoke',(8,8,9),0,16)
im=Image.open(O+'dh_lens.png').convert('RGBA');im.putalpha(60);im.save(O+'dh_lens.png');im=Image.open(O+'dh_smoke.png').convert('RGBA');im.putalpha(205);im.save(O+'dh_smoke.png')
# Aufkleber-Atlas 1024: 4 Spalten x 8 Zeilen, je 256x128
KR,MI=FD+'krona-one.ttf',FD+'michroma.ttf'
L=[('DINKA',(235,235,235),(20,20,22)),('DINKA',(255,255,255),(176,16,20)),('DINKA RACING',(20,20,20),(235,235,235)),('SRE',(235,60,40),(18,18,18)),
('ATOMIC',(255,205,20),(16,16,18)),('FUKARU',(255,255,255),(24,60,160)),('GLOBE OIL',(255,255,255),(200,30,30)),('XERO',(255,255,255),(20,70,170)),
('RON',(255,255,255),(190,20,24)),('REDWOOD',(255,255,255),(150,16,16)),('SPRUNK',(255,255,255),(20,140,50)),('eCOLA',(255,255,255),(200,18,30)),
('JACKAL RACING',(20,20,20),(240,190,30)),('LOZSPEED',(240,240,240),(30,30,34)),('LTD',(255,255,255),(24,110,60)),("BENNY'S",(250,190,60),(30,24,20)),
('AUTO EXOTIC',(255,255,255),(70,30,120)),('JUNK ENERGY',(20,20,20),(150,220,40)),('PROLAPS',(255,255,255),(20,20,20)),('LS CUSTOMS',(255,140,20),(24,24,24)),
('DINKA',(20,20,22),(206,158,58)),('NO STEP',(255,255,255),(170,20,20)),('E',(255,255,255),(200,20,20)),('TOW',(20,20,20),(240,190,30)),
('OPEN DINKA',(230,230,230),(16,16,16)),('DINKA MOTORSPORT',(235,235,235),(20,20,22)),('BOXER',(200,20,24),(20,20,22)),('N2O',(255,255,255),(24,90,190)),
('0-10000',(235,235,235),(12,12,12)),('DINKA',(255,120,180),(20,20,22)),('DANGER HOT',(20,20,20),(240,190,30)),('07',(255,255,255),(20,20,22))]
im=Image.new('RGB',(1024,1024));d=ImageDraw.Draw(im)
for k,(s,f,b) in enumerate(L):
    x0,y0=k%4*256,k//4*128;d.rectangle((x0,y0,x0+255,y0+127),b);z=90
    while 1:
        F=ImageFont.truetype(KR if k%3 else MI,z);bb=d.textbbox((0,0),s,font=F)
        if bb[2]-bb[0]<226 and bb[3]-bb[1]<84:break
        z-=2
    d.text((x0+128-(bb[0]+bb[2])/2,y0+64-(bb[1]+bb[3])/2),s,font=F,fill=f);d.rectangle((x0+4,y0+4,x0+251,y0+123),outline=f,width=2)
im.save(O+'dh_stick.png')
# Instrumente 512: 2x2 Rundinstrumente (Ladedruck, Oeltemp, Oeldruck, Drehzahl) + Renndisplay unten
im=Image.new('RGB',(1024,1024),(6,6,8));d=ImageDraw.Draw(im)
def dial(cx,cy,r,n,lab,red,val):
    d.ellipse((cx-r,cy-r,cx+r,cy+r),fill=(10,10,12),outline=(120,120,124),width=6)
    for i in range(n*5+1):
        a=np.radians(225-270*i/(n*5));big=i%5==0;r1=r*(.72 if big else .8);c=(230,40,30) if i>=red*5 else (240,240,240);d.line((cx+np.cos(a)*r1,cy-np.sin(a)*r1,cx+np.cos(a)*r*.9,cy-np.sin(a)*r*.9),fill=c,width=6 if big else 3)
        if big:F=ImageFont.truetype(MI,int(r*.15));s=str(i//5);d.text((cx+np.cos(a)*r*.56,cy-np.sin(a)*r*.56),s,font=F,fill=(240,240,240),anchor='mm')
    F=ImageFont.truetype(MI,int(r*.085));d.text((cx,cy+r*.32),lab,font=F,fill=(240,240,240),anchor='mm');d.text((cx,cy+r*.58),'DINKA',font=ImageFont.truetype(KR,int(r*.13)),fill=(230,50,40),anchor='mm')
    a=np.radians(225-270*val);d.line((cx,cy,cx+np.cos(a)*r*.78,cy-np.sin(a)*r*.78),fill=(255,70,30),width=8);d.ellipse((cx-r*.08,cy-r*.08,cx+r*.08,cy+r*.08),fill=(40,40,44))
dial(170,170,160,8,'BOOST',6,.35);dial(512,170,160,10,'OIL TEMP',8,.5);dial(854,170,160,8,'OIL PRESS',7,.6);dial(300,620,270,10,'x1000 rpm',8,.42)
d.rounded_rectangle((590,360,1010,880),24,fill=(8,12,18),outline=(90,90,96),width=6);F=ImageFont.truetype(KR,110);d.text((800,560),'4',font=ImageFont.truetype(KR,200),fill=(255,255,255),anchor='mm')
for i in range(12):d.rectangle((612+i*32,384,636+i*32,412),fill=(30,220,60) if i<6 else (250,200,20) if i<9 else (240,30,20))
for i,(a,b) in enumerate((('SPEED','148'),('BOOST','1.2'),('LAP','1:24.6'),('OIL','96'))):d.text((620+(i%2)*200,720+(i//2)*76),a,font=ImageFont.truetype(MI,20),fill=(120,170,220));d.text((620+(i%2)*200,742+(i//2)*76),b,font=ImageFont.truetype(KR,34),fill=(255,255,255))
im.save(O+'dh_gauge.png')
solid('dh_l_red',(255,14,8),0,16);solid('dh_l_white',(255,255,255),0,16)
for n,c,a in(('smoke2',(8,8,9),120),('g_yel',(255,176,0),130),('g_blue',(10,50,230),120),('g_red',(200,8,8),125)):Image.new('RGBA',(16,16),c+(a,)).save(O+'dh_'+n+'.png')
print(len(os.listdir(O)))
