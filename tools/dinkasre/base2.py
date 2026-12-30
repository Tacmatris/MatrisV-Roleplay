"""Grundfahrzeug Dinka SRE"""
import time;t0=time.time()
from gb import *;from gb import _c2
import groups,lamp,parts,pickle
src=load(ROOT+'/src/car.yft.xml');root=src.getroot();D=root.find('Drawable')
# ---- Skelett: neue Bauteil-Knochen an der richtigen Stelle der Hierarchie einreihen
els=D.findall('Skeleton/Bones/Item');old=[e.findtext('Name') for e in els];par=[int(e.find('ParentIndex').get('value')) for e in els]
NEW={k:v[0] for k,v in groups.GROUPS.items()};NEW['misc_f']='bodyshell';NEW['misc_g']='bodyshell';NEW['misc_n']='bodyshell';NEW['misc_p']='steeringwheel' # Teile, die beim Stossstangentausch bleiben, haengen an der Karosserie
kids={};[kids.setdefault(old[p] if p>=0 else None,[]).append(n) for n,p in zip(old,par)];[kids.setdefault(p,[]).append(b) for b,p in NEW.items()]
order=[];up={}
def walk(n,p):
    order.append(n);up[n]=p
    for c in kids.get(n,[]):walk(c,n)
walk('chassis',None);NB=len(order);IX={n:i for i,n in enumerate(order)};perm=np.array([IX[n] for n in old])
def tag(n):
    x=0
    for c in n.upper():
        x=((x<<4)+ord(c))&0xffffffff;y=x&0xf0000000
        if y:x^=y>>24
        x&=~y
    return x%0xFE8F+0x170
bones=[]
for n in order:
    if n in old:e=copy.deepcopy(els[old.index(n)])
    else:
        e=copy.deepcopy(els[old.index('misc_a')]);e.find('Name').text=n;e.find('Tag').set('value',str(tag(n)))
    s=kids[up[n]] if up[n] else [n];k=s.index(n);e.find('Index').set('value',str(IX[n]));e.find('ParentIndex').set('value',str(IX[up[n]] if up[n] else -1));e.find('SiblingIndex').set('value',str(IX[s[k+1]] if k+1<len(s) else -1));bones.append(e)
assert tag('misc_a')==int(els[old.index('misc_a')].find('Tag').get('value'));assert len({e.find('Tag').get('value') for e in bones})==NB
bx=D.find('Skeleton/Bones');[bx.remove(e) for e in list(bx)];bx.extend(bones);bt=root.find('BoneTransforms');[bt.append(copy.deepcopy(bt[0])) for _ in range(NB-len(old))]
# ---- Shaderliste
SH=[]
def shid(n,e=None):
    for i,x in enumerate(SH):
        if x[0]==n:return i
    SH.append((n,e));return len(SH)-1
TEX={'subaru_brztstnr_2020_interiora':'sre_interior','subaru_brztstnr_2020_enginea':'sre_engine','subaru_brztstnr_2020_lighta':'sre_lamp','global_texture_coloured_diffuse':'sre_colors','global_texture_carbon1_diffuse':'sre_carbon','pretosubaru':'sre_black','cinzasubaru':'sre_grey','spec2':'sre_spec2','subaru_brztstnr_2020_interiorti':'sre_interior_t','subaru_brztstnr_2020_grille1a':'sre_trim1','subaru_brztstnr_2020_grille5a':'sre_trim5','subaru_brztstnr_2020_grille8a':'sre_trim8','subaru_brztstnr_2020_grille9a':'sre_trim9','emzone_stabdziu_diskas':'sre_disc','advan':'sre_tread','ad08_sidewall':'sre_sidewall'}
def base_shader(si):
    if si==0:return shid('paint',matshader('paint'))
    e=copy.deepcopy(_c2[si])
    for q in e.findall('Parameters/Item/Name'):q.text=TEX.get(q.text.lower(),q.text.lower())
    if si==14:[q.set('x','.85') for q in e.findall("Parameters/Item[@name='reflectivePower']")];e.find("Parameters/Item[@name='BumpSampler']/Name").text='dh_carbon_n';e.find("Parameters/Item[@name='SpecSampler']/Name").text='dh_spec_hi'
    k=ET.tostring(e)
    for i,x in enumerate(SH):
        if x[1] is not None and ET.tostring(x[1])==k:return i
    return shid('s%d'%si,e)
