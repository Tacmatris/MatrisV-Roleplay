"""Texturen: Echtmarken raus, DINKA rein, Mipmaps und Zweierpotenzen. Aufruf: textures.py QUELLE(dds) ZIEL FONTS MODEL"""
import sys,os,glob,struct,io,math
import numpy as np, cv2
from PIL import Image,ImageDraw,ImageFont,ImageFilter
SRC,OUT,FONTS,MODEL=sys.argv[1:5]
os.makedirs(OUT,exist_ok=True);os.makedirs(OUT+'/png',exist_ok=True)
KR=FONTS+'/krona-one.ttf';MI=FONTS+'/michroma.ttf'
def rename(n): return n.replace('BRZ_','kit_').replace('rbv3_sign',MODEL+'_sign')
def load(n): return Image.open(f'{SRC}/{n}.dds').convert('RGBA')
def text(s,font=KR,shear=0.,outline=0,h=400):
    """Textmaske (L), eng beschnitten"""
    f=ImageFont.truetype(font,h);b=f.getbbox(s);w=b[2]-b[0]+h;im=Image.new('L',(w,h*2),0)
    d=ImageDraw.Draw(im);d.text((h//2-b[0],h//2-b[1]),s,font=f,fill=255)
    if shear: im=im.transform((w+int(h*2*shear),h*2),Image.AFFINE,(1,shear,-shear*h*2+0,0,1,0),Image.BICUBIC)
    if outline:
        a=np.array(im);k=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(outline*2+1,)*2);im=Image.fromarray(cv2.subtract(a,cv2.erode(a,k)))
    return im.crop(im.getbbox())
def put(im,box,s,col,font=KR,shear=0.,rot=0,outline=0,fit=True,align='c'):
    x0,y0,x1,y1=box;m=text(s,font,shear,outline) if isinstance(s,str) else s
    W,H=x1-x0,y1-y0
    if rot in(90,270): W,H=H,W
    if fit:k=min(W/m.width,H/m.height);m=m.resize((max(1,round(m.width*k)),max(1,round(m.height*k))),Image.LANCZOS)
    else: m=m.resize((round(W),round(H)),Image.LANCZOS)
    if rot:m=m.rotate(rot,expand=True,resample=Image.BICUBIC)
    c=(round((x0+x1-m.width)/2),round((y0+y1-m.height)/2))
    im.paste(Image.new('RGBA',m.size,tuple(col)+(255,)*(4-len(col))),c,m);return im,(c,m)
def fill(im,box,col=None,noise=0,seed=1):
    a=np.array(im);x0,y0,x1,y1=[int(v) for v in box]
    if col is None: # Farbe vom Rand
        r=np.concatenate([a[y0-2:y0,x0:x1].reshape(-1,4),a[y1:y1+2,x0:x1].reshape(-1,4)]);col=np.median(r,0)
    p=np.tile(np.array(col,float),(y1-y0,x1-x0,1))
    if noise:p[...,:3]+=np.random.default_rng(seed).normal(0,noise,(y1-y0,x1-x0,1))
    a[y0:y1,x0:x1]=np.clip(p,0,255);return Image.fromarray(a.astype(np.uint8))
def inpaint(im,box):
    a=np.array(im);m=np.zeros(a.shape[:2],np.uint8);m[box[1]:box[3],box[0]:box[2]]=1
    a[...,:3]=cv2.inpaint(a[...,:3].copy(),m,5,cv2.INPAINT_TELEA);return Image.fromarray(a)
def emboss(nm,box_c,m,strength=2.2):
    """Text in Normalmap praegen (Rot/Gruen, OpenGL-unabhaengig wie Umgebung)"""
    (x,y)=box_c;a=np.array(nm).astype(float);h=np.zeros(a.shape[:2]);h[y:y+m.height,x:x+m.width]=np.array(m)/255.
    h=cv2.GaussianBlur(h,(0,0),1.0);gx=cv2.Sobel(h,cv2.CV_64F,1,0,ksize=3);gy=cv2.Sobel(h,cv2.CV_64F,0,1,ksize=3)
    a[...,0]+=-gx*28*strength;a[...,1]+=gy*28*strength
    return Image.fromarray(np.clip(a,0,255).astype(np.uint8))
E={}
# --- Motor -------------------------------------------------------------
n=E['002a36a0']=load('002a36a0');e=load('002e1ce0')
e=fill(e,(100,82,392,300),noise=.6)
flat=np.median(np.array(n)[300:330,30:300].reshape(-1,4),0);n=fill(n,(98,80,396,300),flat,1.2)
col=(8,8,8)
for box,s,c in(((150,95,340,135),'DINKA',(70,70,70)),((150,240,340,270),'MOTORSPORT',(9,9,9))):
    e,(p,m)=put(e,box,s,c);n=emboss(n,p,m)
plate=Image.new('L',(280,50),255);e,(p,m)=put(e,(104,160,384,210),plate,(58,58,58),fit=False);n=emboss(n,p,m,1.2)
e,(p,m)=put(e,(120,168,368,202),'BOXER',(12,12,12));n=emboss(n,p,m)
# Cosworth-Kuehler: Lamellen von oben hineinkopieren
a=np.array(e);y0,y1,x0,x1=112,160,645,912;ref=a[:,914:917,:3].astype(float).mean((1,2))
best=min(range(y1-y0+1,88),key=lambda s:np.abs(ref[y0:y1]-ref[y0-s:y1-s]).sum()) if y0-88>22 else y1-y0+1
a[y0:y1,x0:x1]=a[y0-best:y1-best,x0:x1];e=Image.fromarray(a);e,_=put(e,(655,114,905,158),'DINKA',(6,6,6))
# Alcon-Bremse
e=fill(e,(48,655,108,680));e,_=put(e,(52,660,104,676),'DINKA',(190,190,190))
f2=np.median(np.array(n)[700:712,216:286].reshape(-1,4),0);n=fill(n,(214,628,290,692),f2,.8)
E['002a36a0']=n;E['002e1ce0']=e
# --- Innenraum-Symbole -------------------------------------------------
S=512/1400
def blankbox(im,b,lod3):
    a=np.array(im);x0,y0,x1,y1=[round(v*S) for v in b]
    a[y0:y1,x0:x1]=np.array(im)[round(1005*S),round(700*S)] if lod3 else 0
    if lod3:a[y0:y1,x0:x1]=(5,5,5,255)
    return Image.fromarray(a)
for k in(1,2,3):
    im=load(f'BRZ_interior_LOD0_{k}')
    for b in((808,635,1082,686),(788,704,906,746),(925,704,1060,744),(543,638,676,684)): im=blankbox(im,b,k==3)
    for b,s in(((815,644,1075,678),'DINKA'),((792,712,902,738),'DVD'),((932,712,1055,738),'RADIO'),((555,646,665,676),'AUX')):
        im,_=put(im,[round(v*S) for v in b],s,(235,235,235))
    E[f'BRZ_interior_LOD0_{k}']=im
# --- Lautsprecher ------------------------------------------------------
im=load('BRZ_kolonka');im=inpaint(im,(155,215,365,300));im=inpaint(im,(215,385,300,418))
im,_=put(im,(180,235,335,280),'DINKA',(175,175,178));im,_=put(im,(222,392,292,408),'AUDIO',(170,170,172));E['BRZ_kolonka']=im
# --- Instrumente, Gurte ------------------------------------------------
im=load('BRZ_sidenye');q=1024/1400
def B(*v):return [round(x*q) for x in v]
for c in((449,243),(667,243),(449,461),(667,461)):
    b=B(c[0]-24,c[1]-9,c[0]+24,c[1]+9);im=fill(im,b,(19,21,21,255));im,_=put(im,b,'DINKA',(190,190,190))
im=fill(im,B(130,347,206,382),(19,21,21,255));im,_=put(im,B(134,350,202,364),'DINKA',(190,190,190))
im=fill(im,B(478,852,612,1272),(24,24,22,255),2);a=np.array(im)
im,_=put(im,B(512,870,574,1256),'DINKA',(176,160,32),rot=270);im,_=put(im,B(482,870,500,1256),'MOTORSPORT',(176,160,32),rot=270)
im,_=put(im,B(594,858,606,1264),Image.new('L',(12,400),255),(176,160,32),fit=False)
im=fill(im,B(230,1336,306,1356),(20,20,18,255));im,_=put(im,B(233,1338,303,1354),'DINKA',(176,160,32))
im=fill(im,B(700,1156,808,1226),(196,202,210,255));im,_=put(im,B(706,1172,802,1206),'DINKA',(30,60,130),rot=180)
E['BRZ_sidenye']=im
# --- Gurtpolster/Feuerloescher-Atlas -----------------------------------
im=load('BRZ_cintos_desportivos');q=512/640
for b,bg,fg in(((1410-960,44,1562-960,88),(16,16,18),(235,235,235)),((1400-960,124,1562-960,166),(0,120,80),(235,235,235)),((1405-960,210,1566-960,252),(196,92,20),(240,240,240)),
  ((1408-960,300,1558-960,342),(16,16,18),(235,235,235)),((1405-960,384,1566-960,426),(12,72,170),(240,240,240)),((1096-960,288,1268-960,336),(170,14,24),(240,240,240)),
  ((966-960,218,1070-960,278),(10,12,10),(130,220,40)),((1018-960,32,1110-960,58),None,(20,20,20)),((1278-960,54,1322-960,72),(190,190,190),(20,110,70)),((1278-960,198,1322-960,216),(190,190,190),(30,40,110))):
    b=[round(v*q) for v in b];im=fill(im,b,bg+(255,)) if bg else inpaint(im,b);w,h=b[2]-b[0],b[3]-b[1];im,_=put(im,(b[0]+w*.06,b[1]+h*.18,b[2]-w*.06,b[3]-h*.18),'DINKA',fg)
E['BRZ_cintos_desportivos']=im
# --- unleserliche Herstellerzeile im Leuchtenatlas ---------------------
im=load('BRZ_lights_LOD0_2');E['BRZ_lights_LOD0_2']=fill(im,(50,245,212,266),(7,7,7,255));im=load('BRZ_lights_LOD0_3');a=np.array(im);a[245:266,50:212]=a[240,130];E['BRZ_lights_LOD0_3']=Image.fromarray(a)
# --- Infotainment ------------------------------------------------------
W,H=1024,512;g=np.linspace(0,1,H)[:,None,None];im=Image.fromarray((np.array([10,12,18])*(1-g)+np.array([26,30,42])*g).repeat(W,1).astype(np.uint8)).convert('RGBA');d=ImageDraw.Draw(im)
d.rectangle((0,0,W,54),fill=(6,7,10,255));d.rectangle((0,52,W,55),fill=(190,20,30,255));F=lambda s,f=MI:ImageFont.truetype(f,s)
d.text((24,27),'DINKA CONNECT',font=F(22),fill='white',anchor='lm');d.text((W-24,27),'21:47',font=F(22),fill='white',anchor='rm')
im,_=put(im,(300,120,724,215),'DINKA',(240,240,245));d=ImageDraw.Draw(im);d.text((512,250),'MOTORSPORT',font=F(26),fill=(200,30,40,255),anchor='mm')
for i,(t,v) in enumerate((('BOOST','1.2 BAR'),('OIL','96 C'),('WATER','88 C'),('RADIO','96.3 FM'))):
    x=40+i*240;d.rounded_rectangle((x,320,x+220,470),18,fill=(34,38,52,255),outline=(70,76,96,255),width=2);d.text((x+110,360),t,font=F(20),fill=(150,156,176,255),anchor='mm');d.text((x+110,415),v,font=F(28),fill='white',anchor='mm')
E['chsannekl']=im
# --- Folierung ---------------------------------------------------------
L=2048;q=L/1932;a=np.array(load('rbv3_sign_2').convert('RGB').resize((L,L),Image.LANCZOS))
def R(*v):return [round(x*q) for x in v]
RED=np.array([174,0,0])
r,gc,b=[a[...,i].astype(int) for i in range(3)];red=((r>90)&(gc<70)&(b<70)).astype(np.uint8)
def edges(m,x,ylo,yhi):
    """rote Baender in Spalte x"""
    c=m[ylo:yhi,x];d=np.diff(np.concatenate([[0],c,[0]]));return [(ylo+i,ylo+j) for i,j in zip(np.where(d==1)[0],np.where(d==-1)[0]) if j-i>6]
def side(a,ylo,yhi):
    """Zeichen entfernen, Hauptstreifen glatt durchziehen (Ansicht: Seite mit Dach oben)"""
    r,gc,b=[a[...,i].astype(int) for i in range(3)];m=((r>90)&(gc<70)&(b<70)).astype(np.uint8)
    xa,xb=round(1160*q),round(1520*q);lx=np.arange(xa-140,xa-10,10);rx=np.arange(xb+10,xb+200,10)
    A=[edges(m,x,ylo,yhi)[:2] for x in lx];Z=[max(edges(m,x,ylo,yhi),key=lambda e:e[1]-e[0]) for x in rx]
    a[ylo:yhi,xa:xb]=0;xs=np.arange(xa-2,xb+3);pts=[]
    from scipy.interpolate import CubicHermiteSpline
    for k in(0,1):
        l=np.polyfit(lx,[e[0][k] for e in A],1);z=np.polyfit(rx,[e[k] for e in Z],2)
        pts.append(CubicHermiteSpline([xa,xb],[np.polyval(l,xa),np.polyval(z,xb)],[l[0],np.polyval(np.polyder(z),xb)])(xs))
    big=np.zeros(a.shape[:2],np.uint8);P=lambda X,Y:np.round(np.stack([X,Y],1)*16).astype(np.int32)
    cv2.fillPoly(big,[np.concatenate([P(xs,pts[0]),P(xs,pts[1])[::-1]])],255,cv2.LINE_AA,4)
    tip=round(1278*q);xt=np.arange(xa-2,tip);t=(xt-xa)/(tip-xa);u=np.polyval(np.polyfit(lx,[e[1][0] for e in A],1),xt);v=np.polyval(np.polyfit(lx,[e[1][1] for e in A],1),xt)
    cv2.fillPoly(big,[np.concatenate([P(xt,u),P(xt,v-(v-u)*np.clip(t,0,1)**2.2)[::-1]])],255,cv2.LINE_AA,4)
    w=big[...,None]/255.;w[:,:xa]=0;w[:,xb:]=0;a[:]=np.round(a*(1-w)+RED*w).astype(np.uint8)
side(a,round(1250*q),round(1600*q));fl=a[::-1].copy();side(fl,L-round(370*q),L-round(18*q));a=fl[::-1].copy()
boxes={'t':((578,32,724,86),(770,44,960,84),(990,50,1154,92),(1166,50,1394,96),(708,236,918,288)),'b':((638,1532,788,1588),(818,1530,1008,1566),(1048,1528,1212,1566),(1222,1520,1446,1564),(706,1340,918,1392)),
 'x':((328,726,366,902),(234,1712,380,1740),(92,1738,206,1768),(518,1738,634,1768),(884,1762,1150,1790))}
for v in boxes.values():
    for bx in v:
        x0,y0,x1,y1=R(*bx);s=a[y0:y1,x0:x1];w=cv2.dilate((s.min(2)>40).astype(np.uint8),np.ones((5,5),np.uint8))>0;s[w]=0
im=Image.fromarray(a).convert('RGBA');wh=(245,245,245)
def D(bx,s,**k):
    global im;im,_=put(im,R(*bx),s,wh,**k)
SP=(('DINKA',dict()),('DINKA MOTORSPORT',dict()),('DINKA',dict(shear=.25)),('DINKA RACING',dict(shear=.25)),('DINKA',dict(shear=.2)))
for i,(s,k) in enumerate(SP):
    tb,bb=boxes['t'][i],boxes['b'][i]
    D((bb[0]+4,bb[1]+4,bb[2]-4,bb[3]-6),s,**k);D((tb[0]+4,tb[1]+6,tb[2]-4,tb[3]-4),s,rot=180,**k)
D((330,730,364,898),'DINKA',rot=270);D((238,1713,376,1739),'DINKA');D((96,1741,204,1765),'DINKA',shear=.25);D((522,1741,632,1765),'DINKA',shear=.25);D((886,1764,1146,1789),'DINKA MOTORSPORT',shear=.25)
D((1190,1262,1490,1500),'D',shear=.25,outline=26);D((1190,118,1490,356),'D',shear=.25,outline=26,rot=180)
E['rbv3_sign_2']=im;E['rbv3_sign_1']=Image.new('RGBA',(64,64),(255,255,255,0))
# --- Rueckleuchten in Farben ------------------------------------------
# Glas = eingefaerbte Abdeckung, Balken = Leuchtbalken, Ring = Reflektorring aus dem Originalatlas
COL={'white':((236,238,242),(255,255,255)),'cyan':((0,150,170),(0,235,255)),'yellow':((190,150,0),(255,205,0)),'pink':((200,40,120),(255,60,165)),'purple':((95,20,165),(150,30,255)),'blue':((8,20,120),(10,40,235))}
v=load('vvehiclelights');ga=load('redglass');box=(380,384,512,512);ring=np.array(v.crop(box)).astype(float);lum=ring[...,:3].max(2)/255.
al=np.array(ga.getchannel('A'))
for c,(gl,li) in COL.items():
    t=np.zeros((64,64,4),np.uint8);t[...,:3]=gl;t[...,3]=al;E['tl_glass_'+c]=Image.fromarray(t)
    E['tl_bar_'+c]=Image.new('RGBA',(16,16),li+(255,))
    spec=np.clip(ring[...,:3].min(2)/255.,0,1)[...,None];o=np.concatenate([np.clip(lum[...,None]*np.array(li)*(1-spec)+255*spec*spec,0,255),np.full(lum.shape+(1,),255)],2)
    full=np.array(v);full[box[1]:box[3],box[0]:box[2]]=o;E['tl_ring_'+c]=Image.fromarray(full).crop((256,256,512,512))
# --- Ausgabe -----------------------------------------------------------
def pot(n,mx):
    k=max(4,2**round(math.log2(n)));return min(k,mx)
def dds(im,fmt,path,mips=True):
    w,h=im.size;L=[];x=im
    while 1:
        b=io.BytesIO();x.save(b,'DDS',pixel_format=fmt);L.append(b.getvalue()[128:])
        if not mips or min(x.size)<=4:break
        x=im.resize((max(4,x.width//2),max(4,x.height//2)),Image.BOX)
    b=io.BytesIO();im.save(b,'DDS',pixel_format=fmt);hd=bytearray(b.getvalue()[:128])
    flags=0x1|0x2|0x4|0x1000|0x80000|(0x20000 if len(L)>1 else 0);struct.pack_into('<I',hd,8,flags);struct.pack_into('<I',hd,20,len(L[0]));struct.pack_into('<I',hd,28,len(L));struct.pack_into('<I',hd,108,0x1000|(0x400008 if len(L)>1 else 0))
    open(path,'wb').write(bytes(hd)+b''.join(L));return len(L)
used=set(open(sys.argv[5]).read().split()) if len(sys.argv)>5 else None
manifest=[]
import shutil
names=sorted({os.path.basename(f)[:-4] for f in glob.glob(SRC+'/*.dds')}|set(E))
# nur wenige Dreiecke nutzen diese Atlanten; plate01*: Nummernschild unveraendert lassen
SMALL={'kit_nodamage_LOD0_1':512,'kit_lights_LOD0_3':512};KEEP=('plate01','plate01_n','vehicle_generic_plate_font')
for n in names:
    if used is not None and n not in used and not n.startswith('tl_'): print('unbenutzt, entfernt:',n);continue
    o=rename(n);p=f'{OUT}/{o}.dds';raw=open(f'{SRC}/{n}.dds','rb').read(128) if os.path.exists(f'{SRC}/{n}.dds') else None
    mip=struct.unpack_from('<I',raw,28)[0] if raw else 1;cc=raw[84:88] if raw else b''
    if n not in E:
        w,h=struct.unpack_from('<II',raw,12)[::-1]
        bad=(w&(w-1))or(h&(h-1))or(mip<=1 and max(w,h)>16)
        if w*h>=2**18 and cc!=b'DXT1' and n not in KEEP:bad=1 # grosse Texturen ohne Alpha brauchen kein DXT5/ARGB
        if not bad or n in('vehicle_generic_plate_font',): # unveraendert
            shutil.copy(f'{SRC}/{n}.dds',p)
            try:Image.open(p).convert('RGBA').save(f'{OUT}/png/{o}.png')
            except Exception:Image.new('RGBA',(4,4),(0,0,0,255)).save(f'{OUT}/png/{o}.png')
            manifest.append((o,p,'copy'));continue
        im=load(n)
    else: im=E[n].convert('RGBA')
    im=im.resize((pot(im.width,2048),pot(im.height,2048)),Image.LANCZOS) if (im.width&(im.width-1) or im.height&(im.height-1)) else im
    if o in SMALL:im=im.resize((SMALL[o],SMALL[o]),Image.LANCZOS)
    fmt='DXT5' if im.getchannel('A').getextrema()[0]<250 else 'DXT1'
    k=dds(im,fmt,p);im.save(f'{OUT}/png/{o}.png',compress_level=1);manifest.append((o,p,fmt+' '+str(im.size)+' mips '+str(k)))
for m in manifest:print(*m[::2])
