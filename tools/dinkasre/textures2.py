"""Texturen Dinka SRE: Echtmarken raus, neutrale Namen, Rueckleuchtenfarben, Reifenflanke"""
import sys,os
import numpy as np,cv2
from PIL import Image,ImageDraw,ImageFont
R=os.path.dirname(os.path.abspath(__file__));SRC=R+'/png0/';OUT=R+'/tex2/png/';F=R+'/../fonts/';KR=F+'krona-one.ttf';MI=F+'michroma.ttf'
sys.path.insert(0,R+'/kit')
def load(n,s=1024):
    im=Image.open(SRC+n+'.png').convert('RGBA')
    if im.width<s:
        im=im.resize((s,s*im.height//im.width),Image.LANCZOS);a=np.array(im).astype(np.float32);b=cv2.GaussianBlur(a,(0,0),1.6);a[...,:3]=(a+(a-b)*.7)[...,:3];im=Image.fromarray(np.clip(a,0,255).astype(np.uint8))
    return im
def mask(s,font=KR,h=300,shear=0.):
    f=ImageFont.truetype(font,h);b=f.getbbox(s);im=Image.new('L',(b[2]-b[0]+h,h*2),0);ImageDraw.Draw(im).text((h//2-b[0],h//2-b[1]),s,font=f,fill=255)
    if shear:im=im.transform((im.width+int(h*2*shear),h*2),Image.AFFINE,(1,shear,-shear*h*2,0,1,0),Image.BICUBIC)
    return im.crop(im.getbbox())
def put(im,box,s,col,font=KR,shear=0.,rot=0,stretch=False):
    m=mask(s,font,shear=shear) if isinstance(s,str) else s;x0,y0,x1,y1=box;W,H=x1-x0,y1-y0
    if rot in(90,270):W,H=H,W
    k=min(W/m.width,H/m.height);m=m.resize((W,H) if stretch else (max(1,round(m.width*k)),max(1,round(m.height*k))),Image.LANCZOS)
    if rot:m=m.rotate(rot,expand=True,resample=Image.BICUBIC)
    im.paste(Image.new('RGBA',m.size,tuple(col)+(255,)),(round((x0+x1-m.width)/2),round((y0+y1-m.height)/2)),m);return im
def rect(im,b,c):ImageDraw.Draw(im).rectangle(b,fill=tuple(c)+(255,));return im
# Emblem als Bild (gleiche Vektoren wie die 3D-Plakette)
O=lambda L:[((x-565)/955,(490-y)/955) for x,y in L]
OUTL=[(88,58),(565,195),(1042,58),(1042,925),(565,778),(88,925)];INL=[(128,108),(565,232),(1002,108),(1002,874),(565,741),(128,874)]
BR=[]
for (a,b),(t0,t1),(b0,b1),(n0,n1),nx in[([155,270],[142,170],[848,812],[335,632],203),([300,415],[180,208],[805,772],[375,597],346),([445,552],[218,243],[765,740],[415,552],488)]:
    q=[(a,t0),(b,t1),(b,b1),(a,b0),(a,n1),(nx,n1),(nx,n0),(a,n0)];BR+=[q,[(1130-x,y) for x,y in q]]
def emblem(w,fg=(235,235,238),bg=(165,18,22)):
    s=4*w/955;im=Image.new('RGBA',(4*w,int(880*s)),(0,)*4);d=ImageDraw.Draw(im);T=lambda P:[((x-88)*s,(y-55)*s) for x,y in P]
    d.polygon(T(OUTL),fill=fg+(255,));d.polygon(T(INL),fill=bg+(255,))
    for q in BR:d.polygon(T(q),fill=fg+(255,))
    return im.resize((w,int(880*s/4)),Image.LANCZOS)
def paste(im,e,cx,cy):im.alpha_composite(e,(int(cx-e.width/2),int(cy-e.height/2)));return im
T={}
# ---- Innenraum
i=load('subaru_brztstnr_2020_interiora');med=lambda b:tuple(int(v) for v in np.median(np.array(i)[b[1]:b[3],b[0]:b[2],:3].reshape(-1,3),0))
bg=med((742,440,760,452));d=ImageDraw.Draw(i,'RGBA')
S=Image.new('RGBA',(1100,680),(0,)*4);S.paste((26,26,29,255),(0,0,1100,680));e=emblem(620);S.alpha_composite(e,(240,(680-e.height)//2));i=rect(i,(736,292,1023,458),bg);i.alpha_composite(S.resize((275,170),Image.LANCZOS),(739,291))
bg=med((2,662,730,676));i=rect(i,(0,662,732,784),bg);i=put(i,(20,674,560,768),'SRE',(240,240,240));i=rect(i,(20,772,560,779),(230,20,20))
i=put(i,(580,674,716,768),emblem(400).getchannel('A'),(225,225,225))
i=rect(i,(808,718,1012,862),(14,14,16));q=ImageDraw.Draw(i)
for k,(t,h) in enumerate((('DINKA MOTOR COMPANY',10),('MODEL SRE',12),('LOS SANTOS, SAN ANDREAS',8),('GVW 1670 KG   FAWR 870 KG',8),('RAWR 840 KG',8),('ENGINE BOXER FOUR 2.0',8),('PAINT CODE 07',8))):q.text((910,730+k*15),t,font=ImageFont.truetype(MI,h),fill=(225,225,225,255),anchor='mm')
rng=np.random.default_rng(3);x=830
while x<990:w=int(rng.integers(1,4));q.rectangle((x,838,x+w,854),fill=(230,230,230,255));x+=w+int(rng.integers(2,4))
T['sre_interior']=i
# ---- Motor
i=load('subaru_brztstnr_2020_enginea');G=(56,56,58);W=(200,200,202)
i=rect(i,(540,120,918,190),med((540,192,918,204)));i=put(i,(552,130,908,184),'DINKA',W)
i=rect(i,(547,208,914,281),W);i=put(i,(570,220,890,270),'SRE 2.0',(30,30,32))
i=rect(i,(543,300,918,452),med((540,192,918,204)));
for k,c in enumerate('SRE'):i=rect(i,(556+k*118,306,664+k*118,444),W);i=put(i,(570+k*118,328,650+k*118,422),c,(30,30,32),stretch=True)
i=rect(i,(543,458,918,544),med((540,192,918,204)));i=put(i,(552,470,908,532),'OIL FILTER',W)
q=ImageDraw.Draw(i);S=Image.new('RGBA',(1000,1000),(0,)*4);q=ImageDraw.Draw(S);q.ellipse((10,10,990,990),fill=(205,60,40,255));q.ellipse((40,40,960,960),outline=(235,220,190,255),width=8);q.ellipse((150,150,850,850),outline=(235,220,190,255),width=5)
S=put(S,(270,395,730,520),'DINKA',(240,228,200));S=put(S,(330,560,670,640),'108 kPa',(240,228,200),MI);S=put(S,(260,300,740,345),'NEVER OPEN WHEN HOT',(240,228,200),MI)
fn=ImageFont.truetype(MI,52);s='DINKA MOTORSPORT  *  LOS SANTOS  *  '*1
for k,c in enumerate(s):
    a=2*np.pi*k/len(s);l=Image.new('RGBA',(80,80),(0,)*4);ImageDraw.Draw(l).text((40,40),c,font=fn,fill=(240,228,200,255),anchor='mm');l=l.rotate(-np.degrees(a),resample=Image.BICUBIC);S.alpha_composite(l,(int(500+np.sin(a)*405-40),int(500-np.cos(a)*405-40)))
i.alpha_composite(S.resize((246,246),Image.LANCZOS),(284,340))
i=rect(i,(0,590,785,822),(24,24,28));i=rect(i,(0,590,785,602),(200,24,26));i=rect(i,(0,810,785,822),(200,24,26));i=paste(i,emblem(190),120,706);i=put(i,(250,640,765,730),'DINKA',(240,240,240));i=put(i,(250,748,765,784),'MOTORSPORT  /  LOS SANTOS',(200,200,204),MI)
i=rect(i,(787,590,902,822),(24,24,28));i=put(i,(806,606,886,808),'DINKA',(230,230,230),rot=90)
T['sre_engine']=i
# ---- Scheinwerfer / Leuchten
i=load('subaru_brztstnr_2020_lighta');base=i.copy();a=np.array(i);
m=Image.new('L',(1024,1024),0);ImageDraw.Draw(m).polygon([(765,150),(850,185),(735,405),(655,375)],fill=255);P=(np.array(m)>0);hot=cv2.dilate((P&(a[...,:3].max(2)>70)).astype(np.uint8),np.ones((9,9)))>0;a[hot&P,:3]=np.median(a[P&~hot][:,:3],0)
i=Image.fromarray(a);t=mask('SRE',KR).resize((178,56),Image.LANCZOS).rotate(-116,expand=True,resample=Image.BICUBIC);i.paste(Image.new('RGBA',t.size,(178,178,180,255)),(int(752-t.width/2),int(272-t.height/2)),t)
T['sre_lamp']=i
L=np.array(T['sre_lamp'])[...,:3].astype(float).max(2)/255;L=np.clip(L/.86,0,1)
for n,c in dict(red=(255,8,6),amber=(255,120,0),white=(250,250,255),cyan=(0,225,255),yellow=(255,196,0),pink=(255,40,150),purple=(140,20,255),blue=(0,50,255)).items():
    c=np.array(c,float);k=(.10+.90*L**1.15)[...,None];h=np.clip((L-.82)/.18,0,1)[...,None]*.30
    T['sre_tl_'+n]=Image.fromarray(np.dstack([np.clip(c*k*(1-h)+255*h*k,0,255),np.full(L.shape,255)]).astype(np.uint8))
# ---- Reifen: neue Flanke
N=1024;yy,xx=np.mgrid[0:N,0:N]-N/2+.5;r=np.hypot(xx,yy)/(N/2);h=np.zeros((N,N));
old=np.array(Image.open(SRC+'ad08_sidewall.png').convert('RGB').resize((N,N))).max(2);ring=old>8;rr=r[ring];print('Flanke r',np.percentile(rr,[.5,50,99.5]))
r0,r1=np.percentile(rr,[1,99]);v=np.full((N,N,3),17.);
for q0,wd,amp in((.10,.012,9),(.16,.008,7),(.86,.012,9),(.93,.02,6)):v+=(amp*np.exp(-(((r-r0)/(r1-r0)-q0)/wd)**2))[...,None]
an=np.arctan2(yy,xx);v+=(4*(np.sin(an*180)>0)*((r-r0)/(r1-r0)>.90))[...,None]
im=Image.fromarray(np.clip(v,0,255).astype(np.uint8)).convert('RGBA');rm=(r0+(r1-r0)*.52)*N/2;hh=int((r1-r0)*N/2*.44)
def ring_text(s,a0,f,h,rad,col):
    g=ImageFont.truetype(f,h*3);a=a0
    for ch in s:
        w=g.getlength(ch)/3;a+=w/2/rad;l=Image.new('RGBA',(h*9,h*9),(0,)*4);ImageDraw.Draw(l).text((h*4.5,h*4.5),ch,font=g,fill=col+(255,),anchor='mm');l=l.resize((h*3,h*3),Image.LANCZOS).rotate(-np.degrees(a),resample=Image.BICUBIC);im.alpha_composite(l,(int(N/2+np.sin(a)*rad-h*1.5),int(N/2-np.cos(a)*rad-h*1.5)));a+=(w/2+h*.06)/rad
for k in range(2):
    ring_text('ATOMIC',np.pi*k-.30,KR,hh,rm,(74,74,76));ring_text('215/40 R17  87W',np.pi*k+1.05,MI,max(8,int(hh*.55)),rm,(50,50,52));ring_text('RADIAL TUBELESS',np.pi*k-1.05,MI,max(8,int(hh*.5)),rm,(46,46,48))
T['sre_sidewall']=im
T['sre_tread']=load('advan',512)
i=load('emzone_stabdziu_diskas',512);q=ImageDraw.Draw(i);c0=tuple(int(x) for x in np.array(i)[256+88,256][:3]);q.rounded_rectangle((222,202,290,310),6,fill=(26,26,27,255));T['sre_disc']=i
for a,b in dict(global_texture_coloured_diffuse='sre_colors',global_texture_carbon1_diffuse='sre_carbon',pretosubaru='sre_black',cinzasubaru='sre_grey',spec2='sre_spec2',subaru_brztstnr_2020_interiorti='sre_interior_t',subaru_brztstnr_2020_grille1a='sre_trim1',subaru_brztstnr_2020_grille5a='sre_trim5',subaru_brztstnr_2020_grille8a='sre_trim8',subaru_brztstnr_2020_grille9a='sre_trim9').items():
    im=Image.open(SRC+a+'.png').convert('RGBA');x=np.array(im);print(b,im.size,'Farben',x[...,:3].std().round(2));T[b]=im.resize((64,64)) if x[...,:3].std()<1.5 else im
T['sre_carbon']=Image.open(R+'/ptex/png/dh_carbon.png').convert('RGBA')
for k,v in T.items():v.save(OUT+k+'.png')
S=Image.new('RGB',(2048,1540),(90,60,60))
for k,(n,s) in enumerate((('sre_interior',680),('sre_engine',680),('sre_lamp',680))):S.paste(T[n].convert('RGB').resize((s,s),Image.LANCZOS),(k*684,0))
for k,n in enumerate(['sre_sidewall','sre_disc','sre_carbon','sre_black','sre_grey','sre_colors']+['sre_tl_'+x for x in('red','white','cyan','yellow','pink','purple','blue')]):S.paste(T[n].convert('RGB').resize((280,280),Image.LANCZOS),(k%7*290,690+k//7*290))
S.save(R+'/view/t4.png')