def light(t):return shid('light_'+t,shader('light',dict(DiffuseSampler=t,DirtSampler='vehicle_generic_glassdirt',SpecSampler='vehicle_generic_smallspecmap')))
# ---- Geometrie aufteilen
T=groups.tags();PAINT=[];G=[];TL=[]
def corners(v,i,keys):return {k:v[k][i].reshape(-1,v[k].shape[1]) for k in keys if k in v}
def emit(v,i,bn,sh,kind,lay,lid=None,uv1=None,L=None):
    n=len(i)*3;c=corners(v,i,lay);c['BlendWeights']=np.tile([0,0,255,0],(n,1));b=np.repeat([IX[x] for x in bn],3);c['BlendIndices']=np.c_[0*b,0*b,b,0*b]
    if uv1 is not None:c['TexCoord1']=uv1.reshape(-1,2)
    if 'TexCoord1' in lay and 'TexCoord1' not in c:c['TexCoord1']=c['TexCoord0']
    if lid is not None:c['Colour0']=np.c_[np.full((n,3),255),np.repeat(lid,3)]
    g=Geo(c,np.arange(n).reshape(-1,3),sh,lay);g.kind=kind;(G if L is None else L).append(g);return g
stat={}
for k,g in enumerate(B.G):
    v,i,si=g['v'],g['i'],g['s'];bi=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int);bn=np.array(old,object)[bi[i[:,0]]];bn=np.where(T[k]!='',T[k],bn);bn=np.where(bn=='steeringwheel','misc_p',bn);keep=~np.isin(bn,['badge','misc_n','misc_m']);i=i[keep];bn=bn[keep]
    if not len(i):continue
    lay=[x for x in('Position','BlendWeights','BlendIndices','Normal','Colour0','TexCoord0','TexCoord1','TexCoord2','Tangent') if x in v];P=v['Position']
    if si==0:PAINT.append((v,i,bn));continue
    if si==2:
        c=P[i].mean(1);u=v['TexCoord0'][i].mean(1);r=np.where(c[:,1]<0,lamp.region(u,1),lamp.region(u,0));rear=c[:,1]<0;left=c[:,0]<0;q=np.full(len(i),'',object);lid=np.zeros(len(i))
        rl=rear&(bn=='misc_c');tail=rl&np.isin(r,list('BCDEF'));q[tail]='tl';lid[tail]=np.where(left[tail],3,4)
        led=rl&(r=='A');
        if led.any():
            _,w=np.unique(np.round(P,4),axis=0,return_inverse=True);ax=np.abs(c[:,0]);IND=led&(ax<.605)
            q[led]='tl';lid[led]=np.where(left[led],9,10);q[IND]='am';lid[IND]=np.where(left[IND],7,8);stat['LED']=stat.get('LED',0)+led.sum();stat['Blinker h']=stat.get('Blinker h',0)+IND.sum()
        rv=rear&(bn=='misc_g')&np.isin(r,list('GHI'));q[rv]='wh';lid[rv]=np.where(left[rv],12,13)
        th=rear&(c[:,1]>-1.6);q[th]='tr';lid[th]=11
        fr=~rear;x=fr&np.isin(r,['R','S']);q[x]='wh';lid[x]=np.where(left[x],1,2);x=fr&(r=='A');q[x]='am';lid[x]=np.where(left[x],5,6)
        for kd,t in(('tl','sre_tl_red'),('am','sre_tl_amber'),('wh','sre_lamp'),('tr','sre_tl_red'),('','')):
            for mc in(True,False):
                m=(q==kd)&((bn=='misc_c')==mc)
                if not m.any():continue
                stat[kd,mc]=stat.get((kd,mc),0)+m.sum();L=TL if mc else None
                if kd:h=emit(v,i[m],bn[m],light(t),kd,LAY['light'][1].split(),lid[m],None,L)
                else:h=emit(v,i[m],bn[m],base_shader(si),'lamp',lay,None,None,L)
        continue
    m=bn=='misc_c'
    if m.any():emit(v,i[m],bn[m],base_shader(si),'g%d'%si,lay,L=TL)
    if (~m).any():emit(v,i[~m],bn[~m],base_shader(si),'g%d'%si,lay)
