"""Prueft die fertigen Dateien (zurueckgelesenes XML).  verify.py RT_ORDNER ORIG_XML"""
import sys,os,re,glob,xml.etree.ElementTree as ET,collections
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from yftlib import geo,shaders
rt,orig=sys.argv[1:3];M='dkitsune';bad=0
def ck(ok,t):
    global bad;bad+=not ok;print('OK  ' if ok else 'FEHLER',t)
T=[e.text for e in ET.parse(f'{rt}/{M}.ytd.xml').getroot().findall('.//Item/Name')];TL={t.lower() for t in T}
O=ET.parse(orig).getroot();sk=lambda r:[(b.findtext('Name'),b.find('Tag').get('value'),b.find('ParentIndex').get('value')) for b in r.findall('Drawable/Skeleton/Bones/Item')]
lod=('High','Medium','Low','VeryLow')
for f in sorted(glob.glob(rt+'/*.yft.xml')):
    r=ET.parse(f).getroot();n=os.path.basename(f)[:-8];used={v for s in shaders(r) for v in s['tex'].values() if v}
    ck(all(u.lower() in TL or u=='script_rt_dials_banshee' for u in used),f'{n}: Texturen vorhanden {[u for u in used if u.lower() not in TL]}')
    raw=open(f).read();ck(not re.search(r'subaru|brz|rbv3',raw,re.I),n+': keine Altnamen');ck(r.findtext('Name')=='pack:/'+n,n+': Name')
    nb=len(r.findall('Drawable/Skeleton/Bones/Item'));tot=[]
    for l in lod:
        t=0
        for g in r.findall(f'Drawable/DrawableModels{l}/Item/Geometries/Item'):
            v,i=geo(g);t+=len(i);w=v['BlendWeights']
            if i.max()>=len(v['Position']) or len(v['Position'])>65535 or not np.isfinite(v['Position']).all() or abs(w.sum(1)-255).max()>2 or v['BlendIndices'].max()>=nb:ck(False,f'{n} {l} Geometrie')
        tot.append(t)
    ck(tot[0]>0,f'{n}: Dreiecke je LOD {tot}')
    if not '_tl_' in n:
        ck(sk(r)==sk(O),n+': Skelett unveraendert');ck(len(r.findall('Physics/LOD1/Children/Item'))==19,n+': Physik vollstaendig')
        A=[np.array(re.findall(r'-?\d+\.?\d*(?:[eE][-+]?\d+)?',ET.tostring(q.find('Physics/LOD1/Archetype'),encoding='unicode')),float) for q in (r,O)]
        ck(len(A[0])==len(A[1]) and (np.abs(A[0]-A[1])<=1e-3*np.maximum(1,np.abs(A[1]))).all(),n+': Kollision unveraendert (bis auf Rundung)')
        ids=collections.Counter();hid=set();S=shaders(r);mi=[b[0] for b in sk(r)].index('misc_a')
        for g in r.findall('Drawable/DrawableModelsHigh/Item/Geometries/Item'):
            v,i=geo(g);b=v['BlendIndices'][np.arange(len(i.max(0)) and len(v['Position'])),v['BlendWeights'].argmax(1)]
            if (b==mi).any():hid.add(int(g.find('ShaderIndex').get('value')));ck((b==mi).all(),n+f': Shader {g.find("ShaderIndex").get("value")} komplett auf misc_a')
        ck(hid=={70,71,72},f'{n}: misc_a traegt nur Rueckleuchten {hid}')
    else:
        ids=set()
        for g in r.findall('Drawable/DrawableModelsHigh/Item/Geometries/Item'):ids|=set(geo(g)[0]['Colour0'][:,3].astype(int))
        ck({3,4,9,10,11}<=ids,f'{n}: Licht-IDs {sorted(ids)}')
bigs=[(e.findtext('Name'),e.find('Width').get('value'),e.find('Height').get('value'),e.find('MipLevels').get('value')) for e in ET.parse(f'{rt}/{M}.ytd.xml').getroot().findall('Item')]
ck(all(int(a[1])&(int(a[1])-1)==0 and int(a[2])&(int(a[2])-1)==0 for a in bigs),f'{len(bigs)} Texturen, alle Zweierpotenz')
print('Fehler:',bad);sys.exit(bad>0)
