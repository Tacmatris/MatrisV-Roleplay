"""Prueft Resource und zurueckgelesene Binaerdateien.  verify2.py RESOURCE RT_ORDNER ORIG_XML k n"""
import sys,os,re,glob,struct,xml.etree.ElementTree as ET,collections
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(1,os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/scripts')
from yftlib import geo,shaders
res,rt,orig,k,n=sys.argv[1:6];k=int(k);n=int(n);M='dinkasre';bad=0;ok=collections.Counter()
def ck(c,t,s):
    global bad
    if c:ok[t]+=1
    else:bad+=1;print('FEHLER',t,s)
BR=re.compile(r'subaru|\bbrz|subarubrz|rbv3|toyota|\bhks\b|cusco|advan\b|yokohama|bride|recaro|\bevc\b|greddy|rocket ?bunny|varis|brembo|\bsti\b|michelin|pirelli',re.I)
def sizes(p):
    h=open(p,'rb').read(16);assert h[:4]==b'RSC7';out=[]
    for f in struct.unpack('<II',h[8:]):
        b=0x200<<(f&0xF);s=((f>>27)&1)+(((f>>26)&1)<<1)+(((f>>25)&1)<<2)+(((f>>24)&1)<<3)+(((f>>17)&0x7F)<<4)+(((f>>11)&0x3F)<<5)+(((f>>7)&0xF)<<6)+(((f>>5)&3)<<7)+(((f>>4)&1)<<8);out.append(b*s)
    return out
T={e.text.lower() for e in ET.parse(f'{rt}/{M}.ytd.xml').getroot().findall('.//Item/Name')}
SH={'vehicle_generic_detail2','vehicle_generic_smallspecmap','vehicle_generic_glasswindows2','vehicle_generic_tyrewallblack'}
O=ET.parse(orig).getroot();SK=lambda r:[(b.findtext('Name'),b.find('Tag').get('value'),b.find('ParentIndex').get('value')) for b in r.findall('Drawable/Skeleton/Bones/Item')]
c=ET.parse(res+'/data/carcols.meta').getroot();vm=c.findall('.//visibleMods/Item');lm={x.findtext('modelName'):x.findtext('bone') for x in c.findall('.//linkMods/Item')}
RB={b[0] for b in SK(ET.parse(f'{rt}/{M}.yft.xml').getroot())};BI=[b[0] for b in SK(ET.parse(f'{rt}/{M}.yft.xml').getroot())];mb={x.findtext('modelName'):x.findtext('bone') for x in vm};mb.update(lm)
ext=set();big=[]
for f in [x for x in sorted(glob.glob(rt+'/*.yft.xml'),key=os.path.getsize)][::-1][k::n]:
    raw=open(f).read();r=ET.fromstring(raw);nm=os.path.basename(f)[:-8];S=shaders(r);emb={e.text.lower() for e in r.findall('.//TextureDictionary/Item/Name')}
    used={v.lower() for s in S for v in s['tex'].values() if v};miss=used-T-emb;ext|=miss;ck(not [m for m in miss if not m.startswith('vehicle_generic') and m not in('plate01','plate01_n')],'Texturen vorhanden',(nm,miss))
    txt=' '.join(x.split('</Data>')[-1] for x in raw.split('<Data>'));del raw;ck(not BR.search(txt),'keine Altmarken',(nm,BR.findall(txt)[:3]));ck(r.findtext('Name')=='pack:/'+nm,'interner Name',(nm,r.findtext('Name')))
    nb=len(r.findall('Drawable/Skeleton/Bones/Item'));tot=[]
    for l in('High','Medium','Low','VeryLow'):
        t=0
        for g in r.findall(f'Drawable/DrawableModels{l}/Item/Geometries/Item'):
            v,i=geo(g);t+=len(i);P=v['Position'];ck(i.max()<len(P)<=65535 and np.isfinite(P).all(),'Geometrie gueltig',(nm,l));ck(abs(np.linalg.norm(v['Normal'],axis=1)-1).max()<.05,'Normalen Laenge 1',(nm,l,g.find('ShaderIndex').get('value')))
            if 'BlendWeights' in v:ck(abs(v['BlendWeights'].sum(1)-255).max()<=2 and v['BlendIndices'].max()<max(nb,1),'Knochengewichte',(nm,l))
            ck(int(g.find('ShaderIndex').get('value'))<len(S),'Shader-Index',nm)
        tot.append(t)
    ck(tot[0]>0,'hat Dreiecke',nm)
    p=f'{res}/stream/{nm}.yft';s=sizes(p);big.append((max(s)/2**20,nm));ck(max(s)<16*2**20,'unter 16 MiB',(nm,[round(x/2**20,1) for x in s]))
    if nm in(M,M+'_hi'):
        a={b[0]:(b[1]) for b in SK(r)};ck(all(a.get(x)==t for x,t,_ in SK(O)),'alle Originalknochen',nm);ck(len(r.findall('Physics/LOD1/Children/Item'))==len(O.findall('Physics/LOD1/Children/Item')),'Physikteile',nm)
        A=[np.array(re.findall(r'-?\d+\.?\d*(?:[eE][-+]?\d+)?',ET.tostring(q.find('Physics/LOD1/Archetype'),encoding='unicode')),float) for q in (r,O)]
        ck(len(A[0])==len(A[1]) and (np.abs(A[0]-A[1])<=1e-3*np.maximum(1,np.abs(A[1]))).all(),'Kollision unveraendert',nm);print(nm,'Dreiecke',tot,'MiB',[round(x/2**20,1) for x in s])
    else:ck(nm in mb,'im Kit eingetragen',nm)
    if '_tl_' in nm:
        ids=set()
        for g in r.findall('Drawable/DrawableModelsHigh/Item/Geometries/Item'):ids|=set(geo(g)[0]['Colour0'][:,3].astype(int))
        ck({3,4,7,8,9,10}<=ids,'Licht-IDs Rueckleuchte',(nm,sorted(ids)))
if k==n-1:
    st={os.path.basename(x)[:-4] for x in glob.glob(glob.escape(res)+'/stream/*.yft')}
    for x in vm:
        a=x.findtext('modelName');ck(a in st,'Datei zum Teil',a);ck(x.findtext('bone') in RB,'Anbauknochen',a);[ck(i.text in RB,'Ausblendknochen',(a,i.text)) for i in x.findall('turnOffBones/Item')];[ck(i.text in lm and i.text in st,'Gegenstueck',i.text) for i in x.findall('linkedModels/Item')]
    ck(st-{M,M+'_hi'}==set(mb),'Dateien = Kit',st^set(mb));names=open(res+'/client/names.lua').read();ls=set(re.findall(r'^    (\w+) = ',names,re.M))
    for t in [x.findtext('modShopLabel') for x in vm]+[x.findtext('name') for x in c.findall('.//slotNames/Item')]:ck(t in ls,'Anzeigename',t)
    for t in glob.glob(glob.escape(res)+'/data/*')+glob.glob(glob.escape(res)+'/client/*')+[res+'/fxmanifest.lua']:
        ck(not BR.search(open(t).read()),'keine Altmarken',t)
        if t.endswith('.meta'):ET.parse(t)
    s=sizes(f'{res}/stream/{M}.ytd');ck(max(s)<16*2**20,'unter 16 MiB',('ytd',s));tx=[(e.findtext('Name'),int(e.find('Width').get('value')),int(e.find('Height').get('value'))) for e in ET.parse(f'{rt}/{M}.ytd.xml').getroot().findall('Item')];ck(all(a&(a-1)==0 and b&(b-1)==0 for _,a,b in tx),'Texturen Zweierpotenz',tx);ck(not any(BR.search(a) for a,_,_ in tx),'keine Altmarken',tx);print('ytd MiB',[round(x/2**20,1) for x in s],len(tx),'Texturen;',len(vm),'Teile')
print(dict(ok),'extern:',ext,'groesste',[(round(a,1),b) for a,b in sorted(big)[-3:]],'Fehler:',bad);sys.exit(bad>0)