# Lack als ein Netz: Folierungsseiten ueber alle Bleche geglaettet
bn=np.concatenate([b for v,i,b in PAINT])
keys=['Position','Normal','TexCoord0'];Lx,lab,J=liverycut([np.concatenate([v[k][i] for v,i,b in PAINT]) for k in keys],10);bn=bn[J];print('Folierungsseiten',np.bincount(lab));n=len(Lx[0]);soup=Lx[0].reshape(-1,3);I=np.arange(n*3).reshape(-1,3);UV=livery_uv(soup,I,lab)
vv={k:x.reshape(-1,x.shape[-1]) for k,x in zip(keys,Lx)};vv['Normal']=unit(vv['Normal']);vv['Colour0']=np.full((n*3,4),255.);vv['TexCoord1']=UV.reshape(-1,2);print('Lack',n)
for a in range(0,n,20000):emit(vv,I[a:a+20000],bn[a:a+20000],base_shader(0),'paint',LAY['paint'][1].split(),None,UV[a:a+20000])
# ---- neue Embleme, hinteres Kennzeichen
names=[]
def add_mesh(M,bone):
    L=[(n,e) for n,e in SH]
    for g in mesh_geos(M,L,IX[bone]):
        g.kind='badge';G.append(g)
    SH[:]=L
for n,b in(('_bf','misc_n'),('_br','misc_m'),('_bg','misc_f')):add_mesh(parts.build(n),b)
pg=[g for g in G if g.kind=='g19'][0];q=copy.copy(pg);q.v={k:x.copy() for k,x in pg.v.items()};X=q.v['Position'];n0=A(0,.9414,-.3359);u0=A(0,.3359,.9414);c0=(X.min(0)+X.max(0))/2;x=X[:,0]-c0[0];z=(X-c0)@u0
n1=unit(A(0,-.9797,.2004));u1=unit(np.cross(n1,A(1,0,0)));u1=u1 if u1[2]>0 else -u1;c1=A(-.0005,-2.0305,.490)+n1*.0022;s=.293/.3066;q.v['Position']=c1+np.outer(-x*s,A(1,0,0))+np.outer(z*s,u1);q.v['Normal'][:]=n1;t=q.v['Tangent'].copy();t[:,:3]=A(-1,0,0)*t[:,:1]+u1*(t[:,:3]@u0)[:,None];q.v['Tangent']=t;q.v['BlendIndices'][:]=0;q.v['BlendIndices'][:,2]=IX['boot'];G.append(q)
nt=lambda g:unit(np.cross(g.v['Position'][g.i[:,1]]-g.v['Position'][g.i[:,0]],g.v['Position'][g.i[:,2]]-g.v['Position'][g.i[:,0]])).mean(0).round(3);print('Kennzeichen Wicklung vorn',nt(pg),'hinten',nt(q))
# gleiche Shader zusammenfassen
def merge(L):
    o={}
    for g in L:o.setdefault((g.sh,tuple(g.lay),'x' if g.kind=='badge' else g.kind),[]).append(g)
    R=[]
    for (s,l,kd),gs in o.items():
        cur=[];n=0
        def flush():
            if not cur:return
            off=np.cumsum([0]+[len(x.v['Position']) for x in cur[:-1]]);h=Geo({k:np.concatenate([x.v[k] for x in cur]) for k in l},np.concatenate([x.i+f for x,f in zip(cur,off)]),s,l);h.kind=kd;h.dedupe();R.append(h)
        for g in gs:
            if n+len(g.v['Position'])>60000:flush();cur=[];n=0
            cur.append(g);n+=len(g.v['Position'])
        flush()
    return R
for g in G+TL:g.dedupe()
G=merge(G);TL=merge(TL);print('Leuchten',stat)
# ---- Raeder
wd=[c for c in root.findall('Physics/LOD1/Children/Item') if c.find('Drawable/DrawableModelsHigh') is not None];assert len(wd)==1;wd=wd[0].find('Drawable');WG=[]
for e in wd.findall('DrawableModelsHigh/Item/Geometries/Item'):
    v,i=geo(e);lay=[c.tag for c in e.find('VertexBuffer/Layout')];g=Geo(v,i,base_shader(int(e.find('ShaderIndex').get('value'))),lay);g.kind='w';WG.append(g.dedupe())
