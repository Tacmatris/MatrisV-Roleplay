"""Texturen -> DDS + ytd-XML; Folierungen -> yft-XML"""
from gb import *
import io,struct,glob
from PIL import Image
from multiprocessing import Pool
OUT=ROOT+'/tex2/dds/'
def dds(im,fmt,path):
    L=[];x=im
    while 1:
        b=io.BytesIO();x.save(b,'DDS',pixel_format=fmt);L.append(b.getvalue()[128:])
        if min(x.size)<=4:break
        x=im.resize((max(4,x.width//2),max(4,x.height//2)),Image.BOX)
    b=io.BytesIO();im.save(b,'DDS',pixel_format=fmt);hd=bytearray(b.getvalue()[:128]);struct.pack_into('<I',hd,8,0x1|0x2|0x4|0x1000|0x80000|0x20000);struct.pack_into('<I',hd,20,len(L[0]));struct.pack_into('<I',hd,28,len(L));struct.pack_into('<I',hd,108,0x1000|0x400008);open(path,'wb').write(bytes(hd)+b''.join(L));return len(L)
def one(a):
    f,n=a;im=Image.open(f).convert('RGBA');fmt='DXT5' if im.getchannel('A').getextrema()[0]<250 else 'DXT1';m=dds(im,fmt,OUT+n+'.dds');return n,im.width,im.height,m,fmt
def item(n,w,h,m,fmt,usage='DEFAULT'):
    fl=', '.join(x for x,c in(('X64',w>=64),('Y64',h>=64)) if c);return f'<Item><Name>{n}</Name><Unk32 value="128" /><Usage>{usage}</Usage><UsageFlags>{fl+", " if fl else ""}UNK24</UsageFlags><ExtraFlags value="0" /><Width value="{w}" /><Height value="{h}" /><MipLevels value="{m}" /><Format>D3DFMT_{fmt}</Format><FileName>{n}.dds</FileName></Item>'
if __name__=='__main__':
    pn={os.path.basename(f)[:-4]:f for d in('tex2/png','ptex/png') for f in glob.glob(f'{ROOT}/{d}/*.png')};ref=set()
    for f in glob.glob(ROOT+'/out/xml/*.yft.xml'):
        t=open(f).read()
        for x in re.findall(r'<Item name="[^"]*Sampler\d?" type="Texture">\s*<Name>([^<]+)</Name>',t):ref.add(x)
    Image.new('RGBA',(16,16),(0,0,0,0)).save(ROOT+'/out/sign.png');pn[MODEL+'_sign_1']=ROOT+'/out/sign.png'
    for a,c in(('black',(4,4,4)),('blank_normal',(128,128,255)),('dinghyblack',(10,10,10))):Image.new('RGBA',(16,16),c+(255,)).save(f'{ROOT}/out/{a}.png');pn[a]=f'{ROOT}/out/{a}.png'
    GAME={'plate01','plate01_n','vehicle_genericmud_car'}|{r for r in ref if r.startswith('vehicle_generic')}
    use=sorted(r for r in ref if r in pn);miss=sorted(ref-set(pn)-GAME);print('fehlend',miss,'Spieltexturen',sorted(ref&GAME));print('unbenutzt',sorted(set(pn)-ref))
    lv=sorted(glob.glob(ROOT+'/tex2/liv/*.png'))
    with Pool(4) as p:R=p.map(one,[(pn[u],u) for u in use]+[(f,os.path.basename(f)[:-4]) for f in lv],1)
    D={r[0]:r for r in R};open(f'{ROOT}/out/xml/{MODEL}.ytd.xml','w').write('<?xml version="1.0" encoding="UTF-8"?>\n<TextureDictionary>'+''.join(item(*D[u]) for u in use)+'</TextureDictionary>\n')
    T=open(ROOT+'/../scripts/mod_template.xml').read();P=A((0,-.003,.2),(.003,.002,.2),(-.003,.002,.2))
    for f in lv:
        n=os.path.basename(f)[:-4];M=Mesh();M.add('paint',P,A((0,1,2)).astype(int));SH=[];g=mesh_geos(M,SH);e=SH[0][1];e.find("Parameters/Item[@name='DiffuseSampler2']/Name").text=n
        t=T.replace('@SHADERS@',ET.tostring(e,encoding='unicode')).replace('@NAME@',n).replace('@MODELS@',models(TAGS[0],g,1)).replace('<ShaderGroup>','<ShaderGroup><TextureDictionary>'+item(*D[n],usage='DIFFUSE')+'</TextureDictionary>',1).replace('<FlagsMed value="1" />','<FlagsMed value="0" />').replace('<FlagsLow value="1" />','<FlagsLow value="0" />')
        vec=lambda tag,v:f'<{tag} x="{v[0]:.7g}" y="{v[1]:.7g}" z="{v[2]:.7g}" />'
        t=re.sub(r'<BoundingSphereCenter [^>]*>',vec('BoundingSphereCenter',(0,0,.2)),t);t=re.sub(r'<BoundingSphereRadius [^>]*>','<BoundingSphereRadius value="0.0048" />',t);t=re.sub(r'<BoundingBoxMin [^>]*z=[^>]*/>\s*<BoundingBoxMax [^>]*/>\s*<LodDistHigh',vec('BoundingBoxMin',P.min(0))+vec('BoundingBoxMax',P.max(0))+'<LodDistHigh',t,count=1);open(f'{ROOT}/out/xml/{n}.yft.xml','w').write(t)
    print('Texturen',len(use),'%.1f MB'%(sum(os.path.getsize(OUT+u+'.dds') for u in use)/2**20))