wm=wd.find('DrawableModelsHigh/Item');wskin=int(wm.find('HasSkin').get('value'));wattr={k:wm.find(k).get('value') for k in('RenderMask','Flags','HasSkin','BoneIndex','Unknown1')};print('Rad',wattr,ntri(WG))
pickle.dump(dict(TL=TL,SH=[(n,ET.tostring(e,encoding='unicode')) for n,e in SH],IX=IX,NB=NB,order=order),open(ROOT+'/out/base.pkl','wb'))
# ---- Fernstufen
SPEC=[(.40,.0010,0,0),(.16,.004,.03,1),(.075,.008,.09,1),(.022,.025,.25,1)];WS=[(.42,.0004,0,0),(.15,.003,.03,1),(.05,.008,.06,1),(.015,.03,.1,1)]
def lods(L,spec):
    o=[]
    for li,(r,e,cull,w) in enumerate(spec):
        R=[]
        for g in L:
            if li>=2 and g.kind in('g11','g10','g18','badge','x'):continue
            if li==3 and g.kind in('g4','g5','g6','g8'):continue
            uvk='TexCoord1' if g.kind=='paint' else 'TexCoord0';tex=g.kind in('paint','tl','am','wh','tr','lamp','g4','g19','w');k=2.2 if g.kind=='paint' else .7 if g.kind in('g4','g11') else 1.6 if g.kind=='g19' else 1
            if g.kind=='paint':k,e=((2.1,.0008),(3.4,.0016),(5,.003),(9,.008))[li]
            else:e=spec[li][1]
            h=g.simplify(min(1,r*k),e,cull if g.kind!='g19' else 0,('uv' if (tex and li<3) or g.kind=='w' else True) if w else False,uvk)
            if h is not None and len(h.i) and g.kind=='paint' and li:kd=h.kind;h=renorm(h,(0,38,45,50)[li],2);h.kind=kd
            if h is not None and len(h.i):R.append(h)
        o.append(R);print('LOD',li,ntri(R),'Dreiecke',sum(len(g.v['Position']) for g in R),'Punkte')
    return o
ALL=G+TL;print('voll',ntri(ALL),sum(len(g.v['Position']) for g in ALL))
body=lods(ALL,SPEC);wheel=lods(WG,WS)
sg=D.find('ShaderGroup/Shaders');[sg.remove(e) for e in list(sg)];sg.extend([e for n,e in SH])
def setflags(e,n):
    for i,t in enumerate(('FlagsHigh','FlagsMed','FlagsLow','FlagsVlow')):e.find(t).set('value',str(int(i<n)))
def write(name,bl,wls):
    for e in(D,wd):
        for t in TAGS:
            x=e.find(t)
            if x is not None:e.remove(x)
    root.find('Name').text='pack:/'+name;setflags(D,len(bl));setflags(wd,len(wls))
    # Modelle direkt hinter Skelett/Joints
    for e,t in((D,'@B@'),(wd,'@W@')):ET.SubElement(e,'X').text=t
    s=ET.tostring(root,encoding='unicode')
    for e in(D,wd):e.remove(e.find('X'))
    wx=''.join(models(TAGS[i],g,wattr['Unknown1'],0).replace('<Flags value="0" />',f'<Flags value="{wattr["Flags"]}" />',1).replace('<BoneIndex value="0" />',f'<BoneIndex value="{wattr["BoneIndex"]}" />') for i,g in enumerate(wls)) if not wskin else ''.join(models(TAGS[i],g,1) for i,g in enumerate(wls))
    s=s.replace('<X>@B@</X>',''.join(models(TAGS[i],g,NB) for i,g in enumerate(bl))).replace('<X>@W@</X>',wx);open(f'{ROOT}/out/xml/{name}.yft.xml','w').write('<?xml version="1.0" encoding="UTF-8"?>\n'+s)
write(MODEL+'_hi',[ALL],[WG]);write(MODEL,body,wheel);print('Shader',len(SH),'Knochen',NB,'%.0f s'%(time.time()-t0))
